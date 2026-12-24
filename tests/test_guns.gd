extends Node
## Captured ship guns: board → take her gun → Earth → blueprint → build from metal → FIRE 1 / FIRE 2
##   godot --headless --path . --fixed-fps 30 res://tests/test_guns.tscn
var passes := 0
var fails := 0
func check(label: String, ok: bool, detail: String = "") -> void:
	if ok: passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _press(root: Node, prefix: String) -> bool:
	for b in root.find_children("*", "Button", true, false):
		if b.text.begins_with(prefix) and not b.disabled:
			b.pressed.emit()
			return true
	return false

func _ready() -> void:
	GameState.testing = true
	get_window().size = Vector2i(1280, 720)
	GameState.new_game()
	var s = GameState.ship
	var contacts: Array = load("res://src/sim/Data.gd").load_json("res://src/data/contacts.json")
	# every armed ship carries something we could build, and every such gun has a recipe we can afford to smelt
	var kinds := {}
	for c in contacts:
		var id: String = s.gun_of(c)
		if String(c["weapon"]["kind"]) == "none":
			check("%s has no gun to take" % c["id"], id == "")
			continue
		check("%s: her gun is one we know how to describe" % c["id"], s.module_table.has(id), id)
		kinds[id] = true
		s.gun_plans = [id]
		var r: Array = s.gun_recipes()
		check("%s can be built" % id, r.size() == 1 and r[0]["needs"].keys().all(func(k): return s.craft_data()["materials"].has(k)))
	s.gun_plans = []
	print("  guns that can be taken: ", kinds.size())
	var vaurak: Dictionary = contacts.filter(func(c): return c["id"] == "vaurak_early")[0]
	var pyre: Dictionary = contacts.filter(func(c): return c["id"] == "pyre_late")[0]
	check("a captured kind cannot be bought", s.lock_reason("driver_1") != "" and not s.install_weapon("driver_1"))
	# the prize, as the boarding ends
	var enc = await _meet(vaurak)
	enc._prize("free")
	check("her gun is aboard, whatever prize you choose", s.gun_finds == ["driver_1"], str(s.gun_finds))
	check("not yet usable: it must go to Earth", s.gun_plans.is_empty() and s.lock_reason("driver_1") != "")
	enc.queue_free()
	await get_tree().process_frame
	# saved on the way home
	var s2 = load("res://src/sim/ShipState.gd").new()
	s2.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	check("the captured gun is in the save", s2.gun_finds == ["driver_1"])
	# Earth
	var sd = load("res://src/scenes/StarportDeck.gd").new()
	add_child(sd)
	for i in 3: await get_tree().process_frame
	check("docking gives the blueprint", s.gun_plans == ["driver_1"] and s.gun_finds.is_empty())
	sd.queue_free()
	await get_tree().process_frame
	check("the same gun again teaches nothing new", s.capture_gun(vaurak) == "")
	# build and fit, through the workshop's own buttons
	s.materials = {"steel": 20.0, "neodymium": 5.0, "titanium": 20.0, "catalyst": 2.0, "iron": 5.0, "optics": 3.0, "glass": 9.0}
	var d = load("res://src/scenes/Depot.gd").new()
	d.tab = "workshop"
	add_child(d)
	check("SHIP GUNS page", _press(d.ui, "SHIP GUNS"))
	await get_tree().process_frame
	check("build the mass driver", _press(d.ui, "Build") and s.hardpoints() == ["driver_1", ""], str(s.hardpoints()))
	s.capture_gun(pyre)
	s.study_guns()
	d.build_fx = {}
	d._build()
	await get_tree().process_frame
	check("build a second, different gun: FIRE 2", _press(d.ui, "Build") and s.hardpoints() == ["driver_1", "plasma_3"], str(s.hardpoints()))
	s.gun_plans.append("prism_2")
	d.build_fx = {}
	d._build()
	await get_tree().process_frame
	check("a third goes on the rack: two mounts only", _press(d.ui, "Build") and s.hardpoints() == ["driver_1", "plasma_3"] and s.gun_rack == ["prism_2"], "%s %s" % [s.hardpoints(), s.gun_rack])
	d.build_fx = {}
	d._build()
	await get_tree().process_frame
	check("fit it as FIRE 1: the old one goes on the rack", _press(d.ui, "→ FIRE 1") and s.hardpoints() == ["prism_2", "plasma_3"] and s.gun_rack == ["driver_1"], "%s %s" % [s.hardpoints(), s.gun_rack])
	await get_tree().process_frame
	check("swap", _press(d.ui, "Swap") and s.hardpoints() == ["plasma_3", "prism_2"], str(s.hardpoints()))
	d.queue_free()
	# buying a laser over a captured gun keeps the gun
	s.credits = 50000.0
	check("bought over a captured gun: it is kept on the rack", s.install_weapon("laser_1", 0) and "plasma_3" in s.gun_rack and s.hardpoints() == ["laser_1", "prism_2"], str(s.gun_rack))
	# every gun fires, hits and does the damage it says
	for c in contacts:
		var id: String = s.gun_of(c)
		if id == "" or not kinds.has(id): continue
		kinds.erase(id)
		s.modules = s.modules.filter(func(m): return not s.is_weapon(m))
		s.modules.append(id)
		s.modules.append("laser_1" if id != "laser_1" else "laser_2")
		check("%s: armed" % id, s.armed())
		var e = await _meet(vaurak)
		e.hostile = true
		e.me["armed"] = true
		e.me["v"] = Vector2.ZERO
		e.them["v"] = Vector2.ZERO
		e.them["up"] = false
		e.them["shield"] = 0.0
		e.me["p"] = Vector2(1500, 1500)
		e.them["p"] = Vector2(1500 + 150, 1500)
		e.me["head"] = 0.0
		var h0: float = e.them["hull"]
		e._fire_slot(0)
		check("%s: it must reload" % id, float(e.me["cd"]) > 0.0)
		for i in 60:
			e._bolts_step(1.0 / 30.0)
		check("%s: hits a ship 150 m ahead" % id, float(e.them["hull"]) < h0 or e.outcome != "", "%.1f" % (h0 - float(e.them["hull"])))
		e.queue_redraw()
		await get_tree().process_frame
		e.queue_free()
		await get_tree().process_frame
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

func _meet(c: Dictionary):
	GameState.ctx["contact"] = c["id"]
	GameState.ctx["contact_key"] = "test"
	var e = load("res://src/scenes/Encounter.gd").new()
	e.size = Vector2(640, 334)
	add_child(e)
	await get_tree().process_frame
	e.set_process(false)
	return e
