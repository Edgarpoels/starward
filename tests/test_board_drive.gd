extends Node
## Walking a boarding by hand: any direction, never through a wall or a shut door, changing person, the others come
## along, orders still work, our own ship. godot --headless --path . --fixed-fps 60 res://tests/test_board_drive.tscn -- --boardtest
var bad := 0
var n := 0
var enc: Node
var cc: Node
var d
func check(what: String, ok: bool, more := "") -> void:
	n += 1
	if not ok:
		bad += 1
	print(("ok    " if ok else "FAIL  ") + what + ("" if ok or more == "" else "  -> " + more))

func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame

## time passing in the fight itself, without drawing it: quick
func pass_t(k: int) -> void:
	for i in k:
		cc._sim(1.0 / 60.0)
	await frames(2)

func press(b: int) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		ev.pressed = down
		Input.parse_input_event(ev)
		await frames(2)

func key(k: Key, down := true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	await frames(2)

func push(v: Vector2) -> void:
	Pad.fake_axes[JOY_AXIS_LEFT_X] = v.x
	Pad.fake_axes[JOY_AXIS_LEFT_Y] = v.y

func start(side: String, contact := "vaurak_early") -> void:
	if enc:
		enc.queue_free()
		await frames(3)
	GameState.ctx = {"contact": contact}
	enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await frames(2)
	enc._go_hostile()
	cc = load("res://src/scenes/Boarding.gd").start(enc, {"side": side, "objective": "capture" if side == "attack" else "defend"})
	enc.cc = cc
	cc.rng.seed = 7
	d = cc.drive
	await frames(3)

## nobody to fight and every door open: only the walking is looked at
func quiet() -> void:
	for m in cc.crew:
		if int(m["team"]) == 1:
			m["ship"] = 1 - cc.one_ship              # (alive, or the boarding is won)
			m["to_ship"] = m["ship"]
			m["room"] = "BRIDGE"
			m["to_room"] = "BRIDGE"
			m["tile"] = cc.lay[m["ship"]]["console"]["BRIDGE"]
			m["pos"] = Vector2(m["tile"])
			m["stun"] = 1.0e9
			m["path"] = []
			m["move"] = 0.0
	for dk in cc.sides[cc.one_ship]["locks"]:
		cc.sides[cc.one_ship]["locks"][dk]["open"] = true
	for k in (cc.sides[cc.one_ship]["hatch"] as Array).size():
		cc.sides[cc.one_ship]["hatch"][k] = 0.0
	for rn in cc.sides[cc.one_ship]["rooms"]:
		cc.sides[cc.one_ship]["rooms"][rn]["heavy"] = 0.0
	cc.objective = "none"                         # nothing ends while we walk about
	cc.offered = true

func put(i: int, at: Vector2i) -> void:
	var m: Dictionary = cc.crew[i]
	m["pos"] = Vector2(at)
	m["tile"] = at
	m["dest"] = at
	m["path"] = []
	m["move"] = 0.0
	m["room"] = cc._room_near(cc.one_ship, at)
	m["to_room"] = m["room"]

## the middle of the most open floor
func open_floor() -> Vector2i:
	var walk: Dictionary = cc.lay[cc.one_ship]["walk"]
	var best := Vector2i.ZERO
	var bn := -1
	for tl in walk:
		var k := 0
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				k += int(String(walk.get(Vector2i(tl) + Vector2i(dx, dy), "")) == String(walk[tl]))
		if k > bn:
			bn = k
			best = tl
	return best

func aboard() -> Array:
	return range(cc.crew.size()).filter(func(i): return d.can(i))

func _ready() -> void:
	GameState.new_game()
	GameState.testing = true
	GameState.auto_pause = false
	Pad.fake = true
	var s = GameState.ship
	while s.crew.size() < 6:
		var extra: Dictionary = (s.crew[0] as Dictionary).duplicate(true)
		extra["name"] = "Marine%d" % s.crew.size()
		s.crew.append(extra)
	for m in s.crew:
		m["state"] = "ok"
	await start("attack")
	check("a boarding can be walked by hand", d != null)
	cc._brief(true)
	await frames(3)
	check("the briefing is a menu for the controller", Pad._menu() == cc.briefing)
	cc._begin()
	check("somebody is in your hands from the start", d.who() >= 0 and d.leading and cc._squad() == [cc.sel])
	quiet()
	await frames(5)
	if not "--part2" in OS.get_cmdline_user_args():     # two halves, so they can run side by side
		await _walking()
		await _shut_doors()
	else:
		await _people()
		await _orders()
		await _pointer()
		await _fight()
		await _own_ship()
	print("RESULT %d/%d" % [n - bad, n])
	get_tree().quit(1 if bad else 0)

func _walking() -> void:
	var best := open_floor()
	var u: Dictionary = d.me()
	for i in aboard():
		if i != cc.sel:
			cc.crew[i]["apart"] = true
	for k in 12:
		put(cc.sel, best)
		var a := TAU * k / 12.0
		u["face"] = Vector2.from_angle(a)
		push(Vector2.from_angle(a))
		await frames(16)
		push(Vector2.ZERO)
		var went: Vector2 = Vector2(u["pos"]) - Vector2(best)
		check("the stick at %d degrees walks that way" % (k * 30), went.length() > 0.12 and absf(went.angle_to(Vector2.from_angle(a))) < 0.12, "%s %s" % [went, rad_to_deg(went.angle())])
		await frames(6)
	cc.v3.set_view(1)
	put(cc.sel, best)
	push(Vector2(0, -1))
	await frames(20)
	push(Vector2.ZERO)
	var w2: Vector2 = Vector2(u["pos"]) - Vector2(best)
	check("with the view turned, up is up the screen", w2.x < -0.1 and absf(w2.y) < 0.05, str(w2))
	cc.v3.set_view(0)
	# half a push walks, a full push runs
	put(cc.sel, best)
	push(Vector2(0.55, 0))
	await frames(30)
	var slow := float(u["spd"])
	put(cc.sel, best)
	push(Vector2(1, 0))
	await frames(25)
	check("a gentle push walks, a full push runs", float(u["spd"]) > slow * 1.5 and slow > 0.3, "%.2f %.2f" % [slow, float(u["spd"])])
	push(Vector2.ZERO)
	# the arrow keys
	put(cc.sel, best)
	await key(KEY_UP)
	await frames(20)
	await key(KEY_UP, false)
	check("the arrow keys walk", (Vector2(u["pos"]) - Vector2(best)).y < -0.1, str(Vector2(u["pos"]) - Vector2(best)))
	# wild stick
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var out := 0
	var through := 0
	var tiles := {}
	var L: Dictionary = cc.lay[1]
	var was: Vector2i = u["tile"]
	await frames(1)
	for k in 130:
		push(Vector2.from_angle(rng.randf() * TAU))
		for i in 40:
			cc._sim(1.0 / 60.0)
			var tl := Vector2i((Vector2(u["pos"])).round())
			tiles[tl] = true
			out += int(not L["walk"].has(tl))
			if tl != was and not (L["adj"].get(was, []) as Array).has(tl):
				var ok := false
				for mid in L["adj"].get(was, []):
					ok = ok or (L["adj"].get(mid, []) as Array).has(tl)
				through += int(not ok)
			was = tl
	push(Vector2.ZERO)
	check("wild stick: never off the floor", out == 0, str(out))
	check("wild stick: never through a wall", through == 0, str(through))
	check("wild stick: they get about", tiles.size() > 12, str(tiles.size()))
	check("the room they are in keeps up with them", String(u["room"]) == cc._room_near(1, u["tile"]) and String(u["to_room"]) == String(u["room"]))

func _shut_doors() -> void:
	# every kind of shut way on this ship, pushed at square on
	var L: Dictionary = cc.lay[1]
	var u: Dictionary = d.me()
	u["st"]["cuts"] = false
	var tried := {}
	for dr in L["doors"]:
		for w in [[dr[0], dr[1]], [dr[1], dr[0]]]:
			var a: Vector2i = w[0]
			var b: Vector2i = w[1]
			var into := String(L["walk"].get(b, ""))
			var dk = cc.ShipLayout.dkey(a, b)
			var kind := ""
			if L.get("locks", {}).has(dk) and String(L["locks"][dk]["room"]) == into:
				kind = "lock"
			elif L.get("hatch_of", {}).has(dk):
				kind = "bulkhead"
			elif into in L.get("core", []):
				kind = "heavy door"
			elif L.get("crawl", {}).has(dk):
				kind = "crawlway"
			elif cc.sides[1]["rooms"].has(into):
				kind = "sealed room"
			if kind == "" or tried.has(kind):
				continue
			tried[kind] = true
			match kind:
				"lock":
					cc.sides[1]["locks"][dk]["open"] = false
					cc.sides[1]["locks"][dk]["cut"] = 1.0
				"bulkhead": cc.sides[1]["hatch"][int(L["hatch_of"][dk])] = 1.0
				"heavy door": cc.sides[1]["rooms"][into]["heavy"] = 1.0
				"crawlway": u["crawl_done"] = ""
				"sealed room": cc.sides[1]["rooms"][into]["seal"] = 1.0
			put(cc.sel, a)
			u["face"] = Vector2(b - a)
			push(Vector2(b - a))
			var early := false
			for f in 48:                             # (doors are cut once a picture, so these are real frames)
				await get_tree().process_frame
				early = early or Vector2i(u["tile"]) == b
			var got := false
			for f in (900 if kind == "crawlway" else 100):
				if got:
					break
				if kind == "crawlway":
					cc._sim(1.0 / 60.0)
				else:
					await get_tree().process_frame
				got = got or Vector2i(u["tile"]) == b
			push(Vector2.ZERO)
			check("%s: shut means shut" % kind, not early)
			check("%s: once it gives, they go through" % kind, got, "%s to %s, at %s" % [a, b, u["pos"]])
	check("shut ways of several kinds were tried", tried.size() >= 3, str(tried.keys()))

func _people() -> void:
	quiet()
	var who: Array = aboard()
	var first: int = cc.sel
	await press(JOY_BUTTON_DPAD_RIGHT)
	check("D-pad right: the next person", cc.sel != first and d.who() == cc.sel and cc._squad() == [cc.sel])
	await press(JOY_BUTTON_DPAD_LEFT)
	check("D-pad left: back again", cc.sel == first)
	await key(KEY_TAB)
	await key(KEY_TAB, false)
	check("Tab: the next person", cc.sel != first)
	await key(KEY_1)
	await key(KEY_1, false)
	check("1: the first of ours", cc.sel == cc._my_crew()[0])
	await key(KEY_1)
	await key(KEY_1, false)
	check("1 again keeps them", cc.sel == cc._my_crew()[0])
	# the others come along
	var al: Vector2i = cc._airlock(1)
	for i in who.size():
		put(who[i], al)
	d.pick(who[0])
	d.gather()
	await frames(5)
	var far: Vector2i = al
	var fl := 0
	for tl in cc.lay[1]["walk"]:
		var k: int = cc._path(1, al, tl).size()
		if k > fl and k < 22:
			fl = k
			far = tl
	var pth: Array = cc._path(1, al, far)
	var u: Dictionary = d.me()
	for q in pth:                                   # walked there with the stick
		for f in 120:
			var to: Vector2 = Vector2(q) - Vector2(u["pos"])
			if to.length() < 0.15:
				break
			push(to.normalized())
			cc._sim(1.0 / 60.0)
	push(Vector2.ZERO)
	check("the stick walks a whole route through the doors", Vector2(u["pos"]).distance_to(Vector2(far)) < 0.6, "%s of %s" % [u["pos"], far])
	await pass_t(420)
	var worst := 0.0
	var spots := {}
	for i in who:
		if i != cc.sel:
			worst = maxf(worst, Vector2(cc.crew[i]["pos"]).distance_to(Vector2(far)))
			spots[Vector2i(cc.crew[i]["tile"])] = true
	check("the others came along", worst < 6.0, "%.1f tiles behind" % worst)
	check("... each to a place of their own", spots.size() >= who.size() - 2, "%d places for %d" % [spots.size(), who.size() - 1])
	# HOLD is for the others
	await press(JOY_BUTTON_DPAD_DOWN)
	check("the others hold, you do not", not bool(u.get("hold", false)) and who.all(func(i): return i == cc.sel or bool(cc.crew[i].get("hold", false))))
	put(cc.sel, al)
	await pass_t(120)
	check("held people stay when you go", who.all(func(i): return i == cc.sel or float(cc.crew[i]["move"]) <= 0.0))
	d.gather()                                         # (A with nobody to help, or the Start menu)
	await pass_t(60)
	check("TO ME: they set off again", who.any(func(i): return i != cc.sel and float(cc.crew[i]["move"]) > 0.0))
	await pass_t(500)
	# somebody falls: the next one takes over
	u["hp"] = 0.0
	u["downed"] = true
	u["stable"] = true
	await frames(5)
	check("the one you walk goes down: the next takes over", d.who() >= 0 and d.who() != who[0])

func _orders() -> void:
	quiet()
	var who: Array = aboard()
	d.gather()
	d.pick(who[0])
	var al: Vector2i = cc._airlock(1)
	for i in who:
		put(i, al)
	await frames(3)
	# two are sent off and stay there, though you walk the other way
	var rn := ""
	for r in cc.lay[1]["rooms"]:
		var p: int = cc._path(1, al, cc.lay[1]["console"][r]).size()
		if p > 6 and p < 16:
			rn = r
	cc._set_squad([who[1], who[2]])
	cc._formation_move(cc._squad(), 1, cc.lay[1]["console"][rn])
	check("sending several: nobody is walked", not d.leading)
	await pass_t(1700)
	check("they got there", String(cc.crew[who[1]]["room"]) == rn and String(cc.crew[who[2]]["room"]) == rn, "%s %s" % [cc.crew[who[1]]["room"], rn])
	d.pick(who[0])
	push(Vector2(1, 0))
	await frames(10)
	push(Vector2.ZERO)
	await pass_t(120)
	check("they stay where they were sent", d.leading and float(cc.crew[who[1]]["move"]) <= 0.0 and String(cc.crew[who[1]]["room"]) == rn)
	d.gather()                                         # (A with nobody to help, or the Start menu)
	await pass_t(60)
	check("... until TO ME", float(cc.crew[who[1]]["move"]) > 0.0 or Vector2(cc.crew[who[1]]["pos"]).distance_to(Vector2(d.me()["pos"])) < 3.0)
	# one alone, sent with a click: walks there, still the one you walk
	cc._formation_move([who[0]], 1, cc.lay[1]["console"][rn])
	check("a click sends the one you walk", d.leading and float(cc.crew[who[0]]["move"]) > 0.0)
	push(Vector2(0, 1))
	await frames(3)
	push(Vector2.ZERO)
	check("... and the stick takes over at once", (cc.crew[who[0]]["path"] as Array).is_empty())
	await press(JOY_BUTTON_START)
	check("Start: a menu, and the clock stops", d.menu != null and cc.paused and Pad._menu() == d.menu)
	d.close_menu()
	check("... closed: on it goes", not cc.paused)
	await frames(2)
	await press(JOY_BUTTON_BACK)
	check("View stops the clock", cc.paused)
	var c0: Vector2 = cc.pad_cursor
	var p0: Vector2 = d.me()["pos"]
	push(Vector2(1, 0))
	await frames(12)
	push(Vector2.ZERO)
	check("... then the stick moves the order pointer, not the person", cc.pad_cursor.x > c0.x + 10.0 and Vector2(d.me()["pos"]) == p0)
	await press(JOY_BUTTON_BACK)
	check("... and View again goes on", not cc.paused)

func _pointer() -> void:
	# the left button resting on the deck walks; a quick drag is still a box
	quiet()
	var at := open_floor()
	put(cc.sel, at)
	for i in aboard():
		if i != cc.sel:
			cc.crew[i]["apart"] = true
	push(Vector2(0, 1))
	await frames(2)
	push(Vector2.ZERO)
	put(cc.sel, at)
	await pass_t(150)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = cc.BATTLE.get_center() + Vector2(60, 10)
	cc._gui_3d(ev)
	d.rx.set_meta("test_hold", true)
	await frames(18)
	check("the button resting on the deck becomes a walk", d.hold and cc.box_from.x < 0.0)
	d.hold = false
	d.rx.remove_meta("test_hold")
	cc._gui_3d(ev)
	var mv := InputEventMouseMotion.new()
	mv.position = ev.position + Vector2(60, 40)
	mv.button_mask = MOUSE_BUTTON_MASK_LEFT
	cc._gui_3d(mv)
	await frames(30)
	check("a drag is still a box round the squad", not d.hold and cc.box_from.x >= 0.0)
	cc.box_from = Vector2(-1, -1)
	# the touch stick
	TouchPad.active = true
	TouchPad.stick = {"idx": 0, "origin": Vector2(100, 200), "pos": Vector2(190, 200), "engaged": true, "t": 0.0, "keys": []}
	check("the touch stick walks", d.want().x > 0.5, str(d.want()))
	TouchPad.stick = {}
	TouchPad.active = false

func _fight() -> void:
	await start("attack")
	cc._begin()
	cc.objective = "none"
	cc.offered = true
	var foe := -1
	for i in cc.crew.size():
		if int(cc.crew[i]["team"]) == 1 and not bool(cc.crew[i].get("captain", false)):
			if foe < 0:
				foe = i
			else:
				cc.crew[i]["stun"] = 99.0
	var at := open_floor()
	for i in aboard():
		put(i, at)
	put(foe, at + Vector2i(2, 0))
	cc.crew[foe]["hp"] = 5000.0
	cc.crew[foe]["hp_max"] = 5000.0
	for i in aboard():
		cc.crew[i]["hp"] = 5000.0
		cc.crew[i]["hp_max"] = 5000.0
	await pass_t(240)
	var u: Dictionary = d.me()
	check("standing still, the one you walk fights", String(u["act"]) in ["fight", "close_in", "held_ground", "grapple"], String(u["act"]))
	var p0: Vector2 = u["pos"]
	push(Vector2(-1, 0))
	await frames(30)
	push(Vector2.ZERO)
	check("pushed away, they walk away from it", Vector2(u["pos"]).x < p0.x - 0.2, "%s %s" % [p0, u["pos"]])
	check("the others fight for themselves", aboard().any(func(i): return i != cc.sel and String(cc.crew[i]["act"]) in ["fight", "close_in"]))
	var near: int = d.foe_near()
	await press(JOY_BUTTON_LEFT_SHOULDER)
	await frames(2)
	check("LB strikes (TwinStick)", d.arms.swing_cd > 0.0)
	await frames(70)
	near = d.foe_near()
	await press(JOY_BUTTON_A)
	check("A goes for the nearest enemy", near >= 0 and int(u.get("focus", -1)) == near, str(u.get("focus")))
	u["dodge_t"] = 0.0
	await press(JOY_BUTTON_X)
	check("X dodges", float(u.get("dodge_t", 0.0)) > 0.0)
	for stand in [[false, false], [true, true]]:              # an enemy on their feet is in the way; one who gave up is not
		cc.crew[foe]["yield"] = stand[0]
		put(foe, at + Vector2i(1, 0))
		put(cc.sel, at)
		push(Vector2(1, 0))
		for f in 50:
			d.step(1.0 / 60.0)
		push(Vector2.ZERO)
		check("an enemy who %s" % ("gave up lets you by" if stand[0] else "stands is in the way"), (Vector2(u["pos"]).x > at.x + 0.9) == stand[1], str(u["pos"]))
	cc.crew[foe]["yield"] = false
	check("in a fight the words say attack", String(d.here().get("what", "")) == "attack")

func _own_ship() -> void:
	await start("defend")
	cc._begin()
	check("on our own ship nobody leaves their post for you", d.who() >= 0 and not d.leading and d.fresh)
	quiet()
	var who: Array = aboard()
	var posts := {}
	for i in who:
		posts[i] = Vector2i(cc.crew[i]["tile"])
	push(Vector2(0, 1))
	await frames(20)
	push(Vector2(0, -1))
	await frames(20)
	push(Vector2.ZERO)
	await pass_t(200)
	check("... even while you walk", d.leading and who.all(func(i): return i == cc.sel or float(cc.crew[i]["move"]) <= 0.0))
	d.gather()
	await pass_t(60)
	check("TO ME calls them", who.any(func(i): return i != cc.sel and float(cc.crew[i]["move"]) > 0.0))
