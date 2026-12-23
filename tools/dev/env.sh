# shared by the scripts here: where the project, Godot and the output folder are
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
G="${GODOT:-/opt/godot/Godot_v4.3-stable_linux.x86_64}"
[ -x "$G" ] || G="$HOME/godot/Godot_v4.3-stable_linux.x86_64"
OUT="${OUT:-/tmp/starward}"          # logs, stills, clips; never in the repo
mkdir -p "$OUT/xdg"
