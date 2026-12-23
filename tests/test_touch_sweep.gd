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

func _tap(at: Vector2) -> void:
	_ev_touch(at, true)
	await _frames()
	_ev_touch(at, false)
	await _frames()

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

## two fingers on the scene: from a gap to another gap around a centre
func _pinch(c: Vector2, from_gap: float, to_gap: float) -> void:
	var f := get_viewport().get_final_transform()
	for k in 2:
		var ev := InputEventScreenTouch.new()
		ev.index = 4 + k
		ev.pressed = true
		ev.position = f * (c + Vector2((-0.5 if k == 0 else 0.5) * from_gap, 0))
		Input.parse_input_event(ev)
		await _frames(1)
	for step in range(1, 7):
		var g: float = lerpf(from_gap, to_gap, step / 6.0)
		for k in 2:
			var dv := InputEventScreenDrag.new()
			dv.index = 4 + k
			dv.position = f * (c + Vector2((-0.5 if k == 0 else 0.5) * g, 0))
			Input.parse_input_event(dv)
		await _frames(1)
	for k in 2:
		var up := InputEventScreenTouch.new()
		up.index = 4 + k
		up.pressed = false
		up.position = f * (c + Vector2((-0.5 if k == 0 else 0.5) * to_gap, 0))
		Input.parse_input_event(up)
	await _frames(3)

## the slim bar (22 Dec): thin to look at, 48 dp to hit, and clear of the thumb buttons
func _slim_checks(where: String, boxes: Array) -> void:
	var clash: Array = []
	var list: Array = []
	_buttons(main.current, list)
	for b in list:
		if b.has_method("_has_point"):
			boxes.append(b.get_global_rect())
			check("%s: '%s' is slim" % [where, b.text], b.size.y <= 20.0, str(b.size))
			var hit: float = b.size.y + b.reach + 4.0
			check("%s: '%s' has 48 dp to hit" % [where, b.text], hit >= TouchPad.px(48.0) - 0.5, "%.1f px" % hit)
	for bx in boxes:
		for pr in TouchPad.pad_rects():
			var c: Vector2 = pr.get_center()
			if c.distance_to(c.clamp(bx.position, bx.end)) < pr.size.x * 0.5:
				clash.append("%s x %s" % [bx, pr])
	check("%s: bar keys and messages are clear of the thumb buttons" % where, clash.is_empty(), str(clash))

func _goto(scene: String) -> void:
	GameState.goto(scene)
	await _frames(20)

func _ready() -> void:
	# a real window size: at the headless default (64 px wide) fonts round up and keys measure too tall
	get_window().size = Vector2i(1280, 720)
	await _frames(2)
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
			var y0: float = h.yaw
			_ev_touch(Vector2(196, 120), true)
			await _frames()
			for k in 6:
				_ev_drag(Vector2(196 + 12 * (k + 1), 120))
				await _frames(1)
			_ev_touch(Vector2(268, 120), false)
			await _frames(2)
			check("hangar: dragging a finger on the view turns the ship", absf(h.yaw - y0) > 0.05, "%.2f -> %.2f" % [y0, h.yaw])
			var d0: float = h.dist
			await _pinch(Vector2(196, 120), 40.0, 120.0)
			check("hangar: spreading two fingers brings the ship closer", h.dist < d0 - 1.0, "%.1f -> %.1f" % [d0, h.dist])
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

	TouchPad.dpi_override = 0.875 * get_viewport().get_final_transform().x.x
	GameState.ship.location = "earth"
	await _goto("SpaceFlight")
	await _frames(12)
	var sf: Node = main.current
	await _slim_checks("SpaceFlight", [sf.hud.get_global_rect(), sf.prompt_label.get_global_rect()])
	TouchPad.dpi_override = 2.625
	# the space fight, a maths card over it, PAUSE, then boarding
	load("res://src/scenes/Title.gd").practice_setup("raiders", "", false)
	await _goto("Encounter")
	await _sweep("Encounter")
	TouchPad.dpi_override = 0.875 * get_viewport().get_final_transform().x.x      # a Pixel 7: 0.875 canvas px a dp
	TouchPad._rebuild()
	main.current._keys()
	await _frames(4)
	var lb: Rect2 = main.current.LOG_TOUCH
	lb.position.y += 16.0
	await _slim_checks("Encounter", [lb])
	var scan: Button = main.current.keys_box.get_child(0)
	var felt := [false]
	scan.button_down.connect(func(): felt[0] = true)
	var above := Vector2(scan.get_global_rect().get_center().x, scan.global_position.y - 16.0)
	_ev_touch(above, true)
	await _frames()
	_ev_drag(above + Vector2(0, 400))
	await _frames()
	_ev_touch(above + Vector2(0, 400), false)
	await _frames()
	check("Encounter: a finger 16 px above SCAN still presses it", felt[0])
	TouchPad.dpi_override = 2.625
	TouchPad._rebuild()
	main.current._keys()
	await _frames(4)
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
		if cc and cc.get("v3"):
			var z0: float = cc.v3.zoom_to
			await _pinch(Vector2(320, 150), 50.0, 110.0)
			check("boarding: a pinch zooms the 3D view", cc.v3.zoom_to > z0 + 0.05, "%.2f -> %.2f" % [z0, cc.v3.zoom_to])
			# long-press = right-click: pick Rin, then hold a finger on the deck to send her there
			cc._select(0)
			cc.paused = true                    # orders still work while paused, and nothing else moves
			await _frames(2)
			var before := str(cc.crew[0])
			var spot := Vector2(-1, -1)
			for y in range(120, 240, 12):
				for x in range(140, 520, 16):
					var st: Array = cc.v3.screen_to_tile(Vector2(x, y))
					if int(st[0]) >= 0 and spot.x < 0 and TouchPad._button_at(Vector2(x, y)) < 0:
						spot = Vector2(x, y)
			if spot.x >= 0:
				_ev_touch(spot, true)
				await get_tree().create_timer(TouchPad.LONG_S + 0.2).timeout   # time, not frames
				_ev_touch(spot, false)
				await _frames(3)
			check("boarding: a long-press on the deck gives a move order", spot.x >= 0 and str(cc.crew[0]) != before, str(spot))
			cc.paused = false
	# the landing on Mars, step by step at phone size: no key may hide under the stick or the big button
	TouchPad.dpi_override = 0.875 * get_viewport().get_final_transform().x.x
	GameState.ship.location = "mars"
	GameState.ship.fuel_t = 25.0
	GameState.story.flags["seen_lander_guide"] = true
	await _goto("OrbitalScan")
	var os: Node = main.current
	os.site = Vector2(0.4, 0.3)
	os._entry_mode()
	os.set_process(false)
	var hid := covered.size()
	for st in ["ready", "space", "wait", "chute"]:
		os.approach.set_process(false)
		os.approach._go(st)
		TouchPad._rebuild()
		await _sweep("Landing/" + st)
	os.approach.skip_down()
	os.landed = false
	await _frames(4)
	TouchPad._rebuild()
	await _sweep("Landing/lander")
	check("landing: no key under the pad", covered.size() == hid, str(covered.slice(hid)))
	# the rover on the Moon, and a ruin
	TouchPad.dpi_override = 2.625
	GameState.ship.fuel_t = 25.0
	GameState.ship.location = "moon"
	GameState.ctx = {"site": Vector2(0.42, 0.4)}
	await _goto("RoverSurface")
	await _frames(40)
	await _sweep("RoverSurface")
	# its messages, at phone size: whole, and clear of the pad's buttons, the stick and the scanner
	TouchPad.dpi_override = 0.875 * get_viewport().get_final_transform().x.x
	TouchPad._rebuild()
	await _frames(4)
	var rover: Node = main.current
	for text in ["Drive close to scan them.", "Phobos: gravity 0.0056 m/s², so friction μ m g is almost nothing. The downthrusters and an anchor line from the lander press the TV down instead (+42.5 kN). Jump jets only puff: escape speed is 11.2 m/s."]:
		rover.msg_q.clear()
		rover.msg_t = 0.0
		rover._msg(text)
		await _frames(3)
		var plate: Rect2 = main.toast_panel.get_global_rect()
		check("rover: the whole message shows", main.toast_label.text.replace("\n", " ") == text, main.toast_label.text)
		var under: Array = (TouchPad.pad_rects() + [Rect2(486, 32, 150, 122), Rect2(0, 230, 125, 130)]).filter(func(q): return plate.intersects(q))
		check("rover: the message is clear of the buttons and the scanner", under.is_empty() and plate.position.x >= 0.0, "%s %s" % [plate, under])
	# the [?] cards: one key under the scanner opens the list; every one of them can be tapped
	var pads: Array = TouchPad.pad_rects() + [Rect2(0, 230, 125, 130)]
	check("rover: the bottom [?] row is gone by touch", not rover.helps.is_visible_in_tree() and rover.help_btn.is_visible_in_tree())
	var hr: Rect2 = rover.help_btn.get_global_rect()
	check("rover: the [?] is clear of the pad and big enough", pads.all(func(q): return not hr.intersects(q)) and hr.size.y >= TouchPad.px(48.0) and hr.end.x <= 640.0, str(hr))
	await _tap(hr.get_center())
	await _frames(3)
	check("rover: a tap on [?] opens the list", rover.help_list.visible)
	var opened := 0
	for k in rover.help_list.get_child_count():
		rover.help_list.visible = true
		await _frames(2)
		var kr: Rect2 = rover.help_list.get_child(k).get_global_rect()
		check("rover: list key %d is clear of the pad" % k, pads.all(func(q): return not kr.intersects(q)), str(kr))
		await _tap(kr.get_center())
		await _frames(3)
		if main.card.visible and not rover.help_list.visible:
			opened += 1
		main.card.visible = false
	check("rover: all five cards open by touch", opened == 5, str(opened))
	rover.ruin_btn.visible = true
	await _frames(2)
	var rb: Rect2 = rover.ruin_btn.get_global_rect()
	check("rover: ENTER RUINS is clear of the pad", pads.all(func(q): return not rb.intersects(q)), str(rb))
	rover.ruin_btn.visible = false
	# while drilling, the bar over the rover and the bottom line count the same ore
	rover.mining = 0
	rover.dug_t = 1.9
	rover._hud()
	check("rover: the cargo line counts the ore being drilled", rover.hud.text.contains("Cargo %.1f/" % (GameState.ship.cargo_mass_t() + 1.9)), rover.hud.text)
	rover.mining = -1
	rover.dug_t = 0.0
	TouchPad.dpi_override = 2.625
	TouchPad._rebuild()
	GameState.ctx = {}
	await _goto("RuinExplore")
	await _frames(40)
	await _sweep("RuinExplore")
	var ru: Node = main.current
	var rz: float = ru.zoom_to
	await _pinch(Vector2(300, 150), 50.0, 110.0)
	check("ruin: a pinch zooms in", ru.zoom_to > rz + 0.05, "%.2f -> %.2f" % [rz, ru.zoom_to])

	print("covered by the pad on purpose: ", covered.size(), " ", covered)
	print("under another panel for the mouse too (not a touch fault): ", hidden.size(), " ", hidden)
	TouchPad.mode = "auto"
	TouchPad.dpi_override = 0.0
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(0 if fails == 0 else 1)
