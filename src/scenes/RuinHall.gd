extends Node3D
## The hall of light in a ruin (rules: src/sim/LightHall.gd): a beam crosses the room, and the squad turns and pushes
## statues that carry mirrors until it wakes every crystal and reaches the eye in the wall. Lives in RuinExplore's 3D
## world and borrows its camera, squad and fog. Tap a statue: a turn mark and arrows appear round it; tap one and the
## nearest of the squad walks over and does it. There is no wrong move and no clock.

const LightHall = preload("res://src/sim/LightHall.gd")
const DoorPuzzles = preload("res://src/sim/DoorPuzzles.gd")
const RuinGen = preload("res://src/sim/RuinGen.gd")
const RuinStone = preload("res://src/render/RuinStone.gd")
const ShapeKit = preload("res://src/render/ShapeKit.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const BEAM_Y := 1.35
const PRIZE_MU := 300.0
const BEAM_C := Color(1.0, 0.9, 0.55)
const GREEN := Color(0.4, 1.0, 0.6)

var rx                              # RuinExplore
var h: Dictionary = {}
var room := ""
var done := false
var nodes: Array = []               # a node for each statue
var moving := {}                    # statue -> {from, to, t}: sliding or turning now
var beam: Node3D
var gems := {}                      # crystal tile -> {node, mat}
var eye_mat: StandardMaterial3D
var sel := -1                       # the statue whose marks are showing
var job := {}                       # {mv, who, t}: someone is on their way to do this
var hints := 0
var mark: Array = []                # the move a hint points at
var box: VBoxContainer
var line: Label
var cut: Array = []                 # steps taken off the walking grid by statues: [a, b]
var told := false
var t := 0.0

func setup(r) -> bool:
	rx = r
	var spec: Dictionary = rx.L.get("hall", {})
	if spec.is_empty():
		return false
	room = spec["room"]
	var no: Dictionary = RuinStone.busy_tiles(rx.L)
	for f in rx.L.get("foes", []):                  # where a guardian first stood does not matter to a statue
		no.erase(Vector2i(f["tile"]))
	no.erase(Vector2i(rx.L["console"][room]))
	for d in rx.L["doors"]:
		no[Vector2i(d[0])] = true
		no[Vector2i(d[1])] = true
	var cells: Array = (rx.L["tiles"][room] as Array).filter(func(c): return rx.L["walk"].has(c))
	h = LightHall.make(cells, rx.L["walk"], no, DoorPuzzles.level_for(rx._tier(), 1), int(spec["seed"]))
	if h.is_empty():
		return false
	done = bool(spec.get("done", false))
	if done:
		h["st"] = h["sol"].duplicate(true)
	_build()
	_ui()
	_block()
	return true

func _at3(c: Vector2i, y := 0.0) -> Vector3:
	return rx.deck.tile3(Vector2(c)) + Vector3(0, y, 0)

func _build() -> void:
	var fb: bool = rx.kind == "forebear"
	var stone := Color(0.62, 0.58, 0.5) if fb else Color(0.42, 0.5, 0.46)
	var trim := Color(0.85, 0.66, 0.34)
	for s in h["st"]:
		var p := ShapeKit.new()
		p.drum(Vector3.ZERO, 0.62, 0.56, 0.18, stone.darkened(0.25), false, Vector3.ZERO, 20)
		p.drum(Vector3(0, 0.18, 0), 0.5, 0.46, 0.12, trim, false, Vector3.ZERO, 20)
		p.drum(Vector3(0, 0.3, -0.32), 0.3, 0.16, 1.35, stone)                    # a robed keeper behind the glass
		p.ball(Vector3(0, 1.86, -0.32), Vector3(0.18, 0.22, 0.18), stone.lightened(0.1))
		p.drum(Vector3(0, 1.75, -0.36), 0.26, 0.05, 0.42, stone.darkened(0.12))
		for sg in [-1.0, 1.0]:
			p.box(Vector3(0.4 * sg, 1.05, -0.17), Vector3(0.12, 0.12, 0.42), stone, false, Vector3(0, -0.5 * sg, 0))
			p.box(Vector3(0.62 * sg, 0.5, 0), Vector3(0.1, 1.62, 0.12), trim)
		p.box(Vector3(0, 0.5, 0), Vector3(1.24, 0.09, 0.12), trim)
		p.box(Vector3(0, 2.05, 0), Vector3(1.34, 0.1, 0.14), trim)
		p.box(Vector3(0, 0.59, 0), Vector3(1.14, 1.46, 0.05), Color(0.62, 0.8, 0.92), true)
		p.box(Vector3(-0.2, 0.75, 0.03), Vector3(0.12, 1.1, 0.01), Color(0.92, 1.0, 1.0), true, Vector3(0, 0, 0.3))
		var mi := MeshInstance3D.new()
		mi.mesh = p.build()
		add_child(mi)
		nodes.append(mi)
	# the lamp in the wall, and the eye
	var lp := ShapeKit.new()
	lp.drum(Vector3(0, BEAM_Y - 0.55, 0), 0.34, 0.34, 0.3, trim, false, Vector3(PI * 0.5, 0, 0), 20)
	lp.ball(Vector3(0, BEAM_Y, -0.12), Vector3(0.24, 0.24, 0.16), BEAM_C, true)
	lp.drum(Vector3.ZERO, 0.22, 0.14, BEAM_Y - 0.3, stone)
	var ln := MeshInstance3D.new()
	ln.mesh = lp.build()
	_against(ln, h["from"], int(h["dir"]), -1.0)
	add_child(ln)
	var ep := ShapeKit.new()
	ep.drum(Vector3.ZERO, 0.24, 0.16, BEAM_Y - 0.4, stone)
	ep.hoop(Vector3(0, BEAM_Y, 0), 0.42, 0.07, trim, false, Vector3(PI * 0.5, 0, 0))
	var en := MeshInstance3D.new()
	en.mesh = ep.build()
	_against(en, h["eye"], int(h["eye_dir"]), 1.0)
	add_child(en)
	var iris := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.64
	iris.mesh = sm
	iris.scale = Vector3(1, 1, 0.35)
	eye_mat = rx._glow(Color(0.25, 0.3, 0.32), 0.3)
	iris.material_override = eye_mat
	iris.position = Vector3(0, BEAM_Y, 0)
	en.add_child(iris)
	for c in h["crystals"]:
		var g := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.0
		pm.bottom_radius = 0.26
		pm.height = 0.55
		pm.radial_segments = 6
		g.mesh = pm
		var m: StandardMaterial3D = rx._glow(Color(0.35, 0.4, 0.6), 0.4)
		g.material_override = m
		var low := MeshInstance3D.new()
		low.mesh = pm
		low.material_override = m
		low.rotation.x = PI
		low.position.y = -0.55
		g.add_child(low)
		g.position = _at3(c, BEAM_Y + 0.27)
		add_child(g)
		gems[c] = {"node": g, "mat": m}
	beam = Node3D.new()
	add_child(beam)
	_place(1.0)
	_light()

## stand something at the edge of a tile, where the beam comes in (side −1) or goes out (+1); its back to the wall
func _against(n: Node3D, c: Vector2i, d: int, side: float) -> void:
	var v := Vector3(LightHall.DIRS[d].x, 0, LightHall.DIRS[d].y) * side
	n.position = _at3(c) + v * 0.82
	n.rotation.y = atan2(v.x, v.z)

func _angle(m: int) -> float:
	return PI * 0.25 if m == 0 else -PI * 0.25

func _place(_k: float) -> void:
	for i in nodes.size():
		var n: Node3D = nodes[i]
		var s: Dictionary = h["st"][i]
		n.position = _at3(s["at"])
		n.rotation.y = _angle(int(s["m"]))
		if moving.has(i):
			var mv: Dictionary = moving[i]
			var f := smoothstep(0.0, 1.0, clampf(float(mv["t"]), 0.0, 1.0))
			n.position = (mv["from"] as Vector3).lerp(n.position, f)
			n.rotation.y = lerp_angle(float(mv["ang"]), n.rotation.y, f)

# --- the beam ---------------------------------------------------------------------------------------------------------

func _light() -> void:
	for c in beam.get_children():
		c.queue_free()
	var skip: int = moving.keys()[0] if not moving.is_empty() else -1
	var tr := LightHall.trace(h, skip)
	var col := GREEN if done else BEAM_C
	var v0 := Vector3(LightHall.DIRS[int(h["dir"])].x, 0, LightHall.DIRS[int(h["dir"])].y)
	var pts: Array = [_at3(h["from"], BEAM_Y) - v0 * 0.8]
	for i in tr["hit"]:
		pts.append(_at3(h["st"][i]["at"], BEAM_Y))
	var d: int = tr["dir"] if int(tr["dir"]) >= 0 else 0
	pts.append(_at3(tr["end"], BEAM_Y) + Vector3(LightHall.DIRS[d].x, 0, LightHall.DIRS[d].y) * 0.85)
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		if a.distance_to(b) < 0.05:
			continue
		for w in [[0.07, 1.0], [0.24, 0.28]]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(w[0], w[0], a.distance_to(b))
			mi.mesh = bm
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(col, w[1])
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = (a + b) * 0.5
			mi.rotation.y = atan2(b.x - a.x, b.z - a.z)
			beam.add_child(mi)
	for c in gems:
		var on: bool = (tr["path"] as Array).has(c)
		var m: StandardMaterial3D = gems[c]["mat"]
		m.albedo_color = Color(0.5, 0.95, 1.0) if on else Color(0.3, 0.34, 0.5)
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 2.4 if on else 0.35
	eye_mat.albedo_color = GREEN if done else Color(0.25, 0.3, 0.32)
	eye_mat.emission = eye_mat.albedo_color
	eye_mat.emission_energy_multiplier = 2.6 if done else 0.3

## statues are solid: take their tiles off the walking grid, unless that would cut somebody or a door off
func _block() -> void:
	var adj: Dictionary = rx.L["adj"]
	for c in cut:
		if not (adj[c[0]] as Array).has(c[1]):
			adj[c[0]].append(c[1])
	cut.clear()
	var must: Array = []
	for d in rx.L["doors"]:
		for e in d:
			if String(rx.L["walk"].get(e, "")) == room:
				must.append(e)
	for p in rx.party + rx.foes:
		if String(rx.L["walk"].get(Vector2i(p["tile"]), "")) == room:
			must.append(Vector2i(p["tile"]))
	for s in h["st"]:
		var c: Vector2i = s["at"]
		if must.has(c):
			continue
		var took: Array = []
		for n in (adj[c] as Array):
			if (adj[n] as Array).has(c):
				adj[n].erase(c)
				took.append([n, c])
		if not must.is_empty():
			var seen := {must[0]: true}                   # still one room without it?
			var q: Array = [must[0]]
			while not q.is_empty():
				for n in adj.get(q.pop_back(), []):
					if not seen.has(n) and String(rx.L["walk"].get(n, "")) == room:
						seen[n] = true
						q.append(n)
			if not must.all(func(m): return seen.has(m)):
				for k in took:
					adj[k[0]].append(k[1])
				continue
		cut.append_array(took)

# --- the crew do the work -------------------------------------------------------------------------------------------------

## send someone: the one you are driving, or whoever is nearest and on their feet
func order(mv: Array) -> void:
	if done or not moving.is_empty():
		return
	var c: Vector2i = h["st"][mv[1]]["at"]
	var to: Vector2i = c + LightHall.DIRS[int(mv[2])] if mv[0] == "push" else c
	var best := -1
	var spot := c
	var bd := 999
	for k in rx.party.size():
		var p: Dictionary = rx.party[k]
		if float(p["m"]["hp"]) <= 0.0 or bool(p["m"].get("downed", false)) or (rx.sel >= 0 and rx.sel != k):
			continue
		for d in LightHall.DIRS:
			var n: Vector2i = c + d
			if not rx.L["walk"].has(n) or LightHall.at(h, n) >= 0 or (n == to and to != c):      # not where it is going
				continue
			var here: bool = Vector2i(p["tile"]) == n
			var w: int = 0 if here else (RuinGen.path(rx.L, p["tile"], n) as Array).size()
			if not here and w == 0:
				continue
			if to != c and n != c * 2 - to:
				w += 100                                  # push from behind; from the side only if there is no way round
			if w < bd:
				bd = w
				best = k
				spot = n
	if best < 0:
		rx._say("Nobody can get to that statue from here.")
		return
	var way: Array = [] if Vector2i(rx.party[best]["tile"]) == spot else RuinGen.path(rx.L, rx.party[best]["tile"], spot)
	rx.party[best]["path"] = way
	job = {"mv": mv, "who": best, "spot": spot, "to": to, "t": 0.0, "max": 8.0 + 3.0 * way.size()}      # about 1.5 s a tile on foot

## the nearest floor to this tile without a statue on it
func free_near(c: Vector2i) -> Vector2i:
	if LightHall.at(h, c) < 0:
		return c
	var best := c
	var bd := INF
	for n in rx.L["tiles"][room]:
		var d := Vector2(n).distance_to(Vector2(c))
		if d < bd and rx.L["walk"].has(n) and LightHall.at(h, n) < 0:
			bd = d
			best = n
	return best

## who is on this tile, or walking on to it: a party member or a foe that is alive ({} for nobody)
func _on(c: Vector2i) -> Dictionary:
	for p in rx.party + rx.foes:
		if float(p["m"]["hp"]) <= 0.0 and not bool(p["m"].get("downed", false)):
			continue
		if Vector2i(p["tile"]) == c or Vector2i(Vector2(p["pos"]).round()) == c or (not (p["path"] as Array).is_empty() and Vector2i(p["path"][0]) == c):
			return p
	return {}

## one of the squad is where the statue has to go: they step out of the way
func _step_aside(p: Dictionary, spot: Vector2i, to: Vector2i) -> void:
	if not (p["path"] as Array).is_empty() or bool(p["m"].get("downed", false)) or not rx.party.any(func(q): return is_same(p, q)):
		return
	var tiles: Array = (rx.L["tiles"][room] as Array).filter(func(c): return c != spot and c != to and rx.L["walk"].has(c) and LightHall.at(h, c) < 0)
	tiles.sort_custom(func(a, b): return Vector2(a).distance_squared_to(Vector2(to)) < Vector2(b).distance_squared_to(Vector2(to)))
	for c in tiles:
		if _on(c).is_empty():
			var way: Array = RuinGen.path(rx.L, p["tile"], c)
			if not way.is_empty():
				p["path"] = way
				return

func act(mv: Array) -> void:
	var i: int = mv[1]
	var was := {"from": (nodes[i] as Node3D).position, "ang": (nodes[i] as Node3D).rotation.y, "t": 0.0}
	if not LightHall.apply(h, mv):
		return
	moving[i] = was
	mark = []
	Sound.play("clang" if mv[0] == "turn" else "zz_bulkhead", -12.0)
	_block()
	_light()

func step(delta: float) -> void:
	t += delta
	var seen := false
	for i in nodes.size():
		(nodes[i] as Node3D).visible = rx.fog.seen.has(h["st"][i]["at"])
		seen = seen or (nodes[i] as Node3D).visible
	beam.visible = seen or rx.fog.seen.has(h["from"])
	for c in gems:
		(gems[c]["node"] as Node3D).visible = rx.fog.seen.has(c)
		(gems[c]["node"] as Node3D).rotation.y += delta
	for i in moving.keys():
		moving[i]["t"] += delta / 0.55
		if float(moving[i]["t"]) >= 1.0:
			moving.erase(i)
			_light()
			if not done and LightHall.solved(h):
				_win()
	_place(1.0)
	if not job.is_empty():
		job["t"] += delta
		var p: Dictionary = rx.party[job["who"]]
		var there: bool = (p["path"] as Array).is_empty() and Vector2i(p["tile"]) == Vector2i(job["spot"])
		var in_way: Dictionary = _on(job["to"]) if there and job["mv"][0] == "push" else {}
		if there and in_way.is_empty():
			var mv: Array = job["mv"]
			job = {}
			var to := Vector2(Vector2i(h["st"][mv[1]]["at"]) - Vector2i(p["tile"]))
			if to != Vector2.ZERO:
				p["m"]["face"] = to.normalized()
			rx.Tactics.push_ev(p["m"], {"ev": "push"})
			act(mv)
		elif float(p["m"]["hp"]) <= 0.0:
			job = {}
		elif float(job["t"]) > float(job["max"]):
			job = {}
			rx._say("Someone is in the way of that statue." if there else "They could not get to that statue. Try again.")
		elif there:
			_step_aside(in_way, job["spot"], job["to"])
	var here: bool = inside() and not done and rx.puzzle_box == null and not rx.map_open and rx.briefed
	box.visible = here
	box.position.x = 16.0 + TouchPad.px(56.0) if TouchPad.active else 8.0      # clear of the TURN buttons on a phone
	if not here:
		sel = -1
	elif not told:
		told = true
		line.text = "HALL OF LIGHT.  Bend the beam %sto the eye in the wall. Tap a statue to turn or push it." % ("through every crystal and " if not gems.is_empty() else "")

## while the squad works in here the camera takes in the whole hall: [middle, zoom], or [] to follow the squad
func view() -> Array:
	if done or not inside():
		return []
	if rx.sel >= 0 and rx.sel < rx.party.size() and String(rx.L["walk"].get(Vector2i(rx.party[rx.sel]["tile"]), "")) != room:
		return []                                     # the one you drive is somewhere else: go with them
	var r: Rect2i = rx.L["rooms"][room]
	var m: Vector3 = (_at3(r.position) + _at3(r.end - Vector2i.ONE)) * 0.5
	return [m + Vector3(1.0, 0, 0.6), clampf(9.6 / maxf(r.size.x * 0.75, r.size.y + 1.0), 1.0, 1.7)]

func inside() -> bool:
	return rx.party.any(func(p): return float(p["m"]["hp"]) > 0.0 and String(rx.L["walk"].get(Vector2i(p["tile"]), "")) == room)

func _win() -> void:
	done = true
	sel = -1
	rx.L["hall"]["done"] = true
	_light()
	Sound.play("confirm", -2.0)
	rx.shake = 0.5
	for p in rx.party:
		if (p["path"] as Array).is_empty() and float(p["m"]["hp"]) > 0.0:
			rx.Tactics.push_ev(p["m"], {"ev": "cheer"})
	GameState.ship.credits += PRIZE_MU
	rx._say("The eye opens! Behind it: %d MU, and more." % int(PRIZE_MU))
	rx._say("Mirrors send light off at the angle it came in. You just steered it across a whole room.")
	rx._found(2 if hints < 3 else 1, 950)
	rx._save_state()

# --- hints ------------------------------------------------------------------------------------------------------------------

func hint() -> void:
	if done or not moving.is_empty():
		return
	hints += 1
	if hints == 1:
		line.text = "Start from the eye and work backwards: where would a mirror have to stand to send light into it?"
		return
	mark = LightHall.next_move(h)
	if mark.is_empty():
		return
	sel = mark[1]
	if hints == 2:
		line.text = "Turn the marked statue." if mark[0] == "turn" else "Push the marked statue along the bright arrow."
	else:
		line.text = "Like this. HINT again for the next move."
		order(mark)

func _ui() -> void:
	box = VBoxContainer.new()
	box.position = Vector2(8, 24)
	box.add_theme_constant_override("separation", 3)
	line = UI.label("", UI.CREAM, 9)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(400, 0)
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	line.add_theme_constant_override("outline_size", 4)
	var hb := UI.button("HINT", hint, 70)
	hb.custom_minimum_size = Vector2(70, 26)
	hb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hb.focus_mode = Control.FOCUS_NONE
	box.add_child(line)
	box.add_child(hb)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.visible = false
	rx.add_child(box)

# --- taps and marks ------------------------------------------------------------------------------------------------------------

func _to_screen(p: Vector3) -> Vector2:
	return Vector2(-999, -999) if rx.cam.is_position_behind(p) else rx.cam.unproject_position(p) / float(rx.SS) + rx.VIEW.position

## the marks round the statue in hand: [where on screen, move]
func marks() -> Array:
	var out: Array = []
	if sel < 0 or done or not moving.is_empty():
		return out
	var c: Vector2i = h["st"][sel]["at"]
	out.append([_to_screen(_at3(c, 1.0)), ["turn", sel]])
	for d in 4:
		if LightHall.can_stand(h, c + LightHall.DIRS[d]):
			out.append([_to_screen(_at3(c, 0.1) + Vector3(LightHall.DIRS[d].x, 0, LightHall.DIRS[d].y) * 1.95), ["push", sel, d]])
	return out

## a tap on the 3D view: true if it was for a statue
func tap(p: Vector2) -> bool:
	if done or not inside():
		return false
	var best := []
	var bd := 17.0
	for m in marks():
		if p.distance_to(m[0]) < bd:
			bd = p.distance_to(m[0])
			best = m[1]
	if not best.is_empty():
		order(best)
		return true
	bd = 22.0
	var hit := -1
	for i in nodes.size():
		var q := _to_screen(_at3(h["st"][i]["at"], 1.1))
		if p.distance_to(q) < bd and rx.fog.seen.has(h["st"][i]["at"]):
			bd = p.distance_to(q)
			hit = i
	if hit >= 0:
		sel = -1 if hit == sel else hit
		Sound.play("click", -8.0)
		return true
	sel = -1
	return false

func draw_over(cv: Control) -> void:
	if done or not box.visible or rx._threat_seen():
		return
	for m in marks():
		var at: Vector2 = m[0]
		var hot: bool = str(m[1]) == str(mark)
		var col := Color(1.0, 0.95, 0.45) if hot else Color(1, 1, 1, 0.9)
		var r := 11.0 + (1.5 * sin(t * 6.0) if hot else 0.0)
		cv.draw_circle(at, r, Color(0.04, 0.06, 0.08, 0.8))
		cv.draw_arc(at, r, 0, TAU, 24, col, 1.5, true)
		if m[1][0] == "turn":
			cv.draw_arc(at, 5.5, -PI * 0.4, PI * 1.2, 18, col, 2.0, true)
			var e := at + Vector2.from_angle(-PI * 0.4) * 5.5
			cv.draw_colored_polygon(PackedVector2Array([e + Vector2(-4, -3), e + Vector2(3.5, 0), e + Vector2(-2, 4)]), col)
		else:
			var v := (at - _to_screen(_at3(h["st"][sel]["at"], 0.1))).normalized()
			var o := v.orthogonal()
			cv.draw_colored_polygon(PackedVector2Array([at + v * 7.0, at - v * 1.0 + o * 6.0, at - v * 1.0 - o * 6.0]), col)
			cv.draw_line(at - v * 6.0, at, col, 3.0, true)
	if sel < 0:                                          # a quiet ring under each statue: these can be moved
		for i in nodes.size():
			if (nodes[i] as Node3D).visible:
				var q := _to_screen(_at3(h["st"][i]["at"], 2.6)) + Vector2(0, 2.0 * sin(t * 3.0 + i))
				cv.draw_colored_polygon(PackedVector2Array([q + Vector2(-4, -5), q + Vector2(4, -5), q + Vector2(0, 1)]), Color(1.0, 0.9, 0.5, 0.75))
