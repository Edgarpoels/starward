# Pluto warp station: design (approved by the owner with the story below, 22 December)

Built on `docs/pluto-warp-station.md`. Your requirement: an infested FTL warp station on Pluto, the first big boss.
Nothing below is built yet.

## The place
The old Federation's Sol gate, dead for two centuries. Rift crystal grew through it, and a brood nests in the crystal.
The rover finds it on Pluto like any ruin (`"ruin": "warp_station"`) and hands over to the ruin explorer.

There are three short levels:
1. **Docking ring:** frozen, dark, a few swarmers. You learn that the coils are dead.
2. **Nest:** crystal everywhere, swarmer vents, the first coil panel to wake up.
3. **Warp core:** a round chamber with three coil pylons on the ring wall and the boss in the middle.

The game warns you on the rover before you go in: "Meant for crews with class 2 parts and a few Sol trips behind them."

## The story (owner, 22 December)
"The boss is an ancient, meant to not allow the Sol system to go back to the stars."

- The Lattice Brood is not just vermin in a dead station. It is an ancient warden. When the Federation fell, it woke in Sol's gate
  and grew the rift crystal through it to choke the warp ring shut, so that Sol could never go back out to the stars.
- Everything in the station points to this: logs from the last Federation crew, crystal grown along the coils (not at random), and
  swarmers that only guard the ring.
- Who set it there, and why, stays a clue for later. The archive entry ends on that question.
- It closed the great gate, not every way out: ships still creep out of Sol on their own short, slow jumps.
- **The boss is optional** (owner, 22 December: "make the boss optional"). Nothing about leaving Sol gets worse; beating it
  reopens the great gate, and every jump from Sol costs half the fuel.

## The boss: the Lattice Brood
- **Its look:** a crystal-grown creature about 5 m tall, fused into the dead warp core. It has a soft, glowing violet heart inside a
  cage of rift-crystal spines, three heavy crystal limbs, and a crown of shards that ring like glass when it attacks.
- **Original design:** not modelled on any game's boss. Its colours are Pluto ice-blue and rift violet. It is a creature, not a robot.
- **How it plays:** dodging and where you stand matter more than numbers. Every attack has a clear 0.8–1.2 s wind-up, drawn on the floor
  as a glowing outline, so a player who watches can always get out. You can retreat at any time, and it stays hurt when you come back.

## Three phases
1. **Shell.** Its crystal cage shrugs off almost all damage.
   - **Its attacks:**
     - *Shard fall:* rings of light on the floor, then crystals drop there. Move out of the rings.
     - *Brood call:* swarmers crawl out of the vents.
   - **To win:** keep the swarmers off the coil pylons and tune the coils (the maths below). When the third coil sings, the shell cracks.
2. **Cracked.** Its heart shows through the cracks on its back.
   - **Its attack:** *Limb sweep*, a long arc drawn across the floor. Duck behind a pylon or step out of the arc.
   - **To win:** strike from behind, where the heart shows. Flanking does double damage, and the front does almost nothing.
3. **Unbound.** It tears free of the core and the core starts to fail. A 90 s countdown runs: the core vents, and everyone must be out.
   - **Its attacks:**
     - It moves.
     - *Crystal lances* run in straight lines, with an outline drawn first.
     - Floor tiles crack and fall away, shown a second before they go.
   - **To win:** finish it, or pull back to the lift and come back later. Its health and the cracked shell are kept.

## The maths in the scene: the resonance of the warp ring
Each coil pylon has a panel. The warp ring is 12 m round. A sound wave runs through the crystal at v = 5,700 m/s, about the real speed of
sound in quartz. The coils ring only when a whole number of waves fits round the ring.

The three coils use 2, 3 and 4 waves round the ring:

| Waves round the ring | λ | f |
|---|---|---|
| 2 | 6 m | 950 Hz |
| 3 | 4 m | 1,425 Hz |
| 4 | 3 m | 1,900 Hz |

You see the wave drawn round the ring and hear its pitch rise as you tune. When it fits, it stands still and the coil sings.

| Tier | What the panel asks |
|---|---|
| Support | Drag the wave until its peaks match the picture on the pylon (count the waves). |
| Core | Work out f = v ÷ λ with λ given, and set the dial. |
| Stretch | Find λ yourself (λ = ring length ÷ number of waves) from v in km/s, then f in Hz or kHz, changing units. |

Every panel has the [?] card with the sum. A wrong setting makes the wave visibly wobble and drift, and it costs time, not health.
While someone tunes, the swarmers go for them, so the squad must guard the pylon. This is where the fight and the maths meet.

## The reward
- The station wakes up. Jumps that start from Pluto cost half the fuel.
- A Federation archive entry: why the gate died.
- A large load of rift crystal.

## How it is built
- Most of it already exists: the ruin explorer, the swarmers and their vents, StrikeClock wind-ups, the env kit, the crew models and the
  touch controls.
- **New:** the station levels, the boss model and its moves, the three coil panels, the save state (boss health, shell, coils) and tests.
- **Boss model:** built from rift-crystal shapes plus a glowing heart. It is textured, not flat colour, made in Godot or with the free
  Blender pipeline already in `tools/`.
- **Every tier and touch:** coil panels work by drag and tap, and the pad hides while a panel is open.

## Two phone faults fixed on the way (the ruin explorer)
- The TURN buttons cover the briefing, the history captions, the crew health bars and the tracker label. The pad will hide while a
  briefing or a history picture is up, and the buttons will move clear of the bars.
- Keyboard names (D, W, X, M, "click") still show on touch. Touch gets its own words ("tap", "drag", the button names).

## Difficulty by tier (owner, 23 December: "Ok")
The warden's blows hit at 60 % on Support, 80 % on Core and 100 % on Stretch (`WarpStation.TIER_DMG`).
The floor warnings and the coil maths are the same on every tier.
