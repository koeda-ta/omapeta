"""コピーを見張って記録に渡す。標準クリップボードの代わりに動く。"""

import hashlib
import json
import os
import queue
import socket
import subprocess
import threading
import time

TEXT_TYPES = ["text/plain;charset=utf-8", "text/plain", "UTF8_STRING", "STRING", "TEXT", "text/uri-list"]
IMAGE_TYPES = ["image/png", "image/jpeg", "image/webp", "image/gif", "image/bmp", "image/tiff"]
MAX_BYTES = 50 * 1024 * 1024


class Focus:
    """どのアプリが前面にいたかを覚える。コピー直後に自分を隠すアプリも見分けるため。"""

    def __init__(self):
        self.lock = threading.Lock()
        self.seen = []
        self.live = False
        threading.Thread(target=self.follow, daemon=True).start()

    def note(self, name):
        with self.lock:
            self.seen = (self.seen + [(time.monotonic(), name.lower())])[-50:]

    def follow(self):
        path = "{}/hypr/{}/.socket2.sock".format(
            os.environ.get("XDG_RUNTIME_DIR", ""), os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""))
        while True:
            try:
                with socket.socket(socket.AF_UNIX) as events:
                    events.connect(path)
                    self.note(active_window())
                    self.live = True
                    for line in events.makefile(errors="replace"):
                        if line.startswith("activewindow>>"):
                            self.note(line[len("activewindow>>"):].split(",")[0].strip())
            except OSError:
                pass
            self.live = False
            time.sleep(2)

    def since(self, start):
        with self.lock:
            before = [name for when, name in self.seen if when <= start][-1:]
            names = set(before + [name for when, name in self.seen if when > start])
        if not self.live:
            names.add(active_window().lower())
        return names


def active_window():
    try:
        found = subprocess.run(["hyprctl", "activewindow", "-j"], capture_output=True, timeout=2)
        return str(json.loads(found.stdout).get("class", ""))
    except (OSError, ValueError, AttributeError, subprocess.TimeoutExpired):
        return ""


def wl_paste(*args):
    try:
        found = subprocess.run(["wl-paste", *args], capture_output=True, timeout=3)
    except subprocess.TimeoutExpired:
        return None
    return found.stdout if found.returncode == 0 else None


def offered():
    return (wl_paste("--list-types") or b"").decode("utf-8", "replace").splitlines()


def decode(data):
    if data[:2] in (b"\xff\xfe", b"\xfe\xff"):
        return data.decode("utf-16", "replace")
    # BOM のない UTF-16 は、片側のバイトだけがほぼ 0 になる。
    if len(data) >= 2 and len(data) % 2 == 0:
        half = len(data) // 2
        if data[1::2].count(0) * 4 >= half * 3 and data[::2].count(0) * 4 < half:
            return data.decode("utf-16-le", "replace")
    return data.decode("utf-8", "replace")


def read_clipboard():
    """(種類, 中身) の一覧。後ろほど新しい扱いにする。秘密の印があれば None。"""
    types = offered()
    if "x-kde-passwordManagerHint" in types:
        return None
    items = []
    image = next((kind for kind in IMAGE_TYPES if kind in types), None)
    text = next((kind for kind in TEXT_TYPES if kind in types), None)
    if not text and not image:
        text = next((kind for kind in types if kind.startswith("text/")), None)
    if image:
        data = wl_paste("--type", image)
        if data and len(data) <= MAX_BYTES:
            items.append((image, data))
    if text:
        data = wl_paste("--no-newline", "--type", text)
        if data and len(data) <= MAX_BYTES and decode(data).strip():
            items.append((None, decode(data).encode()))
    return items


def watch(excluded, remember, still_kept, say):
    """excluded() は除外アプリ、remember(items) は記録、still_kept(item) は履歴に残っているか。"""
    focus = Focus()
    started = time.monotonic()
    watcher = subprocess.Popen(
        ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--watch", "sh", "-c", 'echo "${CLIPBOARD_STATE:-data}"'],
        stdout=subprocess.PIPE, text=True)
    events = queue.Queue()

    def listen():
        for line in watcher.stdout:
            events.put((time.monotonic(), line.strip()))
        events.put(None)

    threading.Thread(target=listen, daemon=True).start()
    last, echo, previous = None, None, ("", 0.0)
    while (event := events.get()) is not None:
        when, state = event
        if state == "nil":
            # コピー元のアプリが終わると中身も消えるので、記録済みなら出し直す。
            if last and still_kept(last[-1]) and not offered():
                echo = mark(last)
                mime, data = last[-1]
                subprocess.run(["wl-copy", *(["--type", mime] if mime else [])], input=data, timeout=5,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            last = None
            continue
        if state != "data":
            last = None
            continue
        # 起動時に届くのは前からあった内容で、どのアプリのものか分からない。
        if when - started < 0.5:
            continue
        items = read_clipboard()
        # 読んでいる間に中身が替わることもあるので、読み終わりまでの前面アプリを見る。
        if not items or focus.since(when - 1) & excluded():
            last = None
            continue
        now = mark(items)
        if echo and now[-1] == echo[-1]:
            echo, last = None, items
            continue
        echo, last = None, items
        remember(items)
        say("changed")
        if now == previous[0] and 0.08 < when - previous[1] < 0.6:
            say("double")
            previous = ("", 0.0)
        else:
            previous = (now, when)
    raise SystemExit("clipboard watcher stopped")


def mark(items):
    return [hashlib.sha256(data).digest() for _, data in items]
