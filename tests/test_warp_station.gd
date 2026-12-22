extends Node
## Pluto's warp station and the Lattice Brood (WarpStation, WarpCore, CoilPanel, the RuinExplore hand-off).
##   godot --headless --path . res://tests/test_warp_station.tscn
const WS = preload("res://src/sim/WarpStation.gd")
var passes := 0
var fails := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL %s  %s" % [label, detail])

func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame

func _ready() -> void:
	GameState.testing = true
	GameState.new_game()
	var story = GameState.story
	story.flags.erase(WS.FLAG_OPEN)
	story.flags.erase(WS.STATE)
	# --- the ring maths: v = f × λ, a whole number of waves round the 12 m ring
	check("coil frequencies: 950, 1,425 and 1,900 Hz", is_equal_approx(WS.freq(2), 950.0) and is_equal_approx(WS.freq(3), 1425.0) and is_equal_approx(WS.freq(4), 1900.0))
	check("wavelengths: 6, 4 and 3 m", is_equal_approx(WS.wavelength(2), 6.0) and is_equal_approx(WS.wavelength(3), 4.0) and is_equal_approx(WS.wavelength(4), 3.0))
	check("Support: the number of waves", WS.tuned("support", 1, 3.0) and not WS.tuned("support", 1, 4.0))
	check("Core: f in Hz, within 2 %", WS.tuned("core", 0, 950.0) and WS.tuned("core", 0, 960.0) and not WS.tuned("core", 0, 1000.0))
	check("Stretch: f in kHz", WS.tuned("stretch", 2, 1.9) and not WS.tuned("stretch", 2, 1900.0))
	check("a setting off by part of a wave does not fit the ring", absf(WS.waves_for("core", 1000.0) - round(WS.waves_for("core", 1000.0))) > 0.05)
	for tier in ["support", "core", "stretch"]:
		check("%s: every coil has its [?] sum" % tier, WS.working(tier, 1).length() > 20)
	# --- phases and damage
	check("optional: before the warden falls, jumps from Sol cost what they always did", WS.jump_fuel_factor("sol", story) == 1.0 and not load("res://src/sim/StarChart.gd").sol_gate_open())
	var d := WS.load_state(story)
	check("a fresh warden: full health, no coils", is_equal_approx(float(d["hp"]), WS.HP_MAX) and not (d["coils"] as Array).has(true))
	check("phase 1 while any coil is dead; the shell lets almost nothing through", WS.phase(d) == 1 and WS.damage_through(d, 100.0, true) < 5.0)
	d["coils"] = [true, true, true]
	check("all three coils: phase 2; the back ×2, the front ×0.25", WS.phase(d) == 2 and is_equal_approx(WS.damage_through(d, 10.0, true), 20.0) and is_equal_approx(WS.damage_through(d, 10.0, false), 2.5))
	d["hp"] = WS.HP_MAX * 0.3
	check("below 35 %: phase 3, unbound", WS.phase(d) == 3)
	WS.save_state(story, d)
	var d2 := WS.load_state(story)
	check("kept between visits: its wounds and the tuned coils", is_equal_approx(float(d2["hp"]), WS.HP_MAX * 0.3) and d2["coils"] == [true, true, true])
	story.flags.erase(WS.STATE)
	# --- the fight scene
	# a phone: 640 × 360, touch on; from the opening view every coil starts with one tap on its button
	get_window().size = Vector2i(640, 360)
	var tp0 = TouchPad
	var mode0: String = tp0.mode
	tp0.dpi_override = 2.625
	tp0.mode = "on"
	tp0._apply_mode()
	var ph: Control = load("res://src/scenes/WarpCore.tscn").instantiate()
	add_child(ph)
	tp0.on_scene(ph, "WarpCore")
	await _frames(4)
	var play := Rect2(0, 24, 640, 334 - 44 - 24)
	var ok_btns: bool = ph.coil_btns.size() == 3
	for b in ph.coil_btns:
		var r: Rect2 = (b as Button).get_global_rect()
		ok_btns = ok_btns and play.encloses(Rect2(r.position - ph.get_global_rect().position, r.size)) and r.size.y >= tp0.px(44.0) - 0.5
	check("phone: three COIL buttons up the right edge, at least 44 dp, clear of the crew bar", ok_btns)
	for i in 3:
		var c_at: Vector2 = (ph.coil_btns[i] as Button).get_global_rect().get_center()
		for down in [true, false]:
			var ev := InputEventScreenTouch.new()
			ev.index = 0
			ev.pressed = down
			ev.position = get_viewport().get_final_transform() * c_at
			Input.parse_input_event(ev)
			await _frames(2)
		var going := false
		for c in ph.crew:
			going = going or int(c["tune"]) == i
		check("phone: one tap on COIL %d sends someone to it" % (i + 1), going)
		for c in ph.crew:
			c["tune"] = -1
	ph.send_to_coil(0)
	ph._coil_buttons()
	check("a COIL button says when someone is tuning it", "tuning" in (ph.coil_btns[0] as Button).text, (ph.coil_btns[0] as Button).text)
	ph.queue_free()
	tp0.mode = mode0
	tp0._apply_mode()
	get_window().size = Vector2i(1280, 720)
	await _frames(2)
	var wc: Control = load("res://src/scenes/WarpCore.tscn").instantiate()
	add_child(wc)
	await _frames(3)
	check("the warp core builds: squad, three pylons, the warden", wc.crew.size() >= 2 and wc.pylons.size() == 3 and wc.boss != null)
	check("touch: no pad over the core (every control is a tap)", wc.touch_controls().is_empty())
	var tp = TouchPad
	var old_mode: String = tp.mode
	tp.dpi_override = 2.625
	tp.mode = "on"
	tp._apply_mode()
	tp.on_scene(wc, "WarpCore")
	await _frames(2)
	await _frames(30)                                  # let the camera settle on the squad
	var at: Vector2 = wc._screen(wc.pylons[0]["pos"] + Vector3(0, 1.4, 0)) + wc.get_global_rect().position
	for down in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.pressed = down
		ev.position = get_viewport().get_final_transform() * at
		Input.parse_input_event(ev)
		await _frames(2)
	var sent := false
	for c in wc.crew:
		sent = sent or int(c["tune"]) == 0
	check("touch: a tap on a pylon sends someone to tune it", sent)
	tp.mode = old_mode
	tp._apply_mode()
	for c in wc.crew:
		c["tune"] = -1
		c["goal"] = c["pos"]
	wc.sel = 0
	wc.send_to_coil(0)
	check("a pylon order sends someone to tune", int(wc.crew[0]["tune"]) == 0)
	for k in 1200:
		if wc.panel != null:
			break
		await get_tree().process_frame
	check("at the pylon, the coil panel opens", wc.panel != null, "crew0 %s goal %s tune %d down %s" % [wc.crew[0]["pos"], wc.crew[0]["goal"], int(wc.crew[0]["tune"]), wc.crew[0]["down"]])
	if wc.panel:
		wc.panel.set_value(1000.0 if wc.tier == "core" else 1.0)
		wc.panel._lock()
		check("a wrong lock: the coil stays dead and resets for a while", not wc.st["coils"][0] and wc.panel.reset_t > 0.0)
		wc.panel.reset_t = 0.0
		wc.panel.set_value(wc._right(0))
		wc.panel._lock()
		await _frames(1)
	check("the right setting: coil 1 sings", wc.st["coils"][0])
	wc.tune(1)
	wc.tune(2)
	check("three coils: the shell cracks (phase 2)", wc.boss.phase == 2)
	# the drawn outline is the whole truth
	var ring := {"kind": "shards", "shape": {"at": Vector3(2, 0, 2), "r": 1.5}}
	check("inside a ring of light, hit; a step outside, safe", wc.inside(ring, Vector3(2.5, 0, 2.5)) and not wc.inside(ring, Vector3(4.0, 0, 2.0)))
	var sweep := {"kind": "sweep", "shape": {"at": Vector3.ZERO, "dir": 0.0, "half": deg_to_rad(60.0), "r": 7.0}}
	check("a sweep hits in front, not behind", wc.inside(sweep, Vector3(0, 0, 4)) and not wc.inside(sweep, Vector3(0, 0, -4)))
	var lance := {"kind": "lance", "shape": {"at": Vector3.ZERO, "dir": 0.0, "len": 10.0, "w": 1.3}}
	check("a lance hits along its line, not beside it", wc.inside(lance, Vector3(0.3, 0, 6)) and not wc.inside(lance, Vector3(1.5, 0, 6)))
	wc.st["hp"] = WS.HP_MAX * 0.6
	wc.retreat()
	var kept := WS.load_state(story)
	check("RETREAT: it stays hurt, the coils stay tuned", wc.over == "retreat" and is_equal_approx(float(kept["hp"]), WS.HP_MAX * 0.6) and kept["coils"] == [true, true, true])
	wc.queue_free()
	await _frames(2)
	# a second visit: the fight picks up where it was left; then the warden falls
	var wc2: Control = load("res://src/scenes/WarpCore.tscn").instantiate()
	add_child(wc2)
	await _frames(3)
	check("back again: still cracked, still wounded", wc2.boss.phase == 2 and float(wc2.st["hp"]) <= WS.HP_MAX * 0.6 and float(wc2.st["hp"]) > WS.HP_MAX * 0.55, str(wc2.st["hp"]))     # a shot may land in the first frames
	var hold0: float = GameState.ship.cargo_mass_t()
	wc2.st["hp"] = 0.0
	await _frames(3)
	check("the warden falls: the gate is open, rift crystal in the hold", wc2.over == "won" and WS.beaten(story) and GameState.ship.cargo_mass_t() > hold0)
	var SC = load("res://src/sim/StarChart.gd")
	check("jumps from Sol cost half the fuel once the gate is open", WS.jump_fuel_factor("sol", story) == 0.5 and WS.jump_fuel_factor("tau_ceti", story) == 1.0 and SC.sol_gate_open())
	check("no clue toast while the win card is up", not story.has_clue("sol_gate"))
	wc2._leave()
	check("closing the card logs the gate's clue", story.has_clue("sol_gate"))
	check("a sound for every blow, the coils and the fall", Sound.asked.has("wc_fall") and Sound.asked.has("wc_coil1") and Sound.asked.has("wc_coil3") and Sound.asked.has("wc_crack"))
	check("tiers: softer blows on Support, the same warnings", is_equal_approx(WS.blow("support", 30.0), 18.0) and is_equal_approx(WS.blow("stretch", 30.0), 30.0))
	wc2.queue_free()
	await _frames(2)
	# --- the way in: Pluto's ruin is the warp station; the second level's lift goes to the core
	story.flags.erase(WS.FLAG_OPEN)
	var rx: Control = load("res://src/scenes/RuinExplore.tscn").instantiate()
	rx.setup({"world": "pluto", "kind": "forebear", "rooms": 9, "level": 2})
	add_child(rx)
	await _frames(3)
	check("Pluto's ruin is the warp station: Federation, station theme", rx.station and rx.kind == "federation" and String(rx.params.get("theme", "")) == "station")
	rx._to_warp_core()
	check("the second level's lift hands over to the warp core with the squad", GameState.ctx.has("warp_core") and not (GameState.ctx["warp_core"]["carry"] as Dictionary).is_empty())
	rx.queue_free()
	await _frames(2)
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
