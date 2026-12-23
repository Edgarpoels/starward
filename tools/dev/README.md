# Dev helpers (from the twin-engines, lander and Sol-moons work)

Need `godot` (4.3) on PATH. Results go to `$OUT` (default `/tmp/starward_runs`).

- `runall.sh <repo dir> <tag>`: import, then every test suite, smoke and autoplay; logs in `$OUT/res_<tag>/`.
- `fight_balance.sh <repo dir> <tag> [enemy]`: four autopilot practice fights (default `vaurak_breacher`); one "result after N s hull H" line each, in `$OUT/br_<tag>.txt`. Run on base and branch to compare fight length.
- `follow_crop.py <frames dir> <out dir> <track log>`: crops a 1280×720 movie to a 960×540 camera that follows the player, using the `ME` lines that Encounter's `--trackme` flag prints (that flag is on claude/twin-engines). Needs Pillow.
