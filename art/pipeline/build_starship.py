"""Starward player ship: an ORIGINAL design (flat round freighter hull, offset cockpit, cargo arms,
twin engine pods on swept pylons, rear engine band). DNEP green/gold livery.
Run:  blender -b -P build_starship.py -- <out_dir> [preview]
Writes starship.glb (+ preview_*.png with 'preview')."""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
PREVIEW = "preview" in ARGS
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(11)
bpy.ops.wm.read_factory_settings(use_empty=True)
PARTS = []

def hexc(h):
    return [int(h[i:i + 2], 16) / 255.0 for i in (1, 3, 5)]

def save_png(arr, name):
    h, w, ch = arr.shape
    if ch == 3:
        arr = np.concatenate([arr, np.ones((h, w, 1))], axis=2)
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(np.ascontiguousarray(arr[::-1]).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name); img.file_format = "PNG"; img.save()
    return img

def mat(name, base, metal=0.0, rough=0.5, tex=None, emit=None, strength=6.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[c ** 2.2 for c in hexc(base)], 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = tex
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    if emit:
        b.inputs["Emission Color"].default_value = (*[c ** 2.2 for c in hexc(emit)], 1)
        b.inputs["Emission Strength"].default_value = strength
    return m

def add(o, m, smooth=True, angle=35):
    o.data.materials.append(m)
    if smooth:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
        o.select_set(False)
    PARTS.append(o)
    return o

def box(size, loc, m, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=[math.radians(a) for a in rot])
    o = bpy.context.object; o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        mod = o.modifiers.new("bev", "BEVEL"); mod.width = bevel; mod.segments = 2
    return add(o, m, smooth=bool(bevel))

def cyl(r, depth, loc, m, rot=(0, 90, 0), verts=48, r2=None, fill=True):
    rr = [math.radians(a) for a in rot]
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rr)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc,
                                        rotation=rr, end_fill_type="NGON" if fill else "NOTHING")
    return add(bpy.context.object, m)

def strut(p1, p2, w, h, m):
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    bpy.ops.mesh.primitive_cube_add(size=1, location=(p1 + p2) / 2)
    o = bpy.context.object
    o.scale = (d.length, w, h)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((1, 0, 0)).rotation_difference(d)
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    mod = o.modifiers.new("bev", "BEVEL"); mod.width = min(w, h) * 0.3; mod.segments = 2
    return add(o, m)

# ---------------------------------------------------------------- hull texture (panels + livery)
def hull_texture(N=2048):
    """UV of a UV-sphere: u = longitude, v = latitude. Top half = upper hull."""
    col = np.zeros((N, N, 3)); col[:] = hexc("#d6d8d4")
    # panel tones
    for _ in range(900):
        w, h = rng.integers(20, 160, 2); x, y = rng.integers(0, N, 2)
        col[y:y + h, x:x + w] *= 0.93 + rng.random() * 0.1
    lines = np.zeros((N, N), bool)
    lines[::64, :] = True; lines[:, ::96] = True
    for _ in range(400):
        x, y = rng.integers(0, N, 2); L = rng.integers(30, 200)
        if rng.random() < 0.5: lines[y, x:x + L] = True
        else: lines[y:y + L, x] = True
    col[lines] *= 0.62
    # DNEP livery: green band + gold pinstripes around the upper hull
    v = np.arange(N)[:, None] / N
    band = (np.abs(v - 0.37) < 0.022)
    col[np.broadcast_to(band, (N, N))] = hexc("#1E4D3B")
    for c in (0.345, 0.395):
        col[np.broadcast_to(np.abs(v - c) < 0.0035, (N, N))] = hexc("#E0B23E")
    # light grime toward the rim
    grime = np.clip((np.abs(v - 0.5) < 0.06) * 0.12, 0, 1)
    col *= (1 - grime)[..., None]
    return save_png(np.clip(col, 0, 1), "starship_hull.png")

def build():
    hull_tex = hull_texture()
    hull = mat("hull", "#ffffff", 0.2, 0.45, tex=hull_tex)
    white = mat("trim_white", "#e4e5e2", 0.15, 0.4)
    grey = mat("mech_grey", "#7d838a", 0.5, 0.45)
    dark = mat("mech_dark", "#34383d", 0.5, 0.5)
    green = mat("dnep_green", "#1E4D3B", 0.25, 0.4)
    gold = mat("dnep_gold", "#E0B23E", 0.7, 0.3)
    glass = mat("cockpit_glass", "#0c2a3a", 0.1, 0.05, emit="#4fb8e0", strength=0.6)
    engine = mat("engine_glow", "#a8d8ff", 0, 0.3, emit="#8fd0ff", strength=14.0)
    window = mat("window_glow", "#ffe7b0", 0, 0.3, emit="#ffd890", strength=5.0)

    # main hull: flattened disc, forward notch between two cargo arms
    bpy.ops.mesh.primitive_uv_sphere_add(radius=6.0, segments=96, ring_count=48)
    disc = bpy.context.object; disc.scale = (1, 1, 0.2)
    bpy.ops.object.transform_apply(scale=True)
    bm = bmesh.new(); bm.from_mesh(disc.data)
    notch = [v for v in bm.verts if v.co.x > 3.6 and abs(v.co.y) < 0.9]
    bmesh.ops.delete(bm, geom=notch, context="VERTS")
    bm.to_mesh(disc.data); bm.free()
    add(disc, hull)
    box((3.2, 1.8, 0.5), (4.0, 0, 0), dark, bevel=0.1)                       # notch back wall / cargo hatch
    for s in (1, -1):                                                          # cargo arms
        box((3.6, 1.7, 0.62), (6.4, s * 1.75, 0), white, bevel=0.18)
        box((3.4, 0.25, 0.66), (6.4, s * 0.95, 0), green, bevel=0.06)
        box((0.5, 1.2, 0.3), (7.6, s * 1.75, 0.38), grey, bevel=0.05)
    # dorsal ring + sensor dome + dish
    cyl(3.1, 0.35, (0, 0, 1.12), white, rot=(0, 0, 0), verts=96)
    cyl(3.15, 0.08, (0, 0, 1.3), gold, rot=(0, 0, 0), verts=96)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.4, location=(0.2, 0, 1.25), segments=48, ring_count=24)
    d = bpy.context.object; d.scale = (1, 1, 0.45); bpy.ops.object.transform_apply(scale=True); add(d, white)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.42, location=(0.2, 0, 1.85), segments=32, ring_count=16)
    add(bpy.context.object, glass)
    cyl(0.05, 0.8, (-1.6, 1.4, 1.6), grey, rot=(0, 0, 0), verts=8)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.55, location=(-1.6, 1.4, 2.05), segments=32, ring_count=16)
    dd = bpy.context.object; dd.scale = (1, 1, 0.3); bpy.ops.object.transform_apply(scale=True)
    dd.rotation_euler = (math.radians(30), 0, 0); add(dd, white)
    # offset cockpit: neck + capsule on the starboard bow
    strut((2.2, -3.6, 0.25), (5.0, -4.6, 0.25), 1.0, 0.8, white)
    cyl(0.62, 1.6, (5.6, -4.8, 0.25), white, rot=(0, 90, -20))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.62, location=(6.35, -5.07, 0.25), segments=48, ring_count=24)
    nose = bpy.context.object; add(nose, glass)
    for k in range(5):
        box((0.04, 0.5, 0.05), (6.38 + 0.02 * k, -5.07 - 0.25 + 0.12 * k, 0.25), dark,
            rot=(0, 0, -20))
    cyl(0.66, 0.1, (5.0, -4.6, 0.25), gold, rot=(0, 90, -20))
    # rear engine band (arc of glowing strip) + thrust housing
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=5.92, depth=0.34)
    ring = bpy.context.object
    bm = bmesh.new(); bm.from_mesh(ring.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x > -3.2], context="VERTS")
    bm.to_mesh(ring.data); bm.free()
    add(ring, engine, smooth=False)
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=5.5, depth=0.7)
    rh = bpy.context.object
    bm = bmesh.new(); bm.from_mesh(rh.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x > -3.6], context="VERTS")
    bm.to_mesh(rh.data); bm.free()
    add(rh, dark)
    # twin engine pods on swept pylons (above and outboard of the aft hull)
    for s in (1, -1):
        y = s * 5.6
        cyl(0.62, 8.5, (-5.2, y, 2.1), white)
        cyl(0.64, 1.0, (-1.6, y, 2.1), green)
        cyl(0.64, 0.12, (-2.15, y, 2.1), gold)
        cyl(0.62, 0.9, (-0.5, y, 2.1), white, r2=0.35)                       # rounded front
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.36, location=(-0.05, y, 2.1), segments=32, ring_count=16)
        add(bpy.context.object, engine)                                       # intake glow
        box((7.0, 0.08, 0.16), (-5.0, y - s * 0.6, 2.1), engine)             # inner glow strip
        cyl(0.66, 0.6, (-9.6, y, 2.1), dark, r2=0.5)                          # exhaust
        bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.45, depth=0.05, location=(-9.93, y, 2.1),
                                            rotation=(0, math.radians(90), 0))
        add(bpy.context.object, engine, smooth=False)
        strut((-3.0, s * 3.4, 0.35), (-4.6, y, 2.0), 0.35, 1.2, white)        # pylon
        strut((-3.3, s * 3.4, 0.2), (-4.8, y, 1.85), 0.38, 0.12, gold)
    # windows along the rim
    for a in range(18, 155, 5):
        for s in (1, -1):
            ang = math.radians(a) * s
            box((0.16, 0.08, 0.1), (5.93 * math.cos(ang), 5.93 * math.sin(ang), 0.12), window,
                rot=(0, 0, math.degrees(ang) + 90))
    # greebles on the upper hull
    for _ in range(70):
        r = 3.4 + rng.random() * 2.0; a = rng.random() * 2 * math.pi
        if math.cos(a) > 0.55 and abs(math.sin(a)) * r < 1.6:
            continue
        x, y = r * math.cos(a), r * math.sin(a)
        z = 1.2 * math.sqrt(max(1 - (r / 6) ** 2, 0))
        sx, sy = 0.2 + rng.random() * 0.6, 0.15 + rng.random() * 0.4
        box((sx, sy, 0.12 + rng.random() * 0.15), (x, y, z), grey if rng.random() < 0.6 else dark,
            rot=(0, 0, math.degrees(a)))
    # lower hull: landing pads + belly hatch
    for a in (40, 160, 280):
        ang = math.radians(a)
        cyl(0.4, 0.3, (3.0 * math.cos(ang), 3.0 * math.sin(ang), -1.15), dark, rot=(0, 0, 0))
    cyl(1.2, 0.2, (0, 0, -1.18), grey, rot=(0, 0, 0))
    # nav lights
    box((0.12, 0.12, 0.12), (0, 6.0, 0.15), mat("nav_green", "#3DA24B", 0, 0.5, emit="#3DA24B", strength=10))
    box((0.12, 0.12, 0.12), (0, -6.0, 0.15), mat("nav_red", "#d03020", 0, 0.5, emit="#ff3020", strength=10))

    bpy.ops.object.select_all(action="DESELECT")
    for o in PARTS:
        o.select_set(True)
    bpy.context.view_layer.objects.active = PARTS[0]
    bpy.ops.object.join()
    ship = bpy.context.object; ship.name = "Starship"
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "starship.glb"), export_format="GLB",
                              use_selection=True, export_apply=True)
    return ship

def preview(ship):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("w"); sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.004, 0.005, 0.008, 1)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.5; sun.data.angle = math.radians(0.6)
    sun.rotation_euler = (math.radians(50), math.radians(-25), math.radians(-40))
    sc.collection.objects.link(sun)
    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
    fill.data.energy = 0.25; fill.data.color = (0.6, 0.7, 1.0)
    fill.rotation_euler = (math.radians(-60), 0, math.radians(140))
    sc.collection.objects.link(fill)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    tgt = bpy.data.objects.new("t", None); sc.collection.objects.link(tgt); tgt.location = (-1.5, 0, 0.6)
    c = cam.constraints.new("TRACK_TO"); c.target = tgt; c.track_axis = "TRACK_NEGATIVE_Z"; c.up_axis = "UP_Y"
    shots = {"front34": (22, -20, 11), "top": (0.5, -0.1, 38), "rear34": (-24, 16, 9), "side": (0, -32, 3)}
    for name, loc in shots.items():
        cam.location = loc
        sc.render.filepath = os.path.join(OUT, "preview_%s.png" % name)
        bpy.ops.render.render(write_still=True)

ship = build()
if PREVIEW:
    preview(ship)
print("STARSHIP_DONE")
