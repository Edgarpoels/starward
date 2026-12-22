# Flight chat — status for the 25 December reset

Written 22 December 2026 by the flight / landing session. UK English. Tiers are Support / Core / Stretch.
House rules this chat works to: maths happens inside the scene (never a quiz); every planet uses
`planet.gdshader` via `PlanetShade.gd`; small commits on our own branch, pushed; no pull requests;
the APK and web build are only made on the owner's PC, so every report says what could not be tested.

## What this chat owns

- **Flight in Sol and beyond** — `SpaceFlight.gd`: patched-conic gravity (a = GM ÷ r²), orbits, gas giants
  orbitable, the orbit-insertion cut-in (`OrbitInsertion.gd`).
- **Orbit and survey** — `OrbitalScan.gd`: analyse / scan / map layers (minerals, BIOMES, CONTOURS, FLOW),
  cloud life on gas giants and Venus, entry planning, and the **descent game** (lander).
- **Landing** — the descent in `OrbitalScan.gd`: radar, gold LANDING PAD marker, coloured readout,
  BURN NOW (Support), first-time guide card, CRASH card with RETRY / ROVER / TOW (lander-fix branch).
- **Launch and docking** — `LaunchSequence.gd` (explicit-guidance ascent, docking cut-in).
- **The rover surface and mining** — `RoverSurface.gd`, `SurfaceEvents.gd`, `SurfaceLife.gd`, `FieldGuide.gd`:
  grip-limited driving (μ m g), drilling (power ÷ MJ/t), scanner classes 1–5, drill classes, temperaments,
  food webs (10% rule), ruins hand-off, artefacts (`artefact_sites`, `force_artefact` for quests).
- **Ground, biomes and plants** — `src/sim/Terrain.gd` (landforms, Whittaker biomes, flow paths, placers,
  evaporites, `ground_layers`), `src/render/ground.gdshader` (20 ground textures, water, rivers, Io's lava lake),
  `src/sim/Ecology.gd`, `src/sim/Sizes.gd` (one size table: ship 48 m, lander 14 m, rover 3.6 m).
- **Twin engines in space fights** — `src/sim/TwinEngine.gd` and the twin-engine parts of `Encounter.gd`
  (claude/twin-engines; `Encounter.gd` itself belongs to the depot chat, edited for this job by request).

## Branches and heads (22 Dec)

| Branch | Head | What |
|---|---|---|
| `claude/flight-landing` | `ddb7809` | all surface, orbit, flight, textures, plants, lander pod sprites, artefact API |
| `claude/twin-engines` | `fda329d` | twin main engines + side pods (RCS), cones, ENGINES card (from continue-build `cb54e67`) |
| `claude/lander-fix` | see `git log` | crash card, RETRY, pad marker, readout colours, BURN NOW, guide; Mars/Titan checks (from continue-build `f022a9e`) |

## Files

Scenes: `src/scenes/SpaceFlight.gd`, `OrbitalScan.gd`, `OrbitInsertion.gd`, `LaunchSequence.gd`,
`RoverSurface.gd`, `SurfaceEvents.gd`, `SurfaceLife.gd`, `FieldGuide.gd`; small demo flags in `Main.gd`.
Sim: `src/sim/Terrain.gd`, `Ecology.gd`, `Sizes.gd`, `TwinEngine.gd` (twin-engines branch).
Render: `src/render/ground.gdshader`.
Data: `src/data/life.json` (28 species, all painted), `src/data/engine_pods.json` (twin-engines branch).
Tools: `tools/surface/plant_atlas.py` (80 plant sprites → one atlas, magenta spill removed),
`tools/surface/render_lander.gd` (lander pod sprites from `HangarModels.build_lander`; `--side`),
`tools/combat/engine_pods.py` (main and side engine pods per ship sprite; twin-engines branch).
Assets made here: `assets/life/plants_atlas.png`, `assets/surface/lander_pod.png`, `lander_pod_side.png`.

## Tests (counts on 22 Dec)

| Suite | How | Count |
|---|---|---|
| `tests/run_tests.gd` | `godot --headless --path . --script tests/run_tests.gd` | 547/547 on continue-build and lander-fix; 567/567 on twin-engines (20 twin-engine / side-pod checks) |
| `tests/test_lander.tscn` | `godot --headless --path . --fixed-fps 30 res://tests/test_lander.tscn` | 31/31 (guide, touch hold, crash card, RETRY by touch, tiers, soft landing → rover, tow, Mars) |
| `tests/test_artefacts.tscn` | `godot --headless --path . res://tests/test_artefacts.tscn` | 11/11 |
| `tests/test_fight_flow.tscn` | `--fixed-fps 30 res://tests/test_fight_flow.tscn -- --boardtest` | 12/12 (still-time 0.02–0.28%, limit 2%) |
| `tests/test_specials.tscn` | `--fixed-fps 30 res://tests/test_specials.tscn -- --boardtest` | 42/42 |
| `tests/test_touch.tscn` | `res://tests/test_touch.tscn -- --touchdpi=2.625` | 66/70 — the 4 long-press fails also fail on untouched continue-build (not ours) |
| `tests/test_touch_sweep.tscn` | `--fixed-fps 30 res://tests/test_touch_sweep.tscn` | 34/34 |
| smoke | `godot --headless --path . -- --smoke` | 0 script errors, SMOKE_DONE |
| autoplay | `godot --headless --path . -- --autoplay` | reaches the breakthrough ending (day ~208), flagship won in ~14 s |

A fresh checkout needs `godot --headless --path . --import` before any test. Recordings:
`xvfb-run -a godot --path . --write-movie out/f.png --fixed-fps 30 --quit-after N -- <flags>`, then ffmpeg.

## Demo flags

Flight / orbit / landing (`SpaceFlight.gd`, `OrbitalScan.gd`, `Main.gd`):
- `--mapdemo`, `--orbitdemo`, `--flyby`, `--at=<body>` — flight and orbit recordings.
- `--surfdemo` (orbit → entry → descent → rover), with `--body=<id>`, `--mars`, `--quickland` (skip the survey),
  `--crashdemo` (first descent crashes, the CRASH card shows, RETRY, then a soft landing), `--tier=support|core|stretch`.
- `--biomes`, `--geomap`, `--classtable`, `--scanner=N` — survey layers and scanner classes.
- `--noguide` — skip the first-time landing guide; `--aptrace` — print the descent autopilot.

Rover surface (`RoverSurface.gd`, `Main.gd`):
- `--roverdemo` with `--body=<id>`, `--findsite=<landform>` (shore, valley, volcano…), `--findbiome=<biome>`.
- `--tricks` (quake, storm, vents), `--minedemo`, `--drill=N`, `--scanner=N`, `--launchdemo`, `--enterruins`,
  `--fieldguide`, `--meet=<species>`, `--temper`, `--texpan` (camera sweeps the site: ground textures),
  `--plantcount` (plants drawn, `_draw` time and draw calls per frame — the phone budget), `--aptrace`.

Space fights (twin-engines branch, `Encounter.gd`):
- `--practicetime=<contact>` (Battle Practice flown by the test pilot), `--handlingdemo=…`, `--chasedemo=…`.
- `--trackme` — our ship's screen position, engine split and side pods each frame (for close-up clips).
- `--rangelog` — range, aim error, speed and thrust each frame (pilot balance).

## Open ideas

- **vaurak_middle pilot tuning**: the test pilot often runs out the 240 s clock against it on both builds
  (base and twin engines), keeping its range at about 240 m. A pilot tuning job, not an engine one.
- **Twin-engine balance**: fights flown by the test pilot run about 39% longer than base but are safer
  (more hull left). Accepted for now; the owner decides at merge.
- **Vanguard pods** (main ±0.27/+0.47, side ±0.43/+0.18) were set by eye; check them on screen in a fight.
- **Titan descent backdrop** shows a black sky and Moon-like horizon art — the descent backdrop is not per world.
- **Wet-world river valleys** don't occur (low ground is under the sea), so Earth's rivers only show in deltas.
- **Plant shadows** are baked into the atlas (one texture, one batch); if a phone still struggles, cull
  low plants beyond the view first.
- **Export size**: the 80 single plant PNGs in `assets/life/plants/` are no longer loaded at run time but still
  ship unless the export preset excludes them (owner's call).

## Not tested (anywhere in this chat's work)

- A real phone: touch feel (BURN held with a thumb, stick split), frame rate on dense jungle sites and in fights,
  how the exhaust cones and cards read at phone size.
- The web build and the APK (made only on the owner's PC).
- A human player at Stretch (looser twin-engine turning, the CRASH card's v² = u² + 2as line).
- The Vanguard's engine and side-pod flames on screen in a fight.
