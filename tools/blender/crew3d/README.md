# Crew 3D: three paintings in, a rigged and animated model out

A free pipeline. Blender (run as a Python module), numpy and Pillow do everything on the CPU: no paid
service, no AI model, no graphics card. The body and skeleton come from the Quaternius Universal
Animation Library mannequin (CC0), so every crew model shares one skeleton and one set of animations.

## From the three Gemini pictures to a model

1. **Paint three pictures** of the same character: FRONT (facing you), SIDE (facing to the *left* of
   the picture) and BACK. Same size and the same pose in all three: standing straight, arms down or
   in a slight A-pose, feet a little apart, nothing held. Plain #808080 grey background, or a
   transparent background. 2048 px tall is ideal; small pictures work, but faces then go soft.
2. **Body fit.** The mannequin's arms are lowered to the angle in the pictures (found automatically by
   trying angles and keeping the best silhouette overlap). The body is then warped, row by row, so its
   front outline matches the front picture and its side outline matches the side picture: jacket
   width, trouser legs, boots, hair volume. Height landmarks (crotch, neck) are matched first. The
   skeleton's joints move with the warp; the skin weights stay as Quaternius made them.
3. **One smooth skin.** The mannequin (102 separate plastic pieces) is remeshed into one closed
   surface, softened and reduced to 12,000 triangles; weights are copied from the original surface.
   Fingers are set to a relaxed half-fist (the clips are corrected so their finger poses do not
   change). The fitted body is turned back to the T-pose about the *fitted* shoulder pivot (turning
   it about the mannequin's own pivot threw the arms out and gave pointed shoulders on broad figures).
   Above the neck only the head itself is fitted: horns, antennae and loose locks that stand apart
   from the head are painted on, not modelled (fitting them made pointed heads).
4. **Texture.** New UVs (Smart UV Project). Each texel looks at the front, back and both side views,
   keeps the ones that can actually see it (depth test) and that it faces, and blends them, the front
   picture weighted highest. Spots no picture sees (armpits, inner legs, soles) take the colour of
   their nearest seen neighbours. Green or blue fringe from keying is removed at the outline. One
   1024 x 1024 texture (JPEG inside the GLB).
5. **Animations.** 19 clips, in place, on the same skeleton: Idle_Loop, Walk_Loop, Jog_Fwd_Loop,
   Sprint_Loop, Sword_Attack, Sword_Idle, Sword_Block, Sword_Heavy_Combo, Sword_Dash, Melee_Hook,
   Melee_Hook_Rec, Punch_Jab, Punch_Enter, Hit_Chest, Hit_Knockback, LayToIdle, Pistol_Aim_Neutral,
   Pistol_Shoot, Roll (every clip Fighter3D's RIGS table asks for). The UAL2
   clips use Unreal-style bone names; they are renamed onto the UAL1 (`DEF-`) skeleton, which has the
   identical rest pose, so the retarget is exact (checked bone by bone).
6. **Export** one GLB: mesh, skeleton (53 bones), texture and clips, about 1.1 MB. `slim_glb.py` then
   drops the animation channels that only repeat a bone's rest value (most translations and scales;
   Godot drops them on import anyway), which takes a third off the file.

**Godot note:** on import Godot removes a `_Loop` ending and marks the clip as looping, so in Godot the
clips are called `Idle`, `Walk`, `Jog_Fwd`, `Sprint`; the others keep their names.

## How to run

```
/opt/bl/bin/python -I tools/blender/crew3d/make_crew3d.py \
    --front CAPTAIN-3D-FRONT.png --side CAPTAIN-3D-SIDE.png --back CAPTAIN-3D-BACK.png \
    --out assets/models/crew/captain.glb --check docs/crew3d-captain-check.png
```

About 20 to 30 seconds. Options:

| option | meaning |
| --- | --- |
| `--height 1.8` | height in metres (soles to crown) |
| `--arm-angle 76` | arm angle below the T-pose in degrees (default: found automatically) |
| `--tint #rrggbb` | multiply a colour into the texture (quick uniform variants) |
| `--tex 1024` | texture size (2048 for close-ups; the file grows) |
| `--sharp 3` | how hard the seams between views are (higher = less blur, harder seams) |
| `--curl 50` | finger curl of the rest pose in degrees |
| `--tris 12000` | triangle budget |
| `--quaternius DIR` | folder with `UAL1_Standard.gltf`, `AnimationLibrary_Godot_Standard.bin`, `UAL2_Standard.glb`. Default: copied out of git from `origin/claude/assets-cc0` |
| `--work DIR` | keep the baked texture and the silhouette overlays (`fit_front.png`, `fit_side.png`: red = picture only, green = model only, yellow = both) |
| `--tail` | the figure has a tail (Vaurak): see below |
| `--no-clips` | mesh + skin only, no animations (see below why the crew keep theirs) |
| `--check FILE` | check sheet: the pictures next to flat renders of the model, plus Walk and Melee_Hook frames |

Check the import in Godot:

```
godot --headless --path . --import
godot --headless --path . --script res://tools/blender/crew3d/godot_check.gd -- res://assets/models/crew/captain.glb
```

## All crew at once

```
/opt/bl/bin/python -I tools/blender/crew3d/build_all.py --jobs 4 [--checks /tmp/checks] [--only vaurak_f]
/opt/bl/bin/python -I tools/blender/crew3d/contact_sheet.py --out docs/crew3d-all.png assets/models/crew/*.glb
godot --headless --path . --import
godot --headless --path . --script res://tools/blender/crew3d/godot_check.gd -- res://assets/models/crew/
```

`build_all.py` builds every folder of `art/figures_painted/` (dir0 front, dir2 side, dir4 back) into
`assets/models/crew/<folder>.glb`, about 4 minutes for all 33 on 4 CPU cores. The file name is the
figure key the game uses everywhere else (`RigSprite3D.key_for`: `human_<caste>_<sex>`,
`<race>_<sex>`). `captain.glb` (the key `Fig3D.model_key` gives the captain) is built on its own from
the CAPTAIN-3D pictures (see "The captain" below); `--captain-copy` brings back the old copy of
`human_aurel_m.glb`. About 1.1 MB each, plus the textures Godot extracts on import
(`<key>_albedo.jpg`).

**Borrowed clips.** Fighter3D borrows clips from `mannequin.glb` for a model exported without any
(`--no-clips`, about 0.46 MB instead of 1.1 MB). Each fitted skeleton has its own hip height and
root, so the borrowed position tracks are retargeted: the game keeps the model's own rest position
and adds the clip's offset from the mannequin's rest (`own_rest + (key - mannequin_rest)`), which is
what Blender writes into a fitted model's own clips anyway (checked: a model with its own clips and
the same model borrowing agree to within 1 cm at hips and feet). The crew GLBs still carry their own
clips; rebuilding them with `--no-clips` would save about 0.6 MB each (about 20 MB for all 34).

## The captain

```
/opt/bl/bin/python -I tools/blender/crew3d/prep_sheet.py --front CAPTAIN-3D-FRONT.jpg \
    --side CAPTAIN-3D-SIDE.jpg --back CAPTAIN-3D-BACK.jpg --out /tmp/prep/CAPTAIN \
    --erase front:1084,490,1156,600 --erase side:925,478,988,558 --badge front:1120,546,19
/opt/bl/bin/python -I tools/blender/crew3d/make_crew3d.py --front /tmp/prep/CAPTAIN/front.png \
    --side /tmp/prep/CAPTAIN/side.png --back /tmp/prep/CAPTAIN/back.png --tex 1024 \
    --out assets/models/crew/captain.glb
```

The Gemini captain pictures wear a third-party chest insignia. It must not be in the game:
`--erase view:x0,y0,x1,y1` paints a box out to the tunic colour around it (inpainted from the
surrounding figure pixels, so folds carry on), and `--badge view:cx,cy,r` paints a small gold
six-point Starward star in its place on the front. The side view is erased too; the back has none.
Check `docs/captain3d-check.png` after any rebuild.

## Enemies (round 8 boarding sheets)

```
/opt/bl/bin/python -I tools/blender/crew3d/prep_sheet.py --sheet ENEMY-R8-HUMAN-HEAVY.jpg --out /tmp/eprep/HUMAN-HEAVY
/opt/bl/bin/python -I tools/blender/crew3d/build_enemies.py --prep /tmp/eprep --jobs 4 [--only HUMAN-HEAVY] [--checks /tmp/checks]
/opt/bl/bin/python -I tools/blender/crew3d/contact_sheet.py --out docs/enemies3d-round8.png --yaws 0,90 \
    --refs /tmp/refs --cols 4 assets/models/enemy/*.glb
```

`prep_sheet.py` cuts a Gemini sheet (three views side by side on a gradient studio backdrop with a
floor and contact shadows) into transparent `front/side/back.png`: it models the backdrop row by row,
keys out what matches it (with a stricter dark threshold near the feet for floor shadows), splits
the three figures by columns and blobs (a tail stays with its view), fills small holes and writes
`masks.png` to check by eye.

`build_enemies.py` turns every `<RACE>-<ROLE>` folder into `assets/models/enemy/<name>.glb`, the
names `Fig3D.enemy_path` loads: `captain_<race>` for CAPTAIN, `<race>` for the base role (WARRIOR;
TROOPER for human and pyre; RAIDER for scavenger) and `<race>_<role>` for the rest (HEAVY, SCOUT).
Models are 9000 triangles with a 512 texture and no clips (they borrow, see above), about 0.46 MB;
Vaurak keep their own clips because the tail sway is baked into them (about 1.04 MB).

**Vaurak tail** (`--tail`, `tail.py`): the tail is cut out of the pictures before the body fit (side:
everything behind the back line below the waist; front and back: non-green pixels between the
trouser legs and anything beside them below the hands, so the green uniform is assumed). A tapered
tube is built from the side picture (centre line and thickness in bins along the tail) with the tip
swung to the side as in the front picture, skinned to four bones `Tail.01`-`Tail.04` parented to
`DEF-hips`, and painted from the side pictures only. A gentle side-to-side sway (4 to 10 degrees,
the tip lagging, whole swings per clip so loops still loop) is **baked into every clip**, so the game
needs no code for it; the bones are ordinary skeleton bones, so a `SkeletonModifier3D` could add more
on top.

**Krellid and Oort** go through as they are: both are upright in uniform. The krellid's
backward-bending, clawed legs are painted on straight mannequin legs (the claws widen the feet a
little); the Oort's head is a fitted ball with the tentacles painted on.

## Limits (be honest about these)

- **It is a fitted mannequin, not a sculpt.** The outline matches the pictures from the front and the
  side; the shape in between is the mannequin's. Collars, epaulettes, pockets, the nose and ears are
  painted on, not modelled. Seen at 45 degrees it looks less like the painting than from the front.
- **Seams.** Where the front and side pictures meet (sides of the jacket, cheeks) colours blend over
  a few centimetres. If the three pictures disagree (different lighting, a badge that moves) it shows.
- **Painted light is baked in.** The paintings already have light and shadow; the game adds its own.
  Flat, evenly lit pictures give a better model.
- **Arm pits and the shoulder top** can show small creases or a pointed shoulder because a T-pose
  body is lowered into an A-pose. A painting with the arms at about 45 degrees gives cleaner shoulders.
- **Loose clothes** (long coats, capes, skirts, big hair) follow the legs and will stretch when
  walking. Keep the first crew in fitted uniforms.
- **Hands** are mitten-like half-fists. Fine at game distance, not for close-ups.

Compared with Meng To's Rain Hollow characters (hand-modelled, or AI-generated meshes cleaned up),
this is a step below: the silhouettes and colours are right, the forms in three-quarter view are
softer and the face is a painting on an egg. It is free, repeatable in seconds, and every crew member
shares one skeleton and one animation set.

## Aliens with extra parts (proposal for later)

- **Krellid (extra arms):** duplicate the arm chain as `DEF-upper_arm2.L/R`, `DEF-forearm2.L/R`,
  `DEF-hand2.L/R` from `DEF-spine.002`, a little lower than the real arms. In Godot copy the real arm's
  pose onto the second pair with a small time offset (or play a second clip on them), so they move
  without new animations.
- **Oort (non-human body):** if the creature is roughly upright, warp the mannequin as here; if it
  is not (a blob, a crawler), make a separate base body with its own few bones and own clips: the
  texture projection and export steps work unchanged on any skinned mesh.

The current Krellid and Oort paintings are upright and two-armed, so neither is needed yet.

## Files

- `make_crew3d.py`: the pipeline (fit, texture, export).
- `tail.py`: the Vaurak tail (cut, tube, bones, sway).
- `slim_glb.py`: drops rest-value animation channels and rebuilds the GLB's buffer.
- `build_all.py`: every figure in `art/figures_painted/`, in parallel.
- `prep_sheet.py`: cuts a Gemini sheet (or three single pictures) into keyed views; badge erase.
- `build_enemies.py`: every enemy race and role folder into `assets/models/enemy/`, in parallel.
- `contact_sheet.py`: front renders of many GLBs in one labelled grid (`docs/crew3d-all.png`).
- `check_sheet.py`: the check sheet renderer (Blender Workbench, headless).
- `godot_check.gd`: headless Godot check (clips, bones, triangles); give it a folder for one line per GLB.

## Real parts for an enemy (`armour_up.py`)

The warped body can only carry what lies on it: horns, shoulder plates and claws end up as paint, and hands as thin hooks. This step
runs after `build_enemies.py`, on its GLB, once per model (keep the plain one if you want to try again: `git show c7edf43:assets/models/enemy/vaurak.glb`):

```
/opt/bl/bin/python -I tools/blender/crew3d/armour_up.py --in PLAIN.glb --out assets/models/enemy/vaurak.glb --style raider
godot --headless --path . --import
```

Styles: `raider` (vaurak), `heavy`, `scout`, `captain`: colours and how big the horns and spikes are (0 = none), read off the paintings in
`docs/enemies3d-round8.png`. It builds clawed hands with a cuff over the join, shoulder, arm, hip, knee and shin plates cut to the measured body,
horns, belt, toe claws and a round tail; evens the skin weights; keeps every clip as it was. About 13,000 triangles, 1.4 MB, one material.
Bones it adds: `Swing.Hip…`, `Swing.Strap…` (and the old `Tail.…`) are swung by `Fighter3D._swing` in every move; `Mark.crown` is the top of the
head without the horns, so horns do not shrink the body. See old and new side by side: `tests/demo_compare.tscn`.
Another race needs its own `build_…` function; the plate, horn, tube and hand builders are shared. Blender: `python3.11 -m venv /opt/bl; /opt/bl/bin/pip install "bpy<5" numpy pillow`.

## Hips that bend (`even_hips.py`)

`python3 -I tools/blender/crew3d/even_hips.py FILE.glb …` evens how the skin follows the bones below the waist, straight in the GLB. **Run it on every
character after `build_all.py` or `build_enemies.py`** (not on the Vaurak enemies: `armour_up.py` does it). A file is marked, so twice is harmless.
