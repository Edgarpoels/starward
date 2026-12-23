#!/bin/bash
OUT=${OUT:-/tmp/starward_runs}; mkdir -p $OUT
cd "$1"
for i in 1 2 3 4; do timeout 300 godot --headless --path . --fixed-fps 30 -- --practicetime=${3:-vaurak_breacher} 2>&1 | grep -E '^AUTO encounter' | sed -E 's/.*encounter [a-z_]+ ([a-z]+)( after [0-9]+ s).*(hull -?[0-9]+)$/\1\2 \3/'; done > $OUT/br_$2.txt
