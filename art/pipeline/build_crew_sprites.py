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
         "pad": mat("pad", (0.16, 0.17, 0.19)), "glove": mat("glove", (0.1, 0.1, 0.11))}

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

root = empty((0, 0, 0))
body = empty((0, 0, 0), root)
# the figure faces -Y (towards the camera) when root rotation is 0
# legs (trousers in uniform colour, boots fixed)
hips = {}
for sx in (-1, 1):
    h = empty((sx * 0.1, 0, 0.92), body)
    hips[sx] = h
    limb((sx * 0.11, 0, 0.92), 0.42, 0.09, "uniform", h)
    limb((sx * 0.11, 0, 0.5), 0.36, 0.08, "uniform", h)
    sphere((sx * 0.11, -0.06, 0.08), (0.09, 0.14, 0.08), "fixed", "boot", h)
# torso and belt
sphere((0, 0, 1.18), (0.25, 0.16, 0.31), "uniform", parent=body)
sphere((0, 0, 0.94), (0.22, 0.15, 0.08), "fixed", "belt", body)
sphere((0, -0.16, 1.3), (0.035, 0.015, 0.035), "fixed", "badge", body, 10)
# shoulders and arms
shoulders = {}
for sx in (-1, 1):
    s = empty((sx * 0.3, 0, 1.4), body)
    shoulders[sx] = s
    sphere((sx * 0.3, 0, 1.4), (0.11, 0.11, 0.08), "fixed", "pad", s, 12)
    limb((sx * 0.32, 0, 1.38), 0.3, 0.07, "uniform", s)
    limb((sx * 0.32, 0, 1.08), 0.24, 0.062, "uniform", s)
    sphere((sx * 0.32, 0, 0.8), (0.068, 0.068, 0.075), "skin", parent=s, seg=12)
# neck, head, face (drawn 1.3x big so faces read at small size)
HS = 1.3
def hp(x, y, z):
    return (x * HS, y * HS, 1.52 + (z - 1.52) * HS)
def hsz(a, b, c):
    return (a * HS, b * HS, c * HS)
sphere(hp(0, 0, 1.52), hsz(0.06, 0.06, 0.06), "skin", parent=body, seg=12)
sphere(hp(0, 0, 1.68), hsz(0.15, 0.16, 0.17), "skin", parent=body)
sphere(hp(0, -0.155, 1.66), hsz(0.022, 0.02, 0.03), "skin", parent=body, seg=10)   # nose
for sx in (-1, 1):
    sphere(hp(sx * 0.055, -0.135, 1.71), hsz(0.022, 0.012, 0.018), "fixed", "eye", body, 10)
    sphere(hp(sx * 0.155, 0, 1.68), hsz(0.025, 0.04, 0.045), "skin", parent=body, seg=10)  # ears
# hair styles (0 short, 1 bun, 3 long; 2 is shaved = no hair)
hair = {0: [], 1: [], 3: []}
hair[0].append(sphere(hp(0, 0.035, 1.775), hsz(0.162, 0.17, 0.15), "hair0", parent=body))
hair[1].append(sphere(hp(0, 0.035, 1.775), hsz(0.16, 0.168, 0.15), "hair1", parent=body))
hair[1].append(sphere(hp(0, 0.15, 1.8), hsz(0.08, 0.08, 0.08), "hair1", parent=body, seg=14))
hair[3].append(sphere(hp(0, 0.035, 1.775), hsz(0.168, 0.175, 0.155), "hair3", parent=body))
hair[3].append(sphere(hp(0, 0.1, 1.5), hsz(0.16, 0.09, 0.22), "hair3", parent=body))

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

LAYERS = ["uniform", "skin", "fixed", "hair0", "hair1", "hair3"]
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
