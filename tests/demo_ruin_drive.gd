extends Node
## A ruin walked with a pretend controller, by somebody who just follows the gold arrow. For pictures and clips:
##   godot --path . --write-movie x.avi --fixed-fps 30 --quit-after 600 res://tests/demo_ruin_drive.tscn -- --boardtest
## --world=mars --rooms=12 --ly=0 --shot=<frame> (stop the clip on a frame), --menu (open Start at the end)
var main: Node
var f := 0
func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=")[1]
	return d

func _ready() -> void:
	main = load("res://src/scenes/Main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().current_scene = main if main.get_parent() == get_tree().root else get_tree().current_scene
	GameState.new_game()
	GameState.auto_pause = false
	for m in GameState.ship.crew:
		m["state"] = "ok"
	Pad.fake = true
	GameState.ctx = {"ruin": {"world": _arg("world", "mars"), "kind": _arg("kind", "federation"), "rooms": int(_arg("rooms", "12")), "dist_ly": float(_arg("ly", "0"))},
		"ruin_return": {"scene": "RoverSurface", "world": "mars", "site": Vector2(0.4, 0.5)}}
	GameState.goto("RuinExplore")

func _press(b: int) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		ev.pressed = down
		Input.parse_input_event(ev)

func _process(_d: float) -> void:
	f += 1
	var rx = main.current if main else null
	if rx == null or not is_instance_valid(rx) or rx.name != "RuinExplore":
		return
	if not rx.briefed:
		if f == int(_arg("brief", "60")):
			_press(JOY_BUTTON_DPAD_DOWN)
		if f == int(_arg("brief", "60")) + 30:
			rx.begin()
		return
	if rx.puzzle_box != null:
		rx.RuinRules.open_lock(rx.L, rx.puzzle_lock) if not (rx.puzzle_lock as Dictionary).is_empty() else null
		rx._shut_puzzle()
		return
	var v := Vector2.ZERO
	var u: Dictionary = rx.drive.me()
	if not rx.drive.way.is_empty() and not u.is_empty():
		v = (Vector2(rx.drive.way[mini(1, rx.drive.way.size() - 1)]) - Vector2(u["pos"])).normalized().rotated(deg_to_rad(rx.yaw))
	Pad.fake_axes[JOY_AXIS_LEFT_X] = v.x
	Pad.fake_axes[JOY_AXIS_LEFT_Y] = v.y
	if f % 240 == 200:
		_press(JOY_BUTTON_RIGHT_SHOULDER)
	if "--menu" in OS.get_cmdline_user_args() and f == int(_arg("menuat", "300")):
		_press(JOY_BUTTON_START)
