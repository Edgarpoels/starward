"""Vaurak tail: cut the tail out of the pictures before the body fit, build a skinned tube on a chain
of bones parented to DEF-hips, and bake a gentle side-to-side sway into every clip.

The tail is read from the SIDE picture (its centre line and thickness, in bins along its length) and
from the FRONT picture (how far it swings out to one side at the tip). It is coloured by the same
projection as the body, so the side and back pictures paint it.
"""
import math

import bpy
import numpy as np
from mathutils import Quaternion, Vector

N_BONES = 4
RING_SIDES = 10
RINGS = 28
FRONT_CUT = "green"                   # "green": crew uniform; "runs": armour (see _cut_runs)
SWAY_DEG = (4.0, 6.0, 8.0, 10.0)      # per bone, root to tip
SWAY_LAG = 0.7                        # radians of phase lag per bone (the tip follows)
SWAY_PERIOD = 1.6                     # seconds, rounded so every clip holds whole swings


def cut_tail(front, side, back=None):
    """Take the tail out of the work masks the fit uses. Returns the tail pixels (side, front)."""
    import make_crew3d as mk
    sm = side.mask
    ys, _ = np.nonzero(sm)
    top, bot = ys.min(), ys.max() + 1
    H = bot - top
    edge = [np.nonzero(sm[r])[0].max() for r in range(int(top + 0.30 * H), int(top + 0.45 * H)) if sm[r].any()]
    xb = int(np.median(edge))
    r0 = int(top + 0.45 * H)
    tm = np.zeros_like(sm)
    tm[r0:, xb + 2:] = sm[r0:, xb + 2:]
    tm = mk._largest_blob(tm) if tm.any() else tm
    side.mask = sm & ~tm
    # front and back: the tail shows between the legs and beside one of them. The uniform trousers
    # are green, the tail is not: below the hips, non-green pixels between the outermost green
    # pixels of a row are tail (the boots and feet, the lowest 10 %, are kept); below the hands,
    # anything outside them is tail too.
    cut = _cut_runs if FRONT_CUT == "runs" else _cut_legs
    ft = cut(front)
    if back is not None:
        cut(back)
    for v in (front, side) + ((back,) if back is not None else ()):
        ys, _ = np.nonzero(v.mask)
        v.top, v.bottom = ys.min(), ys.max() + 1
    print("tail: %d side pixels, %d front pixels" % (tm.sum(), ft.sum()))
    return {"side": tm, "front": ft, "xb": xb}


def _cut_legs(view):
    import make_crew3d as mk
    m = view.mask
    rgb = view.rgb
    if rgb.shape[:2] != m.shape:
        rgb = mk._resize(rgb, m.shape[0] / rgb.shape[0])[:m.shape[0], :m.shape[1]]
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    green = m & (g > r + 0.01) & (g > b + 0.01)
    ys, _ = np.nonzero(m)
    top, bot = ys.min(), ys.max() + 1
    H = bot - top
    cut = np.zeros_like(m)
    for row in range(int(top + 0.55 * H), int(bot - 0.10 * H)):
        gx = np.nonzero(green[row])[0]
        if len(gx) == 0:
            continue
        x0, x1 = gx.min(), gx.max() + 1
        inner = m[row, x0:x1] & ~green[row, x0:x1]
        cut[row, x0:x1] = inner
        if row > top + 0.68 * H:
            cut[row, :x0] = m[row, :x0]
            cut[row, x1:] = m[row, x1:]
    cut = mk._dilate(mk._erode(cut, 1), 1) & m
    view.mask = m & ~cut
    return cut


def _cut_runs(view):
    """Front or back of an armoured Vaurak (legs not one uniform colour): in the lower body a narrow
    run with a leg run on each side of it, at the legs' centre, is the tail hanging between them.
    Where the tail touches a leg (the back view, mostly) nothing is cut: it is painted, not fitted."""
    import make_crew3d as mk
    m = view.mask
    ys, xs = np.nonzero(m)
    top, bot = ys.min(), ys.max() + 1
    H = bot - top
    legs = m[int(bot - 0.35 * H):bot]
    cx = np.nonzero(legs)[1].mean()
    found = []
    for row in range(int(top + 0.5 * H), int(bot - 0.06 * H)):
        rr = mk.runs(m[row])
        for i in range(1, len(rr) - 1):
            a, b = rr[i]
            if b - a < 0.09 * H and a - 0.06 * H <= cx <= b + 0.06 * H:
                found.append((row, a, b))
    cut = np.zeros_like(m)
    if found:
        # the tail is a strip hanging down the middle: cut that strip from just above the first row
        # where it stands free down to its tip, also where it touches a leg or the crotch
        rows = np.array([f[0] for f in found])
        c = np.median([(f[1] + f[2]) / 2 for f in found])
        w = np.median([f[2] - f[1] for f in found]) + 2
        r0, r1 = int(rows.min() - 0.03 * H), int(rows.max()) + 1
        a, b = int(round(c - w / 2)), int(round(c + w / 2)) + 1
        cut[r0:r1, a:b] = m[r0:r1, a:b]
    cut = mk._dilate(mk._erode(cut, 1), 1) & m
    view.mask = m & ~cut
    return cut


def _resample(pts, n):
    seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
    s = np.concatenate([[0], np.cumsum(seg)])
    u = np.linspace(0, s[-1], n)
    return np.stack([np.interp(u, s, pts[:, k]) for k in range(pts.shape[1])], 1), s[-1]


def build_tail(info, front, side, height):
    """Tube vertices, triangles, per-bone weights and the bone joints, in the fitted body's space."""
    ys, xs = np.nonzero(info["side"])
    if len(ys) < 20:
        return None
    y = (xs + 0.5 - side.ox) * side.s
    z = (side.bottom - (ys + 0.5)) * side.s
    yb = (info["xb"] + 0.5 - side.ox) * side.s
    ztop = z.max()
    root = np.array([yb - 0.05 * height / 1.8, ztop - 0.02])
    d = np.hypot(y - root[0], z - root[1])
    nb = 7
    edges = np.quantile(d, np.linspace(0, 1, nb + 1))
    cen, rad = [root], []
    for i in range(nb):
        sel = (d >= edges[i]) & (d <= edges[i + 1])
        if sel.sum() == 0:
            continue
        cen.append(np.array([y[sel].mean(), z[sel].mean()]))
        L = max(edges[i + 1] - edges[i], side.s)
        rad.append(0.5 * sel.sum() * side.s * side.s / L)
    k = np.argmax(d)
    cen.append(np.array([y[k], z[k]]))
    cen = np.array(cen)
    # small smoothing of the centre line, ends kept
    c2 = cen.copy()
    c2[1:-1] = 0.25 * cen[:-2] + 0.5 * cen[1:-1] + 0.25 * cen[2:]
    line, length = _resample(c2, RINGS)
    # lateral swing (x) from the front picture's tail tip
    xt = 0.0
    fy, fx = np.nonzero(info["front"])
    if len(fx) > 5:
        hx = (fx + 0.5 - front.ox) * front.s
        far = np.abs(hx) >= np.quantile(np.abs(hx), 0.8)
        xt = float(np.clip(hx[far].mean(), -0.5, 0.5))
    u = np.linspace(0, 1, RINGS)
    C = np.stack([xt * u ** 1.5, line[:, 0], np.maximum(line[:, 1], 0.02)], 1)
    rb = np.interp(u, np.linspace(1 / (2 * len(rad)), 1 - 1 / (2 * len(rad)), len(rad)), rad)
    rb = np.clip(rb, 0.01, 0.12 * height / 1.8)
    r = rb * np.clip(1.15 - u, 0.12, 1.0) / np.clip(1.15 - u, 0.12, 1.0).max() * 1.1
    r[0] = max(r[0], r[1])
    r = np.minimum(r, np.maximum.accumulate(r[::-1])[::-1])  # never thicker further out
    V, tris = [], []
    for j in range(RINGS):
        a = C[min(j + 1, RINGS - 1)] - C[max(j - 1, 0)]
        T = a / np.linalg.norm(a)
        N = np.cross(T, [1.0, 0, 0])
        N = N / np.linalg.norm(N) if np.linalg.norm(N) > 1e-6 else np.array([0, 0, 1.0])
        B = np.cross(T, N)
        rr = r[j] if j < RINGS - 1 else r[j] * 0.35
        for i in range(RING_SIDES):
            t = 2 * math.pi * i / RING_SIDES
            V.append(C[j] + rr * (math.cos(t) * B + math.sin(t) * N))
    for j in range(RINGS - 1):
        for i in range(RING_SIDES):
            a, b = j * RING_SIDES + i, j * RING_SIDES + (i + 1) % RING_SIDES
            c, e = a + RING_SIDES, b + RING_SIDES
            tris += [(a, b, e), (a, e, c)]
    tip = len(V)
    last = C[-1] - C[-2]
    V.append(C[-1] + last / np.linalg.norm(last) * r[-1] * 1.5)
    base = (RINGS - 1) * RING_SIDES
    for i in range(RING_SIDES):
        tris.append((base + i, base + (i + 1) % RING_SIDES, tip))
    V = np.array(V)
    uv = np.concatenate([np.repeat(u, RING_SIDES), [1.0]])
    names = ["Tail.%02d" % (i + 1) for i in range(N_BONES)]
    W = {}
    cen_b = (np.arange(N_BONES) + 0.5) / N_BONES
    for i, n in enumerate(names):
        W[n] = np.clip(1 - np.abs(uv - cen_b[i]) * N_BONES, 0, 1)
    W[names[-1]] = np.where(uv > cen_b[-1], 1.0, W[names[-1]])
    W["DEF-hips"] = np.clip(1 - uv / cen_b[0], 0, 1)
    W[names[0]] = np.where(uv < cen_b[0], uv / cen_b[0], W[names[0]])
    tot = sum(W.values())
    for n in W:
        W[n] = W[n] / tot
    joints, _ = _resample(C, N_BONES + 1)
    print("tail: %.2f m long, root radius %.3f m, tip swings %.2f m to the side" % (length, r[0], xt))
    return {"V": V, "tris": np.array(tris), "W": W, "joints": joints, "names": names}


def add_tail_mesh(body, T):
    """Join the tube into the body mesh (its vertices come last) with its weights."""
    me = bpy.data.meshes.new("TailTmp")
    me.from_pydata([tuple(map(float, v)) for v in T["V"]], [], [tuple(map(int, t)) for t in T["tris"]])
    ob = bpy.data.objects.new("TailTmp", me)
    bpy.context.scene.collection.objects.link(ob)
    for n, w in T["W"].items():
        g = ob.vertex_groups.new(name=n)
        for i, ww in enumerate(w):
            if ww > 1e-3:
                g.add([i], float(ww), "REPLACE")
    n0 = len(body.data.vertices)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    for p in body.data.polygons:
        p.use_smooth = True
    assert len(body.data.vertices) == n0 + len(T["V"])


def add_tail_bones(rig, T):
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    parent = eb["DEF-hips"]
    J = T["joints"]
    for i, n in enumerate(T["names"]):
        e = eb.new(n)
        e.head, e.tail = Vector(J[i]), Vector(J[i + 1])
        e.roll = 0.0
        e.parent = parent
        e.use_connect = i > 0
        e.use_deform = True
        parent = e
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_sway(rig, T):
    """A side-to-side swing on every tail bone in every clip: whole swings per clip, so loops loop."""
    fps = bpy.context.scene.render.fps / bpy.context.scene.render.fps_base
    axes = []
    for n in T["names"]:
        b = rig.data.bones[n]
        d = (b.tail_local - b.head_local).normalized()
        ax = d.cross(Vector((1, 0, 0)))
        if ax.length < 1e-4:
            ax = Vector((0, 0, 1))
        axes.append(b.matrix_local.to_3x3().inverted() @ ax.normalized())
        rig.pose.bones[n].rotation_mode = "QUATERNION"
    for act in bpy.data.actions:
        f0, f1 = act.frame_range
        dur = max((f1 - f0) / fps, 1e-3)
        cyc = max(1, int(round(dur / SWAY_PERIOD)))
        strip = act.layers[0].strips[0]
        bag = strip.channelbag(act.slots[0], ensure=True)
        frames = np.arange(f0, f1 + 0.5, 1.0)
        for k, n in enumerate(T["names"]):
            path = 'pose.bones["%s"].rotation_quaternion' % n
            qs = [Quaternion(axes[k], math.radians(SWAY_DEG[k]) *
                             math.sin(2 * math.pi * cyc * (f - f0) / max(f1 - f0, 1e-3) - SWAY_LAG * k)) for f in frames]
            for i in range(4):
                fc = bag.fcurves.new(path, index=i, group_name=n)
                fc.keyframe_points.add(len(frames))
                co = np.empty(2 * len(frames))
                co[0::2] = frames
                co[1::2] = [q[i] for q in qs]
                fc.keyframe_points.foreach_set("co", co)
                fc.update()
