extends Node
## The whole Pluto route by a scripted player: the rover on Pluto, the ruin's door, level 1, the lift, level 2,
## the lift down to the warp core; a retreat that survives a reload; back down; the warden falls; out to the
## rover; the open gate survives a reload.
##   godot --headless --path . --fixed-fps 30 res://tests/test_pluto_route.tscn -- --boardtest
const WS = preload("res://src/sim/WarpStation.gd")
var passes := 0
var fails := 0
var main: Node

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _frames(n: int = 2) -> void:
	for i in n:
		await get_tree().process_frame

func _where(n: Node) -> String:
	return String(n.get_script().resource_path).get_file() if n else "none"

func _ready() -> void:
	GameState.testing = true
	get_window().size = Vector2i(1280, 720)
	main = load("res://src/scenes/Main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	await _frames(20)
	GameState.new_game()
	GameState.story.flags.erase(WS.FLAG_OPEN)
	GameState.story.flags.erase(WS.STATE)
	# the rover on Pluto finds the ruin and goes in
	GameState.ship.location = "pluto"
	GameState.ctx = {"site": Vector2(0.42, 0.4)}
	GameState.goto("RoverSurface")
	await _frames(10)
	var r: Node = main.current
	check("the rover lands on Pluto and finds a ruin", _where(r) == "RoverSurface.gd" and String(r.find_kind) == "ruin", "%s %s" % [_where(r), r.get("find_kind")])
	r.find_done = true
	r.enter_ruins()
	await _frames(10)
	var rx: Node = main.current
	check("level 1 of the warp station", _where(rx) == "RuinExplore.gd" and rx.station and int(rx.level) == 1)
	rx._go_level(2, "lift")                         # the lift (take_lift's own step once the squad stands on it)
	await _frames(10)
	rx = main.current
	check("level 2 of the warp station", _where(rx) == "RuinExplore.gd" and rx.station and int(rx.level) == 2)
	check("level 2's lift goes down to the core", not (rx.L["lift"] as Dictionary).is_empty())
	rx._to_warp_core()
	await _frames(10)
	var wc: Node = main.current
	check("the lift reaches the warp core with the squad", _where(wc) == "WarpCore.gd" and wc.crew.size() >= 2, _where(wc))
	# a retreat with the warden half beaten, then the game is closed and continued
	wc.tune(0)
	wc.tune(1)
	wc.st["hp"] = WS.HP_MAX * 0.5
	wc.retreat()
	await _frames(2)
	wc._leave()
	await _frames(10)
	rx = main.current
	check("RETREAT: back up the lift to level 2", _where(rx) == "RuinExplore.gd" and int(rx.level) == 2)
	GameState.new_game()
	check("the save keeps the warden's wounds and the tuned coils", GameState.load_game(1) and is_equal_approx(float(WS.load_state(GameState.story)["hp"]), WS.HP_MAX * 0.5) and WS.load_state(GameState.story)["coils"] == [true, true, false])
	check("and the trip's place (Continue goes back to Pluto)", GameState.resume_scene() == "RoverSurface" and GameState.ship.location == "pluto")
	# down again: the fight picks up where it was left; the warden falls
	GameState.ctx = {"ruin": {"world": "pluto", "kind": "federation", "rooms": 10, "theme": "station", "level": 2, "arrive": "lift"},
		"ruin_return": {"scene": "RoverSurface", "site": Vector2(0.42, 0.4), "world": "pluto"}}
	GameState.goto("RuinExplore")
	await _frames(10)
	main.current._to_warp_core()
	await _frames(10)
	wc = main.current
	check("back in the core: still wounded, two coils singing", _where(wc) == "WarpCore.gd" and float(wc.st["hp"]) <= WS.HP_MAX * 0.5 and wc.st["coils"] == [true, true, false])
	wc.tune(2)
	wc.st["hp"] = 0.0
	await _frames(4)
	check("the warden falls", wc.over == "won")
	wc._leave()
	await _frames(10)
	check("out to the rover on Pluto", _where(main.current) == "RoverSurface.gd" and GameState.ship.location == "pluto", _where(main.current))
	GameState.save_game(1, {})
	GameState.new_game()
	GameState.load_game(1)
	check("after a reload the gate is still open, the clue logged, the crystal in the hold", WS.beaten(GameState.story) and GameState.story.has_clue("sol_gate") and GameState.ship.cargo.any(func(l): return String(l["id"]) == "rift_crystal"))
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
