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

## Overnight build, 15–16 Dec 2026 (Fable, working alone — see docs/overnight-plan.md)
- [x] Title screen (New career / Continue) and painted intro slides (Gemini)
- [x] Commission your crew: 5 posts, 6 races, 4 painted portraits per race (Gemini), race colours,
      skill ceilings and learning speeds, names, captain's name
- [x] Officers have all 5 skills (levels, XP, race limits); Personnel shows faces and trains any skill
- [x] Crew sprites rendered in Blender (4 directions × 8 walk frames, tinted uniform/skin/hair layers)
- [x] Alien talk: words come through as alien syllables until learned; Comms skill and race speed;
      a crewmate of that race translates fully; Krellid number sequences, Aethel binary, Pyre resonance
- [x] Encounters: talkers hail first (INCOMING HAIL); silent ships close in, don't answer, then attack
- [x] Story: the Kindling, 9 clues, Captain's Log, flare wave clock (Sol on day 450), 5 endings
- [x] Star map: 6 regions, 36 stars (real ones near the Sun), FTL jumps (Pythagoras, fuel, days),
      5 wormholes (Clan toll gate, Core Gate needs the Clan road), alien fuel sales, Science grants
- [x] Planets round every star (made from templates), Forebear ruins and living colonies on the rover
- [x] Autoplay test pilot (`-- --autoplay`) plays a whole career; used to find bugs and set balance
- [x] 105 tests pass; smoke run clean

## Night of 16 Dec 2026 — next-features build (Fable, see docs/next-features.md)
- [x] Real worlds: 15 world types, real and predicted (lava, hycean, iron, diamond, super-Earth, carbon,
      geyser, hazy, greenhouse…). Gravity from radius and density (g = GM/r²), temperature from star
      brightness, distance and greenhouse. 10 new Sol worlds with real data: Mercury, Venus, Io, Ganymede,
      Callisto, Saturn, Titan, Enceladus, Neptune, Triton
- [x] Weather (dust, storms, methane rain, acid, plumes, geysers, ash) and quakes (P-wave warning, then S-wave;
      magnitude ×32 energy). Geologically active worlds (Io) shake; calm ones (Moon) don't
- [x] 190 faint stars added (32 per region, seeded), so 226 stars in all; painted globes for every type
- [x] Survey log: scan, analyse, land, tag HABITABLE/HOSTILE; Colony Office buys the data (wrong tags cost)
- [x] COMMS (C key): inbox mail, 16 side quests with rewards, leads for every clue, archive
- [x] 9 creatures (scan rings, some dangerous), 9 artefacts with history scenes (Gemini paintings), bestiary
- [x] Workshop: refine ore by mass fraction (Fe₂O₃ → 70% iron, H₂SO₄ from sulfur…), build parts from metals
      and artefacts
- [x] Close combat tilted view trial (V key or VIEW key), stays for the session
- [x] Ship upgrades drawn on the hull: tanks, pods, turret, missile racks, emitters, armour, dishes, nozzles
- [x] Autoplay explorer mode (`-- --autoplay --explore`): surveys every world, detours to faint stars,
      lands, catalogues, mines, sells data, refines and builds

## Milestone 2 — next
Galaxy map (Orion Spur, Perseus, Sagittarius, Core), charged FTL jumps, wormholes,
proximity (≤100 km) FTL cutaway combat with Space pause, power routing, crew movement, O2/fire venting.

## Milestone 3
7 alien races with hails and ciphers, xenobiology, 4 endgame paths, audio, desktop/Web export.
