# Starward art pipeline (Dead Cells style): low-poly Blender models -> renders ->
# strict SNES pixels (fixed palette, majority downsample, 1-px ink outline).
# Run:  blender -b -P build_deck_art.py -- <out_dir>
import bpy, math, json, os, sys
import numpy as np
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

sys.path.insert(0, os.path.dirname(__file__))
from snes_palette import PALETTE, INK, ramps

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
TMP = os.path.join(OUT, "_hi")
os.makedirs(TMP, exist_ok=True)
PX = 16      # game pixels per Blender unit
F = 4        # supersample factor before the majority vote
PITCH = 50   # camera tilt in degrees (3/4 view)

PAL = np.array([[int(h[i:i + 2], 16) for i in (1, 3, 5)] for h in PALETTE], dtype=np.float64)
INK_I = PALETTE.index(INK)
W_RGB = np.array([2.0, 4.0, 3.0])
_dk, _lt = ramps()
DARK = np.array([PALETTE.index(_dk[c]) for c in PALETTE])
LIGHT = np.array([PALETTE.index(_lt[c]) for c in PALETTE])
LIGHT_T = (0.62, 0.93)   # light level below -> one shade darker, above -> one shade lighter

# ---------------------------------------------------------------- scene setup
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.render_aa = "OFF"
sc.render.film_transparent = True
sc.view_settings.view_transform = "Standard"
sc.view_settings.look = "None"
sh = sc.display.shading
sh.light = "FLAT"
sh.color_type = "MATERIAL"
sh.show_specular_highlight = False
sh.show_cavity = False
sh.show_shadows = False
sh.show_object_outline = False
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.render.resolution_percentage = 100


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


_mats = {}
def mat(hexcol):
    if hexcol in _mats:
        return _mats[hexcol]
    m = bpy.data.materials.new(hexcol)
    r, g, b = [int(hexcol[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    m.diffuse_color = (lin(r), lin(g), lin(b), 1.0)
    _mats[hexcol] = m
    return m


def coll(name):
    c = bpy.data.collections.new(name)
    sc.collection.children.link(c)
    return c


def _link(obj, c):
    for uc in obj.users_collection:
        uc.objects.unlink(obj)
    c.objects.link(obj)


def box(c, size, loc, col, parent=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    o = bpy.context.active_object
    o.scale = size
    o.rotation_euler = [math.radians(a) for a in rot]
    o.data.materials.append(mat(col))
    _link(o, c)
    if parent:
        o.parent = parent
    o.location = loc
    return o


def ball(c, r, loc, col, parent=None, scale=(1, 1, 1), seg=12, rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=seg, ring_count=rings)
    o = bpy.context.active_object
    o.scale = scale
    o.data.materials.append(mat(col))
    bpy.ops.object.shade_flat()
    _link(o, c)
    if parent:
        o.parent = parent
    o.location = loc
    return o


def cyl(c, r, depth, loc, col, rot=(0, 0, 0), parent=None, verts=10):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, vertices=verts)
    o = bpy.context.active_object
    o.rotation_euler = [math.radians(a) for a in rot]
    o.data.materials.append(mat(col))
    _link(o, c)
    if parent:
        o.parent = parent
    o.location = loc
    return o


def empty(c, loc, parent=None):
    o = bpy.data.objects.new("e", None)
    c.objects.link(o)
    if parent:
        o.parent = parent
    o.location = loc
    return o


def camera(name, target, ortho_w):
    cd = bpy.data.cameras.new(name)
    cd.type = "ORTHO"
    cd.ortho_scale = ortho_w
    cd.sensor_fit = "HORIZONTAL"
    cd.clip_start = 0.1
    cd.clip_end = 200
    cam = bpy.data.objects.new(name, cd)
    sc.collection.objects.link(cam)
    p = math.radians(PITCH)
    d = Vector((0, math.sin(p), -math.cos(p)))
    cam.location = Vector(target) - d * 40
    cam.rotation_euler = (p, 0, 0)
    return cam


def only(*cols):
    for c in sc.collection.children:
        c.hide_render = c not in cols


def render(path, cam, w, h):
    """Two passes: flat base colours (path) and a white light/shadow pass (path + .light.png)."""
    sc.camera = cam
    sc.render.resolution_x = w * F
    sc.render.resolution_y = h * F
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    keep = sh.color_type
    sh.light = "STUDIO"; sh.color_type = "SINGLE"; sh.single_color = (1, 1, 1); sh.show_shadows = True
    sc.render.filepath = path + ".light.png"
    bpy.ops.render.render(write_still=True)
    sh.light = "FLAT"; sh.color_type = keep; sh.show_shadows = False


def project(cam, w, h, p):
    sc.render.resolution_x = w * F
    sc.render.resolution_y = h * F
    v = world_to_camera_view(sc, cam, Vector(p))
    return [round(v.x * w, 2), round((1 - v.y) * h, 2)]

# ---------------------------------------------------------------- pixel pass
def load_rgba(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]
    bpy.data.images.remove(img)
    return a


def to_index(rgba):
    h, w, _ = rgba.shape
    rgb = rgba[..., :3].astype(np.float64) * 255.0
    idx = np.empty((h, w), dtype=np.int16)
    for y0 in range(0, h, 64):
        chunk = rgb[y0:y0 + 64]
        d = (((chunk[..., None, :] - PAL[None, None]) ** 2) * W_RGB).sum(-1)
        idx[y0:y0 + 64] = d.argmin(-1)
    idx[rgba[..., 3] < 0.5] = -1
    return idx


def majority(idx):
    h, w = idx.shape
    hh, ww = h // F, w // F
    b = idx[:hh * F, :ww * F].reshape(hh, F, ww, F).transpose(0, 2, 1, 3).reshape(hh, ww, F * F)
    counts = np.stack([(b == k).sum(-1) for k in range(-1, len(PALETTE))])
    out = counts[1:].argmax(0).astype(np.int16)
    out[counts[0] > (F * F) // 2] = -1
    return out


def outline(idx, col=INK_I):
    o = idx.copy()
    solid = idx >= 0
    pad = np.pad(solid, 1)
    near = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
    o[(~solid) & near] = col
    return o


def save_index(idx, path):
    h, w = idx.shape
    rgba = np.zeros((h, w, 4), dtype=np.float32)
    m = idx >= 0
    rgba[m, :3] = PAL[idx[m]] / 255.0
    rgba[m, 3] = 1.0
    img = bpy.data.images.new("o", w, h, alpha=True)
    img.pixels = rgba[::-1].ravel()
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def shade(idx, light_path):
    L = load_rgba(light_path)[..., :3].mean(-1)
    solid = idx >= 0
    top = np.percentile(L[solid], 98) if solid.any() else 1.0
    L = L / max(top, 1e-6)
    out = idx.copy()
    d = solid & (L < LIGHT_T[0])
    l = solid & (L > LIGHT_T[1])
    out[d] = DARK[idx[d]]
    out[l] = LIGHT[idx[l]]
    return out


def pixelate(hi_path, do_outline=True, outline_col=INK_I):
    idx = majority(shade(to_index(load_rgba(hi_path)), hi_path + ".light.png"))
    if do_outline:
        pad = np.pad(idx, 1, constant_values=-1)
        idx = outline(pad, outline_col)
    return idx

# ---------------------------------------------------------------- astronaut
def astronaut(c, suit, trim, visor, pack):
    root = empty(c, (0, 0, 0))
    pelvis = empty(c, (0, 0, 0.58), root)
    box(c, (0.66, 0.46, 0.56), (0, 0, 0.3), suit, pelvis)                  # torso
    box(c, (0.66, 0.48, 0.1), (0, 0, 0.04), trim, pelvis)                 # belt
    box(c, (0.52, 0.24, 0.56), (0, 0.32, 0.36), pack, pelvis)             # backpack
    box(c, (0.26, 0.06, 0.16), (0, -0.23, 0.4), "#40b8d0", pelvis)        # chest screen
    box(c, (0.06, 0.06, 0.06), (0.17, -0.24, 0.4), "#d04828", pelvis)     # status light
    box(c, (0.24, 0.5, 0.16), (-0.36, 0, 0.56), trim, pelvis)             # shoulder pads
    box(c, (0.24, 0.5, 0.16), (0.36, 0, 0.56), trim, pelvis)
    head = empty(c, (0, 0, 0.98), pelvis)
    ball(c, 0.54, (0, 0, 0), suit, head, seg=14, rings=9)                 # helmet
    ball(c, 0.42, (0, -0.3, -0.06), visor, head, scale=(1.0, 0.62, 0.66))  # visor
    box(c, (0.12, 0.06, 0.08), (-0.18, -0.57, 0.04), "#a0f0f8", head)      # visor glint
    arms, legs = [], []
    for s in (-1, 1):
        sp = empty(c, (0.42 * s, 0, 0.52), pelvis)
        box(c, (0.22, 0.24, 0.4), (0, 0, -0.2), suit, sp)
        box(c, (0.26, 0.26, 0.16), (0, 0, -0.44), trim, sp)                # glove
        arms.append(sp)
        hp = empty(c, (0.17 * s, 0, 0.0), pelvis)
        box(c, (0.26, 0.28, 0.4), (0, 0, -0.2), suit, hp)
        box(c, (0.3, 0.38, 0.18), (0, -0.05, -0.48), "#404858", hp)      # boot
        legs.append(hp)
    return {"root": root, "pelvis": pelvis, "arms": arms, "legs": legs, "head": head}


def pose(a, kind, i, n):
    t = 2 * math.pi * i / n
    if kind == "walk":
        sw = math.sin(t)
        a["legs"][0].rotation_euler = (math.radians(30 * sw), 0, 0)
        a["legs"][1].rotation_euler = (math.radians(-30 * sw), 0, 0)
        a["arms"][0].rotation_euler = (math.radians(-26 * sw), 0, 0)
        a["arms"][1].rotation_euler = (math.radians(26 * sw), 0, 0)
        a["pelvis"].location.z = 0.58 + 0.05 * abs(math.cos(t))
        a["head"].rotation_euler = (0, 0, 0)
    else:  # idle: breathing + small look around
        for l in a["legs"]:
            l.rotation_euler = (0, 0, 0)
        a["arms"][0].rotation_euler = (0, math.radians(-4 - 3 * math.sin(t)), 0)
        a["arms"][1].rotation_euler = (0, math.radians(4 + 3 * math.sin(t)), 0)
        a["pelvis"].location.z = 0.58 - 0.03 * (1 - math.cos(t)) / 2
        a["head"].rotation_euler = (0, 0, math.radians(8 * math.sin(t)))


DIRS = {"down": 0, "right": 90, "up": 180, "left": -90}
ANIMS = [("walk", 8), ("idle", 4)]
CELL = 32


def render_character(name, a, col):
    cam = camera("cam_" + name, (0, 0, 0.8), CELL / PX)
    only(col)
    rows = []
    sheet = np.full((CELL * len(ANIMS) * len(DIRS), CELL * 8), -1, dtype=np.int16)
    r = 0
    for kind, n in ANIMS:
        for dname, ang in DIRS.items():
            a["root"].rotation_euler = (0, 0, math.radians(ang))
            for i in range(n):
                pose(a, kind, i, n)
                hp = os.path.join(TMP, f"{name}_{kind}_{dname}_{i}.png")
                render(hp, cam, CELL, CELL)
                cell = pixelate(hp)[1:-1, 1:-1]
                sheet[r * CELL:(r + 1) * CELL, i * CELL:(i + 1) * CELL] = cell
            rows.append({"anim": f"{kind}_{dname}", "row": r, "frames": n})
            r += 1
    a["root"].rotation_euler = (0, 0, 0)
    save_index(sheet, os.path.join(OUT, f"{name}.png"))
    origin = project(cam, CELL, CELL, (0, 0, 0))
    return {"cell": CELL, "origin": origin, "rows": rows, "fps": 10}

# ---------------------------------------------------------------- deck room
ROOM_W, ROOM_H = 320, 144
DOOR_X = [-8, -4, 0, 4, 8]
DOOR_NAMES = ["OPERATIONS", "PERSONNEL", "SHIP & TV YARD", "TRADE DEPOT", "AIRLOCK"]
WALL_Y = 3.5            # front face of the back wall
WIN_Z = (2.25, 3.95)


def build_room(c, cpanel):
    # floor plates: checker of two greys, grating row, hazard stripes by the wall
    for xi in range(-10, 10):
        for yi in range(-1, 4):
            x, y = xi + 0.5, yi - 0.5 + 0.5
            base = "#586878"
            box(c, (0.96, 0.96, 0.2), (x, y, -0.1), base)
            if yi == 1 and xi % 4 in (1, 2):
                box(c, (0.7, 0.7, 0.04), (x, y, 0.01), "#282830")          # grating
            elif yi in (0, 2) and xi % 2 == 0:
                box(c, (0.12, 0.12, 0.03), (x - 0.34, y + 0.34, 0.01), "#8090a0")  # rivets
                box(c, (0.12, 0.12, 0.03), (x + 0.34, y - 0.34, 0.01), "#8090a0")
            if yi == 3:
                box(c, (0.96, 0.96, 0.21), (x, y, -0.095), "#e0b040" if xi % 2 == 0 else "#282830")
    box(c, (20.4, 5.4, 0.3), (0, 0.9, -0.36), "#282830")                      # floor base
    box(c, (20.4, 0.3, 0.3), (0, -1.55, -0.1), "#b08828")                      # front edge trim
    box(c, (20.4, 0.2, 0.32), (0, -1.75, -0.2), "#785818")
    # back wall: lower wall, window band, top band
    box(c, (20, 0.6, WIN_Z[0]), (0, WALL_Y + 0.3, WIN_Z[0] / 2), "#307858")
    for x in range(-10, 10, 2):
        box(c, (1.8, 0.05, 1.0), (x + 1, WALL_Y - 0.01, 1.3), "#205040")          # wall panels
        box(c, (1.8, 0.05, 0.06), (x + 1, WALL_Y - 0.03, 1.82), "#78c860")       # panel light strip
    box(c, (20, 0.6, 0.6), (0, WALL_Y + 0.3, WIN_Z[1] + 0.3), "#307858")
    box(c, (20.2, 0.2, 0.12), (0, WALL_Y - 0.02, WIN_Z[0] - 0.02), "#b08828")  # gold sill
    box(c, (20.2, 0.2, 0.12), (0, WALL_Y - 0.02, WIN_Z[1] + 0.02), "#b08828")
    box(c, (20.2, 0.3, 0.16), (0, WALL_Y - 0.05, 0.08), "#183028")            # skirting
    for x in (-10, -6, -2, 2, 6, 10):                                          # gold pillars
        box(c, (0.34, 0.3, 4.2), (x, WALL_Y - 0.1, 2.05), "#b08828")
        box(c, (0.14, 0.32, 4.2), (x - 0.1, WALL_Y - 0.12, 2.05), "#e0b040")
    for x in (-8, -4, 0, 4, 8):                                                # window struts
        box(c, (0.16, 0.24, WIN_Z[1] - WIN_Z[0]), (x, WALL_Y + 0.1, sum(WIN_Z) / 2), "#307858")
    cyl(c, 0.09, 20, (0, WALL_Y - 0.12, 4.2), "#785818", rot=(0, 90, 0))       # pipe on the top band
    # doors: gold frame, dark recess, sign screen
    for x in DOOR_X:
        box(c, (1.5, 0.3, 0.16), (x, WALL_Y - 0.08, 1.92), "#e0b040")         # lintel
        for s in (-1, 1):
            box(c, (0.16, 0.3, 1.9), (x + 0.75 * s, WALL_Y - 0.08, 0.95), "#b08828")
        box(c, (1.34, 0.1, 1.84), (x, WALL_Y + 0.02, 0.92), "#101018")       # dark recess
        box(c, (0.9, 0.12, 0.34), (x, WALL_Y - 0.1, 2.08), "#104048")         # sign screen
    # consoles between doors
    for x in (-6, -2, 2, 6):
        box(c, (0.9, 0.55, 0.9), (x, WALL_Y - 0.35, 0.45), "#404858")
        box(c, (0.92, 0.56, 0.08), (x, WALL_Y - 0.35, 0.92), "#586878")
        box(c, (0.6, 0.06, 0.32), (x, WALL_Y - 0.64, 0.62), "#207888", rot=(-10, 0, 0))
    # props: crates and a DNEP-green plant
    for (x, y) in ((-9.2, 2.6), (-8.6, 2.7), (9.1, 2.5)):
        box(c, (0.6, 0.6, 0.6), (x, y, 0.3), "#785818")
        box(c, (0.62, 0.1, 0.1), (x, y - 0.26, 0.3), "#b08828")
    cyl(c, 0.24, 0.4, (-0.9 + 8.0 - 6.0, 2.9, 0.2), "#b08828", verts=8)
    ball(c, 0.34, (1.1, 2.9, 0.62), "#40a050", seg=8, rings=6)
    ball(c, 0.22, (1.3, 2.8, 0.86), "#78c860", seg=8, rings=6)
    # door panels for door 0 only (x = 0); other doors reuse the crop
    left = box(cpanel, (0.66, 0.08, 1.82), (-0.33, WALL_Y - 0.04, 0.91), "#8090a0")
    right = box(cpanel, (0.66, 0.08, 1.82), (0.33, WALL_Y - 0.04, 0.91), "#8090a0")
    sl = box(cpanel, (0.66, 0.09, 0.14), (-0.33, WALL_Y - 0.05, 1.0), "#e0b040")
    sr = box(cpanel, (0.66, 0.09, 0.14), (0.33, WALL_Y - 0.05, 1.0), "#e0b040")
    return [left, right, sl, sr]


def door_frames(cam, parts, n=6):
    frames = []
    for k in range(n):
        f = 1.0 - k / (n - 1)          # panel width fraction
        w = max(0.04, 0.66 * f)
        for p, side in zip(parts, (-1, 1, -1, 1)):
            p.scale.x = w
            p.location.x = side * (0.66 - w / 2)
        hp = os.path.join(TMP, f"door_{k}.png")
        render(hp, cam, ROOM_W, ROOM_H)
        frames.append(pixelate(hp, do_outline=False))
    # crop all frames to the same box around the door opening
    tl = project(cam, ROOM_W, ROOM_H, (-0.7, WALL_Y, 1.86))
    br = project(cam, ROOM_W, ROOM_H, (0.7, WALL_Y, 0.0))
    x0, y0 = int(math.floor(tl[0])) - 1, int(math.floor(tl[1])) - 1
    x1, y1 = int(math.ceil(br[0])) + 1, int(math.ceil(br[1])) + 1
    strip = np.concatenate([fr[y0:y1, x0:x1] for fr in frames], axis=1)
    save_index(strip, os.path.join(OUT, "door.png"))
    return {"x": x0, "y": y0, "w": x1 - x0, "h": y1 - y0, "frames": n}

# ---------------------------------------------------------------- Earth
def earth_texture(size=256):
    rng = np.random.default_rng(1991)
    def fbm(seed_shift, octaves=5):
        h, w = size // 2, size
        acc = np.zeros((h, w))
        amp, tot = 1.0, 0.0
        for o in range(octaves):
            gh, gw = 3 * 2 ** o, 6 * 2 ** o
            g = rng.random((gh + 1, gw + 1))
            g[:, -1] = g[:, 0]                       # wrap east-west
            ys = np.linspace(0, gh, h)
            xs = np.linspace(0, gw, w)
            y0 = np.floor(ys).astype(int).clip(0, gh - 1); fy = (ys - y0)[:, None]
            x0 = np.floor(xs).astype(int).clip(0, gw - 1); fx = (xs - x0)[None, :]
            a = g[y0][:, x0]; b = g[y0][:, x0 + 1]; c = g[y0 + 1][:, x0]; d = g[y0 + 1][:, x0 + 1]
            fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
            acc += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
            tot += amp; amp *= 0.5
        return acc / tot
    land = fbm(0); cloud = fbm(1, 4)
    h, w = land.shape
    lat = np.abs(np.linspace(-1, 1, h))[:, None] * np.ones((1, w))
    col = np.zeros((h, w, 3))
    def put(mask, hexc):
        col[mask] = [int(hexc[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    put(np.ones_like(land, bool), "#2860c0")
    put(land > 0.47, "#40a050")
    put(land > 0.58, "#307858")
    put((land > 0.5) & (lat < 0.35) & (land < 0.54), "#e0b040")    # deserts near equator
    put(lat > 0.82, "#e0e8f0")
    put(cloud > 0.68, "#f8f8f8")
    img = bpy.data.images.new("earth_tex", w, h, alpha=True)
    px = np.concatenate([col, np.ones((h, w, 1))], axis=2)[::-1]
    img.pixels = px.astype(np.float32).ravel()
    return img


def render_earth(c, frames=16, size=64):
    img = earth_texture()
    m = bpy.data.materials.new("earth")
    m.use_nodes = True
    nt = m.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes.active = tex
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, segments=32, ring_count=16)
    e = bpy.context.active_object
    e.data.materials.append(m)
    _link(e, c)
    e.location = (0, 0, 0)
    e.rotation_euler = (math.radians(15), 0, 0)
    cd = bpy.data.cameras.new("earthcam"); cd.type = "ORTHO"; cd.ortho_scale = 2.1; cd.sensor_fit = "HORIZONTAL"
    cam = bpy.data.objects.new("earthcam", cd); sc.collection.objects.link(cam)
    cam.location = (0, -10, 0); cam.rotation_euler = (math.radians(90), 0, 0)
    only(c)
    sh.color_type = "TEXTURE"
    strip = []
    for k in range(frames):
        e.rotation_euler.z = 2 * math.pi * k / frames
        hp = os.path.join(TMP, f"earth_{k}.png")
        render(hp, cam, size, size)
        strip.append(pixelate(hp, outline_col=PALETTE.index("#90c8f8"))[1:-1, 1:-1])
    sh.color_type = "MATERIAL"
    save_index(np.concatenate(strip, axis=1), os.path.join(OUT, "earth.png"))
    return {"size": size, "frames": frames}

# ---------------------------------------------------------------- main
c_player = coll("player")
c_crew = coll("crew")
c_room = coll("room")
c_panel = coll("panel")
c_earth = coll("earth")

layout = {"palette": PALETTE}
pa = astronaut(c_player, "#e0e8f0", "#40a050", "#183880", "#8090a0")
cr = astronaut(c_crew, "#e0b040", "#205040", "#104048", "#785818")
layout["player"] = render_character("player", pa, c_player)
layout["crew"] = render_character("crew", cr, c_crew)

panels = build_room(c_room, c_panel)
rcam = camera("cam_room", (0, 1.8, 1.7), ROOM_W / PX)
only(c_room)
render(os.path.join(TMP, "room.png"), rcam, ROOM_W, ROOM_H)
save_index(pixelate(os.path.join(TMP, "room.png"), do_outline=False), os.path.join(OUT, "room.png"))
only(c_panel)
layout["door"] = door_frames(rcam, panels)
P = lambda p: project(rcam, ROOM_W, ROOM_H, p)
layout["room"] = {
    "w": ROOM_W, "h": ROOM_H, "px_per_unit": PX,
    "doors": [{"name": n, "x": P((x, WALL_Y, 0))[0], "floor_y": P((x, WALL_Y, 0))[1],
               "sign": P((x, WALL_Y - 0.16, 2.08))} for n, x in zip(DOOR_NAMES, DOOR_X)],
    "door_dx": PX * 4,
    "consoles": [P((x + dx, WALL_Y - 0.66, 0.62)) for x in (-6, -2, 2, 6) for dx in (-0.2, 0.0, 0.2)],
    "walk": {"left": P((-9.6, 0, 0))[0], "right": P((9.6, 0, 0))[0],
             "top": P((0, WALL_Y - 0.75, 0))[1], "bottom": P((0, -1.2, 0))[1]},
    "window": {"top": P((0, WALL_Y, WIN_Z[1]))[1], "bottom": P((0, WALL_Y, WIN_Z[0]))[1]},
}
layout["earth"] = render_earth(c_earth, frames=24, size=96)
with open(os.path.join(OUT, "layout.json"), "w") as f:
    json.dump(layout, f, indent=1)
print("PIPELINE_DONE", OUT)
