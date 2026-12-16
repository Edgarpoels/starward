extends SceneTree
func _init() -> void:
	var SC = load("res://src/sim/StarChart.gd")
	var PE = load("res://src/sim/PhysicsEconomy.gd")
	var c = SC.new()
	var count := {}
	for id in c.stars:
		var line := "%s %s:" % [id, c.stars[id]["type"]]
		for b in c.planets(id):
			var g: float = PE.surface_gravity_g(float(b["mass_kg"]), float(b["radius_m"]))
			line += " %s(%.2fAU %d°C %.2fg %sbar)" % [b["world"], b["orbit_au"], b["temp_max_c"], g, str(b["pressure_bar"])]
			count[b["world"]] = count.get(b["world"], 0) + 1
		print(line)
	print(count)
	quit()
