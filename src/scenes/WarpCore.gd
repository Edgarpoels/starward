extends Control

func _init() -> void:
	add_to_group("pad_scene")     # the stick walks, the D-pad steps along the buttons (autoload/Pad.gd)
## Pluto's warp core: the fight with the Lattice Brood, the ancient warden that closed Sol's great gate.
## Optional (the owner): ships leave Sol on their own short jumps without it; beating it makes jumps from Sol cheaper.
## Reached by the lift at the bottom of the warp station's second level (RuinExplore hands over).
##   Phase 1, shell: crystal falls in rings of light; swarmers come for whoever tunes. Tune the three coils.
##   Phase 2, cracked: limb sweeps drawn as arcs; strike its back, where the heart shows (×2; the front ×0.25).
##   Phase 3, unbound: it moves; lances and falling floor; the failing core vents after 90 s.
## Every attack is drawn on the floor before it lands. RETREAT at any time: it stays hurt, the coils stay tuned.
## Tap the floor: the squad (or the one picked) goes there. Tap someone: pick them. Tap a pylon: they go and tune.

const UI = preload("res://src/scenes/ui_kit.gd")
const WarpStation = preload("res://src/sim/WarpStation.gd")
const LatticeBrood = preload("res://src/render/LatticeBrood.gd")
const CoilPanel = preload("res://src/scenes/CoilPanel.gd")
const CrewRoom3D = preload("res://src/scenes/CrewRoom3D.gd")
const StationRing3D = preload("res://src/scenes/StationRing3D.gd")
const EnvMaterials = preload("res://src/render/EnvMaterials.gd")
const F3 = preload("res://src/render/Fighter3D.gd")

const W := 640.0
const H := 334.0
const R_ARENA := 9.0
const R_BOSS := 2.3                   # nobody stands inside its base
const PYLON_R := 7.2
const PYLON_ANG := [140.0, 40.0, 90.0]        # left, right and front of the chamber (+Z faces the camera)
const CREW_MS := 2.4
const SWARM_MS := 2.2
const SHOT_RANGE := 8.0
const SHOT_DMG := 12.0
const SHOT_CD := 1.0

var vp: SubViewport
var view: TextureRect
var world: Node3D
var cam: Camera3D
var boss: Node3D
var st := {}                          # WarpStation state: {hp, coils, tries}
var crew: Array = []                  # {fig, m, pos, goal, down, tune (coil or -1), cd, ring}
var swarm: Array = []                 # {fig, hp, pos, bite}
var marks: Array = []                 # attack telegraphs: {kind, node, t, T, shape: {...}, dmg}
var bolts: Array = []
var pylons: Array = []                # {pos, glow (material), node}
var sel := -1                         # -1: the whole squad
var facing := 0.0                     # the boss's yaw (phases 2–3)
var boss_pos := Vector3.ZERO
var atk_cd := 3.0
var swarm_cd := 8.0
var floor_cd := 6.0
var countdown := WarpStation.CORE_COUNTDOWN_S
var t := 0.0
var slow := 1.0
var panel: Control
var tier := "core"
var log_lines: Array = []
var over := ""                        # "", "won", "retreat", "vented", "fallen"
var result_box: Control
var hud: Control
var hp_shown := 0.0
var tele_mat: StandardMaterial3D
var tele_hot: StandardMaterial3D
var demo := false
var demo_t := 0.0

func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tier = String(GameState.story.difficulty) if GameState.story else "core"
	st = WarpStation.load_state(GameState.story)
	st["tries"] = int(st["tries"]) + 1
	demo = "--warpcoredemo" in OS.get_cmdline_user_args()
	vp = SubViewport.new()
	vp.size = Vector2i(int(W * 2.0), int(H * 2.0))
	vp.msaa_3d = Viewport.MSAA_2X
	vp.own_world_3d = true
	add_child(vp)
	view = TextureRect.new()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture = vp.get_texture()
	view.size = Vector2(W, H)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	world = Node3D.new()
	vp.add_child(world)
	_environment()
	_arena()
	boss = LatticeBrood.new()
	world.add_child(boss)
	boss.set_phase(WarpStation.phase(st))
	_squad()
	cam = Camera3D.new()
	cam.fov = 44.0
	cam.far = 300.0
	world.add_child(cam)
	_place_cam(1.0)
	hud = Control.new()
	hud.size = Vector2(W, H)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	add_child(hud)
	_buttons()
	tele_mat = _tele(Color(1.0, 0.5, 0.95, 0.28))
	tele_hot = _tele(Color(1.0, 0.25, 0.4, 0.55))
	hp_shown = float(st["hp"])
	match WarpStation.phase(st):
		1: _say("The Lattice Brood. Its crystal shell takes almost nothing. Tune the three coils to crack it: tap a pylon.")
		2: _say("Its shell is cracked. The heart shows on its back: strike from behind.")
		_: _say("It is unbound and wounded. Finish it.")

## close on the fight: the boss about half the screen tall, the squad big enough on a phone; it eases back
## only as far as it must to keep everyone (and the boss) in the picture
var cam_focus := Vector3.ZERO
var cam_dist := 12.0
func _place_cam(delta: float) -> void:
	var pts: Array = [boss_pos]
	for c in crew:
		if not c["down"]:
			pts.append(c["pos"])
	var lift := Vector3.ZERO
	if WarpStation.phase(st) == 1:
		var near := Vector3.INF
		for i in 3:
			if not st["coils"][i]:
				var pp: Vector3 = pylons[i]["pos"] if i < pylons.size() else Vector3.ZERO
				if near == Vector3.INF or pp.distance_to(mid_of(pts)) < near.distance_to(mid_of(pts)):
					near = pp
		if near != Vector3.INF:
			pts.append(near)
			lift = Vector3(0, 0, 1.4)                  # the coils stand on the near side: keep them above the crew bar
	var mid := mid_of(pts)
	var spread := 0.0
	for p in pts:
		spread = maxf(spread, (p as Vector3).distance_to(mid))
	var want_focus := boss_pos.lerp(mid, 0.5) + Vector3(0, 0.6, 0) + lift
	var want_dist := clampf(10.0 + spread * 0.9, 13.0, 19.0)
	var k := 1.0 if delta >= 1.0 else 1.0 - exp(-delta * 1.8)
	cam_focus = cam_focus.lerp(want_focus, k)
	cam_dist = lerpf(cam_dist, want_dist, k)
	var pitch := deg_to_rad(57.0)                      # steep enough to see the squad behind the warden
	cam.position = cam_focus + Vector3(0, sin(pitch), cos(pitch)) * cam_dist
	cam.look_at(cam_focus, Vector3.UP)

static func mid_of(pts: Array) -> Vector3:
	var m := Vector3.ZERO
	for p in pts:
		m += p
	return m / float(maxi(1, pts.size()))

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(70, 70, 110)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.0
	we.environment = env
	world.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(0.7, 0.8, 1.0)
	key.light_energy = 0.45
	key.rotation = Vector3(deg_to_rad(-62.0), deg_to_rad(25.0), 0.0)
	world.add_child(key)

func _mat(slot: String) -> Material:
	var m: Material = EnvMaterials.material("station", slot)
	return m if m else StandardMaterial3D.new()

## the core chamber: a round floor of the station's painted plates, a ring wall, three coil pylons
func _arena() -> void:
	var floor_m := _mat("floor")
	var wall_m := _mat("wall")
	var trim_m := _mat("trim")
	for k in 8:
		world.add_child(StationRing3D.annulus(0.0, R_ARENA, TAU * k / 8.0, TAU * (k + 1) / 8.0, 0.0, floor_m))
	world.add_child(StationRing3D.wall_arc(R_ARENA, 0.0, TAU, 3.2, wall_m))
	world.add_child(StationRing3D.wall_arc(R_ARENA - 0.02, 0.0, TAU, 0.5, trim_m))
	# the dead warp ring overhead: a band of trim with crystal grown along it
	var ring := StationRing3D.annulus(5.8, 6.6, 0.0, TAU, 3.0, trim_m)
	world.add_child(ring)
	for i in 3:
		var a := deg_to_rad(float(PYLON_ANG[i]))
		var p := Vector3(cos(a) * PYLON_R, 0, sin(a) * PYLON_R)
		var node := Node3D.new()
		node.position = p
		world.add_child(node)
		var col := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.35
		cm.bottom_radius = 0.55
		cm.height = 2.8
		col.mesh = cm
		col.material_override = trim_m
		col.position.y = 1.4
		node.add_child(col)
		var glow_m := (trim_m.duplicate() as StandardMaterial3D) if trim_m is StandardMaterial3D else StandardMaterial3D.new()
		glow_m.emission_enabled = true
		glow_m.emission_texture = glow_m.albedo_texture
		glow_m.emission = Color(0.3, 0.3, 0.4)
		glow_m.emission_energy_multiplier = 0.4
		var band := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.5
		tm.outer_radius = 0.7
		band.mesh = tm
		band.material_override = glow_m
		band.position.y = 2.2
		node.add_child(band)
		var l := OmniLight3D.new()
		l.light_color = Color(0.6, 0.7, 1.0)
		l.light_energy = 0.8
		l.omni_range = 4.5
		l.position.y = 2.4
		node.add_child(l)
		var lb := Label3D.new()
		lb.text = "COIL %d" % (i + 1)
		lb.font_size = 40
		lb.pixel_size = 0.0045
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.outline_size = 10
		lb.position.y = 3.3
		node.add_child(lb)
		pylons.append({"pos": p, "glow": glow_m, "node": node, "light": l, "label": lb})
		_coil_look(i)
	_outside(trim_m)
	# a cool rim light from behind the warden, and the heart's glow on the floor round it
	rim = SpotLight3D.new()
	rim.light_color = Color(0.55, 0.8, 1.0)
	rim.light_energy = 6.0
	rim.spot_range = 20.0
	rim.spot_angle = 30.0
	rim.position = Vector3(0, 6.0, -8.0)
	world.add_child(rim)
	rim.look_at(Vector3(0, 2.0, 0), Vector3.UP)
	heart_glow = OmniLight3D.new()
	heart_glow.light_color = Color(0.95, 0.45, 1.0)
	heart_glow.omni_range = 7.0
	heart_glow.position = Vector3(0, 0.6, 0)
	world.add_child(heart_glow)
	var ml := OmniLight3D.new()
	ml.light_color = Color(0.85, 0.75, 1.0)
	ml.light_energy = 1.2
	ml.omni_range = 16.0
	ml.position = Vector3(0, 5.5, 5.0)
	world.add_child(ml)

var coil_btns: Array = []

func _coil_buttons() -> void:
	for i in coil_btns.size():
		var b: Button = coil_btns[i]
		var txt := "COIL %d  ✓" % (i + 1) if st["coils"][i] else ("COIL %d  tuning…" % (i + 1) if _tuning(i) else "COIL %d  ○" % (i + 1))
		if b.text != txt:
			b.text = txt
		b.disabled = st["coils"][i] or over != ""

var rim: SpotLight3D
var heart_glow: OmniLight3D

## beyond the wall: the broken segments of the great warp ring drifting in the dark, and the stars
func _outside(trim_m: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5700
	for i in 7:
		var a0 := TAU * i / 7.0 + rng.randf_range(-0.2, 0.2)
		var seg := StationRing3D.annulus(15.0, 17.5, a0, a0 + rng.randf_range(0.35, 0.6), 0.0, trim_m)
		seg.position.y = rng.randf_range(-3.0, 4.0)
		seg.rotation = Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.25, 0.25))
		world.add_child(seg)
		var edge := StationRing3D.wall_arc(17.5, a0, a0 + 0.35, 1.2, trim_m)
		edge.position.y = seg.position.y - 0.6
		edge.rotation = seg.rotation
		world.add_child(edge)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := SphereMesh.new()
	q.radius = 0.18
	q.height = 0.36
	q.radial_segments = 4
	q.rings = 2
	mm.mesh = q
	mm.instance_count = 420
	for k in mm.instance_count:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.35, 1), rng.randf_range(-1, 1)).normalized()
		mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.5, 1.6)), d * rng.randf_range(70.0, 110.0)))
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.85, 0.9, 1.0)
	stars.material_override = sm
	world.add_child(stars)

func _lights(delta: float) -> void:
	heart_glow.position = boss_pos + Vector3(0, 0.6, 0)
	heart_glow.light_energy = [0.0, 1.4, 2.4, 3.2][WarpStation.phase(st)] * (1.0 + 0.15 * sin(t * 2.2))
	for i in 3:
		var l: OmniLight3D = pylons[i]["light"]
		l.light_energy = move_toward(l.light_energy, 3.2 if st["coils"][i] else (1.6 if _tuning(i) else 0.8), delta * 2.0)
		l.omni_range = 6.5 if st["coils"][i] else 4.5

func _tuning(i: int) -> bool:
	for c in crew:
		if int(c["tune"]) == i and not c["down"]:
			return true
	return false

func _coil_look(i: int) -> void:
	var on: bool = st["coils"][i]
	var g: StandardMaterial3D = pylons[i]["glow"]
	g.emission = Color(0.55, 1.0, 0.75) if on else Color(0.35, 0.35, 0.5)
	g.emission_energy_multiplier = 2.2 if on else 0.4
	(pylons[i]["light"] as OmniLight3D).light_color = Color(0.55, 1.0, 0.75) if on else Color(0.6, 0.7, 1.0)
	(pylons[i]["label"] as Label3D).text = "COIL %d%s" % [i + 1, " ✓" if on else ""]

## the squad that came down the lift (GameState.ctx warp_core.carry), or a test squad
func _squad() -> void:
	var people: Array = []
	var s = GameState.ship
	var carry: Dictionary = (GameState.ctx.get("warp_core", {}) as Dictionary).get("carry", {})
	if s and not s.cap.is_empty():
		var cp: Dictionary = s.cap.duplicate()
		cp["role"] = "Captain"
		cp["name"] = String(s.captain).split(" ")[-1]
		if carry.is_empty() or carry.has(String(cp["name"]).split(" ")[0]):
			people.append(cp)
	if s and s.has_method("arm_crew"):
		s.arm_crew()                                  # everyone carries their own kit (Gear)
	if s:
		for m in s.crew:
			if people.size() >= 4:                        # a ruin takes four at most (RuinExplore.MAX_SQUAD)
				break
			if String(m.get("state", "ok")) == "ok" and (carry.is_empty() or carry.has(String(m.get("name", "Crew")).split(" ")[0])):
				people.append(m)
	if people.size() < 2:
		people = [{"name": "Rowe", "race": "terran", "sex": "f", "role": "Captain"}, {"name": "Rin", "race": "aethel", "sex": "f", "role": "Science"},
			{"name": "Grak", "race": "vaurak", "sex": "m", "role": "Engineering"}, {"name": "Juno", "race": "sylvari", "sex": "f", "role": "Communications"}]
	for k in people.size():
		var p: Dictionary = people[k]
		var nm := String(p.get("name", "Crew")).split(" ")[0]
		var c: Dictionary = carry.get(nm, {})
		if bool(c.get("dead", false)):
			continue
		var f = F3.new()
		f.manual = true
		f.model_path = CrewRoom3D.model_path(p)
		var pos := Vector3(-6.6 + (k % 2) * 0.9, 0, -1.6 + (k / 2) * 1.1)      # to the left of the warden, clear of every pylon
		f.position = pos
		world.add_child(f)
		f.set("heading", PI * 0.5)
		if p.get("gear") is Dictionary and f.has_method("wear"):
			f.call("wear", p["gear"])                  # their weapons in hand (the depot chat's Fighter3D.wear)
			f.call("use", "gun")
		var hp := float(c.get("hp", 100.0))
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.42
		tm.outer_radius = 0.5
		ring.mesh = tm
		ring.material_override = _tele(Color(0.4, 1.0, 0.6, 0.0))
		world.add_child(ring)
		crew.append({"fig": f, "m": {"name": nm, "role": String(p.get("role", "")), "hp": maxf(hp, 1.0), "hp_max": 100.0},
			"pos": pos, "goal": pos, "down": hp <= 0.0, "tune": -1, "cd": randf() * SHOT_CD, "ring": ring})

func _tele(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _buttons() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var all := UI.button("WHOLE SQUAD", func(): sel = -1; _say("The whole squad moves together."), 84)
	var ret := UI.button("RETREAT ⇧", retreat, 84)
	for b in [all, ret]:
		(b as Button).add_theme_font_size_override("font_size", 8)
		(b as Button).focus_mode = Control.FOCUS_NONE
		row.add_child(b)
	row.position = Vector2(W - 176, 4)
	add_child(row)
	# the three coils, always in reach up the right edge (on a phone the pylons can be off screen or under
	# the crew bar): the same as tapping the pylon; each says whether it is dead, being tuned or done
	var h := maxf(26.0, TouchPad.px(44.0) if TouchPad.active else 26.0)
	for i in 3:
		var b := UI.button("COIL %d" % (i + 1), func(): send_to_coil(i), 92)
		b.add_theme_font_size_override("font_size", 8)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(92, h)
		b.size = Vector2(92, h)
		b.position = Vector2(W - 98, 34 + i * (h + 4))
		add_child(b)
		coil_btns.append(b)
	_coil_buttons()

## no pad: every control is a tap on the scene or one of its buttons
func touch_controls() -> Dictionary:
	return {}

func _say(text: String) -> void:
	log_lines.append(text)
	if log_lines.size() > 3:
		log_lines.pop_front()

# --- input ------------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if over != "" or panel != null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		tap(event.position)

func _screen(p: Vector3) -> Vector2:
	return cam.unproject_position(p) * (Vector2(W, H) / Vector2(vp.size))

## a tap: a crew member picks them; a pylon sends the picked one (or the nearest) to tune it; the floor moves
func tap(at: Vector2) -> void:
	for i in crew.size():
		var c: Dictionary = crew[i]
		if c["down"]:
			continue
		var head := _screen(c["pos"] + Vector3(0, 1.0, 0))
		if head.distance_to(at) < 22.0:
			sel = i
			_say("%s, ready." % String(c["m"]["name"]))
			return
	for k in 3:
		var pp := _screen(pylons[k]["pos"] + Vector3(0, 1.4, 0))
		if pp.distance_to(at) < 26.0:
			send_to_coil(k)
			return
	var g := _ground(at)
	if g != Vector3.INF:
		move_to(g)

func _ground(at: Vector2) -> Vector3:
	var p := at * (Vector2(vp.size) / Vector2(W, H))
	var o := cam.project_ray_origin(p)
	var n := cam.project_ray_normal(p)
	if absf(n.y) < 0.001:
		return Vector3.INF
	var hit := o + n * (-o.y / n.y)
	return _clamp_floor(hit)

func _clamp_floor(p: Vector3) -> Vector3:
	var flat := Vector3(p.x, 0, p.z)
	var r := flat.length()
	if r > R_ARENA - 0.6:
		flat = flat.normalized() * (R_ARENA - 0.6)
	var to_boss := flat - Vector3(boss_pos.x, 0, boss_pos.z)
	if to_boss.length() < R_BOSS + 0.3:
		flat = Vector3(boss_pos.x, 0, boss_pos.z) + (to_boss.normalized() if to_boss.length() > 0.01 else Vector3(0, 0, 1)) * (R_BOSS + 0.3)
	return flat

func pad_state() -> String:
	return "dpad" if over == "" and panel == null else ""

## the stick or the arrow keys: the one picked (or the whole squad) walks that way
func _walk() -> void:
	if panel != null:
		return
	var v: Vector2 = Pad.stick()
	if v == Vector2.ZERO:
		v = Vector2(float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT)), float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))).limit_length(1.0)
	if v.length() < 0.1:
		if walking:                                     # let go: they stop where they are
			walking = false
			for i in _who():
				if int(crew[i]["tune"]) < 0:
					crew[i]["goal"] = crew[i]["pos"]
		return
	walking = true
	for i in _who():
		var c: Dictionary = crew[i]
		c["goal"] = _clamp_floor((c["pos"] as Vector3) + Vector3(v.x, 0, v.y) * 1.2)
		c["tune"] = -1
var walking := false

func _unhandled_key_input(e: InputEvent) -> void:
	if over != "" or panel != null or not (e is InputEventKey and e.pressed and not e.echo):
		return
	if e.keycode in [KEY_Q, KEY_F, KEY_TAB]:                # LB / RB: the next one standing; past the last, everyone
		for i in crew.size() + 1:
			sel = wrapi(sel + (-1 if e.keycode == KEY_Q else 1), -1, crew.size())
			if sel < 0 or not crew[sel]["down"]:
				break
		_say("The whole squad moves together." if sel < 0 else "%s, ready." % String(crew[sel]["m"]["name"]))
	elif e.keycode in [KEY_SPACE, KEY_E]:                    # A or Y: tune the nearest coil
		var from: Vector3 = crew[_who()[0]]["pos"] if not _who().is_empty() else Vector3.ZERO
		var best := -1
		for k in 3:
			if not st["coils"][k] and (best < 0 or from.distance_to(pylons[k]["pos"]) < from.distance_to(pylons[best]["pos"])):
				best = k
		if best >= 0:
			send_to_coil(best)

func move_to(g: Vector3) -> void:
	var who := _who()
	for k in who.size():
		var c: Dictionary = crew[who[k]]
		var off := Vector3.ZERO if who.size() == 1 else Vector3(cos(TAU * k / who.size()), 0, sin(TAU * k / who.size())) * 0.9
		c["goal"] = _clamp_floor(g + off)
		c["tune"] = -1

func _who() -> Array:
	var out: Array = []
	if sel >= 0 and sel < crew.size() and not crew[sel]["down"]:
		return [sel]
	for i in crew.size():
		if not crew[i]["down"]:
			out.append(i)
	return out

## send someone to a coil: the one picked, or whoever is nearest
func send_to_coil(k: int) -> void:
	if st["coils"][k]:
		_say("Coil %d already sings." % (k + 1))
		return
	var best := -1
	if sel >= 0 and not crew[sel]["down"]:
		best = sel
	else:
		var bd := 1e9
		for i in crew.size():
			var d: float = (crew[i]["pos"] as Vector3).distance_to(pylons[k]["pos"])
			if not crew[i]["down"] and d < bd:
				bd = d
				best = i
	if best < 0:
		return
	var p: Vector3 = pylons[k]["pos"]
	crew[best]["goal"] = _clamp_floor(p - p.normalized() * 1.0)
	crew[best]["tune"] = k
	_say("%s goes to coil %d." % [String(crew[best]["m"]["name"]), k + 1])

func _open_panel(k: int) -> void:
	panel = CoilPanel.new()
	add_child(panel)
	panel.open(k, tier)
	panel.tuned.connect(func(kk: int): _coil_done(kk))
	panel.closed.connect(_close_panel)
	slow = 0.35                                       # the fight goes on, slowly, while someone tunes

func _close_panel() -> void:
	if panel:
		panel.queue_free()
		panel = null
	slow = 1.0
	for c in crew:
		if int(c["tune"]) >= 0 and st["coils"][int(c["tune"])]:
			c["tune"] = -1

func _coil_done(k: int) -> void:
	st["coils"][k] = true
	_coil_look(k)
	Sound.play("wc_coil%d" % (k + 1), -2.0)
	_close_panel()
	if WarpStation.phase(st) >= 2 and boss.phase == 1:
		boss.set_phase(2)
		Sound.play("wc_crack", 0.0)
		_say("The third coil sings and the shell cracks. The heart shows on its back: strike from behind!")
	else:
		_say("Coil %d sings. %d to go." % [k + 1, 3 - (st["coils"] as Array).count(true)])
	WarpStation.save_state(GameState.story, st)

## tune a coil directly (tests and the demo)
func tune(k: int) -> void:
	_coil_done(k)

# --- the fight ---------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	t += delta
	if demo:
		_demo(delta)
	var dt := delta * slow
	if over == "":
		_walk()
		_step_crew(dt)
		_step_swarm(dt)
		_step_boss(dt)
		_step_marks(dt)
	_step_bolts(delta)
	boss.position = boss_pos
	boss.rotation.y = facing
	boss.step(delta)
	_place_cam(delta)
	_lights(delta)
	_coil_buttons()
	for c in crew:
		var f = c["fig"]
		f.position = c["pos"]
		f.call("step", delta)
		var ring: MeshInstance3D = c["ring"]
		ring.position = (c["pos"] as Vector3) + Vector3(0, 0.03, 0)
		(ring.material_override as StandardMaterial3D).albedo_color.a = 0.85 if (sel == crew.find(c) and not c["down"]) else 0.0
	for s in swarm:
		(s["fig"] as Node3D).position = s["pos"]
		s["fig"].call("step", delta)
	hp_shown = move_toward(hp_shown, float(st["hp"]), delta * 400.0)
	hud.queue_redraw()

func _alive() -> Array:
	var out: Array = []
	for c in crew:
		if not c["down"]:
			out.append(c)
	return out

func _step_crew(dt: float) -> void:
	for i in crew.size():
		var c: Dictionary = crew[i]
		if c["down"]:
			continue
		var f = c["fig"]
		var to: Vector3 = (c["goal"] as Vector3) - (c["pos"] as Vector3)
		to.y = 0
		var sp := 0.0
		if to.length() > 0.08:
			sp = minf(CREW_MS, to.length() * 3.0)
			c["pos"] = _clamp_floor((c["pos"] as Vector3) + to.normalized() * minf(to.length(), sp * dt))
			f.set("heading", atan2(to.x, to.z))
		f.call("set_ground_speed", sp)
		var k := int(c["tune"])
		if k >= 0 and sp == 0.0 and (c["pos"] as Vector3).distance_to(pylons[k]["pos"]) < 1.6:
			f.set("heading", atan2((pylons[k]["pos"] as Vector3).x - c["pos"].x, (pylons[k]["pos"] as Vector3).z - c["pos"].z))
			if panel == null and not st["coils"][k]:
				_open_panel(k)
			continue                                  # tuning: no shooting
		if sp > 1.0:
			continue
		c["cd"] = float(c["cd"]) - dt
		if float(c["cd"]) > 0.0:
			continue
		c["cd"] = SHOT_CD
		var tgt := _nearest_swarmer(c["pos"], SHOT_RANGE - 1.0)
		if tgt >= 0:
			swarm[tgt]["hp"] = float(swarm[tgt]["hp"]) - SHOT_DMG
			_bolt((c["pos"] as Vector3) + Vector3(0, 1.2, 0), (swarm[tgt]["pos"] as Vector3) + Vector3(0, 0.6, 0), Color(1.0, 0.85, 0.5))
			if float(swarm[tgt]["hp"]) <= 0.0:
				(swarm[tgt]["fig"] as Node3D).queue_free()
				swarm.remove_at(tgt)
			continue
		var d: float = (c["pos"] as Vector3).distance_to(boss_pos)
		if d < SHOT_RANGE:
			var rel: Vector3 = (c["pos"] as Vector3) - boss_pos
			var front := Vector3(sin(facing), 0, cos(facing))
			var behind := rel.normalized().dot(front) < -0.35
			var got := WarpStation.damage_through(st, SHOT_DMG, behind)
			st["hp"] = maxf(0.0, float(st["hp"]) - got)
			boss.hit()
			f.set("heading", atan2(-rel.x, -rel.z))
			_bolt((c["pos"] as Vector3) + Vector3(0, 1.2, 0), boss.heart_point(), Color(0.6, 0.9, 1.0) if behind else Color(0.9, 0.9, 1.0))
	if WarpStation.phase(st) == 3 and boss.phase == 2:
		boss.set_phase(3)
		countdown = WarpStation.CORE_COUNTDOWN_S
		_say("It tears free of the core! The core is failing: %d s before it vents." % int(countdown))
	if float(st["hp"]) <= 0.0 and over == "":
		_win()
	if _alive().is_empty() and over == "":
		_end("fallen")

func _nearest_swarmer(p: Vector3, rng: float) -> int:
	var best := -1
	var bd := rng
	for i in swarm.size():
		var d: float = p.distance_to(swarm[i]["pos"])
		if d < bd:
			bd = d
			best = i
	return best

func _step_swarm(dt: float) -> void:
	var ph := WarpStation.phase(st)
	if ph != 2:
		swarm_cd -= dt
		if swarm_cd <= 0.0 and swarm.size() < 4:
			swarm_cd = 11.0 if ph == 1 else 8.0
			for n in 2:
				_spawn_swarmer()
	for s in swarm:
		var target: Dictionary = {}
		for c in crew:                                # they go for whoever tunes, then the nearest
			if not c["down"] and int(c["tune"]) >= 0:
				target = c
		if target.is_empty():
			var bd := 1e9
			for c in crew:
				var d: float = (s["pos"] as Vector3).distance_to(c["pos"])
				if not c["down"] and d < bd:
					bd = d
					target = c
		if target.is_empty():
			continue
		var to: Vector3 = (target["pos"] as Vector3) - (s["pos"] as Vector3)
		to.y = 0
		var f = s["fig"]
		if to.length() > 0.8:
			s["pos"] = (s["pos"] as Vector3) + to.normalized() * SWARM_MS * dt
			f.set("heading", atan2(to.x, to.z))
			f.call("set_ground_speed", SWARM_MS)
		else:
			f.call("set_ground_speed", 0.0)
			s["bite"] = float(s["bite"]) - dt
			if float(s["bite"]) <= 0.0:
				s["bite"] = 1.0
				_hurt(target, 7.0, "a swarmer")

func _spawn_swarmer() -> void:
	var a := randf() * TAU
	var p := Vector3(cos(a) * (R_ARENA - 0.8), 0, sin(a) * (R_ARENA - 0.8))
	var f = F3.new()
	f.manual = true
	var path := "res://assets/models/enemy/krellid_scout.glb"
	f.model_path = path if ResourceLoader.exists(path) else "res://assets/models/base/mannequin.glb"
	f.scale = Vector3.ONE * 0.72
	f.position = p
	world.add_child(f)
	swarm.append({"fig": f, "hp": 30.0, "pos": p, "bite": 1.0})

func _hurt(c: Dictionary, dmg: float, why: String) -> void:
	if c["down"]:
		return
	c["m"]["hp"] = float(c["m"]["hp"]) - dmg
	if float(c["m"]["hp"]) <= 0.0:
		c["m"]["hp"] = 0.0
		c["down"] = true
		c["tune"] = -1
		c["fig"].call("knock_down")
		_say("%s is down (%s)." % [String(c["m"]["name"]), why])
		if panel != null and _tuner_count() == 0:
			_close_panel()

func _tuner_count() -> int:
	var n := 0
	for c in crew:
		if not c["down"] and int(c["tune"]) >= 0:
			n += 1
	return n

## the boss: one attack at a time, always drawn on the floor first
func _step_boss(dt: float) -> void:
	var ph := WarpStation.phase(st)
	var alive := _alive()
	if alive.is_empty():
		return
	# phases 2–3: it turns to face the nearest; phase 3: it moves
	var near: Dictionary = alive[0]
	for c in alive:
		if (c["pos"] as Vector3).distance_to(boss_pos) < (near["pos"] as Vector3).distance_to(boss_pos):
			near = c
	if ph >= 2:
		var rel: Vector3 = (near["pos"] as Vector3) - boss_pos
		var want := atan2(rel.x, rel.z)
		facing = rotate_toward(facing, want, deg_to_rad(50.0 if ph == 2 else 80.0) * dt)
	if ph == 3:
		var rel3: Vector3 = (near["pos"] as Vector3) - boss_pos
		rel3.y = 0
		if rel3.length() > 3.4:
			boss_pos += rel3.normalized() * 0.9 * dt
			if boss_pos.length() > 4.5:
				boss_pos = boss_pos.normalized() * 4.5
		var before := ceili(countdown)
		countdown -= dt
		if ceili(countdown) != before and ceili(countdown) <= 10:
			Sound.play("wc_vent_warn", -4.0)
		if countdown <= 0.0:
			_end("vented")
			return
		floor_cd -= dt
		if floor_cd <= 0.0:
			floor_cd = 6.0
			for n in 2:
				var c: Dictionary = alive[randi() % alive.size()]
				_mark("floor", {"at": (c["pos"] as Vector3) + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), "r": 2.0}, 1.5, 15.0)
	if _busy():
		return
	atk_cd -= dt
	if atk_cd > 0.0:
		return
	match ph:
		1:
			atk_cd = 4.0
			var n_rings := mini(3, alive.size())
			for k in n_rings:
				var c: Dictionary = alive[(k + int(t)) % alive.size()]
				_mark("shards", {"at": c["pos"], "r": 1.5}, 1.1, 22.0)
		2:
			atk_cd = 3.6
			_mark("sweep", {"at": boss_pos, "dir": facing, "half": deg_to_rad(60.0), "r": 7.0}, 1.2, 30.0)
		3:
			atk_cd = 2.8
			var rel: Vector3 = (near["pos"] as Vector3) - boss_pos
			_mark("lance", {"at": boss_pos, "dir": atan2(rel.x, rel.z), "len": 10.0, "w": 1.3}, 0.9, 28.0)

func _busy() -> bool:
	for m in marks:
		if String(m["kind"]) != "floor":
			return true
	return false

## an attack's outline on the floor: it fills in as the wind-up runs, then lands
func _mark(kind: String, shape: Dictionary, wind: float, dmg: float) -> void:
	var mi := MeshInstance3D.new()
	match kind:
		"sweep":
			var a0: float = PI * 0.5 - float(shape["dir"]) - float(shape["half"])
			mi = StationRing3D.annulus(R_BOSS * 0.6, float(shape["r"]), a0, a0 + 2.0 * float(shape["half"]), 0.04, tele_mat)
			mi.position = Vector3(boss_pos.x, 0, boss_pos.z)
		"lance":
			var bm := BoxMesh.new()
			bm.size = Vector3(float(shape["w"]), 0.02, float(shape["len"]))
			mi.mesh = bm
			mi.material_override = tele_mat
			var d := Vector3(sin(float(shape["dir"])), 0, cos(float(shape["dir"])))
			mi.position = boss_pos + d * float(shape["len"]) * 0.5 + Vector3(0, 0.04, 0)
			mi.rotation.y = float(shape["dir"])
		_:
			mi = StationRing3D.annulus(0.0, float(shape["r"]), 0.0, TAU, 0.04, tele_mat)
			mi.position = Vector3((shape["at"] as Vector3).x, 0, (shape["at"] as Vector3).z)
	world.add_child(mi)
	marks.append({"kind": kind, "node": mi, "t": 0.0, "T": wind, "shape": shape, "dmg": WarpStation.blow(tier, dmg)})
	boss.windup(kind, 0.0)
	if kind != "floor":
		Sound.play("wc_windup", -6.0, randf_range(0.95, 1.05))

func _step_marks(dt: float) -> void:
	for m in marks.duplicate():
		m["t"] = float(m["t"]) + dt
		var k := float(m["t"]) / float(m["T"])
		(m["node"] as MeshInstance3D).material_override = tele_hot if k > 0.75 else tele_mat
		if String(m["kind"]) != "floor":
			boss.windup(String(m["kind"]), k)
		if k >= 1.0:
			for c in crew:
				if not c["down"] and inside(m, c["pos"]):
					_hurt(c, float(m["dmg"]), {"shards": "falling crystal", "sweep": "a limb sweep", "lance": "a crystal lance", "floor": "the floor gave way"}[m["kind"]])
			Sound.play({"shards": "wc_ring", "sweep": "wc_sweep", "lance": "wc_lance", "floor": "wc_floor"}[m["kind"]], -2.0, randf_range(0.95, 1.05))
			if String(m["kind"]) != "floor":
				boss.strike()
			(m["node"] as Node3D).queue_free()
			marks.erase(m)

## is a point inside an attack's outline? (the drawn shape is the whole truth: no hidden reach)
static func inside(m: Dictionary, p: Vector3) -> bool:
	var sh: Dictionary = m["shape"]
	var at: Vector3 = sh["at"]
	var rel := Vector3(p.x - at.x, 0, p.z - at.z)
	match String(m["kind"]):
		"sweep":
			if rel.length() > float(sh["r"]) or rel.length() < R_BOSS * 0.6:
				return false
			var a := atan2(rel.x, rel.z)
			return absf(wrapf(a - float(sh["dir"]), -PI, PI)) <= float(sh["half"])
		"lance":
			var d := Vector3(sin(float(sh["dir"])), 0, cos(float(sh["dir"])))
			var along := rel.dot(d)
			var side := (rel - d * along).length()
			return along >= 0.0 and along <= float(sh["len"]) and side <= float(sh["w"]) * 0.5
		_:
			return rel.length() <= float(sh["r"])

func _bolt(a: Vector3, b: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var mat := _tele(Color(col, 0.9))
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	im.surface_add_vertex(a)
	im.surface_add_vertex(b)
	im.surface_end()
	mi.mesh = im
	world.add_child(mi)
	bolts.append({"node": mi, "life": 0.12})

func _step_bolts(delta: float) -> void:
	for b in bolts.duplicate():
		b["life"] = float(b["life"]) - delta
		if float(b["life"]) <= 0.0:
			(b["node"] as Node3D).queue_free()
			bolts.erase(b)

# --- endings -----------------------------------------------------------------------------------------

func _carry() -> Dictionary:
	var out := {}
	for c in crew:
		out[String(c["m"]["name"])] = {"hp": maxf(1.0, float(c["m"]["hp"])), "downed": false}
	return out

## back up the lift to the nest: the boss keeps its wounds, the coils stay tuned
func retreat() -> void:
	if over != "":
		return
	_end("retreat")

func _end(how: String) -> void:
	over = how
	if panel:
		_close_panel()
	WarpStation.save_state(GameState.story, st)
	WarpStation.save_keeping_place()
	var text: String = {"retreat": "The squad pulls back up the lift. The warden stays wounded; the coils stay tuned.",
		"vented": "The core vents! The squad is thrown clear and drags itself up the lift. The warden is still wounded.",
		"fallen": "Everyone is down. The suits' emergency winches haul the squad up the lift. The warden is still wounded."}[how]
	_result("PULLED BACK", text, "Up the lift")

func _win() -> void:
	over = "won"
	for m in marks:
		(m["node"] as Node3D).queue_free()
	marks.clear()
	var got: Dictionary = WarpStation.reward(GameState.story, GameState.ship)
	Sound.play("wc_fall", 0.0)
	WarpStation.save_keeping_place()
	boss.visible = false
	_result("THE WARDEN FALLS", "The crystal goes dark and the great gate hums for the first time in two centuries. Sol's road to the stars is open again: jumps from Sol now cost half the fuel. %.0f t of rift crystal in the hold, and 3,000 MU.\n\n%s" % [float(got["crystal_t"]), WarpStation.ARCHIVE], "Back to the surface")

func _result(title: String, text: String, button: String) -> void:
	result_box = PanelContainer.new()
	result_box.add_theme_stylebox_override("panel", UI.screen())
	var v := VBoxContainer.new()
	v.add_child(UI.label(title, UI.GOLD, 13))
	var l := UI.label(text, UI.CREAM, 9)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(420, 0)
	v.add_child(l)
	v.add_child(UI.button(button, _leave, 140))
	result_box.add_child(v)
	result_box.position = Vector2(100, 60)
	result_box.add_to_group("pad_menu")
	add_child(result_box)

func _leave() -> void:
	if over == "won" and GameState.story and not GameState.story.has_clue("sol_gate"):
		GameState.story.add_clue("sol_gate")       # here, not on the card: its bounty toast would sit on the card
	var wc: Dictionary = GameState.ctx.get("warp_core", {})
	if "--warpcoredemo" in OS.get_cmdline_user_args():
		return
	var keep: Dictionary = GameState.ctx.get("ruin_return", {})
	var ruin: Dictionary = (wc.get("ruin", {"world": WarpStation.WORLD, "kind": "federation", "rooms": 10, "theme": "station"}) as Dictionary).duplicate()
	if over == "won" and not keep.is_empty():
		GameState.ctx = {"site": keep.get("site", Vector2.ZERO), "from_ruin": true, "ruin_world": WarpStation.WORLD}
		GameState.goto(String(keep.get("scene", "RoverSurface")))
		return
	ruin["level"] = 2
	ruin["arrive"] = "lift"
	ruin["carry"] = _carry()
	GameState.ctx = {"ruin": ruin}
	if not keep.is_empty():
		GameState.ctx["ruin_return"] = keep
	GameState.goto("RuinExplore")

# --- the picture over the 3D ----------------------------------------------------------------------------

func _draw_hud() -> void:
	var font := get_theme_default_font()
	var ph := WarpStation.phase(st)
	var name_ph: String = ["", "SHELL", "CRACKED", "UNBOUND"][ph]
	hud.draw_rect(Rect2(0, 0, W, 24), Color(0.02, 0.02, 0.05, 0.85))
	hud.draw_string(font, Vector2(8, 11), "THE LATTICE BROOD · %s" % name_ph, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.85, 0.6, 1.0))
	var bar := Rect2(8, 14, 300, 6)
	hud.draw_rect(bar, Color(0, 0, 0, 0.8))
	hud.draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp_shown / WarpStation.HP_MAX, bar.size.y)), Color(0.8, 0.4, 1.0))
	hud.draw_line(Vector2(bar.position.x + bar.size.x * WarpStation.PHASE3_AT, 13), Vector2(bar.position.x + bar.size.x * WarpStation.PHASE3_AT, 21), UI.GOLD, 1.0)
	var coils := "coils: " + " ".join((st["coils"] as Array).map(func(c): return "●" if c else "○"))
	hud.draw_string(font, Vector2(316, 20), coils, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.LOGO)
	if ph == 3 and over == "":
		hud.draw_string(font, Vector2(316, 11), "CORE VENTS IN %d s" % ceili(countdown), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.DANGER)
	# the squad along the bottom
	hud.draw_rect(Rect2(0, H - 44, W, 44), Color(0.02, 0.02, 0.05, 0.85))
	var x := 8.0
	for i in crew.size():
		var c: Dictionary = crew[i]
		var on := i == sel
		hud.draw_string(font, Vector2(x, H - 33), ("▶ " if on else "") + String(c["m"]["name"]), HORIZONTAL_ALIGNMENT_LEFT, 70, 7, UI.GOLD if on else UI.CREAM)
		hud.draw_rect(Rect2(x, H - 29, 64, 4), Color(0, 0, 0, 0.8))
		hud.draw_rect(Rect2(x, H - 29, 64 * clampf(float(c["m"]["hp"]) / 100.0, 0, 1), 4), UI.DANGER if float(c["m"]["hp"]) < 40.0 else UI.LOGO)
		if c["down"]:
			hud.draw_string(font, Vector2(x, H - 18), "DOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.DANGER)
		elif int(c["tune"]) >= 0:
			hud.draw_string(font, Vector2(x, H - 18), "coil %d" % (int(c["tune"]) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.LOGO)
		x += 76.0
	if not log_lines.is_empty():
		hud.draw_string(font, Vector2(8, 34), String(log_lines[-1]), HORIZONTAL_ALIGNMENT_LEFT, W - 16, 8, UI.CREAM)

# --- a recorded demo: -- --warpcoredemo ------------------------------------------------------------------

func _demo(delta: float) -> void:
	demo_t += delta
	# the recorded squad watches the floor like a player: out of every outline before it lands
	for m in marks:
		if float(m["t"]) > float(m["T"]) * 0.5:
			continue
		for i in crew.size():
			var c: Dictionary = crew[i]
			if c["down"] or int(c["tune"]) >= 0 or not inside(m, c["goal"]):
				continue
			var sh: Dictionary = m["shape"]
			var at: Vector3 = sh["at"]
			var rel: Vector3 = (c["pos"] as Vector3) - at
			rel.y = 0
			match String(m["kind"]):
				"sweep":
					c["goal"] = _clamp_floor(at + Vector3(sin(float(sh["dir"]) + PI), 0, cos(float(sh["dir"]) + PI)) * 4.0 + Vector3(randf_range(-1, 1), 0, 0))
				"lance":
					var d := Vector3(sin(float(sh["dir"])), 0, cos(float(sh["dir"])))
					c["goal"] = _clamp_floor((c["pos"] as Vector3) + d.cross(Vector3.UP) * 2.0)
				_:
					c["goal"] = _clamp_floor(at + (rel.normalized() if rel.length() > 0.1 else Vector3(1, 0, 0)) * (float(sh["r"]) + 1.0))
	var steps := [[1.5, func(): send_to_coil(0)], [7.0, func(): if panel: panel.set_value(_right(0))], [8.5, func(): if panel: panel._lock()],
		[10.0, func(): send_to_coil(1)], [16.0, func(): if panel: panel.set_value(_right(1))], [17.5, func(): if panel: panel._lock()],
		[19.0, func(): send_to_coil(2)], [25.0, func(): if panel: panel.set_value(_right(2))], [26.5, func(): if panel: panel._lock()],
		[28.0, func(): sel = -1; move_to(Vector3(0, 0, -5.5))], [40.0, func(): st["hp"] = WarpStation.HP_MAX * 0.34],
		[52.0, func(): sel = -1; move_to(Vector3(-4.5, 0, 4.0))], [64.0, func(): st["hp"] = 0.0]]
	for s in steps:
		if demo_t >= float(s[0]) and demo_t - delta < float(s[0]):
			(s[1] as Callable).call()
	if demo_t > 72.0:
		get_tree().quit()

func _right(k: int) -> float:
	var n: int = WarpStation.COILS[k]
	match tier:
		"support":
			return float(n)
		"stretch":
			return WarpStation.freq(n) / 1000.0
		_:
			return WarpStation.freq(n)
