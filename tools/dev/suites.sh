#!/bin/bash
# Every test suite, three at a time (Linux, no screen needed; about 6 minutes on 4 cores).
#   GODOT=/path/to/godot tools/dev/suites.sh [name-filter]      logs in $OUT/logs
cd "$(dirname "$0")/../.." || exit 1
export GODOT=${GODOT:-$(command -v godot || echo /opt/godot/Godot_v4.3-stable_linux.x86_64)} OUT=${OUT:-/tmp/starward-dev}; mkdir -p "$OUT/logs"
one(){ n=$1; shift; mkdir -p "$OUT/home/$n"; HOME="$OUT/home/$n" timeout 540 "$GODOT" --headless --path . "$@" >"$OUT/logs/$n.log" 2>&1; echo "$n exit=$? err=$(grep -c 'SCRIPT ERROR' "$OUT/logs/$n.log") $(grep -h 'RESULT\|SMOKE_DONE' "$OUT/logs/$n.log" | tail -1) $(grep -h '^FAIL' "$OUT/logs/$n.log" | head -5)"; }
export -f one
{ for t in tests/run_tests.gd tests/test_*.gd; do
	n=$(basename "$t" .gd)
	if [ -f "tests/$n.tscn" ]; then
		case $n in
			test_boarding|test_fight_flow|test_specials|test_ally_quests|test_artefacts|test_touch) echo "one $n --fixed-fps 30 res://tests/$n.tscn -- --boardtest";;
			test_ruins) echo "one $n --fixed-fps 30 res://tests/$n.tscn -- --ruintest";;
			test_station_ring|test_crew_room) echo "one $n res://tests/$n.tscn";;
			*) echo "one $n --fixed-fps 30 res://tests/$n.tscn";;
		esac
	else echo "one $n --script $t"; fi
done; echo "one smoke -- --smoke"; } | grep -- "${1:-.}" | xargs -P3 -I{} bash -c '{}'
