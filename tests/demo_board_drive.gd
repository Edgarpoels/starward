extends Node
## A recorded boarding walked with a (pretend) controller: follow the arrow, meet somebody, change person, press on.
##   godot --path . res://tests/demo_board_drive.tscn -- --boardtest [--contact=raiders] [--touchlook]
var enc: Node
var cc: Node
var t := 0.0
var fight_t := 0.0
var swapped := 0

func _ready() -> void:
	GameState.new_game()
	GameState.testing = true
	GameState.auto_pause = false
	Pad.fake = not "--touchlook" in OS.get_cmdline_user_args()
	GameState.ctx = {"contact": "vaurak_early"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--contact="):
			GameState.ctx = {"contact": a.substr(10)}
	var s = GameState.ship
	for m in s.crew:
		m["state"] = "ok"
	GameState.ship.arm_crew()
	enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await get_tree().process_frame
	await get_tree().process_frame
	enc._go_hostile()
	cc = load("res://src/scenes/Boarding.gd").start(enc, {"side": "attack", "objective": "capture"})
	enc.cc = cc
	cc.offered = true
	cc.rng.seed = 100
	cc._begin()
	if "--touchlook" in OS.get_cmdline_user_args():
		TouchPad.on_scene(enc, "Encounter")

func _press(b: int) -> void:
	cc.drive.button(b, true)
	cc.drive.button(b, false)

func _process(delta: float) -> void:
	t += delta
	if not is_instance_valid(cc) or cc.done != "" or t < 1.5 or cc.drive.who() < 0:
		return
	var d = cc.drive
	var v := Vector2.ZERO
	var near: bool = d.who() >= 0 and d.threat()              # one of ours has met somebody: turn and help
	if near and (d.me().get("contact", []) as Array).is_empty() and int(d.me().get("focus", -1)) < 0 and d.foe_near() >= 0:
		_press(JOY_BUTTON_LEFT_SHOULDER)
	fight_t = fight_t + delta if near else 0.0
	if near and fight_t > 6.0 and swapped == 0:
		swapped = 1
		_press(JOY_BUTTON_DPAD_RIGHT)
	if not near and not d.way.is_empty():
		var u: Dictionary = d.me()
		var to: Vector2 = Vector2(d.way[0]) - Vector2(u["pos"])
		if to.length() < 0.25 and d.way.size() > 1:
			to = Vector2(d.way[1]) - Vector2(u["pos"])
		v = to.normalized().rotated(deg_to_rad(cc.v3.yaw)) * 0.95
	if "--touchlook" in OS.get_cmdline_user_args() and TouchPad.stick_mode != "":
		TouchPad.stick = {"idx": 0, "origin": Vector2(110, 170), "pos": Vector2(110, 170) + v * 30.0, "engaged": true, "t": 1.0, "keys": []}
	Pad.fake_axes[JOY_AXIS_LEFT_X] = v.x
	Pad.fake_axes[JOY_AXIS_LEFT_Y] = v.y
	if int(t * 2.0) != int((t - delta) * 2.0):
		print("%.1f at %s way %s %s contact %s" % [t, d.me().get("tile"), d.way.size(), d.way_what, near])
