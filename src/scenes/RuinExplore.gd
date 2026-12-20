extends Control
## Exploring a ruin on foot (docs/boarding-ruins-plan.md §5): the HD-2D diorama of a generated
## dungeon, the landing party as pixel sprites, fog of war that fills in as they look round,
## and a map (M) that keeps what has been seen, with a grid and a scale bar.
##
## Start: GameState.ctx["ruin"] = {world, kind: "forebear" | "federation", rooms}, then Main._goto("RuinExplore");
## or -- --ruindemo [--ruinkind=federation] [--ruinworld=<id>].
## Steps 6–7 add traps, hazards, puzzles, artefacts and archives on top of this.

const RuinGen = preload("res://src/sim/RuinGen.gd")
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
	kind = String(params.get("kind", "forebear"))
	world = String(params.get("world", "tau_ceti_2"))
	L = RuinGen.generate(world, int(params.get("rooms", 12)), kind)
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
			"face": Vector2(1, 0), "path": [], "act": ""}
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
			KEY_Q: yaw_i -= 1
			KEY_E: yaw_i += 1

func _say(text: String) -> void:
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
		var step := WALK * delta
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
	if "--ruindemo" in OS.get_cmdline_user_args():
		_demo(delta)
	_place_cam(delta)
	queue_redraw()
	overlay.queue_redraw()

## the recorded demo: walk to the nearest room not yet seen, open the map now and then
func _demo(delta: float) -> void:
	demo_t -= delta
	var busy := false
	for p in party:
		if not (p["path"] as Array).is_empty():
			busy = true
	if busy or demo_t > 0.0:
		return
	demo_t = 0.6
	demo_i += 1
	if demo_i % 5 == 0 and not map_open:
		map_open = true
		demo_t = 2.5
		_say("The map keeps every room you have seen (M).")
		return
	map_open = false
	var here: Vector2i = party[0]["tile"]
	var best := ""
	var bd := INF
	for rn in L["rooms"]:
		if fog.seen.has(L["console"][rn]):
			continue
		var d: int = RuinGen.path(L, here, L["console"][rn]).size()
		if d > 0 and d < bd:
			bd = d
			best = rn
	if best != "":
		go_to(L["console"][best])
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
		draw_string(font, Vector2(8, ly), String(l), HORIZONTAL_ALIGNMENT_LEFT, 620, 7, UI.CREAM)
		ly += 11.0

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
