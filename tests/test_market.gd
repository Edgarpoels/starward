extends Node
## Selling what you refine and make (Depot MARKET, ShipState sell_material / sell_good):
##   godot --headless --path . res://tests/test_market.tscn
var passes := 0
var fails := 0
func check(label: String, ok: bool, detail: String = "") -> void:
	if ok: passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _press(root: Node, prefix: String, nth := 0) -> bool:
	for b in root.find_children("*", "Button", true, false):
		if b.text.begins_with(prefix) and not b.disabled and b.modulate.a > 0.5:
			if nth == 0:
				b.pressed.emit()
				return true
			nth -= 1
	return false

func _ready() -> void:
	GameState.testing = true
	get_window().size = Vector2i(1280, 720)
	GameState.new_game()
	var s = GameState.ship
	var cd: Dictionary = s.craft_data()
	# every refined metal has a price, and refining beats raw ore (the salts are the known exception)
	for o in cd["refine"]:
		var r: Dictionary = cd["refine"][o]
		if r["to"] == "FUEL":
			continue
		var raw := float(s.mineral_table[o]["price"])
		var got: float = s.refined_value({"id": o, "tonnes": 1.0, "purity": 1.0}) / s.diff_sell
		if o == "sulfate_salts":
			check("sulfate salts are better sold raw", got < raw)
		else:
			check("refining %s pays" % o, got > raw * 1.2, "%.0f → %.0f" % [raw, got])
	var used := {}
	for g in cd["goods"]:
		var v: float = s.needs_value(g) / s.diff_sell
		for k in g["needs"]:
			used[k] = true
		check("making %s pays" % g["id"], float(g["price"]) > v * 1.3 and float(g["price"]) < v * 2.2, "%.0f → %.0f" % [v, g["price"]])
	for m in cd["materials"]:
		check("%s can be sold, and something is made of it" % m, cd["prices"].has(m) and used.has(m))
	# ore → metal → goods → money, through the Depot's own buttons
	s.cargo.clear()
	s.materials.clear()
	s.add_cargo("nickel_iron", 6.0, 0.8)
	var raw_mu: float = s.lot_value(s.cargo[0])
	var refined_mu: float = s.refined_value(s.cargo[0])
	check("the hold says what refining is worth", refined_mu > raw_mu)
	var d = load("res://src/scenes/Depot.gd").new()
	d.tab = "refinery"
	add_child(d)
	await get_tree().process_frame
	check("Refine button", _press(d.ui, "Refine", 1) or _press(d.ui, "Refine"))
	await get_tree().process_frame
	check("steel on the shelf", absf(float(s.materials.get("steel", 0.0)) - 4.56) < 0.01, str(s.materials))
	check("the refinery leads to the market", _press(d.ui, "Sell refined metal") and d.tab == "market")
	await get_tree().process_frame
	var mu: float = s.credits
	check("sell one tonne", _press(d.ui, "Sell 1 t"))
	check("one tonne of steel pays its price", absf(s.credits - mu - s.material_price("steel")) < 0.5 and absf(float(s.materials["steel"]) - 3.56) < 0.01)
	await get_tree().process_frame
	d.tab = "workshop"
	d._build()
	check("workshop: things to sell", _press(d.ui, "THINGS TO SELL"))
	await get_tree().process_frame
	mu = s.credits
	check("make beams", _press(d.ui, "Make") and int(s.have_need("good:beams")) == 1 and absf(float(s.materials["steel"]) - 1.56) < 0.01, str(s.goods))
	d.tab = "market"
	d.build_fx = {}
	d._build()
	await get_tree().process_frame
	var many := 0
	for bit in d._sale_sum({"n": 4, "gk": "beams@1", "each": s.good_price("beams", 1)}).split(" + "):
		many += int(bit)
	check("the sum on a market row adds up", many == roundi(s.goods_value("beams@1", 4)), "%d" % many)
	var beam: String = s.goods.keys()[0]
	var worth: float = s.goods_value(beam, 1)
	check("sell the beams", _press(d.ui, "Sell") and s.goods.is_empty() and absf(s.credits - mu - worth) < 0.5, "%s %s" % [s.goods, s.credits - mu])
	await get_tree().process_frame
	check("sell all the steel", _press(d.ui, "Sell all") and s.materials.is_empty(), str(s.materials))
	check("nothing can be sold twice", s.sell_material("steel", 5.0) == 0.0 and s.sell_good("beams") == 0.0)
	# every row and chain draws, for every ore, metal and good
	for o in cd["refine"]:
		s.cargo.append({"id": o, "tonnes": 2.0, "purity": 0.7})
	s.cargo.append({"id": "ammonia_ice", "tonnes": 2.0, "purity": 0.7})
	for m in cd["materials"]:
		s.materials[m] = 1.5
	for g in cd["goods"]:
		s.goods["%s@%d" % [g["id"], randi() % 5]] = 2
	for tier in ["support", "core", "stretch"]:
		GameState.story.difficulty = tier
		for e in d._stock():
			d.mk = e["key"]
			d._build()
			if e["kind"] == "el" or e["kind"] == "good" and d._made_of(s.good(e["id"])):
				await get_tree().process_frame
				continue
			var st: Array = d._steps(d._chain(e))
			check("%s %s has its value steps" % [tier, e["key"]], st.size() >= 1 and float(st[0]["mu"]) > 0.0)
			d.queue_redraw()
			if e["kind"] != "ore": continue
			await get_tree().process_frame
	# kept in the save; an older save without goods still loads
	var data: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var s2 = load("res://src/sim/ShipState.gd").new()
	s2.from_dict(data)
	check("goods are saved", s2.have_need("good:beams") == 2.0 and s2.sell_good(s2.goods.keys()[0], 5) > 0.0)
	data["goods"] = {"beams": 3}
	var s4 = load("res://src/sim/ShipState.gd").new()
	s4.from_dict(data)
	check("goods from a save without quality count as Good", s4.have_need("good:beams") == 3.0 and s4.sell_good("beams", 1) > 0.0 and s4.have_need("good:beams") == 2.0)
	data.erase("goods")
	var s3 = load("res://src/sim/ShipState.gd").new()
	s3.from_dict(data)
	check("an older save loads with no goods", s3.goods.is_empty())
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
