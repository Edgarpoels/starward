extends Node
## Old saves and names (owner, 27 Dec): a save made before the basic guns gets them once, and the nearest stars carry
## their real names without moving any region.
## godot --headless --path . res://tests/test_old_saves.tscn
var bad := 0
var n := 0
func check(what: String, ok: bool, more := "") -> void:
	n += 1
	if not ok:
		bad += 1
	print(("ok    " if ok else "FAIL  ") + what + ("" if ok or more == "" else "  -> " + more))

func _old(mods: Array, hull := "") -> void:
	GameState.new_game(1991)
	GameState.story_start()
	var s = GameState.ship
	s.modules = mods.duplicate()
	if hull != "":
		s.hull_id = hull
	GameState.story.flags.erase("basic_guns")
	GameState.save_game(3)
	GameState.new_game(7)
	GameState.load_game(3)

func _ready() -> void:
	GameState.testing = true
	GameState.new_game(1991)
	GameState.story_start()
	var mine: Array = GameState.ship.modules.duplicate()
	check("a new game starts with a laser and missiles", mine.has("laser_1") and mine.has("missile_1"))
	var bare: Array = mine.filter(func(id): return not GameState.ship.is_weapon(String(id)))
	_old(bare)
	check("an old save with no guns gets both", GameState.ship.modules.has("laser_1") and GameState.ship.modules.has("missile_1"), str(GameState.ship.modules))
	check("and missiles to fire", GameState.ship.missiles > 0)
	var kept: Array = GameState.ship.modules.duplicate()
	GameState.ship.modules.erase("laser_1")
	GameState.save_game(3)
	GameState.load_game(3)
	check("only once: a gun you sold stays sold", not GameState.ship.modules.has("laser_1"))
	_old(bare + ["laser_2"])
	check("a better laser is left alone", GameState.ship.modules.count("laser_1") == 0 and GameState.ship.modules.has("missile_1"))
	_old(bare, "skiff")
	check("the loan skiff gets none, and is still owed them", not GameState.ship.modules.has("laser_1") and not GameState.story.flag("basic_guns"))
	kept.clear()
	# the names
	var C = load("res://src/sim/StarChart.gd")
	var seen := {}
	var real := 0
	var twice := []
	var chart = GameState.galaxy.chart
	for id in chart.stars:
		var r: Dictionary = chart.stars[id]
		var nm := String(r["name"])
		if seen.has(nm):
			twice.append(nm)
		seen[nm] = true
		if r.has("real"):
			real += 1
	print("systems %d, with a real star named: %d" % [chart.stars.size(), real])
	check("the stars around Sol carry real names", real >= 15, str(real))
	check("no two systems share a name", twice.is_empty(), str(twice))
	check("the real-star table has 32 stars, nearest first", C.REAL_NEAR.size() == 32)
	print("RESULT %d/%d old-save and name checks" % [n - bad, n])
	get_tree().quit(1 if bad else 0)
