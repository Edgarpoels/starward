extends Node
## Lander descent (owner, 22 Dec: "it crashes and nothing happens"): a crash tumbles, shows the
## CRASH card with why and a choice (never a silent jump to the rover); RETRY works by touch;
## a soft landing reaches the rover; a breached hull offers the tow; the guide card's button
## takes a tap. Run with the game's autoloads and the touch pad on:
##   godot --headless --path . --fixed-fps 30 res://tests/test_lander.tscn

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

func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.pressed = down
		ev.position = get_viewport().get_final_transform() * at
		Input.parse_input_event(ev)
		await _frames(2)

func _button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text:
		return root
	for c in root.get_children():
		var b := _button(c, text)
		if b:
			return b
	return null

func _text(root: Node) -> String:
	var out := ""
	if root is Label:
		out += (root as Label).text + "\n"
	for c in root.get_children():
		out += _text(c)
	return out

func _descent() -> Node:
	GameState.goto("OrbitalScan")
	await _frames(20)
	var cur: Node = main.current
	cur._entry_mode()
	cur.approach.skip_down()
	await _frames(4)
	return cur

func _drop(cur: Node, down: float, side: float = 0.0) -> void:
	# put the lander just over the pad with this speed, and let it touch down
	var x: float = cur.target
	cur.st["x"] = x
	cur.st["alt"] = cur._contact_h(x) + 0.4
	cur.st["vy"] = -down
	cur.st["vx"] = side
	cur.st["angle"] = 0.0
	cur.burn_hold = false
	await _frames(30)

## owner, 27 Dec: "crash landed twice on Mars; the boosters did not slow the lander enough". Somebody who does what the
## top line says a full second late must still get down, with an empty hold and with a full one.
func _late_pilot() -> void:
	for id in ["mars", "moon"]:
		for load_t in [0.0, 15.0, 20.0]:
			var s = GameState.ship
			s.hull = 100.0
			s.fuel_t = 25.0
			s.cargo.clear()
			if load_t > 0.0:
				s.cargo.append({"id": "olivine", "tonnes": load_t, "purity": 0.9})
			s.location = id
			var cur: Node = await _descent()
			if cur.guide_box:
				cur.guide_box.queue_free()
				cur.guide_box = null
			var v0: float = -float(cur.st["vy"])
			cur.st["x"] = cur.target
			var said: Array = []
			var k := 0
			while String(cur.result) == "" and k < 30 * 240:
				k += 1
				cur.st["x"] = cur.target                   # this one only works the engine
				cur.st["vx"] = 0.0
				var w := String(cur.descent_words()[0])
				said.append(w.begins_with("Hold BURN") or (w.begins_with("Gently") and -float(cur.st["vy"]) > 2.5))
				cur.burn_hold = bool(said[maxi(0, said.size() - (31 if w.begins_with("Hold") else 8))])
				await get_tree().process_frame
			cur.burn_hold = false
			check("%s with %d t aboard: a player a second late still lands (from %d m/s)" % [id, int(load_t), int(v0)], String(cur.result) in ["SOFT LANDING", "HARD LANDING"], "%s at %.1f m/s, fuel %.1f" % [cur.result, float(cur.crash_info.get("down", 0.0)) if cur.crash_info else 0.0, s.fuel_t])
			print("   late pilot %s %d t: %s after %.0f s" % [id, int(load_t), cur.result, k / 30.0])
	GameState.ship.cargo.clear()
	GameState.ship.fuel_t = 20.0

func _hold(key: int, on: bool) -> void:
	if Input.is_key_pressed(key) == on:
		return
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = on
	Input.parse_input_event(ev)

func _orbit(id: String, tier: String = "core") -> Node:
	GameState.ship.location = id
	GameState.story.difficulty = tier
	GameState.goto("OrbitalScan")
	await _frames(10)
	GameState.ship.hull = 100.0          # after the change of scene: the old one was still burning fuel
	GameState.ship.fuel_t = 30.0
	main.current.site = Vector2(0.4, 0.3)
	main.current._entry_mode()
	await _frames(3)
	return main.current

## fly the approach with the arrow keys, doing what the top line says (or fighting it)
func _fly(cur: Node, good: bool) -> Dictionary:
	var a = cur.approach
	var seen := {}
	a.press()
	for i in 1800:
		if not is_instance_valid(a) or cur.mode != "entry":
			break
		seen[a.step] = true
		match a.step:
			"space":
				_hold(KEY_UP, good and a.u > 0.3)
				_hold(KEY_DOWN, a.u < -0.3 if good else a.u < 2.4)
			"wait":
				_hold(KEY_UP, false)
				_hold(KEY_DOWN, false)
				seen["off_window"] = String(a.words()[0])
				if a.t > 0.3:
					a.press()
			"chute":
				seen["start_off"] = seen.get("start_off", a.off)
				_hold(KEY_LEFT, good and a.off > 25.0)
				_hold(KEY_RIGHT, good and a.off < -25.0)
		await get_tree().process_frame
	for k in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		_hold(k, false)
	return seen

## land by doing only what the top line says, from this far off the pad
func _obey(cur: Node, off: float) -> String:
	cur.st["x"] = cur.target + off
	cur._view_reset()
	var lines := {}
	for i in 30 * 150:
		if cur.landed:
			break
		var w := String(cur.descent_words()[0])
		lines[w] = int(lines.get(w, 0)) + 1
		var tilt := rad_to_deg(float(cur.st["angle"]))
		var want := 0.0
		var burn := false
		if w.begins_with("Hold BURN"):
			burn = true
			want = 22.0 if w.contains("right") else (-22.0 if w.contains("left") else 0.0)
		elif w.begins_with("Tilt") or w.begins_with("Push"):
			want = 22.0 if w.contains("right") else -22.0
			burn = absf(tilt - want) < 8.0
		elif w.begins_with("Gently"):
			burn = float(cur.st["vy"]) < -3.0
		_hold(KEY_LEFT, tilt > want + 3.0)
		_hold(KEY_RIGHT, tilt < want - 3.0)
		_hold(KEY_SPACE, burn)
		await get_tree().process_frame
	for k in [KEY_LEFT, KEY_RIGHT, KEY_SPACE]:
		_hold(k, false)
	print("OBEY %s off %d: %s %s from the pad %d (half %d) %s" % [cur.b["id"], int(off), cur.result, cur.crash_info, int(float(cur.st["x"]) - cur.target), int(cur.target_half), lines])
	return String(cur.result)

func _approach_tests() -> void:
	TouchPad.mode = "off"
	TouchPad._apply_mode()
	GameState.story.flags["seen_lander_guide"] = true
	# Mars, following the prompts: space, the parachute, then the lander game from 2.1 km over the pad
	var cur: Node = await _orbit("mars")
	check("LAND starts the approach, from space", cur.mode == "entry" and cur.approach.step == "ready")
	check("Mars: there is a parachute", cur.approach.canopy)
	check("Mars: a band of safe angles", cur.approach.half >= 0.5 and cur._safe(cur.PE.entry_sim(cur._entry_params(cur.approach.mid, cur.entry_throttle, true))))
	var fuel0: float = GameState.ship.fuel_t
	var seen: Dictionary = await _fly(cur, true)
	check("Mars: space, then open the parachute, then steer", seen.has("space") and seen.has("wait") and seen.has("chute") and String(seen["off_window"]).contains("parachute"))
	check("then the lander game starts", cur.mode == "descent")
	check("at 2.1 km", absf(float(cur.st["alt"]) - cur._contact_h(cur.target) - 2100.0) < 60.0, str(cur.st["alt"]))
	check("lined up with the pad by the player", absf(float(cur.st["x"]) - cur.target) < 90.0, str(float(cur.st["x"]) - cur.target))
	check("at a speed the engine can stop", cur._stop_m() < 1500.0, str(cur._stop_m()))
	check("the way down used fuel once", absf(fuel0 - GameState.ship.fuel_t - float(cur.plan["fuel_used_kg"]) / 1000.0) < 0.2, "%.2f %.2f" % [fuel0 - GameState.ship.fuel_t, float(cur.plan["fuel_used_kg"]) / 1000.0])
	# fighting the prompts: it still gets down, only further from the pad
	cur = await _orbit("mars")
	var bad: Dictionary = await _fly(cur, false)
	check("a poor entry never ends the landing", cur.mode == "descent" and String(cur.plan["outcome"]) == "ok")
	check("but it starts further from the pad", absf(float(bad.get("start_off", 0.0))) > absf(float(seen["start_off"])) + 150.0, "%s %s" % [bad.get("start_off"), seen["start_off"]])
	# the Moon has no air: no parachute, the engine brakes
	cur = await _orbit("moon")
	check("Moon: no parachute", not cur.approach.canopy)
	seen = await _fly(cur, true)
	check("Moon: the engine is started instead", String(seen["off_window"]).contains("engine") and cur.mode == "descent")
	# the lander game: someone who only does what the top line says gets down in one piece
	for c in [["moon", 0.0], ["moon", -400.0], ["mars", 30.0], ["mars", 500.0], ["mars", -900.0], ["ceres", 200.0], ["titan", 300.0], ["io", -300.0]]:
		cur = await _orbit(c[0])
		cur.approach.skip_down()
		await _frames(3)
		var r: String = await _obey(cur, c[1])
		check("%s: doing what the top line says lands it from %d m off" % c, r in ["SOFT LANDING", "HARD LANDING"], r)
	# leaving before you begin costs nothing
	cur = await _orbit("moon", "stretch")
	cur.approach.left.emit()
	await _frames(3)
	check("BACK returns to the map with all the fuel", cur.mode == "map" and GameState.ship.fuel_t == 30.0, "%s %s" % [cur.mode, GameState.ship.fuel_t])
	# every world you can land on gets a way down and the computer can fly it
	for id in ["mercury", "io", "titan", "ceres", "europa", "triton", "alpha_cen_0", "krell_prime_2", "mimas", "miranda", "charon", "titania"]:
		cur = await _orbit(id, "support")
		cur.approach.computer(true)
		var n := 0
		while cur.mode == "entry" and n < 1900:
			await get_tree().process_frame
			n += 1
		check("%s: the computer brings it to the lander game" % id, cur.mode == "descent" and n < 1900 and not cur.st.is_empty() and is_finite(float(cur.st["vy"])), str(n))
		await _frames(3)

func _ready() -> void:
	TouchPad.mode = "on"
	TouchPad.dpi_override = 2.625
	TouchPad._apply_mode()
	main = load("res://src/scenes/Main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	await _frames(30)
	GameState.new_game()
	GameState.ship.location = "moon"
	GameState.story.flags.erase("seen_lander_guide")

	# the first descent shows the guide card; its START button takes a tap and the game waits for it
	var cur: Node = await _descent()
	check("the descent starts", String(cur.mode) == "descent")
	check("the first descent shows the guide card", cur.guide_box != null and cur.guide_box.is_visible_in_tree())
	var alt0: float = float(cur.st["alt"])
	await _frames(20)
	check("the lander waits while the guide is up", absf(float(cur.st["alt"]) - alt0) < 0.01)
	var go := _button(cur.guide_box, "START DESCENT")
	check("the guide names the controls", _text(cur.guide_box).contains("BURN") and _text(cur.guide_box).to_lower().contains("stick"))
	await _tap(go.get_global_rect().get_center())
	await _frames(4)
	check("a tap on START DESCENT closes the guide", cur.guide_box == null and GameState.story.flags.has("seen_lander_guide"))
	# by touch the pad has BURN and a tilt stick, and both thumbs work at once
	# (22 Dec: two scene buttons could not be held together, so BURN died when you tilted)
	TouchPad._rebuild()
	var burn: Array = TouchPad.buttons.filter(func(q): return q["label"] == "BURN")
	check("the pad has BURN and a tilt stick", burn.size() == 1 and TouchPad.stick_mode == "h")
	check("the scene's own BURN and LEFT step aside for the pad", not _button(cur, "BURN").is_visible_in_tree() and not _button(cur, "◀ LEFT").is_visible_in_tree())
	var xf := get_viewport().get_final_transform()
	var stick_at := Vector2(95, 255)
	for f in [[0, burn[0]["centre"]], [1, stick_at]]:
		var ev := InputEventScreenTouch.new()
		ev.index = f[0]
		ev.pressed = true
		ev.position = xf * (f[1] as Vector2)
		Input.parse_input_event(ev)
		await _frames(3)
	check("a thumb on BURN fires the engine", cur._keys_burn())
	var dr := InputEventScreenDrag.new()
	dr.index = 1
	dr.position = xf * (stick_at - Vector2(60, 0))
	Input.parse_input_event(dr)
	var a0: float = float(cur.st["angle"])
	await _frames(6)
	check("the other thumb tilts it left at the same time", float(cur.st["angle"]) < a0, "%.3f -> %.3f" % [a0, float(cur.st["angle"])])
	check("and BURN is still firing", cur._keys_burn())
	for f in [[1, stick_at], [0, burn[0]["centre"]]]:
		var up := InputEventScreenTouch.new()
		up.index = f[0]
		up.pressed = false
		up.position = xf * (f[1] as Vector2)
		Input.parse_input_event(up)
		await _frames(3)
	check("lifting both thumbs lets go", not cur._keys_burn() and not Input.is_key_pressed(KEY_LEFT))

	# a crash: no jump to the rover, the CRASH card says why and offers RETRY and the rover
	GameState.ship.hull = 100.0
	var fuel0: float = GameState.ship.fuel_t
	await _drop(cur, 25.0)
	check("hitting the ground at 25 m/s is a crash", String(cur.result) == "CRASH", String(cur.result))
	await _frames(60)
	check("after the crash the CRASH card is up", cur.crash_box != null and cur.crash_box.is_visible_in_tree())
	await _frames(90)
	check("a crash never jumps silently to the rover", main.current == cur and String(cur.mode) == "descent")
	var card := _text(cur.crash_box)
	check("the card says why, with the numbers", card.contains("25"), card)
	var retry := _button(cur.crash_box, "RETRY DESCENT")
	check("the card offers RETRY and the rover", retry != null and _button(cur.crash_box, "TO THE ROVER") != null)
	await _tap(retry.get_global_rect().get_center())
	await _frames(4)
	check("a tap on RETRY starts the descent again", String(cur.result) == "" and not cur.landed and cur.crash_box == null and float(cur.st["alt"]) > cur.HANDOVER_M - 300.0, "%s %s %s" % [cur.result, cur.landed, cur.st["alt"]])
	check("RETRY costs fuel", absf(GameState.ship.fuel_t - (fuel0 - cur.RETRY_FUEL_T)) < 0.01, "%.2f -> %.2f" % [fuel0, GameState.ship.fuel_t])

	# the reasons, worked by tier
	cur.crash_info = {"down": 16.0, "side": 1.0, "tilt": 3.0, "slope": 2.0}
	var sup: Array = cur.crash_lines("support")
	check("Support: the reason in words", sup.size() >= 1 and String(sup[0]).contains("16 m/s") and String(sup[0]).contains("BURN"))
	var core: Array = cur.crash_lines("core")
	check("Core: each value against its limit", core.size() == 4 and String(core[0]).contains("CRASH") and String(core[1]).contains("safe"))
	var stretch := "\n".join(cur.crash_lines("stretch"))
	check("Stretch: the burn needed, v² = u² + 2as", stretch.contains("v² = u² + 2as"))

	# a soft landing goes to the rover on its own
	await _drop(cur, 1.0)
	check("1 m/s straight down on the pad is a soft landing", String(cur.result) == "SOFT LANDING", String(cur.result))
	await _frames(90)
	check("a soft landing reaches the rover", main.current != null and String(main.current.get_script().resource_path).ends_with("RoverSurface.gd"))

	# a crash that breaches the hull: only the tow
	cur = await _descent()
	GameState.ship.hull = 30.0
	await _drop(cur, 30.0)
	await _frames(60)
	check("a breached hull offers only the tow", cur.crash_box != null and _button(cur.crash_box, "CALL A TOW") != null and _button(cur.crash_box, "RETRY DESCENT") == null)
	# Mars: thin air and wind; the same crash card, RETRY and soft landing
	GameState.ship.hull = 100.0
	GameState.ship.fuel_t = 20.0
	GameState.ship.location = "mars"
	cur = await _descent()
	check("Mars: the descent starts with air", String(cur.mode) == "descent" and float(cur.b["rho"]) > 0.0)
	await _frames(10)
	await _drop(cur, 30.0)
	check("Mars: hitting at 30 m/s is a crash", String(cur.result) == "CRASH", String(cur.result))
	await _frames(60)
	check("Mars: the CRASH card is up", cur.crash_box != null and cur.crash_box.is_visible_in_tree())
	cur.crash_info = {"down": 16.0, "side": 1.0, "tilt": 3.0, "slope": 2.0}
	check("Mars: Stretch maths mentions the air's drag", "\n".join(cur.crash_lines("stretch")).contains("drag"))
	cur.crash_info = {"down": 2.0, "side": 12.0, "tilt": 3.0, "slope": 2.0}
	check("Mars: a sideways crash mentions the wind", String(cur.crash_lines("support")[0]).contains("wind"))
	var retry2 := _button(cur.crash_box, "RETRY DESCENT")
	await _tap(retry2.get_global_rect().get_center())
	await _frames(4)
	check("Mars: RETRY works", String(cur.result) == "" and cur.crash_box == null)
	await _drop(cur, 1.0)
	check("Mars: a 1 m/s touchdown on the pad is soft", String(cur.result) == "SOFT LANDING", String(cur.result))
	await _frames(90)
	check("Mars: a soft landing reaches the rover", String(main.current.get_script().resource_path).ends_with("RoverSurface.gd"))
	await _late_pilot()
	await _approach_tests()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
