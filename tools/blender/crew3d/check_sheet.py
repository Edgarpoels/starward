"""Check sheet: the pictures next to Workbench renders of the model (front/side/back) and clip frames."""
import math
import os

import bpy
from mathutils import Euler, Vector
from PIL import Image, ImageDraw

BG = (128, 128, 128, 255)


def _camera(scene, height):
    cam = bpy.data.cameras.new("CheckCam")
    cam.type = "ORTHO"
    cam.ortho_scale = height * 1.12
    ob = bpy.data.objects.new("CheckCam", cam)
    scene.collection.objects.link(ob)
    scene.camera = ob
    return ob


def _aim(cam, yaw_deg, height, dist=6.0):
    """yaw 0 = camera in front (-Y) of the figure, 90 = at +X (figure's left side), 180 = behind."""
    a = math.radians(yaw_deg)
    cam.location = Vector((math.sin(a) * dist, -math.cos(a) * dist, height * 0.5))
    cam.rotation_euler = Euler((math.radians(90), 0, a), "XYZ")


def _render(scene, path, px):
    scene.render.resolution_x = px[0]
    scene.render.resolution_y = px[1]
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    im = Image.open(path).convert("RGBA")
    out = Image.new("RGBA", im.size, BG)
    out.alpha_composite(im)
    return out


def _set_action(rig, name, frame):
    act = bpy.data.actions[name]
    ad = rig.animation_data or rig.animation_data_create()
    ad.use_nla = False
    ad.action = act
    if act.slots:
        ad.action_slot = act.slots[0]
    bpy.context.scene.frame_set(int(round(frame)))


def render(args, rig, body, pictures):
    import make_crew3d as mk
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.display.shading.show_cavity = False
    scene.render.film_transparent = True
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    h = args.height
    cam = _camera(scene, h)
    work = args.work
    cell = (320, 440)

    tiles_top = []
    # pictures, scaled to the same figure height as the renders
    for p in pictures:
        im = Image.open(p).convert("RGBA")
        if im.getchannel("A").getextrema()[0] < 128:
            bb = im.getbbox()
        else:  # grey background: crop to what differs from the corner colour, then make it clear
            import numpy as np
            a = np.asarray(im).astype(int)
            diff = np.abs(a[..., :3] - a[0, 0, :3]).sum(-1) > 12
            ys, xs = np.nonzero(diff)
            bb = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
            a = a.copy()
            a[..., 3] = np.where(diff, 255, 0)
            im = Image.fromarray(a.astype("uint8"), "RGBA")
        im = im.crop(bb)
        k = (cell[1] / 1.12) / im.height
        im = im.resize((max(1, int(im.width * k)), int(im.height * k)), Image.LANCZOS)
        t = Image.new("RGBA", cell, BG)
        t.alpha_composite(im, ((cell[0] - im.width) // 2, (cell[1] - im.height) // 2))
        tiles_top.append(t)
    # model in the pictures' pose
    if rig.animation_data:
        rig.animation_data.action = None
        rig.animation_data.use_nla = False  # the export's NLA tracks must not play here
    for pb in rig.pose.bones:  # the exporter leaves the last sampled frame on the bones
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()
    mk.set_arm_angle(rig, args.arm_angle)
    scene.display.shading.light = "FLAT"
    for yaw in (0, 90, 180):
        _aim(cam, yaw, h)
        tiles_top.append(_render(scene, os.path.join(work, "chk_%d.png" % yaw), cell))
    for pb in rig.pose.bones:
        pb.matrix_basis.identity()

    scene.display.shading.light = "STUDIO"
    scene.display.shading.show_specular_highlight = False
    tiles_bot = []
    cam.data.ortho_scale = h * 1.35
    for clip, yaw in (("Walk_Loop", 60), ("Melee_Hook", 30)):
        act = bpy.data.actions.get(clip)
        if act is None:          # built --no-clips: the game borrows the mannequin's
            continue
        f0, f1 = act.frame_range
        for i in range(4):
            fr = f0 + (f1 - f0) * i / 4.0
            _set_action(rig, clip, fr)
            _aim(cam, yaw, h)
            t = _render(scene, os.path.join(work, "chk_%s_%d.png" % (clip, i)), (240, 440))
            ImageDraw.Draw(t).text((4, 4), "%s f%d" % (clip, fr), fill=(255, 255, 255, 255))
            tiles_bot.append(t)

    W = cell[0] * 6
    sheet = Image.new("RGBA", (W, cell[1] * 2 + 24), (60, 60, 64, 255))
    d = ImageDraw.Draw(sheet)
    for i, t in enumerate(tiles_top):
        sheet.alpha_composite(t, (i * cell[0], 0))
    d.text((6, cell[1] - 14), "pictures: front / side / back", fill=(255, 255, 255, 255))
    d.text((3 * cell[0] + 6, cell[1] - 14), "model (flat albedo): front / side / back", fill=(255, 255, 255, 255))
    x = 0
    for t in tiles_bot:
        sheet.alpha_composite(t, (x, cell[1] + 24))
        x += t.width
    os.makedirs(os.path.dirname(os.path.abspath(args.check)), exist_ok=True)
    sheet.convert("RGB").save(args.check)
    print("check sheet", args.check)
