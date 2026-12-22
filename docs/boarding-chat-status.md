# Boarding chat: status for the next chat (22 December 2026)

This chat built the boarding fights in 3D (HD-2D look), the round station and the 3D Personnel room.
Everything is pushed. `claude/round-station` (head 766507d or later) holds all of it and has been merged
into `claude/continue-build`. `claude/boarding-hd2d` is older and fully merged too.

Owner rules that shaped the work: UK English; tiers are Support / Core / Stretch; maths happens inside
the scene, never as a quiz; textured models only (no flat-colour props); tap-to-walk is the main touch
control; small commits, pushed; no pull requests; ask before installing anything; say what was not tested.
The APK and web build can only be made on the owner's PC.

## What was built

### 1. Boarding and close combat (HD-2D)
- **Ship interiors** (`src/sim/ShipLayout.gd`): full-size decks per race (PLANs), grid codes on every
  tile, an armoured core amidships, heavy bulkheads, sealable spine sections, hatches, crawlways, keycard
  and code locks (`verify()` checks a layout is winnable), and a hangar that the lander fits inside.
- **The fight** (`src/scenes/CloseCombat.gd`, `src/sim/StrikeClock.gd`, `src/sim/Strikes.gd`):
  - movement with acceleration, walk and run, turn-then-go;
  - no stacking (tile slots, separation, door queues, downed bodies as obstacles);
  - readable 1-on-1 melee with a 0.3 s telegraph;
  - an enemy captain who flees to an escape pod;
  - move-order lines that follow the route (they no longer aim through walls).
- **The 3D view** (`src/render/CombatView3D.gd`):
  - EnvKit rooms and RuinStone (calm/low/chunk kits, clean floors with race paint);
  - cutaway walls and fog of war;
  - Fig3D figures (`src/render/Fig3D.gd`, `src/render/Fighter3D.gd`) with crew GLBs; enemies use their
    faction's look, a red ring under each and a faction glow;
  - LockPanel for code locks.
- **Ruins** (`src/scenes/RuinExplore.gd`, `src/sim/RuinGen.gd`, `src/sim/SpaceDungeon.gd`): SpaceDungeon
  floors, ruin art, dark lighting, coolant rain, the same StrikeClock melee.

### 2. The round station (`src/scenes/StationRing3D.gd`, drawn by `src/scenes/StarportDeck.gd`)
- **The ring:**
  - a walkable 3D ring round a glass atrium with Earth below (PlanetShade sprite);
  - painted STATION floor, walls and trim, warm lamp pools and a rail glow;
  - camera behind and above the captain (captain about 90 px tall at 1280×720), a 3.5 s arrival intro
    from the top view, and a lean-in when the captain stops at a door;
  - officers stand beside their door and turn to face the captain; three idle walkers.
- **The seven doors**, each a short textured corridor that opens a scene that already exists:

  | Door | Opens |
  |---|---|
  | OPERATIONS | Ops panel, with a "Comms console" button (`Main._toggle_comms`) |
  | PERSONNEL | Personnel screen, and from it Recruit |
  | SHIP & TV YARD | `Hangar.gd` at once; leaving it lands on the yard counter (repairs, ransom, new hulls) |
  | TRADE DEPOT | `Depot.gd` |
  | FOUNDRY | `Depot.gd` on the refinery tab |
  | AIRLOCK | the launch panel (Sol / star map) |
  | CREW QUARTERS | the memorial list |

  The quarters corridor ends in a brass memorial wall: one lit plate per fallen crew member, "IN MEMORY"
  above. The quarters panel shows `assets/colonies/memorial.png` once that file exists.
- **Touch:** `touch_controls()` returns one BACK button. Taps arrive as mouse clicks
  (tap the floor to walk, tap a door to enter).
- **Default captain name:** "Ada Rowe". Old saves that say "Captain" or have no name are migrated
  (`ShipState.gd`, `CrewCreate.gd`).
- **Music:** slot `station_hub` (falls back to the port mood until the track exists).

### 3. CrewRoom3D (`src/scenes/CrewRoom3D.gd`)
- A small Personnel office from `EnvKit.build_grid(..., "station", ...)`. Lights only, no lamp meshes
  (the kit lamp housing is flat colour).
- **CrewCreate:**
  - the six stand in a line; the picked one steps into a near-white spot and turns three-quarters to
    the camera;
  - race and sex swap the GLB; Random crew swaps them in turn;
  - post tags over heads, "POST · Name" under the face chips;
  - click or tap a figure or a chip.
- **Recruit:**
  - an orthographic band above the cards, each applicant over their own card, behind a counter;
  - the spot follows the selected card; a hire walks across the room and out of the door.
- `CrewRoom3D.model_path()` always keeps a person's own race: own GLB, then the same race in another
  sex, then that race's enemy GLBs, then the mannequin. Never a human for an alien.

## Tests (run after `godot --headless --path . --import`)

| Command | Passes |
|---|---|
| `godot --headless --path . -s tests/run_tests.gd` | 547 |
| `godot --headless --path . res://tests/test_boarding.tscn` | 109 |
| `godot --headless --path . res://tests/test_ruins.tscn` | 91 |
| `godot --headless --path . res://tests/test_station_ring.tscn` | 22 |
| `godot --headless --path . res://tests/test_crew_room.tscn` | 11 (includes real InputEventScreenTouch taps) |
| `godot --headless --path . res://tests/test_touch.tscn` | 59 (build chat's) |
| `godot --headless --path . -s tests/test_envkit.gd` | 865 |
| `godot --headless --path . -s tests/test_fighter3d.gd` | 80 |
| `godot --headless --path . -s tests/test_ship_layout.gd` | 43 |
| `godot --headless --path . -- --smoke` | 0 SCRIPT ERROR expected |

Headless runs print `Parameter "m" is null` from the dummy renderer; that is harmless.

## Demo flags (after `--` on the command line)

Recording:
```
VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1280x720 \
  --write-movie out/f.png --fixed-fps 15 --quit-after N -- <flags>
```

**Station:**
- `--stationdemo` tours every door (prints `DEMO door <id> frame N`).
- `--nointro` skips the arrival shot.
- `--stationtop` gives a debug top view; `--stationdebug` prints triangles and draw calls;
  `--peekdebug` prints the lean-in state.
- `--portdemo` is the old route, shared with the station.
- `--door=<id>` opens a door at start (e.g. `--door=recruit --recruitdemo`).

**Crew:**
- `--createdemo` runs the CrewCreate tour.
- `--recruitdemo` runs a Recruit tour with a hire; use it with `--door=recruit`.
- `--crewdemo` opens Personnel and the Outfitter.

**Boarding** (`tests/demo_boarding.tscn`):
- `--board`, `--boardone`, `--boardtest`;
- `--contact=`, `--defend`, `--casualty`, `--duel`, `--siege`, `--perf`, `--locks`, `--corebreach`,
  `--hangar`, `--via=<room>`;
- `--forgeshot`, `--bridgeshot` (fixed views for before/after stills); `--focus=` in CloseCombat.

**Ruins:**
- `--ruindemo`, `--ruintest`;
- `--ruinkind=forebear|federation`, `--ruinworld=`, `--ruintheme=`, `--ruinrooms=`, `--ruindeep`;
- `--shipinterior=`, `--races`.

**Touch:** `--touch`, plus `--touchdpi=1.75` (about a Pixel 7 at 1280×720) or 2.625 (as in the tests).

**Other:** `--depotdemo`, `--depottab=refinery|workshop`, `--hangardemo=ship|lander|rover`,
`--lockdemo=`.

## Stills and clips
- `docs/station/`: overview, walking-the-ring, `door-<id>` and `opens-<id>` for all seven doors,
  phone-640x360-touch.png, station-tour-1x.mp4.
- `docs/crewroom/`: crewcreate-captain, crewcreate-picked, crewcreate-phone-640x360-touch,
  recruit-applicants, recruit-hire-walks-out, and two 1× clips.
- `docs/boarding-*.mp4/.png`: the boarding work, round by round.

## Open ideas (not started)
- **Recruit** (look 6.5): the hire toast can cover the walk-out (move it or delay it). The counter barely
  reads in the orthographic band.
- **Station:** a real `station_hub` music track; a Gemini painting of the station for the Title/Intro;
  something worth seeing in the corridors, kept to textured models only.
- **Models:** some race/sex/post GLBs are missing; `model_path()` hides it with same-race fallbacks, but
  every combination would be better. More heads per race would let the 3D figure match the chosen face.
- **Boarding:** pinch zoom and two-finger pan (build chat's touch stage 2), more race PLANs, enemy outfits
  painted per faction (now a tint).
- **Not tested anywhere by this chat:**
  - web build, APK and real touch on a device;
  - phone frame rate with the station ring and CrewRoom3D SubViewports;
  - the guide card over CrewCreate with touch (the build chat's fix covers it).
