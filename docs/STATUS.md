# Starward: where things stand

Handover for a new chat. Written 23 December 2026 by the build chat. **Read this first, then `CLAUDE.md`.**
Older plans and notes in `docs/` are history; where they disagree with this page, this page wins.

## In one minute
- **Scanned ground, live since 28 December:** every rocky and icy world has real scanned ground and boulders, one sun with cast shadows, and its own look
  (`LOOKS`, `_scan_look` in `RoverSurface`; check list in `docs/look.md`). Test: `_scanned` in `test_maps`. Living worlds are unchanged.
- Starward is a space STEM game by DNEP Education, made in Godot 4.3. It plays in the browser:
  <https://edgarpoels.github.io/starward/>
- Work branch: `claude/drive-and-distance`. It holds everything. `master` is the live site.
- Live now: master `e515de89` (1 January, fight buttons). Before it: `a952294d` (30 December, fights by hand), `2476d1f` (bridge and main quest), `5139832` = this branch at `f407d6a` (29 December, 12:35: ground on phones, workshop batches). Checked live with a phone's limit: Io's ground, the opening up to the starport walk. To go back: `eaccfda` (boardings by hand; black ground on phones), `aae9df8` (phone fixes for the last battle), `95293db`, before that `0a0a5e3` (the PC chat's fights; it reports that one is on dnep.co.uk too, so that copy is one version behind).
- **Church samples (2 January): pictures and map in `docs/church/`, waiting for the owner's yes on the look. Nothing in the game yet.** Rules the owner set are at the end of `docs/ruins-plan.md`.
- **Next for the ruins: `docs/ruins-plan.md` (2 January, plan only; the owner picks each step).** Known fault, live now: L2 / R2 never reach the web game
  from a standard controller (Godot 4.3 fault), in any scene.
- **On the GitHub game page since 1 January 2027, 22:11 (master `e515de89` = this branch at `c4e0ba29`; go back to `a952294d`). NOT on dnep.co.uk (owner: "controls clashing with the camera", then R1 shoot, L1 melee, L2 / R2 camera, free button the inventory, touch with auto aim):**
  - **Controller on foot (ruins and boardings):** left stick walks, right stick only aims, RB (R1) shoots, LB (L1) strikes, LT / RT (L2 / R2) turn the view,
    Y is the gear screen (a find on its card first), X roll, B medkit, A use. D-pad left / right: change person; up: grenade (ruin) or flash (boarding);
    down: sentry gun (ruin) or the others hold (boarding). Welding is in the Start menu. The right stick used to turn the view whenever nobody was in sight.
  - **Touch:** SHOOT held aims by itself (`TwinStick.target`: nearest, clear line first, stays on one; a ring at their feet). A thumb slid off SHOOT aims by hand
    (`TouchPad.aim_vector`). ROLL, STRIKE and USE (FLASH in a boarding) round it; TURN, HEAL and NEXT (ruins) on the left, always in the same places.
    The small map and the tracker sit at the top left on a phone. Words: `touch_words.gd`.
  - In the hall of light the D-pad picks statues, so LB / RB change person there.
  - Tests: `test_twin_stick`, `test_touch`. All 46 suites pass. A real controller and a real phone are not tested.
- **On the GitHub game page since 30 December, late evening (built on `claude/captains-deck`). NOT on dnep.co.uk: the owner said "Just github":**
  - **Fights by hand** (`TwinStick.gd`, held as `drive.arms` by `RuinDrive` and `BoardDrive`): (buttons changed on 1 January, see above) left stick walks, right stick aims,
    X rolls, Y strikes, B uses a medkit, Start has gear and stats. Keys: W A S D, mouse, Shift, R, H, I. Touch: stick, finger on the enemy, ROLL, STRIKE, HEAL, GEAR.
    Moved keys: weld V, sentry C, use and disarm F, exit X.
  - Low walls in ruin rooms (`RuinStone.place_cover`, `L["low"]`): seen and shot over, but not walked through. Enemies show an aim line 0.75 s before a shot;
    shots are bolts you can step out of. A word over each head says what that person is doing.
  - Pace: 0.85 of full (`GameState.PACES`, Start menu, "Fight speed").
  - Medkits: at least 2 on going in, more from caches and enemies. A find can be put on at once (Y on its card) or in the gear screen (`Armoury.field`).
  - **Landing**: a world you cannot land on says why (`test_no_landing`). **Main quest**: the Mars ruin shows on the sensors, and three places it could
    get stuck are fixed (`test_main_quest` plays all of it).
  - All 46 suites pass. Run them with the plain Godot program, not the console one: writing the log through the console makes some ten times slower.
  - `tests/demo_twin_stick.tscn` plays by itself: `--probe=N` counts how fights end. Near Sol nobody falls; 10 light years out it is still hard.
- **Live since 30 December, 13:18 (master `2476d1f`, built on `claude/captains-deck`; DNEP pull request 402):**
  - **Bridge and captain's quarters** (`ShipDeck.gd`; B, Start in space, or BRIDGE in the top strip): orders, messages, hails, calling a port, supplies, journal.
    The scene behind waits. Select in space is now the star map. `FoundCard.gd` shows a find as a painting (the Mars computer).
  - **Main quest** (`MainQuest.gd`, `main_quest.json`): ten orders from Director Hale, in any order of play. First: the old computer in the Mars ruin (flag `mars_computer`).
    Side jobs with a day above 0 come in as hails (`hail`, `answer_hail`; "declined" is a new state).
  - **Supply pod** (`SupplyPod.gd`): fuel and missiles sent out, 3 times the port's price and 250 MU. Saved in `ship.supply`.
  - **Traffic** (`Traffic.gd`): who is about in Sol is drawn afresh for every trip and career (`story.luck`). The tutorial's contact is unchanged.
  - **Chemistry** (`reactions.json`, `Reactions.gd`, `ReactArt.gd`): atoms on the move in the refinery, workshop and LAB; every dig adds three elements.
  - **Starport**: station list (`PortMenu.gd`; P, Tab, Start, Select), brass doors, fixed signs, benches, dark hull, shadows (not on touch), painted rooms behind panels.
  - Pictures in `assets/bridge` are our own (Gemini, 30 December; `tools/env/place_art.py`).
  - Tests: `test_captains_deck` (`--shots=<folder>` saves every page). All 42 suites passed. Next: `docs/fight-feel.md`.
- **Live since 29 December, 12:35:**
  - **Black ground on phones and tablets, every rocky and icy world** (owner's tablet, Io). The scanned ground of 28 December read 16 pictures in one shader, 19 with
    the engine's; phones stop at 16 and drew nothing. Now two shaders (`ground.gdshader`, `ground_scan.gdshader`, shared code in `ground.gdshaderinc`) and the
    ground pictures in one stack: 4 and 6. Never more than 8 of our own: the engine keeps the rest. `test_shader_limits`; `live_check.sh` now has a phone's limit
    and says PHONE LIMIT. Seen in that browser on Io, Mars, Europa and Earth; not on a real phone.
  - **Workshop: several at once** (`how_many`, `build_many`, `used_up_for` in `ShipState`; `_amount_rows`, `_make`, `_build_ask` in `Depot`). − + ALL, with the sum;
    the bench says what else a material makes, and asks before a batch uses up what something else needs (one alone asks only for ship parts and guns).
    Not in the LAB. Tests in `test_market`; pictures with `tests/demo_workshop.tscn`.
- **Live since 29 December: boardings walked by hand** (owner, 28 December: "bring ruins style to boarding"), built on this branch after `027a131`:
  - `src/scenes/BoardDrive.gd` extends the ruins' `RuinDrive.gd` (same walking and sliding along walls). One person is walked with the left stick,
    the arrow keys, the touch stick, or the left button resting on the deck. LB / RB, Tab, NEXT or 1 to 8 change person.
  - Attacking, the others follow and fight for themselves. Defending, they keep their posts until TO ME (M). HOLD is for the others. Several people sent somewhere stay there.
  - Controller: A attack / help / call everyone, X dodge, Y or RT attack, LT flash, View stops the clock (the stick then moves the order pointer), Start menu.
  - `CloseCombat._gate` is the one place for shut doors (cutting, cards, puzzles, crawlways), used by walking a path and by hand.
  - `CombatView3D._look`: the dark cover of an unseen room no longer hides whoever walks beside it.
  - Measured with `tests/probe_board_drive.tscn` (Core, no picture): walked by hand 6 of 6 ships taken with 5 to 8 of 8 standing; everyone sent to the bridge as a block 3 of 6, three times wiped out.
  - Someone who gave up no longer blocks a corridor (here and in the ruins, `_bodies`).
  - Tests: `test_board_drive` (suites `boarddrive`, `boarddrive2`). Clip: `tests/demo_board_drive.tscn` (`--touch --touchlook` for the phone look).
  - Still only in one-ship boardings (all the game's own boardings are). Never tried: a real controller, a real phone.
- **Live too (`aae9df8`):** two phone fixes in fights: the enemy's card sits clear of PAUSE and SHIP (`foe_card_x`), and the prompt said "press BOARDOARD" (`touch_words.gd`).
  `claude/continue-build` is older than the live game: start from `claude/drive-and-distance`.
- **Live since the evening of 28 December (pull request 2):** the scanned ground of `claude/mars-look`, hands that open and close,
  the stronger flagship, and the boarding prompt moved clear of the two ship cards (`banner_rect`).
  With real drift (`GRIP` 0) the last battle had become easy without the counter-pulse, so her fit is now two steps up (`flagship_level`: class 1 to 4 gives 0, 2, 4, 5). Test pilot, 4 fights each:
  Core class 1 with the pulse 3, class 2 with 4 and without 0, class 3 with 4 and without 0, class 4 without 4. Support class 1 with 4, class 2 with 3 and without 0. Stretch class 2 with 3, class 3 with 4.
- **Live since the evening of 28 December (the owner's play report of that day; the fit and figures in 7 are newer, see above):**
  1. Hangar crash (any part, seen with the lander engine): buttons freed themselves while being pressed, which kills a release build. Test: `test_presses` presses them all.
  2. Landing: hands off, the lander levels itself and its side slide fades (`STEADY`, by tier); kinder limits; a slope or small angle is no longer a crash. The first landing on a
     world that is not a crash puts it in `ship.landed`; after that LAND is a 5.5 s computer landing (`_auto_land`) and FLY DOWN is the full one. Old saves: worlds driven on count.
  3. Fights: A thrusts and B fires (Genesis Star Control), whatever the pointer does: a scene's `pad_keys()` claims buttons in `Pad.gd`. A also thrusts between worlds.
     Everybody turns at half the old rate (`TURN_X`, `ENEMY_TURN_K`), turns ease in, and the stick is analogue.
     Star Control 2's own numbers, read from the free Ur-Quan Masters source (24 frames a second, 22.5° steps): turning 108°/s for the big ships (Dreadnought), 180 middling,
     270 nimble, 540 the Fury; top speed in 0.2 to 1.8 s; no drag, a coasting ship drifts for ever. Our stock scout: 135°/s (267 before), floor 75. Ours bleeds a slide off faster while
     thrusting (`GRIP` 2.6): lower it if the owner wants more drift, then measure the last battle again.
  4. Rover: gravity is GM ÷ r² on all 29 worlds (measured). Jets are 14 kN and the downthrusters are off in a jump (`jumped`), so hops go about 1 m on Mars, 4 m on the Moon,
     9 m on Ceres. On worlds near Earth's gravity they still need jets class 3. It stops in under 50 m everywhere, and one knock costs at most 5% of the hull before armour.
  5. Fuel in space (`Scoop.gd`): SCOOP FUEL at gas giants, "Skim star" at stars other than Sol that are not flaring. Free but takes days (10 and 6 t a day).
  6. Cargo pod (`CargoPod.gd`, `ship.pod`): 2,500 MU in the hangar (ship bay) or at the airlock, 20 t to Earth at Earth's price, 40 s each way (up to 90 s from far stars).
  Test: `test_onward`; clips: `demo_onward --show=`.
  7. The last battle (Pyre flagship). It was lost every time because the counter-pulse did not work as told: the "helpless" flagship went on flaring and burnt out your
     shields (fixed for every dead ship), and the test pilot rammed her. Now the comms open by themselves so the signal can be tuned; it stalls her 55 / 45 / 38 s
     (Support / Core / Stretch, `PULSE_STUN_S`); her fit follows the weaker of your laser and shield class (`flagship_level`). Measured with the test pilot, 4 fights each,
     Core: class 2 with the pulse wins with 18 to 80% hull and mostly loses without; class 3 needs the pulse; class 4 and 5 win without it. Stretch class 2 with the pulse: 2 of 4.
     Careers: Support 3 of 3 and Core 3 of 3 won (one of the Core ones at the second try), Stretch 2 of 2 (one at the second try). A fourth Support career never fought: too few clues.
     Ramming still costs at most a tenth of a hull. The pilot aims perfectly, so a person will find it harder. Test: `test_flagship`; measure: `--flagshiptest=` with `--pulse`, `--tier=`, `--fightlog`.
- **Live since 28 December (the owner's play report of 27 December):**
  1. Landing: the boosters brake a heavy lander before the hand-over and push along with the engine (`booster_to`, `_engine_n` in `OrbitalScan`,
     `booster_to` in `PhysicsEconomy.entry_sim`). Mars with a full hold hands over at about 97 m/s instead of 452 to 731. Test: `_late_pilot` in `test_lander`
     (somebody who burns a full second late still lands). Venus is still not a safe landing.
  2. Ruins: walk any way with the stick, arrow keys or held mouse; LB / RB (Tab, 1 to 4) change person and the rest follow; gold arrow to the next room and a
     mini map; the camera-side walls stay low instead of blinking (`RuinDrive`, `steady` in `EnvKit.cutaway`). At most 2 people near home, 3 further out,
     4 far out (`squad_max`); packs made smaller to match (`place_foes`; probe with `--ly=`). Test: `test_ruin_drive`.
     Doors (28 December, owner: "they go through the wall"): `RuinDoors` draws coloured leaves that slide open for anyone near (blue shut, green open, red locked,
     orange welded); before, the leaves had the wall's paint and never moved. Lowered walls are a kerb (`LOW_H`), pipes on them go too, and `EnvKit.build_grid`
     no longer lowers the wrong walls in ruins with a shaft. Terminals stand in the corner of their tile.
  3. Controller: hints are one line in the green footer; the D-pad steps through the buttons of every screen, also while flying, driving or fighting (`Pad.gd`:
     groups `pad_menu`, `pad_scene`, `pad_click`; `pad_state`, `pad_points`). Every new screen needs one of those: `test_pad_menus` opens each and tries to reach
     every button. The warp core has stick walking too.
  4. After a fight the star map says the fight is over and where you are, and the wormhole is last in the list; Start and M do nothing for the first 1.5 s.
  5. Stars near Sol carry real names, nearest first (`REAL_NEAR` in `StarChart`); far ones are "Survey 123"; no name is used twice. Ids and places did not move.
  6. Old saves get the class 1 laser and missile rack once, in empty gun places only (`GameState.basic_guns`). Test: `test_old_saves`.
  Never tried with a real controller or on a real phone.
  History, fixed since (see 7 above): since `96173a1` (live 26 December) a crash costs a ship at most a tenth of its hull, and the test pilot no longer beats the Pyre flagship: it leaves it at 47 to 69% and
  loses every time it tries (before, it won by ramming); a career can still be won by calling the Coalition fleets. Nobody has checked that a person can win that fight now. The autoplay suite only checks that a career ends.
- **Hands (owner, 28 December):** open at ease, fists in a fight (and 2.5 s after), closed round a weapon, finger on the trigger: `_fingers` in `Fighter3D.gd`, for crew and enemies.
  Our own crew's hands are simple and painted dark underneath, so close up it shows best on the new characters. Live.
- **Characters (owner, 28 December: "Try the new captain"):** ready-made OpenGame characters tried in a private copy and they work: see OpenGame in `docs/toolkit.md` and
  `tools/figures/README.md`. **Not in the game and not in this repo:** their rules forbid sharing the files and this repo is public. Waiting for OpenGame's answer and the owner's yes.
- **Live since 28 December:** the four Vaurak enemies have real horns, plates, claws, hands and tails instead of paint
  (`tools/blender/crew3d/armour_up.py`, see its README; picture `docs/vaurak-before-after.jpg`), and tails, hip plates and straps swing in every move
  (`_swing` in `Fighter3D`; crew Vaurak tails too). 32 of 32 suites passed. About 13,000 triangles each instead of 9,500: never tried on a real phone.
The other 62 characters (crew,
  captain, enemies) had their hips and knees evened (`tools/blender/crew3d/even_hips.py`, only skin weights changed): a deep squat stretched the skin 10 to 16
  times, now about 4. Shoulders were left as they were on purpose (evening them made them sag). Still open: thin hooked hands on everyone but the Vaurak enemies.
- **Newest, live since 24 December, from `claude/chemistry` (owner: "this is our chemistry game"):** a LAB in the Trade Depot (`ChemLab`). Split ore into its elements, tap
  atoms into a formula (25 real substances; clues in the book: formula at Support, elements at Core, words only at Stretch), heat it by hand. The WORKSHOP
  makes 28 things, some from other made things. Quality (Rough, Good, Fine, Superb, Masterwork; price x 0.7 to 2.3) comes from the officer's skill level, the
  hand and the parts; the maker earns XP. Selling many of one thing lowers its price for a while. Data: `elements`, `split`, `chem`, `goods` in
  `crafting.json`; rules: `make_score`, `score_cap`, `demand` in `ShipState`. Test: `test_chemistry`.
- **Live since 24 December (owner's points):**
  1. The Trade Depot has a MARKET: sell ore, refined metal and things made in the workshop (`prices` and `goods` in `crafting.json`); it shows what
     each step of work adds. Refining pays about 40% more, except sulfate salts. Test: `test_market`.
  2. Leaving an orbit or the Spaceport asks "Where to?" (`WhereTo`, T or the DESTINATION button in flight). The way there is green: line, ring, arrow and the
     little map, bending round a planet in between (`turning_point`). Easier flying: brakes push 1.5 times (`BRAKE_X`), a push within 24 degrees of the way is turned
     on to it (`HELP`), the engine eases off when it is time to brake, and at Support the computer brakes too. Test: `_going` in `test_flight`.
  3. Capture a ship and her gun comes home; at Earth it becomes a blueprint; the WORKSHOP's SHIP GUNS page builds it from refined metal and fits it as FIRE 1 or
     FIRE 2, with a rack for the rest. Six new families in three marks (`plan` in `modules.json`, `guns` in `crafting.json`, `slot_bolt`, `_fire_cannon`). Test: `test_guns`.
- New in it (owner's points, 23 December): people really walk (feet 12 cm apart, quiet hips, loose arms, a foot always on the floor; the numbers
  are `TRACK`, `HIP_SHIFT`, `ARM_IN`, `ARM_LEN`, `SHOULDER_UP`, `stride_scale` in `Fighter3D`); flying inside a star system uses no fuel (the
  reactor drives the ship; fuel is for jumps, landings, take-offs and warping out of a fight); the worlds pull about ten times less on the
  flight map; an isometric system map in the corner (N, click or tap makes it big); Uranus, Neptune and Pluto can be reached by flying;
  ship-to-ship fights are as they were before the dice.
- Also live: the ruins' TURN buttons use arrows our own fonts have (empty boxes on the web before; `test_flight` now
  checks every letter); no "Buy -25 t of fuel" when in debt; a rescue tow (900 MU, or on the loan) on the star map when no star is in reach.
- A 50 second trailer: `docs/trailer.mp4` (24 December, not on the website). How to make it again: `tools/video/trailer/README.md`.
- **Live since 24 December:** eight fixes from a code review: the touch guide teaches DRIVE and
  REVERSE; COMMS clears the thumb buttons and shuts the sign notebook with it; in the hall of light long walks are finished, statues are pushed
  from behind and never on to anyone, nobody is sent to a statue's tile, clicks in a fight are for the enemy, the camera follows the one you drive.
  Tests: `_covers` in `test_touch`, `_hall_manners` in `test_ruins`.
- **Live since 24 December:** by touch the rover has DRIVE and REVERSE, the
  stick only steers (`_thumbs` in `RoverSurface`, stick "point" and "more" buttons in `TouchPad`); the flight map is 3.4 times wider
  (`GalaxyGenerator.orbit_px`: 740 px x AU^(2/3)), Sun to Pluto 34 s empty and 40 s full; the view draws back with speed; signposts, a STOP
  mark and a brake countdown (`aim_at`); side thrusters take out sideways drift; the Sun pulls less close in. Demos: `--mapdemo --near=mars
  --flyto=jupiter`, `--roverdemo --touch --touchdpi=1.75 --touchsteer`. Test: `_crossing` in `test_flight`, `_thumbs` in `test_maps`.
- **Live since 23 December (from `claude/worlds-and-maps`):**
  every world of our system stands where it really will on 1 January 2251 (`lon_deg` in `sol_bodies.json`), Ceres on its own in a drawn asteroid
  belt, sizes in true order; two sorts of mining map (`Terrain.site_grid`): worlds under 1000 km radius are drawn whole, 640 m round, and join up
  east to west (`round_world`, `_rewrap` in `RoverSurface`), bigger worlds keep the 512 m landing area with cliffs behind and a drop in front
  (`Terrain.RIM`); the walk follows measured human legs (`GAIT_*` in `Fighter3D`), the captain stops before turning round, people step aside.
  Test: `test_maps`. Demos: `--mapdemo --near=ceres --bigmap`, `--roverdemo --drivedemo --body=ceres --go=east`.
- Also live since 24 December, from `claude/depot-comms` `1e5d3d8`: light halls, Forebear signs, and the new walk. The new walk: Mesh2Motion's walk and run on our crew, in place of the
  measured-legs walk (`GAIT_*` stays for a figure without those clips), leg shake gone (`_two_bone`, `soft_reach` in `Fighter3D`), the hands painted on every hip
  taken off (`tools/gear/unhand_crew.py`), and new moves (`stand_as`, `hurt`, events `work`/`throw`/`push`/`cheer` in `Fig3D`). Leg smoothness in
  numbers: `tests/probe_steps.tscn`. Known: dark enemy armour has faint painted hands on the thighs too; only the human captain's were bright enough to fix.
- The owner is not a programmer: short, plain answers in UK English, one question at a time, pictures or a short clip
  of anything visual.

## Start here (a fresh cloud chat)
```
git fetch origin && git checkout claude/drive-and-distance
tools/dev/setup.sh                                                  # Godot if missing, then import (about a minute)
nohup tools/dev/suites.sh > /tmp/starward/suites.out 2>&1 &         # every suite, about 2.5 to 5 minutes
```
That is the quick set. Before a publish, run `tools/check/run_suites.sh` instead: 41 suites, about 9 minutes, with the
tutorial on all three tiers and a whole career on autopilot.

Good = 28 lines, each `fails=0 script-errors=0` (smoke prints no RESULT). Last full run, 23 December: all passed.

| Need | Command |
|---|---|
| A picture of a scene | `tools/dev/record.sh still <name> <frames> [flags]`; phone size: `--touch --touchdpi=1.75` |
| A clip | `tools/dev/record.sh clip <name> <frames> [flags]` |
| A whole career on autopilot | `godot --headless --path . -- --autoplay` (long: run it in the background) |
| Web download size | `tools/dev/pcksize.py` |
| How the fighters do, old against new | `tools/dev/ai/probe.sh`, `space_probe.sh`, `ruin_probe.tscn` |
| Fight length, before and after | `tools/dev/fight_balance.sh` (see `tools/dev/README.md`) |

Demo flags: `--stationdemo --createdemo --recruitdemo --surfdemo --roverdemo --drivedemo --minedemo --ruindemo
--warpcoredemo --fightdemo --awaydemo --starmapdemo --body=<world> --tier=support|core|stretch --noguide`.

After every merge: import, then every suite. Any flag turns the tutorial off, so tutorial tests run without one.

## Publishing
The live check needs the network to allow `edgarpoels.github.io`: both cloud set-ups now do.

Every step, with commands: **`docs/publishing.md`**. In short: test the exact commit, get the owner's yes, put its files on
`master` as one "Publish ..." commit, let GitHub Actions build it, then look at the live page with `tools/check/live_check.sh`.
The new version must contain the one that is live. Only one chat publishes at a time.

The Android app and the PC version are built only on the owner's PC.

## What is in the game (all merged)
| Part | Main files | Test |
|---|---|---|
| Title, crew creation and recruiting in a 3D room | `CrewCreate`, `Recruit`, `CrewRoom3D` | `test_crew_room` |
| Round starport: seven doors, seven shops to look at (owner's set E pictures) | `StarportDeck`, `StationRing3D`, `PortProps`, `PortArt` | `test_station_ring` |
| Hangar, Trade Depot with its LAB, MARKET and SHIP GUNS, Foundry | `Hangar`, `Depot`, `ChemLab` | `test_hangar`, `test_market`, `test_guns`, `test_chemistry` |
| Armoury: 15 weapon families, armour, loot with abilities | `Armoury`, `LootCard`, `Gear`, `data/gear.json` | `run_tests` |
| Flying in Sol, system map in the corner, star map | `SpaceFlight`, `WhereTo`, `MiniMap`, `StarMap` | `test_flight`, `run_tests` |
| How people walk and run | `Fighter3D` (`stride_scale`, `_stride`) | `test_fighter3d`, `test_station_ring` |
| Space fights with twin engines and a gun voice for each race | `Encounter`, `TwinEngine`, `Sound` | `test_fight_flow`, `test_specials`, `test_fight_sound` |
| Boarding | `CloseCombat`, `BoardDrive`, `CombatView3D`, `ShipLayout` | `test_boarding`, `test_board_drive`, `test_ship_layout` |
| Fighters' minds: crew, enemies, enemy pilots, the escort | `src/sim/Mind.gd`, `data/minds.json`; `docs/fighter-minds.md` | `test_minds` |
| Flight across the star map, warp-away after a fight, hull mended with mined metal | `StarMap`, `Encounter`, `src/sim/FieldRepair.gd` | `test_minds` |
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

- Difficulty of boarding: the Vaurak are very hard on Stretch (0 wins in 8 with simple orders), the Krellid never win.
- How much mined metal should mend: iron 15 %, steel 20 %, titanium 30 % of the hull per tonne, about half the Workshop's rate.
- Do the new gun, engine and warp sounds feel right?
- Two weapon picture sets exist: the one in use, and an army-style one in the Drive folder.
- The starport's shops are only for looking at: going in or buying is not built.
- Chemistry idea (freeze lines and a scoop, or collecting elements), and caves to explore on foot: ideas only, nothing built.

**Waiting for the owner's art and music** (Drive folder "Starward Gemini art"; prompts are Google Docs there)
- Music: `docs/music-prompts.md`. None received yet, so the station plays a stand-in.
- Then a new gameplay video: the old one (`claude/gameplay-video`) is out of date and has 9 seconds of silence.

**Small faults, nobody on them**
- The rover's message at Pluto's ruin still says "A way in under the carvings".
- Low over Earth, gravity about equals the engine: the tutorial should say "speed up sideways first" (audit B3).
- Sol flight on a phone: CONTROLS does nothing by touch and can go (audit B5). Some tooltips still name keys.
- A dark smoky band on Europa's canyon walls. Gas-giant moons do not show their planet in the sky.
- Some crew models are missing for a race, sex and post; the game uses another of the same race.

- Armoured gloves show in the Armoury but the hand wears a plain one. Leg armour looks like tubes from the side.
- Not looked at on screen yet: the memorial, the colony kit, the alien fighters' new faces.
- In one Vaurak ruin three hostiles cannot be reached (true before the new minds as well).
- `test_ruins` runs 95 checks where it once ran 96; no failures, cause not looked into.

**Look, to improve one day**
- The recruit room's small figures and counter; the station's plain areas.
- The brinemat (predicted Mars life) is a drawn stand-in.

**Never tested by any chat:** a real phone, iPhone Safari, the Android app, frame rate, gamepads, how the sounds sound,
or the whole Pluto boss fight in a browser.

## Branches
Everything useful is merged into `claude/continue-build`. Left out on purpose: old previews and plans
(`gameplay-preview*`, `next-phase-plan`, `geo-fauna-plan`, `blender-pipeline`, `assets-cc0`), the six-minute video tools
(`gameplay-video`), and import files for stills. Do not delete branches without asking the owner.
