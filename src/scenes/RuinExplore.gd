extends Control
## Exploring a ruin on foot (docs/boarding-ruins-plan.md §5): the HD-2D diorama of a generated
## dungeon, the landing party as pixel sprites, fog of war that fills in as they look round,
## and a map (M) that keeps what has been seen, with a grid and a scale bar.
##
## Start: GameState.ctx["ruin"] = {world, kind: "forebear" | "federation", rooms}, then Main._goto("RuinExplore");
## or -- --ruindemo [--ruinkind=federation] [--ruinworld=<id>].
## Steps 6–7 add traps, hazards, puzzles, artefacts and archives on top of this.

const RuinGen = preload("res://src/sim/RuinGen.gd")
const RuinRules = preload("res://src/sim/RuinRules.gd")
const SurfaceLifeData = preload("res://src/scenes/SurfaceLife.gd")
const Fog = preload("res://src/sim/Fog.gd")
const Ship3D = preload("res://src/render/Ship3D.gd")
const PixelSprite3D = preload("res://src/render/PixelSprite3D.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const TILT := preload("res://src/render/tiltshift.gdshader")
const VIEW := Rect2(0, 18, 640, 268)
const SS := 2
const PITCH := -52.0
const WALK := 2.6                          # tiles per second
const RACE_SKIN := {"sylvari": Color(0.45, 0.72, 0.35), "vaurak": Color(0.72, 0.35, 0.28), "aethel": Color(0.75, 0.6, 1.0),
	"krellid": Color(0.85, 0.6, 0.22), "oort": Color(0.62, 0.74, 0.92), "pyre": Color(1.0, 0.55, 0.2)}
const ROLE_COL := {"Navigation": Color(0.95, 0.78, 0.3), "Communications": Color(0.7, 0.55, 0.95), "Science": Color(0.35, 0.75, 0.95),
	"Medicine": Color(0.45, 0.85, 0.5), "Engineering": Color(0.95, 0.55, 0.25), "captain": Color(0.95, 0.8, 0.35)}

var params := {}
var L: Dictionary
var kind := "forebear"
var world := "ruin"
var fog = Fog.new()
var party: Array = []                      # {m (crew dict), spr, tile, pos, path}
var vp: SubViewport
var cam: Camera3D
var deck: Node3D
var fog_mm: MultiMesh
var fog_tiles: Array = []
var show: TextureRect
var yaw_i := 0
var yaw := 0.0
var zoom := 1.6
var zoom_to := 1.6
var focus := Vector3.ZERO
var map_open := false
var overlay: Control                       # drawn over the 3D picture: the map
var t := 0.0
var log_lines: Array = []
var keys_held: Array = []                  # keys the party carries
var pops: Array = []                       # floating numbers: {at (Vector3), text, col, life}
var puzzle_lock := {}                      # the lock whose puzzle is on screen
var puzzle_box: Control
var puzzle_wait := 0.0                     # a wrong answer: the mechanism resets for a moment
var trap_nodes := {}                       # tile -> MeshInstance3D (spotted traps)
var lock_nodes: Array = []                 # [lock, glow material]
var disarm := {}                           # {tile, who, left}
var hazard_told := {}
var find_node: Node3D
var term_nodes := {}
var archive_entries: Array = []
var demo_i := 0
var demo_t := 0.0

func setup(p: Dictionary) -> void:
	params = p

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if params.is_empty():
		params = GameState.ctx.get("ruin", {})       # the rover's hand-off: {world, kind, rooms}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ruinkind="):
			params["kind"] = a.substr(11)
		elif a.begins_with("--ruinworld="):
			params["world"] = a.substr(12)
		elif a.begins_with("--ruinrooms="):
			params["rooms"] = int(a.substr(12))
	kind = String(params.get("kind", "forebear"))
	world = String(params.get("world", "tau_ceti_2"))
	L = RuinGen.generate(world, int(params.get("rooms", 12)), kind)
	RuinRules.dress(L)
	var af := FileAccess.open("res://src/data/federation_archives.json", FileAccess.READ)
	archive_entries = JSON.parse_string(af.get_as_text())["entries"]
	_load_state()
	_build_3d()
	_make_party()
	_look()
	_say("%s RUINS. Click a spot to walk there. M: map. Q / E: turn. Wheel: zoom." % ("FOREBEAR" if kind == "forebear" else "FEDERATION"))

# --- the diorama ---------------------------------------------------------------------------
func _build_3d() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(VIEW.size * SS)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.5, 0.65) if kind == "federation" else Color(0.4, 0.45, 0.6)
	e.ambient_light_energy = 0.4
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.8
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.light_energy = 0.35
	sun.shadow_enabled = true
	vp.add_child(sun)
	deck = Ship3D.new()
	vp.add_child(deck)
	deck.build(L, "R", 0)
	# Forebear halls glow teal and violet like their crystals; Federation decks are cold light with amber emergency lamps
	var k := 0
	for rn in deck.room_lights:
		var lt: OmniLight3D = deck.room_lights[rn]
		if kind == "forebear":
			lt.light_color = [Color(0.5, 1.0, 0.9), Color(0.75, 0.6, 1.0)][k % 2]
		else:
			lt.light_color = [Color(0.85, 0.92, 1.0), Color(1.0, 0.7, 0.35)][k % 2]
		lt.light_energy = 1.2
		k += 1
	_props()
	_lock_marks()
	_find_marks()
	_fog_mesh()
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.far = 500.0
	vp.add_child(cam)
	show = TextureRect.new()
	show.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	show.stretch_mode = TextureRect.STRETCH_SCALE
	show.texture = vp.get_texture()
	show.position = VIEW.position
	show.size = VIEW.size
	show.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = TILT
	sm.set_shader_parameter("hq", not (OS.has_feature("mobile") or OS.has_feature("web")))
	sm.set_shader_parameter("band", 0.3)
	sm.set_shader_parameter("strength", 2.0)
	show.material = sm
	add_child(show)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_on_overlay_draw)
	add_child(overlay)

func _glow(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	return m

## room dressing from simple shapes: crystal pillars (Forebear) or crates and terminals (Federation)
func _props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(world + "props")
	for rn in L["rooms"]:
		var r: Rect2i = L["rooms"][rn]
		var corners := [r.position, Vector2i(r.end.x - 1, r.position.y), Vector2i(r.position.x, r.end.y - 1), r.end - Vector2i.ONE]
		for c in corners:
			if rng.randf() < 0.5:
				continue
			var mi := MeshInstance3D.new()
			var p: Vector3 = (deck as Node3D).tile3(Vector2(c))
			if kind == "forebear":
				var pm := PrismMesh.new()
				pm.size = Vector3(0.5, rng.randf_range(1.2, 2.2), 0.5)
				pm.material = _glow(Color(0.45, 0.9, 1.0) if rng.randf() < 0.5 else Color(0.7, 0.5, 1.0), 1.4)
				mi.mesh = pm
				mi.position = p + Vector3(0, pm.size.y * 0.5, 0)
				mi.rotation.y = rng.randf() * TAU
			else:
				var bm := BoxMesh.new()
				bm.size = Vector3(0.8, 0.6, 0.6)
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(0.4, 0.42, 0.46)
				bm.material = mat
				mi.mesh = bm
				mi.position = p + Vector3(0, 0.3, 0)
			vp.add_child(mi)

## fog of war: a dark tile over every floor tile; black where nobody has looked, dim where seen before
func _fog_mesh() -> void:
	fog_mm = MultiMesh.new()
	fog_mm.transform_format = MultiMesh.TRANSFORM_3D
	fog_mm.use_colors = true
	var qm := QuadMesh.new()
	qm.size = Vector2(Ship3D.TILE * 1.02, Ship3D.TILE * 1.02)
	qm.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = m
	fog_mm.mesh = qm
	fog_tiles = L["walk"].keys()
	fog_mm.instance_count = fog_tiles.size()
	for k in fog_tiles.size():
		fog_mm.set_instance_transform(k, Transform3D(Basis(), (deck as Node3D).tile3(Vector2(fog_tiles[k])) + Vector3(0, Ship3D.WALL_H + 0.05, 0)))
		fog_mm.set_instance_color(k, Color(0, 0, 0, 1))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = fog_mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)

func _paint_fog() -> void:
	for k in fog_tiles.size():
		var st: int = fog.state(fog_tiles[k])
		fog_mm.set_instance_color(k, Color(0, 0, 0, [1.0, 0.55, 0.0][st]))

# --- the party -------------------------------------------------------------------------------
func _make_party() -> void:
	var s = GameState.ship
	var people: Array = []
	if not s.cap.is_empty():
		var cp: Dictionary = s.cap.duplicate()
		cp["role"] = "captain"
		cp["name"] = String(s.captain).split(" ")[-1]
		people.append(cp)
	for m in s.crew:
		if people.size() >= 4:
			break
		people.append(m)
	if people.is_empty():
		people = [{"name": "Rin", "race": "terran", "sex": "f", "role": "Science"}, {"name": "Tomas", "race": "terran", "sex": "m", "role": "Engineering"}]
	var start: Array = L["tiles"]["R1"]
	for k in people.size():
		var p: Dictionary = people[k]
		var race := String(p.get("race", "terran"))
		var m := {"name": String(p.get("name", "Crew")).split(" ")[0], "team": 0, "race": "human" if race in ["terran", "sol"] else race,
			"sex": String(p.get("sex", "x")), "role": String(p.get("role", "")), "hp": 100.0, "col": ROLE_COL.get(String(p.get("role", "")), Color(0.7, 0.7, 0.7)),
			"face": Vector2(1, 0), "path": [], "act": "", "air": RuinRules.SUIT_AIR_S, "dose": 0.0, "stun": 0.0}
		var spr := PixelSprite3D.new()
		spr.setup(m, {"skin": RACE_SKIN.get(m["race"], Color(0.8, 0.6, 0.45)), "hair": Color(0.2, 0.14, 0.1), "uniform": m["col"],
			"trim": Color(0.95, 0.8, 0.35), "feature": Color(0.8, 0.8, 0.8)})
		vp.add_child(spr)
		var tl: Vector2i = start[k % start.size()]
		party.append({"m": m, "spr": spr, "tile": tl, "pos": Vector2(tl), "path": []})

func _eyes() -> Array:
	var out: Array = []
	for p in party:
		out.append(p["tile"])
	return out

func _look() -> void:
	var fresh: int = fog.reveal(L, _eyes())
	_paint_fog()
	if fresh > 0:
		_save_state()
	if fresh > 0:
		for rn in L["rooms"]:
			if fog.seen.has(L["console"][rn]) and not has_meta("seen_" + rn):
				set_meta("seen_" + rn, true)
				if rn != "R1":
					_say("Found: %s." % String(L["names"][rn]))

## walk the party to a tile: the leader goes there, the others to the free tiles nearest it
func go_to(tile: Vector2i) -> void:
	if not L["walk"].has(tile):
		return
	var taken := {}
	for k in party.size():
		var p: Dictionary = party[k]
		var goal := tile
		if k > 0:
			var best := tile
			var bd := INF
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var c := tile + Vector2i(dx, dy)
					if L["walk"].has(c) and not taken.has(c) and c != tile and String(L["walk"][c]) == String(L["walk"][tile]):
						var d := Vector2(dx, dy).length()
						if d < bd:
							bd = d
							best = c
			goal = best
		taken[goal] = true
		p["path"] = RuinGen.path(L, p["tile"], goal)

# --- camera and input ------------------------------------------------------------------------
func _place_cam(delta: float) -> void:
	var k := 1.0 - exp(-delta * 6.0)
	yaw = lerpf(yaw, yaw_i * 90.0, k)
	zoom = lerpf(zoom, zoom_to, k)
	var c := Vector3.ZERO
	for p in party:
		c += (p["spr"] as Node3D).position
	c /= maxf(1.0, float(party.size()))
	focus = focus.lerp(c, k) if focus != Vector3.ZERO else c
	var yr := deg_to_rad(yaw)
	var pr := deg_to_rad(PITCH)
	var dist := 34.0 / zoom
	cam.position = focus + Vector3(cos(pr) * sin(yr), -sin(pr), cos(pr) * cos(yr)) * dist
	cam.look_at(focus, Vector3.UP)

func screen_to_tile(p: Vector2) -> Vector2i:
	var lp: Vector2 = (p - VIEW.position) * float(SS)
	var o := cam.project_ray_origin(lp)
	var d := cam.project_ray_normal(lp)
	if absf(d.y) < 0.0001:
		return Vector2i(-1, -1)
	var hit := o + d * (-o.y / d.y)
	return Vector2i(int(floorf(hit.x / Ship3D.TILE)), int(floorf(hit.z / Ship3D.TILE)))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_to = clampf(zoom_to * 1.15, 0.6, 3.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_to = clampf(zoom_to / 1.15, 0.6, 3.0)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and VIEW.has_point(event.position) and not map_open:
			var tl := screen_to_tile(event.position)
			if fog.state(tl) != Fog.UNKNOWN or _next_to_seen(tl):
				go_to(tl)

func _next_to_seen(tl: Vector2i) -> bool:
	for dv in RuinGen.DIRS:
		if fog.seen.has(tl + dv):
			return true
	return false

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_M: map_open = not map_open
			KEY_D: disarm_nearest()
			KEY_Q: yaw_i -= 1
			KEY_E: yaw_i += 1

var said_t := {}
func _say(text: String) -> void:
	if said_t.has(text) and t - float(said_t[text]) < 3.0:
		return                                   # the same line for each of the party: once is enough
	said_t[text] = t
	log_lines.append(text)
	if log_lines.size() > 3:
		log_lines.pop_front()
	if "--ruindemo" in OS.get_cmdline_user_args():
		print("  ruin %5.1f  %s" % [t, text])

# --- every frame -----------------------------------------------------------------------------
func _process(delta: float) -> void:
	t += delta
	var moved := false
	for p in party:
		var path: Array = p["path"]
		var m: Dictionary = p["m"]
		m["stun"] = maxf(0.0, float(m["stun"]) - delta)
		var here_rn: String = L["walk"].get(p["tile"], "")
		var step := WALK * delta * (RuinRules.FLOOD_SLOW if L["hazards"].get(here_rn, "") == "flood" else 1.0) * (0.5 if float(m["hp"]) <= 0.0 else 1.0)
		if float(m["stun"]) > 0.0:
			step = 0.0
		while step > 0.0 and not path.is_empty():
			var nx := Vector2(path[0])
			var d: Vector2 = nx - Vector2(p["pos"])
			if d.length() <= step:
				p["pos"] = nx
				p["tile"] = path[0]
				path.pop_front()
				step -= d.length()
				moved = true
			else:
				p["pos"] = Vector2(p["pos"]) + d.normalized() * step
				m["face"] = d.normalized()
				step = 0.0
		m["path"] = path
		var spr: PixelSprite3D = p["spr"]
		spr.y_stretch = clampf(cos(deg_to_rad(28.0)) / cos(deg_to_rad(90.0 + PITCH)), 1.0, 1.45)
		spr.step(m, delta, (deck as Node3D).tile3(Vector2(p["pos"])), cam)
	if moved:
		_look()
	_hazards(delta)
	_traps(delta)
	_locks_near()
	_finds(delta)
	for pp in pops:
		pp["life"] = float(pp["life"]) - delta
	pops = pops.filter(func(pp): return float(pp["life"]) > 0.0)
	puzzle_wait = maxf(0.0, puzzle_wait - delta)
	if "--ruindemo" in OS.get_cmdline_user_args():
		_demo(delta)
	_place_cam(delta)
	queue_redraw()
	overlay.queue_redraw()

# --- step 6: hazards, traps, locks and puzzles ---------------------------------------------------
func _tier() -> String:
	return String(GameState.story.difficulty) if GameState.story else "core"

func _hurt(p: Dictionary, dmg: float, why: String) -> void:
	var m: Dictionary = p["m"]
	m["hp"] = maxf(0.0, float(m["hp"]) - dmg)
	pops.append({"at": (p["spr"] as Node3D).position + Vector3(0, 2.4, 0), "text": "-%d" % int(dmg), "col": Color(1, 0.6, 0.4), "life": 1.0})
	(p["spr"] as PixelSprite3D).react(-Vector3(Vector2(m["face"]).x, 0, Vector2(m["face"]).y), 0.3)
	if why != "":
		_say(why)

## thin air drains the suits (air left = start − rate × t); radiation builds a dose (dose = rate × t)
func _hazards(delta: float) -> void:
	for p in party:
		var m: Dictionary = p["m"]
		var rn: String = L["walk"].get(p["tile"], "")
		var hz: String = L["hazards"].get(rn, "")
		if hz != "" and not hazard_told.has(rn):
			hazard_told[rn] = true
			_tell_hazard(hz)
		match hz:
			"thin_air":
				if String(m["race"]) != "oort":
					m["air"] = maxf(0.0, float(m["air"]) - float(RuinRules.AIR_RATE["thin_air"]) * delta)
					if float(m["air"]) <= 0.0:
						m["hp"] = maxf(0.0, float(m["hp"]) - 5.0 * delta)
			"radiation":
				m["dose"] = float(m["dose"]) + RuinRules.DOSE_RATE * delta
				if float(m["dose"]) > RuinRules.DOSE_LIMIT:
					m["hp"] = maxf(0.0, float(m["hp"]) - 3.0 * delta)
			_:
				m["air"] = minf(RuinRules.SUIT_AIR_S, float(m["air"]) + 4.0 * delta)     # good air refills the suits

func _tell_hazard(hz: String) -> void:
	var tier := _tier()
	match hz:
		"thin_air":
			if tier == "support":
				_say("THIN AIR: suits on. The suit bars show how long the air lasts.")
			else:
				_say("THIN AIR: %d s of suit air, used at %d s per second while working: %d ÷ %d = %d s here." % [int(RuinRules.SUIT_AIR_S), int(RuinRules.AIR_RATE["thin_air"]), int(RuinRules.SUIT_AIR_S), int(RuinRules.AIR_RATE["thin_air"]), int(RuinRules.SUIT_AIR_S / RuinRules.AIR_RATE["thin_air"])])
		"radiation":
			if tier == "support":
				_say("RADIATION: don't stay long. The dose bar fills while you are here.")
			else:
				_say("RADIATION: %d mSv a second; the limit is %d mSv, so %d s is the most anyone should stay." % [int(RuinRules.DOSE_RATE), int(RuinRules.DOSE_LIMIT), int(RuinRules.DOSE_LIMIT / RuinRules.DOSE_RATE)])
		"flood":
			_say("FLOODED: wading at half speed.")

## traps: spotted within 2 tiles (then shown, and D disarms them); stepped on, they go off
func _traps(delta: float) -> void:
	for tl in L["traps"]:
		var tr: Dictionary = L["traps"][tl]
		if bool(tr["done"]):
			continue
		if not bool(tr["spotted"]):
			for p in party:
				if RuinGen.manhattan(p["tile"], tl) <= RuinRules.SPOT_TILES and fog.now.has(tl):
					tr["spotted"] = true
					_say("Trap spotted: %s. Press D to disarm it." % {"plate": "a pressure plate", "field": "an energy field (on 2 s, off 2 s)", "floor": "a weak floor"}[tr["kind"]])
					break
		for p in party:
			if Vector2i(p["tile"]) == tl and Vector2(p["pos"]).distance_to(Vector2(tl)) < 0.3:
				var r: Dictionary = RuinRules.trigger(tr, t)
				if not r.is_empty() and not p.has("trap_cd"):
					_hurt(p, float(r["dmg"]), String(r["msg"]))
					(p["m"] as Dictionary)["stun"] = float(r["stun"])
					p["trap_cd"] = 1.0
		_trap_mark(tl, tr)
	for p in party:
		if p.has("trap_cd"):
			p["trap_cd"] = float(p["trap_cd"]) - delta
			if float(p["trap_cd"]) <= 0.0:
				p.erase("trap_cd")
	if not disarm.is_empty():
		disarm["left"] = float(disarm["left"]) - delta
		if float(disarm["left"]) <= 0.0:
			var tr2: Dictionary = L["traps"][disarm["tile"]]
			tr2["done"] = true
			_trap_mark(disarm["tile"], tr2)
			_say("%s disarms the trap." % String((party[int(disarm["who"])]["m"] as Dictionary)["name"]))
			disarm = {}

## D: the nearest spotted trap within reach is disarmed (an engineer is quickest)
func disarm_nearest() -> void:
	var best := Vector2i(-99, -99)
	var bd := 99
	for tl in L["traps"]:
		var tr: Dictionary = L["traps"][tl]
		if bool(tr["spotted"]) and not bool(tr["done"]):
			var d := RuinGen.manhattan(party[0]["tile"], tl)
			if d < bd:
				bd = d
				best = tl
	if bd > 3:
		_say("No spotted trap within reach.")
		return
	var who := 0
	for k in party.size():
		if String((party[k]["m"] as Dictionary)["role"]) == "Engineering":
			who = k
	disarm = {"tile": best, "who": who, "left": 1.2 if who > 0 or String((party[0]["m"] as Dictionary)["role"]) == "Engineering" else 2.4}
	_say("%s starts to disarm it…" % String((party[who]["m"] as Dictionary)["name"]))

func _trap_mark(tl: Vector2i, tr: Dictionary) -> void:
	if not bool(tr["spotted"]):
		return
	if not trap_nodes.has(tl):
		var mi := MeshInstance3D.new()
		if String(tr["kind"]) == "field":
			var bm := BoxMesh.new()
			bm.size = Vector3(Ship3D.TILE * 0.9, 1.8, 0.12)
			mi.mesh = bm
			mi.position = (deck as Node3D).tile3(Vector2(tl)) + Vector3(0, 0.9, 0)
		else:
			var qm := QuadMesh.new()
			qm.size = Vector2(1.2, 1.2)
			qm.orientation = PlaneMesh.FACE_Y
			mi.mesh = qm
			mi.position = (deck as Node3D).tile3(Vector2(tl)) + Vector3(0, 0.05, 0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.35, 0.2, 0.7)
		mi.material_override = m
		vp.add_child(mi)
		trap_nodes[tl] = mi
	var mi2: MeshInstance3D = trap_nodes[tl]
	if bool(tr["done"]):
		mi2.visible = false
	elif String(tr["kind"]) == "field":
		mi2.visible = RuinRules.field_on(t)
		(mi2.material_override as StandardMaterial3D).albedo_color = Color(0.5, 0.8, 1.0, 0.45)

## a glowing sill on every locked door: red while locked, green when open
func _lock_marks() -> void:
	for lk in L["locks"]:
		var a: Vector2i = lk["door"][0]
		var b: Vector2i = lk["door"][1]
		var mid: Vector3 = ((deck as Node3D).tile3(Vector2(a)) + (deck as Node3D).tile3(Vector2(b))) * 0.5
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.25, 0.12, 1.3) if a.x != b.x else Vector3(1.3, 0.12, 0.25)
		var m := _glow(Color(1.0, 0.25, 0.2), 1.6)
		bm.material = m
		mi.mesh = bm
		mi.position = mid + Vector3(0, 0.08, 0)
		vp.add_child(mi)
		lock_nodes.append([lk, m])

## standing at a locked door: a key opens it, or the puzzle comes up
func _locks_near() -> void:
	for ln in lock_nodes:
		var lk: Dictionary = ln[0]
		var m: StandardMaterial3D = ln[1]
		var col := Color(0.35, 1.0, 0.5) if bool(lk["open"]) else Color(1.0, 0.25, 0.2)
		m.albedo_color = col
		m.emission = col
	for kk in L["keys"]:
		var key: Dictionary = L["keys"][kk]
		if not bool(key["taken"]):
			for p in party:
				if Vector2i(p["tile"]) == Vector2i(key["tile"]):
					key["taken"] = true
					keys_held.append(kk)
					_say("Found a key: a %s door-seal." % ("crystal" if kind == "forebear" else "keycard"))
	if not puzzle_lock.is_empty() or puzzle_wait > 0.0:
		return
	for lk in L["locks"]:
		if bool(lk["open"]):
			continue
		for p in party:
			if Vector2i(p["tile"]) == Vector2i(lk["door"][0]) and (p["path"] as Array).is_empty():
				if lk.has("key"):
					if keys_held.has(lk["key"]):
						RuinRules.open_lock(L, lk)
						_say("The key fits: the door opens.")
					elif not lk.has("told"):
						lk["told"] = true
						_say("Locked. The door wants a key: search the rooms you can reach.")
				else:
					_open_puzzle(lk)
				return

func _open_puzzle(lk: Dictionary) -> void:
	puzzle_lock = lk
	if puzzle_box:
		puzzle_box.queue_free()
	var pz: Dictionary = lk["puzzle"]
	var tier := _tier()
	var v := VBoxContainer.new()
	v.add_child(UI.label("LOCKED DOOR — %s" % {"beam": "the light lock", "sequence": "the number lock", "lever": "the balance beam", "power": "the power lock", "binary": "the binary lock"}.get(pz["kind"], "puzzle"), UI.GOLD, 10))
	var q := UI.label(String(pz["q"]), UI.CREAM, 9)
	q.autowrap_mode = TextServer.AUTOWRAP_WORD
	q.custom_minimum_size = Vector2(380, 0)
	v.add_child(q)
	if tier != "stretch":
		var h := UI.label("Hint: " + String(pz["hint"]), UI.PALE, 8)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD
		h.custom_minimum_size = Vector2(380, 0)
		v.add_child(h)
	var row := HBoxContainer.new()
	for i in RuinRules.options_for(pz, tier):
		var idx: int = i
		row.add_child(UI.button(String(pz["options"][idx]), func(): answer(idx), 80))
	v.add_child(row)
	var pc := PanelContainer.new()
	pc.add_child(v)
	pc.position = Vector2(110, 80)
	add_child(pc)
	puzzle_box = pc

## an answer: right opens the door (and shows the working), wrong resets the lock for a moment
func answer(choice: int) -> void:
	if puzzle_lock.is_empty():
		return
	var pz: Dictionary = puzzle_lock["puzzle"]
	if RuinRules.check(pz, choice):
		RuinRules.open_lock(L, puzzle_lock)
		_say("Right: %s The door grinds open." % String(pz["working"]))
	else:
		_say("Nothing happens. The lock resets: try again.")
		puzzle_wait = 3.0
	puzzle_lock = {}
	if puzzle_box:
		puzzle_box.queue_free()
		puzzle_box = null

# --- step 7: the finds, the archives, and what is kept between visits --------------------------------
## what this world's ruin remembers (saved with the game): seen tiles, opened locks, spent traps, keys, loot
func _load_state() -> void:
	var st = GameState.story
	if st == null or not st.ruins.has(world):
		return
	var d: Dictionary = st.ruins[world]
	fog.from_dict(d)
	for k in L["locks"].size():
		if (d.get("locks", []) as Array).has(k):
			RuinRules.open_lock(L, L["locks"][k])
	for tl in L["traps"]:
		if (d.get("traps", []) as Array).has("%d,%d" % [tl.x, tl.y]):
			L["traps"][tl]["done"] = true
	for kk in L["keys"]:
		if (d.get("keys", []) as Array).has(kk):
			L["keys"][kk]["taken"] = true
			keys_held.append(kk)
	L["find"]["taken"] = bool(d.get("loot", false))
	for id in L["terminals"]:
		if (d.get("terms", []) as Array).has(id):
			L["terminals"][id]["read"] = true

func _save_state() -> void:
	var st = GameState.story
	if st == null:
		return
	var d: Dictionary = fog.to_dict()
	var lk: Array = []
	for k in L["locks"].size():
		if bool(L["locks"][k]["open"]):
			lk.append(k)
	var tr: Array = []
	for tl in L["traps"]:
		if bool(L["traps"][tl]["done"]):
			tr.append("%d,%d" % [tl.x, tl.y])
	var terms: Array = []
	for id in L["terminals"]:
		if bool(L["terminals"][id]["read"]):
			terms.append(id)
	d["locks"] = lk
	d["traps"] = tr
	d["keys"] = keys_held.duplicate()
	d["loot"] = bool(L["find"]["taken"])
	d["terms"] = terms
	d["kind"] = kind
	st.ruins[world] = d

func _find_marks() -> void:
	if not bool(L["find"]["taken"]):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.35
		sm.height = 0.7
		sm.radial_segments = 6
		sm.rings = 3
		sm.material = _glow(Color(1.0, 0.85, 0.4), 2.2)
		mi.mesh = sm
		mi.position = (deck as Node3D).tile3(Vector2(L["find"]["tile"])) + Vector3(0, 1.0, 0)
		vp.add_child(mi)
		find_node = mi
	for id in L["terminals"]:
		var tm: Dictionary = L["terminals"][id]
		var mi2 := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 1.2, 0.3)
		bm.material = _glow(Color(0.35, 0.8, 1.0) if not bool(tm["read"]) else Color(0.3, 0.35, 0.4), 0.9)
		mi2.mesh = bm
		mi2.position = (deck as Node3D).tile3(Vector2(tm["tile"])) + Vector3(0, 0.6, -0.6)
		vp.add_child(mi2)
		term_nodes[id] = mi2

func _finds(delta: float) -> void:
	if find_node:
		find_node.rotation.y += delta * 1.5
		find_node.position.y = 1.0 + 0.1 * sin(t * 2.0)
	for p in party:
		if not bool(L["find"]["taken"]) and Vector2i(p["tile"]) == Vector2i(L["find"]["tile"]):
			_take_find()
		for id in L["terminals"]:
			var tm: Dictionary = L["terminals"][id]
			if not bool(tm["read"]) and Vector2i(p["tile"]) == Vector2i(tm["tile"]):
				_read_terminal(id)

## the artefact in the deepest room: it joins the collection, and carries one track's designs
func _take_find() -> void:
	L["find"]["taken"] = true
	if find_node:
		find_node.visible = false
	var st = GameState.story
	var s = GameState.ship
	var id := RuinRules.artefact_for(L, st.artefacts)
	if id == "":
		s.credits += 1500.0
		_say("The vault holds old salvage: 1 500 MU.")
	else:
		var a: Dictionary = SurfaceLifeData.artefact_info(id)
		st.artefacts.append(id)
		st.note("artefact")
		s.credits += float(a.get("mu", 0))
		s.xp_for("Science", 40.0)
		if a.has("lex") and st.lexicon.has(String(a["race"])):
			st.learn(String(a["race"]), float(a["lex"]))
		var track := String(s.ARTEFACT_DESIGNS.get(id, ""))
		_say("Artefact found: %s. %s" % [a.get("name", id), a.get("text", "")])
		if track != "":
			_say("It carries old %s designs: +%d %s experience%s." % [track, int(s.ARTEFACT_XP), track, (" — and with it the %s licence!" % track) if s.has_licence(track) else ""])
		GameState.show_history(String(a.get("history", "")))
	_ruin_clue()
	_save_state()

## the clue ruins already on the map give the same clue as before, now at the heart of the ruin
func _ruin_clue() -> void:
	var st = GameState.story
	match String(params.get("clue", "")):
		"forebears":
			if st.add_clue("forebears"):
				_say("★ New clue: Forebear ruins! Carvings of a ring of machines round a dark star, breathing fire into old suns.")
		"array_fault_ruin":
			st.set_flag("fault_ruin")
			if st.has_clue("forebears") and st.add_clue("array_fault"):
				_say("★ New clue: an aiming dial on the ruin's wall, set 0.3° off its mark. The Kindling's aim has drifted!")

## a Federation archive terminal: an entry for the Captain's Log (in COMMS); in full only with the language
func _read_terminal(id: String) -> void:
	var tm: Dictionary = L["terminals"][id]
	tm["read"] = true
	if term_nodes.has(id):
		((term_nodes[id] as MeshInstance3D).mesh.material as StandardMaterial3D).emission = Color(0.3, 0.35, 0.4)
	var st = GameState.story
	var e: Dictionary = RuinRules.archive_for(archive_entries, st.archives, int(tm["n"]) + absi(hash(world)) % 4)
	if e.is_empty():
		_say("The terminal holds nothing new.")
		return
	var races: Array = st.crew_races.duplicate()
	for p in party:
		races.append(String((p["m"] as Dictionary)["race"]))
	var full := RuinRules.can_read(e, races, st.lexicon)
	st.archives[e["id"]] = "full" if full else "part"
	var body: String = String(e["text"]) if full else String(e["short"]) + "  (Written in %s: a %s crew member, or half their words, would read it all.)" % [String(e["race"]).capitalize(), String(e["race"]).capitalize()]
	st.send_mail("fed_" + String(e["id"]) + ("" if full else "_part"), "Federation archive", String(e["title"]), body)
	_say("Federation archive: \"%s\" — %s (in COMMS)." % [e["title"], "read in full" if full else "only partly read"])
	_save_state()

## the recorded demo: walk to the nearest room not yet seen, open the map now and then
func _demo(delta: float) -> void:
	demo_t -= delta
	if not puzzle_lock.is_empty():
		# think for a moment, get the first one wrong (to show the lock resetting), then solve it
		if not has_meta("pz_t"):
			set_meta("pz_t", t)
		elif t - float(get_meta("pz_t")) > 2.5:
			remove_meta("pz_t")
			var pz: Dictionary = puzzle_lock["puzzle"]
			var wrong: int = (int(pz["answer"]) + 1) % pz["options"].size()
			answer(int(pz["answer"]) if has_meta("pz_once") else wrong)
			set_meta("pz_once", true)
		return
	var busy := false
	for p in party:
		if not (p["path"] as Array).is_empty():
			busy = true
	if busy or demo_t > 0.0 or not disarm.is_empty():
		return
	demo_t = 0.6
	demo_i += 1
	# a spotted trap close by: disarm it first
	for tl in L["traps"]:
		var tr: Dictionary = L["traps"][tl]
		if bool(tr["spotted"]) and not bool(tr["done"]) and RuinGen.manhattan(party[0]["tile"], tl) <= 3:
			disarm_nearest()
			return
	if demo_i % 7 == 0 and not map_open:
		map_open = true
		demo_t = 2.5
		_say("The map keeps every room you have seen (M).")
		return
	map_open = false
	var here: Vector2i = party[0]["tile"]
	var best := Vector2i(-1, -1)
	var bd := INF
	for rn in L["rooms"]:
		if fog.seen.has(L["console"][rn]):
			continue
		var d: int = RuinGen.path(L, here, L["console"][rn]).size()
		if d > 0 and d < bd:
			bd = d
			best = L["console"][rn]
	if best.x < 0:
		# nothing open left: a key to fetch, or a locked door to work on
		for kk in L["keys"]:
			var key: Dictionary = L["keys"][kk]
			if not bool(key["taken"]) and RuinGen.path(L, here, key["tile"]).size() > 0:
				best = key["tile"]
		if best.x < 0:
			for lk in L["locks"]:
				if not bool(lk["open"]) and (not lk.has("key") or keys_held.has(lk["key"])):
					var d2: int = RuinGen.path(L, here, lk["door"][0]).size()
					if (d2 > 0 or here == Vector2i(lk["door"][0])) and d2 < bd:
						bd = d2
						best = lk["door"][0]
	if best.x >= 0:
		go_to(best)
		if demo_i == 4:
			yaw_i += 1

# --- the HUD and the map -----------------------------------------------------------------------
func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(0, 0, 640, VIEW.position.y), Color(0.02, 0.03, 0.05))
	var title := "%s RUINS" % ("FOREBEAR" if kind == "forebear" else "FEDERATION")
	draw_string(font, Vector2(6, 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	var share: float = fog.explored_share(L)
	draw_string(font, Vector2(120, 13), "explored %d%%" % int(share * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	draw_rect(Rect2(186, 7, 80, 5), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(186, 7, 80 * share, 5), UI.LOGO)
	draw_string(font, Vector2(280, 13), "M: map · click: walk · Q/E: turn · wheel: zoom", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(UI.PALE, 0.8))
	var ly := VIEW.end.y + 10.0
	draw_rect(Rect2(0, VIEW.end.y, 640, 360 - VIEW.end.y), Color(UI.INK, 0.95))
	for l in log_lines:
		draw_string(font, Vector2(8, ly), String(l), HORIZONTAL_ALIGNMENT_LEFT, 400, 7, UI.CREAM)
		ly += 11.0
	# the party: health, suit air (in thin air), radiation dose
	var px := 418.0
	var py := VIEW.end.y + 4.0
	for p in party:
		var m: Dictionary = p["m"]
		draw_string(font, Vector2(px, py + 7), String(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, 48, 6, UI.CREAM)
		draw_rect(Rect2(px + 50, py + 2, 60, 4), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(px + 50, py + 2, 60 * float(m["hp"]) / 100.0, 4), UI.LOGO if float(m["hp"]) > 40.0 else UI.DANGER)
		var air_f := float(m["air"]) / RuinRules.SUIT_AIR_S
		if air_f < 0.999:
			draw_rect(Rect2(px + 114, py + 2, 40 * air_f, 4), Color(0.45, 0.8, 1.0))
			draw_string(font, Vector2(px + 156, py + 7), "air %d s" % int(m["air"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
		elif float(m["dose"]) > 0.0:
			draw_string(font, Vector2(px + 114, py + 7), "dose %d mSv" % int(m["dose"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.DANGER if float(m["dose"]) > RuinRules.DOSE_LIMIT else UI.PALE)
		py += 10.0

func _on_overlay_draw() -> void:
	if map_open:
		_draw_map(get_theme_default_font())

## the explored plan: floor that has been seen, doors, the party, room names, a grid and a scale bar
func _draw_map(font: Font) -> void:
	var box := Rect2(60, 30, 520, 244)
	overlay.draw_rect(box, Color(0.03, 0.05, 0.08, 0.95))
	overlay.draw_rect(box, UI.GOLD, false, 1.0)
	var s := minf((box.size.x - 20) / float(L["W"]), (box.size.y - 34) / float(L["H"]))
	var o := box.position + Vector2(10, 22)
	overlay.draw_string(font, box.position + Vector2(8, 13), "MAP — %s ruins, %s" % [kind.capitalize(), world.replace("_", " ")], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	for x in range(0, int(L["W"]) + 1, 5):
		overlay.draw_line(o + Vector2(x * s, 0), o + Vector2(x * s, L["H"] * s), Color(1, 1, 1, 0.05), 1.0)
	for y in range(0, int(L["H"]) + 1, 5):
		overlay.draw_line(o + Vector2(0, y * s), o + Vector2(L["W"] * s, y * s), Color(1, 1, 1, 0.05), 1.0)
	for tl in fog.seen:
		var hall: bool = String(L["walk"][tl]) == "HALL"
		var col := Color(0.42, 0.46, 0.52) if not hall else Color(0.3, 0.32, 0.36)
		if fog.now.has(tl):
			col = col.lightened(0.25)
		overlay.draw_rect(Rect2(o + Vector2(tl) * s, Vector2(s, s)), col)
	for dr in L["doors"]:
		if fog.seen.has(dr[0]) or fog.seen.has(dr[1]):
			var mid := (Vector2(dr[0]) + Vector2(dr[1]) + Vector2.ONE) * 0.5 * s + o
			overlay.draw_rect(Rect2(mid - Vector2(s, s) * 0.25, Vector2(s, s) * 0.5), Color(0.95, 0.75, 0.25))
	for rn in L["rooms"]:
		if fog.seen.has(L["console"][rn]):
			var r: Rect2i = L["rooms"][rn]
			overlay.draw_string(font, o + Vector2(r.position) * s + Vector2(1, -2), String(L["names"][rn]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
	for p in party:
		overlay.draw_circle(o + (Vector2(p["pos"]) + Vector2(0.5, 0.5)) * s, maxf(2.0, s * 0.4), UI.LOGO)
	# scale bar: 5 tiles = 10 m
	var sb := Vector2(box.end.x - 10 - 5 * s, box.end.y - 8)
	overlay.draw_line(sb, sb + Vector2(5 * s, 0), UI.CREAM, 2.0)
	overlay.draw_line(sb + Vector2(0, -3), sb + Vector2(0, 3), UI.CREAM, 1.0)
	overlay.draw_line(sb + Vector2(5 * s, -3), sb + Vector2(5 * s, 3), UI.CREAM, 1.0)
	overlay.draw_string(font, sb + Vector2(0, -5), "10 m  (1 square = %d m)" % int(RuinGen.TILE_M), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
