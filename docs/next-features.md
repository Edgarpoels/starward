# Starward — next features (owner's list, 16 Dec 2026)

## What already exists
- **Experience:** every officer has 5 skills with levels and XP; race caps and learn rates.
- **Mining:** rover thermal pulse finds deposits, E mines them into cargo (Engineering and drill speed matter).
- **Scanning / analysing:** orbital SCAN, ANALYSE (spectrometer, mineral density, Science level reads names), MAP with mineral overlay, entry planner.
- **Habitable zone:** maths exists (`PhysicsEconomy.habitable_zone`) but the player can't tag planets.
- **Star systems:** 35 hand-placed stars.

## What is missing, and how I'd build it
| # | Feature | Plan | Size |
|---|---|---|---|
| 1 | **200+ star systems** | Keep the 35 story stars; GalaxyGenerator adds ~180 seeded systems in the same regions (spectral class, planets, minerals). The star map gets zoom and a sector grid. | M |
| 2 | **Survey log and habitable tagging** | Each body records how fully you've scanned it (orbit, analyse, landed). Tag a planet "habitable" from the scan; the [?] card checks it with the live numbers (zone distance, temperature, gravity, atmosphere). Correct tags sell to the Spaceport as colony data (MU plus XP). | M |
| 3 | **Mail and quest log** | A ship's comms inbox: main-quest mail drives the story beats already in story.json, and side-quest mail comes from contacts. The quest log shows active and done quests with their steps. | M |
| 4 | **Side quests** | About 12 to start: survey contracts, delivery runs, rescue a stranded ship, find a lost probe, catalogue fauna, chart a nebula. Built on contracts.json. | M |
| 5 | **Artefacts** | Rare finds on the rover (ruins from the old civilisations) give lore, translation boosts and unique modules. Each one is tied to a history fragment. | S–M |
| 6 | **Fauna** | Creatures on life-bearing worlds: scan them on the rover to fill a bestiary (Science XP), and some are dangerous. Painted with Gemini. | M |
| 7 | **Crafting** | At the Spaceport workshop, refine ore into alloys (real chemistry: element ratios, mass balance on a [?] card), then build modules or upgrades from alloys and artefacts. | M |
| 8 | **History scenes** | Painted slide scenes like the intro (6–10 of them), unlocked by artefacts and clues: the old wars, the Pyre's origin, the first contact. | S each |
| 10 | **Upgrades you can see** | Draw the ship in layers: each installed module (engines, laser and missile mounts, armour plates, cargo pods, scanner dish, deflector glow) adds its own part to the ship in flight, in combat and on the deck. | M |
| 9 | **Isometric combat (trial)** | A second view of the FTL-style ship fight: an isometric ship with painted rooms and crew, the same simulation underneath. Built as a toggle so the current view stays until the trial is approved. | L |

## Suggested order
2 → 1 → 3/4 → 5/8 → 6 → 7 → 9, because survey tagging and more stars feed the quests, and artefacts feed the history scenes and crafting. The isometric trial can run in parallel at any time, since it only touches the combat view.
