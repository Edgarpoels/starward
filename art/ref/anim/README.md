# Animation reference: 2D joint angles from CC0 mocap-style clips

`tools/anim/gltf_to_2d.py` reads the Quaternius Universal Animation Library clips
(`art/ref/anim/quaternius/`, CC0) and writes one JSON file per clip to `art/ref/anim/json/`,
ready to drive `src/render/CutoutRig.gd`. Stick-figure check strips are in `art/ref/anim/preview/`.

```
pip install numpy pygltflib pillow
python3 tools/anim/gltf_to_2d.py                      # every clip, writes json/ and json/index.json
python3 tools/anim/gltf_to_2d.py --clips walk,run --preview walk,run
python3 tools/anim/gltf_to_2d.py --list art/ref/anim/quaternius/UAL2_Standard.glb   # see what else is there
```

To add a clip, add a line to `CLIPS` in the script (our name, source file, source animation).

## Clips

| ours | source | notes |
|---|---|---|
| idle | UAL1 `Idle_Loop` | loop |
| walk | UAL1 `Walk_Loop` | loop, in place, has `speed_h_per_s` |
| run | UAL1 `Jog_Fwd_Loop` | loop, in place |
| sprint | UAL1 `Sprint_Loop` | loop, in place |
| aim | UAL1 `Pistol_Aim_Neutral` | two-handed pistol, held |
| aim_idle | UAL1 `Pistol_Idle_Loop` | pistol low, loop |
| shoot | UAL1 `Pistol_Shoot` | recoil |
| reload | UAL1 `Pistol_Reload` | |
| melee | UAL1 `Sword_Attack` | one swing |
| melee_combo | UAL2 `Sword_Regular_Combo` | three swings |
| melee_heavy | UAL2 `Sword_Heavy_Combo` | |
| punch | UAL1 `Punch_Jab` | |
| punch_cross | UAL1 `Punch_Cross` | |
| hook | UAL2 `Melee_Hook` + `Melee_Hook_Rec` | swing, then back to guard |
| block | UAL2 `Sword_Block` | raise, hold, lower |
| shield_idle | UAL2 `Idle_Shield_Loop` | guard up, loop |
| flinch | UAL1 `Hit_Chest` | |
| flinch_head | UAL1 `Hit_Head` | |
| knockdown | UAL2 `Hit_Knockback` | ends flat on the back, head behind |
| out_cold | UAL2 `LayToIdle` frame 0 | one frame; matches the start of get_up |
| get_up | UAL2 `LayToIdle` | |
| die | UAL1 `Death01` | falls backwards |
| dead | UAL1 `Death01` last frame | one frame |
| throw | UAL2 `OverhandThrow` | |
| crouch | UAL1 `Crouch_Idle_Loop` | loop |
| roll | UAL1 `Roll` | |
| interact | UAL1 `Interact` | press a panel |
| guard | UAL1 `Punch_Jab` frame 0 + `Idle_Loop` layered | **made**: fists-up guard that breathes, loop |
| guard_enter | UAL1 `Punch_Enter` | rest → guard |
| kick_front | UMM `Kick_Right` | chambered front kick, right leg |
| kick_front_l | UMM `Kick_Left` | same, left leg |
| stagger | UMM `HitRecieve_2` | rocked back, recovers |
| flinch_light | UMM `HitRecieve` | |
| sidestep_l / _r | UMM `Run_Left` / `Run_Right` | strafe loops; read best in front/back view |
| backpedal | UMM `Run_Back` | loop, in place, has `speed_h_per_s` (negative = backwards) |
| lunge | UAL2 `Sword_Dash` | low lunge and back |
| sword_guard | UAL1 `Sword_Idle` | sword stance, loop |
| sword_idle_low | UMM `Idle_Sword` | relaxed, loop |
| pistol_aim_1h | UMM `Idle_Gun_Pointing` | one-handed aim, loop |
| pistol_shoot_1h | UMM `Gun_Shoot` | |
| rifle_aim | UMM `Idle_Gun_Pointing`, arms re-solved | **made**: two-handed rifle, loop, **side view only** |
| rifle_shoot | UMM `Gun_Shoot`, arms re-solved | **made**: recoil from the source halved, **side view only** |

UMM = Quaternius *Ultimate Modular Men* pack, SWAT character (`quaternius/UMM_SWAT.glb`). Its rest
pose is a turned stance, so facing is taken from its `Idle_Neutral` clip (`REF_ANIM`).

Punches: `punch` and `punch_cross` already **start and end in the guard** (their first and last
frames are the same fists-up pose as `guard`), so jab → guard → cross chains without a blend.

Not in any CC0 source reachable from here: roundhouse and spinning kicks, a sidestep that reads
in the side view, and a mocap two-handed rifle (the rifle clips are built, see below).

`knockdown` ends on the back; `out_cold`/`get_up` start on the back with the head the same way,
so knockdown → out_cold → get_up chains. (The knockdown's last pose and get-up's first pose are
close but not identical: blend over 4–6 frames.)

## Made clips (`tools/anim/compose.py`)

Clips marked **made** have a `"made"` field saying how they were built:

- **layer**: hold one pose and add another clip's motion as angle changes about its average
  (arms and legs damped). `guard` = the jab's guard pose + idle breathing.
- **rifle**: keep the body of a gun clip and re-solve both arms with two-bone IK so the hands sit
  on a two-handed rifle: stock at the right shoulder, trigger hand at 40% of the arm's reach along
  it, support hand at 82%, aimed along the source's right arm. Each frame then also has
  `prop.rifle = {butt: [x,y], muzzle: [x,y], aim_deg}` (hip-relative, figure heights;
  `aim_deg` uses the limb convention, so +90 = level, pointing forward; more = muzzle up, less = muzzle down). Draw the rifle sprite from
  butt to muzzle. Side view only (`views` has just `side`).

## File format (`format: 1`)

```jsonc
{
  "format": 1,
  "clip": "walk",
  "fps": 30.0,
  "frames": 40,              // frames in each view
  "length_s": 1.3333,        // clip length in seconds (0 for one-frame holds)
  "loop": true,              // last frame flows into frame 0 (frame 0 is not repeated)
  "hold": false,             // true = a single pose
  "speed_h_per_s": 0.5293,   // walk/run/sprint only: ground speed in figure heights per second
  "cycle_distance_h": 0.7058,//   distance covered by one loop (two steps), in heights
  "in_place": true,          //   the source loop does not move forward; move the figure yourself
  "rest_length": { "thigh_l": 0.2184, ... },  // true part lengths, figure heights
  "source": { "file": "...", "animation": "Walk_Loop", "credit": "...",
              "bones": { "hip_l": "DEF-thigh.L", ... } },   // our joint -> source bone used
  "views": {
    "side":  [ frame, frame, ... ],
    "front": [ ... ],
    "back":  [ ... ]
  }
}
```

Each frame:

```jsonc
{
  "root":   [dx, dy],        // hips, relative to the floor point under the hips at frame 0
                             //   dx: drift along the screen (side view: - = forward/left)
                             //   dy: - = above the floor; standing hips are about -0.47
  "ang":    { "torso": -10.4, "head": -6.1, "uarm_l": ..., "farm_l": ..., "uarm_r": ...,
              "farm_r": ..., "thigh_l": ..., "shin_l": ..., "boot_l": ..., "thigh_r": ...,
              "shin_r": ..., "boot_r": ... },
  "rel":    { "shin_l": -14.2, ... },   // ang minus the parent's ang (knee bend, elbow bend...)
  "len":    { "thigh_l": 0.98, ... },   // projected length / true length (foreshortening, 0..1)
  "depth":  { "thigh_l": 0.06, ... },   // + = nearer the viewer (draw order), figure heights
  "joints": { "hips": [0,0], "neck": [x,y], "head_top": [x,y], "shoulder_l": ..., "elbow_l": ...,
              "wrist_l": ..., "hip_l": ..., "knee_l": ..., "ankle_l": ..., "toe_l": ..., ... }
                             // 2D positions relative to the hips, figure heights, y down
}
```

### Angle convention (same as CutoutRig.gd)

- Godot 2D, **y down**, degrees. Each value is the `rotated()` angle that turns the part from its
  standing direction to its direction in this frame, measured **absolutely** (in screen space, not
  relative to the parent). `rel` gives the parent-relative version.
- Standing direction: limbs (`uarm`, `farm`, `thigh`, `shin`) point straight **down** `(0, 1)`;
  `torso` (hips → neck) and `head` (neck → top of head) point straight **up** `(0, -1)`;
  `boot` (ankle → ball of foot) is **flat forward** in the side view, and the zero is the flat,
  standing foot (the foot bone itself slopes about 31°, which is taken off).
  In the front and back views the boot is measured like a limb (from down), zeroed the same way.
- **Side view: the figure faces LEFT**, exactly as the rig's parts are painted. Then:
  `thigh` + = swung forward; `shin` − `thigh` < 0 = knee bent; `torso` − = leaning forward;
  `uarm` + = arm forward; `boot` + = toe up, − = toe down (push-off).
  To face right, mirror x as the rig already does (`Vector2(-face, 1)` scale); the angles stay.
- In the side view we look at the figure's **left** side, so `_l` parts are the near ones
  (`depth` > 0). Draw far arm, far leg, torso, head, near leg, near arm, as the rig does,
  or sort by `depth`.
- **Front view**: the figure faces the viewer, so its right side (`_r`) is on the screen's left.
  **Back view**: its right side is on the screen's right. Both use the same angle rules; arms out
  to the side show as ±90-ish, legs apart as small ± values.
- `len` < 1 means the part points towards or away from the viewer. Squash the part's texture
  along its length by `len` (clamp to ~0.35 so it never vanishes), or swap to a foreshortened
  drawing below ~0.6.

### Driving CutoutRig.gd

`CutoutRig._leg()` already works in these units: `a1` = `thigh`, `a2` = `shin`, `aw` = `boot`
(all absolute, radians). The arm calls take the absolute `uarm` and `farm` angles, and the torso
takes `torso` directly (`torso_rot`). A minimal player:

```gdscript
var clip: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/ref/anim/json/walk.json"))
var frames: Array = clip["views"]["side"]
var t := fmod(time_s * clip["fps"], float(clip["frames"]))     # or distance / cycle for walk
var i := int(t)
var j := (i + 1) % frames.size() if clip["loop"] else mini(i + 1, frames.size() - 1)
var f := t - i
func ang(part): return lerp_angle(deg_to_rad(frames[i]["ang"][part]), deg_to_rad(frames[j]["ang"][part]), f)
# near leg (side view looks at the figure's left): a1 = ang("thigh_l"), a2 = ang("shin_l"), aw = ang("boot_l")
# far leg: the _r parts. Hips height: root[1] * figure_height_px (negative = up).
```

For walk and run, drive the frame from distance so feet do not slide:
`frame = fposmod(distance_px / (cycle_distance_h * figure_height_px), 1.0) * frames`.

Part lengths in the clips are the Quaternius mannequin's. Use the **angles** with the painted
parts' own lengths; use `joints` only for checks, effects (muzzle at `wrist_r`) or IK targets.

## Bone mapping

| ours | UAL1 (Rigify `DEF-`) | UAL2 (Unreal names) |
|---|---|---|
| hips | DEF-hips | pelvis |
| neck | DEF-neck | neck_01 |
| head (tip = head bone +Y × length) | DEF-head | Head |
| shoulder_l / _r | DEF-upper_arm.L / .R | upperarm_l / _r |
| elbow_l / _r | DEF-forearm.L / .R | lowerarm_l / _r |
| wrist_l / _r | DEF-hand.L / .R | hand_l / _r |
| hip_l / _r | DEF-thigh.L / .R | thigh_l / _r |
| knee_l / _r | DEF-shin.L / .R | calf_l / _r |
| ankle_l / _r | DEF-foot.L / .R | foot_l / _r |
| toe_l / _r | DEF-toe.L / .R | ball_l / _r |

Mixamo-style names are listed as a fallback in the script's `BONE_MAP`, but Mixamo files must not
be used in this project.

Parts: torso = hips→neck, head = neck→head top, uarm = shoulder→elbow, farm = elbow→wrist,
thigh = hip→knee, shin = knee→ankle, boot = ankle→toe. `_l`/`_r` are the figure's own left/right.

## Limits (not tested)

- Checked by eye only, with the stick-figure strips in `preview/`; not yet played on a painted
  rig in Godot.
- The head tip assumes the head bone points up its local +Y (true for both libraries).
- Root motion: all loops are in place. One-shots that travel (knockdown, roll, die) show it in
  `root`; the speed estimate is only given for walk, run and sprint.
- Hands, fingers and the weapon are not exported. Gun clips assume a two-handed pistol grip.

## Godot

`art/ref/` has a `.gdignore`, so Godot does not import the source GLBs, previews or sounds.
To use a clip in the game, copy its JSON into `assets/anim/` (or similar) and make sure the
export presets include it (they currently include only `src/data/*.json`).
