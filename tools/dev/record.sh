#!/bin/bash
# record.sh still|clip <name> <frames> [game flags]  (30 frames a second)
#   still  ->  /tmp/starward/<name>.png, the last frame        clip  ->  /tmp/starward/<name>.mp4
#   tools/dev/record.sh still deck 200 --stationdemo           phone size: add --touch --touchdpi=1.75
. "$(dirname "$0")/env.sh"
kind=$1; n=$2; f=$3; shift 3; mkdir -p "$OUT/xdg/$n"
XDG_DATA_HOME="$OUT/xdg/$n" timeout 1500 xvfb-run -a -s "-screen 0 1280x720x24" "$G" --path "$ROOT" --resolution 1280x720 --write-movie "$OUT/$n.avi" \
  --fixed-fps 30 --quit-after "$f" res://src/scenes/Main.tscn -- "$@" > "$OUT/$n.log" 2>&1
if [ "$kind" = still ]; then
  ffmpeg -y -loglevel error -sseof -0.1 -i "$OUT/$n.avi" -frames:v 1 -update 1 "$OUT/$n.png"
else
  ffmpeg -y -loglevel error -i "$OUT/$n.avi" -c:v libx264 -pix_fmt yuv420p -crf 23 -c:a aac "$OUT/$n.mp4"
fi
echo "$OUT/$n  script errors: $(grep -c 'SCRIPT ERROR' "$OUT/$n.log")"
