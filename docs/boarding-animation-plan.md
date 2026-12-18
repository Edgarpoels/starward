# Starward: boarding, fighters and weapon tiers

Rewritten 17–18 Dec 2026 (overnight) after the owner's decisions. Replaces the Blender-3D-character plan of 17 Dec.

## The owner's decisions (17 Dec, evening)

- **Characters are painted 2D figures in the 3D ships**, like the HD-2D Switch RPGs (Octopath Traveler). No Blender 3D people.
- **Animation must be fluid and natural**, with many frames; races move differently (slower, quicker, more or less agile).
- **Boarding the Black Flag + X4 way**: wear a ship down until it can be boarded, send boarding pods, weigh strength against resistance, a morale bar, double loot, choose a prize. Enemies can try to board you; you get a warning and a chance to escape.
- **Weapons in 8 tiers**, improved the way the old Buck Rogers games did it.
- Combos, a roundhouse kick, different sword strokes; research how other games do combat.

## What was built overnight (branch `claude/continue-build`)

### Fighters: paint once, animate with bones

- **How**: Gemini paints each character once per view; the painting is cut into parts and moved on bones (`src/render/CutoutRig.gd`). Every move is key poses with smooth curves between them, worked out fresh each frame, so there is no frame limit and no flicker from repainting (`src/render/FightAnim.gd`).
- **Moves**: idle, guard, walk, **run** (research-based: a flight phase, the swing knee folds to about 115°, hips highest in the air), aim, shoot, rifle burst, reload, **jab, cross, hook, uppercut, elbow, knee, front kick, roundhouse** (shift, chamber, turn over, extend, head goes back), **spinning back kick** (facing flips mid-spin), **sweep**, block, flinch, stagger, knockdown, out cold (breathing), get up, die, throw, and **six sword strokes**: diagonal down, backhand, rising cut, overhead chop, thrust (lunge), spin slash.
- **Combos** chain with cancel windows: boxer, kicker, spinner, clinch and three sword strings; races prefer their own strings.
- **Game feel**: hit-stop of 3 / 5 / 9 frames by hit strength, flash, shake, knock-back, sparks, swing trails.
- **Races** (`FightAnim.RACE`): tempo, wind-up length, crouch, lean, bounce, arm swing and a spring that settles heavily (Vaurak), snaps and jitters (Krellid), flows (Sylvari), floats (Aethel) or wobbles (Oort).
- **In the game**: `src/render/RigSprite3D.gd` stands each painted fighter upright in the 3D close-combat rooms (HD-2D). The fight rules drive the moves. Pyre have no rig yet and keep the old sheets.
- **Test bench**: `godot --path . res://src/scenes/AnimTest.tscn` (moves), `-- --races`, `-- --tiers`. Videos: `docs/anim-test2-moves.mp4`, `docs/anim-test2-races.mp4`, `docs/anim-test2-tiers.mp4`, `docs/hd2d-close-combat.mp4`.
- **Research**: `docs/combat-animation-research.md` (run cycle, frame data, roundhouse, swords, hit-stop, readable auto-fights, free materials, sources).

### Boarding the Black Flag / X4 way (`Encounter.gd`, `CloseCombat.gd`)

- At zero hull a ship goes **DEAD IN SPACE** (reactor down, crew dazed, slow tumble) instead of exploding. Overkill (below −25 % of its hull), a crewless ship, or a second time at zero breaks it up.
- Her engineer **restarts the reactor in 45 s** unless your party holds her REACTOR room.
- A ship under 35 % hull with shields down can also be boarded (harder: crew awake).
- **B: boarding plan**: your boarding strength (best 4 crew: best blow × (1 + armour)) against their resistance (crew fit to fight × gear × morale), odds STRONG / EVEN / RISKY, and pods crossing at t = d ÷ v.
- Inside: **morale bar**; under 35 % they surrender. Guns hold fire on a ship being taken.
- **Capture → choose a prize**: strip her (×2.5), patch your hull to 100 % (×2), take her stores (fuel and 4 missiles, ×2) or free her crew (standing +15, ×1.6).
- **Enemy grapple runs**: boarding races warn you (BOARDING ATTEMPT, 6 s; 8 s on Support, 4 s on Stretch). Escape by opening the gap faster than 12 m/s (Δv = a × t) or getting past 430 m.
- **Our ship dead in space**: boarders hold fire and come aboard. **Last stand** on a dark ship. Lose it and they take your cargo and a quarter of your money, then let you go (no game over).
- The silent orbit lock is gone. The BOARD card explains the physics.

### Weapon tiers 1–8 (`src/data/gear.json` "families", `src/sim/Gear.gd`)

- Families: **blade, baton, pistol, arc, rifle, heavy, shield, armour**, each with 8 tiers up the ladder of physics: chemical, magnetic, light, microwave, plasma, particle, fusion, gravity. Each tier has a one-line science note.
- Damage × (1 + 0.32 (N − 1)), price × 1.75^(N − 1). Lasers and above barely recoil and reach one tile further. Plasma can start fires. Particle tiers and up stun. Shields block more as they climb, and armour runs from 0.3 to 3.0.
- Tier 1 keeps the old item ids, so saves still load.
- **Unlocking**: outfitters sell up to tier 2 + (clues found ÷ 2). The Outfitter offers each family's next step.
- **Enemies**: crews carry better gear in later eras (middle +2, late +4).
- **Looks**: each tier has its own colour and the effects grow: trails, a glowing edge, particles, afterimages, and a shockwave at tier 8.

### Second half of the night: making fights read and feel right

- **Every blow connects**: fighters step into range (punch about 95 px, kick 105, clinch 74) and press forward through a combo.
- **Hit reactions by zone** (Sifu, Arkham): the head snaps, the body folds, the legs go; finishers knock down.
- **Finisher cam** (Assassin's Creed, Sifu): a knockdown pushes the camera in with a moment of slow motion. **K** turns it off; the choice is saved.
- **Readable gunfights** (X4): each shot flies as a bolt in the weapon's tier colour, and the fighter shows a gun or a blow to match the fight rules. Gunners in guard stance kneel to shoot.
- **Parries, smears, surrender** (Black Flag): guarding fighters block light blows with a spark and a clang; swings leave smears; a beaten crew kneels with hands up.
- **Weapons look and sound their tier**: revolver to energy pistol, steel knife to gravity blade; one synthesised sound per tier (`tools/audio/make_weapons.py`).
- **HD-2D finish**: a gentle tilt-shift and vignette on the close-combat views (`--notilt` to compare; `docs/tiltshift-before-after.png`).
- **Life**: crews never move in lockstep; starport officers breathe and shift their weight; crew work at consoles, weld and fight fires.
- Videos: `docs/overnight-highlights.mp4` (67 s reel), `docs/finisher-cam.mp4`, `docs/anim-test2-*.mp4`.

### Free motion capture on our painted rig (18 Dec, 03:50)

- The asset session's CC0 clips (Quaternius UAL1/UAL2, branch `claude/assets-cc0`) are converted to our pose keys by `tools/anim/mocap_to_poses.py` into `assets/anim/mocap_poses.json` (43 clips, 267 KB) and load as `mc_*` clips.
- `AnimTest -- --mocap` plays each hand-made move beside its mocap version: `docs/anim-test3-mocap.mp4`.
- Seen: the mocap sword strokes, walk, crouch and death are more natural (real weight shift, lunges). The hand-made guard, punch combos and race variations read better for a fighting game. The mocap punches and kicks return to a fists-up guard (added by the asset session at 03:56, with front kicks, stagger, roll, lunge, a two-handed rifle and a sword guard). There is no CC0 roundhouse or spinning kick, so those stay hand-made.
- **The owner chose a mix (18 Dec).** Motion capture now drives: fists-up guard, jab, cross, hook, front kick, sword stroke, the three-cut sword combo, a heavy sword string, the lunge, the stagger and the two-handed rifle (`FightAnim.MIX`). Hand-made stays for: roundhouse, spinning kick, sweep, clinch, uppercut, the race moves, walk and run, the falls and get-up, work, parry and surrender. The hand-made versions are kept as `hm_*` clips.
- Weapon clips swap left and right so the weapon is in the near hand; contact frames come from the joints (fist, foot or blade furthest forward).
- Swords and batons reach 0.35 m further than fists in the fight rules, so swordsmen engage from blade range.
- Sword cuts (fixed 18 Dec): the mocap cuts swing across the body and read low from the side, so the converter lays a hand-keyed sword arm over the mocap body around each contact (wind-up, strike at chest height, follow-through, one continuous track), adds a wrist so the blade is not a spear, and times contact by the blade tip. Not checked: how the mix feels on the owner's PC.

## Next steps (proposed)

1. **Owner checks the look** of `docs/hd2d-close-combat.mp4` and the test videos.
2. **Front and back views**: walking up or down the screen now shows the painted front or back still; a rigged front and back (build plan step 7) would let them fight facing the camera.
3. **Rigs for every face**: done for all 15 human uniforms and six alien races.
4. **Pyre rig** (armour shell).
5. **Remaining enemy hulls** (Gemini prompts on Drive; Vaurak done) built into 3D hulls.
6. **Free assets**: the new "starward" environment can reach OpenGameArt, Quaternius, Kenney and CMU mocap, which this session could not.

## Questions for the owner

1. Can enemies die, or is everyone knocked out cold? (Right now enemies can play a death fall in the test bench. In the game everyone goes "down" and lies still.)
2. Is losing your cargo and a quarter of your money the right price for losing a last stand?
3. Is tier 2 + clues ÷ 2 the right speed for unlocking better weapons?
4. The Pyre flagship is on a knife-edge for the test pilot: one career run won with 1 hull left, another lost twice before winning (day 357). Ease it a little?
5. Battle Practice: the test pilot wins every fight with full hull. Is practice meant to be that gentle?
6. Is the finisher cam's slow motion too much, or should it be off by default on phones?
7. Watch `docs/anim-test3-mocap.mp4`: for each move, hand-made (left) or motion capture (right)?
