extends Control
## The Personnel office in 3D: a small room from the STATION env kit (painted floor, walls, trim),
## lamps, and a line-up of crew figures (Fighter3D with the textured crew GLBs). Shared by
## CrewCreate (your captain and five officers, the picked one steps onto a lit spot and turns to you)
## and Recruit (applicants behind a counter; one you hire walks out through the door).
## Nothing untextured: the room is kit pieces, the people are the crew models, light does the rest.
##
##   var room := CrewRoom3D.new(); add_child(room); room.setup(Rect2(...), "create")
##   room.set_people([{race, sex, role, name, portrait, model?}, ...]); room.pick(i)
##   room.figure_at(canvas_point) -> index or -1;  room.hire_walk(i)  (recruit)

const EnvKit = preload("res://src/render/EnvKit.gd")
const F3 = preload("res://src/render/Fighter3D.gd")
const Fig3D = preload("res://src/render/Fig3D.gd")
const STYLE := "starport"
const MANNEQUIN := "res://assets/models/base/mannequin.glb"
const ROOM_W := 4                     # tiles (2 m each)
const ROOM_D := 3
const LINE_Z := 3.4                   # m: where the line-up stands
const PICK_STEP := 0.9                # m: how far the picked one steps forward
const DOOR_TILE := Vector2i(3, 0)     # the way out, in the back wall

var mode := "create"
var room_d := ROOM_D
var room_w := ROOM_W                  # tiles; Recruit's office is wider (a counter across a long room)
var door_tile := DOOR_TILE
var xs: Array = []                    # Recruit: each figure's x, set so they stand over their cards
var rect := Rect2()
var vp: SubViewport
var view: TextureRect
var world: Node3D
var cam: Camera3D
var info := {}
var figs: Array = []                  # {fig, key, home: Vector3, at: Vector3, leaving: bool, gone: bool}
var picked := -1
var spot: SpotLight3D
var spot_k := 0.0
var t := 0.0

func setup(r: Rect2, m: String = "create") -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # a tutorial card pauses the game: the front wall must still sink
	rect = r
	mode = m
	if mode == "recruit":
		room_w = 15                               # wider than the band shows (about 28 m), so no edge is seen
		room_d = 6                                # deep enough that the front wall falls below the view
		door_tile = Vector2i(11, 0)               # off to one side: the hire's walk to it is easy to see
	position = r.position
	size = r.size
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.size = Vector2i(int(r.size.x * 2.0), int(r.size.y * 2.0))
	vp.msaa_3d = Viewport.MSAA_2X
	vp.own_world_3d = true
	add_child(vp)
	view = TextureRect.new()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE      # first: the 2× texture must not set the size
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture = vp.get_texture()
	view.size = r.size
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	world = Node3D.new()
	vp.add_child(world)
	_environment()
	_room()
	cam = Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	_place_cam()

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(80, 90, 115)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_hdr_threshold = 1.1
	we.environment = env
	world.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(0.75, 0.82, 1.0)
	key.light_energy = 0.35
	key.rotation = Vector3(deg_to_rad(-60.0), deg_to_rad(20.0), 0.0)
	world.add_child(key)

## the office: a 12 m × 6 m room of kit pieces, a door out in the back wall, lamps on the walls;
## for recruiting, a counter (the kit's low sill walls) across the room in front of the applicants
func _room() -> void:
	var walk := {}
	for x in room_w:
		for y in room_d:
			walk[Vector2i(x, y)] = "OFFICE"
	walk[door_tile + Vector2i(0, -1)] = "HALL"              # a step of corridor beyond the door
	info = EnvKit.build_grid(world, STYLE, walk, [[door_tile, door_tile + Vector2i(0, -1)]], {"seed": 7, "broken": 0.0, "dress": false})
	# warm light from the ceiling: lights only (the kit's lamp housing is a flat-colour model)
	for k in [1.0, room_w - 1.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.82, 0.6)
		l.light_energy = 2.2
		l.omni_range = 9.0
		l.position = Vector3(k * EnvKit.TILE, 2.3, 1.6)
		world.add_child(l)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.8, 0.88, 1.0)
	fill.light_energy = 1.2
	fill.omni_range = 14.0
	fill.position = Vector3(room_w * EnvKit.TILE * 0.5, 2.4, LINE_Z + 2.0)
	world.add_child(fill)
	if mode == "recruit":
		for x in room_w:                                  # the counter: sill pieces in front of the applicants
			EnvKit.put(world, STYLE, "wall_sill", Transform3D(Basis(), Vector3((x + 0.5) * EnvKit.TILE, 0.0, LINE_Z + 0.9)))
	# a warm spot that follows whoever is picked: a pool of light on the painted floor, no extra model
	spot = SpotLight3D.new()
	spot.light_color = Color(1.0, 0.95, 0.85)     # near white: the spot must not recolour a race
	spot.light_energy = 0.0
	spot.spot_range = 7.0
	spot.spot_angle = 22.0
	spot.spot_attenuation = 0.6
	spot.shadow_enabled = false
	spot.rotation = Vector3(-PI * 0.5, 0, 0)
	world.add_child(spot)

func _place_cam() -> void:
	var cx := room_w * EnvKit.TILE * 0.5
	if mode == "recruit":
		# a long, low band over the cards: an orthographic view, so each figure stands over its card
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 2.2
		cam.position = Vector3(cx, 5.6, LINE_Z + 11.0)
		cam.look_at(Vector3(cx, 1.0, LINE_Z), Vector3.UP)
		return
	cam.position = Vector3(cx, 4.4, LINE_Z + 7.4)
	cam.look_at(Vector3(cx, 0.85, LINE_Z + 0.4), Vector3.UP)

## Recruit: the room x that shows at a canvas x (orthographic, so it is a straight scale)
func x_at_canvas(cx: float) -> float:
	var mid := rect.position.x + rect.size.x * 0.5
	return room_w * EnvKit.TILE * 0.5 + (cx - mid) * cam.size / rect.size.y

func _x_of(i: int, n: int) -> float:
	if i < xs.size():
		return float(xs[i])
	var w := room_w * EnvKit.TILE
	var gap := minf(0.95, (w - 1.6) / maxf(1.0, n - 1.0))
	return w * 0.5 + (i - (n - 1) * 0.5) * gap

static func key_for(p: Dictionary) -> String:
	var m := p.duplicate()
	if String(m.get("role", "")).to_lower() == "captain":
		m["role"] = "captain"
		if String(m.get("race", "terran")) in ["terran", "human", "sol"] and not m.has("model"):
			m["model"] = "captain"
	return Fig3D.model_key(m)

const ENEMY_DIR := "res://assets/models/enemy/%s.glb"
## the GLB for a person, always of their own race: their own model (race, sex, post colour), else the
## same race in another sex, else that race's soldier models; a human model only for humans
static func model_path(p: Dictionary) -> String:
	var race := String(p.get("race", "terran"))
	var human := race in ["terran", "human", "sol"]
	var key := key_for(p)
	if key != "" and (key.begins_with(race) or (human and (key.begins_with("human") or key == "captain"))):
		return Fig3D.CREW_DIR % key
	var tries: Array = []
	if human:
		for sx in ["x", "f", "m"]:
			tries.append(Fig3D.CREW_DIR % ("human_alba_" + sx))
		tries.append(Fig3D.CREW_DIR % "captain")
		race = "human"
	else:
		var own := String(p.get("sex", "x"))
		for sx in [own, "x", "f", "m"]:
			tries.append(Fig3D.CREW_DIR % (race + "_" + sx))
	for v in ["", "_scout", "_heavy"]:
		tries.append(ENEMY_DIR % (race + v))
	tries.append(ENEMY_DIR % ("captain_" + race))
	for t in tries:
		if ResourceLoader.exists(t):
			return t
	return MANNEQUIN

## the line-up: one figure per entry; a figure is rebuilt only when its model changes (race, sex, post)
func set_people(people: Array) -> void:
	while figs.size() > people.size():
		var f: Dictionary = figs.pop_back()
		(f["fig"] as Node3D).queue_free()
	for i in people.size():
		var p: Dictionary = people[i]
		var path: String = model_path(p)
		var home := Vector3(_x_of(i, people.size()), 0.0, LINE_Z - (0.0 if mode == "create" else 0.3))
		if i < figs.size() and String(figs[i]["key"]) == path:
			figs[i]["home"] = home
			continue
		var f = F3.new()
		f.manual = true
		f.model_path = path if ResourceLoader.exists(path) else MANNEQUIN
		f.position = home
		world.add_child(f)
		f.set("heading", 0.0)                          # facing the camera (+Z)
		var e := {"fig": f, "key": path, "home": home, "at": home, "leaving": false, "gone": false, "swap_t": 0.0}
		if i < figs.size():
			e["at"] = (figs[i]["fig"] as Node3D).position
			f.position = e["at"]
			(figs[i]["fig"] as Node3D).queue_free()
			figs[i] = e
			e["swap_t"] = 0.35                        # a new look: a little hop of attention
			f.call("play", "guard")
		else:
			figs.append(e)

## the picked one steps forward onto the warm spot and turns three-quarters to you
func pick(i: int) -> void:
	if i == picked:
		return
	picked = i
	spot_k = 0.0
	if i >= 0 and i < figs.size():
		var f = figs[i]["fig"]
		if f.has_method("play"):
			f.call("play", "guard")

## which figure is under a point (in this control's parent's canvas), -1 for none
func figure_at(p: Vector2) -> int:
	var best := -1
	var bd := 1e9
	var sc := rect.size / Vector2(vp.size)
	for i in figs.size():
		if figs[i]["gone"]:
			continue
		var fp: Vector3 = (figs[i]["fig"] as Node3D).position
		var head := cam.unproject_position(fp + Vector3(0, 1.75, 0)) * sc + rect.position
		var foot := cam.unproject_position(fp) * sc + rect.position
		var box := Rect2(Vector2(head.x - (foot.y - head.y) * 0.22, head.y), Vector2((foot.y - head.y) * 0.44, foot.y - head.y))
		if box.has_point(p):
			var d := absf(p.x - box.get_center().x)
			if d < bd:
				bd = d
				best = i
	return best

## the canvas point over a figure's head (for name tags)
func head_point(i: int) -> Vector2:
	if i < 0 or i >= figs.size():
		return Vector2(-100, -100)
	var fp: Vector3 = (figs[i]["fig"] as Node3D).position
	return cam.unproject_position(fp + Vector3(0, 1.95, 0)) * (rect.size / Vector2(vp.size)) + rect.position

## recruiting: the hired one walks round the counter's gap and out through the door
func hire_walk(i: int) -> void:
	if i >= 0 and i < figs.size():
		figs[i]["leaving"] = true
		var fx: float = (figs[i]["fig"] as Node3D).position.x
		var dx := (door_tile.x + 0.5) * EnvKit.TILE
		figs[i]["path"] = [Vector3(fx, 0, 1.0), Vector3(dx, 0, 1.0), Vector3(dx, 0, -1.5)]

func walking_out() -> bool:
	for f in figs:
		if f["leaving"] and not f["gone"]:
			return true
	return false

func _process(delta: float) -> void:
	if world == null:
		return
	t += delta
	var cp := cam.global_position
	for i in figs.size():
		var e: Dictionary = figs[i]
		var f = e["fig"]
		if e["gone"]:
			continue
		var want: Vector3 = e["home"]
		var face := cp
		if e["leaving"]:
			var path: Array = e["path"]
			want = path[0]
			face = want
			if (f.position as Vector3).distance_to(want) < 0.15:
				path.pop_front()
				if path.is_empty():
					e["gone"] = true
					f.visible = false
					continue
				want = path[0]
		elif i == picked:
			want = e["home"] + Vector3(0, 0, PICK_STEP)
			face = cp + Vector3(-3.0 if want.x > cp.x else 3.0, 0, 0)    # three-quarters to the camera
		var to: Vector3 = want - (f.position as Vector3)
		to.y = 0.0
		var sp := 0.0
		if to.length() > 0.04:
			sp = minf(1.4, to.length() * 3.0)
			f.position += to.normalized() * minf(to.length(), sp * delta)
			face = f.position + to
		f.set("heading", atan2((face - f.position).x, (face - f.position).z))
		f.call("set_ground_speed", sp)
		f.call("step", delta)
	if picked >= 0 and picked < figs.size():
		spot_k = minf(1.0, spot_k + delta * 2.0)
		var pp: Vector3 = figs[picked]["home"] + Vector3(0, 0, PICK_STEP)
		spot.position = pp + Vector3(0, 4.2, 0)
		spot.light_energy = 7.0 * spot_k
	else:
		spot.light_energy = 0.0
	if not info.is_empty():
		EnvKit.cutaway(info, Vector3(room_w, 1.0, LINE_Z), cp, delta)     # the front wall sinks so the room shows
