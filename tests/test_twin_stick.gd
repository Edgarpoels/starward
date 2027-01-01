extends Node
## Fighting by hand with two sticks (src/scenes/TwinStick.gd), in a ruin and in a boarding: aiming, bolts, walls, low walls,
## rolling, blows, medkits, wearing a find at once, the gear screen, words over heads.
## godot --headless --path . --fixed-fps 60 res://tests/test_twin_stick.tscn -- --boardtest   (--shots=DIR with a picture)
var n := 0
var bad := 0
var shots := ""
var rx
var d
func check(what: String, ok: bool, more := "") -> void:
	n += 1
	bad += int(not ok)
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

func stick(l: Vector2, r: Vector2) -> void:
	Pad.fake_axes[JOY_AXIS_LEFT_X] = l.x
	Pad.fake_axes[JOY_AXIS_LEFT_Y] = l.y
	Pad.fake_axes[JOY_AXIS_RIGHT_X] = r.x
	Pad.fake_axes[JOY_AXIS_RIGHT_Y] = r.y

func shot(nm: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, nm])

## from the floor to the screen: which way to push
func pushed(v: Vector2) -> Vector2:
	return v.normalized().rotated(deg_to_rad(d._yaw()))

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
			DirAccess.make_dir_recursive_absolute(shots)
	GameState.new_game()
	GameState.testing = false
	GameState.auto_pause = false
	Pad.fake = true
	for m in GameState.ship.crew:
		m["state"] = "ok"
	if not "--board" in OS.get_cmdline_user_args():
		await ruin()
	if not "--ruin" in OS.get_cmdline_user_args():
		await boarding()
	Pad.fake = false
	print("RESULT %d/%d twin stick checks" % [n - bad, n])
	get_tree().quit(1 if bad else 0)

## The owner's buttons (1 Jan): the right stick only aims, RB shoots, LB strikes, LT and RT turn the view, Y is the gear.
func camera(view: Callable) -> void:
	if "--touchpic" in OS.get_cmdline_user_args():          # only the picture of the phone buttons (drawing is slow without a graphics card)
		await touch(d.nearest_foe())
		get_tree().quit()
		return
	d.arms.bolts.clear()
	var y0: int = view.call()
	var faced := true
	var shots_n := 0
	for v in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		stick(Vector2.ZERO, v)
		for k in 20:
			await frames(1)
			shots_n = maxi(shots_n, d.arms.bolts.size())
		faced = faced and Vector2(d.mm(d.me())["face"]).dot(v.rotated(-deg_to_rad(d._yaw()))) > 0.95
	await press(JOY_BUTTON_RIGHT_STICK)
	check("the right stick: you face where it points", faced)
	check("... it leaves the view alone", view.call() == y0, "%s %s" % [y0, view.call()])
	check("... and does not shoot by itself", shots_n == 0, str(shots_n))
	hold(true)
	await frames(20)
	check("RB shoots, in sight of an enemy or not", d.arms.bolts.size() > 0)
	hold(false)
	await frames(20)
	d.arms.bolts.clear()
	await frames(20)
	check("... and stops when you let go", d.arms.bolts.is_empty())
	stick(Vector2.ZERO, Vector2.ZERO)
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	var y1: int = view.call()
	check("RT turns the view one step", absi(y1 - y0) in [1, 3], "%s %s" % [y0, y1])
	await pull(JOY_AXIS_TRIGGER_LEFT)
	check("LT turns it back", view.call() == y0)
	await frames(70)
	d.arms.bolts.clear()

## a phone: SHOOT held turns the gun on the nearest by itself, slid off the button it goes where the thumb says
func touch(foe: Dictionary) -> void:
	var u: Dictionary = d.me()
	Pad.fake = false
	TouchPad.mode = "on"                              # (not set_mode: that would be kept in the settings)
	TouchPad._apply_mode()
	TouchPad.on_scene(d.rx, "RuinExplore" if d.rx.name == "RuinExplore" else "CloseCombat")
	await frames(5)
	var b: Array = TouchPad.buttons.filter(func(x): return x["label"] == "SHOOT")
	check("a phone has SHOOT", b.size() == 1, str(TouchPad.buttons.map(func(x): return x["label"])))
	var at: Vector2 = b[0]["centre"]
	d.mm(u)["face"] = -(Vector2(d.at(foe)) - Vector2(d.at(u))).normalized()
	d.arms.bolts.clear()
	var hp := float(d.mm(foe)["hp"])
	TouchPad._touch(3, at, true)
	await frames(14 if "--touchpic" in OS.get_cmdline_user_args() else 60)
	check("SHOOT held: aims at the nearest by itself, and hits", is_same(d.arms.locked, foe) and float(d.mm(foe)["hp"]) < hp, "%s %s" % [hp, d.mm(foe)["hp"]])
	await shot("8_touch_" + ("ruin" if d.rx.name == "RuinExplore" else "board"))
	TouchPad._drag(3, at + Vector2(0, -80))
	await frames(10)
	check("slid up off the button: aims up the screen", Vector2(d.arms.aim).dot(Vector2.UP.rotated(-deg_to_rad(d._yaw()))) > 0.95, str(d.arms.aim))
	TouchPad._touch(3, at + Vector2(0, -80), false)
	await frames(30)
	d.arms.bolts.clear()
	await frames(20)
	check("let go: no more shots", d.arms.bolts.is_empty())
	TouchPad.mode = "auto"
	TouchPad._apply_mode()
	Pad.fake = true
	await frames(5)

func hold(down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = JOY_BUTTON_RIGHT_SHOULDER
	ev.pressed = down
	Input.parse_input_event(ev)

func pull(axis: int) -> void:
	for v in [1.0, 0.0]:
		var ev := InputEventJoypadMotion.new()
		ev.axis = axis
		ev.axis_value = v
		Input.parse_input_event(ev)
		await frames(3)

func ruin() -> void:
	GameState.ctx = {"ruin": {"world": "mars", "kind": "federation", "rooms": 12, "dist_ly": 0.0}, "ruin_return": {"scene": "RoverSurface", "world": "mars", "site": Vector2(0.4, 0.5)}}
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(rx)
	await frames(3)
	GameState.ship.kit["medkit"] = 0
	rx.begin()
	d = rx.drive
	await frames(3)
	check("nobody goes in without a medkit", int(GameState.ship.kit["medkit"]) == 2, str(GameState.ship.kit))
	var low: Dictionary = rx.L["low"]
	check("there are low walls to hide behind", low.size() >= 2, str(low.size()))
	var round_it := true
	for c in low:
		for k in 8:
			var o: Vector2i = c + [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0)][k]
			round_it = round_it and rx.L["walk"].has(o)
	check("... with room to walk all round every one, so nothing is cut off", round_it)
	# a low wall with two free tiles each side in a line: they on one side, us on the other
	var spot: Array = []
	for w in low:
		for dv in [Vector2i.RIGHT, Vector2i.DOWN]:
			if rx.L["walk"].has(w - dv) and rx.L["walk"].has(w + dv) and rx.L["walk"].has(w + dv * 2) and spot.is_empty():
				spot = [w, dv]
	check("a wall to try it at", not spot.is_empty())
	var w: Vector2i = spot[0]
	var dv: Vector2i = spot[1]
	for f in rx.foes.slice(1):                         # one enemy is enough here
		f["m"]["hp"] = 0.0
		f["m"]["fell_seen"] = true
	var foe: Dictionary = rx.foes[0]
	var fm: Dictionary = foe["m"]
	var u: Dictionary = d.me()
	for p in rx.party:
		if not is_same(p, u):
			p["m"]["stun"] = 1.0e6
	var put := func(q: Dictionary, tl: Vector2i):
		q["tile"] = tl
		q["pos"] = Vector2(tl)
		q["path"] = []
	put.call(u, w - dv)
	put.call(foe, w + dv * 2)
	fm["hp"] = 400.0
	fm["stun"] = 1.0e6
	rx._look()
	d.leading = true
	await frames(3)
	check("over a low wall they see each other", d.fight())
	await camera(func(): return rx.yaw_i)
	# aim and shoot over the wall, standing right behind it
	stick(Vector2.ZERO, pushed(Vector2(dv)))
	hold(true)
	var most := 0
	for k in 90:
		await frames(1)
		most = maxi(most, d.arms.bolts.size())
	check("aimed with the stick, RB shoots", most > 0, str(most))
	check("... and hits over the wall from right behind it", float(fm["hp"]) < 400.0, str(fm["hp"]))
	check("... facing where you aim", Vector2(u["m"]["face"]).dot(Vector2(dv)) > 0.95, str(u["m"]["face"]))
	await shot("1_over_the_wall")
	hold(false)
	check("the word for it", String(d.arms.doing(u)[0]) == "IN COVER", str(d.arms.doing(u)))
	await frames(70)
	await touch(foe)
	# walk sideways while aiming
	var from := Vector2(u["pos"])
	var side := Vector2(dv).orthogonal()
	stick(pushed(side) * 0.9, pushed(Vector2(dv)))
	await frames(20)
	check("walking one way and aiming another", (Vector2(u["pos"]) - from).dot(side) > 0.1 and Vector2(u["m"]["face"]).dot(Vector2(dv)) > 0.8, "%s %s" % [Vector2(u["pos"]) - from, u["m"]["face"]])
	stick(Vector2.ZERO, Vector2.ZERO)
	await frames(80)
	# their shots stop in the wall
	put.call(u, w - dv)
	u["m"]["hp"] = 100.0
	d.arms.bolts.clear()
	var kept := 0
	var tries := 0
	for k in 12:
		d.leading = true
		d.arms.foe_shot(foe, u)
		d.arms.bolts[-1]["over"] = false
	u["m"]["stun"] = 1.0e6                              # (only the bolts are looked at)
	await frames(60)
	check("shots from the far side stop in the low wall", float(u["m"]["hp"]) >= 100.0, str(u["m"]["hp"]))
	u["m"]["stun"] = 0.0
	# ... and one with nothing between can be rolled away from
	put.call(u, w + dv)
	put.call(foe, w + dv * 2)
	await frames(2)
	check("stepping round it there is no cover from them", not rx.Tactics.low_between(rx.L, u["tile"], Vector2(foe["pos"])))
	stick(pushed(side), Vector2.ZERO)
	await press(JOY_BUTTON_X)
	check("X rolls", d.arms.roll_left > 0.0 or float(u["m"].get("dodge_t", 0.0)) > 0.0)
	await frames(30)
	check("... off the spot, never into a wall", Vector2(u["pos"]).distance_to(Vector2(w + dv)) > 0.2 and rx.L["walk"].has(Vector2i(u["tile"])), str(u["pos"]))
	stick(Vector2.ZERO, Vector2.ZERO)
	# a blow
	put.call(u, w + dv)
	await frames(60)
	var before := float(fm["hp"])
	await press(JOY_BUTTON_LEFT_SHOULDER)
	await frames(20)
	check("LB strikes whoever is in reach", float(fm["hp"]) < before, "%s %s" % [before, fm["hp"]])
	await shot("2_strike")
	# medkits
	u["m"]["hp"] = 40.0
	await press(JOY_BUTTON_B)
	await frames(240)
	check("B: a medkit gives 40 back over three seconds", float(u["m"]["hp"]) > 74.0 and int(GameState.ship.kit["medkit"]) == 1, "%s, %s kits" % [u["m"]["hp"], GameState.ship.kit["medkit"]])
	# they aim at you: the line, and the words
	fm["stun"] = 0.0
	put.call(u, w - dv)
	put.call(foe, w + dv * 2)
	u["m"]["hp"] = 100.0
	var words := {}
	fm["mind"]["nerve"] = 1000.0
	fm["nerve"] = 1000.0
	fm["broken"] = false
	foe["running"] = false                              # (their friends are all down in this test: keep them from running)
	for k in 240:
		await frames(1)
		words[String(d.arms.doing(foe)[0])] = true
		if "--trace" in OS.get_cmdline_user_args() and k % 30 == 0:
			print("  T ", k, " act=", fm.get("act"), " at ", foe["pos"], " tile ", foe["tile"], " path ", (foe.get("path", []) as Array).size(), " stun ", fm.get("stun"), " sees ", rx.Tactics.low_between(rx.L, u["tile"], Vector2(foe["pos"])), " me ", u["pos"], " search ", foe.get("search_t"), " mood ", fm.get("mood"), " doing ", d.arms.doing(foe)[0])
		if k == 100:
			await shot("3_they_aim")
	print("      they were: ", words.keys())
	check("you can read what an enemy is doing", words.has("AIMING AT YOU") and words.has("READY TO FIRE"), str(words.keys()))
	check("with a gun and the sticks let go, they keep their cover", Vector2(u["pos"]).distance_to(Vector2(w - dv)) < 0.1, str(u["pos"]))
	foe["running"] = true
	check("one who runs is said to run", String(d.arms.doing(foe)[0]) == "RUNNING AWAY")
	foe["running"] = false
	# the last of them falls: a find or a medkit, and a find is worn at once
	fm["stun"] = 1.0e6
	fm["hp"] = 1.0
	stick(Vector2.ZERO, pushed(Vector2(foe["pos"]) - Vector2(u["pos"])))
	hold(true)
	for k in 240:
		await frames(1)
		if float(fm["hp"]) <= 0.0:
			break
	hold(false)
	stick(Vector2.ZERO, Vector2.ZERO)
	check("the last one falls", float(fm["hp"]) <= 0.0)
	var id := "carbine_2"
	for q in rx.Gear.data()["items"]:
		if String(rx.Gear.data()["items"][q]["slot"]) == "armour":
			id = q
	GameState.ship.add_loot(id)
	rx.LootCard.show_on(rx, [id])
	await frames(20)
	var who: Array = GameState.ship.best_for(id)
	if not who.is_empty():
		await press(JOY_BUTTON_Y)
		await frames(4)
		var worn := false
		for p in rx.party:
			if is_same(p["src"], who[0]):
				worn = String(p["m"]["gear"]["armour"]) == id
		check("Y on the card: worn from this moment", worn or not rx.party.any(func(p): return is_same(p["src"], who[0])), id)
	await shot("4_find")
	for k in 6:                                         # (a find still on its card goes first)
		if rx.gear_box == null:
			await press(JOY_BUTTON_Y)
	await frames(20)
	check("Y: the gear screen, and the ruin waits", rx.gear_box != null and rx.paused)
	await shot("5_gear")
	rx.gear_box.closed.emit()
	await frames(3)
	check("... and on it goes", rx.gear_box == null and not rx.paused)
	rx.queue_free()
	await frames(3)

func boarding() -> void:
	GameState.ctx = {"contact": "vaurak_early"}
	var enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await frames(2)
	enc._go_hostile()
	var cc = load("res://src/scenes/Boarding.gd").start(enc, {"side": "attack", "objective": "capture"})
	enc.cc = cc
	cc.rng.seed = 7
	d = cc.drive
	await frames(3)
	if cc.briefing:
		cc._begin()
	await frames(5)
	if d.who() < 0:
		d.pick(d.lead())
	var u: Dictionary = d.me()
	var foe: Dictionary = {}
	for m in cc.crew:
		if int(m["team"]) == 1 and foe.is_empty():
			foe = m
		elif not is_same(m, u):
			m["stun"] = 99.0
	# into our room, three steps away
	var at := Vector2i(-9, -9)
	for tl in cc.lay[1]["walk"]:
		if Vector2(tl).distance_to(u["pos"]) >= 2.0 and Vector2(tl).distance_to(u["pos"]) <= 3.2 and String(cc.lay[1]["walk"][tl]) == String(cc.lay[1]["walk"][u["tile"]]):
			at = tl
	check("boarding: room for an enemy", at.x >= 0)
	for k in ["tile", "dest"]:
		foe[k] = at
	foe["pos"] = Vector2(at)
	foe["room"] = u["room"]
	foe["to_room"] = u["room"]
	foe["path"] = []
	foe["move"] = 0.0
	foe["hp"] = 300.0
	cc._set_gear(u, {"suit": "", "head": "", "armour": "", "legs": "", "gun": "sidearm", "hand": "cutter_knife", "helmet": false})
	foe["stun"] = 99.0
	d.leading = true
	await frames(6)
	check("boarding: in sight", d.fight())
	await camera(func(): return cc.v3.yaw_i)
	stick(Vector2.ZERO, pushed(Vector2(foe["pos"]) - Vector2(u["pos"])))
	hold(true)
	await frames(100)
	check("boarding: RB shoots and hits", float(foe["hp"]) < 300.0, str(foe["hp"]))
	await shot("6_boarding")
	hold(false)
	stick(Vector2.ZERO, Vector2.ZERO)
	foe["hp"] = 300.0
	await frames(70)
	await touch(foe)
	u["hp"] = 50.0
	GameState.ship.kit["medkit"] = 2
	await press(JOY_BUTTON_B)
	await frames(240)
	check("boarding: B heals", float(u["hp"]) > 80.0 or int(GameState.ship.kit["medkit"]) < 2, str(u["hp"]))
	var p0 := Vector2(u["pos"])
	stick(pushed(Vector2(0, 1)), Vector2.ZERO)
	await press(JOY_BUTTON_X)
	await frames(24)
	stick(Vector2.ZERO, Vector2.ZERO)
	check("boarding: a roll stays on the deck", cc.lay[1]["walk"].has(Vector2i(Vector2(u["pos"]).round())), "%s %s" % [p0, u["pos"]])
	await press(JOY_BUTTON_Y)
	await frames(10)
	check("boarding: the gear screen stops the clock", cc.gear_box != null and cc.paused)
	await shot("7_boarding_gear")
	cc.gear_box.closed.emit()
	await frames(3)
	check("... and the fight goes on", not cc.paused and cc.gear_box == null)
