# Starward: plan for boarding triggers, disabled ships, unit orders and fight animations

Written 17 Dec 2026 for the owner to approve. Nothing in this plan is built yet.
It follows `docs/boarding-combat-plan.md` (16 Dec), most of which is now built.

## What the owner asked for (17 Dec)

1. Ships that get too close may try to board you. A prompt appears and you can try to avoid it; a check decides whether you get away.
2. You can choose close combat yourself, because winning it gives better loot.
3. All kinds of weapons and items for boarding.
4. Animations for fighting, shooting, being hurt, out cold or dead, and hand-to-hand.
5. A ship that is about to be destroyed (theirs or yours) goes dead in space instead of exploding, which makes boarding easy.
6. Fluid movement. Units act by themselves (AI); the player gives them orders.

## What the game already has (checked in the code today)

| Area | Now | Where |
|---|---|---|
| Start of close combat | Automatic: within 70 m and moving within 8 m/s of each other for 1 s, the ships lock into orbit. No warning, no choice. | `Encounter.gd` lines 963-972 |
| End of a ship | At 0 hull a ship explodes and you win or lose at once. Only the Pyre flagship can be stunned for 60 s and then boarded. | `Encounter.gd` 501, 521, 224-229 |
| Loot | Destroyed ×1, surrender ×1.5, capture ×2 salvage. | `Encounter.gd` 989-994 |
| Orders | FTL style: pick a crew member (or 1-5), click a room. Space pauses. G cycles attack / guard / grapple. | `CloseCombat.gd` 535-700 |
| Unit AI | Only inside a room: fight the nearest foe, put out fire, repair, heal in the medbay, use a medkit below 35 health. The enemy side sends defenders and a boarding party of two. | `CloseCombat.gd` 989-1135, 1238-1290 |
| Fighting | Room-wide: everyone in a room fights the nearest foe. Gun or melee is chosen by range. Damage = weapon × strength ÷ (1 + armour). Stun, glue, knock-down, pin, zero-g push, stray shots can hole the hull. | `CloseCombat.gd` 1086-1135 |
| Gear | 8 weapons (stun baton, cutter knife, riot shield, sidearm, arc pistol, carbine, foam gun, breach shotgun), 3 suits, 3 armours, helmet, 6 kit items, blast doors, armoury. Enemy gear by race. | `src/data/gear.json`, `src/sim/Gear.gd` |
| Crew pictures in the fight | One Sprite3D each: 4 facings × 8 walk frames. Nothing for shooting, hitting, hurt or down; a downed person simply disappears. | `CombatView3D.gd` 134-235 |
| Smooth walks elsewhere | Bone-rig walks on the station deck, driven by distance so feet never slide. | `src/render/CutoutRig.gd` |

So the rules for boarding fights are mostly there. What is missing is the **choice before the fight**, the **dead-in-space state**, **positions inside a room** (cover, line of sight) and **every animation except walking**.

## 1. Boarding attempts: a warning, a choice and a check

When a ship that likes to board (Krellid, Vaurak, Sol raiders, Pyre) closes in, it no longer locks on silently.

1. Under 400 m a banner appears: **"BOARDING ATTEMPT: Vaurak grapple in 6 s"**, with a countdown ring on their ship. The game slows to half speed while the banner is up (Support: full pause).
2. Four choices:
   - **EVADE**: a hard burn away. The check is physics you can see, not a dice roll: to break the lock you must open a speed gap of more than 8 m/s before the countdown ends. The banner shows *gap needed*, *your push* (a = F ÷ m, so a full hold makes it harder) and *time left*, and the line fills as you burn. Your Navigator's skill adds push. Pass: "They missed the grapple" and the space fight goes on. Fail: lock and close combat.
   - **JAM**: the Science officer scrambles their grapple sensors. A shown chance: Science skill against their tech level, and a jam costs 1 reactor bar while it runs. Pass adds 4 s to the countdown, so you can still evade.
   - **LET THEM COME**: you accept. Your crew get 5 s to take positions before the boarders arrive (an ambush bonus: they start in cover).
   - **BOARD THEM FIRST**: you lock on instead and your party crosses first.
3. Difficulty: Support shows the needed burn as an arrow and gives 8 s; Stretch gives 4 s.

**You choose close combat.** When any hostile ship is within 300 m and the speed gap is under 15 m/s, a **GRAPPLE** button lights up (key B). Winning inside pays better than blowing the ship up (see section 3). FTL players reckon killing the crew pays about 15 % more than destroying the ship; we make the gap bigger and clearer, because boarding is riskier here.

Teaching card `[?] grapple`: Δv = a × t, a = F ÷ m, so a heavy ship cannot shake off a light one.

## 2. Dead in space instead of exploding

When a ship's hull falls to 0 it goes **DEAD IN SPACE** instead of exploding:

- The reactor scrams: lights go dim red, shields and guns go out, engines stop. The ship drifts in a straight line at its last speed and slowly spins (Newton's first law, shown on a `[?] drift` card).
- Its crew are shaken: everyone is stunned for 10-20 s, and 1 in 3 are knocked out cold.
- **Their engineer restarts the reactor** after 45 s (shown as a timer) unless you board and take the REACTOR room. This is the pressure to act.
- Your choices on their dead ship: **BOARD** (easy: they start stunned, no gravity, doors on emergency power), **SCUTTLE** (fire once more: it blows up, ×1 salvage), or **LEAVE** it.
- **Overkill still explodes:** a hit that takes the hull below −25 % of its full value (for example a missile volley) destroys it outright, with the lowest loot. This teaches energy: too much energy and there is nothing left to take.
- **Your own ship** works the same way: at 0 hull you are dead in space. Boarding races then board you and you fight a **last stand** on your own decks, in the dark, with the reactor to restart (your engineer, 45 s). Win and you limp home; lose and you are **taken prisoner**: you lose your cargo and some money and wake at the nearest friendly station. No game over from a single fight. Races that do not board just leave, and you are towed (the rescue tow that exists now).

## 3. Loot that makes boarding worth it

| How the fight ends | Salvage | Extras |
|---|---|---|
| Scuttled / destroyed | ×1 | — |
| They surrender | ×1.5 | half their cargo |
| Captured (all their crew down, yours aboard) | ×2 | all their cargo, one item from their armoury (race weapon), their ship's log (can hold a clue or a star chart) |
| Captured with no one killed (everyone stunned, glued or out cold) | ×2.5 | as above, plus standing with that race goes up instead of down, and a prisoner may offer to join your crew |

## 4. Units with orders and their own minds

You give orders; each person works out how.

**Orders** (pick someone, then right-click or use the order wheel; Space pauses):

| Order | What the unit then does by itself |
|---|---|
| Go to (room or tile) | Finds a path, avoids fire and vacuum, opens doors |
| Attack (enemy) | Closes to its weapon's best range, finds cover on the way, shoots or fights |
| Hold (tile or door) | Takes the nearest cover facing the door, shoots anyone coming through |
| Take cover | Moves behind the nearest console, crate or wall corner away from the threat |
| Use (item) | Grenade, medkit, breach charge, door seal, foam |
| Help (downed friend) | Revives them with a medkit or drags them to the medbay |
| Fall back | Retreats to a named room, covering as it goes |

**The unit brain (utility AI).** Every quarter second each person scores what they could do and does the best one. The scores use what they can see: hit chance, cover, their own health, ammunition, friends down, the order given.

- An order adds a big bonus to the actions that serve it; it does not script every step.
- Without an order a unit still fights back, ducks into cover, reloads, uses a medkit, drags a hurt friend or puts out fire.
- **Morale:** each race has its own. Vaurak never fall back; Oort fall back early; Krellid swarm the nearest enemy. Below a threshold a unit falls back or surrenders.
- **Positions inside rooms:** rooms are already tiles. Each tile gets a cover value from the items in it (consoles and crates already exist as 3D items). Line of sight between tiles decides who can shoot whom. Hit chance = base × range fall-off × (1 − cover), shown as a % when you hover over a target.

## 5. Animations

### The plan: real 3D characters, animated in Blender by code

The close fight is already 3D, so the crew should be 3D too: rigged models with animation clips, blended in Godot by an AnimationTree. Movement then blends smoothly at any frame rate, a person can walk and aim at once, and hits play on top of whatever they are doing.

- **Made in Blender by code**, like the ship kit and the race bodies today (`art/pipeline/build_race_sprites.py`, `tools/blender/ship_kit.py`): one skeleton per body type, keyframes written by a script, exported as `.glb` with named clips. Everything is original and can be rebuilt at any time.
- **Why not Mixamo:** Adobe's free animations may be used in games, but the raw files may not be passed on, and this repository is public; they also only fit human bodies, not Krellid four arms or Oort tentacles. Mixamo could still be used as a guide to timing.
- **Painted look:** each body gets its Gemini-painted texture (the crew sheets in the art plan), so the 3D people match the paintings.

### Body types (one skeleton each)

Human (female / male / other share one skeleton with different proportions), Sylvari, Vaurak (tail), Aethel (crystal, floats slightly), Krellid (four arms), Oort (dome suit, tentacles), Pyre (armour shell).

### Clips per body

| Group | Clips |
|---|---|
| Moving | idle, idle alert, walk, run, side-step, turn on the spot, crouch, crouch-walk |
| Cover | into cover, cover idle, peek and shoot, blind fire |
| Guns | aim (pistol / long gun / heavy), fire (with recoil by weapon), reload, throw grenade, plant charge |
| Hand-to-hand | baton or knife swing (2-hit combo), punch combo, kick, block, guard stance, grapple and pin, being pinned, break free |
| Getting hit | flinch front / back / left / right, stagger, knocked down and get up, stunned (sparks round the head), glued (stuck, struggling) |
| Out cold and dead | fall and lie still breathing (out cold, can be revived), death (enemies only, see question 1), carried or dragged |
| Work | repair (welding), put out fire, console work, heal in the medbay, suit on |
| Zero g | float, tumble after a blow, push off a wall, magnetic boots walk |

About 40 clips per body; the Krellid and Oort get their own versions of the hand-to-hand clips (claws, tentacles).

### How it stays fluid in Godot 4.3

- **AnimationTree**: a state machine (move / fight / hurt / down) with a blend space for walk-run by speed, 0.1-0.2 s cross-fades between states.
- **Upper-body layer**: a filtered blend so the arms aim and shoot while the legs walk.
- **OneShot nodes** for hits, flinches and melee swings, so they play over anything and return.
- **Feet that do not slide**: walk speed and clip speed are tied together (the same rule the deck rigs use today).
- **Aim**: the chest and arms turn towards the target in code each frame.
- **Zero g**: knocked-out people and tumbling fighters drift with the push the fight rules already work out (m₁v₁ = m₂v₂).
- **Effects**: muzzle flashes, tracers and bolts you can follow, sparks on hits (no blood), shield shimmer on riot shields, stun sparks, an "OUT COLD" marker over downed people.

## 6. Weapons and items

The 8 weapons and 6 kit items in `gear.json` stay. Each gets a 3D model (Blender by code), a hand position on the skeleton, its own fire clip, sound and effect. New ones:

| New item | What it does | Why it teaches |
|---|---|---|
| Grav hammer (Vaurak) | Slow, huge knock-back | Momentum and impulse |
| Light lance (Aethel) | Beam that bends round glass | Refraction |
| Thorn rifle (Sylvari) | Spore pods that slow targets | — |
| Flamer (Pyre) | Starts fires, useless in vacuum | Combustion needs oxygen |
| Krellid claws | Natural weapons, fast combo | — |
| Oort stun-tendril | Long reach, stuns | — |
| Stretcher | Two crew carry a downed friend faster | — |
| Med-stim | Wakes an out-cold friend for 20 s | — |
| Deployable cover | Folding wall: cover in an empty room | — |
| Grapple jammer (ship kit) | Bonus to the JAM check | — |

Race weapons are dropped as loot from a captured armoury.

## 7. Order of work (proposed)

Each step ends with: tests passing, a smoke run with no SCRIPT ERROR, a recording looked at, a commit.

| Step | What | Size |
|---|---|---|
| 1 | Boarding warning with EVADE / JAM / LET THEM / BOARD FIRST, GRAPPLE button, `[?] grapple` card | 1 session |
| 2 | Dead in space (theirs and yours), reactor restart timer, scuttle, overkill, last stand, taken prisoner, new loot table | 1 session |
| 3 | Tile positions, cover and line of sight, hit chance shown, orders and the unit brain, morale by race | 2 sessions |
| 4 | **One** human body rigged in Blender with 6 clips (idle, walk, run, aim and fire, flinch, out cold) in the 3D fight: owner checks the look | 1 session |
| 5 | All clips for the human body, then the other 6 bodies | 3-4 sessions |
| 6 | 3D weapon models, effects, sounds; new race weapons and items | 2 sessions |
| 7 | Painted textures on the bodies (Gemini prompts, owner paints) | with the art plan |
| 8 | Test pilot plays 50 boardings and reports the balance and fight times | 1 session |

Steps 1-3 need no art and can start at once. Step 4 needs **Blender**, which is not installed in the cloud container (Godot 4.3 now is); it is on the owner's PC.

## 8. Questions for the owner

1. **Death.** Your crew are never lost for good today ("down" means hurt and rescued). Should enemies be able to die, or are all fighters knocked out cold (better for a school game, and it makes the no-kill capture bonus easy to explain)? Should your own crew be able to die on Stretch?
2. **Animation route.** Blender by code (original, fits every alien body, rebuildable) as recommended, or Mixamo for humans?
3. **Taken prisoner.** Is losing cargo and some money and waking at a station the right price for losing a last stand?
4. **Order.** Start with steps 1-3 (rules, no art) while the hull art is painted, then step 4?

## Sources

- FTL boarding rewards (player estimates, not official): [GOG forum](https://gog.com/forum/ftl_advanced_edition/boarding_parties_and_loot/page1), [Steam discussion](https://steamcommunity.com/app/212680/discussions/0/530646080843147113)
- Godot AnimationTree (state machine, blend spaces, OneShot, filters): [Godot docs](https://docs.godotengine.org/en/stable/tutorials/animation/animation_tree.html)
- Mixamo licence: [Adobe Mixamo FAQ](https://helpx.adobe.com/creative-cloud/faq/mixamo-faq.html), [Adobe community licensing FAQ](https://community.adobe.com/t5/mixamo-discussions/mixamo-faq-licensing-royalties-ownership-eula-and-tos/td-p/13234775)
