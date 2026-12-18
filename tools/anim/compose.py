"""Build new clips from converted ones, in 2D, for moves the CC0 sources do not have.

Used by gltf_to_2d.py. Everything works on the per-view frame dicts that gltf_to_2d writes
(ang / rel / len / depth / joints / root), so a composed clip has the same format as any other.

- layer():  hold one pose (e.g. the fists-up guard) and add another clip's motion on top as
            angle changes (e.g. idle breathing), giving a living loop instead of a frozen pose.
- rifle():  keep a clip's body and re-solve both arms with two-bone IK so the hands hold a
            two-handed rifle whose stock sits at the right shoulder, aimed where the source arm
            points. Side view only.
"""
from __future__ import annotations

import math

# (part, from joint, to joint) in an order where every "from" joint is already placed
CHAIN = [
    ("torso", "hips", "neck"),
    ("head", "neck", "head_top"),
    ("uarm_l", "shoulder_l", "elbow_l"), ("farm_l", "elbow_l", "wrist_l"),
    ("uarm_r", "shoulder_r", "elbow_r"), ("farm_r", "elbow_r", "wrist_r"),
    ("thigh_l", "hip_l", "knee_l"), ("shin_l", "knee_l", "ankle_l"), ("boot_l", "ankle_l", "toe_l"),
    ("thigh_r", "hip_r", "knee_r"), ("shin_r", "knee_r", "ankle_r"), ("boot_r", "ankle_r", "toe_r"),
]
# joints carried rigidly by the torso (rotate with it about the hips)
ON_TORSO = ["spine", "chest", "shoulder_l", "shoulder_r"]
PARENT = {"head": "torso", "uarm_l": "torso", "uarm_r": "torso", "farm_l": "uarm_l",
          "farm_r": "uarm_r", "thigh_l": "torso", "thigh_r": "torso", "shin_l": "thigh_l",
          "shin_r": "thigh_r", "boot_l": "shin_l", "boot_r": "shin_r"}


def rot(v, deg):
    """Godot Vector2.rotated() (y down)"""
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return [v[0] * c - v[1] * s, v[0] * s + v[1] * c]


def wrap(d):
    return (d + 180.0) % 360.0 - 180.0


def seg_angle(d, kind):
    dx, dy = d
    if kind == "down":
        return math.degrees(math.atan2(-dx, dy))
    return math.degrees(math.atan2(dx, -dy))


def fk(base, ang):
    """re-place base['joints'] for new absolute angles `ang` (deltas applied to base vectors)"""
    bj, ba = base["joints"], base["ang"]
    J = {"hips": [0.0, 0.0]}
    dt = wrap(ang["torso"] - ba["torso"])
    for j in ON_TORSO + ["hip_l", "hip_r"]:
        if j in bj:
            J[j] = rot(bj[j], dt) if j in ON_TORSO else list(bj[j])
    if "head" in bj:     # head bone base sits on the neck: follow the torso
        J["head"] = rot(bj["head"], dt)
    for part, a, b in CHAIN:
        d = wrap(ang[part] - ba[part])
        v = [bj[b][0] - bj[a][0], bj[b][1] - bj[a][1]]
        r = rot(v, d)
        J[b] = [J[a][0] + r[0], J[a][1] + r[1]]
    return {k: [round(x, 4), round(y, 4)] for k, (x, y) in J.items()}


def finish(frame):
    frame["ang"] = {k: round(v, 2) for k, v in frame["ang"].items()}
    frame["rel"] = {c: round(wrap(frame["ang"][c] - frame["ang"][p]), 2) for c, p in PARENT.items()}
    return frame


def layer(base_views, motion_views, scale=None):
    """base_views: {view: [one frame]}; motion_views: {view: [frames]} -> {view: [frames]}.
    Each output frame = base pose + (motion frame - motion's mean), per part angle and root.
    scale: {part_prefix: factor} to damp the added motion on some parts (e.g. arms)."""
    scale = scale or {}
    out = {}
    for v, frames in motion_views.items():
        base = base_views[v][0]
        n = len(frames)
        mean = {p: math.degrees(math.atan2(sum(math.sin(math.radians(f["ang"][p])) for f in frames) / n,
                                           sum(math.cos(math.radians(f["ang"][p])) for f in frames) / n))
                for p in base["ang"]}
        mroot = [sum(f["root"][0] for f in frames) / n, sum(f["root"][1] for f in frames) / n]
        res = []
        for f in frames:
            ang = {}
            for p, a0 in base["ang"].items():
                k = next((s for pre, s in scale.items() if p.startswith(pre)), 1.0)
                ang[p] = wrap(a0 + k * wrap(f["ang"][p] - mean[p]))
            fr = {
                "root": [round(base["root"][0] + f["root"][0] - mroot[0], 4),
                         round(base["root"][1] + f["root"][1] - mroot[1], 4)],
                "ang": ang,
                "len": dict(base["len"]),
                "depth": dict(base["depth"]),
                "joints": fk(base, ang),
            }
            res.append(finish(fr))
        out[v] = res
    return out


def _ik(S, T, a, b, lower=True):
    """two-bone IK in 2D (y down): shoulder S, hand target T, lengths a, b -> (elbow, hand)"""
    dx, dy = T[0] - S[0], T[1] - S[1]
    d = math.hypot(dx, dy)
    d = min(max(d, abs(a - b) + 1e-4), (a + b) * 0.999)
    base = math.atan2(dy, dx)
    off = math.acos(max(-1.0, min(1.0, (a * a + d * d - b * b) / (2 * a * d))))
    cands = []
    for sgn in (1, -1):
        ang = base + sgn * off
        cands.append([S[0] + a * math.cos(ang), S[1] + a * math.sin(ang)])
    E = max(cands, key=lambda e: e[1]) if lower else min(cands, key=lambda e: e[1])
    H = [S[0] + d * math.cos(base), S[1] + d * math.sin(base)]
    return E, H


def rifle(views, rest_length, grip=0.40, fore=0.82, length=0.55, drop=0.025, recoil=0.5):
    """Two-handed rifle on the side view (other views are dropped).
    The aim line runs from the right shoulder along the source's right arm (shoulder -> wrist).
    grip, fore: hand positions along the rifle from the butt, as fractions of the arm's reach
    (upper arm + forearm), so short-armed figures still reach. length: rifle length in figure
    heights. recoil: scales the source's muzzle movement from its first frame (one-handed pistol
    clips flip a lot more than a shouldered rifle would)."""
    out = []
    a_l, b_l = rest_length["uarm_l"], rest_length["farm_l"]
    a_r, b_r = rest_length["uarm_r"], rest_length["farm_r"]
    reach = min(a_l + b_l, a_r + b_r)
    grip, fore = grip * reach, fore * reach
    a0 = None
    for f in views["side"]:
        J = {k: list(v) for k, v in f["joints"].items()}
        S_r, S_l = J["shoulder_r"], J["shoulder_l"]
        ai = math.atan2(J["wrist_r"][1] - S_r[1], J["wrist_r"][0] - S_r[0])
        if a0 is None:
            a0 = ai
        ai = a0 + recoil * math.atan2(math.sin(ai - a0), math.cos(ai - a0))
        aim = [math.cos(ai), math.sin(ai)]
        down = [-aim[1], aim[0]]                       # perpendicular to the aim, below the line
        if down[1] < 0:
            down = [aim[1], -aim[0]]
        butt = [S_r[0] + aim[0] * 0.01 + down[0] * drop, S_r[1] + aim[1] * 0.01 + down[1] * drop]
        t_r = [butt[0] + aim[0] * grip + down[0] * 0.03, butt[1] + aim[1] * grip + down[1] * 0.03]
        t_l = [butt[0] + aim[0] * fore + down[0] * 0.01, butt[1] + aim[1] * fore + down[1] * 0.01]
        E_r, H_r = _ik(S_r, t_r, a_r, b_r)
        E_l, H_l = _ik(S_l, t_l, a_l, b_l)
        ang = dict(f["ang"])
        ang["uarm_r"] = seg_angle([E_r[0] - S_r[0], E_r[1] - S_r[1]], "down")
        ang["farm_r"] = seg_angle([H_r[0] - E_r[0], H_r[1] - E_r[1]], "down")
        ang["uarm_l"] = seg_angle([E_l[0] - S_l[0], E_l[1] - S_l[1]], "down")
        ang["farm_l"] = seg_angle([H_l[0] - E_l[0], H_l[1] - E_l[1]], "down")
        J["elbow_r"], J["wrist_r"], J["elbow_l"], J["wrist_l"] = E_r, H_r, E_l, H_l
        ln = dict(f["len"])
        for p in ("uarm_l", "farm_l", "uarm_r", "farm_r"):
            ln[p] = 1.0
        muzzle = [butt[0] + aim[0] * length, butt[1] + aim[1] * length]
        fr = {"root": f["root"], "ang": ang, "len": ln, "depth": f["depth"],
              "joints": {k: [round(x, 4), round(y, 4)] for k, (x, y) in J.items()},
              "prop": {"rifle": {"butt": [round(butt[0], 4), round(butt[1], 4)],
                                 "muzzle": [round(muzzle[0], 4), round(muzzle[1], 4)],
                                 "aim_deg": round(seg_angle([aim[0], aim[1]], "down"), 2)}}}
        out.append(finish(fr))
    return {"side": out}
