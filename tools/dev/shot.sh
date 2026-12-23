#!/bin/bash
# Record a demo without a screen and pull still pictures out of it (needs xvfb-run and ffmpeg).
#   tools/dev/shot.sh NAME FRAMES "GAME FLAGS" "t1,t2,..." [res://scene.tscn]      into $OUT/shots
#   tools/dev/shot.sh ring 60 "--nointro --ringang=47" 0.5,1.5
#   tools/dev/shot.sh walk 60 "--gun=rifle_t4 --armour=armour_3" 1 res://tests/demo_walk.tscn
cd "$(dirname "$0")/../.." || exit 1
GODOT=${GODOT:-$(command -v godot || echo /opt/godot/Godot_v4.3-stable_linux.x86_64)}; OUT=${OUT:-/tmp/starward-dev}
n=$1; mkdir -p "$OUT/shots" "$OUT/home/$n"; export HOME="$OUT/home/$n" LP_NUM_THREADS=2
timeout 560 xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path . --rendering-driver opengl3 --write-movie "$OUT/shots/$n.avi" --fixed-fps 30 --quit-after "$2" $5 -- $3 >"$OUT/shots/$n.log" 2>&1
for t in ${4//,/ }; do ffmpeg -loglevel error -y -ss "$t" -i "$OUT/shots/$n.avi" -frames:v 1 "$OUT/shots/${n}_$t.png"; done
echo "$n script errors: $(grep -c 'SCRIPT ERROR' "$OUT/shots/$n.log")"
