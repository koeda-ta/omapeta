"""履歴を暗号化する鍵と、その読み書き。

鍵はデスクトップの鍵束 (Secret Service) に置く。鍵束自体が守られていなければ、
同じユーザーで動くプログラムからは守れない。
"""

import base64
import hashlib
import hmac
import os
import subprocess

MAGIC = b"OMAPETA1"
WHERE = ["application", "omapeta", "purpose", "history"]
_key = None


class Locked(Exception):
    """鍵が読めない。空の履歴として扱うと上書きで失うので、必ず止める。"""


def find_key():
    # 鍵束が閉じていると解除の画面が出るので、入力を待てる長さにする。
    try:
        found = subprocess.run(["secret-tool", "lookup", *WHERE], capture_output=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise Locked("keyring is not available") from error
    if found.returncode and found.stderr.strip():
        raise Locked("keyring is not available")
    value = base64.b64decode(found.stdout.strip())
    return value if len(value) == 32 else None


def key():
    global _key
    if _key is None:
        _key = find_key()
        if _key is None:
            raise Locked("key not found")
    return _key


def ensure_key():
    global _key
    _key = find_key()
    if _key is None:
        made = os.urandom(32)
        subprocess.run(["secret-tool", "store", "--label=Omapeta", *WHERE],
                       input=base64.b64encode(made), check=True, timeout=120)
        _key = find_key()
        if _key != made:
            _key = None
            raise Locked("key was not saved")


def forget_key():
    global _key
    _key = None
    subprocess.run(["secret-tool", "clear", *WHERE], timeout=120)


def cipher():
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    return AESGCM(key())


def is_sealed(data):
    return data.startswith(MAGIC)


def seal(data, name):
    nonce = os.urandom(12)
    return MAGIC + nonce + cipher().encrypt(nonce, data, name.encode())


def unseal(data, name):
    from cryptography.exceptions import InvalidTag
    start = len(MAGIC)
    try:
        return cipher().decrypt(data[start:start + 12], data[start + 12:], name.encode())
    except InvalidTag as error:
        raise Locked("wrong key or damaged file: " + name) from error


def digest(data):
    """中身のハッシュがファイル名から分からないよう、鍵を混ぜる。"""
    return hmac.new(key(), data, hashlib.sha256).hexdigest()[:40]
