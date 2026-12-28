extends Control
## Commission your crew at Personnel, Earth Orbital Spaceport: first the
## captain (you), then five officers, six in all. Pick a race (each has its
## own colours, strengths and skill ceilings), female / male / other, a face
## (humans: six skin tones) and a name. Then step out onto the deck.

const UI = preload("res://src/scenes/ui_kit.gd")
const CK = preload("res://src/scenes/crew_kit.gd")
const CrewRoom3D = preload("res://src/scenes/CrewRoom3D.gd")
const ROOM_RECT := Rect2(4, 24, 252, 226)      # the Personnel office in 3D: the six, one stepped forward

const SLOT_Y := 30.0
const SLOT_H := 42.0
const ED_X := 262.0

var sel := 0
var officers: Array = []        # [{name, race, portrait, role, sex}]; [0] is the captain
var deck: Texture2D
var sex_box: HBoxContainer
var rng := RandomNumberGenerator.new()
var name_edit: LineEdit
var cap_edit: LineEdit
var race_box: HBoxContainer
var t := 0.0
var room: Control                # CrewRoom3D
var tags: Control                # name tags drawn over the 3D view

func _ready() -> void:
	add_to_group("pad_menu")              # a controller steps from button to button here
	rng.seed = Time.get_ticks_usec()
	var s = GameState.ship
	deck = load("res://assets/port/deck.jpg") if ResourceLoader.exists("res://assets/port/deck.jpg") else null
	var capn: String = s.captain if s.captain != "Captain" else "Ada Rowe"     # a name, not a title: "Captain Ada Rowe" elsewhere
	officers.append({"name": capn, "race": String(s.cap.get("race", "terran")), "portrait": int(s.cap.get("portrait", CK.human_face("f", 2))),
		"role": "Captain", "sex": String(s.cap.get("sex", "f"))})
	for i in CK.ROLES.size():
		var c: Dictionary = s.crew[i] if i < s.crew.size() else {}
		var rc := String(c.get("race", "terran"))
		var sx: String = CK.SEXES[i % 3]
		var pf := int(c.get("portrait", CK.human_face(sx, (i * 2 + 1) % 6) if rc == "terran" else i % 4))
		officers.append({"name": c.get("name", "Officer"), "race": rc, "portrait": pf, "role": CK.ROLES[i], "sex": String(c.get("sex", sx))})
	name_edit = LineEdit.new()
	name_edit.position = Vector2(ED_X + 84, 140)
	name_edit.size = Vector2(150, 18)
	name_edit.add_theme_font_size_override("font_size", 9)
	# a compact box: the theme's padding made it 56 px tall, over the race heading (audit P10)
	for st_name in ["normal", "focus", "read_only"]:
		var bx := StyleBoxFlat.new()
		bx.bg_color = Color(0.03, 0.05, 0.06, 0.9)
		bx.border_color = Color(UI.GOLD, 0.8 if st_name == "focus" else 0.45)
		bx.set_border_width_all(1)
		bx.set_corner_radius_all(2)
		bx.content_margin_left = 4
		bx.content_margin_right = 4
		bx.content_margin_top = 1
		bx.content_margin_bottom = 1
		name_edit.add_theme_stylebox_override(st_name, bx)
	name_edit.custom_minimum_size = Vector2(150, 18)
	name_edit.text_changed.connect(func(tx): officers[sel]["name"] = tx; queue_redraw())
	add_child(name_edit)
	name_edit.reset_size()
	var rnd := UI.button("Random name", func():
		var taken := officers.map(func(o): return o["name"])
		officers[sel]["name"] = CK.random_name(officers[sel]["race"], rng, taken)
		name_edit.text = officers[sel]["name"]
		queue_redraw(), 84)
	rnd.position = Vector2(ED_X + 240, 138)
	add_child(rnd)
	var foot := UI.row([
		UI.button("Random crew", _random_all, 100),
		UI.help(func(): TelemetryExplain.show_card("xp")),
		UI.button("LAUNCH CAREER  ▶", _launch, 150),
	])
	foot.position = Vector2(330, 302)
	add_child(foot)
	room = CrewRoom3D.new()
	add_child(room)
	room.setup(ROOM_RECT, "create")
	tags = Control.new()
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tags.size = Vector2(640, 360)
	tags.draw.connect(_draw_tags)
	add_child(tags)
	_sync_room()
	_build_races()
	_pick(0)

func _build_sex() -> void:
	if sex_box:
		sex_box.queue_free()
	var row: Array = []
	for sx in CK.SEXES:
		var x := sx as String
		var b := UI.button(CK.SEX_NAME[x], func(): _set_sex(x), 56)
		b.add_theme_font_size_override("font_size", 8)
		if officers[sel]["sex"] == x:
			b.add_theme_stylebox_override("normal", UI.key(true))
			b.add_theme_color_override("font_color", UI.INK)
		row.append(b)
	sex_box = UI.row(row)
	sex_box.add_theme_constant_override("separation", 2)
	sex_box.position = Vector2(ED_X + 84, 64)
	add_child(sex_box)

func _set_sex(x: String) -> void:
	var o: Dictionary = officers[sel]
	o["sex"] = x
	if o["race"] == "terran":
		o["portrait"] = CK.human_face(x, maxi(0, CK.face_skin(int(o["portrait"]))))
	else:
		o["portrait"] = CK.faces(o["race"], x)[0]
	_build_sex()
	_sync_room()
	queue_redraw()

## faces on offer: humans 6 skin tones of the chosen sex; other races 4 painted faces
func _faces() -> Array:
	var o: Dictionary = officers[sel]
	return CK.faces(o["race"], o["sex"])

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
	_build_sex()
	if room:
		room.pick(i)
	queue_redraw()

## the 3D line-up follows the choices: race, sex and post pick each figure's model
func _sync_room() -> void:
	if room:
		room.set_people(officers)

func queue_redraw_all() -> void:
	queue_redraw()
	if tags:
		tags.queue_redraw()

func _set_race(r: String) -> void:
	var o: Dictionary = officers[sel]
	if o["race"] != r:
		o["race"] = r
		var fs: Array = CK.faces(r, o["sex"])
		o["portrait"] = fs[rng.randi() % fs.size()]
		var taken := officers.map(func(x): return x["name"])
		o["name"] = CK.random_name(r, rng, taken)
		name_edit.text = o["name"]
	_build_races()
	_sync_room()
	queue_redraw()

func _random_all() -> void:
	_kept = officers.duplicate(true)
	var taken: Array = []
	for o in officers:
		# lean towards races that suit the post, but keep it a surprise
		var best := _best_race(o["role"]) if o["role"] != "Captain" else "terran"
		o["race"] = best if rng.randf() < 0.5 else CK.crew_races()[rng.randi() % 6]
		o["sex"] = CK.SEXES[rng.randi() % 3]
		var fs: Array = CK.faces(o["race"], o["sex"])
		o["portrait"] = fs[rng.randi() % fs.size()]
		if o["role"] == "Captain":
			continue
		o["name"] = CK.random_name(o["race"], rng, taken)
		taken.append(o["name"])
	_shuffle_i = 0                      # the figures swap in turn, 0.1 s apart
	_shuffle_t = 0.0
	_pick(sel)

var _shuffle_i := -1
var _shuffle_t := 0.0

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
	return Rect2(ED_X + 84.0 + k * 41.0, 96, 37, 37)

## the six as face chips under the 3D line-up (click a chip or a figure)
func _slot_rect(i: int) -> Rect2:
	return Rect2(6 + i * 41.5, 254, 39, 38)

## where a controller's pointer can step besides the buttons (autoload/Pad.gd): the six chips and the faces
func pad_points() -> Array:
	var out: Array = []
	for i in officers.size():
		out.append(_slot_rect(i).get_center())
	for k in _faces().size():
		out.append(_portrait_rect(k).get_center())
	return out.map(func(p): return get_global_transform_with_canvas() * Vector2(p))

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for i in officers.size():
		if _slot_rect(i).has_point(event.position):
			_pick(i)
			return
	if room and ROOM_RECT.has_point(event.position):
		var k: int = room.figure_at(event.position)
		if k >= 0:
			_pick(k)
			return
	var fs := _faces()
	for k in fs.size():
		if _portrait_rect(k).has_point(event.position):
			officers[sel]["portrait"] = fs[k]
			queue_redraw()
			return

func _launch() -> void:
	var s = GameState.ship
	var c0: Dictionary = officers[0]
	var nm := String(c0["name"]).strip_edges()
	if nm.to_lower().begins_with("captain "):
		nm = nm.substr(8).strip_edges()             # the title is added where it is shown ("Captain %s")
	s.captain = nm if nm != "" and nm.to_lower() != "captain" else "Ada Rowe"
	s.cap = {"race": c0["race"], "portrait": int(c0["portrait"]), "sex": c0["sex"]}
	var crew: Array = []
	for o in officers.slice(1):
		var m: Dictionary = s.make_officer(String(o["name"]).strip_edges(), o["race"], int(o["portrait"]), o["role"])
		m["sex"] = o["sex"]
		crew.append(m)
	s.crew = crew
	s.add_starting_fighters()          # three marines join the five officers (bunks: scout 8)
	s.arm_crew()
	for i in s.crew.size():
		s._sync(i)
	GameState.story_start()
	GameState.save_game(1)
	GameState.goto("StarportDeck")

func _process(delta: float) -> void:
	t += delta
	if _shuffle_i >= 0 and room:
		_shuffle_t -= delta
		if _shuffle_t <= 0.0:
			_shuffle_i += 1
			_shuffle_t = 0.1
			room.set_people(officers.slice(0, _shuffle_i) + _old_line().slice(_shuffle_i))
			if _shuffle_i >= officers.size():
				_shuffle_i = -1
	if tags:
		tags.queue_redraw()
	if "--createdemo" in OS.get_cmdline_user_args():
		_demo()

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.06))
	if deck:                                   # Personnel, on the spaceport deck
		var dw := size.y * deck.get_width() / deck.get_height()
		draw_texture_rect(deck, Rect2(Vector2((size.x - dw) * 0.5, 0), Vector2(dw, size.y)), false, Color(0.45, 0.5, 0.5))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.05, 0.45))
	draw_string(font, Vector2(8, 18), "PERSONNEL — COMMISSION YOUR CREW", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.GOLD)
	draw_string(font, Vector2(330, 17), "Earth Orbital Spaceport · captain first, then five officers", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	# the 3D office sits at ROOM_RECT (CrewRoom3D); a frame round it, then the six as face chips below
	draw_rect(ROOM_RECT.grow(1), UI.GOLD.darkened(0.4), false, 1.0)
	for i in officers.size():
		var o: Dictionary = officers[i]
		var r := _slot_rect(i)
		var col := CK.colour(o["race"])
		draw_rect(r, Color(col.darkened(0.8), 0.9))
		draw_rect(r, UI.GOLD if i == sel else Color(col, 0.5), false, 1.5 if i == sel else 1.0)
		CK.draw_portrait(self, Rect2(r.position + Vector2(4, 2), Vector2(31, 27)), o["race"], int(o["portrait"]), i == sel)
		var ab := "CAPT" if o["role"] == "Captain" else String(o["role"]).left(4).to_upper()
		draw_string(font, r.position + Vector2(0, 36), ab, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 6, UI.GOLD if i == sel else col)
	# the picked one's line under the chips
	var po: Dictionary = officers[sel]
	draw_string(font, Vector2(6, 301), "%s · %s" % [_post(po), po["name"]], HORIZONTAL_ALIGNMENT_LEFT, 250, 8, UI.GOLD)
	var pline := "%s · %s" % [CK.race(po["race"])["short"], CK.SEX_NAME[po["sex"]]]
	if po["role"] != "Captain":
		pline += " · can reach %s level %d" % [po["role"], CK.max_level(po["race"], po["role"])]
	draw_string(font, Vector2(6, 310), pline, HORIZONTAL_ALIGNMENT_LEFT, 250, 6, CK.colour(po["race"]))
	# editor for the picked post
	var o: Dictionary = officers[sel]
	var rc := CK.colour(o["race"])
	var race: Dictionary = CK.race(o["race"])
	draw_rect(Rect2(ED_X - 4, 26, 380, 270), Color(rc.darkened(0.85), 0.85))
	draw_rect(Rect2(ED_X - 4, 26, 380, 270), Color(rc, 0.6), false, 1.0)
	var job: String = "You. Commands the ship, fights from the bridge and leads boarding parties." if o["role"] == "Captain" else "%s — %s" % [CK.POST[o["role"]], CK.POST_JOB[o["role"]]]
	draw_string(font, Vector2(ED_X, 39), job, HORIZONTAL_ALIGNMENT_LEFT, 372, 7, UI.CREAM)
	CK.draw_portrait(self, Rect2(ED_X, 66, 76, 76), o["race"], int(o["portrait"]), true)
	var fs := _faces()
	for k in fs.size():
		CK.draw_portrait(self, _portrait_rect(k), o["race"], fs[k], fs[k] == int(o["portrait"]))
	draw_string(font, Vector2(ED_X + 84, 90), "Choose a face%s:" % (" (skin tone)" if o["race"] == "terran" else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	draw_string(font, Vector2(ED_X, 170), race["name"].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, rc)
	draw_string(font, Vector2(ED_X + 180, 170), "home: " + race["home"], HORIZONTAL_ALIGNMENT_LEFT, 190, 7, UI.PALE)
	var ty := 181.0
	for line in [race["body"], race["trait"]]:
		draw_multiline_string(font, Vector2(ED_X, ty), line, HORIZONTAL_ALIGNMENT_LEFT, 372, 7, 3, UI.CREAM)
		ty += 20.0
	# skill ceilings for this race, the post's skill in gold
	draw_string(font, Vector2(ED_X, 222), "Skill ceiling (level 1–10) and learning speed:", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	var y := 230.0
	for sk in CK.ROLES:
		var top: int = CK.max_level(o["race"], sk)
		var lr: float = float(race["learn"][sk])
		var on: bool = sk == o["role"] or (o["role"] == "Captain" and top >= 6)
		draw_string(font, Vector2(ED_X, y + 7), sk, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD if on else UI.CREAM)
		for k in 10:
			draw_rect(Rect2(ED_X + 74 + k * 16, y + 1, 14, 6), (UI.GOLD if on else rc) if k < top else Color(0, 0, 0, 0.4))
		draw_string(font, Vector2(ED_X + 240, y + 7), "learns ×%.1f" % lr, HORIZONTAL_ALIGNMENT_LEFT, -1, 7,
			UI.LOGO if lr > 1.05 else (UI.DANGER if lr < 0.95 else UI.PALE))
		y += 12.0
	draw_string(font, Vector2(6, 319), UI.words("Click a figure or a face, then race, female / male / other, face and name."), HORIZONTAL_ALIGNMENT_LEFT, 320, 6, UI.PALE)

## while Random crew swaps them in turn: the figures not yet swapped keep their old look
func _old_line() -> Array:
	return _kept if _kept.size() == officers.size() else officers

var _kept: Array = []

## name and post over the picked figure, small post labels over the rest
func _draw_tags() -> void:
	if room == null:
		return
	var font := get_theme_default_font()
	for i in officers.size():
		var o: Dictionary = officers[i]
		var hp: Vector2 = room.head_point(i)
		if not ROOM_RECT.grow(-2).has_point(hp):
			continue
		var tx := "CAPT" if o["role"] == "Captain" else String(o["role"]).left(4).to_upper()     # post only: tags never collide
		var fs := 6 if i != sel else 7
		var w := font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(clampf(hp.x - w * 0.5, ROOM_RECT.position.x + 2, ROOM_RECT.end.x - w - 2), hp.y)
		tags.draw_string_outline(font, pos, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.85))
		tags.draw_string(font, pos, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.GOLD if i == sel else Color(CK.colour(o["race"]), 0.95))

func _post(o: Dictionary) -> String:
	return "CAPTAIN" if o["role"] == "Captain" else CK.POST[o["role"]]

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
