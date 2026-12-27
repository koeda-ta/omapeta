# 代表の静止画（請求書を選んだ状態）と OGP 画像を作る
import json,os,subprocess
from pathlib import Path
S=Path(os.environ["OMAPETA_SHOTS"]); site=Path(os.environ["OMAPETA_PAGES"])
clips=json.loads((S/"clips.json").read_text())
for lang,base in (("ja",site),("en",site/"en")):
    # 最初の ↓ の少し後は、請求書を選んでいる。
    at=next(t for t,k in clips[f"{lang}/history"]["cues"] if k)+.6
    shot=S/f"preview-{lang}.png"
    subprocess.run(["ffmpeg","-y","-loglevel","error","-ss",str(at),"-i",base/"img/history.mp4","-frames:v","1",shot],check=True)
    subprocess.run(["magick",shot,"-strip",f"PNG24:{base/'preview.png'}"],check=True)
    # OGP は、今の画像の右側の画面だけを貼り替える。見出しと背景はそのまま使う。
    ogp=base/"ogp.png"
    subprocess.run(["magick",ogp,"-fill","#dfe8e4","-draw","rectangle 809,60 1200,630",
        "(",shot,"-crop","1920x1280+0+0","+repage","-resize","1010x","-background","none","-rotate","2.7",")",
        "-gravity","northwest","-geometry","+804+93","-composite","-fill","#ffcf33","-draw","polygon 945,82 1093,73 1097,115 947,125",
        "-strip",f"PNG24:{ogp}"],check=True)
