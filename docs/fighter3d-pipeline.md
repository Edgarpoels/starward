# 3D crew: from Blender to a fighter on the deck

Our crew and foes are moving from painted 2D cut-outs to rigged 3D models, in the manner of Meng
To's *Rain Hollow*. Everything here is free: the skeleton and the animation clips are Quaternius's
CC0 **Universal Animation Library** (UAL), and the models are built in Blender. No paid tools,
no Tripo, no Mixamo.

Watch it working: `docs/fighter3d-base.mp4` (recorded from `tests/demo_fighter3d.tscn`): our captain,
built in Blender from three paintings by `tools/blender/crew3d/make_crew3d.py`, against the plain
Quaternius mannequin.

## The pieces

| file | what it is |
|---|---|
| `assets/models/base/mannequin.glb` | the UAL mannequin, its skeleton and 17 clips, packed into one 2.0 MB file |
| `tools/anim/pack_base.py` | builds that file from the UAL sources (standard library Python only) |
| `src/render/Fighter3D.gd` | plays any GLB on this skeleton: walk/run blend, retimed blows, reactions, hand socket, crew tint |
| `tests/test_fighter3d.gd` | 80 checks (loads, bones, UAL2 clips really move, the captain model, loop choice, foot lock, contact on the impact tick, socket, two fighters apart) |
| `tests/demo_fighter3d.tscn` | the recorded demo |

The mannequin is the base for every crew member: its skeleton is final.

## The route: our Blender model on the Quaternius skeleton

The quick way is automatic: `tools/blender/crew3d/make_crew3d.py` turns three paintings (front,
side, back) into a rigged, textured GLB on this skeleton (see `tools/blender/crew3d/README.md`;
`assets/models/crew/captain.glb` was made that way). The steps below are the same thing by hand,
for a model sculpted in Blender.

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
- **`MOVE_CLIP`**: which clip each StrikeClock move plays. Now: **hook** = `Melee_Hook` then
  `Melee_Hook_Rec` (a swinging, lunging hook: of all the UAL swings its hand reaches furthest,
  1.4 m ahead); **blade** = `Sword_Attack`; **maul** = the first swing of `Sword_Heavy_Combo`
  (seconds 0 to 0.95, written `Sword_Heavy_Combo@0-0.95`); **lunge** = `Sword_Dash` (a low sword
  thrust). A clip role can name part of a clip with `@from-to`. Godot drops `_Loop` from clip
  names on import; the table matches with or without it.
- **`CONTACT_OVERRIDE`**: the contact time in seconds when "the striking hand furthest ahead" is
  not the blow (a kick, a two-handed overhead). Leave it empty and it is measured.
- **`STRIKE_HAND`**: which hand lands the blow when it is not the right one (the jab is the left).
- To use **more UAL clips** (UAL1 and UAL2 have about 90 between them: kicks, shield, pistol,
  crouch…), add them to `CLIPS` in `tools/anim/pack_base.py`, run
  `python3 tools/anim/pack_base.py ~/ual assets/models/base/mannequin.glb` (with
  `UAL2_Standard.glb` in `~/ual` too), re-import, and name them in `RIGS`.

## How the timing works

- **Which loop at which speed.** Every clip is made "in place". When a model loads, Fighter3D
  plays each loop in its head and measures how fast the planted foot moves backwards (a straight
  line fitted to the ball of the foot while it is down): the speed the loop was drawn for. The UAL
  loops measure **Walk 1.04 m/s, Jog_Fwd 5.66 m/s, Sprint 8.41 m/s**. There are three speed bands,
  and each plays the loop drawn closest to its speed:

  | band | full at | loop | plays at |
  |---|---|---|---|
  | walk | 1.4 m/s | Walk (always) | 1.35× |
  | run | 3.5 m/s | Jog_Fwd (2.2 m/s off, against 2.5 for a fast walk and 4.9 for the sprint) | 0.62× |
  | sprint | 6.0 m/s | Jog_Fwd again (0.3 m/s off; Sprint is 2.4 off) | 1.06× |

  Idle blends into walk up to 1.4 m/s, walk into run up to 3.5, run into sprint up to 6.0 (walk
  and run speeds from `Locomotion.gd`; 6.0 is ours). Every loop plays at *ground speed ÷ its drawn
  speed*, and they share one phase so the feet stay in step through a blend. The Sprint clip only
  wins above about 7 m/s; a crew sprint drawn for 6 m/s would replace the jog in that band.
- **Foot lock.** On top of that, a foot whose ball comes within 4 cm of the floor (and is not
  skimming past mid-swing) is pinned where it touched down: Fighter3D shifts the whole foot back
  to that point and re-solves the leg with its own two-bone IK (hip, knee, ankle, worked out with
  the cosine rule on the skeleton's pose, knee kept in the plane it bends in, foot keeping the
  angle the clip gives it). It lets go above 5.5 cm, and what is left of the shift fades out in the
  air in about 0.1 s. The test measures the slide of a planted foot at 1.4 and 3.5 m/s: under
  1 mm with the lock (5.5 cm and 3 cm without). The lock is off while a blow or a fall plays.
- **Blows on StrikeClock's tick** (the "two clocks" method from video-to-animations).
  StrikeClock decides when a blow lands (the impact tick) and when the fighter is ready again. The
  clip has its own contact frame: the moment the striking hand is furthest forward. Fighter3D
  pins the contact frame to the impact tick first. The last part of the clip before contact
  (as long as StrikeClock's `hit_at`) plays at its real speed, so the blow itself stays sharp; the
  rest of the clip before that is stretched, eased in and out, over the wind-up, which is the
  anticipation the player reads. Everything after contact is spread over the recovery. The test
  checks, on the posed skeleton, that the hand is furthest out within one tick of impact (it is on
  the very tick: 73, 48, 71 and 60) for the hook, blade, maul and lunge, and for a quicker
  (Stretch) wind-up.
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

- The UAL jog is drawn with a very quick planted foot (5.66 m/s), so at 3.5 m/s it plays at
  0.62× and its strides look long and floaty. A run drawn for about 3.5 m/s would look better.
- The maul is cut out of a combo: after the first swing it fades back to idle over 0.3 s rather
  than ending on a pose of its own.
- `Melee_Hook` is a swinging punch with a lunge; StrikeClock's hook has 6.5 m reach (a thrown
  hook). For a thrown hook, `OverhandThrow` in UAL2 would fit better.
- Not tried on a phone, in the web export or in an APK. The mannequin is light (5,700 triangles,
  no textures), but a 20k-triangle crew with shadows on a phone needs checking on the device.

## Checks

```
godot --headless --path . --script tests/test_fighter3d.gd      # RESULT passes=80 fails=0
VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --write-movie /tmp/f3d/out.png \
  --fixed-fps 30 res://tests/demo_fighter3d.tscn -- --quit-after-show
ffmpeg -framerate 30 -i /tmp/f3d/out%08d.png -c:v libx264 -pix_fmt yuv420p -crf 26 docs/fighter3d-base.mp4
```
