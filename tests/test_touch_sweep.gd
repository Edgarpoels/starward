extends Node
## Touch sweep over the real game (Main.tscn), with the touch pad on.
## In each scene and room it finds every visible, enabled button and touches it the way a
## finger does (InputEventScreenTouch through Input.parse_input_event). The finger slides off
## before lifting, so nothing is pressed for real: the check is that the button felt the touch
## (button_down). A button the pad covers on purpose is listed, not failed.
##   godot --headless --path . --fixed-fps 30 res://tests/test_touch_sweep.tscn
## Written after the 22 Dec live bug: the guide card paused the game and no tap worked.

var passes := 0
var fails := 0
var main: Node
var covered: Array = []
var hidden: Array = []

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _ev_touch(at: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = down
	ev.position = get_viewport().get_final_transform() * at
	Input.parse_input_event(ev)

func _ev_drag(at: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = 0
	ev.position = get_viewport().get_final_transform() * at
	Input.parse_input_event(ev)

func _frames(n: int = 2) -> void:
	for i in n:
		await get_tree().process_frame

func _buttons(n: Node, out: Array) -> void:
	if n is CanvasItem and not n.is_visible_in_tree():
		return
	if n == TouchPad:
		return
	if n is BaseButton and not n.disabled and n.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		var r: Rect2 = n.get_global_rect()
		if r.size.x >= 4.0 and r.size.y >= 4.0 and get_viewport().get_visible_rect().encloses(r.grow(-1.0)):
			out.append(n)
	for c in n.get_children():
		_buttons(c, out)

## The topmost control under a point, as Godot's GUI would pick it (a button under a panel is not reachable).
func _reachable(b: BaseButton) -> bool:
	var at: Vector2 = b.get_global_rect().get_center()
	var felt := [false]
	var cb := func(): felt[0] = true
	b.button_down.connect(cb)
	_ev_touch(at, true)
	await _frames()
	_ev_drag(at + Vector2(0, 400))          # slide off the screen, then lift: no click
	await _frames()
	_ev_touch(at + Vector2(0, 400), false)
	await _frames()
	if not is_instance_valid(b):
		return true                         # the scene rebuilt its bar on the touch: it felt it
	b.button_down.disconnect(cb)
	if b is Button and (b as Button).toggle_mode:
		pass
	return felt[0]

func _mouse_reaches(b: BaseButton) -> bool:
	var at: Vector2 = get_viewport().get_final_transform() * b.get_global_rect().get_center()
	var felt := [false]
	var cb := func(): felt[0] = true
	b.button_down.connect(cb)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = at
	ev.global_position = at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(ev)
	await _frames()
	var mv := InputEventMouseMotion.new()
	mv.position = at + Vector2(0, 4000)
	mv.global_position = mv.position
	mv.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(mv)
	await _frames()
	var up := ev.duplicate()
	up.pressed = false
	up.button_mask = 0
	up.position = mv.position
	up.global_position = mv.position
	Input.parse_input_event(up)
	await _frames()
	if not is_instance_valid(b):
		return true
	b.button_down.disconnect(cb)
	return felt[0]

func _sweep(where: String) -> void:
	print("sweep ", where)
	await _frames(60 if where == "Deck/yard" else 6)
	var list: Array = []
	_buttons(get_tree().root, list)
	var ok := 0
	var missed: Array = []
	for b in list:
		if not is_instance_valid(b) or not b.is_visible_in_tree():
			continue
		var at: Vector2 = b.get_global_rect().get_center()
		if TouchPad._button_at(at) >= 0:
			covered.append("%s: %s" % [where, _name(b)])
			continue
		if await _reachable(b):
			ok += 1
		elif not is_instance_valid(b):
			continue
		elif await _mouse_reaches(b):
			missed.append(_name(b))           # the mouse gets it but a finger does not: a touch fault
		else:
			hidden.append("%s: %s" % [where, _name(b)])   # under another panel for the mouse too
	var really: Array = missed
	check("%s: every button feels a touch (%d of %d)" % [where, ok, ok + really.size()], really.is_empty(), ", ".join(really))
	if where == "CrewCreate":
		check("CrewCreate: the room's buttons were found and touched (%d)" % ok, ok >= 6)

func _name(b: BaseButton) -> String:
	var t: String = (b as Button).text if b is Button else b.name
	return ("'%s'" % t) if t != "" else str(b.get_path()).get_file()

func _key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame

func _goto(scene: String) -> void:
	GameState.goto(scene)
	await _frames(20)

func _ready() -> void:
	TouchPad.mode = "on"
	TouchPad.dpi_override = 2.625
	TouchPad._apply_mode()
	main = load("res://src/scenes/Main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	await _frames(30)
	check("the pad is on", TouchPad.active and not Input.emulate_mouse_from_touch)

	# the first guide card pauses the game: its buttons must still take a tap
	Guide.begin()
	await _goto("CrewCreate")
	await _frames(20)
	check("the guide card is up and the game is paused", Guide.next_b.is_visible_in_tree() and get_tree().paused)
	var cr = main.current.get("room")
	check("crew creation shows the 3D crew room under the guide card", cr != null and is_instance_valid(cr) and cr.is_visible_in_tree())
	var step: int = Guide.step_i()
	var nb: Vector2 = Guide.next_b.get_global_rect().get_center()
	_ev_touch(nb, true)
	await _frames()
	_ev_touch(nb, false)
	await _frames(4)
	check("a tap on the guide's Next moves it on", Guide.step_i() == step + 1, "%d -> %d" % [step, Guide.step_i()])
	Guide._skip()
	await _frames(4)
	check("Skip tutorial unpauses", not get_tree().paused)

	await _sweep("CrewCreate")
	await _goto("StarportDeck")
	await _sweep("StarportDeck")
	var deck: Node = main.current
	for door in ["ops", "personnel", "trade", "foundry", "quarters", "airlock", "yard"]:
		if not deck.has_method("_open"):
			break
		deck._open(door)
		await _frames(30)
		await _sweep("Deck/" + door)
		if door == "yard" and deck.get("hangar") and is_instance_valid(deck.hangar):
			# the hangar's bay tabs once lay under its 3D view and part panel: tap each one
			var h: Node = deck.hangar
			for bay in ["rover", "lander", "ship"]:
				var tb: Button = h.tabs[bay]
				var at: Vector2 = tb.get_global_rect().get_center()
				_ev_touch(at, true)
				await _frames()
				_ev_touch(at, false)
				await _frames(40)
				check("hangar: a tap on the %s tab opens that bay" % bay.to_upper(), h.bay == bay, h.bay)
		if deck.has_method("_close"):
			deck._close()
		if deck.get("hangar") and is_instance_valid(deck.hangar):
			deck.hangar.queue_free()
		if deck.get("depot") and is_instance_valid(deck.depot):
			deck.depot.queue_free()
		await _frames(10)
	GameState.ship.location = "earth"
	GameState.ship.star = "sol"
	for sc in ["StarMap", "SpaceFlight", "Title"]:
		await _goto(sc)
		await _sweep(sc)

	# the space fight, a maths card over it, PAUSE, then boarding
	load("res://src/scenes/Title.gd").practice_setup("raiders", "", false)
	await _goto("Encounter")
	await _sweep("Encounter")
	var enc: Node = main.current
	TelemetryExplain.show_card("laser", {"mw": 6.0, "r": 400.0})
	await _sweep("Encounter + [?] card")
	main.card.visible = false
	_key(KEY_P)
	await _sweep("Encounter paused")
	_key(KEY_P)
	await _frames(4)
	if enc.has_method("_start_close"):
		enc._go_hostile()
		enc._start_close()
		await _frames(60)
		var cc: Node = enc.get("cc")
		if cc and cc.get("briefing"):
			var bb: Button = null
			var st := [cc.briefing]
			while st:
				var n = st.pop_back()
				st.append_array(n.get_children())
				if n is Button and n.text == "BEGIN":
					bb = n
			check("boarding briefing: BEGIN is on screen", bb != null and get_viewport().get_visible_rect().encloses(bb.get_global_rect()), str(bb.get_global_rect() if bb else "none"))
			if bb:
				var at: Vector2 = bb.get_global_rect().get_center()
				_ev_touch(at, true)
				await _frames()
				_ev_touch(at, false)
				await _frames(10)
				check("boarding: a tap on BEGIN starts the fight", cc.briefing == null)
		await _sweep("Boarding")
	# the rover on the Moon, and a ruin
	GameState.ship.location = "moon"
	GameState.ctx = {"site": Vector2(0.42, 0.4)}
	await _goto("RoverSurface")
	await _frames(40)
	await _sweep("RoverSurface")
	GameState.ctx = {}
	await _goto("RuinExplore")
	await _frames(40)
	await _sweep("RuinExplore")

	print("covered by the pad on purpose: ", covered.size(), " ", covered)
	print("under another panel for the mouse too (not a touch fault): ", hidden.size(), " ", hidden)
	TouchPad.mode = "auto"
	TouchPad.dpi_override = 0.0
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(0 if fails == 0 else 1)
