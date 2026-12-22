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
	cur._auto_plan()
	cur._commit_entry()
	cur._finish_entry()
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
	cur.crash_info = {"down": 14.0, "side": 1.0, "tilt": 3.0, "slope": 2.0}
	var sup: Array = cur.crash_lines("support")
	check("Support: the reason in words", sup.size() >= 1 and String(sup[0]).contains("14 m/s") and String(sup[0]).contains("BURN"))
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
	cur.crash_info = {"down": 14.0, "side": 1.0, "tilt": 3.0, "slope": 2.0}
	check("Mars: Stretch maths mentions the air's drag", "\n".join(cur.crash_lines("stretch")).contains("drag"))
	cur.crash_info = {"down": 2.0, "side": 9.0, "tilt": 3.0, "slope": 2.0}
	check("Mars: a sideways crash mentions the wind", String(cur.crash_lines("support")[0]).contains("wind"))
	var retry2 := _button(cur.crash_box, "RETRY DESCENT")
	await _tap(retry2.get_global_rect().get_center())
	await _frames(4)
	check("Mars: RETRY works", String(cur.result) == "" and cur.crash_box == null)
	await _drop(cur, 1.0)
	check("Mars: a 1 m/s touchdown on the pad is soft", String(cur.result) == "SOFT LANDING", String(cur.result))
	await _frames(90)
	check("Mars: a soft landing reaches the rover", String(main.current.get_script().resource_path).ends_with("RoverSurface.gd"))
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
