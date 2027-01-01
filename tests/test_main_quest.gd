extends Node
## The main quest can be played through by doing only what each order says: every place can be reached with a new ship's
## range, the people can be called, their answers come after a few talks, and the ruins are on worlds you can land on.
## godot --path . res://tests/test_main_quest.tscn [-- --shots=<folder>]
const MQ = preload("res://src/sim/MainQuest.gd")
const NoLanding = preload("res://src/sim/NoLanding.gd")
const Talk = preload("res://src/scenes/TalkPanel.gd")
const Map = preload("res://src/scenes/StarMap.tscn")
const Encounter = preload("res://src/scenes/Encounter.tscn")

class Meeting extends Node:
	var c := {}
	var trust := 60.0
	var hostile := false
	var log_lines: Array = []
	var outcome := ""
	func _hail(_tone: String) -> void: pass

var passes := 0
var fails := 0
var fuel := 0.0
var shots := ""
func check(what: String, ok: bool, extra := "") -> void:
	if ok: passes += 1
	else: fails += 1
	print("%s  %s%s" % ["PASS" if ok else "FAIL", what, "  [" + extra + "]" if extra != "" and not ok else ""])

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func shot(nm: String) -> void:
	if shots == "": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots + "/" + nm + ".png")

## follow the gold star, jump by jump. Returns the number of jumps, or -1 when it leads nowhere.
func travel(st, s, ch, goal: String) -> int:
	var n := 0
	while s.star != goal and n < 60:
		var ld: Array = MQ.lead(st, ch, s.star, s.skill("Navigation"))
		if ld[0] == s.star and goal == "?":
			break
		if (ld[1] as Array).is_empty():
			return n if goal == "?" and ld[0] == s.star else -1
		var nx: String = ld[1][0]
		if ch.star(nx)["region"] == ch.star(s.star)["region"]:
			var c: Dictionary = ch.jump_cost(s.star, nx, s.skill("Navigation"))
			if c["fuel"] > s.fuel_cap_t() or c["ly"] > ch.jump_range(s.skill("Navigation")):
				print("  too far: ", s.star, " to ", nx, " ", c)
				return -1
			st.pass_days(c["days"])
			fuel += c["fuel"]
		else:
			st.pass_days(3.0)
		s.star = nx
		n += 1
	return n

## call them and talk until they have told us. Returns how many calls it took.
func ask(race: String, topics: Array, clue: String, st) -> int:
	GameState.ctx = {"contact": race + "_trader", "contact_key": "call_test"}
	for k in 40:
		var e := Meeting.new()
		e.c = {"id": race + "_trader", "race": race}
		add_child(e)
		var tp = Talk.new()
		tp.setup(e, race)
		add_child(tp)
		if not tp.cipher.is_empty():
			tp._answer(int(tp.cipher["a"]))
		tp._tone("friendly")
		for id in topics:
			for q in tp.d["topics"]:
				if q["id"] == id:
					tp._ask(q)
		st.stand(race, 3.0)                    # a meeting that ends in peace (Encounter._peace_standing)
		tp.queue_free()
		e.queue_free()
		st.pass_days(1.0)
		if st.has_clue(clue):
			return k + 1
	return -1

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
	GameState.testing = true
	GameState.new_game()
	var st = GameState.story
	var s = GameState.ship
	var ch = GameState.galaxy.chart
	s.credits = 60000.0
	check("Mars first", MQ.now(st)["id"] == "mars_computer" and MQ.lead(st, ch, "sol", 1)[0] == "sol")
	st.set_flag("mars_computer")
	# the neighbours
	var n := travel(st, s, ch, "wolf359")
	check("the way to Wolf 359", n > 0, str(n))
	print("  jumps to Wolf 359: ", n)
	var map = Map.instantiate()
	add_child(map)
	await frames(6)
	check("the star map says it is here", map.lead_to == "wolf359" and map.lead_way.is_empty())
	var cb = map.find_child("CallThem", true, false)
	check("the Krellid can be called", cb != null and cb.text.contains("KRELLID"), str(cb.text) if cb else "no button")
	await shot("quest_wolf359")
	map.queue_free()
	await frames(2)
	for race in ["krellid", "sylvari", "vaurak", "aethel", "oort"]:
		GameState.ctx = {"contact": race + "_trader", "contact_key": "call_test"}
		var e = Encounter.instantiate()
		add_child(e)
		await frames(8)
		check("%s: the ship that comes answers a hail, and is not hostile" % race, bool(e.c["talks"]) and not e.hostile)
		e._open_talk()
		await frames(3)
		check("%s: they talk" % race, e.talk != null and st.met.has(race))
		e.queue_free()
		await frames(3)
	check("the neighbours are met", MQ.now(st)["id"] == "flare_curves", str(MQ.now(st).get("id")))
	# three flares
	n = travel(st, s, ch, "?")
	check("a lead for the flares", n > 0 and (ch.star(s.star)["owner"] == "sylvari" or ch.flaring(s.star, st.day)), "%s %d" % [s.star, n])
	print("  jumps to the flare lead: ", n, " at ", s.star)
	var k := await ask("sylvari", ["who", "flares"], "flare_curves", st)
	check("the Sylvari tell of the flares", k > 0 and k <= 12, str(k))
	print("  calls to the Sylvari: ", k)
	check("then the speed", MQ.now(st)["id"] == "wave_speed")
	n = travel(st, s, ch, "?")
	check("a lead for the speed", n > 0, str(n))
	print("  jumps to the speed lead: ", n, " at ", s.star)
	k = await ask("krellid", ["who", "flares"], "wave_speed", st)
	check("the Krellid tell the speed", k > 0 and k <= 12, str(k))
	print("  calls to the Krellid: ", k)
	k = await ask("krellid", ["core"], "wave_origin", st)
	check("... and where it starts", k > 0 and k <= 16, str(k))
	print("  more calls to the Krellid: ", k)
	# the ruins
	check("then Old Lantern", MQ.now(st)["where"] == "old_lantern")
	for w in [["old_lantern", "forebears"], ["prism", "array_purpose"], ["archive", "array_fault"], ["tollmark", "toll_way"]]:
		check("%s: the order leads there" % w[0], MQ.lead(st, ch, s.star, 1)[0] == w[0], str(MQ.lead(st, ch, s.star, 1)))
		n = travel(st, s, ch, w[0])
		check("%s can be reached" % w[0], n > 0, str(n))
		print("  jumps to ", w[0], ": ", n)
		if w[0] in ["old_lantern", "archive"]:
			var b: Dictionary = GameState.galaxy.body(w[0] + "_0")
			check("%s: you can land by the ruin" % w[0], b.has("ruin") and not NoLanding.closed(b) and float(b["pressure_bar"]) < 20.0, "%s %s" % [b.get("ruin", "-"), b["pressure_bar"]])
			st.add_clue(w[1])
		elif w[0] == "prism":
			k = await ask("aethel", ["who", "purpose"], "array_purpose", st)
			check("the Aethel tell what it was", k > 0 and k <= 14, str(k))
			print("  calls to the Aethel: ", k)
		else:
			k = await ask("vaurak", ["who", "toll", "way"], "toll_way", st)
			check("the Vaurak show the way", k > 0 and k <= 14, str(k))
			print("  calls to the Vaurak: ", k)
	check("last: the Kindling", MQ.now(st)["id"] == "finish")
	n = travel(st, s, ch, "kindling")
	check("the Kindling can be reached", n > 0, str(n))
	print("  jumps to the Kindling: ", n, "   day ", st.day, "   fuel burned ", int(fuel), " t")
	check("there is time to do it all", st.day < 300.0, str(st.day))
	# the way before we know the gate
	st.clues.erase("toll_way")
	check("no way through the Core Gate before the Vaurak show it", MQ.route(st, ch, "sol", "kindling", 1).is_empty())
	st.day = 5.0
	s.star = "sol"
	st.clues.clear()
	map = Map.instantiate()
	add_child(map)
	await frames(6)
	check("the next jump is a button", map.find_child("Lead", true, false) != null)
	await shot("quest_lead")
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails else 0)
