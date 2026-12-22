#!/usr/bin/env bash
# Record the gameplay montage clips with Godot's movie writer (1280x720, 30 fps, game audio),
# then join them with title cards: tools/video/assemble_montage.py.
#   tools/record_montage.sh OUTDIR [clip names...]      (default: every clip in tools/video/montage_clips.txt)
# Run `godot --headless --path . --import` first, or new models are invisible.
set -u
GODOT=${GODOT:-/opt/godot/Godot_v4.3-stable_linux.x86_64}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:?usage: record_montage.sh OUTDIR [names...]}
shift
mkdir -p "$OUT"
JOBS=${JOBS:-2}
want=" $* "
while IFS="|" read -r name frames scene args; do
  [ -z "$name" ] && continue
  if [ -n "$*" ] && [[ "$want" != *" $name "* ]]; then continue; fi
  while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do sleep 2; done
  (
    cd "$ROOT"
    # shellcheck disable=SC2086
    VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json timeout 1800 xvfb-run -a -s "-screen 0 1280x720x24" \
      "$GODOT" --path . --rendering-driver opengl3 --write-movie "$OUT/$name.avi" --fixed-fps 30 \
      --quit-after "$frames" $scene -- $args > "$OUT/$name.log" 2>&1
    echo "recorded $name: $(ffprobe -v error -select_streams v -show_entries stream=nb_frames -of csv=p=0 "$OUT/$name.avi") frames"
  ) &
done < <(grep -v "^#" "$ROOT/tools/video/montage_clips.txt")
wait
