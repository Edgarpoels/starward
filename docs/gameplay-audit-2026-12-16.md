# Starward gameplay audit against its three inspirations — 16 Dec 2026

Basis: a read of the scene and data files (Encounter, SpaceFlight, StarMap, OrbitalScan,
RoverSurface, StarportDeck, contacts/modules/quests data), not a full playthrough.
Items marked (check) I have not confirmed in play.

## 1. Starflight 2 (explore, scan, land, trade, crew)

| What that kind of game does well | Starward now | Gap | Size |
|---|---|---|---|
| Starport hub with separate offices | Deck with doors: Personnel, Ship yard, Trade depot | Good match | none |
| Crew you train, with skills that matter | Crew creation, roles, skill XP (Engineering patches the hull) | Skills change few visible outcomes outside repair (check) | medium |
| Orbit scan, then pick a landing site | Orbital scan with terrain classes and sites | Good match | none |
| Surface vehicle: mine, catch life, find ruins | Rover surface, life, surface events | Only rover is driven; few "surprise" finds per world (check) | medium |
| Trade between races with different prices | Trade depot, cargo, contracts (6 only) | Thin: few contracts, no haggling, prices do not vary much by race | large |
| Messages and clues that point to the next place | Story clues and history scenes | Good; needs a readable clue log the player can re-open (check) | small |
| Fuel as the constant pressure | Fuel, tow charge on loss | Good match | none |

## 2. Star Control 2 (ship duels, talking to aliens, a deadline)

| What it does well | Starward now | Gap | Size |
|---|---|---|---|
| A battle mode you can play alone, straight from the menu | **Added today: Battle Practice, 5 opponents, nothing saved** | Player always flies the same ship | small |
| Every ship fights differently | **Corrected 16 Dec: already built.** Each race has its own weapon and trick: Terran point defence, Krellid stinger swarm, Sylvari spore pods and regrowing hull, Vaurak mass driver and afterburner, Aethel blink, Oort decoys, Pyre plasma and flare | The player is not told what the trick is before meeting it; no [?] card per trick (check) | small |
| Gravity well in the arena | Planet gravity and collisions in the fight | Good match | none |
| Distinct alien voices, long branching talks | Hail menu, trust, talk data (48 lines) | Short. Each race needs more lines and a clear personality | large |
| A clock that makes the galaxy change | Flare wave reaches Sol in 450 days | Good match; the wave should visibly swallow stars on the map (check) | small |
| Allies who join you | Standing with races | No ally ships or escorts yet | medium |

## 3. FTL (running the ship in a fight)

| What it does well | Starward now | Gap | Size |
|---|---|---|---|
| Power shared between systems | Shields up/down, weapons | No power sharing; the fight is flying and firing only | large |
| Crew at stations, fires, breaches, repairs mid-fight | Boarding fight (CloseCombat); repair only after the win | No damage to single systems during the fight | large |
| Pause to think | P pauses | Cannot give orders while paused (check) | small |
| Short runs with random events and a choice each jump | Encounters in flight, surface events | Few text-choice events between stars | medium |
| Upgrades you feel at once | Modules fitted at the yard | Good match | none |

## 4. Recommended order

1. ~~Race-specific weapons and tactics~~ already in the game (my first read missed them). Left: tell the player each trick on the scan, with a [?] card.
2. **System damage and power sharing** in a fight: engines, shields, weapons can each be hit and repaired by the engineer. This is also good physics teaching (energy budgets).
3. **More talk per race**, with a re-openable clue log.
4. **Trade depth**: prices by race and distance, more contracts.
5. Choose-your-ship in Battle Practice, then ally escorts.

## 5. Things Starward does that the three do not
- Real physics shown on the telemetry (mass, thrust, energy in MJ), with [?] cards.
- Real star names and a photo-real map; shaded planets.
- Support / Core / Stretch levels.
