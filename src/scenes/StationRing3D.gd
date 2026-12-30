extends Control
## Earth Orbital Spaceport as one dark drum station (owner, 21 Dec: "a round station", calm, quiet,
## spacious; our own design). In the middle a glass atrium with Earth turning slowly below it; round it
## a walk ring; off the ring six wedges (docks, hangar, trade, operations, personnel, crew quarters),
## each door glowing as you come near. The HD-2D camera (pitch 52°, fov 30) stands over the atrium
## and looks out past the captain, turning with them, so the ring always curves away.
##
## StarportDeck keeps every room panel and the names the tutorial reads: `px` (distance walked round
## the ring) and `open_door`. This node only draws and walks: walk(), walk_to(), door_near(), pick().
##
## Earth: a PlanetShade sprite (planet.gdshader, as every planet) drawn behind the transparent 3D view,
## so it shows through the glass floor of the atrium.

const UI = preload("res://src/scenes/ui_kit.gd")
const EnvMaterials = preload("res://src/render/EnvMaterials.gd")
const EnvKit = preload("res://src/render/EnvKit.gd")
const F3 = preload("res://src/render/Fighter3D.gd")
const PortProps = preload("res://src/render/PortProps.gd")
const PortArt = preload("res://src/render/PortArt.gd")        # the owner's set E pictures
const Fig3D = preload("res://src/render/Fig3D.gd")

const R_IN := 9.0           # the atrium's glass edge (a low rail)
const R_OUT := 13.0         # the ring's outer wall: the walk ring is 4 m wide
const R_MID := 11.0         # the walking line
const R_W := 23.0           # how far the wedges reach
const WEDGE_HALF := 21.0    # degrees either side of a wedge's door
const DOOR_W := 3.2         # m, the door gap in the ring wall
const WALL_H := 2.5
const WALK_MS := 1.7        # m/s, a brisk walk
const RUN_MULT := 2.1
const PX_PER_M := 30.0      # `px` (the tutorial's walk counter) grows 30 a metre
const PITCH := 52.0
const R_SHOP := R_OUT + 3.6   # the shops between the doors: open fronts on the ring, a wall behind
const STYLE := "starport"

var doors: Array = []       # {id, name, ang (deg)} from StarportDeck.DOORS
var vp: SubViewport
var view: TextureRect
var world: Node3D
var cam: Camera3D
var captain: Node3D
var officers: Array = []    # {fig, ang, r, door}
var signs: Array = []        # [node, its yaw on the wall]: they turn a little towards whoever is reading
var door_fx := {}           # id -> {mat_frame, mat_floor, label, light}
var ang := 0.0              # the captain's angle round the ring, radians (0 = +x, clockwise seen from above)
var px := 0.0               # metres walked × PX_PER_M, signed: the tutorial watches it grow
var target := INF           # walk_to: the angle to stop at (INF = none)
var heading_dir := 1.0      # +1 walking clockwise, −1 anticlockwise
var speed := 0.0
var turn_left := 0.0         # rad still to turn after setting off the other way
var cam_ang := 0.0
var peek := 0.0              # 0..1: how far the view has leant in through the door the captain stands at
var drag_yaw := 0.0         # touch drag: turns the view a little either way
var earth: Sprite2D
var earth_spin := 0.0
var t := 0.0
var walk_dist := 0.0
var rad := R_MID            # how far out from the middle the captain stands (the stick walks anywhere on the ring floor)
var face_vec := Vector3.ZERO   # stick walking: the way the captain faces (ZERO: along the ring)
var frame_dir := 0.0        # stick walking: which way "up" on the stick pointed when it was first pushed
var back_t := 0.0           # seconds walked towards the camera: after a moment the camera comes round
var pushing_out := false    # the stick is pressing the captain against the outer wall (a doorway there opens)
const R_WALK_IN := R_IN + 0.7
const R_WALK_OUT := R_OUT - 0.7

func setup(door_list: Array, rect: Rect2) -> void:
	doors = door_list
	position = rect.position
	size = rect.size
	clip_contents = true                              # the 3D never spills over the strip below
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop()
	vp = SubViewport.new()
	vp.size = Vector2i(int(rect.size.x * 2.0), int(rect.size.y * 2.0))
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.own_world_3d = true
	add_child(vp)
	view = TextureRect.new()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE      # first: the 2× texture must not set the size
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture = vp.get_texture()
	view.size = rect.size
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	world = Node3D.new()
	vp.add_child(world)
	_environment()
	_build()
	_people()
	_walkers()
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.far = 400.0
	world.add_child(cam)
	ang = deg_to_rad(float(_door("airlock").get("ang", 0.0))) + deg_to_rad(14.0)     # arrive by the docks
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ringang="):                 # recordings: stand at this angle (degrees)
			ang = deg_to_rad(float(arg.substr(10)))
	cam_ang = ang
	_place_captain(0.0)
	_place_cam(1.0)

# --- the world ---------------------------------------------------------------------------------------

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.93, 1.0)     # bright and welcoming (owner, 22 Dec)
	env.ambient_light_energy = 0.36
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	we.environment = env
	world.add_child(we)
	# a cool, soft key from high over the atrium: no hard shadows, the lamps do the rest
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.96, 0.88)
	key.light_energy = 0.42 if UI.on_touch() else 0.26      # (a light with shadows is added on top, and reads brighter)
	key.rotation = Vector3(deg_to_rad(-58.0), deg_to_rad(38.0), 0.0)
	if not UI.on_touch():                 # one sun with shadows: things stand on the floor (not on phones: too dear)
		key.shadow_enabled = true
		key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		key.directional_shadow_max_distance = 34.0
		key.shadow_opacity = 0.7
		key.shadow_blur = 1.4
	world.add_child(key)

static func ring_xf(a: float, r: float, y: float = 0.0) -> Vector3:
	return Vector3(cos(a) * r, y, sin(a) * r)

## an annular sector of floor (r0..r1, a0..a1 rad) as one mesh, uv in 2 m tiles of world space
static func annulus(r0: float, r1: float, a0: float, a1: float, y: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(2, int(ceil((a1 - a0) * r1 / 1.5)))
	for k in n:
		var u0 := lerpf(a0, a1, float(k) / n)
		var u1 := lerpf(a0, a1, float(k + 1) / n)
		var p := [ring_xf(u0, r0, y), ring_xf(u0, r1, y), ring_xf(u1, r1, y), ring_xf(u1, r0, y)]
		for i in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = p[i]
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z) * 0.5)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi

## a wall following an arc (or a straight run when a0 == a1 is not used): quads with both faces
static func wall_arc(r: float, a0: float, a1: float, h: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(1, int(ceil(absf(a1 - a0) * r / 1.5)))
	var s0 := 0.0
	for k in n:
		var u0 := lerpf(a0, a1, float(k) / n)
		var u1 := lerpf(a0, a1, float(k + 1) / n)
		var p0 := ring_xf(u0, r)
		var p1 := ring_xf(u1, r)
		var len := p0.distance_to(p1)
		_quad(st, p0, p1, h, s0, s0 + len)
		s0 += len
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi

static func wall_line(p0: Vector3, p1: Vector3, h: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, p0, p1, h, 0.0, p0.distance_to(p1))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi

static func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, h: float, s0: float, s1: float) -> void:
	var up := Vector3(0, h, 0)
	var nrm := (p1 - p0).cross(Vector3.UP).normalized()
	for face in [1.0, -1.0]:
		var q := [p0, p1, p1 + up, p0 + up]
		var uv := [Vector2(s0, h), Vector2(s1, h), Vector2(s1, 0), Vector2(s0, 0)]
		var order := [0, 1, 2, 0, 2, 3] if face > 0 else [0, 2, 1, 0, 3, 2]
		for i in order:
			st.set_normal(nrm * face)
			st.set_uv(uv[i] * 0.5)
			st.add_vertex(q[i])

func _mat(slot: String) -> Material:
	var m: Material = EnvMaterials.material(STYLE, slot)
	return m if m else StandardMaterial3D.new()

func _glow(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col * 0.3
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	return m

func _brass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.47, 0.22)
	m.metallic = 0.45
	m.roughness = 0.45
	m.emission_enabled = true
	m.emission = Color(0.5, 0.36, 0.15)
	m.emission_energy_multiplier = 0.16
	return m

func _slab(at: Vector3, dims: Vector3, yaw: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = dims
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	mi.rotation.y = yaw
	world.add_child(mi)
	return mi

## a name on an enamel plate in a brass frame, fixed to the building and leaning a little towards the walk
func _sign(text: String, a: float, r: float, y: float, w: float, col: Color, size: int) -> Label3D:
	var yaw := -a - PI * 0.5
	var root := Node3D.new()
	root.position = ring_xf(a, r, y)
	root.rotation = Vector3(-0.42, yaw, 0.0)
	world.add_child(root)
	signs.append([root, yaw])
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color(0.07, 0.13, 0.11)
	plate.roughness = 0.35
	for part in [[Vector3(w + 0.1, 0.62, 0.05), _brass(), 0.0], [Vector3(w, 0.52, 0.06), plate, 0.02]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		mi.mesh = bm
		mi.material_override = part[1]
		mi.position.z = part[2]
		root.add_child(mi)
	var lb := Label3D.new()
	lb.text = text
	lb.font_size = size
	lb.pixel_size = 0.0075
	lb.width = w / 0.0075
	lb.modulate = col
	lb.outline_size = 0
	lb.position.z = 0.06
	root.add_child(lb)
	return lb

func _door(id: String) -> Dictionary:
	for d in doors:
		if String(d["id"]) == id:
			return d
	return {}

func _build() -> void:
	var floor_m := _mat("floor")
	var wall_m: Material = _mat("wall").duplicate()
	if wall_m is StandardMaterial3D:
		(wall_m as StandardMaterial3D).uv1_scale = Vector3(1.0, 2.0 / WALL_H, 1.0)     # one picture, floor to ceiling
	var trim_m := _mat("trim")
	# the walk ring, in 30° pieces (so each lamp lights only the floor near it: 8 lights per object)
	for k in 12:
		var a0 := deg_to_rad(30.0 * k)
		world.add_child(annulus(R_IN, R_OUT, a0, a0 + deg_to_rad(30.0), 0.0, floor_m))
	# the atrium: a faint glass disc with a lit rim, Earth below it (drawn behind the view)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.55, 0.75, 1.0, 0.07)
	glass.roughness = 0.05
	glass.metallic_specular = 0.9
	world.add_child(annulus(0.0, R_IN, 0.0, TAU, -0.02, glass))
	var rail := _glow(Color(0.86, 0.72, 0.42), 0.35)
	var rim := wall_arc(R_IN, 0.0, TAU, 0.9, trim_m)
	world.add_child(rim)
	world.add_child(_strip_arc(R_IN + 0.05, 0.0, TAU, 0.92, rail))
	world.add_child(_strip_arc(R_OUT - 0.06, 0.0, TAU, 0.02, _brass()))
	# the ring's outer wall, with a door gap at each wedge
	var gaps: Array = []
	for d in doors:
		var da := deg_to_rad(float(d["ang"]))
		var half := (DOOR_W * 0.5) / R_OUT
		gaps.append([da - half, da + half])
	gaps.sort_custom(func(x, y): return x[0] < y[0])
	for k in gaps.size():
		var s: float = gaps[k][1]
		var e: float = gaps[(k + 1) % gaps.size()][0] + (TAU if k == gaps.size() - 1 else 0.0)
		var edge := 0.3 / R_OUT                    # a pillar's width beside each door, then the open shop front
		world.add_child(wall_arc(R_OUT, s, s + edge, WALL_H, wall_m))
		world.add_child(wall_arc(R_OUT, e - edge, e, WALL_H, wall_m))
	# the wedges
	for d in doors:
		_wedge(d, floor_m, wall_m)
	# the station's body round the corridors: plated roof at wall height (the walls' own painted
	# texture), open over each corridor so you see down into it, and a plated outer edge
	var roof_m: Material = _mat("roof").duplicate()     # a copy: the kit's material is shared
	if roof_m is StandardMaterial3D:
		(roof_m as StandardMaterial3D).albedo_color = Color(0.13, 0.15, 0.16)     # the hull outside: near black against space, so the lit ring is what you see
		(roof_m as StandardMaterial3D).uv1_scale = Vector3.ONE * 0.6
	var shop_m: Material = floor_m.duplicate()           # the shops: warm boards against the ring's pale plates
	if shop_m is StandardMaterial3D:
		(shop_m as StandardMaterial3D).albedo_color = Color(0.86, 0.68, 0.5)
	var spans: Array = []
	for d in doors:
		var da := deg_to_rad(float(d["ang"]))
		var hw := (DOOR_W * 0.5 + 0.3) / R_OUT
		spans.append([da - hw, da + hw])
		world.add_child(annulus(R_OUT + CORR_L, R_W, da - hw, da + hw, WALL_H, roof_m))   # behind the corridor's end
	spans.sort_custom(func(x, y): return x[0] < y[0])
	for k in spans.size():
		var s0: float = spans[k][1]
		var e0: float = spans[(k + 1) % spans.size()][0] + (TAU if k == spans.size() - 1 else 0.0)
		world.add_child(annulus(R_SHOP, R_W, s0, e0, WALL_H, roof_m))
		world.add_child(annulus(R_OUT, R_SHOP, s0, e0, 0.0, shop_m))
		world.add_child(wall_arc(R_SHOP, s0, e0, WALL_H, wall_m))
	world.add_child(wall_arc(R_W, 0.0, TAU, WALL_H, wall_m))
	# lamps along the ring between the doors: soft pools, no shadows (the phone budget)
	for k in doors.size():
		var a := deg_to_rad(float(doors[k]["ang"]) + 180.0 / doors.size())
		_lamp(ring_xf(a, R_OUT + 1.0, 2.6), Color(1.0, 0.88, 0.72), 1.1, 8.5)     # warm pools along the ring
	_furnish()
	# a soft warm glow on the floor along the atrium rail, and a cool one under the glass edge
	var under := _glow(Color(1.0, 0.75, 0.5), 0.35)
	under.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	under.albedo_color = Color(1.0, 0.75, 0.5, 0.22)
	under.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	world.add_child(annulus(R_IN, R_IN + 0.9, 0.0, TAU, 0.012, under))
	var below := _glow(Color(0.4, 0.7, 1.0), 0.5)
	below.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	below.albedo_color = Color(0.4, 0.7, 1.0, 0.25)
	below.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	world.add_child(annulus(R_IN - 1.2, R_IN, 0.0, TAU, -0.05, below))

## a shop in every space between two doors, lamp posts at their corners, benches along the glass, and
## something to see in each corridor
func _furnish() -> void:
	var by := doors.duplicate()
	by.sort_custom(func(x, y): return float(x["ang"]) < float(y["ang"]))
	var art := PortArt.new()
	var pictures: Array = []
	for k in by.size():
		var a := deg_to_rad(float(by[k]["ang"]) + 180.0 / by.size())
		var shop: Dictionary = PortProps.BAYS[k % PortProps.BAYS.size()]
		var p := PortProps.new()
		p.at(0.0, -(R_OUT - R_IN - 0.42))
		p.bench()
		var mi := _prop(p)
		mi.position = ring_xf(a, R_OUT)
		mi.rotation.y = PI * 0.5 - a
		shops.append({"ang": a, "shop": shop, "node": mi})
		for e in shop["props"] + [["lamp", -3.9, 0.3, 0.5], ["lamp", 3.9, 0.3, 0.5]]:
			art.stand(String(e[0]), mi.transform * Vector3(-float(e[1]), 0, float(e[2])), float(e[3]))
		for e in shop["walls"]:
			var wa := a + float(e[1]) / R_SHOP
			pictures.append([e[0], ring_xf(wa, R_SHOP - 0.06, 0.95), Vector3(-sin(wa), 0, cos(wa)), 1.95])
		_sign(String(shop["sign"]), a, R_SHOP - 0.12, WALL_H + 0.2, 2.6, shop["col"], 40)
	for d in doors:
		var da := deg_to_rad(float(d["ang"]))
		for e in PortProps.LANDMARKS.get(String(d["id"]), []):
			art.stand(String(e[0]), ring_xf(da, R_OUT + float(e[2])) + Vector3(-sin(da), 0, cos(da)) * float(e[1]), float(e[3]))
	art.finish(world)
	world.add_child(PortArt.wall_pictures(pictures))

func _prop(p: RefCounted) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = p.build()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)
	return mi

var shops: Array = []          # {ang, shop (PortProps.BAYS), node}

func _strip_arc(r: float, a0: float, a1: float, y: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(4, int(ceil(absf(a1 - a0) * r / 1.0)))
	for k in n:
		var u0 := lerpf(a0, a1, float(k) / n)
		var u1 := lerpf(a0, a1, float(k + 1) / n)
		var p := [ring_xf(u0, r - 0.04, y), ring_xf(u0, r + 0.04, y), ring_xf(u1, r + 0.04, y), ring_xf(u1, r - 0.04, y)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p[i])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _lamp(at: Vector3, col: Color, e: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = col
	l.light_energy = e
	l.omni_range = rng
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	world.add_child(l)
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.035            # a pin of light, no floating ball
	sm.height = 0.07
	bulb.mesh = sm
	bulb.material_override = _glow(col, 3.0)
	bulb.position = at
	world.add_child(bulb)
	return l

## one door: the lit arch in the ring wall and a short corridor behind it, textured floor and walls,
## ending in a closed inner door lit in the wedge's colour. No furnished rooms: the door opens a scene.
const CORR_L := 5.0          # m, how far the corridor runs back from the ring wall
func _wedge(d: Dictionary, floor_m: Material, wall_m: Material) -> void:
	var da := deg_to_rad(float(d["ang"]))
	var hw := (DOOR_W * 0.5 + 0.3) / R_OUT
	var a0 := da - hw
	var a1 := da + hw
	var r_end := R_OUT + CORR_L
	world.add_child(annulus(R_OUT, r_end, a0, a1, 0.0, floor_m))
	world.add_child(wall_line(ring_xf(a0, R_OUT), ring_xf(a0, r_end), WALL_H, wall_m))
	world.add_child(wall_line(ring_xf(a1, R_OUT), ring_xf(a1, r_end), WALL_H, wall_m))
	var end_m: Material = _mat("trim").duplicate()       # seen from the ring side: draw both faces
	if end_m is BaseMaterial3D:
		(end_m as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		var em := end_m as StandardMaterial3D
		if em:                      # its lit face points away: let its own painted plates glow faintly
			em.emission_enabled = true
			em.emission_texture = em.albedo_texture
			em.emission = Color(0.42, 0.44, 0.5)
			em.emission_energy_multiplier = 0.22
	if String(d["id"]) == "quarters" and end_m is StandardMaterial3D:
		(end_m as StandardMaterial3D).albedo_color = Color(0.85, 0.66, 0.4)     # brass over the painted trim
		(end_m as StandardMaterial3D).metallic = 0.7
		(end_m as StandardMaterial3D).emission = Color(0.5, 0.38, 0.2)
	world.add_child(wall_arc(r_end, a0, a1, WALL_H, end_m))
	var col: Color = d.get("col", Color(1.0, 0.82, 0.5))
	var light := _lamp(ring_xf(da, R_OUT + CORR_L * 0.5, 2.3), col.lerp(Color(1.0, 0.85, 0.65), 0.55), 1.3, 7.5)
	# the door: a clean lit arch in the wedge's own colour and one band across the threshold
	var half := (DOOR_W * 0.5) / R_OUT
	var fm := _glow(col, 0.4)
	fm.albedo_color = col * 0.6
	# brass posts and a beam, with a thin line of the station's own colour let into them
	var brass := _brass()
	var yaw := -da + PI * 0.5
	for sgn in [-1.0, 1.0]:
		var foot := ring_xf(da + sgn * half, R_OUT)
		_slab(foot + Vector3(0, WALL_H * 0.5, 0), Vector3(0.2, WALL_H, 0.24), yaw, brass)
		_slab(foot + Vector3(0, 0.12, 0), Vector3(0.3, 0.24, 0.34), yaw, brass)
		_slab(ring_xf(da + sgn * (half - 0.11 / R_OUT), R_OUT - 0.07, WALL_H * 0.5), Vector3(0.03, WALL_H - 0.3, 0.05), yaw, fm)
	_slab(ring_xf(da, R_OUT * cos(half), WALL_H + 0.06), Vector3(DOOR_W + 0.34, 0.2, 0.26), yaw, brass)
	_slab(ring_xf(da, R_OUT * cos(half) - 0.12, WALL_H - 0.05), Vector3(DOOR_W - 0.2, 0.03, 0.05), yaw, fm)
	var flm := _glow(col, 0.3)
	flm.albedo_color = col * 0.5
	world.add_child(annulus(R_OUT - 0.06, R_OUT + 0.06, da - half, da + half, 0.015, flm))
	var lb := _sign(String(d["name"]), da, R_OUT * cos(half) - 0.1, WALL_H + 0.48, DOOR_W + 0.1, col.lightened(0.45), 46)
	door_fx[String(d["id"])] = {"frame": fm, "floor": flm, "label": lb, "light": light, "col": col}
	if String(d["id"]) == "quarters":
		_memorial_wall(da, r_end)
		return
	# the inner door at the corridor's end: a lit outline on the trim wall
	var ihalf := (DOOR_W * 0.36) / r_end
	for sgn in [-1.0, 1.0]:
		var jamb := MeshInstance3D.new()
		var jm := BoxMesh.new()
		jm.size = Vector3(0.1, 2.1, 0.06)
		jamb.mesh = jm
		jamb.material_override = brass
		jamb.position = ring_xf(da + sgn * ihalf, r_end - 0.05, 1.05)
		jamb.rotation.y = -(da + sgn * ihalf) - PI * 0.5
		world.add_child(jamb)
	var head := MeshInstance3D.new()
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(DOOR_W * 0.72 + 0.1, 0.1, 0.06)
	head.mesh = hmesh
	head.material_override = brass
	head.position = ring_xf(da, r_end - 0.05, 2.12)
	head.rotation.y = -da - PI * 0.5
	world.add_child(head)

## the corridor's end wall in CREW QUARTERS: brass-finished trim, a plate for each of the fallen
## (lit), empty plates waiting (dark brass), and IN MEMORY over them
func _memorial_wall(da: float, r_end: float) -> void:
	var trim := _mat("trim")
	var lit := trim.duplicate() as StandardMaterial3D
	var unlit := trim.duplicate() as StandardMaterial3D
	if lit == null or unlit == null:
		return
	lit.albedo_color = Color(1.0, 0.82, 0.5)
	lit.metallic = 0.8
	lit.emission_enabled = true
	lit.emission_texture = lit.albedo_texture
	lit.emission = Color(1.0, 0.8, 0.45)
	lit.emission_energy_multiplier = 0.9
	unlit.albedo_color = Color(0.45, 0.36, 0.22)
	unlit.metallic = 0.7
	var fallen: Array = GameState.ship.memorial if GameState and GameState.ship else []
	var n := maxi(10, fallen.size())
	for k in n:
		var col_k := k % 5
		var row_k := k / 5
		var a := da + (float(col_k) - 2.0) * 0.62 / r_end
		var pl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.16, 0.05)
		pl.mesh = bm
		pl.material_override = lit if k < fallen.size() else unlit
		pl.position = ring_xf(a, r_end - 0.06, 1.75 - row_k * 0.3)
		pl.rotation.y = -a - PI * 0.5
		pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(pl)
	var ml := Label3D.new()
	ml.text = "IN MEMORY"
	ml.font_size = 40
	ml.pixel_size = 0.007
	ml.modulate = Color(1.0, 0.85, 0.55)
	ml.outline_size = 8
	ml.outline_modulate = Color(0.1, 0.06, 0.02, 0.9)
	ml.position = ring_xf(da, r_end - 0.08, 2.2)
	ml.rotation.y = -da - PI * 0.5
	world.add_child(ml)

# --- the backdrop: stars and Earth under the glass ---------------------------------------------------

func _backdrop() -> void:
	var back := Control.new()
	back.size = size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.draw.connect(func():
		back.draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.025))
		var rng := RandomNumberGenerator.new()
		rng.seed = 4242
		for k in 160:
			var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
			back.draw_rect(Rect2(p, Vector2.ONE), Color(1, 1, 1, rng.randf_range(0.15, 0.6))))
	add_child(back)
	var tex: Texture2D = load("res://assets/planets/earth.png") if ResourceLoader.exists("res://assets/planets/earth.png") else null
	if tex == null:
		for p in ["res://assets/map/earth.png", "res://art/planets/earth.png", "res://assets/sol/earth.png"]:
			if ResourceLoader.exists(p):
				tex = load(p)
				break
	if tex:
		earth = PlanetShade.sprite(self, tex, "earth", Vector2(-0.6, -0.8))
		earth.show_behind_parent = false
		move_child(earth, 1)

# --- people -------------------------------------------------------------------------------------------

func _fighter(path: String, tint: Color) -> Node3D:
	var f = F3.new()
	f.manual = true
	f.model_path = path if path != "" and ResourceLoader.exists(path) else "res://assets/models/base/mannequin.glb"
	f.tint = tint
	world.add_child(f)
	Fig3D.contact_shadow(f, 0.7)
	return f

func _people() -> void:
	var s = GameState.ship
	var cap_path := Fig3D.CREW_DIR % "captain"
	if not s.cap.is_empty():
		var key := Fig3D.model_key({"race": String(s.cap.get("race", "terran")), "sex": String(s.cap.get("sex", "x")), "role": "captain",
			"name": String(s.captain), "model": "captain" if String(s.cap.get("race", "terran")) in ["terran", "human", "sol"] else ""})
		if key != "":
			cap_path = Fig3D.CREW_DIR % key
	captain = _fighter(cap_path, Color(0.85, 0.7, 0.3))
	# the officers at their own wedges, turned to the ring
	var post := {"Navigation": "ops", "Engineering": "yard", "Medicine": "quarters", "Science": "crew", "Communications": "airlock"}
	var k := 0
	for m in s.crew:
		if String(m.get("state", "ok")) != "ok":
			continue
		var dk: String = post.get(String(m.get("role", "")), "")
		var d := _door(dk)
		if d.is_empty():
			continue
		var key2 := Fig3D.model_key({"race": String(m.get("race", "terran")), "sex": String(m.get("sex", "x")), "role": String(m.get("role", "")),
			"name": String(m.get("name", "")), "portrait": int(m.get("portrait", 0))})
		var f := _fighter(Fig3D.CREW_DIR % key2 if key2 != "" else "", Color(0.4, 0.6, 0.8))
		var oa := deg_to_rad(float(d["ang"]) + (11.0 if k % 2 == 0 else -11.0))   # beside the door, on the ring
		f.position = ring_xf(oa, R_OUT - 0.55)
		f.set("heading", _heading_to(f.position, ring_xf(oa, R_MID)))
		officers.append({"fig": f, "ang": oa, "door": dk, "name": String(m.get("name", "")), "role": String(m.get("role", ""))})
		k += 1

## people strolling the ring in two lanes (one each way, everyone in a lane at one pace so nobody bumps),
## a porter robot and a cleaning robot among them, a keeper in every shop and customers at the counters
const LOOKS := ["human_ochre_f", "oort_m", "human_aurel_x", "sylvari_f", "human_cerul_m", "vaurak_m", "human_viola_f", "krellid_x", "human_alba_m", "aethel_f"]
const LANES := [{"r": 11.85, "dir": -1.0, "ms": 1.2}, {"r": 10.15, "dir": 1.0, "ms": 1.05}]
const SEEN := 1.05             # rad: people further round the ring than this are off screen and rest
var walkers: Array = []        # {fig, ang, r, dir, ms}
var folk: Array = []           # {fig, ang}: standing at the shops
var folk_turn := 0
var robots: Array = []         # {node, ang, r, dir, ms}
func _walkers() -> void:
	for k in 9:
		var ln: Dictionary = LANES[k % 2]
		var f := _fighter(Fig3D.CREW_DIR % LOOKS[k % LOOKS.size()], Color(0.5, 0.55, 0.6))
		f.set("loco_phase", fposmod(k * 0.37, 1.0))      # nobody marches in step
		var pair := 0.11 if k % 4 >= 2 else 0.0      # some walk in twos, one a step behind the other
		walkers.append({"fig": f, "ang": TAU * float(k / 2) / 5.0 + 0.5 * (k % 2) - pair, "r": ln["r"], "dir": ln["dir"], "ms": ln["ms"]})
	for k in 2:
		var ln: Dictionary = LANES[k]
		var node := PortArt.mover("porter" if k == 0 else "cleaner", 0.95 if k == 0 else 0.85)
		world.add_child(node)
		Fig3D.contact_shadow(node, 0.45)
		robots.append({"node": node, "ang": 5.75 + 0.5 * k, "r": ln["r"], "dir": ln["dir"], "ms": ln["ms"]})
	var n := 3
	for s in shops:
		var spots: Array = [s["shop"]["keeper"]]
		spots.append_array(s["shop"]["guests"])
		for si in spots.size():
			var sp = spots[si]
			var f := _fighter(Fig3D.CREW_DIR % LOOKS[n % LOOKS.size()], Color(0.5, 0.55, 0.6))
			n += 1
			var node: Node3D = s["node"]
			f.position = node.transform * Vector3(-float(sp[0]), 0, float(sp[1]))      # x grows to the right, seen from the ring
			var face := node.transform.basis * Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(-float(sp[2])))
			f.set("heading", atan2(face.x, face.z))
			f.call("set_ground_speed", 0.0)
			f.call("stand_as", (["talk", "foldarms", "listen"] if si == 0 else ["listen", "talk", "", "foldarms"])[n % (3 if si == 0 else 4)])
			f.call("step", 0.03 * n)                  # each at their own moment of the idle loop
			folk.append({"fig": f, "ang": s["ang"]})

func _step_walkers(delta: float) -> void:
	var arriving := intro_t < INTRO_S and not "--nointro" in OS.get_cmdline_user_args()      # the whole ring is in view
	for w in walkers + robots:
		w["ang"] = fposmod(float(w["ang"]) + float(w["dir"]) * float(w["ms"]) * delta / float(w["r"]), TAU)
		var f: Node3D = w["fig"] if w.has("fig") else w["node"]
		f.visible = arriving or absf(_wrap(float(w["ang"]) - ang)) < SEEN
		# they step aside a little as they pass the captain (0.3 m, eased in and out over 3 m)
		var by := 1.0 - smoothstep(0.6, 3.0, absf(_wrap(float(w["ang"]) - ang)) * R_MID)
		f.position = ring_xf(float(w["ang"]), float(w["r"]) + signf(float(w["r"]) - R_MID) * 0.3 * by)
		var tg := Vector3(-sin(float(w["ang"])), 0, cos(float(w["ang"]))) * float(w["dir"])
		if not w.has("fig"):
			continue
		if not f.visible:
			continue
		f.set("heading", atan2(tg.x, tg.z))
		f.call("set_ground_speed", float(w["ms"]))
		f.call("step", delta)
	folk_turn = (folk_turn + 1) % 2
	for i in folk.size():
		var w: Dictionary = folk[i]
		var f: Node3D = w["fig"]
		var near := absf(_wrap(float(w["ang"]) - ang)) < SEEN
		f.visible = near or arriving
		if near and i % 2 == folk_turn:              # standing people move every other frame: half the work, looks the same
			f.call("step", delta * 2.0)

## Fighter3D heading (StrikeClock convention: atan2(x, z) of the direction faced)
static func _heading_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(d.x, d.z)

# --- walking ------------------------------------------------------------------------------------------

## A/D or the stick: dir +1 clockwise (seen from above: increasing angle), −1 anticlockwise
func walk(dir: float, running: bool, delta: float) -> void:
	frame_dir = 0.0
	back_t = 0.0
	pushing_out = false
	if dir != 0.0:
		target = INF
	if dir != 0.0 or target != INF:
		face_vec = Vector3.ZERO
	var want := 0.0
	var go := heading_dir
	if dir != 0.0:
		go = signf(dir)
		want = WALK_MS * (RUN_MULT if running else 1.0)
	elif target != INF:
		var left := _wrap(target - ang)
		if absf(left) * R_MID < 0.05:
			target = INF
		else:
			go = signf(left)
			want = minf(WALK_MS * RUN_MULT, maxf(0.4, absf(left) * R_MID * 1.4))
	# turning back: stop, turn round, then set off (they used to slide backwards while they turned: owner, 23 Dec)
	if go != heading_dir:
		if speed > 0.25:
			want = 0.0
		else:
			heading_dir = go
			turn_left = PI - turn_left
	turn_left *= exp(-delta * 9.0)      # as fast as _place_captain turns them
	want *= clampf(cos(turn_left), 0.0, 1.0)
	speed = move_toward(speed, want, delta * (WALK_MS / (0.38 if want > speed else 0.28)))
	var da := heading_dir * speed * delta / rad
	if target != INF and absf(da) > absf(_wrap(target - ang)):
		da = _wrap(target - ang)
	ang = fposmod(ang + da, TAU)
	px += absf(da) * rad * PX_PER_M * signf(da)
	walk_dist += absf(da) * rad

## The controller's stick: walk any way across the ring floor. v is the stick (x right, y down, length 0..1)
## as the camera sees it: up is the way the camera looks along the ring, left and right are the doors and
## the atrium. A light push walks, a full push runs. The stick keeps meaning what it meant when it was
## first pushed, so the camera can come round behind without the captain changing course.
func walk_free(v: Vector2, delta: float) -> void:
	target = INF
	turn_left = 0.0
	if frame_dir == 0.0:
		frame_dir = heading_dir
	var mag := minf(v.length(), 1.0)
	var n := Vector2(frame_dir * -v.y, -frame_dir * v.x).normalized()      # (round the ring, out from the middle)
	speed = move_toward(speed, WALK_MS * RUN_MULT * mag, delta * (WALK_MS / 0.2))
	var dist := speed * delta
	var r0 := rad
	rad = clampf(rad + n.y * dist, R_WALK_IN, R_WALK_OUT)
	pushing_out = n.y > 0.6 and rad >= R_WALK_OUT - 0.01
	var da := n.x * dist / rad
	ang = fposmod(ang + da, TAU)
	var moved := Vector2(da * rad, rad - r0).length()
	if delta > 0.0:
		speed = minf(speed, moved / delta + 0.25)       # against a wall the legs slow with the body
	px += (da * rad + absf(rad - r0)) * PX_PER_M
	walk_dist += moved
	face_vec = Vector3(-sin(ang), 0, cos(ang)) * n.x + Vector3(cos(ang), 0, sin(ang)) * n.y
	# walking back towards the camera for a moment: it comes round behind
	if n.x * heading_dir < -0.5:
		back_t += delta
		if back_t > 0.9:
			heading_dir = -heading_dir
			back_t = 0.0
	else:
		back_t = 0.0

static func _wrap(a: float) -> float:
	return fposmod(a + PI, TAU) - PI

## tap or click: walk to that angle on the ring (and, at a door, to the door)
## straight to a door, no walking (the station list)
func stand_at(id: String) -> void:
	if _door(id).is_empty():
		return
	ang = door_angle(id)
	cam_ang = ang
	rad = R_MID
	target = INF
	speed = 0.0
	face_vec = Vector3.ZERO
	intro_t = INTRO_S
	_place_captain(0.0)
	_place_cam(1.0)

func walk_to(a: float) -> void:
	target = fposmod(a, TAU)
	_mark(ring_xf(target, rad, 0.05))

## where a tap sent the captain: a ring of light on the floor that shrinks and fades (order feedback)
var marker: MeshInstance3D
var marker_t := 0.0
func _mark(at: Vector3) -> void:
	if world == null:
		return
	if marker == null:
		marker = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.42
		tm.outer_radius = 0.5
		tm.rings = 24
		marker.mesh = tm
		marker.material_override = _glow(Color(0.6, 0.95, 1.0), 2.5)
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(marker)
	marker.position = at
	marker_t = 1.2

func walking() -> bool:
	return speed > 0.05

## the door the captain stands at, if any (within its arc of the ring)
func door_near() -> String:
	for d in doors:
		if absf(_wrap(deg_to_rad(float(d["ang"])) - ang)) * R_MID < DOOR_W * 0.6:
			return String(d["id"])
	return ""

func door_angle(id: String) -> float:
	return deg_to_rad(float(_door(id).get("ang", 0.0)))

## a screen point (in this control's coordinates) to the ring: {door: id} for a lit doorway or a wedge,
## else {ang: radians} for a spot on the walk ring, else {}
func pick(p: Vector2) -> Dictionary:
	var sp := p * (Vector2(vp.size) / size)
	var o := cam.project_ray_origin(sp)
	var dv := cam.project_ray_normal(sp)
	if absf(dv.y) < 0.0001:
		return {}
	var hit := o + dv * (-o.y / dv.y)
	var r := Vector2(hit.x, hit.z).length()
	var a := fposmod(atan2(hit.z, hit.x), TAU)
	if r > R_OUT - 0.4 and r < R_W:
		for d in doors:
			if absf(_wrap(deg_to_rad(float(d["ang"])) - a)) < deg_to_rad(WEDGE_HALF):
				return {"door": String(d["id"])}
		return {"ang": a}
	if r >= R_IN - 0.5 and r <= R_OUT:
		return {"ang": a}
	return {}

# --- each frame ---------------------------------------------------------------------------------------

func step(delta: float) -> void:
	for e in signs:
		var n: Node3D = e[0]
		var to: Vector3 = cam.global_position - n.global_position
		n.rotation.y = float(e[1]) + clampf(_wrap(atan2(to.x, to.z) - float(e[1])), -0.95, 0.95) * 0.75
	t += delta
	if marker:
		marker_t = maxf(0.0, marker_t - delta)
		marker.visible = marker_t > 0.0
		marker.scale = Vector3.ONE * (0.6 + 0.6 * marker_t) * Vector3(1, 0.25, 1)
	if "--stationdebug" in OS.get_cmdline_user_args() and int(t * 10.0) % 20 == 0:
		print("RING ang %.2f · triangles %d · draw calls %d · nodes %d · figures %d" % [ang, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), officers.size() + 1])
	_place_captain(delta)
	_place_cam(delta)
	var near := door_near()
	for id in door_fx:
		var fx: Dictionary = door_fx[id]
		var d := absf(_wrap(door_angle(id) - ang)) * R_MID
		var k := clampf(1.0 - (d - 1.0) / 6.0, 0.0, 1.0)            # brightens over the last 7 m
		var pulse := 1.0 + (0.25 * sin(t * 4.0) if id == near else 0.0)
		(fx["frame"] as StandardMaterial3D).emission_energy_multiplier = (0.3 + 0.9 * k) * pulse     # never so bright it turns white
		(fx["floor"] as StandardMaterial3D).emission_energy_multiplier = (0.15 + 0.75 * k) * pulse
		(fx["label"] as Label3D).modulate.a = 0.55 + 0.45 * k
	for o in officers:
		var f: Node3D = o["fig"]
		f.visible = intro_t < INTRO_S or absf(_wrap(float(o["ang"]) - ang)) < SEEN
		if not f.visible:
			continue
		var want := _heading_to(f.position, ring_xf(float(o["ang"]), R_MID))
		if f.position.distance_to(captain.position) < 5.5:
			want = _heading_to(f.position, captain.position)            # turn to face the captain as they pass
		var h: float = f.get("heading")
		f.set("heading", h + _wrap(want - h) * (1.0 - exp(-delta * 5.0)))
		f.call("set_ground_speed", 0.0)
		f.call("step", delta)
	_step_walkers(delta)
	if earth:
		earth_spin += delta * 0.01
		var c := cam.unproject_position(Vector3(0, -30.0, 0)) * (size / Vector2(vp.size))
		var rad := (cam.unproject_position(Vector3(R_IN * 2.6, -30.0, 0)) * (size / Vector2(vp.size))).distance_to(c)
		PlanetShade.place(earth, Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0), Color(0.8, 0.85, 0.95))
		earth.rotation = earth_spin

func _place_captain(delta: float) -> void:
	if captain == null:
		return
	captain.position = ring_xf(ang, rad)
	var tangent := Vector3(-sin(ang), 0, cos(ang)) * heading_dir
	if face_vec != Vector3.ZERO:
		tangent = face_vec
	var want_h := atan2(tangent.x, tangent.z)
	var now_h: float = captain.get("heading")
	captain.set("heading", want_h if delta <= 0.0 else now_h + _wrap(want_h - now_h) * (1.0 - exp(-delta * 9.0)))     # turns round, never flips
	captain.call("set_ground_speed", speed)
	captain.call("step", delta)

var cam_fwd := Vector3.ZERO
var intro_t := 0.0             # on arrival: the station from high above, sinking down behind the captain
const INTRO_S := 3.5
const ZOOM := 13.5            # m from the captain (19 until 23 Dec): the ring and its shops fill the screen, not the roof
func _place_cam(delta: float) -> void:
	# above and behind the captain, looking a few metres ahead along the ring: the ring curves away
	# in front, the wedge doors pass on one side and the atrium on the other. Close enough that the
	# crew read on a phone (the captain about 60 px tall at 1280 × 720). Turning round swings the
	# camera round behind them over a second or so.
	var k := 1.0 if delta >= 1.0 else 1.0 - exp(-delta * 2.2)
	var fwd := Vector3(-sin(ang), 0, cos(ang)) * heading_dir
	cam_fwd = fwd if cam_fwd == Vector3.ZERO else cam_fwd.slerp(fwd, k).normalized()
	# standing still at a door, the view leans in to look through it at the room beyond
	var want_peek := 1.0 if (not walking() and door_near() != "") else 0.0
	peek = want_peek if delta >= 1.0 else move_toward(peek, want_peek, delta * 0.8)
	var pk := smoothstep(0.0, 1.0, peek)
	if "--peekdebug" in OS.get_cmdline_user_args() and Engine.get_frames_drawn() % 15 == 0:
		print("peek ", peek, " walking ", walking(), " near ", door_near(), " speed ", speed)
	var out := Vector3(cos(ang), 0, sin(ang))
	var f := cam_fwd.rotated(Vector3.UP, drag_yaw).slerp(out, 0.4 * pk).normalized()
	var focus := captain.position + f * (1.6 + 2.4 * pk) - out * 0.5 * (1.0 - pk) + Vector3(0, 0.9 - 1.0 * pk, 0)
	var dist := ZOOM
	var pr := deg_to_rad(46.0 - 4.0 * pk)     # leaning in: a little flatter, to see to the far wall
	var want := focus - f * dist * cos(pr) + Vector3(0, dist * sin(pr), 0)
	if delta < 1.0:
		intro_t += delta
	var w := smoothstep(0.0, 1.0, clampf(intro_t / INTRO_S, 0.0, 1.0))
	if not "--nointro" in OS.get_cmdline_user_args() and w < 1.0:
		var high := Vector3(0, 95.0, 0.01) + (focus - Vector3(focus.x, 0, focus.z)) * 0.0
		cam.position = high.lerp(want, w)
		cam.look_at(Vector3.ZERO.lerp(focus, w), Vector3.UP)
	else:
		cam.position = want
		cam.look_at(focus, Vector3.UP)
	if "--stationtop" in OS.get_cmdline_user_args():   # debug: the whole station from straight above
		cam.position = Vector3(0, 110, 0.01)
		cam.look_at(Vector3.ZERO, Vector3.UP)
