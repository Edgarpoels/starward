extends Node
## The last battle (owner, 28 Dec: "Fix the battle at 7"). Its win rates are measured with
##   godot --headless --path . --fixed-fps 30 -- --flagshiptest=laser_3,missile_2,deflector_3 [--pulse] [--tier=stretch] [--fightlog]
## This checks the rules: the signal comes up by itself, a stunned ship is really helpless, and her fit follows yours.
## godot --headless --path . --fixed-fps 30 res://tests/test_flagship.tscn -- --boardtest
const Enc = preload("res://src/scenes/Encounter.gd")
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

func fight(laser: String, shield: String, tier: String) -> Node:
	GameState.new_game()
	var s = GameState.ship
	s.unlock_all()
	s.credits = 1e7
	s.install(laser)
	s.install(shield)
	GameState.set_difficulty(tier)
	GameState.story.add_clue("resonance")
	GameState.story.history_seen.append_array(["forebears_rise", "kindling_built", "first_fire"])
	GameState.story.flags["tut"] = 999
	GameState.ctx = {"contact": "pyre_late", "contact_key": "flagship", "ending": "breakthrough"}
	GameState.goto("Encounter")
	await frames(4)
	return main.current

func _ready() -> void:
	GameState.testing = true
	GameState.auto_pause = false
	GameState.new_game()
	main = load("res://src/scenes/Main.tscn").instantiate()
	add_child(main)
	await frames(4)
	var lv := []
	for k in [["laser_1", "deflector_1"], ["laser_2", "deflector_2"], ["laser_3", "deflector_3"], ["laser_5", "deflector_5"], ["laser_5", "deflector_2"]]:
		var e0 = await fight(k[0], k[1], "core")
		lv.append(int(e0.foe_level))
	check("her fit follows the weaker of your guns and shields", lv == [0, 2, 4, 5, 2], str(lv))
	var secs := []
	for tier in ["support", "core", "stretch"]:
		var e = await fight("laser_2", "deflector_2", tier)
		var k := 0
		while e.talk == null and k < 200:
			get_tree().paused = false          # (a first-time tip card waits for a tap)
			await frames(1)
			k += 1
		check("%s: the comms open by themselves before she attacks" % tier, e.talk != null and not e.hostile, "%d frames, t %.1f, paused %s, outcome %s, hostile %s" % [k, e.t, e.paused, e.outcome, e.hostile])
		if e.talk == null:
			continue
		check("%s: with the signal to tune" % tier, not e.talk.cipher.is_empty())
		e.talk._answer(int(e.talk.cipher["a"]))
		if e.talk:
			e.talk._close()
		check("%s: the right rhythm stalls her, shields down" % tier, e.dead and e.stun_t > 20.0 and float(e.them["shield"]) == 0.0)
		check("%s: she can be boarded" % tier, e.board_ready())
		var prompt: Rect2 = e.banner_rect(true)
		var card: Vector2 = e.CARD
		check("%s: the boarding prompt covers neither ship's card" % tier, prompt.position.x >= 4.0 + card.x and prompt.end.x <= e.VIEW.end.x - card.x - 22.0 and prompt.size.x > 300.0, str(prompt))
		secs.append(e.stun_t)
		# sit right beside her: nothing may hit you while she is stalled
		var sh0: float = e.me["shield"]
		GameState.ship.hull = 100.0
		for i in 240:
			e.me["p"] = Vector2(e.them["p"]) + Vector2(90.0, 0.0)
			e.me["v"] = Vector2.ZERO
			e.them["v"] = Vector2.ZERO
			await frames(1)
		check("%s: no flare and no shots while she is stalled" % tier, float(e.me["shield"]) >= sh0 and GameState.ship.hull >= 100.0, "shield %.0f to %.0f, hull %.0f" % [sh0, float(e.me["shield"]), GameState.ship.hull])
		e.stun_t = 0.01
		await frames(5)
		check("%s: then she wakes and fights on" % tier, not e.dead and e.hostile and e.outcome == "")
		for i in 60:
			e.me["p"] = Vector2(e.them["p"]) + Vector2(90.0, 0.0)
			await frames(1)
		check("%s: and the flare is back" % tier, float(e.me["shield"]) < GameState.ship.shield_mj() or GameState.ship.hull < 100.0)
	# on a phone: the enemy's card clear of the pad's own buttons, and the prompt's words right
	TouchPad.active = true
	var ph = await fight("laser_2", "deflector_2", "core")
	var pads: Array = TouchPad.pad_rects()
	var foe := Rect2(ph.foe_card_x(), ph.HUD_H + 20.0, ph.CARD.x, ph.CARD.y)
	check("phone: PAUSE and SHIP do not cover the enemy's card", pads.size() > 4 and not pads.any(func(q): return foe.intersects(q)), "%s %s" % [foe, pads])
	check("phone: the prompt still fits between the cards", ph.banner_rect(true).size.x > 250.0 and ph.banner_rect(true).position.x >= foe.end.x, str(ph.banner_rect(true)))
	ph.me["p"] = Vector2(ph.them["p"]) + Vector2(90.0, 0.0)
	var words: String = load("res://src/scenes/touch_words.gd").of(ph._board_words("DEAD IN SPACE"))
	check("phone: the prompt names the button", words == "DEAD IN SPACE: press BOARD", words)
	TouchPad.active = false
	check("Support holds her longest, Stretch shortest", secs.size() == 3 and secs[0] > secs[1] and secs[1] > secs[2], str(secs))
	print("RESULT passes=%d fails=%d" % [n - bad, bad])
	get_tree().quit(1 if bad else 0)
