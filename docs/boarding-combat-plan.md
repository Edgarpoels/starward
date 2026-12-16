# Project Starward: plan for breaches, boarding fights, hand combat, guns and gear

Written 16 Dec 2026 for the owner to approve. Nothing here is built yet.

## Where we are

- **Fighting:** crew in the same room as an enemy lose a flat 9 health a second. There are no weapons, no armour, no cover and no skill.
- **Boarding:** BOARD sends crew across in a pod. They then smash whatever room they stand in.
- **Breaches:** only from ship-gun hits. A breach is a hole in the floor that leaks air.
- **3D look:** the models are built from plain boxes and cylinders with flat colours, which is why they look rough. Section 7 says how to fix that.

## 1. The boarding loop

```mermaid
flowchart LR
  A[Knock out their shields<br/>or weapons] --> B[Choose a way in:<br/>pod, breach charge, docking]
  B --> C[Fight room by room:<br/>cover, guns, hand-to-hand]
  C --> D{Hold the bridge<br/>and reactor?}
  D -->|yes| E[Prize: ship, cargo,<br/>crew surrender]
  D -->|no| F[Fall back: recall,<br/>seal doors, vent]
  F --> A
```

Every step has a real choice, and the maths is part of each choice:

| Step | Choice | The maths you use |
|---|---|---|
| Way in | **Pod** (slow, any room) / **breach charge** (fast, blows a hole, both rooms lose air) / **dock at the airlock** (safe, only when their engines are down) | Pressure × area = force; air loss rate; time to vent |
| Fight | Who goes, what they carry, which door they take | Damage per second vs armour; cover %; expected value |
| Air | Suits on or off: suits slow you, but no suit in vacuum means unconscious in 15 s | O₂ % over time, partial pressure |
| Win | Take the bridge (they cannot steer) and the reactor (no power), or force surrender | Ratios: their crew vs yours, morale |

## 2. Breaches (new and improved)

- **Breach charge** (bought, 3 per pack): stuck to an enemy outer wall or to a door. It blows a 1-tile hole, and air rushes out.
  - Air rushing out pulls loose things and people towards the hole. People in the room are knocked down for 2 s unless they are holding on (crew in a suit with magnetic boots stay up).
  - **Teaching:** force = Δpressure × hole area. For 101 kPa through a 0.5 m² hole that is 50 kN, like the weight of a large car. A [?] card shows it.
- **Patch kit:** an engineer seals a hole in 6 s (4 s with a better kit). Until then the room drains.
- **Door control:** doors can be **sealed** (blast door closes; it takes cutting to open) or **hacked** (open their door from our bridge when COMMS is manned).
- **Vent to stop boarders:** open the outer door of a room. Boarders without suits black out. This already exists in the game; it will become part of the shown force/air maths.

## 3. Hand-to-hand

Close fighting happens when two crew stand on neighbouring tiles. It is quick and readable, like a short animated exchange, never a menu.

- **Stances:** *attack* (more damage, less guard) / *guard* (block, slow push forward) / *grapple* (pin one enemy, no damage either way; it stops them reaching a console).
- **Damage** = weapon base × strength ÷ (1 + armour). Shown as numbers above heads.
- **Low gravity matters:** in our ship's spin section g = 1, but on an enemy ship with its engines dead, gravity can be 0. A hit then **pushes both fighters apart** (Newton's 3rd law, momentum shared by mass). Light races fly further. A [?] card shows m₁v₁ = m₂v₂.
- **Races differ:** Krellid have strong claws (high melee); Aethel are frail but fast; Vaurak are heavy (hard to push in zero g). The numbers come from each race's mass and build in the alien data.

## 4. Guns (crew weapons)

Inside a ship you **must not hole the hull**. Every gun lists its *hull risk*, and a miss that hits an outer wall can make a breach. This is a real danger and a real choice.

| Weapon | Range | Damage | Hull risk | Notes |
|---|---|---|---|---|
| Stun baton | touch | low, stuns 2 s | none | Every crew member starts with one |
| Cutter knife | touch | medium | none | Also cuts sealed doors (slowly) |
| Sidearm (gel rounds) | 4 tiles | medium | very low | Gel rounds flatten on walls |
| Arc pistol | 3 tiles | medium, jumps to a 2nd target | none | Useless in vacuum rooms (no air to carry the arc) |
| Flechette carbine | 6 tiles | high | **medium** | Strong, but it can hole the hull |
| Foam gun | 3 tiles | none | none | Glues an enemy for 4 s **and** puts out fires |
| Breach shotgun | 2 tiles | very high | **high** | For blowing doors open |
| Riot shield | — | — | — | Cover you carry: −60 % damage from the front, slower walk |

- **Aiming:** hit chance falls with distance (shown as a %). Cover (consoles, crates, turbines; the 3D items already in each room) blocks a % depending on the angle. Standing behind the reactor is risky, because a stray shot can damage it.
- **Recoil in zero g:** firing pushes the shooter backwards, more for heavy rounds. Teaching: momentum of the bullet = momentum of the shooter.

## 5. Equipment to buy (new Outfitter shop on the station deck)

| Item | Price (MU) | What it does |
|---|---|---|
| EVA suit 1 / 2 / 3 | 800 / 2,000 / 4,500 | Air for 60 / 120 / 300 s; class 3 adds magnetic boots |
| Body armour 1 / 2 / 3 | 600 / 1,500 / 3,500 | Armour 0.3 / 0.6 / 1.0; heavier, so slower |
| Helmet | 300 | −25 % stun |
| Weapons (table above) | 150 – 3,000 | Each crew member carries 1 gun + 1 hand weapon |
| Medkit (×3) | 250 | +40 health in 3 s |
| Patch kit | 400 | Seals a breach; class 2 is faster |
| Breach charges (×3) | 900 | See section 2 |
| Door seal kit | 500 | Weld a door shut for 20 s |
| Foam grenades (×3) | 450 | Put out fire in a room, glue boarders |
| Flash grenades (×3) | 450 | Stun everyone in a room for 3 s (yours too, unless they wear helmets) |
| Repair drone | 5,000 | Small 3D drone that fixes systems by itself, slowly |
| Security drone | 7,500 | Guards one room with a stun gun |
| Ship: internal blast doors | 3,000 | Doors that can be sealed from the bridge |
| Ship: crew armoury | 2,500 | Crew re-arm and heal between fights |

**Crew screen:** each person has 4 slots (suit, armour, gun, hand weapon) plus a belt of 2 items. You can see the gear on them in 3D (helmet on, shield in hand).

**Difficulty (Support / Core / Stretch):** Support makes boarders 25 % weaker and gear 20 % cheaper. Stretch gives enemies better gear and makes suits use air faster.

## 6. The enemy side

Enemies get gear by race and era: Sol raiders carry carbines and breach charges; Krellid fight hand-to-hand; Aethel use arc pistols and flash; Vaurak use heavy armour and shields; Pyre use foam to stop our fires, then board.

The enemy AI picks a way in, aims for our weapons room and then the bridge, and pulls back when below 30 % strength.

## 7. Making the 3D look detailed (the "very rough" problem)

The current items are about 50–300 polygons each with flat colours. To reach the look of the paintings:

1. **Modelling pass in Blender** (code, so it can be redone at any time): bevelled edges everywhere, panel seams cut into the surfaces, bolts, vents, cables and pipes added to every item. About 2,000–8,000 polygons per item.
2. **Painted textures from Gemini:** for each item, Gemini paints a top and side texture in the same style as our ship art (worn white panels, green and gold, hazard stripes). These are projected onto the models in Blender and baked, so the 3D items look painted, not plastic.
3. **Surface detail:** baked ambient occlusion (dark creases) and a normal map per item, so they look deep in Godot's lighting.
4. **Hull:** the same treatment for the saucer: panel lines, windows, hatches, radiator grilles, with Gemini painting the top texture straight from `ship-topdown.png`.
5. **Godot:** better lights (a key light plus a soft rim light), emissive screens that glow, and shadows on.
6. **Characters:** Gemini paints each crew member and each race as sheets in 4 directions: idle, walk, aim, shoot, punch, block, hurt, down, wear suit. About 40 frames per character.

The same process applies to every ship.

## 8. Order of work (proposed)

| Step | What | Size |
|---|---|---|
| 1 | Detail pass on **one room** (the bridge), Gemini textures and bake, so you can judge the look first | 1 session |
| 2 | Detail pass on all 29 items and the saucer hull | 2 sessions |
| 3 | Gear data (`gear.json`), Outfitter shop, crew slots | 1 session |
| 4 | Fight rules: stances, guns, cover, hull risk, zero-g push | 1–2 sessions |
| 5 | Breach charges, patch kits, door seal and hack, suits and air | 1 session |
| 6 | Gemini crew sheets (5 crew + 7 races), animated in 3D | 2 sessions |
| 7 | Enemy hulls from each race's painting, enemy gear and AI | 2 sessions |
| 8 | [?] cards for each new piece of physics; test pilot fights 50 boardings and reports the balance | 1 session |

Made by DNEP Education
