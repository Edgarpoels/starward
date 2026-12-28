extends Node
## Flying inside a star system (SpaceFlight + MiniMap): no fuel used, the engine always beats the pull,
## every world can be reached, and the mini-map shows where you are.
##   godot --headless --path . res://tests/test_flight.tscn
var passes := 0
var fails := 0
func check(label: String, ok: bool, detail: String = "") -> void:
	if ok: passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _ready() -> void:
	GameState.testing = true
	get_window().size = Vector2i(1280, 720)
	GameState.new_game()
	var s = GameState.ship
	var g = GameState.galaxy
	for touch in [false, true]:
		TouchPad.active = touch
		s.fuel_t = 0.0
		var f = load("res://src/scenes/SpaceFlight.gd").new()
		f.size = Vector2(640, 334)
		add_child(f)
		await get_tree().process_frame
		if not touch:
			_flying(f, s, g)
			_sol_real(f, g)
			_crossing(f, s, g)
			await _going(f, s, g)
		_map(f, g, touch)
		f.queue_free()
		await get_tree().process_frame
	TouchPad.active = false
	await _broke(s)
	_glyphs()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

func _flying(f, s, g) -> void:
	# an empty tank: she still flies
	f.set_process(false)
	f.contacts.clear()
	var v0: Vector2 = f.vel
	var key := InputEventKey.new()
	key.keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	for i in 60:
		f._process(1.0 / 60.0)
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	check("flies with an empty tank", f.thrusting and f.vel.x - v0.x > 1.0, str(f.vel - v0))
	check("flying uses no fuel", s.fuel_t == 0.0)
	# the hardest pull of every world, at its drawn edge, against the push with a full hold and tank
	s.fuel_t = s.fuel_cap_t()
	var push: float = s.cruise_kn() / (s.total_mass_t() + s.cargo_cap_t())
	for id in g.order:
		if id == "sun":
			continue
		var edge: Vector2 = g.map_pos(id) + Vector2.UP * (f.BODY_PX[id] * 0.5 + 2.0)
		var a: float = f.gravity_at(edge)["a"]
		check("%s: a full ship's push is well over the pull" % id, push > a * 1.6, "push %.3f pull %.3f" % [push, a])
		var p: Vector2 = g.map_pos(id)
		check("%s lies inside the map" % id, absf(p.x) < f.EDGE and absf(p.y) < f.EDGE, str(p))
	# a parking orbit stays an orbit: it neither falls in nor drifts off for 20 s
	f.pos = g.map_pos("earth") + Vector2(0, -40)
	f.vel = f.circular_velocity(f.pos)
	var lo := INF
	var hi := 0.0
	for i in 1200:
		f._process(1.0 / 60.0)
		var r: float = f.pos.distance_to(g.map_pos("earth"))
		lo = minf(lo, r)
		hi = maxf(hi, r)
	check("a parking orbit round Earth holds", lo > 34.0 and hi < 46.0, "%.1f..%.1f px" % [lo, hi])

## the destination (owner, 24 Dec): asked for, shown in green, and easier to fly to
func _going(f, s, g) -> void:
	s.cargo = [{"id": "iron_oxide", "tonnes": 2.0, "purity": 0.7}]
	s.active = ["mars_survey"]
	f.pos = g.map_pos("moon") + Vector2(0, -26)
	f.vel = Vector2.ZERO
	f.ask_where()
	await get_tree().process_frame
	var w = f.asking
	check("leaving orbit asks where to", w != null)
	for id in g.order:
		if id == "sun": continue
		var top: String = id if g.body(id)["parent"] == "sun" else g.body(id)["parent"]
		var b: Button = w.find_child("To_" + top, true, false)
		check("%s can be picked" % id, b != null and (id == top or id in w.moons(top)))
	check("jobs are starred: the survey at Mars, the ore for Earth", "mars" in w.jobs() and "earth" in w.jobs(), str(w.jobs()))
	for b in w.find_children("*", "Button", true, false):
		check("%s is on the page and big enough" % b.name, Rect2(62, 12, 516, 306).encloses(Rect2(b.global_position, b.size)), str(b.get_rect()))
	f._process(0.5)
	check("the flight waits", f.vel == Vector2.ZERO)
	w.find_child("To_saturn", true, false).pressed.emit()
	await get_tree().process_frame
	check("a planet with moons shows them", w.find_child("Go_titan", true, false) != null and f.asking == w)
	for b in w.row.get_children():
		check("%s fits" % b.name, Rect2(62, 12, 516, 306).encloses(Rect2(b.global_position, b.size)), str(b.global_position))
	w.find_child("Go_titan", true, false).pressed.emit()
	await get_tree().process_frame
	check("Titan it is", s.dest == "titan" and f.asking == null and "TITAN" in f.dest_btn.text, s.dest)
	# 8 directions on the keys are enough: from every side, hold the nearest key and brake on the cue
	GameState.story.difficulty = "core"
	GameState.flight_mode = "free"
	for k in 9:
		s.dest = "mars"
		var c: Vector2 = g.map_pos("mars")
		var secs := _by_keys(f, c + Vector2.from_angle(0.3 + TAU * k / 9.0) * 900.0, c)
		check("keys only, from side %d: in orbit reach of Mars" % k, secs < 25.0, "%.1f s" % secs)
	# too late on the brake: the engine eases off by itself; at Support it brakes too
	for tier in ["core", "support"]:
		GameState.story.difficulty = tier
		s.dest = "jupiter"
		var j: Vector2 = g.map_pos("jupiter")
		f.pos = j + Vector2(-1500, 0)
		f.vel = Vector2.ZERO
		f.heading = 0.0
		f.aim = {}
		var fastest := 0.0
		for i in 900:
			var left: float = float(f.aim.get("brake", 9.0))
			Input.parse_input_event(_key(KEY_D, tier == "core" or left > 0.3))
			Input.flush_buffered_events()
			f._process(1.0 / 30.0)
			fastest = maxf(fastest, f.vel.length())
			if f.near_id == "jupiter" and (tier == "core" or f.vel.length() < f.ORBIT_SPEED_MAX): break
		Input.parse_input_event(_key(KEY_D, false))
		Input.flush_buffered_events()
		check("%s: the engine stops pushing in time" % tier, fastest < 60.0, "%.0f km/s" % fastest)
		if tier == "support":
			check("Support: the computer brakes for you", f.near_id == "jupiter" and f.vel.length() < f.ORBIT_SPEED_MAX, "%s %.1f" % [f.near_id, f.vel.length()])
	GameState.story.difficulty = "core"
	f.near_id = "jupiter"
	f.vel = Vector2.ZERO
	f._enter()
	check("you are there: no destination left", s.dest == "")
	s.active = []
	s.cargo = []

func _by_keys(f, from: Vector2, to: Vector2) -> float:
	f.inserting = false
	f.pos = from
	f.vel = Vector2.ZERO
	f.heading = (to - from).angle()
	f.aim = {}
	var tm := 0.0
	while tm < 40.0:
		var way: Vector2 = to - f.pos
		var a := snappedf(way.angle(), PI / 4.0)          # the nearest of the 8 key directions
		var braking: bool = float(f.aim.get("brake", 9.0)) <= 0.35 and f.vel.length() > 5.0
		var push: bool = not braking and (f.vel.length() < 5.0 or float(f.aim.get("brake", 9.0)) > 0.8)
		for q in [[KEY_D, cos(a) > 0.3], [KEY_A, cos(a) < -0.3], [KEY_S, sin(a) > 0.3], [KEY_W, sin(a) < -0.3]]:
			Input.parse_input_event(_key(q[0], push and q[1]))
		Input.parse_input_event(_key(KEY_X, braking))
		Input.flush_buffered_events()
		f._process(1.0 / 30.0)
		tm += 1.0 / 30.0
		if f.near_id == "mars" and f.vel.length() < f.ORBIT_SPEED_MAX:
			break
	for q in [KEY_D, KEY_A, KEY_S, KEY_W, KEY_X]:
		Input.parse_input_event(_key(q, false))
	Input.flush_buffered_events()
	return tm

## the owner's rule (24 Dec): 40 s at most from the Sun to the far end, and not much less; flown by the BRAKE cue
func _crossing(f, s, g) -> void:
	var keep: Array = [s.hull_id, s.fuel_t, s.cargo.duplicate(true)]
	for hull in ["scout", "vanguard"]:
		s.hull_id = hull
		s.fuel_t = s.fuel_cap_t()
		for load_t in [0.0, s.cargo_cap_t()]:
			s.cargo = [{"id": "iron", "tonnes": load_t, "purity": 1.0}] if load_t > 0.0 else []
			f.contacts.clear()
			var secs := _fly_to(f, g, g.map_pos("pluto").normalized() * 70.0, "pluto")
			print("  %s, %.0f t aboard: Sun to Pluto in %.1f s" % [hull, load_t, secs])
			check("%s with %.0f t: Sun to Pluto takes 30 to 40 s" % [hull, load_t], secs > 30.0 and secs <= 40.5, "%.1f s" % secs)
	s.hull_id = keep[0]
	s.fuel_t = keep[1]
	s.cargo = keep[2]
	var legs := []
	for hop in [["earth", "moon"], ["earth", "mars"], ["earth", "ceres"], ["mars", "jupiter"], ["jupiter", "saturn"]]:
		var a: Vector2 = g.map_pos(hop[0])
		var b: Vector2 = g.map_pos(hop[1])
		legs.append("%s to %s %.0f px, %.0f s" % [hop[0], hop[1], a.distance_to(b), _fly_to(f, g, a + (b - a).normalized() * (f.BODY_PX[hop[0]] * 0.5 + 16.0), hop[1])])
	print("  ", ", ".join(legs))
	# nothing drags you off your way between the worlds
	for hop in [["earth", "mars"], ["mars", "jupiter"], ["earth", "ceres"]]:
		var half: Vector2 = (g.map_pos(hop[0]) + g.map_pos(hop[1])) * 0.5
		check("half way from %s to %s only the Sun pulls, faintly" % hop, f.gravity_at(half)["id"] == "sun" and float(f.gravity_at(half)["a"]) < 0.02, str(f.gravity_at(half)))
	var suns := ["mercury", "venus", "earth", "mars", "ceres", "jupiter", "saturn", "uranus", "neptune", "pluto"]
	for i in suns.size() - 1:
		var gap: float = g.map_pos(suns[i + 1]).length() - g.map_pos(suns[i]).length()
		check("room between the orbits of %s and %s" % [suns[i], suns[i + 1]], gap > 140.0, "%.0f px" % gap)

## push at a world until the prompt says BRAKE, then brake: how many seconds until you can go into orbit
func _fly_to(f, g, from: Vector2, id: String) -> float:
	f.pos = from
	f.vel = Vector2.ZERO
	f.aim = {}
	var keep: String = GameState.flight_mode
	GameState.flight_mode = "rotate"
	f.heading = (g.map_pos(id) - from).angle()
	var t := 0.0
	var braking := false
	var late := false                   # the first braking is over: only small touches now
	while t < 90.0:
		f.heading = (g.map_pos(id) - f.pos).angle()
		var left: float = float(f.aim["brake"]) if f.aim.get("id", "") == id else 9.0
		braking = left <= (0.6 if braking else 0.35)
		late = late or braking
		Input.parse_input_event(_key(KEY_W, not braking and (not late or f.vel.length() < 5.0)))
		Input.parse_input_event(_key(KEY_X, braking))
		Input.flush_buffered_events()
		f._process(1.0 / 30.0)
		t += 1.0 / 30.0
		if f.near_id == id and f.vel.length() < f.ORBIT_SPEED_MAX:
			break
	Input.parse_input_event(_key(KEY_W, false))
	Input.parse_input_event(_key(KEY_X, false))
	Input.flush_buffered_events()
	GameState.flight_mode = keep
	return t

func _key(k: int, down: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = down
	return e

func _map(f, g, touch: bool) -> void:
	var m = f.minimap
	var tag := "touch" if touch else "pc"
	for big in [false, true]:
		if m.big != big:
			m.toggle()
		check("%s map (big %s) is on the screen" % [tag, big], Rect2(0, 0, 640, 309).encloses(m.get_rect()), str(m.get_rect()))
		for id in g.order:
			check("%s: %s is on the map" % [tag, id], Rect2(Vector2.ZERO, m.size).grow(-3.0).has_point(m.at(g.map_pos(id))), str(m.at(g.map_pos(id))))
	m.toggle()
	f.pos = g.map_pos("mars") + Vector2(30, 0)
	check("it knows the nearest world", m.nearest() == "mars")
	# farther out on the flight map is farther out here, in the same direction
	var a: Vector2 = m.at(g.map_pos("earth")) - m.mid()
	var e: Vector2 = g.map_pos("earth")
	check("up is up: the same side of the Sun", signf(a.x) == signf(e.x) and signf(a.y) == signf(e.y))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	m._gui_input(click)
	check("a tap makes it big", m.big)
	m.toggle()

## far from Sol, in debt, tank empty: no "Buy -25 t", and there is a way home
func _broke(s) -> void:
	var m = load("res://src/scenes/StarMap.gd").new()
	s.star = "alpha_cen"
	s.credits = -640.0
	s.fuel_t = 0.0
	var today: float = GameState.story.day
	GameState.story.day = GameState.galaxy.chart.flare_day("alpha_cen") + 1.0      # flaring: it can't be skimmed for fuel
	add_child(m)
	await get_tree().process_frame
	var words: Array = m.side.find_children("*", "Button", true, false).map(func(b): return b.text)
	check("no minus tonnes of fuel for sale", not words.any(func(w): return "-" in w and "fuel" in w), str(words))
	check("stuck far from home: a tow is offered", m.stranded() and words.any(func(w): return "rescue tow" in w), str(words))
	s.fuel_t = s.fuel_cap_t()
	check("with a full tank nobody is stranded", not m.stranded())
	s.fuel_t = 0.0
	s.credits = 5000.0
	check("with money for fuel nobody is stranded", not m.stranded())
	s.credits = -640.0
	s.rescue_tow()
	GameState.story.day = today
	check("the tow brings you home, on the loan", s.star == "sol" and s.fuel_t >= 5.0 and s.loan > 0.0)
	m.queue_free()
	await get_tree().process_frame

## the web has only our own fonts: a letter none of them has shows as an empty box there
func _glyphs() -> void:
	var fonts: Array = [ThemeDB.fallback_font]
	var th: Theme = load(ProjectSettings.get_setting("gui/theme/custom")) if String(ProjectSettings.get_setting("gui/theme/custom", "")) != "" else null
	if th and th.default_font:
		fonts.append(th.default_font)
	for f in DirAccess.get_files_at("res://assets/fonts"):
		var n := f.trim_suffix(".import")
		if n.get_extension() in ["woff2", "ttf", "otf"]:
			fonts.append(load("res://assets/fonts/" + n))
	var missing := {}
	for dir in ["res://src/scenes/", "res://src/render/", "res://src/sim/", "res://autoload/", "res://data/"]:
		for f in DirAccess.get_files_at(dir):
			if not f.get_extension() in ["gd", "json"]:
				continue
			var quoted := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"")
			for line in FileAccess.get_file_as_string(dir + f).split("\n"):
				if line.strip_edges().begins_with("#"):
					continue
				for q in quoted.search_all(line):
					for ch in q.get_string():
						var u := ch.unicode_at(0)
						if u > 126 and not missing.has(ch) and not fonts.any(func(fo): return fo.has_char(u)):
							missing[ch] = f
	check("every letter in the game is in one of its own fonts", missing.is_empty(), str(missing))

## every world against the real numbers (NASA fact sheets): who it goes round, how far, how heavy, how wide
func _sol_real(f, g) -> void:
	var by := {}
	for bd in JSON.parse_string(FileAccess.get_file_as_string("res://src/data/sol_bodies.json")):
		by[String(bd["id"])] = bd
	# id: [parent, AU from the Sun or 1000 km from its planet, mass kg, radius km]
	var real := {"mercury": ["sun", 0.387, 3.301e23, 2439.7], "venus": ["sun", 0.723, 4.867e24, 6051.8], "earth": ["sun", 1.0, 5.972e24, 6371.0],
		"mars": ["sun", 1.524, 6.417e23, 3389.5], "ceres": ["sun", 2.77, 9.38e20, 473.0], "jupiter": ["sun", 5.2, 1.898e27, 69911.0], "saturn": ["sun", 9.54, 5.683e26, 58232.0],
		"uranus": ["sun", 19.19, 8.681e25, 25362.0], "neptune": ["sun", 30.07, 1.024e26, 24622.0], "pluto": ["sun", 39.48, 1.303e22, 1188.3],
		"moon": ["earth", 384.4, 7.342e22, 1737.4], "phobos": ["mars", 9.38, 1.066e16, 11.3], "deimos": ["mars", 23.46, 1.476e15, 6.2],
		"io": ["jupiter", 421.8, 8.932e22, 1821.6], "europa": ["jupiter", 671.1, 4.8e22, 1560.8], "ganymede": ["jupiter", 1070.4, 1.482e23, 2634.1], "callisto": ["jupiter", 1882.7, 1.076e23, 2410.3],
		"mimas": ["saturn", 185.5, 3.75e19, 198.2], "enceladus": ["saturn", 238.0, 1.08e20, 252.1], "tethys": ["saturn", 294.7, 6.17e20, 531.1], "dione": ["saturn", 377.4, 1.095e21, 561.4],
		"rhea": ["saturn", 527.1, 2.307e21, 763.8], "titan": ["saturn", 1221.9, 1.345e23, 2574.7], "iapetus": ["saturn", 3560.8, 1.806e21, 734.5],
		"miranda": ["uranus", 129.9, 6.4e19, 235.8], "ariel": ["uranus", 190.9, 1.25e21, 578.9], "umbriel": ["uranus", 266.0, 1.28e21, 584.7], "titania": ["uranus", 436.3, 3.4e21, 788.4], "oberon": ["uranus", 583.5, 3.08e21, 761.4],
		"triton": ["neptune", 354.8, 2.139e22, 1353.4], "charon": ["pluto", 19.6, 1.586e21, 606.0]}
	check("the audit covers every world but the Sun", real.size() == by.size() - 1, str(by.keys()))
	for id in real:
		var r: Array = real[id]
		var bd: Dictionary = by[id]
		check("%s goes round %s" % [id, r[0]], bd["parent"] == r[0] and (bd["type"] == "moon") == (r[0] != "sun"))
		check("%s: mass and size are real" % id, absf(float(bd["mass_kg"]) / float(r[2]) - 1.0) < 0.02 and absf(float(bd["radius_m"]) / 1000.0 / float(r[3]) - 1.0) < 0.02)
		check("%s has its true fact" % id, String(bd.get("real", "")) != "" or id in ["sun"])
		if r[0] == "sun":
			check("%s is its real distance from the Sun" % id, absf(float(bd["orbit_au"]) / float(r[1]) - 1.0) < 0.01)
			check("%s: is drawn on its own orbit" % id, absf(g.map_pos(id).length() - g.orbit_px(float(r[1]))) < 9.0)
		else:
			check("%s is as far from the Sun as its planet" % id, is_equal_approx(float(bd["orbit_au"]), float(by[r[0]]["orbit_au"])))
			check("%s stays with its planet on the map" % id, absf(g.map_pos(id).distance_to(g.map_pos(r[0])) - float(bd["moon_px"]) * g.MOON_SPREAD) < 0.5)
			check("%s is drawn clear of its planet" % id, float(bd["moon_px"]) > f.BODY_PX[r[0]] * 0.5 + f.BODY_PX[id] * 0.5)
		for o in real:
			if o == id:
				continue
			var q: Array = real[o]
			if q[0] == r[0] and float(q[1]) > float(r[1]) and r[0] != "sun":
				check("%s is nearer %s than %s" % [id, r[0], o], float(bd["moon_px"]) < float(by[o]["moon_px"]))
			if float(q[3]) > float(r[3]) * 1.02 and id != "saturn" and o != "saturn":
				check("%s is drawn no bigger than %s" % [id, o], f.BODY_PX[id] <= f.BODY_PX[o], "%d %d" % [f.BODY_PX[id], f.BODY_PX[o]])
			check("%s does not sit on %s" % [id, o], g.map_pos(id).distance_to(g.map_pos(o)) > (f.BODY_PX[id] + f.BODY_PX[o]) * 0.5)
	for o in ["earth", "mars", "jupiter"]:
		check("Ceres stands well away from %s" % o, g.map_pos("ceres").distance_to(g.map_pos(o)) > 300.0)
	check("Ceres's salty water is told of Ceres, not Mercury", "Occator" in String(by["ceres"].get("ocean", "")) and not by["mercury"].has("ocean"))
