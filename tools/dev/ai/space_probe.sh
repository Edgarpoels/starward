#!/bin/bash
# Practice fights flown by the test pilot: how they end, how long they last, hull left. Two at a time per core pair.
#   tools/dev/ai/space_probe.sh [runs each] ["contacts"] [extra flags, e.g. --ally]     ROOT_AT=<other checkout>
. "$(dirname "$0")/../env.sh"
ROOT=${ROOT_AT:-$ROOT}; n=${1:-4}; list=${2:-raiders vaurak_breacher krellid_early sylvari_middle}; x=$3; export ROOT G OUT x
one() { d="$OUT/xdg/s$1$2$$"; mkdir -p "$d"; XDG_DATA_HOME="$d" timeout 100 "$G" --headless --path "$ROOT" --fixed-fps 30 -- --practicetime=$1 $x 2>&1 \
  | grep -E "^AUTO encounter|SCRIPT ERROR" | sed -E 's/first shot.*: (.*)  hull/ hull/'; }
export -f one
for c in $list; do for i in $(seq $n); do echo "$c $i"; done; done | xargs -P4 -L1 bash -c 'one "$@"' _ | sort
