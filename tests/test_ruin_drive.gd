extends Node
## Walking a ruin with a controller: any direction, never through a wall, changing person, the others follow,
## the way ahead, how many go in, and walls that stay put. godot --headless --path . --fixed-fps 60 res://tests/test_ruin_drive.tscn
var bad := 0
var n := 0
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

func push(v: Vector2) -> void:
	Pad.fake_axes[JOY_AXIS_LEFT_X] = v.x
	Pad.fake_axes[JOY_AXIS_LEFT_Y] = v.y

func open_ruin(world: String, rooms: int, ly: float, more := {}):
	GameState.ctx = {"ruin": {"world": world, "kind": "federation", "rooms": rooms, "dist_ly": ly}, "ruin_return": {"scene": "RoverSurface", "world": "mars", "site": Vector2(0.4, 0.5)}}
	(GameState.ctx["ruin"] as Dictionary).merge(more, true)
	var rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(rx)
	await frames(3)
	return rx

func _ready() -> void:
	GameState.new_game()
	GameState.testing = false             # the briefing is part of this (--boardtest keeps saves in the test slot)
	GameState.auto_pause = false
	Pad.fake = true
	var s = GameState.ship
	while s.crew.size() < 7:
		var extra: Dictionary = (s.crew[0] as Dictionary).duplicate(true)
		extra["name"] = "Marine%d" % s.crew.size()
		s.crew.append(extra)
	for m in s.crew:
		m["state"] = "ok"
	# how many go in
	for c in [["near", 9, 0.0, 2], ["near_big", 18, 0.0, 3], ["mid", 9, 8.0, 3], ["far", 9, 14.0, 4], ["far_big", 20, 14.0, 4]]:
		var r = await open_ruin(c[0], c[1], c[2])
		r.begin()
		check("%s: %d go in" % [c[0], c[3]], r.party.size() == c[3], str(r.party.size()))
		check("... with somebody in your hands", r.sel == 0)
		r.queue_free()
		await frames(2)
	# the briefing: full means swap
	var rx = await open_ruin("mars", 12, 14.0)
	check("the briefing is a menu for the controller", Pad._menu() == rx.briefing)
	var mi := -1
	for k in rx.party.size():
		if String(rx.party[k]["m"]["name"]) == "Marine6":
			mi = k
	for b in rx.briefing.find_children("*", "Button", true, false):
		if (b as Button).text.contains("Marine6"):
			(b as Button).pressed.emit()
	check("picking a fifth makes room for them", rx.party.size() - rx.left_behind.size() == 4 and not rx.left_behind.has(mi), str(rx.left_behind))
	rx.begin()
	for f in rx.foes:
		f["m"]["hp"] = 0.0
	for tl in rx.L["traps"]:
		rx.L["traps"][tl]["done"] = true
	for lk in rx.L["locks"]:
		rx.RuinRules.open_lock(rx.L, lk)
	await frames(5)
	# every direction, from the middle of the biggest room
	var room := "R1"
	for rn in rx.L["tiles"]:
		if rn != "HALL" and (rx.L["tiles"][rn] as Array).size() > (rx.L["tiles"][room] as Array).size():
			room = rn
	var best: Vector2i = rx.L["console"][room]
	var bn := -1
	for tl in rx.L["tiles"][room]:
		var k := 0
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				k += int(String(rx.L["walk"].get(Vector2i(tl) + Vector2i(dx, dy), "")) == room)
		if k > bn:
			bn = k
			best = tl
	rx._put_squad(best)
	await frames(30)
	var u: Dictionary = rx.drive.me()
	for k in 12:
		u["pos"] = Vector2(best)
		u["tile"] = best
		var a := TAU * k / 12.0
		u["m"]["face"] = Vector2.from_angle(a)
		push(Vector2.from_angle(a))
		await frames(16)
		push(Vector2.ZERO)
		var went: Vector2 = Vector2(u["pos"]) - Vector2(best)
		check("the stick at %d degrees walks that way" % (k * 30), went.length() > 0.12 and absf(went.angle_to(Vector2.from_angle(a))) < 0.12, "%s %s" % [went, rad_to_deg(went.angle())])
		await frames(12)
	# turned view: up the stick is still up the screen
	rx.yaw_i = 1
	await frames(90)
	u["pos"] = Vector2(best)
	u["tile"] = best
	push(Vector2(0, -1))
	await frames(20)
	push(Vector2.ZERO)
	var w2: Vector2 = Vector2(u["pos"]) - Vector2(best)
	check("with the view turned, up is up the screen", w2.x < -0.1 and absf(w2.y) < 0.05, str(w2))
	rx.yaw_i = 0
	await frames(60)
	# never into a wall: two minutes of wild stick, at speed
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var out := 0
	var through := 0
	var tiles := {}
	var was: Vector2i = u["tile"]
	for k in 160:
		push(Vector2.from_angle(rng.randf() * TAU))
		for i in 40:
			await get_tree().process_frame
			var p: Vector2 = u["pos"]
			var tl := Vector2i(roundi(p.x), roundi(p.y))
			tiles[tl] = true
			if not rx.L["walk"].has(tl):
				out += 1
			if tl != was and not (rx.L["adj"].get(was, []) as Array).has(tl):
				var ok := false
				for mid in rx.L["adj"].get(was, []):
					ok = ok or (rx.L["adj"].get(mid, []) as Array).has(tl)
				through += int(not ok)
			was = tl
	push(Vector2.ZERO)
	check("wild stick: never off the floor", out == 0, str(out))
	check("wild stick: never through a wall", through == 0, str(through))
	check("wild stick: they get about (doorways do not stop them)", tiles.size() > 25, str(tiles.size()))
	await frames(420)
	var far := 0.0
	for p in rx.party:
		far = maxf(far, Vector2(p["pos"]).distance_to(Vector2(u["pos"])))
	check("the others keep up", far < 3.5, str(far))
	# the way ahead leads somewhere new, every time, until all of it has been seen
	var hops := 0
	while rx.drive.way_what == "not explored yet" and hops < 80:
		hops += 1
		var before: int = rx.fog.seen.size()
		var way: Array = rx.drive.way.duplicate()
		if way.is_empty():
			break
		u["tile"] = way[-1]
		u["pos"] = Vector2(way[-1])
		rx._look()
		if rx.fog.seen.size() == before:                       # right at the edge: a step on
			for m in rx.L["adj"][u["tile"]]:
				if not rx.fog.seen.has(m):
					u["tile"] = m
					u["pos"] = Vector2(m)
			rx._look()
		rx.drive.way_t = 0.0
		await frames(2)
	check("following the arrow finds the whole ruin or the find", rx.drive.way_what in ["the find", "way out", "lift"], "%s after %d, %d of %d seen" % [rx.drive.way_what, hops, rx.fog.seen.size(), rx.L["walk"].size()])
	# changing person
	var a0: int = rx.sel
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check("RB: the next person", rx.sel == posmod(a0 + 1, rx.party.size()), str(rx.sel))
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check("LB: back again", rx.sel == a0)
	rx.party[1]["m"]["hp"] = 0.0
	await frames(3)
	rx.sel = 0
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check("somebody who is down is passed over", rx.sel == 2, str(rx.sel))
	# walls: the same ones stay low wherever you walk
	await frames(90)
	var key := "env_info"
	var info: Dictionary = rx.kit_info if not rx.kit_info.is_empty() else rx.deck.get_meta(key)
	var h0: Array = info["walls"].map(func(w): return snappedf(float(w["h"]), 0.05))
	push(Vector2(1, 0.3))
	await frames(150)
	push(Vector2.ZERO)
	var h1: Array = info["walls"].map(func(w): return snappedf(float(w["h"]), 0.05))
	check("walls do not change as you walk", h0 == h1)
	check("some walls are low, most are up, none are gone", h0.has(1.0) and h0.min() > 0.3 and h0.min() < 0.5, str(h0.min()))
	# start: the menu, every command, and back
	await press(JOY_BUTTON_START)
	check("Start: a menu, and the ruin waits", rx.drive.menu != null and rx.paused and Pad._menu() == rx.drive.menu)
	await press(JOY_BUTTON_B)
	await frames(3)
	check("B: back to walking", (rx.drive.menu == null or not is_instance_valid(rx.drive.menu)) and not rx.paused, str(rx.paused))
	await press(JOY_BUTTON_BACK)
	check("View: the map", rx.map_open)
	await press(JOY_BUTTON_B)
	check("B shuts it", not rx.map_open)
	# down a lift: the same people
	var names: Array = rx.party.map(func(p): return p["m"]["name"])
	var carry := {}
	for nm in names:
		carry[nm] = {"hp": 80.0}
	rx.queue_free()
	await frames(2)
	rx = await open_ruin("mars", 12, 14.0, {"level": 2, "carry": carry})
	rx.begin()
	check("down the lift go the same people", rx.party.map(func(p): return p["m"]["name"]) == names, str(rx.party.map(func(p): return p["m"]["name"])))
	Pad.fake = false
	print("RESULT %d/%d ruin walking checks" % [n - bad, n])
	get_tree().quit(1 if bad else 0)
