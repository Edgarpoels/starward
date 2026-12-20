extends Node3D
## The environment kit's showcase: one dark room, a corridor through a door, and a gantry over a drop
## to a landing, in one style, lit by four practical lamps (SpaceMood colours) and the glow from the
## drop, with the captain (Fighter3D, assets/models/crew/captain.glb) standing in the room for scale,
## seen from the game's camera (pitch 52°, fov 30°, as RuinExplore).
##   godot --path . res://tests/demo_envkit.tscn -- --envstyle=derelict
## Stills (the comparison view is locked: same layout, camera and lamps for every style):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --write-movie /tmp/ek/out.png \
##     --fixed-fps 30 --quit-after 24 res://tests/demo_envkit.tscn -- --envstyle=mine
## Flags: --envstyle=<style>|old (old: the ship kit and lighting the ruins use today, for before/after)
##        --yaw=<deg>  --zoom=<x>  --nolabel  --nocrew  --nocut (no cutaway)  --close (a nearer view)

const EnvKit = preload("res://src/render/EnvKit.gd")
const EnvMaterials = preload("res://src/render/EnvMaterials.gd")
const SpaceMood = preload("res://src/render/SpaceMood.gd")
const F3 = preload("res://src/render/Fighter3D.gd")

const TILE := 2.0
const PITCH := 52.0
## lamp colours per style: [warm/working, cold/alarm] (SpaceMood's palette for the themes)
const PAL := {
	"terran": [Color(1.0, 0.78, 0.5), Color(0.5, 0.75, 1.0)], "vaurak": [Color(1.0, 0.35, 0.15), Color(1.0, 0.65, 0.3)],
	"krellid": [Color(0.8, 1.0, 0.35), Color(1.0, 0.6, 0.2)], "sylvari": [Color(0.45, 1.0, 0.7), Color(1.0, 0.8, 0.45)],
	"aethel": [Color(0.8, 0.6, 1.0), Color(0.5, 0.9, 1.0)], "oort": [Color(1.0, 0.6, 0.25), Color(0.4, 0.9, 0.85)],
	"pyre": [Color(1.0, 0.5, 0.15), Color(1.0, 0.3, 0.1)],
}

var style := "derelict"
var walk := {}
var doors := []
var gantry := {}
var drops := {}
var info := {}
var cam: Camera3D
var captain: Node3D
var lamps: Array = []
var t := 0.0
var yaw := 0.0
var zoom := 1.6                   # the ruins' default zoom (RuinExplore: distance 34 / zoom)
var cut := true
var focus := Vector3.ZERO

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--envstyle="):
			style = a.substr(11)
		elif a.begins_with("--yaw="):
			yaw = float(a.substr(6))
		elif a.begins_with("--zoom="):
			zoom = float(a.substr(7))
	cut = not "--nocut" in OS.get_cmdline_user_args()
	_layout()
	_environment()
	if style == "old":
		_build_old()
	else:
		_build_kit()
	if not "--nocrew" in OS.get_cmdline_user_args():
		_crew()
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.far = 200.0
	add_child(cam)
	focus = Vector3(10.0, 0.0, 3.6) if not "--close" in OS.get_cmdline_user_args() else Vector3(5.0, 0.0, 4.0)
	_place_cam(0.0)
	if not "--nolabel" in OS.get_cmdline_user_args():
		_label()

## the floor plan (tiles): a 5 x 4 room, a 2-tile corridor through a door, a 3-tile gantry over a drop,
## a 2 x 3 landing. Tile (x, y) sits at world ((x + 0.5) * 2, 0, (y + 0.5) * 2) as in Ship3D.
func _layout() -> void:
	for x in 5:
		for y in 4:
			walk[Vector2i(x, y)] = "ROOM"
	walk[Vector2i(5, 1)] = "HALL"
	walk[Vector2i(6, 1)] = "HALL"
	for x in [7, 8, 9]:
		walk[Vector2i(x, 1)] = "GANTRY"
		gantry[Vector2i(x, 1)] = true
		for y in [-1, 0, 2, 3]:
			drops[Vector2i(x, y)] = true
	for x in [10, 11]:
		for y in [0, 1, 2]:
			walk[Vector2i(x, y)] = "LAND"
	doors = [[Vector2i(4, 1), Vector2i(5, 1)]]

func _palette() -> Array:
	if PAL.has(style):
		return PAL[style]
	return SpaceMood.PALETTE.get(style, SpaceMood.PALETTE["derelict"])

func _environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.008, 0.01, 0.016)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color8(72, 80, 108)          # as RuinExplore: dark and cold, the lamps make the pools
	e.ambient_light_energy = 0.22 if style == "old" else 0.16
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.glow_enabled = true
	e.glow_intensity = 0.8
	e.glow_hdr_threshold = 0.9
	e.fog_enabled = true
	e.fog_light_color = Color(0.05, 0.06, 0.1)
	e.fog_density = 0.012
	if style != "old":
		# height fog (works in compatibility, measured): haze settles into the drop and low in the rooms
		var pc: Color = EnvKit.PIT_GLOW.get(style, Color(0.3, 0.3, 0.4))
		e.fog_light_color = Color(0.02, 0.025, 0.04).lerp(pc * 0.2, 0.3)
		e.fog_height = -0.4
		e.fog_height_density = 0.12
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()                  # the faint cold key from above (RuinExplore's)
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.light_energy = 0.08 if style == "old" else 0.05
	sun.light_color = Color(0.7, 0.8, 1.0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

func _tile3(tl: Vector2i) -> Vector3:
	return EnvKit.tile3(tl)

func _build_kit() -> void:
	var kit := Node3D.new()
	kit.name = "Kit"
	add_child(kit)
	info = EnvKit.build_grid(kit, style, walk, doors, {"gantry": gantry, "drops": drops, "seed": 7, "broken": 0.08})
	EnvKit.pit(kit, style, drops)
	var pal := _palette()
	# two wall lamps on the room's back wall, one hanging in the corridor, one over the gantry
	var wl := func(tl: Vector2i, dv: Vector2i, col: Color, mode: String) -> void:
		var xf := EnvKit.edge_xf(tl, dv, true, 2.05)
		xf.origin += xf.basis.z * (EnvKit.WALL_T * 0.5 + 0.02)
		var l := EnvKit.lamp(kit, style, "lamp", xf, col, 5.0)
		l["mode"] = mode
		l["base"] = 5.0
		lamps.append(l)
	wl.call(Vector2i(1, 0), Vector2i(0, -1), pal[0], "steady")
	wl.call(Vector2i(3, 0), Vector2i(0, -1), pal[1], "flicker")
	for spot in [[Vector2i(5, 1), pal[0], "steady"], [Vector2i(8, 1), pal[1] if style != "brig" else pal[0], "steady"]]:
		var at := _tile3(spot[0])
		EnvKit.put(kit, style, "beam", Transform3D(Basis(), at + Vector3(0, EnvKit.WALL_H + 0.3, 0)))
		var l := EnvKit.lamp(kit, style, "lamp_hang", Transform3D(Basis(), at + Vector3(0, EnvKit.WALL_H + 0.0, 0)), spot[1], 4.0)
		l["mode"] = "strobe" if style == "brig" and spot[0].x == 8 else spot[2]
		l["base"] = 4.0
		lamps.append(l)
	# (a ReflectionProbe per room was tried in round 4: it renders, but a probe of a dark room only
	# darkened the floor; rejected, EnvKit.room_probe kept for brighter rooms)
	# pillars in the room, a cable bundle over the gantry
	for p in [Vector3(2.0, 0, 4.0), Vector3(8.0, 0, 4.0)]:
		EnvKit.put(kit, style, "pillar", Transform3D(Basis(), p))
	EnvKit.put(kit, style, "cable_bundle", Transform3D(Basis(Vector3.UP, PI * 0.5), _tile3(Vector2i(7, 1)) + Vector3(-1.0, 2.6, 0.0)))
	_rain(pal)

## rain in space (SpaceMood's own effects): condensation dripping under the lamps, a puddle each,
## steam from the corridor grate, sparks from the cut cable over the gantry
func _rain(pal: Array) -> void:
	var mood = SpaceMood.new()
	add_child(mood)
	mood.rng.seed = 11
	if style in ["temple", "sylvari"]:
		mood._motes(Vector3(5, 1.6, 4), Vector3(4, 1.2, 3))
		return
	mood._drips(Vector3(2.6, 2.9, 1.2))
	mood._puddle(Vector3(2.6, 0.0, 1.6), pal[0])
	mood._puddle(Vector3(6.8, 0.0, 2.6), pal[1])
	mood._steam(_tile3(Vector2i(6, 1)) + Vector3(0.3, -0.2, 0.2))
	if style != "mine":
		mood._sparks(_tile3(Vector2i(7, 1)) + Vector3(0.0, 2.4, 0.0))

## the look the ruins have today (Ship3D's kit pieces, one omni per space, the old pits), for before/after
func _build_old() -> void:
	var Ship3D = load("res://src/render/Ship3D.gd")
	var put := func(item: String, pos: Vector3, rot: float) -> void:
		var ps: PackedScene = load("res://art/3d/items/%s.glb" % item)
		var n: Node3D = ps.instantiate()
		n.position = pos
		n.rotation.y = deg_to_rad(rot)
		add_child(n)
	for tl in walk:
		put.call("floor_grate" if String(walk[tl]) in ["HALL", "GANTRY"] else "floor_plate", _tile3(tl), 0.0)
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = tl + dv
			var other: String = walk.get(nb, "")
			if other == walk[tl] or (other != "" and (dv.x < 0 or dv.y < 0)):
				continue
			var e := (Vector2(tl) + Vector2(0.5, 0.5) + Vector2(dv) * 0.5) * TILE
			var rot := 0.0 if dv.x != 0 else 90.0
			if (tl == Vector2i(4, 1) and nb == Vector2i(5, 1)):
				put.call("door_frame", Vector3(e.x, 0, e.y), rot)
			elif not (gantry.has(tl) and gantry.has(nb)):
				put.call("wall_segment", Vector3(e.x, 0, e.y), rot)
	var pal := _palette()
	var k := 0
	for space in [[Vector3(5, 2.6, 4), 5.0], [Vector3(12, 2.6, 3), 3.0], [Vector3(16, 2.6, 3), 3.0], [Vector3(22, 2.6, 3), 3.0]]:
		var lt := OmniLight3D.new()
		lt.position = space[0]
		lt.omni_range = float(space[1]) * TILE * 0.95
		lt.light_color = pal[k % 2]
		lt.light_energy = 1.8
		lt.omni_attenuation = 2.2
		lt.shadow_enabled = true
		add_child(lt)
		k += 1
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.25, 0.35, 0.9) * 0.15
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for tl in drops:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(TILE, TILE)
		pm.material = dark
		mi.mesh = pm
		mi.position = _tile3(tl) + Vector3(0, -6, 0)
		add_child(mi)

func _crew() -> void:
	if not ResourceLoader.exists("res://assets/models/crew/captain.glb"):
		return
	captain = F3.new()
	captain.model_path = "res://assets/models/crew/captain.glb"
	captain.position = Vector3(3.4, 0, 3.4)
	add_child(captain)
	captain.rotation.y = deg_to_rad(20.0)
	# a soft contact shadow under the feet (no SSAO in compatibility)
	var blob := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.9)
	qm.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = SpaceMood.halo_tex()
	m.albedo_color = Color(0, 0, 0, 0.55)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.material = m
	blob.mesh = qm
	blob.position = captain.position + Vector3(0, 0.02, 0)
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)

func _label() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var lb := Label.new()
	lb.text = "env kit: %s" % style if style != "old" else "before: ship kit + one lamp per room"
	lb.position = Vector2(16, 10)
	lb.add_theme_font_size_override("font_size", 22)
	lb.add_theme_color_override("font_outline_color", Color.BLACK)
	lb.add_theme_constant_override("outline_size", 6)
	cl.add_child(lb)

func _place_cam(delta: float) -> void:
	var yr := deg_to_rad(yaw)
	var pr := deg_to_rad(PITCH)
	var dist := (34.0 if not "--close" in OS.get_cmdline_user_args() else 20.0) / zoom
	cam.position = focus + Vector3(cos(pr) * sin(yr), sin(pr), cos(pr) * cos(yr)) * dist
	cam.look_at(focus, Vector3.UP)
	if cut and not info.is_empty() and captain:
		EnvKit.cutaway(info, captain.position, cam.global_position, delta if delta > 0.0 else -1.0)

func _process(delta: float) -> void:
	t += delta
	_place_cam(delta)
	for l in lamps:
		var e := float(l["base"])
		match String(l.get("mode", "steady")):
			"flicker":
				var n := sin(t * 23.0 + 1.3) * sin(t * 7.3 + 2.1)
				e *= 0.3 if n > 0.85 else (0.88 + 0.12 * sin(t * 40.0))
			"strobe":
				e *= 0.2 + 1.4 * pow(maxf(0.0, sin(t * 4.0)), 8.0)
		(l["key"] as Light3D).light_energy = e
		(l["glow"] as Light3D).light_energy = e * 0.45
