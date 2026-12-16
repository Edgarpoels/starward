# Starward build plan — from 16 Dec 2026

Follows docs/gameplay-audit-2026-12-16.md. Each step ends with: tests 120/120, smoke clean,
a recording looked at, a local commit. Publish to the web after steps 1, 3 and 6.

## Pace check (numbers from the code, not from a stopwatch on the old games)
| | Starward now | The inspiration's feel | Verdict |
|---|---|---|---|
| Player ship in a fight | top 190 m/s, arena 2400 m (13 s to cross), full turn in 1.1-2.1 s | quick, twitchy duel | matches |
| Enemy ships | top 77-121 m/s, full turn 3-9 s | as nimble as the player | too slow |
| Length of a fight | Claim-jumper needs 32+ clean laser hits (1 a second, full power only inside 120 m): 1.5-3 min. Union cruiser: 5 min or more | 30-90 s a duel | too long |
| Flight in the Solar System | 2.5 ship-hours a second, steer or free mode | brisk | matches (not timed end to end) |
| Rover | real drag and rolling physics | slow and careful by design | matches |

## Steps
1. **Fight pace.** Time each of the 5 practice fights with the auto-pilot. Aim: 45-90 s for the
   first three, 2-3 min for the cruiser. Levers: laser full-power range, pulse energy, enemy
   turn rate and top speed (ENEMY_K), shield recharge.
2. **Race weapons and tactics.** One own trick per race: Krellid swarm drones, Aethel long beam,
   Vaurak ram and grapple, Sylvari spore mines, Oort decoys, Pyre heat lance, Terran missiles.
   Each gets a [?] card on the physics behind it.
3. **Choose your ship in Battle Practice** (3 hulls: light, balanced, heavy).
4. **System damage and power sharing.** Engines, shields and weapons can each be hit; the
   engineer repairs; a power dial shares reactor MW between them (energy-budget teaching).
5. **More talk per race** and a clue log the player can reopen.
6. **Trade depth**: prices by race and distance, 20+ contracts.
7. **Walks**: rig the standing crew and the up/down directions; see eased stop and hear footfalls.
8. Ally escorts; text-choice events between stars.

## Owed checks
- Battle Practice: dark panel and return to title, on screen.
- 16 of the 17 new rigs on the deck; orbital-scan globe; shaders in the web build.
- Web build is behind: everything after commit 3b3f51e is not live.
