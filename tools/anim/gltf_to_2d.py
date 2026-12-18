#!/usr/bin/env python3
"""glTF/GLB animation clips -> per-frame 2D joint angles for the cutout rig.

Reads skinned humanoid clips (Quaternius Universal Animation Library 1 and 2, CC0;
any Rigify "DEF-" or Unreal-style skeleton works if its bones are in BONE_MAP) and
writes art/ref/anim/json/<clip>.json with three views: side, front and back.

Angles use the same convention as src/render/CutoutRig.gd (Godot, y down, the figure
drawn side-on facing LEFT): each value is the `rotated()` angle, in degrees, that turns a
part from its standing direction to where it is in this frame.
    limbs (uarm, farm, thigh, shin): standing direction straight DOWN  (0, +1)
    torso, head:                     standing direction straight UP    (0, -1)
    boot:                            standing direction FORWARD, flat  (-1, 0) side view
So in the side view: thigh + = swung forward, torso - = leaning forward,
boot - = toe pointing down. See art/ref/anim/README.md for the full format.

Usage:
    python3 tools/anim/gltf_to_2d.py                       # all clips in CLIPS
    python3 tools/anim/gltf_to_2d.py --clips walk,run --preview walk,run
    python3 tools/anim/gltf_to_2d.py --list art/ref/anim/quaternius/UAL2_Standard.glb

Needs: numpy, pygltflib (pip install numpy pygltflib); Pillow for --preview.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np
import pygltflib

sys.path.insert(0, str(Path(__file__).resolve().parent))
import compose  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art/ref/anim/quaternius"
UAL1 = SRC / "UAL1_Standard.gltf"
UAL2 = SRC / "UAL2_Standard.glb"
UMM = SRC / "UMM_SWAT.glb"        # Ultimate Modular Men pack, SWAT character (kicks, rifle)

# files whose rest pose is not a straight front-facing stance: take facing from this clip
REF_ANIM = {UMM: "CharacterArmature|Idle_Neutral"}
OUT = ROOT / "art/ref/anim/json"
PREVIEW = ROOT / "art/ref/anim/preview"

FORMAT_VERSION = 1

# Our joints (CutoutRig part names) -> candidate source bone names, first match wins.
# Each part runs from its "from" bone's origin to its "to" bone's origin. Where "to" is
# None the part's tip is the "from" bone's own tail (bone local +Y times its length).
# _l / _r are the FIGURE's left and right.
BONE_MAP = {
    "hips":   ["DEF-hips", "pelvis", "Hips", "mixamorig:Hips"],
    "spine":  ["DEF-spine.001", "spine_01", "Abdomen", "Spine"],
    "chest":  ["DEF-spine.003", "spine_03", "Chest", "Spine2"],
    "neck":   ["DEF-neck", "neck_01", "Neck"],
    "head":   ["DEF-head", "Head", "head"],
    "shoulder_l": ["DEF-upper_arm.L", "upperarm_l", "UpperArm.L", "LeftArm"],
    "elbow_l":    ["DEF-forearm.L", "lowerarm_l", "LowerArm.L", "LeftForeArm"],
    "wrist_l":    ["DEF-hand.L", "hand_l", "Wrist.L", "Hand.L", "LeftHand"],
    "shoulder_r": ["DEF-upper_arm.R", "upperarm_r", "UpperArm.R", "RightArm"],
    "elbow_r":    ["DEF-forearm.R", "lowerarm_r", "LowerArm.R", "RightForeArm"],
    "wrist_r":    ["DEF-hand.R", "hand_r", "Wrist.R", "Hand.R", "RightHand"],
    "hip_l":   ["DEF-thigh.L", "thigh_l", "UpperLeg.L", "LeftUpLeg"],
    "knee_l":  ["DEF-shin.L", "calf_l", "LowerLeg.L", "LeftLeg"],
    "ankle_l": ["DEF-foot.L", "foot_l", "Foot.L", "LeftFoot"],
    "toe_l":   ["DEF-toe.L", "ball_l", "Foot.L_end", "LeftToeBase"],
    "hip_r":   ["DEF-thigh.R", "thigh_r", "UpperLeg.R", "RightUpLeg"],
    "knee_r":  ["DEF-shin.R", "calf_r", "LowerLeg.R", "RightLeg"],
    "ankle_r": ["DEF-foot.R", "foot_r", "Foot.R", "RightFoot"],
    "toe_r":   ["DEF-toe.R", "ball_r", "Foot.R_end", "RightToeBase"],
}

# optional: a bone at the top of the head (FBX-style "_end" leaf). Without it the head tip is
# the head bone's local +Y axis times an estimated length.
HEAD_END = ["Head_end", "headfront", "mixamorig:HeadTop_End"]

# part -> (from joint, to joint or None, standing direction)
PARTS = {
    "torso":   ("hips", "neck", "up"),
    "head":    ("neck", None, "up"),          # neck to the top of the head bone
    "uarm_l":  ("shoulder_l", "elbow_l", "down"),
    "farm_l":  ("elbow_l", "wrist_l", "down"),
    "uarm_r":  ("shoulder_r", "elbow_r", "down"),
    "farm_r":  ("elbow_r", "wrist_r", "down"),
    "thigh_l": ("hip_l", "knee_l", "down"),
    "shin_l":  ("knee_l", "ankle_l", "down"),
    "boot_l":  ("ankle_l", "toe_l", "fwd"),
    "thigh_r": ("hip_r", "knee_r", "down"),
    "shin_r":  ("knee_r", "ankle_r", "down"),
    "boot_r":  ("ankle_r", "toe_r", "fwd"),
}
# child part -> parent part, for the relative angles ("rel")
PARENT = {"head": "torso", "uarm_l": "torso", "uarm_r": "torso", "farm_l": "uarm_l",
          "farm_r": "uarm_r", "thigh_l": "torso", "thigh_r": "torso", "shin_l": "thigh_l",
          "shin_r": "thigh_r", "boot_l": "shin_l", "boot_r": "shin_r"}

# Our clip name -> (source file, source animation, options)
#   hold: export one frame only (index, -1 = last)   loop: clip loops cleanly
CLIPS = {
    "idle":      (UAL1, "Idle_Loop", {"loop": True}),
    "walk":      (UAL1, "Walk_Loop", {"loop": True, "locomotion": True}),
    "run":       (UAL1, "Jog_Fwd_Loop", {"loop": True, "locomotion": True}),
    "sprint":    (UAL1, "Sprint_Loop", {"loop": True, "locomotion": True}),
    "aim":       (UAL1, "Pistol_Aim_Neutral", {"loop": True}),
    "aim_idle":  (UAL1, "Pistol_Idle_Loop", {"loop": True}),
    "shoot":     (UAL1, "Pistol_Shoot", {}),
    "reload":    (UAL1, "Pistol_Reload", {}),
    "melee":     (UAL1, "Sword_Attack", {}),
    "melee_combo": (UAL2, "Sword_Regular_Combo", {}),
    "melee_heavy": (UAL2, "Sword_Heavy_Combo", {}),
    "punch":     (UAL1, "Punch_Jab", {}),
    "punch_cross": (UAL1, "Punch_Cross", {}),
    "hook":      (UAL2, "Melee_Hook+Melee_Hook_Rec", {}),   # swing, then back to guard
    "block":     (UAL2, "Sword_Block", {}),
    "shield_idle": (UAL2, "Idle_Shield_Loop", {"loop": True}),
    "flinch":    (UAL1, "Hit_Chest", {}),
    "flinch_head": (UAL1, "Hit_Head", {}),
    "knockdown": (UAL2, "Hit_Knockback", {}),
    "out_cold":  (UAL2, "LayToIdle", {"hold": 0}),
    "get_up":    (UAL2, "LayToIdle", {}),
    "die":       (UAL1, "Death01", {}),
    "dead":      (UAL1, "Death01", {"hold": -1}),
    "throw":     (UAL2, "OverhandThrow", {}),
    "crouch":    (UAL1, "Crouch_Idle_Loop", {"loop": True}),
    "roll":      (UAL1, "Roll", {}),
    "interact":  (UAL1, "Interact", {}),
    # --- fighting set (second batch) ---
    # guard: the fists-up pose that Punch_Jab/Punch_Cross start and end on, kept alive by
    # layering Idle_Loop's breathing on top (arms and legs damped)
    "guard":     (UAL1, "Idle_Loop", {"loop": True, "layer": (UAL1, "Punch_Jab", 0),
                                      "scale": {"uarm": 0.4, "farm": 0.4, "thigh": 0.6,
                                                "shin": 0.6, "boot": 0.6}}),
    "guard_enter": (UAL1, "Punch_Enter", {}),                       # rest -> guard
    "kick_front":   (UMM, "CharacterArmature|Kick_Right", {}),      # chambered front kick, right leg
    "kick_front_l": (UMM, "CharacterArmature|Kick_Left", {}),
    "stagger":   (UMM, "CharacterArmature|HitRecieve_2", {}),       # rocked back, recovers
    "flinch_light": (UMM, "CharacterArmature|HitRecieve", {}),
    "sidestep_l": (UMM, "CharacterArmature|Run_Left", {"loop": True}),   # strafe; reads in front/back view
    "sidestep_r": (UMM, "CharacterArmature|Run_Right", {"loop": True}),
    "backpedal": (UMM, "CharacterArmature|Run_Back", {"loop": True, "locomotion": True}),
    "lunge":     (UAL2, "Sword_Dash", {}),
    "sword_guard": (UAL1, "Sword_Idle", {"loop": True}),
    "sword_idle_low": (UMM, "CharacterArmature|Idle_Sword", {"loop": True}),
    "pistol_aim_1h": (UMM, "CharacterArmature|Idle_Gun_Pointing", {"loop": True}),
    "pistol_shoot_1h": (UMM, "CharacterArmature|Gun_Shoot", {}),
    # two-handed rifle: body from the one-handed gun clips, arms re-solved onto a rifle (side only)
    "rifle_aim":   (UMM, "CharacterArmature|Idle_Gun_Pointing", {"loop": True, "rifle": True}),
    "rifle_shoot": (UMM, "CharacterArmature|Gun_Shoot", {"rifle": True}),
}

SOURCE_CREDIT = {
    UAL1.name: "Universal Animation Library (Standard) by Quaternius, CC0 1.0",
    UAL2.name: "Universal Animation Library 2 (Standard) by Quaternius, CC0 1.0",
    UMM.name: "Ultimate Modular Men Pack (SWAT character) by Quaternius, CC0 1.0",
}


# ---------------------------------------------------------------- maths -----------------
def quat_to_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])


def trs(t, r, s):
    m = np.eye(4)
    m[:3, :3] = quat_to_mat(r) * np.asarray(s)[None, :]
    m[:3, 3] = t
    return m


def slerp(a, b, f):
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    d = float(np.dot(a, b))
    if d < 0:
        b, d = -b, -d
    if d > 0.9995:
        q = a + f * (b - a)
        return q / np.linalg.norm(q)
    th = math.acos(d)
    return (math.sin((1 - f) * th) * a + math.sin(f * th) * b) / math.sin(th)


# ---------------------------------------------------------------- glTF ------------------
class Gltf:
    def __init__(self, path: Path):
        self.path = path
        self.g = pygltflib.GLTF2().load(str(path))
        self.blob = self.g.binary_blob() if path.suffix.lower() == ".glb" else None
        self._buf = {}
        n = len(self.g.nodes)
        self.parent = [-1] * n
        for i, node in enumerate(self.g.nodes):
            for c in node.children or []:
                self.parent[c] = i
        self.names = [nd.name or f"node{i}" for i, nd in enumerate(self.g.nodes)]
        self.index = {nm: i for i, nm in enumerate(self.names)}
        self.rest = []
        for nd in self.g.nodes:
            if nd.matrix:
                m = np.array(nd.matrix, float).reshape(4, 4).T
                self.rest.append(("m", m))
            else:
                self.rest.append(("trs", list(nd.translation or [0, 0, 0]),
                                  list(nd.rotation or [0, 0, 0, 1]), list(nd.scale or [1, 1, 1])))
        self.order = self._topo()
        self.anims = {a.name: a for a in self.g.animations}

    def _topo(self):
        out, seen = [], set()

        def visit(i):
            if i in seen:
                return
            if self.parent[i] >= 0:
                visit(self.parent[i])
            seen.add(i)
            out.append(i)
        for i in range(len(self.g.nodes)):
            visit(i)
        return out

    def _buffer(self, idx):
        if idx not in self._buf:
            b = self.g.buffers[idx]
            if self.blob is not None and idx == 0 and not b.uri:
                self._buf[idx] = self.blob
            else:
                self._buf[idx] = (self.path.parent / b.uri).read_bytes()
        return self._buf[idx]

    def accessor(self, ai):
        a = self.g.accessors[ai]
        bv = self.g.bufferViews[a.bufferView]
        data = self._buffer(bv.buffer)
        comp = {5126: np.float32, 5123: np.uint16, 5121: np.uint8, 5125: np.uint32,
                5122: np.int16, 5120: np.int8}[a.componentType]
        ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a.type]
        start = (bv.byteOffset or 0) + (a.byteOffset or 0)
        item = np.dtype(comp).itemsize * ncomp
        stride = bv.byteStride or item
        raw = np.frombuffer(data, np.uint8, count=stride * (a.count - 1) + item, offset=start)
        rows = np.lib.stride_tricks.as_strided(raw, (a.count, item), (stride, 1))
        arr = np.frombuffer(rows.copy().tobytes(), comp).reshape(a.count, ncomp).astype(float)
        if a.normalized and comp != np.float32:
            arr /= np.iinfo(comp).max
        return arr

    def channels(self, name):
        """node -> {path: (times, values, interpolation)}"""
        anim = self.anims[name]
        out = {}
        for ch in anim.channels:
            s = anim.samplers[ch.sampler]
            t = self.accessor(s.input)[:, 0]
            v = self.accessor(s.output)
            interp = s.interpolation or "LINEAR"
            if interp == "CUBICSPLINE":      # keep the value, drop the tangents
                v = v.reshape(len(t), 3, -1)[:, 1, :]
            out.setdefault(ch.target.node, {})[ch.target.path] = (t, v, interp)
        return out

    @staticmethod
    def sample(ch, time, path):
        t, v, interp = ch
        if time <= t[0]:
            return v[0]
        if time >= t[-1]:
            return v[-1]
        k = int(np.searchsorted(t, time) - 1)
        if interp == "STEP":
            return v[k]
        f = (time - t[k]) / (t[k + 1] - t[k])
        if path == "rotation":
            return slerp(v[k], v[k + 1], f)
        return v[k] + f * (v[k + 1] - v[k])

    def world(self, chans=None, time=0.0):
        """world 4x4 for every node at `time` (rest pose when chans is None)"""
        W = [None] * len(self.g.nodes)
        for i in self.order:
            r = self.rest[i]
            if r[0] == "m" and not (chans and i in chans):
                L = r[1]
            else:
                if r[0] == "m":
                    t, q, s = r[1][:3, 3], [0, 0, 0, 1], [1, 1, 1]
                else:
                    t, q, s = r[1], r[2], r[3]
                if chans and i in chans:
                    c = chans[i]
                    if "translation" in c:
                        t = self.sample(c["translation"], time, "translation")
                    if "rotation" in c:
                        q = self.sample(c["rotation"], time, "rotation")
                    if "scale" in c:
                        s = self.sample(c["scale"], time, "scale")
                L = trs(t, q, s)
            p = self.parent[i]
            W[i] = W[p] @ L if p >= 0 else L
        return W


def resolve_bones(gl: Gltf):
    found, missing = {}, []
    for joint, cands in BONE_MAP.items():
        for c in cands:
            if c in gl.index:
                found[joint] = c
                break
        else:
            missing.append(joint)
    if missing:
        raise SystemExit(f"{gl.path.name}: no bone found for {missing}")
    return found


def bone_tail_len(gl: Gltf, bone: str, Wrest):
    """length of a leaf bone (head): use the distance neck->head as a stand-in scale"""
    i = gl.index[bone]
    kids = [c for c in (gl.g.nodes[i].children or [])]
    if kids:
        return float(np.linalg.norm(Wrest[kids[0]][:3, 3] - Wrest[i][:3, 3]))
    return None


# ---------------------------------------------------------------- conversion ------------
class Converter:
    def __init__(self, gl: Gltf, ref_anim: str | None = None):
        """ref_anim: a neutral standing clip to take the facing, height and flat-foot zero from,
        for files whose rest pose is not a straight, front-facing stance (frame 0 is used)."""
        self.gl = gl
        self.bones = resolve_bones(gl)
        self.ref = gl.channels(ref_anim) if ref_anim else None
        W = gl.world(self.ref, 0.0)
        P = {j: W[gl.index[b]][:3, 3] for j, b in self.bones.items()}
        self.up = np.array([0.0, 1.0, 0.0])
        right = P["hip_r"] - P["hip_l"]                    # towards the figure's right
        right[1] = 0
        self.right = right / np.linalg.norm(right)
        fwd = np.cross(self.right, self.up)                # right x up = forward (right-handed)
        toe = (P["toe_l"] + P["toe_r"] - P["ankle_l"] - P["ankle_r"])
        if np.dot(fwd, toe) < 0:
            fwd = -fwd
        self.fwd = fwd / np.linalg.norm(fwd)
        # head tip: the head bone's own +Y axis; length = 1.6 x neck length if the bone is a leaf
        self.head_end = next((gl.index[b] for b in HEAD_END if b in gl.index), None)
        hl = bone_tail_len(gl, self.bones["head"], W)
        neck_len = float(np.linalg.norm(P["head"] - P["neck"]))
        self.head_len = hl or max(neck_len * 2.2, 0.18 * self._height_from(P))
        R = self.joints3d(W)
        foot = min(float(np.dot(R[k], self.up)) for k in ("toe_l", "toe_r", "ankle_l", "ankle_r"))
        self.height = float(np.dot(R["head_top"], self.up)) - foot
        self.rest_P = P
        # the foot bone runs from the ankle down to the ball of the foot, so a flat foot is not
        # at 0: measure the rest-pose (standing, flat) boot angle per view and subtract it
        self.boot_zero = {}
        tl = self.true_lengths()
        for v in ("side", "front", "back"):
            fr, _ = self.frame(W, v, tl, zero_boots=False)
            self.boot_zero[v] = {k: fr["ang"][k] for k in ("boot_l", "boot_r")}

    def _height_from(self, P, W=None, hb=None):
        top = P["head"][1]
        if W is not None:
            ax = W[hb][:3, 1] / np.linalg.norm(W[hb][:3, 1])
            top = (P["head"] + ax * self.head_len)[1]
        foot = min(P["toe_l"][1], P["toe_r"][1], P["ankle_l"][1], P["ankle_r"][1])
        return float(top - foot)

    def joints3d(self, W):
        P = {j: W[self.gl.index[b]][:3, 3].copy() for j, b in self.bones.items()}
        if self.head_end is not None:
            P["head_top"] = W[self.head_end][:3, 3].copy()
        else:
            hb = W[self.gl.index[self.bones["head"]]]
            ax = hb[:3, 1] / np.linalg.norm(hb[:3, 1])
            P["head_top"] = P["head"] + ax * self.head_len
        return P

    def project(self, p, view):
        """3D point -> 2D screen (y down), units of figure height"""
        u = float(np.dot(p, self.up))
        if view == "side":        # facing LEFT: forward = -x
            x = -float(np.dot(p, self.fwd))
        elif view == "front":     # facing the viewer: figure's right on screen left
            x = -float(np.dot(p, self.right))
        else:                     # back: figure's right on screen right
            x = float(np.dot(p, self.right))
        return np.array([x, -u]) / self.height

    def depth(self, p, view):
        """towards the viewer is +; side view looks at the figure's LEFT side (facing left)"""
        if view == "side":
            return -float(np.dot(p, self.right)) / self.height
        if view == "front":
            return float(np.dot(p, self.fwd)) / self.height
        return -float(np.dot(p, self.fwd)) / self.height

    @staticmethod
    def seg_angle(d, kind):
        dx, dy = float(d[0]), float(d[1])
        if kind == "down":
            return math.degrees(math.atan2(-dx, dy))
        if kind == "up":
            return math.degrees(math.atan2(dx, -dy))
        return math.degrees(math.atan2(-dy, -dx))      # fwd (facing left)

    def frame(self, W, view, true_len, zero_boots=True):
        P = self.joints3d(W)
        P2 = {j: self.project(p, view) for j, p in P.items()}
        hips = P2["hips"]
        ang, rel, ln, dep = {}, {}, {}, {}
        for part, (a, b, kind) in PARTS.items():
            tip = P2["head_top"] if b is None else P2[b]
            d = tip - P2[a]
            k = kind
            if kind == "fwd" and view != "side":
                k = "down"                 # front/back: the boot hangs from the ankle
            ang[part] = self.seg_angle(d, k)
            if zero_boots and part.startswith("boot"):
                ang[part] = (ang[part] - self.boot_zero[view][part] + 180.0) % 360.0 - 180.0
            ln[part] = float(np.linalg.norm(d)) / true_len[part] if true_len[part] > 1e-6 else 1.0
            mid = (P[a] + (P["head_top"] if b is None else P[b])) * 0.5
            dep[part] = self.depth(mid, view)
        for c, p in PARENT.items():
            rel[c] = (ang[c] - ang[p] + 180.0) % 360.0 - 180.0
        joints = {j: [round(float(v[0] - hips[0]), 4), round(float(v[1] - hips[1]), 4)]
                  for j, v in P2.items()}
        return {"ang": ang, "rel": rel, "len": ln, "depth": dep, "joints": joints,
                "hips": hips}, P

    def true_lengths(self):
        W = self.gl.world(self.ref, 0.0)
        P = self.joints3d(W)
        out = {}
        for part, (a, b, _k) in PARTS.items():
            tip = P["head_top"] if b is None else P[b]
            out[part] = float(np.linalg.norm(tip - P[a])) / self.height
        return out

    def convert(self, anim_name, fps=30.0, hold=None, loop=False, locomotion=False):
        gl = self.gl
        # "A+B" plays A then B (B's first frame is dropped, it repeats A's last)
        samples, t_end = [], 0.0
        parts = anim_name.split("+")
        for k, part in enumerate(parts):
            chans = gl.channels(part)
            te = max(float(c[0][-1]) for nd in chans.values() for c in nd.values())
            last = k == len(parts) - 1
            n = max(1, int(round(te * fps)) + (0 if (loop and last) else 1))
            for i in range(1 if k > 0 else 0, n):
                samples.append((chans, min(i / fps, te)))
            t_end += te
        if hold is not None:
            samples = [samples[hold]]
        times = samples
        tl = self.true_lengths()
        views = {v: [] for v in ("side", "front", "back")}
        raw3 = []
        for chans, t in times:
            W = gl.world(chans, t)
            for v in views:
                fr, P = self.frame(W, v, tl)
                views[v].append(fr)
            raw3.append(P)
        # ground: the lowest foot point across the clip (height units, y down = +)
        def lowest(P):
            return max(-float(np.dot(P[k], self.up)) for k in ("ankle_l", "ankle_r", "toe_l", "toe_r")) / self.height
        floor = max(lowest(P) for P in raw3)
        out_views = {}
        for v, frames in views.items():
            h0 = frames[0]["hips"]
            fl = []
            for fr in frames:
                root = [round(float(fr["hips"][0] - h0[0]), 4), round(float(fr["hips"][1] - floor), 4)]
                fl.append({
                    "root": root,
                    "ang": {k: round(x, 2) for k, x in fr["ang"].items()},
                    "rel": {k: round(x, 2) for k, x in fr["rel"].items()},
                    "len": {k: round(x, 3) for k, x in fr["len"].items()},
                    "depth": {k: round(x, 3) for k, x in fr["depth"].items()},
                    "joints": fr["joints"],
                })
            out_views[v] = fl
        info = {"frames": len(times), "length_s": round(t_end if hold is None else 0.0, 4)}
        if locomotion and hold is None:
            info.update(self.locomotion(raw3, fps))
        return info, out_views, tl

    def locomotion(self, raw3, fps):
        """In-place loops: the planted foot slides backwards at the walking speed.
        Speed = median backward speed of whichever foot is lowest, in heights per second."""
        sp = []
        for i in range(1, len(raw3)):
            a, b = raw3[i - 1], raw3[i]
            low = min(("ankle_l", "ankle_r"), key=lambda k: float(np.dot(b[k], self.up)))
            dv = -float(np.dot(b[low] - a[low], self.fwd)) * fps / self.height
            hips_dv = float(np.dot(b["hips"] - a["hips"], self.fwd)) * fps / self.height
            sp.append(dv + hips_dv)
        speed = float(np.median(sp)) if sp else 0.0
        length = len(raw3) / fps
        return {"speed_h_per_s": round(speed, 4), "cycle_distance_h": round(speed * length, 4),
                "in_place": True}


# ---------------------------------------------------------------- preview ---------------
BONES_2D = [("hips", "neck"), ("neck", "head_top"), ("shoulder_l", "elbow_l"),
            ("elbow_l", "wrist_l"), ("shoulder_r", "elbow_r"), ("elbow_r", "wrist_r"),
            ("hip_l", "knee_l"), ("knee_l", "ankle_l"), ("ankle_l", "toe_l"),
            ("hip_r", "knee_r"), ("knee_r", "ankle_r"), ("ankle_r", "toe_r")]


def preview(name, data, path, n=10, cell=110):
    from PIL import Image, ImageDraw
    views = tuple(v for v in ("side", "front", "back") if v in data["views"])
    frames = data["views"]["side"]
    idx = sorted(set(int(round(i * (len(frames) - 1) / max(1, n - 1))) for i in range(n)))
    W = cell * len(idx) + 120
    H = cell * len(views) + 30
    img = Image.new("RGB", (W, H), (250, 250, 246))
    d = ImageDraw.Draw(img)
    d.text((6, 6), f"{name}  ({data['source']['animation']}, {data['frames']} fr @ {data['fps']} fps)",
           fill=(20, 20, 20))
    s = cell * 0.62
    for r, v in enumerate(views):
        d.text((6, 30 + r * cell + cell // 2), v, fill=(60, 60, 60))
        for c, fi in enumerate(idx):
            fr = data["views"][v][fi]
            ox = 120 + c * cell + cell / 2
            floor_y = 30 + r * cell + cell - 10
            d.line([(ox - cell / 2 + 4, floor_y), (ox + cell / 2 - 4, floor_y)], fill=(200, 200, 200))
            hx = ox + fr["root"][0] * s
            hy = floor_y + fr["root"][1] * s
            J = {k: (hx + p[0] * s, hy + p[1] * s) for k, p in fr["joints"].items()}
            for a, b in BONES_2D:
                side_l = a.endswith("_l") or b.endswith("_l")
                side_r = a.endswith("_r") or b.endswith("_r")
                col = (200, 60, 40) if side_l else (40, 90, 200) if side_r else (30, 30, 30)
                d.line([J[a], J[b]], fill=col, width=3)
            if "prop" in fr and "rifle" in fr["prop"]:
                rb = fr["prop"]["rifle"]
                d.line([(hx + rb["butt"][0] * s, hy + rb["butt"][1] * s),
                        (hx + rb["muzzle"][0] * s, hy + rb["muzzle"][1] * s)], fill=(20, 140, 60), width=4)
            hr = 0.06 * s
            hc = J["head_top"]
            d.ellipse([hc[0] - hr, hc[1] - hr, hc[0] + hr, hc[1] + hr], outline=(30, 30, 30), width=2)
            d.text((ox - cell / 2 + 4, 30 + r * cell), str(fi), fill=(150, 150, 150))
    img.save(path)


# ---------------------------------------------------------------- main ------------------
def bone_table(conv: Converter):
    return {j: conv.bones[j] for j in BONE_MAP}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--clips", help="comma list of our clip names (default: all)")
    ap.add_argument("--fps", type=float, default=30.0)
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--preview", help="comma list of clips to draw as stick-figure strips ('all' for every clip)")
    ap.add_argument("--list", type=Path, help="list the animations and bones in a glTF/GLB and stop")
    a = ap.parse_args(argv)

    if a.list:
        gl = Gltf(a.list)
        print("animations:", ", ".join(sorted(gl.anims)))
        print("bones:", resolve_bones(gl))
        return 0

    names = a.clips.split(",") if a.clips else list(CLIPS)
    want_prev = set(CLIPS) if a.preview == "all" else set((a.preview or "").split(",")) - {""}
    a.out.mkdir(parents=True, exist_ok=True)
    cache = {}
    index = {}
    for nm in names:
        src, anim, opt = CLIPS[nm]
        if src not in cache:
            gl = Gltf(src)
            cache[src] = Converter(gl, REF_ANIM.get(src))
        conv = cache[src]
        if any(x not in conv.gl.anims for x in anim.split("+")):
            print(f"skip {nm}: {anim} not in {src.name}", file=sys.stderr)
            continue
        info, views, tl = conv.convert(anim, a.fps, opt.get("hold"), opt.get("loop", False),
                                       opt.get("locomotion", False))
        made = None
        if "layer" in opt:
            bsrc, banim, bframe = opt["layer"]
            if bsrc not in cache:
                cache[bsrc] = Converter(Gltf(bsrc), REF_ANIM.get(bsrc))
            _i, bviews, _t = cache[bsrc].convert(banim, a.fps, bframe)
            views = compose.layer(bviews, views, opt.get("scale"))
            made = f"pose {bsrc.name}:{banim} frame {bframe}, with {anim} layered on top as angle changes"
        if opt.get("rifle"):
            views = compose.rifle(views, tl)
            made = (f"body from {anim}; arms re-solved by 2-bone IK onto a two-handed rifle "
                    "(stock at the right shoulder, aimed along the source's right arm); side view only; "
                    "per-frame prop.rifle gives butt, muzzle and aim angle")
        data = {
            "format": FORMAT_VERSION,
            "clip": nm,
            "fps": a.fps,
            "loop": bool(opt.get("loop", False)) and opt.get("hold") is None,
            "hold": opt.get("hold") is not None,
            **info,
            "units": "lengths and positions in figure heights (sole to top of head = 1.0); angles in degrees",
            "convention": "Godot y-down; side view faces LEFT; ang = rotated() angle from the standing "
                          "direction (limbs down, torso/head up, boot forward-flat in side view, down in "
                          "front/back); rel = ang - parent ang",
            "rest_length": {k: round(v, 4) for k, v in tl.items()},
            "source": {"file": src.name, "animation": anim, "credit": SOURCE_CREDIT.get(src.name, ""),
                       "bones": bone_table(conv)},
            "views": views,
        }
        if made:
            data["made"] = made
        p = a.out / f"{nm}.json"
        p.write_text(json.dumps(data, separators=(",", ":")))
        index[nm] = {"file": p.name, "source": f"{src.name}:{anim}", "frames": data["frames"],
                     "length_s": data["length_s"], "loop": data["loop"], "hold": data["hold"]}
        if "speed_h_per_s" in data:
            index[nm]["speed_h_per_s"] = data["speed_h_per_s"]
        print(f"{nm:12s} {src.name}:{anim:22s} {data['frames']:4d} fr  {p.stat().st_size // 1024} KB")
        if nm in want_prev:
            PREVIEW.mkdir(parents=True, exist_ok=True)
            preview(nm, data, PREVIEW / f"{nm}.png")
    if not a.clips:
        (a.out / "index.json").write_text(json.dumps(index, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
