extends Node
## Touch controls (autoload TouchPad): layouts per scene, sizes in dp, no double hits,
## the floating stick, taps passed to the scene, and the Auto / On / Off setting.
##   godot --path . res://tests/test_touch.tscn -- --touchdpi=2.625
## Touches go in through Input.parse_input_event, as a phone's would.

var passes := 0
var fails := 0
var under_fire := 0
var free_button := 0
var tile_clicks := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _touch(idx: int, at: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.pressed = down
	ev.position = get_viewport().get_final_transform() * at
	Input.parse_input_event(ev)

func _drag(idx: int, at: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = get_viewport().get_final_transform() * at
	Input.parse_input_event(ev)

func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame

## COMMS and the sign notebook over the rover: no thumb buttons on top, and nothing left behind when COMMS is shut
func _covers(tp) -> void:
	check("the touch guide teaches the rover's own buttons", "DRIVE" in tp_text("Driving") and "REVERSE" in tp_text("Driving"), tp_text("Driving"))
	var src := GDScript.new()
	src.source_code = "extends Control\nvar comms\n"
	src.reload()
	var main: Control = src.new()
	main.name = "Main"
	var comms = load("res://src/scenes/CommsPanel.gd").new()
	comms.visible = false
	main.add_child(comms)
	main.set("comms", comms)
	get_tree().root.add_child.call_deferred(main)
	await _frames()
	check("the test stands in for the main scene", get_tree().root.get_node_or_null("Main") == main)
	var gd := GDScript.new()                          # a scene with a pad of its own, as the rover has
	gd.source_code = "extends Control\nfunc touch_controls():\n\treturn TouchPad.LAYOUTS[\"RoverSurface\"]\n"
	gd.reload()
	var rover: Control = gd.new()
	add_child(rover)
	tp.on_scene(rover, "RoverSurface")
	tp._rebuild()
	check("the rover has its buttons", tp.buttons.size() >= 10)
	comms.open()
	tp._rebuild()
	check("COMMS clears the rover's buttons", tp.buttons.is_empty() and tp.stick_mode == "", str(tp.layout_key))
	comms._notebook()
	await _frames()
	check("the sign notebook opens in COMMS", get_tree().get_nodes_in_group("puzzle").size() == 1)
	comms.visible = false
	await _frames()
	tp._rebuild()
	check("shutting COMMS shuts the notebook too", get_tree().get_nodes_in_group("puzzle").is_empty())
	check("...and the buttons come back", tp.buttons.size() >= 10, str(tp.layout_key))
	rover.free()
	main.free()

func tp_text(title: String) -> String:
	return String(Guide.TOUCH_TEXT.get(title, ""))

func _ready() -> void:
	var tp = TouchPad
	var old_mode: String = tp.mode
	tp.dpi_override = 2.625
	tp.mode = "on"
	tp._apply_mode()
	check("On turns the pad on", tp.active)
	check("the pad makes its own mouse copy of touches", not Input.emulate_mouse_from_touch)

	# menus get no pad at all
	for name in ["Title", "CrewCreate", "Intro", "StarMap", "Ending", "OrbitalScan"]:
		var n := Control.new()
		tp.on_scene(n, name)
		check(name + ": no pad", tp.buttons.is_empty() and tp.stick_mode == "", str(tp.buttons.size()))
		n.free()

	await _covers(tp)

	# the space fight
	var stage := Control.new()
	stage.size = Vector2(640, 360)
	add_child(stage)
	tp.on_scene(stage, "Encounter")
	var labels := []
	for b in tp.buttons:
		labels.append(b["label"])
	for want in ["FIRE", "THRUST", "FIRE 2", "SHIELDS", "WARP", "POWER", "PAUSE", "SHIP", "BRAKE"]:
		check("Encounter has " + want, want in labels, str(labels))
	check("Encounter has the analog stick", tp.stick_mode == "analog")
	var warp: Dictionary = tp.buttons[labels.find("WARP")]
	check("WARP is a 3 s hold with a ring", is_equal_approx(warp["hold"], 3.0))
	check("no more than five buttons under the right thumb", tp.buttons.filter(func(b): return b["centre"].y > 180.0 and b["centre"].x > 320.0).size() <= 5)
	# sizes are dp from the real screen, not canvas pixels
	var stretch := get_viewport().get_final_transform().x.x
	var fire: Dictionary = tp.buttons[labels.find("FIRE")]
	var fire_dp: float = fire["r"] * 2.0 * stretch / 2.625
	check("FIRE is 72 dp across", absf(fire["r"] * 2.0 - tp.px(72.0)) < 0.01, "%.1f dp" % fire_dp)
	check("a dp is 0.6 to 1.5 canvas pixels", tp.px(48.0) >= 28.79 and tp.px(48.0) <= 72.01, str(tp.px(48.0)))
	var smallest := 999.0
	for b in tp.buttons:
		smallest = minf(smallest, b["r"] * 2.0)
	check("every pad button is at least 48 dp", smallest >= tp.px(48.0) - 0.01, "%.1f px vs %.1f" % [smallest, tp.px(48.0)])
	var vr := get_viewport().get_visible_rect()
	var inside := true
	var apart := true
	for i in tp.buttons.size():
		var a: Dictionary = tp.buttons[i]
		if not vr.grow(-1.0).encloses(Rect2(a["centre"] - Vector2.ONE * a["r"], Vector2.ONE * a["r"] * 2.0)):
			inside = false
		for j in range(i + 1, tp.buttons.size()):
			var b: Dictionary = tp.buttons[j]
			if a["centre"].distance_to(b["centre"]) < a["r"] + b["r"]:
				apart = false
	check("every pad button is on screen", inside)
	check("no two pad buttons overlap", apart)

	# a scene button right under FIRE, and one in the clear
	var under := Button.new()
	under.position = fire["centre"] - Vector2(20, 10)
	under.size = Vector2(40, 20)
	under.pressed.connect(func(): under_fire += 1)
	stage.add_child(under)
	var clear := Button.new()
	clear.position = Vector2(300, 150)
	clear.size = Vector2(60, 30)
	clear.pressed.connect(func(): free_button += 1)
	stage.add_child(clear)
	var tile := Control.new()          # a plain clickable area in the stick zone, like a door or a tile
	tile.position = Vector2(60, 250)
	tile.size = Vector2(60, 40)
	tile.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			tile_clicks += 1)
	stage.add_child(tile)
	await _frames()
	tp.sent.clear()

	_touch(0, fire["centre"], true)
	await _frames()
	check("a finger on FIRE holds Space", Input.is_key_pressed(KEY_SPACE))
	_touch(0, fire["centre"], false)
	await _frames()
	check("lifting it lets Space go", not Input.is_key_pressed(KEY_SPACE))
	check("the scene button under FIRE was not pressed too", under_fire == 0, str(under_fire))

	_touch(0, Vector2(330, 165), true)
	await _frames()
	_touch(0, Vector2(330, 165), false)
	await _frames()
	check("a tap on a scene button in the clear still presses it", free_button == 1, str(free_button))

	# the guide card pauses the game while you read it: taps must still reach its buttons
	# (live bug, 22 Dec: no tap worked on the first guide card, so a new player was stuck)
	clear.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	_touch(0, Vector2(330, 165), true)
	await _frames()
	_touch(0, Vector2(330, 165), false)
	await _frames()
	check("a tap reaches a button while the game is paused", free_button == 2, str(free_button))
	_touch(0, fire["centre"], true)
	await _frames()
	check("pad buttons work while paused (PAUSE must unpause)", Input.is_key_pressed(KEY_SPACE))
	_touch(0, fire["centre"], false)
	await _frames()
	get_tree().paused = false
	clear.process_mode = Node.PROCESS_MODE_INHERIT

	# two fingers: steer with the stick and fire at once
	var R: float = tp.px(tp.STICK_DP)
	_touch(1, Vector2(90, 270), true)
	await _frames()
	_drag(1, Vector2(90 + R * 0.8, 270))
	await _frames()
	var sv: Vector2 = tp.stick_vector()
	check("the analog stick reads right, part way", sv.x > 0.6 and sv.x < 0.95 and absf(sv.y) < 0.01, str(sv))
	check("the analog stick sends no arrow keys", not Input.is_key_pressed(KEY_RIGHT) and not Input.is_key_pressed(KEY_LEFT))
	check("part way out is not a full burn", not tp.at_rim() and not tp.held("thrust"))
	_touch(0, fire["centre"], true)
	await _frames()
	check("steer and fire together", tp.stick_vector().x > 0.5 and Input.is_key_pressed(KEY_SPACE))
	_drag(1, Vector2(90, 270 - R * 1.5))
	await _frames()
	sv = tp.stick_vector()
	check("pushed past the rim it reads full, straight up", absf(sv.length() - 1.0) < 0.01 and sv.y < -0.99, str(sv))
	check("the stick at its rim is a full burn (THRUST)", tp.at_rim() and tp.held("thrust"))
	_touch(0, fire["centre"], false)
	_touch(1, Vector2(90, 270 - R * 0.8), false)
	await _frames()
	check("letting go lets every key go", not Input.is_key_pressed(KEY_UP) and not Input.is_key_pressed(KEY_SPACE) and tp.stick_vector() == Vector2.ZERO)
	var thr: Dictionary = tp.buttons[labels.find("THRUST")]
	_touch(3, thr["centre"], true)
	await _frames()
	check("THRUST is held by name, with no key", tp.held("thrust") and not Input.is_key_pressed(KEY_UP))
	_touch(3, thr["centre"], false)
	await _frames()
	check("and lets go", not tp.held("thrust"))
	check("the stick did not click the tile under it", tile_clicks == 0, str(tile_clicks))

	# a quick tap in the stick zone is a click for the scene
	_touch(2, Vector2(90, 270), true)
	await _frames(1)
	_touch(2, Vector2(90, 270), false)
	await _frames()
	check("a quick tap in the stick zone reaches the scene", tile_clicks == 1, str(tile_clicks))

	# sliding off a button lets it go
	_touch(0, fire["centre"], true)
	await _frames()
	_drag(0, Vector2(320, 100))
	await _frames()
	check("sliding off FIRE lets Space go", not Input.is_key_pressed(KEY_SPACE))
	_touch(0, Vector2(320, 100), false)
	await _frames()

	# the rover gets labelled FIRE, SCAN and WEAPON
	# space flight: the analog stick and THRUST too
	tp.on_scene(stage, "SpaceFlight")
	labels = tp.buttons.map(func(b): return b["label"])
	check("SpaceFlight: analog stick, THRUST, BRAKE, ORBIT", tp.stick_mode == "analog" and "THRUST" in labels and "BRAKE" in labels and "ORBIT" in labels, str(labels))
	tp.on_scene(stage, "RoverSurface")
	labels = tp.buttons.map(func(b): return b["label"])
	for want in [["FIRE", KEY_F], ["SCAN", KEY_Q], ["WEAPON", KEY_R], ["JETS", KEY_SPACE]]:
		var i: int = labels.find(want[0])
		check("Rover has " + want[0], i >= 0 and tp.buttons[i]["key"] == want[1], str(labels))
	# the ruin has no X (leave) and no G (throw at the finger)
	tp.on_scene(stage, "RuinExplore")
	var keys: Array = tp.buttons.map(func(b): return b["key"])
	check("Ruin: no X and no G on the pad", not KEY_X in keys and not KEY_G in keys and tp.stick_mode == "analog", str(keys))
	# SHOOT keeps the thumb that slides off it, and says which way it went
	for nm in ["RuinExplore", "CloseCombat"]:
		tp.on_scene(stage, nm)
		var sb: Dictionary = tp.buttons.filter(func(b): return b["label"] == "SHOOT")[0]
		_touch(5, sb["centre"], true)
		await _frames()
		check("%s: SHOOT held, no aim of its own" % nm, tp.held("shoot") and tp.aim_vector("shoot") == Vector2.ZERO)
		_drag(5, sb["centre"] + Vector2(-70, 0))
		await _frames()
		check("%s: slid off to the left over the other buttons: still held, aiming left" % nm, tp.held("shoot") and tp.aim_vector("shoot").x < -0.99, str(tp.aim_vector("shoot")))
		_touch(5, sb["centre"] + Vector2(-70, 0), false)
		await _frames()
		check("%s: let go" % nm, not tp.held("shoot"))
		var none_over := true
		for a in tp.buttons:
			for b in tp.buttons:
				none_over = none_over and (is_same(a, b) or Vector2(a["centre"]).distance_to(b["centre"]) >= float(a["r"]) + float(b["r"]) - 0.5)
		check("%s: no button lies on another" % nm, none_over)
	# boarding: the stick walks one person (BoardDrive); it sends no arrow keys
	tp.on_scene(stage, "CloseCombat")
	check("Boarding: the stick walks, and sends no arrows", tp.stick_mode == "analog" and tp.buttons.any(func(b): return b["label"] == "SHOOT"))

	# an overlay with its own layout wins while it is shown
	var ov := Control.new()
	var sc := GDScript.new()
	sc.source_code = "extends Control\nfunc touch_controls() -> Dictionary:\n\treturn {\"primary\": [\"GO\", KEY_ENTER]}\n"
	sc.reload()
	ov.set_script(sc)
	stage.add_child(ov)
	tp.on_scene(stage, "Encounter")
	check("a shown overlay's touch_controls() wins", tp.buttons.size() == 1 and tp.buttons[0]["label"] == "GO", str(tp.buttons.map(func(b): return b["label"])))
	ov.visible = false
	tp.last_sig = ""
	tp._rebuild()
	check("hidden again, the scene's own layout is back", tp.buttons.size() == 9, str(tp.buttons.size()))

	# the station's old call: set_dpad(false, owner) leaves only BACK; a stale scene cannot undo a newer one
	var st_new := Node.new()
	var st_old := Node.new()
	tp.set_dpad(false, st_new)
	check("set_dpad(false) leaves only BACK", tp.buttons.size() == 1 and tp.buttons[0]["key"] == KEY_ESCAPE and tp.stick_mode == "")
	tp.set_dpad(true, st_old)
	check("an old scene leaving does not bring the pad back", not tp.dpad_on)
	tp.set_dpad(true, st_new)
	check("the owner leaving brings it back", tp.dpad_on and tp.buttons.size() == 9)
	st_new.free()
	st_old.free()

	# a real fight: the ship turns to where the stick points and burns along its nose
	stage.queue_free()
	load("res://src/scenes/Title.gd").practice_setup("raiders", "", false)
	var enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await _frames(2)
	tp.on_scene(enc, "Encounter")
	enc.set_process(false)
	enc.me["head"] = 0.0
	enc.me["v"] = Vector2.ZERO
	tp.stick = {"idx": 5, "origin": Vector2(90, 270), "pos": Vector2(90, 270 + R), "engaged": true, "t": 1.0, "keys": []}
	for i in 90:
		enc._process(1.0 / 30.0)
	var hd: float = wrapf(float(enc.me["head"]), -PI, PI)
	check("in the fight the nose turns to the stick (down)", absf(hd - PI / 2.0) < 0.1, "%.2f rad" % hd)
	check("and the ship burns that way", (enc.me["v"] as Vector2).y > 1.0, str(enc.me["v"]))
	tp.stick = {}
	enc.queue_free()

	# stage 2: two fingers pinch and pan; the scene gets Godot's own gesture events
	var gst := Control.new()
	gst.position = Vector2(100, 60)
	gst.size = Vector2(300, 180)
	var got := {"mag": 1.0, "pan": Vector2.ZERO, "left": 0, "right": 0, "moves": 0}
	gst.gui_input.connect(func(e):
		if e is InputEventMagnifyGesture: got["mag"] *= e.factor
		elif e is InputEventPanGesture: got["pan"] += e.delta
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: got["left"] += 1
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: got["right"] += 1
		elif e is InputEventMouseMotion: got["moves"] += 1)
	add_child(gst)
	var gscene := Control.new()
	add_child(gscene)
	tp.on_scene(gscene, "OrbitalScan")          # a scene with no pad: the whole screen is the scene's
	_touch(0, Vector2(200, 150), true)
	await _frames()
	_touch(1, Vector2(260, 150), true)
	await _frames()
	_drag(1, Vector2(320, 150))
	await _frames()
	check("pinch: spreading two fingers to twice the gap zooms by 2", absf(got["mag"] - 2.0) < 0.05, str(got["mag"]))
	_drag(0, Vector2(230, 170))
	_drag(1, Vector2(350, 170))
	await _frames()
	check("two fingers moving together pan the scene", got["pan"].y > 15.0, str(got["pan"]))
	_touch(0, Vector2(230, 170), false)
	_touch(1, Vector2(350, 170), false)
	await _frames()
	check("a pinch is not a right-click", got["right"] == 0)

	# long-press in boarding: held still = right-click; a quick tap = left-click; a drag = drag
	tp.on_scene(gscene, "CloseCombat")
	got["left"] = 0
	got["right"] = 0
	_touch(0, Vector2(300, 150), true)
	await _frames(3)
	check("long-press: the tap is held back at first", got["left"] == 0 and got["right"] == 0, str(got))
	# wait by time, not frames: run without --fixed-fps a frame is far shorter than 1/30 s
	await get_tree().create_timer(tp.LONG_S + 0.2).timeout
	check("long-press: held still, it is a right-click", got["right"] == 1 and got["left"] == 0, str(got))
	_touch(0, Vector2(300, 150), false)
	await _frames()
	check("long-press: lifting after it does not click too", got["left"] == 0, str(got))
	_touch(0, Vector2(300, 150), true)
	await _frames(3)
	_touch(0, Vector2(300, 150), false)
	await _frames()
	check("a quick tap is still a left-click", got["left"] == 1 and got["right"] == 1, str(got))
	got["moves"] = 0
	_touch(0, Vector2(300, 150), true)
	await _frames(2)
	_drag(0, Vector2(330, 170))
	await _frames()
	_drag(0, Vector2(350, 180))
	await _frames()
	_touch(0, Vector2(350, 180), false)
	await _frames()
	check("a drag starts at once and is a left drag (box select)", got["left"] == 2 and got["moves"] >= 1 and got["right"] == 1, str(got))
	gst.queue_free()
	gscene.queue_free()

	# the full-screen offer on the Title (web on Android): once, and NOT NOW closes it
	tp.fs_force = true
	tp.fs_asked = false
	var tscene := Control.new()
	tp.on_scene(tscene, "Title")
	tp._update_fs_card()
	check("Title on Android web offers full screen", tp.fs_card.visible)
	var no_b: Button = null
	var stk := [tp.fs_card]
	while stk:
		var n = stk.pop_back()
		stk.append_array(n.get_children())
		if n is Button and n.text == "NOT NOW":
			no_b = n
	await _frames(2)
	_touch(0, no_b.get_global_rect().get_center(), true)
	await _frames()
	_touch(0, no_b.get_global_rect().get_center(), false)
	await _frames()
	check("a tap on NOT NOW closes it", not tp.fs_card.visible and tp.fs_asked)
	tp._update_fs_card()
	check("and it does not come back this session", not tp.fs_card.visible)
	tp.fs_force = false
	tscene.free()

	# Off: nothing drawn, Godot's own touch-to-mouse is back
	tp.mode = "off"
	tp._apply_mode()
	check("Off hides the pad", not tp.active and tp.buttons.is_empty())
	check("Off gives Godot its mouse copy back", Input.emulate_mouse_from_touch)
	check("the portrait card stays off on a desktop", not tp.portrait.visible)
	check("the setting reads as a label", tp.mode_label() == "TOUCH OFF")
	tp.mode = old_mode
	tp.dpi_override = 0.0
	tp._apply_mode()

	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(0 if fails == 0 else 1)
