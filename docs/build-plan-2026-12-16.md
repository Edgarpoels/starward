# Starward build plan — from 16 Dec 2026

Follows docs/gameplay-audit-2026-12-16.md. Each step ends with: tests 120/120, smoke clean,
a recording looked at, a local commit. Publish to the web after steps 1, 3 and 6.

## Pace check (numbers from the code, not from a stopwatch on the old games)
| | Starward now | The inspiration's feel | Verdict |
|---|---|---|---|
| Player ship in a fight | top 190 m/s, arena 2400 m (13 s to cross), full turn in 1.1-2.1 s | quick, twitchy duel | matches |
| Enemy ships | top 77-121 m/s, full turn 3-9 s | as nimble as the player | too slow |
| Length of a fight (timed, test pilot flying) | drone 14 s, Claim-jumper 100 s, Toll cruiser 91 s, Flare cutter 65 s, Union cruiser 101 s | 30-90 s a duel | matches |
| Flight in the Solar System | 2.5 ship-hours a second, steer or free mode | brisk | matches (not timed end to end) |
| Rover | real drag and rolling physics | slow and careful by design | matches |

## Steps
1. **Fight pace: done 16 Dec.** Timed with `--practicetime=<id>`. The pace was right; the practice ship was too weak for the three harder opponents (the pilot lost in 40-68 s), so it is now fitted to suit each one. Still open: enemies turn slowly (3-9 s a full turn).
1b. **Fight upgrades and the endgame ship: built 16 Dec.** Combat thrusters (classes 2-4), laser focusing mirror (1-3), laser capacitor bank (1-3) in the yard; Vanguard cruiser (60,000 MU, offered once the "toll_way" clue is known). Owed: its own painted picture (it uses the scout picture drawn 30% larger), and a look at the yard rows and the buy button on screen.
2. **Race weapons and tactics: already in the game** (found 16 Dec; the audit was corrected). Each trick is now named on the scan and has its own TRICK card (done 16 Dec).
3. **Choose your ship in Battle Practice: done 16 Dec** (scout, Vanguard, or best for the fight).
4. **Power sharing: done 16 Dec** (R cycles balanced / engines / shields / weapons, with a card). **System damage: done 16 Dec** (a hit through the shields can knock out engines, shield generator or laser until the engineer repairs it; not yet seen on screen). Engines, shields and weapons can each be hit; the
   engineer repairs; a power dial shares reactor MW between them (energy-budget teaching).
5. **More talk per race: 15 new questions added 16 Dec** (37 in all, four shown at a time). The clue log already exists (Captain's Log). Follow-up questions added (45 in all): a second question appears once the first is asked.
6. **Trade depth**: 16 contracts now (was 4). Prices by race: done 16 Dec (each race pays 70% more for what it is short of; sell the hold at any friendly star).
7. **Walks**: eased start and stop seen 16 Dec; four alien captains seen walking on the deck. Left: footfall sound not heard; the standing crew and the up/down directions still use painted frames (a rig for those needs new front and back art).
8. **Arrival events with two choices: six built 16 Dec** (40% of quiet arrivals). Enemy ships turn quicker (done). **Ally escorts: done 16 Dec** (a race at standing 60+ sends a small ship that fights beside you; a toggle in Battle Practice).

## Owed checks
- Battle Practice: dark panel and return to title, on screen.
- 16 of the 17 new rigs on the deck; orbital-scan globe; shaders in the web build.
- Web build is behind: everything after commit 3b3f51e is not live.


## Added after the plan was finished (16 Dec, evening)

- Crew skills count in fights (Navigator turn rate, Science officer laser range; both earn experience from a win).
- Twelve arrival events (was six).
- Flying lesson: the Target Drone practice walks a new player through turn, thrust, brake, fire, shields, power, one step at a time.
- Vanguard seen flying in the system view and in orbit (`--vanguard`).
- Practice score card; eight practice opponents (one per race trick).
- Hull repairs at friendly alien yards (1.5 times the Earth price, less for friends). Surface hazards stop at 10% hull.

## Open issue found 16 Dec (older than tonight)

The career test pilot (`-- --autoplay`) no longer reaches an ending: it arrives at the Kindling near day 100 with 7 or 8 clues and only the starter laser, attacks the Pyre flagship, loses twice and runs out of money. The same happens on the code of 16 Dec 15:48. PROGRESS says it once reached the breakthrough ending on day 273. **Cause found the same evening:** the Pyre flagship beat every ship the pilot could fly, even a scout with class 5 kit. Eased (hull 800 to 620 MJ, bolt 24 to 18 MJ, shield recharge 10 to 8 MW): now a class 5 scout wins in about 84 s, the Vanguard with class 5 kit in 30 s, the Vanguard with class 4 kit and an ally in 89 s. The Kindling screen now warns a weak ship. Still open, and a design decision for the owner: **money.** The pilot now tries to buy weapons first, but it never holds more than about 10,000 MU (day 100), while a class 5 laser and shields cost 64,000 MU and the Vanguard 60,000 MU. So the attack ending is out of reach for a captain who only explores. Either the late game must pay more (bigger contracts, flare-data grants, salvage), or the flagship must be eased again, or the game should steer players to the cure or coalition endings. A human who mines and trades earns more than the pilot; how much more has not been measured. Old next step: find which clue or purchase the pilot now misses (it buys no weapons at Sol), then check that a real player is steered to buy weapons before the Core.

**Decided by the owner 16 Dec, 21:30: "pay more late in the game". Done:** each flare scan pays 1,500 MU times its number (was a flat 1,500), and every clue pays a Science Council bounty of 2,000 MU times its number (clue 9 pays 18,000). The test pilot now holds about 115,000 MU by day 160, buys a class 5 laser and shields and reaches the breakthrough ending on day 157 (it still loses its first attack with the starter laser). Not measured: whether early money is now too easy for a human who also mines and trades.

## Battles rebuilt on the owner's word, 16 Dec 22:00

Owner: the battle map is too small, ships start too close, sometimes there should be no planet, and the camera should zoom far out and back in as the ships close.

- Arena 4,800 m across (was 2,400). Ships start about 2,300 m apart at opposite ends, with the planet between them.
- Run-in: beyond 700 m both sides get up to 170 m/s more top speed, so the approach takes about 10 s, then dogfight speeds apply.
- Camera zooms out to 0.07 (was 0.14) and in to 1.0 as the gap closes.
- Deep-space fights: no planet, no gravity, 14 rocks. Away from a charted world half the meetings are in open space. Battle Practice has a PLANET ON/OFF button. Balance flag `--deep`.
- A peaceful meeting now ends at 2,900 m (was 1,050 m, which ended every meeting at once in the new arena; caught by the career test).
- Fight times with the test pilot, run-in included: drone 69 s, claim-jumper 67 s, toll cruiser 84 s, flare cutter 50 s (deep), hex frigate 64 s (deep), Union cruiser 133 s.
- Career test: reaches the breakthrough ending, but on day 445 of 450 (it was day 157 before the arena change). It spends the time meeting Vaurak ships over and over to learn enough of their language for the Clan road clue. Cause found: not the arena. The pilot had stopped training its Communications officer (my fuel-reserve change), so it learned Vaurak too slowly. With the linguist trained first it reaches the ending on day 182.
- Smoke lesson: the count of SMOKE_OK lines does not show a parse error; always also count "SCRIPT ERROR" lines.
- Later the same evening: ships draw smaller at long range (so they grow all the way in), enemies steer round the planet on the run-in instead of hitting it, and the start line no longer runs through the planet. Times: claim-jumper 79 s, toll cruiser 74 s, Union cruiser 130 s, flare cutter 57 s (deep), prism frigate 82 s, branch frigate 87 s. Career ends day 183.
- Published 22:16: worker version 980e373a, signed APK and web zip in the Drive folder.
