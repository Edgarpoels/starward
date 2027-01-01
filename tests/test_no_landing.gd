extends Node
## Worlds closed to landing say why (owner, 30 December 2026: Venus did not). `-- --shots=<folder>` saves pictures.
const Scoop = preload("res://src/sim/Scoop.gd")
const NoLanding = preload("res://src/sim/NoLanding.gd")
var passes := 0
var fails := 0
var shots := ""
var main: Node

func check(label: String, ok: bool, detail := "") -> void:
	if ok: passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func frames(k: int) -> void:
	for i in k: await get_tree().process_frame

func shot(n: String) -> void:
	if shots == "": return
	await get_tree().create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, n])

func button(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if b.text.begins_with(text) and not b.is_queued_for_deletion(): return b
	return null

func words(root: Node) -> String:
	var out := ""
	for l in root.find_children("*", "Label", true, false): out += l.text + "\n"
	return out

func _ready() -> void:
	GameState.testing = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
	get_window().size = Vector2i(1280, 720)
	GameState.new_game()
	Guide.active()
	GameState.story.flags["tut"] = 999
	var closed := 0
	for star in GameState.galaxy.chart.stars.keys():
		if star != "sol": GameState.galaxy.star_bodies(star)
	for b in GameState.galaxy.bodies.values():
			if Scoop.giant(b): continue
			if not NoLanding.closed(b): continue
			closed += 1
			for tier in ["support", "core", "stretch"]:
				var c := NoLanding.card(b, tier)
				check("%s has a reason" % b["name"], c["lines"].size() >= 1 and not "not safe" in c["lines"][0], str(c["lines"]))
	print("closed worlds: ", closed)
	check("some worlds are closed", closed >= 3, str(closed))
	check("92 bar is about 920 m of sea", absi(NoLanding.depth_m(92.0) - 915) <= 10, str(NoLanding.depth_m(92.0)))
	main = load("res://src/scenes/Main.tscn").instantiate()
	add_child(main)
	await frames(4)
	for tier in ["support", "core"]:
		GameState.story.difficulty = tier
		GameState.ship.location = "venus"
		GameState.goto("OrbitalScan")
		await frames(12)
		var o = main.current
		check("Venus: no dead LAND key", button(o, "LAND") == null)
		var w := button(o, "NO LANDING")
		check("Venus: a key that can be pressed", w != null and not w.disabled)
		w.pressed.emit()
		await frames(4)
		var card: Control = o.why_box
		var txt := words(card)
		check("says the heat, the pressure and what to do", "467" in txt and "92" in txt and "LOG SURVEY" in txt and "melt lead" in txt, txt)
		var r := card.get_global_rect()
		check("the card fits the screen", get_viewport().get_visible_rect().encloses(r), str(r))
		await shot("venus_" + tier)
		w.pressed.emit()          # pressed twice: still one card
		await frames(3)
		button(o.why_box, "BACK").pressed.emit()
		await frames(3)
		check("BACK shuts it", o.why_box == null)
		o._map_mode()
		await frames(4)
		check("the map says so too", "Nobody can land here" in words(o))
		o._fly_down()
		await frames(2)
		check("no way round it", o.mode != "descent" and o.page != "entry")
	await shot("venus_map")
	GameState.ship.location = "moon"
	GameState.goto("OrbitalScan")
	await frames(12)
	check("the Moon still has LAND", button(main.current, "LAND") != null and not button(main.current, "LAND").disabled and button(main.current, "NO LANDING") == null)
	# a world with a ruin shows where it is: from orbit, on the map, and on the ground
	for id in ["mars", "ganymede"]:
		GameState.ship.location = id
		GameState.goto("OrbitalScan")
		await frames(12)
		var o = main.current
		o._scan_mode()
		await frames(2)
		check(id + ": SCAN tells of the ruin", "gold ring" in words(o))
		if id == "mars": await shot("mars_scan")
		o._map_mode()
		await frames(3)
		check(id + ": the map is ready to land by it", o.site == o.ruin_site() and button(o, "★ RUIN") != null)
		check(id + ": the ruin is on dry ground", o.Terrain.classify(o.b, o.site)["cls"] != "sea")
		check(id + ": the same place every time", o.site == o.ruin_site())
		if id == "mars": await shot("mars_map")
		GameState.ctx = {"site": o.site}
		GameState.goto("RoverSurface")
		await frames(20)
		var r = main.current
		r.overview_t = 0.0
		check(id + ": the way is shown on the ground", r.find_way_text().begins_with("RUINS") and r.find_way_text().ends_with("m"), r.find_way_text())
		if id == "mars":
			await get_tree().create_timer(1.5).timeout
			await shot("mars_ground")
		r.tv = r.find_pos + Vector2(8, 0)
		r.set("rp", r.tv)
		await frames(3)
		check(id + ": there: what to press", "press E" in r.find_way_text() or "ACTION" in r.find_way_text(), r.find_way_text())
		r._find()
		check(id + ": surveyed, so no more arrow", r.find_way_text() == "" and r.ruins_open())
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
