# The fight dice

Owner's request, 23 Dec 2026: use a d20, the old open 3.5 rules, adapted to our needs, played like Baldur's Gate: real time that you can pause.
Used in boarding fights and ruins. **People only:** ship-to-ship fights have no dice (owner, 23 Dec: "Only boarding and ruins. So personal battles").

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
Owner, 23 Dec: "not show the maths... unless there's an option to see what happened." No roll is ever shown during a fight. Then: "No pause. After the fight as an option." So nothing appears during a fight. **DICE** is on the bar once a fight with boarding is over, and on the
squad report when you leave a ruin after a fight. It gives how often each side hit and the best hit each way. Core adds the working and what the odds said; Stretch adds ΣP.
The [?] still gives the odds before you shoot. Only words show in the space log ("glances off", "a perfect hit!").

## Space fights: tried, and taken out
On 23 Dec ships rolled too for a few hours (live as `bce6fbc`; the code is `src/sim/D20Ship.gd` in commit `ff1a177`). The owner then chose people only.
A ready-made open set for ships is said to exist (the d20 Modern reference document, "Future"); it was never read here and nothing was copied from it.

## Measured
60 boarding fights a tier, squad on simple orders (`tools/dev/ai/probe.sh 10 <tier>`):

| | Before | Dice | Aim |
|---|---|---|---|
| Support | 96 % | 98 % | 85 to 95 % |
| Core | 71 % | 80 % | 65 to 80 % |
| Stretch | 54 % | 53 % | 45 to 60 % |

Ruins, 8 a tier: all won, as before. Vaurak are still the hardest (1 win in 20 on Stretch); Krellid rarely beat us.
Found on the way: an enemy could stop just outside a door and both sides waited for ever. Fixed.

## Licence
The rules are open under the Open Game License 1.0a, which must travel with them: `docs/licences/OGL-1.0a.md`, and LICENCES on the title screen.
The brand names must never appear in the game or its adverts. This is our reading, not legal advice.
