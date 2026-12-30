extends Control
## Root router: persistent bridge HUD on top, the active scene on the stage,
## the [?] telemetry card and short messages on top of everything.
## Run with  -- --smoke  to visit every scene headless and quit.

const UI = preload("res://src/scenes/ui_kit.gd")
const SCENES := {
	"Title": "res://src/scenes/Title.tscn",
	"CrewCreate": "res://src/scenes/CrewCreate.tscn",
	"StarMap": "res://src/scenes/StarMap.tscn",
	"Intro": "res://src/scenes/Intro.tscn",
	"Ending": "res://src/scenes/Ending.tscn",
	"StarportDeck": "res://src/scenes/StarportDeck.tscn",
	"SpaceFlight": "res://src/scenes/SpaceFlight.tscn",
	"OrbitalScan": "res://src/scenes/OrbitalScan.tscn",
	"RoverSurface": "res://src/scenes/RoverSurface.tscn",
	"Encounter": "res://src/scenes/Encounter.tscn",
	"RuinExplore": "res://src/scenes/RuinExplore.tscn",
	"WarpCore": "res://src/scenes/WarpCore.tscn",
}
const STAGE_RECT := Rect2(0, 16, 640, 334)

var stage: Control
var hud_label: Label
var card: PanelContainer
var card_title: Label
var card_eq: Label
var card_body: Label
var toast_label: Label
var toast_panel: PanelContainer
const TOAST_COMMS := 347.0       # the foot of the comms console
var toast_home := 0.0
const TOAST_BOTTOM := 286.0      # above the bottom bars of the fight, the rover and the deck
var toast_time := 0.0
var current: Node
var comms: PanelContainer
var comms_btn: Button
var history: Control
var deck: Control               # the bridge and the captain's quarters (src/scenes/ShipDeck.gd)
var deck_btn: Button

func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = UI.SPACE
	bg.size = Vector2(640, 360)
	add_child(bg)
	stage = Control.new()
	stage.position = STAGE_RECT.position
	stage.size = STAGE_RECT.size
	stage.clip_contents = true
	add_child(stage)
	var hud := Panel.new()
	hud.add_theme_stylebox_override("panel", UI.strip())
	hud.size = Vector2(640, 17)
	add_child(hud)
	hud_label = UI.label("", UI.GOLD, 10)
	hud_label.position = Vector2(12, 1)
	hud_label.size = Vector2(556, 14)
	hud_label.clip_text = true
	hud.add_child(hud_label)
	var foot := ColorRect.new()
	foot.color = UI.GREEN
	foot.position = Vector2(0, 350)
	foot.size = Vector2(640, 10)
	add_child(foot)
	var credit := UI.label("PROJECT STARWARD  ·  Made by DNEP Education", UI.PALE, 7)
	credit.position = Vector2(6, -1)
	foot.add_child(credit)
	comms_btn = UI.button("COMMS", func(): _toggle_comms(), 64)
	comms_btn.position = Vector2(572, 0)
	comms_btn.add_theme_font_size_override("font_size", 8)
	comms_btn.flat = true
	comms_btn.add_theme_color_override("font_color", UI.LOGO)
	comms_btn.add_theme_color_override("font_hover_color", UI.GOLD)
	for st_name in ["normal", "hover", "pressed", "focus"]:
		comms_btn.add_theme_stylebox_override(st_name, StyleBoxEmpty.new())
	comms_btn.custom_minimum_size = Vector2(64, 16)
	comms_btn.size = Vector2(64, 16)
	hud.add_child(comms_btn)
	deck_btn = UI.button("BRIDGE (B)", func(): _toggle_deck(), 58)
	deck_btn.add_theme_font_size_override("font_size", 8)
	deck_btn.flat = true
	deck_btn.add_theme_color_override("font_color", UI.GOLD)
	deck_btn.add_theme_color_override("font_hover_color", UI.CREAM)
	for st_name in ["normal", "hover", "pressed", "focus"]:
		deck_btn.add_theme_stylebox_override(st_name, StyleBoxEmpty.new())
	deck_btn.custom_minimum_size = Vector2(58, 16)
	hud.add_child(deck_btn)
	history = load("res://src/scenes/HistoryOverlay.gd").new()
	add_child(history)
	deck = load("res://src/scenes/ShipDeck.gd").new()
	deck.main = self
	add_child(deck)
	deck.messages.connect(func(): comms.open(); _refresh_hud())
	deck.visibility_changed.connect(_hold_scene)
	comms = load("res://src/scenes/CommsPanel.gd").new()
	add_child(comms)
	GameState.history_requested.connect(func(id): comms.visible = false; history.play(id))
	_build_card()
	# toasts sit on a dark plate just above the scenes' bottom bars, so they never mix with
	# the text under them (audit P10)
	toast_panel = PanelContainer.new()
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(UI.INK, 0.9)
	plate.border_color = Color(UI.GOLD, 0.6)
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(4)
	plate.content_margin_left = 8
	plate.content_margin_right = 8
	plate.content_margin_top = 3
	plate.content_margin_bottom = 3
	toast_panel.add_theme_stylebox_override("panel", plate)
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.visible = false
	toast_label = UI.label("", UI.PAPER, 10)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_panel.add_child(toast_label)
	add_child(toast_panel)

	GameState.goto_requested.connect(_goto)
	GameState.changed.connect(_refresh_hud)
	GameState.toast.connect(_toast)
	TelemetryExplain.card_requested.connect(_show_card)
	var args := OS.get_cmdline_user_args()
	var demo := false
	for a in args:
		if a.begins_with("--") and a != "--title" and a != "--padtest" and a != "--padmap" and a != "--touch" and not a.begins_with("--touchdpi=") and a != "--portrait" and a != "--fsprompt":
			demo = true
	_goto("StarportDeck" if demo else "Title")
	for a in args:                                   # --snap=<file.png>: save a picture of the screen after 5 s and quit (checks)
		if a.begins_with("--snap="):
			var snap_to := a.substr(7)
			get_tree().create_timer(5.0).timeout.connect(func():
				get_viewport().get_texture().get_image().save_png(snap_to)
				get_tree().quit())
	for a in args:
		if a.begins_with("--tutdemo="):   # open the guide at step N, in that step's scene
			var n := int(a.substr(10))
			GameState.story.flags["tut"] = n
			var sc: String = Guide.steps[n]["scene"]
			_goto("StarportDeck" if sc == "any" else sc)
	for a4 in args:                                  # --lockdemo=sequence|binary|resonance
		if a4.begins_with("--lockdemo="):
			_lock_demo.call_deferred(a4.substr(11))
	if "--createdemo" in args:
		_goto("CrewCreate")
	if "--introdemo" in args:
		_goto("Intro")
	if "--autoplay" in args:
		_goto("Title")
		var bot = load("res://src/autoplay.gd").new()
		add_child(bot)
	if "--roverdemo" in OS.get_cmdline_user_args():
		GameState.ship.location = "moon"
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--body="):
				GameState.ship.location = arg.substr(7)
		GameState.ctx = {"site": Vector2(0.42, 0.4)}    # mid-latitudes: the poles are ice caps now
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--findsite="):     # first map point of that ground type (shore, valley, mountains...)
				var want := arg.substr(11)
				var bd: Dictionary = GameState.galaxy.body(GameState.ship.location)
				var T = load("res://src/sim/Terrain.gd")
				for k in 4000:
					var sp := Vector2(fposmod(k * 0.618034, 1.0), 0.1 + 0.8 * fposmod(k * 0.381966 * 1.7, 1.0))
					if T.classify(bd, sp)["cls"] == want:
						GameState.ctx = {"site": sp}
						print("findsite ", want, " at ", sp)
						break
			if arg.begins_with("--findbiome="):    # first map point of that biome (forest, grassland, tundra...)
				var want := arg.substr(12)
				var bd: Dictionary = GameState.galaxy.body(GameState.ship.location)
				var T = load("res://src/sim/Terrain.gd")
				for k in 1500:
					var sp := Vector2(fposmod(k * 0.618034, 1.0), 0.1 + 0.8 * fposmod(k * 0.381966 * 1.7, 1.0))
					if String(T.biome(bd, sp).get("id", "")) == want:
						GameState.ctx = {"site": sp}
						print("findbiome ", want, " at ", sp)
						break
		_goto("RoverSurface")
	if "--vanguard" in OS.get_cmdline_user_args():   # any demo, flown in the cruiser
		GameState.ship.hull_id = "vanguard"
	if "--surfdemo" in OS.get_cmdline_user_args():   # recorded orbit + landing + rover demo
		GameState.ship.location = "mars" if "--mars" in OS.get_cmdline_user_args() else "moon"
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--body="):
				GameState.ship.location = arg.substr(7)
			if arg.begins_with("--tier="):              # support / core / stretch
				GameState.story.difficulty = arg.substr(7)
		_goto("OrbitalScan")
	if "--portdemo" in OS.get_cmdline_user_args() or "--stationdemo" in OS.get_cmdline_user_args():   # --stationdemo: the round station tour
		var ps = GameState.ship
		if ps.cap.is_empty():   # a sample crew so the recording shows bodies on the deck
			var humans := "--humans" in OS.get_cmdline_user_args()
			ps.cap = {"race": "terran" if humans else "sylvari", "portrait": 0, "sex": "m" if humans else "f"}
			for a in OS.get_cmdline_user_args():      # --cap=vaurak_m picks the captain's race and sex
				if a.begins_with("--cap="):
					ps.cap["race"] = a.substr(6).get_slice("_", 0)
					ps.cap["sex"] = a.substr(6).get_slice("_", 1)
			var races := ["terran", "terran", "terran", "terran", "terran"] if humans else ["vaurak", "aethel", "oort", "sylvari", "krellid"]
			var sexes := ["f", "m", "x", "m", "x"]
			for i in ps.crew.size():
				ps.crew[i]["race"] = races[i % 5]
				ps.crew[i]["sex"] = sexes[i % 5]
				ps.crew[i]["portrait"] = 0
			_goto("StarportDeck")       # rebuild the deck with the sample crew
		_toast("")
	if "--mapdemo" in OS.get_cmdline_user_args() or "--flydemo" in OS.get_cmdline_user_args():   # recorded flight demo (--flydemo: no autopilot)
		GameState.ship.location = "earth"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--at="):
				GameState.ship.location = a.substr(5)
		_goto("SpaceFlight")
	if "--practicedemo" in OS.get_cmdline_user_args():   # the title's Battle Practice list, then a fight
		_goto("Title")
		current._practice()
		var pid := "raiders"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--contact="):
				pid = a.substr(10)
		current.practice_ally = "--ally" in OS.get_cmdline_user_args()
		get_tree().create_timer(1.5).timeout.connect(func(): current._fight(pid))
		if "--coach" in OS.get_cmdline_user_args():    # hold each key in turn, as a learner would
			var plan := [[3.0, KEY_LEFT, true], [4.0, KEY_LEFT, false], [4.1, KEY_UP, true], [5.2, KEY_UP, false], [5.3, KEY_X, true], [6.1, KEY_X, false],
				[6.3, KEY_SPACE, true], [6.5, KEY_SPACE, false], [6.8, KEY_F, true], [6.9, KEY_F, false], [7.2, KEY_R, true], [7.3, KEY_R, false]]
			for st in plan:
				get_tree().create_timer(float(st[0])).timeout.connect(func():
					var ev := InputEventKey.new()
					ev.keycode = st[1]
					ev.physical_keycode = st[1]
					ev.pressed = st[2]
					Input.parse_input_event(ev))
		if "--trick" in OS.get_cmdline_user_args():    # open the card for the opponent's special move
			get_tree().create_timer(3.5).timeout.connect(func():
				TelemetryExplain.show_custom("Their special trick", String(current.c["special"]).replace("_", " "), current.TRICK_CARDS[String(current.c["special"])]))
		if "--score" in OS.get_cmdline_user_args():    # show the practice score card
			get_tree().create_timer(3.5).timeout.connect(func():
				current._fire_laser()
				current._hit_them(9999.0, "Test hit"))
		if "--sys" in OS.get_cmdline_user_args():      # show system damage and repair
			get_tree().create_timer(2.6).timeout.connect(func():
				for i in 6:
					current._system_hit(100.0))
	for a in OS.get_cmdline_user_args():                  # one fixed manoeuvre, stock or upgraded (a = F ÷ m)
		if a.begins_with("--handlingdemo="):
			GameState.new_game()
			var hs = GameState.ship
			hs.unlock_all()
			hs.credits = 1e7
			match a.substr(15):
				"thrusters4": hs.install("thruster_4")
				"armour5": hs.install("armour_5")
				"both": hs.install("thruster_4"); hs.install("armour_5")
				"loaded": hs.cargo = [{"id": "platinum", "tonnes": 20.0, "purity": 0.9}]
				"grav4": hs.install("gravdrive_4"); hs.cargo = [{"id": "platinum", "tonnes": 20.0, "purity": 0.9}]
			hs.credits = 3000.0
			GameState.ctx = {"contact": "drone", "practice": true, "planet": false}
			GameState.goto("Encounter")
	for a in OS.get_cmdline_user_args():                  # chase test: stock or fully upgraded, same raider, 20 t of cargo
		if a.begins_with("--chasedemo="):
			GameState.new_game()
			var cs = GameState.ship
			cs.unlock_all()
			cs.credits = 1e7
			if a.substr(12) == "full":
				for m in ["thruster_5", "armour_2", "gravdrive_4"]:
					cs.install(m)
			cs.cargo = [{"id": "platinum", "tonnes": 20.0, "purity": 0.9}]
			cs.credits = 3000.0
			GameState.ctx = {"contact": "raiders", "planet": false}
			GameState.goto("Encounter")
	for a in OS.get_cmdline_user_args():                  # the Pyre flagship with a given fit: --flagshiptest=laser_3,deflector_2
		if a.begins_with("--flagshiptest="):
			GameState.new_game()
			var fs = GameState.ship
			fs.unlock_all()
			fs.credits = 1e7
			for m in a.substr(15).split(",", false):
				fs.install(m)
			fs.credits = 3000.0
			for x in OS.get_cmdline_user_args():
				if x.begins_with("--tier="):              # support | core | stretch
					GameState.set_difficulty(x.substr(7))
				if x == "--vanguard":
					fs.hull_id = "vanguard"
					fs.fuel_t = fs.fuel_cap_t()
			GameState.ctx = {"contact": "pyre_late", "contact_key": "flagship", "ending": "breakthrough"}
			_goto("Encounter")
			current.autopilot = true
			if "--pulse" in OS.get_cmdline_user_args():     # the counter-pulse has been sent
				current.pyre_stunned.call_deferred()
	for a in OS.get_cmdline_user_args():                  # time a practice fight flown by the test pilot
		if a.begins_with("--practicetime="):
			_goto("Title")
			current.practice_ally = "--ally" in OS.get_cmdline_user_args()
			current._fight(a.substr(15))
			current.autopilot = true
	if "--fightdemo" in OS.get_cmdline_user_args():   # recorded encounter demo
		var s = GameState.ship
		s.unlock_all()
		s.credits = 30000.0
		for m in ["laser_2", "missile_2", "deflector_2", "armour_2"]:
			s.install(m)
		for a in OS.get_cmdline_user_args():          # --fit=laser_3,laser_3: what the two hardpoints hold
			if a.begins_with("--fit="):
				s.credits = 1e7
				var ws: PackedStringArray = a.substr(6).split(",")
				for k in mini(ws.size(), 2):
					s.install_weapon(ws[k], k)
		s.credits = 3000.0
		var cid := "drone" if "--drone" in OS.get_cmdline_user_args() else "raiders"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--contact="):
				cid = a.substr(10)
		GameState.ctx = {"contact": cid}
		_goto("Encounter")
	if "--talkdemo" in OS.get_cmdline_user_args():   # recorded conversation
		var cid2 := "krellid_early"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--contact="):
				cid2 = a.substr(10)
		GameState.story.lexicon[cid2.split("_")[0]] = 0.3
		GameState.ctx = {"contact": cid2}
		_goto("Encounter")
	if "--awaydemo" in OS.get_cmdline_user_args():     # recorded: a fight won, the hull mended with mined ore, and away
		GameState.ctx = {"contact": "raiders"}
		_goto("Encounter")
	if "--starmapdemo" in OS.get_cmdline_user_args():
		GameState.story.day = 120.0
		for a3 in OS.get_cmdline_user_args():        # --mapat=<star id>: start the map at that star
			if a3.begins_with("--mapat="):
				GameState.ship.star = a3.substr(8)
			if a3.begins_with("--mapdent="):        # --mapdent=60: hull 60 % and some ore, to see the mending row
				GameState.ship.hull = float(a3.substr(10))
				GameState.ship.add_cargo("nickel_iron", 3.0, 0.8)
		_goto("StarMap")
		for a2 in OS.get_cmdline_user_args():        # --mapsel=<star id>: open with that star selected
			if a2.begins_with("--mapsel="):
				current.sel = a2.substr(9)
				current._build.call_deferred()
		if "--races" in OS.get_cmdline_user_args():      # the diplomacy card (plan §5)
			GameState.story.stand("oort", 50.0)
			GameState.story.stand("vaurak", -15.0)
			current._races.call_deferred()
	if "--kindlingdemo" in OS.get_cmdline_user_args():   # the last screen, with every clue found
		GameState.ship.star = "kindling"
		for cl in GameState.story.data.get("clues", []):
			GameState.story.add_clue(String(cl["id"]))
		_goto("StarMap")
		for k in 14:                                      # close the history scenes the clues open
			get_tree().create_timer(0.5 + k * 0.3).timeout.connect(func():
				for down in [true, false]:
					var ev := InputEventKey.new()
					ev.keycode = KEY_ESCAPE
					ev.physical_keycode = KEY_ESCAPE
					ev.pressed = down
					Input.parse_input_event(ev))
	if "--tradedemo" in OS.get_cmdline_user_args():      # selling cargo at a Krellid star
		GameState.ship.star = "wolf359"
		GameState.ship.add_cargo("nickel_iron", 6.0, 0.8)
		GameState.ship.add_cargo("water_ice", 4.0, 0.9)
		_goto("StarMap")
	if "--eventdemo" in OS.get_cmdline_user_args():      # an arrival event on the star map
		_goto("StarMap")
		current.event = current.EVENTS[2]
		current._build()
	for arg in OS.get_cmdline_user_args():      # recordings: open a starport door, show an ending
		if arg.begins_with("--fit=") and not "--fightdemo" in OS.get_cmdline_user_args():
			var keep: float = GameState.ship.credits
			GameState.ship.credits = 1e7
			var ws: PackedStringArray = arg.substr(6).split(",")
			for k in mini(ws.size(), 2):
				GameState.ship.install_weapon(ws[k], k)
			GameState.ship.credits = maxf(keep, 20000.0)
		if arg.begins_with("--door="):
			current._open.call_deferred(arg.substr(7))
			if "--medbaycard" in OS.get_cmdline_user_args():     # the medbay's maths card, for a crew member 45 HP down
				GameState.ship.wound(5, 55.0, String(GameState.story.difficulty))
				current._medbay_card.call_deferred(GameState.ship)
		if arg.begins_with("--endingdemo="):
			GameState.ctx = {"ending": arg.substr(13)}
			_goto("Ending")
	if "--warpcoredemo" in OS.get_cmdline_user_args():   # the Pluto warden fight: three coils, three phases
		_goto("WarpCore")
	if "--ruindemo" in OS.get_cmdline_user_args():   # walk a generated ruin (--ruinkind=forebear|federation, --ruinworld=<id>)
		_goto("RuinExplore")
	if "--commsdemo" in OS.get_cmdline_user_args():
		_toggle_comms.call_deferred()
	for arg in OS.get_cmdline_user_args():      # recorded history scene: --hist=<id>
		if arg.begins_with("--hist="):
			_goto("StarMap")
			GameState.show_history.call_deferred(arg.substr(7))
	if "--smoke" in OS.get_cmdline_user_args() or "--shots" in OS.get_cmdline_user_args():
		_smoke.call_deferred()

func _build_card() -> void:
	card = PanelContainer.new()
	card.position = Vector2(100, 40)
	card.custom_minimum_size = Vector2(440, 0)
	card.visible = false
	card.add_to_group("pad_menu")               # the explain cards: B or Close shuts them
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	card_title = UI.label("", UI.GOLD, 12)
	card_eq = UI.label("", UI.PALE, 11)
	card_body = UI.label("", UI.CREAM, 10)
	card_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_body.custom_minimum_size = Vector2(420, 0)
	v.add_child(card_title)
	v.add_child(card_eq)
	v.add_child(card_body)
	var note := UI.label("Live numbers from your ship. Nothing here is marked.", Color(UI.PALE, 0.7), 8)
	v.add_child(note)
	v.add_child(UI.button("Close", func(): card.visible = false, 80))
	add_child(card)

func _show_card(c: Dictionary) -> void:
	card_title.text = c.get("title", "")
	card_eq.text = c.get("equation", "")
	var lines: Array = c.get("lines", [])
	card_body.text = "\n".join(lines.map(func(s): return "• " + UI.words(str(s))))
	card.reset_size()
	card.visible = true

## COMMS stays inside the 17 px status bar, right-aligned, however long its count (audit P10)
func _fit_comms() -> void:
	comms_btn.reset_size()
	comms_btn.position = Vector2(638.0 - comms_btn.size.x, roundf((17.0 - comms_btn.size.y) * 0.5))

func _toast(text: String) -> void:
	# a scene with buttons where messages usually sit gives them a clear place of its own (canvas px)
	var area: Rect2 = current.toast_area() if current and is_instance_valid(current) and current.has_method("toast_area") else Rect2()
	var wide := area.size.x - 24.0 if area.has_area() else 516.0
	toast_time = clampf(text.length() / 18.0, 3.0, 8.0) if area.has_area() else 3.0
	toast_panel.visible = text != ""
	if text == "":
		toast_label.text = ""
		return
	# break long messages into lines here, so the plate is always sized from real text:
	# a self-wrapping label is measured before it has a width (one word a line), which drew
	# a tall, empty plate over the screen
	var font := toast_label.get_theme_font("font")
	var lines: Array = [""]
	for word in text.split(" "):
		var trial: String = (lines[-1] + " " + word) if lines[-1] != "" else word
		if lines[-1] != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x > wide:
			lines.append(word)
		else:
			lines[-1] = trial
	toast_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	toast_label.text = "\n".join(lines)
	toast_label.custom_minimum_size = Vector2.ZERO
	toast_label.size = Vector2.ZERO
	toast_panel.size = Vector2.ZERO
	toast_panel.reset_size()
	toast_panel.position = Vector2(roundf((640.0 - toast_panel.size.x) * 0.5), TOAST_BOTTOM - toast_panel.size.y)
	if area.has_area():
		toast_panel.position = Vector2(roundf(area.get_center().x - toast_panel.size.x * 0.5), area.position.y)
	toast_home = toast_panel.position.y

func _process(delta: float) -> void:
	if toast_panel.visible:      # over the comms console: down on its bottom frame, clear of the screen's sums
		toast_panel.position.y = TOAST_COMMS - toast_panel.size.y if comms.visible else toast_home
	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0:
			toast_label.text = ""
			toast_panel.visible = false
	if card.visible and Input.is_key_pressed(KEY_ESCAPE):
		card.visible = false
	if comms.visible and Input.is_key_pressed(KEY_ESCAPE):
		comms.visible = false
		deck_wait = 0.3
	deck_wait = maxf(0.0, deck_wait - delta)
	if deck.visible and not comms.visible and not card.visible and deck_wait <= 0.0 and Input.is_key_pressed(KEY_ESCAPE):
		deck.close()

var deck_wait := 0.0             # Esc shuts one thing at a time
const NO_DECK := ["Title", "CrewCreate", "Intro", "Ending", "Encounter", "RuinExplore", "WarpCore"]
func _toggle_deck() -> void:
	if deck.visible:
		deck.close()
	elif current and not current.name in NO_DECK:
		comms.visible = false
		deck.open()

## everything outside waits while you are on the bridge
func _hold_scene() -> void:
	if current and is_instance_valid(current):
		current.process_mode = Node.PROCESS_MODE_DISABLED if deck.visible else Node.PROCESS_MODE_INHERIT
	_refresh_hud()

func _toggle_comms() -> void:
	if comms.visible:
		comms.visible = false
	else:
		comms.open()
	_refresh_hud()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C and comms_btn.visible:
		_toggle_comms()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B and deck_btn.visible:
		_toggle_deck()

func _goto(scene_name: String) -> void:
	Pad.scene_hint(scene_name)
	Sound.music(Sound.MUSIC.get(scene_name, Sound.now))
	if current:
		current.queue_free()
	card.visible = false
	deck.visible = false
	var inst: Node = load(SCENES[scene_name]).instantiate()
	if inst is Control:
		inst.size = STAGE_RECT.size
	stage.add_child(inst)
	current = inst
	Guide.on_scene(inst, scene_name)
	TouchPad.on_scene(inst, scene_name)
	Guide.scene_loaded(scene_name)
	comms.visible = false
	if GameState.story and not scene_name in ["Title", "CrewCreate", "Intro"]:
		var said: Array = GameState.story.comms_tick(GameState.ship)
		if not said.is_empty():
			_toast(" · ".join(said))
		# big story moments play their history scene once
		if scene_name != "Ending":
			for pair in [["forebears", "forebears_rise"], ["array_purpose", "kindling_built"], ["resonance", "first_fire"]]:
				if GameState.story.has_clue(pair[0]) and not pair[1] in GameState.story.history_seen:
					GameState.show_history.call_deferred(pair[1])
					break
	_refresh_hud()

func _refresh_hud() -> void:
	var s = GameState.ship
	if GameState.story and not s.crew.is_empty():
		# the squad: days that passed heal the medbay and cost wages (ShipState.crew_tick)
		var ct: Dictionary = s.crew_tick(float(GameState.story.day), String(GameState.story.difficulty))
		if float(ct["days"]) >= 0.5:
			_toast("Crew wages for %.1f days: %d MU%s" % [ct["days"], int(ct["paid"]), (". Back from the medbay: " + ", ".join(ct["healed"])) if not (ct["healed"] as Array).is_empty() else ""])
	var where: String = "Earth Orbital Spaceport" if s.location == "earth" else str(GameState.galaxy.body(s.location).get("name", s.location))
	comms_btn.visible = not (current and current.name in ["Title", "CrewCreate", "Intro"])
	deck_btn.visible = current != null and not current.name in NO_DECK
	if GameState.story:
		var n: int = GameState.story.unread()
		comms_btn.text = "COMMS (%d)" % n if n > 0 else "COMMS"
	_fit_comms()
	deck_btn.reset_size()
	deck_btn.position = Vector2(comms_btn.position.x - deck_btn.size.x - 2.0, roundf((17.0 - deck_btn.size.y) * 0.5))
	hud_label.size.x = (deck_btn.position.x if deck_btn.visible else comms_btn.position.x) - 16.0
	if current and current.name in ["Title", "CrewCreate", "Intro"]:
		hud_label.text = "PROJECT STARWARD"
		return
	if s.location == "earth" and current and current.name in ["SpaceFlight", "Encounter"]:
		where = "Sol system"                 # out of the dock (it said Spaceport all through a fight)
	if s.star != "sol" and s.location == "":
		where = GameState.galaxy.chart.star(s.star).get("name", s.star)
	var st = GameState.story
	var clock := ""
	if st:
		clock = "   Day %d · wave in %d d" % [int(st.day), int(st.days_left())] if st.days_left() > 0.0 else "   Day %d · the Long Night" % int(st.day)
	if current and current.name == "Encounter":
		hud_label.text = where              # in a fight only where you are: the ship's numbers are on her card (owner, 28 Dec)
		return
	hud_label.text = "%s   Fuel %s/%s t   Cargo %s/%s t   Hull %d%%   %s%s" % [
		TelemetryExplain.mu(s.credits), "%.1f" % s.fuel_t, str(int(s.fuel_cap_t())),
		"%.1f" % s.cargo_mass_t(), str(int(s.cargo_cap_t())), int(s.hull), where, clock]

func _smoke() -> void:
	for n in ["Title", "CrewCreate", "Intro", "StarMap", "Ending", "StarportDeck", "SpaceFlight", "OrbitalScan", "RoverSurface", "Encounter", "StarportDeck"]:
		GameState.ship.location = "moon" if n != "StarportDeck" else "earth"
		GameState.ctx = {"site": Vector2(0.4, 0.05)}
		_goto(n)
		for i in 20:
			await get_tree().process_frame
		if current.has_method("smoke_test"):
			current.smoke_test()
			for i in 5:
				await get_tree().process_frame
		if "--shots" in OS.get_cmdline_user_args():
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://shots")
			get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % n)
		print("SMOKE_OK ", n)
	for k in ["rocketry", "gravity", "descent", "flux", "spectrum", "electrolysis", "trade", "interest", "xp", "scanner", "ascent", "orbit", "entry", "heat", "chute", "chance", "radar", "twr", "upgrade", "laser", "shields", "missile", "newton", "posture", "orbit_minerals", "handling", "bolt", "power", "fire", "boarding", "orbit_lock"]:
		TelemetryExplain.show_card(k, {"mass_t": 60.0, "fuel_t": 30.0, "thrust_kn": 20.0, "ve": 120000.0, "body": GameState.galaxy.body("moon"), "rho": 0.02, "v": -30.0, "mass_kg": 60000.0, "g_ms2": 3.7, "au": 1.5, "atmosphere": {"CO2": 95}, "water_t": 5.0, "name": "Ice", "tonnes": 2.0, "purity": 0.8, "price": 35.0, "loan": 5000.0, "r": 60.0, "radius_m": 1.7e6, "angle": 3.0, "v0": 1670.0, "q": 100.0, "gload": 2.0, "limit": 600.0, "runs": 12, "ok": 9, "foot": 150.0, "module": GameState.ship.module_table["engine_3"], "ship_t": 60.0, "mw": 10.0, "mj": 60.0, "their_mw": 8.0, "armour": 0.2, "dv": 550.0, "acc": 3.0, "rich": 0.6})
		print("CARD_OK ", k)
	await get_tree().process_frame
	print("SMOKE_DONE")
	get_tree().quit(0)

## a signal instrument on its own, for screenshots (audit P3)
func _lock_demo(kind: String) -> void:
	var rg := RandomNumberGenerator.new()
	rg.seed = 3
	var pz: Dictionary = load("res://src/sim/StoryState.gd").cipher(kind, rg)
	var lp = load("res://src/scenes/LockPanel.gd").new()
	lp.setup(pz, "core")
	lp.position = Vector2(110, 30)
	add_child(lp)
