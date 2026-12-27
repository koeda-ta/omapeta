# 見本の画像と、撮影用のプラグインの写しを作る。引数: 出力先
set -e
R=$(cd "$(dirname "$0")/../.." && pwd); O=$1
mkdir -p "$O/demo"; cd "$O"
F=$(fc-match -f '%{file}' 'Liberation Sans'); FB=$(fc-match -f '%{file}' 'Liberation Sans:bold')
magick -size 1200x760 xc:white -depth 8 -fill '#0b5f55' -draw 'rectangle 0,0 1200,130' -fill white -font "$FB" -pointsize 56 -annotate +60+88 'INVOICE' -fill '#14302d' -pointsize 40 -annotate +60+220 'Invoice number 48213' -font "$F" -pointsize 34 -annotate +60+310 'Design work' -annotate +960+310 '$1,200' -annotate +60+380 'Hosting' -annotate +960+380 '$48' -fill '#b7c8c2' -draw 'rectangle 60,430 1140,433' -fill '#14302d' -font "$FB" -pointsize 40 -annotate +60+510 'Total due Friday' -annotate +960+510 '$1,248' demo/invoice.png
magick -size 1200x800 gradient:'#2c4a7c'-'#d9a574' -fill '#fff3d0' -draw 'circle 840,260 840,305' -fill '#6a7ba2' -draw 'polygon 0,640 250,420 430,560 620,330 860,560 1000,470 1200,620 1200,800 0,800' -fill '#3d5a80' -draw 'polygon 0,700 200,580 450,680 700,540 950,690 1200,590 1200,800 0,800' -fill '#1f3556' -draw 'polygon 0,760 300,690 600,750 900,680 1200,750 1200,800 0,800' demo/hill.png
# 撮るのはコミット済みの内容。
rm -rf "$O/plugin"; git -C "$R" archive --format=tar --prefix=plugin/ HEAD | tar x -C "$O"
# LocalSend の端末探しは、本物のネットワークを見せないように見本を返す。
cat >> plugin/localsend.py <<'P'


def devices():
    import time
    time.sleep(0.7)
    return [{"ip": "192.0.2.11", "alias": "Living room PC", "model": "Windows"},
            {"ip": "192.0.2.12", "alias": "Pixel", "model": "Android"},
            {"ip": "192.0.2.13", "alias": "iPad", "model": "iPad"}]
P
