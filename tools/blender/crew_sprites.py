"""Render a rigged crew figure into a 12 x 8 crew sprite sheet for PixelCrew.gd.

Columns: idle 0-1, walk 2-7, shoot 8-9, hit 10, down 11.  Rows: 8 facings, clockwise
seen from above, row 0 facing the viewer.  Camera: orthographic, 25 degrees down.

    /opt/bl/bin/python tools/blender/crew_sprites.py --race human --out art/crew_sheets/human.png
"""
import argparse, math, os, sys, tempfile
import bpy
from mathutils import Vector, Euler

COLS, ROWS = 12, 8
CW, CH = 128, 150

RACES = {
    # skin, hair, uniform, trim, boots/gloves, head scale, extra
    "human": dict(skin=(0.55, 0.36, 0.24), hair=(0.08, 0.06, 0.05), uni=(0.10, 0.16, 0.34),
                  trim=(0.95, 0.72, 0.18), boot=(0.06, 0.06, 0.07), head=1.0),
}

def mat(name, col, rough=0.6, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*col, 1)
        b.inputs["Emission Strength"].default_value = emit
    return m

def outline_mat():
    # inverted-hull outline: black on back faces, invisible on front faces
    m = bpy.data.materials.new("outline")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    mix = nt.nodes.new("ShaderNodeMixShader")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.02, 0.02, 0.03, 1)
    nt.links.new(geo.outputs["Backfacing"], mix.inputs["Fac"])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return m

OUTLINE = None

def part(name, kind, size, m, bone, arm, at=(0, 0, 0), rot=(0, 0, 0)):
    """A rounded primitive rigidly bound to one bone (at = offset from the bone head)."""
    if kind == "capsule":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=1)
    elif kind == "box":
        bpy.ops.mesh.primitive_cube_add(size=2)
    elif kind == "cyl":
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1, depth=2)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    ob.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if kind == "box":
        bev = ob.modifiers.new("bev", "BEVEL"); bev.width = min(size) * 0.45; bev.segments = 3
    ob.data.materials.append(m)
    bpy.ops.object.shade_smooth()
    sol = ob.modifiers.new("outline", "SOLIDIFY")
    sol.thickness = -0.018; sol.use_flip_normals = True; sol.material_offset = 1
    ob.data.materials.append(OUTLINE)
    pb = arm.pose.bones[bone]
    head_w = arm.matrix_world @ arm.data.bones[bone].head_local
    ob.location = head_w + Vector(at)
    ob.parent = arm
    ob.parent_type = "BONE"
    ob.parent_bone = bone
    # BONE parenting measures from the bone's tail; keep the world position
    ob.matrix_parent_inverse = (arm.matrix_world @ arm.data.bones[bone].matrix_local
                                @ __import__("mathutils").Matrix.Translation((0, arm.data.bones[bone].length, 0))).inverted()
    return ob

def build(race):
    global OUTLINE
    c = RACES[race]
    OUTLINE = outline_mat()
    M = {k: mat(k, c[k]) for k in ("skin", "hair", "uni", "trim", "boot")}
    M["gun"] = mat("gun", (0.12, 0.12, 0.14), 0.3)
    M["eye"] = mat("eye", (0.02, 0.02, 0.03), 0.2)
    bpy.ops.object.armature_add(location=(0, 0, 0))
    arm = bpy.context.active_object
    arm.name = "rig"
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    eb.remove(eb[0])
    # chibi proportions: 1.0 tall to the crown, head about a third
    def bone(n, h, t, parent=None):
        b = eb.new(n); b.head = h; b.tail = t
        if parent: b.parent = eb[parent]
        return b
    bone("hips", (0, 0, 0.36), (0, 0, 0.44))
    bone("chest", (0, 0, 0.44), (0, 0, 0.60), "hips")
    bone("head", (0, 0, 0.60), (0, 0, 0.92), "chest")
    for s, x in (("L", 0.13), ("R", -0.13)):
        bone("arm." + s, (x, 0, 0.57), (x * 1.15, 0, 0.45), "chest")
        bone("fore." + s, (x * 1.15, 0, 0.45), (x * 1.2, 0, 0.34), "arm." + s)
        bone("thigh." + s, (x * 0.5, 0, 0.36), (x * 0.5, 0, 0.20), "hips")
        bone("shin." + s, (x * 0.5, 0, 0.20), (x * 0.5, 0, 0.04), "thigh." + s)
    bpy.ops.object.mode_set(mode="OBJECT")
    hs = c["head"]
    # body
    part("torso", "box", (0.12, 0.085, 0.10), M["uni"], "chest", arm, (0, 0, 0.065))
    part("belt", "box", (0.105, 0.08, 0.025), M["trim"], "hips", arm, (0, 0, 0.0))
    part("pelvis", "box", (0.10, 0.075, 0.05), M["uni"], "hips", arm, (0, 0, -0.01))
    part("collar", "box", (0.13, 0.09, 0.018), M["trim"], "chest", arm, (0, 0, 0.15))
    # head (big, chibi): face, hair cap, eyes
    part("head", "capsule", (0.15 * hs, 0.14 * hs, 0.15 * hs), M["skin"], "head", arm, (0, 0, 0.15))
    part("hair", "capsule", (0.157 * hs, 0.15 * hs, 0.11 * hs), M["hair"], "head", arm, (0, 0.022, 0.215))
    for x in (0.05, -0.05):
        part("eye", "capsule", (0.018, 0.01, 0.028), M["eye"], "head", arm, (x * hs, -0.135 * hs, 0.15))
    for s, x in (("L", 1), ("R", -1)):
        part("shoulder." + s, "capsule", (0.05, 0.05, 0.045), M["trim"], "arm." + s, arm, (0, 0, -0.01))
        part("upper." + s, "capsule", (0.038, 0.038, 0.07), M["uni"], "arm." + s, arm, (0.01 * x, 0, -0.06))
        part("lower." + s, "capsule", (0.034, 0.034, 0.065), M["uni"], "fore." + s, arm, (0.005 * x, 0, -0.05))
        part("hand." + s, "capsule", (0.032, 0.032, 0.032), M["boot"], "fore." + s, arm, (0.008 * x, 0, -0.115))
        part("thighm." + s, "capsule", (0.045, 0.045, 0.09), M["uni"], "thigh." + s, arm, (0, 0, -0.08))
        part("boot." + s, "capsule", (0.045, 0.06, 0.09), M["boot"], "shin." + s, arm, (0, -0.005, -0.08))
        part("sole." + s, "box", (0.045, 0.07, 0.02), M["boot"], "shin." + s, arm, (0, -0.02, -0.15))
    part("gun", "box", (0.022, 0.08, 0.03), M["gun"], "fore.R", arm, (-0.02, -0.04, -0.12))
    return arm

# --- poses (degrees, about bone-local axes; X swings forward/back for limbs) ---------------
def pose(arm, name, t):
    pb = arm.pose.bones
    for b in pb:
        b.rotation_mode = "XYZ"; b.rotation_euler = (0, 0, 0); b.location = (0, 0, 0)
    arm.location = (0, 0, 0); arm.rotation_euler = arm.rotation_euler.copy()
    R = math.radians
    def rot(b, x=0, y=0, z=0): pb[b].rotation_euler = (R(x), R(y), R(z))
    lift = 0.0
    # relaxed arms hang slightly out
    rot("arm.L", 0, 0, -8); rot("arm.R", 0, 0, 8)
    if name == "idle":
        br = math.sin(t * math.tau)
        rot("chest", 2 * br); rot("head", -2 * br)
        rot("arm.L", 3 * br, 0, -8 - 2 * br); rot("arm.R", 3 * br, 0, 8 + 2 * br)
        rot("fore.L", -8); rot("fore.R", -8)
        lift = -0.004 * (1 - br)
    elif name == "walk":
        ph = t * math.tau
        s = math.sin(ph)
        rot("thigh.L", -32 * s); rot("thigh.R", 32 * s)
        rot("shin.L", 40 * max(0.0, math.sin(ph + 1.4))); rot("shin.R", 40 * max(0.0, math.sin(ph + 1.4 + math.pi)))
        rot("arm.L", 28 * s, 0, -8); rot("arm.R", -28 * s, 0, 8)
        rot("fore.L", -25); rot("fore.R", -25)
        rot("chest", 6, 0, 0); rot("hips", 0, 0, 6 * s); rot("chest", 6, 0, -9 * s)
        lift = 0.022 * abs(math.cos(ph))      # up as the legs pass
    elif name == "shoot":
        rec = t                               # 0 aim, 1 recoil
        rot("arm.R", -85 + 12 * rec, 0, 0); rot("fore.R", -5 - 10 * rec)
        rot("arm.L", -60, 0, -30); rot("fore.L", -40)
        rot("chest", -4 * rec, 0, 0); rot("head", 2 * rec)
        rot("thigh.L", -12); rot("thigh.R", 10); rot("shin.L", 10)
    elif name == "hit":
        rot("chest", -18); rot("head", -14); rot("arm.L", 30, 0, -35); rot("arm.R", 30, 0, 35)
        rot("fore.L", -30); rot("fore.R", -30); rot("thigh.L", -10); rot("shin.L", 15)
        arm.location = (0, 0.05, 0)
    elif name == "down":
        arm.rotation_euler = (R(-86), 0, arm.rotation_euler.z)
        arm.location = (0, 0.36, 0.06)
        rot("arm.L", -20, 0, -60); rot("arm.R", 10, 0, 50); rot("thigh.L", 8); rot("shin.R", 25)
        rot("head", 0, 0, 20)
    arm.location.z += lift

FRAMES = [("idle", 0.0), ("idle", 0.5)] + [("walk", i / 6) for i in range(6)] + \
         [("shoot", 0.0), ("shoot", 1.0), ("hit", 0.0), ("down", 0.0)]

def scene_setup():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = CW, CH
    sc.render.filter_size = 0.8
    sc.view_settings.view_transform = "Standard"
    cam = bpy.data.cameras.new("cam"); cam.type = "ORTHO"; cam.ortho_scale = 1.32
    co = bpy.data.objects.new("cam", cam); sc.collection.objects.link(co); sc.camera = co
    el = math.radians(25)
    d = 6
    co.location = (0, -d * math.cos(el), 0.46 + d * math.sin(el))
    co.rotation_euler = (math.radians(90) - el, 0, 0)
    co.data.shift_y = -0.02
    key = bpy.data.lights.new("key", "SUN"); key.energy = 3.2; key.angle = 0.2
    ko = bpy.data.objects.new("key", key); sc.collection.objects.link(ko)
    ko.rotation_euler = (math.radians(50), 0, math.radians(-35))
    fill = bpy.data.lights.new("fill", "SUN"); fill.energy = 1.0
    fo = bpy.data.objects.new("fill", fill); sc.collection.objects.link(fo)
    fo.rotation_euler = (math.radians(60), 0, math.radians(150))
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.38, 0.45, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--race", default="human")
    ap.add_argument("--out", required=True)
    ap.add_argument("--rows", default="0,1,2,3,4,5,6,7")
    a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene_setup()
    arm = build(a.race)
    from PIL import Image
    sheet = Image.new("RGBA", (CW * COLS, CH * ROWS), (0, 0, 0, 0))
    tmp = tempfile.mkdtemp()
    for r in [int(x) for x in a.rows.split(",")]:
        for ci, (nm, t) in enumerate(FRAMES):
            arm.rotation_euler = (0, 0, math.radians(45 * r))
            pose(arm, nm, t)
            bpy.context.view_layer.update()
            p = os.path.join(tmp, f"{r}_{ci}.png")
            bpy.context.scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            sheet.paste(Image.open(p), (ci * CW, r * CH))
        print("row", r, "done", flush=True)
    sheet.save(a.out)
    print("saved", a.out)

if __name__ == "__main__":
    main()
