# Starward: where things stand

Handover for a new chat. Written 23 December 2026 by the build chat. **Read this first, then `CLAUDE.md`.**
Older plans and notes in `docs/` are history; where they disagree with this page, this page wins.

## In one minute
- Starward is a space STEM game by DNEP Education, made in Godot 4.3. It plays in the browser:
  <https://edgarpoels.github.io/starward/>
- Work branch: `claude/continue-build`. It holds everything. `master` is the live site.
- Live now: master `8e7ddb0` = `claude/depot-comms` `a31d2cd`.
- Ready but **not live**: the smaller download (new art stored as lossy pictures, about 8 MB less) and these notes.
  Publish only when the owner says so.
- The owner is not a programmer: short, plain answers in UK English, one question at a time, pictures or a short clip
  of anything visual.

## Start here (a fresh cloud chat)
```
git fetch origin && git checkout claude/continue-build
tools/dev/setup.sh                                                  # Godot if missing, then import (about a minute)
nohup tools/dev/suites.sh > /tmp/starward/suites.out 2>&1 &         # every suite, about 2.5 to 5 minutes
```
Good = 23 lines, each `fails=0 script-errors=0` (smoke prints no RESULT). Last full run, 23 December: all passed.

| Need | Command |
|---|---|
| A picture of a scene | `tools/dev/record.sh still <name> <frames> [flags]`; phone size: `--touch --touchdpi=1.75` |
| A clip | `tools/dev/record.sh clip <name> <frames> [flags]` |
| A whole career on autopilot | `godot --headless --path . -- --autoplay` (long: run it in the background) |
| Web download size | `tools/dev/pcksize.py` |
| Fight length, before and after | `tools/dev/fight_balance.sh` (see `tools/dev/README.md`) |

Demo flags: `--stationdemo --createdemo --recruitdemo --surfdemo --roverdemo --drivedemo --minedemo --ruindemo
--warpcoredemo --fightdemo --body=<world> --tier=support|core|stretch --noguide`.

After every merge: import, then every suite. Any flag turns the tutorial off, so tutorial tests run without one.

## Publishing
1. The owner says yes to this version. Every suite passes, and a full autoplay career finishes.
2. Push the branch's files to `master` as one commit called "Publish <branch> <hash>: what is new". Never merge the
   other way, and never drop what is live: the new version must contain the last published head.
3. GitHub Actions (`.github/workflows/publish.yml`) runs the unit tests, builds the web version and publishes it.
4. Open the live site in a browser at phone size and check it. Then tell the owner what was not checked.

The Android app and the PC version are built only on the owner's PC.

## What is in the game (all merged)
| Part | Main files | Test |
|---|---|---|
| Title, crew creation and recruiting in a 3D room | `CrewCreate`, `Recruit`, `CrewRoom3D` | `test_crew_room` |
| Round starport, seven doors | `StarportDeck`, `StationRing3D` | `test_station_ring` |
| Hangar, Trade Depot, Foundry | `Hangar`, `Depot` | `test_hangar` |
| Armoury: 15 weapon families, armour, loot with abilities | `Armoury`, `LootCard`, `Gear`, `data/gear.json` | `run_tests` |
| Flying in Sol, star map | `SpaceFlight`, `StarMap` | `run_tests` |
| Space fights with twin engines and a gun voice for each race | `Encounter`, `TwinEngine`, `Sound` | `test_fight_flow`, `test_specials`, `test_fight_sound` |
| Boarding | `CloseCombat`, `CombatView3D`, `ShipLayout` | `test_boarding`, `test_ship_layout` |
| Orbit, analysis, landing map, Ganymede Outpost | `OrbitalScan` | `run_tests` |
| Landing: space, parachute, then the lander game from 2.1 km | `Approach`, `OrbitalScan`; `docs/landing-design/` | `test_lander` |
| Rover: 30 m/s, boost, mining, creatures | `RoverSurface`, `RoverView3D` | `test_touch_sweep` |
| Ruins | `RuinExplore`, `RuinGen` | `test_ruins`, `test_space_dungeon` |
| Pluto warp station and its optional boss | `WarpCore`, `WarpStation`, `CoilPanel`; `docs/pluto-boss-design.md` | `test_warp_station`, `test_pluto_route` |
| Sol: 14 new worlds, mining prices, predicted life | `data/sol_bodies.json`; `docs/sol-life-research.md` | `run_tests` |
| Saving, also on a planet | `GameState.save_game`, `RoverSurface.trip_state` | `test_trip_save` (includes a real older save) |
| Touch | `TouchPad`, `touch_words.gd` | `test_touch`, `test_touch_sweep`, `test_newplayer_touch` (all 46 tutorial steps) |

## Rules worth knowing
- **Touch:** a scene or overlay gives its pad through `touch_controls()`, or a layout in `TouchPad.LAYOUTS`. Things held with
  two thumbs belong on the pad, never on two scene buttons: Godot lets go of the first.
- **Hints:** write them for keys and mouse, then add the phrase to `src/scenes/touch_words.gd`. `UI.label`, `UI.button` and the
  scenes' message lines translate it on a phone. `test_trip_save` fails if a phrase there is no longer used.
- **Messages:** a scene with buttons low down can return `toast_area()` to place them (the rover does).
- **The tutorial card pauses the game.** Anything 3D set up in `_process` must still draw while paused.
- **Saves:** never break old ones. New fields need a default. An optional `"at"` block puts the player back on a planet.
- **New pictures** over 16 KB: `compress/mode=1` in the `.import` (0.8; cut-outs 0.85; normal maps 0.9). See `docs/web-size-diet.md`.
- **Headless tests that measure text** need `get_window().size = Vector2i(1280, 720)`: the default window is tiny.
- Never print or commit `GEMINI_API_KEY`. It is set in the cloud environment and worked on 22 December.

## Still open
**Needs the owner**
- Try it on a real phone: is it smooth (Pluto's boss most of all), how long is the first load, is the boss too hard or too easy?
- The first trip can lose money (audit B1). Sol mining is richer now; the owner has not said whether that is enough.
- Fights are about 40 % longer since twin engines, but safer. Balance is the owner's call.

**Small faults, nobody on them**
- The rover's message at Pluto's ruin still says "A way in under the carvings".
- Low over Earth, gravity about equals the engine: the tutorial should say "speed up sideways first" (audit B3).
- Sol flight on a phone: CONTROLS does nothing by touch and can go (audit B5). Some tooltips still name keys.
- A dark smoky band on Europa's canyon walls. Gas-giant moons do not show their planet in the sky.
- Some crew models are missing for a race, sex and post; the game uses another of the same race.

**Look, to improve one day**
- The recruit room's small figures and counter; the station's plain areas.
- The brinemat (predicted Mars life) is a drawn stand-in. There is no station music yet: `docs/music-prompts.md`.

**Never tested by any chat:** a real phone, iPhone Safari, the Android app, frame rate, gamepads.

## Branches
Everything useful is merged into `claude/continue-build`. Left out on purpose: old previews and plans
(`gameplay-preview*`, `next-phase-plan`, `geo-fauna-plan`, `blender-pipeline`, `assets-cc0`), the six-minute video tools
(`gameplay-video`), and import files for stills. Do not delete branches without asking the owner.
