# How fighters make up their minds

Owner's request, 23 Dec 2026: allied units and enemies should react to each other, move naturally and take their own
decisions. Research behind it: `docs/research/reports/Natural game AI for Starward.md`. Many of its sources were read
only as search extracts, and its target numbers are our own proposals, not a published standard.

**Where it is:** the rules are in `src/sim/Mind.gd`, the characters and spoken lines in `src/data/minds.json`. They
were written by Claude when the game was built. Nothing goes online while you play.

## What everyone has
- **A character** from race, post and name: bold, careful, loyal, quick, nerve, talkative. The same person is always the same.
- **A moment to notice.** Enemies need 0.5–0.8 s on Support, 0.3–0.5 s on Core, 0.2–0.35 s on Stretch.
- **A plan they stick to** (attack, take cover, go round the side, step back, help a friend) for at least 1.4 s.
- **Nerve.** Enemies run below 15 and return above 40; at most a third run at once; the cornered fight. Our people never bolt.
- **A voice.** Short lines over their heads, one speaker at a time.
- **Your order comes first.** The brain only fills in what you have not ordered.

## Where it is used
| Place | What it does |
|---|---|
| Boarding (`CloseCombat.gd`) | all of it, both crews; Core and Support send fewer defenders at once |
| Ruins (`RuinExplore.gd`) | hostiles stroll, hear shots, shout, search, go home; the squad carries the fallen |
| Space (`Encounter.gd`) | enemy pilots see your turn late, their aim wanders by tier, they sidestep when hit; the escort attacks, breaks off, goes behind them, or shields you when you are hurt |
| Pluto boss (`WarpCore.gd`) | left alone: it is a set piece |

## Measuring it
- `tools/dev/ai/probe.sh` boarding fights, `ruin_probe.tscn` ruins, `space_probe.sh` ship fights. `ROOT_AT=<older checkout>` compares versions.
- Targets: simple orders win 85–95 % on Support, 65–80 % on Core, 45–60 % on Stretch.
- Boarding, 24 fights a tier: 96 %, 71 %, 54 %. The Vaurak are much the hardest (0 of 8 on Stretch) and the Krellid the easiest (never lost).
- `tests/test_minds.tscn` checks the rules, the map flight, leaving a fight, the escort and hull mending.
