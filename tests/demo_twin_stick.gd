extends Node
## A ruin played with a pretend controller by somebody of middling skill: follows the gold arrow, aims at the nearest enemy,
## side-steps, rolls now and then, uses a medkit when low. For clips, and (--probe=N, headless) to count how a fight goes.
##   godot --path . --write-movie x.avi --fixed-fps 30 --quit-after 900 res://tests/demo_twin_stick.tscn -- --boardtest --world=mars
var rx
var f := 0
var runs: Array = []
var fought := 0
func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=")[1]
	return d

func _open(k: int) -> void:
	if rx:
		rx.queue_free()
		rx = null
		await get_tree().process_frame
		await get_tree().process_frame
	GameState.new_game()
	GameState.testing = false
	GameState.auto_pause = false
	GameState.story.difficulty = _arg("tier", "core")
	for m in GameState.ship.crew:
		m["state"] = "ok"
	GameState.ctx = {"ruin": {"world": _arg("world", "mars") + ("" if k == 0 else str(k)), "kind": _arg("kind", "federation"), "rooms": int(_arg("rooms", "9")), "dist_ly": float(_arg("ly", "0"))},
		"ruin_return": {"scene": "RoverSurface", "world": "mars", "site": Vector2(0.4, 0.5)}}
	var r = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(r)
	await get_tree().process_frame
	f = 0
	fought = 0
	r.begin()
	rx = r

func _ready() -> void:
	Pad.fake = true
	seed(4)
	await _open(int(_arg("from", "0")))

func _press(b: int) -> void:
	rx.drive.button(b, true)
	rx.drive.button(b, false)

func _process(delta: float) -> void:
	if rx == null:
		return
	f += 1
	var probe := int(_arg("probe", "0"))
	if probe > 0 and (rx.leaving or f > 60 * 150 or not rx.foes.any(func(q): return float(q["m"]["hp"]) > 0.0)):
		var left := 0.0
		for p in rx.party:
			left += maxf(0.0, float(p["m"]["hp"])) / rx.party.size()
		print("RUN %d: %d of %d up, health %d, enemies %d of %d down, fought %d s, %d s, kits %d" % [runs.size(), rx.party_up(), rx.party.size(), left, rx.foes_beaten, rx.foes.size(), fought / 60, f / 60, int(GameState.ship.kit["medkit"])])
		runs.append(rx.party_up())
		if runs.size() >= probe:
			print("RESULT %d/%d runs with somebody standing" % [runs.filter(func(x): return x > 0).size(), probe])
			get_tree().quit()
			rx = null
			return
		_open(runs.size() + int(_arg("from", "0")))
		rx = null
		return
	if rx.puzzle_box != null:
		if not (rx.puzzle_lock as Dictionary).is_empty():
			rx.RuinRules.open_lock(rx.L, rx.puzzle_lock)
		rx._shut_puzzle()
		return
	var d = rx.drive
	var u: Dictionary = d.me()
	var l := Vector2.ZERO
	var r := Vector2.ZERO
	var foe: Dictionary = d.nearest_foe()
	if not foe.is_empty() and not u.is_empty():
		fought += 1
		var to: Vector2 = Vector2(foe["pos"]) - Vector2(u["pos"])
		if not "--idle" in OS.get_cmdline_user_args():
			r = to.normalized().rotated(sin(f * 0.13) * 0.12)                  # a hand that is not quite steady
			var side := to.normalized().orthogonal() * (1.0 if (f / 70) % 2 == 0 else -1.0)
			l = (side + to.normalized() * clampf((to.length() - 3.0) * 0.5, -1.0, 1.0)).limit_length(0.8)
			if to.length() < 1.5 and f % 45 == 0:
				_press(JOY_BUTTON_LEFT_SHOULDER)
			if f % 200 == 0:
				_press(JOY_BUTTON_X)
			if float(u["m"]["hp"]) < 45.0 and f % 60 == 0:
				_press(JOY_BUTTON_B)
	elif not d.way.is_empty() and not u.is_empty():
		l = (Vector2(d.way[mini(1, d.way.size() - 1)]) - Vector2(u["pos"])).normalized()
	l = l.rotated(deg_to_rad(d._yaw()))
	r = r.rotated(deg_to_rad(d._yaw()))
	Pad.fake_axes[JOY_AXIS_LEFT_X] = l.x
	Pad.fake_axes[JOY_AXIS_LEFT_Y] = l.y
	Pad.fake_axes[JOY_AXIS_RIGHT_X] = r.x
	Pad.fake_axes[JOY_AXIS_RIGHT_Y] = r.y
	d.swallowed[JOY_BUTTON_RIGHT_SHOULDER] = r != Vector2.ZERO
