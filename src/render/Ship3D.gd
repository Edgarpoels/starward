extends Node3D
## One ship in 3D for close combat: the Blender hull (art/3d/ships), floor plates,
## walls and sliding doors from the deck plan, and every room furnished item by item
## from src/data/room_fittings.json (each item is its own .glb in art/3d/items).
## The fight itself stays in CloseCombat; this only shows it. Deck tile (x, y) sits
## at world (x + 0.5, 0, y + 0.5) * TILE, floor at y = 0.

const TILE := 2.0
const WALL_H := 1.25
const ITEM_DIR := "res://art/3d/items/%s.glb"
const SHIP_DIR := "res://art/3d/ships/%s_%s.glb"
const ROOM_DIR := "res://art/3d/rooms/%s_%s.glb"
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static var _cache := {}
static var _fit := {}

var L: Dictionary
var key := "S"
var emergency := false     # dead in space: red emergency lighting
var tone := {}             # room -> lamp colour (the close-combat view sets warm and cool rooms)
var race := ""             # enemy race: use art/3d/ships/hull_<race>.obj (built from the owner's paintings) when there is one
var flip := false
var doors := {}            # "ax,ay|bx,by" -> [panel_a, panel_b, axis]
var room_lights := {}      # room -> OmniLight3D
var room_fx := {}          # room -> {fire: CPUParticles3D, smoke, vent, hole}
var crew_nodes := {}       # crew index -> {spr, ring, tex}
var roof: Node3D
var painted := {}           # rooms drawn from a painted model: their light is already in the paint
var shell := true           # floor plates and wall segments (off when the env kit builds them instead)
var t := 0.0

static func scene(path: String) -> PackedScene:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]

static func fittings() -> Dictionary:
	if _fit.is_empty():
		var f := FileAccess.open("res://src/data/room_fittings.json", FileAccess.READ)
		_fit = JSON.parse_string(f.get_as_text())["rooms"]
	return _fit

func tile3(tp: Vector2) -> Vector3:
	return Vector3((tp.x + 0.5) * TILE, 0.0, (tp.y + 0.5) * TILE)

func centre() -> Vector3:
	return Vector3(L["W"] * TILE * 0.5, 0.0, L["H"] * TILE * 0.5)

func _put(item: String, pos: Vector3, rot_deg: float, parent: Node3D = self) -> Node3D:
	var ps := scene(ITEM_DIR % item)
	if ps == null:
		return null
	var n: Node3D = ps.instantiate()
	n.position = pos
	n.rotation.y = deg_to_rad(rot_deg)
	parent.add_child(n)
	return n

func build(layout: Dictionary, deck_key: String, side: int) -> void:
	L = layout
	key = deck_key
	flip = side == 1
	var W: float = L["W"] * TILE
	# hull and roof: built facing +x; the enemy's is mirrored to face us
	var hold := Node3D.new()
	add_child(hold)
	if flip:
		hold.scale = Vector3(-1, 1, 1)
		hold.position.x = W
	var own_hull := "res://art/3d/ships/hull_%s.obj" % race
	if race != "" and ResourceLoader.exists(own_hull):
		var mi := MeshInstance3D.new()
		mi.mesh = load(own_hull)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://art/3d/ships/hull_%s.png" % race)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.75
		mat.metallic = 0.2
		mat.emission_enabled = true              # a little of the painting's own light, so the paint reads
		mat.emission_texture = mat.albedo_texture
		mat.emission_energy_multiplier = 0.35
		mi.material_override = mat
		hold.add_child(mi)
	for part in ["hull", "roof"]:
		if part == "hull" and race != "" and ResourceLoader.exists(own_hull):
			continue
		var ps := scene(SHIP_DIR % [part, key])
		if ps:
			var n: Node3D = ps.instantiate()
			hold.add_child(n)
			if part == "roof":
				roof = n
				roof.visible = false
	# painted rooms (art/3d/rooms/<deck>_<ROOM>.glb) replace the kit parts in that room
	if not flip:
		for rn in L["rooms"]:
			var pp: String = ROOM_DIR % [key, rn]
			if ResourceLoader.exists(pp):
				var pr: Node3D = (load(pp) as PackedScene).instantiate()
				add_child(pr)
				painted[rn] = true
	# floors: plates in rooms, grating in corridors
	for tl in L["walk"]:
		if painted.has(L["walk"][tl]) or not shell:
			continue
		_put("floor_grate" if L["walk"][tl] == "HALL" else "floor_plate", tile3(Vector2(tl)), 0.0)
	# walls and doors on every edge between two different spaces
	for tl in L["walk"]:
		for dv in DIRS:
			var nb: Vector2i = tl + dv
			var other: String = L["walk"].get(nb, "")
			if other == L["walk"][tl] or (other != "" and (dv.x < 0 or dv.y < 0)):
				continue
			var e := (Vector2(tl) + Vector2(0.5, 0.5) + Vector2(dv) * 0.5) * TILE
			var pos := Vector3(e.x, 0.0, e.y)
			var rot := 0.0 if dv.x != 0 else 90.0
			if _is_door(tl, nb):
				_put("door_frame", pos, rot)
				var pa := _put("door_panel", pos, rot)
				var pb := _put("door_panel", pos, rot)
				doors[_dk(tl, nb)] = [pa, pb, Vector3(0, 0, 1) if dv.x != 0 else Vector3(1, 0, 0), pos, 0.0]
			elif not painted.has(L["walk"][tl]) and not painted.has(other) and shell:
				_put("wall_segment", pos, rot)
	# furniture, room by room
	var fit := fittings()
	for rn in L["rooms"]:
		var r: Rect2i = L["rooms"][rn]
		for f in ([] if painted.has(rn) else fit.get(rn, [])):
			var fx: float = f["at"][0]
			var fy: float = f["at"][1]
			var x := (r.position.x + (1.0 - fx if flip else fx) * r.size.x) * TILE
			var z := (r.position.y + fy * r.size.y) * TILE
			var rot: float = f.get("rot", 0.0)
			if flip:
				rot = 180.0 - rot
			_put(String(f["item"]), Vector3(x, float(f.get("z", 0.0)), z), rot)
		# a lamp over every room, coloured by what lives there
		var lt := OmniLight3D.new()
		var c := Vector3((r.position.x + r.size.x * 0.5) * TILE, 2.6, (r.position.y + r.size.y * 0.5) * TILE)
		lt.position = c
		lt.omni_range = maxf(r.size.x, r.size.y) * TILE * 0.95
		lt.light_energy = 1.4
		lt.light_color = {"REACTOR": Color(0.6, 1.0, 0.8), "ENGINES": Color(1.0, 0.8, 0.6), "SHIELDS": Color(0.7, 0.85, 1.0)}.get(rn, Color(1.0, 0.96, 0.9))
		add_child(lt)
		room_lights[rn] = lt
		room_fx[rn] = _make_fx(c - Vector3(0, 2.6, 0), r)

func _dk(a: Vector2i, b: Vector2i) -> String:
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		var s := a
		a = b
		b = s
	return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y]

func _is_door(a: Vector2i, b: Vector2i) -> bool:
	for dr in L["doors"]:
		if (dr[0] == a and dr[1] == b) or (dr[0] == b and dr[1] == a):
			return true
	return false

func _make_fx(c: Vector3, r: Rect2i) -> Dictionary:
	var size := Vector3(r.size.x * TILE * 0.4, 0.1, r.size.y * TILE * 0.4)
	var fire := CPUParticles3D.new()
	fire.emitting = false
	fire.amount = 60
	fire.lifetime = 0.7
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fire.emission_box_extents = size
	fire.direction = Vector3.UP
	fire.spread = 15.0
	fire.initial_velocity_min = 1.0
	fire.initial_velocity_max = 2.2
	fire.gravity = Vector3(0, 1.0, 0)
	fire.scale_amount_min = 0.25
	fire.scale_amount_max = 0.5
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.vertex_color_use_as_albedo = true
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var qm := QuadMesh.new()
	qm.material = fm
	fire.mesh = qm
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.9, 0.4, 1.0))
	grad.set_color(1, Color(0.9, 0.2, 0.05, 0.0))
	fire.color_ramp = grad
	fire.position = c
	add_child(fire)
	var vent := CPUParticles3D.new()            # air streaming out of a breach
	vent.emitting = false
	vent.amount = 40
	vent.lifetime = 1.0
	vent.direction = Vector3.UP
	vent.spread = 25.0
	vent.initial_velocity_min = 2.0
	vent.initial_velocity_max = 4.0
	vent.gravity = Vector3.ZERO
	vent.scale_amount_min = 0.1
	vent.scale_amount_max = 0.25
	var vm := fm.duplicate()
	vm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	var vq := QuadMesh.new()
	vq.material = vm
	vent.mesh = vq
	var vg := Gradient.new()
	vg.set_color(0, Color(0.85, 0.95, 1.0, 0.7))
	vg.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
	vent.color_ramp = vg
	vent.position = c
	add_child(vent)
	var hole := MeshInstance3D.new()            # a dark hole in the floor
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.55
	cm.height = 0.02
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.0, 0.0, 0.02)
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.material = hm
	hole.mesh = cm
	hole.visible = false
	add_child(hole)
	var dmg := MeshInstance3D.new()             # red tint over a broken system
	var bm := BoxMesh.new()
	bm.size = Vector3(r.size.x * TILE - 0.2, 0.02, r.size.y * TILE - 0.2)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(1.0, 0.15, 0.1, 0.25)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = dm
	dmg.mesh = bm
	dmg.position = c + Vector3(0, 0.03, 0)
	dmg.visible = false
	add_child(dmg)
	return {"fire": fire, "vent": vent, "hole": hole, "dmg": dmg, "dm": dm}

## room state from the fight: hp (0..max), fire 0..1, breach, vent, o2 %, hole tile, power on
func show_room(rn: String, hp: int, hp_max: int, fire: float, breach: bool, vent: bool, o2: float, hole: Vector2i, lit: bool) -> void:
	var fx: Dictionary = room_fx.get(rn, {})
	if fx.is_empty():
		return
	var lt: OmniLight3D = room_lights[rn]
	var base: Color = tone.get(rn, {"REACTOR": Color(0.6, 1.0, 0.8), "ENGINES": Color(1.0, 0.8, 0.6), "SHIELDS": Color(0.7, 0.85, 1.0)}.get(rn, Color(1.0, 0.96, 0.9)))
	var col := base.lerp(Color(1.0, 0.45, 0.55), clampf((85.0 - o2) / 85.0, 0.0, 1.0))
	var e := (1.4 if lit else 0.45) * (0.5 if painted.has(rn) else 1.0)
	if hp <= 0:
		e *= 0.5 + 0.5 * absf(sin(t * 9.0 + rn.length()))       # flickering when wrecked
	if emergency:
		# dead in space: the reactor is down, only the red emergency lamps glow (a slow pulse)
		col = Color(1.0, 0.18, 0.12)
		e = 0.55 + 0.15 * sin(t * 2.2 + rn.length())
	if fire > 0.0:
		col = col.lerp(Color(1.0, 0.55, 0.2), 0.6)
		e += fire * (1.0 + 0.4 * sin(t * 17.0))
	lt.light_color = col
	lt.light_energy = e
	(fx["fire"] as CPUParticles3D).emitting = fire > 0.0
	(fx["fire"] as CPUParticles3D).amount = int(clampf(20 + fire * 80, 20, 100))
	(fx["vent"] as CPUParticles3D).emitting = vent or breach
	var hn: MeshInstance3D = fx["hole"]
	hn.visible = breach
	if breach:
		hn.position = tile3(Vector2(hole)) + Vector3(0, 0.02, 0)
		(fx["vent"] as CPUParticles3D).position = hn.position
	(fx["dmg"] as MeshInstance3D).visible = hp < hp_max
	(fx["dm"] as StandardMaterial3D).albedo_color.a = 0.12 + 0.1 * (hp_max - hp) + 0.05 * sin(t * 6.0)

func set_door(a: Vector2i, b: Vector2i, open: bool, delta: float) -> void:
	var d: Array = doors.get(_dk(a, b), [])
	if d.is_empty():
		return
	d[4] = move_toward(float(d[4]), 1.0 if open else 0.0, delta * 4.0)
	var off := 0.3 + 0.38 * float(d[4])
	var axis: Vector3 = d[2]
	var pos: Vector3 = d[3]
	if d[0]:
		(d[0] as Node3D).position = pos - axis * off
	if d[1]:
		(d[1] as Node3D).position = pos + axis * off

func door_keys() -> Array:
	var out := []
	for dr in L["doors"]:
		out.append(dr)
	return out

func show_roof(on: bool) -> void:
	if roof:
		roof.visible = on

func _process(delta: float) -> void:
	t += delta
