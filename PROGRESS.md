# Project Starward — progress

DNEP Education game. Godot 4.3, GDScript, 640×360. Painted art (Gemini), 3D ships (Blender), music and sound made locally.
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

## Halls of light and the Forebear signs (23 Dec, clip: docs/hall-of-light.mp4, picture: docs/forebear-signs.jpg)
- A puzzle as big as a room in every ruin, worked by the squad on foot, and a language to learn across all the Forebear ruins,
  with a notebook and eight tablets that tell their story. Design and files: docs/door-puzzles.md.

## Real puzzles on the doors (23 Dec, clip: docs/door-puzzles.mp4, design: docs/door-puzzles.md)
- Seven puzzles with three steps of hints replace the number sliders in ruins and the self-opening code door on ships.
- `LockPanel.gd` now only serves the alien signals in conversations (sequence, binary, resonance).

## The station is full (23 Dec, clip: docs/station-full.mp4)
- A shop in every space between two doors, where the dark roof used to be: information, noodles, repairs, rocks,
  luggage, garden, star charts. Simple 3D stand-ins (`src/render/PortProps.gd`), one mesh a shop, until the set E pictures come.
- 9 strollers, 2 robots, 18 shopkeepers and customers; people out of view rest, so a frame costs no more script time than before.
- The camera is closer (`ZOOM` 13.5 m, was 19) and lit skylights break up what is left of the roof.

## The owner's Gemini pictures are in (23 Dec, picture: docs/art-in-game.jpg)
- Station floor, wall, trim and roof (D1-D4); weapons in the hand and in the Armoury (D5-D8); armour on the body (D9);
  the two Federation halls in the intro, recruitment office, colony pictures, memorial, alien fighters' faces (set C).
- `tools/gear/cut_sheets.py SHEETDIR [--v2]` cuts the weapon and armour sheets; `tools/gear/place_art.py SHEETDIR` places
  the rest. The first versions are used (science-fiction look, one colour per grade); `--v2` swaps in the army-style ones,
  but the grips and armour wrapping are tuned to the first set, so check them again after a swap.
- GearModel stands each weapon picture up as a thin solid cut-out and wraps the armour pictures round measured shells.
  The hand-built 3D pieces stay as the fallback.
- Still to come: set E (things to fill the station). 3D stand-ins are in until then.

## Not done yet / known gaps
- Crew in the 3D fight are painted bone-rig fighters now (18 Dec), but only the gold human uniform and six alien races
  have rigs; other human uniforms and the Pyre still use the Blender sprites.
- Enemy ships in 3D are kit hulls; the Vaurak hull is painted (art/gemini/hulls), the other seven are to paint, then build.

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

## 16 Dec 2026 (day) — painted 3D ship, boarding gear, touch, sound (Fable, working alone)
- [x] Every room of our ship painted over its Blender model (Gemini repaints of top and 3/4 renders,
      projected back as UVs): `tools/blender/cockpit_room.py`, `room_paint.py`, `art/3d/rooms/S_*.glb`
- [x] Boarding gear (`src/data/gear.json`, `src/sim/Gear.gd`): hand weapons, guns, suits, armour, helmet,
      locker kit (medkit, patch kit, breach charge, door seal, foam and flash grenades), blast doors, armoury.
      Outfitter in Personnel, per officer. Swaps refund half
- [x] Fight rules in close combat: stances (G: attack / guard / grapple), guns vs melee by range,
      damage = weapon × strength ÷ (1 + armour), riot shield, stun, foam glue, arc pistol dead in vacuum,
      guns can hole the hull, zero-g push when engines are out (m₁v₁ = m₂v₂), suits give air,
      breach charges (F = Δp × A ≈ 50 kN, knock-down unless mag boots), door seals (D) and cutting,
      flash grenades (F), enemy guard and retreat at 30%, status tags over heads, a [?] Boarding physics card
- [x] Difficulty adds: boarder strength, gear prices, suit air, better enemy guns on Stretch
- [x] Test pilot: reroutes after a tow, repairs at Sol, buys gear; reaches the breakthrough ending (day 273)
- [x] Touch pad for phones and tablets (`autoload/TouchPad.gd`, `--touch` to try on PC); export presets
      for Windows, Web and Android (`docs/platforms.md`)
- [x] Music (6 original FM tracks) and 20 sound effects made by `tools/audio/make_audio.py`, no downloads;
      `autoload/Sound.gd`, MUSIC/SOUND toggles on the title screen
- 120 tests pass

## 16 Dec 2026 (afternoon) — builds, captain and every character (Fable)
- [x] Godot export templates downloaded (checksum checked) to `E:\Tools\Godot\export_templates\4.3.stable`;
      presets point there. Builds in `E:\Games\Starward-builds\` (web, Windows exe, Android debug APK, signed
      with Godot's debug key). Web build tested in the browser: title and crew screens run, no console errors
- [x] New start: Title → Intro → Personnel at the spaceport (crew screen over the deck) → the deck.
      The captain is first (you), then five officers: six in all. The captain fights from the bridge
- [x] Female / male / other for everyone. Humans: 18 Gemini portraits (3 × six skin tones).
      Krellid, Sylvari, Vaurak, Aethel, Oort: 6 new faces each (2 per sex) plus their 4 older ones
- [x] Body models for every race (`art/pipeline/build_race_sprites.py`, 9 bodies: human female / male / other,
      Krellid with four arms, Sylvari, Vaurak with tail and horns, Aethel crystal, Oort in a dome suit with
      tentacles, Pyre armour), used in the close fight
- [x] Review sheets: `docs/roster-ships.png` (every ship) and `docs/roster-crew.png` (every character),
      made by `tools/make_roster_sheet.py`
- [x] **Live on the web (16 Dec):** https://starward.despinanicolaou1989.workers.dev, its own site on the DNEP
      Cloudflare account. Big pictures now import as lossy WebP (quality 0.85), so the web data dropped from 156 MB to 41 MB.
      Cloudflare's 25 MiB file cap: `tools/web/make_site.py` cuts index.pck / index.wasm into parts and
      `tools/web/site/worker.js` joins them. Publish: web export → `python tools/web/make_site.py` →
      `npx wrangler deploy` from `tools/web/site` (never from the DNEP folder)
- [x] Symbol fonts: the web build has no system fonts, so arrows, subscripts and ticks showed as boxes.
      Noto Sans Symbols 2 and DejaVu Sans Mono (free, from Blender) are added as fallbacks in GameState

- [x] **Fights and trade, 16 Dec evening** (plan: `docs/build-plan-2026-12-16.md`, audit: `docs/gameplay-audit-2026-12-16.md`):
      - Battle Practice on the title: eight opponents (one per race trick), ship choice, ally toggle, nothing saved.
        The Target Drone is a flying lesson, one control at a time. A score card ends every practice fight
      - Fight upgrades (combat thrusters, focusing mirror, capacitor bank) and the Vanguard endgame cruiser
      - Reactor power sharing (R), system damage with engineer repairs, ally escorts at standing 60+
      - Crew skills count in fights (Navigation: turn rate; Science: laser range)
      - Scan names each race's trick; a TRICK card gives the physics
      - Twelve arrival events with two choices; cargo sells at alien stars (each race pays more for what it lacks);
        16 contracts; 45 talk questions with follow-ups
      - Bone-rig walks for all 18 captain figures (`art/pipeline/build_rig_from_base.py`, `src/render/CutoutRig.gd`)
      - Every `--` flag now uses the test save slot. Time a fight: `-- --practicetime=<contact id>` (headless)

## Night of 17–18 Dec 2026 — boarding, fighters, weapon tiers (Claude, cloud session)
Branch `claude/continue-build`. Plan and details: `docs/boarding-animation-plan.md`.
- [x] Godot 4.3 runs in the cloud container (`/opt/godot`), with rendering through a virtual screen,
      so tests, smoke runs, recordings and full career runs can be done there
- [x] Boarding the Black Flag / X4 way: DEAD IN SPACE at zero hull, boarding plan (strength vs
      resistance), pods (t = d ÷ v), morale bar, choose a prize, enemy grapple runs you can burn away
      from (Δv = a × t), our own ship goes dead and makes a last stand (lose: cargo and a quarter of
      the money). Silent orbit lock removed
- [x] Painted 2D fighters on bones, HD-2D style in the 3D close-combat ships (`RigSprite3D`):
      research-based run, punch and kick combos with a real roundhouse, six sword strokes, hit-stop,
      trails, races move differently. Painted front and back when walking up and down the screen
- [x] Weapon tiers 1–8 for blade, baton, pistol, arc, rifle, heavy, shield, armour (chemical → gravity);
      unlock with clues; enemy crews better in later eras
- [x] Fixes from full career runs: the stunned flagship can be boarded with pods; last stands end
- [x] Vaurak hull painted by the owner in Gemini (`art/gemini/hulls`); prompts for the other seven on Drive
- [x] Crew look busy: console work, kneeling to weld, sweeping an extinguisher (sparks and mist)
- [x] Hit reactions by where the blow lands (Sifu / Arkham): jabs snap the head back, knees fold the
      body, sweeps take the legs, finishers knock down. Fighters step into range and press forward
      through a combo, so every blow connects
- [x] Finisher cam (Black Flag / Sifu): a knockdown pushes the camera in with a moment of slow motion;
      K turns it off (saved), for players who get motion sick
- [x] Swing smears on the in-game fighters; fighters in guard stance visibly block (parry spark)
- [x] Human rigs for all 15 uniforms; footfall sounds on the starport deck
- [x] Readable gunfights: bolts in tier colours; gunners in guard stance kneel; a beaten crew surrenders
      (kneel, hands up); weapons look and sound their tier; HD-2D tilt-shift (`--notilt`); crews never
      move in lockstep; starport officers breathe
- Checked: 138 tests, smoke run, five Battle Practice fights (all won), and a full career run to the
  breakthrough ending on day 155 with no script or engine errors (it lost the flagship once first)
- [x] Owner's choice: a mix of hand-made and CC0 motion capture (Quaternius, via the asset session);
      `AnimTest -- --mocap` compares them (`docs/anim-test3-mocap.mp4`)
- [x] Owner feedback: calmer, tactical close fights (real-time pace, slower walking, one or two blows then
      the other side answers; click a foe to target them; order lines; health bars; holding a door in
      guard stance) — `docs/tactical-before-after.mp4`. Teleport effect (dissolve, light column, build
      from the feet up) — `docs/teleport.mp4`
- [x] Ship handling obeys a = F ÷ m (`ShipState.combat_handling()`): thrusters are forces, so armour, fuel
      and cargo cost push; turning is torque ÷ (mass × size²) — `docs/handling-compare.mp4`
- [x] Enemy ships obey F ÷ m too and fit upgrades as the game goes on (`src/sim/FoeFit.gd`): threat 0–5
      from days and clues (Support −1, Stretch +1). At threat 5 a mid-game kit still beats raiders, Krellid
      and Pyre cutters but loses to the Vaurak toll cruiser. Battle Practice and the Pyre flagship are not
      upgraded. `--foelevel=N` forces a level for testing
- 151 tests pass. Videos: `docs/anim-test2-*.mp4`, `docs/finisher-cam.mp4`, `docs/overnight-highlights.mp4`

## 18 Dec 2026 (evening) — flight, orbit, landing, launch, mining (Claude, branch `claude/flight-landing`)
Owner feedback: Mars had no gravity; mining, orbit and lander felt slow with no launch animation.
- [x] Sol flight gravity: a = GM ÷ r² for every world (patched conics: inside a world's faint well ring
      only it pulls; outside them all, the Sun at its true AU distance). Predicted path curves, pull arrow
      with its value, a HUD line with the sum. Ships leave in a parking orbit. `docs/gravity-mars-flyby.mp4`
- [x] Orbit insertion cut-in (`OrbitInsertion.gd`): fall in on a hyperbola, braking burn, e falls until the
      ellipse closes into a circle, ship circles, then the scan screen. Real v, √(GM ÷ r), Δv, fuel. Skippable.
      `docs/orbit-insertion-mars.mp4`
- [x] Descent: time warp ×8 / ×4 / ×2, real time for the last 60 m (Moon 18 s, Mars 30 s, Titan 30 s; was
      ~50 s). Deorbit-burn cut-in (Δv by vis-viva), plasma glow only where there is air, dust from the
      engine and touchdown, legs squash on a spring. `docs/landing-mars.mp4`
- [x] Launch (`LaunchSequence.gd`): countdown, lift-off, guided gravity turn with throttle (reaches
      v = √(GM ÷ r) with no climb left on every world tested), the curve of the world, docking. Skippable.
      `docs/launch-to-orbit-mars.mp4`
- [x] Mining: rate = drill power ÷ energy per tonne (1.5 MW ÷ 0.8 MJ/t = 1.9 t/s rock, 3 t/s ice), arm out
      in 0.25 s, sparks or grit, lumps arc into the bin, live cargo bar with t/s. `docs/mining-drill-moon.mp4`
- Demo flags: `--mapdemo --at=mars --flyby`, `--mapdemo --at=mars --orbitdemo`, `--surfdemo --mars --quickland`,
  `--roverdemo --body=mars --launchdemo`, `--roverdemo --minedemo`
- Owed checks (owner's PC): feel with keyboard and touch; skipping the cut-ins by touch; escaping Jupiter's
  well in a heavy ship; frame rate of the launch globe on phones; web and APK builds

## 18 Dec 2026 (evening) — Trade Depot and Ship's Comms made graphical (Claude, branch `claude/depot-comms`)
Owner feedback: "the depot is just a menu … the same with the message centre".
- [x] Trade Depot is its own room (`src/scenes/Depot.gd`), three tabs:
      HOLD & SALES: a card per lot with a periodic-table tile (symbol, Z, relative mass), drawn ore and refined
      samples, where it was mined (globe via PlanetShade, body and site lat/long, other worlds that have it), density,
      price, grade, the sale sum (t × purity × price) and the refining sum (t × grade = pure t → × mass fraction),
      uses in the game and in real life, a fact. REFINERY: hopper → belt → furnace → belt → ingots, animated, with a
      live assay screen and the chain written out. WORKSHOP: stores on shelves (bars ≈ 0.5 t, m³ from density,
      element tiles), recipes with ✓/✗ needs, parts fly onto the bench and are welded into the finished part
- [x] Science data for every ore and product: `src/data/minerals_info.json`; drawing: `src/render/MineralArt.gd`
- [x] Cargo lots now record `from` (body) and `site` (landing site) in `ShipState.add_cargo`
- [x] Ship's Comms (`src/scenes/CommsPanel.gd`) is a console: sender portraits on a video feed, glowing unread
      rows with JOB / PAID / LEAD tags, a reading screen, mission cards (target world via PlanetShade, reward,
      a progress bar per need, WHERE mini-map of Sol orbits or the galaxy with a pin, COMPLETE stamp) and a main
      quest card (nine clue lights, latest lead). Inbox / Quests / Archive logic unchanged
- [x] Demo flags: `-- --door=trade --depotdemo`, `-- --commsdemo`. Clips: `docs/depot-refinery-workshop.mp4`,
      `docs/ships-comms-console.mp4`. Gemini prompts for painted samples and frames: `docs/depot-comms-art-prompts.md`
- [x] 19 Dec: painted art in use. Ore and product samples (B1, B2, cut by the planning session); the refinery strip (B3)
      and workshop wall (B4) are the backdrops, with the belts, furnace glow, smoke, batches, shelf stock and bench
      parts animated on top; the comms console (B5) frames the comms screen and the video-feed frame (B6) holds
      every sender portrait. 175 tests pass, smoke run 0 SCRIPT ERROR. Clips re-recorded
- 151 tests pass, smoke run 0 SCRIPT ERROR. Not checked: web/APK builds, touch input on the new rooms,
  the planet shader thumbnails inside scroll lists on phones

## 18 Dec 2026 (evening): HD-2D boarding (Claude, cloud session)
Branch `claude/boarding-hd2d`. Owner feedback: "the FTL mode is a mess, the characters look like cardboard… ship vs ship".
- [x] Crew are pixel-art sprites with 8 facing directions (idle, walk, shoot/use, hit, down) standing in the lit rooms
      (`src/render/PixelSprite3D.gd`, `pixel_sprite.gdshader`). Y billboard, nearest pixels, fixed pixel scale,
      1 px team outline, soft floor shadow. The row is picked from heading against the camera, so turning the view turns them.
- [x] Placeholders: `tools/pixelcrew/make_crew_sheets.py` → `art/crew_px/` (9 bodies, palette-indexed so every
      person gets their own skin, hair and post colour). `src/render/PixelCrew.gd` loads the owner's Gemini sheets
      from `art/crew_sheets/` first. Prompts: `docs/gemini-crew-sprites.md`
- [x] One diorama: both ships side by side at the same scale on dark plinths (hull models hidden), boarding tube
      and grapples between them, ours framed teal, the enemy framed red and named. Q / E turn the camera 90°,
      the wheel zooms at the pointer, middle-drag or arrow keys pan. Warm and cool room lights, tilt-shift, door sills
      (green open, amber shut, red sealed), one plate per room with its system icon (plates never overlap)
- [x] One HUD: status strip (ours left, theirs right), then reactor, crew cards and log in their own boxes
- [x] Myth-style control: drag a box to pick a squad (shift adds), right-click to move or attack, T for line or
      wedge, move markers, target rings, tracers with muzzle flares, sparks and knock-back. Rules and maths unchanged.
      The old 2D view is still there with `--2d`
- [x] Planning-session fixes: the controls line fades after 6 s (T shows it again); room plates sit above the crew;
      zoomed in, the ship frames fade and C frames the squad's rooms tightly; turned 90° the camera fits one ship;
      boarders walk to the airlock, run the tube (the same 2 s crossing) and walk from the far airlock to their room
      (crossings take a little longer in the 3D view; the old 2D view and its teleport are unchanged)
- [x] Recorded demo `-- --fightdemo --contact=raiders --closedemo --hd2ddemo --nokillcam`; clip `docs/hd2d-boarding.mp4`
- 157 tests pass (6 new: facing rows, sheets for every race, Gemini grid cutting); smoke run 0 script errors
- Not tested: touch screens with the new box select (taps still select, and tapping a room or foe still orders),
  the web build and the APK, frame rate on phones (one viewport now instead of one per fighter, so it should be faster)

## 19 Dec 2026 — geography and fauna (Claude, branch `claude/flight-landing`, plan `docs/geography-fauna-plan.md`)
- [x] A. Landforms from the height map: plateau, canyon (terraced walls, layer age = depth ÷ rate), delta, lake,
      dunes (grip × 0.6), glacier/ice cap (grip × 0.55), volcano with caldera. Site temperature from latitude and
      the 6.5 °C/km lapse rate. `docs/landforms.png`; dev aid `--surfdemo --classtable`
- [x] B. Biomes from a Whittaker table (mean °C × wetness from the sea and the rain belts): 11 biomes plus wetland;
      trees in groves block the rover; BIOMES layer on the orbit map. `docs/biomes.png`
- [x] C. Fauna by biome and landform; numbers follow the 10% rule and Kleiber's law (`src/sim/Ecology.gd`, tested);
      bodies scale with g (square–cube) and climate (Bergmann, Allen); 7 new species (drawn in code until painted;
      Gemini prompts sent to the planning session); field guide (G) with the site's energy pyramid, tiered.
      `docs/fauna.png`
- [x] D. Contours (500 m, bold every 2 km), longitude labels, Support hover coordinates; FLOW traces water downhill
      to the sea or a hollow and marks the placer spot (Stretch: guess it first); placer gravel and evaporite salts
      on the ground; five new side quests (delta below 200 m, plateau above 2 km at 30° N, grassland census,
      placer, salt flats). `docs/geo-skills.png`
- Owed: painted art for fauna 9–15; CommsPanel's "BESTIARY (n of 9)" should count life.json; field-guide clicks by
  touch; frame rate with trees and herds on phones; web and APK builds

## 20 Dec 2026 — colonies and the Federation story (Claude, branch `claude/depot-comms`, plan §6–7)
- [x] Colonies, first version (`src/sim/Colonies.gd`, saved in `StoryState.colonies`): build a **colony kit** at the
      workshop (3 t steel, 1.5 t glass, 0.5 t titanium, 0.5 t magnesium), land on and survey a world, then found a colony
      from Comms → COLONIES while in orbit. Open-air if the world passes the four habitability tests, domed otherwise;
      not on Earth, gas giants or worlds too hot or cold. Logistic growth (100 settlers, K 20,000 open / 2,000 domed,
      ×1.5 where plants grow; r 4% / 2% a day). Water worlds make fuel (made − used = spare, 30-day store), dry worlds
      dig ore; Collect when there. Each colony widens Sol's **sphere of influence** on the star map;
      `Colonies.influence_value()` is the number for race stances. Maths by tier: rule of 70 (Support), ΔP = rP(1 − P/K)
      (Core), P(t) with e^(−rt) (Stretch); freighter time t = d ÷ v
- [x] Story confirmed by the owner: the old Galactic Federation and its fall, in the intro (two new slides),
      story.json (backstory notes, the Forebears and Kindling clues, the Coalition ending) and four comms messages
- Screenshots: `docs/colonies-comms.png`, `docs/colonies-starmap.png`, `docs/federation-intro.png`,
  `docs/federation-comms.png`. Flags: `-- --commsdemo --colonydemo`, `-- --tradedemo --colonymap`, `-- --introdemo`
- Not yet: colonies supplying parts and crew, freighters that carry supply home, colonies round other stars from the
  star map without orbiting (found from OrbitalScan's comms for now), race reactions to influence (fight/build chat)

## 19 Dec 2026 (evening): close fight as the strongest part (Claude, cloud session)
Owner: "the FTL [boarding] with new characters is our weakest point".
- [x] Action camera: close on the room where the crews meet (about 3.5×, the crew are big pixel figures), cutting to
      the other ship for big events (missile, breach, fire, a system knocked out; one cut every few seconds at most).
      O: overview of both ships. Moving the camera yourself pauses the director for 6 s
- [x] Every hit visible: swing arcs, hit flash, knock-back, outlined damage numbers, health bars; fallen crew stay down.
      Race attacks: Krellid three-strike flurry, Vaurak heavy blow (long wind-up, big push, camera shake), Sylvari double strike
- [x] Events with results: hull hits burst and shake; broken systems spit sparks, the plate says KNOCKED OUT and the icon
      greys; an air bar on every room plate drains through a breach; an idle crew member runs to fix a broken,
      burning or holed room. Soaked shots flash the shield bubble; misses fly over; neither fills the log any more
- [x] Pace (rule change): boarders run to and from the airlock (×1.8), the tube takes 1.2 s; clash damage ×1.8 (`CLASH`),
      so a boarder is in a fight in about 5 s and a 1-on-1 ends in seconds
- [x] [?] "Who wins a clash?": live numbers of the fighters on screen, Support (sentences) / Core (damage per second
      and time = health ÷ damage) / Stretch (compare both times, n fighters, stance)
- [x] Repel (A) now counts boarders still walking in at the room they are heading for
- [x] Clips: `docs/hd2d-boarding.mp4` (our squad boards the Vaurak skiff), `docs/hd2d-close-combat.mp4` (Krellid boarders
      on our ship, defended). Demo flags: `-- --fightdemo --contact=<id> --closedemo --hd2ddemo [--defend] --nokillcam`
- 200 tests, hangar suite 85, smoke 0 script errors
- Balance note for the owner: a four-crew boarding party beats the Vaurak skiff but loses to Krellid early (claws)

## 20 Dec 2026: RTS boarding and ruin dungeons (Claude, cloud session)
Owner's new direction: FTL-style room combat is gone (space fights are decided in space). The HD-2D assets are now used for
**boarding** (an RTS) and **ruins** (dungeons with fog of war). Plan approved: `docs/boarding-ruins-plan.md`; all 8 steps are built.
- [x] Boarding: ship guns, missiles, shields and the reactor panel removed. The hand-off is `Boarding.start` / `Boarding.finish`,
      with a result {outcome, prize, crew_hurt, salvage_t}
- [x] Orders: hold, retreat, queued moves, saved squads, ALL; controller and touch
- [x] Cover (×0.5 gunfire), flanking (×1.25), doorway chokepoints, race traits in the rules
- [x] Objectives: capture (hold their bridge 10 s), reactor bonus, defend, rescue, salvage; retreat breaks away
- [x] Ruins: seeded generator (rooms, corridors, doors), fog of war, map with grid and scale bar, Forebear and Federation styles
- [x] Traps (plate, timed field, weak floor), hazards (thin air, radiation, flooding), locks opened by a key or a puzzle
      (reflection, sequences, binary, power bars, moments; 2/3/4 options by tier)
- [x] One artefact per ruin (designs, XP, licences), the two clue ruins, Federation archives in COMMS (language needed
      for the full text), ruin state in the save (`StoryState.ruins`, `archives`)
- Tests: run_tests 237, boarding scene suite 25, ruin scene suite 18, hangar 85, smoke 0 script errors
- Clips: `docs/boarding-ruins-overview.mp4` (2 min 17 s)
- Still to wire (other sessions): BOARD button → `Boarding.start`, `Encounter.boarding_done`; "Enter ruins" on the rover

## 22 Dec 2026 (night): brighter starport, livelier walking, fast rover, weapons, armour and loot (branch `claude/depot-comms`)
Owner: starport too dark, walking stiff, rover too slow and still the old model, nobody holds a weapon, wants loot like the looter games.
- [x] **Starport**: cream, brass and olive textures (`tools/env/make_starport.py` → `STARPORT-*.jpg`), brighter light, planters, benches
- [x] **Walking** (`Fighter3D._life`): hips and shoulders counter-turn, arms swing, lean into starts and turns, at-ease stance
- [x] **Rover**: 30 m/s (was 12), boost (Shift / BOOST), downthrusters so grip = μ × (m g + D), quick steering, steers in the air,
      brakes when you let go, small rocks burst, scanner 110 m. Drawn live as the hangar's painted model with its fitted parts (`RoverView3D.gd`)
- [x] **Weapons** (`gear.json`, `Gear.gd`, `GearModel.gd`): 15 weapon families × 8 tiers (swords, greatswords, pikes, batons, power fists, shields,
      pistols, arc pistols, sprayers, rifles, long rifles, heavies, launchers, throwing discs, canisters) plus the foam gun, all visible in the hand; foes armed too
- [x] **Armour**: head, body and legs, 8 tiers each, fitted to each people's own body
- [x] **Loot**: five rarities, 17 abilities, one or two on each piece. Ids look like `rifle_t4~3.burn.long`. Drops from boarding, ruin foes, caches and vaults;
      `LootCard.gd` shows them; the **Armoury** (`Armoury.gd`, from Personnel) equips, compares (with the sums at each tier), buys and sells
- Clip: `docs/gear-rover-station.mp4`. Demo flags: `--door=armoury --armourydemo`, `--roverdemo --drivedemo`, `demo_boarding.tscn --boardone --firefight`, `demo_walk.tscn`
- Owed: Gemini set D (`docs/gear-station-art-prompts.md`); balance by the owner (starting crew now carry basic weapons); frame rate on phones; web and APK builds

## Next
- Owner checks the HD-2D look (`docs/hd2d-close-combat.mp4`) and the animation tests (`docs/anim-test2-*.mp4`)
- Rig for the Pyre (no painted body yet: Drive prompts written); front and back rigs (build plan step 7)
- The other seven enemy hulls (owner paints with the Drive prompts; Claude builds the 3D hulls)
- Design questions for the owner: is early money too easy? (test pilots: 16–27k MU by day 35–38, mostly
  clue bounties; tier-5 gear costs about 64k); can enemy boarders be killed or only knocked out?
  is the prisoner penalty (cargo + 25% of money) right? how fast should weapon tiers unlock?

## Owed checks (owner's PC)
- Battle Practice dark panel and return to title
- 16 of the 17 new rigs on the deck; the orbital-scan globe; shaders in the web build
- The Vanguard yard row and buy button; system damage on screen
- New: the boarding plan panel and prize panel on screen; HD-2D fighters in the web build
  (one small viewport per fighter: check the frame rate on phones); the finisher cam's slow motion
  on a phone
- Web and APK builds are behind: nothing after commit 980e373a is live
