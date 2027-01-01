extends RefCounted
## Walking a ruin by hand (owner, 27 Dec: "could not move 360 degrees with the controller, could not switch characters,
## did not know the way"). RuinExplore owns one of these.
##   - the left stick, the arrow keys, or a finger or mouse button held on the floor walk one person any way you point:
##     a gentle push walks, a full push runs; along a wall they slide, at a doorway they line up with it
##   - D-pad left / right (or 1–4) change who that is; the others follow by themselves and fight for themselves
##   - A does the sensible thing here (lift, trap, carving, statue, way out); fighting by hand is TwinStick.gd
##   - a gold arrow at their feet and the small map point to the nearest place nobody has looked at yet
## Everything is in tiles (2 m) unless it says metres.

const RuinGen = preload("res://src/sim/RuinGen.gd")
const Locomotion = preload("res://src/sim/Locomotion.gd")
const LightHall = preload("res://src/sim/LightHall.gd")
const RuinSigns = preload("res://src/scenes/RuinSigns.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const TwinStick = preload("res://src/scenes/TwinStick.gd")
const Tactics = preload("res://src/sim/Tactics.gd")

const WALL_GAP := 0.28            # how far off the middle of a tile you can stand when the next one is shut
const FOLLOW := 2.4               # the others come along when you are further off than this
const FOLLOW_FIGHT := 7.0         # ... and in a fight only when you have left them well behind
const RUN_PUSH := 0.75            # the stick pushed further than this runs

var rx                            # RuinExplore
var leading := false              # someone is being walked by hand: the rest follow (a click on the floor ends it)
var pushing := false              # this frame
var hands_t := 0.0                # seconds since the last push: right after one, they do not wander off to a fight
var hold := false                 # a finger or the left button went down on the floor
var hold_t := 0.0
var follow_t := 0.0
var way: Array = []               # the tiles to the next thing worth walking to
var way_what := ""
var way_t := 0.0
var menu: Control
var menu_paused := false

var tags := false                 # the place writes STUN and GLUED over heads itself
var arms                          # TwinStick: aiming, shooting, rolling, medkits

func _init(r) -> void:
	rx = r
	arms = TwinStick.new(self)

# --- what TwinStick asks of the place (BoardDrive answers for a boarding) ----------------------------------------
func able(u: Dictionary) -> bool:
	return up(u) and float(u["m"].get("stun", 0.0)) <= 0.0

func mm(u: Dictionary) -> Dictionary:
	return u["m"]

func at(u: Dictionary) -> Vector2:
	return u["pos"]

func figure(u: Dictionary):
	return u.get("spr", null)

func carry(u: Dictionary, by: Vector2) -> bool:
	u["path"] = []
	u["driven"] = true
	return slide(u, by)

func fight() -> bool:
	return rx._threat_seen()

func enemies() -> Array:
	return rx.foes.filter(func(f): return float(f["m"]["hp"]) > 0.0 and not bool(f["m"].get("yield", false)) and not bool(f.get("fled", false)))

func friends() -> Array:
	return rx.party.filter(func(p): return up(p))

func everyone_of_ours() -> Array:
	return rx.party

func in_view(u: Dictionary) -> bool:
	return int(u["m"]["team"]) == 0 or rx.fog.now.has(Vector2i(u["tile"]))

func nearest_foe() -> Dictionary:
	var k := foe_near()
	return rx.foes[k] if k >= 0 else {}

func low(tl: Vector2i) -> bool:
	return (rx.L.get("low", {}) as Dictionary).has(tl)

func cover_tile(tl: Vector2i) -> bool:
	return Tactics.in_cover(rx.L, tl)

func flies(a: Vector2i, b: Vector2i) -> bool:
	return rx.L["walk"].has(b) and (String(rx.L["walk"].get(a, "")) == String(rx.L["walk"][b]) or (rx.L["adj"].get(a, []) as Array).has(b))

func clear_to(u: Dictionary, v: Dictionary) -> bool:
	return rx.fog._line_clear(rx.L, u["tile"], v["tile"])

func no_gun(_m: Dictionary) -> bool:
	return false

func mods(m: Dictionary, f: Dictionary, gun: bool) -> Dictionary:
	return Tactics.hit_mods(rx.L, rx.fighters, m, f, gun)

func after_hit(_m: Dictionary, _f: Dictionary, _dmg: float, _gun: bool) -> void:
	pass

## the right stick is for aiming (not while it moves the pointer: a menu, the hall of light)
func stick_free() -> bool:
	return Pad.on() and Pad._menu() == null and not rx.in_hall()

func wall_hit(_m: Dictionary, _every: float) -> void:
	pass

func pop(u: Dictionary, text: String, col: Color) -> void:
	if not u.is_empty():
		rx.pops.append({"at": (u["spr"] as Node3D).position + Vector3(0, 2.4, 0), "text": text, "col": col, "life": 0.9})

func shake(k: float) -> void:
	rx.shake = maxf(rx.shake, k)

func fell(v: Dictionary) -> void:
	rx._felled(v)

func foe_of(m: Dictionary) -> Dictionary:
	var fi := int(m.get("foe_i", -1))
	if fi < 0 or fi >= rx.fighters.size():
		return {}
	for u in rx.party + rx.foes:
		if is_same(u["m"], rx.fighters[fi]) and float(u["m"]["hp"]) > 0.0:
			return u
	return {}

func px(p: Vector2, h: float) -> Vector2:
	return _at(p, h)

func hud_at() -> Vector2:
	return Vector2(160 if TouchPad.active else 222, rx.VIEW.end.y - 40.0)

func mends_itself() -> bool:
	return leading and not GameState.test_mode("--ruintest")

## whose gear the gear screen shows here
func wearers() -> Array:
	return rx.party.map(func(p): return p.get("src", {})).filter(func(s): return not s.is_empty())

func health_of(src: Dictionary) -> Array:
	for p in rx.party:
		if is_same(p.get("src", {}), src):
			return [maxf(0.0, float(p["m"]["hp"])), float(p["m"].get("hp_max", 100.0))]
	return [100.0, 100.0]

## a find on its card goes to whoever it suits. False: no card is up
func give_card() -> bool:
	for n in rx.get_children():
		if n.has_meta("lootcard") and (n as Control).visible and n.give_first():
			return true
	return false

## R on the keyboard, STRIKE on a phone: the card first, else a blow with the hand weapon
func strike() -> void:
	if not give_card():
		arms.strike()

## who is being driven
func me() -> Dictionary:
	if rx.party.is_empty():
		return {}
	return rx.party[rx.sel if rx.sel >= 0 and rx.sel < rx.party.size() else lead()]

## the first of the squad still standing (when nobody has been picked)
func lead() -> int:
	for k in rx.party.size():
		if up(rx.party[k]):
			return k
	return 0

static func up(p: Dictionary) -> bool:
	return float((p["m"] as Dictionary)["hp"]) > 0.0 and not bool((p["m"] as Dictionary).get("downed", false))

## D-pad left / right: the next one along who can walk
func switch(step: int) -> void:
	var n: int = rx.party.size()
	var k: int = rx.sel if rx.sel >= 0 else lead()
	for i in n:
		k = posmod(k + step, n)
		if up(rx.party[k]):
			break
	pick(k)

func pick(k: int) -> void:
	if k < 0 or k >= rx.party.size():
		return
	rx.sel = k
	(rx.party[k] as Dictionary)["path"] = []
	way_t = 0.0
	Sound.play("click", -10.0)

# --- which way ---------------------------------------------------------------------------------
## what the player is pushing, on the floor (tiles, x and y), length 0..1
func want() -> Vector2:
	var v: Vector2 = Pad.stick()
	if v == Vector2.ZERO:
		v = TouchPad.stick_vector()
	if v == Vector2.ZERO:
		v = Vector2(_key(KEY_RIGHT, KEY_D) - _key(KEY_LEFT, KEY_A), _key(KEY_DOWN, KEY_S) - _key(KEY_UP, KEY_W)).limit_length(1.0)
	if v != Vector2.ZERO:
		hold = false
		return v.rotated(-deg_to_rad(_yaw()))           # up the screen is away from the camera
	if hold and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not rx.has_meta("test_hold"):
		hold = false
	if hold and hold_t > 0.25 and not me().is_empty():
		var to: Vector2 = _pointer_floor() - Vector2(me()["pos"])
		return to.normalized() * clampf(to.length() / 3.0, 0.35, 1.0) if to.length() > 0.35 else Vector2.ZERO
	return Vector2.ZERO

static func _key(a: Key, b: Key) -> float:
	return 1.0 if Input.is_key_pressed(a) or Input.is_key_pressed(b) else 0.0

## what a boarding does its own way (BoardDrive.gd builds on this file): the view, who is in the way, what opens
func _yaw() -> float:
	return rx.yaw

func _pointer_floor() -> Vector2:
	return rx.floor_at(rx.pointer_at())

## where the enemies on their feet stand: nobody walks through them
func _bodies() -> Array:
	var out: Array = []
	for f in rx.foes:
		if float((f["m"] as Dictionary)["hp"]) > 0.0 and not bool((f["m"] as Dictionary).get("yield", false)):      # (someone who gave up lets you by)
			out.append(Vector2(f["pos"]))
	return out

## something round on this tile to walk round: its middle, or INF
func _post_on(tl: Vector2i) -> Vector2:
	return Vector2(tl) + rx.TERM_AT / Locomotion.TILE_M if rx.terminal_on(tl) else Vector2.INF

## pushing from tile a at tile b, square on or slanting: do they get through this frame?
func _through(a: Vector2i, b: Vector2i, _square: bool) -> bool:
	return open(a, b)

func open(a: Vector2i, b: Vector2i) -> bool:
	if not (rx.L["adj"].get(a, []) as Array).has(b):
		return false
	return not (rx.hall and LightHall.at(rx.hall.h, b) >= 0)

## one frame. Returns true when the one being driven came onto another tile.
func step(delta: float) -> bool:
	hold_t += delta
	hands_t += delta
	var u := me()
	pushing = false
	for p in rx.party:
		p["driven"] = false
	if u.is_empty():
		return false
	if leading and not up(u) and rx.party.any(func(p): return up(p)):      # the one you walked is down: the next one takes over
		switch(1)
		u = me()
		rx._say("%s takes over." % u["m"]["name"])
	var rolled: bool = arms.step(delta)
	if arms.roll_left > 0.0:
		pushing = true
		hands_t = 0.0
		return rolled
	if arms.busy():
		u["path"] = []
		hands_t = 0.0
	var v := want()
	if v == Vector2.ZERO or not up(u) or float(u["m"]["stun"]) > 0.0 or rx.recalling and v.length() < 0.3:
		return false
	pushing = true
	leading = true
	hands_t = 0.0
	rx.recalling = false                              # your hands on them: the recall and the walk to the lift are off
	if rx.has_meta("lift_wanted"):
		rx.remove_meta("lift_wanted")
	if rx.hall:
		rx.hall.job = {}
	u["path"] = []
	u["driven"] = true
	var m: Dictionary = u["m"]
	m["run"] = v.length() > RUN_PUSH
	var top := lerpf(0.7, Locomotion.WALK_MS, clampf(v.length() / RUN_PUSH, 0.0, 1.0)) if not bool(m["run"]) else Locomotion.RUN_MS
	if rx.L["hazards"].get(rx.L["walk"].get(u["tile"], ""), "") == "flood":
		top *= rx.RuinRules.FLOOD_SLOW
	var d := advance(m, delta, top, v)
	return slide(u, v.normalized() * d) or rolled

## a step in tiles. Aiming by hand they face where they aim and walk any way
func advance(m: Dictionary, delta: float, top: float, v: Vector2) -> float:
	if not arms.busy():
		m.erase("walk_face")
		return Locomotion.advance(m, delta * arms.quick(), top, v, 99.0) / Locomotion.TILE_M
	m["face"] = m.get("walk_face", v.normalized())
	var d := Locomotion.advance(m, delta * arms.quick(), top, v, 99.0) / Locomotion.TILE_M
	m["walk_face"] = m["face"]
	m["face"] = arms.aim
	return d

## move by d tiles, stopping short of walls and sliding along them
func slide(u: Dictionary, d: Vector2) -> bool:
	var was := Vector2i(u["tile"])
	for b0 in _bodies():                                # not through somebody
		var to: Vector2 = Vector2(b0) - Vector2(u["pos"])
		if to.length() < 0.55 and d.dot(to) > 0.0:
			d -= to.normalized() * d.dot(to.normalized())
	var pos := Vector2(u["pos"])
	var moved := d.length()
	for ax in ([0, 1] if absf(d.x) >= absf(d.y) else [1, 0]):
		var go: float = d[ax]
		if absf(go) < 0.00001:
			continue
		var side := 1 - int(ax)
		var c := Vector2i(roundi(pos.x), roundi(pos.y))
		var dir := Vector2i.ZERO
		dir[ax] = 1 if go > 0.0 else -1
		var off: float = pos[side] - c[side]
		var n := c + dir
		var room: float = (pos[ax] - c[ax]) * dir[ax]       # how far towards that side already
		var next: float = room + absf(go)
		if next > WALL_GAP and room <= 0.5:
			var clear := _through(c, n, absf(go) > absf(d[side]))
			if clear:                                        # line up with the opening before going through
				var lim := DOOR_LIM if door(c, n) else _limits(n, side)
				var fit := clampf(off, lim.x, lim.y)
				if absf(off - fit) > 0.02:
					pos[side] = c[side] + move_toward(off, fit, moved)
					if absf(off - fit) > moved + 0.02:       # (nearly there: on you go, so a slanting push never sticks)
						next = minf(next, maxf(room, WALL_GAP))
			else:
				next = minf(next, maxf(room, WALL_GAP))
				# pushing at the wall right beside a doorway: step across to it
				if absf(d[side]) < absf(go) * 0.6:
					for s in [1, -1]:
						var b := c
						b[side] += s
						if off * s > 0.12 and open(c, b) and open(b, b + dir):
							pos[side] += s * moved
							break
		pos[ax] = c[ax] + next * dir[ax]
	# never closer to a shut side than the gap: ease out, so nobody walks with a shoulder in the wall
	var t := Vector2i(roundi(pos.x), roundi(pos.y))
	if t != was and not open(was, t):                       # (a corner clipped on the slant: stay)
		var via := false
		for mid in [Vector2i(t.x, was.y), Vector2i(was.x, t.y)]:
			via = via or (open(was, mid) and open(mid, t))
		if not via:
			return false
	for ax in 2:
		var lim := _limits(t, ax)
		var off: float = pos[ax] - t[ax]
		pos[ax] = t[ax] + move_toward(off, clampf(off, lim.x, lim.y), moved + 0.002)
	for dv in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:      # in a doorway: between its posts
		if door(t, t + dv) and 0.5 - (pos - Vector2(t)).dot(Vector2(dv)) < 0.15:
			var sd := 1 if dv.x != 0 else 0
			var o2: float = pos[sd] - t[sd]
			pos[sd] = t[sd] + clampf(o2, DOOR_LIM.x, DOOR_LIM.y)
	var tm := _post_on(t)                                                       # round the terminal, not through it
	if pos.distance_to(tm) < 0.3:
		pos = tm + (pos - tm).normalized() * 0.3 if pos.distance_to(tm) > 0.01 else Vector2(t)
	u["pos"] = pos
	u["tile"] = t
	return t != was

const DOOR_LIM := Vector2(-0.16, 0.16)      # how far off the middle you may be in a doorway (tiles)
func door(a: Vector2i, b: Vector2i) -> bool:
	return rx.ruin_doors != null and rx.ruin_doors.doors.has(rx.RuinDoors.key_of(a, b))

## how far off the middle of tile c you may stand along an axis: (least, most)
func _limits(c: Vector2i, ax: int) -> Vector2:
	var a := Vector2i.ZERO
	a[ax] = 1
	return Vector2(-0.5 if open(c, c - a) else -WALL_GAP, 0.5 if open(c, c + a) else WALL_GAP)

# --- the others --------------------------------------------------------------------------------
## the rest of the squad come along behind whoever you walk
func follow(delta: float, threat: bool) -> void:
	follow_t -= delta
	if not leading or follow_t > 0.0 or rx.recalling or rx.party.size() < 2:
		return
	follow_t = 0.3
	var u := me()
	if not up(u):
		return
	for p in rx.party:
		if bool(p["m"].get("downed", false)) and not bool(p["m"].get("stable", false)) and not threat:
			return                                        # someone is bleeding: they see to that first
	var at := Vector2i(u["tile"])
	var taken := {at: true}
	for p in rx.party:
		if not is_same(p, u):
			taken[Vector2i(p["path"][-1]) if not (p["path"] as Array).is_empty() else Vector2i(p["tile"])] = true
	for p in rx.party:
		if is_same(p, u) or not up(p):
			continue
		var d := Vector2(p["pos"]).distance_to(Vector2(u["pos"]))
		if d < (FOLLOW_FIGHT if threat else FOLLOW):
			continue
		var path: Array = p["path"]
		if not path.is_empty() and Vector2(path[-1]).distance_to(Vector2(at)) < 1.6:
			continue                                      # already on the way to me
		var pth: Array = RuinGen.path(rx.L, p["tile"], at)
		if pth.size() < 2:
			continue
		pth.pop_back()                                   # beside me, not on me
		if pth.size() > 1 and taken.has(Vector2i(pth[-1])):
			pth.pop_back()
		if taken.has(Vector2i(pth[-1])) and pth.size() < 3:
			continue
		taken[Vector2i(pth[-1])] = true
		p["path"] = pth

## the others hurry when you do, or when they are being left behind
func hurry(p: Dictionary) -> bool:
	if not leading or is_same(p, me()) or (p["path"] as Array).is_empty():
		return false
	return bool(me()["m"].get("run", false)) and pushing or Vector2(p["pos"]).distance_to(Vector2(me()["pos"])) > 3.6

# --- which way next ------------------------------------------------------------------------------
## the nearest thing worth walking to over floor that has been seen, and the tiles that lead there
func find_way(delta: float) -> void:
	way_t -= delta
	if way_t > 0.0:
		return
	way_t = 0.4
	way = []
	way_what = ""
	var u := me()
	if u.is_empty():
		return
	var L: Dictionary = rx.L
	var from := Vector2i(u["tile"])
	var prev := {from: from}
	var q: Array = [from]
	var edge := Vector2i(-99, -99)
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for n in L["adj"].get(c, []):
			if not rx.fog.seen.has(n):
				if edge.x == -99:
					edge = c                             # somebody has yet to look past here
				continue
			if not prev.has(n):
				prev[n] = c
				q.append(n)
	var find := Vector2i(L["find"]["tile"])
	var goal := Vector2i(-99, -99)
	if bool(L["find"]["taken"]) and not (rx.station and not L["lift"].is_empty()):
		goal = rx.exit_tile
		way_what = "way out"
	elif not bool(L["find"]["taken"]) and prev.has(find):
		goal = find
		way_what = "the find"
	elif edge.x != -99:
		goal = edge
		way_what = "not explored yet"
	else:
		for lk in L["locks"]:
			if not bool(lk["open"]) and prev.has(Vector2i(lk["door"][0])):
				goal = lk["door"][0]
				way_what = "locked door"
		if goal.x == -99 and not L["lift"].is_empty() and prev.has(Vector2i(L["lift"]["tile"])):
			goal = L["lift"]["tile"]
			way_what = "lift"
	if goal.x == -99 or not prev.has(goal):
		way_what = ""
		return
	var c2 := goal
	while c2 != from:
		way.push_front(c2)
		c2 = prev[c2]
	if way.is_empty() and way_what == "not explored yet":
		for n in L["adj"].get(from, []):
			if not rx.fog.seen.has(n):
				way = [n]

# --- the controller ----------------------------------------------------------------------------------
var swallowed := {}
## a button of the controller while the ruin has it. True: it was for us.
func button(b: int, down: bool) -> bool:
	if not down:
		return swallowed.erase(b)
	if rx.in_hall() and b in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		return false                                       # the statues: Pad steps the pointer between them
	if rx.in_hall() and b in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		switch(1 if b == JOY_BUTTON_RIGHT_SHOULDER else -1)      # the D-pad is taken and there is nobody to fight: these change person
		return true
	if b == JOY_BUTTON_A and Pad.pointer_t > 0.0:
		return false                                       # the pointer is out: A clicks what it is on
	swallowed[b] = true
	match b:
		JOY_BUTTON_A: use()
		JOY_BUTTON_X: rx.dodge()
		JOY_BUTTON_Y:
			swallowed.erase(JOY_BUTTON_RIGHT_SHOULDER)          # (let go of while the screen is up, it would go on shooting)
			if not give_card():
				rx.open_gear()
		JOY_BUTTON_RIGHT_SHOULDER: pass                     # held: TwinStick shoots
		JOY_BUTTON_LEFT_SHOULDER: arms.strike()
		Pad.LT: rx.yaw_i -= 1                                # the view is on the triggers, the right stick only aims (owner, 1 Jan)
		Pad.RT: rx.yaw_i += 1
		JOY_BUTTON_BACK: rx.map_open = not rx.map_open
		JOY_BUTTON_START:
			swallowed.erase(JOY_BUTTON_RIGHT_SHOULDER)
			open_menu()
		JOY_BUTTON_B:
			if rx.map_open:
				rx.map_open = false
			elif rx.paused:
				rx.toggle_pause()
			else:
				arms.heal()
		JOY_BUTTON_LEFT_STICK: rx.zoom_to = 2.6 if rx.zoom_to < 2.0 else 1.6
		JOY_BUTTON_RIGHT_STICK: pass                         # pressed in by mistake while aiming: nothing
		JOY_BUTTON_DPAD_LEFT: switch(-1)
		JOY_BUTTON_DPAD_RIGHT: switch(1)
		JOY_BUTTON_DPAD_UP: grenade_near()                     # (welding: the Start menu)
		JOY_BUTTON_DPAD_DOWN: rx.deploy_sentry()
		_: swallowed.erase(b)
	return swallowed.has(b)

## A: what there is to do where they stand. Returns what it was (the words on screen use the same list).
func use() -> void:
	var w := here()
	if not fight():
		swallowed.erase(JOY_BUTTON_RIGHT_SHOULDER)              # (a puzzle may open)
	match w.get("what", ""):
		"attack": attack_near()
		"disarm": rx.disarm_nearest()
		"lift": rx.take_lift()
		"signs": RuinSigns.open_on(rx)
		"statue": Pad.step_to(rx.hall._to_screen(rx.hall._at3(rx.hall.h["st"][w["i"]]["at"], 1.1)) + rx.global_position)
		"exit": rx.exit_ruin()
		_: rx._say("Nothing to use here. %s" % ("The gold arrow leads on." if not way.is_empty() else "Start: everything you can do."))

func here() -> Dictionary:
	var u := me()
	if u.is_empty():
		return {}
	var at := Vector2i(u["tile"])
	if rx._threat_seen():
		return {"what": "attack", "text": "attack"}
	for tl in rx.L["traps"]:
		var tr: Dictionary = rx.L["traps"][tl]
		if bool(tr.get("spotted", false)) and not bool(tr["done"]) and Vector2(tl).distance_to(Vector2(at)) <= 1.6:
			return {"what": "disarm", "text": "disarm the trap"}
	if rx.in_hall():
		var bi := -1
		var bd := 9.0
		for i in (rx.hall.h["st"] as Array).size():
			var d := Vector2(rx.hall.h["st"][i]["at"]).distance_to(Vector2(u["pos"]))
			if d < bd:
				bd = d
				bi = i
		if bi >= 0:
			return {"what": "statue", "i": bi, "text": "choose a statue"}
	if not rx.L["lift"].is_empty() and RuinGen.manhattan(at, rx.L["lift"]["tile"]) <= 1:
		return {"what": "lift", "text": "take the lift down"}
	for s in rx.L.get("slabs", []):
		if RuinGen.manhattan(at, Vector2i(s["tile"])) <= 1:
			return {"what": "signs", "text": "read the carvings"}
	if at == Vector2i(rx.exit_tile) or (bool(rx.L["find"]["taken"]) and Vector2(at).distance_to(Vector2(rx.exit_tile)) <= 1.6):
		return {"what": "exit", "text": "leave"}
	return {}

## the nearest enemy in sight
func foe_near() -> int:
	var best := -1
	var bd := INF
	for k in rx.foes.size():
		var f: Dictionary = rx.foes[k]
		if float(f["m"]["hp"]) <= 0.0 or bool(f["m"].get("yield", false)) or not rx.fog.now.has(Vector2i(f["tile"])):
			continue
		var d := Vector2(f["pos"]).distance_to(Vector2(me()["pos"]))
		if d < bd:
			bd = d
			best = k
	return best

func attack_near() -> void:
	var k := foe_near()
	if k < 0:
		rx._say("No enemy in sight.")
		return
	hands_t = 99.0
	var u := me()
	u["path"] = RuinGen.path(rx.L, u["tile"], rx.foes[k]["tile"])
	if (u["path"] as Array).size() > 0:
		(u["path"] as Array).pop_back()
	rx._say("Attack %s!" % String(rx.foes[k]["m"]["name"]))

func grenade_near() -> void:
	var k := foe_near()
	if k < 0:
		rx._say("No enemy in sight to throw at.")
		return
	rx.throw_at(Vector2i(rx.foes[k]["tile"]))

# --- the menu (Start): every command as a button, and what the controller does -----------------------------------
func open_menu() -> void:
	if menu != null:
		close_menu()
		return
	menu_paused = rx.paused
	if not rx.paused:
		rx.toggle_pause()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.add_child(UI.label("THE RUIN WAITS", UI.GOLD, 11))
	var g := GridContainer.new()
	g.columns = 3
	for c in [["Go on", null], ["Map", func(): rx.map_open = true], ["Carvings and signs", func(): RuinSigns.open_on(rx)],
			["Disarm a trap", rx.disarm_nearest], ["Weld the door", rx.weld_nearest], ["Set the sentry gun", rx.deploy_sentry],
			["Take the lift", rx.take_lift], ["Everyone to me", gather], ["Next person", switch.bind(1)], ["Gear and stats", rx.open_gear], ["Use a medkit", arms.heal],
			["Fight speed: %s" % GameState.pace_name(), GameState.next_pace], ["Leave the ruin", rx.exit_ruin]]:
		var cb = c[1]
		g.add_child(UI.button(String(c[0]), func():
			close_menu()
			if cb != null:
				(cb as Callable).call(), 128))
	v.add_child(g)
	if Pad.on():
		for l in ["Left stick: walk, push further to run.   Right stick: aim.   RB (R1): shoot.   LB (L1): strike.   LT / RT (L2 / R2): turn the view.   Press the left stick: closer.",
				"A: use what is here.   X: roll.   B: medkit.   Y: gear.   View: map.   D-pad left, right: change person.   Up: grenade.   Down: sentry gun."]:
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
		rx.toggle_pause()

func gather() -> void:
	leading = true
	for p in rx.party:
		if not is_same(p, me()) and up(p):
			var pth: Array = RuinGen.path(rx.L, p["tile"], me()["tile"])
			if pth.size() > 1:
				pth.pop_back()
				p["path"] = pth

# --- what is drawn over the picture ---------------------------------------------------------------------------------
func _at(p: Vector2, h := 0.06) -> Vector2:
	var w: Vector3 = rx.deck.tile3(p) + Vector3(0, h, 0)
	return Vector2(-999, -999) if rx.cam.is_position_behind(w) else rx.cam.unproject_position(w) / float(rx.SS) + rx.VIEW.position

func _ring(cv: Control, p: Vector3, r: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for k in 25:
		var a := TAU * k / 24.0
		var q := p + Vector3(cos(a) * r, 0.05, sin(a) * r)
		if rx.cam.is_position_behind(q):
			return
		pts.append(rx.cam.unproject_position(q) / float(rx.SS) + rx.VIEW.position)
	cv.draw_polyline(pts, col, w, true)

func draw_over(cv: Control, font: Font) -> void:
	var u := me()
	if u.is_empty() or not rx.briefed:
		return
	for p in rx.party:
		if is_same(p, u) or not up(p):
			continue
		_ring(cv, (p["spr"] as Node3D).position, 0.45, Color(UI.LOGO, 0.45), 1.0)
	var at: Vector3 = (u["spr"] as Node3D).position
	_ring(cv, at, 0.55, UI.GOLD, 2.0)
	var head: Vector3 = at + Vector3(0, 2.75, 0)
	if not rx.cam.is_position_behind(head):
		var hp: Vector2 = rx.cam.unproject_position(head) / float(rx.SS) + rx.VIEW.position
		var nm := String(u["m"]["name"])
		var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		cv.draw_string_outline(font, hp + Vector2(-w * 0.5, 0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 4, Color(0, 0, 0, 0.8))
		cv.draw_string(font, hp + Vector2(-w * 0.5, 0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	arms.draw(cv, font)
	var h := here()
	if Pad.on() and not h.is_empty() and h["what"] != "attack" and rx.puzzle_box == null and menu == null:
		var tx := "A: " + String(h["text"])
		var tw := font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		var tp := Vector2(320.0 - tw * 0.5, rx.VIEW.end.y - 10.0)
		cv.draw_rect(Rect2(tp + Vector2(-6, -10), Vector2(tw + 12, 14)), Color(0.02, 0.06, 0.05, 0.85))
		cv.draw_string(font, tp, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.GOLD)
	if way.is_empty() or rx._threat_seen() or rx.in_hall():
		return
	# the arrow on the floor: towards the next tiles of the way, a step in front of their feet
	var here2 := Vector2(at.x, at.z) / 2.0 - Vector2(0.5, 0.5)
	var next := Vector2(way[mini(1, way.size() - 1)])
	var dir := next - here2
	if dir.length() < 0.2:
		return
	dir = dir.normalized()
	for k in 2:
		var c := here2 + dir * (0.62 + 0.26 * k + 0.05 * sin(rx.t * 4.0))
		var o := dir.orthogonal()
		cv.draw_colored_polygon(PackedVector2Array([_at(c + dir * 0.2), _at(c - dir * 0.02 + o * 0.17), _at(c + dir * 0.05), _at(c - dir * 0.02 - o * 0.17)]), Color(UI.GOLD, 0.95 - 0.3 * k))

const MINI := Rect2(520, 24, 114, 92)
## the small map: what has been seen, turned the way you look; gold squares are openings nobody has been through
func draw_mini(cv: Control, font: Font) -> void:
	if not rx.briefed or rx.fog.seen.is_empty():
		return
	var at := Rect2(Vector2(80, 24), MINI.size) if TouchPad.active else MINI      # a phone has STRIKE and SHOOT on the right
	cv.draw_rect(at, Color(0.02, 0.04, 0.06, 0.72))
	cv.draw_rect(at, Color(UI.GOLD, 0.5), false, 1.0)
	var quarter: float = deg_to_rad(rx.yaw_i * 90.0)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for tl in rx.fog.seen:
		var q := Vector2(tl).rotated(quarter)
		lo = lo.min(q)
		hi = hi.max(q)
	var s := minf(minf((at.size.x - 10) / (hi.x - lo.x + 1.0), (at.size.y - 10) / (hi.y - lo.y + 1.0)), 6.0)
	var mid := (lo + hi) * 0.5
	var put := func(p: Vector2) -> Vector2: return at.get_center() + (p.rotated(quarter) - mid) * s
	var edges: Array = []
	for tl in rx.fog.seen:
		var c: Vector2 = put.call(Vector2(tl))
		cv.draw_rect(Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), Color(0.5, 0.56, 0.62) if rx.fog.now.has(tl) else Color(0.32, 0.36, 0.42))
		for n in rx.L["adj"].get(tl, []):
			if not rx.fog.seen.has(n):
				edges.append(put.call(Vector2(n)))
	for e in edges:
		cv.draw_rect(Rect2(e - Vector2(1.5, 1.5), Vector2(3, 3)), Color(UI.GOLD, 0.65 + 0.35 * sin(rx.t * 4.0)))
	for lk in rx.L["locks"]:
		if not bool(lk["open"]) and rx.fog.seen.has(Vector2i(lk["door"][0])):
			cv.draw_rect(Rect2(put.call((Vector2(lk["door"][0]) + Vector2(lk["door"][1])) * 0.5) - Vector2(2, 2), Vector2(4, 4)), UI.DANGER)
	var ex: Vector2 = put.call(Vector2(rx.exit_tile))
	cv.draw_rect(Rect2(ex - Vector2(2, 2), Vector2(4, 4)), UI.LOGO)
	if rx.fog.seen.has(Vector2i(rx.L["find"]["tile"])) and not bool(rx.L["find"]["taken"]):
		cv.draw_circle(put.call(Vector2(rx.L["find"]["tile"])), 2.5, Color(1, 0.95, 0.6))
	for f in rx.foes:
		if (f["spr"] as Node3D).visible and float(f["m"]["hp"]) > 0.0:
			cv.draw_circle(put.call(Vector2(f["pos"])), 2.0, UI.DANGER)
	for p in rx.party:
		cv.draw_circle(put.call(Vector2(p["pos"])), 1.8, UI.LOGO if up(p) else UI.DANGER)
	var u := me()
	var a: Vector2 = put.call(Vector2(u["pos"]))
	var fw := Vector2(u["m"].get("face", Vector2(0, -1))).rotated(quarter).normalized()
	cv.draw_colored_polygon(PackedVector2Array([a + fw * 5.0, a - fw * 3.0 + fw.orthogonal() * 3.0, a - fw * 3.0 - fw.orthogonal() * 3.0]), UI.GOLD)
	if way_what != "":
		cv.draw_string(font, Vector2(at.position.x + 3, at.end.y + 8), "next: " + way_what, HORIZONTAL_ALIGNMENT_LEFT, at.size.x, 6, UI.GOLD)
