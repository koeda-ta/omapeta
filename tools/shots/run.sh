# 使い方: run.sh <ja|en> <組> [追加の設定]  場面の台本は stdin
D=$(cd "$(dirname "$0")" && pwd); O=${OMAPETA_SHOTS:-$HOME/.cache/omapeta-shots}; l=$1; T=$O/work/$l-$2
# 偽物のコマンドが実行できないと、本物の omarchy が呼ばれる。
for c in "$D"/stub/*; do [ -x "$c" ] || { echo "実行できない: $c" >&2; exit 1; }; done
rm -rf "$T"; OMAPETA_SHOTS=$O python3 -B $D/setup.py $T $l "${3:-{\}}" || exit 1
[ $l = ja ] && L=ja_JP.UTF-8 || L=en_US.UTF-8
{ cat <<H
D=$D; T=$T; V=$T/v; cd \$HOME
[ "\$HOME" = $T/home ] && [ -z "\$HYPRLAND_INSTANCE_SIGNATURE\$XDG_STATE_HOME" ] || exit 9
trap 'swaymsg exit >/dev/null 2>&1' EXIT
export SWAYSOCK=\$(ls \$XDG_RUNTIME_DIR/sway-ipc.*.sock)
quickshell -p $T/cfg > $T/qs.log 2>&1 & Q=\$!
H
cat <<'H'
ipc() { quickshell ipc -p $T/cfg call demo "$@"; }
k() { wtype -s 200 "$@" -s 60; sleep .25; }
c() { k -M ctrl -k $1 -m ctrl; }
sup() { (sleep .27; cue "Super + E") & s e; }
secure() { echo null | python3 -B $T/cfg/p/omapeta.py record-on >/dev/null; sleep 1; }
s() { wtype -s 200 -P Super_L -M logo -s 40 -k $1 -s 40 -p Super_L -m logo -s 60; sleep .25; }
ms() { python3 -B $D/mouse.py "$@"; }
on() { rm -f $V/$1.cue; python3 -B $D/rec.py $V/$1 $2 & RP=$!; while [ ! -s $V/$1.t0 ]; do sleep .05; done; N=$1; sleep ${3:-.7}; }
off() { sleep ${1:-1.2}; kill -TERM $RP; wait $RP; }
cue() { echo "$(date +%s.%N) $1" >> $V/$N.cue; }
p() { local n=$1; shift; (sleep .27; cue "$n") & wtype -s 250 "$@" -s 40; sleep .1; }
ty() { cue ""; wtype -s 250 -d ${2:-130} "$1" -s 60; }
sleep 5
H
cat; echo 'kill $Q'; } > $T/t.sh
env -i HOME=$T/home XDG_RUNTIME_DIR=$T/run DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent LANG=$L USER=$USER PATH=$D/stub:/usr/share/omarchy/bin:/usr/bin OMARCHY_PATH=/usr/share/omarchy OMARCHY_OCR_LANGS=eng WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman QT_QUICK_BACKEND=software timeout ${TMO:-90} sway -c $T/sway.conf > $T/sway.log 2>&1
grep -v 'Broken pipe' $T/out
