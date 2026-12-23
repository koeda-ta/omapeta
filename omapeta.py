#!/usr/bin/env python3
"""Omapeta の保存・OCR・貼り付けを受け持つ補助コマンド。

コピー内容がプロセス一覧に出ないよう、entry は引数ではなく stdin の JSON で受け取る。
"""

import base64
import fcntl
import hashlib
import html.parser
import http.client
import ipaddress
import json
import os
import re
import shutil
import socket
import ssl
import subprocess
import sys
import tempfile
import time
import urllib.parse
import uuid
from pathlib import Path

os.umask(0o077)

STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
# Omarchy は履歴の JSON を XDG_STATE_HOME によらずここに置く。
HISTORY = Path.home() / ".local/state/omarchy/clipboard-history.json"
OWN = STATE / "omapeta"
PINS = OWN / "pins.json"
OCR = OWN / "ocr.json"
IMAGES = OWN / "images"
SNIPPETS = OWN / "snippets.json"
SNIPPET_IMAGES = OWN / "snippet-images"
SETTINGS = OWN / "settings.json"
URI_LIST = "text/uri-list"
URLS = OWN / "urls.json"
# 変換した画像は作業用なので、再起動で消える場所に置く。
WORK = Path(os.environ.get("XDG_RUNTIME_DIR") or OWN) / "omapeta"


def read_json(path, default):
    try:
        value = json.loads(path.read_text())
    except (OSError, ValueError):
        return default
    return value if isinstance(value, type(default)) else default


def write_json(path, value):
    fd, tmp = tempfile.mkstemp(dir=OWN, prefix=".tmp-")
    try:
        with os.fdopen(fd, "w") as out:
            json.dump(value, out, ensure_ascii=False)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def lock(name):
    handle = open(OWN / name, "w")
    fcntl.flock(handle, fcntl.LOCK_EX)
    return handle


def key(entry):
    if entry.get("type") == "image":
        return "image:" + Path(entry.get("path", "")).name
    return "text:" + entry.get("text", "")


def toggle_pin(entry):
    with lock(".pins.lock"):
        pins = read_json(PINS, [])
        rest = [pin for pin in pins if key(pin) != key(entry)]
        if len(rest) < len(pins):
            write_json(PINS, rest)
            if entry["type"] == "image":
                (IMAGES / Path(entry["path"]).name).unlink(missing_ok=True)
            return
        if entry["type"] == "image":
            # 元の画像は履歴から押し出されると消えるので、複製を持つ。
            IMAGES.mkdir(exist_ok=True)
            source = Path(entry["path"])
            shutil.copyfile(source, IMAGES / source.name)
            entry = {**entry, "path": str(IMAGES / source.name)}
        write_json(PINS, [entry, *rest])


def ocr_languages():
    wanted = os.environ.get("OMARCHY_OCR_LANGS")
    if wanted:
        return wanted
    listed = subprocess.run(
        ["tesseract", "--list-langs"], capture_output=True, text=True
    ).stdout.splitlines()[1:]
    # 縦書き用と向き検出用は、ふつうの画面の文字には使わない。
    found = [lang for lang in listed if lang != "osd" and not lang.endswith("_vert")]
    # 日本語を先に置くと、日英が混ざった画面で日本語を優先して読む。
    return "+".join(sorted(found, key=lambda lang: (lang != "jpn", lang)))


def read_image(path, languages):
    try:
        result = subprocess.run(
            ["nice", "-n", "19", "tesseract", str(path), "stdout",
             "-l", languages, "--psm", "3", "--dpi", "150"],
            capture_output=True, timeout=60,
            env={**os.environ, "OMP_THREAD_LIMIT": "1"},
        )
    except subprocess.TimeoutExpired:
        return ""
    return result.stdout.decode("utf-8", "replace").strip()[:20000]


def index_images():
    if not shutil.which("tesseract"):
        return
    languages = ocr_languages()
    if not languages:
        return
    with lock(".ocr.lock"):
        saved = read_json(OCR, {})
        known = saved.get("texts", {}) if saved.get("languages") == languages else {}
        images = {}
        for entry in read_json(PINS, []) + read_json(HISTORY, []):
            if isinstance(entry, dict) and entry.get("type") == "image":
                path = Path(entry.get("path", ""))
                if path.is_file():
                    images.setdefault(path.name, path)
        # 履歴から消えた画像の文字は、ここで一緒に消える。
        texts = {name: known[name] for name in images if name in known}
        if saved != {"languages": languages, "texts": texts}:
            write_json(OCR, {"languages": languages, "texts": texts})
        for name, path in images.items():
            if name not in texts:
                texts[name] = read_image(path, languages)
                write_json(OCR, {"languages": languages, "texts": texts})


def user_dir(name):
    try:
        found = subprocess.run(["xdg-user-dir", name], capture_output=True, text=True).stdout.strip()
    except OSError:
        found = ""
    # 未設定の項目にはホームが返る。ホーム全体は対象にしない。
    return found if found and Path(found) != Path.home() else ""


def settings():
    saved = read_json(SETTINGS, {})
    folders = saved.get("folders")
    if not isinstance(folders, list):
        folders = [path for path in (user_dir("DOWNLOAD"), user_dir("DESKTOP"), user_dir("PICTURES")) if path]
    return {
        "folders": [str(path) for path in folders],
        "urlInfo": saved.get("urlInfo") is True,
        "doubleCopy": saved.get("doubleCopy") is True,
    }


def save_settings(value):
    folders = []
    for path in value.get("folders", []):
        folder = Path(os.path.expanduser(str(path).strip()))
        if folder.is_absolute() and folder.is_dir() and str(folder) not in folders:
            folders.append(str(folder))
    write_json(SETTINGS, {
        "folders": folders,
        "urlInfo": value.get("urlInfo") is True,
        "doubleCopy": value.get("doubleCopy") is True,
    })
    if value.get("urlInfo") is not True:
        URLS.unlink(missing_ok=True)
    return settings()


def recent_files():
    found = []
    for folder in settings()["folders"]:
        try:
            with os.scandir(folder) as entries:
                for entry in entries:
                    if entry.name.startswith(".") or entry.name.endswith((".part", ".crdownload")):
                        continue
                    if entry.is_file():
                        found.append((entry.stat().st_mtime, entry.path))
        except OSError:
            continue
    return [path for _, path in sorted(found, reverse=True)[:100]]


def save_snippet(value):
    with lock(".snippets.lock"):
        snippets = read_json(SNIPPETS, [])
        old = next((item for item in snippets if item["id"] == value.get("id")), None)
        item = {
            "id": old["id"] if old else uuid.uuid4().hex,
            "folder": str(value.get("folder", "")).strip()[:60],
            "name": str(value.get("name", "")).strip()[:120],
            "type": value["type"],
        }
        if value["type"] == "image":
            source = Path(value["path"])
            SNIPPET_IMAGES.mkdir(exist_ok=True)
            target = SNIPPET_IMAGES / (item["id"] + source.suffix)
            if source != target:
                shutil.copyfile(source, target)
            item |= {"path": str(target), "mime": value["mime"]}
        else:
            item["text"] = str(value["text"])
        if not item["name"]:
            item["name"] = item.get("text", "").strip().split("\n")[0][:40]
        write_json(SNIPPETS, [other for other in snippets if other is not old] + [item])


def delete_snippet(value):
    with lock(".snippets.lock"):
        snippets = read_json(SNIPPETS, [])
        gone = next((item for item in snippets if item["id"] == value["id"]), None)
        write_json(SNIPPETS, [item for item in snippets if item is not gone])
        if gone and gone["type"] == "image":
            path = Path(gone["path"])
            if path.parent == SNIPPET_IMAGES:
                path.unlink(missing_ok=True)


FORMATS = {"png": "image/png", "jpeg": "image/jpeg", "webp": "image/webp", "avif": "image/avif"}


def convert(value):
    kind = value["format"]
    if kind not in FORMATS:
        raise ValueError("unknown format")
    width, height = (max(1, min(20000, int(value[side]))) for side in ("width", "height"))
    quality = max(1, min(100, int(value["quality"])))
    WORK.mkdir(parents=True, exist_ok=True)
    target = WORK / f"converted.{kind}"
    base = ["magick", str(value["path"]) + "[0]", "-auto-orient", "-resize", f"{width}x{height}!", "-strip"]
    if kind == "avif":
        middle = WORK / "middle.png"
        subprocess.run([*base, f"png:{middle}"], check=True, timeout=60)
        subprocess.run(["avifenc", "-q", str(quality), "-s", "8", str(middle), str(target)],
                       check=True, timeout=60, stdout=subprocess.DEVNULL)
        middle.unlink()
    else:
        extra = ["-background", "white", "-alpha", "remove"] if kind == "jpeg" else []
        subprocess.run([*base, *extra, "-quality", "95" if kind == "png" else str(quality), f"{kind}:{target}"],
                       check=True, timeout=60)
    return {"path": str(target), "mime": FORMATS[kind], "bytes": target.stat().st_size}


def save_image(value):
    source = Path(value["path"])
    folder = Path(user_dir("PICTURES") or Path.home())
    folder.mkdir(parents=True, exist_ok=True)
    stem = time.strftime("omapeta-%Y%m%d-%H%M%S")
    suffix = ".jpg" if source.suffix == ".jpeg" else source.suffix
    target = folder / (stem + suffix)
    with open(source, "rb") as data, open(target, "xb") as out:
        shutil.copyfileobj(data, out)
    return {"path": str(target)}


class PageInfo(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.title, self.description, self.icon, self.reading = "", "", "", False

    def handle_starttag(self, tag, attrs):
        attrs = {name: value or "" for name, value in attrs}
        if tag == "title" and not self.title:
            self.reading = True
        elif tag == "meta" and attrs.get("name", attrs.get("property", "")).lower() in ("description", "og:description"):
            self.description = self.description or attrs.get("content", "")
        elif tag == "link" and "icon" in attrs.get("rel", "").lower().split():
            self.icon = self.icon or attrs.get("href", "")

    def handle_endtag(self, tag):
        if tag == "title":
            self.reading = False

    def handle_data(self, data):
        if self.reading:
            self.title += data


def public_address(host, port):
    """社内や自宅の機器へ勝手に接続しないよう、公開アドレスだけを許す。"""
    for *_, address in socket.getaddrinfo(host, port, type=socket.SOCK_STREAM):
        if not ipaddress.ip_address(address[0].split("%")[0]).is_global:
            raise ValueError("not a public address")
        return address[0]
    raise ValueError("no address")


def fetch(url, limit, deadline):
    for _ in range(4):
        parts = urllib.parse.urlsplit(url)
        if parts.scheme not in ("http", "https") or not parts.hostname or parts.username:
            raise ValueError("unsupported url")
        secure = parts.scheme == "https"
        port = parts.port or (443 if secure else 80)
        # 確かめたアドレスそのものへつなぎ、確認後の差し替えを防ぐ。
        raw = socket.create_connection((public_address(parts.hostname, port), port), timeout=4)
        try:
            if secure:
                raw = ssl.create_default_context().wrap_socket(raw, server_hostname=parts.hostname)
            connection = http.client.HTTPConnection(parts.hostname, port, timeout=4)
            connection.sock = raw
            path = urllib.parse.quote(parts.path or "/", safe="/%:@!$&'()*+,;=~-._")
            if parts.query:
                path += "?" + urllib.parse.quote(parts.query, safe="/%:@!$&'()*+,;=~-._?")
            host = parts.hostname if parts.port is None else f"{parts.hostname}:{port}"
            connection.request("GET", path, headers={"Host": host, "User-Agent": "Mozilla/5.0", "Accept": "*/*"})
            response = connection.getresponse()
            if response.status in (301, 302, 303, 307, 308):
                url = urllib.parse.urljoin(url, response.getheader("Location", ""))
                continue
            if response.status != 200:
                raise ValueError("unexpected status")
            body = b""
            while len(body) < limit and time.monotonic() < deadline:
                chunk = response.read(min(16384, limit - len(body)))
                if not chunk:
                    break
                body += chunk
            return url, response.getheader("Content-Type", ""), body
        finally:
            raw.close()
    raise ValueError("too many redirects")


def url_info(value):
    if not settings()["urlInfo"]:
        raise PermissionError("url info is off")
    url = value["url"].strip()
    name = hashlib.sha256(url.encode()).hexdigest()
    cache = read_json(URLS, {})
    if name in cache:
        return {**cache[name], "url": url}
    info = {"title": "", "description": "", "icon": ""}
    try:
        deadline = time.monotonic() + 10
        final, kind, body = fetch(url, 512 * 1024, deadline)
        if "html" in kind:
            charset = re.search(r"charset=[\"']?([\w-]+)", kind + body[:2048].decode("ascii", "ignore"), re.I)
            try:
                text = body.decode(charset.group(1) if charset else "utf-8", "replace")
            except LookupError:
                text = body.decode("utf-8", "replace")
            page = PageInfo()
            page.feed(text)
            info["title"] = " ".join(page.title.split())[:200]
            info["description"] = " ".join(page.description.split())[:400]
            try:
                _, _, icon = fetch(urllib.parse.urljoin(final, page.icon or "/favicon.ico"), 200 * 1024, deadline)
                if icon.startswith(b"\x89PNG\r\n\x1a\n"):
                    info["icon"] = "data:image/png;base64," + base64.b64encode(icon).decode()
            except (OSError, ValueError, http.client.HTTPException):
                pass
    except (OSError, ValueError, http.client.HTTPException):
        pass
    with lock(".urls.lock"):
        cache = read_json(URLS, {})
        cache[name] = info
        write_json(URLS, dict(list(cache.items())[-200:]))
    return {**info, "url": url}


def groups(entries):
    """続いたテキストは改行でつなぎ、画像は 1 枚ずつ分ける。"""
    out = []
    for entry in entries:
        if entry["type"] == "file":
            line = Path(entry["path"]).as_uri().encode() + b"\r\n"
            if out and out[-1][0] == URI_LIST:
                out[-1] = (URI_LIST, out[-1][1] + line)
            else:
                out.append((URI_LIST, line))
            continue
        if entry["type"] == "image":
            out.append((entry["mime"], Path(entry["path"]).read_bytes()))
        elif out and out[-1][0] is None:
            out[-1] = (None, out[-1][1] + b"\n" + entry["text"].encode())
        else:
            out.append((None, entry["text"].encode()))
    return out


def press_paste(mime):
    if mime == URI_LIST:
        # ファイルは Shift+Insert で受け取らないアプリが多い。
        done = subprocess.run(["hyprctl", "dispatch", "o.universal_paste"], capture_output=True, text=True)
        if done.returncode == 0 and done.stdout.strip() == "ok":
            return
        subprocess.run(["wtype", "-M", "ctrl", "-k", "v", "-m", "ctrl"], check=True)
        return
    subprocess.run(["wtype", "-M", "shift", "-k", "Insert", "-m", "shift"], check=True)


def set_clipboard(mime, data):
    if mime not in (None, URI_LIST) and not re.fullmatch(r"image/[A-Za-z0-9.+-]+", mime):
        raise ValueError("unexpected image type")
    command = ["wl-copy", "--type", mime] if mime else ["wl-copy"]
    subprocess.run(command, input=data, check=True, start_new_session=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def paste(entries, copy_only):
    prepared = groups(entries)
    if copy_only:
        # クリップボードは 1 つしか持てないので、混在時は最後の組が残る。
        set_clipboard(*prepared[-1])
        return
    for number, (mime, data) in enumerate(prepared):
        if number:
            # 前の貼り付けをアプリが読み終えるまで待つ。
            time.sleep(0.4)
        set_clipboard(mime, data)
        time.sleep(0.15)
        press_paste(mime)


COMMANDS = {
    "toggle-pin": toggle_pin,
    "snippet-save": save_snippet,
    "snippet-delete": delete_snippet,
    "settings-save": save_settings,
    "convert": convert,
    "save-image": save_image,
    "url-info": url_info,
    "paste": lambda entries: paste(entries, False),
    "copy": lambda entries: paste(entries, True),
}


def main():
    OWN.mkdir(parents=True, exist_ok=True)
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command == "ocr":
        index_images()
    elif command == "capture-text":
        os.environ["OMARCHY_OCR_LANGS"] = ocr_languages() or "eng"
        os.execvp("omarchy-capture-text", ["omarchy-capture-text"])
    elif command == "files":
        print(json.dumps(recent_files()))
    elif command == "settings":
        print(json.dumps(settings()))
    elif command in COMMANDS:
        result = COMMANDS[command](json.load(sys.stdin))
        if result is not None:
            print(json.dumps(result))
    else:
        sys.exit("usage: omapeta.py ocr|files|settings|" + "|".join(COMMANDS))


if __name__ == "__main__":
    main()
