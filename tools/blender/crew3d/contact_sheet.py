"""Contact sheet of crew GLBs: each model imported as the game gets it, rendered from the front
(Blender Workbench, flat albedo, rest pose) and labelled, in a grid.

    /opt/bl/bin/python -I tools/blender/crew3d/contact_sheet.py --out docs/crew3d-all.png \
        assets/models/crew/*.glb

--yaws 0,-90 renders each model from several sides (cells next to each other); --refs DIR puts the
picture DIR/<model name>.png (the front cut-out it was built from) in front of them, to compare.
"""
import argparse
import math
import os
import sys
import tempfile

import bpy
from mathutils import Euler, Vector
from PIL import Image, ImageDraw

CELL = (180, 340)
BG = (128, 128, 128, 255)


def render_front(path, tmp, yaw=0.0, arms=78.0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    scene = bpy.context.scene
    for o in scene.objects:
        if o.type == "ARMATURE" and o.animation_data:
            o.animation_data.action = None
            for tr in o.animation_data.nla_tracks:
                tr.mute = True
            for pb in o.pose.bones:
                pb.matrix_basis.identity()
    bpy.context.view_layer.update()
    rig = next((o for o in scene.objects if o.type == "ARMATURE"), None)
    if rig is not None and arms is not None and "DEF-upper_arm.L" in rig.pose.bones:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import make_crew3d
        make_crew3d.set_arm_angle(rig, arms)   # the paintings' pose, not the T-pose
    bpy.context.view_layer.update()
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "FLAT"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = scene.render.resolution_y = 640
    cam = bpy.data.cameras.new("C")
    cam.type = "ORTHO"
    cam.ortho_scale = 2.6
    ob = bpy.data.objects.new("C", cam)
    scene.collection.objects.link(ob)
    scene.camera = ob
    a = math.radians(yaw)
    ob.location = Vector((math.sin(a) * 8, -math.cos(a) * 8, 0.95))
    ob.rotation_euler = Euler((math.radians(90), 0, a), "XYZ")
    scene.render.filepath = os.path.join(tmp, "cs.png")
    bpy.ops.render.render(write_still=True)
    im = Image.open(scene.render.filepath).convert("RGBA")
    bb = im.getchannel("A").getbbox()
    im = im.crop(bb)
    k = min((CELL[0] - 8) / im.width, (CELL[1] - 8) / im.height)
    im = im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", CELL, BG)
    out.alpha_composite(im, ((CELL[0] - im.width) // 2, CELL[1] - 4 - im.height))
    return out


def _ref_cell(path):
    out = Image.new("RGBA", CELL, BG)
    if not os.path.exists(path):
        return out
    im = Image.open(path).convert("RGBA")
    k = min((CELL[0] - 8) / im.width, (CELL[1] - 8) / im.height)
    im = im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))), Image.LANCZOS)
    out.alpha_composite(im, ((CELL[0] - im.width) // 2, CELL[1] - 4 - im.height))
    ImageDraw.Draw(out).text((4, CELL[1] - 14), "picture", fill=(255, 255, 255, 255))
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--cols", type=int, default=9)
    ap.add_argument("--yaw", type=float, default=0.0, help="0 front, 90 the figure's left, 180 back")
    ap.add_argument("--yaws", default=None, help="several, comma separated (e.g. 0,-90): one cell each")
    ap.add_argument("--refs", default=None, help="folder of <name>.png reference pictures, shown first")
    ap.add_argument("glbs", nargs="+")
    args = ap.parse_args(argv)
    tmp = tempfile.mkdtemp(prefix="crew3d_cs_")
    glbs = sorted(args.glbs)
    yaws = [float(v) for v in args.yaws.split(",")] if args.yaws else [args.yaw]
    per = len(yaws) + (1 if args.refs else 0)          # cells per model
    rows = (len(glbs) + args.cols - 1) // args.cols
    lab = 18
    sheet = Image.new("RGBA", (CELL[0] * args.cols * per, (CELL[1] + lab) * rows), (60, 60, 64, 255))
    d = ImageDraw.Draw(sheet)
    for i, p in enumerate(glbs):
        name = os.path.splitext(os.path.basename(p))[0]
        x, y = (i % args.cols) * CELL[0] * per, (i // args.cols) * (CELL[1] + lab)
        cells = []
        if args.refs:
            cells.append(_ref_cell(os.path.join(args.refs, name + ".png")))
        cells += [render_front(p, tmp, yw) for yw in yaws]
        for k, t in enumerate(cells):
            sheet.alpha_composite(t, (x + k * CELL[0], y + lab))
        mb = os.path.getsize(p) / 1e6
        d.text((x + 4, y + 3), "%s  %.2f MB" % (name, mb), fill=(255, 255, 255, 255))
    os.makedirs(os.path.dirname(os.path.abspath(args.out)) or ".", exist_ok=True)
    sheet.convert("RGB").save(args.out)
    print("contact sheet", args.out, len(glbs), "models")


if __name__ == "__main__":
    main()
