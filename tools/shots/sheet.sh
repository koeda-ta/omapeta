# 各映像を 6 コマずつ並べる: sheet.sh <ja|en> <出力>
cd ${OMAPETA_SHOTS:-$HOME/.cache/omapeta-shots}/work; O=()
for f in $1-[1-5]/v/*.mkv; do d=$(ffprobe -v error -show_entries format=duration -of csv=p=0 $f); o=${f%.mkv}.sheet.png; ffmpeg -y -loglevel error -i $f -vf "fps=6/$d,scale=400:282:force_original_aspect_ratio=decrease,pad=404:286,tile=6x1" -frames:v 1 $o; magick $o -background '#888' -gravity west -splice 130x0 -font "$(fc-match -f '%{file}' monospace)" -pointsize 24 -annotate +5+0 "$(basename $f .mkv)" $o; O+=($o); done; magick ${O[@]} -append $2
