# 設定画面に作業用のパスが写らないようにする
import json
from pathlib import Path
p=Path.home()/".local/state/omapeta/settings.json"; v=json.loads(p.read_text()); v["folders"]=["/home/user/Downloads"]; p.write_text(json.dumps(v))
