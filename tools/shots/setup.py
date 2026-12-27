# 見本の環境を作る。引数: 場所 言語 追加の設定(JSON)
import json,shutil,sys,os,subprocess
from pathlib import Path
T=Path(sys.argv[1]); l=sys.argv[2]; extra=json.loads(sys.argv[3] if len(sys.argv)>3 else "{}")
S=Path(os.environ["OMAPETA_SHOTS"]); ja=l=="ja"; home=T/"home"; st=home/".local/state"
for d in ("run","cfg","home/.config/omarchy","home/.local/state/omarchy/clipboard-images","home/.local/state/omarchy/current","home/.local/state/omapeta","home/Downloads","v"): (T/d).mkdir(parents=True,exist_ok=True)
os.chmod(T/"run",0o700)
real=Path.home()
(home/".config/omarchy/language").write_text(l+"\n")
for n in ("Commons","Ui"): shutil.copytree("/usr/share/omarchy/shell/"+n,T/"cfg"/n)
shutil.copytree(S/"plugin",T/"cfg/p")
img=st/"omarchy/clipboard-images"
for n in ("invoice.png","hill.png"): shutil.copy(S/"demo"/n,img/n)
tx=lambda t:{"type":"text","text":t}
im=lambda n,w:{"type":"image","path":str(img/n),"mime":"image/png","capturedAt":w}
items=[tx("明日の打ち合わせは 15 時からでお願いします。" if ja else "Can we meet at 3 pm tomorrow?"),im("invoice.png","木曜日 09:12" if ja else "Thursday 09:12"),
 tx("https://omarchy.org/"),tx("#e4572e"),tx("東京都千代田区丸の内 1-9-1" if ja else "350 Fifth Avenue, New York"),
 im("hill.png","水曜日 06:40" if ja else "Wednesday 06:40"),tx("omarchy theme list"),
 tx("資料を共有しました。\n金曜までにご確認をお願いします。" if ja else "I shared the document.\nPlease review it by Friday.")]
(st/"omarchy/clipboard-history.json").write_text(json.dumps(items,ensure_ascii=False,indent=2))
sn=[("1","仕事" if ja else "Work","お礼の挨拶" if ja else "Thank you","{{宛名}} 様\n\n本日はお時間をいただき、ありがとうございました。\n{{日付}}" if ja else "Hi {{name}},\n\nThank you for your time today.\n{{date}}"),
 ("2","仕事" if ja else "Work","打ち合わせの依頼" if ja else "Meeting request","来週、30 分ほどお時間をいただけますか。" if ja else "Do you have 30 minutes next week?"),
 ("3","","住所" if ja else "Address","東京都千代田区丸の内 1-9-1" if ja else "350 Fifth Avenue, New York")]
(st/"omapeta/snippets.json").write_text(json.dumps([{"id":i,"folder":f,"name":n,"type":"text","text":t} for i,f,n,t in sn],ensure_ascii=False))
dl=home/"Downloads"
names=[("見積書.pdf" if ja else "estimate.pdf",40),("打ち合わせメモ.txt" if ja else "meeting-notes.txt",30),("photo.png",20),("売上.csv" if ja else "sales.csv",10)]
import time
for n,age in names:
    p=dl/n
    if n=="photo.png": shutil.copy(S/"demo/hill.png",p)
    else: p.write_text(("打ち合わせの内容\n" if ja else "Meeting notes\n")*5)
    at=time.time()-(50-age)*60; os.utime(p,(at,at))
(st/"omapeta/settings.json").write_text(json.dumps({"folders":[str(dl)],**extra}))
# 2 画面目からの確認用に、外からパネルを開け閉めする。
(T/"cfg/shell.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
import "p" as P
ShellRoot {
  P.Omapeta { id: o }
  IpcHandler { target: "demo"
    function up(): void { o.open("") }
    function down(): void { o.close() }
    function state(): string { return JSON.stringify({ opened: o.opened, pane: o.pane, sel: o.selectedIndex, rows: o.rows.length, devices: o.devices.length, localsend: o.settings.localsend === true }) }
  }
}
''')
(T/"sway.conf").write_text(f'''output HEADLESS-1 resolution 2560x1600 scale 2
output HEADLESS-1 bg #20262b solid_color
default_border none
focus_follows_mouse no
exec bash {T}/t.sh > {T}/out 2>&1
''')
