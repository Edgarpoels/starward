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

const EnvMaterials = preload("res://src/render/EnvMaterials.gd")
const EnvKit = preload("res://src/render/EnvKit.gd")
const F3 = preload("res://src/render/Fighter3D.gd")
const Fig3D = preload("res://src/render/Fig3D.gd")

const R_IN := 9.0           # the atrium's glass edge (a low rail)
const R_OUT := 13.0         # the ring's outer wall: the walk ring is 4 m wide
const R_MID := 11.0         # the walking line
const R_W := 23.0           # how far the wedges reach
const WEDGE_HALF := 21.0    # degrees either side of a wedge's door
const DOOR_W := 3.2         # m, the door gap in the ring wall
const WALL_H := 2.5
const WALK_MS := 1.4        # m/s, the same walk as the boarding crews
const RUN_MULT := 2.1
const PX_PER_M := 30.0      # `px` (the tutorial's walk counter) grows 30 a metre
const PITCH := 52.0
const STYLE := "station"

var doors: Array = []       # {id, name, ang (deg)} from StarportDeck.DOORS
var vp: SubViewport
var view: TextureRect
var world: Node3D
var cam: Camera3D
var captain: Node3D
var officers: Array = []    # {fig, ang, r, door}
var door_fx := {}           # id -> {mat_frame, mat_floor, label, light}
var ang := 0.0              # the captain's angle round the ring, radians (0 = +x, clockwise seen from above)
var px := 0.0               # metres walked × PX_PER_M, signed: the tutorial watches it grow
var target := INF           # walk_to: the angle to stop at (INF = none)
var heading_dir := 1.0      # +1 walking clockwise, −1 anticlockwise
var speed := 0.0
var cam_ang := 0.0
var yard_k := 0.0
var peek := 0.0              # 0..1: how far the view has leant in through the door the captain stands at
var drag_yaw := 0.0         # touch drag: turns the view a little either way
var earth: Sprite2D
var earth_spin := 0.0
var t := 0.0
var walk_dist := 0.0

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
	cam_ang = ang
	_place_captain(0.0)
	_place_cam(1.0)

# --- the world ---------------------------------------------------------------------------------------

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(70, 82, 110)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	we.environment = env
	world.add_child(we)
	# a cool, soft key from high over the atrium: no hard shadows, the lamps do the rest
	var key := DirectionalLight3D.new()
	key.light_color = Color(0.7, 0.8, 1.0)
	key.light_energy = 0.18
	key.rotation = Vector3(deg_to_rad(-70.0), deg_to_rad(30.0), 0.0)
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

func _door(id: String) -> Dictionary:
	for d in doors:
		if String(d["id"]) == id:
			return d
	return {}

func _build() -> void:
	var floor_m := _mat("floor")
	var wall_m := _mat("wall")
	var trim_m := _mat("trim")
	var hull := StandardMaterial3D.new()
	hull.albedo_color = Color(0.07, 0.08, 0.1)
	hull.roughness = 0.8
	# the walk ring, in 30° pieces (so each lamp lights only the floor near it: 8 lights per object)
	for k in 12:
		var a0 := deg_to_rad(30.0 * k)
		world.add_child(annulus(R_IN, R_OUT, a0, a0 + deg_to_rad(30.0), 0.0, floor_m))
	# the station's dark body between the wedges, a little below the walk floor
	for k in 12:
		var a0 := deg_to_rad(30.0 * k)
		world.add_child(annulus(R_OUT, R_W + 1.0, a0, a0 + deg_to_rad(30.0), -0.35, hull))
	# the atrium: a faint glass disc with a lit rim, Earth below it (drawn behind the view)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.55, 0.75, 1.0, 0.07)
	glass.roughness = 0.05
	glass.metallic_specular = 0.9
	world.add_child(annulus(0.0, R_IN, 0.0, TAU, -0.02, glass))
	var rail := _glow(Color(0.45, 0.8, 1.0), 0.9)
	var rim := wall_arc(R_IN, 0.0, TAU, 0.9, trim_m)
	world.add_child(rim)
	world.add_child(_strip_arc(R_IN + 0.05, 0.0, TAU, 0.92, rail))
	world.add_child(_strip_arc(R_OUT - 0.06, 0.0, TAU, 0.02, _glow(Color(0.35, 0.6, 0.85), 0.5)))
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
		world.add_child(wall_arc(R_OUT, s, e, WALL_H, wall_m))
	# the wedges
	for d in doors:
		_wedge(d, floor_m, wall_m)
	# between the wedges: the roofs of the service spaces, plated, so there is no black hole beside
	# each room; a faint warm seam light along each roof's ring edge
	var roof_m: Material = _mat("wall").duplicate()     # a copy: the kit's material is shared
	if roof_m is StandardMaterial3D:
		(roof_m as StandardMaterial3D).albedo_color = Color(0.55, 0.55, 0.6)
	var seam := _glow(Color(1.0, 0.7, 0.4), 0.5)
	seam.albedo_color = Color(0.5, 0.35, 0.2)
	for k in doors.size():
		var a1 := deg_to_rad(float(doors[k]["ang"]) + WEDGE_HALF)
		var a2 := deg_to_rad(float(doors[(k + 1) % doors.size()]["ang"]) - WEDGE_HALF)
		if a2 <= a1:
			a2 += TAU
		world.add_child(annulus(R_OUT, R_W, a1, a2, WALL_H, roof_m))
		world.add_child(annulus(R_OUT + 0.05, R_OUT + 0.2, a1, a2, WALL_H + 0.01, seam))
	# lamps along the ring between the doors: soft pools, no shadows (the phone budget)
	for k in 6:
		var a := deg_to_rad(float(doors[k % doors.size()]["ang"]) + 30.0) if doors.size() == 6 else TAU * k / 6.0
		_lamp(ring_xf(a, R_OUT - 0.6, 2.3), Color(1.0, 0.8, 0.58), 1.9, 8.5)     # warm pools along the ring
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
	sm.radius = 0.12
	sm.height = 0.24
	bulb.mesh = sm
	bulb.material_override = _glow(col, 3.0)
	bulb.position = at
	world.add_child(bulb)
	return l

## one wedge: floor, two side walls and the far wall, its own lamp, a glowing door frame and a sign
func _wedge(d: Dictionary, floor_m: Material, wall_m: Material) -> void:
	var da := deg_to_rad(float(d["ang"]))
	var a0 := da - deg_to_rad(WEDGE_HALF)
	var a1 := da + deg_to_rad(WEDGE_HALF)
	world.add_child(annulus(R_OUT, R_W, a0, a1, 0.0, floor_m))
	world.add_child(wall_line(ring_xf(a0, R_OUT), ring_xf(a0, R_W), WALL_H, wall_m))
	world.add_child(wall_line(ring_xf(a1, R_OUT), ring_xf(a1, R_W), WALL_H, wall_m))
	if String(d["id"]) == "yard":
		# the yard's far wall is one great window onto the docking bay: a low sill, glass above
		world.add_child(wall_arc(R_W, a0, a1, 0.45, wall_m))
		var glass := StandardMaterial3D.new()
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color = Color(0.55, 0.75, 1.0, 0.1)
		glass.metallic = 0.6
		glass.roughness = 0.05
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		var pane := wall_arc(R_W, a0, a1, WALL_H, glass)
		world.add_child(pane)
	else:
		world.add_child(wall_arc(R_W, a0, a1, WALL_H, wall_m))
	var col: Color = d.get("col", Color(1.0, 0.82, 0.5))
	var light := _lamp(ring_xf(da, (R_OUT + R_W) * 0.5, 2.4), col.lerp(Color(1.0, 0.85, 0.65), 0.55), 2.1, 11.0)
	# the door: a clean lit arch in the wedge's own colour and one band across the threshold
	var half := (DOOR_W * 0.5) / R_OUT
	var fm := _glow(col, 0.4)
	fm.albedo_color = col * 0.6
	for sgn in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.16, WALL_H + 0.1, 0.16)
		post.mesh = bm
		post.material_override = fm
		post.position = ring_xf(da + sgn * half, R_OUT) + Vector3(0, (WALL_H + 0.1) * 0.5, 0)
		world.add_child(post)
	var lintel := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(DOOR_W + 0.16, 0.16, 0.16)
	lintel.mesh = lm
	lintel.material_override = fm
	lintel.position = ring_xf(da, R_OUT * cos(half), WALL_H + 0.1)
	lintel.rotation.y = -da + PI * 0.5
	world.add_child(lintel)
	var flm := _glow(col, 0.3)
	flm.albedo_color = col * 0.5
	world.add_child(annulus(R_OUT - 0.45, R_OUT + 0.25, da - half, da + half, 0.015, flm))
	var lb := Label3D.new()
	lb.text = String(d["name"])
	lb.font_size = 44
	lb.pixel_size = 0.008
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.modulate = col.lightened(0.35)
	lb.outline_size = 12
	lb.outline_modulate = Color(0.02, 0.02, 0.04, 0.95)
	lb.position = ring_xf(da, R_OUT, WALL_H + 0.65)
	world.add_child(lb)
	door_fx[String(d["id"])] = {"frame": fm, "floor": flm, "label": lb, "light": light, "col": col}
	_dress(String(d["id"]), da, col)

## the player's own ship (HangarModels, read only) moored outside the yard window, long side to the glass
func _ship_outside(da: float) -> void:
	var holder := Node3D.new()
	world.add_child(holder)
	var built := false
	var ship = GameState.ship if GameState else null
	if ship != null:
		var hm = HM.new()
		hm.build_ship(holder, ship.modules, ship.module_table, ship.hull_id)
		built = holder.get_child_count() > 0
	if not built:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 2.0
		cap.height = 14.0
		mi.mesh = cap
		mi.rotation.z = PI * 0.5
		mi.material_override = HM.mat(Color(0.7, 0.72, 0.75), 0.5, 0.4)
		holder.add_child(mi)
	# measure, then scale so its longest side spans most of the window (about 15 m)
	var box := _aabb(holder, Transform3D())
	var long_x := box.size.x >= box.size.z
	var sc := 18.0 / maxf(0.1, maxf(box.size.x, box.size.z))
	var tangent_yaw := -da          # +x along the ring's tangent at this angle
	holder.basis = Basis(Vector3.UP, tangent_yaw + (0.0 if long_x else PI * 0.5)).scaled(Vector3.ONE * sc)
	var c := box.get_center()
	holder.position = ring_xf(da, R_W + 7.5, -4.0) - holder.basis * Vector3(c.x, box.position.y, c.z)
	# floodlights on the hull and a dock gantry under it
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.92, 0.8)
	fl.light_energy = 2.2
	fl.omni_range = 20.0
	fl.position = ring_xf(da, R_W + 2.0, 3.5)
	world.add_child(fl)
	var deck := annulus(R_W + 0.1, R_W + 11.0, da - deg_to_rad(16.0), da + deg_to_rad(16.0), -4.6, HM.mat(Color(0.16, 0.17, 0.2), 0.5, 0.6))
	world.add_child(deck)

func _aabb(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var here: Transform3D = xf * ((n as Node3D).transform if n is Node3D else Transform3D())
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out = here * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for ch in n.get_children():
		var b := _aabb(ch, here)
		if b.size == Vector3.ZERO:
			continue
		out = b if first else out.merge(b)
		first = false
	return out

# --- dressing: each wedge told apart without reading its sign ----------------------------------------
const ITEM := "res://art/3d/items/%s.glb"
const HM = preload("res://src/render/HangarModels.gd")

## a ship-kit prop (art/3d/items, built in metres) at (angle offset, radius) in a wedge, turned to face
## the ring (yaw 0) or by a quarter turn
func _prop(item: String, da: float, off_deg: float, r: float, yaw_deg: float = 0.0, sc: float = 1.0) -> Node3D:
	var path := ITEM % item
	if not ResourceLoader.exists(path):
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate()
	var a := da + deg_to_rad(off_deg)
	n.position = ring_xf(a, r)
	n.rotation.y = -a - PI * 0.5 + deg_to_rad(yaw_deg)       # its front towards the station's middle
	n.scale = Vector3.ONE * sc
	world.add_child(n)
	_restyle(n)
	return n

## the item kit's pale hull grey reads as bare white under the station's lamps: pale parts take the
## station kit's trim plating over a dark metal base, mid greys go dark metal, and every lit face
## (screens, status lights) glows in the wedge's own colour
var dress_col := Color(0.45, 0.75, 1.0)
var _rest_cache := {}
func _restyle(n: Node) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3.mesh == null:
			continue
		for i in m3.mesh.get_surface_count():
			var m := m3.get_active_material(i) as StandardMaterial3D
			if m == null:
				continue
			var key := "%s|%s" % [m.get_instance_id(), dress_col.to_html()]
			if not _rest_cache.has(key):
				_rest_cache[key] = _restyled(m)
			m3.set_surface_override_material(i, _rest_cache[key])

func _restyled(m: StandardMaterial3D) -> Material:
	var c := m.albedo_color
	if m.emission_enabled:
		var g := _glow(dress_col.lerp(m.emission, 0.25), 1.1)
		g.albedo_color = dress_col * 0.25
		return g
	if c.get_luminance() > 0.55:
		var trim := _mat("trim").duplicate() as StandardMaterial3D
		if trim == null:
			trim = StandardMaterial3D.new()
		trim.albedo_color = Color(0.56, 0.58, 0.62)
		trim.metallic = 0.3
		trim.roughness = 0.55
		return trim
	var d := m.duplicate() as StandardMaterial3D
	d.albedo_color = c.darkened(0.1)
	d.metallic = clampf(d.metallic, 0.2, 0.35)
	return d

func _box(da: float, off_deg: float, r: float, size_m: Vector3, mat: Material, y: float = -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size_m
	mi.mesh = bm
	mi.material_override = mat
	var a := da + deg_to_rad(off_deg)
	mi.position = ring_xf(a, r, size_m.y * 0.5 if y < 0.0 else y)
	mi.rotation.y = -a
	world.add_child(mi)
	return mi

func _dress(id: String, da: float, col: Color) -> void:
	dress_col = col
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.1, 0.12)
	dark.roughness = 0.6
	dark.metallic = 0.4
	match id:
		"ops":
			# consoles in an arc round a holo table: the ship's orders and the star chart
			for k in [-12.0, -4.0, 4.0, 12.0]:
				_prop("station_console" if absf(k) > 8.0 else "helm_console", da, k, 21.6)
			_prop("comms_console", da, -15.0, 17.0, 90.0)
			var base := _box(da, 0.0, 17.6, Vector3(1.6, 0.9, 1.6), dark)
			var holo := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.75
			cm.bottom_radius = 0.75
			cm.height = 0.9
			holo.mesh = cm
			var hm := _glow(Color(0.35, 0.8, 1.0), 0.9)
			hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			hm.albedo_color = Color(0.35, 0.8, 1.0, 0.18)
			holo.material_override = hm
			holo.position = base.position + Vector3(0, 0.95, 0)
			world.add_child(holo)
			holo_spin = holo
		"crew":
			# lockers along one wall, a desk with a chair: the personnel office and the recruit pool
			for k in 4:
				_prop("locker", da, -17.0 + k * 4.2, 21.8)
			_prop("lab_bench", da, 10.0, 18.5, 90.0)
			_prop("pilot_seat", da, 10.0, 17.3, 270.0)
			_prop("bunk", da, 15.0, 21.0, 90.0)
		"yard":
			# the great window on the far wall, our own ship moored beyond it side-on under floodlights;
			# a gantry crane, the lander on its cradle and an engine bell being serviced on this side
			var frame := _glow(col, 0.5)
			frame.albedo_color = col * 0.5
			for k in [-18.0, -9.0, 0.0, 9.0, 18.0]:
				_box(da, k, R_W, Vector3(0.18, WALL_H, 0.18), frame, WALL_H * 0.5)
			_ship_outside(da)
			_prop("lander", da, -11.0, 19.0, 30.0, 0.35)
			EnvKit.put(world, STYLE, "pillar", Transform3D(Basis(), ring_xf(da + deg_to_rad(12.0), 20.5)))
			EnvKit.put(world, STYLE, "beam", Transform3D(Basis(Vector3.UP, -da), ring_xf(da + deg_to_rad(6.0), 19.0, 3.0)))
			_prop("engine_bell", da, 8.0, 16.5)
			_lamp(ring_xf(da - deg_to_rad(9.0), 18.0, 2.6), Color(1.0, 0.85, 0.6), 2.2, 9.0)
			_lamp(ring_xf(da + deg_to_rad(9.0), 18.0, 2.6), Color(1.0, 0.85, 0.6), 2.2, 9.0)
		"trade":
			# stalls with goods and stacked cargo: the depot
			for k in [-10.0, 0.0, 10.0]:
				_prop("shell_rack", da, k, 21.7)
			_prop("station_console", da, -4.0, 17.0, 180.0)
			for c in [[-15.0, 18.0], [-16.0, 19.6], [14.0, 17.5], [15.5, 19.2], [14.5, 19.0]]:
				_prop("cargo_crate", da, c[0], c[1])
		"airlock":
			# the great hatch at the far wall, suits racked either side, oxygen bottles
			var hatch := _prop("door_frame", da, 0.0, R_W - 0.2, 0.0, 1.5)
			if hatch == null:
				_box(da, 0.0, R_W - 0.2, Vector3(3.0, 2.4, 0.3), dark)
			for k in [-12.0, -8.0, 8.0, 12.0]:
				_prop("locker", da, k, 21.8)
			_prop("o2_tank", da, -15.0, 19.0)
			_prop("o2_tank", da, 15.0, 19.0)
		"quarters":
			# bunks in a row, and the memorial wall: a dark panel of small lit plates
			for k in [-14.0, -7.0, 7.0, 14.0]:
				_prop("bunk", da, k, 20.5, 90.0)
			for k in [-10.5, 10.5]:           # warm reading lamps over each pair of bunks
				_lamp(ring_xf(da + deg_to_rad(k), 19.8, 2.2), Color(1.0, 0.78, 0.5), 2.4, 8.0)
			_lamp(ring_xf(da, R_W - 1.5, 2.4), Color(1.0, 0.85, 0.6), 1.6, 6.0)   # and on the memorial wall
			_box(da, 0.0, R_W - 0.12, Vector3(4.2, 2.1, 0.1), dark, 1.15)
			var plate := _glow(Color(0.95, 0.85, 0.6), 0.6)
			var n_names := maxi(6, (GameState.ship.memorial as Array).size())
			for k in n_names:
				var col_k := k % 6
				var row_k := k / 6
				var pl := _box(da, -6.0 + col_k * 2.4, R_W - 0.2, Vector3(0.45, 0.12, 0.04), plate if k < (GameState.ship.memorial as Array).size() else dark, 1.75 - row_k * 0.3)
				pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ml := Label3D.new()
			ml.text = "IN MEMORY"
			ml.font_size = 32
			ml.pixel_size = 0.006
			ml.modulate = Color(0.95, 0.85, 0.6, 0.85)
			ml.position = ring_xf(da, R_W - 0.25, 2.25)
			ml.rotation.y = -da - PI * 0.5
			world.add_child(ml)
var holo_spin: MeshInstance3D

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
		var oa := deg_to_rad(float(d["ang"]) + (5.5 if k % 2 == 0 else -5.5))
		f.position = ring_xf(oa, R_OUT + 1.4)
		f.set("heading", _heading_to(f.position, ring_xf(oa, R_MID)))
		officers.append({"fig": f, "ang": oa, "door": dk, "name": String(m.get("name", "")), "role": String(m.get("role", ""))})
		k += 1

## a few people strolling the ring (crew off duty, dock hands): slow, some each way, at their own lanes
var walkers: Array = []        # {fig, ang, r, dir, ms}
func _walkers() -> void:
	var looks := [["terran", "f", "Science"], ["oort", "m", "Engineering"], ["sylvari", "x", "Medicine"], ["terran", "m", "Navigation"]]
	for k in 3:
		var lk: Array = looks[k]
		var key := Fig3D.model_key({"race": lk[0], "sex": lk[1], "role": lk[2], "name": "Walker %d" % k})
		var f := _fighter(Fig3D.CREW_DIR % key if key != "" else "", Color(0.5, 0.55, 0.6))
		walkers.append({"fig": f, "ang": TAU * (0.15 + 0.31 * k), "r": [R_MID - 1.3, R_MID + 1.2, R_MID - 0.6][k], "dir": [1.0, -1.0, 1.0][k], "ms": [0.8, 0.95, 0.7][k]})

func _step_walkers(delta: float) -> void:
	for w in walkers:
		w["ang"] = fposmod(float(w["ang"]) + float(w["dir"]) * float(w["ms"]) * delta / float(w["r"]), TAU)
		var f: Node3D = w["fig"]
		f.position = ring_xf(float(w["ang"]), float(w["r"]))
		var tg := Vector3(-sin(float(w["ang"])), 0, cos(float(w["ang"]))) * float(w["dir"])
		f.set("heading", atan2(tg.x, tg.z))
		f.call("set_ground_speed", float(w["ms"]))
		f.call("step", delta)

## Fighter3D heading (StrikeClock convention: atan2(x, z) of the direction faced)
static func _heading_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(d.x, d.z)

# --- walking ------------------------------------------------------------------------------------------

## A/D or the stick: dir +1 clockwise (seen from above: increasing angle), −1 anticlockwise
func walk(dir: float, running: bool, delta: float) -> void:
	if dir != 0.0:
		target = INF
		heading_dir = signf(dir)
	var want := 0.0
	if dir != 0.0:
		want = WALK_MS * (RUN_MULT if running else 1.0)
	elif target != INF:
		var left := _wrap(target - ang)
		if absf(left) * R_MID < 0.05:
			target = INF
		else:
			heading_dir = signf(left)
			want = minf(WALK_MS * RUN_MULT, maxf(0.4, absf(left) * R_MID * 1.4))
	speed = move_toward(speed, want, delta * (WALK_MS / 0.25))
	var da := heading_dir * speed * delta / R_MID
	if target != INF and absf(da) > absf(_wrap(target - ang)):
		da = _wrap(target - ang)
	ang = fposmod(ang + da, TAU)
	px += absf(da) * R_MID * PX_PER_M * signf(da)
	walk_dist += absf(da) * R_MID

static func _wrap(a: float) -> float:
	return fposmod(a + PI, TAU) - PI

## tap or click: walk to that angle on the ring (and, at a door, to the door)
func walk_to(a: float) -> void:
	target = fposmod(a, TAU)
	_mark(ring_xf(target, R_MID, 0.05))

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
		var want := _heading_to(f.position, ring_xf(float(o["ang"]), R_MID))
		if f.position.distance_to(captain.position) < 5.5:
			want = _heading_to(f.position, captain.position)            # turn to face the captain as they pass
		var h: float = f.get("heading")
		f.set("heading", h + _wrap(want - h) * (1.0 - exp(-delta * 5.0)))
		f.call("set_ground_speed", 0.0)
		f.call("step", delta)
	if holo_spin:
		holo_spin.rotation.y += delta * 0.4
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
	captain.position = ring_xf(ang, R_MID)
	var tangent := Vector3(-sin(ang), 0, cos(ang)) * heading_dir
	captain.set("heading", atan2(tangent.x, tangent.z))
	captain.call("set_ground_speed", speed)
	captain.call("step", delta)

var cam_fwd := Vector3.ZERO
var intro_t := 0.0             # on arrival: the station from high above, sinking down behind the captain
const INTRO_S := 3.5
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
	# the yard leans further and pulls back: its window and the ship beyond are the point of it
	var yard := pk * (1.0 if door_near() == "yard" else 0.0)
	yard_k = yard if delta >= 1.0 else move_toward(yard_k, yard, delta * 0.8)
	var yk := smoothstep(0.0, 1.0, yard_k)
	var f := cam_fwd.rotated(Vector3.UP, drag_yaw).slerp(out, 0.55 * pk + 0.3 * yk).normalized()
	var focus := captain.position + f * (2.5 + 3.2 * pk + 4.0 * yk) + Vector3(0, 0.9 - 1.2 * pk, 0)
	var dist := 19.0 + 7.0 * yk
	var pr := deg_to_rad(46.0 - 8.0 * pk - 6.0 * yk)     # leaning in: a little flatter, to see to the far wall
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
