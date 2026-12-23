# The fight dice

Owner's request, 23 Dec 2026: use a d20, the old open 3.5 rules, adapted to our needs, played like Baldur's Gate: real time that you can pause.
Used in boarding fights and ruins. Space fights use a version for ships (below).

**Where it is:** all the rules are in `src/sim/D20.gd`. `CloseCombat.gd` and `RuinExplore.gd` ask it for each shot and each blow.

## One attack
**d20 + bonus must reach the target's defence.** A 1 always misses, a 20 always hits.

| Bonus | Defence starts at 10 |
|---|---|
| Training: Combat level + 1, plus rank. Fighters and captains get all of it, others three quarters | Armour: 11 × A ÷ (1 + A), so 0.3 → +3, 1.0 → +6 |
| Aim (guns) or strength (blows): (score − 10) ÷ 2 | Quick or slow: (score − 10) ÷ 2. Quickness is lost when stunned or flanked |
| From the side or behind +2; higher ground +1 (ruins) | Cover +4; riot shield +4 from the front; running +2 (guns) |
| Attacking stance +2; guard −5 | Attacking stance −2; guard +5 |
| Steady hand, our crew only: Support +1 | Foam only has to touch: armour does not count |

- **Damage** is dice whose average matches the weapon's old damage a second, so gear and loot keep their worth.
- **Critical:** a 20 (16 or more with a Keen weapon) and a second roll that also hits: the damage dice are rolled twice. Not against our crew on Support.
- **Saves:** foam, d20 + reflexes against 17 or be glued. A stun weapon, d20 + toughness against 15 or be stunned.
- **Grapple:** both roll d20 + training + strength; big races +4. Tried every 2 seconds.

## Real time with a pause
- A round is 6 seconds. Shots in a round: SMG 10, heavy 8, pistol and arc 7, launchers 4, the rest 6. A blow rolls when the swing lands, so you can still dodge it.
- **PAUSE** (Space or P) stops everything and orders still work. The ruins had no pause before; now they do.
- **Auto-pause, off unless you want it** (owner: "No pause"): stops when an enemy is first seen or one of ours falls. Turn it on on the title screen or with U.
- The people still decide for themselves (`docs/fighter-minds.md`). The dice only settle whether a blow lands.

## The maths stays hidden, behind a button
Owner, 23 Dec: "not show the maths... unless there's an option to see what happened." No roll is ever shown during a fight. Then: "No pause. After the fight as an option." So nothing appears during a fight. **DICE** is on the bar once a space or boarding fight is over, and on the
squad report when you leave a ruin after a fight. It gives how often each side hit and the best hit each way. Core adds the working and what the odds said; Stretch adds ΣP.
The [?] still gives the odds before you shoot. Only words show in the space log ("glances off", "a perfect hit!").

## Space fights
`src/sim/D20Ship.gd`, called by `Encounter.gd` for every laser, bolt and missile: ours, theirs and the escort's.
The player has already aimed, so **a shot on target always lands; the roll decides how well**: a poor roll glances off for ¼, a good one does 1.28 times the old
damage, a critical 2.56 times. The usual shot (needs an 8) averages what it did before the dice. The energy sums (distance, shields, hull) are unchanged.

| Bonus | Defence starts at 10 |
|---|---|
| Our gunner: 1 + the best Combat level aboard. Enemies: 2, +1 for every 2 levels of refit. Escort: 3 | Our pilot: Navigation level. Enemies: 1 less than their gunner |
| We have scanned them +2 | Moving across the line of fire: +1 for each 25 m/s, up to +4 |
| From behind +2; a missile's seeker +4 | Big ships: −1 over 80 t, −2 over 300 t, −4 over 1,200 t |
| Range −2 for each 200 m, down to −8 (lasers only) | Dead or stunned ships cannot dodge |

- **Point defence and decoys:** the missile rolls d20 + our gunner's bonus against 13 (it was a flat 50 %).
- **Damage control:** when 4 MJ or more gets through, d20 + Engineering against 5 + MJ ÷ 3 (14 at most), or a system breaks.
- Crashes, mines, drones, flares and warned-about salvos have no roll: flying decides those.

**Is there a ready-made open set?** Yes: the starship chapter of the d20 Modern reference document ("Future"), reported to be open under the same licence.
Its pages are blocked from the build machine (23 Dec), so its text and licence line were NOT read and nothing was copied from it: the ship rules here are our own, built on 3.5.
If we ever take from it, its own copyright line must first go in section 15 of the licence.

## Measured
60 boarding fights a tier, squad on simple orders (`tools/dev/ai/probe.sh 10 <tier>`):

| | Before | Dice | Aim |
|---|---|---|---|
| Support | 96 % | 98 % | 85 to 95 % |
| Core | 71 % | 80 % | 65 to 80 % |
| Stretch | 54 % | 53 % | 45 to 60 % |

Ruins, 8 a tier: all won, as before. Vaurak are still the hardest (1 win in 20 on Stretch); Krellid rarely beat us.
Found on the way: an enemy could stop just outside a door and both sides waited for ever. Fixed.

Space, test pilot, 5 or 6 practice fights each: raiders all won in 22 to 27 s (before 22 to 24); Sylvari all won; Vaurak and Krellid as mixed as before.
Average damage per shot against the old: ours 1.01 to 1.07 times, theirs 0.8 to 1.1 (few shots). A small sample: it shows nothing is broken, not fine balance.

## Licence
The rules are open under the Open Game License 1.0a, which must travel with them: `docs/licences/OGL-1.0a.md`, and LICENCES on the title screen.
The brand names must never appear in the game or its adverts. This is our reading, not legal advice.
