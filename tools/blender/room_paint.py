# Project Starward: paint-over for the other rooms of our ship S, a block of rooms at a time.
#
#   blender -b --factory-startup --python tools/blender/room_paint.py -- base <GROUP>
#       builds the rooms of the group (floor plates, detailed walls with door gaps, and
#       the kit items from room_fittings.json) and renders art/3d/paint/<group>_{top,34}_base.png
#   blender -b --factory-startup --python tools/blender/room_paint.py -- paint <GROUP>
#       projects art/3d/paint/<group>_{top,34}.png back onto the parts and exports one
#       art/3d/rooms/S_<ROOM>.glb per room (ship coordinates, placed at the ship's origin)
#
# Groups: aft (LAB, REACTOR, MEDBAY, O2), mid (QUARTERS, ENGINES, COMMS, WEAPONS, SHIELDS), bay (BAY).
# The cockpit (BRIDGE) has its own, more detailed script: cockpit_room.py.

import bpy, json, math, os, sys
from mathutils import Matrix, Vector
from bpy_extras.object_utils import world_to_camera_view

sys.path.insert(0, os.path.dirname(__file__))
import ship_kit as K
from ship_kit import T, box, cyl, Item
import cockpit_room as CR

ROOT = K.ROOT
PAINT = os.path.join(ROOT, "art", "3d", "paint")
OUT = os.path.join(ROOT, "art", "3d", "rooms")
MODE = K.ARGS[0] if K.ARGS else "base"
GROUP = K.ARGS[1] if len(K.ARGS) > 1 else "aft"
TILE = K.TILE
WH = K.WALL_H
GROUPS = {"aft": ["LAB", "REACTOR", "MEDBAY", "O2"],
          "mid": ["QUARTERS", "ENGINES", "COMMS", "WEAPONS", "SHIELDS"],
          "bay": ["BAY"]}

deck = json.load(open(os.path.join(ROOT, "src", "data", "decks.json")))["decks"]["S"]
FIT = json.load(open(os.path.join(ROOT, "src", "data", "room_fittings.json")))["rooms"]
ROOMS = deck["rooms"]
DOORS = [((d[0], d[1]), (d[2], d[3])) for d in deck["doors"]]

def room_of(tx, ty):
    for rn, (x, y, w, h) in ROOMS.items():
        if x <= tx < x + w and y <= ty < y + h:
            return rn
    return ""

def is_door(a, b):
    return (a, b) in DOORS or (b, a) in DOORS

def bxy(tx, ty):
    """deck tile corner (tx, ty) -> Blender xy"""
    return (tx * TILE, -ty * TILE)

def build_room(rn):
    x, y, w, h = ROOMS[rn]
    out = []
    it = Item("%s_floor" % rn)
    for i in range(w):
        for j in range(h):
            px, py = (x + i + 0.5) * TILE, -(y + j + 0.5) * TILE
            box(it, "dark", TILE - 0.04, TILE - 0.04, 0.05, T(px, py, -0.02), 0.0)
            box(it, "floor", TILE - 0.14, TILE - 0.14, 0.03, T(px, py, 0.012), 0.006)
            for k in range(4):
                box(it, "grate", 0.9, 0.04, 0.006, T(px, py - 0.5 + k * 0.33, 0.03), 0.0)
            box(it, "panel", 0.3, 0.3, 0.01, T(px + 0.62, py + 0.62, 0.03), 0.0)
    out.append(it.obj())
    # walls: each side of the room, with a gap where a door crosses it
    it = Item("%s_walls" % rn)
    sides = [((x, y), (1, 0), w, (0, -1)), ((x, y + h), (1, 0), w, (0, 0)),
             ((x, y), (0, 1), h, (-1, 0)), ((x + w, y), (0, 1), h, (0, 0))]
    for (sx, sy), (dx, dy), n, (ox, oy) in sides:
        gaps = []
        for k in range(n):
            # inside tile and outside tile across this edge
            if dx:
                tin = (sx + k, sy if oy == 0 and sy == y else sy - 1)
                tin = (sx + k, y) if sy == y else (sx + k, y + h - 1)
                tout = (tin[0], tin[1] - 1) if sy == y else (tin[0], tin[1] + 1)
            else:
                tin = (x, sy + k) if sx == x else (x + w - 1, sy + k)
                tout = (tin[0] - 1, tin[1]) if sx == x else (tin[0] + 1, tin[1])
            if is_door(tin, tout):
                gaps.append((k * TILE + 0.3, (k + 1) * TILE - 0.3))
        a = bxy(sx, sy)
        b = bxy(sx + dx * n, sy + dy * n)
        outer = all(room_of(*((sx + k, sy - 1) if (dx and sy == y) else (sx + k, sy) if dx else (sx - 1, sy + k) if sx == x else (sx, sy + k))) == "" for k in range(n))
        CR.wall_run(it, a, b, gaps=gaps, outer=outer)
    out.append(it.obj())
    # the room's kit items, placed as the game places them
    for k, f in enumerate(FIT.get(rn, [])):
        name = f["item"]
        if name not in K.LIB:
            continue
        it = Item("%s_%s_%d" % (rn, name, k))
        K.LIB[name](it)
        ob = it.obj()
        gx = (x + f["at"][0] * w) * TILE
        gy = (y + f["at"][1] * h) * TILE
        ob.matrix_world = T(gx, -gy, float(f.get("z", 0.0)), rz=float(f.get("rot", 0.0)))
        out.append(ob)
    bpy.context.view_layer.update()
    for ob in out:                                      # bake the placement into the mesh
        ob.data.transform(ob.matrix_world)
        ob.matrix_world = Matrix.Identity(4)
        ob["room"] = rn
    return out

def build():
    K.clear()
    obs = []
    for rn in GROUPS[GROUP]:
        obs += build_room(rn)
    return obs

def bounds():
    xs, ys = [], []
    for rn in GROUPS[GROUP]:
        x, y, w, h = ROOMS[rn]
        xs += [x * TILE, (x + w) * TILE]
        ys += [-y * TILE, -(y + h) * TILE]
    return min(xs), max(xs), min(ys), max(ys)

def cameras():
    scn = bpy.context.scene
    x0, x1, y0, y1 = bounds()
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    w, h = x1 - x0 + 1.2, y1 - y0 + 1.2
    cams = {}
    for name, el in (("top", 89.9), ("34", 58.0)):
        e = math.radians(el)
        vw = w
        vh = h * math.sin(e) + (WH + 0.6) * math.cos(e)
        big = max(vw, vh)
        rx, ry = (1536, int(round(1536 * vh / vw / 8)) * 8) if vw >= vh else (int(round(1536 * vw / vh / 8)) * 8, 1536)
        cd = bpy.data.cameras.new(name)
        cd.type = "ORTHO"
        cd.ortho_scale = big
        cam = bpy.data.objects.new("cam_" + name, cd)
        scn.collection.objects.link(cam)
        cz = 0.5 if name == "34" else 0.0
        cam.location = (cx, cy - 40.0 * math.cos(e), cz + 40.0 * math.sin(e))
        cam.rotation_euler = (Vector((cx, cy, cz)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        cams[name] = (cam, rx, ry)
    bpy.context.view_layer.update()
    return cams

def render_bases():
    build()
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    sh = scn.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_shadows = True
    sh.shadow_intensity = 0.35
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    scn.world = bpy.data.worlds.new("w")
    scn.world.color = (0.0, 0.0, 0.0)
    os.makedirs(PAINT, exist_ok=True)
    for name, (cam, rx, ry) in cameras().items():
        scn.camera = cam
        scn.render.resolution_x, scn.render.resolution_y = rx, ry
        scn.render.filepath = os.path.join(PAINT, "%s_%s_base.png" % (GROUP, name))
        bpy.ops.render.render(write_still=True)
        print("BASE", name, rx, ry)
    print("BASES", PAINT)

def paint_and_export():
    obs = build()
    scn = bpy.context.scene
    cams = cameras()
    pm = {}
    for name in cams:
        p = os.path.join(PAINT, "%s_%s.png" % (GROUP, name))
        if not os.path.exists(p):
            raise SystemExit("missing painting " + p)
        m = bpy.data.materials.new("paint_%s_%s" % (GROUP, name))
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(p)
        tex.extension = "EXTEND"
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.85
        bsdf.inputs["Metallic"].default_value = 0.0
        pm[name] = m
    cam34 = cams["34"][0]
    view34 = (cam34.matrix_world.to_quaternion() @ Vector((0, 0, -1))).normalized()
    for ob in obs:
        me = ob.data
        idx = {}
        for name in cams:
            me.materials.append(pm[name])
            idx[name] = len(me.materials) - 1
        while me.uv_layers:
            me.uv_layers.remove(me.uv_layers[0])
        uv = me.uv_layers.new(name="UVMap")
        pick = {}
        for poly in me.polygons:
            mname = me.materials[poly.material_index].name
            if any(mname.startswith(k) for k in CR.KEEP):
                for li in poly.loop_indices:
                    uv.data[li].uv = (0.0, 0.0)
                continue
            n = poly.normal
            which = "top" if n.z > 0.45 or n.dot(-view34) < 0.08 else "34"
            poly.material_index = idx[which]
            pick[poly.index] = which
        for which in cams:
            cam, rx, ry = cams[which]
            scn.render.resolution_x, scn.render.resolution_y = rx, ry
            for poly in me.polygons:
                if pick.get(poly.index) != which:
                    continue
                for li in poly.loop_indices:
                    v = world_to_camera_view(scn, cam, me.vertices[me.loops[li].vertex_index].co)
                    uv.data[li].uv = (v.x, v.y)
        uv.active = True
        uv.active_render = True
    os.makedirs(OUT, exist_ok=True)
    groups = {rn: [o for o in obs if o.get("room") == rn] for rn in GROUPS[GROUP]}
    for rn in GROUPS[GROUP]:
        mine = groups[rn]
        bpy.ops.object.select_all(action="DESELECT")
        for o in mine:
            o.select_set(True)
        bpy.context.view_layer.objects.active = mine[0]
        bpy.ops.object.join()
        room = bpy.context.view_layer.objects.active
        room.name = "S_" + rn
        K.export(room, os.path.join(OUT, "S_%s.glb" % rn))
        print("PAINTED", rn)

if __name__ == "__main__":
    if MODE == "paint":
        paint_and_export()
    else:
        render_bases()
