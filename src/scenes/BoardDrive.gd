extends "res://src/scenes/RuinDrive.gd"
## Walking a boarding by hand (owner, 28 Dec: "bring ruins style to boarding"). CloseCombat owns one of these; the
## walking itself, along walls and through doorways, is the ruins' (RuinDrive).
##   - the left stick, the arrow keys, the touch stick, or the mouse button held on the deck walk one person any way
##   - D-pad left / right, Tab, NEXT or 1–8 change who that is; the rest come along and fight for themselves
##   - every order still works: HOLD keeps the others where they are, TO ME calls them, several picked and sent
##     somewhere go there and stay; on a controller View stops the clock and the stick moves the order pointer
## On our own ship the others keep their posts and answer the alarm themselves until TO ME calls them.
## rx is CloseCombat here, and everybody is one dictionary: rx.crew[i].

const ShipLayout = preload("res://src/sim/ShipLayout.gd")

var fresh := false                # picked for the player at the start and not touched yet
var called := false               # on our own ship: TO ME was given
var dt := 0.0
var doors := {}

func _init(cc) -> void:
	super(cc)
	tags = true
	for dr in rx.lay[rx.one_ship]["doors"]:
		doors[ShipLayout.dkey(Vector2i(dr[0]), Vector2i(dr[1]))] = true

# --- what TwinStick asks ------------------------------------------------------------------------------------------
func able(u: Dictionary) -> bool:
	for k in ["stun", "glue", "down", "pin", "cut", "crawl"]:
		if float(u.get(k, 0.0)) > 0.0:
			return false
	return float(u["hp"]) > 0.0

func mm(u: Dictionary) -> Dictionary:
	return u

func figure(u: Dictionary):
	return rx.v3.crew_spr.get(rx.crew.find(u), null) if rx.v3 else null

func carry(u: Dictionary, by: Vector2) -> bool:
	return slide(u, by)

func fight() -> bool:
	return who() >= 0 and foe_near() >= 0

func enemies() -> Array:
	return rx.crew.filter(func(m): return int(m["team"]) == 1 and float(m["hp"]) > 0.0 and int(m["ship"]) == rx.one_ship and float(m["fly"]) <= 0.0 \
		and not bool(m.get("yield", false)) and not bool(m.get("fled", false)) and not bool(m.get("prisoner", false)))

func friends() -> Array:
	return rx.crew.filter(func(m): return can(rx.crew.find(m)))

func everyone_of_ours() -> Array:
	return rx.crew.filter(func(m): return int(m["team"]) == 0 and int(m["ship"]) == rx.one_ship)

func in_view(u: Dictionary) -> bool:
	return int(u["team"]) == 0 or rx.shown(rx.crew.find(u))

func nearest_foe() -> Dictionary:
	var k := foe_near()
	return rx.crew[k] if k >= 0 else {}

func low(_tl: Vector2i) -> bool:
	return false

func cover_tile(tl: Vector2i) -> bool:
	return Tactics.in_cover(rx.lay[rx.one_ship], tl)

func flies(a: Vector2i, b: Vector2i) -> bool:
	return rx._clear(rx.one_ship, Vector2(a), Vector2(b))

func clear_to(u: Dictionary, v: Dictionary) -> bool:
	return rx._clear(rx.one_ship, u["pos"], v["pos"])

func no_gun(m: Dictionary) -> bool:            # an arc pistol with no air has nothing to carry the spark
	return bool(m["st"].get("arc", false)) and float(rx.sides[int(m["ship"])]["rooms"].get(String(m["room"]), {}).get("o2", 100.0)) < 15.0

func mods(m: Dictionary, f: Dictionary, gun: bool) -> Dictionary:
	return rx.hit_mods(m, f, gun)

func after_hit(m: Dictionary, f: Dictionary, dmg: float, gun: bool) -> void:
	rx.after_hit(m, f, dmg, gun)

func stick_free() -> bool:
	return Pad.on() and Pad._menu() == null and not rx.paused

func wall_hit(m: Dictionary, every: float) -> void:
	rx.stray(m, every)

func pop(u: Dictionary, text: String, col: Color) -> void:
	if not u.is_empty() and not text.begins_with("-"):       # (the numbers come from what is lost: _damage_pops)
		rx.pops.append({"i": rx.crew.find(u), "n": 0, "life": 0.9, "text": text, "col": col})

func shake(k: float) -> void:
	if rx.v3:
		rx.v3.shake = maxf(rx.v3.shake, k)

func fell(v: Dictionary) -> void:
	rx.felled(v)

func foe_of(m: Dictionary) -> Dictionary:
	var fi := int(m.get("foe_i", -1))
	return rx.crew[fi] if fi >= 0 and fi < rx.crew.size() and float(rx.crew[fi]["hp"]) > 0.0 else {}

func hud_at() -> Vector2:
	return Vector2(160 if TouchPad.active else 222, rx.BATTLE.end.y - 40.0)

func mends_itself() -> bool:
	return false                                 # (CloseCombat does that for everybody)

func wearers() -> Array:
	var out: Array = []
	for i in rx.crew.size():
		if int(rx.crew[i]["team"]) == 0 and not rx.source_of(i).is_empty():
			out.append(rx.source_of(i))
	return out

func health_of(src: Dictionary) -> Array:
	for i in rx.crew.size():
		if int(rx.crew[i]["team"]) == 0 and is_same(rx.source_of(i), src):
			return [maxf(0.0, float(rx.crew[i]["hp"])), float(rx.crew[i].get("hp_max", 100.0))]
	return [100.0, 100.0]

## the fight begins: somebody is in your hands from the start
func start() -> void:
	if rx.sel < 0 and lead() >= 0:
		rx._set_squad([lead()])
		fresh = true
	leading = rx.one_ship == 1

# --- who -----------------------------------------------------------------------------------------
func can(i: int) -> bool:
	if i < 0 or i >= rx.crew.size():
		return false
	var m: Dictionary = rx.crew[i]
	return int(m["team"]) == 0 and float(m["hp"]) > 0.0 and not bool(m.get("downed", false)) and int(m["ship"]) == rx.one_ship \
		and float(m["fly"]) <= 0.0 and not bool(m.get("prisoner", false))

func who() -> int:
	return rx.sel if can(rx.sel) else -1

func me() -> Dictionary:
	return rx.crew[who()] if who() >= 0 else {}

## the one you are walking, while you are
func led(i: int) -> bool:
	return leading and i == rx.sel and can(i)

func lead() -> int:
	for i in rx.crew.size():
		if can(i):
			return i
	return -1

func switch(step: int) -> void:
	var n: int = rx.crew.size()
	var k: int = rx.sel if rx.sel >= 0 else (-1 if step > 0 else 0)
	for i in n:
		k = posmod(k + step, n)
		if can(k):
			pick(k)
			return

func pick(k: int) -> void:
	if not can(k):
		return
	fresh = false
	rx._set_squad([k])
	way_t = 0.0
	Sound.play("click", -10.0)

## the player gave an order to these: several sent somewhere go there and stay; one alone is the one you walk
func ordered(units: Array) -> void:
	fresh = false
	for i in units:
		rx.crew[i]["apart"] = units.size() > 1
	if units.size() > 1:
		leading = false
	hands_t = 99.0

## who HOLD and RETREAT speak to: the squad picked, or everyone when it is only the one you walk
func others(and_me: bool) -> Array:
	var out: Array = []
	for i in rx.crew.size():
		if can(i) and (and_me or i != rx.sel):
			out.append(i)
	return out

# --- the deck ----------------------------------------------------------------------------------------
func _yaw() -> float:
	return rx.v3.yaw

func _pointer_floor() -> Vector2:
	return rx.v3.floor_tile(rx.get_local_mouse_position())

func _bodies() -> Array:
	var out: Array = []
	for m in rx.crew:
		if int(m["team"]) == 1 and float(m["hp"]) > 0.0 and int(m["ship"]) == rx.one_ship and float(m["fly"]) <= 0.0 \
				and not bool(m.get("yield", false)) and not bool(m.get("fled", false)) and float(m["stun"]) < 100.0:      # (someone who gave up lets you by)
			out.append(Vector2(m["pos"]))
	return out

func _post_on(_tl: Vector2i) -> Vector2:
	return Vector2.INF

func _next(a: Vector2i, b: Vector2i) -> bool:
	return (rx.lay[rx.one_ship]["adj"].get(a, []) as Array).has(b)

func open(a: Vector2i, b: Vector2i) -> bool:
	return _next(a, b) and not rx.gate_shut(me(), a, b)

## at a shut door, facing it: they cut it, swipe a card or work the lock, as when they are sent through
func _through(a: Vector2i, b: Vector2i, square: bool) -> bool:
	if not _next(a, b):
		return false
	if not rx.gate_shut(me(), a, b):
		return true
	return square and not rx._gate(me(), a, b, dt)

func door(a: Vector2i, b: Vector2i) -> bool:
	return doors.has(ShipLayout.dkey(a, b))

func want() -> Vector2:
	return super()

## the left button resting on the deck: they walk to it (moved at once, it is a box round the squad instead)
func _resting() -> void:
	if rx.box_from.x < 0.0 or hold:
		return
	if rx.box_from.distance_to(rx.box_to) > 5.0:
		hold_t = -1.0e9                                     # a box: not a walk, however long it takes
	elif hold_t > 0.25:
		rx.box_from = Vector2(-1, -1)
		hold = true

func step(delta: float) -> bool:
	hold_t += delta
	hands_t += delta
	dt = delta
	pushing = false
	_resting()
	if who() < 0 and lead() < 0:
		return false
	if who() < 0 and leading:                                  # the one you walked is down: the next one takes over
		pick(lead())
		rx._say("%s takes over." % me()["name"])
	if who() < 0 and (Pad.stick() != Vector2.ZERO or TouchPad.stick_vector() != Vector2.ZERO or hold or _keys()):
		pick(lead())
	var rolled: bool = arms.step(delta)
	if who() >= 0 and (arms.roll_left > 0.0 or arms.busy()):
		_take(me())
		hands_t = 0.0
		if arms.roll_left > 0.0:
			pushing = true
			_stand_in(me())
			return rolled
	var v := want()
	if v == Vector2.ZERO or who() < 0:
		if arms.busy() and who() >= 0:
			_stand_in(me())
		return rolled
	var m := me()
	for k in ["stun", "glue", "down", "pin", "cut"]:
		if float(m.get(k, 0.0)) > 0.0:
			return false
	if not leading or fresh:
		for i in rx.squad:                                      # whoever is picked with you comes with you
			rx.crew[i]["apart"] = false
	pushing = true
	leading = true
	fresh = false
	hands_t = 0.0
	_take(m)
	m["gun_on"] = arms.busy()
	if float(m.get("crawl", 0.0)) > 0.0:
		m["crawl"] = maxf(0.0, float(m["crawl"]) - delta)
		Locomotion.stop(m)
		return false
	var at := Vector2i(Vector2(m["pos"]).round())                # (a dodge or a step in a fight moved them)
	if rx.lay[rx.one_ship]["walk"].has(at):
		m["tile"] = at
	else:
		m["pos"] = Vector2(m["tile"])
	m["run"] = v.length() > RUN_PUSH
	var top := lerpf(0.7, Locomotion.WALK_MS, clampf(v.length() / RUN_PUSH, 0.0, 1.0)) if not bool(m["run"]) else Locomotion.RUN_MS
	var d := advance(m, delta, top * rx._pace_k(m), v)
	var on := slide(m, v.normalized() * d)
	if bool(m["cutting"]) or float(m.get("crawl", 0.0)) > 0.0:
		Locomotion.stop(m)
	_stand_in(m)
	return on or rolled

## by hand from here on: whatever they were told or doing is off
func _take(m: Dictionary) -> void:
	if bool(m.get("hold", false)):
		m["hold"] = false
		m["stance"] = "attack"
	m["path"] = []
	m["queue"] = []
	m["move"] = 0.0
	m["focus"] = -1
	m["xfer"] = false
	m["strike"] = null
	m["cutting"] = false
	m["order_t"] = rx.t
	m.erase("step_to")

func _stand_in(m: Dictionary) -> void:
	m["dest"] = m["tile"]
	var rn: String = rx._room_near(rx.one_ship, m["tile"])
	if rn != String(m["room"]):
		m["room"] = rn
		m["entered_t"] = rx.t
	m["to_room"] = m["room"]

func _keys() -> bool:
	for k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_W, KEY_A, KEY_S, KEY_D]:
		if Input.is_key_pressed(k):
			return true
	return false

# --- the others ------------------------------------------------------------------------------------------
func comes(i: int) -> bool:
	if not can(i) or i == rx.sel or rx.one_ship == 0 and not called:
		return false
	var m: Dictionary = rx.crew[i]
	if bool(m.get("hold", false)) or bool(m.get("apart", false)) or m.has("crate"):
		return false
	for k in ["stun", "glue", "down", "pin", "cut", "crawl"]:
		if float(m.get(k, 0.0)) > 0.0:
			return false
	var fc := int(m.get("focus", -1))
	return fc < 0 or float(rx.crew[fc]["hp"]) <= 0.0            # told to fight somebody: let them

func threat() -> bool:
	for i in rx.crew.size():
		if can(i) and not (rx.crew[i].get("contact", []) as Array).is_empty():
			return true
	return false

func follow(delta: float, fight: bool) -> void:
	follow_t -= delta
	if not leading or follow_t > 0.0 or who() < 0:
		return
	follow_t = 0.3
	for m in rx.crew:
		if int(m["team"]) == 0 and rx._needs_help(m) and not fight:
			return                                              # someone is bleeding: they see to that first
	var u := me()
	var side: int = rx.one_ship
	var at := Vector2i(u["tile"])
	var taken := {at: true}
	for i in rx.crew.size():
		var o: Dictionary = rx.crew[i]
		if i != rx.sel and int(o["ship"]) == side and float(o["hp"]) > 0.0:
			taken[Vector2i(o["path"][-1]) if not (o["path"] as Array).is_empty() else Vector2i(o["tile"])] = true
	for i in rx.crew.size():
		if not comes(i):
			continue
		var m: Dictionary = rx.crew[i]
		var d := Vector2(m["pos"]).distance_to(Vector2(u["pos"]))
		if d < (FOLLOW_FIGHT if fight else FOLLOW):
			continue
		var path: Array = m["path"]
		if not path.is_empty():
			m["run"] = _hurry_up(m, d) or fight
			if Vector2(path[-1]).distance_to(Vector2(at)) < 2.3:
				continue                                          # already on the way to me
		var pth: Array = rx._path(side, m["tile"], at)
		if pth.size() < 2:
			continue
		pth.pop_back()                                            # beside me, not on me
		while not pth.is_empty() and taken.has(Vector2i(pth[-1])):
			pth.pop_back()
		if pth.is_empty() or Vector2(pth[-1]).distance_to(Vector2(at)) > d - 0.7:
			continue                                              # as near as there is room for
		taken[Vector2i(pth[-1])] = true
		rx._go(i, side, rx._room_near(side, Vector2i(pth[-1])))
		m["dest"] = pth[-1]
		m["path"] = pth
		m["move"] = 1.0
		m["run"] = _hurry_up(m, d) or fight

func _hurry_up(_m: Dictionary, d: float) -> bool:
	return bool(me().get("run", false)) and pushing or d > 3.6

## TO ME: everyone, whatever they were told before
func gather() -> void:
	if who() < 0:
		if lead() < 0:
			return
		pick(lead())
	fresh = false
	leading = true
	called = true
	follow_t = 0.0
	if rx.squad.size() > 1:
		rx._set_squad([rx.sel])
	for i in others(false):
		var m: Dictionary = rx.crew[i]
		if bool(m.get("hold", false)) or bool(m.get("apart", false)):
			m["stance"] = "attack"
		m["hold"] = false
		m["apart"] = false
		m["focus"] = -1
		m["queue"] = []
	rx._say("Everyone to %s." % me()["name"])

func stay() -> void:
	rx.order_hold(others(false))

# --- which way next --------------------------------------------------------------------------------------------
func find_way(delta: float) -> void:
	way_t -= delta
	if way_t > 0.0:
		return
	way_t = 0.4
	way = []
	way_what = ""
	if not leading or who() < 0 or rx.v3.fog == null:
		return
	var L: Dictionary = rx.lay[rx.one_ship]
	var seen: Dictionary = rx.v3.fog.seen
	var from := Vector2i(me()["tile"])
	var goal := Vector2i(-99, -99)
	if rx.one_ship == 0:                                       # our own ship: the nearest boarder anyone can see
		var bd := INF
		for i in rx.crew.size():
			var m: Dictionary = rx.crew[i]
			if int(m["team"]) == 1 and float(m["hp"]) > 0.0 and rx.shown(i) and Vector2(m["pos"]).distance_to(Vector2(from)) < bd:
				bd = Vector2(m["pos"]).distance_to(Vector2(from))
				goal = m["tile"]
		way_what = "boarders"
	elif rx.objective == "capture" and L["console"].has("BRIDGE"):
		if String(L["walk"].get(from, "")) == "BRIDGE":
			return
		goal = L["console"]["BRIDGE"]
		way_what = "their bridge"
	if goal.x == -99:
		way_what = ""
		return
	var prev := {from: from}
	var steps := {from: 0}
	var q: Array = [from]
	var qi := 0
	var edge := Vector2i(-99, -99)
	var beyond := Vector2i.ZERO
	var ed := INF
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for n in L["adj"].get(c, []):
			if not seen.has(n):
				# nobody has looked past here: the door codes say which way the bridge lies
				var cost := float(steps[c]) + 1.6 * Vector2(n).distance_to(Vector2(goal))
				if cost < ed:
					ed = cost
					edge = c
					beyond = n
			elif not prev.has(n):
				prev[n] = c
				steps[n] = int(steps[c]) + 1
				q.append(n)
	var to := goal if prev.has(goal) else edge
	if to.x == -99:
		way_what = ""
		return
	if to == edge and not prev.has(goal):
		way = [beyond]
	while to != from:
		way.push_front(to)
		to = prev[to]

# --- the controller ----------------------------------------------------------------------------------------------
func button(b: int, down: bool) -> bool:
	if not down:
		return swallowed.erase(b)
	swallowed[b] = true
	if rx.paused and b in [JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_B]:       # the clock stopped: the order pointer
		match b:
			JOY_BUTTON_A: rx._left_click(rx.pad_cursor, false)
			JOY_BUTTON_X: rx._left_click(rx.pad_cursor, true)
			JOY_BUTTON_B: rx._right_click(rx.pad_cursor)
		rx._build_keys()
		return true
	match b:
		JOY_BUTTON_A: use()
		JOY_BUTTON_X: arms.roll()
		JOY_BUTTON_Y:
			swallowed.erase(JOY_BUTTON_RIGHT_SHOULDER)          # (let go of while the screen is up, it would go on shooting)
			if not give_card():
				rx.open_gear()
		JOY_BUTTON_B: arms.heal()
		JOY_BUTTON_RIGHT_SHOULDER: pass                     # held: TwinStick shoots
		JOY_BUTTON_LEFT_SHOULDER: arms.strike()
		Pad.LT: rx.v3.turn(-1)                               # the view is on the triggers, the right stick only aims (owner, 1 Jan)
		Pad.RT: rx.v3.turn(1)
		JOY_BUTTON_BACK: rx._toggle_pause()
		JOY_BUTTON_START:
			swallowed.erase(JOY_BUTTON_RIGHT_SHOULDER)
			open_menu()
		JOY_BUTTON_LEFT_STICK: rx.v3.zoom_to = 1.0 if rx.v3.zoom_to > 1.3 else 1.8
		JOY_BUTTON_RIGHT_STICK: pass                         # pressed in by mistake while aiming: nothing
		JOY_BUTTON_DPAD_LEFT: switch(-1)
		JOY_BUTTON_DPAD_RIGHT: switch(1)
		JOY_BUTTON_DPAD_UP: rx._flash()                       # (everyone to me: A with nobody to help or fight, or the Start menu)
		JOY_BUTTON_DPAD_DOWN: stay()
	return true

func pad_hint() -> String:
	if rx.paused:
		return "Clock stopped · Stick: pointer · A pick · B send or attack · X add · View: go on"
	return "R-stick aim · RB shoot · LB strike · X roll · B medkit · Y gear · LT/RT view · D-pad person · View orders · Start menu"

func here() -> Dictionary:
	if who() < 0:
		return {}
	if foe_near() >= 0:
		return {"what": "attack", "text": "attack"}
	for i in rx.crew.size():
		if int(rx.crew[i]["team"]) == 0 and int(rx.crew[i]["ship"]) == rx.one_ship and rx._needs_help(rx.crew[i]):
			return {"what": "help", "i": i, "text": "help %s" % rx.crew[i]["name"]}
	return {}

func use() -> void:
	var w := here()
	match w.get("what", ""):
		"attack": attack_near()
		"help":
			var o: Dictionary = rx.crew[w["i"]]
			var by: Vector2i = rx._beside(rx.one_ship, rx._zone(o), Vector2i(o["tile"]), me(), {})
			rx._go_to(rx.sel, o) if by.x < 0 else rx._move_tile(rx.sel, rx.one_ship, rx._zone(o), by)
			me()["run"] = true
		_: gather()

func foe_near() -> int:
	var best := -1
	var bd := INF
	if who() < 0:
		return -1
	for i in rx.crew.size():
		var f: Dictionary = rx.crew[i]
		if int(f["team"]) == 0 or float(f["hp"]) <= 0.0 or bool(f.get("yield", false)) or int(f["ship"]) != rx.one_ship or not rx.shown(i):
			continue
		var d := Vector2(f["pos"]).distance_to(Vector2(me()["pos"]))
		if d < bd:
			bd = d
			best = i
	return best

func attack_near() -> void:
	var k := foe_near()
	if k < 0:
		rx._say("No enemy in sight.")
		return
	hands_t = 99.0
	if rx._contact(me(), rx.crew[k]):                          # they can get at each other already
		me()["focus"] = k
		rx.v3.mark(rx.one_ship, Vector2(rx.crew[k]["pos"]), true)
		rx._say("%s: attack %s." % [me()["name"], rx.crew[k]["name"]])
	else:
		rx._attack([rx.sel], k)

# --- the menu ------------------------------------------------------------------------------------------------------
func open_menu() -> void:
	if menu != null:
		close_menu()
		return
	menu_paused = rx.paused
	if not rx.paused:
		rx._toggle_pause()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.add_child(UI.label("THE CLOCK IS STOPPED", UI.GOLD, 11))
	var g := GridContainer.new()
	g.columns = 3
	for c in [["Go on", null], ["Everyone to me", gather], ["The others hold", stay],
			["Attack the nearest", attack_near], ["Everyone fall back", func(): rx.order_retreat(others(true))], ["Change stance", func(): rx._cycle_stance(rx.sel)],
			["Seal this room", rx._seal], ["Line or wedge", rx.toggle_formation], ["Turn the view", func(): rx.v3.turn(1)],
			["Gear and stats", rx.open_gear], ["Use a medkit", arms.heal], ["Fight speed: %s" % GameState.pace_name(), GameState.next_pace]]:
		var cb = c[1]
		g.add_child(UI.button(String(c[0]), func():
			close_menu()
			if cb != null:
				(cb as Callable).call(), 128))
	v.add_child(g)
	if Pad.on():
		for l in ["Left stick: walk, push further to run.   Right stick: aim.   RB (R1): shoot.   LB (L1): strike.   LT / RT (L2 / R2): turn the view.   Press the left stick: closer.",
				"X: roll.   B: medkit.   Y: gear.   A: help or call everyone.   View: stop the clock and point.   D-pad left, right: change person.   Up: flash.   Down: the others hold."]:
			var lb := UI.label(l, UI.CREAM, 8)
			lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lb.custom_minimum_size = Vector2(400, 0)
			v.add_child(lb)
	var pc := PanelContainer.new()
	pc.add_child(v)
	pc.position = Vector2(104, 62)
	pc.add_to_group("pad_menu")
	rx.add_child(pc)
	menu = pc

func close_menu() -> void:
	if menu == null:
		return
	menu.queue_free()
	menu.hide()
	menu = null
	if rx.paused and not menu_paused:
		rx._toggle_pause()

# --- drawn over the picture ---------------------------------------------------------------------------------------------
func _at(p: Vector2, h := 0.06) -> Vector2:
	return rx.v3.world_to_screen(rx.one_ship, rx.v3.w3(rx.one_ship, p) + Vector3(0, h, 0))

func _ring(cv, p: Vector3, r: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for k in 25:
		var a := TAU * k / 24.0
		pts.append(rx.v3.world_to_screen(rx.one_ship, p + Vector3(cos(a) * r, 0.05, sin(a) * r)))
	cv.draw_polyline(pts, col, w, true)

func draw_over(cv, font: Font) -> void:
	if who() < 0 or not (leading or fresh) or not rx.v3.crew_spr.has(rx.sel) or rx.done != "":
		return
	var at: Vector3 = (rx.v3.crew_spr[rx.sel] as Node3D).global_position
	_ring(cv, at, 0.55, UI.GOLD, 2.0)
	arms.draw(cv, font)
	var h := here()
	if Pad.on() and not h.is_empty() and h["what"] != "attack" and not rx.paused:
		var tx := "A: " + String(h["text"])
		var tw := font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		var tp := Vector2(320.0 - tw * 0.5, rx.BATTLE.end.y - 18.0)
		cv.draw_rect(Rect2(tp + Vector2(-6, -10), Vector2(tw + 12, 14)), Color(0.02, 0.06, 0.05, 0.85))
		cv.draw_string(font, tp, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.GOLD)
	if way.is_empty() or not leading or threat():
		return
	var here2 := Vector2(me()["pos"])
	var dir := Vector2(way[mini(1, way.size() - 1)]) - here2
	if dir.length() < 0.2:
		return
	dir = dir.normalized()
	for k in 2:
		var c := here2 + dir * (0.62 + 0.26 * k + 0.05 * sin(rx.rt * 4.0))
		var o := dir.orthogonal()
		cv.draw_colored_polygon(PackedVector2Array([_at(c + dir * 0.2), _at(c - dir * 0.02 + o * 0.17), _at(c + dir * 0.05), _at(c - dir * 0.02 - o * 0.17)]), Color(UI.GOLD, 0.95 - 0.3 * k))

const MAP_AT := Rect2(532, 38, 104, 78)
## the small map: the deck as far as anyone has seen it, turned the way you look
func draw_mini(cv, font: Font) -> void:
	if not leading or who() < 0 or rx.v3.fog == null or rx.done != "":
		return
	var seen: Dictionary = rx.v3.fog.seen
	if seen.is_empty():
		return
	var MAP := Rect2(Vector2(80, 38), MAP_AT.size) if TouchPad.active else MAP_AT      # a phone has its buttons up the right side
	cv.draw_rect(MAP, Color(0.02, 0.04, 0.06, 0.72))
	cv.draw_rect(MAP, Color(UI.GOLD, 0.5), false, 1.0)
	var quarter := deg_to_rad(rx.v3.yaw_i * 90.0)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for tl in seen:
		var q := Vector2(tl).rotated(quarter)
		lo = lo.min(q)
		hi = hi.max(q)
	var s := minf(minf((MAP.size.x - 10) / (hi.x - lo.x + 1.0), (MAP.size.y - 10) / (hi.y - lo.y + 1.0)), 5.0)
	var mid := (lo + hi) * 0.5
	var put := func(p: Vector2) -> Vector2: return MAP.get_center() + (p.rotated(quarter) - mid) * s
	for tl in seen:
		cv.draw_rect(Rect2(put.call(Vector2(tl)) - Vector2(s, s) * 0.5, Vector2(s, s)), Color(0.5, 0.56, 0.62) if rx.v3.fog.now.has(tl) else Color(0.32, 0.36, 0.42))
	if not way.is_empty():
		cv.draw_rect(Rect2(put.call(Vector2(way[-1])) - Vector2(2, 2), Vector2(4, 4)), Color(UI.GOLD, 0.65 + 0.35 * sin(rx.rt * 4.0)))
	for i in rx.crew.size():
		var m: Dictionary = rx.crew[i]
		if int(m["ship"]) == rx.one_ship and float(m["fly"]) <= 0.0 and rx.shown(i) and (int(m["team"]) == 0 or float(m["hp"]) > 0.0):
			cv.draw_circle(put.call(Vector2(m["pos"])), 1.8, UI.DANGER if int(m["team"]) == 1 or float(m["hp"]) <= 0.0 else UI.LOGO)
	var a: Vector2 = put.call(Vector2(me()["pos"]))
	var fw := Vector2(me().get("face", Vector2(0, -1))).rotated(quarter).normalized()
	cv.draw_colored_polygon(PackedVector2Array([a + fw * 5.0, a - fw * 3.0 + fw.orthogonal() * 3.0, a - fw * 3.0 - fw.orthogonal() * 3.0]), UI.GOLD)
	if way_what != "":
		cv.draw_string(font, Vector2(MAP.position.x + 3, MAP.end.y + 8), "arrow: " + way_what, HORIZONTAL_ALIGNMENT_LEFT, MAP.size.x, 6, UI.GOLD)
