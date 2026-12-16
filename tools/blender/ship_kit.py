# Project Starward: 3D ship kit, built in Blender from code.
# Every item is modelled on its own and saved as its own .glb in art/3d/items/;
# every ship gets a hull (cutaway tub + roof) in art/3d/ships/. The game places
# the items in the rooms from src/data/room_fittings.json, so one kit fits every ship.
#
# Run:  blender -b --factory-startup --python tools/blender/ship_kit.py -- [--preview]
# Units are metres. One deck tile = 2 m. Items: origin on the floor at their centre,
# their working face (screens, seat front, gun breech) towards -X, back to +X.

import bpy, bmesh, json, math, os, sys
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_ITEMS = os.path.join(ROOT, "art", "3d", "items")
OUT_SHIPS = os.path.join(ROOT, "art", "3d", "ships")
TILE = 2.0
WALL_H = 1.25          # low cutaway walls, so the crew show from every angle
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

# --- materials -------------------------------------------------------------------
MATS = {}
def mat(name, col, metal=0.0, rough=0.5, emit=None, strength=3.0, alpha=1.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = (*col, 1.0)
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rough
    if emit:
        p.inputs["Emission Color"].default_value = (*emit, 1.0)
        p.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        p.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = "BLENDED"
        except Exception:
            pass
    m.diffuse_color = (*col, alpha)
    MATS[name] = m
    return m

def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)

def M_(n):
    return {
        "steel": lambda: mat("steel", srgb("8a929b"), 0.8, 0.35),
        "dark": lambda: mat("dark_steel", srgb("2e343b"), 0.7, 0.45),
        "panel": lambda: mat("panel", srgb("c9ced3"), 0.2, 0.55),
        "trim": lambda: mat("trim", srgb("1E4D3B"), 0.1, 0.5),
        "gold": lambda: mat("gold", srgb("E0B23E"), 0.6, 0.35),
        "rubber": lambda: mat("rubber", srgb("1b1d20"), 0.0, 0.9),
        "red": lambda: mat("fabric_red", srgb("8c2f26"), 0.0, 0.85),
        "blue_fab": lambda: mat("fabric_blue", srgb("3c5576"), 0.0, 0.85),
        "white": lambda: mat("white", srgb("e6e8e6"), 0.0, 0.6),
        "brass": lambda: mat("brass", srgb("c49a45"), 0.9, 0.3),
        "glass": lambda: mat("glass", srgb("9fd8ff"), 0.0, 0.05, alpha=0.35),
        "scr_cyan": lambda: mat("screen_cyan", srgb("0b2a2c"), 0.0, 0.3, emit=srgb("40e8dc"), strength=4.0),
        "scr_amber": lambda: mat("screen_amber", srgb("2c200b"), 0.0, 0.3, emit=srgb("f0b040"), strength=4.0),
        "scr_green": lambda: mat("screen_green", srgb("0b2c14"), 0.0, 0.3, emit=srgb("50f080"), strength=4.0),
        "glow_blue": lambda: mat("glow_blue", srgb("6fb8ff"), 0.0, 0.2, emit=srgb("70c0ff"), strength=8.0),
        "glow_orange": lambda: mat("glow_orange", srgb("ff7a20"), 0.0, 0.3, emit=srgb("ff7020"), strength=8.0),
        "glow_green": lambda: mat("glow_green", srgb("50ffb0"), 0.0, 0.2, emit=srgb("40ffa0"), strength=10.0),
        "glow_red": lambda: mat("glow_red", srgb("ff3030"), 0.0, 0.3, emit=srgb("ff2020"), strength=6.0),
        "hazard_y": lambda: mat("hazard_yellow", srgb("e8c020"), 0.1, 0.6),
        "hazard_k": lambda: mat("hazard_black", srgb("151515"), 0.1, 0.6),
        "wood": lambda: mat("crate", srgb("8a6a3a"), 0.0, 0.8),
        "floor": lambda: mat("floor", srgb("5b636b"), 0.6, 0.6),
        "grate": lambda: mat("grate", srgb("3a4047"), 0.7, 0.5),
        "pale": lambda: mat("pale_green", srgb("D6E4D9"), 0.0, 0.6),
    }[n]()

# --- an item is one bmesh built from parts -----------------------------------------
class Item:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def add(self, pb, m, M, smooth=False):
        bmesh.ops.transform(pb, matrix=M, verts=pb.verts)
        me = bpy.data.meshes.new("tmp")
        pb.to_mesh(me)
        pb.free()
        n0 = len(self.bm.faces)
        self.bm.from_mesh(me)
        self.bm.faces.ensure_lookup_table()
        mi = self._mi(M_(m) if isinstance(m, str) else m)
        for f in self.bm.faces[n0:]:
            f.material_index = mi
            f.smooth = smooth
        bpy.data.meshes.remove(me)

    def obj(self):
        me = bpy.data.meshes.new(self.name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob

def T(x=0, y=0, z=0, rx=0, ry=0, rz=0):
    return (Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, "Z")
            @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rx), 4, "X"))

def box(it, m, sx, sy, sz, M, bevel=0.015):
    pb = bmesh.new()
    bmesh.ops.create_cube(pb, size=1.0)
    bmesh.ops.scale(pb, vec=(sx, sy, sz), verts=pb.verts)
    if bevel > 0:
        bmesh.ops.bevel(pb, geom=list(pb.edges), offset=min(bevel, min(sx, sy, sz) * 0.45), segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
    it.add(pb, m, M)

def cyl(it, m, r, h, M, seg=24, r2=None, smooth=True, cap=True):
    # along local Z, base at z=0
    pb = bmesh.new()
    bmesh.ops.create_cone(pb, cap_ends=cap, cap_tris=False, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
    bmesh.ops.translate(pb, vec=(0, 0, h * 0.5), verts=pb.verts)
    it.add(pb, m, M, smooth)

def sph(it, m, r, M, sz=1.0, seg=24):
    pb = bmesh.new()
    bmesh.ops.create_uvsphere(pb, u_segments=seg, v_segments=seg // 2, radius=r)
    if sz != 1.0:
        bmesh.ops.scale(pb, vec=(1, 1, sz), verts=pb.verts)
    it.add(pb, m, M, True)

def torus(it, m, R, r, M, seg=32, rs=10, arc=360.0):
    pb = bmesh.new()
    rings = []
    n = seg if arc >= 360.0 else seg + 1
    for i in range(n):
        a = math.radians(arc) * i / seg
        ring = []
        for j in range(rs):
            b = 2 * math.pi * j / rs
            ring.append(pb.verts.new(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b))))
        rings.append(ring)
    for i in range(seg):
        a, c = rings[i], rings[(i + 1) % n]
        for j in range(rs):
            pb.faces.new((a[j], a[(j + 1) % rs], c[(j + 1) % rs], c[j]))
    it.add(pb, m, M, True)

# --- the item library ------------------------------------------------------------
LIB = {}
def item(fn):
    LIB[fn.__name__] = fn
    return fn

@item
def pilot_seat(it):
    cyl(it, "dark", 0.09, 0.32, T(), 16)
    cyl(it, "steel", 0.28, 0.04, T(), 20)
    box(it, "red", 0.55, 0.55, 0.12, T(0, 0, 0.42), 0.04)
    box(it, "red", 0.12, 0.55, 0.7, T(0.27, 0, 0.78, ry=-12), 0.04)
    box(it, "red", 0.1, 0.32, 0.18, T(0.33, 0, 1.2, ry=-12), 0.04)
    for s in (-1, 1):
        box(it, "dark", 0.42, 0.07, 0.07, T(0.0, s * 0.31, 0.62), 0.02)
        box(it, "dark", 0.05, 0.05, 0.18, T(0.12, s * 0.31, 0.52), 0.01)
        box(it, "scr_cyan", 0.08, 0.05, 0.01, T(-0.15, s * 0.31, 0.66), 0.0)

@item
def helm_console(it):
    # a curved desk in five panels, screens tilted to the pilot
    for k in range(5):
        a = math.radians(-50 + k * 25)
        R = 1.15
        x, y = -R * math.cos(a) + R, R * math.sin(a)
        box(it, "panel", 0.5, 0.52, 0.78, T(x, y, 0.39, rz=math.degrees(-a)), 0.03)
        box(it, "dark", 0.56, 0.54, 0.06, T(x - 0.05, y, 0.8, rz=math.degrees(-a), ry=-14), 0.02)
        box(it, "scr_cyan" if k % 2 == 0 else "scr_amber", 0.3, 0.4, 0.012, T(x - 0.08, y, 0.835, rz=math.degrees(-a), ry=-14), 0.0)
        box(it, "dark", 0.08, 0.5, 0.42, T(x + 0.2, y, 1.02, rz=math.degrees(-a), ry=12), 0.02)
        box(it, "scr_cyan", 0.01, 0.42, 0.34, T(x + 0.155, y, 1.02, rz=math.degrees(-a), ry=12), 0.0)
        box(it, "trim", 0.52, 0.54, 0.05, T(x, y, 0.03, rz=math.degrees(-a)), 0.01)

@item
def nose_window(it):
    box(it, "dark", 0.18, 3.6, 0.14, T(0, 0, 0.07), 0.03)
    box(it, "dark", 0.18, 3.6, 0.14, T(0, 0, 1.23), 0.03)
    for y in (-1.8, -0.6, 0.6, 1.8):
        box(it, "dark", 0.18, 0.12, 1.25, T(0, y, 0.62), 0.02)
    for y in (-1.2, 0.0, 1.2):
        box(it, "glass", 0.04, 1.08, 1.04, T(0, y, 0.65), 0.0)

@item
def gun_breech(it):
    box(it, "dark", 1.3, 1.1, 0.2, T(0, 0, 0.1), 0.04)
    cyl(it, "steel", 0.42, 0.85, T(0, 0, 0.2), 28)
    torus(it, "dark", 0.43, 0.05, T(0, 0, 0.3))
    torus(it, "dark", 0.43, 0.05, T(0, 0, 0.95))
    cyl(it, "steel", 0.22, 1.4, T(0.0, 0, 0.62, ry=90), 20)          # barrel out through the hull
    cyl(it, "glow_orange", 0.12, 0.05, T(1.41, 0, 0.62, ry=90), 16)
    box(it, "gold", 0.5, 0.26, 0.14, T(-0.55, 0, 0.5), 0.02)          # loading tray
    for k in range(4):
        box(it, "glow_orange", 0.02, 0.18, 0.04, T(-0.42, -0.25 + k * 0.17, 0.85), 0.0)
    box(it, "dark", 0.18, 0.3, 0.5, T(-0.45, 0.45, 0.45), 0.02)
    box(it, "scr_amber", 0.012, 0.22, 0.16, T(-0.545, 0.45, 0.58), 0.0)

@item
def shell_rack(it):
    box(it, "dark", 0.5, 1.6, 0.06, T(0, 0, 0.03), 0.01)
    box(it, "dark", 0.5, 1.6, 0.04, T(0, 0, 0.62), 0.01)
    for y in (-0.78, 0.78):
        box(it, "dark", 0.5, 0.04, 1.0, T(0, y, 0.5), 0.01)
    for row in range(2):
        for k in range(6):
            p = T(-0.08 + row * 0.18, -0.62 + k * 0.25, 0.06 + row * 0.56)
            cyl(it, "brass", 0.07, 0.36, p, 12)
            cyl(it, "steel", 0.07, 0.1, p @ T(0, 0, 0.36), 12, r2=0.01)

@item
def shield_generator(it):
    cyl(it, "dark", 0.7, 0.18, T(), 32)
    cyl(it, "steel", 0.45, 0.35, T(0, 0, 0.18), 28)
    for k in range(3):
        torus(it, "steel", 0.55 + k * 0.12, 0.035, T(0, 0, 0.95, rx=30 * k - 30, rz=60 * k))
    sph(it, "glow_blue", 0.32, T(0, 0, 0.95))
    cyl(it, "dark", 0.08, 0.45, T(0, 0, 0.5), 12)

@item
def shield_emitter(it):
    box(it, "dark", 0.4, 0.4, 0.12, T(0, 0, 0.06), 0.03)
    cyl(it, "steel", 0.08, 0.9, T(0, 0, 0.12), 12)
    cyl(it, "dark", 0.16, 0.12, T(0, 0, 0.95), 16, r2=0.06)
    sph(it, "glow_blue", 0.09, T(0, 0, 1.12))

@item
def o2_tank(it):
    cyl(it, "dark", 0.34, 0.08, T(), 24)
    cyl(it, "white", 0.3, 1.2, T(0, 0, 0.08), 28)
    sph(it, "white", 0.3, T(0, 0, 1.28), sz=0.55)
    torus(it, "trim", 0.305, 0.025, T(0, 0, 0.45))
    torus(it, "trim", 0.305, 0.025, T(0, 0, 1.0))
    cyl(it, "steel", 0.04, 0.2, T(0, 0, 1.4), 10)
    torus(it, "glow_red", 0.09, 0.015, T(0, 0, 1.6), 16, 6)
    box(it, "dark", 0.04, 0.14, 0.14, T(-0.31, 0, 0.8), 0.01)
    box(it, "scr_green", 0.005, 0.1, 0.1, T(-0.333, 0, 0.8), 0.0)

@item
def o2_scrubber(it):
    box(it, "panel", 0.8, 1.5, 0.8, T(0, 0, 0.4), 0.04)
    for k in range(3):
        cyl(it, "dark", 0.2, 0.04, T(-0.41, -0.45 + k * 0.45, 0.45, ry=-90), 20)
        cyl(it, "steel", 0.06, 0.05, T(-0.43, -0.45 + k * 0.45, 0.45, ry=-90), 10)
    cyl(it, "steel", 0.07, 1.6, T(0.2, -0.8, 0.85, rx=-90), 12)
    box(it, "scr_green", 0.01, 0.3, 0.12, T(-0.405, 0.5, 0.7), 0.0)
    box(it, "trim", 0.82, 1.52, 0.06, T(0, 0, 0.83), 0.02)

@item
def turbine(it):
    box(it, "dark", 2.0, 1.2, 0.25, T(0, 0, 0.12), 0.04)
    cyl(it, "steel", 0.5, 1.8, T(-0.9, 0, 0.75, ry=90), 32)
    for k in range(4):
        torus(it, "dark", 0.51, 0.04, T(-0.75 + k * 0.5, 0, 0.75, ry=90))
    cyl(it, "glow_orange", 0.42, 0.02, T(-0.92, 0, 0.75, ry=90), 28)
    for k in range(8):                                     # fan blades at the front
        box(it, "steel", 0.03, 0.38, 0.08, T(-0.93, 0, 0.75, rx=k * 45) @ T(0, 0.2, 0), 0.005)
    cyl(it, "dark", 0.12, 0.06, T(-0.96, 0, 0.75, ry=90), 16)
    for s in (-1, 1):
        cyl(it, "steel", 0.06, 0.8, T(0.3, s * 0.45, 0.25), 10)

@item
def engine_bell(it):
    cyl(it, "dark", 0.75, 0.5, T(0, 0, 0.75, ry=90), 32, r2=0.45)
    cyl(it, "glow_orange", 0.6, 0.02, T(0.49, 0, 0.75, ry=90), 28)

@item
def reactor_core(it):
    for k in range(16):                                    # hazard ring
        a = k * 22.5
        box(it, "hazard_y" if k % 2 == 0 else "hazard_k", 0.2, 0.4, 0.04, T(0, 0, 0.02, rz=a) @ T(1.0, 0, 0), 0.0)
    cyl(it, "dark", 0.75, 0.3, T(), 32)
    cyl(it, "steel", 0.6, 0.12, T(0, 0, 0.3), 32)
    cyl(it, "glass", 0.42, 1.1, T(0, 0, 0.42), 28)
    cyl(it, "glow_green", 0.2, 1.0, T(0, 0, 0.46), 20)
    for z in (0.6, 0.95, 1.3):
        torus(it, "steel", 0.46, 0.05, T(0, 0, z))
    cyl(it, "steel", 0.6, 0.12, T(0, 0, 1.52), 32)
    cyl(it, "dark", 0.3, 0.25, T(0, 0, 1.64), 24)
    for k in range(4):
        cyl(it, "steel", 0.06, 1.0, T(0, 0, 0.18, rz=45 + 90 * k) @ T(0.68, 0, 0) @ T(0, 0, 0, ry=90), 10)

@item
def lab_bench(it):
    box(it, "white", 0.7, 2.2, 0.06, T(0, 0, 0.9), 0.01)
    box(it, "panel", 0.62, 2.1, 0.8, T(0.03, 0, 0.42), 0.02)
    for k in range(3):
        box(it, "dark", 0.01, 0.6, 0.6, T(-0.285, -0.7 + k * 0.7, 0.45), 0.0)
    cols = ["glow_green", "glow_blue", "glow_orange", "glow_green"]
    for k in range(4):
        y = -0.85 + k * 0.35
        cyl(it, "glass", 0.07, 0.18, T(-0.1, y, 0.93), 14)
        cyl(it, cols[k], 0.055, 0.09, T(-0.1, y, 0.935), 12)
    box(it, "dark", 0.05, 0.5, 0.36, T(0.25, 0.7, 1.13, ry=10), 0.01)
    box(it, "scr_green", 0.005, 0.44, 0.3, T(0.222, 0.7, 1.13, ry=10), 0.0)

@item
def microscope(it):
    box(it, "white", 0.25, 0.2, 0.04, T(0, 0, 0.02), 0.01)
    box(it, "white", 0.06, 0.08, 0.3, T(0.08, 0, 0.17), 0.01)
    cyl(it, "dark", 0.035, 0.2, T(0.0, 0, 0.32, ry=-30), 12)
    cyl(it, "steel", 0.05, 0.04, T(-0.04, 0, 0.13), 14)

@item
def bunk(it):
    for z in (0.35, 1.25):
        box(it, "steel", 2.0, 0.9, 0.08, T(0, 0, z), 0.02)
        box(it, "blue_fab", 1.9, 0.82, 0.14, T(0, 0, z + 0.11), 0.05)
        box(it, "white", 0.38, 0.6, 0.12, T(0.72, 0, z + 0.22), 0.05)
        box(it, "pale", 1.2, 0.84, 0.05, T(-0.32, 0, z + 0.2), 0.02)
    for x in (-0.98, 0.98):
        for y in (-0.42, 0.42):
            box(it, "dark", 0.05, 0.05, 1.5, T(x, y, 0.75), 0.01)

@item
def locker(it):
    box(it, "panel", 0.5, 0.55, 1.9, T(0, 0, 0.95), 0.02)
    box(it, "dark", 0.01, 0.01, 1.85, T(-0.25, 0, 0.95), 0.0)
    box(it, "steel", 0.04, 0.05, 0.2, T(-0.26, 0.15, 1.0), 0.01)
    for z in (1.6, 1.68):
        box(it, "dark", 0.01, 0.4, 0.02, T(-0.255, 0, z), 0.0)

@item
def medbed(it):
    box(it, "steel", 2.1, 0.9, 0.5, T(0, 0, 0.25), 0.04)
    box(it, "white", 2.0, 0.84, 0.14, T(0, 0, 0.57), 0.05)
    box(it, "white", 0.36, 0.6, 0.1, T(0.75, 0, 0.68), 0.04)
    torus(it, "panel", 0.62, 0.07, T(0.1, 0, 0.55, rx=90), 32, 10, 180)
    torus(it, "glow_green", 0.55, 0.015, T(0.1, 0, 0.55, rx=90), 32, 6, 180)
    box(it, "dark", 0.06, 0.5, 0.4, T(1.15, 0.55, 1.2), 0.02)
    box(it, "scr_green", 0.005, 0.44, 0.34, T(1.115, 0.55, 1.2), 0.0)
    cyl(it, "steel", 0.03, 1.0, T(1.15, 0.55, 0.0), 8)

@item
def comms_dish(it):
    cyl(it, "dark", 0.5, 0.2, T(), 28)
    cyl(it, "steel", 0.08, 0.9, T(0, 0, 0.2), 12)
    pb = bmesh.new()                       # dish: half a squashed sphere
    bmesh.ops.create_uvsphere(pb, u_segments=28, v_segments=14, radius=0.8)
    bmesh.ops.delete(pb, geom=[v for v in pb.verts if v.co.z > 0.02], context="VERTS")
    bmesh.ops.scale(pb, vec=(1, 1, 0.35), verts=pb.verts)
    it.add(pb, "white", T(0, 0, 1.35, ry=-35), True)
    cyl(it, "dark", 0.03, 0.55, T(0, 0, 1.15, ry=-35), 8)
    sph(it, "glow_red", 0.05, T(-0.3, 0, 1.6))

@item
def comms_console(it):
    box(it, "panel", 0.6, 1.4, 0.8, T(0, 0, 0.4), 0.03)
    box(it, "dark", 0.66, 1.42, 0.05, T(-0.04, 0, 0.82, ry=-12), 0.02)
    for k in range(3):
        box(it, "dark", 0.08, 0.42, 0.34, T(0.22, -0.46 + k * 0.46, 1.08, ry=10), 0.02)
        box(it, "scr_amber", 0.005, 0.36, 0.28, T(0.176, -0.46 + k * 0.46, 1.08, ry=10), 0.0)
    box(it, "scr_green", 0.4, 1.0, 0.01, T(-0.08, 0, 0.85, ry=-12), 0.0)

@item
def station_console(it):
    # a wall console for any station
    box(it, "panel", 0.45, 0.9, 0.85, T(0, 0, 0.42), 0.03)
    box(it, "dark", 0.5, 0.92, 0.05, T(-0.03, 0, 0.87, ry=-15), 0.02)
    box(it, "scr_cyan", 0.32, 0.7, 0.01, T(-0.05, 0, 0.9, ry=-15), 0.0)
    box(it, "dark", 0.06, 0.8, 0.5, T(0.2, 0, 1.15, ry=8), 0.02)
    box(it, "scr_cyan", 0.005, 0.72, 0.42, T(0.168, 0, 1.15, ry=8), 0.0)

@item
def cargo_crate(it):
    box(it, "wood", 0.9, 0.9, 0.9, T(0, 0, 0.45), 0.02)
    for x in (-0.45, 0.45):
        for y in (-0.45, 0.45):
            box(it, "dark", 0.06, 0.06, 0.92, T(x, y, 0.46), 0.01)
    box(it, "gold", 0.01, 0.5, 0.2, T(-0.455, 0, 0.6), 0.0)

@item
def lander(it):
    sph(it, "panel", 1.1, T(0, 0, 1.0), sz=0.7)
    cyl(it, "dark", 1.12, 0.2, T(0, 0, 0.85), 32)
    sph(it, "glass", 0.45, T(-0.65, 0, 1.25), sz=0.7)
    for k in range(4):
        a = 45 + 90 * k
        box(it, "steel", 0.08, 0.08, 1.0, T(0, 0, 0, rz=a) @ T(1.05, 0, 0.45, ry=25), 0.01)
        cyl(it, "dark", 0.22, 0.06, T(0, 0, 0, rz=a) @ T(1.3, 0, 0), 16)
    cyl(it, "dark", 0.5, 0.4, T(0, 0, 0.3), 24, r2=0.7)
    box(it, "trim", 0.6, 0.06, 0.2, T(0, 1.08, 1.0, rz=0), 0.01)

@item
def door_frame(it):
    for y in (-0.62, 0.62):
        box(it, "dark", 0.3, 0.16, WALL_H + 0.1, T(0, y, (WALL_H + 0.1) / 2), 0.02)
    box(it, "dark", 0.3, 1.4, 0.12, T(0, 0, WALL_H + 0.04), 0.02)
    box(it, "hazard_y", 0.32, 1.1, 0.015, T(0, 0, 0.008), 0.0)

@item
def door_panel(it):
    # one half of a sliding door; the game slides two of these apart
    box(it, "gold", 0.08, 0.55, WALL_H - 0.05, T(0, 0, WALL_H / 2), 0.02)
    box(it, "dark", 0.09, 0.05, WALL_H - 0.2, T(0, 0.24, WALL_H / 2), 0.0)
    box(it, "glow_green", 0.09, 0.04, 0.04, T(0, -0.15, WALL_H - 0.15), 0.0)

@item
def floor_plate(it):
    box(it, "floor", TILE - 0.04, TILE - 0.04, 0.08, T(0, 0, -0.04), 0.01)
    box(it, "dark", TILE - 0.5, TILE - 0.5, 0.012, T(0, 0, 0.002), 0.0)
    box(it, "floor", TILE - 0.56, TILE - 0.56, 0.014, T(0, 0, 0.004), 0.0)
    for x in (-0.82, 0.82):
        for y in (-0.82, 0.82):
            cyl(it, "steel", 0.03, 0.01, T(x, y, 0.0), 8)

@item
def floor_grate(it):
    box(it, "dark", TILE - 0.04, TILE - 0.04, 0.06, T(0, 0, -0.06), 0.01)
    for k in range(9):
        box(it, "grate", 0.06, TILE - 0.1, 0.05, T(-0.88 + k * 0.22, 0, -0.01), 0.0)
    for y in (-0.9, 0.9):
        box(it, "steel", TILE - 0.04, 0.08, 0.06, T(0, y, -0.01), 0.01)

@item
def wall_segment(it):
    # one tile of wall, lying along Y
    box(it, "panel", 0.16, TILE, WALL_H, T(0, 0, WALL_H / 2), 0.02)
    box(it, "trim", 0.2, TILE, 0.08, T(0, 0, WALL_H - 0.04), 0.01)
    box(it, "dark", 0.18, TILE, 0.1, T(0, 0, 0.05), 0.01)
    for y in (-0.5, 0.5):
        box(it, "dark", 0.17, 0.02, WALL_H - 0.3, T(0, y, WALL_H / 2), 0.0)

@item
def pipe_run(it):
    for k, z in enumerate((0.25, 0.4)):
        cyl(it, "steel" if k == 0 else "trim", 0.05, TILE, T(0, -TILE / 2, z, rx=-90), 10)
    for y in (-0.6, 0.6):
        box(it, "dark", 0.14, 0.05, 0.3, T(0, y, 0.3), 0.01)

@item
def ceiling_lamp(it):
    box(it, "dark", 0.5, 0.5, 0.05, T(0, 0, 0), 0.01)
    box(it, "white", 0.4, 0.4, 0.02, T(0, 0, -0.03), 0.0)

@item
def crew_dummy(it):
    # only for scale in preview pictures
    cyl(it, "trim", 0.2, 1.1, T(), 16, r2=0.22)
    sph(it, "pale", 0.14, T(0, 0, 1.3))

# --- export ------------------------------------------------------------------------
def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)

def export(ob, path):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True)

def build_items():
    os.makedirs(OUT_ITEMS, exist_ok=True)
    made = []
    for name, fn in LIB.items():
        if name == "crew_dummy":
            continue
        clear()
        it = Item(name)
        fn(it)
        ob = it.obj()
        export(ob, os.path.join(OUT_ITEMS, name + ".glb"))
        made.append(name)
    print("ITEMS", len(made), " ".join(made))

# --- hulls -------------------------------------------------------------------------
HULL_STYLE = {
    # deck: hull colour, stripe, roundness (2 round .. 5 boxy), nose length (tiles), engine pods
    "S": {"col": "dde2e4", "stripe": "1E4D3B", "n": 3.0, "nose": 3.0, "pods": 2},
    "A": {"col": "7d858c", "stripe": "8c2f26", "n": 5.0, "nose": 2.0, "pods": 2},
    "B": {"col": "cfd8e8", "stripe": "6fb8ff", "n": 2.2, "nose": 3.5, "pods": 1},
    "C": {"col": "5a2a2a", "stripe": "e0b23e", "n": 2.6, "nose": 1.5, "pods": 3},
}

def deck_cells(d):
    cells = set()
    for r in d["rooms"].values():
        for y in range(r[1], r[1] + r[3]):
            for x in range(r[0], r[0] + r[2]):
                cells.add((x, y))
    for r in d["halls"]:
        for y in range(r[1], r[1] + r[3]):
            for x in range(r[0], r[0] + r[2]):
                cells.add((x, y))
    return cells

def hull(key, d):
    """A lofted hull: superellipse rings along the ship, wrapped round the deck outline.
    Returns (tub, roof): the tub is everything below the wall tops (seen in the cutaway),
    the roof the rest (hidden when we look inside)."""
    st = HULL_STYLE[key]
    W, H = d["W"], d["H"]
    cells = deck_cells(d)
    cols = {}
    for (x, y) in cells:
        lo, hi = cols.get(x, (99, -99))
        cols[x] = (min(lo, y), max(hi, y + 1))
    raw = []
    for k in range(2 * W + 1):                  # every half tile along the ship
        x = min(k // 2, W - 1)
        a = cols.get(x, cols.get(x - 1))
        b = cols.get(x - 1, a) if k % 2 == 0 else a
        raw.append((min(a[0], b[0]), max(a[1], b[1])))
    xs = []
    for k in range(len(raw)):                   # ease the steps between columns
        lo = min(raw[j][0] for j in range(max(0, k - 1), min(len(raw), k + 2)))
        hi = max(raw[j][1] for j in range(max(0, k - 1), min(len(raw), k + 2)))
        lo = (lo + raw[k][0]) * 0.5 if 0 < k < len(raw) - 1 else raw[k][0]
        hi = (hi + raw[k][1]) * 0.5 if 0 < k < len(raw) - 1 else raw[k][1]
        lo = min(lo, raw[k][0]); hi = max(hi, raw[k][1])
        xs.append((k * TILE * 0.5, lo * TILE, hi * TILE, 1.0))
    nose = st["nose"]
    for k in range(1, 7):
        f = k / 6.0
        c = xs[-1]
        mid = (c[1] + c[2]) * 0.5
        half = (c[2] - c[1]) * 0.5 * math.sqrt(max(0.0, 1.0 - f * f)) + 0.05
        xs.append((W * TILE + nose * TILE * f, mid - half, mid + half, 1.0 - 0.6 * f))
    st0 = xs[0]
    xs.insert(0, (-0.8, st0[1] + 0.3, st0[2] - 0.3, 0.85))
    n = st["n"]
    SEG = 36
    pad = 0.45
    tub = Item("hull_" + key)
    roof = Item("roof_" + key)
    hull_m = mat("hull_" + key, srgb(st["col"]), 0.35, 0.45)
    stripe_m = mat("stripe_" + key, srgb(st["stripe"]), 0.2, 0.5)
    rings = []
    for (x, y0, y1, hk) in xs:
        cy = -(y0 + y1) * 0.5                   # deck y runs down the screen: Blender -Y
        ry = (y1 - y0) * 0.5 + pad
        rz_up = (WALL_H + 0.9) * hk
        rz_dn = 1.6 * hk
        ring = []
        for j in range(SEG):
            a = 2 * math.pi * j / SEG
            ca, sa = math.cos(a), math.sin(a)
            sy = math.copysign(abs(ca) ** (2.0 / n), ca)
            sz = math.copysign(abs(sa) ** (2.0 / n), sa)
            ring.append(Vector((x, cy + sy * ry, sz * (rz_up if sz > 0 else rz_dn))))
        rings.append(ring)
    for part, keep in ((tub, lambda z: z <= WALL_H + 0.02), (roof, lambda z: z >= WALL_H - 0.02)):
        pb = bmesh.new()
        vs = [[pb.verts.new(p) for p in r] for r in rings]
        for i in range(len(vs) - 1):
            for j in range(SEG):
                q = (vs[i][j], vs[i][(j + 1) % SEG], vs[i + 1][(j + 1) % SEG], vs[i + 1][j])
                zs = [v.co.z for v in q]
                if all(keep(z) for z in zs) or (part is tub and max(zs) <= WALL_H + 0.9 and min(zs) < WALL_H):
                    pb.faces.new(q)
        # clip the tub's rim flat at the wall tops
        if part is tub:
            for v in pb.verts:
                v.co.z = min(v.co.z, WALL_H)
        else:
            for v in pb.verts:
                v.co.z = max(v.co.z, WALL_H)
            pb.faces.new(vs[-1][::-1]) if False else None
        bmesh.ops.recalc_face_normals(pb, faces=pb.faces)
        stripe = [f for f in pb.faces if 0.35 < f.calc_center_median().z < 0.75]
        n_all = len(pb.faces)
        part.add(pb, hull_m, Matrix.Identity(4), True)
        if part is tub:                          # a stripe band along the flanks
            part.bm.faces.ensure_lookup_table()
            mi = part._mi(stripe_m)
            for f in part.bm.faces[len(part.bm.faces) - n_all:]:
                if 0.35 < f.calc_center_median().z < 0.75:
                    f.material_index = mi
    # engine pods at the stern
    pods = st["pods"]
    for k in range(pods):
        fy = (k + 0.5) / pods
        y = -(cols[0][0] + (cols[0][1] - cols[0][0]) * fy) * TILE
        cyl(tub, hull_m, 0.9, 3.0, T(-2.4, y, 0.3, ry=90), 28)
        cyl(tub, "dark", 0.95, 0.6, T(-2.9, y, 0.3, ry=90), 28, r2=0.8)
        cyl(tub, "glow_orange", 0.72, 0.02, T(-2.92, y, 0.3, ry=90), 24)
        torus(tub, stripe_m, 0.91, 0.06, T(-1.2, y, 0.3, ry=90))
    # fins
    for side in (-1, 1):
        ymid = -(cols[0][0] + cols[0][1]) * 0.5 * TILE
        yedge = ymid + side * ((cols[2][1] - cols[2][0]) * 0.5 * TILE + pad + 0.2)
        box(tub, hull_m, 3.0, 2.6, 0.18, T(2.5, yedge + side * 1.2, -0.3, rz=side * -12), 0.05)
        box(tub, stripe_m, 2.6, 0.2, 0.2, T(2.2, yedge + side * 2.3, -0.3, rz=side * -12), 0.02)
    # antennae and sensor dome on the roof
    sph(roof, "white", 0.7, T(W * TILE * 0.7, -(H * TILE * 0.5), WALL_H + 1.0), sz=0.5)
    cyl(roof, "dark", 0.05, 1.5, T(W * TILE * 0.4, -(H * TILE * 0.5), WALL_H + 0.8), 8)
    return tub, roof


def saucer_hull(d):
    """Our ship, from the Gemini paintings: a white saucer with green and gold rings,
    a dome on top, two cargo arms at the front with the bay between them, the cockpit
    pod out on a boom at front-left, engine pods on pylons at the back, a blue glow
    round the rear rim. The deck plan sits sunk into the saucer (the cutaway)."""
    W, H = d["W"], d["H"]
    cells = deck_cells(d)
    cx, cy = W * TILE * 0.5, -H * TILE * 0.5
    RX, RY = W * TILE * 0.5 + 4.0, H * TILE * 0.5 + 6.0
    tub = Item("hull_S")
    roof = Item("roof_S")
    white = mat("hull_S", srgb("e4e6e3"), 0.25, 0.5)
    green = mat("stripe_S", srgb("2a6a4c"), 0.15, 0.55)
    goldm = M_("gold")
    def inside(x, y, rx=RX, ry=RY):
        return ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0
    def on_deck(x, y, grow=0.12):
        tx, ty = (x) / TILE, (-y) / TILE
        for (ax, ay) in cells:
            if ax - grow / TILE <= tx <= ax + 1 + grow / TILE and ay - grow / TILE <= ty <= ay + 1 + grow / TILE:
                return True
        return False
    def band(x, y):
        r = math.sqrt(((x - cx) / RX) ** 2 + ((y - cy) / RY) ** 2)
        if 0.80 < r < 0.815 or 0.935 < r < 0.95:
            return goldm
        if 0.815 <= r <= 0.935:
            return green
        return white
    # the saucer's top deck in smooth rings: for each direction from the centre, plates
    # run from just past the last room out to the rim, cut at the green and gold bands
    SEGP = 180
    def r_in(a):
        last = 0.0
        for k in range(1, 400):
            tt = k / 400.0
            if on_deck(cx + RX * tt * math.cos(a), cy + RY * tt * math.sin(a), 0.2):
                last = tt
        return last + 0.004
    rins = [r_in(2 * math.pi * (k + 0.5) / SEGP) for k in range(SEGP)]
    stops = [0.80, 0.815, 0.935, 0.95, 1.0]
    for k in range(SEGP):
        a0, a1 = 2 * math.pi * k / SEGP, 2 * math.pi * (k + 1) / SEGP
        lo = rins[k]
        for st in stops:
            if st <= lo:
                continue
            hi = st
            pb = bmesh.new()
            vs = [pb.verts.new((cx + RX * r * math.cos(a), cy + RY * r * math.sin(a), WALL_H)) for (r, a) in ((lo, a0), (hi, a0), (hi, a1), (lo, a1))]
            pb.faces.new(vs)
            mid = (lo + hi) * 0.5
            tub.add(pb, goldm if (0.80 <= mid < 0.815 or 0.935 <= mid < 0.95) else (green if 0.815 <= mid < 0.935 else white), Matrix.Identity(4))
            lo = hi
    # notches between rooms that the rings do not reach: small white plates
    G = 0.5
    nx, ny = int((2 * RX) / G) + 2, int((2 * RY) / G) + 2
    for i in range(nx):
        for j in range(ny):
            x = cx - RX + (i + 0.5) * G
            y = cy - RY + (j + 0.5) * G
            if not inside(x, y) or on_deck(x, y):
                continue
            ang = math.atan2((y - cy) / RY, (x - cx) / RX) % (2 * math.pi)
            rr = math.sqrt(((x - cx) / RX) ** 2 + ((y - cy) / RY) ** 2)
            if rr > rins[int(ang / (2 * math.pi) * SEGP) % SEGP] - 0.02:
                continue
            pb = bmesh.new()
            vs = [pb.verts.new((x - G / 2, y - G / 2, WALL_H)), pb.verts.new((x + G / 2, y - G / 2, WALL_H)),
                  pb.verts.new((x + G / 2, y + G / 2, WALL_H)), pb.verts.new((x - G / 2, y + G / 2, WALL_H))]
            pb.faces.new(vs)
            tub.add(pb, white, Matrix.Identity(4))
    # the rim: a rounded edge down to the belly, a lit window strip, blue glow at the back
    SEG = 96
    prof = [(1.0, WALL_H), (1.012, WALL_H - 0.25), (1.02, WALL_H - 0.7), (1.02, -0.6), (1.0, -1.0), (0.93, -1.5), (0.7, -2.0), (0.0, -2.3)]
    pb = bmesh.new()
    rings = []
    for (k, z) in prof:
        rings.append([pb.verts.new((cx + RX * k * math.cos(2 * math.pi * a / SEG), cy + RY * k * math.sin(2 * math.pi * a / SEG), z)) for a in range(SEG)])
    for r in range(len(rings) - 1):
        for a in range(SEG):
            pb.faces.new((rings[r][a], rings[r][(a + 1) % SEG], rings[r + 1][(a + 1) % SEG], rings[r + 1][a]))
    bmesh.ops.recalc_face_normals(pb, faces=pb.faces)
    tub.add(pb, white, Matrix.Identity(4), True)
    for a in range(SEG):                        # windows all round, glow on the back arc
        ang = 2 * math.pi * (a + 0.5) / SEG
        x = cx + RX * 1.021 * math.cos(ang)
        y = cy + RY * 1.021 * math.sin(ang)
        rot = math.degrees(math.atan2(RX * math.sin(ang), RY * math.cos(ang)))
        if math.cos(ang) < -0.55:
            box(tub, "glow_blue", 0.06, 2 * math.pi * RX / SEG * 0.9, 0.7, T(x, y, 0.1, rz=rot), 0.0)
        elif a % 2 == 0:
            for z in (0.45, -0.25):
                box(tub, "scr_amber", 0.05, 0.35, 0.2, T(x, y, z, rz=rot), 0.0)
    # cargo arms reaching forward either side of the loading bay
    bay = d["rooms"].get("BAY", [12, 3, 4, 4])
    for yy in (bay[1] - 0.5, bay[1] + bay[3] + 0.5):
        y = -yy * TILE
        x0 = cx + RX * math.sqrt(max(0.0, 1.0 - ((y - cy) / RY) ** 2)) - 1.5
        x1 = W * TILE + 9.0
        box(tub, white, x1 - x0, 2.6, 2.6, T((x0 + x1) / 2, y, 0.0), 0.12)
        box(tub, "dark", 1.0, 2.7, 2.7, T(x1 - 0.4, y, 0.0), 0.08)
        for k in range(5):
            box(tub, "hazard_y" if k % 2 == 0 else "hazard_k", 0.12, 0.5, 2.72, T(x1 - 0.95, y - 1.0 + k * 0.5, 0.0), 0.0)
        box(tub, "dark", 3.0, 0.3, 0.3, T(x1 - 4.0, y, 1.35), 0.05)
    # cockpit pod out on a boom, front left (the bridge looks out of it)
    br = d["rooms"].get("BRIDGE", [12, 0, 3, 3])
    py = cy + RY + 0.6
    px0, px1 = cx + RX * 0.55, cx + RX + 3.0
    box(tub, white, 6.0, 2.0, 1.4, T(px0, py - 1.8, 0.4, rz=-35), 0.2)                # boom
    pb = bmesh.new()
    bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=False, segments=8, radius1=1.6, radius2=1.6, depth=px1 - px0)
    bmesh.ops.rotate(pb, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 4, "Y"), verts=pb.verts)
    tub.add(pb, white, T((px0 + px1) / 2, py, 0.6), False)
    sph(tub, "glass", 1.55, T(px1, py, 0.6), sz=0.9)
    for k in range(4):
        box(tub, "dark", 0.1, 3.0, 0.08, T(px1 + 0.4 + k * 0.25, py, 0.0 + k * 0.4, ry=-30), 0.0)
    cyl(tub, "dark", 0.03, 1.2, T(px1 - 3.0, py, 2.2), 6)
    # engine pods on pylons at the back, both sides
    for side in (1, -1):
        ey = cy + side * (RY + 1.5)
        box(tub, white, 3.0, 4.0, 0.5, T(3.0, cy + side * (RY - 1.0), 0.8, rx=side * 20), 0.1)
        cyl(tub, white, 1.1, 11.0, T(-4.0, ey, 1.6, ry=90), 20)
        cyl(tub, white, 1.1, 1.6, T(7.0, ey, 1.6, ry=90), 20, r2=0.6)
        cyl(tub, "dark", 1.15, 1.0, T(-5.0, ey, 1.6, ry=90), 20, r2=0.9)
        cyl(tub, "glow_blue", 0.85, 0.03, T(-5.02, ey, 1.6, ry=90), 20)
        box(tub, "glow_blue", 6.0, 0.05, 0.3, T(1.0, ey + side * 1.08, 1.6), 0.0)
        torus(tub, green, 1.12, 0.08, T(2.0, ey, 1.6, ry=90))
    # side pods with radiator grilles, half-way along
    for side in (1, -1):
        y = cy + side * (RY - 0.5)
        box(tub, white, 7.0, 3.0, 1.8, T(cx, y, 0.4), 0.15)
        for k in range(4):
            box(tub, "dark", 0.9, 1.6, 0.05, T(cx - 2.2 + k * 1.3, y, 1.32), 0.0)
        cyl(tub, "dark", 0.5, 0.4, T(cx + 3.6, y, 0.4, ry=90), 16)
    # roof (outside view only): a low cone over the rooms, the dome, solar grilles
    pb = bmesh.new()
    bmesh.ops.create_cone(pb, cap_ends=True, cap_tris=False, segments=64, radius1=1.0, radius2=0.45, depth=0.9)
    bmesh.ops.scale(pb, vec=(RX, RY, 1.0), verts=pb.verts)
    roof.add(pb, white, T(cx, cy, WALL_H + 0.45), True)
    sph(roof, "white", 4.0, T(cx, cy, WALL_H + 0.9), sz=0.55)
    torus(roof, "dark", 4.1, 0.25, T(cx, cy, WALL_H + 0.95))
    for k in range(3):
        box(roof, "dark", 3.0, 2.0, 0.1, T(cx - 9.0, cy - 2.4 + k * 2.4, WALL_H + 0.75), 0.02)
    return tub, roof

def build_ships():
    os.makedirs(OUT_SHIPS, exist_ok=True)
    decks = json.load(open(os.path.join(ROOT, "src", "data", "decks.json")))["decks"]
    for key, d in decks.items():
        clear()
        tub, roof = saucer_hull(d) if key == "S" else hull(key, d)
        a, b = tub.obj(), roof.obj()
        export(a, os.path.join(OUT_SHIPS, "hull_%s.glb" % key))
        export(b, os.path.join(OUT_SHIPS, "roof_%s.glb" % key))
    print("SHIPS", " ".join(decks))

# --- preview: lay out ship S with its fittings and render a few angles ---------------
def preview():
    import importlib.util
    clear()
    decks = json.load(open(os.path.join(ROOT, "src", "data", "decks.json")))["decks"]
    fit = json.load(open(os.path.join(ROOT, "src", "data", "room_fittings.json")))
    d = decks["S"]
    tub, roof = saucer_hull(d)
    tub.obj()
    objs = {}
    def put(name, x, y, z=0.0, rz=0.0, sx=1.0):
        it = Item(name)
        LIB[name](it)
        ob = it.obj()
        ob.location = (x, y, z)
        ob.rotation_euler = (0, 0, math.radians(rz))
        ob.scale = (sx, sx, sx)
    cells = deck_cells(d)
    halls = set()
    for r in d["halls"]:
        for yy in range(r[1], r[1] + r[3]):
            for xx in range(r[0], r[0] + r[2]):
                halls.add((xx, yy))
    for (x, y) in cells:
        put("floor_grate" if (x, y) in halls else "floor_plate", (x + 0.5) * TILE, -(y + 0.5) * TILE)
    for rn, r in d["rooms"].items():
        for f in fit["rooms"].get(rn, []):
            fx, fy = f["at"]
            px = (r[0] + fx * r[2]) * TILE
            py = -(r[1] + fy * r[3]) * TILE
            put(f["item"], px, py, 0.0, f.get("rot", 0.0), f.get("scale", 1.0))
    space = {}
    for rn, r in d["rooms"].items():
        for yy in range(r[1], r[1] + r[3]):
            for xx in range(r[0], r[0] + r[2]):
                space[(xx, yy)] = rn
    for (xx, yy) in halls:
        space[(xx, yy)] = "HALL"
    doors = set()
    for a in d["doors"]:
        doors.add(((a[0], a[1]), (a[2], a[3])))
        doors.add(((a[2], a[3]), (a[0], a[1])))
    for (xx, yy), sp in space.items():
        for dx, dy in ((1, 0), (0, 1), (-1, 0), (0, -1)):
            nb = (xx + dx, yy + dy)
            other = space.get(nb, "")
            if other == sp or (other != "" and (dx < 0 or dy < 0)):
                continue
            ex = (xx + 0.5 + dx * 0.5) * TILE
            ey = -(yy + 0.5 + dy * 0.5) * TILE
            rot = 0.0 if dx != 0 else 90.0
            if ((xx, yy), nb) in doors:
                put("door_frame", ex, ey, 0.0, rot)
                for s in (-1, 1):
                    off = s * 0.45
                    put("door_panel", ex + (0 if dx != 0 else off), ey + (off if dx != 0 else 0), 0.0, rot)
            else:
                put("wall_segment", ex, ey, 0.0, rot)
    for k in range(4):
        put("crew_dummy", (2 + k * 3.5) * TILE, -4.5 * TILE)
    # lights and camera
    bpy.ops.object.light_add(type="SUN", location=(10, -10, 30))
    bpy.context.object.data.energy = 3.0
    bpy.context.object.rotation_euler = (math.radians(35), math.radians(10), math.radians(30))
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    scn.display.shading.light = "STUDIO"
    scn.display.shading.color_type = "MATERIAL"
    scn.display.shading.show_shadows = True
    scn.display.shading.show_cavity = True
    scn.render.resolution_x, scn.render.resolution_y = 1280, 720
    scn.world = bpy.data.worlds.new("w")
    scn.world.color = (0.02, 0.025, 0.04)
    cx, cy = d["W"] * TILE * 0.5, -d["H"] * TILE * 0.5
    bpy.ops.object.camera_add()
    cam = bpy.context.object
    scn.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 62
    out = os.path.join(ROOT, "art", "3d", "preview")
    os.makedirs(out, exist_ok=True)
    for nm, (el, az) in {"top": (89.9, -90), "three_quarter": (55, -90), "iso": (35.26, -45), "side": (5, -90), "below": (-60, -90)}.items():
        e, a = math.radians(el), math.radians(az)
        dist = 60
        cam.location = (cx + dist * math.cos(e) * math.cos(a), cy + dist * math.cos(e) * math.sin(a), dist * math.sin(e))
        dvec = Vector((cx, cy, 0)) - cam.location
        cam.rotation_euler = dvec.to_track_quat("-Z", "Y").to_euler()
        scn.render.filepath = os.path.join(out, "ship_S_%s.png" % nm)
        bpy.ops.render.render(write_still=True)
    print("PREVIEW done")

if __name__ == "__main__":
    if "--preview" in ARGS:
        preview()
    else:
        build_items()
        build_ships()
