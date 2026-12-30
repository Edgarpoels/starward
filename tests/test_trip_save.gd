extends Node
## Saving on a planet (owner, 22 Dec: closing the browser there lost the trip), and the phone fixes
## B4, B6 and B9 of the audit: Back above the long lists, hangar tabs off the part's name, hints that
## name the phone's own buttons.
##   godot --headless --path . --fixed-fps 30 res://tests/test_trip_save.tscn -- --boardtest

const WORDS = preload("res://src/scenes/touch_words.gd")
const Gear = preload("res://src/sim/Gear.gd")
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

func _go(scene: String) -> Node:
	GameState.goto(scene)
	await _frames(8)
	return main.current

func _named(root: Node, prefix: String) -> Button:
	if root is Button and (root as Button).text.begins_with(prefix) and (root as Button).is_visible_in_tree():
		return root
	for c in root.get_children():
		var b := _named(c, prefix)
		if b:
			return b
	return null

func _where(n: Node) -> String:
	return String(n.get_script().resource_path).get_file()

func _ready() -> void:
	GameState.testing = true
	get_window().size = Vector2i(1280, 720)        # headless opens a tiny window, which makes the fonts too tall
	main = load("res://src/scenes/Main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	await _frames(20)
	GameState.new_game()

	# landing saves; the save says where you are
	GameState.ship.location = "moon"
	GameState.ctx = {"site": Vector2(0.42, 0.4)}
	var r: Node = await _go("RoverSurface")
	check("landing saves the game", GameState.load_game(1) and GameState.resume_scene() == "RoverSurface")
	check("the save knows the world and the site", GameState.ship.location == "moon" and Vector2(GameState.ctx["site"]).distance_to(Vector2(0.42, 0.4)) < 0.0001)

	# mine a deposit, drive off, close the browser, Continue
	r = await _go("RoverSurface")
	var n0: int = r.deposits.size()
	var d: Dictionary = r.deposits[0]
	var t0: float = float(d["tonnes"])
	d["revealed"] = true
	r.last_dry = r.lander_pos + Vector2(40, 10)
	r.mining = 0
	r.dug_t = minf(0.5, t0 * 0.5)
	var dug: float = r.dug_t
	r._finish_mine()
	var hold: float = GameState.ship.cargo_mass_t()
	var mu: float = GameState.ship.credits
	check("mining filled the hold", hold > 0.0)
	var title: Node = await _go("Title")
	GameState.new_game()
	title._continue()
	await _frames(8)
	r = main.current
	check("Continue goes back to the planet", _where(r) == "RoverSurface.gd", _where(r))
	check("with the ore and the money", absf(GameState.ship.cargo_mass_t() - hold) < 0.001 and GameState.ship.credits == mu)
	check("the mined deposit is not full again", r.deposits.size() == n0 and absf(float(r.deposits[0]["tonnes"]) - (t0 - dug)) < 0.01, "%s %s" % [r.deposits.size(), r.deposits[0]["tonnes"]])
	check("the deposit found is still marked", bool(r.deposits[0]["revealed"]))
	check("the TV is where it was", r.rp.distance_to(r.lander_pos + Vector2(40, 10)) < 3.0, str(r.rp - r.lander_pos))
	check("the TV's bin still has its ore", absf(r.load_t - dug) < 0.01)
	await _frames(40)
	r._interact()
	check("the game carries on: driving and digging still work", r.is_processing() and is_finite(r.rp.x))

	# Continue does not count the landing twice for a contract
	var before: String = JSON.stringify(GameState.story.to_dict())
	GameState.load_game(1)
	var loaded: String = JSON.stringify(GameState.story.to_dict())
	await _go("RoverSurface")
	check("Continue does not count as another landing", JSON.stringify(GameState.story.to_dict()) == loaded, before.left(0))

	# into the ruins and out: the same trip, so the ore does not grow back
	GameState.ship.location = "ganymede"
	GameState.ctx = {"site": Vector2(0.42, 0.4)}
	r = await _go("RoverSurface")
	var kept: int = r.deposits.size()
	r.deposits.remove_at(0)
	r.find_done = true
	r.enter_ruins()
	check("entering the ruins saves at the door", FileAccess.get_file_as_string(GameState.save_path(1)).contains("\"at\""))
	await _frames(10)
	check("the ruins open", _where(main.current) == "RuinExplore.gd", _where(main.current))
	main.current._leave_now()
	await _frames(10)
	check("out of the ruins the mined ore stays mined", _where(main.current) == "RoverSurface.gd" and main.current.deposits.size() == kept - 1, "%s" % main.current.get("deposits").size())

	# docking, and saves from before, still continue at the Spaceport
	var deck: Node = await _go("StarportDeck")
	GameState.load_game(1)
	check("after docking, Continue is at the Spaceport", GameState.resume_scene() == "StarportDeck")
	GameState.ship.location = "mars"
	GameState.save_game(1)
	GameState.load_game(1)
	check("a save without a place (an older one) goes to the Spaceport", GameState.resume_scene() == "StarportDeck")
	GameState.save_game(1, {"world": "moon", "site": [0.4, 0.4]})
	GameState.load_game(1)
	check("a place that does not match the ship is ignored", GameState.resume_scene() == "StarportDeck")

	# a real save made by the live version of 22 December, before armour, loot and the new moons
	DirAccess.make_dir_recursive_absolute("user://saves")
	var fo := FileAccess.open(GameState.save_path(1), FileAccess.WRITE)
	fo.store_string(FileAccess.get_file_as_string("res://tests/fixtures/save_live_2212.json"))
	fo.close()
	check("an older save loads", GameState.load_game(1) and GameState.ship.captain == "Old Save" and GameState.ship.credits == 4321.0 and GameState.ship.fuel_t == 17.5)
	check("its trip goes on, on the Moon", GameState.resume_scene() == "RoverSurface")
	r = await _go("RoverSurface")
	check("with the one deposit it had left", r.deposits.size() == 1 and absf(float(r.deposits[0]["tonnes"]) - 1.5) < 0.001 and absf(r.load_t - 0.5) < 0.001)
	check("everyone in it has a weapon now", GameState.ship.crew.all(func(c): return String(c.get("gear", {}).get("hand", "")) != ""))

	# loot and worn armour come back with a trip on a tiny moon
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	GameState.new_game()
	GameState.ship.location = "phobos"
	for i in 6:
		GameState.ship.add_loot(Gear.roll(rng, 5, 3.0, 1))
	GameState.ship.equip_loot(GameState.ship.crew[0], 0)
	GameState.ctx = {"site": Vector2(0.4, 0.4)}
	r = await _go("RoverSurface")
	var lock: Array = GameState.ship.locker.duplicate()
	var worn: String = JSON.stringify(GameState.ship.crew[0]["gear"])
	r.deposits.pop_back()
	r._save_trip()
	var left: int = r.deposits.size()
	GameState.new_game()
	check("a new game starts with an empty locker", GameState.ship.locker.is_empty())
	GameState.load_game(1)
	r = await _go(GameState.resume_scene())
	check("Phobos: Continue goes back there", _where(r) == "RoverSurface.gd" and String(r.b["id"]) == "phobos" and r.micro_g())
	check("Phobos: the same deposits are left", r.deposits.size() == left)
	check("the locker comes back, abilities and all", lock.size() >= 5 and GameState.ship.locker == lock and GameState.ship.locker.all(func(i): return not Gear.item(String(i)).is_empty()), str(GameState.ship.locker))
	check("and so does what the crew wear", JSON.stringify(GameState.ship.crew[0]["gear"]) == worn, worn)
	await _go("StarportDeck")

	# B4: Back is above the list, in view, in the rooms with long lists
	for mode in ["off", "on"]:
		TouchPad.mode = mode
		TouchPad._apply_mode()
		deck = await _go("StarportDeck")
		for id in ["ops", "quarters", "airlock"]:
			deck._open(id)
			await _frames(4)
			var b := _named(deck.panel, "Back to the deck")
			check("%s, pad %s: Back is in view above the list" % [id, mode], b != null and b.get_global_rect().position.y < 60.0 and b.get_global_rect().end.y < deck.panel_box.get_parent().global_position.y + 1.0)
		_named(deck.panel, "Back to the deck").pressed.emit()
		check("pad %s: Back closes the room" % mode, deck.open_door == "")
		# B6: the hangar's tabs and Back are clear of the part's name and the screen's edge
		deck._open_hangar("ship")
		await _frames(6)
		var h: Node = deck.hangar
		var name_r: Rect2 = (h.detail.get_child(0) as Control).get_global_rect()
		var back := _named(h, "Back")
		for k in h.tabs.values() + [back]:
			check("hangar, pad %s: %s is clear of the part's name" % [mode, k.text], not (k as Control).get_global_rect().intersects(name_r), "%s %s" % [k.get_global_rect(), name_r])
		check("hangar, pad %s: Back is inside the screen" % mode, back.get_global_rect().end.x <= 638.0, str(back.get_global_rect()))
		check("hangar, pad %s: %s" % [mode, "no key names" if mode == "on" else "key names"], back.text.contains("Esc") == (mode == "off"), back.text)

	# B9: hints on a phone
	check("fight hint", WORDS.of("Fly away to part company, or hold G to warp out.") == "Fly away to part company, or hold WARP to get away.")
	check("boarding hint", WORDS.of("Squad of 2, WEDGE. Right-click a spot to march.") == "Squad of 2, WEDGE. Press and hold a spot to march.")
	check("ruin hint", WORDS.of("FOREBEAR RUINS. W A S D or the arrow keys walk. Hold the mouse button on an enemy to shoot. Shift: roll. R: strike. H: medkit. I: gear. Tab: change person.").begins_with("FOREBEAR RUINS. Push the stick to walk"))
	check("a mineral's formula is left alone", WORDS.of("Mined 1.0 t of graphite (C).") == "Mined 1.0 t of graphite (C).")
	check("an ordinary sentence is left alone", WORDS.of("The Hive clicks a number pattern.") == "The Hive clicks a number pattern.")
	check("a button drops its key", WORDS.button("STAR MAP (M)") == "STAR MAP" and WORDS.button("SHIP [1]") == "SHIP")
	# every hint in the list that a scene sends really is in a scene's text, so the list cannot go stale
	var code := ""
	for dir in ["res://src/scenes", "res://autoload"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and f != "touch_words.gd":
				code += FileAccess.get_file_as_string(dir + "/" + f)
	var stale := []
	for p in WORDS.PHRASES:
		var k: String = p[0]
		if not code.contains(k) and not k.contains("T: line · O") and not k.contains("T: wedge · O") and not k.contains("3 s"):
			stale.append(k)
	check("no stale phrases in the list", stale.is_empty(), str(stale))
	TouchPad.mode = "auto"
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
