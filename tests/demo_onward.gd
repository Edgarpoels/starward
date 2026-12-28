extends Node
## Pictures and clips of the 28 Dec jobs: --show=land | scoop | skim | pod | yard | fight | flight
##   godot --path . --write-movie x.avi --fixed-fps 30 --quit-after 300 res://tests/demo_onward.tscn -- --boardtest --show=land
var main: Node
var f := 0
var show := "land"
var sig := 0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--show="):
			show = a.substr(7)
	main = load("res://src/scenes/Main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game()
	GameState.story_start()
	var s = GameState.ship
	for m in s.crew:
		m["state"] = "ok"
	GameState.story.set_flag("tutorial_done")
	s.fuel_t = 28.0
	s.pod = {"state": "home", "left": 0.0, "leg": 40.0, "lots": []}
	match show:
		"land":
			s.location = "europa"
			s.landed.append("europa")
			GameState.goto("OrbitalScan")
		"scoop":
			s.location = "jupiter"
			s.fuel_t = 4.0
			GameState.goto("OrbitalScan")
		"skim":
			s.star = "alpha_cen"
			s.fuel_t = 5.0
			s.add_cargo("nickel_iron", 9.0, 0.8)
			GameState.goto("StarMap")
		"pod", "flight":
			s.add_cargo("nickel_iron", 26.0, 0.8)
			s.location = "earth"
			GameState.ctx = {"from": "earth"}
			GameState.goto("SpaceFlight")
		"yard":
			s.pod = {}
			s.credits = 9000.0
			GameState.goto("StarportDeck")
		"flagship":
			s.unlock_all()
			s.credits = 1e6
			for m in ["laser_3", "deflector_3", "missile_2"]:
				s.install(m)
			s.credits = 9000.0
			GameState.story.add_clue("resonance")
			GameState.story.history_seen.append_array(["forebears_rise", "kindling_built", "first_fire"])
			GameState.story.flags["tut"] = 999
			GameState.ctx = {"contact": "pyre_late", "contact_key": "flagship", "ending": "breakthrough", "planet": false}
			GameState.goto("Encounter")
		"fight":
			GameState.ctx = {"contact": "raiders", "contact_key": "t"}
			GameState.goto("Encounter")

func _pad(b: int, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	ev.pressed = down
	Input.parse_input_event(ev)

func _press(has: String) -> void:
	for b in main.current.find_children("*", "Button", true, false):
		if has in (b as Button).text and not b.is_queued_for_deletion():
			b.pressed.emit()
			return

func _process(_d: float) -> void:
	f += 1
	var c = main.current if main else null
	if c == null or not is_instance_valid(c):
		return
	match show:
		"land":
			if f == 50:
				c.site = Vector2(0.4, 0.3)
				c._refresh()
			if f == 80:
				c._land_pressed()
		"scoop":
			if f == 60: _press("SCOOP")
		"skim":
			if f == 90: _press("Skim")
		"pod":
			if f == 30: _press("JUST FLY")
			if f == 60: _press("SEND ORE")
		"yard":
			if f == 50: c._open("yard")
		"flagship":
			get_tree().paused = false
			if "talk" in c and c.talk != null:
				sig += 1
				if sig == 30: c.talk._open_signal()
				if sig == 60:
					c.talk._close_signal()
					c.talk._answer(int(c.talk.cipher["a"]))
					if c.talk: c.talk._close()
					c.autopilot = true
		"fight":
			Pad.fake = true
			if f == 20: c._go_hostile()
			if f > 20:
				var to: Vector2 = c.them["p"] - c.me["p"]
				var off := wrapf(to.angle() - float(c.me["head"]), -PI, PI)
				Pad.fake_axes = {JOY_AXIS_LEFT_X: clampf(off * 2.0, -1.0, 1.0)}
				if f % 60 == 25: _pad(JOY_BUTTON_A, true)
				if f % 60 == 55: _pad(JOY_BUTTON_A, false)
				if f % 30 == 0: _pad(JOY_BUTTON_B, absf(off) < 0.3)
