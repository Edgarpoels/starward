extends Control
## Commission your crew: five posts, each filled by an officer you choose.
## Pick a race (each has its own colours, strengths and skill ceilings), a
## painted portrait for that race and a name. Then launch the career.

const UI = preload("res://src/scenes/ui_kit.gd")
const CK = preload("res://src/scenes/crew_kit.gd")

const SLOT_Y := 30.0
const SLOT_H := 50.0
const ED_X := 262.0

var sel := 0
var officers: Array = []        # [{name, race, portrait, role}]
var rng := RandomNumberGenerator.new()
var name_edit: LineEdit
var cap_edit: LineEdit
var race_box: HBoxContainer
var t := 0.0

func _ready() -> void:
	rng.seed = Time.get_ticks_usec()
	var s = GameState.ship
	for i in CK.ROLES.size():
		var c: Dictionary = s.crew[i] if i < s.crew.size() else {}
		officers.append({"name": c.get("name", "Officer"), "race": c.get("race", "terran"), "portrait": int(c.get("portrait", i % 4)), "role": CK.ROLES[i]})
	cap_edit = LineEdit.new()
	cap_edit.text = s.captain if s.captain != "Captain" else "Captain Rowe"
	cap_edit.placeholder_text = "Captain's name"
	cap_edit.position = Vector2(470, 4)
	cap_edit.size = Vector2(160, 18)
	cap_edit.add_theme_font_size_override("font_size", 9)
	add_child(cap_edit)
	name_edit = LineEdit.new()
	name_edit.position = Vector2(ED_X + 84, 132)
	name_edit.size = Vector2(150, 18)
	name_edit.add_theme_font_size_override("font_size", 9)
	name_edit.text_changed.connect(func(tx): officers[sel]["name"] = tx; queue_redraw())
	add_child(name_edit)
	var rnd := UI.button("Random name", func():
		var taken := officers.map(func(o): return o["name"])
		officers[sel]["name"] = CK.random_name(officers[sel]["race"], rng, taken)
		name_edit.text = officers[sel]["name"]
		queue_redraw(), 84)
	rnd.position = Vector2(ED_X + 240, 130)
	add_child(rnd)
	var foot := UI.row([
		UI.button("Random crew", _random_all, 100),
		UI.help(func(): TelemetryExplain.show_card("xp")),
		UI.button("LAUNCH CAREER  ▶", _launch, 150),
	])
	foot.position = Vector2(330, 302)
	add_child(foot)
	_build_races()
	_pick(0)

func _build_races() -> void:
	if race_box:
		race_box.queue_free()
	var row: Array = []
	for rid in CK.crew_races():
		var r := rid as String
		var b := UI.button(CK.race(r)["short"], func(): _set_race(r), 56)
		b.add_theme_font_size_override("font_size", 8)
		b.add_theme_color_override("font_color", CK.colour(r))
		if officers[sel]["race"] == r:
			b.add_theme_stylebox_override("normal", UI.key(true))
			b.add_theme_color_override("font_color", UI.INK)
		row.append(b)
	race_box = UI.row(row)
	race_box.add_theme_constant_override("separation", 2)
	race_box.position = Vector2(ED_X, 44)
	add_child(race_box)

func _pick(i: int) -> void:
	sel = i
	name_edit.text = officers[sel]["name"]
	_build_races()
	queue_redraw()

func _set_race(r: String) -> void:
	var o: Dictionary = officers[sel]
	if o["race"] != r:
		o["race"] = r
		o["portrait"] = rng.randi() % 4
		var taken := officers.map(func(x): return x["name"])
		o["name"] = CK.random_name(r, rng, taken)
		name_edit.text = o["name"]
	_build_races()
	queue_redraw()

func _random_all() -> void:
	var taken: Array = []
	for o in officers:
		# lean towards races that suit the post, but keep it a surprise
		var best := _best_race(o["role"])
		o["race"] = best if rng.randf() < 0.5 else CK.crew_races()[rng.randi() % 6]
		o["portrait"] = rng.randi() % 4
		o["name"] = CK.random_name(o["race"], rng, taken)
		taken.append(o["name"])
	_pick(sel)

func _best_race(role: String) -> String:
	var best := "terran"
	var top := 0
	for r in CK.crew_races():
		var cap := CK.max_level(r, role)
		if cap > top:
			top = cap
			best = r
	return best

func _portrait_rect(k: int) -> Rect2:
	return Rect2(ED_X + 84.0 + k * 62.0, 66, 56, 56)

func _slot_rect(i: int) -> Rect2:
	return Rect2(6, SLOT_Y + i * SLOT_H, 246, SLOT_H - 4)

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for i in officers.size():
		if _slot_rect(i).has_point(event.position):
			_pick(i)
			return
	for k in 4:
		if _portrait_rect(k).has_point(event.position):
			officers[sel]["portrait"] = k
			queue_redraw()
			return

func _launch() -> void:
	var s = GameState.ship
	s.captain = cap_edit.text.strip_edges() if cap_edit.text.strip_edges() != "" else "Captain"
	var crew: Array = []
	for o in officers:
		crew.append(s.make_officer(String(o["name"]).strip_edges(), o["race"], int(o["portrait"]), o["role"]))
	s.crew = crew
	for i in crew.size():
		s._sync(i)
	GameState.story_start()
	GameState.save_game(1)
	GameState.goto("StarportDeck")

func _process(delta: float) -> void:
	t += delta
	if "--createdemo" in OS.get_cmdline_user_args():
		_demo()

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.06))
	draw_string(font, Vector2(8, 18), "COMMISSION YOUR CREW", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.GOLD)
	draw_string(font, Vector2(410, 17), "Captain:", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.PALE)
	# the five posts
	for i in officers.size():
		var o: Dictionary = officers[i]
		var r := _slot_rect(i)
		var col := CK.colour(o["race"])
		draw_rect(r, Color(col.darkened(0.8), 0.9))
		draw_rect(r, UI.GOLD if i == sel else Color(col, 0.5), false, 1.5 if i == sel else 1.0)
		CK.draw_portrait(self, Rect2(r.position + Vector2(4, 4), Vector2(38, 38)), o["race"], int(o["portrait"]), i == sel)
		draw_string(font, r.position + Vector2(48, 12), CK.POST[o["role"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
		draw_string(font, r.position + Vector2(48, 25), o["name"], HORIZONTAL_ALIGNMENT_LEFT, 190, 10, UI.CREAM)
		var top := CK.max_level(o["race"], o["role"])
		draw_string(font, r.position + Vector2(48, 38), "%s  ·  can reach %s level %d" % [CK.race(o["race"])["short"], o["role"], top],
			HORIZONTAL_ALIGNMENT_LEFT, 196, 7, col)
	# editor for the picked post
	var o: Dictionary = officers[sel]
	var rc := CK.colour(o["race"])
	var race: Dictionary = CK.race(o["race"])
	draw_rect(Rect2(ED_X - 4, 26, 380, 270), Color(rc.darkened(0.85), 0.85))
	draw_rect(Rect2(ED_X - 4, 26, 380, 270), Color(rc, 0.6), false, 1.0)
	draw_string(font, Vector2(ED_X, 39), "%s — %s" % [CK.POST[o["role"]], CK.POST_JOB[o["role"]]], HORIZONTAL_ALIGNMENT_LEFT, 372, 7, UI.CREAM)
	CK.draw_portrait(self, Rect2(ED_X, 66, 76, 76), o["race"], int(o["portrait"]), true)
	for k in 4:
		CK.draw_portrait(self, _portrait_rect(k), o["race"], k, k == int(o["portrait"]))
	draw_string(font, Vector2(ED_X + 84, 64), "Choose a face:", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	draw_string(font, Vector2(ED_X, 166), race["name"].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, rc)
	draw_string(font, Vector2(ED_X + 180, 166), "home: " + race["home"], HORIZONTAL_ALIGNMENT_LEFT, 190, 7, UI.PALE)
	var ty := 178.0
	for line in [race["body"], race["trait"]]:
		draw_multiline_string(font, Vector2(ED_X, ty), line, HORIZONTAL_ALIGNMENT_LEFT, 372, 7, 3, UI.CREAM)
		ty += 20.0
	# skill ceilings for this race, the post's skill in gold
	draw_string(font, Vector2(ED_X, 222), "Skill ceiling (level 1–10) and learning speed:", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	var y := 230.0
	for sk in CK.ROLES:
		var top: int = CK.max_level(o["race"], sk)
		var lr: float = float(race["learn"][sk])
		var on: bool = sk == o["role"]
		draw_string(font, Vector2(ED_X, y + 7), sk, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD if on else UI.CREAM)
		for k in 10:
			draw_rect(Rect2(ED_X + 74 + k * 16, y + 1, 14, 6), (UI.GOLD if on else rc) if k < top else Color(0, 0, 0, 0.4))
		draw_string(font, Vector2(ED_X + 240, y + 7), "learns ×%.1f" % lr, HORIZONTAL_ALIGNMENT_LEFT, -1, 7,
			UI.LOGO if lr > 1.05 else (UI.DANGER if lr < 0.95 else UI.PALE))
		y += 12.0
	draw_string(font, Vector2(8, 296), "Click a post, then a race and a face.", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.PALE)

func _demo() -> void:
	if t > 1.0 and not has_meta("a"):
		set_meta("a", true); _pick(0); _set_race("aethel")
	if t > 2.5 and not has_meta("b"):
		set_meta("b", true); officers[0]["portrait"] = 2; queue_redraw()
	if t > 4.0 and not has_meta("c"):
		set_meta("c", true); _pick(2); _set_race("krellid")
	if t > 5.5 and not has_meta("d"):
		set_meta("d", true); _pick(4); _set_race("sylvari")
	if t > 7.0 and not has_meta("e"):
		set_meta("e", true); _pick(1); _set_race("oort")
	if t > 8.5 and not has_meta("f"):
		set_meta("f", true); _pick(3); _set_race("vaurak")
	if t > 10.5:
		get_tree().quit()

func smoke_test() -> void:
	_set_race("krellid")
	_random_all()
	_pick(3)
	queue_redraw()
