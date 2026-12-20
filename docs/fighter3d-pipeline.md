# 3D crew: from Blender to a fighter on the deck

Our crew and foes are moving from painted 2D cut-outs to rigged 3D models, in the manner of Meng
To's *Rain Hollow*. Everything here is free: the skeleton and the animation clips are Quaternius's
CC0 **Universal Animation Library** (UAL), and the models are built in Blender. No paid tools,
no Tripo, no Mixamo.

Watch it working: `docs/fighter3d-standin.mp4` (recorded from `tests/demo_fighter3d.tscn`).

## The pieces

| file | what it is |
|---|---|
| `assets/models/standin/mannequin.glb` | the UAL mannequin, its skeleton and 14 clips, packed into one 1.5 MB file |
| `tools/anim/pack_standin.py` | builds that file from the UAL sources (standard library Python only) |
| `src/render/Fighter3D.gd` | plays any GLB on this skeleton: walk/run blend, retimed blows, reactions, hand socket, crew tint |
| `tests/test_fighter3d.gd` | 62 checks (loads, bones, no foot slide, contact on the impact tick, socket, two fighters apart) |
| `tests/demo_fighter3d.tscn` | the recorded demo |

The folder is still called `standin` because the mannequin was first meant as a stand-in. It is
now the base for every crew member: the skeleton is final.

## The route: our Blender model on the Quaternius skeleton

1. **Get the skeleton.** The UAL sources are on the `claude/assets-cc0` branch:
   ```
   mkdir -p ~/ual && cd ~/ual
   for f in UAL1_Standard.gltf AnimationLibrary_Godot_Standard.bin; do
     git show origin/claude/assets-cc0:art/ref/anim/quaternius/$f > $f; done
   ```
   In Blender: *File → Import → glTF 2.0*, pick `UAL1_Standard.gltf`. You get an armature called
   `Rig` (bones named `DEF-hips`, `DEF-hand.R`, …) and the grey mannequin mesh.
2. **Model over the mannequin.** Build the crew member around the mannequin in its rest pose, so
   the joints sit where the mannequin's do. Do not move, rename, add or delete bones, and do not
   scale the armature. Height does not matter much (the game scales every model to 1.8 m), but
   keep the proportions close to the mannequin's or the clips will look wrong (hands through the
   hips, feet through the floor).
3. **Skin it.** Easiest and cleanest: give the new mesh a *Data Transfer* modifier with the
   mannequin as source, *Vertex Data → Vertex Groups*, *Nearest Face Interpolated*, apply it, then
   parent the mesh to `Rig` with *Armature Deform* (no automatic weights). That copies the
   mannequin's weights, which already move well with every UAL clip. For loose parts (coats,
   packs) fix the weights by hand. Then delete the mannequin mesh.
4. **Keep it light (phones).**
   - at most **20,000 triangles** per crew member (the mannequin is about 5,700);
   - **one material, one 2048 × 2048 colour texture** (JPEG is fine); no normal map needed for
     the diorama camera;
   - at most 4 bone weights per vertex (Blender's glTF export does this for you).
5. **Export.** *File → Export → glTF 2.0*:
   - Format: **glTF Binary (.glb)**;
   - Include: *Selected Objects* (the mesh and `Rig`);
   - Transform: *+Y Up* (the default);
   - Mesh: *Apply Modifiers* on; no Draco compression (Godot cannot read it);
   - Armature: *Export Deformation Bones Only* on;
   - Animation: **off**. The clips come from the mannequin pack (see below). Turn it on only for
     clips made for this character alone, and name them as in the table below.
6. **Drop it in.** Put the file in `assets/models/crew/<name>.glb` and open the project once
   (or run `godot --headless --path . --import`). Then:
   ```gdscript
   const Fighter3D = preload("res://src/render/Fighter3D.gd")
   var f := Fighter3D.new()
   f.model_path = "res://assets/models/crew/<name>.glb"
   f.tint = Color(0.2, 0.72, 0.78)      # crew colour
   add_child(f)
   ```
   A model with no clips borrows every clip from `mannequin.glb` (`clip_path`), with the track
   paths moved over to its own skeleton. Bone names match whether Blender wrote `DEF-spine.001`
   or something renamed it to `DEF-spine_001`.

Blender can also do steps 1 and 5 without the window, as a script (`/opt/bl/bin/python -I` has
`bpy` here): `bpy.ops.import_scene.gltf(filepath=...)` and
`bpy.ops.export_scene.gltf(filepath=..., export_format="GLB", use_selection=True, export_animations=False)`.

## The tables to fill (`src/render/Fighter3D.gd`)

- **`RIGS`**: one row per skeleton. `quaternius` is ours and is tried first; `mixamo` is an
  optional second row, kept in case a free Mixamo-named rig is ever used. `bones` maps our roles
  (hips, hands, feet, toes, head) to bone names; `clips` maps our roles to clip names. A clip role
  can list alternatives, and an alternative can be a list of clips played end to end (the hook is
  `Melee_Hook` then `Melee_Hook_Rec`).
- **`MOVE_CLIP`**: which clip each StrikeClock move plays (maul and lunge use the sword swing for
  now).
- **`CONTACT_OVERRIDE`**: the contact time in seconds when "the striking hand furthest ahead" is
  not the blow (a kick, a two-handed overhead). Leave it empty and it is measured.
- **`STRIKE_HAND`**: which hand lands the blow when it is not the right one (the jab is the left).
- To use **more UAL clips** (UAL1 and UAL2 have about 90 between them: kicks, shield, pistol,
  crouch…), add them to `CLIPS` in `tools/anim/pack_standin.py`, run
  `python3 tools/anim/pack_standin.py ~/ual assets/models/standin/mannequin.glb` (with
  `UAL2_Standard.glb` in `~/ual` too), re-import, and name them in `RIGS`.

## How the timing works

- **Walking without sliding.** Every clip is made "in place". When a model loads, Fighter3D plays
  the walk and run in its head and measures how fast the planted foot moves backwards (a straight
  line fitted to the ball of the foot while it is down). That is the speed the clip was drawn for.
  It then plays the loop at *ground speed ÷ that speed*: walking at 1.4 m/s, the UAL walk (drawn
  for 1.04 m/s) plays at 1.35×. Idle blends into walk up to 1.4 m/s and walk into run up to 3.5
  m/s (the numbers from `Locomotion.gd`); walk and run share one phase so the feet stay in step
  through the blend.
- **Blows on StrikeClock's tick** (the "two clocks" method from video-to-animations).
  StrikeClock decides when a blow lands (the impact tick) and when the fighter is ready again. The
  clip has its own contact frame: the moment the striking hand is furthest forward. Fighter3D
  pins the contact frame to the impact tick first. The last part of the clip before contact
  (as long as StrikeClock's `hit_at`) plays at its real speed, so the blow itself stays sharp; the
  rest of the clip before that is stretched, eased in and out, over the wind-up, which is the
  anticipation the player reads. Everything after contact is spread over the recovery. The test
  checks, on the posed skeleton, that the hand is furthest out within one tick of impact for the
  hook, blade, maul and lunge, and for a quicker (Stretch) wind-up.
- **Reactions** follow StrikeClock's events: `hit` plays the flinch, `block` finishes the guard
  (raised at the attacker's `commit`, when the aim locks), `dodge` the roll; `knock_down()` ends
  lying down and `get_up()` stands again.
- **Same in, same out.** The pose depends only on the fighter's own clock; two fighters never share
  animation state (each builds its own AnimationTree).
- **Weapon socket.** `weapon_socket` is a `BoneAttachment3D` on the right hand: hang a blade or a
  pistol on it. `hand_world_position()` gives the point for hit sparks.
- **Look.** `set_tint(colour)` colours a plain model outright (darker parts darker) and washes a
  textured one lightly; toon shading and a rim light suit the HD-2D camera.

## Known rough edges

- The UAL walk is not quite symmetric: its left foot is drawn for 0.99 m/s, its right for
  1.08 m/s. One playback rate leaves up to about 5 cm of slide on one foot per step (it would be
  about 20 cm without the fix). Foot IK would remove it; not done yet.
- The UAL jog (`Jog_Fwd_Loop`) is drawn with a very quick foot (about 5.7 m/s while planted), so
  at 3.5 m/s it plays at about 0.6× and looks a little slow. A run made for 3.5 m/s, or
  `Sprint_Loop`, would suit better.
- `Melee_Hook` is a lunging punch, not a thrown hook; StrikeClock's hook has 6.5 m reach. For now
  it reads as a heavy punch at close range.
- Not tried on a phone, in the web export or in an APK. The mannequin is light (5,700 triangles,
  no textures), but a 20k-triangle crew with shadows on a phone needs checking on the device.

## Checks

```
godot --headless --path . --script tests/test_fighter3d.gd      # RESULT passes=62 fails=0
VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --write-movie /tmp/f3d/out.png \
  --fixed-fps 30 res://tests/demo_fighter3d.tscn -- --quit-after-show
ffmpeg -framerate 30 -i /tmp/f3d/out%08d.png -c:v libx264 -pix_fmt yuv420p -crf 26 docs/fighter3d-standin.mp4
```
