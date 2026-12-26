extends Control
## Title: the ship over a starfield, New career / Continue, and one line of story.

const UI = preload("res://src/scenes/ui_kit.gd")

var hero: Texture2D
var t := 0.0

func _ready() -> void:
	add_to_group("pad_menu")              # a controller's stick and D-pad step from button to button here
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hero = load("res://art/gemini/ship/ship-hero.jpg")
	if "--licences" in OS.get_cmdline_user_args():
		_licences.call_deferred()                    # (for a picture of the card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.position = Vector2(24, 176)
	col.add_child(UI.button("NEW CAREER", _new, 150))
	var cont := UI.button("CONTINUE", _continue, 150)
	cont.disabled = not GameState.has_save(1)
	col.add_child(cont)
	col.add_child(UI.button("BATTLE PRACTICE", _practice, 150))
	var snd := HBoxContainer.new()
	var mb := UI.button("", func(): pass, 72)
	var sb := UI.button("", func(): pass, 72)
	var label := func():
		mb.text = "MUSIC " + ("ON" if Sound.music_on else "OFF")
		sb.text = "SOUND " + ("ON" if Sound.sfx_on else "OFF")
	mb.pressed.connect(func():
		Sound.set_music(not Sound.music_on)
		label.call())
	sb.pressed.connect(func():
		Sound.sfx_on = not Sound.sfx_on
		label.call())
	label.call()
	snd.add_child(mb)
	snd.add_child(sb)
	col.add_child(snd)
	var row := HBoxContainer.new()
	row.add_child(UI.button("FULL SCREEN" if TouchPad.active else "FULL SCREEN (F11)", func(): Pad.toggle_fullscreen(), 72))
	# on-screen touch controls: Auto (on for touch screens), On or Off
	var tb := UI.button(TouchPad.mode_label(), func(): pass, 72)
	tb.tooltip_text = "On-screen touch controls. Auto shows them on touch screens."
	tb.pressed.connect(func():
		TouchPad.next_mode()
		tb.text = TouchPad.mode_label())
	row.add_child(tb)
	col.add_child(row)
	# boarding and ruins: the fight can stop by itself when it matters (also the U key in a fight)
	var row2 := HBoxContainer.new()
	var apl := func(): return "AUTO-PAUSE " + ("ON" if GameState.auto_pause else "OFF")
	var ap := UI.button(apl.call(), func(): pass, 72)
	ap.tooltip_text = "On foot, the fight stops by itself when an enemy is first seen or one of yours falls."
	ap.pressed.connect(func():
		GameState.set_auto_pause(not GameState.auto_pause)
		ap.text = apl.call())
	row2.add_child(ap)
	row2.add_child(UI.button("LICENCES", _licences, 72))
	row2.position = Vector2(440, 304)
	add_child(row2)
	add_child(col)
	Sound.music("title")

## the licence that must travel with the fight dice (docs/licences/OGL-1.0a.md)
func _licences() -> void:
	if picker:
		picker.queue_free()
	picker = VBoxContainer.new()
	picker.position = Vector2(320, 24)
	var lic: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/data/licences.json"))["ogl"]
	picker.add_child(UI.label(String(lic["title"]), UI.GOLD, 11))
	var back := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.05, 0.05, 0.92)
	sb.set_content_margin_all(6)
	back.add_theme_stylebox_override("panel", sb)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(290, 226)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lb := UI.label(String(lic["text"]), UI.CREAM, 8)
	lb.custom_minimum_size = Vector2(275, 0)
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sc.add_child(lb)
	back.add_child(sc)
	picker.add_child(back)
	picker.add_child(UI.button("CLOSE", func():
		picker.queue_free()
		picker = null, 72))
	add_child(picker)

var picker: VBoxContainer

func _new() -> void:
	# choose how much slack the career gives: Support, Core or Stretch
	if picker:
		picker.queue_free()
	picker = VBoxContainer.new()
	picker.add_theme_constant_override("separation", 4)
	picker.position = Vector2(320, 150)
	picker.add_child(UI.label("Choose your level", UI.GOLD, 11))
	var S = load("res://src/sim/StoryState.gd")
	for id in ["support", "core", "stretch"]:
		var d: Dictionary = S.DIFF[id]
		var row := HBoxContainer.new()
		row.add_child(UI.button(String(d["name"]).to_upper(), func(): _start(id), 96))
		var lb := UI.label(String(d["text"]), UI.CREAM, 8)
		lb.custom_minimum_size = Vector2(200, 0)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lb)
		picker.add_child(row)
	add_child(picker)

## Straight into a ship battle, to learn the fighting before (or apart from) the career.
## Uses a throwaway ship: it never writes a save, so a career in slot 1 is untouched.
var practice_planet := true      # a world in the middle of the arena, or open space
var practice_ally := false       # fly with an allied escort ship
var practice_hull := ""           # "" = the ship that suits the fight, or "scout" / "vanguard"
const PRACTICE := [
	["drone", "Target drone", "A flying lesson, step by step.", 2],
	["raiders", "Claim-jumper", "Shields and two missiles.", 2],
	["aethel_middle", "Prism frigate", "Jumps sideways when hit.", 4],
	["pyre_middle", "Flare cutter", "Fast. Burns you at close range.", 3],
	["vaurak_middle", "Toll cruiser", "Tough hull, afterburner dashes.", 4],
	["krellid_middle", "Hex frigate", "Fires three stingers in a fan.", 4],
	["sylvari_middle", "Branch frigate", "Its living hull heals itself.", 3],
	["terran_late", "Union cruiser", "You fly the Vanguard. Long, hard.", 4],
]
## each race's special-role ship (owner, 20 Dec): every special is telegraphed, then locks its aim
const PRACTICE_SPECIAL := [
	["terran_lancer", "Union lancer", "Missile salvoes from long range.", 4],
	["krellid_brood", "Brood carrier", "Boarding pods that home on you.", 4],
	["sylvari_grove", "Grove tender", "Spore mines; regrows its hull.", 3],
	["aethel_blink", "Blink interceptor", "Blinks to your flank and fires.", 4],
	["oort_lantern", "Lantern-layer", "Decoy lanterns pull your missiles.", 3],
	["pyre_mother", "Swarm mother", "Launches homing ember drones.", 4],
	["pyre_cinder", "Cinder ram", "A suicide rammer: dodge the dash.", 3],
	["vaurak_breacher", "Vaurak breacher", "Rams you, then boards.", 4],
]
var practice_special := false     # the picker shows the special-role ships

func _practice() -> void:
	if picker:
		picker.queue_free()
	picker = VBoxContainer.new()
	picker.add_theme_constant_override("separation", 2)
	picker.position = Vector2(320, 50)
	picker.add_child(UI.label("Battle practice: choose an opponent", UI.GOLD, 11))
	for p in (PRACTICE_SPECIAL if practice_special else PRACTICE):
		var row := HBoxContainer.new()
		var cid: String = p[0]
		row.add_child(UI.button(String(p[1]).to_upper(), func(): _fight(cid), 110))
		var lb := UI.label(String(p[2]), UI.CREAM, 8)
		lb.custom_minimum_size = Vector2(190, 0)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lb)
		picker.add_child(row)
	var hb := UI.button("", func(): pass, 100)
	var hl := func(): hb.text = "SHIP: " + {"": "BEST", "scout": "SCOUT", "vanguard": "CRUISER"}[practice_hull]
	hb.pressed.connect(func():
		practice_hull = {"": "scout", "scout": "vanguard", "vanguard": ""}[practice_hull]
		hl.call())
	hl.call()
	var opts := HBoxContainer.new()
	opts.add_child(hb)
	var ab := UI.button("", func(): pass, 100)
	var al := func(): ab.text = "ALLY: " + ("ON" if practice_ally else "OFF")
	ab.pressed.connect(func():
		practice_ally = not practice_ally
		al.call())
	al.call()
	opts.add_child(ab)
	opts.add_child(UI.button("STANDARD SHIPS" if practice_special else "SPECIAL SHIPS", func():
		practice_special = not practice_special
		_practice(), 110))
	var pb := UI.button("", func(): pass, 100)
	var pl := func(): pb.text = "PLANET: " + ("ON" if practice_planet else "OFF")
	pb.pressed.connect(func():
		practice_planet = not practice_planet
		pl.call())
	pl.call()
	opts.add_child(pb)
	for bt in [hb, ab, pb]:
		bt.add_theme_font_size_override("font_size", 8)
	picker.add_child(opts)
	picker.add_child(UI.label("Nothing is saved. Your career is not touched.", UI.PALE, 8))
	add_child(picker)

func _fight(cid: String) -> void:
	practice_setup(cid, practice_hull, practice_planet, practice_ally)
	GameState.goto("Encounter")

## Battle Practice's fixed, fair fit for a contact (also used by tests/test_fight_flow.gd)
static func practice_setup(cid: String, practice_hull: String = "", practice_planet: bool = true, practice_ally: bool = false) -> void:
	GameState.new_game()
	GameState.set_difficulty("core")
	var s = GameState.ship
	s.unlock_all()                # Battle Practice: a fair, fixed fit, whatever your experience
	s.credits = 30000.0
	# the practice ship is fitted to suit the opponent, so every fight is a fair one
	var lv := 2
	for p in PRACTICE + PRACTICE_SPECIAL:
		if p[0] == cid:
			lv = int(p[3])
	for a in OS.get_cmdline_user_args():      # --kit=3 tries any ship against any kit (balance checks)
		if a.begins_with("--kit="):
			lv = int(a.substr(6))
	s.credits = 900000.0
	for m in ["laser_%d", "missile_%d", "deflector_%d", "armour_%d"]:
		s.install(m % lv)
	for a in OS.get_cmdline_user_args():      # --gun=seeker_2 puts that gun in hardpoint 1 (checks of the bought kinds)
		if a.begins_with("--gun=") and s.is_weapon(a.substr(6)):
			s.install_weapon(a.substr(6), 0)
	# the harder fights also show off the fight upgrades, and the last one the endgame cruiser
	if lv >= 3 and not "--plain" in OS.get_cmdline_user_args():
		for m in ["thruster_2", "lens_1", "capacitor_1"]:
			s.install(m)
	if cid == "terran_late":
		s.install("deflector_5")      # the cruiser hits hard: the best shields make it a fair fight
	if practice_hull == "vanguard" or (practice_hull == "" and cid == "terran_late") or "--vanguard" in OS.get_cmdline_user_args():
		s.buy_hull("vanguard")
	s.credits = 3000.0
	GameState.ctx = {"contact": cid, "practice": true, "planet": practice_planet and not "--deep" in OS.get_cmdline_user_args()}
	if practice_ally:
		GameState.ctx["ally"] = "oort"

func _start(id: String) -> void:
	GameState.new_game()
	GameState.set_difficulty(id)
	Guide.begin()                 # the guided first voyage
	GameState.goto("Intro")

func _continue() -> void:
	if GameState.load_game(1):
		GameState.goto(GameState.resume_scene())

func _process(delta: float) -> void:
	t += delta
	queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), UI.SPACE)
	if hero:
		var w := size.x * 1.08
		var h := w * hero.get_height() / hero.get_width()
		var drift := Vector2(-sin(t * 0.07) * 12.0, -cos(t * 0.05) * 6.0)
		draw_texture_rect(hero, Rect2(Vector2(-(w - size.x) * 0.5, (size.y - h) * 0.5) + drift, Vector2(w, h)), false)
	# a dark band for the words, fading into the painting (no hard seam, audit P13)
	UI.fade_band(self, 240.0, 380.0, size.y, 0.6)
	if picker and is_instance_valid(picker):      # the choices sit on a dark panel, clear of the ship
		draw_rect(Rect2(310, 44, 322, 290), Color(0, 0, 0, 0.72))
	draw_string(font, Vector2(24, 64), "PROJECT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.PALE)
	draw_string(font, Vector2(22, 100), "STARWARD", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, UI.GOLD)
	draw_multiline_string(font, Vector2(24, 124), "The stars are flaring, one after another, in a wave that is coming this way. Find out why — and stop it.",
		HORIZONTAL_ALIGNMENT_LEFT, 250, 9, 4, UI.CREAM)
	# (the credit is in the footer bar: drawn here it peeked out between the bottom buttons)

func smoke_test() -> void:
	queue_redraw()
