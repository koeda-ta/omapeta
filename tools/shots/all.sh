#!/bin/bash
# 紹介ページと README の画面を、すべて撮り直す。使い方は README.md。
set -e
D=$(cd "$(dirname "$0")" && pwd); R=$(cd "$D/../.." && pwd)
export OMAPETA_SHOTS=${OMAPETA_SHOTS:-$HOME/.cache/omapeta-shots}
export OMAPETA_PAGES=${OMAPETA_PAGES:-$R/../omapeta-pages}
[ -f "$OMAPETA_PAGES/index.html" ] || { echo "紹介ページがない: $OMAPETA_PAGES" >&2; exit 1; }
for c in sway quickshell grim wtype ffmpeg magick foot plain qml6 tesseract localsend-cli; do
  command -v $c >/dev/null || { echo "必要なコマンドがない: $c" >&2; exit 1; }
done
# 撮影の前後で、本物の設定と履歴が変わっていないことを確かめる。
# 履歴は撮影中のコピーでも変わるので、撮影が書くはずのない設定類だけを比べる。
real() { cat ~/.local/state/omapeta/{settings,pins,snippets}.json ~/.config/omarchy/shell.json 2>/dev/null | sha256sum; }
before=$(real)
mkdir -p "$OMAPETA_SHOTS"; bash "$D/demo.sh" "$OMAPETA_SHOTS"
rm -rf "$OMAPETA_SHOTS/work"
# 同時に撮るのは 2 場面まで。増やすと操作と録画の間がずれて、場面が失敗する。
for g in 1 2 3 4 5; do
  pids=()
  for l in ja en; do TMO=110 bash "$D/scenes.sh" $l $g > "$OMAPETA_SHOTS/$l-$g.log" 2>&1 & pids+=($!); done
  for p in "${pids[@]}"; do wait $p || true; done
  cat "$OMAPETA_SHOTS"/??-$g.log
done
python3 -B "$D/build.py"
python3 -B "$D/gif.py" "$OMAPETA_PAGES" "$OMAPETA_SHOTS/gifw"
python3 -B "$D/stills.py"
cp "$OMAPETA_PAGES/preview.png" "$R/preview.png"
[ "$before" = "$(real)" ] || { echo "本物の設定が変化した" >&2; exit 1; }
bash "$D/sheet.sh" ja "$OMAPETA_SHOTS/ja.png"; bash "$D/sheet.sh" en "$OMAPETA_SHOTS/en.png"
echo "撮り終えた。$OMAPETA_SHOTS/ja.png と en.png でコマを確かめる"
