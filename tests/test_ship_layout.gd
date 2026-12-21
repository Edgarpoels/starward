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
				for from in [LL["console"]["R1"], LL["breach_core"]]:
					var v: Dictionary = SL.verify(LL, from)
					if not bool(v["ok"]):
						bad += 1
						if first == "":
							first = "seed %d: %d of %d rooms" % [k, (v["rooms"] as Dictionary).size(), (LL["rooms"] as Dictionary).size()]
		check("%s: every seed has 3 card locks (GOLD on the bridge, its card at the pod bay) and a code lock" % race, shape_ok)
		check("%s: 300 seeds × 2 ways round × 2 ways in: every key before its door, every room and the bridge reached" % race, bad == 0, first)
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
