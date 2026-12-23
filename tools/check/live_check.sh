#!/bin/bash
# Look at the published game in a phone-sized browser, with real touches. Needs node with playwright, python3, curl.
#   tools/check/live_check.sh                                   title, crew, starport, airlock door (~100 s)
#   tools/check/live_check.sh mars "--roverdemo --body=mars"    any demo flags: three stills, 8 s apart
# The live files are downloaded first and served from this machine, because loading the site directly through the
# cloud machine's proxy can take minutes. Frame rates here mean nothing (no graphics card).
HERE="$(cd "$(dirname "$0")" && pwd)"; OUT="${OUT:-$(mktemp -d)}"; L="$OUT/live"; mkdir -p "$L"
B="${SITE:-https://edgarpoels.github.io/starward}"; PORT="${PORT:-8911}"
for f in index.html index.js index.audio.worklet.js index.png index.icon.png index.apple-touch-icon.png index.wasm index.pck; do
  [ -s "$L/$f" ] || curl -s --max-time 120 -r 0-400000000 -o "$L/$f" "$B/$f?p=$RANDOM" & done; wait
for f in index.pck index.wasm; do
  want=$(grep -o "\"$f\":[0-9]*" "$L/index.html" | cut -d: -f2); got=$(stat -c %s "$L/$f")
  [ "$want" = "$got" ] || { echo "$f is $got bytes, the page says $want: publishing not finished, or a cut download"; exit 1; }; done
curl -sI "$B/index.pck" | grep -i last-modified
page=index.html
if [ -n "$2" ]; then
  args='"--"'; for a in $2 --touch; do args="$args,\"$a\""; done
  sed "s/\"args\":\[\]/\"args\":[$args]/" "$L/index.html" > "$L/demo.html"; page=demo.html; fi
(cd "$L" && exec python3 -I -m http.server "$PORT" >/dev/null 2>&1) & srv=$!
trap 'kill $srv 2>/dev/null' EXIT; sleep 1
node "$HERE/live_check.js" "http://127.0.0.1:$PORT/$page" "$OUT" "${1:-start}"; echo "stills: $OUT"
