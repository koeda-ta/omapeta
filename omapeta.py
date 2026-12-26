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

# プラグインのフォルダに書き込むと、shell が変更とみなして読み込み直す。
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import localsend
import recorder
import vault

os.umask(0o077)

STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
# Omarchy は履歴の JSON を XDG_STATE_HOME によらずここに置く。
HISTORY = Path.home() / ".local/state/omarchy/clipboard-history.json"
OWN = STATE / "omapeta"
PINS = OWN / "pins.json"
OCR = OWN / "ocr.json"
# 読み取り方を変えたら増やす。前の方法で読んだ文字は読み直す。
OCR_METHOD = 2
OCR_PIXELS = 16_000_000
SNIPPETS = OWN / "snippets.json"
SETTINGS = OWN / "settings.json"
URI_LIST = "text/uri-list"
URLS = OWN / "urls.json"
# 変換した画像は作業用なので、再起動で消える場所に置く。
WORK = Path(os.environ.get("XDG_RUNTIME_DIR") or OWN) / "omapeta"
# 暗号化した画像を画面に出すための、復号した写し。メモリ上にだけ置く。
VIEW = WORK / "view"

# ここから下は、標準クリップボードの代わりに Omapeta が記録するときに使う。
STANDARD = "omarchy.clipboard"
STANDARD_IMAGES = STATE / "omarchy/clipboard-images"
RECORDS = OWN / "history.json"
# このファイルがある間は、一時的な履歴だけを使う。
TEMPORARY = WORK / "temporary.json"
LIMIT = 500
IMAGE_BUDGET = 200 * 1024 * 1024
EXCLUDED = ["1password", "bitwarden", "com.bitwarden.desktop", "org.keepassxc.keepassxc", "keepassxc",
            "org.gnome.world.secrets", "org.gnome.seahorse.application", "proton pass", "enpass"]
# 切り替え中だけ、設定より先に暗号化の有無を決める。
FORCE_SECURE = None


def secure():
    if FORCE_SECURE is not None:
        return FORCE_SECURE
    return read_json(SETTINGS, {}).get("record") is True


def read_json(path, default):
    try:
        data = path.read_bytes()
    except OSError:
        return default
    # 復号できないときは例外のまま止める。空とみなすと、次の保存で失われる。
    if vault.is_sealed(data):
        data = vault.unseal(data, path.name)
    try:
        value = json.loads(data)
    except ValueError:
        return default
    return value if isinstance(value, type(default)) else default


def write_file(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".tmp-")
    try:
        with os.fdopen(fd, "wb") as out:
            out.write(data)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def write_json(path, value, sealed=None):
    data = json.dumps(value, ensure_ascii=False).encode()
    if secure() if sealed is None else sealed:
        data = vault.seal(data, path.name)
    write_file(path, data)


def image_name(data, suffix):
    name = vault.digest(data) if secure() else hashlib.sha256(data).hexdigest()
    return name + suffix


def store_image(folder, name, data):
    """画像をしまい、表示や貼り付けに使えるパスを返す。"""
    if not secure():
        write_file(OWN / folder / name, data)
        return str(OWN / folder / name)
    sealed = OWN / folder / (name + ".enc")
    write_file(sealed, vault.seal(data, name))
    if vault.unseal(sealed.read_bytes(), name) != data:
        raise OSError("image was not saved")
    write_file(VIEW / folder / name, data)
    return str(VIEW / folder / name)


def drop_image(path):
    path = Path(path)
    if path.parent.parent not in (OWN, VIEW):
        return
    path.unlink(missing_ok=True)
    if path.parent.parent == VIEW:
        (OWN / path.parent.name / (path.name + ".enc")).unlink(missing_ok=True)


def reveal(entries):
    """再起動で消えた復号済みの写しを作り直す。"""
    for entry in entries:
        path = Path(entry.get("path", "")) if entry.get("type") == "image" else None
        if path and path.parent.parent == VIEW and not path.exists():
            sealed = OWN / path.parent.name / (path.name + ".enc")
            if sealed.exists():
                write_file(path, vault.unseal(sealed.read_bytes(), path.name))
    return entries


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
                drop_image(next(pin["path"] for pin in pins if key(pin) == key(entry)))
            return
        if entry["type"] == "image":
            # 元の画像は履歴から押し出されると消えるので、複製を持つ。
            source = Path(entry["path"])
            entry = {**entry, "path": store_image("images", source.name, source.read_bytes())}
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


def run_tesseract(source, languages, layout, data=None):
    try:
        result = subprocess.run(
            ["nice", "-n", "19", "tesseract", source, "stdout",
             "-l", languages, "--psm", layout, "--dpi", "150"],
            input=data, capture_output=True, timeout=60,
            env={**os.environ, "OMP_THREAD_LIMIT": "1"},
        )
    except subprocess.TimeoutExpired:
        return ""
    return result.stdout.decode("utf-8", "replace").strip()[:20000]


def enlarged(path):
    """小さい文字を読めるように、白黒で 2 倍にした画像を返す。大きな画像は拡大を控える。"""
    source = f"{path}[0]"
    try:
        size = subprocess.run(["magick", "identify", "-format", "%w %h", source],
                              capture_output=True, text=True, timeout=30).stdout.split()
        scale = min(2, max(1, (OCR_PIXELS / (int(size[0]) * int(size[1]))) ** 0.5))
        # 16 bit のままだと Tesseract が読めない。
        return subprocess.run(
            ["nice", "-n", "19", "magick", "-limit", "thread", "1", source, "-background", "white",
             "-alpha", "remove", "-colorspace", "Gray", "-resize", f"{scale * 100:.0f}%", "-depth", "8", "pgm:-"],
            capture_output=True, timeout=60, check=True).stdout
    except (OSError, ValueError, IndexError, ZeroDivisionError, subprocess.SubprocessError):
        return b""


def read_image(path, languages):
    # 片方だけでは読み落とす画像があるので、2 通りで読んで両方を検索の対象にする。
    larger = enlarged(path)
    found = [run_tesseract("stdin", languages, "11", larger) if larger else "",
             run_tesseract(str(path), languages, "3")]
    return "\n".join(text for text in found if text)


def index_images():
    if not shutil.which("tesseract"):
        return
    languages = ocr_languages()
    # 一時的な履歴の文字は、どこにも残さない。
    if not languages or TEMPORARY.exists():
        return
    with lock(".ocr.lock"):
        saved = read_json(OCR, {})
        about = {"languages": languages, "method": OCR_METHOD}
        known = saved.get("texts", {}) if all(saved.get(name) == value for name, value in about.items()) else {}
        images = {}
        for entry in reveal(read_json(PINS, []) + saved_history()):
            if isinstance(entry, dict) and entry.get("type") == "image":
                path = Path(entry.get("path", ""))
                if path.is_file():
                    images.setdefault(path.name, path)
        # 履歴から消えた画像の文字は、ここで一緒に消える。
        texts = {name: known[name] for name in images if name in known}
        if saved != {**about, "texts": texts}:
            write_json(OCR, {**about, "texts": texts})
        for name, path in images.items():
            if name not in texts:
                texts[name] = read_image(path, languages)
                write_json(OCR, {**about, "texts": texts})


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
        "record": saved.get("record") is True,
        "excluded": [str(name) for name in saved.get("excluded", EXCLUDED)],
        # 送るためのコマンドがない環境では、タブを出さない。
        "localsend": shutil.which("localsend-cli") is not None,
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
        # 記録の切り替えは中身の移し替えを伴うので、ここでは変えない。
        "record": read_json(SETTINGS, {}).get("record") is True,
        "excluded": sorted({str(name).strip().lower() for name in value.get("excluded", EXCLUDED)} - {""}),
    }, sealed=False)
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
            name = item["id"] + source.suffix
            path = str(source)
            if source.parent not in (OWN / "snippet-images", VIEW / "snippet-images"):
                path = store_image("snippet-images", name, source.read_bytes())
            item |= {"path": path, "mime": value["mime"]}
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
            drop_image(gone["path"])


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
    if TEMPORARY.exists():
        return {**info, "url": url}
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


def saved_history():
    return read_json(RECORDS if secure() else HISTORY, [])


def reads_japanese(languages):
    """日本語の読み取りデータが足りないときだけ False。言語を自分で選んでいる人には知らせない。"""
    if os.environ.get("OMARCHY_OCR_LANGS"):
        return True
    return "jpn" in languages.split("+") if languages else shutil.which("tesseract") is not None


def load():
    """画面に出すものをまとめて返す。一時的な履歴の間は、普段の履歴とピン留めを出さない。"""
    temporary = secure() and TEMPORARY.exists()
    history = read_json(TEMPORARY, []) if temporary else saved_history()
    pins = [] if temporary else read_json(PINS, [])
    ocr = {} if temporary else read_json(OCR, {})
    return {
        "history": reveal(history),
        "pins": reveal(pins),
        "snippets": reveal(read_json(SNIPPETS, [])),
        "ocr": ocr,
        "readsJapanese": temporary or reads_japanese(ocr.get("languages", "")),
        "temporary": temporary,
    }


def captured_at():
    try:
        locale = subprocess.run(["omarchy-language", "locale"], capture_output=True, text=True).stdout.strip()
        return subprocess.run(["date", "+%A %H:%M"], capture_output=True, text=True,
                              env={**os.environ, "LC_TIME": locale}).stdout.strip()
    except OSError:
        return time.strftime("%H:%M")


def trim(entries):
    kept, used = [], 0
    for entry in entries[:LIMIT]:
        if entry["type"] == "image":
            try:
                used += Path(entry["path"]).stat().st_size
            except OSError:
                continue
            if used > IMAGE_BUDGET and kept:
                continue
        kept.append(entry)
    return kept


def replace_history(path, old, new):
    write_json(path, new, sealed=path != TEMPORARY)
    alive = {entry["path"] for entry in new if entry["type"] == "image"}
    for entry in old:
        if entry["type"] == "image" and entry["path"] not in alive:
            drop_image(entry["path"])


def remember(items):
    with lock(".history.lock"):
        if not secure():
            raise SystemExit("recording is off")
        temporary = TEMPORARY.exists()
        path = TEMPORARY if temporary else RECORDS
        old = reveal(read_json(path, []))
        new = old
        for mime, data in items:
            if mime:
                name = image_name(data, "." + mime.split("/")[1].replace("jpeg", "jpg"))
                if temporary:
                    write_file(VIEW / "temporary" / name, data)
                    place = str(VIEW / "temporary" / name)
                else:
                    place = store_image("history-images", name, data)
                entry = {"type": "image", "mime": mime, "path": place, "capturedAt": captured_at()}
            else:
                entry = {"type": "text", "text": data.decode()}
            new = [entry] + [other for other in new if key(other) != key(entry)]
        replace_history(path, old, trim(new))


def still_kept(item):
    mime, data = item
    entries = read_json(TEMPORARY, []) if TEMPORARY.exists() else saved_history()
    if mime:
        name = image_name(data, "." + mime.split("/")[1].replace("jpeg", "jpg"))
        return any(entry["type"] == "image" and Path(entry["path"]).name == name for entry in entries)
    return {"type": "text", "text": data.decode()} in entries


def forget(entry):
    """1 件、または None ですべてを履歴から消す。ピン留めと定型文は残す。"""
    with lock(".history.lock"):
        if not secure():
            raise SystemExit("recording is off")
        path = TEMPORARY if TEMPORARY.exists() else RECORDS
        old = read_json(path, [])
        replace_history(path, old, [other for other in old if key(other) != key(entry)] if entry else [])


def set_temporary(on):
    with lock(".history.lock"):
        if on and secure():
            if not TEMPORARY.exists():
                write_json(TEMPORARY, [], sealed=False)
        else:
            TEMPORARY.unlink(missing_ok=True)
            shutil.rmtree(VIEW / "temporary", ignore_errors=True)


def switch_standard(on):
    done = subprocess.run(["omarchy", "plugin", "enable" if on else "disable", STANDARD],
                          capture_output=True, text=True, timeout=20)
    if done.returncode:
        raise OSError("could not switch " + STANDARD)


def move_own(images_gone):
    """ピン留めや定型文を、今の暗号化の有無に合わせて書き直す。"""
    for path, folder in ((PINS, "images"), (SNIPPETS, "snippet-images")):
        entries = reveal(read_json(path, []))
        moved = []
        for entry in entries:
            if entry["type"] == "image":
                source = Path(entry["path"])
                data = source.read_bytes()
                # ピン留めは履歴の同じ画像と重ならないよう、名前の付け方もそろえる。
                name = image_name(data, source.suffix) if path == PINS else source.name
                images_gone.append(str(source))
                entry = {**entry, "path": store_image(folder, name, data)}
            moved.append(entry)
        if path.exists():
            write_json(path, moved)
            if read_json(path, []) != moved:
                raise OSError("could not verify " + path.name)
    for path in (OCR, URLS):
        if path.exists():
            write_json(path, read_json(path, {}))


def start_recording(_):
    global FORCE_SECURE
    if secure():
        return settings()
    vault.ensure_key()
    vault.cipher()
    before = settings()
    # 先に止めないと、移している間の記録が抜けたり、消した履歴が書き戻されたりする。
    switch_standard(False)
    FORCE_SECURE = True
    gone = []
    try:
        with lock(".history.lock"):
            time.sleep(0.3)
            moved = []
            for entry in read_json(HISTORY, []):
                if entry.get("type") == "text" and isinstance(entry.get("text"), str):
                    moved.append({"type": "text", "text": entry["text"]})
                elif entry.get("type") == "image" and Path(entry.get("path", "")).is_file():
                    source = Path(entry["path"])
                    data = source.read_bytes()
                    if source.parent == STANDARD_IMAGES:
                        gone.append(str(source))
                    moved.append({"type": "image", "mime": entry["mime"], "capturedAt": entry.get("capturedAt", ""),
                                  "path": store_image("history-images", image_name(data, source.suffix), data)})
            write_json(RECORDS, moved)
            if read_json(RECORDS, []) != moved:
                raise OSError("could not verify history")
            move_own(gone)
            write_json(SETTINGS, {**before, "record": True}, sealed=False)
    except BaseException:
        switch_standard(True)
        raise
    finally:
        FORCE_SECURE = None
    # 読み戻して確かめた後で、暗号化していない元を消す。
    write_file(HISTORY, b"[]\n")
    for path in gone:
        Path(path).unlink(missing_ok=True)
    return settings()


def stop_recording(_):
    global FORCE_SECURE
    if not secure():
        return settings()
    set_temporary(False)
    before = settings()
    gone = []
    # 標準が動いたままだと、戻した履歴を手元の古い内容で上書きしてしまう。
    switch_standard(False)
    time.sleep(0.3)
    with lock(".history.lock"):
        entries = reveal(read_json(RECORDS, []))
        FORCE_SECURE = False
        try:
            moved = []
            for entry in entries:
                if entry["type"] == "image":
                    source = Path(entry["path"])
                    data = source.read_bytes()
                    target = STANDARD_IMAGES / image_name(data, source.suffix)
                    write_file(target, data)
                    entry = {**entry, "path": str(target), "inode": str(target.stat().st_ino)}
                    gone.append(str(source))
                moved.append(entry)
            write_file(HISTORY, json.dumps(moved, ensure_ascii=False, indent=2).encode() + b"\n")
            if read_json(HISTORY, []) != moved:
                raise OSError("could not verify history")
            move_own(gone)
            # 標準が戻ったことを確かめてから切り替える。逆だと、どちらも記録しない間ができる。
            switch_standard(True)
            write_json(SETTINGS, {**before, "record": False}, sealed=False)
        except BaseException:
            FORCE_SECURE = True
            write_file(HISTORY, b"[]\n")
            move_own([])
            raise
        finally:
            FORCE_SECURE = None
    for path in gone:
        drop_image(path)
    RECORDS.unlink(missing_ok=True)
    vault.forget_key()
    return settings()


def open_apps(_):
    found = subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True, timeout=5)
    return sorted({str(window.get("class", "")).lower() for window in json.loads(found.stdout)} - {""})


def record():
    if not secure():
        return
    vault.key()
    # 標準が別の理由で有効に戻っていると、暗号化しない履歴が二重に残る。
    for _ in range(5):
        try:
            switch_standard(False)
            break
        except (OSError, subprocess.TimeoutExpired):
            # shell の起動直後は、まだ受け付けないことがある。
            time.sleep(1)
    handle = open(OWN / ".recorder.lock", "w")
    fcntl.flock(handle, fcntl.LOCK_EX)
    recorder.watch(lambda: set(settings()["excluded"]), remember, still_kept,
                   lambda word: print(word, flush=True))


COMMANDS = {
    "record-on": start_recording,
    "record-off": stop_recording,
    "temporary": set_temporary,
    "forget": forget,
    "apps": open_apps,
    "toggle-pin": toggle_pin,
    "snippet-save": save_snippet,
    "snippet-delete": delete_snippet,
    "settings-save": save_settings,
    "convert": convert,
    "save-image": save_image,
    "url-info": url_info,
    "localsend-send": localsend.send,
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
    elif command == "load":
        print(json.dumps(load(), ensure_ascii=False))
    elif command == "record":
        record()
    elif command == "localsend-devices":
        print(json.dumps(localsend.devices()))
    elif command == "files":
        print(json.dumps(recent_files()))
    elif command == "settings":
        print(json.dumps(settings()))
    elif command in COMMANDS:
        result = COMMANDS[command](json.load(sys.stdin))
        if result is not None:
            print(json.dumps(result))
    else:
        sys.exit("usage: omapeta.py ocr|load|record|capture-text|files|settings|localsend-devices|" + "|".join(COMMANDS))


if __name__ == "__main__":
    main()
