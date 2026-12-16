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

## Not done yet / known gaps
- Web and Android builds need the Godot 4.3 export templates (~1 GB download, owner to allow). See docs/platforms.md.
- Crew in the 3D fight are still the Blender sprites; Gemini crew sheets per character not made yet.
- Enemy ships in 3D are kit hulls; hulls shaped from each race's Gemini art not made yet.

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

## Milestone 2 — next
Galaxy map (Orion Spur, Perseus, Sagittarius, Core), charged FTL jumps, wormholes,
proximity (≤100 km) FTL cutaway combat with Space pause, power routing, crew movement, O2/fire venting.

## Milestone 3
7 alien races with hails and ciphers, xenobiology, 4 endgame paths, audio, desktop/Web export.
