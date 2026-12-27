# 読み取った文字を、標準の記録の代わりに履歴の先頭へ足す。
import json,subprocess,time
from pathlib import Path
p=Path.home()/".local/state/omarchy/clipboard-history.json"
import sys
mark=sys.argv[1] if len(sys.argv)>1 else "48213"
for _ in range(150):
    t=subprocess.run(["wl-paste","-n"],capture_output=True,text=True).stdout
    if mark in t:
        p.write_text(json.dumps([{"type":"text","text":t.strip()}]+json.loads(p.read_text()),ensure_ascii=False)); break
    time.sleep(.1)
