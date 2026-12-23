extends Node
## How fighters decide (src/sim/Mind.gd), the flight across the star map, the ship leaving a fight,
## the escort's own plans, and mending the hull with mined metal (src/sim/FieldRepair.gd):
##   godot --headless --path . --fixed-fps 30 res://tests/test_minds.tscn -- --boardtest

const Mind = preload("res://src/sim/Mind.gd")
const FieldRepair = preload("res://src/sim/FieldRepair.gd")
const Title = preload("res://src/scenes/Title.gd")

var passes := 0
var fails := 0
var went: Array = []

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _ready() -> void:
	GameState.testing = true
	GameState.new_game()
	GameState.goto_requested.connect(func(n): went.append(n))
	_mind()
	_repair()
	await _map()
	await _away()
	await _escort()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

func _man(team: int, extra: Dictionary = {}) -> Dictionary:
	var m := {"name": "Test %d" % team, "race": "krellid", "role": "", "team": team, "hp": 100.0, "pos": Vector2(2, 2), "face": Vector2.RIGHT}
	m.merge(extra, true)
	return m

func _mind() -> void:
	check("the same person always has the same character", Mind.character("Mara", "human", "Tactical") == Mind.character("Mara", "human", "Tactical"))
	check("two people differ", Mind.character("Mara", "human", "Tactical") != Mind.character("Oskar", "human", "Tactical"))
	# noticing takes a moment, and less of one on Stretch
	var took := {}
	for tier in ["support", "core", "stretch"]:
		var m := _man(1)
		var n := 0
		while not Mind.noticed(m, 1.0 / 30.0, tier, 0.5) and n < 90:
			n += 1
		took[tier] = n / 30.0
	check("nobody reacts at once", took["stretch"] >= 0.15 and took["support"] < 1.2, str(took))
	check("Support foes are slowest to react", took["support"] > took["core"] and took["core"] > took["stretch"], str(took))
	# nerve: run under 15, back over 40, no flicker between
	var b := _man(1)
	Mind.of(b)
	b["mind"]["nerve"] = 70.0
	b["nerve"] = 10.0
	check("a foe with no nerve left runs", Mind.broken(b))
	b["nerve"] = 30.0
	check("and keeps running until steadier", Mind.broken(b))
	b["nerve"] = 45.0
	check("then comes back", not Mind.broken(b))
	b["nerve"] = 30.0
	check("without running again straight away", not Mind.broken(b))
	var a := _man(0)
	Mind.of(a)
	a["nerve"] = 0.0
	check("our own people never bolt", not Mind.broken(a))
	# choices
	var v := {"gun": 4.0, "has_gun": true, "foe_gun": true, "dist": 3.0, "hp_k": 0.4, "mates": 1, "foes": 2, "in_cover": false,
		"flanking": false, "foe_busy": false, "spots": {}}
	var d1: Dictionary = Mind.decide(_man(1), v, 0.5)
	check("with nowhere to go, they fight", d1["do"] == "attack")
	var v2 := v.duplicate(true)
	v2["spots"] = {"cover": Vector2i(1, 1)}
	var careful := _man(1)
	Mind.of(careful)
	careful["mind"]["care"] = 1.0
	careful["mind"]["bold"] = 0.05
	var d2: Dictionary = Mind.decide(careful, v2, 0.5)
	check("a careful, hurt one takes cover", d2["do"] == "cover" and d2["at"] == Vector2i(1, 1), str(d2))
	var v3 := v.duplicate(true)
	v3["help"] = Vector2i(3, 3)
	var friend := _man(0)
	Mind.of(friend)
	friend["mind"]["loyal"] = 1.0
	friend["mind"]["bold"] = 0.05
	check("a loyal one goes to a fallen friend", Mind.decide(friend, v3, 0.5)["do"] == "help")
	# talk: not all at once
	var say := {}
	var s1 := _man(0)
	Mind.of(s1)["talk"] = 1.0
	var s2 := _man(0, {"name": "Other"})
	Mind.of(s2)["talk"] = 1.0
	var first := Mind.speak(s1, "notice", say, 10.0, 0.3)
	check("someone calls the foe out", first != "")
	check("two people never talk over each other", Mind.speak(s2, "notice", say, 11.0, 0.3) == "")

func _repair() -> void:
	var s = GameState.ship
	s.cargo.clear()
	s.materials.clear()
	s.hull = 40.0
	check("no metal, no mending", not FieldRepair.can(s))
	s.cargo.append({"id": "nickel_iron", "tonnes": 1.0, "purity": 1.0})
	var one: float = FieldRepair.plan(s)["pct"]
	check("one tonne of pure nickel-iron: 0.95 t of steel at 20 % a tonne", absf(one - 0.95 * 20.0 * FieldRepair.skill_x(s)) < 0.6, "%.2f" % one)
	var was: float = s.hull
	FieldRepair.mend(s)
	check("the hull goes up by what was promised", absf(s.hull - was - one) < 0.01)
	check("and the ore is used up", s.cargo.is_empty(), str(s.cargo))
	s.hull = 90.0
	s.materials["titanium"] = 5.0
	s.materials["iron"] = 5.0
	FieldRepair.mend(s)
	check("the cheap metal goes on first, and only what is needed", float(s.materials["titanium"]) == 5.0 and float(s.materials["iron"]) > 4.0 and float(s.materials["iron"]) < 5.0, str(s.materials))
	check("never over 100 %", s.hull <= 100.0 and s.hull > 99.9, "%f" % s.hull)
	check("a whole ship needs nothing", not FieldRepair.can(s))
	# metal promised to a contract stays put
	s.materials.clear()
	s.hull = 30.0
	s.cargo.append({"id": "iron_oxide", "tonnes": 8.0, "purity": 0.8})
	check("iron ore can be used", FieldRepair.can(s))
	s.contract_table["t_iron"] = {"item": "iron_oxide", "tonnes": 5.0}
	s.active.append("t_iron")
	check("but not when a contract needs it", not FieldRepair.can(s))
	s.active.erase("t_iron")
	s.contract_table.erase("t_iron")
	for tier in ["support", "core", "stretch"]:
		check("the card has words on " + tier, FieldRepair.card(s, tier).size() >= 4 and FieldRepair.said(s, FieldRepair.plan(s), tier).contains("iron"))
	s.cargo.clear()
	s.hull = 100.0

func _map() -> void:
	GameState.ctx = {}
	GameState.ship.star = "sol"
	var m = load("res://src/scenes/StarMap.tscn").instantiate()
	add_child(m)
	await _frames(3)
	var to := ""
	for id in m.chart.jumps("sol") if m.chart.has_method("jumps") else []:
		to = String(id)
		break
	if to == "":
		for st in m.chart.stars:
			var id := String(st["id"]) if st is Dictionary else String(st)
			if id != "sol" and m.chart.jump_cost("sol", id, GameState.ship.skill("Navigation"))["fuel"] < GameState.ship.fuel_t:
				to = id
				break
	check("there is a star to fly to", to != "")
	var fuel: float = GameState.ship.fuel_t
	m._set_off(to)
	await _frames(20)
	check("the ship is on her way, not there yet", GameState.ship.star == "sol" and not m.trip.is_empty() and m._trip_k() > 0.0)
	check("no fuel is spent before she arrives", GameState.ship.fuel_t == fuel)
	var n := 0
	while GameState.ship.star == "sol" and n < 400:
		await get_tree().process_frame
		n += 1
	check("she arrives", GameState.ship.star == to, "%s after %d frames" % [GameState.ship.star, n])
	check("the fuel is spent once", GameState.ship.fuel_t < fuel)
	m.queue_free()
	GameState.ship.star = "sol"
	await _frames(2)

func _fight(ally: bool):
	Title.practice_setup("raiders", "", false, ally)
	var enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await _frames(3)
	enc._go_hostile()
	return enc

func _away() -> void:
	var enc = await _fight(false)
	enc._win()
	await _frames(90)                                      # the slow motion of the last hit is over
	went.clear()
	enc._set_off()
	await _frames(20)
	check("CONTINUE: she is still speeding away", went.is_empty() and enc.away_t > 0.3, "%s away %.2f outcome %s gone %s proc %s" % [went, enc.away_t, enc.outcome, enc.gone, enc.is_processing()])
	var x: float = enc._away_px(Vector2(320, 170))
	await _frames(20)
	check("and gathering speed", enc._away_px(Vector2(320, 170)) > x)
	await _frames(40)
	check("then the meeting is over, once", went.size() == 1 and enc.gone, str(went))
	enc.queue_free()
	await _frames(2)
	enc = await _fight(false)
	enc._win()
	went.clear()
	enc._set_off()
	enc._set_off()
	await _frames(80)
	check("a second press skips it, and still leaves only once", went.size() == 1, str(went))
	enc.queue_free()
	await _frames(2)

func _escort() -> void:
	var enc = await _fight(true)
	check("the escort is there", not enc.ally.is_empty())
	var plans := {}
	var heads := 0.0
	for i in 900:
		await get_tree().process_frame
		if enc.outcome != "" or enc.ally.is_empty():
			break
		GameState.ship.hull = 100.0 if i < 450 else 20.0      # in trouble in the second half
		enc.them["hull"] = float(enc.c["hull_mj"])
		plans[String(enc.ally.get("plan", ""))] = true
		heads = maxf(heads, Vector2(enc.ally["v"]).length())
	check("the escort uses more than one plan", plans.size() >= 3, str(plans.keys()))
	check("and covers us when we are hurt", plans.has("cover"), str(plans.keys()))
	check("without flying off at silly speed", heads < 400.0, "%.0f" % heads)
	enc.queue_free()
	GameState.ship.hull = 100.0
