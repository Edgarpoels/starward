"""Turn the CC0 mocap clips (Quaternius UAL1/UAL2, converted to 2D by tools/anim/gltf_to_2d.py on
branch claude/assets-cc0, art/ref/anim/json/) into FightAnim pose keys, side view only, one small
file the game can load: assets/anim/mocap_poses.json.

Mapping (both use CutoutRig's convention: side view facing left, degrees, absolute angles):
  lean = -torso                      head = head - torso / 2   (the rig adds half the lean)
  sh_n = uarm_l - torso              el_n = farm_l - uarm_l    (near = the figure's left side)
  sh_f = uarm_r - torso              el_f = farm_r - uarm_r
  hip_n = thigh_l   kn_n = thigh_l - shin_l   ank_n = boot_l   (and _f from the _r parts)
Usage:  python3 tools/anim/mocap_to_poses.py <folder with the clip JSON> [out.json]"""
import json, os, sys

src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else "assets/anim/mocap_poses.json"

def pose(a):
    t = a["torso"]
    p = {"lean": -t, "head": a["head"] - t * 0.5,
         "sh_n": a["uarm_l"] - t, "el_n": a["farm_l"] - a["uarm_l"],
         "sh_f": a["uarm_r"] - t, "el_f": a["farm_r"] - a["uarm_r"],
         "hip_n": a["thigh_l"], "kn_n": a["thigh_l"] - a["shin_l"], "ank_n": a["boot_l"],
         "hip_f": a["thigh_r"], "kn_f": a["thigh_r"] - a["shin_r"], "ank_f": a["boot_r"]}
    for k in p:   # keep angles near zero (-180..180) so the curves never spin the long way round
        v = (p[k] + 180.0) % 360.0 - 180.0
        p[k] = round(v, 1)
    return p

# Weapon clips hold the weapon in the figure's RIGHT hand, which is the far arm in the side view;
# our rig draws weapons in the near hand, so these clips swap left and right.
SWAP = {"melee", "melee_combo", "melee_heavy", "lunge", "sword_guard", "sword_idle_low", "block",
        "rifle_aim", "rifle_shoot", "aim", "aim_idle", "shoot", "reload", "pistol_aim_1h", "pistol_shoot_1h"}
# When each blow lands: the frame where the striking hand or foot is furthest forward
# (side view faces left, so forward is -x), one per window for a combo.
HITS = {"punch": (["wrist_l"], 1), "punch_cross": (["wrist_r"], 1), "hook": (["wrist_l", "wrist_r"], 1),
        "kick_front": (["toe_l", "toe_r"], 1), "kick_front_l": (["toe_l", "toe_r"], 1),
        "melee": (["wrist_l", "wrist_r"], 1), "melee_combo": (["wrist_l", "wrist_r"], 3),
        "melee_heavy": (["wrist_l", "wrist_r"], 2), "lunge": (["wrist_l", "wrist_r"], 1)}

def swapped(a):
    b = dict(a)
    for k in a:
        if k.endswith("_l"):
            b[k] = a[k[:-2] + "_r"]
            b[k[:-2] + "_r"] = a[k]
    return b

def hits(side, eff, n, fps):
    out = []
    w = len(side) / n
    for i in range(n):
        lo, hi = int(i * w), max(int(i * w) + 1, int((i + 1) * w))
        best = min(range(lo, hi), key=lambda f: min(side[f]["joints"][e][0] for e in eff))
        out.append(round(best / fps, 3))
    return out

clips = {}
for name in sorted(os.listdir(src)):
    if not name.endswith(".json") or name == "index.json":
        continue
    d = json.load(open(os.path.join(src, name)))
    side = d["views"]["side"]
    nm = d["clip"]
    c = {"fps": d["fps"], "loop": bool(d.get("loop", False)), "hold": bool(d.get("hold", False)),
         "credit": d["source"].get("credit", "Quaternius, CC0"),
         "frames": [pose(swapped(f["ang"]) if nm in SWAP else f["ang"]) for f in side]}
    if nm in HITS:
        c["hits"] = hits(side, HITS[nm][0], HITS[nm][1], d["fps"])
        print(nm, "hits at", c["hits"], "of", round(len(side) / d["fps"], 2), "s")
    clips[nm] = c
os.makedirs(os.path.dirname(out), exist_ok=True)
json.dump({"format": 1, "note": "FightAnim pose keys from CC0 mocap (Quaternius UAL1/UAL2); made by tools/anim/mocap_to_poses.py",
           "clips": clips}, open(out, "w"), separators=(",", ":"))
print("%d clips -> %s (%d bytes)" % (len(clips), out, os.path.getsize(out)))
