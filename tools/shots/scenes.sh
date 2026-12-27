# 使い方: scenes.sh <ja|en> <組>
cd "$(dirname "$0")"; l=$1; O=${OMAPETA_SHOTS:-$HOME/.cache/omapeta-shots}
if [ $l = ja ]; then ADD=' よろしくお願いします。'; WHO=山田; A='画面共有で見せるメモです。'; DOC='# 予定\n\n\n'; NAME=メモ; T2='金曜までに確認します。'; else ADD=' See you there!'; WHO=Sarah; A='Notes to show on the call'; DOC='# Plans\n\n\n'; NAME=notes; T2='I will check it by Friday.'; fi
if [ $l = ja ]; then FILLDN=; MARK=金曜; else FILLDN='p ↓ -k Down;'; MARK=Friday; fi
case $2 in
1) bash run.sh $l 1 <<X
ipc up; sleep 1.5
on hero '' 1; p ↓ -k Down; sleep 1; p ↓ -k Down; sleep .3; p ↓ -k Down; sleep .9; sup; sleep 1.5; p Esc -k Escape; sleep .5; ty 48213 160; sleep 1.8; p Esc -k Escape; off 1.2
on search; ty 48213 160; sleep 2.2; p Esc -k Escape; off 1
on multi; p 'Shift + ↓' -M shift -k Down -m shift; sleep .6; p 'Shift + ↓' -M shift -k Down -m shift; sleep 1.8; p Esc -k Escape; off .9
on filter; p 'Ctrl + T' -M ctrl -k t -m ctrl; sleep .7; p I -k i; sleep 1.3; p C -k c; sleep 1.2; p A -k a; sleep .7; p 'Ctrl + T' -M ctrl -k t -m ctrl; off .8
X
;;
2) bash run.sh $l 2 <<X
ipc up; sleep 1.5; k -k Down -k Down -k Down -k Down -k Down; s e; sleep 1.5; ms move 1060 540 move 1092 558
on image cursor; ms move 1092 558 down \$(for i in \$(seq 1092 -14 800); do echo move \$i 558; done) wait .2 up wait 1 \$(for i in 1 2 3 4 5 6; do echo move \$((800-i*6)) \$((558+i*11)); done) wait .2 down up wait .2; off 2
k -k Escape; k -k Up -k Up; s e; sleep .6; ms move 700 320 move 747 302
on color cursor; ms move 747 302 down \$(for i in \$(seq 747 9 1000); do echo move \$i 302; done) wait .3 up wait .2; p ↓ -k Down; sleep .5; p ↓ -k Down; off 1.2
k -k Escape; k -k Up -k Up -k Up; s e; sleep .6
on edit; ty "$ADD" 120; off 1.8
k -k Escape; c 3; sleep .9
on files; p ↓ -k Down; sleep .5; p ↓ -k Down; sleep .5; p ↑ -k Up; sleep .3; p ↑ -k Up; off 1.2
X
;;
3) bash run.sh $l 3 <<X
secure; kill \$Q; sleep 1; quickshell -p \$T/cfg > \$T/qs.log 2>&1 & Q=\$!; sleep 5; ipc up; sleep 1.5; c 2; sleep .8; grim \$V/snippets.png
on fill; $FILLDN sleep .6; p Enter -k Return; sleep .5; ty $WHO 260; sleep 2; p Esc -k Escape; off .9
c 1; echo foot > active; sleep .4
on temporary; p 'Ctrl + L' -M ctrl -k l -m ctrl; sleep 1; printf '$A' | wl-copy; sleep 1; printf 'https://example.com/demo' | wl-copy; sleep 2; p 'Ctrl + L' -M ctrl -k l -m ctrl; off 1.4
python3 -B \$D/fakepath.py; kill \$Q; sleep 1; quickshell -p \$T/cfg > \$T/qs.log 2>&1 & Q=\$!; sleep 5; ipc up; sleep 1; ms move 1060 150 move 1085 135 wait .2 down up wait 1.5; grim -g '160,62 960x676' \$V/settings.png
X
;;
4) bash run.sh $l 4 '{"urlInfo":true}' <<X
ipc up; sleep 1.5
k -k Down -k Down -k Down; on pin; (sleep .27; cue 'Super + P') & s p; sleep 1.3; (sleep .27; cue 'Super + P') & s p; off 1.2
k -k Up -k Up; sleep .3
export GEO='0,0 1280x800'; on enlarge; p Space -k space; sleep 1.8; p Space -k space; off .9; unset GEO
k -k Up; on url; p ↓ -k Down; sleep .4; p ↓ -k Down; off 3.5
k -k Up -k Up; k -k Down; sleep .3
on localsend; p 'Ctrl + Enter' -M ctrl -k Return -m ctrl; sleep 2; p ↓ -k Down; sleep .7; p ↓ -k Down; sleep .7; p ↑ -k Up; sleep 1; p Esc -k Escape; off 1
X
;;
5) TMO=100 bash run.sh $l 5 '{"doubleCopy":true}' <<X
gap() { swaymsg "gaps left all set \$1; gaps right all set \$2; gaps top all set \$3; gaps bottom all set \$4" >/dev/null; }
echo foot > active; printf '$DOC' > \$HOME/$NAME.md; : > \$HOME/$NAME-2.md
gap 160 160 80 80; foot -f monospace:size=18 -e bash --norc --noprofile >/dev/null 2>&1 & A=\$!
sleep 4; ipc up; sleep 1.5; ms move 380 520 move 420 544
on drag cursor; ms move 420 544 wait .3 down \$(for i in \$(seq 1 25); do echo move \$((420-i*5)) \$((544-i*14)); done) wait .5 up; off 1.9
grim \$V/dragged.png
kill \$A; sleep .4; gap 635 166 165 285; plain \$HOME/$NAME-2.md >/dev/null 2>&1 & A=\$!
sleep 1.8; k '$T2'; sleep .3; k -M ctrl -k a -m ctrl; sleep .3
python3 -B \$D/grab.py $MARK & on double; p 'Ctrl + C' -M ctrl -k c -m ctrl; p 'Ctrl + C' -M ctrl -k c -m ctrl; off 2.4
k -k Escape; k -k Escape; sleep .3; kill \$A; sleep .3; gap 0 0 0 0
cat > \$HOME/view.qml <<Q
import QtQuick
import QtQuick.Window
Window { width: 1280; height: 800; visible: true; color: "#dfe8e4"
  Image { anchors.centerIn: parent; width: 900; fillMode: Image.PreserveAspectFit; source: "file://$O/demo/invoice.png" } }
Q
qml6 \$HOME/view.qml >/dev/null 2>&1 & A=\$!
sleep 1.8; ipc up; sleep .8; ms move 990 150 move 1025 135
python3 -B \$D/grab.py & on capture cursor; ms move 1025 135 wait .1 down up wait 1.1 move 222 248 wait .2 down \$(for i in \$(seq 1 25); do echo move \$((222+i*14)) \$((248+i*2)); done) wait .3 up; sleep 1.8; ipc up; off 2
kill \$A
X
;;
esac
