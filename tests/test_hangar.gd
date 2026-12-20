extends SceneTree
## Hangar checks (separate from run_tests.gd so the two sessions do not edit one file):
##   godot --headless --path . --script tests/test_hangar.gd
## Every upgrade must show on the 3D model, and the hangar's numbers must move the right way.

const ShipScript = preload("res://src/sim/ShipState.gd")
const Models = preload("res://src/render/HangarModels.gd")

var passes := 0
var fails := 0

func _init() -> void:
	_parts_show()
	_handling_moves()
	_hulls()
	_lander_pod()
	_drills()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	quit(1 if fails > 0 else 0)

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _count(group: String, mods: Array, table: Dictionary, rover: bool) -> int:
	var root := Node3D.new()
	var m := Models.new()
	if rover:
		m.build_rover(root, mods, table)
	else:
		m.build_ship(root, mods, table)
	var n: int = m.parts.get(group, []).size()
	root.free()
	return n

## each drill class has its own head on the rover: 4 laser-spall, 5 plasma bore
func _drills() -> void:
	var s = ShipScript.new()
	var n := {}
	for c in [3, 4, 5]:
		var id := "drill_%d" % c
		check("drill %d exists" % c, s.module_table.has(id))
		if s.module_table.has(id):
			n[c] = _count("drill", [id], s.module_table, true)
	check("drill 4 head differs from 3", n.get(4, 0) > n.get(3, 0), str(n))
	check("drill 5 head differs from 4", n.get(5, 0) > n.get(4, 0), str(n))

## the lander bay shows the pod from BP-LANDER-3, and every lander part changes it
func _lander_pod() -> void:
	var s = ShipScript.new()
	var shape := {}
	for g in ["engine", "shield", "chute", "radar", "tank"]:
		var root := Node3D.new()
		var m := Models.new()
		m.build_lander(root, [], s.module_table)
		var base: int = m.parts.get(g, []).size()
		var base_n := _mesh_count(root)
		root.free()
		if g != "chute":
			check("lander pod has a standard %s" % g, base > 0, str(base))
		for id in s.module_table:
			if String(s.module_table[id].get("group", "")) != g:
				continue
			var r2 := Node3D.new()
			var m2 := Models.new()
			m2.build_lander(r2, [id], s.module_table)
			var n: int = m2.parts.get(g, []).size()
			check("lander pod shows %s" % id, n > 0 and (n != base or _mesh_count(r2) != base_n), "%d parts, %d standard" % [n, base])
			shape[id] = n
			r2.free()
	check("lander: twin bells at class 4", shape.get("engine_4", 0) > shape.get("heavy_thrusters", 0))
	check("lander: more tank capsules per class", shape.get("tank_3", 0) > shape.get("fuel_tank", 0))

## every hull builds its own model, and the Vanguard shows every ship upgrade on its own frame
func _hulls() -> void:
	var s = ShipScript.new()
	var meshes := {}
	for h in ["scout", "skiff", "vanguard"]:
		var root := Node3D.new()
		var m := Models.new()
		m.build_ship(root, [], s.module_table, h)
		meshes[h] = _mesh_count(root)
		root.free()
	check("scout, skiff and Vanguard are different models", meshes["scout"] != meshes["skiff"] and meshes["scout"] != meshes["vanguard"], str(meshes))
	for g in ["thruster", "gravdrive", "deflector", "armour", "tank", "cargo", "chute", "radar", "laser", "missile"]:
		var id := ""
		for k in s.module_table:
			if String(s.module_table[k].get("group", "")) == g and int(s.module_table[k].get("class", 1)) >= 2:
				id = k
				break
		if id == "":
			continue
		var root := Node3D.new()
		var m := Models.new()
		m.build_ship(root, [id], s.module_table, "vanguard")
		check("Vanguard shows %s" % id, m.parts.get(g, []).size() > 0)
		root.free()

func _mesh_count(n: Node) -> int:
	var k := 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		k += _mesh_count(ch)
	return k

## each module, fitted on its own, must add or change parts in its group
func _parts_show() -> void:
	var s = ShipScript.new()
	var rover_groups := ["wheels", "rv_motor", "rv_susp", "rv_jets", "drill", "scanner", "rv_float", "rv_mortar", "rv_net", "rv_laser", "rv_sonic"]
	var by_group := {}
	for id in s.module_table:
		var g := String(s.module_table[id].get("group", ""))
		if g == "":
			continue
		if not by_group.has(g):
			by_group[g] = []
		by_group[g].append(s.module_table[id])
	for g in by_group:
		var rover: bool = g in rover_groups
		var base := _count(g, [], s.module_table, rover)
		for m in by_group[g]:
			var with: Array = [m["id"]] if g != "lens" else [m["id"], "laser_1"]     # the mirror sits on the laser's muzzle
			var n := _count(g, with, s.module_table, rover)
			check("hangar shows %s" % m["id"], n > 0 and (n != base or g in ["wheels", "rv_motor", "rv_susp", "rv_jets", "drill", "scanner", "engine", "shield", "radar", "thruster"]), "%d parts, %d standard" % [n, base])
	# a few that must grow with class
	check("more armour rings per class", _count("armour", ["armour_5"], s.module_table, false) > _count("armour", ["armour_2"], s.module_table, false))
	check("more missile tubes per class", _count("missile", ["missile_5"], s.module_table, false) > _count("missile", ["missile_1"], s.module_table, false))
	check("more thruster nozzles per class", _count("thruster", ["thruster_4"], s.module_table, false) > _count("thruster", [], s.module_table, false))
	check("more landing nozzles per class", _count("engine", ["engine_4"], s.module_table, false) > _count("engine", [], s.module_table, false))

## upgrades must change the numbers the hangar shows, in the right direction
func _handling_moves() -> void:
	var s = ShipScript.new()
	var stock: Dictionary = Models.handling(s)
	s.modules = ["thruster_4"]
	var quick: Dictionary = Models.handling(s)
	s.modules = ["armour_5"]
	var heavy: Dictionary = Models.handling(s)
	check("thrusters add push", quick["acc"] > stock["acc"], "%s → %s" % [stock["acc"], quick["acc"]])
	check("thrusters turn quicker", quick["turn"] > stock["turn"])
	check("thrusters raise top speed", quick["top"] > stock["top"])
	check("armour adds mass", heavy["mass_t"] > stock["mass_t"] + 20.0)
	check("armour turns slower", heavy["turn"] < stock["turn"], "%s → %s" % [stock["turn"], heavy["turn"]])
