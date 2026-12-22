# Pluto: the infested warp station (first big boss)

**Owner, 22 December:** "Pluto should have an infested FTL warp station, first big boss." This replaces "no bosses, just the
captain" for this one place. Everywhere else the old rule stands.

Already in place (`claude/sol-economy`): Pluto as a world you can land on, with the best ore in Sol (rift crystal, invented for the game).
To build: the station and its boss. Suggested by the coordinator, open to change:

- **What it is:** the old Federation's Sol end of the warp network, dead for two centuries. Rift crystal grew through it,
  and something nests in the crystal. This is also why Pluto has the crystal.
- **How you get in:** a `"ruin": "warp_station"` entry on Pluto in `sol_bodies.json`, so the rover finds it like any other ruin.
  `RoverSurface.enter_ruins()` hands over to RuinExplore. Three levels: docking ring, nest, warp core. Swarmers already exist there.
- **The boss:** in the warp core. Original design, big (about 3 crew tall), three phases, each warned by a clear wind-up (StrikeClock).
  Dodging and positioning matter more than numbers. The squad can retreat, and the boss stays hurt.
- **Maths and science in the scene:** the warp ring has a resonant frequency (v = f × λ). Tune the three ring coils to it to crack the
  boss's crystal shell between phases. Support: match the picture of the wave. Core: work out f. Stretch: f from v and λ with units to change.
- **Reward:** the restored station. Suggestion: jumps that start from Pluto use half the fuel. Plus a clue or an archive entry, and a load of rift crystal.
- **Difficulty:** meant for after about four trips inside Sol, with class 2 parts. Warn the player before they go in.
- **Rules:** free tools only, no near-copies of other games' bosses, all three tiers, playable by touch, with tests.
