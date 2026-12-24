#!/bin/bash
# Every test suite, side by side, each with its own user:// folder. About 2.5 minutes on 4 cores, so
# run it in the background:  nohup tools/dev/suites.sh > /tmp/starward/suites.out 2>&1 &
# Good = 28 lines, each "fails=0 script-errors=0" (smoke has no RESULT). Logs: /tmp/starward/s_<name>.log
. "$(dirname "$0")/env.sh"
cd "$ROOT" || exit 1
run() {
  n=$1; shift; mkdir -p "$OUT/xdg/$n"
  XDG_DATA_HOME="$OUT/xdg/$n" timeout 1500 "$G" --headless --path . "$@" > "$OUT/s_$n.log" 2>&1
  echo "$n: $(grep RESULT "$OUT/s_$n.log" | tail -1) script-errors=$(grep -c 'SCRIPT ERROR' "$OUT/s_$n.log") $(grep ^FAIL "$OUT/s_$n.log" | head -4)"
}
export -f run; export OUT G
{ for t in run_tests test_hangar test_ship_layout test_fighter3d test_envkit test_space_dungeon; do echo "$t --script tests/$t.gd"; done
  for t in test_fight_flow test_boarding test_ruins test_specials test_ally_quests test_artefacts test_touch test_station_ring test_crew_room \
    test_minds test_trip_save test_warp_station test_pluto_route test_fight_sound test_lander test_flight test_market test_guns test_chemistry; do echo "$t --fixed-fps 30 res://tests/$t.tscn -- --boardtest"; done
  # these two run without a flag: any flag switches the tutorial off
  for t in test_newplayer_touch test_touch_sweep; do echo "$t --fixed-fps 30 res://tests/$t.tscn"; done
  echo "smoke --quit-after 400 -- --smoke"; } | xargs -P $(( $(nproc) > 2 ? $(nproc) - 1 : 2 )) -I{} bash -c 'run {}'
