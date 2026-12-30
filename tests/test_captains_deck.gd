extends Node
## The bridge, the captain's quarters, the station list, the chemistry pictures, the main quest, traffic and the supply pod
## (owner, 30 Dec). godot --headless --path . --fixed-fps 30 res://tests/test_captains_deck.tscn
## With --shots=<folder> (and no --headless) it saves a picture of every page as well.
const MQ = preload("res://src/sim/MainQuest.gd")
const Traffic = preload("res://src/sim/Traffic.gd")
const Supply = preload("res://src/sim/SupplyPod.gd")
const Reactions = preload("res://src/sim/Reactions.gd")
var passes := 0
var fails := 0
var shots := ""
var main: Node

func check(label: String, ok: bool, detail := "") -> void:
	if ok: passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func frames(k: int) -> void:
	for i in k: await get_tree().process_frame

func shot(name_: String) -> void:
	if shots == "": return
	await get_tree().create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, name_])

func key(k: int) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		await frames(2)

func press(root: Node, prefix: String) -> bool:
	for b in root.find_children("*", "Button", true, false):
		if (b.text.begins_with(prefix) or b.name == prefix) and not b.disabled and not b.is_queued_for_deletion():
			b.pressed.emit()
			return true
	return false

func _ready() -> void:
	GameState.testing = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
	get_window().size = Vector2i(1280, 720)
	_rules()
	await _screens()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

func _rules() -> void:
	GameState.new_game()
	var s = GameState.ship
	var st = GameState.story
	for g in ["refine", "split"]:
		for id in Reactions.data()[g]:
			check("%s %s balances" % [g, id], Reactions.balanced(Reactions.of("%s:%s" % [g, id])))
	for id in s.craft_data()["refine"]:
		check("refining %s has its chemistry" % id, not Reactions.of("refine:" + String(id)).is_empty())
	for id in s.craft_data()["split"]:
		check("splitting %s has its chemistry" % id, not Reactions.of("split:" + String(id)).is_empty())
	for id in s.mineral_table:
		check("%s has trace elements" % id, Reactions.data()["trace"].has(id), String(id))
	# every dig brings up three elements
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var all := {}
	for k in 12:
		var before: float = s.el_have("O")
		var got: Dictionary = s.trace_elements(["olivine", "water_ice", "iron_oxide"][k % 3], 4.0, rng)
		check("a dig gives three elements", got.size() == 3 and got.values().all(func(v): return float(v) > 0.0), str(got))
		check("and they are in the tanks", not got.has("O") or s.el_have("O") > before)
		all.merge(got)
	check("a dozen digs find most of them", all.size() >= 8, str(all.keys()))
	# traffic: as many as before, never the same, hostile ones clear of Earth, none on the first trip
	var g2 = GameState.galaxy
	var kinds := {}
	var known := {}
	for c in load("res://src/sim/Data.gd").load_json("res://src/data/contacts.json"): known[c["id"]] = true
	for trip in range(2, 42):
		var p: Array = Traffic.plan(g2, 7, trip, 100.0, false)
		check("two to four ships", p.size() >= 2 and p.size() <= 4, str(p.size()))
		var ids := {}
		for c in p:
			ids[c["id"]] = true
			check("%s is a ship we have" % c["id"], known.has(c["id"]), String(c["id"]))
			check("no foe at Earth's door", not c["hostile"] or c["p"].distance_to(g2.map_pos("earth")) > 200.0)
		check("no two alike on one trip", ids.size() == p.size())
		kinds[",".join(ids.keys())] = true
		check("a foe and a friend about", p.any(func(c): return c["hostile"]) and p.any(func(c): return not c["hostile"]))
	check("the mix changes from trip to trip", kinds.size() > 20, str(kinds.size()))
	check("the same trip gives the same ships", str(Traffic.plan(g2, 7, 3, 1.0, false)) == str(Traffic.plan(g2, 7, 3, 1.0, false)))
	check("another career meets others", str(Traffic.plan(g2, 7, 3, 1.0, false)) != str(Traffic.plan(g2, 8, 3, 1.0, false)))
	check("nobody hostile while you learn", Traffic.plan(g2, 7, 1, 0.0, true).all(func(c): return not c["hostile"]))
	# the supply pod
	s.credits = 20000.0
	s.fuel_t = 5.0
	var room: Dictionary = Supply.room(s)
	check("it costs more than at the port", Supply.cost(s, 10.0, 0) > 10.0 * s.FUEL_PRICE * 2.0)
	check("ordered", Supply.order(s, st, 10.0, int(room["missiles"]), 0.0) and s.credits < 20000.0)
	check("one at a time", not Supply.order(s, st, 10.0, 0, 0.0))
	var saved = JSON.parse_string(JSON.stringify(s.to_dict()))
	check("it is in the save", not (saved.get("supply", {}) as Dictionary).is_empty())
	check("it takes a while", Supply.tick(s, st, 5.0) == "" and Supply.waiting(s))
	check("then it is here", Supply.tick(s, st, 100.0) != "" and absf(s.fuel_t - 15.0) < 0.01 and not Supply.waiting(s), str(s.fuel_t))
	# the main quest: first the old computer on Mars, and what is found leads on
	check("first order: Mars", MQ.now(st)["id"] == "mars_computer")
	st.set_flag("mars_computer")
	check("the find names the neighbours", " ".join(MQ.tick(st)).contains("Krellid"))
	check("then the neighbours", MQ.now(st)["id"] == "neighbours")
	st.met["krellid"] = true
	check("then the flares", MQ.now(st)["id"] == "flare_curves")
	for q in MQ.data()["steps"]:
		if String(q["where"]) != "":
			check("%s is a real place" % q["where"], g2.bodies.has(q["where"]) or not g2.chart.star(q["where"]).is_empty())
	check("the journal keeps it", not st.journal.is_empty())
	# hails
	st.day = 400.0
	st.comms_tick(s)
	check("jobs come in as hails", not st.hails().is_empty())
	var h: Array = st.hails()
	st.answer_hail(h[0], false)
	check("turned down is gone", st.quests[h[0]]["state"] == "declined" and not h[0] in st.hails())

func _screens() -> void:
	GameState.new_game()
	Guide.active()
	GameState.story.flags["tut"] = 999
	GameState.ship.credits = 6000.0
	main = load("res://src/scenes/Main.tscn").instantiate()
	add_child(main)
	await frames(4)
	GameState.goto("StarportDeck")
	await frames(6)
	var deck = main.current
	deck.ring.intro_t = 99.0
	await shot("ring")
	deck.ring.stand_at("ops")
	await shot("ring2")
	await key(KEY_P)
	check("P opens the station list", deck.stations != null)
	await shot("stations")
	press(deck.stations, "Go_lab")
	await frames(4)
	check("straight to the lab", deck.open_door == "trade" and deck.depot.tab == "lab")
	press(deck.depot, "Turn")
	await frames(3)
	check("the book has the reactions", not deck.depot.find_children("React_*", "Control", true, false).is_empty())
	for l in deck.depot.find_children("*", "Control", true, false):
		if "react_sel" in l:
			l.react_sel = "split:ammonia_ice"
			l._fill_panel()
	await shot("lab")
	for id in preload("res://src/scenes/PortMenu.gd").PLACES.map(func(e): return e[0]):
		if id == "airlock": continue
		await key(KEY_ESCAPE)
		await frames(3)
		if deck.hangar != null or deck.open_door != "":
			for k in 3:
				if deck.hangar != null or deck.open_door != "":
					await key(KEY_ESCAPE)
		check("%s: back on the ring first" % id, deck.open_door == "" and deck.hangar == null, deck.open_door)
		deck.go_to(id)
		await frames(3)
		check("%s opens" % id, deck.open_door != "" or deck.hangar != null)
		if id in ["ops", "crew", "quarters"]:
			await shot("door_" + id)
		if id in ["foundry", "workshop"]:
			if id == "foundry": GameState.ship.add_cargo("ilmenite", 6.0, 0.5)
			deck.depot.bench_sel = 1
			deck.depot._build()
			await shot(id)
	GameState.ship.trips = 3
	GameState.ship.location = ""
	GameState.goto("SpaceFlight")
	await frames(6)
	check("ships about", main.current.contacts.size() >= 2, str(main.current.contacts.size()))
	await shot("flight")
	load("res://src/scenes/FoundCard.gd").open(main.current, "res://assets/bridge/mars_computer.jpg", "The old computer wakes", "The nearest are the Krellid, at Wolf 359, 7.9 light years from the Sun.")
	await frames(3)
	await shot("mars")
	await key(KEY_ESCAPE)
	check("the find shuts and space goes on", main.current.process_mode != Node.PROCESS_MODE_DISABLED)
	await key(KEY_B)
	check("B: the bridge", main.deck.visible and main.current.process_mode == Node.PROCESS_MODE_DISABLED)
	var p0: Vector2 = main.current.pos
	await frames(10)
	check("space waits", main.current.pos == p0)
	await shot("bridge")
	GameState.story.day = 60.0
	GameState.story.comms_tick(GameState.ship)
	for pg in ["hails", "call", "supply", "journal"]:
		press(main.deck, "Key_" + pg)
		await frames(3)
		check(pg + " page", main.deck.page == pg)
		await shot("deck_" + pg)
	var note: LineEdit = main.deck.body.get_node("Note")
	note.grab_focus()
	for ch in "bc":
		var ev := InputEventKey.new()
		ev.keycode = KEY_B if ch == "b" else KEY_C
		ev.unicode = ch.unicode_at(0)
		ev.pressed = true
		Input.parse_input_event(ev)
		await frames(2)
	check("letters go in the note, not to the keys", main.deck.visible and not main.comms.visible and note.text == "bc", note.text)
	press(main.deck, "KEEP IT")
	check("your own line is kept", GameState.story.journal[0]["text"] == "bc" and GameState.story.journal[0]["mine"])
	await frames(2)
	for down in [true, false]:
		var pe := InputEventJoypadButton.new()
		pe.button_index = JOY_BUTTON_START
		pe.pressed = down
		Input.parse_input_event(pe)
		await frames(3)
	check("Start shuts the bridge", not main.deck.visible)
	main.deck.open()
	await frames(3)
	check("the course key", press(main.deck, "Course") and GameState.ship.dest == "mars" and not main.deck.visible)
	check("space goes on", main.current.process_mode != Node.PROCESS_MODE_DISABLED)
