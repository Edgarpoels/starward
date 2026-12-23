#!/bin/bash
# Every test suite, three at a time (about 8 minutes on 4 cores). Run from anywhere in the repo:
#   tools/check/run_suites.sh            all of them
#   tools/check/run_suites.sh unit trip  only those named in tools/check/suites.txt
# GODOT=/path/to/godot and OUT=/some/folder change the defaults. Each suite has its own save folder.
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
export ROOT GODOT="${GODOT:-/opt/godot/Godot_v4.3-stable_linux.x86_64}" OUT="${OUT:-$(mktemp -d)}"
if [ "$1" = "--one" ]; then
  shift; n=$1; shift
  case $n in *-support) export AUD_TIER=SUPPORT;; *-core) export AUD_TIER=CORE;; *-stretch) export AUD_TIER=STRETCH;; esac
  export XDG_DATA_HOME="$OUT/home-$n"; mkdir -p "$XDG_DATA_HOME"; s=$(date +%s)
  timeout 1500 "$GODOT" --headless --path "$ROOT" "$@" > "$OUT/$n.log" 2>&1; rc=$?
  err=$(grep -c "SCRIPT ERROR" "$OUT/$n.log")
  last=$(grep -E "RESULT|SMOKE_DONE|AUTO ENDING|[0-9]+/[0-9]+" "$OUT/$n.log" | tail -1 | cut -c1-110)
  ok=ok; { [ $rc -ne 0 ] || [ "$err" -ne 0 ] || [ -z "$last" ]; } && ok=FAIL
  echo "$ok $n rc=$rc $(( $(date +%s)-s ))s script_errors=$err :: $last" | tee -a "$OUT/results.txt"; exit 0
fi
echo "logs: $OUT"
"$GODOT" --headless --path "$ROOT" --import > "$OUT/import.log" 2>&1
grep -q "SCRIPT ERROR\|Parse Error" "$OUT/import.log" && { echo "IMPORT FAILED: see $OUT/import.log"; exit 1; }
if [ $# -gt 0 ]; then for n in "$@"; do grep "^$n " "$HERE/suites.txt" || echo "no suite called $n" >&2; done; else cat "$HERE/suites.txt"; fi > "$OUT/list.txt"
xargs -P3 -L1 "$HERE/run_suites.sh" --one < "$OUT/list.txt"
want=$(wc -l < "$OUT/list.txt"); good=$(grep -c "^ok " "$OUT/results.txt"); echo "$good of $want suites ok"; [ "$want" = "$good" ]
