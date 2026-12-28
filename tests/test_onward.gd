extends Node
## Owner, 28 Dec: landing by hand once per world, the controller's thrust, calmer turning, jumps that show the gravity,
## fuel made in space, and the cargo pod.
## godot --headless --path . --fixed-fps 30 res://tests/test_onward.tscn -- --boardtest
const Scoop = preload("res://src/sim/Scoop.gd")
const CargoPod = preload("res://src/sim/CargoPod.gd")
var bad := 0
var n := 0
var main: Node
func check(what: String, ok: bool, more := "") -> void:
	n += 1
	if not ok:
		bad += 1
	print(("ok    " if ok else "FAIL  ") + what + ("" if ok or more == "" else "  -> " + more))

func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame

func pad(b: int, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func key(k: int, on: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = on
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func open(scene: String) -> Node:
	GameState.goto(scene)
	await frames(6)
	return main.current

func button(root: Node, has: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if has in (b as Button).text and not b.is_queued_for_deletion():
			return b
	return null

func _ready() -> void:
	GameState.testing = true
	GameState.new_game()
	GameState.story_start()
	main = load("res://src/scenes/Main.tscn").instantiate()
	add_child(main)
	await frames(4)
	GameState.story.set_flag("tutorial_done")
	await _landing()
	await _thrust()
	await _jumps()
	await _fuel()
	await _pod()
	_saves()
	print("RESULT passes=%d fails=%d" % [n - bad, bad])
	get_tree().quit(1 if bad else 0)

func _landing() -> void:
	var s = GameState.ship
	s.location = "europa"
	var sc = await open("OrbitalScan")
	s.hull = 100.0
	s.fuel_t = 30.0
	check("a new world: no FLY DOWN key, LAND is the full landing", button(sc, "FLY DOWN") == null)
	sc.site = Vector2(0.4, 0.3)
	sc._entry_mode()
	sc.approach.skip_down()
	await frames(4)
	if sc.guide_box:
		sc.guide_box.queue_free()
		sc.guide_box = null
	sc.st["alt"] = 600.0 + sc._contact_h(float(sc.st["x"]))
	sc.st["angle"] = 0.6
	sc.st["vx"] = 5.0
	await frames(45)
	check("hands off: the lander levels itself and stops sliding", absf(float(sc.st["angle"])) < 0.02 and absf(float(sc.st["vx"])) < 4.0, str(sc.st))
	# owner: "by hand successfully; if failed you do it again"
	sc.st["x"] = sc.target
	sc.st["alt"] = sc._contact_h(sc.target) + 0.3
	sc.st["vy"] = -30.0
	await frames(20)
	check("a crash does not count as knowing the world", String(sc.result) == "CRASH" and not "europa" in s.landed, String(sc.result))
	sc = await open("OrbitalScan")
	s.hull = 100.0
	s.fuel_t = 30.0
	sc.site = Vector2(0.4, 0.3)
	sc._land_pressed()
	check("... so LAND is by hand again", not sc.auto_down and sc.mode == "entry" and button(sc, "FLY DOWN") == null, String(sc.mode))
	sc.approach.skip_down()
	await frames(4)
	if sc.guide_box:
		sc.guide_box.queue_free()
		sc.guide_box = null
	# what crashed the owner on Europa: a small angle at touchdown
	sc.st["x"] = sc.target
	sc.st["alt"] = sc._contact_h(sc.target) + 0.3
	sc.st["vy"] = -4.0
	sc.st["vx"] = 1.0
	sc.st["angle"] = deg_to_rad(17.0)
	await frames(20)
	check("a small angle is not a crash", String(sc.result) in ["SOFT LANDING", "HARD LANDING"], String(sc.result))
	check("the world is now known to the computer", "europa" in s.landed)
	s.location = "europa"
	sc = await open("OrbitalScan")
	s.hull = 100.0
	s.fuel_t = 30.0
	sc.site = Vector2(0.4, 0.3)
	check("a known world: FLY DOWN is offered", button(sc, "FLY DOWN") != null)
	sc._land_pressed()
	check("a known world: the computer lands it, no guide card", sc.auto_down and sc.guide_box == null and String(sc.descent_words()[0]).contains("computer"))
	check("... and it burns fuel", s.fuel_t < 30.0 and s.fuel_t > 0.0, str(s.fuel_t))
	var k := 0
	while not sc.landed and k < 400:
		await frames(1)
		k += 1
	check("... down in a few seconds, softly", sc.landed and String(sc.result) == "SOFT LANDING" and k < 200 and s.hull == 100.0, "%s after %d frames, hull %.0f" % [sc.result, k, s.hull])
	sc = await open("OrbitalScan")
	sc.site = Vector2(0.4, 0.3)
	sc._fly_down()
	check("FLY DOWN is still the whole thing by hand", not sc.auto_down and sc.mode != "descent")

func _thrust() -> void:
	var s = GameState.ship
	Pad.fake = true
	Pad.fake_axes = {}
	GameState.ctx = {"contact": "raiders", "contact_key": "t"}
	var e = await open("Encounter")
	e._go_hostile()
	await frames(3)
	for drift in [false, true]:
		Pad.pointer_t = 3.0 if drift else 0.0            # a worn right stick has brought the pointer up
		Pad.aim = null
		e.me["v"] = Vector2.ZERO
		e.me["head"] = 0.0
		pad(JOY_BUTTON_A, true)
		await frames(6)
		var v: Vector2 = e.me["v"]
		pad(JOY_BUTTON_A, false)
		await frames(2)
		check("in a fight A thrusts along the nose%s" % (" with the pointer showing" if drift else ""), v.x > 5.0, str(v))
		check("... and lets go", not Input.is_key_pressed(KEY_W))
	pad(JOY_BUTTON_B, true)
	await frames(2)
	check("B fires", Input.is_key_pressed(KEY_SPACE))
	pad(JOY_BUTTON_B, false)
	check("... and stops", not Input.is_key_pressed(KEY_SPACE))
	check("a stock ship turns 75 to 170 degrees a second", e._my_turn() >= 75.0 and e._my_turn() <= 170.0, str(e._my_turn()))
	# the measured swing over one second on the stick, full and half
	var got := []
	for x in [1.0, 0.5]:
		Pad.fake_axes = {JOY_AXIS_LEFT_X: x}
		await frames(12)
		var h0: float = e.me["head"]
		await frames(6)
		got.append(absf(wrapf(float(e.me["head"]) - h0, -PI, PI)))
		Pad.fake_axes = {}
		await frames(4)
	check("a gentle push on the stick turns gently", got[0] > 0.02 and got[1] < got[0] * 0.6, str(got))
	GameState.ctx = {"from": "earth"}
	var f = await open("SpaceFlight")
	f.vel = Vector2.ZERO
	f.heading = 0.0
	Pad.pointer_t = 3.0
	pad(JOY_BUTTON_A, true)
	await frames(8)
	var fv: Vector2 = f.vel
	pad(JOY_BUTTON_A, false)
	await frames(2)
	check("flying between worlds A thrusts too", fv.length() > 0.05, str(fv))
	check("... and lets go", not Input.is_key_pressed(KEY_SPACE))
	Pad.fake = false
	Pad.pointer_t = 0.0

func _hop(id: String) -> float:
	GameState.ship.location = id
	GameState.ship.cargo.clear()
	GameState.ctx = {"site": Vector2(0.42, 0.42)}
	var r = load("res://src/scenes/RoverSurface.tscn").instantiate()
	add_child(r)
	await frames(1)
	r.set_process(false)
	r.jet_fuel = 1.0
	key(KEY_SPACE, true)
	var g0: float = r.rz
	var peak := g0
	for i in 1500:
		if i == 36:
			key(KEY_SPACE, false)
		r._physics(1.0 / 60.0)
		peak = maxf(peak, r.rz)
		if i > 40 and r.grounded:
			break
	key(KEY_SPACE, false)
	r.queue_free()
	await frames(1)
	return peak - g0

func _jumps() -> void:
	var h := {}
	for id in ["mars", "moon", "ceres", "phobos"]:
		h[id] = await _hop(id)
	check("the jets lift on Mars, higher on the Moon, higher again on Ceres", h["mars"] > 0.6 and h["moon"] > h["mars"] * 2.0 and h["ceres"] > h["moon"] * 1.5, str(h))
	check("tiny Phobos: the anchor line keeps the hop small", h["phobos"] < 3.0, str(h))

func _fuel() -> void:
	var s = GameState.ship
	s.location = "jupiter"
	var sc = await open("OrbitalScan")
	s.fuel_t = 3.0
	var d0: float = GameState.story.day
	sc._refresh()
	await frames(2)
	var b := button(sc, "SCOOP FUEL")
	check("Jupiter offers SCOOP FUEL in place of LAND", b != null and not b.disabled)
	var mu: float = s.credits
	if b:
		b.pressed.emit()
	await frames(100)
	check("... the tank is full, for days and only the crew's pay", is_equal_approx(s.fuel_t, s.fuel_cap_t()) and s.credits > mu - 60.0 * (GameState.story.day - d0) and GameState.story.day > d0 + 1.0, "%.4f of %.4f t, MU %.2f to %.2f, %.1f days" % [s.fuel_t, s.fuel_cap_t(), mu, s.credits, GameState.story.day - d0])
	s.star = "alpha_cen"
	s.fuel_t = 0.0
	s.credits = -600.0
	var m = load("res://src/scenes/StarMap.gd").new()
	add_child(m)
	await frames(2)
	var k := button(m, "Skim star")
	check("a star far from home can be skimmed with no money at all", k != null and not k.disabled and not m.stranded())
	if k:
		k.pressed.emit()
	await frames(2)
	check("... the tank is full", is_equal_approx(s.fuel_t, s.fuel_cap_t()))
	m.queue_free()
	await frames(2)
	s.star = "sol"

func _pod() -> void:
	var s = GameState.ship
	s.pod = {}
	s.credits = CargoPod.PRICE - 1.0
	check("no pod without the money", not CargoPod.buy(s))
	s.credits = CargoPod.PRICE + 1000.0
	s.location = "earth"
	var y = await open("StarportDeck")
	y._open("yard")                          # the door goes straight into the hangar
	await frames(4)
	await frames(2)
	var b := button(y.hangar, "Buy cargo pod")
	check("the yard sells it", b != null and not b.disabled)
	if b:
		b.pressed.emit()
	await frames(2)
	check("... it is yours and paid for", CargoPod.state(s) == "home" and is_equal_approx(s.credits, 1000.0), str(s.credits))
	s.pod = {}
	y._open("airlock")
	await frames(2)
	check("the airlock offers one too", button(y.panel_box, "Buy a cargo pod") != null)
	s.pod = {"state": "home", "left": 0.0, "leg": 40.0, "lots": []}
	s.cargo.clear()
	s.add_cargo("nickel_iron", 30.0, 0.8)
	GameState.ctx = {"from": "earth"}
	var f = await open("SpaceFlight")
	var sb := button(f, "SEND ORE")
	check("out in space: SEND ORE TO EARTH", sb != null)
	var t0: float = s.cargo_mass_t()
	var worth: float = CargoPod.load_plan(s)["mu"]
	if sb:
		sb.pressed.emit()
	await frames(2)
	check("20 t leaves the hold, no pay yet", is_equal_approx(t0 - s.cargo_mass_t(), CargoPod.CAP_T) and is_equal_approx(s.credits, 1000.0), "%.1f" % (t0 - s.cargo_mass_t()))
	check("... and it can't be sent twice", CargoPod.send(s, GameState.story, 0.0).is_empty())
	var again = s.get_script().new()
	again.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	check("a save in the middle keeps the pod and its load", CargoPod.state(again) == "out" and (again.pod["lots"] as Array).size() == 1)
	var secs := 0.0
	while CargoPod.state(s) == "out" and secs < 200.0:
		CargoPod.tick(s, GameState.story, 1.0)
		secs += 1.0
	check("paid when it reaches Earth, after a short wait", absf(s.credits - 1000.0 - worth) < 1.0 and secs > 20.0 and secs < 60.0, "%.0f s, %.0f MU" % [secs, s.credits - 1000.0])
	while CargoPod.state(s) == "back" and secs < 200.0:
		CargoPod.tick(s, GameState.story, 1.0)
		secs += 1.0
	check("... and it comes back", CargoPod.state(s) == "home" and secs < 120.0, str(secs))

func _saves() -> void:
	var s = GameState.ship
	var d: Dictionary = s.to_dict()
	d.erase("pod")
	d.erase("landed")
	d["survey"] = {"mars": {"land": true, "done_land": true}, "io": {"scan": true}}
	var o = s.get_script().new()
	o.from_dict(JSON.parse_string(JSON.stringify(d)))
	check("an older save: no pod, and the worlds you had driven on are known", o.pod.is_empty() and "mars" in o.landed and not "io" in o.landed, str(o.landed))
