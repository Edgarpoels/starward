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

clips = {}
for name in sorted(os.listdir(src)):
    if not name.endswith(".json") or name == "index.json":
        continue
    d = json.load(open(os.path.join(src, name)))
    side = d["views"]["side"]
    clips[d["clip"]] = {"fps": d["fps"], "loop": bool(d.get("loop", False)), "hold": bool(d.get("hold", False)),
                        "credit": d["source"].get("credit", "Quaternius, CC0"),
                        "frames": [pose(f["ang"]) for f in side]}
os.makedirs(os.path.dirname(out), exist_ok=True)
json.dump({"format": 1, "note": "FightAnim pose keys from CC0 mocap (Quaternius UAL1/UAL2); made by tools/anim/mocap_to_poses.py",
           "clips": clips}, open(out, "w"), separators=(",", ":"))
print("%d clips -> %s (%d bytes)" % (len(clips), out, os.path.getsize(out)))
