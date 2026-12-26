"""Turn three painted turnaround pictures (front, side, back) into a rigged, textured, animated GLB.

Free pipeline: Blender (as a Python module) + numpy + Pillow. No paid tools, no GPU, no AI service.
Base body and skeleton: Quaternius Universal Animation Library mannequin (CC0).

    /opt/bl/bin/python -I tools/blender/crew3d/make_crew3d.py \
        --front art/figures_painted/human_aurel_m/dir0.png \
        --side  art/figures_painted/human_aurel_m/dir2.png \
        --back  art/figures_painted/human_aurel_m/dir4.png \
        --out assets/models/crew/captain.glb --check docs/crew3d-captain-check.png

The Quaternius files are copied out of git (origin/claude/assets-cc0) unless --quaternius DIR is given.
Pictures: transparent background (alpha) or a flat grey background (#808080 is keyed out).
Front: facing the viewer. Side: facing to the LEFT of the picture. Back: seen from behind.
Arms down or in an A-pose; the arm angle is found automatically (or --arm-angle).

Steps: 1 load mannequin + skeleton + clips, 2 pose the arms like the pictures, 3 warp the body so its
front and side silhouettes match the pictures (skeleton warped with it, weights kept), 4 move the
warped body back to the rest pose, 5 new UVs, 6 project the pictures onto the body (per texel: best
facing visible view, soft blend at seams, holes filled), 7 export GLB, 8 optional check sheet.
"""
import argparse
import math
import os
import subprocess
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))

# Clips kept (name in the Quaternius files). UAL2 bones are renamed onto the UAL1 (DEF-) skeleton;
# the two files share the same rest pose, so a rename is a full retarget.
CLIPS_UAL1 = ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Sword_Attack", "Sword_Idle",
              "Hit_Chest", "Punch_Jab", "Punch_Enter", "Pistol_Aim_Neutral", "Pistol_Shoot", "Roll"]
CLIPS_UAL2 = ["Melee_Hook", "Melee_Hook_Rec", "Sword_Block", "Hit_Knockback", "LayToIdle",
              "Sword_Heavy_Combo", "Sword_Dash"]
INPLACE = {"Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop"}


def ual2_to_ual1(name):
    """UAL2 (Unreal style) bone name -> UAL1 (Rigify DEF-) bone name, or None for leaf bones."""
    fixed = {"root": "root", "pelvis": "DEF-hips", "spine_01": "DEF-spine.001", "spine_02": "DEF-spine.002",
             "spine_03": "DEF-spine.003", "neck_01": "DEF-neck", "Head": "DEF-head"}
    if name in fixed:
        return fixed[name]
    if "leaf" in name:
        return None
    base, side = name[:-2], name[-1].upper()
    part = {"clavicle": "shoulder", "upperarm": "upper_arm", "lowerarm": "forearm", "hand": "hand",
            "thigh": "thigh", "calf": "shin", "foot": "foot", "ball": "toe"}
    if base in part:
        return "DEF-%s.%s" % (part[base], side)
    f, n = base.split("_")
    if f == "thumb":
        return "DEF-thumb.%s.%s" % (n, side)
    return "DEF-f_%s.%s.%s" % (f, n, side)


# ----------------------------------------------------------------------------- pictures

class View:
    """A painted picture with its mask and its mapping from pixels to world units."""

    def __init__(self, path, work_rows=600):
        im = Image.open(path).convert("RGBA")
        a = np.asarray(im).astype(np.float32) / 255.0
        alpha = a[..., 3]
        if alpha.min() < 0.5:
            mask = alpha > 0.5
        else:  # grey key: background colour from the border, distance threshold
            border = np.concatenate([a[0, :, :3], a[-1, :, :3], a[:, 0, :3], a[:, -1, :3]])
            bg = np.median(border, axis=0)
            dist = np.sqrt(((a[..., :3] - bg) ** 2).sum(-1))
            mask = dist > 0.06
            mask = _largest_blob(mask)
        ys, xs = np.nonzero(mask)
        y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        pad = 4
        y0, x0 = max(0, y0 - pad), max(0, x0 - pad)
        y1, x1 = min(mask.shape[0], y1 + pad), min(mask.shape[1], x1 + pad)
        rgb, mask = a[y0:y1, x0:x1, :3], mask[y0:y1, x0:x1]
        # downsample big pictures to a working size (colours kept at up to 1024 rows)
        h = rgb.shape[0]
        cr = min(h, 1024)
        if cr < h:
            rgb = _resize(rgb, cr / h)
            mask = _resize(mask.astype(np.float32), cr / h) > 0.5
        er = max(2, rgb.shape[0] // 180)  # edge pixels carry keying fringe (green or magenta)
        band = mask & ~_erode(mask, 4 * er)  # green/blue spill from keying sits near the edge
        mx = np.maximum(rgb[..., 0], rgb[..., 2])
        rgb = rgb.copy()
        rgb[..., 1] = np.where(band & (rgb[..., 1] > mx), mx, rgb[..., 1])
        self.rgb = _bleed(rgb, _erode(mask, er))
        self.mask_hi = mask
        wr = min(rgb.shape[0], work_rows)
        self.mask = _resize(mask.astype(np.float32), wr / rgb.shape[0]) > 0.5 if wr < rgb.shape[0] else mask
        ys, xs = np.nonzero(self.mask)
        self.top, self.bottom = ys.min(), ys.max() + 1
        self.H, self.W = self.mask.shape

    def setup(self, height, ox):
        """Pixel -> world: z = (bottom - row) * s, horizontal = (col - ox) * s (in work pixels)."""
        self.s = height / (self.bottom - self.top)
        self.ox = ox

    def to_px(self, h, z):
        """World (horizontal, z) -> work pixel coords (col, row), float."""
        return h / self.s + self.ox, self.bottom - z / self.s

    def sample(self, h, z):
        """Colour at world (horizontal, z); bilinear on the colour picture."""
        c, r = self.to_px(h, z)
        k = self.rgb.shape[0] / self.H
        return _bilinear(self.rgb, c * k - 0.5, r * k - 0.5)

    def inside(self, h, z):
        c, r = self.to_px(h, z)
        k = self.mask_hi.shape[0] / self.H
        ci = np.clip((c * k).astype(int), 0, self.mask_hi.shape[1] - 1)
        ri = np.clip((r * k).astype(int), 0, self.mask_hi.shape[0] - 1)
        return self.mask_hi[ri, ci]


def _resize(a, k):
    h, w = a.shape[:2]
    nh, nw = max(1, int(round(h * k))), max(1, int(round(w * k)))
    if a.ndim == 2:
        return np.asarray(Image.fromarray(a.astype(np.float32), "F").resize((nw, nh), Image.BILINEAR))
    out = [np.asarray(Image.fromarray(a[..., i].astype(np.float32), "F").resize((nw, nh), Image.BILINEAR))
           for i in range(a.shape[2])]
    return np.stack(out, -1)


def _erode(m, n):
    img = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(2 * n + 1))
    return np.asarray(img) > 127


def _dilate(m, n):
    img = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(2 * n + 1))
    return np.asarray(img) > 127


def _largest_blob(m):
    """Keep the largest 4-connected blob (flood fill, numpy only)."""
    lab = np.zeros(m.shape, np.int32)
    best, best_n, cur = 0, 0, 0
    H, W = m.shape
    for y0, x0 in zip(*np.nonzero(m[:: max(1, H // 64), :: max(1, W // 64)])):
        y0, x0 = y0 * max(1, H // 64), x0 * max(1, W // 64)
        if lab[y0, x0] or not m[y0, x0]:
            continue
        cur += 1
        stack, n = [(y0, x0)], 0
        lab[y0, x0] = cur
        while stack:
            y, x = stack.pop()
            n += 1
            for yy, xx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= yy < H and 0 <= xx < W and m[yy, xx] and not lab[yy, xx]:
                    lab[yy, xx] = cur
                    stack.append((yy, xx))
        if n > best_n:
            best, best_n = cur, n
    return lab == best if best else m


def _bleed(rgb, mask, n=40):
    """Push the colours inside the mask outwards so edge samples never pick up the background."""
    rgb = rgb * mask[..., None]
    w = mask.astype(np.float32)
    out, filled = rgb.copy(), mask.copy()
    for _ in range(n):
        if filled.all():
            break
        acc = np.zeros_like(out)
        cnt = np.zeros(w.shape, np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            acc += np.roll(np.roll(out * filled[..., None], dy, 0), dx, 1)
            cnt += np.roll(np.roll(filled, dy, 0), dx, 1)
        new = (~filled) & (cnt > 0)
        out[new] = acc[new] / cnt[new][:, None]
        filled = filled | new
    return out


def _bilinear(img, x, y):
    h, w = img.shape[:2]
    x = np.clip(x, 0, w - 1.001)
    y = np.clip(y, 0, h - 1.001)
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = (x - x0)[..., None], (y - y0)[..., None]
    a, b = img[y0, x0], img[y0, x0 + 1]
    c, d = img[y0 + 1, x0], img[y0 + 1, x0 + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def _blur1d(a, sigma, axis):
    if sigma <= 0:
        return a
    r = int(3 * sigma) + 1
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    pad = [(0, 0)] * a.ndim
    pad[axis] = (r, r)
    ap = np.pad(a, pad, mode="edge")
    out = np.zeros_like(a)
    n = a.shape[axis]
    for i, kv in enumerate(k):
        out += kv * np.take(ap, np.arange(i, i + n), axis=axis)
    return out


# ----------------------------------------------------------------------------- rasterising

def silhouette(P, tris, view, axis):
    """Mask of the mesh projected along a world axis (0: x for side, 1: y for front/back) on view's grid."""
    hcoord = P[:, 1] if axis == 0 else P[:, 0]
    c, r = view.to_px(hcoord, P[:, 2])
    img = Image.new("L", (view.W, view.H), 0)
    d = ImageDraw.Draw(img)
    pts = np.stack([c, r], -1)[tris]
    for t in pts:
        d.polygon([tuple(t[0]), tuple(t[1]), tuple(t[2])], fill=255)
    return np.asarray(img) > 127


def zbuffer(P, tris, cols, rows, depth, W, H):
    """Nearest depth per pixel (smaller = closer to the camera)."""
    zb = np.full((H, W), np.inf, np.float32)
    c, r, z = cols[tris], rows[tris], depth[tris]
    for i in range(len(tris)):
        x0, x1 = int(max(0, np.floor(c[i].min()))), int(min(W - 1, np.ceil(c[i].max())))
        y0, y1 = int(max(0, np.floor(r[i].min()))), int(min(H - 1, np.ceil(r[i].max())))
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, bx, cx), (ay, by, cy) = c[i], r[i]
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-12:
            continue
        w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
        w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
        w2 = 1 - w0 - w1
        ins = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not ins.any():
            continue
        zz = w0 * z[i, 0] + w1 * z[i, 1] + w2 * z[i, 2]
        sub = zb[y0:y1 + 1, x0:x1 + 1]
        np.minimum(sub, np.where(ins, zz, np.inf), out=sub)
    return zb


def uv_raster(uv, tris_uv_idx, tris, T):
    """For each texel: triangle id (-1 none) and barycentric weights."""
    fid = np.full((T, T), -1, np.int32)
    bary = np.zeros((T, T, 3), np.float32)
    U = uv[tris_uv_idx] * T  # (n,3,2)
    for i in range(len(U)):
        (ax, ay), (bx, by), (cx, cy) = U[i]
        x0, x1 = int(max(0, np.floor(min(ax, bx, cx)))), int(min(T - 1, np.ceil(max(ax, bx, cx))))
        y0, y1 = int(max(0, np.floor(min(ay, by, cy)))), int(min(T - 1, np.ceil(max(ay, by, cy))))
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-14:
            continue
        w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
        w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
        w2 = 1 - w0 - w1
        ins = (w0 >= -1e-3) & (w1 >= -1e-3) & (w2 >= -1e-3)
        sub = fid[y0:y1 + 1, x0:x1 + 1]
        put = ins & (sub < 0)
        sub[put] = i
        bsub = bary[y0:y1 + 1, x0:x1 + 1]
        bsub[put] = np.stack([w0, w1, w2], -1)[put]
    return fid, bary


# ----------------------------------------------------------------------------- warping

def runs(row):
    d = np.diff(np.concatenate([[0], row.astype(np.int8), [0]]))
    return list(zip(np.nonzero(d == 1)[0], np.nonzero(d == -1)[0]))  # [start, end)


def _fill_enclosed(mask):
    """Mask with holes that do not reach the picture border filled (PIL flood fill, no scipy)."""
    im = Image.fromarray((np.pad(mask, 1) * 255).astype(np.uint8), "L").copy()
    ImageDraw.floodfill(im, (0, 0), 128)
    return (np.asarray(im) != 128)[1:-1, 1:-1]


def row_controls(rm, rp, gap_keep=0.05):
    """Control points (model edge -> picture edge) for one row.

    Runs that overlap form groups. Same number of runs in a group: edge to edge. More model runs than
    picture runs (the picture's arm touches the body, the model's does not): the model runs share the
    picture run and their gaps shrink to gap_keep of their size. Fewer: only the outer edges move.
    """
    if not rm or not rp:
        return None
    n, m = len(rm), len(rp)
    parent = list(range(n + m))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for i, (a0, a1) in enumerate(rm):
        for j, (b0, b1) in enumerate(rp):
            if a0 < b1 and b0 < a1:
                parent[find(i)] = find(n + j)
    groups = {}
    for i in range(n + m):
        groups.setdefault(find(i), []).append(i)
    # runs that overlap nothing on the other side (a foot planted wider in the picture than the
    # mannequin's, so their columns never meet): pair them up left to right when the counts agree,
    # else the leg stays put and the rows below the overlap bend it into a diagonal ribbon
    lone_m = [i for i in range(n) if len(groups[find(i)]) == 1]
    lone_p = [n + j for j in range(m) if len(groups[find(n + j)]) == 1]
    if lone_m and len(lone_m) == len(lone_p):
        for i, j in zip(sorted(lone_m, key=lambda k: rm[k][0]), sorted(lone_p, key=lambda k: rp[k - n][0])):
            groups.pop(find(j))
            groups[find(i)].append(j)
    src, dst = [], []
    for g in groups.values():
        ms = sorted(rm[i] for i in g if i < n)
        ps = sorted(rp[i - n] for i in g if i >= n)
        if not ms or not ps:
            continue
        if len(ms) == len(ps):
            for (a0, a1), (b0, b1) in zip(ms, ps):
                src += [a0, a1]
                dst += list(_clamp_span(a0, a1, b0, b1))
        elif len(ms) > len(ps):
            lens = [b - a for a, b in ms]
            gaps = [ms[i + 1][0] - ms[i][1] for i in range(len(ms) - 1)]
            tot = sum(lens) + gap_keep * sum(gaps)
            p0, p1 = ps[0][0], ps[-1][1]
            k = (p1 - p0) / max(tot, 1e-6)
            x = p0
            for i, (a0, a1) in enumerate(ms):
                src += [a0, a1]
                dst += [x, x + lens[i] * k]
                x += lens[i] * k + (gap_keep * gaps[i] * k if i < len(gaps) else 0)
        else:
            src += [ms[0][0], ms[-1][1]]
            dst += list(_clamp_span(ms[0][0], ms[-1][1], ps[0][0], ps[-1][1]))
    if not src:
        return None
    o = np.argsort(src, kind="stable")
    return np.array(src, float)[o], np.array(dst, float)[o]


def _clamp_span(a0, a1, b0, b1, lo=0.55, hi=1.6):
    """Picture span for a model span, with the stretch limited (a staggered foot must not make a
    one-metre boot)."""
    k = (b1 - b0) / max(a1 - a0, 1e-6)
    if lo <= k <= hi:
        return b0, b1
    k = min(max(k, lo), hi)
    c = 0.5 * (b0 + b1)
    half = 0.5 * (a1 - a0) * k
    return c - half, c + half


def displacement_field(mm, mp, sigma_r):
    """Horizontal displacement (pixels) per (row, col) that moves the model silhouette onto the picture."""
    H, W = mm.shape
    D = np.zeros((H, W), np.float32)
    have = np.zeros(H, bool)
    cols = np.arange(W) + 0.5
    for r in range(H):
        ctl = row_controls(runs(mm[r]), runs(mp[r]))
        if ctl is None:
            continue
        s, d = ctl
        D[r] = np.interp(cols, s, d - s)
        have[r] = True
    if have.any():  # rows without a match borrow the nearest matched row
        idx = np.nonzero(have)[0]
        near = idx[np.clip(np.searchsorted(idx, np.arange(H)), 0, len(idx) - 1)]
        D[~have] = D[near[~have]]
    D = _blur1d(D, sigma_r, 0)
    D = _blur1d(D, 1.0, 1)
    return D


def landmarks(mask):
    """Rows of: crotch (top of the gap between the legs) and neck (narrowest row under the head)."""
    ys, xs = np.nonzero(mask)
    top, bot = ys.min(), ys.max() + 1
    H = bot - top
    legs = mask[int(bot - 0.4 * H):bot]
    cx = int(round(np.nonzero(legs)[1].mean()))
    crotch = None
    for r in range(bot - 1, int(top + 0.3 * H), -1):
        seg = mask[r, cx - 1:cx + 2]
        if seg.all():
            crotch = r
            break
    # neck: narrowest row of the central run (enclosed holes, e.g. a dark chest plate the keying
    # lost, filled first: a hole is not a narrow neck)
    solid = _fill_enclosed(mask)
    best = None
    for r in range(int(top + 0.09 * H), int(top + 0.2 * H)):
        rr = runs(solid[r])
        if not rr:
            continue
        w = min((b - a) for a, b in rr if a <= cx + 2 and b >= cx - 2) if any(a <= cx + 2 and b >= cx - 2 for a, b in rr) else 1e9
        if best is None or w < best[0]:
            best = (w, r)
    return {"top": top, "bottom": bot, "crotch": crotch, "neck": best[1] if best else None, "cx": cx}


# ----------------------------------------------------------------------------- Blender scene

def load_quaternius(qdir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(qdir, "UAL1_Standard.gltf"))
    rig = bpy.data.objects["Rig"]
    body = bpy.data.objects["Mannequin"]
    keep1 = {bpy.data.actions[n] for n in CLIPS_UAL1}
    before = set(bpy.data.objects)
    acts_before = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=os.path.join(qdir, "UAL2_Standard.glb"))
    new_acts = set(bpy.data.actions) - acts_before
    keep2 = set()
    for a in new_acts:
        base = a.name
        if base in CLIPS_UAL2:
            for bag in _channelbags(a):
                for fc in list(bag.fcurves):
                    bn = fc.data_path.split('"')[1] if '"' in fc.data_path else None
                    tgt = ual2_to_ual1(bn) if bn else None
                    if tgt is None:
                        bag.fcurves.remove(fc)
                    else:
                        fc.data_path = fc.data_path.replace('"%s"' % bn, '"%s"' % tgt)
                for g in list(bag.groups):
                    t = ual2_to_ual1(g.name)
                    if t:
                        g.name = t
            keep2.add(a)
    for o in list(bpy.data.objects):
        if o not in (rig, body):
            bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        if a not in keep1 and a not in keep2:
            bpy.data.actions.remove(a)
    for a in bpy.data.actions:
        a.use_fake_user = True
        if a.name in INPLACE:
            _make_in_place(a)
    rig.animation_data_clear()
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix()
    bpy.context.view_layer.update()
    return rig, body


def _channelbags(action):
    out = []
    for layer in action.layers:
        for strip in layer.strips:
            out += list(strip.channelbags)
    return out


def _make_in_place(action):
    for bag in _channelbags(action):
        for fc in list(bag.fcurves):
            if fc.data_path == 'pose.bones["root"].location' and fc.array_index in (0, 1):
                bag.fcurves.remove(fc)


def curl_fingers(rig, body, deg=50.0, thumb_deg=15.0):
    """Make relaxed half-fists the rest pose (the paintings never show spread fingers, and the voxel
    remesh then closes each hand into one shape). The clips are corrected so their finger poses are
    unchanged: new_key = C^-1 * old_key for each curled bone (children keep their relative rest)."""
    from mathutils import Quaternion
    curl = {}
    for pb in rig.pose.bones:
        n = pb.name
        if n.startswith("DEF-f_") or n.startswith("DEF-thumb"):
            a = thumb_deg if "thumb" in n else deg
            if n.endswith("01.L") or n.endswith("01.R"):
                a *= 0.6
            curl[n] = Quaternion((1, 0, 0), math.radians(a))
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.matrix_basis = Matrix()
        if pb.name in curl:
            pb.rotation_quaternion = curl[pb.name]
    bpy.context.view_layer.update()
    bpy.context.view_layer.objects.active = body
    for o in bpy.context.selected_objects:
        o.select_set(False)
    body.select_set(True)
    mod = [m for m in body.modifiers if m.type == "ARMATURE"][0]
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.context.view_layer.objects.active = rig
    body.select_set(False)
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    m = body.modifiers.new("Armature", "ARMATURE")
    m.object = rig
    for act in bpy.data.actions:
        for bag in _channelbags(act):
            for n, C in curl.items():
                path = 'pose.bones["%s"].rotation_quaternion' % n
                fcs = [bag.fcurves.find(path, index=i) for i in range(4)]
                if not all(fcs):
                    continue
                frames = sorted({kp.co[0] for fc in fcs for kp in fc.keyframe_points})
                vals = [[fc.evaluate(f) for f in frames] for fc in fcs]
                Ci = C.inverted()
                new = [Ci @ Quaternion((vals[0][k], vals[1][k], vals[2][k], vals[3][k])) for k in range(len(frames))]
                for i, fc in enumerate(fcs):
                    fc.keyframe_points.clear()
                    fc.keyframe_points.add(len(frames))
                    co = np.empty(2 * len(frames))
                    co[0::2] = frames
                    co[1::2] = [q[i] for q in new]
                    fc.keyframe_points.foreach_set("co", co)
                    fc.keyframe_points.foreach_set("interpolation", [1] * len(frames))  # LINEAR
                    fc.update()
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix()
    bpy.context.view_layer.update()


def _head_core(mask, lm):
    """Above the neck keep only the run holding the head's centre: horns, antennae or loose locks
    that stand apart from the head are painted on, not fitted (fitting them made a pointed head).
    Returns the row of the top of the head itself (the crown the model's crown is mapped to)."""
    if lm["neck"] is None:
        return lm["top"]
    r0 = lm["neck"]
    xs = np.nonzero(mask[max(0, r0 - 3):r0 + 1])[1]
    if len(xs) == 0:
        return lm["top"]
    c = xs.mean()
    crown = None
    for r in range(r0, -1, -1):
        rr = [ab for ab in runs(mask[r]) if ab[0] <= c + 1 < ab[1] + 2]
        if crown is None and not rr:
            crown = r + 1
        if crown is not None or not rr:
            mask[r] = False
            continue
        mask[r, :rr[0][0]] = False
        mask[r, rr[0][1]:] = False
    return crown if crown is not None else lm["top"]


def rebuild_body(body, rig, voxel=0.008, target_tris=12000):
    """Make the 102-piece mannequin one smooth closed skin: voxel remesh, smooth, decimate, then
    copy the skin weights from the original surface (nearest point, barycentric)."""
    from mathutils.bvhtree import BVHTree
    V0, tris0, bones, W0 = mesh_arrays(body, rig)
    bvh = BVHTree.FromPolygons([tuple(map(float, v)) for v in V0], [tuple(map(int, t)) for t in tris0])
    for md in list(body.modifiers):
        body.modifiers.remove(md)
    bpy.context.view_layer.objects.active = body
    for o in bpy.context.selected_objects:
        o.select_set(False)
    body.select_set(True)
    r = body.modifiers.new("remesh", "REMESH")
    r.mode, r.voxel_size, r.use_smooth_shade = "VOXEL", voxel, True
    bpy.ops.object.modifier_apply(modifier=r.name)
    sm = body.modifiers.new("smooth", "SMOOTH")
    sm.factor, sm.iterations = 0.5, 4
    bpy.ops.object.modifier_apply(modifier=sm.name)
    n = len(body.data.polygons) * 2
    if n > target_tris:
        dc = body.modifiers.new("decimate", "DECIMATE")
        dc.ratio = target_tris / n
        bpy.ops.object.modifier_apply(modifier=dc.name)
    body.vertex_groups.clear()
    groups = [body.vertex_groups.new(name=b) for b in bones]
    for v in body.data.vertices:
        loc, nrm, fi, dist = bvh.find_nearest(v.co)
        t = tris0[fi]
        a, b, c = (Vector(V0[k]) for k in t)
        bc = _bary(Vector(loc), a, b, c)
        w = bc[0] * W0[t[0]] + bc[1] * W0[t[1]] + bc[2] * W0[t[2]]
        top = np.argsort(w)[::-1][:4]
        tw = w[top]
        tw = tw / max(tw.sum(), 1e-9)
        for j, ww in zip(top, tw):
            if ww > 1e-3:
                groups[j].add([v.index], float(ww), "REPLACE")
    arm = body.modifiers.new("Armature", "ARMATURE")
    arm.object = rig
    body.data.materials.clear()


def _bary(p, a, b, c):
    v0, v1, v2 = b - a, c - a, p - a
    d00, d01, d11 = v0.dot(v0), v0.dot(v1), v1.dot(v1)
    d20, d21 = v2.dot(v0), v2.dot(v1)
    den = d00 * d11 - d01 * d01
    if abs(den) < 1e-18:
        return (1.0, 0.0, 0.0)
    v = (d11 * d20 - d01 * d21) / den
    w = (d00 * d21 - d01 * d20) / den
    v, w = min(max(v, 0), 1), min(max(w, 0), 1)
    return (max(0.0, 1 - v - w), v, w)


def mesh_arrays(body, rig):
    me = body.data
    V = np.array([v.co for v in me.vertices], np.float64)
    me.calc_loop_triangles()
    tris = np.array([t.vertices[:] for t in me.loop_triangles], np.int64)
    bones = [b.name for b in rig.data.bones]
    bi = {n: i for i, n in enumerate(bones)}
    gmap = {g.index: bi.get(g.name) for g in body.vertex_groups}
    Wt = np.zeros((len(V), len(bones)))
    for v in me.vertices:
        for g in v.groups:
            j = gmap.get(g.group)
            if j is not None:
                Wt[v.index, j] += g.weight
    Wt /= np.maximum(Wt.sum(1, keepdims=True), 1e-9)
    return V, tris, bones, Wt


def deform_mats(rig, bones):
    out = np.zeros((len(bones), 4, 4))
    for i, n in enumerate(bones):
        pb = rig.pose.bones[n]
        out[i] = np.array(pb.matrix @ pb.bone.matrix_local.inverted())
    return out


def skin(V, Wt, D):
    M = np.einsum("vb,bij->vij", Wt, D)
    Vh = np.concatenate([V, np.ones((len(V), 1))], 1)
    return np.einsum("vij,vj->vi", M, Vh)[:, :3], M


def set_arm_angle(rig, deg, clavicle_share=0.0):
    """Rotate both arms down from the T-pose by deg (0 = T-pose, 90 = straight down). A small part
    of the turn goes to the collar bone, which keeps the shoulder top from bunching up."""
    for side, sgn in (("L", 1), ("R", -1)):
        for n in ("DEF-shoulder.%s" % side, "DEF-upper_arm.%s" % side):
            rig.pose.bones[n].matrix_basis = Matrix()
        bpy.context.view_layer.update()
        cl = rig.pose.bones["DEF-shoulder.%s" % side]
        a = math.radians(deg * clavicle_share) * sgn
        h = cl.bone.head_local
        cl.matrix = Matrix.Translation(h) @ Matrix.Rotation(a, 4, "Y") @ Matrix.Translation(-h) @ cl.bone.matrix_local
        bpy.context.view_layer.update()
        pb = rig.pose.bones["DEF-upper_arm.%s" % side]
        h2 = Vector(pb.head)
        R = Matrix.Rotation(math.radians(deg) * sgn, 4, "Y")
        pb.matrix = Matrix.Translation(h2) @ R @ Matrix.Translation(-pb.bone.head_local) @ pb.bone.matrix_local
        bpy.context.view_layer.update()


# ----------------------------------------------------------------------------- main steps

def fit(args, rig, body, front, side):
    V, tris, bones, Wt = mesh_arrays(body, rig)
    height = args.height

    # registration of the front picture: legs' centre column -> x = 0
    lf = landmarks(front.mask)
    crown = _head_core(front.mask, lf)
    front.setup(height, lf["cx"] + 0.5)

    # arm angle: best overlap of the model's front silhouette with the picture
    def posed(deg):
        set_arm_angle(rig, deg)
        D = deform_mats(rig, bones)
        P, M = skin(V, Wt, D)
        z0, z1 = P[:, 2].min(), P[:, 2].max()
        P = P.copy()
        P[:, 2] = (P[:, 2] - z0) * (height / (z1 - z0))
        return P
    if args.arm_angle is None:
        best = None
        for deg in range(40, 89, 4):
            sm = silhouette(posed(deg), tris, front, 1)
            iou = (sm & front.mask).sum() / max(1, (sm | front.mask).sum())
            if best is None or iou > best[0]:
                best = (iou, deg)
        args.arm_angle = best[1]
        print("arm angle %d deg (silhouette IoU %.3f)" % (best[1], best[0]))
    set_arm_angle(rig, args.arm_angle)
    D = deform_mats(rig, bones)
    P, M = skin(V, Wt, D)
    # joints (heads and tails) in posed space, carried by the same warp
    J = []
    for n in bones:
        pb = rig.pose.bones[n]
        J += [np.array(pb.head), np.array(pb.tail)]
    J = np.array(J)
    allp = np.concatenate([P, J])

    # vertical: piecewise-linear z through soles, crotch, neck, crown
    z0, z1 = P[:, 2].min(), P[:, 2].max()
    allp[:, 2] = (allp[:, 2] - z0) * (height / (z1 - z0))
    nP = len(P)
    sm = silhouette(allp[:nP], tris, front, 1)
    lm = landmarks(sm)
    zrow = lambda r: (front.bottom - r) * front.s
    src = [0.0, zrow(lm["crotch"]), zrow(lm["neck"]), height]
    dst = [0.0, zrow(lf["crotch"]), zrow(lf["neck"]), zrow(crown)]
    print("vertical landmarks model", np.round(src, 3), "-> picture", np.round(dst, 3))
    allp[:, 2] = np.interp(allp[:, 2], src, dst)

    # side registration: match the legs' mean depth of the model
    ls = landmarks(side.mask)
    side.setup(height, 0.0)
    sm_side = silhouette(allp[:nP], tris, side, 0)
    rows = slice(int(side.bottom - 0.4 * (side.bottom - side.top)), side.bottom)
    mc = np.nonzero(sm_side[rows])[1].mean()
    pc = np.nonzero(side.mask[rows])[1].mean()
    side.ox = pc - mc

    # horizontal warps, a few rounds (front: x, side: y)
    sig = max(1.0, 0.009 * front.H)
    for it in range(3):
        for view, axis, comp in ((front, 1, 0), (side, 0, 1)):
            sm = silhouette(allp[:nP], tris, view, axis)
            Dx = displacement_field(sm, view.mask, sig)
            c, r = view.to_px(allp[:, comp], allp[:, 2])
            d = _bilinear(Dx[..., None], c - 0.5, r - 0.5)[:, 0]
            allp[:, comp] += d * view.s
    # smooth the displacement on the mesh a little (removes stair steps from pixel rows)
    disp = allp[:nP] - P
    nb = _neighbours(len(P), tris)
    for _ in range(10):
        disp = 0.5 * disp + 0.5 * _avg(disp, nb)
    allp[:nP] = P + disp
    P2, J2 = allp[:nP], allp[nP:]
    for view, axis, nm in ((front, 1, "front"), (side, 0, "side")):  # debug overlays
        sm = silhouette(P2, tris, view, axis)
        ov = np.zeros(sm.shape + (3,), np.uint8)
        ov[..., 0] = view.mask * 255
        ov[..., 1] = sm * 255
        Image.fromarray(ov).save(os.path.join(args.work, "fit_%s.png" % nm))

    # back to the rest pose (T-pose). Only the arms are turned (about the upper arm's head), so each
    # bone's pose is its turn about the WARPED shoulder pivot: that keeps the shoulder where the fit
    # put it when the rest body is posed again (turning about the mannequin's old pivot instead
    # threw the arms out and gave pointed shoulders).
    Dn = np.zeros_like(D)
    for i, n in enumerate(bones):
        Rm = D[i][:3, :3]
        Dn[i] = np.eye(4)
        if np.abs(Rm - np.eye(3)).max() > 1e-6:
            piv = J2[2 * bones.index("DEF-upper_arm.%s" % n[-1])]
            Dn[i][:3, :3] = Rm
            Dn[i][:3, 3] = piv - Rm @ piv
    Mn = np.einsum("vb,bij->vij", Wt, Dn)
    R = np.einsum("vij,vj->vi", np.linalg.inv(Mn), np.concatenate([P2, np.ones((nP, 1))], 1))[:, :3]
    Jr = []
    for i, n in enumerate(bones):
        Di = np.linalg.inv(Dn[i])
        for k in range(2):
            Jr.append((Di @ np.append(J2[2 * i + k], 1.0))[:3])
    Jr = np.array(Jr)
    return dict(V=V, tris=tris, bones=bones, Wt=Wt, P=P2, R=R, J=Jr, D=D)


def _neighbours(n, tris):
    e = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    e = np.concatenate([e, e[:, ::-1]])
    return e


def _avg(x, e):
    acc = np.zeros_like(x)
    cnt = np.zeros(len(x))
    np.add.at(acc, e[:, 0], x[e[:, 1]])
    np.add.at(cnt, e[:, 0], 1)
    return acc / np.maximum(cnt, 1)[:, None]


def apply_fit(rig, body, F):
    me = body.data
    me.vertices.foreach_set("co", F["R"].astype(np.float32).ravel())
    me.update()
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix()
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    for e in eb:
        e.use_connect = False
    for i, n in enumerate(F["bones"]):
        e = eb[n]
        roll, d, L = e.roll, (e.tail - e.head).normalized(), (e.tail - e.head).length
        h = Vector(F["J"][2 * i])
        t = Vector(F["J"][2 * i + 1])
        L2 = max(1e-3, (t - h).length) if n != "root" else L
        e.head = h
        e.tail = h + d * L2  # keep the bone's direction so the clips stay correct
        e.roll = roll
    bpy.ops.object.mode_set(mode="OBJECT")


def texture(args, body, F, views):
    """Project the pictures onto the posed, fitted body and bake into the UV map."""
    me = body.data
    for uvl in list(me.uv_layers):
        me.uv_layers.remove(uvl)
    me.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = body
    for o in bpy.context.selected_objects:
        o.select_set(False)
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    me.calc_loop_triangles()
    lt = me.loop_triangles
    tris = np.array([t.vertices[:] for t in lt])
    tl = np.array([t.loops[:] for t in lt])
    uv = np.zeros(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2).copy()
    uv[:, 1] = 1 - uv[:, 1]  # image rows go down
    T = args.tex
    fid, bary = uv_raster(uv, tl, tris, T)
    P = F["P"]
    # vertex normals of the posed, fitted body
    fn = np.cross(P[tris[:, 1]] - P[tris[:, 0]], P[tris[:, 2]] - P[tris[:, 0]])
    vn = np.zeros_like(P)
    for k in range(3):
        np.add.at(vn, tris[:, k], fn)
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-12)
    has = fid >= 0
    f = fid[has]
    b = bary[has]
    X = np.einsum("nk,nkd->nd", b, P[tris[f]])
    N = np.einsum("nk,nkd->nd", b, vn[tris[f]])
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)

    front, side, back = views
    n_body = F.get("n_body", len(P))
    # (view, horizontal comp, sign of horizontal, camera direction (towards camera), depth comp, depth sign)
    cams = [(front, 0, 1, np.array([0, -1, 0.]), 1, 1),
            (back, 0, -1, np.array([0, 1, 0.]), 1, -1),
            (side, 1, 1, np.array([1, 0, 0.]), 0, -1),
            (side, 1, 1, np.array([-1, 0, 0.]), 0, 1)]
    acc = np.zeros((len(X), 3))
    wsum = np.zeros(len(X))
    vacc = np.zeros((len(P), 3))
    vw = np.zeros(len(P))
    eps = 0.012 * args.height
    for view, hc, hs, cdir, dc, ds in cams:
        if view is None:
            continue
        hP = P[:, hc] * hs
        cols, rows = view.to_px(hP, P[:, 2])
        k = 2.0  # depth map at twice the work resolution
        zb = zbuffer(P, tris, cols * k, rows * k, P[:, dc] * ds, int(view.W * k), int(view.H * k))

        def vis(Q, Nq):
            c, r = view.to_px(Q[:, hc] * hs, Q[:, 2])
            ci = np.clip((c * k).astype(int), 0, zb.shape[1] - 1)
            ri = np.clip((r * k).astype(int), 0, zb.shape[0] - 1)
            ok = Q[:, dc] * ds <= zb[ri, ci] + eps
            facing = np.clip(Nq @ cdir, 0, 1)
            w = np.where(ok, facing ** args.sharp, 0.0) * view.inside(Q[:, hc] * hs, Q[:, 2])
            return w, view.sample(Q[:, hc] * hs, Q[:, 2])
        w, col = vis(X, N)
        if view is front:
            w = w * 1.5  # the front picture is usually the best one
        if view is not side and n_body < len(P):  # a tail is painted from the side pictures only
            w = np.where(tris[f].min(1) >= n_body, 0.0, w)
        acc += w[:, None] * col
        wsum += w
        w2, col2 = vis(P, vn)
        if view is not side:
            w2[n_body:] = 0.0
        vacc += w2[:, None] * col2
        vw += w2
    # vertex colours for texels nobody sees: diffuse along the mesh
    vc = vacc / np.maximum(vw, 1e-9)[:, None]
    known = vw > 1e-3
    e = _neighbours(len(P), tris)
    for _ in range(200):
        if known.all():
            break
        nbsum = np.zeros_like(vc)
        cnt = np.zeros(len(P))
        np.add.at(nbsum, e[:, 0], vc[e[:, 1]] * known[e[:, 1], None])
        np.add.at(cnt, e[:, 0], known[e[:, 1]])
        new = (~known) & (cnt > 0)
        vc[new] = nbsum[new] / cnt[new, None]
        known |= new
    fallback = np.einsum("nk,nkd->nd", b, vc[tris[f]])
    t = np.clip(wsum / 0.15, 0, 1)[:, None]
    col = np.where(wsum[:, None] > 1e-6, acc / np.maximum(wsum, 1e-9)[:, None], 0) * t + fallback * (1 - t)
    if args.tint:
        tint = np.array([int(args.tint[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])
        col = col * tint
    img = np.zeros((T, T, 3))
    img[has] = col
    img = _bleed(img, has, n=16)
    path = os.path.join(args.work, "albedo.png")
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(path)
    return path


def make_material(body, tex_path):
    mat = bpy.data.materials.new("Crew")
    mat.use_nodes = True                              # (Blender 4; always on from 5)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.75
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = bpy.data.images.load(tex_path)
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    body.data.materials.clear()
    body.data.materials.append(mat)
    for p in body.data.polygons:
        p.material_index = 0


def export(rig, body, out):
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    rig.select_set(True)
    body.select_set(True)
    body.name = "Body"
    ad = rig.animation_data or rig.animation_data_create()
    ad.action = None
    for tr in list(ad.nla_tracks):
        ad.nla_tracks.remove(tr)
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix()
    for act in sorted(bpy.data.actions, key=lambda a: a.name):
        tr = ad.nla_tracks.new()
        tr.name = act.name
        st = tr.strips.new(act.name, int(act.frame_range[0]), act)
        if act.slots:
            st.action_slot = act.slots[0]
        tr.mute = True
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True,
                              export_animation_mode="NLA_TRACKS", export_anim_single_armature=True,
                              export_image_format="JPEG", export_jpeg_quality=88,
                              export_apply=False, export_yup=True, export_skins=True,
                              export_morph=False, export_def_bones=False, export_force_sampling=True,
                              export_optimize_animation_size=True)


QUAT_FILES = ["UAL1_Standard.gltf", "AnimationLibrary_Godot_Standard.bin", "UAL2_Standard.glb"]


def _fetch_quaternius(work):
    """Copy the CC0 Quaternius files out of git (branch claude/assets-cc0) into the work folder."""
    out = os.path.join(work, "quaternius")
    os.makedirs(out, exist_ok=True)
    for ref in ("origin/claude/assets-cc0", "claude/assets-cc0", "HEAD"):
        try:
            for f in QUAT_FILES:
                data = subprocess.run(["git", "show", "%s:art/ref/anim/quaternius/%s" % (ref, f)],
                                      check=True, capture_output=True).stdout
                open(os.path.join(out, f), "wb").write(data)
            return out
        except (subprocess.CalledProcessError, FileNotFoundError):
            continue
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--front", required=True)
    ap.add_argument("--side", required=True)
    ap.add_argument("--back", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--quaternius", default=os.environ.get("QUATERNIUS_DIR", ""))
    ap.add_argument("--height", type=float, default=1.8)
    ap.add_argument("--arm-angle", type=float, default=None, help="degrees below the T-pose")
    ap.add_argument("--tint", default=None, help="#rrggbb multiplied into the texture")
    ap.add_argument("--tex", type=int, default=1024)
    ap.add_argument("--sharp", type=float, default=3.0, help="seam sharpness between views")
    ap.add_argument("--curl", type=float, default=50.0, help="finger curl in the rest pose (degrees)")
    ap.add_argument("--voxel", type=float, default=0.008, help="remesh voxel size (m)")
    ap.add_argument("--tris", type=int, default=12000, help="target triangle count")
    ap.add_argument("--check", default=None, help="write a check sheet PNG here")
    ap.add_argument("--work", default=None, help="folder for the baked texture and debug pictures")
    ap.add_argument("--tail", action="store_true", help="the figure has a tail (Vaurak): cut it out of the "
                    "pictures for the body fit, add a tube on 4 bones (Tail.01-04) with a baked sway")
    ap.add_argument("--tail-cut", default="green", choices=["green", "runs"],
                    help="how the tail is found in the front/back pictures: green (crew uniform legs) or "
                    "runs (armoured legs: the narrow run between the legs)")
    ap.add_argument("--no-clips", action="store_true", help="export mesh + skin only (no animations)")
    args = ap.parse_args(argv)
    if not args.work:
        import tempfile
        args.work = tempfile.mkdtemp(prefix="crew3d_")
    os.makedirs(args.work, exist_ok=True)
    if not args.quaternius:
        args.quaternius = _fetch_quaternius(args.work)
    if not os.path.exists(os.path.join(args.quaternius, "UAL1_Standard.gltf")):
        sys.exit("need --quaternius DIR with UAL1_Standard.gltf, AnimationLibrary_Godot_Standard.bin, UAL2_Standard.glb")

    front, side, back = View(args.front), View(args.side), View(args.back)
    rig, body = load_quaternius(args.quaternius)
    curl_fingers(rig, body, args.curl)
    rebuild_body(body, rig, voxel=args.voxel, target_tris=args.tris)
    T = None
    if args.tail:
        import tail
        tail.FRONT_CUT = args.tail_cut
        tinfo = tail.cut_tail(front, side, back)
    F = fit(args, rig, body, front, side)
    if args.tail:
        T = tail.build_tail(tinfo, front, side, args.height)
        if T is not None:
            tail.add_tail_mesh(body, T)
            F["n_body"] = len(F["P"])
            F["P"] = np.concatenate([F["P"], T["V"]])
            F["R"] = np.concatenate([F["R"], T["V"]])
    lb = landmarks(back.mask)
    back.setup(args.height, lb["cx"] + 0.5)
    tex = texture(args, body, F, (front, side, back))
    apply_fit(rig, body, F)
    if T is not None:
        tail.add_tail_bones(rig, T)
        tail.bake_sway(rig, T)
    make_material(body, tex)
    if args.no_clips:
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
    export(rig, body, args.out)
    import slim_glb
    slim_glb.slim(args.out, no_anims=args.no_clips)
    ntri = len(body.data.loop_triangles)
    print("wrote %s  %.2f MB  %d triangles  %d bones  %d clips  arm angle %d" % (
        args.out, os.path.getsize(args.out) / 1e6, ntri, len(rig.data.bones), len(bpy.data.actions), args.arm_angle))
    if args.check:
        import check_sheet
        check_sheet.render(args, rig, body, (args.front, args.side, args.back))


if __name__ == "__main__":
    sys.path.insert(0, HERE)
    main()
