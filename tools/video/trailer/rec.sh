#!/bin/bash
# rec.sh LISTFILE : name|frames|scene|args
D=${TRAILER:-/tmp/starward/trailer}; mkdir -p "$D/raw"; . "$(cd "$(dirname "$0")/../../.." && pwd)/tools/dev/env.sh"
one(){ IFS='|' read -r n f sc a <<< "$1"; s=$(date +%s); [ -z "$sc" ] && sc=res://src/scenes/Main.tscn
 XDG_DATA_HOME=$D/xdg/$n timeout 1500 xvfb-run -a -s "-screen 0 1920x1080x24" "$G" --path "$ROOT" --resolution 1920x1080 --write-movie $D/raw/$n.avi --fixed-fps 30 --quit-after $f $sc -- $a > $D/raw/$n.log 2>&1
 echo "$n $(( $(date +%s)-s ))s $(ffprobe -v error -show_entries format=duration -of csv=p=0 $D/raw/$n.avi) errs=$(grep -c 'SCRIPT ERROR' $D/raw/$n.log)"; }
export -f one; export D G ROOT; xargs -d '\n' -P 4 -I{} bash -c 'one "$1"' _ {} < "$1"
