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
   change).
4. **Texture.** New UVs (Smart UV Project). Each texel looks at the front, back and both side views,
   keeps the ones that can actually see it (depth test) and that it faces, and blends them, the front
   picture weighted highest. Spots no picture sees (armpits, inner legs, soles) take the colour of
   their nearest seen neighbours. Green or blue fringe from keying is removed at the outline. One
   1024 x 1024 texture (JPEG inside the GLB).
5. **Animations.** 17 clips, in place, on the same skeleton: Idle_Loop, Walk_Loop, Jog_Fwd_Loop,
   Sprint_Loop, Sword_Attack, Sword_Idle, Sword_Block, Melee_Hook, Melee_Hook_Rec, Punch_Jab,
   Punch_Enter, Hit_Chest, Hit_Knockback, LayToIdle, Pistol_Aim_Neutral, Pistol_Shoot, Roll. The UAL2
   clips use Unreal-style bone names; they are renamed onto the UAL1 (`DEF-`) skeleton, which has the
   identical rest pose, so the retarget is exact (checked bone by bone).
6. **Export** one GLB: mesh, skeleton (53 bones), texture and clips, about 1.4 MB.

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
| `--check FILE` | check sheet: the pictures next to flat renders of the model, plus Walk and Melee_Hook frames |

Check the import in Godot:

```
godot --headless --path . --import
godot --headless --path . --script res://tools/blender/crew3d/godot_check.gd -- res://assets/models/crew/captain.glb
```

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

## Aliens with extra parts (proposal)

Use the same skeleton for the body so every clip still plays, and add parts:

- **Vaurak tail:** add a chain of 4 to 6 bones (`Tail.01` to `Tail.06`) parented to `DEF-hips`, and a
  tapered tube mesh skinned to them. The human clips do not move these bones; add a small
  procedural sway in Godot (a `SkeletonModifier3D` or a spring on each bone) so it follows the hips.
  The tail is painted in the side and back pictures; the projection colours it like the body.
- **Krellid (extra arms):** duplicate the arm chain as `DEF-upper_arm2.L/R`, `DEF-forearm2.L/R`,
  `DEF-hand2.L/R` from `DEF-spine.002`, a little lower than the real arms. In Godot copy the real arm's
  pose onto the second pair with a small time offset (or play a second clip on them), so they move
  without new animations.
- **Oort (non-human body):** if the creature is roughly upright, warp the mannequin as here; if it
  is not (a blob, a crawler), make a separate base body with its own few bones and own clips: the
  texture projection and export steps work unchanged on any skinned mesh.

The tool does not do these yet: the extra bones and the part meshes are the next step, and need one
example painting of each alien to test.

## Files

- `make_crew3d.py`: the pipeline (fit, texture, export).
- `check_sheet.py`: the check sheet renderer (Blender Workbench, headless).
- `godot_check.gd`: headless Godot check (clips, bones, triangles).
