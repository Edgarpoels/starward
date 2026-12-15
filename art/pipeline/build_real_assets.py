"""Starward realistic look: builds the 3D assets for Godot (no downloads, all procedural).
Run:  blender -b -P build_real_assets.py -- <out_dir>
Writes: ship.glb, moon_terrain.glb, earth_albedo.png, earth_clouds.png, stars.png"""
import bpy, bmesh, sys, os, math
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)
bpy.ops.wm.read_factory_settings(use_empty=True)

# ------------------------------------------------------------------ noise
def vnoise2(n, cells, seed, m=None):
    m = m or n
    r = np.random.default_rng(seed).random((cells + 2, cells + 2))
    x = np.linspace(0, cells, m, endpoint=False)
    y = np.linspace(0, cells, n, endpoint=False)
    xi, yi = x.astype(int), y.astype(int)
    fx, fy = x - xi, y - yi
    sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = r[np.ix_(yi, xi)]; b = r[np.ix_(yi, xi + 1)]
    c = r[np.ix_(yi + 1, xi)]; d = r[np.ix_(yi + 1, xi + 1)]
    top = a + (b - a) * sx[None, :]
    bot = c + (d - c) * sx[None, :]
    return top + (bot - top) * sy[:, None]

def fbm2(n, base, octs, seed):
    out = np.zeros((n, n)); amp = 1.0; tot = 0
    for o in range(octs):
        out += vnoise2(n, base * 2 ** o, seed + o) * amp
        tot += amp; amp *= 0.5
    return out / tot

def vnoise3(p, cells, seed):
    """value noise on 3D points p (N,3) in [-1,1]"""
    lat = np.random.default_rng(seed).random((cells + 2,) * 3)
    q = (p + 1.0) * 0.5 * cells
    i = np.floor(q).astype(int); f = q - i
    s = f * f * (3 - 2 * f)
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (s[:, 0] if dx else 1 - s[:, 0]) * (s[:, 1] if dy else 1 - s[:, 1]) * (s[:, 2] if dz else 1 - s[:, 2])
                out = out + w * lat[i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz]
    return out

def fbm3(p, base, octs, seed):
    out = 0; amp = 1.0; tot = 0
    for o in range(octs):
        out = out + vnoise3(p, base * 2 ** o, seed + o) * amp
        tot += amp; amp *= 0.5
    return out / tot

def save_png(arr, name):
    """arr: (h, w, 3|4) float 0..1, row 0 = top"""
    h, w, ch = arr.shape
    if ch == 3:
        arr = np.concatenate([arr, np.ones((h, w, 1))], axis=2)
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(np.ascontiguousarray(arr[::-1]).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name)
    img.file_format = "PNG"
    img.save()
    return img

def hexc(h):
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])

# ------------------------------------------------------------------ Earth
def earth_maps(W=4096, H=2048):
    lon = (np.arange(W) + 0.5) / W * 2 * np.pi - np.pi
    lat = np.pi / 2 - (np.arange(H) + 0.5) / H * np.pi
    LON, LAT = np.meshgrid(lon, lat)
    p = np.stack([np.cos(LAT) * np.cos(LON), np.sin(LAT), np.cos(LAT) * np.sin(LON)], -1).reshape(-1, 3)
    warp = fbm3(p, 2, 3, 50)
    p2 = p + 0.35 * (warp - 0.5)[:, None]
    land = fbm3(np.clip(p2, -1, 1), 2, 7, 10).reshape(H, W)
    land = (land - land.mean()) / land.std()
    alat = np.abs(LAT)
    sea = land < 0.55
    col = np.zeros((H, W, 3))
    depth = np.clip((0.55 - land) / 0.5, 0, 1)[..., None] ** 0.7
    col[:] = hexc("#1d5f94") * (1 - depth) + hexc("#071b42") * depth
    dry = fbm3(p, 4, 5, 30).reshape(H, W)
    desert = np.clip((1 - np.abs(alat - 0.4) / 0.25) * 0.9 + (dry - 0.5) * 6.0 - 0.35, 0, 1)[..., None]
    hi = np.clip((land - 0.55) / 1.5, 0, 1)[..., None]
    green = hexc("#2d5a24") * (1 - hi) + hexc("#5a5a3a") * hi
    tropic = np.clip(1 - alat / 0.35, 0, 1)[..., None]
    green = green * (1 - tropic) + hexc("#1f4a1c") * tropic
    lnd = green * (1 - desert) + (hexc("#c2a06a") * 0.8 + hexc("#a87c4a") * 0.2) * desert
    col = np.where(sea[..., None], col, lnd)
    ice = np.clip((alat - 1.25 + (dry - 0.5) * 0.3) / 0.03, 0, 1)[..., None]
    col = col * (1 - ice) + hexc("#eef2f6") * ice
    save_png(np.clip(col, 0, 1), "earth_albedo.png")
    # clouds
    cw = fbm3(p, 3, 3, 70)
    pc = np.clip(p + 0.5 * (cw - 0.5)[:, None], -1, 1) * np.array([0.55, 1.0, 0.55])
    cl = fbm3(pc, 5, 7, 80).reshape(H, W)
    fine = fbm3(np.clip(p * np.array([0.5, 1, 0.5]), -1, 1), 24, 4, 85).reshape(H, W)
    band = 0.5 + 0.5 * np.cos(LAT * 6.0)          # cloud belts (ITCZ, mid-lat storms)
    cl = cl + 0.08 * band
    a = np.clip((cl - 0.5) / 0.14, 0, 1) ** 1.5 * np.clip(0.4 + fine, 0, 1)
    cloud = np.ones((H, W, 4)); cloud[..., 3] = a
    save_png(cloud, "earth_clouds.png")
    both = col * (1 - a[..., None]) + np.array([0.97, 0.97, 0.98]) * a[..., None]
    save_png(np.clip(both, 0, 1), "earth_full.png")

# ------------------------------------------------------------------ stars sky
def stars(W=4096, H=2048):
    img = np.zeros((H, W, 3))
    n = 9000
    xs = rng.integers(0, W, n); ys = rng.integers(0, H, n)
    mag = rng.random(n) ** 6
    tint = np.stack([np.ones(n), 0.9 + 0.1 * rng.random(n), 0.8 + 0.2 * rng.random(n)], -1)
    tint = np.where(rng.random(n)[:, None] < 0.5, tint, tint[:, ::-1])
    img[ys, xs] = tint * (0.08 + 0.92 * mag)[:, None]
    # a faint milky band
    y = np.arange(H)[:, None]; x = np.arange(W)[None, :]
    band = np.exp(-((y - H * 0.5 - 300 * np.sin(x / W * 2 * np.pi)) / 160.0) ** 2)
    neb = fbm2(H, 16, 5, 90)[:, :1].repeat(1, 1)
    neb = vnoise2(H, 24, 91, W) * 0.6 + vnoise2(H, 96, 92, W) * 0.4
    img += (band * neb * 0.05)[..., None] * hexc("#9aa8c8")
    save_png(np.clip(img, 0, 1), "stars.png")

# ------------------------------------------------------------------ materials
def mat(name, base, metal=0.0, rough=0.5, tex=None, normal=None, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*[c ** 2.2 for c in hexc(base)], 1)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    if tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = tex
        m.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    if normal:
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = normal
        t.image.colorspace_settings.name = "Non-Color"
        nm = m.node_tree.nodes.new("ShaderNodeNormalMap")
        m.node_tree.links.new(t.outputs["Color"], nm.inputs["Color"])
        m.node_tree.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*hexc(emit), 1)
        bsdf.inputs["Emission Strength"].default_value = 4.0
    return m

SHIP = []
def put(obj, m, smooth=True):
    obj.data.materials.append(m)
    if smooth:
        for poly in obj.data.polygons:
            poly.use_smooth = True
    SHIP.append(obj)
    return obj

def cyl(r, length, loc, m, verts=48, rot=(0, 90, 0), smooth=True, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=length, location=loc,
                                            rotation=[math.radians(a) for a in rot])
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=length, location=loc,
                                        rotation=[math.radians(a) for a in rot], end_fill_type="NOTHING")
    o = bpy.context.object
    if smooth:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    return put(o, m, False)

def box(size, loc, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=[math.radians(a) for a in rot])
    o = bpy.context.object; o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return put(o, m, False)

def crumple(obj, amount, cuts=10):
    bm = bmesh.new(); bm.from_mesh(obj.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        v.co += v.normal * (rng.random() - 0.5) * amount
    bm.to_mesh(obj.data); bm.free()
    for p in obj.data.polygons:
        p.use_smooth = True

def build_ship():
    white = mat("hull_white", "#d9dcdd", 0.15, 0.45)
    panel = mat("hull_panel", "#b8bcbe", 0.3, 0.55)
    dark = mat("dark_metal", "#3a3d42", 0.5, 0.4)
    steel = mat("steel", "#9aa0a8", 0.5, 0.35)
    gold = mat("gold_foil", "#d9a640", 0.55, 0.3)
    silver = mat("silver_foil", "#c9ccd0", 0.5, 0.25)
    black = mat("black_kapton", "#151618", 0.2, 0.6)
    cells_img = np.zeros((256, 1024, 3))
    cells_img[:] = hexc("#14224a")
    cells_img[::32, :] = hexc("#8a9ab8"); cells_img[:, ::32] = hexc("#8a9ab8")
    cells_img[:, 1::32] = hexc("#2c3e70")
    solar = mat("solar_cells", "#ffffff", 0.3, 0.25, tex=save_png(cells_img, "solar_cells.png"))
    # x = ship axis, engine at -x
    cyl(1.25, 3.2, (0, 0, 0), white)                                   # service module
    for x in (-1.45, -0.5, 0.5, 1.45):
        cyl(1.28, 0.08, (x, 0, 0), panel)                                # ribs
    for k in range(8):
        a = k * math.pi / 4
        box((2.8, 0.06, 0.32), (0, 1.27 * math.cos(a), 1.27 * math.sin(a)), panel, rot=(math.degrees(a), 0, 0))
    o = cyl(1.32, 1.9, (2.6, 0, 0), gold, verts=8, smooth=False)       # foil-wrapped bay
    crumple(o, 0.035, 18)
    o = cyl(1.0, 0.5, (3.8, 0, 0), silver, verts=8, smooth=False); crumple(o, 0.025, 12)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        box((1.2, 0.5, 0.7), (2.7, 1.45 * math.cos(a), 1.45 * math.sin(a)), black, rot=(math.degrees(a), 0, 0))
    cyl(0.85, 1.8, (5.0, 0, 0), white)                                  # crew capsule
    cyl(0.85, 1.1, (6.45, 0, 0), white, r2=0.45)                         # nose taper
    cyl(0.5, 0.25, (7.1, 0, 0), steel)                                  # docking ring
    cyl(0.32, 0.4, (7.35, 0, 0), dark)
    cyl(0.9, 0.12, (4.1, 0, 0), panel)
    cyl(0.75, 0.5, (-1.85, 0, 0), dark)                                 # thrust structure
    cyl(0.35, 2.0, (-3.0, 0, 0), dark, r2=1.05, rot=(0, -90, 0))      # engine bell
    cyl(0.36, 0.3, (-2.05, 0, 0), steel)
    # truss arms + radiators
    for s in (1, -1):
        cyl(0.05, 2.4, (0.2, s * 2.4, 0), steel, verts=8, rot=(90, 0, 0))
        p = box((1.6, 5.0, 0.04), (0.2, s * 6.1, 0), solar)              # solar wing
        box((1.66, 0.06, 0.06), (0.2, s * 3.6, 0), steel)
        box((1.66, 0.06, 0.06), (0.2, s * 8.6, 0), steel)
        box((0.04, 5.0, 0.06), (1.03, s * 6.1, 0), steel)
        box((0.04, 5.0, 0.06), (-0.63, s * 6.1, 0), steel)
        box((1.2, 0.03, 1.8), (-0.6, 0, s * 1.9), silver)                  # radiator fins
    # dish antenna on a boom
    cyl(0.04, 1.6, (1.4, 0, 1.9), steel, verts=8, rot=(0, 0, 0))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.7, location=(1.4, 0, 2.9), segments=48, ring_count=24)
    d = bpy.context.object; d.scale = (1, 1, 0.25); bpy.ops.object.transform_apply(scale=True)
    bm = bmesh.new(); bm.from_mesh(d.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > 0.01], context="VERTS")
    bm.to_mesh(d.data); bm.free()
    d.location.z = 3.1; put(d, white)
    print("DISH", d.location)
    cyl(0.03, 0.5, (1.4, 0, 3.0), steel, verts=8, rot=(0, 0, 0))
    # RCS quads
    for x in (1.2, -1.2):
        for k in range(4):
            a = k * math.pi / 2
            box((0.25, 0.25, 0.18), (x, 1.32 * math.cos(a), 1.32 * math.sin(a)), dark, rot=(math.degrees(a), 0, 0))
    # small details: handrails, lights
    for k in range(6):
        box((0.6, 0.03, 0.03), (5.0, 0.88 * math.cos(k), 0.88 * math.sin(k)), mat("rail", "#e0b23e", 0.5, 0.4))
    box((0.08, 0.08, 0.08), (6.9, 0.52, 0), mat("nav_green", "#3da24b", 0, 0.5, emit="#3da24b"))
    box((0.08, 0.08, 0.08), (6.9, -0.52, 0), mat("nav_red", "#d03020", 0, 0.5, emit="#d03020"))
    bpy.ops.object.select_all(action="DESELECT")
    for o in SHIP:
        o.select_set(True)
    bpy.context.view_layer.objects.active = SHIP[0]
    bpy.ops.object.join()
    ship = bpy.context.object; ship.name = "Ship"
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "ship.glb"), export_format="GLB", use_selection=True,
                              export_apply=True)
    bpy.ops.object.delete()

# ------------------------------------------------------------------ Moon terrain
def build_moon(N=2048, SIZE=60000.0, R=55000.0):
    h = (fbm2(N, 8, 8, 200) - 0.5) * 220.0
    h += (vnoise2(N, 3, 210) - 0.5) * 250.0
    alb = 0.42 + (fbm2(N, 5, 6, 220) - 0.5) * 0.25
    mare = vnoise2(N, 2, 230)
    alb -= np.clip((mare - 0.55) * 1.2, 0, 0.18)
    px = SIZE / N
    count = 1400
    radii = 120.0 * (1 - rng.random(count)) ** -0.8
    radii = np.clip(radii, 120, 7000)
    for r in sorted(radii, reverse=True):
        cx, cy = rng.random(2) * N
        rp = r / px
        ext = int(rp * 3.5) + 2
        x0, x1 = int(max(cx - ext, 0)), int(min(cx + ext, N))
        y0, y1 = int(max(cy - ext, 0)), int(min(cy + ext, N))
        if x1 <= x0 or y1 <= y0:
            continue
        yy, xx = np.mgrid[y0:y1, x0:x1]
        d = np.hypot(xx - cx, yy - cy) / rp
        depth = 0.2 * r if r < 1500 else 0.1 * r
        bowl = np.where(d < 1, (d * d - 1) * depth, 0)
        rim = 0.05 * r * np.exp(-((d - 1) / 0.22) ** 2) * (1 + 0.3 * (vnoise2(y1 - y0, 6, int(r * 10), x1 - x0) - 0.5))
        ejecta = 0.012 * r * np.exp(-np.clip(d - 1, 0, None) * 2.5) * (d > 1)
        local = h[y0:y1, x0:x1]
        h[y0:y1, x0:x1] = local * np.clip(d, 0.4, 1) + bowl + rim + ejecta
        if r > 900:   # fresh bright ejecta
            alb[y0:y1, x0:x1] += 0.07 * np.clip(1 - (d - 1) / 2.4, 0, 1) ** 2 * (d > 0.9) * (rng.random() > 0.6)
    # normal map
    gy, gx = np.gradient(h, px)
    nrm = np.stack([-gx, gy, np.ones_like(h)], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    save_png(nrm * 0.5 + 0.5, "moon_normal.png")
    save_png(np.repeat(np.clip(alb, 0, 1)[..., None], 3, -1) * hexc("#e6e2da"), "moon_albedo.png")
    # mesh: 384 grid with curvature
    M = 384
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=M - 1, y_subdivisions=M - 1, size=SIZE, calc_uvs=True)
    g = bpy.context.object
    co = np.zeros(len(g.data.vertices) * 3)
    g.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    u = np.clip(((co[:, 0] / SIZE) + 0.5) * (N - 1), 0, N - 1).astype(int)
    v = np.clip((0.5 - (co[:, 1] / SIZE)) * (N - 1), 0, N - 1).astype(int)
    co[:, 2] = h[v, u] - (co[:, 0] ** 2 + co[:, 1] ** 2) / (2 * R)
    g.data.vertices.foreach_set("co", co.ravel())
    for p in g.data.polygons:
        p.use_smooth = True
    m = mat("moon_regolith", "#ffffff", 0.0, 0.95,
            tex=bpy.data.images.load(os.path.join(OUT, "moon_albedo.png")),
            normal=bpy.data.images.load(os.path.join(OUT, "moon_normal.png")))
    g.data.materials.append(m)
    g.name = "MoonTerrain"
    bpy.ops.object.select_all(action="DESELECT"); g.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "moon_terrain.glb"), export_format="GLB", use_selection=True)

build_ship()
stars()
earth_maps()
build_moon()
print("REAL_ASSETS_DONE", OUT)
