"""Give a fitted enemy real parts where the fit only has paint: hands, horns, plates, claws, tail.

    /opt/bl/bin/python -I tools/blender/crew3d/armour_up.py --in assets/models/enemy/vaurak.glb \
        --out assets/models/enemy/vaurak.glb --style raider|heavy|scout|captain

make_crew3d.py warps one mannequin to three pictures, so anything that stands off the body (horns,
shoulder plates, claws) ends up as a picture on the skin, and hands come out as thin hooks. This runs
after it, on its GLB, and:
  1. takes the hooks off and builds clawed hands (three fingers and a thumb), with the finger joints
     put where the new fingers bend, so a grip closes round a handle;
  2. evens out the skin weights at hips, knees and shoulders, at most 4 bones per point;
  3. cuts plates to the body: each one is laid over the skin by measuring (rays to the limb's middle),
     has real thickness and a chamfer, and rides on one bone, so it never bends;
  4. hangs loose parts (hip plates, belt straps) on "Swing." bones, which Fighter3D swings;
  5. rebuilds the tail as a round banded one with a row of spines;
  6. paints the new parts on the free half of a doubled picture: still one material, one draw.
The method (measure, rigid plates, a cuff over the join, swinging parts, count at the end) follows One Drawing
by Kensei (docs/toolkit.md); the shapes and the code are ours. Run it once per model: it stops if the
model has been done already.
"""
import argparse
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
rng = np.random.default_rng(7)

# ---- the painted tiles, right half of the picture: name -> x, y, w, h in pixels of 512 -------------
TILES = {"plate": (0, 0, 256, 256), "scale": (256, 0, 256, 128), "horn": (256, 128, 64, 128), "leather": (320, 128, 64, 128),
         "steel": (384, 128, 128, 128), "tail": (0, 256, 256, 256), "plate2": (256, 256, 256, 256)}
_RAIDER = {"plate": (98, 73, 60), "edge": (168, 146, 128), "skin": (120, 104, 76), "belly": (176, 152, 116), "horn": (206, 184, 152),
           "leather": (74, 54, 42), "steel": (112, 110, 112), "horns": 1.0, "crest": 1.0, "shoulder": 1.0, "arm": 1.0, "knee": 1.0, "straps": True}
STYLES = {                                                          # read off each painting in docs/enemies3d-round8.png; 0 = none
    "raider": _RAIDER,
    "captain": dict(_RAIDER, plate=(118, 84, 58), edge=(206, 170, 124), horns=1.45, crest=1.1, shoulder=1.2),
    "heavy": dict(_RAIDER, plate=(92, 70, 58), horns=0, crest=0.7, shoulder=1.5, arm=1.15, knee=1.2, straps=False),
    "scout": dict(_RAIDER, plate=(74, 71, 70), edge=(140, 138, 134), leather=(58, 52, 46), horns=0, crest=0, shoulder=0, arm=0, knee=0, straps=False),
}


def noise(h, w, cell):
    g = rng.random((max(2, h // cell + 2), max(2, w // cell + 2)))
    return np.asarray(Image.fromarray((g * 255).astype("uint8")).resize((w, h), Image.BICUBIC), float) / 255.0


def paint_tiles(S):
    out = np.zeros((512, 512, 3))

    def put(name, a):
        x, y, w, h = TILES[name]
        out[y:y + h, x:x + w] = np.clip(a, 0, 255)

    for name in ("plate", "plate2"):
        x, y, w, h = TILES[name]
        yy, xx = np.mgrid[0:h, 0:w]
        d = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)).astype(float)
        n1, n2, n3 = noise(h, w, 40), noise(h, w, 9), noise(h, w, 3)
        base = np.array(S["plate"], float)
        a = base * (0.42 + 0.42 * n1 + 0.34 * n2 + 0.14 * n3)[..., None]
        a *= (1.25 - 0.70 * yy / h)[..., None]                                   # light from above, dirt below
        rust = np.clip((n1 * n2 - 0.38) * 5, 0, 1)[..., None]
        a = a * (1 - 0.45 * rust) + np.array((104, 62, 42.0)) * 0.45 * rust
        for _ in range(26):                                                      # scratches
            px, py, ang, ln = rng.random() * w, rng.random() * h, rng.normal(0.9, 0.5), rng.integers(8, 46)
            for t in range(ln):
                i, j = int(py + math.sin(ang) * t), int(px + math.cos(ang) * t)
                if 0 <= i < h and 0 <= j < w:
                    a[i, j] = a[i, j] * 0.45 + np.array(S["edge"]) * 0.5
        worn = np.clip(1 - d / (7 + 7 * n2), 0, 1)[..., None] ** 0.7                 # bare metal on the edge
        a = a * (1 - worn) + np.array(S["edge"], float) * (0.75 + 0.35 * n3)[..., None] * worn
        groove = np.exp(-((d - 24) / 2.4) ** 2)[..., None]
        a *= 1 - 0.75 * groove
        a += 34 * np.exp(-((d - 29) / 2.0) ** 2)[..., None]
        for cx, cy in ((40, 40), (w - 40, 40), (40, h - 40), (w - 40, h - 40)):  # rivets
            r = np.hypot(xx - cx, yy - cy)
            a = np.where((r < 9)[..., None], np.array(S["edge"]) * (0.95 - 0.05 * (yy - cy + 4) / 2)[..., None], a)
            a *= np.where((r >= 9) & (r < 12), 0.5, 1.0)[..., None]
        put(name, a)

    def scales(h, w, sw, sh, dark, light):
        yy, xx = np.mgrid[0:h, 0:w].astype(float)
        row = np.floor(yy / sh)
        u = ((xx + (row % 2) * sw / 2) % sw) / sw - 0.5
        v = (yy % sh) / sh
        r = np.sqrt((u * 1.9) ** 2 + (v * 0.95) ** 2)
        k = np.clip(1.15 - r, 0, 1)
        return np.array(dark, float) + (np.array(light, float) - np.array(dark)) * (k * (0.75 + 0.5 * noise(h, w, 14)))[..., None]

    skin = np.array(S["skin"], float)
    x, y, w, h = TILES["scale"]
    put("scale", scales(h, w, 32, 21, skin * 0.42, skin * 1.05))
    x, y, w, h = TILES["tail"]                                                   # u: 0 = back ... 0.5 = belly ... 1 = back; v: root to tip
    back = scales(h, w, 16, 14, skin * 0.42, skin * 1.2)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    band = (yy % 21.33) / 21.33
    bel = np.array(S["belly"], float) * (0.45 + 0.6 * np.sqrt(np.clip(1 - band, 0, 1)) + 0.12 * noise(h, w, 6))[..., None]
    k = np.clip((np.abs(xx / w - 0.5) - 0.17) / 0.06, 0, 1)[..., None]
    a = bel * (1 - k) + back * k
    put("tail", a * (1.0 - 0.25 * yy / h)[..., None])
    x, y, w, h = TILES["horn"]                                                   # v: base to tip
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    t = (yy / h)[..., None]
    a = np.array(S["horn"], float) * (0.42 + 0.68 * t ** 0.8) * (0.86 + 0.2 * noise(h, w, 5) + 0.09 * np.sin(yy * 0.9))[..., None]
    put("horn", a)
    x, y, w, h = TILES["leather"]
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    a = np.array(S["leather"], float) * (0.75 + 0.35 * noise(h, w, 12) + 0.25 * noise(h, w, 3))[..., None]
    e = np.minimum(xx, w - 1 - xx)
    a = np.where(((np.abs(e - 9) < 1.5) & (yy % 9 < 5))[..., None], np.array((150, 126, 96.0)), a)
    a = np.where((e < 3)[..., None], a * 1.6, a)
    put("leather", a)
    x, y, w, h = TILES["steel"]
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    d = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy))
    a = np.array(S["steel"], float) * (0.6 + 0.35 * noise(h, w, 20) + 0.2 * noise(h, w, 3))[..., None] * (1.15 - 0.4 * yy / h)[..., None]
    a = a * (1 - 0.5 * np.exp(-((d - 16) / 2.5) ** 2))[..., None] + 70 * np.clip(1 - d / 6, 0, 1)[..., None]
    put("steel", a)
    return Image.fromarray(np.clip(out, 0, 255).astype("uint8"))


# ---- a growing mesh of new parts ------------------------------------------------------------------
class Parts:
    def __init__(self):
        self.V, self.F, self.UV, self.W, self.smooth = [], [], [], [], []

    def add(self, verts, faces, uvs, weights, tile, smooth=True):
        """verts Nx3; faces of vertex numbers; uvs: per face corner (u, v) in 0..1 of the tile; weights: one
        {bone: w} for all, or a list with one per vertex"""
        n0 = len(self.V)
        self.V += [tuple(map(float, v)) for v in verts]
        self.W += [weights] * len(verts) if isinstance(weights, dict) else list(weights)
        x, y, w, h = TILES[tile]
        m = 1.5                                                     # keep a pixel and a half off the neighbours
        for f, uv in zip(faces, uvs):
            self.F.append([n0 + i for i in f])
            self.smooth.append(smooth)
            self.UV.append([(0.5 + (x + m + u * (w - 2 * m)) / 1024.0, 1.0 - (y + m + v * (h - 2 * m)) / 512.0) for u, v in uv])

    def tube(self, pts, radii, sides, weights, tile, flat=None, caps=True, urange=(0, 1), vrange=(0, 1), up=(0, 0, 1)):
        """rings round a line of points; radii: number or (across, up) per ring; the last ring closes to a point if its radius is 0"""
        P = np.array(pts, float)
        n = len(P)
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        L /= max(L[-1], 1e-9)
        V, W = [], []
        for i in range(n):
            t = P[min(i + 1, n - 1)] - P[max(i - 1, 0)]
            t /= np.linalg.norm(t)
            s = np.cross(t, np.array(up, float))
            s /= max(np.linalg.norm(s), 1e-9)
            q = np.cross(s, t)
            r = radii[i]
            ra, rb = r if isinstance(r, (tuple, list)) else (r, r)
            for k in range(sides):
                a = 2 * math.pi * k / sides
                c, sn = math.cos(a), math.sin(a)
                if flat:                                             # squarer than round
                    c, sn = math.copysign(abs(c) ** flat, c), math.copysign(abs(sn) ** flat, sn)
                V.append(P[i] + q * rb * c + s * ra * sn)            # k = 0 points up
                W.append(weights[i] if isinstance(weights, list) else weights)
        F, U = [], []
        u = lambda k: urange[0] + (urange[1] - urange[0]) * k / sides
        v = lambda i: vrange[0] + (vrange[1] - vrange[0]) * L[i]
        for i in range(n - 1):
            for k in range(sides):
                k2 = (k + 1) % sides
                F.append([i * sides + k, (i + 1) * sides + k, (i + 1) * sides + k2, i * sides + k2])
                U.append([(u(k), v(i)), (u(k), v(i + 1)), (u(k + 1), v(i + 1)), (u(k + 1), v(i))])
        if caps:
            for i, rev in ((0, False), (n - 1, True)):
                f = [i * sides + k for k in range(sides)]
                F.append(f[::-1] if rev else f)
                U.append([(0.5, v(i))] * sides)
        self.add(V, F, U, W, tile)

    def horn(self, base, tip, r, weights, bend=(0, 0, 0), sides=5, rings=3):
        b, t, k = np.array(base, float), np.array(tip, float), np.array(bend, float)
        s = np.linspace(0, 1, rings + 1)
        pts = [b + (t - b) * x + k * 4 * x * (1 - x) for x in s]
        up = (1, 0, 0) if abs((t - b)[2]) > 0.7 * np.linalg.norm(t - b) else (0, 0, 1)
        self.tube(pts, [r * (1 - x) ** 0.75 + 0.0006 for x in s], sides, weights, "horn", caps=False, up=up)

    def slab(self, G, N, thick, weights, tile="plate", uv=(0, 0, 1, 1)):
        """a plate from a grid of outer points G[i][j] and outward normals: chamfered rim, real thickness, open behind"""
        G, N = np.array(G, float), np.array(N, float)
        a, b = G.shape[:2]
        rim = np.zeros((a, b), bool)
        rim[0], rim[-1], rim[:, 0], rim[:, -1] = True, True, True, True
        T = G.copy()
        T[rim] -= N[rim] * thick * 0.45
        V = [T[i, j] for i in range(a) for j in range(b)]
        idx = lambda i, j: i * b + j
        F, U = [], []
        uvf = lambda i, j: (uv[0] + (uv[2] - uv[0]) * j / (b - 1), uv[1] + (uv[3] - uv[1]) * i / (a - 1))
        for i in range(a - 1):
            for j in range(b - 1):
                F.append([idx(i, j), idx(i + 1, j), idx(i + 1, j + 1), idx(i, j + 1)])
                U.append([uvf(i, j), uvf(i + 1, j), uvf(i + 1, j + 1), uvf(i, j + 1)])
        ring = [(0, j) for j in range(b)] + [(i, b - 1) for i in range(1, a)] + [(a - 1, j) for j in range(b - 2, -1, -1)] + [(i, 0) for i in range(a - 2, 0, -1)]
        n0 = len(V)
        V += [G[i, j] - N[i, j] * thick for i, j in ring]
        m = len(ring)
        for k in range(m):
            k2 = (k + 1) % m
            F.append([idx(*ring[k]), idx(*ring[k2]), n0 + k2, n0 + k])
            U.append([(0.02, 0.5), (0.03, 0.5), (0.03, 0.52), (0.02, 0.52)])
        self.add(V, self._out(V, F, N.reshape(-1, 3).mean(0)), U, weights, tile)

    @staticmethod
    def _out(V, F, n):
        """turn the first face to look along n and all with it"""
        a, b, c = (np.array(V[F[len(F) // 8][k]]) for k in (0, 1, 2))
        return F if np.dot(np.cross(b - a, c - a), n) > 0 or np.linalg.norm(n) < 0.05 else F

    def box(self, c, half, axes, weights, tile="steel", bevel=0.25):
        """a bevelled block: half sizes along the three axes (across, up, out)"""
        X, Y, Z = (np.array(v, float) for v in axes)
        c = np.array(c, float)
        g, n = [], []
        for v in (-1, -1 + bevel, 1 - bevel, 1):
            row, rn = [], []
            for u in (-1, -1 + bevel, 1 - bevel, 1):
                edge = abs(u) == 1 or abs(v) == 1
                row.append(c + X * half[0] * u - Y * half[1] * v + Z * half[2] * (0.45 if edge else 1.0))
                rn.append(Z)
            g.append(row)
            n.append(rn)
        self.slab(g, n, half[2] * 1.4, weights, tile)


# ---- laying plates on a body ----------------------------------------------------------------------
class Skin:
    def __init__(self, V, tris):
        self.b = BVHTree.FromPolygons([tuple(map(float, v)) for v in V], [tuple(map(int, t)) for t in tris])

    def reach(self, mid, d, far=0.42):
        """how far the skin is from the point `mid` in direction d, seen from outside"""
        o = Vector(mid) + Vector(d) * far
        hit = self.b.ray_cast(o, -Vector(d), far)
        return (Vector(hit[0]) - Vector(mid)).length if hit[0] is not None else None


def wrap(skin, axis, frame, s, ang, gap, blur=6, flare=0.0, puff=0.0, cut=None):
    """a grid of points over a limb. axis(s) -> its middle; frame = (zero, side) unit vectors; ang in degrees.
    `cut` narrows the plate row by row (1 = full width), for corners that are cut off. Radii come from the skin and are evened out, never below the skin itself, so a plate is smooth and still clears it."""
    Z, X = (np.array(v, float) for v in frame)
    R = np.full((len(s), len(ang)), np.nan)
    cut = np.interp(np.linspace(0, 1, len(s)), np.linspace(0, 1, len(cut)), cut) if cut else np.ones(len(s))
    mid_a = (ang[0] + ang[-1]) / 2
    A = mid_a + (np.asarray(ang)[None, :] - mid_a) * cut[:, None]
    for i, si in enumerate(s):
        for j in range(len(ang)):
            t = math.radians(A[i, j])
            r = skin.reach(axis(si), Z * math.cos(t) + X * math.sin(t))
            if r is not None:
                R[i, j] = r
    R[np.isnan(R)] = np.nanmedian(R)
    B = R.copy()
    for _ in range(blur):
        P = np.pad(B, 1, mode="edge")
        B = (P[1:-1, 1:-1] * 2 + P[:-2, 1:-1] + P[2:, 1:-1] + P[1:-1, :-2] + P[1:-1, 2:]) / 6
    B += np.maximum(0.0, np.minimum(0.022, (R - B).max(1, keepdims=True))) * 0.6                 # row by row, or one lump lifts the whole plate
    si, aj = np.linspace(0, 1, len(s)), np.linspace(-1, 1, len(ang))
    B = B + gap + flare * si[:, None] ** 2 + puff * (1 - aj[None, :] ** 2)
    G = np.zeros(R.shape + (3,))
    for i, sv in enumerate(s):
        for j in range(len(ang)):
            t = math.radians(A[i, j])
            G[i, j] = np.array(axis(sv)) + (Z * math.cos(t) + X * math.sin(t)) * B[i, j]
    N = np.zeros_like(G)
    du, dv = np.gradient(G, axis=0), np.gradient(G, axis=1)
    N = np.cross(du, dv)
    N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)
    mid = np.array([axis(v) for v in s])[:, None, :]
    if ((G - mid) * N).sum() < 0:
        N = -N
    return G, N


def mirror(P):
    """the same parts on the other side"""
    Q = Parts()
    sw = lambda n: n[:-2] + (".R" if n.endswith(".L") else ".L") if n[-2:] in (".L", ".R") else n
    Q.V = [(-x, y, z) for x, y, z in P.V]
    Q.F = [f[::-1] for f in P.F]
    Q.UV = [u[::-1] for u in P.UV]
    Q.W = [{sw(k): v for k, v in w.items()} for w in P.W]
    Q.smooth = list(P.smooth)
    return Q


# ---- the work -------------------------------------------------------------------------------------
HAND = ("DEF-hand", "DEF-f_", "DEF-thumb")
HAND_AT = np.array((0.921, 0.138, 1.280))                             # the raider's wrist joint: the hand below is drawn round it and moved to each body's own
DIGITS = {"index": (0.040, 0.0165), "middle": (0.083, 0.0175), "pinky": (0.124, 0.0155)}       # finger -> y, thickness
SEG = (0.048, 0.036, 0.026)                                         # lengths of the finger's three parts


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers))
    for o in list(bpy.data.objects):
        if o not in (rig, body):
            bpy.data.objects.remove(o)
    if any(b.name.startswith("Swing.") for b in rig.data.bones):
        sys.exit("%s has its real parts already: rebuild it with build_enemies.py first" % path)
    return rig, body


def move_joints(rig, off):
    """put the finger and thumb joints where the new fingers bend; the bones keep their directions, so every clip still fits"""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    J = {}
    for sd, m in ((".L", 1), (".R", -1)):
        for f in ("index", "middle", "ring", "pinky"):
            y = {"ring": 0.092}.get(f, DIGITS.get(f, (0,))[0])
            at = Vector((m * (1.022 + off[0]), y + off[1], 1.297 + off[2]))
            for k in range(3):
                e = eb["DEF-f_%s.0%d%s" % (f, k + 1, sd)]
                e.use_connect = False
                d = e.tail - e.head
                e.head, e.tail = at, at + d
                J[(f, k, sd)] = (np.array(at), np.array(d.normalized()))
                at = at + d.normalized() * SEG[k]
            J[(f, 3, sd)] = (np.array(at), J[(f, 2, sd)][1])
        at = Vector((m * (0.952 + off[0]), 0.030 + off[1], 1.278 + off[2]))
        for k in range(3):
            e = eb["DEF-thumb.0%d%s" % (k + 1, sd)]
            e.use_connect = False
            d = e.tail - e.head
            e.head, e.tail = at, at + d
            J[("thumb", k, sd)] = (np.array(at), np.array(d.normalized()))
            at = at + d.normalized() * (0.042, 0.036, 0.026)[k]
        J[("thumb", 3, sd)] = (np.array(at), J[("thumb", 2, sd)][1])
    bpy.ops.object.mode_set(mode="OBJECT")
    return J


def add_swing_bones(rig, chains, crown):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    e = eb.new("Mark.crown")                                          # the top of the head without horns: Fighter3D sizes by it
    e.head, e.tail = Vector((0, 0, crown)), Vector((0, 0, crown + 0.05))
    e.parent, e.use_deform = eb["DEF-head"], False
    for name, pts in chains.items():
        par = eb["DEF-hips"]
        for k in range(len(pts) - 1):
            e = eb.new("Swing.%s%s" % (name[:-2] + str(k + 1), name[-2:]))
            e.head, e.tail = Vector(pts[k]), Vector(pts[k + 1])
            e.parent, e.use_connect, e.use_deform = par, k > 0, True
            par = e
    bpy.ops.object.mode_set(mode="OBJECT")


def hand(J, off, sd=".L"):
    P = Parts()
    w = {"DEF-hand" + sd: 1.0}
    c = 0.083
    P.tube(np.array([(0.895, 0.105, 1.318), (0.935, 0.097, 1.306), (0.975, c, 1.300), (1.012, c, 1.297), (1.038, c, 1.292)]) + off,
           [(0.050, 0.036), (0.052, 0.034), (0.064, 0.031), (0.066, 0.029), (0.050, 0.020)], 12, w, "scale", flat=0.8, urange=(0, 1))
    for f, (y, r) in list(DIGITS.items()) + [("thumb", (0, 0.0185))]:
        nm = ("DEF-thumb.0%d%s" if f == "thumb" else "DEF-f_" + f + ".0%d%s")
        b = [nm % (k + 1, sd) for k in range(3)]
        p = [J[(f, k, sd)][0] for k in range(4)]
        d = [J[(f, k, sd)][1] for k in range(3)]
        pts, rad, wt = [p[0] - d[0] * 0.012], [r * 0.95], [{"DEF-hand" + sd: 0.5, b[0]: 0.5}]
        for k in range(3):
            q, e = p[k], p[k + 1]
            if k:
                pts.append(q)
                rad.append(r * (1.06 - 0.1 * k))                       # a knuckle
                wt.append({b[k - 1]: 0.5, b[k]: 0.5})
            for t in ((0.35, 0.7) if k < 2 else (0.5, 0.95)):
                pts.append(q + (e - q) * t)
                rad.append(r * (0.93 - 0.1 * k))
                wt.append({b[k]: 1.0})
        P.tube(pts, rad, 6, wt, "scale", urange=(0, 0.5), vrange=(0, 0.9), up=(0, -1, 0.2))
        in_ = np.array((-0.35, 0, -0.1)) if f != "thumb" else np.array((-0.2, 0.2, -0.3))
        tip = p[3] + d[2] * 0.034 + in_ * 0.022
        P.horn(p[3] - d[2] * 0.008, tip, r * 0.72, {b[2]: 1.0}, bend=-in_ * 0.012)
    return P


def build_vaurak(skin, mids, off, J, S, chains):
    """the left side and the middle; the left side is then mirrored"""
    L, M = hand(J, off), Parts()
    UA, FA, SH, TH, SHN = ({"DEF-upper_arm.L": 1.0}, {"DEF-forearm.L": 1.0}, {"DEF-upper_arm.L": 0.65, "DEF-shoulder.L": 0.35}, {"DEF-thigh.L": 1.0}, {"DEF-shin.L": 1.0})
    up_front = ((0, 0, 1), (0, -1, 0))
    arm, leg = mids
    spike = lambda P, at, tip, r, w, k: P.horn(at, np.array(at) + (np.array(tip) - np.array(at)) * k, r * min(k, 1.25), w) if k > 0 else None
    # shoulder: one big cap and two plates below it, the upper always over the lower
    for x0, x1, gap, a, w, fl, uv, cut_ in ((0.450, 0.560, 0.003, 60, UA, 0.006, "plate2", (1, 0.95, 0.55)), (0.370, 0.485, 0.010, 70, UA, 0.008, "plate2", (1, 0.95, 0.6)),
                                            (0.150, 0.405, 0.016, 88, SH, 0.010, "plate", (0.55, 0.95, 1, 1, 0.62))):
        G, N = wrap(skin, arm, up_front, np.linspace(x0, x1, 6 if x1 - x0 > 0.15 else 4), np.linspace(-a, a, 9), gap, flare=fl, puff=0.014 if w is SH else 0.006, cut=cut_)
        L.slab(G, N, 0.012, w, uv)
        if w is SH:
            for i, j, h, r in ((3, 4, 0.070, 0.021), (3, 2, 0.050, 0.017), (3, 6, 0.050, 0.017), (1, 4, 0.045, 0.016)):
                spike(L, G[i, j] - N[i, j] * 0.008, G[i, j] + N[i, j] * h + np.array((0.012, 0, 0)), r, w, S["shoulder"])
    # forearm: a guard with a row of spikes down its outer edge, and a cuff that hides where the new hand joins
    G, N = wrap(skin, arm, up_front, np.linspace(0.665, 0.905, 6) + off[0], np.linspace(-98, 98, 9), 0.007, flare=0.004, puff=0.006, cut=(0.45, 0.9, 1, 1, 0.85))
    L.slab(G, N, 0.010, FA, "plate")
    for i, h in ((1, 0.050), (2, 0.056), (3, 0.052), (4, 0.044)):
        spike(L, G[i, 4] - N[i, 4] * 0.006, G[i, 4] + N[i, 4] * h + np.array((-0.012, 0, 0)), 0.014, FA, S["arm"])
    a0, a1 = np.array(arm(0.872 + off[0])), np.array((0.937, 0.100, 1.306)) + off
    wide = min(0.063, max(0.050, (skin.reach(a0, (0, -1, 0)) or 0) + 0.004))
    L.tube([a0, a0 * 0.8 + a1 * 0.2, a0 * 0.2 + a1 * 0.8, a1], [(wide * 0.95, wide * 0.85), (wide * 1.05, wide * 0.95), (0.066, 0.055), (0.052, 0.040)], 12, FA, "leather", flat=0.85, caps=False, vrange=(0, 0.5))
    # legs
    front_out = ((0, -1, 0), (1, 0, 0))
    G, N = wrap(skin, leg, front_out, np.linspace(0.345, 0.095, 6), np.linspace(-72, 84, 9), 0.005, puff=0.010, cut=(0.8, 1, 1, 0.9, 0.6))
    L.slab(G, N, 0.011, SHN, "plate")
    G, N = wrap(skin, leg, front_out, np.linspace(0.480, 0.310, 5), np.linspace(-56, 66, 7), 0.013, puff=0.018, cut=(0.5, 1, 1, 0.45))
    L.slab(G, N, 0.014, {"DEF-shin.L": 0.55, "DEF-thigh.L": 0.45}, "plate2")
    spike(L, G[2, 3] - N[2, 3] * 0.006, G[2, 3] + N[2, 3] * 0.05 + np.array((0, 0, 0.012)), 0.018, {"DEF-shin.L": 0.55, "DEF-thigh.L": 0.45}, S["knee"])
    x0, x1, y0 = skin.toes
    for k, r in ((0.2, 0.015), (0.5, 0.017), (0.8, 0.014)):                           # toes
        x = x0 + (x1 - x0) * k
        L.horn((x, y0 + 0.030, 0.020), (x + 0.004, y0 - 0.038, 0.002), r, {"DEF-toe.L": 1.0}, bend=(0, 0, 0.012))
    # hip: three plates like roof tiles on one loose bone
    hip = lambda z: (0.140, 0.040, z)
    HP = {"Swing.Hip1.L": 1.0}
    for z0, z1, gap, a0, a1 in ((0.640, 0.505, 0.008, -50, 60), (0.735, 0.605, 0.016, -58, 68), (0.855, 0.700, 0.022, -64, 76)):
        G, N = wrap(skin, hip, ((1, 0, 0), (0, -1, 0)), np.linspace(z0, z1, 4), np.linspace(a0, a1, 7), gap, flare=0.012, puff=0.008, cut=(0.9, 1, 1, 0.62))
        L.slab(G, N, 0.011, HP, "plate" if z0 > 0.8 else "plate2")
    chains["Hip.L"] = [(0.262, 0.03, 0.845), (0.285, 0.03, 0.53)]
    # belt, buckle, pouches
    HB = {"DEF-hips": 1.0}
    tor = lambda z: (0.0, 0.035, z)
    a = np.linspace(-180, 180, 25)
    G, N = wrap(skin, tor, ((0, -1, 0), (1, 0, 0)), np.array((0.945, 0.92, 0.885)), a, 0.010, blur=3)
    G[:, -1], N[:, -1] = G[:, 0], N[:, 0]
    M.slab(G, N, 0.014, HB, "leather", uv=(0, 0, 1, 1))
    for ang, hw, hh, dp, t in ((0, 0.046, 0.040, 0.018, "steel"), (34, 0.024, 0.032, 0.022, "leather"), (55, 0.024, 0.032, 0.022, "leather"), (-34, 0.024, 0.032, 0.022, "leather"), (-55, 0.024, 0.032, 0.022, "leather")):
        k = np.argmin(abs(a - ang))
        z = N[1, k] * (1, 1, 0)
        z /= np.linalg.norm(z)
        M.box(G[1, k] + z * 0.003, (hw, hh, dp), (np.cross((0, 0, 1), z), (0, 0, 1), z), HB, t)
    # two straps from the belt
    if S["straps"]:
        k = np.argmin(abs(a - 20))
        top = G[2, k] + N[2, k] * 0.006
        pts = [top + np.array((0, -0.004, 0.02 - 0.0)), top + np.array((0.004, -0.014, -0.10)), top + np.array((0.006, -0.018, -0.22))]
        chains["Strap.L"] = pts
        g, n, wt = [], [], []
        for t in np.linspace(0, 1, 7):
            p = pts[0] * (1 - 2 * t) + pts[1] * 2 * t if t < 0.5 else pts[1] * (2 - 2 * t) + pts[2] * (2 * t - 1)
            g.append([p + np.array((dx, 0, 0)) for dx in (-0.024, 0, 0.024)])
            n.append([(0, -1, 0.05)] * 3)
            k2 = float(np.clip((t - 0.38) / 0.24, 0, 1))
            wt.append({kk: v for kk, v in (("Swing.Strap1.L", 1 - k2), ("Swing.Strap2.L", k2)) if v > 0})
        grid = [w for w in wt for _ in range(3)]
        ring = [(0, j) for j in range(3)] + [(i, 2) for i in range(1, 7)] + [(6, 1), (6, 0)] + [(i, 0) for i in range(5, 0, -1)]
        L.slab(g, n, 0.007, grid + [wt[i] for i, _ in ring], "leather")
        L.box(pts[2] + np.array((0, -0.003, 0.012)), (0.027, 0.022, 0.009), ((1, 0, 0), (0, 0, 1), (0, -1, 0)), {"Swing.Strap2.L": 1.0}, "steel")
    # head: brow horns, a crest down the middle, spikes along the jaw
    H = {"DEF-head": 1.0}

    def on_head(d, mid=(0, -0.03, 1.68)):
        d = np.array(d, float) / np.linalg.norm(d)
        return np.array(mid) + d * (skin.reach(mid, d) or 0.1), d
    k = S["horns"]
    if k:
        p, d = on_head((0.62, -0.10, 0.80))
        L.horn(p - d * 0.014, p + np.array((0.050, 0.010, 0.095)) * k, 0.022, H, bend=(0.016 * k, 0, -0.004), sides=6, rings=5)
        p, d = on_head((0.95, 0.25, 0.35))
        L.horn(p - d * 0.010, p + np.array((0.055, 0.030, 0.030)) * min(k, 1.2), 0.015, H, bend=(0.004, 0, -0.006))
        p, d = on_head((0.75, -0.55, -0.35))
        L.horn(p - d * 0.008, p + np.array((0.034, 0.012, -0.016)), 0.010, H)
    for dy, h, r in ((-0.62, 0.030, 0.012), (-0.22, 0.048, 0.015), (0.18, 0.056, 0.017), (0.62, 0.050, 0.016)) if S["crest"] else ():
        p, d = on_head((0, dy, 0.9))
        M.horn(p - d * 0.010, p + (d * h + np.array((0, 0.022, 0))) * S["crest"], r, H)
    return L, M


def tail_parts(rig):
    """a round tail in bands, thickest at the root, on the old tail's own bones"""
    M = Parts()
    B = [rig.data.bones["Tail.0%d" % k] for k in range(1, 5)]
    J = [np.array(b.head_local) for b in B] + [np.array(B[-1].tail_local)]
    J[0] = J[0] + np.array((0, -0.09, 0.055))                         # root it inside the back
    J = np.array(J)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(J, axis=0), axis=1))]
    at = lambda s: np.array([np.interp(s, L, J[:, k]) for k in range(3)])
    n = 11
    pts, rad, wt, raw = [], [], [], []
    for i in range(2 * n + 1):
        s = L[-1] * i / (2 * n)
        q = (at(max(0, s - 0.05)) + at(s) * 2 + at(min(L[-1], s + 0.05))) / 4     # round the corners off
        r = 0.088 * (1 - (s / L[-1]) ** 1.25) + 0.004
        r *= 1.05 if i % 2 == 0 else 0.93                              # bands
        pts.append(q)
        rad.append((r * 0.92, r))
        g = np.array([max(0.0, 1 - abs(s - (L[k] + L[k + 1]) / 2) / ((L[k + 1] - L[k]) * 0.95)) for k in range(4)])
        if s < L[1] * 0.4:
            g = np.array((1.0, 0, 0, 0))
        g /= g.sum()
        w = {"Tail.0%d" % (k + 1): float(v) for k, v in enumerate(g) if v > 0.01}
        hipw = max(0.0, 1 - s / (L[1] * 0.45))
        if hipw > 0:
            w = {k: v * (1 - hipw) for k, v in w.items()}
            w["DEF-hips"] = hipw
        wt.append(w)
    M.tube(pts, rad, 10, wt, "tail", urange=(0, 1))
    for i in range(3, 2 * n - 3, 4):
        t = pts[i + 1] - pts[i - 1]
        t /= np.linalg.norm(t)
        up = np.cross(np.cross(t, (0, 0, 1)), t)
        up /= np.linalg.norm(up)
        r = rad[i][1]
        M.horn(pts[i] + up * (r - 0.006), pts[i] + up * (r + 0.020 + 0.35 * r) + t * 0.022, 0.006 + 0.10 * r, wt[i], sides=5, rings=2)
    return M


def even_weights(body, rounds=8):
    """blend each point's bone weights with its neighbours' where limbs bend, then keep the four strongest"""
    me = body.data
    names = [g.name for g in body.vertex_groups]
    W = np.zeros((len(me.vertices), len(names)))
    for v in me.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    co = np.array([v.co for v in me.vertices])
    _, same = np.unique(co.round(5), axis=0, return_inverse=True)            # seams split points: treat them as one
    same = same.ravel()
    n = same.max() + 1
    w = np.zeros((n, len(names)))
    w[same] = W
    e = np.unique(np.sort(same[np.array([ed.vertices[:] for ed in me.edges])], axis=1), axis=0)
    e = e[e[:, 0] != e[:, 1]]
    fixed = np.array([names.index(k) for k in names if k in ("DEF-head",)])
    keep = w[:, fixed].max(1) > 0.6
    for _ in range(rounds):
        s, c = np.zeros_like(w), np.zeros(n)
        for a, b in ((0, 1), (1, 0)):
            np.add.at(s, e[:, a], w[e[:, b]])
            np.add.at(c, e[:, a], 1)
        new = 0.4 * w + 0.6 * s / np.maximum(c, 1)[:, None]
        w = np.where(keep[:, None], w, new)
    low = np.sort(w, axis=1)[:, -4][:, None]
    w = np.where(w >= low, w, 0)
    w[w < 0.01] = 0
    w /= w.sum(1, keepdims=True)
    for g in body.vertex_groups:
        g.remove(range(len(me.vertices)))
    for i, v in enumerate(same):
        for k in np.nonzero(w[v])[0]:
            body.vertex_groups[int(k)].add([i], float(w[v, k]), "REPLACE")


def cut(body, wrist):
    """the old hands and tail go; returns what is left"""
    import bmesh
    names = [g.name for g in body.vertex_groups]
    top = [names[max(v.groups, key=lambda q: q.weight).group] for v in body.data.vertices]
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    kill = [v for v in bm.verts if top[v.index].startswith("Tail") or (top[v.index].startswith(HAND) and abs(v.co.x) > wrist)]
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    return len(kill)


def join(body, P, name):
    me = bpy.data.meshes.new(name)
    me.from_pydata(P.V, [], P.F)
    uv = me.uv_layers.new(name=body.data.uv_layers[0].name)
    for p, u in zip(me.polygons, P.UV):
        for li, c in zip(p.loop_indices, u):
            uv.data[li].uv = c
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(38))
    me.materials.append(body.data.materials[0])
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    import bmesh
    bm = bmesh.new()                                                       # faces outward, triangles
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for i, w in enumerate(P.W):
        for b, v in w.items():
            (ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)).add([i], float(v), "REPLACE")
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--style", default="raider", choices=sorted(STYLES))
    a = ap.parse_args()
    S = STYLES[a.style]
    rig, body = load(a.src)
    off = np.array(rig.data.bones["DEF-hand.L"].head_local) - HAND_AT
    cut(body, 0.93 + off[0])
    even_weights(body)
    V = np.array([v.co for v in body.data.vertices])
    body.data.calc_loop_triangles()
    skin = Skin(V, [t.vertices[:] for t in body.data.loop_triangles])
    names = [g.name for g in body.vertex_groups]
    top = np.array([names[max(v.groups, key=lambda q: q.weight).group] for v in body.data.vertices])

    def middle(bones, ax, at, reach=0.03):
        """the middle line of a limb, measured slice by slice"""
        P = V[np.isin(top, bones)]
        c = []
        for t in at:
            q = P[np.abs(P[:, ax] - t) < reach]
            c.append((q.min(0) + q.max(0)) / 2)
        c = np.array(c)
        return lambda t: tuple(t if k == ax else float(np.interp(t, at, c[:, k])) for k in range(3))

    mids = (middle(["DEF-upper_arm.L", "DEF-forearm.L"], 0, np.linspace(0.36, 0.88, 8)), middle(["DEF-thigh.L", "DEF-shin.L"], 2, np.linspace(0.10, 0.55, 8)))
    F = V[(V[:, 0] > 0.05) & (V[:, 2] < 0.045)]
    F = F[F[:, 1] < F[:, 1].min() + 0.05]
    skin.toes = (F[:, 0].min(), F[:, 0].max(), F[:, 1].min())
    J = move_joints(rig, off)
    chains = {}
    L, M = build_vaurak(skin, mids, off, J, S, chains)
    R = mirror(L)
    T = tail_parts(rig) if "Tail.01" in rig.data.bones else None
    for n in [n for n in chains if n.endswith(".L")]:
        chains[n[:-2] + ".R"] = [np.array(p) * (-1, 1, 1) for p in chains[n]]
    add_swing_bones(rig, chains, float(V[:, 2].max()))
    img = next(i for i in bpy.data.images if i.size[0] > 0)
    tmp = tempfile.mkdtemp(prefix="armour_")
    w, h = img.size
    px = np.array(img.pixels[:]).reshape(h, w, 4)[::-1, :, :3]
    old = Image.fromarray((np.clip(px, 0, 1) * 255 + 0.5).astype("uint8"))
    big = Image.new("RGB", (1024, 512))
    big.paste(old.resize((512, 512), Image.LANCZOS) if old.size != (512, 512) else old, (0, 0))
    big.paste(paint_tiles(S), (512, 0))
    big.save(os.path.join(tmp, "albedo.png"))
    for p in body.data.uv_layers[0].data:
        p.uv[0] *= 0.5
    for P, n in ((L, "PartsL"), (R, "PartsR"), (M, "PartsM"), (T, "PartsT")):
        if P:
            join(body, P, n)
    sys.path.insert(0, HERE)
    import make_crew3d
    import slim_glb
    for md in [m for m in body.modifiers if m.type != "ARMATURE"]:
        body.modifiers.remove(md)
    make_crew3d.make_material(body, os.path.join(tmp, "albedo.png"))
    bpy.data.images[-1].name = "albedo"
    for i in bpy.data.images:
        if i.filepath.endswith("albedo.png"):
            i.name = "albedo"
    make_crew3d.export(rig, body, a.out)
    slim_glb.slim(a.out)
    body.data.calc_loop_triangles()
    print("wrote %s  %.2f MB  %d triangles  %d bones" % (a.out, os.path.getsize(a.out) / 1e6, len(body.data.loop_triangles), len(rig.data.bones)))


if __name__ == "__main__":
    main()
