extends SceneTree
## Full-size ship decks (ShipLayout): locks, keys and the objective on every seed.
##   godot --headless --path . --script tests/test_ship_layout.gd
var passes := 0
var fails := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL %s  %s" % [label, detail])

func _init() -> void:
	var SL = load("res://src/sim/ShipLayout.gd")
	# the sweep: every race, 300 seeds, both ways round, from the airlock and from the core breach
	for race in SL.RACE_ROOMS:
		var bad := 0
		var first := ""
		var shape_ok := true
		for k in 300:
			var L: Dictionary = SL.generate("sweep|%d" % k, race)
			var cards := 0
			var code_locks := 0
			var gold_on_bridge := false
			for dk in L["locks"]:
				var lk: Dictionary = L["locks"][dk]
				if String(lk["kind"]) == "card":
					cards += 1
					if String(lk["colour"]) == "GOLD" and String(lk["room"]) == "BRIDGE":
						gold_on_bridge = true
				else:
					code_locks += 1
			if cards != 3 or code_locks != 1 or not gold_on_bridge or String(L["card_room"].get("GOLD", "")) != "POD":
				shape_ok = false
			for LL in [L, SL.mirrored(L)]:
				for from in [LL["console"]["R1"], LL["breach_core"], LL["console"]["HANGAR"]]:     # airlock, core cut, lander
					var v: Dictionary = SL.verify(LL, from)
					if not bool(v["ok"]):
						bad += 1
						if first == "":
							first = "seed %d: %d of %d rooms" % [k, (v["rooms"] as Dictionary).size(), (LL["rooms"] as Dictionary).size()]
		check("%s: every seed has 3 card locks (GOLD on the bridge, its card at the pod bay) and a code lock" % race, shape_ok)
		check("%s: 300 seeds × 2 ways round × 3 ways in: every key before its door, every room and the bridge reached" % race, bad == 0, first)
	# each race to its own plan
	var P := {}
	for race in SL.RACE_ROOMS:
		P[race] = SL.generate("plan", race)
	for race in P:
		var L: Dictionary = P[race]
		var hub := 0
		for d in L["doors"]:
			if L["walk"].get(d[0], "") == "HANGAR" or L["walk"].get(d[1], "") == "HANGAR":
				hub += 1
		check("%s: the hangar is a hub (three ways in)" % race, hub >= 3, "%d" % hub)
		check("%s: the engines are aft behind their own bulkhead" % race, bool((L["hatches"] as Array)[-1].get("engines", false)))
	check("vaurak: a citadel, the brig in the armoured core and its bulkheads twice as strong", "BRIG" in P["vaurak"]["core"] and float(P["vaurak"]["hatches"][0]["strength"]) == 2.0)
	check("terran: a naval spine in numbered sections (more bulkheads)", (P["terran"]["hatches"] as Array).size() >= 5)
	check("oort: long and narrow, a row of sealed sections", float(P["oort"]["H"]) * 2.0 <= 36.0 and (P["oort"]["hatches"] as Array).size() >= 6)
	for pair in [["krellid", "HATCHERY"], ["sylvari", "GARDEN"], ["aethel", "SANCTUM"], ["pyre", "FORGE"]]:
		var L: Dictionary = P[pair[0]]
		var r: Rect2i = L["rooms"].get(pair[1], Rect2i())
		var ring: bool = r.size.x > 0 and L["walk"].get(Vector2i(r.get_center().x, r.position.y - 1), "") == "HALL" and L["walk"].get(Vector2i(r.get_center().x, r.end.y), "") == "HALL"
		check("%s: the %s at the centre with a corridor right round it" % pair, ring)
	var cells := 0
	for rn in P["krellid"]["rooms"]:
		if String(rn).begins_with("CELL"):
			cells += 1
	check("krellid: hive cells", cells >= 3)
	check("pyre: heat vents round the forge", (P["pyre"].get("vents", []) as Array).size() >= 8)
	var A: Dictionary = P["aethel"]
	var upper := 0
	var twins := 0
	for rn in A["rooms"]:
		var r2: Rect2i = A["rooms"][rn]
		if r2.end.y > int(A["mid"]) - 3:
			continue
		upper += 1
		for rn2 in A["rooms"]:
			var q: Rect2i = A["rooms"][rn2]
			if q.size == r2.size and q.position.y > int(A["mid"]) and absi(q.position.x - r2.position.x) <= 2:
				twins += 1
				break
	check("aethel: symmetrical (most upper rooms have a twin across the spine)", upper > 0 and float(twins) / float(upper) >= 0.6, "%d of %d" % [twins, upper])
	# a maintenance crawlway round every locked door but the bridge's
	var crawl_ok := true
	for race in P:
		var L: Dictionary = P[race]
		for dk in L["locks"]:
			var rn: String = L["locks"][dk]["room"]
			if rn != "BRIDGE" and not (L["crawl"] as Dictionary).values().has(rn):
				crawl_ok = false
	check("every locked room but the bridge has a crawlway (the slow way round)", crawl_ok)
	# verify catches the mistakes it is there for
	var L2: Dictionary = SL.generate("negative", "terran")
	var red_room := ""
	for dk in L2["locks"]:
		if String(L2["locks"][dk].get("colour", "")) == "RED":
			red_room = String(L2["locks"][dk]["room"])
	L2["card_room"]["RED"] = red_room
	check("verify fails a card locked behind its own door", not bool(SL.verify(L2, L2["console"]["R1"])["ok"]))
	var L3: Dictionary = SL.generate("negative", "terran")
	L3["card_room"].erase("GOLD")
	check("verify fails a bridge with no key anywhere", not bool(SL.verify(L3, L3["console"]["R1"])["ok"]))
	var L4: Dictionary = SL.generate("negative", "terran")
	check("the walk collects the GOLD card (at the pod bay) on the way", (SL.verify(L4, L4["console"]["R1"])["order"] as Array).has("GOLD"))
	check("the same seed gives the same locks", SL.generate("same", "vaurak")["locks"] == SL.generate("same", "vaurak")["locks"])
	print("RESULT passes=%d fails=%d" % [passes, fails])
	quit(1 if fails > 0 else 0)
