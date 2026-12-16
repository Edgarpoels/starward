# Project Starward: the cockpit (BRIDGE of our ship S) as one detailed, painted room.
#
#   blender -b --factory-startup --python tools/blender/cockpit_room.py -- base
#       builds the detailed room and renders the paint-over bases (top, 3/4)
#   blender -b --factory-startup --python tools/blender/cockpit_room.py -- paint
#       wraps the Gemini paintings (art/3d/paint/bridge_top.png, bridge_34.png)
#       back onto the parts from the same two cameras and exports
#       art/3d/rooms/S_BRIDGE.glb (in ship coordinates: place it at the ship's origin)
#
# The room is built in parts (floor, walls, canopy, helm, seats, holo table, side
# stations, details) so each can be repainted or swapped on its own.

import bpy, bmesh, json, math, os, sys
from mathutils import Matrix, Vector
from bpy_extras.object_utils import world_to_camera_view

sys.path.insert(0, os.path.dirname(__file__))
import ship_kit as K
from ship_kit import T, box, cyl, sph, torus, Item, M_, mat, srgb

ROOT = K.ROOT
PAINT = os.path.join(ROOT, "art", "3d", "paint")
OUT = os.path.join(ROOT, "art", "3d", "rooms")
MODE = K.ARGS[0] if K.ARGS else "base"
TILE = K.TILE
WH = K.WALL_H

deck = json.load(open(os.path.join(ROOT, "src", "data", "decks.json")))["decks"]["S"]
RX0, RY0, RW, RH = deck["rooms"]["BRIDGE"]
X0, X1 = RX0 * TILE, (RX0 + RW) * TILE          # along the ship (nose at X1)
Y0, Y1 = -RY0 * TILE, -(RY0 + RH) * TILE        # Blender y: Y0 top wall, Y1 bottom wall
CX, CY = (X0 + X1) / 2, (Y0 + Y1) / 2

PARTS = {}
def part(name):
    def deco(fn):
        PARTS[name] = fn
        return fn
    return deco

# --- floor: plates, anti-slip strips, a raised dais under the seats, cable trench ---
@part("floor")
def floor(it):
    box(it, "floor", X1 - X0, Y0 - Y1, 0.1, T(CX, CY, -0.05), 0.01)
    for i in range(3):
        for j in range(3):
            px, py = X0 + (i + 0.5) * TILE, Y0 - (j + 0.5) * TILE
            box(it, "dark", TILE - 0.06, TILE - 0.06, 0.012, T(px, py, 0.004), 0.0)
            box(it, "floor", TILE - 0.16, TILE - 0.16, 0.016, T(px, py, 0.008), 0.005)
            for k in range(4):
                box(it, "grate", 0.9, 0.04, 0.006, T(px, py - 0.5 + k * 0.33, 0.017), 0.0)
    # dais under the two seats and helm
    box(it, "panel", 3.2, 3.6, 0.12, T(X1 - 1.9, CY, 0.06), 0.03)
    box(it, "hazard_y", 3.22, 0.05, 0.125, T(X1 - 1.9, CY + 1.78, 0.062), 0.0)
    box(it, "hazard_y", 3.22, 0.05, 0.125, T(X1 - 1.9, CY - 1.78, 0.062), 0.0)
    # cable trench along the back of the room
    box(it, "dark", 0.5, Y0 - Y1 - 0.4, 0.02, T(X0 + 1.4, CY, 0.011), 0.0)
    for k in range(14):
        box(it, "grate", 0.48, 0.05, 0.01, T(X0 + 1.4, Y0 - 0.35 - k * 0.38, 0.024), 0.0)
    # floor light strips along the walls
    box(it, "glow_blue", X1 - X0 - 0.6, 0.04, 0.01, T(CX, Y0 - 0.25, 0.012), 0.0)
    box(it, "glow_blue", X1 - X0 - 0.6, 0.04, 0.01, T(CX, Y1 + 0.25, 0.012), 0.0)

def wall_run(it, a, b, gaps=(), outer=False):
    """A detailed wall from a to b (2D points, Blender xy) with door gaps
    (list of (start, end) distances along it)."""
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    L = (b - a).length
    d = (b - a).normalized()
    ang = math.degrees(math.atan2(d.y, d.x))
    nrm = Vector((-d.y, d.x, 0))
    cuts = [0.0]
    for g in gaps:
        cuts += [g[0], g[1]]
    cuts.append(L)
    th = 0.22 if outer else 0.16
    for k in range(0, len(cuts), 2):
        s, e = cuts[k], cuts[k + 1]
        if e - s < 0.05:
            continue
        m = a + d * ((s + e) / 2)
        box(it, "panel", e - s, th, WH, T(m.x, m.y, WH / 2, rz=ang), 0.02)
        box(it, "trim", e - s, th + 0.04, 0.09, T(m.x, m.y, WH - 0.045, rz=ang), 0.01)
        box(it, "dark", e - s, th + 0.02, 0.12, T(m.x, m.y, 0.06, rz=ang), 0.01)
        # inset panels with seams on the inner face, a pipe run along the top
        n = max(1, int((e - s) / 0.9))
        for j in range(n):
            pm = a + d * (s + (j + 0.5) * (e - s) / n)
            for sd in (1, -1):
                q = pm + nrm * sd * (th / 2 + 0.005)
                box(it, "dark", (e - s) / n - 0.12, 0.01, WH - 0.45, T(q.x, q.y, WH / 2 + 0.02, rz=ang), 0.0)
                q2 = pm + nrm * sd * (th / 2 + 0.012)
                box(it, "panel", (e - s) / n - 0.2, 0.012, WH - 0.55, T(q2.x, q2.y, WH / 2 + 0.02, rz=ang), 0.004)
        for sd in (1, -1):
            q = m + nrm * sd * (th / 2 + 0.05)
            cyl(it, "steel", 0.035, e - s, T(q.x, q.y, WH - 0.2) @ Matrix.Rotation(math.radians(ang), 4, "Z") @ T(-(e - s) / 2, 0, 0, ry=90), 10)
    for g in gaps:                                   # door frames with hazard edges
        for p in (g[0], g[1]):
            q = a + d * p
            box(it, "dark", 0.12, th + 0.1, WH + 0.1, T(q.x, q.y, (WH + 0.1) / 2, rz=ang), 0.02)
            for k in range(4):
                box(it, "hazard_y" if k % 2 == 0 else "hazard_k", 0.13, th + 0.11, 0.2, T(q.x, q.y, 0.15 + k * 0.25, rz=ang), 0.0)

@part("walls")
def walls(it):
    # top wall (outer hull), back wall with the door to WEAPONS, bottom wall with the door to the bay
    wall_run(it, (X0, Y0), (X1 - 0.6, Y0), outer=True)
    wall_run(it, (X0, Y1), (X0, Y0), gaps=[(TILE * 1 + 0.3, TILE * 2 - 0.3)])
    wall_run(it, (X0, Y1), (X1 - 0.6, Y1), gaps=[(TILE * 1 + 0.3, TILE * 2 - 0.3)])

@part("canopy")
def canopy(it):
    # a faceted nose canopy: five slanted panes in a shallow arc, heavy frames, bolts
    R = 3.1
    cx = X1 - 2.6
    n = 5
    for k in range(n + 1):
        a = math.radians(-60 + k * 120 / n)
        px, py = cx + R * math.cos(a), CY + R * math.sin(a)
        box(it, "dark", 0.18, 0.18, WH + 0.35, T(px, py, (WH + 0.35) / 2, rz=math.degrees(a)), 0.03)
        cyl(it, "steel", 0.06, 0.05, T(px, py, WH + 0.35), 8)
    for k in range(n):
        a = math.radians(-60 + (k + 0.5) * 120 / n)
        w = 2 * R * math.sin(math.radians(60 / n)) - 0.12
        px, py = cx + R * math.cos(a), CY + R * math.sin(a)
        box(it, "dark", 0.16, w, 0.16, T(px, py, 0.4, rz=math.degrees(a)), 0.02)
        box(it, "dark", 0.14, w, 0.12, T(px, py, WH + 0.32, rz=math.degrees(a)), 0.02)
        box(it, "glass", 0.03, w - 0.04, WH - 0.1, T(px + 0.05 * math.cos(a), py + 0.05 * math.sin(a), 0.4 + (WH - 0.1) / 2 + 0.06, rz=math.degrees(a), ry=-8), 0.0)
        for z in (0.5, WH + 0.25):
            for s in (-1, 1):
                q = Vector((px, py, z)) + Vector((-math.sin(a), math.cos(a), 0)) * s * (w / 2 - 0.1)
                cyl(it, "steel", 0.025, 0.04, T(q.x - 0.1 * math.cos(a), q.y - 0.1 * math.sin(a), z, ry=90), 6)
    # sill under the panes: a padded ledge with readouts
    for k in range(n):
        a = math.radians(-60 + (k + 0.5) * 120 / n)
        px, py = cx + (R - 0.25) * math.cos(a), CY + (R - 0.25) * math.sin(a)
        box(it, "panel", 0.4, 2 * R * math.sin(math.radians(60 / n)) - 0.1, 0.4, T(px, py, 0.2, rz=math.degrees(a)), 0.03)
        box(it, "scr_amber", 0.01, 0.4, 0.06, T(px - 0.205 * math.cos(a), py - 0.205 * math.sin(a), 0.3, rz=math.degrees(a)), 0.0)

@part("helm")
def helm(it):
    # the flight desk: an arc of panels with key rows, throttles, two control yokes, screens
    R = 2.0
    cx = X1 - 3.3
    for k in range(7):
        a = math.radians(-54 + k * 18)
        ang = math.degrees(a)
        px, py = cx + R * math.cos(a), CY + R * math.sin(a)
        M = T(px, py, 0.12, rz=ang)
        box(it, "panel", 0.6, 0.6, 0.72, M @ T(0, 0, 0.36), 0.03)
        box(it, "dark", 0.62, 0.6, 0.05, M @ T(0.02, 0, 0.75, ry=-16), 0.02)
        box(it, "trim", 0.62, 0.62, 0.05, M @ T(0, 0, 0.03), 0.01)
        # key rows on the desk
        for r in range(3):
            for c in range(5):
                col = ["glow_green", "gold", "glow_red", "steel", "glow_blue"][(r + c + k) % 5]
                box(it, col, 0.06, 0.07, 0.025, M @ T(-0.2 + r * 0.09, -0.22 + c * 0.11, 0.78 + r * 0.025, ry=-16), 0.005)
        # tilted screen with bezel
        box(it, "dark", 0.08, 0.56, 0.46, M @ T(0.26, 0, 1.08, ry=14), 0.02)
        box(it, "scr_cyan" if k % 2 == 0 else "scr_amber", 0.01, 0.48, 0.38, M @ T(0.215, 0, 1.08, ry=14), 0.0)
        box(it, "dark", 0.05, 0.1, 0.25, M @ T(0.3, 0, 0.82), 0.01)
    for s in (-1, 1):                               # yokes in front of each seat
        y = CY + s * 0.9
        x = cx - R * 0.15 + 0.6
        cyl(it, "dark", 0.04, 0.35, T(x, y, 0.72, ry=-60), 10)
        box(it, "dark", 0.08, 0.42, 0.06, T(x - 0.3, y, 0.92), 0.02)
        for e in (-1, 1):
            cyl(it, "rubber", 0.04, 0.16, T(x - 0.3, y + e * 0.21, 0.84), 10)
        box(it, "glow_red", 0.03, 0.03, 0.02, T(x - 0.3, y + 0.15, 0.96), 0.0)
    for k in range(3):                              # throttle quadrant between the seats
        box(it, "steel", 0.05, 0.03, 0.22, T(cx + 0.25 + k * 0.08, CY, 0.95, ry=-20), 0.005)
        box(it, ["glow_green", "gold", "glow_red"][k], 0.07, 0.05, 0.05, T(cx + 0.22 + k * 0.08, CY, 1.06), 0.01)
    box(it, "dark", 0.5, 0.3, 0.6, T(cx + 0.35, CY, 0.42), 0.03)

def seat(it, x, y, rot, fabric="red"):
    M = T(x, y, 0.12, rz=rot)
    cyl(it, "dark", 0.1, 0.32, M, 14)
    torus(it, "steel", 0.2, 0.03, M @ T(0, 0, 0.32), 20, 6)
    for k in range(4):                              # star base
        box(it, "dark", 0.5, 0.06, 0.05, M @ T(0, 0, 0.03, rz=45 + 90 * k) @ T(0.2, 0, 0), 0.01)
    # seat pan in three padded rolls
    for k in range(3):
        box(it, fabric, 0.18, 0.56, 0.12, M @ T(-0.18 + k * 0.18, 0, 0.42), 0.05)
    # back in four rolls, tilted, headrest, wings
    for k in range(4):
        box(it, fabric, 0.12, 0.54, 0.17, M @ T(0.3, 0, 0.6 + k * 0.17) @ T(0, 0, 0, ry=-12), 0.05)
    box(it, fabric, 0.12, 0.34, 0.2, M @ T(0.44, 0, 1.36, ry=-12), 0.06)
    for s in (-1, 1):
        box(it, "dark", 0.14, 0.08, 0.6, M @ T(0.34, s * 0.3, 0.82, ry=-12), 0.03)
        # arm rests with control pads
        box(it, "dark", 0.46, 0.08, 0.07, M @ T(0.02, s * 0.33, 0.64), 0.02)
        box(it, "dark", 0.05, 0.05, 0.2, M @ T(0.18, s * 0.33, 0.53), 0.01)
        box(it, "scr_cyan", 0.14, 0.06, 0.008, M @ T(-0.12, s * 0.33, 0.68), 0.0)
        box(it, "glow_green", 0.03, 0.03, 0.01, M @ T(-0.02, s * 0.33, 0.68), 0.0)
        # harness straps
        box(it, "gold", 0.02, 0.05, 0.6, M @ T(0.23, s * 0.14, 0.84, ry=-12), 0.0)

@part("seats")
def seats(it):
    seat(it, X1 - 3.0, CY + 0.9, 180)
    seat(it, X1 - 3.0, CY - 0.9, 180)
    seat(it, X0 + 2.1, CY + 0.2, 180, "blue_fab")             # captain's chair, facing forward

@part("holo")
def holo(it):
    # a round plotting table between the captain and the helm, hologram of the local stars
    x, y = X0 + 2.3, Y1 + 1.25
    cyl(it, "dark", 0.18, 0.7, T(x, y, 0.0), 16)
    cyl(it, "panel", 0.55, 0.1, T(x, y, 0.7), 32)
    torus(it, "trim", 0.55, 0.03, T(x, y, 0.8), 32, 8)
    cyl(it, "dark", 0.45, 0.02, T(x, y, 0.8), 32)
    torus(it, "glow_blue", 0.4, 0.012, T(x, y, 0.83), 32, 6)
    cyl(it, "glass", 0.42, 0.5, T(x, y, 0.84), 24, r2=0.05)
    for k in range(7):
        a = k * 2.4
        sph(it, "glow_blue" if k % 3 else "glow_orange", 0.035, T(x + 0.25 * math.cos(a) * (k % 3 + 1) / 3, y + 0.25 * math.sin(a) * (k % 3 + 1) / 3, 0.95 + 0.04 * k), seg=8)

@part("stations")
def stations(it):
    # two side stations on the top (hull) wall: navigation and sensors, with stools
    for k, col in enumerate(("scr_green", "scr_amber")):
        x = X0 + 0.9 + k * 1.5
        y = Y0 - 0.45
        M = T(x, y, 0, rz=90)
        box(it, "panel", 0.5, 1.1, 0.8, M @ T(0, 0, 0.4), 0.03)
        box(it, "dark", 0.56, 1.12, 0.05, M @ T(-0.03, 0, 0.83, ry=-15), 0.02)
        box(it, col, 0.36, 0.9, 0.008, M @ T(-0.05, 0, 0.865, ry=-15), 0.0)
        box(it, "dark", 0.07, 1.0, 0.6, M @ T(0.22, 0, 1.2, ry=8), 0.02)
        box(it, col, 0.008, 0.9, 0.5, M @ T(0.184, 0, 1.2, ry=8), 0.0)
        cyl(it, "dark", 0.06, 0.45, T(x, y - 0.85, 0.0), 10)
        cyl(it, "blue_fab", 0.2, 0.08, T(x, y - 0.85, 0.45), 16)

@part("details")
def details(it):
    # fire extinguisher, first-aid box, cable bundles, a locker by the door, wall screens
    cyl(it, "glow_red", 0.09, 0.5, T(X0 + 0.2, Y1 + 0.45, 0.25), 12)
    cyl(it, "dark", 0.05, 0.12, T(X0 + 0.2, Y1 + 0.45, 0.75), 8)
    box(it, "white", 0.1, 0.4, 0.3, T(X0 + 0.14, Y0 - 0.7, 0.9), 0.02)
    box(it, "glow_green", 0.105, 0.12, 0.04, T(X0 + 0.14, Y0 - 0.7, 0.9), 0.0)
    box(it, "glow_green", 0.105, 0.04, 0.12, T(X0 + 0.14, Y0 - 0.7, 0.9), 0.0)
    for k in range(3):
        cyl(it, ["trim", "dark", "gold"][k], 0.025, 2.4, T(X0 + 1.2 + k * 0.06, Y1 + 0.1, 0.02) @ T(0, 0, 0, rx=-90), 8)
    box(it, "panel", 0.5, 0.5, 1.15, T(X0 + 3.4, Y1 + 0.32, 0.575), 0.02)
    box(it, "dark", 0.01, 0.46, 1.1, T(X0 + 3.4, Y1 + 0.57, 0.575), 0.0)
    box(it, "steel", 0.04, 0.04, 0.2, T(X0 + 3.55, Y1 + 0.58, 0.7), 0.01)

# --- build, render, paint ------------------------------------------------------------
def build():
    K.clear()
    obs = {}
    for name, fn in PARTS.items():
        it = Item("bridge_" + name)
        fn(it)
        obs[name] = it.obj()
    return obs

def cameras():
    scn = bpy.context.scene
    cams = {}
    span = (X1 - X0) + 1.2
    for name, (el, rx, ry) in {"top": (89.9, 1536, 1536), "34": (58.0, 1536, 1152)}.items():
        cd = bpy.data.cameras.new(name)
        cd.type = "ORTHO"
        cd.ortho_scale = span if name == "top" else span * 1.02
        cam = bpy.data.objects.new("cam_" + name, cd)
        scn.collection.objects.link(cam)
        e = math.radians(el)
        dist = 40.0
        cz = 0.5 if name == "34" else 0.0
        cam.location = (CX, CY - dist * math.cos(e), cz + dist * math.sin(e))
        cam.rotation_euler = (Vector((CX, CY, cz)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        cams[name] = (cam, rx, ry)
    return cams

def render_bases():
    obs = build()
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    sh = scn.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_shadows = True
    sh.shadow_intensity = 0.35
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    sh.show_object_outline = False
    scn.world = bpy.data.worlds.new("w")
    scn.world.color = (0.0, 0.0, 0.0)
    os.makedirs(PAINT, exist_ok=True)
    for name, (cam, rx, ry) in cameras().items():
        scn.camera = cam
        scn.render.resolution_x, scn.render.resolution_y = rx, ry
        scn.render.filepath = os.path.join(PAINT, "bridge_%s_base.png" % name)
        bpy.ops.render.render(write_still=True)
    print("BASES", PAINT)

KEEP = ("glass", "screen_", "glow_")              # these keep their own glow / see-through

def paint_and_export():
    obs = build()
    scn = bpy.context.scene
    cams = cameras()
    imgs = {}
    for name in cams:
        p = os.path.join(PAINT, "bridge_%s.png" % name)
        if not os.path.exists(p):
            raise SystemExit("missing painting " + p)
        imgs[name] = bpy.data.images.load(p)
    pm = {}
    for name in cams:
        m = bpy.data.materials.new("paint_bridge_" + name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = imgs[name]
        tex.extension = "EXTEND"
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.85
        bsdf.inputs["Metallic"].default_value = 0.0
        pm[name] = m
    bpy.context.view_layer.update()                # camera matrices must be live
    cam34 = cams["34"][0]
    view34 = (cam34.matrix_world.to_quaternion() @ Vector((0, 0, -1))).normalized()
    for ob in obs.values():
        me = ob.data
        idx = {}
        for name in cams:
            me.materials.append(pm[name])
            idx[name] = len(me.materials) - 1
        while me.uv_layers:                      # the paint map must be the only one
            me.uv_layers.remove(me.uv_layers[0])
        uv = me.uv_layers.new(name="UVMap")
        pick = {}
        for poly in me.polygons:
            mname = me.materials[poly.material_index].name
            if any(mname.startswith(k) for k in KEEP):
                for li in poly.loop_indices:
                    uv.data[li].uv = (0.0, 0.0)
                continue
            n = (ob.matrix_world.to_3x3() @ poly.normal).normalized()
            which = "top" if n.z > 0.45 or n.dot(-view34) < 0.08 else "34"
            poly.material_index = idx[which]
            pick[poly.index] = which
        for which in cams:                       # projection uses the scene's aspect
            cam, rx, ry = cams[which]
            scn.render.resolution_x, scn.render.resolution_y = rx, ry
            for poly in me.polygons:
                if pick.get(poly.index) != which:
                    continue
                for li in poly.loop_indices:
                    co = ob.matrix_world @ me.vertices[me.loops[li].vertex_index].co
                    v = world_to_camera_view(scn, cam, co)
                    uv.data[li].uv = (v.x, v.y)
        uv.active = True
        uv.active_render = True
    # one object for the game
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs.values():
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs["floor"]
    bpy.ops.object.join()
    room = bpy.context.view_layer.objects.active
    room.name = "S_BRIDGE"
    os.makedirs(OUT, exist_ok=True)
    K.export(room, os.path.join(OUT, "S_BRIDGE.glb"))
    print("PAINTED", os.path.join(OUT, "S_BRIDGE.glb"))

if __name__ == "__main__":
    if MODE == "paint":
        paint_and_export()
    else:
        render_bases()
