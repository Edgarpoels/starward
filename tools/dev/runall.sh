#!/bin/bash
# usage: runall.sh <dir> <tag>
OUT=${OUT:-/tmp/starward_runs}
cd "$1"
O=$OUT/res_$2
mkdir -p $O
timeout 300 godot --headless --path . --import > /dev/null 2>&1
timeout 300 godot --headless --path . --script tests/run_tests.gd > $O/run_tests.log 2>&1
timeout 900 godot --headless --path . --fixed-fps 30 res://tests/test_fight_flow.tscn -- --boardtest > $O/fight_flow.log 2>&1
timeout 600 godot --headless --path . --fixed-fps 30 res://tests/test_specials.tscn -- --boardtest > $O/specials.log 2>&1
timeout 300 godot --headless --path . res://tests/test_touch.tscn -- --touchdpi=2.625 > $O/touch.log 2>&1
timeout 400 godot --headless --path . -- --smoke > $O/smoke.log 2>&1
timeout 3000 godot --headless --path . -- --autoplay > $O/autoplay.log 2>&1
echo DONE > $O/done
