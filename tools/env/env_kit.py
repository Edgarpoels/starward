# Project Starward: the 3D environment kit (ship decks and space dungeons, the "Rain Hollow in space" look).
# Every piece is built from code on the game's 2 m grid and saved per style in assets/env/<style>/kit.glb
# (one node per piece). Materials are named slots only (floor, wall, trim, dark, glow, bulb, cone, wood,
# cable, hazard); src/render/EnvMaterials.gd gives them textures in Godot.
#
# Run:  /opt/bl/bin/python -I tools/env/env_kit.py [--style mine,brig] [--report]
#
# Conventions, in Godot axes (Blender x, y, z -> Godot x, z, -y):
#   * TILE = 2 m. A floor/gantry piece covers one tile, centred on the origin, its walking surface at y = 0.
#   * Edge pieces (wall, wall_b, wall_broken, wall_sill, doorway, drop_lip) run along X from -1 to +1,
#     centred on the tile edge (z = 0). Walls are two-sided and WALL_T thick, WALL_H tall.
#   * wall_corner / pillar stand on a point (a tile corner / a tile centre).
#   * Wall-mounted pieces (lamp, pipe_run, cable_bundle) have the wall face at z = 0 and stick out to +Z.
#   * drop_lip: the floor is on +Z, the drop on -Z.  beam / lamp_hang hang down from y = 0.
#   * door: one sliding leaf (two make a door), centred on x = 0, bottom at y = 0.
# Every hard edge is chamfered so it catches the lamps; UVs are a box projection at one texture tile
# per 2 m everywhere (pieces line up across the grid); vertex colour carries baked AO (ray-cast
# against the piece and the floor) and a grime gradient at the foot of walls.

import bpy  # noqa: E402  (bpy first: it brings bmesh and mathutils with it)
import bmesh, math, os, random, sys
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "env")
TILE = 2.0
WALL_H = 2.5
WALL_T = 0.3
CORE = 0.2              # wall core thickness; panels stand proud of it
SILL_H = 0.32
DOOR_W = 1.24           # clear opening of a doorway
DOOR_H = 2.12
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]

STYLES = ["mine", "brig", "derelict", "station", "temple",
          "terran", "vaurak", "krellid", "sylvari", "aethel", "oort", "pyre"]
PIECES = ["floor", "floor_grate", "wall", "wall_b", "wall_corner", "doorway", "door", "wall_broken",
          "wall_sill", "pillar", "beam", "pipe_run", "cable_bundle", "gantry", "drop_lip", "lamp", "lamp_hang"]
GROUNDED = {"floor", "floor_grate", "wall", "wall_b", "wall_corner", "doorway", "door", "wall_broken",
            "wall_sill", "pillar"}
TRI_BUDGET = 2000

# preview colours only (Godot replaces every material by slot name)
SLOT_COL = {"floor": (0.25, 0.26, 0.28), "wall": (0.3, 0.31, 0.33), "trim": (0.2, 0.2, 0.22),
            "dark": (0.03, 0.03, 0.035), "glow": (0.3, 0.8, 1.0), "bulb": (1.0, 0.85, 0.6),
            "cone": (1.0, 0.8, 0.5), "wood": (0.3, 0.2, 0.12), "cable": (0.05, 0.05, 0.05),
            "hazard": (0.8, 0.6, 0.1)}

def slot(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.diffuse_color = (*SLOT_COL[name], 1.0)
        m.use_nodes = True
        p = m.node_tree.nodes.get("Principled BSDF")
        if p:
            p.inputs["Base Color"].default_value = (*SLOT_COL[name], 1.0)
            if name in ("glow", "bulb", "cone"):
                p.inputs["Emission Color"].default_value = (*SLOT_COL[name], 1.0)
                p.inputs["Emission Strength"].default_value = 2.0
    return m

# --- geometry helpers -----------------------------------------------------------------------------
def T(x=0, y=0, z=0, rx=0, ry=0, rz=0, s=1.0):
    return (Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, "Z")
            @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rx), 4, "X")
            @ Matrix.Scale(s, 4))

class Piece:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def add(self, pb, m, M=None, smooth=False):
        if M is not None:
            bmesh.ops.transform(pb, matrix=M, verts=pb.verts)
            if M.to_3x3().determinant() < 0:
                bmesh.ops.reverse_faces(pb, faces=pb.faces)
        mi = self._mi(m)
        vmap = {}
        for v in pb.verts:
            vmap[v] = self.bm.verts.new(v.co)
        for f in pb.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = mi
            nf.smooth = smooth
        pb.free()

    def tris(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)

def bevel_edges(pb, edges, off, seg=1):
    if off > 0 and edges:
        bmesh.ops.bevel(pb, geom=list(edges), offset=off, segments=seg, profile=0.5, affect="EDGES",
                        clamp_overlap=True)

def box(P, m, sx, sy, sz, M, bev=0.02, seg=1):
    pb = bmesh.new()
    bmesh.ops.create_cube(pb, size=1.0)
    bmesh.ops.scale(pb, vec=(sx, sy, sz), verts=pb.verts)
    bevel_edges(pb, pb.edges, min(bev, min(sx, sy, sz) * 0.4), seg)
    P.add(pb, m, M)

def cyl(P, m, r, h, M, seg=8, r2=None, cap=True, smooth=True):
    """along local Z, base at z = 0"""
    pb = bmesh.new()
    bmesh.ops.create_cone(pb, cap_ends=cap, cap_tris=False, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=h)
    bmesh.ops.translate(pb, vec=(0, 0, h * 0.5), verts=pb.verts)
    P.add(pb, m, M, smooth)

def sphere(P, m, r, M, seg=8, smooth=True):
    pb = bmesh.new()
    bmesh.ops.create_uvsphere(pb, u_segments=seg, v_segments=max(3, seg // 2), radius=r)
    P.add(pb, m, M, smooth)

def tube(P, m, pts, r, seg=6, smooth=True, caps=True):
    """a tube along a polyline of Vectors"""
    pb = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        a = pts[max(0, i - 1)]
        b = pts[min(len(pts) - 1, i + 1)]
        d = (b - a).normalized()
        up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        s1 = d.cross(up).normalized()
        s2 = d.cross(s1).normalized()
        rr = r(i / max(1, len(pts) - 1)) if callable(r) else r
        rings.append([pb.verts.new(p + (s1 * math.cos(2 * math.pi * k / seg) + s2 * math.sin(2 * math.pi * k / seg)) * rr)
                      for k in range(seg)])
    for i in range(len(rings) - 1):
        A, B = rings[i], rings[i + 1]
        for k in range(seg):
            pb.faces.new((A[k], A[(k + 1) % seg], B[(k + 1) % seg], B[k]))
    if caps:
        pb.faces.new(list(reversed(rings[0])))
        pb.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(pb, faces=pb.faces)
    P.add(pb, m, None, smooth)

# --- 2D cells (polygons in a W x H rectangle, x right, y up) ---------------------------------------
def area2(poly):
    return sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1]
               for i in range(len(poly))) * 0.5

def ccw(poly):
    return poly if area2(poly) > 0 else list(reversed(poly))

def clip_half(poly, nx, ny, c):
    """keep the part with nx*x + ny*y <= c"""
    out = []
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        da = nx * a[0] + ny * a[1] - c
        db = nx * b[0] + ny * b[1] - c
        if da <= 0:
            out.append(a)
        if (da < 0) != (db < 0) and abs(da - db) > 1e-12:
            t = da / (da - db)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out

def clip_rect(poly, x0, y0, x1, y1):
    for nx, ny, c in ((-1, 0, -x0), (1, 0, x1), (0, -1, -y0), (0, 1, y1)):
        poly = clip_half(poly, nx, ny, c)
        if len(poly) < 3:
            return []
    return poly

def inset(poly, g):
    """shrink a convex CCW polygon by g on every edge"""
    if g <= 0:
        return poly
    out = poly
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        ex, ey = b[0] - a[0], b[1] - a[1]
        L = math.hypot(ex, ey)
        if L < 1e-9:
            continue
        nx, ny = ey / L, -ex / L        # outward normal of a CCW edge
        out = clip_half(out, nx, ny, nx * a[0] + ny * a[1] - g)
        if len(out) < 3:
            return []
    return out

def centroid(poly):
    return (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))

def voronoi(seeds, W, H, px=True, py=True):
    """periodic Voronoi cells of the seeds, clipped to the rectangle"""
    others = []
    for sx in ((-W, 0, W) if px else (0,)):
        for sy in ((-H, 0, H) if py else (0,)):
            for s in seeds:
                others.append((s[0] + sx, s[1] + sy))
    cells = []
    for s in seeds:
        poly = [(-W, -H), (2 * W, -H), (2 * W, 2 * H), (-W, 2 * H)]
        for o in others:
            if o == s:
                continue
            nx, ny = o[0] - s[0], o[1] - s[1]
            c = (o[0] ** 2 + o[1] ** 2 - s[0] ** 2 - s[1] ** 2) * 0.5
            poly = clip_half(poly, nx, ny, c)
            if len(poly) < 3:
                break
        # a periodic cell may cross the rectangle: keep every wrapped piece of it
        for sx in ((-W, 0, W) if px else (0,)):
            for sy in ((-H, 0, H) if py else (0,)):
                q = clip_rect([(p[0] + sx, p[1] + sy) for p in poly], 0, 0, W, H)
                if len(q) >= 3 and abs(area2(q)) > 1e-4:
                    cells.append(ccw(q))
    return cells

def rects(W, H, nx, ny, y0=0.0, y1=None):
    y1 = H if y1 is None else y1
    out = []
    for i in range(nx):
        for j in range(ny):
            out.append([(W * i / nx, y0 + (y1 - y0) * j / ny), (W * (i + 1) / nx, y0 + (y1 - y0) * j / ny),
                        (W * (i + 1) / nx, y0 + (y1 - y0) * (j + 1) / ny), (W * i / nx, y0 + (y1 - y0) * (j + 1) / ny)])
    return out

def bricks(W, y0, y1, rows, widths, rng):
    out = []
    h = (y1 - y0) / rows
    for j in range(rows):
        x = -rng.uniform(0, max(widths)) if j % 2 else 0.0
        while x < W:
            w = rng.choice(widths)
            p = clip_rect([(x, y0 + j * h), (x + w, y0 + j * h), (x + w, y0 + (j + 1) * h), (x, y0 + (j + 1) * h)], 0, y0, W, y1)
            if p:
                out.append(ccw(p))
            x += w
    return out

def lattice(W, H, nx, ny, jitter=0.0, rng=None):
    """offset-row lattice (hexagons when fed to voronoi); ny even keeps it periodic"""
    pts = []
    for j in range(ny):
        for i in range(nx):
            x = (i + 0.5 * (j % 2) + 0.25) * W / nx
            y = (j + 0.5) * H / ny
            if jitter and rng:
                x += rng.uniform(-jitter, jitter)
                y += rng.uniform(-jitter, jitter)
            pts.append((x % W, y % H))
    return pts

def diamonds(W, y0, y1, nx, ny):
    out = []
    dx = W / nx
    dy = (y1 - y0) / ny
    for j in range(-1, ny + 2):
        for i in range(-1, nx + 1):
            cx = (i + 0.5 * (j % 2)) * dx
            cy = y0 + j * dy
            p = [(cx, cy - dy), (cx + dx * 0.5, cy), (cx, cy + dy), (cx - dx * 0.5, cy)]
            q = clip_rect(p, 0, y0, W, y1)
            if len(q) >= 3 and abs(area2(q)) > 1e-4:
                out.append(ccw(q))
    return out

def triangles(W, y0, y1, nx, ny):
    out = []
    dx = W / nx
    dy = (y1 - y0) / ny
    for j in range(ny):
        off = 0.5 * dx * (j % 2)
        for i in range(-1, nx + 1):
            a = (i * dx + off, y0 + j * dy)
            b = ((i + 1) * dx + off, y0 + j * dy)
            c = ((i + 0.5) * dx + off, y0 + (j + 1) * dy)
            d = ((i + 1.5) * dx + off, y0 + (j + 1) * dy)
            for p in ([a, b, c], [b, d, c]):
                q = clip_rect(p, 0, y0, W, y1)
                if len(q) >= 3 and abs(area2(q)) > 1e-4:
                    out.append(ccw(q))
    return out

def patches(W, y0, y1, n, rng):
    out = rects(W, y1 - y0, 2, 2, y0, y1)
    for k in range(n):
        w = rng.uniform(0.3, 0.9)
        h = rng.uniform(0.25, 0.7)
        x = rng.uniform(0, W - w)
        y = rng.uniform(y0, y1 - h)
        out.append([(x, y), (x + w, y), (x + w, y + h), (x, y + h)])
    return out

def slab(poly, z0, z1, bev=0.0, tilt=(0.0, 0.0), poke=0.0, bottom=False):
    """extrude a CCW polygon from z0 up to z1; tilt leans the top, poke raises its centre"""
    pb = bmesh.new()
    c = centroid(poly)
    bot = [pb.verts.new((p[0], p[1], z0)) for p in poly]
    top = [pb.verts.new((p[0], p[1], z1 + tilt[0] * (p[0] - c[0]) + tilt[1] * (p[1] - c[1]))) for p in poly]
    n = len(poly)
    for i in range(n):
        j = (i + 1) % n
        pb.faces.new((bot[i], bot[j], top[j], top[i]))
    tf = pb.faces.new(top)
    if bottom:
        pb.faces.new(list(reversed(bot)))
    rim = list(tf.edges)
    if poke > 0:
        r = bmesh.ops.poke(pb, faces=[tf])
        for v in r["verts"]:
            v.co.z += poke
    if bev > 0:
        # never more than a third of the cell's smallest extent or of its height
        ext = min(max(p[0] for p in poly) - min(p[0] for p in poly), max(p[1] for p in poly) - min(p[1] for p in poly))
        bevel_edges(pb, rim, min(bev, ext * 0.3, (z1 - z0) * 0.8))
    return pb

# a wall face: u along the wall (0..2 -> x -1..1), v up, w out of the face
def face_M(side, d0):
    """side +1: the +Y face (Godot -Z), side -1: the -Y face"""
    return Matrix(((1, 0, 0, -1.0), (0, 0, side, side * d0), (0, 1, 0, 0), (0, 0, 0, 1)))

# --- style recipes -----------------------------------------------------------------------------------
# cells(rng, W, y0, y1) -> [(poly, depth, bevel, tilt, poke)]
def cells_for(style, rng, W, y0, y1, kind="wall"):
    out = []
    H = y1 - y0
    if style in ("station", "terran"):
        nx, ny = (2, 3) if style == "station" else (1, 2)
        for p in rects(W, H, nx, ny, y0, y1):
            out.append((p, 0.05, 0.035 if style == "terran" else 0.02, (0, 0), 0.0))
    elif style == "brig":
        for p in rects(W, H, 2, 2, y0, y1):
            out.append((p, 0.06, 0.012, (0, 0), 0.0))
    elif style == "derelict":
        for p in rects(W, H, 2, 3, y0, y1):
            out.append((p, rng.uniform(0.025, 0.07), 0.015, (rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05)), 0.0))
    elif style == "mine":
        seeds = [(rng.uniform(0, W), rng.uniform(y0, y1)) for k in range(int(4 * W * H / 2.0) + 3)]
        for p in voronoi([(s[0], s[1] - y0) for s in seeds], W, H, True, kind == "floor"):
            p = [(q[0], q[1] + y0) for q in p]
            out.append((p, rng.uniform(0.05, 0.14) if kind == "wall" else rng.uniform(0.03, 0.05), 0.03,
                        (rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06)), rng.uniform(0.02, 0.06) if kind == "wall" else 0.01))
    elif style == "temple":
        rows = max(1, round(H / 0.42))
        for p in bricks(W, y0, y1, rows, (0.66, 1.0, 0.5), rng):
            out.append((p, rng.uniform(0.04, 0.07), 0.025, (0, 0), 0.0))
    elif style == "vaurak":
        for p in diamonds(W, y0, y1, 4, max(2, round(H / 0.32))):
            out.append((p, 0.02, 0.012, (0.0, -0.22), 0.0))   # the lower point of every scale stands proud
    elif style == "krellid":
        ny = max(2, 2 * round(H / 0.56))
        for p in voronoi([(s[0], s[1]) for s in lattice(W, H, 5, ny)], W, H, True, kind == "floor"):
            p = [(q[0], q[1] + y0) for q in p]
            out.append((p, 0.03, 0.0, (0, 0), 0.05))
    elif style == "sylvari":
        if kind == "floor":     # long root planks with soft round tops
            y = 0.0
            while y < H - 0.05:
                h = min(rng.uniform(0.24, 0.4), H - y)
                out.append(([(0, y0 + y), (W, y0 + y), (W, y0 + y + h), (0, y0 + y + h)], rng.uniform(0.04, 0.06), 0.045, (0, 0), 0.0))
                y += h
        # walls: roots are built as tubes (see sylvari_roots)
    elif style == "aethel":
        for p in triangles(W, y0, y1, 4, max(2, round(H / 0.45))):
            out.append((p, 0.03, 0.0, (0, 0), 0.035))
    elif style == "oort":
        for p in patches(W, y0, y1, 4, rng):
            out.append((ccw(p), rng.uniform(0.02, 0.08), 0.015, (0, 0), 0.0))
    elif style == "pyre":
        seeds = [(rng.uniform(0, W), rng.uniform(0, H)) for k in range(int(3.2 * W * H / 2.0) + 3)]
        for p in voronoi(seeds, W, H, True, kind == "floor"):
            p = [(q[0], q[1] + y0) for q in p]
            out.append((p, rng.uniform(0.06, 0.1), 0.02, (rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04)), 0.0))
    return out

GAP = {"station": 0.03, "terran": 0.04, "brig": 0.02, "derelict": 0.035, "mine": 0.03, "temple": 0.025,
       "vaurak": 0.03, "krellid": 0.025, "sylvari": 0.02, "aethel": 0.025, "oort": 0.0, "pyre": 0.045}
# what shows in the gaps between panels: the dark core, or lava (pyre)
GAP_MAT = {"pyre": "glow"}
ROUND = {"sylvari", "krellid"}

def rivets(P, pts, m="trim", r=0.018):
    for M in pts:
        cyl(P, m, r, 0.012, M, seg=6, r2=r * 0.7, smooth=False)

def cells_clipped(style, rng, u0, u1, y0, y1):
    """the style's cells for a whole 2 m wall, inset and cut to u0..u1 (jambs, door leaves)"""
    out = []
    for (poly, depth, bev, tilt, poke) in cells_for(style, rng, TILE, y0, y1):
        q = inset(ccw(poly), GAP.get(style, 0.03) * 0.5)
        if len(q) >= 3:
            q = clip_rect(q, u0, y0, u1, y1)
            if len(q) >= 3 and abs(area2(q)) > 2e-3:
                out.append((ccw(q), depth, bev, tilt, poke))
    return out

def wall_cells(P, style, rng, y0, y1, d0=CORE / 2, sides=(1, -1), keep=None, drop=0.0):
    """panel cells on both faces of a wall core; keep(poly) may reject cells (broken walls);
    drop is the chance a cell is missing (derelict)"""
    placed = []
    for side in sides:
        for (poly, depth, bev, tilt, poke) in cells_for(style, rng, TILE, y0, y1):
            q = inset(ccw(poly), GAP.get(style, 0.03) * 0.5)
            if len(q) < 3 or (keep and not keep(q)):
                continue
            if drop and rng.random() < drop:
                placed.append((side, q))
                continue
            P.add(slab(q, 0.0, depth, bev, tilt, poke), "wall", face_M(side, d0))
    return placed

def sylvari_roots(P, rng, y0, y1, d0, sides=(1, -1), n=5, x0=-1.0, x1=1.0):
    for side in sides:
        for k in range(n):
            x = x0 + (k + 0.5) * (x1 - x0) / n + rng.uniform(-0.08, 0.08)
            r = rng.uniform(0.07, 0.11)
            amp = rng.uniform(0.04, 0.1)
            ph = rng.uniform(0, 6.28)
            pts = []
            for i in range(8):
                t = i / 7
                z = y0 - 0.05 + (y1 - y0 + 0.1) * t
                pts.append(Vector((x + amp * math.sin(ph + t * 5.0), side * (d0 + r * 0.7), z)))
            tube(P, "wall", pts, lambda t, r=r: r * (1.25 - 0.35 * t), seg=6)
        # a crossing root
        z = rng.uniform(y0 + 0.4, y1 - 0.4)
        pts = [Vector((x0 + (x1 - x0) * i / 7, side * (d0 + 0.13), z + 0.08 * math.sin(i * 1.3))) for i in range(8)]
        tube(P, "wall", pts, 0.06, seg=6)

# --- the pieces --------------------------------------------------------------------------------------
def p_floor(P, st, rng):
    # the bed below the cells (seen in the gaps): dark grime
    box(P, "dark", TILE, TILE, 0.04, T(0, 0, -0.08), 0.0)
    depth = 0.0
    for (poly, d, bev, tilt, poke) in cells_for(st, rng, TILE, 0.0, TILE, "floor"):
        q = inset(ccw(poly), GAP.get(st, 0.03) * 0.5)
        if len(q) < 3:
            continue
        q = [(x - 1.0, y - 1.0) for (x, y) in q]
        tilt = (tilt[0] * 0.3, tilt[1] * 0.3)               # walkable: buckled, not ramps
        top = -rng.uniform(0.0, 0.02) if st == "derelict" else 0.0     # buckled plates sit a little low
        P.add(slab(q, -0.06, top, bev, tilt, poke * 0.3), "floor")
    if st in ("brig", "station", "terran", "derelict", "oort"):
        # bolts at the plate corners
        pts = []
        for x in (-0.9, -0.1, 0.1, 0.9):
            for y in (-0.9, -0.1, 0.1, 0.9):
                pts.append(T(x, y, 0.0))
        rivets(P, pts if st == "brig" else pts[::3], "trim", 0.02)

def p_floor_grate(P, st, rng):
    # frame round the tile, a grate of bars, and a real recess below with pipes in it
    fw = 0.16
    for (sx, sy, x, y) in ((TILE, fw, 0, -1 + fw / 2), (TILE, fw, 0, 1 - fw / 2), (fw, TILE - 2 * fw, -1 + fw / 2, 0), (fw, TILE - 2 * fw, 1 - fw / 2, 0)):
        box(P, "trim", sx, sy, 0.1, T(x, y, -0.05), 0.02)
    inner = TILE - 2 * fw
    if st in ("sylvari",):
        for k in range(7):          # a lattice of woven roots over the pit
            y = -inner / 2 + (k + 0.5) * inner / 7
            tube(P, "wall", [Vector((-1 + fw * 0.5, y, -0.04)), Vector((0, y + 0.03, -0.03)), Vector((1 - fw * 0.5, y, -0.04))], 0.035, seg=5)
    elif st in ("krellid", "aethel", "vaurak", "pyre"):
        # a shaped grate: diagonal (vaurak), hex (krellid), triangles (aethel), basalt bars (pyre)
        # bars at an angle, cut to the opening so nothing pokes out of the tile
        ang = math.radians({"vaurak": 35, "krellid": 0, "aethel": 60, "pyre": 0}[st])
        d = (math.cos(ang), math.sin(ang))
        nrm = (-d[1], d[0])
        h = inner / 2
        sp = inner / 9
        for k in range(-14, 15):
            c = k * sp
            w = 0.018
            strip = [(nrm[0] * (c - w) - d[0] * 3, nrm[1] * (c - w) - d[1] * 3), (nrm[0] * (c - w) + d[0] * 3, nrm[1] * (c - w) + d[1] * 3),
                     (nrm[0] * (c + w) + d[0] * 3, nrm[1] * (c + w) + d[1] * 3), (nrm[0] * (c + w) - d[0] * 3, nrm[1] * (c + w) - d[1] * 3)]
            q = clip_rect(ccw(strip), -h, -h, h, h)
            if len(q) >= 3 and abs(area2(q)) > 1e-3:
                P.add(slab(ccw(q), -0.07, 0.0, 0.006), "trim")
        box(P, "trim", inner, 0.05, 0.07, T(0, 0, -0.035), 0.008)
    else:
        n = 12
        for k in range(n):
            y = -inner / 2 + (k + 0.5) * inner / n
            box(P, "trim", inner, 0.03, 0.06, T(0, y, -0.03), 0.006)
        for x in (-inner / 4, inner / 4):
            box(P, "trim", 0.04, inner, 0.05, T(x, 0, -0.065), 0.006)
    # the pit: walls and a pan 0.5 m down, pipes running through
    for (sx, sy, x, y) in ((inner, 0.02, 0, -inner / 2), (inner, 0.02, 0, inner / 2)):
        box(P, "dark", sx, sy, 0.45, T(x, y, -0.33), 0.0)
    box(P, "dark", inner, inner, 0.02, T(0, 0, -0.55), 0.0)
    for k, y in enumerate((-0.35, 0.05, 0.4)):
        cyl(P, "trim", 0.07 - 0.015 * k, TILE, T(-1, y, -0.45 + 0.03 * k, ry=90), seg=8)
    if st in ("station", "terran", "aethel", "krellid", "pyre"):
        box(P, "glow", inner * 0.9, 0.05, 0.02, T(0, -0.6, -0.53), 0.0)   # a light strip deep in the pit

def wall_frame(P, st, rng, h=WALL_H, x0=-1.0, x1=1.0, cap=True):
    """core, foot and cap of a wall section between x0 and x1"""
    L = x1 - x0
    cx = (x0 + x1) / 2
    box(P, GAP_MAT.get(st, "dark") if st != "sylvari" else "wall", L, CORE, h, T(cx, 0, h / 2), 0.0)
    foot = 0.26
    if st == "mine":
        box(P, "wall", L, WALL_T + 0.04, foot, T(cx, 0, foot / 2), 0.04)
    elif st == "sylvari":
        box(P, "wall", L, WALL_T + 0.06, foot, T(cx, 0, foot / 2), 0.08, 2)
    else:
        box(P, "trim", L, WALL_T + 0.02, foot, T(cx, 0, foot / 2), 0.025)
        if st in ("terran", "station"):
            box(P, "hazard", L, WALL_T + 0.024, 0.06, T(cx, 0, foot - 0.05), 0.005)
    if not cap:
        return
    ch = 0.14
    if st == "mine":           # a rusty iron beam on top
        box(P, "trim", L, WALL_T + 0.06, 0.04, T(cx, 0, h - 0.02), 0.01)
        box(P, "trim", L, 0.05, ch, T(cx, 0, h - ch / 2), 0.01)
        box(P, "trim", L, WALL_T + 0.06, 0.04, T(cx, 0, h - ch), 0.01)
    elif st == "vaurak":       # an angular cap with spurs
        box(P, "trim", L, WALL_T + 0.08, ch, T(cx, 0, h - ch / 2), 0.03)
        for k in range(2):
            x = x0 + (k + 0.5) * L / 2
            pb = bmesh.new()
            bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=True, segments=4, radius1=0.12, radius2=0.0, depth=0.32)
            P.add(pb, "trim", T(x, 0, h + 0.1, rz=45))
    elif st in ROUND:
        cyl(P, "wall" if st == "sylvari" else "trim", (WALL_T + 0.06) / 2, L, T(x0, 0, h - 0.06, ry=90), seg=8)
    elif st == "aethel":
        box(P, "trim", L, WALL_T + 0.04, ch * 0.7, T(cx, 0, h - ch * 0.35), 0.03)
        if rng.random() < 0.5:
            return
        pb = bmesh.new()
        bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=True, segments=3, radius1=0.09, radius2=0.0, depth=0.4)
        P.add(pb, "glow", T(x0 + L * rng.uniform(0.3, 0.7), 0, h + 0.15, rx=rng.uniform(-10, 10)))
    elif st == "pyre":
        for k in range(4):
            box(P, "wall", L / 4 + 0.02, WALL_T + 0.04, rng.uniform(0.08, 0.2), T(x0 + (k + 0.5) * L / 4, 0, h - 0.04, ry=rng.uniform(-5, 5)), 0.03)
    elif st == "temple":
        box(P, "wall", L, WALL_T + 0.1, 0.1, T(cx, 0, h - 0.05), 0.03)
        box(P, "wall", L, WALL_T + 0.04, 0.08, T(cx, 0, h - 0.14), 0.02)
    else:
        box(P, "trim", L, WALL_T + 0.04, ch, T(cx, 0, h - ch / 2), 0.03)

def wall_extras(P, st, rng, variant):
    if st == "brig":
        # heavy straps and rows of rivets
        for z in (0.95, 1.75):
            for side in (1, -1):
                box(P, "trim", TILE, 0.025, 0.09, T(0, side * (CORE / 2 + 0.075), z), 0.008)
                rivets(P, [T(-0.9 + 0.2 * k, side * (CORE / 2 + 0.088), z, rx=-side * 90) for k in range(10)], "trim", 0.016)
        if variant == "b":          # a barred window
            box(P, "dark", 0.8, CORE + 0.16, 0.5, T(0, 0, 1.5), 0.0)
            for k in range(5):
                cyl(P, "trim", 0.018, 0.5, T(-0.32 + 0.16 * k, 0, 1.25), seg=6)
    elif st == "mine":
        for x in ((-0.85, 0.85) if variant == "b" else (-0.85,)):
            for side in (1, -1):
                box(P, "wood", 0.18, 0.16, WALL_H - 0.1, T(x, side * (CORE / 2 + 0.12), (WALL_H - 0.1) / 2, ry=rng.uniform(-1.5, 1.5)), 0.02)
        if variant == "b":
            for side in (1, -1):
                box(P, "wood", 1.9, 0.12, 0.16, T(0, side * (CORE / 2 + 0.2), WALL_H - 0.3), 0.02)
    elif st == "station":
        if variant == "b":
            for side in (1, -1):
                box(P, "trim", 0.7, 0.06, 0.48, T(0.3, side * (CORE / 2 + 0.06), 1.45), 0.015)
                box(P, "glow", 0.6, 0.01, 0.38, T(0.3, side * (CORE / 2 + 0.09), 1.45), 0.0)
        for side in (1, -1):
            box(P, "glow", TILE, 0.012, 0.03, T(0, side * (CORE / 2 + 0.052), 2.08), 0.0)
    elif st == "terran":
        for side in (1, -1):
            for x in (-0.7, 0.7):
                box(P, "trim", 0.05, 0.1, 0.05, T(x, side * (CORE / 2 + 0.1), 1.0), 0.01)
            cyl(P, "trim", 0.025, TILE, T(-1, side * (CORE / 2 + 0.14), 1.0, ry=90), seg=8)
            if variant == "b":
                box(P, "glow", 0.5, 0.01, 0.1, T(-0.4, side * (CORE / 2 + 0.06), 1.6), 0.0)
    elif st == "derelict" and variant == "b":
        for side in (1, -1):
            for k in range(3):
                cyl(P, "trim", 0.05 - 0.01 * k, TILE, T(-1, side * (CORE / 2 + 0.03), 0.7 + 0.35 * k, ry=90), seg=8)
    elif st == "oort":
        for side in (1, -1):
            for k, z in enumerate((0.55, 1.9)):
                cyl(P, "trim", 0.06, TILE, T(-1, side * (CORE / 2 + 0.12), z, ry=90), seg=8)
                for x in (-0.6, 0.5):
                    box(P, "trim", 0.06, 0.12, 0.16, T(x, side * (CORE / 2 + 0.08), z), 0.01)
            if variant == "b":
                box(P, "glow", 0.12, 0.01, 0.4, T(0.75, side * (CORE / 2 + 0.09), 1.2), 0.0)
    elif st == "temple" and variant == "b":
        for side in (1, -1):    # a glyph niche
            box(P, "dark", 0.5, 0.05, 0.8, T(0, side * (CORE / 2 + 0.03), 1.3), 0.0)
            box(P, "glow", 0.06, 0.01, 0.5, T(0, side * (CORE / 2 + 0.06), 1.3), 0.0)
    elif st == "krellid" and variant == "b":
        for side in (1, -1):
            sphere(P, "glow", 0.11, T(0.3, side * (CORE / 2 + 0.1), 1.4, s=1.0), seg=8)
    elif st == "vaurak" and variant == "b":
        for side in (1, -1):
            box(P, "glow", 0.04, 0.01, 1.4, T(-0.5, side * (CORE / 2 + 0.06), 1.2, ry=12), 0.0)
    elif st == "aethel" and variant == "b":
        for side in (1, -1):
            pb = bmesh.new()
            bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=True, segments=6, radius1=0.1, radius2=0.0, depth=0.3)
            P.add(pb, "glow", T(0.4, side * (CORE / 2 + 0.1), 1.3, rx=-side * 90))
    elif st == "sylvari" and variant == "b":
        for side in (1, -1):
            sphere(P, "glow", 0.08, T(-0.3, side * (CORE / 2 + 0.16), 1.6), seg=8)
            sphere(P, "glow", 0.06, T(0.2, side * (CORE / 2 + 0.16), 1.2), seg=8)
    elif st == "pyre" and variant == "b":
        for side in (1, -1):
            box(P, "dark", 0.6, 0.06, 0.4, T(0, side * (CORE / 2 + 0.03), 1.3), 0.0)
            box(P, "glow", 0.5, 0.01, 0.06, T(0, side * (CORE / 2 + 0.07), 1.15), 0.0)

def p_wall(P, st, rng, variant="a"):
    wall_frame(P, st, rng)
    if st == "sylvari":
        sylvari_roots(P, rng, 0.2, WALL_H - 0.1, CORE / 2)
    else:
        drop = 0.18 if st == "derelict" and variant == "b" else 0.0
        wall_cells(P, st, rng, 0.28, WALL_H - 0.16, drop=drop)
    wall_extras(P, st, rng, variant)

def p_wall_b(P, st, rng):
    p_wall(P, st, rng, "b")

def p_wall_sill(P, st, rng):
    # the low version the cutaway leaves: foot, a strip of panel and a cap
    wall_frame(P, st, rng, SILL_H, cap=False)
    if st == "mine" or st == "temple" or st == "pyre" or st == "sylvari":
        box(P, "wall", TILE, WALL_T + 0.05, 0.08, T(0, 0, SILL_H - 0.02), 0.03)
    else:
        box(P, "trim", TILE, WALL_T + 0.04, 0.06, T(0, 0, SILL_H - 0.01), 0.02)

def p_wall_corner(P, st, rng):
    s = WALL_T + 0.12
    h = WALL_H + 0.06
    if st in ROUND:
        cyl(P, "wall" if st == "sylvari" else "trim", s * 0.6, h, T(), seg=10)
    elif st == "mine":
        box(P, "wood", s * 0.9, s * 0.9, h, T(0, 0, h / 2), 0.03)
    elif st in ("temple", "pyre"):
        box(P, "wall", s, s, h, T(0, 0, h / 2), 0.04)
        box(P, "wall", s + 0.08, s + 0.08, 0.3, T(0, 0, 0.15), 0.03)
    elif st == "vaurak":
        box(P, "trim", s, s, h, T(0, 0, h / 2, rz=45), 0.03)
        pb = bmesh.new()
        bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=True, segments=4, radius1=s * 0.7, radius2=0.0, depth=0.45)
        P.add(pb, "trim", T(0, 0, h + 0.22, rz=45))
    elif st == "aethel":
        cyl(P, "trim", s * 0.6, h, T(), seg=6, smooth=False)
        cyl(P, "glow", s * 0.4, 0.4, T(0, 0, h), seg=6, r2=0.0, smooth=False)
    else:
        box(P, "trim", s, s, h, T(0, 0, h / 2), 0.04)
        box(P, "trim", s + 0.06, s + 0.06, 0.3, T(0, 0, 0.15), 0.03)
        if st == "brig":
            rivets(P, [T(sx * (s / 2 + 0.03), 0, z, ry=sx * 90) for sx in (1, -1) for z in (0.6, 1.2, 1.8)], "trim", 0.02)

def p_doorway(P, st, rng):
    jw = (TILE - DOOR_W) / 2
    for sx in (-1, 1):
        x0, x1 = (-1.0, -1.0 + jw) if sx < 0 else (1.0 - jw, 1.0)
        wall_frame(P, st, rng, WALL_H, x0, x1)
    # lintel over the opening
    lh = WALL_H - DOOR_H
    box(P, GAP_MAT.get(st, "dark") if st != "sylvari" else "wall", DOOR_W, CORE, lh, T(0, 0, DOOR_H + lh / 2), 0.0)
    if st == "sylvari":
        pts = [Vector((-DOOR_W / 2 - 0.05, 0, 0.0)), Vector((-DOOR_W / 2 - 0.02, 0, 1.4)), Vector((-0.3, 0, DOOR_H + 0.05)),
               Vector((0.3, 0, DOOR_H + 0.05)), Vector((DOOR_W / 2 + 0.02, 0, 1.4)), Vector((DOOR_W / 2 + 0.05, 0, 0.0))]
        tube(P, "wall", pts, 0.16, seg=8)
    else:
        # a chunky frame round the opening, proud of the wall on both sides
        fw = 0.14
        fd = WALL_T + 0.12
        m = "wall" if st in ("temple", "pyre", "mine") else "trim"
        if st == "mine":
            m = "wood"
        box(P, m, fw, fd, DOOR_H + fw, T(-DOOR_W / 2 - fw / 2, 0, (DOOR_H + fw) / 2), 0.03)
        box(P, m, fw, fd, DOOR_H + fw, T(DOOR_W / 2 + fw / 2, 0, (DOOR_H + fw) / 2), 0.03)
        box(P, m, DOOR_W + 2 * fw, fd, fw, T(0, 0, DOOR_H + fw / 2), 0.03)
        if st in ("station", "terran", "oort", "derelict", "brig"):
            for side in (1, -1):
                box(P, "hazard", DOOR_W, 0.01, 0.06, T(0, side * fd / 2, DOOR_H + fw * 0.5), 0.0)
        if st == "vaurak":
            pb = bmesh.new()
            bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=True, segments=4, radius1=0.2, radius2=0.0, depth=0.35)
            P.add(pb, "trim", T(0, 0, DOOR_H + 0.3, rz=45))
    for side in (1, -1):        # a status light over the door
        box(P, "glow", 0.24, 0.01, 0.05, T(0, side * (WALL_T / 2 + 0.07), DOOR_H + 0.24), 0.0)
    for sx in (-1, 1):          # the panels on the jambs: the wall's own pattern, cut to the jamb
        if st == "sylvari":
            sylvari_roots(P, rng, 0.2, WALL_H - 0.1, CORE / 2, n=1, x0=-1.0 if sx < 0 else 1.0 - jw, x1=-1.0 + jw if sx < 0 else 1.0)
            continue
        u0 = 0.0 if sx < 0 else TILE - jw
        for side in (1, -1):
            for (q, depth, bev, tilt, poke) in cells_clipped(st, rng, u0, u0 + jw, 0.28, WALL_H - 0.16):
                P.add(slab(q, 0.0, depth, bev, tilt, poke), "wall", face_M(side, CORE / 2))
    # floor sill across the threshold
    box(P, "trim" if st != "mine" else "wood", DOOR_W, WALL_T + 0.1, 0.03, T(0, 0, 0.015), 0.01)

def p_door(P, st, rng):
    w, h, t = DOOR_W / 2 + 0.02, DOOR_H - 0.02, 0.08
    if st == "brig":        # a barred gate leaf
        box(P, "trim", w, t, 0.08, T(0, 0, 0.04), 0.01)
        box(P, "trim", w, t, 0.08, T(0, 0, h - 0.04), 0.01)
        box(P, "trim", w, t, 0.06, T(0, 0, h * 0.5), 0.01)
        for k in range(5):
            cyl(P, "trim", 0.022, h, T(-w / 2 + 0.06 + k * (w - 0.12) / 4, 0, 0), seg=6)
        return
    if st == "mine":        # timber planks with iron bands
        for k in range(4):
            box(P, "wood", w / 4 - 0.01, t, h, T(-w / 2 + (k + 0.5) * w / 4, 0, h / 2), 0.012)
        for z in (0.35, h - 0.35):
            box(P, "trim", w, t + 0.02, 0.07, T(0, 0, z), 0.008)
        return
    if st == "sylvari":
        cyl(P, "wall", w / 2, h, T(0, 0, 0, s=1.0), seg=8, r2=w * 0.42)
        return
    box(P, "trim", w, t, h, T(0, 0, h / 2), 0.02)
    for side in (1, -1):
        for (q, depth, bev, tilt, poke) in cells_clipped(st, rng, 1.0 - w / 2 + 0.05, 1.0 + w / 2 - 0.05, 0.12, h - 0.12):
            P.add(slab(q, 0.0, min(depth, 0.03), bev * 0.6, tilt, poke * 0.5), "wall", face_M(side, t / 2))
        box(P, "glow", 0.03, 0.01, h * 0.5, T(w / 2 - 0.05, side * (t / 2 + 0.01), h * 0.5), 0.0)

def p_wall_broken(P, st, rng):
    # a wall torn down to a jagged line, rubble at its foot, bent rods sticking out
    xs = [-1.0 + 2.0 * k / 8 for k in range(9)]
    ys = [rng.uniform(0.6, 1.7) for k in xs]
    ys[0] = rng.uniform(1.4, 1.9)

    def top_at(x):
        i = min(7, int((x + 1.0) / 0.25))
        t = ((x + 1.0) - i * 0.25) / 0.25
        return ys[i] * (1 - t) + ys[i + 1] * t
    outline = [(-1.0, 0.0), (1.0, 0.0)] + [(x, y) for x, y in zip(reversed(xs), reversed(ys))]
    pb = bmesh.new()
    vs0 = [pb.verts.new((x, -CORE / 2, y)) for (x, y) in outline]
    vs1 = [pb.verts.new((x, CORE / 2, y)) for (x, y) in outline]
    n = len(outline)
    pb.faces.new(vs0)
    pb.faces.new(list(reversed(vs1)))
    for i in range(n):
        j = (i + 1) % n
        pb.faces.new((vs0[i], vs1[i], vs1[j], vs0[j]))
    bmesh.ops.recalc_face_normals(pb, faces=pb.faces)
    P.add(pb, "dark" if st != "sylvari" else "wall")
    foot = 0.26
    box(P, "trim" if st not in ("mine", "temple", "pyre", "sylvari") else "wall", 2.0, WALL_T + 0.02, foot, T(0, 0, foot / 2), 0.025)
    if st == "sylvari":
        sylvari_roots(P, rng, 0.2, 0.9, CORE / 2, n=4)
    else:
        def keep(q):
            return all(p[1] < top_at(p[0] - 1.0) - 0.02 for p in q)
        wall_cells(P, st, rng, 0.28, WALL_H - 0.16, keep=keep)
    for k in range(9):          # rubble: chunks of the wall on both sides
        side = rng.choice((1, -1))
        s = rng.uniform(0.12, 0.3)
        box(P, rng.choice(("wall", "trim")), s, s * rng.uniform(0.6, 1.2), s * rng.uniform(0.4, 0.8),
            T(rng.uniform(-0.9, 0.9), side * rng.uniform(0.25, 0.75), s * 0.2, rx=rng.uniform(-25, 25), ry=rng.uniform(-25, 25), rz=rng.uniform(0, 90)), 0.02)
    if st not in ("temple", "sylvari"):
        for k in range(4):      # bent rods
            x = rng.uniform(-0.8, 0.8)
            z = top_at(x)
            tube(P, "trim", [Vector((x, 0, z - 0.2)), Vector((x, 0, z + 0.1)), Vector((x + rng.uniform(-0.15, 0.15), rng.uniform(-0.2, 0.2), z + 0.3))], 0.015, seg=5, smooth=True)

def p_pillar(P, st, rng):
    h = WALL_H
    if st == "mine":            # a timber prop with braces on a rusty plate
        box(P, "trim", 0.5, 0.5, 0.04, T(0, 0, 0.02), 0.01)
        box(P, "wood", 0.26, 0.26, h, T(0, 0, h / 2), 0.03)
        box(P, "wood", 1.0, 0.24, 0.2, T(0, 0, h - 0.1), 0.03)
        for sx in (1, -1):
            box(P, "wood", 0.1, 0.12, 0.7, T(sx * 0.24, 0, h - 0.42, ry=sx * 40), 0.02)
        return
    if st == "temple":
        box(P, "wall", 0.66, 0.66, 0.24, T(0, 0, 0.12), 0.04)
        cyl(P, "wall", 0.24, h - 0.5, T(0, 0, 0.24), seg=8, smooth=False)
        box(P, "wall", 0.62, 0.62, 0.26, T(0, 0, h - 0.13), 0.04)
        return
    if st == "sylvari":
        for k in range(5):
            a = 2 * math.pi * k / 5
            pts = [Vector((0.16 * math.cos(a + t * 2.2), 0.16 * math.sin(a + t * 2.2), t * h)) for t in [i / 7 for i in range(8)]]
            pts[0] = Vector((0.32 * math.cos(a), 0.32 * math.sin(a), -0.02))
            tube(P, "wall", pts, lambda t: 0.1 * (1.3 - 0.4 * t), seg=6)
        return
    if st == "krellid":
        cyl(P, "wall", 0.26, h, T(), seg=6, r2=0.2, smooth=False)
        for k in range(4):
            sphere(P, "wall", rng.uniform(0.1, 0.16), T(rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0.3, h - 0.2)), seg=8)
        sphere(P, "glow", 0.09, T(0.22, 0, 1.5), seg=8)
        return
    if st == "aethel":
        cyl(P, "trim", 0.3, 0.2, T(), seg=6, smooth=False)
        cyl(P, "wall", 0.2, h - 0.6, T(0, 0, 0.2), seg=6, r2=0.16, smooth=False)
        cyl(P, "glow", 0.16, 0.5, T(0, 0, h - 0.4), seg=6, r2=0.0, smooth=False)
        return
    if st == "pyre":
        cyl(P, "wall", 0.3, h - 0.1, T(), seg=6, smooth=False)
        cyl(P, "wall", 0.3, 0.2, T(0, 0, h - 0.1, rx=8), seg=6, smooth=False)
        box(P, "glow", 0.02, 0.5, 1.2, T(0.0, 0.0, 1.0, rz=30), 0.0)
        return
    if st == "vaurak":
        box(P, "trim", 0.44, 0.44, h, T(0, 0, h / 2, rz=45), 0.03)
        for z in (0.6, 1.3, 2.0):
            pb = bmesh.new()
            bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=True, segments=4, radius1=0.36, radius2=0.2, depth=0.18)
            P.add(pb, "trim", T(0, 0, z, rz=45))
        return
    # plated pillars (station, terran, brig, derelict, oort)
    box(P, "trim", 0.6, 0.6, 0.25, T(0, 0, 0.125), 0.03)
    box(P, "dark", 0.4, 0.4, h - 0.5, T(0, 0, h / 2), 0.0)
    for k in range(4):
        rz = 90 * k
        M = T(0, 0, 0, rz=rz)
        tl = rng.uniform(-0.04, 0.04) if st == "derelict" else 0.0
        P.add(slab(ccw([(0, 0.27), (0.36, 0.27), (0.36, h - 0.27), (0, h - 0.27)]), 0.0, 0.04, 0.012, (tl, 0), 0.0), "wall",
              M @ Matrix(((1, 0, 0, -0.18), (0, 0, 1, 0.2), (0, 1, 0, 0), (0, 0, 0, 1))))
    box(P, "trim", 0.6, 0.6, 0.25, T(0, 0, h - 0.125), 0.03)
    if st == "brig":
        rivets(P, [T(sx * 0.31, sy * 0.2, z, ry=sx * 90) for sx in (1, -1) for sy in (1, -1) for z in (0.12, h - 0.12)], "trim", 0.02)
    if st in ("station", "terran"):
        box(P, "glow", 0.42, 0.42, 0.03, T(0, 0, h - 0.3), 0.0)

def p_beam(P, st, rng):
    if st == "mine":
        box(P, "wood", TILE, 0.24, 0.26, T(0, 0, -0.13), 0.03)
        return
    if st in ("temple", "pyre"):
        box(P, "wall", TILE, 0.3, 0.3, T(0, 0, -0.15), 0.04)
        return
    if st == "sylvari":
        tube(P, "wall", [Vector((-1.0, 0, -0.15)), Vector((-0.3, 0.04, -0.2)), Vector((0.3, -0.04, -0.2)), Vector((1.0, 0, -0.15))], 0.12, seg=6)
        return
    if st == "krellid":
        cyl(P, "wall", 0.12, TILE, T(-1, 0, -0.14, ry=90), seg=6, smooth=False)
        return
    # an I-beam
    box(P, "trim", TILE, 0.24, 0.035, T(0, 0, -0.0175), 0.008)
    box(P, "trim", TILE, 0.04, 0.24, T(0, 0, -0.155), 0.008)
    box(P, "trim", TILE, 0.24, 0.035, T(0, 0, -0.2925), 0.008)
    if st == "brig":
        rivets(P, [T(-0.9 + 0.3 * k, sy * 0.08, -0.3, rx=180) for k in range(7) for sy in (1, -1)], "trim", 0.014)
    if st == "vaurak":
        for x in (-0.5, 0.5):
            pb = bmesh.new()
            bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=True, segments=4, radius1=0.1, radius2=0.0, depth=0.25)
            P.add(pb, "trim", T(x, 0, -0.42, rx=180, rz=45))

def p_pipe_run(P, st, rng):
    rs = (0.07, 0.05, 0.035)
    ys = (-0.12, -0.27, -0.38)
    zs = (0.08, 0.12, 0.26)
    for r, y, z in zip(rs, ys, zs):
        cyl(P, "trim" if st != "sylvari" else "wall", r, TILE, T(-1, y, z, ry=90), seg=8)
        cyl(P, "trim", r * 1.35, 0.05, T(-1, y, z, ry=90), seg=8)       # a flange where runs join
    for x in (-0.55, 0.55):     # brackets back to the wall
        box(P, "trim", 0.05, 0.44, 0.04, T(x, -0.22, 0.02), 0.008)
        box(P, "trim", 0.05, 0.04, 0.34, T(x, -0.02, 0.17), 0.008)
    if st in ("derelict", "mine", "oort"):
        box(P, "dark", 0.3, 0.16, 0.2, T(0.2, -0.12, 0.08), 0.02)        # a valve box, stained
        cyl(P, "hazard", 0.06, 0.04, T(0.2, -0.22, 0.2, rx=90), seg=8)

def p_cable_bundle(P, st, rng):
    for k in range(4):
        sag = rng.uniform(0.12, 0.3)
        y = -0.05 - 0.035 * k
        z0 = 0.04 * k
        pts = [Vector((-1 + 2 * i / 9, y + rng.uniform(-0.01, 0.01), z0 - sag * (1 - (2 * i / 9 - 1) ** 2))) for i in range(10)]
        tube(P, "cable", pts, rng.uniform(0.014, 0.024), seg=5, caps=False)
    for x in (-0.98, 0.98):
        box(P, "trim", 0.06, 0.2, 0.18, T(x, -0.08, 0.05), 0.01)

def p_gantry(P, st, rng):
    w = 1.4
    hw = w / 2
    deck_m = "wood" if st == "mine" else "trim"
    # stringers (channels) along both sides
    for sy in (1, -1):
        box(P, "trim", TILE, 0.08, 0.3, T(0, sy * (hw - 0.04), -0.15), 0.012)
        box(P, "trim", TILE, 0.16, 0.03, T(0, sy * (hw - 0.08), -0.285), 0.006)
    # the deck: planks (mine) or a grating
    if st == "mine":
        for k in range(8):
            box(P, "wood", 0.23, w - 0.12, 0.05, T(-1 + (k + 0.5) * 0.25, 0, -0.025, rz=rng.uniform(-2, 2)), 0.012)
    else:
        for k in range(20):
            box(P, "trim", 0.025, w - 0.16, 0.05, T(-1 + (k + 0.5) * 0.1, 0, -0.025), 0.004)
        for y in (-hw / 2, 0, hw / 2):
            box(P, "trim", TILE, 0.025, 0.05, T(0, y, -0.035), 0.004)
    # cross members and a truss under it
    for x in (-0.98, 0.0):
        box(P, "trim", 0.08, w, 0.08, T(x, 0, -0.26), 0.01)
        for sy in (1, -1):
            tube(P, "trim", [Vector((x, sy * (hw - 0.05), -0.3)), Vector((x + 0.5, 0, -0.75))], 0.025, seg=5, smooth=False)
    box(P, "trim", TILE, 0.08, 0.08, T(0, 0, -0.75), 0.012)
    # railings: posts at x = -1 and 0 (a chain of spans supplies the next post), two rails
    for sy in (1, -1):
        for x in (-0.96, 0.02):
            if st in ROUND:
                cyl(P, "trim", 0.03, 1.05, T(x, sy * (hw - 0.04), 0.0), seg=6)
            else:
                box(P, "trim", 0.05, 0.05, 1.05, T(x, sy * (hw - 0.04), 0.525), 0.01)
        for z in (0.55, 1.02):
            cyl(P, "trim" if st != "mine" else "wood", 0.025, TILE, T(-1, sy * (hw - 0.04), z, ry=90), seg=6)
        box(P, "hazard", TILE, 0.012, 0.1, T(0, sy * (hw + 0.002), -0.08), 0.0)    # kick plate edge stripe

def p_drop_lip(P, st, rng):
    # the edge where floor ends over a drop (drop on +Y = Godot -Z): an edge beam with a hazard stripe,
    # torn plates (or rock) going 2.5 m down, a broken pipe and dangling cables
    if st in ("mine", "temple", "pyre", "sylvari"):
        box(P, "wall", TILE, 0.3, 0.2, T(0, -0.05, -0.1), 0.04)
        for k in range(7):
            x = -1 + (k + 0.5) * TILE / 7 + rng.uniform(-0.05, 0.05)
            d = rng.uniform(1.2, 2.6)
            s = rng.uniform(0.32, 0.5)
            P.add(slab(ccw([(-s / 2, 0), (s / 2, 0), (s * 0.4, -d), (-s * 0.35, -d * 0.95)]), 0.0, rng.uniform(0.12, 0.3), 0.04, (0, 0), 0.05 if st == "mine" else 0.0),
                  "wall", Matrix(((1, 0, 0, x), (0, 0, 1, rng.uniform(-0.05, 0.05)), (0, 1, 0, -0.15), (0, 0, 0, 1))))
        if st == "pyre":
            box(P, "glow", TILE, 0.02, 0.03, T(0, 0.12, -1.0), 0.0)
        return
    box(P, "trim", TILE, 0.22, 0.26, T(0, -0.04, -0.13), 0.02)
    box(P, "hazard", TILE, 0.16, 0.012, T(0, -0.06, 0.006), 0.0)
    for k in range(5):
        x = -1 + (k + 0.5) * TILE / 5 + rng.uniform(-0.04, 0.04)
        d = rng.uniform(1.0, 2.6)
        w = TILE / 5 - 0.03
        tilt = rng.uniform(-6, 6)
        P.add(slab(ccw([(-w / 2, 0), (w / 2, 0), (w / 2, -d + rng.uniform(0, 0.3)), (-w / 2, -d)]), 0.0, 0.04, 0.01, (0, 0), 0.0),
              "wall", T(x, 0.06, -0.26, rx=0, ry=0, rz=0) @ Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1))) @ T(0, 0, 0, rz=tilt))
    for k in range(2):
        x = rng.uniform(-0.8, 0.8)
        cyl(P, "trim", 0.05, rng.uniform(0.6, 1.4), T(x, 0.1, -0.3, rx=180 + rng.uniform(-15, 15)), seg=8)
    for k in range(3):
        x = rng.uniform(-0.9, 0.9)
        L = rng.uniform(0.6, 1.6)
        pts = [Vector((x + 0.03 * math.sin(i), 0.12 + 0.02 * i, -0.2 - L * i / 5)) for i in range(6)]
        tube(P, "cable", pts, 0.015, seg=5, caps=True)

LAMP_SHAPE = {"mine": "cage", "brig": "cage", "derelict": "cage", "station": "dome", "terran": "dome",
              "temple": "crystal", "vaurak": "dome", "krellid": "pod", "sylvari": "pod", "aethel": "crystal",
              "oort": "cage", "pyre": "cage"}

def lamp_head(P, st, at, down=True):
    shape = LAMP_SHAPE[st]
    x, y, z = at
    if shape == "cage":
        cyl(P, "trim", 0.11, 0.06, T(x, y, z + 0.07), seg=8, smooth=False)
        for k in range(4):
            a = 2 * math.pi * k / 4 + 0.4
            tube(P, "trim", [Vector((x + 0.1 * math.cos(a), y + 0.1 * math.sin(a), z + 0.08)),
                             Vector((x + 0.12 * math.cos(a), y + 0.12 * math.sin(a), z - 0.06)),
                             Vector((x + 0.03 * math.cos(a), y + 0.03 * math.sin(a), z - 0.16))], 0.008, seg=4, smooth=False)
        sphere(P, "bulb", 0.065, T(x, y, z - 0.03), seg=8)
    elif shape == "dome":
        cyl(P, "trim", 0.2, 0.12, T(x, y, z), seg=10, r2=0.07, smooth=True)
        cyl(P, "bulb", 0.17, 0.02, T(x, y, z - 0.015), seg=10, smooth=False)
    elif shape == "crystal":
        cyl(P, "trim", 0.08, 0.06, T(x, y, z + 0.05), seg=6, smooth=False)
        pb = bmesh.new()
        bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=True, segments=6, radius1=0.07, radius2=0.0, depth=0.3)
        P.add(pb, "bulb", T(x, y, z - 0.1, rx=180))
    else:
        sphere(P, "bulb", 0.1, T(x, y, z - 0.04, s=1.0), seg=8)
        cyl(P, "wall" if st == "sylvari" else "trim", 0.12, 0.08, T(x, y, z + 0.02), seg=8, r2=0.04)

def light_cone(P, apex, length, radius, seg=12):
    """an open cone of light under a lamp (additive, unlit in Godot); UV v runs 0 at the bulb to 1 at the rim"""
    pb = bmesh.new()
    a = pb.verts.new(apex)
    ring = [pb.verts.new(Vector(apex) + Vector((radius * math.cos(2 * math.pi * k / seg), radius * math.sin(2 * math.pi * k / seg), -length))) for k in range(seg)]
    mid = [pb.verts.new(Vector(apex) + Vector((0.12 * math.cos(2 * math.pi * k / seg), 0.12 * math.sin(2 * math.pi * k / seg), -0.05))) for k in range(seg)]
    for k in range(seg):
        pb.faces.new((mid[k], mid[(k + 1) % seg], ring[(k + 1) % seg], ring[k]))
    pb.verts.remove(a)
    P.add(pb, "cone")

def p_lamp(P, st, rng):
    # bracket on the wall face (y = 0), arm out to -Y (Godot +Z), the head 0.4 m out
    box(P, "trim", 0.18, 0.04, 0.26, T(0, -0.02, 0), 0.01)
    tube(P, "trim", [Vector((0, -0.03, 0.05)), Vector((0, -0.25, 0.12)), Vector((0, -0.4, 0.1))], 0.022, seg=6)
    lamp_head(P, st, (0, -0.4, 0.0))
    light_cone(P, (0, -0.4, -0.05), 2.0, 1.0)

def p_lamp_hang(P, st, rng):
    box(P, "trim", 0.2, 0.2, 0.04, T(0, 0, -0.02), 0.01)
    for k in range(5):          # a chain
        box(P, "trim", 0.03, 0.012 if k % 2 else 0.05, 0.12, T(0, 0, -0.08 - 0.11 * k), 0.004)
    lamp_head(P, st, (0, 0, -0.72))
    light_cone(P, (0, 0, -0.78), 2.2, 1.1)

BUILD = {"floor": p_floor, "floor_grate": p_floor_grate, "wall": p_wall, "wall_b": p_wall_b,
         "wall_corner": p_wall_corner, "doorway": p_doorway, "door": p_door, "wall_broken": p_wall_broken,
         "wall_sill": p_wall_sill, "pillar": p_pillar, "beam": p_beam, "pipe_run": p_pipe_run,
         "cable_bundle": p_cable_bundle, "gantry": p_gantry, "drop_lip": p_drop_lip, "lamp": p_lamp,
         "lamp_hang": p_lamp_hang}

# --- finishing: UVs, baked AO, export ---------------------------------------------------------------
def hemisphere(n=16):
    """cosine-weighted directions round +Z (a fixed Fibonacci set, so bakes are stable)"""
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        u = (i + 0.5) / n
        r = math.sqrt(u)
        a = i * ga
        out.append(Vector((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1 - u)))))
    return out

HEMI = hemisphere(20)

def finish(P, grounded):
    bm = P.bm
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    # UVs: box projection, one texture tile per 2 m, so neighbouring pieces line up
    uv = bm.loops.layers.uv.new("UVMap")
    cone_i = P.mats.index("cone") if "cone" in P.mats else -1
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for l in f.loops:
            co = l.vert.co
            if f.material_index == cone_i:
                # the light cone: v from the bulb (0) to the rim (1)
                l[uv].uv = (0.5 + math.atan2(co.y, co.x) / (2 * math.pi), min(1.0, max(0.0, -(co.z) / 2.2)))
                continue
            if ax == 2:
                l[uv].uv = (co.x / TILE, co.y / TILE * (1 if n.z > 0 else -1))
            elif ax == 0:
                l[uv].uv = (co.y / TILE * (1 if n.x > 0 else -1), -co.z / TILE)
            else:
                l[uv].uv = (co.x / TILE * (-1 if n.y > 0 else 1), -co.z / TILE)
    # baked AO (and grime at the foot of walls) in vertex colour
    tmp = bm.copy()
    if grounded:
        g = [tmp.verts.new(v) for v in ((-4, -4, 0), (4, -4, 0), (4, 4, 0), (-4, 4, 0))]
        tmp.faces.new(g)
    # the light cones are not solid: they must not shade anything
    for f in [f for f in tmp.faces if f.material_index == cone_i and cone_i >= 0]:
        tmp.faces.remove(f)
    bvh = BVHTree.FromBMesh(tmp)
    col = bm.loops.layers.float_color.new("Color")
    cache = {}
    for f in bm.faces:
        n = f.normal
        if f.material_index == cone_i or P.mats[f.material_index] in ("glow", "bulb"):
            for l in f.loops:
                l[col] = (1, 1, 1, 1)
            continue
        t1 = n.orthogonal().normalized()
        t2 = n.cross(t1)
        for l in f.loops:
            key = (l.vert.index, round(n.x, 2), round(n.y, 2), round(n.z, 2))
            if key not in cache:
                o = l.vert.co + n * 0.004 + (f.calc_center_median() - l.vert.co) * 0.02
                hit = 0.0
                for d in HEMI:
                    w = t1 * d.x + t2 * d.y + n * d.z
                    loc, nor, idx, dist = bvh.ray_cast(o, w, 0.6)
                    if loc is not None:
                        hit += 1.0 - dist / 0.6 * 0.5
                ao = 1.0 - hit / len(HEMI)
                ao = 0.3 + 0.7 * ao
                if grounded and abs(n.z) < 0.5:     # grime gathers at the foot of walls and posts
                    ao *= 0.72 + 0.28 * min(1.0, max(0.0, l.vert.co.z / 0.6))
                cache[key] = ao
            a = cache[key]
            l[col] = (a, a, a, 1.0)
    tmp.free()
    me = bpy.data.meshes.new(P.name)
    bm.to_mesh(me)
    bm.free()
    for m in P.mats:
        me.materials.append(slot(m))
    if me.color_attributes:
        me.color_attributes.active_color = me.color_attributes[0]
        me.color_attributes.render_color_index = 0          # what the glTF exporter writes as COLOR_0
    ob = bpy.data.objects.new(P.name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob

def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)

def build_style(st):
    clear()
    report = {}
    for name in PIECES:
        rng = random.Random(sum(ord(c) * (i + 1) for i, c in enumerate(st + '|' + name)))
        P = Piece(name)
        BUILD[name](P, st, rng)
        tris = P.tris()
        finish(P, name in GROUNDED)
        report[name] = tris
    os.makedirs(os.path.join(OUT, st), exist_ok=True)
    path = os.path.join(OUT, st, "kit.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_materials="EXPORT", export_image_format="NONE", export_yup=True)
    return path, report

def main():
    styles = STYLES
    for a in ARGS:
        if a.startswith("--style="):
            styles = a.split("=", 1)[1].split(",")
    total = 0
    for st in styles:
        path, rep = build_style(st)
        size = os.path.getsize(path)
        total += size
        over = {k: v for k, v in rep.items() if v > TRI_BUDGET}
        print("KIT %-9s %6.0f KB  tris %5d  max %-12s %4d %s" % (st, size / 1024, sum(rep.values()),
              max(rep, key=rep.get), max(rep.values()), ("OVER " + str(over)) if over else ""))
        if "--report" in ARGS:
            print("    " + "  ".join("%s:%d" % (k, v) for k, v in rep.items()))
    print("KIT total %.2f MB" % (total / 1048576))

main()
