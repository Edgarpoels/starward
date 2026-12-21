# Plan: RTS boarding and ruin dungeons (HD-2D)

For the owner to approve before building. It follows `docs/next-phase-plan.md` §2: the HD-2D sprites
and rooms are used only for **boarding** (an isometric RTS mode) and **ruins** (dungeons with
fog-of-war mapping). Ship-to-ship room combat is gone; space fights are decided in space.

## 1. Controls (one scheme, three inputs)
| Action | Mouse + keys | Touch | Controller |
|---|---|---|---|
| Select one / add | click / shift-click | tap / tap a card | stick cursor + A / X adds |
| Squad box | drag | two-finger drag, or the **ALL** card | hold A and sweep |
| Move (in formation) | right-click floor | tap the floor with a squad picked | B on the floor |
| Attack | right-click a foe | tap a foe | B on a foe |
| Hold (guard a doorway) | H | HOLD button | Y |
| Retreat (to the airlock or entrance) | R | RETREAT button | hold Y |
| Formation (line / wedge / column) | T | button | d-pad down |
| Pause and order | Space (orders still work while paused) | ❚❚ button | Start |
| Squads 1–3 | Ctrl+1 saves, 1 recalls | squad tabs | d-pad left/right |

Orders queue with shift (move here, then there). Each order shows a marker; each unit has a ring, a health bar and an order line.

## 2. Camera
One isometric diorama camera (the current HD-2D one): pitch fixed at about 52°, turned in 90° steps (Q/E or the shoulder buttons).
- **Zoom** from the room (about 3.5×) out to the whole deck. The wheel, pinch or the triggers control it.
- **Follow:** the action camera holds on the biggest clash and cuts to events (an alarm, a door blown, a squad member down). F follows the picked unit and O shows the overview.
- Any manual move pauses the director for 6 s.
- Tilt-shift and room tones stay. Walls in front of a unit fade (cutaway) so nobody is hidden.

## 3. Squad orders and AI
- **Cover:** consoles, crates and door frames are cover tiles. A unit in cover takes −50% from guns (not melee). A shield icon shows on cover.
- **Doors:**
  - open, shut, sealed (kit), cut (cutters take time) or blown (breach charge: stun inside, air loss);
  - a door is a chokepoint, where only one attacker per side can melee through;
  - holding a door in guard stance gives the first blow (the existing rule).
- **Flanking:** hits from the side or rear of a unit facing a foe deal +25% and ignore cover. The facing comes from the sprite's heading, already tracked.
- **AI:**
  - foes defend objectives, fall back to chokepoints when outnumbered, call reinforcements from the next room, and surrender when morale breaks (existing);
  - our idle units hold, return fire and auto-repair (existing).
- **Race traits in RTS:**
  - **Krellid flurry:** three quick hits, weak against armour; best on lightly armoured foes in the open.
  - **Vaurak heavy blow:** a slow wind-up that can be interrupted, then a big knock-back that can push a foe out of a doorway (breaks a hold).
  - **Sylvari double strike:** fast and agile, +1 tile of movement.
  - **Aethel:** pulse-stun in a small radius.
  - **Oort:** suit armour; no air loss.
  - **Pyre:** heat aura that ignites fires.
  - **Humans:** best with guns and kit.

## 4. Boarding flow
- **Start (hand-off from the fight session):**
  - the enemy's shields are at 0 (or the ship is dead in space), we are inside pod range, and the player chooses BOARD;
  - or they board us when our shields are down.
  - `Encounter` calls `Boarding.start({contact, side: "attack"|"defend", party, their_crew, gear, ship_state})`. The ship state carries the hull damage from the space fight: damaged rooms start broken, with sparks, fire or a breach.
- **Objectives** (one main, one optional):
  - **Capture the bridge:** hold it for 10 s.
  - **Disable the reactor:** the ship goes dead in space; that is a prize.
  - **Rescue:** reach prisoners or a crashed crew and lead them to the airlock.
  - **Salvage:** carry cargo crates to the airlock under a time limit.
  - **Defend:** keep them off our bridge and reactor.
- **Result back to the space fight and the story:**
  - `Boarding.finish({outcome: captured|disabled|repelled|lost|retreated, prize, crew_hurt, salvage_t})`;
  - captured gives the prize panel (existing);
  - disabled leaves the enemy dead in space;
  - repelled sends us back to the space fight with the enemy still crewed;
  - lost costs crew (they wake in the medbay) and cargo, as the existing last-stand rule does;
  - combat XP and deeds (wins, captures) feed the Combat licence.

## 5. Ruins (dungeons)
- **Entry:** a landing site with `ruin` (or a rover thermal-pulse find, "regular structures") gives **Enter ruins** in place of today's one-click find. The rover parks at the entrance and the party walks in.
- **Generation:** seeded by world id, so a ruin is the same on every visit.
  - BSP rooms on a tile grid, joined by corridors (a spanning tree plus 15% extra loops);
  - 8–20 rooms by difficulty and distance from Sol;
  - room kinds: hall, vault, archive, machine room, collapsed area, shrine;
  - **Forebear** ruins: crystal and stone, rings and machines; **Federation** ruins: metal, terminals and archives.
- **Two kinds of ruin** (the owner's confirmed backstory):

| | Forebear ruins (ancient) | Federation ruins (about 200 years old) |
|---|---|---|
| What they were | Forebear machine halls and shrines, older than any living race | Federation outposts, embassies, relay stations and labs, abandoned when the Federation crumbled over Forebear relics |
| Look (room kit) | crystal and stone, rings, glowing machines, no straight corridors | metal decks, bulkheads, terminals, flags of the member races; some looted or burnt |
| Where | far worlds and old suns; deeper and harder further from Sol | along the old trade routes and frontiers, some inside races' territory; nearer Sol is the Union's own abandoned posts |
| Dangers | guardian machines, energy fields, puzzles in Forebear logic (rings, light, resonance) | failing power, thin air, collapsed decks, scavengers or squatters of the races that broke away, old security drones |
| What you find | an ARTEFACT_DESIGNS artefact; Forebear carvings and the existing clues (the ring of machines, the 0.3° aiming dial) | **Federation archives**: logs and records that hold clues to the Kindling and to why the Federation fell (who took which relic); member-race keys and charts that can open alliances (next-phase plan §5) |
| Puzzles | beam angles, resonance and number patterns | power routing (reactor bars), terminal passwords in the member races' scripts (Krellid numbers, Aethel binary), door codes found in other rooms |

  - Archive finds go to the Captain's Log as a new **Federation** thread beside the Kindling clues. Some need a crew member who speaks that race's language (the existing language skill) to read in full.
  - A world's `ruin` entry gets a `kind`: `forebear` or `federation`. Today's two ruins stay Forebear.
- **Doors and traps:**
  - doors: locked doors need a key from another room, or a puzzle;
  - traps: pressure plates (darts and stun), collapsing floor, energy fields timed in seconds;
  - hazards: thin air (a suit-air timer), radiation (dose rate), flooding, unstable ceilings (quake link).
- **Puzzles** (maths in the scene): aim a light beam (angle of reflection); balance a lever (moments, F × d); a sequence lock (Krellid number patterns, Aethel binary, the existing language systems); power routing (bars, like the reactor).
- **Map and fog of war:**
  - tiles start unknown;
  - line of sight reveals them;
  - the map keeps what has been seen (walls, doors, traps once spotted, loot);
  - a map panel (M) shows the explored plan with a grid and a scale bar;
  - ruins can be left and re-entered; the map is saved.
- **Rewards:**
  - one **artefact** per ruin, from `ARTEFACT_DESIGNS` (+100 track XP; two in a track earn its licence: the peaceful road);
  - clue items (the existing Forebear clues: carvings, the 0.3° aiming dial);
  - Federation archives (the story in §7);
  - samples and salvage.
  - Hostiles are guardian machines or squatters (scavengers of other races), and some ruins have none.

## 6. Maths in the scene (Support / Core / Stretch, on [?] cards with live numbers)
| Topic | Support | Core | Stretch |
|---|---|---|---|
| Clash time | "about 4 s to put them down" | t = health ÷ damage per second | compare both times; n fighters; flanking ×1.25 |
| Air loss through a breach | "the bar is draining" | air left = start − rate × t | rate ∝ hole area and pressure; time to empty |
| Grid distance | count tiles | steps = \|Δx\| + \|Δy\| (doors only on the grid) | Pythagoras for line of sight; path vs straight line |
| Map scale | "1 tile = 2 m" | real distance = tiles × 2 m | ratio and the scale bar; area of rooms |
| Cover and odds | "cover halves hits" | damage × 0.5 | expected damage = chance × damage |
| Puzzles | guided | the angle, moment or sequence rule | free solve; then explain why |

## 7. Reuse and remove
- **Reuse:**
  - `PixelSprite3D`, `PixelCrew` and the Gemini sheets, `pixel_sprite.gdshader`;
  - the diorama camera, the action director, tilt-shift, room tones, door sills, plates, markers, arcs, sparks and damage numbers;
  - squad selection, formations and right-click orders;
  - from `CloseCombat`: the fight rules (`_fight`, `Gear.dps`, stances, zero g, foam, stun, door seals and breaches, air), the boarding tube, auto-repair and the clash card.
- **Remove:**
  - from `CloseCombat` and the HUD: ship guns and room-targeting, missiles, shield and charge bars, the reactor power panel (`_side_step` gun and shield parts, `_shoot`, `_pbtn`);
  - VENT stays only as a defender's tool.
- **Split:** `CloseCombat.gd` (2 900 lines) becomes `TacticalMap` (shared: grid, pathing, units, orders, fight rules), `Boarding` (ship decks, objectives, hand-off) and `Ruin` (generator, fog, traps, puzzles, loot). `CombatView3D` becomes `TacticalView3D`, driven by a tile map instead of `Ship3D` only. Ruin rooms are built from a kit: floor, wall, door, pillar and debris.

## 8. Steps in order (each with its tests)
1. **Split and strip.** TacticalMap, Boarding and TacticalView3D; ship-gun parts removed.
   - Tests: old fight rules give the same damage; a boarding demo runs; smoke run; clip.
2. **Orders.** Hold, retreat, queued moves, squad hot-keys; touch and controller mapping.
   - Tests: orders on a fixed map reach the tiles; a held door blocks; a touch tap gives a move.
3. **Cover, flanking and chokepoints, plus race traits.**
   - Tests: cover halves gun damage; a flank adds 25%; a Vaurak blow pushes a holder out; the Krellid flurry is weaker against armour.
4. **Boarding flow and hand-off** (with the fight session).
   - Tests: start from shields at 0; each objective wins and loses; the result reaches Encounter and the story; autoplay finishes a career.
5. **Ruin generator, plus fog and the map panel.**
   - Tests: the same seed gives the same map; every room is reachable; seen tiles persist; Manhattan distance; the scale bar.
6. **Traps, hazards and puzzles.**
   - Tests: each trap triggers and can be disarmed; the air timer follows rate × t; each puzzle has a solution and wrong answers fail.
7. **Artefacts and story.**
   - Tests: one artefact per ruin; XP and licence follow `ARTEFACT_DESIGNS`; the clue flags are the same as today's; Federation archives add log entries and need the right language for the full text.
8. **Clips and owner checks:** web, APK, phone frame rate, touch.

## Hand-off to agree with the fight session
- **Into boarding:** Encounter shows the BOARD button when `them.shield <= 0` and range ≤ `POD_RANGE`, or when we are dead in space and they board. It then calls `Boarding.start(...)` with the contact, both crews and gear, and damaged rooms from hull hits. Space time freezes.
- **Out of boarding:** `Boarding.finish(result)` returns to Encounter, which applies the outcome (prize, dead in space, repelled, or lost), and resumes the space fight if it isn't over.
- The fight session owns the space side and the BOARD button. This session owns everything between `start` and `finish`.

## Feel (owner's references, 20 Dec): mood and mechanics only
The owner's references are *Aliens*, *Myth II* and *Diablo 2*. We take the **feel and the mechanics** only: no names,
characters, art, music or levels. Starward keeps its own look, and the maths stays in the scene by tier.

| Feel | What we build | Maths in the scene | Step |
|---|---|---|---|
| Diablo: a way home | EXIT at the ruin entrance, and a recall button that walks the party back to it | — | 9 (now) |
| Diablo: champion packs | guardian constructs (Forebear) and scavengers of the local race (Federation) in about a third of ruins, guarding the find, with a named trait per pack | clash time = health ÷ damage per second | 9 (now) |
| Diablo: light radius | the party's sight radius in the fog (6 tiles) | grid distance | done (5) |
| Diablo: click to move, automap | click to walk; the map (M) fills in as you explore | scale bar | done (5) |
| Aliens: motion tracker | a radar with pings that speed up as contacts close, plus callouts ("Movement! 12 m and closing") | time to contact = d ÷ v | 10 |
| Aliens: darkness | dark ruins, torch and helmet-light cones, red emergency lamps on dead ships | — | 10 |
| Aliens: welding doors | seal (exists) or weld a door; the enemy cuts through | time to cut = door strength ÷ cutting rate | 10 |
| Myth: briefing | a short screen before boarding or a ruin: the objective and what is known of the map | — | 10 |
| Aliens: sentry guns | deployable sentries with limited rounds | rounds ÷ fire rate = seconds of cover | 11 |
| Aliens: vents | swarms that come through vents on some decks | — | 11 |
| Myth: grenades and charges | arcs that bounce; knock-back and debris; friendly fire | range = v² sin 2θ ÷ g | 11 |
| Myth: high ground | raised platforms in ruins and catwalks on ships give gun range | range bonus by height | 12 |
| Myth: veterancy | survivors gain ranks that carry over; linked to the Combat track | XP to the next rank | 12 |
| Diablo: loot colours | common (white), rare (blue), Forebear (gold), Federation (teal) | value × rarity | 12 |
| Diablo: deeper levels | lifts or stairs to deeper levels; deeper is harder | danger by depth | 12 |

## Status (built 20 Dec, branch claude/boarding-hd2d)
All eight steps are built. Clips: `docs/boarding-step4.mp4`, `docs/ruins-step5.mp4`, `docs/ruins-step6.mp4`,
`docs/ruins-step7.mp4`, and all of them joined in `docs/boarding-ruins-overview.mp4`.

**Steps 9–12 (Feel):** EXIT and hostiles (`docs/ruins-step9-guardians.mp4`), the briefing, darkness,
tracker and welds (`docs/ruins-step10.mp4`), the sentry, grenades and vents (`docs/ruins-step11.mp4`), and
step 12 (`docs/ruins-step12.mp4`):
- **High ground:** a 1.2 m dais gives guns +1 square of range per metre above the target and ×1.15 damage when firing down.
- **Veterancy:** crew who win a fight, in a ruin or a boarding, gain a mission. Ranks are Recruit, Trained (2), Veteran (5) and Elite (9); each rank adds +5% damage and +5 health. Ranks show as gold chevrons in the ruin HUD.
- **Loot colours:** caches pay 200 MU × rarity (common ×1 in a white beam, rare ×3 in a blue one).
- **Deeper levels:** a lift in the find room goes down to levels 2 and 3. Each level is bigger and as hard as 3 ly further from Sol, and is saved under its own key (`world|L2`). EXIT on a deep level goes up the lift.
- The demo flag `--ruindeep` takes the lift after the find.

**Figures (owner's decision, 20 Dec):** boarding and ruins draw every fighter with the first painted, rigged
figures (`assets/deckcrew` via `RigSprite3D`, `CutoutRig`, `FightAnim`), through `RigFighter3D` and
`FighterSprites.make()`. The art in `assets/deckcrew` is only read. Crystal guardians and swarmers keep their
pixel sprites (they have no painted rig). `PixelCrew`, `PixelSprite3D` and `art/crew_px` / `art/crew_sheets`
stay in the repo for other games; `--pixelcrew` shows them again for comparison.
- One height in both modes: 1.9 m, just under the 2 m tile.
- The walk cycle is driven by distance, so feet don't slide; easing into and out of moving comes from FightAnim.
- Turning round narrows the figure to its edge and opens it the other way (0.14 s), with no 180° snap.
- Hits flash, flinch and push the figure back; the fallen fall and stay down.
- Figures are eased apart (0.8 m) but stay within 0.45 m of their spot. A figure whose spot is off the deck is drawn on the nearest floor tile.
- The camera eases its aim and distance in both modes.
- Before/after clip: `docs/figures-before-after.mp4`.

**Boarding inside one ship (owner, 20 Dec):** a boarding started with `Boarding.start(enc, {side})` is fought
inside one ship only, drawn like the ruins on that ship's fixed deck. "attack": their ship is disabled, so up to four of
ours come in at their airlock. "defend": ours is disabled, so up to four of theirs come in at ours. Only that deck is
drawn (no second ship, tube or frames), the camera follows our people, and fog of war from our crew's sight hides
their crew and the names of unseen rooms (their crew count shows as "?"). The old two-ship diorama remains for
Encounter's current BOARD button until the fight session switches to `Boarding.start` (`--diorama` forces it).
Demo: `godot --path . res://tests/demo_boarding.tscn -- --boardone [--defend]`; clips `docs/boarding-attack.mp4` and `docs/boarding-defend.mp4`.

**X-COM squad (owner, 20 Dec):** up to 8 deployed: officers and fighters, fit crew only (ShipState.deployable()
when the roster has it). The ruin briefing lets you leave names behind. A boarding takes up to 8 (params
`squad: [names]` to pick). On defence, whoever is aboard and fit fights.
- At 0 health one of ours is downed (`src/sim/Downed.gd`). The bleed-out clock is ShipState.BLEED_OUT_S for the
  tier (fallback: core 20 s, stretch 12 s, Support never). A squadmate beside them for 3 s stabilises them, and
  they come home wounded. If the clock runs out, they are killed.
- The bar over the downed shows the time left and the reach sum: distance ÷ speed against the time left.
- After the fight there is a squad report (fit / wounded with medbay days / killed), written to the roster through
  ShipState.downed / wound / kill. The captain is always got out.
- Clip: `docs/boarding-casualty.mp4` (`tests/demo_boarding.tscn -- --boardone --casualty`).

**Feel fixes (owner's feedback on the casualty clip, 20 Dec):** shared by boarding and ruins (`src/sim/Locomotion.gd`, `Tactics.melee_step`).
- Movement: speed ramps up over 0.45 s and eases down over 0.3 s before the end of the path. Turning is limited to 540°/s, so they turn first and then go. Walk is 1.4 m/s and run 3.5 m/s; they run only when ordered, under fire, recalling, or when a hostile is in sight. The rig plays a walk below 2 m/s and a run above, and its cycle follows the distance walked.
- No stacking: everyone on a tile has their own place (2 side by side, 3 in a triangle, 4 in a square, more on a ring; at least 0.7 m apart). Neighbours on other tiles are eased apart. Doorways take one figure at a time (the rest wait, at most 1.5 s). The downed keep their place as obstacles.
- Melee: fights are one-on-one where possible. Each pair squares up at arm's length (1.1 m), with a thin line between their feet. Every blow has a 0.3 s wind-up that the figure plays, then lands as a hit (flash, flinch or stagger, knock-back, number, a log line such as "Rin hits Vaurak 2 (−12)") or a miss the foe blocks or dodges. Swings come every 1.6 s, staggered between pairs. Average damage per second is unchanged.
- Clip: `docs/feel-before-after.mp4` (side by side, 1× speed), from `tests/demo_boarding.tscn -- --boardone --duel`.

**Forebear stone (Gemini art, claude/gemini-art ac33665: assets/ruins):** `src/render/RuinStone.gd`.
- The ship kit's floors and walls give way to stone. Floors mix slabs (floor_a) and octagons (floor_b) per room; rubble covers the entrance, collapsed rooms and some corridors. Walls are glyph blocks, carved pillars or meander friezes (wall_a/b/c) per room. Everything is tinted by the existing teal and violet lamps.
- Corner props in larger rooms (obelisk, urns, stele, broken pillar, statue, fallen column, basin, altar) are billboards with blob shadows. They block their tile, which is taken off the walking grid; never a door, console, find, cache, trap, vent, lift, dais, foe's start or the entrance.
- The crystal shrine marks the find; chests (common) and sarcophagi (rare) are the caches. Props show once a tile next to them has been seen.
- Federation ruins keep the station look (Gemini made no Federation set); `--nostone` turns the stone off.
- Clip: `docs/ruins-stone.mp4` (1× speed).

**Tests:**
- `tests/run_tests.gd`: the ruin generator, fog of war, traps, hazards, puzzles, locks, finds and archives.
- `tests/test_boarding.tscn`: orders, cover and flanking, objectives. Run it as a scene so the autoloads are present.
- `tests/test_ruins.tscn`: traps, locks, puzzles, keys, thin air, artefacts, archives, saving.

```
godot --headless --path . --fixed-fps 30 res://tests/test_boarding.tscn -- --boardtest
godot --headless --path . --fixed-fps 30 res://tests/test_ruins.tscn -- --ruintest
```

**Demos:**
- `-- --fightdemo --contact=vaurak_early --closedemo --hd2ddemo --nokillcam`: boarding, ending in a bridge capture.
- `-- --ruindemo [--ruinkind=federation] [--ruinrooms=8] [--ruinworld=<id>]`: a ruin.

**Hand-offs still with other sessions:**
- **Fight session:** add `boarding_done(result)` to `Encounter` and call `Boarding.start(enc, {...})` from the BOARD button once shields are at 0. Until then the old `close_done` path works.
- **Rover/flight session:** an "Enter ruins" button at a ruin find. It sets `GameState.ctx["ruin"] = {world, kind, rooms, clue}` and opens `RuinExplore`, plus a way back to the rover.

**Owner checks (not possible in the cloud):**
- web build and APK;
- frame rate on a phone (boarding and ruins);
- touch: tap to select and order, the ALL / HOLD / RETREAT buttons, the puzzle buttons;
- a real controller (stick cursor, A/B/X/Y);
- how the Gemini crew sheets look at the ruin zoom.
