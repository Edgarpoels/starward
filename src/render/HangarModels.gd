extends RefCounted
## 3D models for the spaceport hangar. Every fitted upgrade is built as its own part,
## so the player sees the ship (and the rover) change the moment a part is fitted.
## Parts are grouped by module group: build_ship() and build_rover() return
## {group: [MeshInstance3D, ...]} so the hangar can make the part being looked at glow.
##
## Ship frame: the deck-S hull from art/3d/ships (hull_S.glb, roof_S.glb), nose along +x.
## Its bounds in hull space are x −5..41, y −2.3..4.35, z −8.7..24.7; the holder node
## moves it so the ship's middle sits at the origin, standing on its landing legs.
## Rover frame: the same layout as RoverModel.gd (x forward, y left, z up, metres),
## turned into Godot's y-up space by rv().

const HULL_C := Vector3(18.0, 0.0, 8.0)   # middle of the hull in hull space
const X0 := -2.4                           # stern (the rear engine pods)
const X1 := 43.5                           # nose (the tips of the cargo prongs)
const TOP := 3.4                           # the saucer's upper deck
const BOT := -2.3                          # keel
const RX := 19.2                           # the saucer is round: rim radius
const RZ := 19.2
## The hull follows the hero art: ship-topdown.png is 1544 × 1774 px = 40 m × 46 m (S m per px),
## with the saucer's middle at pixel (824, 985) = HULL_C.
const TOP_ART := "res://art/gemini/ship/ship-topdown.png"
const BOT_ART := "res://art/gemini/ship/ship-underside.png"     # from LANDER-POSTER-v2 (Gemini)
const S := 0.0259
const ART_C := Vector2(824.0, 985.0)
const LEG_H := 2.6                         # keel height above the floor on its legs

const WHITE := Color(0.86, 0.87, 0.84)
const DARK := Color(0.24, 0.26, 0.29)
const GREEN := Color(0.24, 0.48, 0.37)
const GOLD := Color(0.85, 0.66, 0.28)
const BLUE := Color(0.45, 0.75, 1.0)
const RED := Color(0.85, 0.25, 0.2)
const ORANGE := Color(0.95, 0.5, 0.15)
const TAN := Color(0.62, 0.58, 0.48)
const VIOLET := Color(0.72, 0.5, 1.0)
const FED_BLUE := Color(0.16, 0.36, 0.78)
const TYRE := Color(0.17, 0.17, 0.18)
const OLIVE := Color(0.45, 0.45, 0.32)
const OLIVE_D := Color(0.3, 0.31, 0.24)

static var _mats := {}
static var plating := 0.13     # plate texture repeats per metre for new materials (0 = plain)
## Which painted plate set new materials use: "scout", "lander", "skiff", "grille" (Gemini
## textures in assets/tex) or "" for the plain procedural plates.
static var skin := "scout"

## the class fitted in each module group
static func classes(modules: Array, table: Dictionary) -> Dictionary:
	var out := {}
	for id in modules:
		var m: Dictionary = table.get(id, {})
		var g: String = m.get("group", "")
		if g != "":
			out[g] = maxi(int(out.get(g, 0)), int(m.get("class", 1)))
	return out

## Fight handling: the same sums as Encounter (_my_acc, _my_turn, top speed) with power
## shared evenly and nothing damaged. If the ship has combat_handling(), that is used instead.
static func handling(s) -> Dictionary:
	if s.has_method("combat_handling"):
		return s.combat_handling()
	var m: float = s.total_mass_t()
	var acc: float = maxf(70.0, s.retro_thrust_kn() / m * 2.0) + s.combat_acc_bonus()
	var turn: float = clampf(16000.0 / m, 170.0, 320.0) + s.combat_turn_bonus() + 6.0 * (s.skill("Navigation") - 1)
	var top: float = 190.0 + s.combat_top_bonus()
	return {"mass_t": m, "acc": acc, "turn": turn, "top": top}

var parts := {}          # group -> Array of MeshInstance3D
var _group := ""         # the group the next mesh belongs to

# --- small helpers -------------------------------------------------------------

static func mat(col: Color, metal: float = 0.25, rough: float = 0.6, glow: float = 0.0) -> StandardMaterial3D:
	var k := "%s|%.2f|%.2f|%.2f|%.2f|%s" % [col.to_html(), metal, rough, glow, plating, skin]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.metallic = metal
		m.roughness = rough
		m.metallic_specular = 0.6
		if col.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif glow <= 0.0 and plating > 0.0:
			panelled(m, plating)
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = Color(col.r, col.g, col.b)
			m.emission_energy_multiplier = glow
		_mats[k] = m
	return _mats[k]

static var _panel_tex: Array = []

## Plate seams, rivets and a little wear, laid on by triplanar mapping so the primitive
## parts and the hull need no UVs. scale = texture repeats per metre (4 plates per repeat).
static func panelled(m: StandardMaterial3D, scale: float, kind: String = "-") -> void:
	var t: Array = plates(skin if kind == "-" else kind)
	m.albedo_texture = t[0]
	m.normal_enabled = true
	m.normal_texture = t[1]
	m.normal_scale = 0.8
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

static var _sets := {}

## [albedo, normal] for a plate set; falls back to the procedural plates if the files are missing.
static func plates(kind: String) -> Array:
	if _panel_tex.is_empty():
		_panel_tex = _make_panels()
	if kind == "":
		return _panel_tex
	if not _sets.has(kind):
		var a := "res://assets/tex/%s_albedo.jpg" % kind
		var n := "res://assets/tex/%s_normal.png" % kind
		_sets[kind] = [load(a), load(n)] if ResourceLoader.exists(a) and ResourceLoader.exists(n) else _panel_tex
	return _sets[kind]

## A material wrapped in one of the colour textures (tyre tread, hazard stripes), triplanar.
static func textured(file: String, scale: float, normal: String = "", rough: float = 0.8) -> StandardMaterial3D:
	var k := "tex|%s|%.3f" % [file, scale]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/tex/%s" % file)
		if normal != "":
			m.normal_enabled = true
			m.normal_texture = load("res://assets/tex/%s" % normal)
		m.roughness = rough
		m.metallic = 0.1
		m.uv1_triplanar = true
		m.uv1_triplanar_sharpness = 4.0
		m.uv1_scale = Vector3.ONE * scale
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mats[k] = m
	return _mats[k]

static func _make_panels() -> Array:
	const N := 256
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var col := Image.create(N, N, false, Image.FORMAT_RGB8)
	var hgt := Image.create(N, N, false, Image.FORMAT_RGB8)
	var shade := PackedFloat32Array()
	shade.resize(16)
	for i in 16:
		shade[i] = rng.randf_range(0.9, 1.0)         # each plate a slightly different grey
	for y in N:
		for x in N:
			var px := x % 64
			var py := y % 64
			var plate := (x / 64) + (y / 64) * 4
			var v := shade[plate] - rng.randf() * 0.025
			var h := 1.0
			if px < 2 or py < 2:                    # seam between plates
				v *= 0.8
				h = 0.0
			elif (px < 4 or py < 4):
				v *= 0.93
				h = 0.5
			elif plate % 5 == 2 and py > 30 and py < 33 and px > 10 and px < 54:
				v *= 0.8                             # a hatch line inside some plates
				h = 0.3
			for c in [Vector2i(7, 7), Vector2i(57, 7), Vector2i(7, 57), Vector2i(57, 57)]:
				if Vector2i(px, py).distance_squared_to(c) <= 2:
					v *= 0.75                        # rivets
					h = 1.0
			col.set_pixel(x, y, Color(v, v, v))
			hgt.set_pixel(x, y, Color(h, h, h))
	hgt.bump_map_to_normal_map(3.0)
	col.generate_mipmaps()
	hgt.generate_mipmaps()
	return [ImageTexture.create_from_image(col), ImageTexture.create_from_image(hgt)]

## Gives the hull and roof from the glb files the same plating as the parts.
static func plate_glb(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is StandardMaterial3D and (src as StandardMaterial3D).albedo_texture == null:
				var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.metallic = maxf(m.metallic, 0.3)
				m.roughness = 0.45
				panelled(m, 0.13)
				mi.set_surface_override_material(i, m)
	for c in n.get_children():
		plate_glb(c)

func _add(parent: Node3D, mesh: Mesh, pos: Vector3, m: Material, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	if _group != "":
		if not parts.has(_group):
			parts[_group] = []
		parts[_group].append(mi)
	return mi

func box(parent: Node3D, pos: Vector3, size: Vector3, col: Color, rot: Vector3 = Vector3.ZERO, glow: float = 0.0) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _add(parent, bm, pos, mat(col, 0.25, 0.6, glow), rot)

## a cylinder along y; rot turns it (Vector3(0, 0, PI / 2) lays it along x)
func cyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, col: Color, rot: Vector3 = Vector3.ZERO, glow: float = 0.0, sides: int = 32) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	return _add(parent, cm, pos, mat(col, 0.3, 0.5, glow), rot)

func ball(parent: Node3D, pos: Vector3, r: float, col: Color, glow: float = 0.0, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	return _add(parent, sm, pos, mat(col, 0.2, 0.4, glow), Vector3.ZERO, scl)

## turn a part so its own y axis (a cylinder's length) points along d, in its parent's space
static func point_y(n: Node3D, d: Vector3) -> void:
	var u := d.normalized()
	if u.dot(Vector3.UP) < -0.999:
		n.basis = Basis(Vector3.RIGHT, PI)
	else:
		n.basis = Basis(Quaternion(Vector3.UP, u))

## a point on the rim ellipse at angle a (0 = nose), in hull space
func rim(a: float, grow: float = 0.0) -> Vector3:
	return HULL_C + Vector3(cos(a) * (ax + grow), 0.0, sin(a) * (az + grow))

# --- the ship --------------------------------------------------------------------

## The frame the fitted parts hang on. The scout's saucer by default; the Vanguard sets its own.
var ax := RX                    # half length and half beam of the ellipse the rim parts sit on
var az := RZ
var x0 := X0                    # stern
var cargo_x := X0 + 8.0         # first cargo pod and its distance off the centre line
var cargo_z := RZ * 0.45
var tank_at := Vector3(-15.0, 0.0, 2.6)    # first fuel capsule (hull-relative x, -, z)
var tank_along_x := false       # Vanguard: capsules in a line along each flank
var chute_at := Vector3(X0 + 4.0, TOP, HULL_C.z)
var radar_at := HULL_C + Vector3(14.0, 3.0, -18.05)
var grav_at := HULL_C + Vector3(-2.0, TOP, 0.0)
var grav_r := 5.0
var keel_ribs := true

func _frame(hull_id: String) -> void:
	ax = RX; az = RZ; x0 = X0; cargo_x = X0 + 8.0; cargo_z = RZ * 0.45
	tank_at = Vector3(-15.0, 0.0, 2.6); tank_along_x = false
	chute_at = Vector3(X0 + 4.0, TOP, HULL_C.z); radar_at = HULL_C + Vector3(14.0, 3.0, -18.05)
	grav_at = HULL_C + Vector3(-2.0, TOP, 0.0); grav_r = 5.0; keel_ribs = true
	HP_AT = [HULL_C + Vector3(8.0, TOP + 0.4, 5.0), HULL_C + Vector3(16.5, 3.4, 6.1)]
	if hull_id == "vanguard":
		ax = 24.0; az = 10.5; x0 = HULL_C.x - 24.0
		cargo_x = HULL_C.x - 9.0; cargo_z = 7.6
		tank_at = Vector3(-21.0, 0.0, 7.6); tank_along_x = true
		chute_at = Vector3(HULL_C.x - 15.0, 7.2, HULL_C.z)
		radar_at = HULL_C + Vector3(-3.0, 7.3, 2.2)
		grav_at = HULL_C + Vector3(-8.0, 8.6, 0.0); grav_r = 2.6
		keel_ribs = false
		HP_AT = [HULL_C + Vector3(3.0, 5.9, 0.0), HULL_C + Vector3(-17.0, 7.2, 0.0)]

## Builds the ship with these modules into `root`. Returns the holder node.
## The ship stands on its legs with the keel LEG_H above the floor (y = 0).
func build_ship(root: Node3D, modules: Array, table: Dictionary, hull_id: String = "scout") -> Node3D:
	parts.clear()
	var c: Dictionary = classes(modules, table)
	_frame(hull_id)
	var holder := Node3D.new()
	root.add_child(holder)
	if hull_id == "vanguard":
		holder.scale = Vector3.ONE * 1.15
	elif hull_id == "skiff":
		holder.scale = Vector3.ONE * 0.6
	holder.position = Vector3(0.0, (LEG_H - BOT) * holder.scale.y, 0.0)
	var ship := Node3D.new()
	ship.position = -HULL_C
	holder.add_child(ship)
	_group = ""
	if hull_id == "skiff":
		_skiff(ship)
	elif hull_id == "vanguard":
		_vanguard(ship)
	else:
		_hull(ship)
	_legs(ship)
	_landing_engine(ship, int(c.get("engine", 1)))
	_heat_shield(ship, int(c.get("shield", 1)))
	_tanks(ship, int(c.get("tank", 1)))
	_cargo(ship, int(c.get("cargo", 1)))
	_armour(ship, int(c.get("armour", 1)))
	_thrusters(ship, int(c.get("thruster", 1)))
	_gravdrive(ship, int(c.get("gravdrive", 0)))
	_deflector(ship, int(c.get("deflector", 0)))
	_medbay(ship, int(c.get("medbay", 0)))
	var hp := hardpoints(modules, table)
	var caps_done := false
	for i in HARDPOINTS:
		var id: String = hp[i]
		if id == "":
			continue
		var g := String(table[id]["group"])
		var cls := int(table[id].get("class", 1))
		var base: Vector3 = HP_AT[i]
		var before := _part_count()
		if g in ["laser", "cannon"]:                  # a bolt gun is a turret too
			_laser(ship, cls, int(c.get("lens", 0)), 0 if caps_done else int(c.get("capacitor", 0)), hull_id == "vanguard", base, "hp%d" % (i + 1))
			caps_done = true
		else:
			_missiles(ship, cls, base, "hp%d" % (i + 1))
		_tag_slot(i, g, before)
	if not caps_done and int(c.get("capacitor", 0)) > 0:     # a capacitor bank with no laser yet
		_laser(ship, 0, 0, int(c.get("capacitor", 0)), false, HP_AT[0], "capacitor")
	_chute(ship, int(c.get("chute", 0)))
	_radar(ship, int(c.get("radar", 1)))
	_group = ""
	if _hull_mat != null:
		_hull_mat.set_shader_parameter("ship_origin", ship.global_position)
		_hull_mat.set_shader_parameter("ship_scale", ship.global_transform.basis.get_scale().x)
	return holder

# --- weapon hardpoints ------------------------------------------------------------------

const HARDPOINTS := 2
## as BP-SCOUT labels them: hardpoint 1 on the saucer ahead of the dome, hardpoint 2 on the
## prong away from the cockpit
var HP_AT := [HULL_C + Vector3(8.0, TOP + 0.4, 5.0), HULL_C + Vector3(16.5, 3.4, 6.1)]   # set per hull in _frame

## the first two weapon modules, in order (the same rule as ShipState.hardpoints)
static func hardpoints(modules: Array, table: Dictionary) -> Array:
	var out := []
	for id in modules:
		if String(table.get(id, {}).get("group", "")) in ["laser", "missile", "cannon"] and out.size() < HARDPOINTS:
			out.append(String(id))
	while out.size() < HARDPOINTS:
		out.append("")
	return out

func _part_count() -> Dictionary:
	var d := {}
	for g in parts:
		d[g] = (parts[g] as Array).size()
	return d

## parts drawn for a hardpoint glow when either the slot or its weapon family is picked
func _tag_slot(i: int, family: String, before: Dictionary) -> void:
	var key := "hp%d" % (i + 1)
	for mi in parts.get(key, []):
		if not parts.has(family):
			parts[family] = []
		if not mi in parts[family]:
			parts[family].append(mi)
	for g in ["lens", "capacitor"]:
		for k in range(int(before.get(g, 0)), (parts.get(g, []) as Array).size()):
			parts[key].append(parts[g][k])

# --- the hull, after the hero art -----------------------------------------------------

var _hull_mat: ShaderMaterial

## a point on the top-down art (full-size pixels) in hull space, at height y
static func art(px: float, py: float, y: float = 0.0) -> Vector3:
	return HULL_C + Vector3((ART_C.y - py) * S, y, (px - ART_C.x) * S)

func _hbox(p: Node3D, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _add(p, bm, pos, _hull_mat, rot)

func _hcyl(p: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, rot: Vector3 = Vector3.ZERO, sides: int = 48) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	return _add(p, cm, pos, _hull_mat, rot)

## a prism from `back` to `nose` (hull space, along x): width and the bottom/top heights
## shrink towards the nose. Each face is laid down both ways round with its outward normal,
## so it shows whichever way the winding falls.
func _hwedge(p: Node3D, back: Vector3, nose: Vector3, w0: float, y0b: float, y0t: float, w1: float, y1b: float, y1t: float) -> MeshInstance3D:
	var v := [back + Vector3(0, y0b, -w0 * 0.5), back + Vector3(0, y0b, w0 * 0.5), back + Vector3(0, y0t, w0 * 0.5), back + Vector3(0, y0t, -w0 * 0.5),
		nose + Vector3(0, y1b, -w1 * 0.5), nose + Vector3(0, y1b, w1 * 0.5), nose + Vector3(0, y1t, w1 * 0.5), nose + Vector3(0, y1t, -w1 * 0.5)]
	var mid := Vector3.ZERO
	for q in v:
		mid += q / 8.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [3, 2, 6, 7], [0, 3, 7, 4], [1, 2, 6, 5]]:
		var a: Vector3 = v[f[0]]
		var b: Vector3 = v[f[1]]
		var c: Vector3 = v[f[2]]
		var d: Vector3 = v[f[3]]
		var n := (b - a).cross(c - a).normalized()
		if n.dot((a + b + c + d) * 0.25 - mid) < 0.0:
			n = -n
		for tri in [[a, b, c], [a, c, d], [a, c, b], [a, d, c]]:
			for q in tri:
				st.set_normal(n)
				st.add_vertex(q)
	return _add(p, st.commit(), Vector3.ZERO, _hull_mat)

## a cylinder lying from a to b (hull space)
func _hrod(p: Node3D, a: Vector3, b: Vector3, r: float, r_end: float = -1.0) -> MeshInstance3D:
	var c := _hcyl(p, (a + b) * 0.5, r if r_end < 0.0 else r_end, r, a.distance_to(b), Vector3.ZERO, 32)
	point_y(c, b - a)
	return c

## The saucer, its dome, the cross-arm with side turbines, the spine and the two cargo
## prongs, the cockpit pod on its arm, the dorsal nacelle and the rear engine pods,
## all wearing the painted top-down art; rim windows glow blue astern and warm forward.
func _hull(ship: Node3D) -> void:
	_group = ""
	_hull_mat = ShaderMaterial.new()
	_hull_mat.shader = preload("res://src/render/hull_project.gdshader")
	_hull_mat.set_shader_parameter("top_tex", load(TOP_ART))
	_hull_mat.set_shader_parameter("panel_tex", plates(skin)[0])
	_hull_mat.set_shader_parameter("rect", Vector4(HULL_C.x + ART_C.y * S, HULL_C.z - ART_C.x * S, 1544.0 * S, 1774.0 * S))
	# the underside wears the lander poster's bottom view (crop 940 x 720 px, landing engine at 371, 336;
	# 330 px to the rim), turned so the nose is up and mirrored to keep the cockpit pod to port
	var bs := RX / 330.0
	_hull_mat.set_shader_parameter("bot_tex", load(BOT_ART))
	_hull_mat.set_shader_parameter("bot_rect", Vector4(HULL_C.x + (939.0 - 371.0) * bs, HULL_C.z - 336.0 * bs, 720.0 * bs, 940.0 * bs))
	_hull_mat.set_shader_parameter("has_bot", 1.0)
	var c := HULL_C
	# saucer: keel bowl, rim band, upper deck
	_hcyl(ship, c + Vector3(0, -0.8, 0), RX, RX * 0.76, 3.0, Vector3.ZERO, 96)
	cyl(ship, c + Vector3(0, 1.45, 0), RX, RX, 1.5, Color(0.3, 0.32, 0.35), Vector3.ZERO, 0.0, 96)
	_hcyl(ship, c + Vector3(0, 2.7, 0), RX - 1.6, RX, 1.0, Vector3.ZERO, 96)
	_hcyl(ship, c + Vector3(0, 3.3, 0), RX - 1.6, RX - 1.6, 0.2, Vector3.ZERO, 96)
	for k in 72:                                   # rim windows: a blue band astern, warm rows forward
		var a := TAU * k / 72.0
		var aft := cos(a) < -0.35
		var at := c + Vector3(cos(a) * (RX + 0.03), 1.45, sin(a) * (RX + 0.03))
		if aft:
			box(ship, at, Vector3(0.12, 1.0, 1.55), Color(0.55, 0.85, 1.0), Vector3(0, -a, 0), 2.4)
		else:
			for y in [-0.3, 0.3]:
				box(ship, at + Vector3(0, y, 0), Vector3(0.12, 0.32, 0.7), Color(1.0, 0.78, 0.45), Vector3(0, -a, 0), 1.5)
	# dome and collar
	_hcyl(ship, art(824, 960, 3.75), 5.0, 5.3, 0.7)
	var dome := SphereMesh.new()
	dome.radius = 3.6
	dome.height = 7.2
	dome.radial_segments = 48
	dome.rings = 24
	_add(ship, dome, art(824, 960, 4.0), _hull_mat, Vector3.ZERO, Vector3(1, 0.7, 1))
	# cross-arm and its turbines
	_hbox(ship, art(824, 955, 3.0), Vector3(4.9, 1.8, 31.3))
	for px in [170.0, 1478.0]:
		var at := art(px, 955, 2.4)
		_hcyl(ship, at, 2.3, 2.3, 5.6, Vector3(0, 0, PI * 0.5))
		cyl(ship, at + Vector3(2.85, 0, 0), 1.7, 1.7, 0.15, Color(0.12, 0.13, 0.15), Vector3(0, 0, PI * 0.5))
		cyl(ship, at + Vector3(-2.85, 0, 0), 1.6, 1.6, 0.1, Color(0.55, 0.85, 1.0), Vector3(0, 0, PI * 0.5), 2.5)
	# spine, cargo bay and the two prongs
	_hwedge(ship, art(828, 780, 0.0), art(828, 340, 0.0), 8.7, 2.0, 3.9, 7.0, 1.6, 2.6)   # spine, sloping to the bay
	box(ship, art(824, 230, 1.0), Vector3(7.0, 2.6, 7.0), Color(0.12, 0.13, 0.15))     # cargo bay: an open recess
	for k in 5:
		box(ship, art(824, 120 + k * 50, 2.35), Vector3(0.25, 0.12, 7.0), Color(0.5, 0.52, 0.55))
	for px in [587.0, 1061.0]:            # the prongs: prisms that taper to the nose (BP-SCOUT side view)
		var back := art(px, 420, 0.0)
		var nose := art(px, 0, 0.0)
		_hwedge(ship, back, nose, 5.3, -1.0, 3.6, 3.4, 0.3, 1.5)
		box(ship, nose + Vector3(-0.05, 0.9, 0), Vector3(0.1, 1.0, 3.1), GOLD)
	# cockpit pod on its arm
	_hrod(ship, art(160, 600, 1.5), art(560, 800, 2.0), 1.1)
	# a round pod with a bulbous glazed nose, B-52 style: a stepped windscreen of small panes
	var pr := 1.6                         # pod radius: slim enough to sit inside the saucer's height
	var nose_c := art(127, 330, 1.5)
	_hrod(ship, art(127, 700, 1.5), nose_c, pr, pr)
	var nose := SphereMesh.new()
	nose.radius = pr
	nose.height = pr * 2.0
	nose.radial_segments = 40
	nose.rings = 20
	_add(ship, nose, nose_c, _hull_mat, Vector3.ZERO, Vector3(1.5, 1, 1))
	var glass := mat(Color(0.32, 0.6, 0.85), 0.6, 0.15, 0.6)
	for row in [[12.0, 6, 0.62], [34.0, 5, 0.52], [56.0, 3, 0.45]]:      # elevation, panes, pane size
		var el := deg_to_rad(float(row[0]))
		var n_p := int(row[1])
		for k in n_p:
			var th := deg_to_rad(-55.0 + 110.0 * (k + 0.5) / n_p)
			var dir := Vector3(cos(el) * cos(th), sin(el), cos(el) * sin(th))
			var pos := nose_c + Vector3(dir.x * pr * 1.5, dir.y * pr, dir.z * pr) * 1.01
			var nrm := Vector3(dir.x / 1.5, dir.y, dir.z).normalized()
			var bm := BoxMesh.new()
			bm.size = Vector3(float(row[2]), float(row[2]) * 0.72, 0.06)
			var pane := _add(ship, bm, pos, glass)
			pane.basis = Basis.looking_at(-nrm, Vector3.UP if absf(nrm.y) < 0.95 else Vector3.RIGHT)
	cyl(ship, art(127, 700, 1.5), 1.7, 1.7, 0.3, DARK, Vector3(0, 0, PI * 0.5))     # the collar where the pod meets its arm
	# the two dorsal nacelles astern, high on raked pylons (BP-SCOUT back and front views)
	for side in [-1.0, 1.0]:
		var na := c + Vector3(-11.0, TOP + 5.2, side * 15.5)
		var nb := c + Vector3(1.0, TOP + 5.2, side * 15.5)
		_hrod(ship, na, nb, 1.35, 1.15)
		ball(ship, nb + Vector3(0.1, 0, 0), 1.15, Color(0.82, 0.84, 0.86), 0.0, Vector3(1.6, 1, 1))
		cyl(ship, na + Vector3(-0.08, 0, 0), 1.05, 1.05, 0.12, Color(0.12, 0.13, 0.15), Vector3(0, 0, PI * 0.5))
		box(ship, (na + nb) * 0.5 + Vector3(0, 0, side * 1.3), Vector3(7.0, 0.35, 0.1), Color(0.55, 0.85, 1.0), Vector3.ZERO, 2.6)
		_hrod(ship, c + Vector3(-6.0, TOP, side * 6.5), (na + nb) * 0.5 + Vector3(0, -0.8, 0), 0.55, 0.4)
		_hbox(ship, c + Vector3(-6.0, TOP + 0.3, side * 6.5), Vector3(3.0, 0.7, 2.0))
	# rear radiator fins
	for px in [465.0, 1183.0]:
		_hbox(ship, art(px, 1290, 3.55), Vector3(5.5, 0.6, 4.6))

## The Federation skiff: a plain white lens, not the scout's saucer. A raised cabin with a wide
## canopy at the bow, a blue Federation band, one tail fin and two small engines astern.
func _skiff(ship: Node3D) -> void:
	_group = ""
	_hull_mat = null
	var c := HULL_C
	var lens := SphereMesh.new()
	lens.radius = 1.0
	lens.height = 2.0
	lens.radial_segments = 64
	lens.rings = 24
	_add(ship, lens, c + Vector3(0, 0.5, 0), mat(WHITE, 0.3, 0.45), Vector3.ZERO, Vector3(RX, 2.9, RZ * 0.92))
	var band := cyl(ship, c + Vector3(0, 0.5, 0), 1.0, 1.0, 0.9, FED_BLUE, Vector3.ZERO, 0.0, 64)
	band.scale = Vector3(RX * 1.004, 1.0, RZ * 0.924)
	var cab := box(ship, c + Vector3(7.0, 3.6, 0), Vector3(12.0, 2.6, 9.0), WHITE)
	cab.rotation = Vector3(0, 0, 0.05)
	box(ship, c + Vector3(13.2, 3.5, 0), Vector3(1.0, 1.7, 8.2), Color(0.45, 0.75, 1.0, 0.9), Vector3(0, 0, -0.75), 1.0)
	for side in [-1.0, 1.0]:
		box(ship, c + Vector3(7.0, 3.9, side * 4.52), Vector3(8.0, 0.8, 0.06), Color(0.45, 0.75, 1.0), Vector3.ZERO, 0.8)
	box(ship, c + Vector3(-12.0, 5.2, 0), Vector3(6.5, 5.0, 0.5), WHITE, Vector3(0, 0, 0.45))     # tail fin
	box(ship, c + Vector3(-12.9, 6.4, 0), Vector3(2.4, 1.0, 0.56), FED_BLUE, Vector3(0, 0, 0.45))
	for side in [-1.0, 1.0]:                  # two engines astern
		var e := c + Vector3(-15.5, 1.4, side * 5.0)
		cyl(ship, e, 1.4, 1.4, 6.0, Color(0.7, 0.72, 0.75), Vector3(0, 0, PI * 0.5))
		cyl(ship, e + Vector3(-3.05, 0, 0), 1.1, 1.1, 0.12, Color(0.55, 0.85, 1.0), Vector3(0, 0, PI * 0.5), 2.5)
	ball(ship, c + Vector3(-3.0, 3.3, 0), 2.2, Color(0.82, 0.84, 0.86), 0.0, Vector3(1.3, 0.5, 1.0))

## The Vanguard, after BP-VANGUARD (Pyre-class heavy starship SG-08): a six-sided armoured
## wedge that narrows to the prow, a raised bridge spine, twin prow cannons, six vectored
## nozzles in a cluster astern, two dorsal fins and four swept lateral fins. Its upward faces
## wear the colour turnaround's plan view (hex ablative plates, rust with red bands).
const VG_ART := "res://art/gemini/vanguard/vanguard-topdown.png"
const VG_S := 48.0 / 830.0          # metres (hull units) per pixel of the plan view
const VG_RUST := Color(0.5, 0.36, 0.25)
const VG_RED := Color(0.55, 0.2, 0.17)

func _vanguard(ship: Node3D) -> void:
	_group = ""
	_hull_mat = ShaderMaterial.new()
	_hull_mat.shader = preload("res://src/render/hull_project.gdshader")
	_hull_mat.set_shader_parameter("top_tex", load(VG_ART))
	_hull_mat.set_shader_parameter("panel_tex", plates(skin)[0])
	_hull_mat.set_shader_parameter("side_col", Vector3(0.52, 0.4, 0.3))
	_hull_mat.set_shader_parameter("rect", Vector4(HULL_C.x + (964.0 - 430.0) * VG_S, HULL_C.z - 265.0 * VG_S, 532.0 * VG_S, 965.0 * VG_S))
	var c := HULL_C
	# hull: x, keel y, chine y, deck y, then half-widths at keel, chine and deck
	_loft(ship, [[-24.0, -2.3, 0.6, 3.4, 5.5, 8.4, 6.5], [-8.0, -2.3, 0.6, 3.4, 6.5, 11.0, 8.5],
		[8.0, -2.0, 0.5, 3.0, 5.0, 9.5, 6.5], [18.0, -1.2, 0.5, 2.2, 2.6, 6.0, 3.5], [24.0, -0.2, 0.5, 1.2, 0.6, 2.0, 0.8]])
	# the raised bridge spine
	_loft(ship, [[-22.0, 3.2, 5.5, 7.2, 5.0, 5.5, 3.0], [-6.0, 3.2, 5.6, 7.4, 5.5, 6.0, 3.5],
		[10.0, 2.9, 4.2, 5.0, 3.0, 3.0, 1.8], [20.0, 2.1, 2.6, 2.8, 1.0, 1.0, 0.5]])
	# command bridge: a hexagonal turret with a dark window band
	_hcyl(ship, c + Vector3(-8.0, 8.1, 0), 2.0, 2.4, 1.4, Vector3.ZERO, 6)
	cyl(ship, c + Vector3(-8.0, 8.2, 0), 2.25, 2.25, 0.35, Color(0.18, 0.3, 0.4), Vector3.ZERO, 1.2, 6)
	box(ship, c + Vector3(3.5, 5.75, 0), Vector3(3.0, 0.25, 2.6), Color(0.2, 0.32, 0.42), Vector3(0, 0, -0.32), 0.9)
	# twin prow cannons in armoured housings
	for side in [-1.0, 1.0]:
		var z: float = side * 3.5
		_hbox(ship, c + Vector3(13.0, 1.0, z), Vector3(8.0, 2.2, 2.6))
		cyl(ship, c + Vector3(22.5, 1.0, z), 0.62, 0.62, 13.0, Color(0.33, 0.3, 0.27), Vector3(0, 0, PI * 0.5), 0.0, 20)
		cyl(ship, c + Vector3(28.4, 1.0, z), 0.85, 0.85, 2.0, Color(0.25, 0.23, 0.21), Vector3(0, 0, PI * 0.5), 0.0, 20)
		cyl(ship, c + Vector3(29.45, 1.0, z), 0.4, 0.4, 0.06, Color(0.05, 0.05, 0.05), Vector3(0, 0, PI * 0.5))
	# six vectored nozzles in a cluster astern
	for nz in [Vector2(-2.8, 4.4), Vector2(2.8, 4.4), Vector2(-6.0, 1.6), Vector2(6.0, 1.6), Vector2(-2.8, -0.6), Vector2(2.8, -0.6)]:
		var at: Vector3 = c + Vector3(-24.5, nz.y, nz.x)
		cyl(ship, at, 1.9, 1.9, 3.2, Color(0.4, 0.31, 0.24), Vector3(0, 0, PI * 0.5), 0.0, 24)
		cyl(ship, at + Vector3(-2.1, 0, 0), 1.75, 1.35, 1.2, Color(0.2, 0.19, 0.18), Vector3(0, 0, PI * 0.5), 0.0, 24)
		cyl(ship, at + Vector3(-2.65, 0, 0), 1.2, 1.2, 0.08, Color(1.0, 0.55, 0.25), Vector3(0, 0, PI * 0.5), 2.2, 24)
	# dorsal fins, canted outwards
	for side in [-1.0, 1.0]:
		box(ship, c + Vector3(-19.5, 9.4, side * 2.6), Vector3(5.5, 5.0, 0.4), VG_RUST, Vector3(side * 0.35, 0, 0.55))
		box(ship, c + Vector3(-20.6, 11.4, side * 3.3), Vector3(2.2, 1.0, 0.45), VG_RED, Vector3(side * 0.35, 0, 0.55))
	# four swept lateral fins, rooted in the chine and drooping a little (they wear the plan-view paint)
	for f in [[-10.0, 11.0, 5.0], [7.5, 9.6, 3.6]]:
		for side in [-1.0, 1.0]:
			var fin := _hbox(ship, c + Vector3(f[0], 0.4, side * (f[1] + f[2] * 0.5 - 0.6)), Vector3(4.6, 0.4, f[2]), Vector3(side * 0.18, side * 0.4, 0))
			fin.name = "fin"
	# lateral thruster nacelles low on the flanks
	for side in [-1.0, 1.0]:
		_hrod(ship, c + Vector3(-20.0, -0.6, side * 7.6), c + Vector3(-4.0, -0.6, side * 7.6), 1.4, 1.1)
		box(ship, c + Vector3(-12.0, 0.6, side * 10.3), Vector3(10.0, 0.25, 0.1), VG_RED)

## a hull of six-sided sections joined end to end (hull-relative): each section is
## [x, keel y, chine y, deck y, keel half-width, chine half-width, deck half-width]
func _loft(p: Node3D, secs: Array) -> MeshInstance3D:
	var c := HULL_C
	var rings := []
	for sc in secs:
		var x: float = sc[0]
		rings.append([c + Vector3(x, sc[1], -sc[4]), c + Vector3(x, sc[2], -sc[5]), c + Vector3(x, sc[3], -sc[6]),
			c + Vector3(x, sc[3], sc[6]), c + Vector3(x, sc[2], sc[5]), c + Vector3(x, sc[1], sc[4])])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings.size() - 1:
		var axis := c + Vector3((float(secs[i][0]) + float(secs[i + 1][0])) * 0.5, float(secs[i][2]), 0)
		for j in 6:
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][(j + 1) % 6]
			var d: Vector3 = rings[i + 1][j]
			var e: Vector3 = rings[i + 1][(j + 1) % 6]
			_quad_both(st, a, b, e, d, (a + b + d + e) * 0.25 - axis)
	for end in [0, rings.size() - 1]:          # caps
		var out := Vector3(-1, 0, 0) if end == 0 else Vector3(1, 0, 0)
		var r: Array = rings[end]
		_quad_both(st, r[0], r[1], r[4], r[5], out)
		_quad_both(st, r[1], r[2], r[3], r[4], out)
	return _add(p, st.commit(), Vector3.ZERO, _hull_mat)

## a quad laid down both ways round, lit from the side `out` points to
func _quad_both(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length() < 0.0001:
		n = (c - a).cross(d - a)
	n = n.normalized()
	if n.dot(out) < 0.0:
		n = -n
	for tri in [[a, b, c], [a, c, d], [a, c, b], [a, d, c]]:
		for q in tri:
			st.set_normal(n)
			st.add_vertex(q)

func _legs(p: Node3D) -> void:
	_group = ""
	cyl(p, HULL_C + Vector3(0, BOT - 0.05, 0), 3.6, 3.9, 0.5, Color(0.3, 0.32, 0.35), Vector3.ZERO, 0.0, 48)   # engine collar
	for k in (8 if keel_ribs else 0):        # keel ribs, as on BP-LANDER's underside
		var a := TAU * (k + 0.5) / 8.0
		var r0 := 4.2
		var r1 := ax * 0.74
		var mid := HULL_C + Vector3(cos(a), 0, sin(a)) * (r0 + r1) * 0.5 + Vector3(0, BOT + 0.05, 0)
		box(p, mid, Vector3(r1 - r0, 0.3, 1.1), Color(0.62, 0.64, 0.66), Vector3(0, -a, 0))
	for a in [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:   # leg bays: dark wells the legs fold into
		var bay := HULL_C + Vector3(cos(a), 0, sin(a)) * Vector3(ax, 0, az) * 0.53 + Vector3(0, BOT + 0.02, 0)
		box(p, bay, Vector3(6.0, 0.2, 2.4), Color(0.08, 0.09, 0.1), Vector3(0, -a, 0))
	for a in [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:
		var foot := HULL_C + Vector3(cos(a) * ax * 0.62, BOT - LEG_H, sin(a) * az * 0.62)
		var hip := HULL_C + Vector3(cos(a) * ax * 0.45, BOT + 0.3, sin(a) * az * 0.45)
		var mid := (foot + hip) * 0.5
		var d := hip - foot
		var leg := cyl(p, mid, 0.34, 0.34, d.length(), DARK)
		point_y(leg, d)
		var ram_top := hip + Vector3(-cos(a), 0, -sin(a)) * 2.2      # the hydraulic ram that pushes the leg out
		var ram := cyl(p, (ram_top + mid) * 0.5, 0.16, 0.16, ram_top.distance_to(mid), Color(0.7, 0.72, 0.74))
		point_y(ram, mid - ram_top)
		cyl(p, foot + Vector3(0, 0.12, 0), 0.9, 1.1, 0.24, DARK)
		box(p, foot + Vector3(0, 0.3, 0), Vector3(1.4, 0.3, 0.5), Color(0.62, 0.64, 0.66), Vector3(0, -a, 0))

## landing engine: more and bigger nozzle bells under the keel, one per class
func _landing_engine(p: Node3D, cls: int) -> void:
	_group = "engine"
	var n := maxi(1, cls)
	for k in n:
		var a := TAU * k / n
		var off := Vector3.ZERO if n == 1 else Vector3(cos(a), 0, sin(a)) * 3.2
		var r := 1.1 + 0.18 * cls
		cyl(p, HULL_C + off + Vector3(-2.0, BOT - 0.8, 0), r * 0.45, r, 1.6, DARK)
		cyl(p, HULL_C + off + Vector3(-2.0, BOT - 1.62, 0), r * 0.95, r * 0.95, 0.06, ORANGE, Vector3.ZERO, 1.5)

## heat shield: a plate over the keel; thicker and darker per class
func _heat_shield(p: Node3D, cls: int) -> void:
	_group = "shield"
	var col: Color = [Color(0.55, 0.56, 0.58), Color(0.45, 0.33, 0.24), Color(0.16, 0.15, 0.15)][clampi(cls - 1, 0, 2)]
	var th := 0.2 + 0.25 * (cls - 1)
	var plate := cyl(p, HULL_C + Vector3(0, BOT - th * 0.5, 0), 1.0, 1.0, th, col, Vector3.ZERO, 0.0, 40)
	if cls <= 1 and _hull_mat != null and keel_ribs:     # the standard shield is the painted keel itself
		plate.material_override = _hull_mat
	plate.scale = Vector3(ax * 0.82, 1.0, az * (0.82 if keel_ribs else 0.55))
	if cls >= 3:          # a glowing edge: the ablative layer
		var rim_ring := cyl(p, HULL_C + Vector3(0, BOT - th, 0), 1.0, 1.0, 0.06, ORANGE, Vector3.ZERO, 0.8, 40)
		rim_ring.scale = Vector3(ax * 0.83, 1.0, az * (0.83 if keel_ribs else 0.56))

## fuel tanks: capsules in a row across the rear top deck, beside the parachute drum
## (where BP-SCOUT shows them): two for class 2, four for class 3, six for class 4
func _tanks(p: Node3D, cls: int) -> void:
	_group = "tank"
	if cls < 2:
		return
	var r := 0.75
	var ln := 2.8
	for k in cls - 1:
		for side in [-1.0, 1.0]:
			var at := HULL_C + Vector3(tank_at.x, TOP + r, side * (tank_at.z + 1.7 * k))
			if tank_along_x:          # the Vanguard: in a line down each flank of the deck
				at = HULL_C + Vector3(tank_at.x + 3.6 * k, TOP + r, side * tank_at.z)
			cyl(p, at, r, r, ln, WHITE, Vector3(0, 0, PI * 0.5), 0.0, 24)
			for e in [-1.0, 1.0]:
				ball(p, at + Vector3(e * ln * 0.5, 0, 0), r, WHITE)
			cyl(p, at, r * 1.04, r * 1.04, 0.35, GREEN, Vector3(0, 0, PI * 0.5), 0.0, 24)
			box(p, at + Vector3(0, -r * 0.8, 0), Vector3(ln * 0.8, 0.3, r * 1.2), DARK)     # cradle

## cargo pods: boxes at the stern corners (2 for class 2, 4 for class 3)
func _cargo(p: Node3D, cls: int) -> void:
	_group = "cargo"
	if cls < 2:
		return
	var rows := 1 if cls == 2 else 2
	for row in rows:
		for side in [-1.0, 1.0]:
			var at := Vector3(cargo_x + row * 5.5, TOP + 1.4, HULL_C.z + side * cargo_z)
			box(p, at, Vector3(4.6, 3.2, 4.0), TAN)
			box(p, at + Vector3(0, 1.62, 0), Vector3(4.7, 0.12, 4.1), DARK)
			box(p, at + Vector3(2.32, 0, 0), Vector3(0.1, 2.4, 2.6), GOLD)

## armour: rings of plates round the rim, one more ring and thicker plates per class
func _armour(p: Node3D, cls: int) -> void:
	_group = "armour"
	if cls < 2:
		return
	var n := 30
	for k in cls - 1:
		var grow := 0.6 + k * 0.7
		var th := 0.35 + 0.12 * k
		for j in n:
			var a := TAU * (j + 0.5 * (k % 2)) / n
			var at := rim(a, grow) + Vector3(0, 0.6 + k * 0.35, 0)
			var tangent := Vector3(-sin(a) * ax, 0, cos(a) * az).normalized()
			var yaw := atan2(-tangent.z, tangent.x)
			box(p, at, Vector3(PI * (ax + az) / n * 0.95, 1.3, th), DARK if k % 2 == 0 else Color(0.36, 0.38, 0.4), Vector3(0, yaw, 0))

## combat thrusters: clusters of small nozzles set into the rim at the four corners (the
## nacelles are the main engines); more and bigger nozzles per class
func _thrusters(p: Node3D, cls: int) -> void:
	_group = "thruster"
	for a in [PI * 0.2, PI * 0.8, PI * 1.2, PI * 1.8]:
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var at := rim(a, 0.15) + Vector3(0, 1.45, 0)
		box(p, at, Vector3(0.5, 1.3, 1.0 + 0.7 * cls), DARK, Vector3(0, -a, 0))
		box(p, at + Vector3(0, 0.72, 0), Vector3(0.55, 0.14, 1.05 + 0.7 * cls), GREEN, Vector3(0, -a, 0))
		var r := 0.22 + 0.05 * cls
		for k in cls:
			var off: float = (k - (cls - 1) * 0.5) * 0.7
			var n := cyl(p, at + side * off + out * 0.4, r * 0.5, r, 0.5, Color(0.55, 0.57, 0.6), Vector3.ZERO, 0.0, 16)
			point_y(n, out)
			cyl(p, at + side * off + out * 0.66, r * 0.9, r * 0.9, 0.04, Color(0.55, 0.85, 1.0), Vector3.ZERO, 1.6, 16).rotation = Vector3(0, -a, PI * 0.5)

## gravity drive: a ring of violet coils round the dorsal dome; wider with more coils per class
func _gravdrive(p: Node3D, cls: int) -> void:
	_group = "gravdrive"
	if cls < 1:
		return
	var r := grav_r + 1.6 * cls
	var tm := TorusMesh.new()
	tm.inner_radius = r - 0.35
	tm.outer_radius = r + 0.35
	_add(p, tm, grav_at + Vector3(0, 0.35, 0), mat(VIOLET, 0.3, 0.4, 1.4))
	var n := 4 + cls * 4
	for k in n:
		var a := TAU * k / n
		box(p, grav_at + Vector3(cos(a) * r, 0.45, sin(a) * r), Vector3(0.7, 0.9, 0.7), DARK, Vector3(0, -a, 0))

## medbay: a small white pod on the aft quarter of the rim, a red cross on its outer face
## and a softly lit window (planning chat, 20 Dec)
func _medbay(p: Node3D, cls: int) -> void:
	_group = "medbay"
	if cls < 1:
		return
	var a := PI * 0.72
	var at := rim(a, -1.5) + Vector3(0, 3.4, 0)
	var out := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-sin(a), 0, cos(a))
	box(p, at, Vector3(4.4, 3.0, 3.4), WHITE, Vector3(0, -a, 0))
	cyl(p, at + Vector3(0, 1.6, 0), 1.6, 2.0, 0.4, WHITE)                      # a rounded roof
	var face := at + out * 2.25
	box(p, face, Vector3(0.1, 1.7, 0.5), RED, Vector3(0, -a, 0), 0.4)          # the red cross
	box(p, face, Vector3(0.1, 0.5, 1.7), RED, Vector3(0, -a, 0), 0.4)
	ball(p, at + side * 1.72 + Vector3(0, 0.3, 0), 0.5, Color(1.0, 0.95, 0.8), 1.4, Vector3(0.3, 0.9, 1.8))   # the lit window

## deflector: glowing emitters round the rim and a faint bubble, stronger per class
func _deflector(p: Node3D, cls: int) -> void:
	_group = "deflector"
	if cls < 1:
		return
	var n := 2 + cls * 2
	for k in n:
		var a := TAU * (k + 0.5) / n
		var at := rim(a, -1.0) + Vector3(0, 3.2, 0)
		cyl(p, at, 0.45, 0.6, 0.6, DARK)
		ball(p, at + Vector3(0, 0.45, 0), 0.38, BLUE, 2.5)
	ball(p, HULL_C + Vector3(0, 1.0, 0), 1.0, Color(BLUE, 0.025 + 0.012 * cls), 0.12 + 0.05 * cls, Vector3(ax + 3.5, 8.0, az + 3.5))

## laser turret on the back: longer barrel per class, twin barrels from class 3 (and on the cruiser);
## the focusing mirror is a gold ring on the muzzle, the capacitor bank sits behind the turret
func _laser(p: Node3D, cls: int, lens: int, cap: int, twin_hull: bool, base: Vector3, slot: String) -> void:
	if base.y > TOP + 1.5:              # amidships: a pedestal lifts it clear of the dome
		_group = slot
		cyl(p, Vector3(base.x, (TOP + base.y) * 0.5, base.z), 0.7, 1.1, base.y - TOP, DARK)
	if cls >= 1:
		_group = slot
		cyl(p, base + Vector3(0, 0.4, 0), 1.2 + 0.15 * cls, 1.5 + 0.15 * cls, 0.8, DARK)
		ball(p, base + Vector3(0, 1.0, 0), 1.0 + 0.1 * cls, WHITE, 0.0, Vector3(1.2, 0.7, 1.2))
		var bl := 3.0 + 1.5 * cls
		var zs := [0.0] if (cls < 3 and not twin_hull) else [-0.55, 0.55]
		for z in zs:
			cyl(p, base + Vector3(bl * 0.5 + 0.6, 1.1, z), 0.22, 0.3, bl, DARK, Vector3(0, 0, -PI * 0.5))
			cyl(p, base + Vector3(bl + 0.65, 1.1, z), 0.2, 0.2, 0.2, RED, Vector3(0, 0, -PI * 0.5), 2.0)
			if lens >= 1:
				_group = "lens"
				cyl(p, base + Vector3(bl * 0.75 + 0.6, 1.1, z), 0.35 + 0.08 * lens, 0.35 + 0.08 * lens, 0.25 + 0.1 * lens, GOLD, Vector3(0, 0, -PI * 0.5), 0.6)
				_group = slot
	if cap >= 1:
		_group = "capacitor"
		for k in cap + 1:
			var at := base + Vector3(-3.0 - k * 1.1, 0.7, 0)
			cyl(p, at, 0.45, 0.45, 1.4, DARK)
			cyl(p, at + Vector3(0, 0.75, 0), 0.3, 0.3, 0.12, BLUE, Vector3.ZERO, 1.6)

## a missile launcher: twin pods either side of the hardpoint, one more tube per class
func _missiles(p: Node3D, cls: int, base: Vector3, slot: String) -> void:
	_group = slot
	if cls < 1:
		return
	if base.y > TOP + 1.5:
		cyl(p, Vector3(base.x, (TOP + base.y) * 0.5, base.z), 0.7, 1.1, base.y - TOP, DARK)
	box(p, base + Vector3(0, 0.1, 0), Vector3(2.4, 0.5, 2.0), DARK)
	for side in [-1.0, 1.0]:
		var at := base + Vector3(0, 0.9, side * (1.2 + cls * 0.3))
		box(p, at + Vector3(0, -0.45, 0), Vector3(4.2, 0.3, 0.6 + cls * 0.55), DARK)
		for k in cls:
			var z: float = (k - (cls - 1) * 0.5) * 0.55
			cyl(p, at + Vector3(0, 0, z), 0.24, 0.24, 4.0, WHITE, Vector3(0, 0, -PI * 0.5))
			ball(p, at + Vector3(2.05, 0, z), 0.24, RED)

## parachute: a drum on the stern, bigger per class
func _chute(p: Node3D, cls: int) -> void:
	_group = "chute"
	if cls < 1:
		return
	var r := 1.0 + 0.4 * cls
	cyl(p, chute_at + Vector3(0, r * 0.45, 0), r, r, r * 0.9, ORANGE)
	cyl(p, chute_at + Vector3(0, r * 0.92, 0), r * 0.6, r, 0.2, DARK)

## landing radar: a mast on the nose, taller per class, a dish from class 3
func _radar(p: Node3D, cls: int) -> void:
	_group = "radar"
	var h := 1.0 + 1.5 * cls
	var at := radar_at                  # scout: on the cockpit pod, as on BP-SCOUT
	cyl(p, at + Vector3(0, h * 0.5, 0), 0.12, 0.18, h, DARK)
	ball(p, at + Vector3(0, h + 0.2, 0), 0.25, RED, 2.0)
	if cls >= 3:
		var d := cyl(p, at + Vector3(0, h * 0.7, 0), 1.3, 0.2, 0.5, WHITE)
		d.rotation = Vector3(0, 0, -0.5)

# --- the Terrain Vehicle ------------------------------------------------------------

## rover space (x forward, y left, z up) to Godot space (x, y up, z towards the viewer's right)
static func rv(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)

static func rvs(s: Vector3) -> Vector3:
	return Vector3(s.x, s.z, s.y)

func rbox(p: Node3D, at: Vector3, size: Vector3, col: Color, glow: float = 0.0) -> MeshInstance3D:
	return box(p, rv(at), rvs(size), col, Vector3.ZERO, glow)

## A painted face tile (assets/tex/rover/<tile>.jpg) laid flat on the rover: centre and
## directions in rover coordinates, size = (width, height) in metres. flip mirrors it.
func tface(p: Node3D, at: Vector3, size: Vector2, normal: Vector3, up: Vector3, tile: String, flip: bool = false) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var k := "rv_tile|" + tile + ("|f" if flip else "")
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/tex/rover/%s.jpg" % tile)
		m.albedo_color = Color(0.78, 0.78, 0.78)     # painted with its own light; keep the hangar lamps from bleaching it
		m.roughness = 0.92
		m.metallic = 0.0
		m.metallic_specular = 0.2
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if flip:
			m.uv1_scale = Vector3(-1, 1, 1)
			m.uv1_offset = Vector3(1, 0, 0)
		_mats[k] = m
	var n := rv(normal).normalized()
	var u := rv(up).normalized()
	var mi := _add(p, q, rv(at), _mats[k])
	mi.basis = Basis(u.cross(n).normalized(), u, n)
	return mi

## a wheel: a cylinder whose axis runs sideways (along rover y)
func rwheel(p: Node3D, at: Vector3, r: float, w: float, col: Color) -> MeshInstance3D:
	var mi := cyl(p, rv(at), r, r, w, col, Vector3(PI * 0.5, 0, 0), 0.0, 20)
	if col == TYRE:
		mi.material_override = textured("tyre_albedo.jpg", 1.6, "tyre_normal.png", 0.9)
	return mi

## Builds the TV with these modules into `root`, standing on the floor. Returns the holder.
func build_rover(root: Node3D, modules: Array, table: Dictionary) -> Node3D:
	parts.clear()
	var keep := plating
	var keep_skin := skin
	plating = 0.5             # a small machine: small plates
	skin = "lander"           # the olive bolted armour of the surface vehicles
	var c: Dictionary = classes(modules, table)
	var weapons := []
	for id in modules:
		var w := String(table.get(id, {}).get("rv_weapon", ""))
		if w != "":
			weapons.append([String(table[id]["group"]), w])
	var holder := Node3D.new()
	root.add_child(holder)
	var wh: int = c.get("wheels", 1)
	var su: int = c.get("rv_susp", 1)
	var lift := 0.12 * (su - 1)
	var wr: float = [0.45, 0.5, 0.45][clampi(wh - 1, 0, 2)]
	var body := Node3D.new()
	body.position = Vector3(0, lift + (wr - 0.45), 0)
	holder.add_child(body)
	# wheels, or tracks at class 3
	_group = "wheels"
	var xs := [1.15, 0.0, -1.15]
	if wh >= 3:
		for side in [-1.0, 1.0]:
			var track := rbox(holder, Vector3(0, 1.1 * side, 0.45), Vector3(3.3, 0.46, 0.9), TYRE)
			track.material_override = textured("tyre_albedo.jpg", 1.6, "tyre_normal.png", 0.9)
			for k in 6:
				rbox(holder, Vector3(-1.4 + k * 0.56, 1.1 * side, 0.92), Vector3(0.14, 0.48, 0.06), Color(0.34, 0.34, 0.35))
			for x in xs:
				rwheel(holder, Vector3(x, 1.1 * side, 0.45), 0.3, 0.5, GOLD)
	else:
		for x in xs:
			for side in [-1.0, 1.0]:
				var ww := 0.36 + 0.08 * (wh - 1)
				rwheel(holder, Vector3(x, 1.1 * side, wr), wr, ww, TYRE)
				rwheel(holder, Vector3(x, 1.1 * side + 0.02 * side, wr), wr * 0.55, ww + 0.02, Color(0.6, 0.6, 0.62) if wh == 1 else GOLD)
				if wh == 2:       # deeper tread: lugs round the tyre
					for k in 8:
						var a := TAU * k / 8.0
						rbox(holder, Vector3(x + cos(a) * wr, 1.1 * side, wr + sin(a) * wr), Vector3(0.1, ww + 0.04, 0.1), Color(0.1, 0.1, 0.1))
	# suspension: taller legs, gold springs at class 3
	_group = "rv_susp"
	for x in xs:
		for side in [-1.0, 1.0]:
			var leg_h := 0.3 + lift
			rbox(holder, Vector3(x, 0.92 * side, wr + 0.2 + leg_h * 0.5), Vector3(0.12, 0.12, leg_h), DARK)
			if su >= 2:
				cyl(holder, rv(Vector3(x, 0.92 * side, wr + 0.2 + leg_h * 0.5)), 0.12, 0.12, leg_h * 0.8, GOLD if su >= 3 else Color(0.6, 0.6, 0.62))
	# body, cab, lights, ore bin, solar panel
	_group = ""
	# Gemini blueprint BP-ROVER-2: olive armoured cab and a dump bed of rock, each face
	# wrapped in its painted tile from ROVER-TEX (assets/tex/rover)
	rbox(body, Vector3(0, 0, 0.78), Vector3(3.2, 1.9, 0.42), OLIVE_D)
	rbox(body, Vector3(-0.95, 0, 1.37), Vector3(1.05, 1.6, 0.8), OLIVE)
	tface(body, Vector3(-1.48, 0, 1.37), Vector2(1.6, 0.8), Vector3(-1, 0, 0), Vector3(0, 0, 1), "cab_front")
	tface(body, Vector3(-0.95, 0.805, 1.37), Vector2(1.05, 0.8), Vector3(0, 1, 0), Vector3(0, 0, 1), "cab_side", true)
	tface(body, Vector3(-0.95, -0.805, 1.37), Vector2(1.05, 0.8), Vector3(0, -1, 0), Vector3(0, 0, 1), "cab_side")
	tface(body, Vector3(-0.95, 0, 1.775), Vector2(1.6, 1.05), Vector3(0, 0, 1), Vector3(-1, 0, 0), "cab_top")
	rbox(body, Vector3(0.7, 0, 1.27), Vector3(1.7, 1.8, 0.6), OLIVE)
	tface(body, Vector3(0.7, 0.905, 1.27), Vector2(1.7, 0.6), Vector3(0, 1, 0), Vector3(0, 0, 1), "bed_side", true)
	tface(body, Vector3(0.7, -0.905, 1.27), Vector2(1.7, 0.6), Vector3(0, -1, 0), Vector3(0, 0, 1), "bed_side")
	tface(body, Vector3(1.555, 0, 1.27), Vector2(1.8, 0.6), Vector3(1, 0, 0), Vector3(0, 0, 1), "bed_back")
	tface(body, Vector3(0.7, 0, 1.575), Vector2(1.8, 1.7), Vector3(0, 0, 1), Vector3(-1, 0, 0), "bed_top")
	for side in [-1.0, 1.0]:      # headlights
		rbox(body, Vector3(-1.62, 0.55 * side, 0.95), Vector3(0.06, 0.16, 0.1), Color(1.0, 0.95, 0.6), 2.0)
	rbox(body, Vector3(-0.75, 0.45, 2.05), Vector3(0.1, 0.1, 0.6), DARK)
	rbox(body, Vector3(-0.75, 0.45, 2.45), Vector3(0.28, 0.4, 0.2), OLIVE)
	# scanner: a dish on the camera mast, bigger at class 2, glowing at class 3 (deep scan)
	var sc: int = c.get("scanner", 1)
	_group = "scanner"
	if sc >= 2:
		var dish := cyl(body, rv(Vector3(-0.75, 0.45, 2.75)), 0.2 + 0.15 * sc, 0.06, 0.18, WHITE if sc == 2 else BLUE, Vector3.ZERO, 0.0 if sc == 2 else 1.2)
		dish.rotation = Vector3(0, 0, -0.6)
	# motor: a housing at the back (under the dump bed), bigger per class, gold fins at class 3
	var mo: int = c.get("rv_motor", 1)
	_group = "rv_motor"
	rbox(body, Vector3(1.5, 0, 0.62), Vector3(0.35 + 0.12 * mo, 0.7 + 0.25 * mo, 0.34 + 0.06 * mo), DARK)
	for k in mo + 1:
		rbox(body, Vector3(1.72 + 0.06 * mo, -0.35 + 0.7 * k / maxf(1.0, mo), 0.62), Vector3(0.05, 0.05, 0.4), GOLD if mo >= 3 else Color(0.6, 0.6, 0.62))
	# jump jets on the flanks: bigger pods and nozzles per class
	var jt: int = c.get("rv_jets", 1)
	_group = "rv_jets"
	var js := 1.0 + 0.3 * (jt - 1)
	for side in [-1.0, 1.0]:
		rbox(body, Vector3(-0.15, 1.03 * side, 1.05), Vector3(0.55, 0.22, 0.3) * js, Color(0.55, 0.56, 0.58))
		cyl(body, rv(Vector3(-0.15, 1.03 * side, 0.85 - 0.05 * js)), 0.07 * js, 0.12 * js, 0.18 * js, DARK)
		if jt >= 3:
			rbox(body, Vector3(-0.15, 1.03 * side, 1.25), Vector3(0.5, 0.05, 0.05), ORANGE, 1.5)
	# pontoons
	_group = "rv_float"
	if c.get("rv_float", 0) >= 1:
		for side in [-1.0, 1.0]:
			cyl(holder, rv(Vector3(0.1, 1.5 * side, 0.85 + lift)), 0.18, 0.18, 2.8, ORANGE, Vector3(0, 0, PI * 0.5))
	# weapons: each fitted one gets its own mount on the roof
	var mounts := [Vector3(0.95, 0, 1.62), Vector3(-0.85, 0.5, 1.32), Vector3(-0.85, -0.5, 1.32), Vector3(0.3, -0.7, 1.32)]
	for i in mini(weapons.size(), mounts.size()):
		_group = String(weapons[i][0])
		_rover_weapon(body, mounts[i], String(weapons[i][1]))
	# drill arm at the back, unfolded for show; the bit tells the class
	var dr: int = c.get("drill", 1)
	_group = "drill"
	var piv := Vector3(-1.55, 0, 1.05)
	var drill_arm := rbox(body, piv + Vector3(-0.45, 0, 0.2), Vector3(0.9, 0.2, 0.2), Color(0.92, 0.75, 0.3))
	drill_arm.material_override = textured("hazard_albedo.jpg", 2.5)     # yellow-and-black arm, as on the blueprint
	rbox(body, piv + Vector3(-0.95, 0, -0.35), Vector3(0.18, 0.18, 1.0), Color(0.6, 0.6, 0.62))
	var tip := piv + Vector3(-0.95, 0, -1.05)
	var head := tip + Vector3(0, 0, 0.55)    # class 4-5 heads are longer: centre them above the floor
	if dr <= 3:          # 1 steel, 2 tungsten carbide (gold), 3 diamond (glinting cyan)
		var bit_col: Color = [Color(0.7, 0.7, 0.74), GOLD, Color(0.55, 0.95, 1.0)][clampi(dr - 1, 0, 2)]
		var bit := cyl(body, rv(tip), 0.2 + 0.04 * dr, 0.02, 0.45 + 0.12 * dr, bit_col, Vector3.ZERO, 0.0 if dr < 3 else 0.8)
		bit.rotation = Vector3.ZERO
	elif dr == 4:        # laser-spall head: a lens barrel with cooling rings and a red emitter
		var barrel := cyl(body, rv(head + Vector3(0, 0, 0.1)), 0.26, 0.26, 0.55, DARK)
		barrel.rotation = Vector3.ZERO
		for k in 3:
			var ring := cyl(body, rv(head + Vector3(0, 0, 0.3 - 0.18 * k)), 0.31, 0.31, 0.05, Color(0.75, 0.75, 0.8))
			ring.rotation = Vector3.ZERO
		var lens := cyl(body, rv(head + Vector3(0, 0, -0.22)), 0.2, 0.14, 0.12, RED, Vector3.ZERO, 2.5)
		lens.rotation = Vector3.ZERO
		ball(body, rv(head + Vector3(0, 0, -0.34)), 0.08, RED, 3.0)
	else:                # plasma bore: magnetic coils round a torch nozzle, violet-white plasma
		var body5 := cyl(body, rv(head + Vector3(0, 0, 0.15)), 0.3, 0.3, 0.6, Color(0.3, 0.32, 0.38))
		body5.rotation = Vector3.ZERO
		for k in 4:
			var coil := cyl(body, rv(head + Vector3(0, 0, 0.36 - 0.14 * k)), 0.36, 0.36, 0.06, Color(0.85, 0.5, 0.2))
			coil.rotation = Vector3.ZERO
		for s in [-1.0, 1.0]:      # coolant lines
			rbox(body, head + Vector3(0.2, 0.3 * s, 0.35), Vector3(0.08, 0.08, 0.7), Color(0.4, 0.6, 0.9))
		var noz := cyl(body, rv(head + Vector3(0, 0, -0.25)), 0.22, 0.12, 0.22, DARK)
		noz.rotation = Vector3.ZERO
		var plume := cyl(body, rv(head + Vector3(0, 0, -0.5)), 0.11, 0.03, 0.35, Color(0.75, 0.6, 1.0), Vector3.ZERO, 4.0)
		plume.rotation = Vector3.ZERO
	_group = ""
	plating = keep
	skin = keep_skin
	return holder

func _rover_weapon(p: Node3D, at: Vector3, w: String) -> void:
	rbox(p, at, Vector3(0.4, 0.4, 0.16), DARK)
	match w:
		"mortar":
			cyl(p, rv(at + Vector3(0.12, 0, 0.3)), 0.13, 0.13, 0.55, DARK, Vector3(0, 0, -0.6))
		"net":
			rbox(p, at + Vector3(0.25, 0, 0.18), Vector3(0.5, 0.3, 0.3), Color(0.4, 0.6, 0.4))
		"laser":
			cyl(p, rv(at + Vector3(0.45, 0, 0.12)), 0.05, 0.07, 0.9, Color(0.75, 0.2, 0.2), Vector3(0, 0, -PI * 0.5))
			ball(p, rv(at + Vector3(0.9, 0, 0.12)), 0.06, RED, 2.5)
		"sonic":
			cyl(p, rv(at + Vector3(0.2, 0, 0.15)), 0.28, 0.08, 0.3, Color(0.75, 0.75, 0.8), Vector3(0, 0, -PI * 0.5))
		_:
			cyl(p, rv(at + Vector3(0.4, 0, 0.12)), 0.06, 0.06, 0.8, DARK, Vector3(0, 0, -PI * 0.5))

# --- the lander pod (BP-LANDER-3, LANDER-TEX and LANDER-PARTS from Gemini) -----------------

const POD_HW := 4.5          # half width of the octagonal body (m): Sizes.LANDER_M is 14 m across the legs
const POD_HH := 3.5          # half height
const POD_Y0 := 2.6          # underside of the body above the pad, on its legs
const POD_CUT := 2.0         # the octagon's corner cut, in plan
const POD_BEVEL := 1.3       # the chamfer round the top and bottom edges
const METAL := Color(0.62, 0.64, 0.66)

## the octagon in plan, half width h, at height y (pod body space, centred)
func _pod_ring(h: float, y: float) -> Array:
	var c := POD_CUT * h / POD_HW
	return [Vector3(-h + c, y, h), Vector3(h - c, y, h), Vector3(h, y, h - c), Vector3(h, y, -h + c),
		Vector3(h - c, y, -h), Vector3(-h + c, y, -h), Vector3(-h, y, -h + c), Vector3(-h, y, h - c)]

## the body: an octagonal prism with chamfered top and bottom, wearing the six painted views
func _pod_body(p: Node3D) -> MeshInstance3D:
	var hw := POD_HW
	var hh := POD_HH
	var rings := [_pod_ring(hw - POD_BEVEL, -hh), _pod_ring(hw, -hh + POD_BEVEL), _pod_ring(hw, hh - POD_BEVEL), _pod_ring(hw - POD_BEVEL, hh)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		for j in 8:
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][(j + 1) % 8]
			var d: Vector3 = rings[i + 1][j]
			var e: Vector3 = rings[i + 1][(j + 1) % 8]
			var mid := (a + b + d + e) * 0.25
			_quad_both(st, a, b, e, d, mid)
	for end in [0, 3]:
		var r: Array = rings[end]
		var ctr := Vector3(0, r[0].y, 0)
		for j in 8:
			_quad_both(st, ctr, r[j], r[(j + 1) % 8], ctr, Vector3(0, ctr.y, 0))
	var k := "pod_body"
	if not _mats.has(k):
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/render/pod_project.gdshader")
		for pair in [["front_tex", "front"], ["back_tex", "back"], ["right_tex", "side_a"], ["left_tex", "side_b"], ["top_tex", "top"], ["bottom_tex", "bottom"]]:
			m.set_shader_parameter(pair[0], load("res://assets/tex/pod/%s.jpg" % pair[1]))
		m.set_shader_parameter("hw", hw)
		m.set_shader_parameter("hh", hh)
		_mats[k] = m
	return _add(p, st.commit(), Vector3(0, POD_Y0 + hh, 0), _mats[k])

## a straight tube from a to b
func _tube(p: Node3D, a: Vector3, b: Vector3, r: float, col: Color = METAL) -> MeshInstance3D:
	var t := cyl(p, (a + b) * 0.5, r, r, a.distance_to(b), col, Vector3.ZERO, 0.0, 12)
	point_y(t, b - a)
	return t

## a capsule tank standing up (or lying along `axis`), with two straps
func _capsule(p: Node3D, at: Vector3, r: float, ln: float, col: Color, axis: Vector3 = Vector3.UP) -> void:
	var body := cyl(p, at, r, r, ln, col, Vector3.ZERO, 0.0, 24)
	point_y(body, axis)
	for e in [-1.0, 1.0]:
		ball(p, at + axis.normalized() * ln * 0.5 * e, r, col, 0.0)
		var strap := cyl(p, at + axis.normalized() * ln * 0.3 * e, r * 1.06, r * 1.06, 0.14, DARK, Vector3.ZERO, 0.0, 24)
		point_y(strap, axis)

## Builds the lander pod with these modules into `root`, standing on its legs. Returns the holder.
func build_lander(root: Node3D, modules: Array, table: Dictionary) -> Node3D:
	parts.clear()
	var keep := plating
	var keep_skin := skin
	plating = 0.25
	skin = "lander"
	var c: Dictionary = classes(modules, table)
	var holder := Node3D.new()
	root.add_child(holder)
	var y0 := POD_Y0
	var top := POD_Y0 + 2.0 * POD_HH
	_group = ""
	_pod_body(holder)
	# roll cage: a ring of tube over the top, posts down to the band and two bars across
	var cage := _pod_ring(POD_HW - POD_BEVEL + 0.35, top + 0.75)
	var band := _pod_ring(POD_HW + 0.12, top - POD_BEVEL)
	for j in 8:
		_tube(holder, cage[j], cage[(j + 1) % 8], 0.13)
		_tube(holder, band[j], cage[j], 0.11)
	for x in [-1.7, 1.7]:
		_tube(holder, Vector3(x, top + 0.75, -POD_HW + POD_BEVEL - 0.35), Vector3(x, top + 0.75, POD_HW - POD_BEVEL + 0.35), 0.11)
	# legs at the four diagonals: a main strut, a lower brace, a ram and a striped pad
	var pad := textured("hazard_albedo.jpg", 0.9)
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * k
		var dir := Vector3(cos(a), 0, sin(a))
		var hip := dir * 4.7 + Vector3(0, y0 + 1.7, 0)
		var low := dir * 4.2 + Vector3(0, y0 + 0.15, 0)
		var foot := dir * 7.0 + Vector3(0, 0.5, 0)
		box(holder, hip, Vector3(0.9, 1.0, 0.9), DARK, Vector3(0, -a, 0))
		_tube(holder, hip, foot, 0.2)
		_tube(holder, low, foot, 0.14)
		var ram_a := hip.lerp(foot, 0.08) + Vector3(0, 0.35, 0)
		var ram := _tube(holder, ram_a, ram_a.lerp(foot + Vector3(0, 0.35, 0), 0.55), 0.18, GOLD.darkened(0.25))
		ram.material_override = mat(GOLD.darkened(0.25), 0.5, 0.4)
		ball(holder, foot, 0.32, DARK)
		var pd := box(holder, foot + Vector3(0, -0.32, 0), Vector3(1.9, 0.22, 1.9), DARK, Vector3(0, -a, 0))
		pd.material_override = pad
	_pod_engine(holder, int(c.get("engine", 1)), y0)
	_pod_shield(holder, int(c.get("shield", 1)), y0)
	_pod_tanks(holder, int(c.get("tank", 1)), y0)
	_pod_chute(holder, int(c.get("chute", 0)), top)
	_pod_radar(holder, int(c.get("radar", 1)), y0)
	_group = ""
	plating = keep
	skin = keep_skin
	return holder

## landing engine (LANDER-PARTS row 1): a bell; a bigger bell with feed pipes; a ribbed
## bell; and at class 4 twin bells under a striped frame
func _pod_engine(p: Node3D, cls: int, y0: float) -> void:
	_group = "engine"
	var steel := Color(0.5, 0.52, 0.55)
	var bells: Array = [Vector3.ZERO] if cls < 4 else [Vector3(-1.25, 0, 0), Vector3(1.25, 0, 0)]
	var r: float = [1.0, 1.25, 1.35, 1.05][clampi(cls - 1, 0, 3)]
	var h := 1.5 + 0.2 * mini(cls, 3)
	if cls >= 4:
		var fr := box(p, Vector3(0, y0 - 0.25, 0), Vector3(4.2, 0.5, 1.6), DARK)
		fr.material_override = textured("hazard_albedo.jpg", 0.6)
	else:
		cyl(p, Vector3(0, y0 - 0.2, 0), r * 0.62, r * 0.62, 0.4, OLIVE_D, Vector3.ZERO, 0.0, 16)
	for b in bells:
		var at: Vector3 = b + Vector3(0, y0 - 0.4 - h * 0.5, 0)
		cyl(p, at, r * 0.42, r, h, steel, Vector3.ZERO, 0.0, 28)
		cyl(p, at + Vector3(0, -h * 0.5 + 0.03, 0), r * 0.9, r * 0.9, 0.05, ORANGE, Vector3.ZERO, 1.2, 28)
		if cls == 3:
			for k in 5:
				var f := 0.15 + 0.17 * k
				cyl(p, at + Vector3(0, h * 0.5 - h * f, 0), lerpf(r * 0.42, r, f) + 0.05, lerpf(r * 0.42, r, f) + 0.05, 0.08, DARK, Vector3.ZERO, 0.0, 28)
		if cls >= 2:
			for s in [-1.0, 1.0]:
				_tube(p, b + Vector3(s * r * 0.55, y0 - 0.3, 0.3), at + Vector3(s * r * 0.6, -h * 0.1, 0.3), 0.08, DARK)

## heat shield (row 2): a thin ring round the underside; a deeper banded ring; a full dish
func _pod_shield(p: Node3D, cls: int, y0: float) -> void:
	_group = "shield"
	var brown := Color(0.36, 0.27, 0.22)
	var rr := POD_HW - POD_BEVEL + 0.5
	match clampi(cls, 1, 3):
		1:
			cyl(p, Vector3(0, y0 - 0.06, 0), rr, rr, 0.12, brown, Vector3.ZERO, 0.0, 40)
		2:
			cyl(p, Vector3(0, y0 - 0.2, 0), rr + 0.25, rr + 0.15, 0.4, brown, Vector3.ZERO, 0.0, 40)
			for k in 16:
				var a := TAU * k / 16.0
				box(p, Vector3(cos(a) * (rr + 0.25), y0 - 0.2, sin(a) * (rr + 0.25)), Vector3(0.12, 0.44, 0.3), DARK, Vector3(0, -a, 0))
		3:
			var dish := ball(p, Vector3(0, y0 - 0.05, 0), rr + 0.6, Color(0.3, 0.22, 0.18), 0.0, Vector3(1, 0.16, 1))
			dish.material_override = mat(Color(0.3, 0.22, 0.18), 0.05, 0.9)
			cyl(p, Vector3(0, y0 - 0.12, 0), rr + 0.62, rr + 0.62, 0.1, ORANGE, Vector3.ZERO, 0.6, 40)   # the ablative edge

## fuel tanks (row 5): one capsule on each flank; two side by side; three
func _pod_tanks(p: Node3D, cls: int, y0: float) -> void:
	_group = "tank"
	var n := clampi(cls, 1, 3)
	for side in [-1.0, 1.0]:
		var base := Vector3(side * (POD_HW + 1.1), y0 + POD_HH, 0)
		for k in n:
			var z := (k - (n - 1) * 0.5) * 1.9
			_capsule(p, base + Vector3(0, 0, z), 0.9, 2.0, OLIVE)
		box(p, base + Vector3(-side * 0.7, 0, 0), Vector3(0.4, 0.5, 1.9 * n), DARK)

## parachute (row 3): one canister lying across the top; two at class 2
func _pod_chute(p: Node3D, cls: int, top: float) -> void:
	_group = "chute"
	if cls < 1:
		return
	for k in mini(cls, 2):
		var z := 0.0 if cls == 1 else (k - 0.5) * 1.9
		_capsule(p, Vector3(0, top + 0.85, z), 0.75, 2.0, Color(0.58, 0.6, 0.6), Vector3.RIGHT)
	box(p, Vector3(0, top + 0.15, 0), Vector3(2.6, 0.3, 1.2 * mini(cls, 2)), DARK)

## landing radar (row 4), under the body near the rim: a dish; twin dishes; a laser camera turret
func _pod_radar(p: Node3D, cls: int, y0: float) -> void:
	_group = "radar"
	var at := Vector3(0.0, y0 - 0.3, 3.1)          # under the front edge, between the legs
	box(p, at + Vector3(0, 0.1, 0), Vector3(0.7, 0.4, 0.7), DARK)
	match clampi(cls, 1, 3):
		1, 2:
			for s in ([0.0] if cls == 1 else [-0.65, 0.65]):
				var off := Vector3(s, 0, 0)
				var d := cyl(p, at + off + Vector3(0, -0.5, 0), 0.65, 0.12, 0.3, Color(0.75, 0.77, 0.78), Vector3.ZERO, 0.0, 24)
				d.rotation = Vector3(PI - 0.6, s * 0.6, 0)     # tilted down and forwards
				_tube(p, at + off, at + off + Vector3(0, -0.45, 0), 0.07, DARK)
		3:
			cyl(p, at + Vector3(0, -0.2, 0), 0.4, 0.45, 0.3, DARK, Vector3.ZERO, 0.0, 20)
			box(p, at + Vector3(0, -0.7, 0), Vector3(0.75, 0.6, 0.75), OLIVE)
			cyl(p, at + Vector3(0.25, -0.7, 0.25), 0.2, 0.2, 0.3, Color(0.1, 0.1, 0.12), Vector3(PI * 0.5, PI * 0.25, 0), 0.0, 16)
			ball(p, at + Vector3(0.38, -0.7, 0.38), 0.12, Color(0.3, 0.6, 1.0), 2.0)
