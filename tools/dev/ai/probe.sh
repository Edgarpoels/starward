#!/bin/bash
# Seeded boarding fights with the behaviour numbers: attack and defend, three foes each, at most three at a time (about a minute).
#   tools/dev/ai/probe.sh [fights each] [tier] [more flags, e.g. --trace --seed=5]     FOES="a b" and ROOT_AT=<other checkout> change the rest
. "$(dirname "$0")/../env.sh"
ROOT=${ROOT_AT:-$ROOT}; n=${1:-3}; tier=${2:-core}; shift 2; export ROOT G OUT n tier
one() { d="$OUT/xdg/p$1$2$tier$$"; mkdir -p "$d"; side=$1; foe=$2; shift 2
  XDG_DATA_HOME="$d" timeout 600 "$G" --headless --path "$ROOT" --fixed-fps 30 res://tools/dev/ai/ai_probe.tscn -- --boardtest --side=$side --foe=$foe --n=$n --tier=$tier "$@" 2>&1 \
  | grep -E "^FIGHT|^SUM|^  |SCRIPT ERROR|\.gd:" | grep -v "^ *at: [^_]*core/" | sed "s/^SUM/SUM $foe/"; }
export -f one
for f in ${FOES:-vaurak_early krellid_early sylvari_early}; do for s in attack defend; do echo "$s $f${*:+ $*}"; done; done | xargs -P3 -L1 bash -c 'one "$@"' _
