#!/usr/bin/env python3
"""Omapeta の保存・OCR・貼り付けを受け持つ補助コマンド。

コピー内容がプロセス一覧に出ないよう、entry は引数ではなく stdin の JSON で受け取る。
"""

import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

os.umask(0o077)

STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
# Omarchy は履歴の JSON を XDG_STATE_HOME によらずここに置く。
HISTORY = Path.home() / ".local/state/omarchy/clipboard-history.json"
OWN = STATE / "omapeta"
PINS = OWN / "pins.json"
OCR = OWN / "ocr.json"
IMAGES = OWN / "images"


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


def groups(entries):
    """続いたテキストは改行でつなぎ、画像は 1 枚ずつ分ける。"""
    out = []
    for entry in entries:
        if entry["type"] == "image":
            out.append((entry["mime"], Path(entry["path"]).read_bytes()))
        elif out and out[-1][0] is None:
            out[-1] = (None, out[-1][1] + b"\n" + entry["text"].encode())
        else:
            out.append((None, entry["text"].encode()))
    return out


def set_clipboard(mime, data):
    if mime is not None and not re.fullmatch(r"image/[A-Za-z0-9.+-]+", mime):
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
        subprocess.run(["wtype", "-M", "shift", "-k", "Insert", "-m", "shift"], check=True)


def main():
    OWN.mkdir(parents=True, exist_ok=True)
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command == "ocr":
        index_images()
    elif command == "toggle-pin":
        toggle_pin(json.load(sys.stdin))
    elif command in ("paste", "copy"):
        paste(json.load(sys.stdin), command == "copy")
    else:
        sys.exit("usage: omapeta.py ocr|toggle-pin|paste|copy")


if __name__ == "__main__":
    main()
