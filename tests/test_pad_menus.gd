extends Node
## Every screen with a controller: can the stick and D-pad reach every button (owner, 27 Dec: "no controller support for a
## lot of menus")? Each screen is opened as the game opens it, then every step from every button is tried.
## godot --headless --path . --fixed-fps 30 res://tests/test_pad_menus.tscn -- --boardtest
var bad := 0
var n := 0
var main: Node
func check(what: String, ok: bool, more := "") -> void:
	n += 1
	if not ok:
		bad += 1
	print(("ok    " if ok else "FAIL  ") + what + ("" if ok or more == "" else "  -> " + more))

func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame

func press(b: int) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		ev.pressed = down
		Input.parse_input_event(ev)
		await frames(2)

func _name(c) -> String:
	return ((c as Button).text if c is Button and (c as Button).text != "" else String(c.name)) if c is Node else str(c)

## walk the whole menu by steps; says which buttons no step ever lands on
func reach(what: String, least := 1) -> void:
	await frames(3)
	var m: Node = Pad._stepper()
	if m == null:
		check("%s: the controller has buttons to step through" % what, false, "no menu")
		return
	var who: Array = []
	var spots: Array = Pad._spots(m, who)
	check("%s: %d places to step to" % [what, spots.size()], spots.size() >= least)
	if spots.is_empty():
		return
	Pad.pointer = Vector2(-50, -50)
	Pad.aim = null
	Pad._snap(Vector2.ZERO)
	var key := func(k: int): return who[k] if k < who.size() else spots[k].get_center().round()
	var at := func() -> Variant:
		if Pad.aim != null:
			return Pad.aim
		for k in range(who.size(), spots.size()):
			if (spots[k] as Rect2).get_center().distance_to(Pad.pointer) < 2.0:
				return key.call(k)
		return null
	var seen := {at.call(): true}
	var todo: Array = [at.call()]
	while not todo.is_empty():
		var c = todo.pop_back()
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			Pad.aim = c if c is Node else null
			Pad.pointer = Pad._rect(c).get_center() if c is Node else c
			Pad._snap(d)
			var to = at.call()
			if to != null and not seen.has(to):
				seen[to] = true
				todo.append(to)
	var lost: Array = []
	for k in spots.size():
		if not seen.has(key.call(k)):
			lost.append(_name(key.call(k)))
	check("%s: every one can be reached" % what, lost.is_empty(), "%d of %d never: %s" % [lost.size(), spots.size(), ", ".join(lost.slice(0, 8))])
	Pad.pointer_t = 0.0

func open(scene: String) -> Node:
	GameState.goto(scene)
	await frames(4)
	return main.current

func _ready() -> void:
	get_tree().create_timer(600.0).timeout.connect(func(): get_tree().quit(1))      # (a script error above must not hang the suite)
	main = load("res://src/scenes/Main.tscn").instantiate()
	add_child(main)
	await frames(2)
	Pad.fake = true
	await open("Title")
	await reach("title")
	await open("CrewCreate")
	await reach("your crew", 8)
	GameState.new_game()
	GameState.story.flags["tut"] = 999
	for m in GameState.ship.crew:
		m["state"] = "ok"
	GameState.ship.add_cargo("olivine", 3.0, 0.9)
	var deck = await open("StarportDeck")
	for id in ["ops", "crew", "trade", "foundry", "recruit", "armoury", "airlock", "quarters"]:
		deck._open(id)
		await reach("spaceport " + id)
		deck._close()
	deck.yard_panel_only = true
	deck._open("yard")
	await reach("spaceport yard")
	deck._open_hangar("ship")
	await frames(5)
	await reach("hangar", 4)
	GameState.ship.location = "mars"
	var fl = await open("SpaceFlight")
	await reach("flight", 2)
	fl.ask_where()
	await reach("where to")
	await open("StarMap")
	await reach("star map", 5)
	GameState.ship.location = "mars"
	var orb = await open("OrbitalScan")
	await reach("orbit: scan", 4)
	orb._analyse_mode()
	await reach("orbit: analyse", 4)
	orb._map_mode()
	await reach("orbit: landing map", 28)
	GameState.ctx = {"site": Vector2(0.4, 0.05)}
	var rv = await open("RoverSurface")
	await reach("rover", 2)
	rv._launch_dialog()
	await reach("rover: launch", 2)
	rv.dialog.visible = false
	rv.open_field_guide()
	await reach("field guide")
	main.comms.open()
	await reach("comms")
	main.comms.visible = false
	TelemetryExplain.show_card("gravity", {"body": GameState.galaxy.body("moon")})
	await reach("an explain card")
	await press(JOY_BUTTON_B)
	await frames(3)
	check("B shuts the explain card", not main.card.visible)
	GameState.ship.location = "moon"
	GameState.ctx = {}
	var en = await open("Encounter")
	await reach("a fight: the bar", 2)
	await press(JOY_BUTTON_START)
	check("Start pauses the fight", en.paused)
	await reach("a fight, paused", 3)
	await press(JOY_BUTTON_START)
	check("Start again: on it goes", not en.paused)
	en.outcome = "won"
	en._keys()
	await reach("a fight, over")
	# the door puzzles: every piece
	for kind in ["light", "wheels", "glyphs", "glide", "pour", "crates", "grid"]:
		var pp = load("res://src/scenes/PuzzlePanel.gd").new()
		pp.setup(kind, 1, 42, "forebear", "core")
		add_child(pp)
		await reach("door puzzle " + kind, 6)
		pp.queue_free()
		await frames(2)
	Pad.fake = false
	print("RESULT %d/%d controller menu checks" % [n - bad, n])
	get_tree().quit(1 if bad else 0)
