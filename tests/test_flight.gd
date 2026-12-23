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
		_map(f, g, touch)
		f.queue_free()
		await get_tree().process_frame
	TouchPad.active = false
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
	var push: float = s.CRUISE_THRUST_KN / (s.total_mass_t() + s.cargo_cap_t())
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
