"""LocalSend で、同じネットワークの端末を探して送る。

localsend-cli には端末の一覧を出すコマンドがないので、探すところは自分で行う。
"""

import concurrent.futures
import http.client
import ipaddress
import json
import socket
import ssl
import subprocess
import urllib.parse
from pathlib import Path

PORT = 53317
INFO = "/api/localsend/v2/info"
# 仮想のネットワークには、送り先の端末がいない。
VIRTUAL = ("docker", "veth", "br-", "virbr", "tailscale", "wg", "tun")


def networks(interfaces):
    """`ip -j addr` の結果から、自分のアドレスと探す範囲を取り出す。"""
    own, hosts = set(), set()
    for interface in interfaces:
        for address in interface.get("addr_info", []):
            if address.get("family") != "inet":
                continue
            own.add(address["local"])
            if interface.get("ifname", "").startswith(VIRTUAL) or not ipaddress.ip_address(address["local"]).is_private:
                continue
            # 広いネットワークでも、探すのは自分の周りの 254 台まで。
            prefix = max(address.get("prefixlen", 24), 24)
            network = ipaddress.ip_network(f"{address['local']}/{prefix}", strict=False)
            hosts.update(str(host) for host in network.hosts())
    return sorted(hosts - own, key=ipaddress.ip_address)


def probe(ip):
    try:
        socket.create_connection((ip, PORT), timeout=0.6).close()
    except OSError:
        return None
    # 端末の証明書は自己署名。ここでは名前を聞くだけで、何も送らない。
    context = ssl._create_unverified_context()
    for connection in (http.client.HTTPSConnection(ip, PORT, timeout=2, context=context),
                       http.client.HTTPConnection(ip, PORT, timeout=2)):
        try:
            connection.request("GET", INFO)
            info = json.loads(connection.getresponse().read(4096))
            alias = " ".join(str(info["alias"]).split())[:60]
            return {"ip": ip, "alias": alias or ip, "model": str(info.get("deviceModel") or "")[:40]}
        except (OSError, ValueError, KeyError, TypeError, http.client.HTTPException):
            continue
        finally:
            connection.close()
    return None


def devices():
    found = subprocess.run(["ip", "-j", "-4", "addr", "show", "up", "scope", "global"],
                           capture_output=True, text=True, check=True, timeout=5)
    with concurrent.futures.ThreadPoolExecutor(64) as pool:
        results = pool.map(probe, networks(json.loads(found.stdout)))
        return sorted(filter(None, results), key=lambda device: device["alias"].lower())


def split(entries):
    """送るものを、文章とファイルのパスに分ける。"""
    texts, paths = [], []
    for entry in entries:
        if entry["type"] in ("image", "file"):
            paths.append(entry["path"])
        elif entry["text"].startswith("file:///"):
            paths += [urllib.parse.unquote(line.strip()[7:])
                      for line in entry["text"].splitlines() if line.startswith("file:///")]
        else:
            texts.append(entry["text"])
    missing = [path for path in paths if not Path(path).exists()]
    if missing:
        raise FileNotFoundError(missing[0])
    return "\n".join(texts), paths


def free_port():
    # LocalSend のアプリが起動していると、標準のポートは使えない。
    with socket.socket() as sock:
        sock.bind(("0.0.0.0", 0))
        return sock.getsockname()[1]


def send(value):
    ip = str(ipaddress.ip_address(value["ip"]))
    text, paths = split(value["entries"])
    command = ["localsend-cli", "--port", str(free_port()), "send", "--to", ip]
    # 相手が受け取りを決めるまで待つ。
    options = {"check": True, "timeout": 300, "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
    if text:
        subprocess.run([*command, "--text", "-"], input=text.encode(), **options)
    if paths:
        subprocess.run([*command, "--", *paths], stdin=subprocess.DEVNULL, **options)
