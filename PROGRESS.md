# Project Starward — progress

DNEP Education game. Godot 4.3, GDScript, 640×360, no image or audio files (all art made in code).
Brief: `Starward brief (Godot 4 v3).pdf` in this folder.
Godot: `E:\Tools\Godot\Godot_v4.3-stable_win64.exe` (console build alongside for tests).

## How to run
- Play: double-click `run-game.cmd`, or open `project.godot` in Godot and press F5.
- Tests: `run-tests.cmd` (boot gate, 44 sim checks, scene smoke run).
- Screenshots of every scene: `Godot_v4.3-stable_win64_console.exe --path . -- --shots` → `shots/`.

## Milestone 1 — Sol System slice (built 15 Dec 2026)
- [x] project.godot, GameState (save/load `user://saves/slot_1.json`, autosave on docking and orbit)
- [x] TelemetryExplain: 11 [?] cards using live numbers (rocketry, gravity, descent, flux, spectrum,
      electrolysis, trade, interest, XP, scanner, ascent)
- [x] PixelArtGen: planets, starfield, ship, rover, lander, officer, altitude map, surface
- [x] Earth LEO Spaceport deck, 5 doors: Operations (4 contracts, loan), Personnel (train 5 officers),
      Ship & TV Yard (4 modules, repairs), Trade Depot (fuel, refine ice, sell), Airlock (launch)
- [x] Sol flight: Earth, Moon, Mars, Ceres, Jupiter (no landing), Europa; Newtonian cruise drive,
      fuel burn depends on mass, brake below 8 km/s to enter orbit, rescue tow
- [x] Orbital scanner: telemetry, spectral analyser, colony survey log
- [x] Colour-coded altitude map, landing site pick, powered descent (drag, safe < 4 m/s)
- [x] Terrain Vehicle: blue thermal pulse, mining, launch-fuel check, dump cargo
- [x] tests/run_tests.gd: Earth 1.00 g, Moon 0.165 g, fuel vs mass, electrolysis, descent,
      determinism, save round trip, Earth → Moon ice → refine → sell → upgrade loop

## Not done yet / known gaps
- No on-screen controls for tablets yet (keyboard + mouse only).
- Rover surface has no craters or slopes that matter; no flora/fauna (Milestone 3).
- No sound yet (Milestone 3: procedural PCM chimes).
- Export presets not made (Milestone 3). JSON data must be included in the export filter (`*.json`).

## Milestone 2 — next
Galaxy map (Orion Spur, Perseus, Sagittarius, Core), charged FTL jumps, wormholes,
proximity (≤100 km) FTL cutaway combat with Space pause, power routing, crew movement, O2/fire venting.

## Milestone 3
7 alien races with hails and ciphers, xenobiology, 4 endgame paths, audio, desktop/Web export.
