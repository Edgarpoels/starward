#!/bin/bash
# A fresh cloud chat: gets Godot 4.3 (the project's engine) if it is missing, then imports the project.
# Import takes about a minute the first time. Needs github.com.
. "$(dirname "$0")/env.sh"
if [ ! -x "$G" ]; then
  mkdir -p "$HOME/godot"
  curl -sSL -o "$OUT/godot.zip" https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip && unzip -qo "$OUT/godot.zip" -d "$HOME/godot"
  G="$HOME/godot/Godot_v4.3-stable_linux.x86_64"
fi
"$G" --version || exit 1
timeout 600 "$G" --headless --path "$ROOT" --import > "$OUT/import.log" 2>&1
echo "import done, script errors: $(grep -c 'SCRIPT ERROR\|Parse Error' "$OUT/import.log")"
for t in xvfb-run ffmpeg convert; do command -v $t > /dev/null || echo "missing $t (needed for stills or clips only)"; done
