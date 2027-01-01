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
	# (among the statues the D-pad picks statues, so there LB and RB do it)
	var next_b := JOY_BUTTON_RIGHT_SHOULDER if rx.in_hall() else JOY_BUTTON_DPAD_RIGHT
	var back_b := JOY_BUTTON_LEFT_SHOULDER if rx.in_hall() else JOY_BUTTON_DPAD_LEFT
	var a0: int = rx.sel
	await press(next_b)
	check("the next person", rx.sel == posmod(a0 + 1, rx.party.size()), str(rx.sel))
	await press(back_b)
	check("back again", rx.sel == a0)
	rx.party[1]["m"]["hp"] = 0.0
	await frames(3)
	rx.sel = 0
	await press(next_b)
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
	check("some walls are low, most are up, none are gone", h0.has(1.0) and h0.min() > 0.1 and h0.min() < 0.5, str(h0.min()))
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
	# doors (owner, 28 Dec: people walked through shut doors that looked like wall)
	var loose := 0
	for w in ["mars", "luna", "ceres_b"]:
		for kd in ["federation", "forebear"]:
			var G: Dictionary = rx.RuinGen.generate(w, 12, kd)
			for tl in G["walk"]:
				for nb in G["adj"].get(tl, []):
					if String(G["walk"][tl]) != String(G["walk"][nb]) and not G["doors"].any(func(d): return Vector2i(d[0]) in [tl, nb] and Vector2i(d[1]) in [tl, nb]):
						loose += 1
	check("the only way from space to space is a door", loose == 0, str(loose))
	check("every door is drawn", rx.ruin_doors.doors.size() == rx.L["doors"].size() and rx.L["doors"].size() > 3)
	rx.foes.clear()
	var dr: Array = rx.L["doors"][0]
	for lk in rx.L["locks"]:
		rx.RuinRules.open_lock(rx.L, lk)
	var inwards := Vector2(dr[0]) - Vector2(dr[1])
	for p in rx.party:
		p["path"] = []
		p["tile"] = rx.L["console"]["R1"]
		p["pos"] = Vector2(-50, -50)
	await frames(60)
	check("nobody near: shut", rx.ruin_doors.openness(dr[0], dr[1]) == 0.0)
	var least := 1.0
	for k in 60:                                      # at a run through the doorway
		rx.party[0]["pos"] = Vector2(dr[0]) + inwards * (2.0 - k * 0.0833 * 0.6)
		rx.ruin_doors.step(1.0 / 60.0, [rx.party[0]["pos"]], {}, {}, func(_a, _b): return "")
		if absf((Vector2(rx.party[0]["pos"]) - (Vector2(dr[0]) + Vector2(dr[1])) * 0.5).dot(inwards)) < 0.2:
			least = minf(least, rx.ruin_doors.openness(dr[0], dr[1]))
	check("it is wide open before anyone is in it", least > 0.95, str(least))
	rx.ruin_doors.step(1.0, [Vector2(dr[0])], {}, {}, func(_a, _b): return "locked")
	# at a slant, hugging the side: still between the posts, and never stuck there
	var wide := 0.0
	var past := true
	for side in [-1.0, 1.0]:
		for slant in [0.3, 0.8, 1.2]:
			for back in [false, true]:
				var sd: Vector2 = inwards.orthogonal() * float(side)
				var on := inwards if back else -inwards
				var who: Dictionary = rx.party[0]
				who["tile"] = Vector2i(dr[1] if back else dr[0])
				who["pos"] = Vector2(who["tile"]) + sd * 0.2
				for k in 120:
					if Vector2i(who["tile"]) == Vector2i(dr[0] if back else dr[1]):
						break
					rx.drive.slide(who, (on + sd * float(slant)).normalized() * 0.03)
					if absf((Vector2(who["pos"]) - (Vector2(dr[0]) + Vector2(dr[1])) * 0.5).dot(inwards)) < 0.1:
						wide = maxf(wide, absf((Vector2(who["pos"]) - Vector2(dr[0])).dot(sd)))
				var side_open: bool = rx.drive.open(Vector2i(dr[1] if back else dr[0]), Vector2i(dr[1] if back else dr[0]) + Vector2i(sd))
				past = past and (side_open or Vector2i(who["tile"]) == Vector2i(dr[0] if back else dr[1]))
	check("nobody walks through a door post", wide < 0.2, str(wide))
	check("a slanting push goes through the doorway", past)
	check("a locked door stays shut", rx.ruin_doors.openness(dr[0], dr[1]) == 0.0)
	Pad.fake = false
	print("RESULT %d/%d ruin walking checks" % [n - bad, n])
	get_tree().quit(1 if bad else 0)
