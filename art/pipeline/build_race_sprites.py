# Blender script: a crew figure seen from above at a steep angle, walking in 4
# directions (8 frames each), rendered as tintable layers so Godot can colour
# the uniform, skin and hair per person:
#   uniform.png  skin.png  hair0.png hair1.png hair3.png  fixed.png
# Each sheet: 8 columns (walk frames) x 4 rows (facing down, right, up, left).
# Run: blender -b -P build_crew_sprites.py -- <out dir> [frame px]
import bpy, math, sys, os

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "E:/Games/Starward/assets/crew"
PX = int(argv[1]) if len(argv) > 1 else 96
VAR = argv[2] if len(argv) > 2 else "base"      # base, human_f, human_m, human_x, krellid, sylvari, vaurak, aethel, oort, pyre
if VAR != "base":
    OUT = os.path.join(OUT, VAR)
os.makedirs(OUT, exist_ok=True)
FRAMES = 8
TMP = os.path.join(OUT, "_tmp")
os.makedirs(TMP, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def mat(name, rgb, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = 0.75
    return m

def holdout():
    m = bpy.data.materials.new("hold")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    h = nt.nodes.new("ShaderNodeHoldout")
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(h.outputs[0], o.inputs["Surface"])
    return m

WHITE = mat("white", (0.8, 0.8, 0.8))
HOLD = holdout()
FIXED = {"boot": mat("boot", (0.07, 0.06, 0.06)), "belt": mat("belt", (0.12, 0.1, 0.08)),
         "eye": mat("eye", (0.02, 0.02, 0.03)), "badge": mat("badge", (0.9, 0.7, 0.2)),
         "pad": mat("pad", (0.16, 0.17, 0.19)), "glove": mat("glove", (0.1, 0.1, 0.11)),
         "bone": mat("bone", (0.85, 0.8, 0.66)), "mandible": mat("mandible", (0.18, 0.12, 0.05)),
         "glass": mat("glass", (0.55, 0.75, 0.85)), "core": mat("core", (1.0, 0.55, 0.12)),
         "crystal": mat("crystal", (0.85, 0.8, 1.0)), "bark": mat("bark", (0.3, 0.2, 0.12))}

parts = []   # (object, layer, fixed material name)

def add(obj, layer, fixed=None):
    obj.data.materials.append(WHITE)
    parts.append((obj, layer, fixed))
    bpy.ops.object.shade_smooth()
    return obj

def sphere(loc, scale, layer, fixed=None, parent=None, seg=20):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, location=loc)
    o = bpy.context.object
    o.scale = scale
    if parent:
        o.parent = parent
        o.matrix_parent_inverse = parent.matrix_world.inverted()
    return add(o, layer, fixed)

def limb(top, length, rad, layer, parent, fixed=None):
    # a capsule hanging down from `top`
    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=rad, depth=length, location=(top[0], top[1], top[2] - length / 2))
    o = bpy.context.object
    o.parent = parent
    o.matrix_parent_inverse = parent.matrix_world.inverted()
    add(o, layer, fixed)
    sphere((top[0], top[1], top[2] - length), (rad, rad, rad), layer, fixed, parent, 12)
    return o

def empty(loc, parent=None):
    e = bpy.data.objects.new("e", None)
    sc.collection.objects.link(e)
    e.location = loc
    if parent:
        e.parent = parent
    return e

def ico(loc, scale, layer, fixed=None, parent=None, sub=1):
    """faceted crystal (flat shaded)"""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, location=loc)
    o = bpy.context.object
    o.scale = scale
    if parent:
        o.parent = parent
        o.matrix_parent_inverse = parent.matrix_world.inverted()
    o.data.materials.append(WHITE)
    parts.append((o, layer, fixed))
    return o

def cone(loc, r1, depth, rot, layer, fixed=None, parent=None):
    bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=r1, radius2=0.0, depth=depth, location=loc, rotation=rot)
    o = bpy.context.object
    if parent:
        o.parent = parent
        o.matrix_parent_inverse = parent.matrix_world.inverted()
    return add(o, layer, fixed)

# body plan per variant: shoulder half-width, hip half-width, torso size, limb radius, height scale
P = {"sh": 0.3, "hip": 0.11, "torso": (0.25, 0.16, 0.31), "arm": 0.07, "leg": 0.09, "hs": 1.3, "hair": True, "legs": True}
if VAR == "human_f":
    P.update(sh=0.27, hip=0.12, torso=(0.23, 0.15, 0.3), arm=0.06, leg=0.085)
elif VAR == "human_m":
    P.update(sh=0.33, hip=0.105, torso=(0.28, 0.17, 0.32), arm=0.075, leg=0.095)
elif VAR == "vaurak":
    P.update(sh=0.38, hip=0.14, torso=(0.34, 0.22, 0.35), arm=0.095, leg=0.12, hair=False)
elif VAR == "krellid":
    P.update(sh=0.27, hip=0.1, torso=(0.2, 0.15, 0.3), arm=0.045, leg=0.055, hair=False)
elif VAR == "sylvari":
    P.update(sh=0.26, hip=0.09, torso=(0.19, 0.13, 0.36), arm=0.05, leg=0.07)
elif VAR == "aethel":
    P.update(sh=0.28, hip=0.09, torso=(0.2, 0.13, 0.32), arm=0.05, leg=0.065, hair=False)
elif VAR == "oort":
    P.update(sh=0.3, hip=0.12, torso=(0.28, 0.22, 0.3), arm=0.06, hair=False, legs=False)
elif VAR == "pyre":
    P.update(sh=0.36, hip=0.13, torso=(0.31, 0.21, 0.34), arm=0.09, leg=0.11, hair=False)

root = empty((0, 0, 0))
body = empty((0, 0, 0), root)
hips = {}
for sx in (-1, 1):
    h = empty((sx * 0.1, 0, 0.92), body)
    hips[sx] = h
    if P["legs"]:
        leg_layer = "skin" if VAR in ("krellid", "aethel") else "uniform"
        limb((sx * P["hip"], 0, 0.92), 0.42, P["leg"], leg_layer, h)
        limb((sx * P["hip"], 0, 0.5), 0.36, P["leg"] * 0.9, leg_layer, h)
        if VAR == "vaurak":
            sphere((sx * P["hip"], -0.08, 0.08), (0.12, 0.17, 0.08), "skin", None, h)      # clawed feet
        elif VAR == "krellid":
            cone((sx * P["hip"], -0.04, 0.07), 0.06, 0.14, (math.radians(90), 0, 0), "skin", None, h)
        else:
            sphere((sx * P["hip"], -0.06, 0.08), (0.09, 0.14, 0.08), "fixed", "boot", h)
    else:
        # Oort: tentacles under the suit skirt, swaying like legs
        for k in range(3):
            a = math.radians(-60 + k * 60) + (0 if sx < 0 else math.pi)
            limb((0.13 * math.sin(a), 0.1 * math.cos(a), 0.85), 0.8, 0.055, "skin", h)
# torso
tx, ty, tz = P["torso"]
if VAR == "aethel":
    ico((0, 0, 1.18), (tx, ty, tz), "skin", None, body, 1)
    sphere((0, 0, 1.12), (tx * 1.04, ty * 1.06, tz * 0.62), "uniform", parent=body)    # uniform tabard over the crystal
    for sx in (-1, 1):
        ico((sx * 0.14, -0.06, 1.34), (0.06, 0.05, 0.1), "fixed", "crystal", body, 0)
elif VAR == "pyre":
    sphere((0, 0, 1.18), (tx, ty, tz), "uniform", parent=body)
    sphere((0, -0.17, 1.22), (0.1, 0.06, 0.12), "fixed", "core", body, 14)          # the plasma inside shows through
else:
    sphere((0, 0, 1.18), (tx, ty, tz), "uniform" if VAR not in ("krellid",) else "skin", parent=body)
if VAR not in ("aethel", "pyre", "krellid"):
    sphere((0, 0, 0.94), (tx * 0.88, ty * 0.94, 0.08), "fixed", "belt", body)
    sphere((0, -ty - 0.0, 1.3), (0.035, 0.015, 0.035), "fixed", "badge", body, 10)
if VAR == "krellid":
    sphere((0, 0.05, 0.95), (0.16, 0.2, 0.14), "skin", parent=body)                   # abdomen
    sphere((0, 0, 1.12), (0.21, 0.16, 0.08), "uniform", parent=body)                  # uniform sash
if VAR == "vaurak":
    for k in range(6):                                                                # tail
        sphere((0, 0.2 + k * 0.08, 0.86 - k * 0.09), (0.1 - k * 0.013,) * 3, "skin", parent=body, seg=12)
    for k in range(3):
        cone((0, 0.12, 1.42 - k * 0.14), 0.04, 0.12, (math.radians(-70), 0, 0), "fixed", "bone", body)  # spine plates
if VAR == "oort":
    sphere((0, 0, 0.88), (0.3, 0.26, 0.12), "uniform", parent=body)                   # suit skirt
    sphere((0, 0.2, 1.22), (0.16, 0.08, 0.2), "fixed", "pad", body, 12)               # air pack
# shoulders and arms (Krellid have a second, lower pair)
shoulders = {}
pairs = [(1.4, 0)] + ([(1.2, 1)] if VAR == "krellid" else [])
for z0, extra in pairs:
    for sx in (-1, 1):
        s = empty((sx * P["sh"], 0, z0), body)
        if not extra:
            shoulders[sx] = s
        else:
            s.parent = shoulders[-sx]       # lower arms swing opposite
        sl = "skin" if VAR in ("krellid", "aethel", "sylvari") else "uniform"
        if VAR in ("human_f", "human_m", "human_x", "base", "oort"):
            sphere((sx * P["sh"], 0, z0), (0.11, 0.11, 0.08), "fixed", "pad", s, 12)
        if VAR == "pyre":
            sphere((sx * P["sh"], 0, z0), (0.15, 0.14, 0.12), "uniform", parent=s, seg=12)
        if VAR == "aethel":
            ico((sx * P["sh"], 0, z0 + 0.04), (0.08, 0.07, 0.1), "fixed", "crystal", s, 0)
        L1, L2 = (0.3, 0.24) if VAR != "sylvari" else (0.36, 0.3)
        limb((sx * (P["sh"] + 0.02), 0, z0 - 0.02), L1, P["arm"], sl, s)
        limb((sx * (P["sh"] + 0.02), 0, z0 - 0.02 - L1), L2, P["arm"] * 0.88, sl, s)
        hz = z0 - 0.02 - L1 - L2
        if VAR == "krellid":
            cone((sx * (P["sh"] + 0.02), 0, hz - 0.04), 0.035, 0.1, (math.pi, 0, 0), "fixed", "mandible", s)
        elif VAR == "pyre":
            sphere((sx * (P["sh"] + 0.02), 0, hz), (0.1, 0.1, 0.1), "fixed", "glove", s, 12)
        elif VAR == "sylvari":
            for k in range(3):
                cone((sx * (P["sh"] + 0.02) + (k - 1) * 0.03, 0, hz - 0.05), 0.02, 0.12, (math.pi, 0, 0), "fixed", "bark", s)
        else:
            sphere((sx * (P["sh"] + 0.02), 0, hz), (0.068, 0.068, 0.075), "skin", parent=s, seg=12)

# heads (drawn 1.3x big so faces read at small size)
HS = P["hs"]
def hp(x, y, z):
    return (x * HS, y * HS, 1.52 + (z - 1.52) * HS)
def hsz(a, b, c):
    return (a * HS, b * HS, c * HS)
hair = {0: [], 1: [], 3: []}
if VAR in ("base", "human_f", "human_m", "human_x"):
    sphere(hp(0, 0, 1.52), hsz(0.06, 0.06, 0.06), "skin", parent=body, seg=12)
    jaw = 0.15 if VAR != "human_m" else 0.16
    sphere(hp(0, 0, 1.68), hsz(jaw, 0.16, 0.17 if VAR != "human_f" else 0.165), "skin", parent=body)
    sphere(hp(0, -0.155, 1.66), hsz(0.022, 0.02, 0.03), "skin", parent=body, seg=10)
    for sx in (-1, 1):
        sphere(hp(sx * 0.055, -0.135, 1.71), hsz(0.022, 0.012, 0.018), "fixed", "eye", body, 10)
        sphere(hp(sx * 0.155, 0, 1.68), hsz(0.025, 0.04, 0.045), "skin", parent=body, seg=10)
    hair[0].append(sphere(hp(0, 0.035, 1.775), hsz(0.162, 0.17, 0.15), "hair0", parent=body))
    hair[1].append(sphere(hp(0, 0.035, 1.775), hsz(0.16, 0.168, 0.15), "hair1", parent=body))
    hair[1].append(sphere(hp(0, 0.15, 1.8), hsz(0.08, 0.08, 0.08), "hair1", parent=body, seg=14))
    hair[3].append(sphere(hp(0, 0.035, 1.775), hsz(0.168, 0.175, 0.155), "hair3", parent=body))
    hair[3].append(sphere(hp(0, 0.1, 1.5), hsz(0.16, 0.09, 0.22), "hair3", parent=body))
elif VAR == "vaurak":
    sphere(hp(0, 0, 1.55), hsz(0.09, 0.09, 0.08), "skin", parent=body, seg=12)
    sphere(hp(0, 0.02, 1.7), hsz(0.16, 0.17, 0.15), "skin", parent=body)
    sphere(hp(0, -0.15, 1.65), hsz(0.09, 0.13, 0.07), "skin", parent=body)                # snout
    for sx in (-1, 1):
        sphere(hp(sx * 0.08, -0.12, 1.74), hsz(0.025, 0.015, 0.018), "fixed", "eye", body, 10)
        cone(hp(sx * 0.11, 0.06, 1.84), 0.035 * HS, 0.18 * HS, (math.radians(-35), math.radians(25 * sx), 0), "fixed", "bone", body)
elif VAR == "krellid":
    sphere(hp(0, -0.02, 1.68), hsz(0.12, 0.15, 0.19), "skin", parent=body)
    for sx in (-1, 1):
        sphere(hp(sx * 0.08, -0.1, 1.74), hsz(0.05, 0.035, 0.06), "fixed", "eye", body, 12)     # compound eyes
        cone(hp(sx * 0.04, -0.15, 1.56), 0.025 * HS, 0.1 * HS, (math.radians(150), 0, math.radians(20 * sx)), "fixed", "mandible", body)
        cone(hp(sx * 0.05, -0.02, 1.9), 0.012 * HS, 0.22 * HS, (math.radians(-20), math.radians(30 * sx), 0), "fixed", "mandible", body)  # antennae
elif VAR == "sylvari":
    sphere(hp(0, 0, 1.52), hsz(0.05, 0.05, 0.07), "skin", parent=body, seg=12)
    sphere(hp(0, 0, 1.7), hsz(0.13, 0.14, 0.19), "skin", parent=body)
    for sx in (-1, 1):
        sphere(hp(sx * 0.05, -0.12, 1.72), hsz(0.02, 0.012, 0.022), "fixed", "eye", body, 10)
    for k in range(7):                                                                    # leafy crown (tinted as hair)
        a = k * 2 * math.pi / 7
        hair[0].append(sphere(hp(0.1 * math.cos(a), 0.1 * math.sin(a), 1.84 + 0.03 * (k % 2)), hsz(0.09, 0.09, 0.06), "hair0", parent=body, seg=10))
elif VAR == "aethel":
    ico(hp(0, 0, 1.53), hsz(0.05, 0.05, 0.06), "skin", None, body, 0)
    ico(hp(0, 0, 1.7), hsz(0.14, 0.15, 0.19), "skin", None, body, 1)
    for k in range(4):
        ico(hp((k - 1.5) * 0.06, 0.02, 1.88 + 0.03 * (k % 2)), hsz(0.03, 0.03, 0.08), "fixed", "crystal", body, 0)
    for sx in (-1, 1):
        sphere(hp(sx * 0.055, -0.13, 1.72), hsz(0.025, 0.012, 0.012), "fixed", "core", body, 10)
elif VAR == "oort":
    sphere(hp(0, 0, 1.7), hsz(0.15, 0.15, 0.16), "skin", parent=body)                      # mantle seen through the dome
    for sx in (-1, 1):
        sphere(hp(sx * 0.07, -0.13, 1.68), hsz(0.035, 0.015, 0.03), "fixed", "eye", body, 10)
    sphere(hp(0, 0, 1.7), hsz(0.21, 0.21, 0.22), "hair0", parent=body)                      # dome (hair layer, tinted glass)
elif VAR == "pyre":
    sphere(hp(0, 0, 1.68), hsz(0.16, 0.16, 0.15), "uniform", parent=body)                   # helm
    sphere(hp(0, -0.14, 1.68), hsz(0.11, 0.03, 0.03), "fixed", "core", body, 12)            # visor slit glows

# camera: orthographic, looking down at 62 degrees from the front
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
cam.data.type = "ORTHO"
cam.data.ortho_scale = 1.62
el = math.radians(62)
d = 10
cam.location = (0, -d * math.cos(el), 1.0 + d * math.sin(el))
cam.rotation_euler = (math.radians(90) - el, 0, 0)
sc.camera = cam
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sc.collection.objects.link(sun)
sun.data.energy = 3.2
sun.rotation_euler = (math.radians(35), math.radians(-25), math.radians(-20))
fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
sc.collection.objects.link(fill)
fill.data.energy = 1.0
fill.rotation_euler = (math.radians(-50), math.radians(30), 0)
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.25, 0.25, 0.27, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.6

for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
    try:
        sc.render.engine = eng
        break
    except Exception:
        pass
if sc.render.engine == "CYCLES":
    sc.cycles.samples = 24
sc.render.resolution_x = PX
sc.render.resolution_y = PX
sc.render.film_transparent = True
sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"

def pose(f):
    ph = 2 * math.pi * f / FRAMES
    sw = math.sin(ph)
    for sx in (-1, 1):
        hips[sx].rotation_euler = (math.radians(32) * sw * sx, 0, 0)
        shoulders[sx].rotation_euler = (-math.radians(28) * sw * sx, 0, math.radians(4) * sx)
    body.location = (0, 0, 0.03 * abs(math.cos(ph)))

def set_layer(layer):
    for o, ly, fx in parts:
        is_hair = ly.startswith("hair")
        if layer.startswith("hair"):
            o.hide_render = is_hair and ly != layer
            o.material_slots[0].material = WHITE if ly == layer else HOLD
        else:
            o.hide_render = is_hair
            if ly != layer:
                o.material_slots[0].material = HOLD
            else:
                o.material_slots[0].material = FIXED[fx] if layer == "fixed" else WHITE

# --- reference mode: full colour, 8 directions x 4 walk frames, a lower 3/4 camera.
# Gemini paints over these so every figure matches the painted art (art/pipeline/paint_figures.md).
REF = len(argv) > 3 and argv[3] == "ref"
if REF:
    REF_OUT = os.path.join(OUT, "ref")
    os.makedirs(REF_OUT, exist_ok=True)
    skin_rgb = {"krellid": (0.85, 0.6, 0.22), "sylvari": (0.45, 0.72, 0.35), "vaurak": (0.72, 0.35, 0.28),
                "aethel": (0.75, 0.6, 1.0), "oort": (0.62, 0.74, 0.92), "pyre": (1.0, 0.55, 0.2)}.get(VAR, (0.78, 0.56, 0.4))
    refmat = {"uniform": mat("ref_uniform", (0.07, 0.2, 0.14)), "skin": mat("ref_skin", skin_rgb),
              "hair0": mat("ref_hair", (0.12, 0.08, 0.05)), "hair1": mat("ref_hair1", (0.12, 0.08, 0.05)),
              "hair3": mat("ref_hair3", (0.12, 0.08, 0.05))}
    if VAR == "sylvari":
        refmat["hair0"] = mat("ref_leaf", (0.25, 0.5, 0.18))
    if VAR == "oort":
        refmat["hair0"] = mat("ref_dome", (0.6, 0.8, 0.95))
    keep_hair = {"human_f": "hair3", "human_m": "hair0", "human_x": "hair1"}.get(VAR, "hair0")
    for o, ly, fx in parts:
        o.hide_render = ly.startswith("hair") and ly != keep_hair
        o.material_slots[0].material = FIXED[fx] if ly == "fixed" else refmat.get(ly, WHITE)
    el = math.radians(30)
    cam.location = (0, -d * math.cos(el), 0.95 + d * math.sin(el))
    cam.rotation_euler = (math.radians(90) - el, 0, 0)
    cam.data.ortho_scale = 2.3
    sc.render.resolution_x = 180
    sc.render.resolution_y = 240
    for di, deg in enumerate([0, 45, 90, 135, 180, 225, 270, 315]):   # S SE E NE N NW W SW
        root.rotation_euler = (0, 0, math.radians(deg))
        for f in range(4):
            pose(f * 2)
            sc.render.filepath = os.path.join(REF_OUT, "d%d_f%d.png" % (di, f))
            bpy.ops.render.render(write_still=True)
    print("REF_DONE", VAR)
    sys.exit(0)

LAYERS = [l for l in ["uniform", "skin", "fixed", "hair0", "hair1", "hair3"] if any(ly == l for _, ly, _ in parts)]
DIRS = [0, 90, 180, 270]   # facing down, right, up, left (root turn about Z)
for layer in LAYERS:
    set_layer(layer)
    for di, deg in enumerate(DIRS):
        root.rotation_euler = (0, 0, math.radians(deg))
        for f in range(FRAMES):
            pose(f)
            sc.render.filepath = os.path.join(TMP, "%s_%d_%d.png" % (layer, di, f))
            bpy.ops.render.render(write_still=True)

# stitch the sheets
for layer in LAYERS:
    sheet = bpy.data.images.new(layer, PX * FRAMES, PX * 4, alpha=True)
    px = [0.0] * (PX * FRAMES * PX * 4 * 4)
    for di in range(4):
        for f in range(FRAMES):
            im = bpy.data.images.load(os.path.join(TMP, "%s_%d_%d.png" % (layer, di, f)))
            src = list(im.pixels)
            row0 = (3 - di) * PX   # Blender images start at the bottom
            for y in range(PX):
                a = (y * PX) * 4
                b = ((row0 + y) * PX * FRAMES + f * PX) * 4
                px[b:b + PX * 4] = src[a:a + PX * 4]
            bpy.data.images.remove(im)
    sheet.pixels = px
    sheet.filepath_raw = os.path.join(OUT, layer + ".png")
    sheet.file_format = "PNG"
    sheet.save()
print("CREW_SPRITES_DONE", sc.render.engine)
