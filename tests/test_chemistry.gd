extends Node
## The LAB: split ore into elements, join atoms, heat by hand; quality grows with the officer, and sells higher.
##   godot --headless --path . --fixed-fps 30 res://tests/test_chemistry.tscn
var passes := 0
var fails := 0
func check(label: String, ok: bool, detail: String = "") -> void:
	if ok: passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _press(root: Node, prefix: String) -> bool:
	for b in root.find_children("*", "Button", true, false):
		if b.text.begins_with(prefix) and not b.disabled and not b.is_queued_for_deletion():
			b.pressed.emit()
			return true
	return false

func _ready() -> void:
	GameState.testing = true
	get_window().size = Vector2i(1280, 720)
	GameState.new_game()
	var s = GameState.ship
	var cd: Dictionary = s.craft_data()

	# the chemistry is true: masses balance, no two substances share a formula, every element can be got
	var got := {}
	for id in cd["split"]:
		var share := 0.0
		for sym in cd["split"][id]["parts"]:
			got[sym] = true
			share += float(cd["split"][id]["parts"][sym])
		check("%s splits into no more than itself" % id, share <= 1.0001, str(share))
		check("%s is a mineral" % id, s.mineral_table.has(id))
	for id in cd["refine"]:
		var r: Dictionary = cd["refine"][id]
		var all := float(r["yield"])
		for sym in r.get("also", {}):
			got[sym] = true
			all += float(r["also"][sym])
		check("%s refines into no more than itself" % id, all <= 1.0001 or String(r["to"]) in ["FUEL", "sulfuric_acid"], str(all))   # the acid takes water and air in
	for e in cd["elements"]:
		if e.has("material"):
			got[e["sym"]] = true
	check("28 goods, 25 substances", cd["goods"].size() == 28 and cd["chem"].size() == 25)
	var seen := {}
	for c in cd["chem"]:
		var key := JSON.stringify(c["formula"], "", true)
		check("%s: a formula of its own" % c["id"], not seen.has(key))
		seen[key] = true
		check("%s: its elements can be had" % c["id"], c["formula"].keys().all(func(k): return got.has(k)))
		var need: Dictionary = s.chem_needs(c)
		var sum := 0.0
		for k in need:
			sum += float(need[k])
		check("%s: mass in = mass out" % c["id"], absf(sum - float(c["mass"])) < 0.001, str(sum))
		check("%s: worth more than its elements" % c["id"], float(c["price"]) > s.needs_value({"needs": _els(need)}) / s.diff_sell)
	check("water is 2 parts H to 16 parts O", absf(float(s.chem_needs(s.good("water"))["H"]) / 0.5 - 2.0 / 18.0) < 0.001)

	# splitting: atoms are parted, not lost
	s.cargo = [{"id": "water_ice", "tonnes": 2.0, "purity": 0.5}]
	var parts: Dictionary = s.split_lot(0)
	check("ice comes apart into hydrogen and oxygen", not parts.is_empty() and s.cargo.is_empty() and absf(s.el_have("H") + s.el_have("O") - 1.0) < 0.01, str(s.elements))

	# by-products
	s.elements = {}
	s.cargo = [{"id": "iron_oxide", "tonnes": 1.0, "purity": 1.0}]
	s.refine_lot(0)
	check("the furnace keeps the oxygen of the iron ore", s.el_have("O") > 0.2, str(s.elements))

	# the lab, by its own buttons
	var d = load("res://src/scenes/Depot.gd").new()
	add_child(d)
	await get_tree().process_frame
	check("there is a LAB tab", _press(d.ui, "LAB"))
	await get_tree().process_frame
	var lab: Control = d.ui.find_children("*", "Control", true, false).filter(func(n): return n.has_method("match_formula"))[0]
	for e in cd["elements"]:
		s.el_add(e["sym"], 50.0)
	for c in cd["chem"]:
		lab._reset({})
		for sym in c["formula"]:
			for k in int(c["formula"][sym]):
				lab.add_atom(sym)
		check("%s can be tapped together" % c["id"], lab.match_formula(lab.flask).get("id", "") == c["id"], str(lab.flask))
		var mu0: float = s.credits
		var stock0 := {}
		for sym in c["formula"]:
			stock0[sym] = s.el_have(sym)
		check("%s: JOIN THEM" % c["id"], _press(lab, "JOIN") and lab.mode == "heat")
		var n := 0
		while lab.mode == "heat" and n < 2000:
			lab.cook(1.0 / 30.0, lab.heat < lab.BAND)
			n += 1
		check("%s: a steady hand holds the band" % c["id"], lab.mode == "done" and n < 400, str(n))
		check("%s: found, and paid for" % c["id"], c["id"] in s.known and absf(s.credits - mu0 - s.DISCOVERY_MU) < 0.5)
		check("%s: the elements went in" % c["id"], c["formula"].keys().all(func(k): return s.el_have(k) < float(stock0[k])))
		await get_tree().process_frame
	check("a known one can be left to the crew", _press(lab, "AGAIN") and _press(lab, "CREW DOES") and lab.mode == "done" and not lab.made["first"])

	# wrong tries: a hint, nothing lost
	var before := JSON.stringify(s.elements)
	lab._reset({"H": 4, "O": 1})
	lab.mix()
	check("too many H is said, and nothing is lost", lab.mode == "mix" and lab.hint.contains("too many H") and before == JSON.stringify(s.elements), lab.hint)
	lab._reset({"C": 1})
	lab.mix()
	check("one element short is said", lab.hint.contains("one more element"), lab.hint)
	s.elements["N"] = 0.0
	lab._reset({"N": 1, "H": 3})
	lab.mix()
	check("a missing element is named", lab.mode == "mix" and lab.hint.contains("nitrogen"), lab.hint)
	s.el_add("N", 50.0)

	# everything the workshop lists can be built from the ground up
	for m in cd["materials"]:
		s.materials[m] = 200.0
	var todo: Array = cd["goods"].duplicate()
	for round_ in 6:
		for g in todo.duplicate():
			for k in g["needs"]:
				if String(k).begins_with("chem:"):
					while s.have_need(k) < float(g["needs"][k]):
						for sym in s.chem_needs(s.good(String(k).substr(5))):
							s.el_add(sym, 5.0)
						if s.make_chem(s.good(String(k).substr(5)), 1.0).is_empty():
							break
				elif String(k).begins_with("good:") and s.have_need(k) < float(g["needs"][k]) and not todo.has(s.good(String(k).substr(5))):
					todo.append(s.good(String(k).substr(5)))     # one was used up in something else: make another
			if s.can_build(g, []) and s.build(g, []):
				todo.erase(g)
	check("every good can be built up from ore", todo.is_empty(), str(todo.map(func(g): return g["id"])))

	# experience: the same work by a better officer is better and sells higher
	var last := -1.0
	for lv in [1, 3, 5, 7, 10]:
		var sc: float = s.make_score(lv, 1.0, [])
		check("level %d makes better things than before" % lv, sc > last, "%.0f after %.0f" % [sc, last])
		last = sc
	check("a beginner cannot make a masterwork, a master can", s.quality_of(s.make_score(1, 1.0, [4, 4, 4])) < 4 and s.quality_of(s.make_score(10, 1.0, [4])) == 4)
	check("a careless hand spoils it", s.make_score(5, 0.1, []) < s.make_score(5, 1.0, []) - 20.0)
	check("fine parts lift the whole", s.make_score(5, 0.6, [4, 4]) > s.make_score(5, 0.6, [0, 0]))
	s.glut = {}
	var p := []
	for q in 5:
		p.append(s.good_price("solar", q))
	check("each quality sells higher than the last", p[0] < p[1] and p[1] < p[2] and p[2] < p[3] and p[3] < p[4], str(p))
	var mk: Dictionary = s.best_maker("Science")
	var xp0 := _xp(s, mk["i"])
	s.make_chem(s.good("water"), 1.0)
	check("the maker learns", _xp(s, mk["i"]) > xp0)

	# selling many of one thing brings its price down; time brings it back
	s.goods = {"beams@2": 12}
	var first: float = s.good_price("beams", 2)
	s.sell_good("beams@2", 12)
	var low: float = s.good_price("beams", 2)
	check("a dozen sold: the price is down, not gone", low < first * 0.9 and low > first * 0.25, "%.0f → %.0f" % [first, low])
	s.crew_day += 400.0
	check("and it comes back", s.good_price("beams", 2) > first * 0.95, "%.0f" % s.good_price("beams", 2))

	# it all survives a save
	s.goods = {"solar@3": 2}
	var s2 = load("res://src/sim/ShipState.gd").new()
	s2.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	check("save and load", s2.known.size() == 25 and s2.have_need("good:solar") == 2.0 and absf(s2.el_have("C") - s.el_have("C")) < 0.01)

	# every page fits and every tier draws
	for tier in ["support", "core", "stretch"]:
		GameState.story.difficulty = tier
		s.known = ["water"]
		lab._reset({"H": 2, "O": 1})
		await get_tree().process_frame
		await get_tree().process_frame
		for b in lab.find_children("*", "Button", true, false):
			if b.is_queued_for_deletion() or not b.is_visible_in_tree():
				continue
			var need_w: float = b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
			check("%s: '%s' fits its button" % [tier, b.text], need_w <= b.size.x and b.global_position.x >= 0.0 and b.global_position.x + b.size.x <= 641.0, "%.0f in %.0f" % [need_w, b.size.x])
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails else 0)

func _els(need: Dictionary) -> Dictionary:
	var out := {}
	for k in need:
		out["el:" + String(k)] = need[k]
	return out

func _xp(s, i: int) -> float:
	var sk: Dictionary = s.crew[i]["skills"]["Science"]
	return float(sk["level"]) * 100000.0 + float(sk["xp"])
