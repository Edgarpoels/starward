extends Node3D
## The dark, moody look of the ruins (owner: "Rain Hollow, but in space"): a low cold ambient light
## with strong pools of lamplight, some of them flickering; red alarm strobes in a slaver brig; every
## lamp drawn on its own unlit layer (a bright bulb and a soft additive halo) so the dark doesn't dull
## it; and "rain" in space: condensation dripping, coolant puddles catching the lamps, steam from vents,
## sparks from torn cables, dust hanging in the light. Seeded per room. Phones get half of it.

const TILE := 2.0
const PALETTE := {
	"derelict": [Color(1.0, 0.62, 0.25), Color(0.45, 0.7, 1.0)],     # amber emergency lamps, cold blue screens
	"brig": [Color(1.0, 0.15, 0.1), Color(1.0, 0.55, 0.2)],           # red alarm strobes, amber
	"mine": [Color(0.3, 0.9, 1.0), Color(1.0, 0.65, 0.3)],            # coolant cyan, work lamps
	"station": [Color(1.0, 0.55, 0.2), Color(0.45, 0.7, 1.0)],
	"temple": [Color(0.5, 1.0, 0.9), Color(0.75, 0.6, 1.0)],          # Forebear crystal teal and violet
	# ship decks by race (boarding): lamp colours only, so they carry over onto the environment kit
	"terran": [Color(0.55, 0.75, 1.0), Color(1.0, 0.7, 0.35)],        # cold white-blue panels, amber emergency
	"vaurak": [Color(1.0, 0.15, 0.1), Color(1.0, 0.6, 0.3)],          # red alarm strobes, bronze lamps
	"krellid": [Color(1.0, 0.7, 0.25), Color(0.9, 0.5, 0.15)],        # amber hex resin
	"sylvari": [Color(0.4, 1.0, 0.5), Color(0.3, 0.9, 0.8)],          # bioluminescence
	"aethel": [Color(0.75, 0.6, 1.0), Color(0.5, 0.9, 1.0)],          # crystal
	"oort": [Color(0.6, 0.85, 1.0), Color(0.9, 0.95, 1.0)],           # patched ice-blue
	"pyre": [Color(1.0, 0.45, 0.1), Color(0.9, 0.2, 0.6)],            # plasma veins
}
## the hull's own colour per race, multiplied into the (white) deck kit so the walls go dark
const DECK_TINT := {"terran": Color(0.34, 0.37, 0.43), "vaurak": Color(0.42, 0.3, 0.2), "krellid": Color(0.45, 0.33, 0.16),
	"sylvari": Color(0.3, 0.33, 0.22), "aethel": Color(0.36, 0.32, 0.45), "oort": Color(0.3, 0.38, 0.45), "pyre": Color(0.16, 0.13, 0.13)}

var halls_lit := false            # decks: dim lamps along the corridors too
var pool_att := 2.2               # how fast a lamp's pool falls away (decks use wider pools)
var lamps: Array = []            # {light, base, mode: steady|flicker|strobe, phase, bulb, halo}
var t := 0.0
var phone := false
var rng := RandomNumberGenerator.new()
var max_shadows := 2              # lamps casting shadows at once: the ones nearest where the camera looks
var _shadow_t := 0.0

static var _halo_tex: Texture2D

func setup(deck: Node3D, L: Dictionary, theme: String, on_phone: bool) -> void:
	phone = on_phone
	rng.seed = hash(String(L.get("seed", "")) + "|mood")
	var pal: Array = PALETTE.get(theme, PALETTE["derelict"])
	var k := 0
	for rn in deck.room_lights:
		var lt: OmniLight3D = deck.room_lights[rn]
		var col: Color = pal[k % pal.size()]
		if halls_lit and L["rooms"].has(rn):
			# decks: the lamp goes on the room's back wall, so its glow never sits over the fight below
			var r0: Rect2i = L["rooms"][rn]
			lt.position = Vector3((r0.position.x + r0.size.x * 0.5) * TILE, 2.0, r0.position.y * TILE + 0.45)
		lt.light_color = col
		lt.light_energy = 1.8
		lt.omni_attenuation = pool_att
		lt.shadow_enabled = false                 # shadows go to the lamps nearest the action (_pick_shadows)                 # a pool of light, falling away into the dark
		var mode := "steady"
		if (theme == "brig" or theme == "vaurak") and k % 2 == 0:
			mode = "strobe"
		elif rng.randf() < 0.3:
			mode = "flicker"
		var bulb := _bulb(lt.position, col)
		lamps.append({"light": lt, "base": 1.8, "mode": mode, "phase": rng.randf() * TAU, "bulb": bulb})
		k += 1
	# rain in space, room by room
	for rn in L["rooms"]:
		var r: Rect2i = L["rooms"][rn]
		var c := Vector3((r.position.x + r.size.x * 0.5) * TILE, 0.0, (r.position.y + r.size.y * 0.5) * TILE)
		var spot := func() -> Vector3:
			var tl: Array = L["tiles"].get(rn, [])
			if tl.is_empty():
				return c
			var p: Vector2i = tl[rng.randi() % tl.size()]
			return Vector3((p.x + 0.5) * TILE + rng.randf_range(-0.6, 0.6), 0.0, (p.y + 0.5) * TILE + rng.randf_range(-0.6, 0.6))
		if theme == "temple":
			_motes(c + Vector3(0, 1.6, 0), Vector3(r.size.x, 1.2, r.size.y) * TILE * 0.4)
			continue
		if rng.randf() < 0.7:
			var at: Vector3 = spot.call()
			_drips(at + Vector3(0, 3.0, 0))
			_puddle(at, pal[0])
		if rng.randf() < 0.4:
			_puddle(spot.call(), pal[1])
		if rng.randf() < 0.45:
			_steam(spot.call())
		if rng.randf() < 0.3 and theme != "mine":
			_sparks(spot.call() + Vector3(0, 1.0, 0))
		if rng.randf() < 0.5:
			_scorch(spot.call())
	# the corridors drip too
	var halls: Array = []
	for tl in L["walk"]:
		if String(L["walk"][tl]) == "HALL":
			halls.append(tl)
	# a few dim corridor lamps, so the way between rooms reads (no shadows: they are cheap)
	if halls_lit:
		var lamps_n := mini(4, halls.size() / 10)
		for n in lamps_n:
			var tl3: Vector2i = halls[(n * 7919 + 13) % halls.size()]
			var om := OmniLight3D.new()
			om.position = Vector3((tl3.x + 0.5) * TILE, 2.4, (tl3.y + 0.5) * TILE)
			om.omni_range = 6.0
			om.light_energy = 0.9
			om.light_color = pal[1]
			add_child(om)
			lamps.append({"light": om, "base": 0.9, "mode": "flicker" if n % 2 == 1 else "steady", "phase": float(n), "bulb": _bulb(om.position, pal[1])})
	for n in mini(halls.size() / 12, 8):
		var tl2: Vector2i = halls[rng.randi() % halls.size()]
		var at2 := Vector3((tl2.x + 0.5) * TILE, 0.0, (tl2.y + 0.5) * TILE)
		if theme != "temple":
			_drips(at2 + Vector3(0, 3.0, 0))
			_puddle(at2, pal[0])

func _process(delta: float) -> void:
	t += delta
	_shadow_t -= delta
	if _shadow_t <= 0.0:
		_shadow_t = 0.3
		_pick_shadows()
	for l in lamps:
		var lt: OmniLight3D = l["light"]
		var e := float(l["base"])
		match String(l["mode"]):
			"flicker":
				# mostly on, now and then a stutter
				var n := sin(t * 23.0 + float(l["phase"])) * sin(t * 7.3 + float(l["phase"]) * 2.0)
				e *= 0.25 if n > 0.82 else (0.85 + 0.15 * sin(t * 40.0))
			"strobe":
				e *= 0.15 + 1.6 * pow(maxf(0.0, sin(t * 4.0 + float(l["phase"]))), 8.0)
		lt.light_energy = e
		var b: Node3D = l["bulb"]
		b.scale = Vector3.ONE * (0.6 + 0.4 * clampf(e / float(l["base"]), 0.0, 1.5))

## An omni lamp with shadows draws everything in its reach six more times (a cube of shadow maps), so on
## a big deck only the lamps nearest the point the camera looks at cast them; none on phones.
func _pick_shadows() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or lamps.is_empty():
		return
	var fwd := -cam.global_transform.basis.z
	var at := cam.global_position
	if fwd.y < -0.01:
		at = cam.global_position + fwd * (-cam.global_position.y / fwd.y)    # where the view meets the floor
	var order: Array = range(lamps.size())
	order.sort_custom(func(a, b): return (lamps[a]["light"] as Node3D).global_position.distance_squared_to(at) < (lamps[b]["light"] as Node3D).global_position.distance_squared_to(at))
	for k in order.size():
		(lamps[order[k]]["light"] as OmniLight3D).shadow_enabled = not phone and k < max_shadows

# --- the unlit glow layer --------------------------------------------------------------------------
static func halo_tex() -> Texture2D:
	if _halo_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.55))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_halo_tex = gt
	return _halo_tex

func _bulb(at: Vector3, col: Color) -> Node3D:
	var root := Node3D.new()
	root.position = at
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 8
	sm.rings = 4
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = col.lightened(0.5)
	sm.material = cm
	core.mesh = sm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var halo := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.6, 1.6)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = halo_tex()
	hm.albedo_color = Color(col, 0.55)
	hm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.material = hm
	halo.mesh = qm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	add_child(root)
	return root

# --- rain in space -----------------------------------------------------------------------------------
func _particles(at: Vector3, amount: int, life: float, mesh: Mesh, col: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = maxi(2, amount / (2 if phone else 1))
	p.lifetime = life
	p.mesh = mesh
	p.color = col
	p.local_coords = false
	add_child(p)
	return p

func _mat(col: Color, add: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m

## condensation dripping from the pipes overhead
func _drips(at: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.14, 0.02)
	bm.material = _mat(Color(0.7, 0.85, 1.0, 0.7), true)
	var p := _particles(at, 6, 0.8, bm, Color(0.7, 0.85, 1.0, 0.8))
	p.direction = Vector3.DOWN
	p.spread = 3.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.3, 0.0, 0.3)

## leaking coolant on the deck: dark and glossy, so the lamps glint in it
func _puddle(at: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(rng.randf_range(0.8, 1.6), rng.randf_range(0.6, 1.1))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.03, 0.05, 0.7)
	m.albedo_texture = halo_tex()            # soft round edges: a spill, not a plate
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.9
	m.roughness = 0.05
	m.metallic_specular = 1.0
	m.emission_enabled = true
	m.emission = col * 0.06                  # a faint sheen of the nearest lamp
	pm.material = m
	mi.mesh = pm
	mi.position = at + Vector3(0, 0.025, 0)
	mi.rotation.y = rng.randf() * TAU
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## a steam vent puffing
func _steam(at: Vector3) -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(0.6, 0.6)
	var m := _mat(Color(0.8, 0.85, 0.9, 0.18))
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = halo_tex()
	qm.material = m
	var p := _particles(at + Vector3(0, 0.1, 0), 10, 2.2, qm, Color(0.8, 0.85, 0.9, 0.25))
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0, 0.4, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.8
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6

## sparks spitting from a torn cable, now and then
func _sparks(at: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, 0.09)
	bm.material = _mat(Color(1.0, 0.75, 0.3, 1.0), true)
	var p := _particles(at, 14, 0.5, bm, Color(1.0, 0.75, 0.3))
	p.explosiveness = 0.9
	p.direction = Vector3(0.3, 0.4, 0.0)
	p.spread = 60.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5

## dust hanging in the light (the temple's crystal glow)
func _motes(at: Vector3, extents: Vector3) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.05
	sm.radial_segments = 4
	sm.rings = 2
	sm.material = _mat(Color(0.85, 1.0, 0.95, 0.6), true)
	var p := _particles(at, 24, 6.0, sm, Color(0.85, 1.0, 0.95, 0.6))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.gravity = Vector3(0, 0.02, 0)
	p.initial_velocity_min = 0.02
	p.initial_velocity_max = 0.08
	p.spread = 180.0


## wear: a scorch mark on the deck (dressing only: never on the walking grid's way, it is flat)
func _scorch(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var r := rng.randf_range(0.8, 1.6)
	pm.size = Vector2(r, r)
	var m := StandardMaterial3D.new()
	m.albedo_texture = halo_tex()
	m.albedo_color = Color(0.03, 0.025, 0.02, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	pm.material = m
	mi.mesh = pm
	mi.position = at + Vector3(0, 0.02, 0)
	mi.rotation.y = rng.randf() * TAU
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## the deck kit is white: multiply every surface by the race's hull colour, so the light makes the pools
static func darken(root: Node, tint: Color) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		# floors keep more of their light (the deck plan has to read); walls and fittings take the full tint
		var floor := false
		var up: Node = mi
		while up != null and up != root:
			if String(up.scene_file_path).contains("floor"):
				floor = true
				break
			up = up.get_parent()
		var k := tint.lerp(Color.WHITE, 0.6) if floor else tint
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is StandardMaterial3D:
				var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.albedo_color = m.albedo_color * k
				m.emission_energy_multiplier *= 0.3           # the fittings' own glow must not out-shine the fight
				mi.set_surface_override_material(i, m)
