# Starward — ship combat, shields and the mineral scanner

Written 15 Dec 2026, after the owner asked for weapons, shields and a bigger mineral
scanner ("the mineral scanner was a big thing in the old game"), with the feel of
classic Starflight (1986).

## What Starflight did (research notes)

Main source: the Starflight (Genesis) FAQ by Dan Simpson on GameFAQs, which lists the
original ship-yard and rover-shop tables. androidarts.com gave notes on the pace and
feel. The Amiga manual and starflt.com sit behind bot checks, so they were not read.

- **You start unarmed.** The early game is mining with the Terrain Vehicle (TV) to pay
  for the ship. Players are told to "equip the TV fully first" and to get the
  Mineral Scanner 2 "as soon as possible".
- **Shields** come in classes 1–5. They cost a lot (4,000 to 125,000 MU) but add almost
  no mass (+5). Shields do nothing inside a nebula.
- **Armour** also comes in classes 1–5. It is cheap (1,500 to 25,000 MU) but its mass
  grows fast (+9, +36, +81, +144, +225: that is 9 × class², so a square law). Heavy
  armour makes the ship slow.
- **Weapons:** lasers are short range; missiles cost more, reach further and hit
  about 3 times harder. Some enemies have shields that make missiles useless, so you
  have to close in and use lasers.
- **Encounters:** you can hail first and pick a posture (friendly, obsequious,
  hostile). Raising shields or arming weapons before the other ship has fired counts as
  hostile, and they react to it. Most fights can be avoided by flying away.
- **TV mineral scan:** the scan shows minerals near the TV. A better scanner finds
  more of them. The minerals are always there, and without the scanner you dig
  "blindly". Storms push the TV about.
  Minerals cluster in mountains. Selling minerals funds every upgrade.
- **Feel:** non-linear, with lots of note-taking. Players say managing the crew and
  ship is "one of the most fun parts".

## Our version (same feel, our own design, physics you can learn from)

### Ship defences and weapons (Ship & TV Yard)

| System | Classes | Effect | Mass | Physics taught |
|---|---|---|---|---|
| Shields | 1–5 (none at start) | Energy store that soaks up hits, then recharges | 0.5 t each | Energy = power × time (kJ, kW) |
| Armour | 1–5 | Cuts hull damage by 0/20/40/60/80 % | 1, 4, 9, 16, 25 t (square law) | Mass and its fuel cost |
| Laser | 1–5 (none at start) | Short-range beam | 0.5 t | Intensity falls with 1/r² |
| Missiles | 1–5 (none at start) | Long range, 3× damage, limited ammunition | 1 t | Δv, chasing a moving target |

### Encounters (in space)

- A contact blip appears on the space map. You can avoid it or close in.
- Inside 120 px the **Encounter** screen opens: a top-down tactical view with a ship
  console:
  - **SCAN:** identifies the other ship (mass, shields, weapons).
  - **HAIL:** pick friendly, firm or hostile. Their posture changes.
  - **SHIELDS:** raise or lower them. Raising them looks hostile.
  - **ARM:** ready the weapons. This also looks hostile.
  - **LASER** and **MISSILE:** fire.
  - **FLEE:** break away. It works if you open the range past 520 m.
- Contacts in Sol for now (aliens come later):
  - **rogue mining drone:** always hostile, weak, drops ore when destroyed;
  - **claim-jumpers:** human raiders. You can talk them down, pay them off or fight
    them.
  - **survey cutter:** friendly. It trades scanner data.
- Winning gives salvage (cargo and MU). Losing means a tow home and a repair bill.

### Mineral scanner (bigger)

- **From orbit:** ANALYSE shows a mineral-density reading, and MAP gets a MINERALS
  overlay (a gamma-ray / neutron spectrometer, as on Lunar Prospector, which found
  hydrogen at the Moon's poles). Richer sites hold more deposits.
- **On the ground:** the TV scanner has three classes:
  - class 1 thermal pulse: short range, and every blip shows as "unknown";
  - class 2 wide scanner: longer range, and shows the mineral type;
  - class 3 ground-penetrating radar: also finds the buried deposits that the other
    two cannot see.
- A scanner readout panel lists each contact with its type, the tonnes estimate, the
  distance and the bearing.
