# Starward — ship designs for every race and era

The owner asked on 15 Dec 2026 to "marry Star Wars and Star Trek ships for all the races
and all the different eras for the enemy ships".

**Rule:** every design is original. We take Star Wars' lived-in, industrial, greebled
look and Star Trek's clean saucers, nacelles and elegant curves, but never copy a real
ship.

**Eras:** each race gets three, shown left to right in its picture: **early**, **middle**
and **late**. The seven races come from the brief.

| Race | Design language (Wars × Trek) | Early | Middle | Late |
|---|---|---|---|---|
| Terran Union | Our own ship's family: disc hulls, offset cockpits, twin nacelles, worn plating, DNEP green and gold | Sol-era patched cutter | Interstellar frigate with twin nacelles | Union cruiser with saucer and turrets |
| Sol civilians (Terran, now) | Industrial, worn, mismatched | Rogue mining drone | Claim-jumper cutter | Survey cutter *Halley* |
| Krellid Hive | Chitinous: hexagonal, segmented amber-and-black carapace plates, strict geometry | Hive tender | Hex frigate | Hive dreadnought |
| Sylvari Chorus | Living ships: wood-grain hulls, leaf solar sails, green bioluminescence | Seed-pod scout | Branch frigate | World-tree ark |
| Vaurak Clans | Reptilian warrior-merchants: arrowhead hulls, bronze and dark red, scale armour, heavy forward guns | Raider skiff | Toll cruiser | Clan warship |
| Aethel Synth-Collective | Crystalline: faceted prisms, glowing blue-violet, lattice frames | Shard probe | Prism frigate | Lattice mothership |
| Oort Nomads | Cephalopod wanderers: long trailing booms like tendrils, icy pale blue-grey hulls, patched | Drift pod | Comet tender | Caravan ark |
| Pyre-Swarm | Black hulls cracked with glowing orange plasma veins, flame shapes | Ember drone | Flare cutter | Pyre flagship |

**Art:** Gemini paints each picture top-down, nose up, on a flat key-colour background:
green #00FF00, or magenta #FF00FF for the Sylvari because their ships glow green. The
pictures are cut out to `assets/ships/<race>_<era>.png`, with sources kept in
`art/gemini/ships/`.

## How each ship flies and fights (Star Control 2 idea, built 15 Dec 2026)

Every ship in `src/data/contacts.json` has its own numbers, so each race feels different:

- **Handling:** `top_speed` (cruise limit, m/s), `accel` (push, m/s²), `turn_dps` (°/s).
  The main engine only pushes along the nose; side thrusters give a quarter push.
  Your ship turns at 6000 ÷ mass °/s (50–200). Bigger ships turn slower (moment of inertia).
- **Primary weapon:** `laser` (instant, fades with 1/r²) or `bolt` (keeps its energy
  but travels at `speed`, so it can be dodged). `arc` = fixed forward guns: the ship
  must point at you to fire.
- **Race special:**

| Race | Weapon | Special |
|---|---|---|
| Terran Union | laser + missiles | point_defence: 50% chance to shoot down each of your missiles |
| Krellid Hive | stinger swarm (3 bolts) | boards you |
| Sylvari Chorus | slow, heavy spore pods | regrow: hull heals 0.4% a second |
| Vaurak Clans | fast mass drivers, 30° arc | afterburner: ×3 push for 2 s; boards you |
| Aethel | strong lasers, huge shields | blink: jumps 120 m sideways when hit |
| Oort Nomads | weak lasers | decoy: lanterns pull 50% of missiles away |
| Pyre-Swarm | plasma bolts, will not talk | flare: plasma burst when you are within 120 m |

- **Close combat (FTL idea):** when a hostile ship is within 70 m and moving within
  8 m/s of you for one second, the ships lock into orbit round each other and `CloseCombat.gd` opens: two hull
  cutaways with six rooms each (BRIDGE, WEAPONS, SHIELDS, O2, ENGINES, REACTOR).
  You share 8 reactor bars (5 MW each) between shields, weapons, engines and oxygen;
  click their rooms to aim; move crew to man rooms, fight fires and repair; VENT a
  room to put out fire (and suffocate boarders); BOARD with crew; DISENGAGE (8 s,
  needs engines and someone on the bridge). Missiles ignore energy shields. Space
  pauses. They surrender at 25% hull, few crew left, or weapons and shields both
  wrecked: accept = 1.5 × salvage; capture (all their crew down, yours aboard) = 2 ×.
  Your crew are never lost for good: "down" means hurt and rescued afterwards.
- **Demo:** `-- --fightdemo --contact=<id> [--board]` (`--board` closes in without
  shooting, so the ships grapple).

## Inside view (15 Dec 2026)

Close combat shows both ships from above as cutaways over their painted hulls, as in FTL but with our own look:
tiled floors, dark walls, yellow doors that slide open as crew pass, a console in each system room and a floor mark for the system.
Your ship is on the left; theirs sits in a gun-sight frame on the right.

- Deck plans: A (yours, Sol, Terran, Vaurak), B (Aethel, Oort), C (Krellid, Sylvari, Pyre). Each is mirrored for the enemy so the noses face.
- Crew are little top-down people (humans in role colours; each alien race drawn its own way) with a green ring for yours and red for theirs.
  They walk tile to tile through doors (3 tiles/s, slower when short of air), and boarders cross in a boarding pod.
- Click a crew member (or press 1–5), then a room. Right-click lets go.
- Shown on the floor: pink tint as air drops, flames on tiles, red hatching per broken part, breach holes, vent streaks.
- Crew show what they are doing: working a console, fighting (sparks), repairing (welding sparks), spraying a fire.
- Fire now spreads only through shared walls.
- Video: `docs/boarding-fight-inside.mp4`; still: `docs/close-combat-inside.png`.

## Orbit lock, not grapple (15 Dec 2026)

Owner's call: no grapple. Close ships lock into orbit round each other and neither can flee, so there is no DISENGAGE.
The screen shows both ships' circles round their shared centre of mass (heavier ship closer) and a [?] card,
`orbit_lock`: r₁ = d × m₂ ÷ (m₁ + m₂), with the honest note that ship gravity is far too weak (laps would take hours), so both hold the circle with thrusters.
A fight ends only with a win, capture, surrender or loss.

## Your ship's full deck plan (15 Dec 2026)

Deck "S" (owner's layout): ENGINES are the hub in the middle (doors on all four sides); the LOADING BAY is at the front
with the lander parked inside, a hazard-striped ramp and one crate per 2 t of cargo; the COCKPIT is top right.
Also LAB, REACTOR, BUNKS (quarters), WEAPONS, MEDBAY, O2, COMMS and SHIELDS. The MEDBAY heals crew 6 HP/s while it works.
Battle stations: Navigation → cockpit, Engineering → engines, Science → shields, Communications → weapons, Medicine → medbay.
Crew are drawn in more detail: boots, swinging arms, uniform with gold shoulder flashes, own skin tone and hair style,
a nose showing which way they face, a tool when repairing and an extinguisher when fighting fire.
