extends PanelContainer

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## The ship's comms console: an inbox of messages (main story leads, job
## offers, payments) and a QUESTS page that tracks every job's progress.
## Opened from the COMMS key on the bridge strip, or with C.
## Drawn as a console: sender portraits on a video feed, a glowing inbox, mission cards
## with the target world (drawn with PlanetShade), reward, progress bars and a "where" map pin.

const UI = preload("res://src/scenes/ui_kit.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")
const Data = preload("res://src/sim/Data.gd")
const Col = preload("res://src/sim/Colonies.gd")

const EVENT_NAMES := {
	"quake": "quakes recorded", "quake5": "quakes of magnitude 5+", "storm_drive": "storms driven through",
	"habitable_found": "habitable worlds found", "minor_star": "uncharted stars surveyed", "worlds_sold": "worlds' data sold",
	"fauna": "creatures catalogued", "artefact": "artefacts found", "land_triton": "landings on Triton",
}

## the face on the video feed for each sender (assets/portraits); others get one by name
const SENDER_FACE := {
	"Spaceport Operations": "human_f_2", "Earth Science Council": "res://assets/bridge/director.jpg", "Director Ines Hale": "res://assets/bridge/director.jpg", "Earth Agri-Combine": "human_x_1",
	"Planetary Science Institute": "human_f_4", "Spaceport Fuel Office": "human_m_1", "Weather Office": "human_x_3",
	"Colony Office": "res://assets/bridge/hail_miner.jpg", "Royal Astronomical Society": "human_m_5", "Navigation Board": "human_x_5",
	"Spaceport Shipyard": "human_m_0", "Union Archive Office": "human_x_4", "Interstellar Zoological Society": "sylvari_f_0", "Museum of the Spaceport": "aethel_x_0",
}
const FACES := ["human_f_1", "human_m_2", "human_x_0", "human_f_3", "human_m_3", "human_x_2", "human_f_5", "human_x_4"]

## where each job happens: a Sol body id (globe + orbit map pin), or "stars" (galaxy map pin)
## with the kind of world to show
const QUEST_WHERE := {
	"sulfur_plant": "io", "seismic_net": "io", "ocean_worlds": "europa", "titan_seas": "titan", "big_one": "io",
	"volcano_watch": "io", "storm_chaser": "mars", "cartographer": "earth", "rare_earths": "mercury", "ice_giant": "triton",
	"new_earths": "stars:garden", "predicted": "stars:lava", "dark_charts": "stars:super_earth", "bestiary": "stars:hycean",
	"relic_hunter": "stars:desert", "diamond_rush": "stars:diamond",
}

const W := 632.0
const H := 330.0
## the painted console (Gemini B5, assets/depot/comms_console.png, 1024 × 550) is drawn at W × H;
## its glass is SCR, the name plate PLATE, the signal lamps ANT
const SCR := Rect2(56, 50, 526, 236)
const PLATE := Rect2(117, 15, 105, 15)
const ANT := Vector2(92, 20)
const OLIVE := Color("#34402a")
const OLIVE_D := Color("#1d2618")
const BRASS := Color("#c9a24a")
const BRASS_D := Color("#7a5f24")
const SCREEN := Color("#0a1820")
const GLOW := Color("#7fd0ff")
const OK := Color("#7ddc8a")

var page := "inbox"
var sel := 0
var body: Control
var t := 0.0
var _animated: Array = []
var _sol := {}
var _tex := {}
var _demo_seeded := false

func _ready() -> void:
	position = Vector2(4, 20)
	custom_minimum_size = Vector2(W, H)
	size = custom_minimum_size
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for b in Data.load_json("res://src/data/sol_bodies.json"):
		_sol[b["id"]] = b
	visibility_changed.connect(func():       # COMMS shut from the top strip: the notebook goes with it
		if not visible and is_instance_valid(notebook):
			notebook.queue_free())
	body = Control.new()
	body.custom_minimum_size = Vector2(W, H)
	body.mouse_filter = Control.MOUSE_FILTER_STOP
	body.draw.connect(_draw_console)
	add_child(body)
	visible = false

func open() -> void:
	visible = true
	sel = 0
	if "--commsdemo" in OS.get_cmdline_user_args() and not _demo_seeded:
		_seed_demo()
	_build()

func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	if "--commsdemo" in OS.get_cmdline_user_args():
		_demo()
	body.queue_redraw()
	for c in _animated:
		if is_instance_valid(c):
			c.queue_redraw()

func _build() -> void:
	for c in body.get_children():
		c.queue_free()
	_animated.clear()
	var st = GameState.story
	var x := 230.0
	for tb in [["INBOX (%d new)" % st.unread(), "inbox", 84], ["QUESTS", "quests", 62], ["ARCHIVE", "archive", 64], ["COLONIES", "colonies", 72]]:
		var b := _tab(tb[0], tb[1], tb[2])
		b.position = Vector2(x, 12)
		body.add_child(b)
		x += float(tb[2]) + 3.0
	var cb := UI.button("Close", func(): visible = false, 48)
	cb.add_theme_font_size_override("font_size", 8)
	cb.position = Vector2(526, 12)
	body.add_child(cb)
	if page == "inbox":
		_inbox()
	elif page == "quests":
		_quests()
	elif page == "colonies":
		_colonies()
	else:
		_archive()

func _tab(text: String, id: String, w := 92) -> Button:
	var b := UI.button(text, func(): page = id; sel = 0; _build(), w)
	b.add_theme_font_size_override("font_size", 8)
	if page == id:
		b.add_theme_stylebox_override("normal", UI.key(true))
		b.add_theme_color_override("font_color", UI.INK)
	return b

# --- shared look ---------------------------------------------------------------------------

func _font() -> Font:
	return get_theme_default_font()

func _draw_console() -> void:
	var ci := body
	var font := _font()
	var a := 0.5 + 0.5 * sin(t * 3.0)
	var frame := _tex_once("res://assets/depot/comms_console.png")
	if frame:
		ci.draw_texture_rect(frame, Rect2(0, 0, W, H), false)
		# the painted glass: a faint scan sweep
		var sweep := SCR.position.y + fmod(t * 30.0, SCR.size.y)
		ci.draw_line(Vector2(SCR.position.x, sweep), Vector2(SCR.end.x, sweep), Color(GLOW, 0.05), 2.0)
		ci.draw_string(font, PLATE.position + Vector2(0, 11), "SHIP'S COMMS", HORIZONTAL_ALIGNMENT_CENTER, PLATE.size.x, 9, Color("#2a1e0a"))
	else:
		# drawn bezel when the painting is missing
		ci.draw_rect(Rect2(0, 0, W, H), OLIVE_D)
		ci.draw_rect(Rect2(0, 0, W, H), BRASS, false, 2.0)
		screen(ci, SCR, t)
		ci.draw_string(font, Vector2(PLATE.position.x, PLATE.position.y + 11), "SHIP'S COMMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.GOLD)
	# the signal lamp pulses and sends rings
	ci.draw_circle(ANT, 2.0, Color(OK, 0.6 + 0.4 * a))
	for k in 3:
		var ph := fmod(t * 0.8 + k * 0.33, 1.0)
		ci.draw_arc(ANT, 3.0 + ph * 9.0, -PI * 0.8, -PI * 0.2, 8, Color(OK, 0.8 * (1.0 - ph)), 1.0)
	# the inbox tab glows while there is unread mail
	if GameState.story.unread() > 0:
		ci.draw_rect(Rect2(228, 10, 88, 23), Color(UI.GOLD, 0.15 + 0.25 * a), false, 2.0)

static func screen(ci: CanvasItem, r: Rect2, t := 0.0) -> void:
	ci.draw_rect(r.grow(1.5), Color(0, 0, 0, 0.45))
	ci.draw_rect(r, SCREEN)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, minf(26.0, r.size.y * 0.3))), Color("#12303d", 0.4))
	var y := r.position.y + 1.0
	while y < r.end.y:
		ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(GLOW, 0.025), 1.0)
		y += 3.0
	var sweep := r.position.y + fmod(t * 40.0, r.size.y)
	ci.draw_line(Vector2(r.position.x, sweep), Vector2(r.end.x, sweep), Color(GLOW, 0.05), 2.0)
	ci.draw_rect(r, BRASS_D, false, 1.0)

func _face(sender: String) -> Texture2D:
	var key: String = SENDER_FACE.get(sender, FACES[absi(hash(sender)) % FACES.size()])
	if not _tex.has(key):
		var p := key if key.begins_with("res:") else "res://assets/portraits/%s.png" % key
		_tex[key] = load(p) if ResourceLoader.exists(p) else null
	return _tex[key]

## a sender on the video feed: portrait, blue tint, scanlines, a live dot
func _portrait(ci: CanvasItem, r: Rect2, sender: String, lit := false) -> void:
	var vf := _tex_once("res://assets/depot/video_feed_frame.png") if r.size.x >= 18.0 else null
	if vf:
		ci.draw_texture_rect(vf, r.grow(r.size.x * 0.18), false, Color.WHITE if lit else Color(0.85, 0.85, 0.85))
	else:
		ci.draw_rect(r.grow(2.0), BRASS if lit else BRASS_D)
	ci.draw_rect(r, Color("#0a1418"))
	var tx := _face(sender)
	if tx:
		ci.draw_texture_rect(tx, r, false)
	ci.draw_rect(r, Color(0.2, 0.5, 0.8, 0.12))
	var y := r.position.y
	while y < r.end.y:
		ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.12), 1.0)
		y += 2.0
	if r.size.x > 30.0 and vf == null:
		ci.draw_circle(r.position + Vector2(5, 5), 2.0, Color(UI.DANGER, 0.5 + 0.5 * sin(t * 4.0)))

# --- INBOX ------------------------------------------------------------------------------------

func _inbox() -> void:
	var st = GameState.story
	if st.mail.is_empty():
		var l := UI.label("No messages yet.", UI.PALE, 9)
		l.position = Vector2(66, 60)
		body.add_child(l)
		return
	var sc := ScrollContainer.new()
	sc.position = Vector2(60, 54)
	sc.size = Vector2(184, 228)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	sc.add_child(list)
	body.add_child(sc)
	sel = clampi(sel, 0, st.mail.size() - 1)
	for i in st.mail.size():
		var m: Dictionary = st.mail[i]
		var row := Control.new()
		row.custom_minimum_size = Vector2(174, 32)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.draw.connect(_draw_mail_row.bind(row, i, m))
		row.add_to_group("pad_click")            # a controller can step onto it
		row.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				sel = i
				_build())
		list.add_child(row)
		_animated.append(row)
	var m: Dictionary = st.mail[sel]
	m["read"] = true
	# the reading screen
	var pane := Control.new()
	pane.position = Vector2(250, 54)
	pane.size = Vector2(328, 228)
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.draw.connect(_draw_reader.bind(pane, m))
	body.add_child(pane)
	_animated.append(pane)
	var txt := UI.label(String(m["text"]), UI.CREAM, 8)
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.position = Vector2(10, 72)
	txt.size = Vector2(310, 0)
	txt.custom_minimum_size = Vector2(310, 0)
	pane.add_child(txt)
	var qid: String = m.get("quest", "")
	if qid != "":
		var q: Dictionary = st.side_quest(qid)
		if not q.is_empty():
			var card := _mission_card(q, Vector2(314, 78))
			card.position = Vector2(7, 146)
			pane.add_child(card)
	elif String(m.get("id", "")).begins_with("clue_") or String(m.get("from", "")) == "Earth Science Council":
		var card2 := _main_card(Vector2(314, 64))
		card2.position = Vector2(7, 160)
		pane.add_child(card2)

func _draw_mail_row(c: Control, i: int, m: Dictionary) -> void:
	var font := _font()
	var on := i == sel
	var unread := not bool(m["read"])
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r, Color("#24321e") if on else Color("#162014"))
	if unread:
		var a := 0.5 + 0.5 * sin(t * 3.0 + i)
		c.draw_rect(r, Color(UI.GOLD, 0.06 + 0.06 * a))
		c.draw_rect(Rect2(0, 0, 3, r.size.y), Color(UI.GOLD, 0.6 + 0.4 * a))
	c.draw_rect(r, BRASS if on else BRASS_D, false, 1.0)
	_portrait(c, Rect2(8, 7, 19, 19), String(m["from"]), on)
	var subj := String(m["subject"])
	c.draw_string(font, Vector2(34, 13), subj, HORIZONTAL_ALIGNMENT_LEFT, 124, 7, UI.GOLD if on or unread else UI.CREAM)
	c.draw_string(font, Vector2(34, 25), "%s · Day %d" % [m["from"], int(m["day"])], HORIZONTAL_ALIGNMENT_LEFT, 106, 6, UI.PALE)
	if unread:
		var a2 := 0.5 + 0.5 * sin(t * 4.0 + i)
		c.draw_circle(Vector2(165, 10), 5.0, Color(GLOW, 0.2 * a2))
		c.draw_circle(Vector2(165, 10), 2.5, Color(GLOW, 0.7 + 0.3 * a2))
	var kind := _kind(m)
	if kind != "":
		c.draw_string(font, Vector2(120, 25), kind, HORIZONTAL_ALIGNMENT_RIGHT, 50, 5, Color(_kind_col(kind), 0.9))

func _kind(m: Dictionary) -> String:
	var s := String(m["subject"])
	if s.begins_with("Job:"):
		return "JOB"
	if s.begins_with("Paid:"):
		return "PAID"
	if s.begins_with("Clue:"):
		return "LEAD"
	return ""

func _kind_col(k: String) -> Color:
	return {"JOB": UI.GOLD, "PAID": OK, "LEAD": GLOW}.get(k, UI.PALE)

func _draw_reader(c: Control, m: Dictionary) -> void:
	var font := _font()
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(GLOW, 0.04))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(GLOW, 0.2), false, 1.0)
	_portrait(c, Rect2(12, 12, 46, 46), String(m["from"]), true)
	c.draw_string(font, Vector2(70, 22), String(m["from"]), HORIZONTAL_ALIGNMENT_LEFT, 280, 9, UI.CREAM)
	c.draw_string(font, Vector2(70, 34), "INCOMING · Day %d · signal clear" % int(m["day"]), HORIZONTAL_ALIGNMENT_LEFT, 280, 6, GLOW)
	# signal bars
	for k in 5:
		var hh := 3.0 + k * 2.0
		c.draw_rect(Rect2(296 + k * 5, 30 - hh, 3, hh), Color(OK, 0.9 if k < 4 or sin(t * 2.0) > 0.0 else 0.3))
	c.draw_string(font, Vector2(70, 52), String(m["subject"]), HORIZONTAL_ALIGNMENT_LEFT, 280, 10, UI.GOLD)
	c.draw_line(Vector2(10, 66), Vector2(c.size.x - 10, 66), Color(GLOW, 0.25), 1.0)

# --- mission cards ------------------------------------------------------------------------------

func _where(q: Dictionary) -> String:
	return QUEST_WHERE.get(String(q.get("id", "")), "stars:garden")

## the world a job is about, as a body dictionary for PlanetArt / PlanetShade
func _world(where: String) -> Dictionary:
	if where.begins_with("stars:"):
		var k := where.substr(6)
		return {"id": k, "tex": k, "type": k, "name": "beyond Sol"}
	var b: Dictionary = GameState.galaxy.body(where) if GameState.galaxy != null else {}
	if b.is_empty() and _sol.has(where):
		b = _sol[where]
	return b

func _globe(parent: Control, b: Dictionary, r: Rect2) -> void:
	if b.is_empty():
		return
	var sp := PlanetShade.sprite(parent, PlanetArt.globe(b), PlanetArt.tex_key(b), Vector2(-0.8, -0.55), b)
	sp.show_behind_parent = false
	PlanetShade.place(sp, r)

func _mission_card(q: Dictionary, sz: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = sz
	c.size = sz
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var where := _where(q)
	c.draw.connect(_draw_mission.bind(c, q, where))
	_globe(c, _world(where), Rect2(8, 10, 40, 40))
	_animated.append(c)
	return c

func _draw_mission(c: Control, q: Dictionary, where: String) -> void:
	var font := _font()
	var st = GameState.story
	var done: bool = st.quests.get(q.get("id", ""), {}).get("state", "") == "done"
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r.grow(1.0), Color(0, 0, 0, 0.4))
	c.draw_rect(r, Color("#0e2028") if not done else Color("#10261a"))
	c.draw_rect(r, (OK if done else BRASS), false, 1.0)
	c.draw_rect(Rect2(0, 0, r.size.x, 2), Color(UI.GOLD if not done else OK, 0.8))
	# glow behind the globe (the globe sprite is a child, drawn on top)
	c.draw_circle(Vector2(28, 30), 23.0, Color(GLOW, 0.08 + 0.04 * sin(t * 2.0)))
	var wb := _world(where)
	c.draw_string(font, Vector2(0, 60), String(wb.get("name", where)).replace("The ", "") if not where.begins_with("stars:") else "beyond Sol", HORIZONTAL_ALIGNMENT_CENTER, 56, 6, GLOW)
	# title, sender and reward
	var mapw := 76.0 if c.size.x > 300.0 else 58.0
	var tx := 56.0
	var tw := r.size.x - tx - mapw - 8.0
	c.draw_string(font, Vector2(tx, 13), String(q["title"]), HORIZONTAL_ALIGNMENT_LEFT, tw, 8, UI.GOLD if not done else OK)
	_portrait(c, Rect2(tx, 17, 12, 12), String(q["from"]))
	c.draw_string(font, Vector2(tx + 16, 26), String(q["from"]), HORIZONTAL_ALIGNMENT_LEFT, tw - 74, 6, UI.PALE)
	var rw := "%s" % TelemetryExplain.mu(float(q["reward"]))
	var chip := Rect2(tx + tw - 52, 17, 52, 11)
	c.draw_rect(chip, Color(UI.GOLD, 0.2))
	c.draw_rect(chip, UI.GOLD, false, 1.0)
	c.draw_string(font, chip.position + Vector2(0, 8.5), rw, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, 7, UI.GOLD)
	# a bar for each thing the job needs
	var y := 34.0
	var rows: Array = st.quest_progress(q)
	for p in rows:
		var f := clampf(float(p[1]) / maxf(0.001, float(p[2])), 0.0, 1.0)
		var nm := _event_name(String(p[0]))
		c.draw_string(font, Vector2(tx, y + 6), nm, HORIZONTAL_ALIGNMENT_LEFT, tw * 0.5, 6, UI.CREAM)
		var bar := Rect2(tx + tw * 0.5, y, tw * 0.5 - 30, 6)
		c.draw_rect(bar, Color("#061016"))
		c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), OK if f >= 1.0 else GLOW.lerp(UI.GOLD, 0.3))
		c.draw_rect(bar, Color(GLOW, 0.3), false, 1.0)
		c.draw_string(font, Vector2(bar.end.x + 3, y + 6), "%s/%s" % [_num(minf(p[1], p[2])), _num(p[2])], HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
		y += 10.0
		if y > c.size.y - 8.0:
			break
	# where: a mini-map with a pin
	_draw_where(c, Rect2(r.size.x - mapw - 4, 4, mapw, r.size.y - 8), where)
	if done:
		c.draw_set_transform(Vector2(tx + tw * 0.55, c.size.y - 12), -0.12, Vector2.ONE)
		c.draw_rect(Rect2(-34, -9, 68, 14), Color(OK, 0.15))
		c.draw_rect(Rect2(-34, -9, 68, 14), OK, false, 1.5)
		c.draw_string(font, Vector2(-34, 2), "COMPLETE ✓", HORIZONTAL_ALIGNMENT_CENTER, 68, 8, OK)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _event_name(ev: String) -> String:
	return EVENT_NAMES.get(ev, ev.replace("mined_", "t mined: ").replace("scan_", "surveyed: ").replace("_", " "))

## Sol: the Sun and orbits, a pin on the target's planet. Beyond Sol: the galaxy and a pin.
func _draw_where(c: CanvasItem, r: Rect2, where: String) -> void:
	var font := _font()
	c.draw_rect(r, Color("#04080c"))
	c.draw_rect(r, Color(GLOW, 0.3), false, 1.0)
	c.draw_string(font, r.position + Vector2(3, 7), "WHERE", HORIZONTAL_ALIGNMENT_LEFT, -1, 5, GLOW)
	var pin := Vector2.ZERO
	if where.begins_with("stars") or where == "core":
		var g: Texture2D = _tex_once("res://assets/map/galaxy.jpg")
		if g:
			c.draw_texture_rect(g, r.grow(-2), false, Color(0.8, 0.85, 1.0, 0.85))
		var k := absi(hash(where)) % 100 / 100.0
		pin = r.get_center() if where == "core" else r.get_center() + Vector2(cos(k * TAU) * r.size.x * 0.28, sin(k * TAU) * r.size.y * 0.28)
		c.draw_circle(r.get_center() + Vector2(r.size.x * 0.12, r.size.y * 0.1), 1.5, Color(1, 1, 0.6))
		c.draw_string(font, r.position + Vector2(3, r.size.y - 3), "Sol ·" if where != "core" else "the Core", HORIZONTAL_ALIGNMENT_LEFT, -1, 5, UI.PALE)
	else:
		var sun := Vector2(r.position.x + 4, r.get_center().y + 4)
		c.draw_circle(sun, 4.0, Color("#ffd25a"))
		c.draw_circle(sun, 7.0, Color(1, 0.8, 0.3, 0.2))
		var target: String = where
		if _sol.has(where) and String(_sol[where].get("parent", "sun")) != "sun":
			target = String(_sol[where]["parent"])
		for id in _sol:
			var b: Dictionary = _sol[id]
			if String(b.get("parent", "")) != "sun" or float(b.get("orbit_au", 0.0)) <= 0.0:
				continue
			var rad := 6.0 + log(float(b["orbit_au"]) * 2.5 + 1.0) / log(101.0) * (r.size.x - 14.0)
			if sun.x + rad > r.end.x - 3.0:
				continue
			var span := asin(clampf((r.end.y - 3.0 - sun.y) / rad, 0.0, 1.0))
			span = minf(span, asin(clampf((sun.y - r.position.y - 10.0) / rad, 0.0, 1.0)))
			var on: bool = id == target
			c.draw_arc(sun, rad, -span, span, 12, Color(GLOW, 0.5 if on else 0.15), 1.0, true)
			var ang := (-0.8 + float(absi(hash(id)) % 160) / 100.0) * span
			var pp := sun + Vector2(cos(ang), sin(ang)) * rad
			var cols: Array = b.get("colours", [])
			c.draw_circle(pp, 1.6 if not on else 2.2, Color(String(cols[1])) if cols.size() > 1 else Color(0.8, 0.8, 0.8))
			if on:
				pin = pp
		var nm := String(_sol.get(where, {}).get("name", where)).replace("The ", "")
		c.draw_string(font, r.position + Vector2(3, r.size.y - 3), nm, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 4, 6, UI.CREAM)
	if pin != Vector2.ZERO:
		var ph := fmod(t * 0.9, 1.0)
		c.draw_arc(pin, 3.0 + ph * 8.0, 0, TAU, 16, Color(UI.DANGER, 1.0 - ph), 1.0)
		c.draw_circle(pin - Vector2(0, 6), 3.0, UI.DANGER)
		c.draw_colored_polygon(PackedVector2Array([pin - Vector2(2.6, 5), pin - Vector2(-2.6, 5), pin]), UI.DANGER)
		c.draw_circle(pin - Vector2(0, 6), 1.2, Color.WHITE)

func _tex_once(p: String) -> Texture2D:
	if not _tex.has(p):
		_tex[p] = load(p) if ResourceLoader.exists(p) else null
	return _tex[p]

## the main quest: nine clue lights, the latest lead and the galaxy core
func _main_card(sz: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = sz
	c.size = sz
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(_draw_main.bind(c))
	_globe(c, _world("earth"), Rect2(8, 8, 36, 36))
	_animated.append(c)
	return c

func _draw_main(c: Control) -> void:
	var font := _font()
	var st = GameState.story
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r.grow(1.0), Color(0, 0, 0, 0.4))
	c.draw_rect(r, Color("#1e1410"))
	c.draw_rect(r, Color("#e07a3a"), false, 1.0)
	c.draw_rect(Rect2(0, 0, r.size.x, 2), Color("#e07a3a"))
	c.draw_circle(Vector2(26, 26), 21.0, Color(1, 0.5, 0.2, 0.08 + 0.05 * sin(t * 2.5)))
	var mapw := 76.0
	var tw := r.size.x - 52.0 - mapw - 8.0
	c.draw_string(font, Vector2(52, 13), "MAIN QUEST · stop the flare wave", HORIZONTAL_ALIGNMENT_LEFT, tw, 8, Color("#ffb070"))
	var n: int = st.clues.size()
	for k in 9:
		var p := Vector2(56 + k * 13, 24)
		var lit := k < n
		c.draw_circle(p, 4.0, Color("#3a2a20"))
		if lit:
			c.draw_circle(p, 5.5, Color(1, 0.7, 0.3, 0.25 + 0.15 * sin(t * 3.0 + k)))
			c.draw_circle(p, 3.2, Color("#ffcf6a"))
		c.draw_arc(p, 4.0, 0, TAU, 12, Color("#e07a3a", 0.8), 1.0)
	c.draw_string(font, Vector2(176, 27), "%d of 9 clues" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	var last := ""
	for cl in st.clues:
		last = st.qdata.get("clue_mail", {}).get(cl, "")
	c.draw_multiline_string(font, Vector2(52, 39), "Lead: " + (last if last != "" else "Scan flaring stars and talk to every race you meet."), HORIZONTAL_ALIGNMENT_LEFT, tw, 6, 4, UI.CREAM)
	_draw_where(c, Rect2(r.size.x - mapw - 4, 4, mapw, r.size.y - 8), "core")

func _progress_text(q: Dictionary) -> String:
	var st = GameState.story
	var parts := []
	for p in st.quest_progress(q):
		var ev: String = p[0]
		var nm: String = EVENT_NAMES.get(ev, ev.replace("mined_", "tonnes mined: ").replace("scan_", "worlds surveyed: ").replace("_", " "))
		parts.append("%s %s / %s" % [nm, _num(minf(p[1], p[2])), _num(p[2])])
	var state: String = st.quests.get(q.get("id", ""), {}).get("state", "")
	return ("✓ DONE  " if state == "done" else "Progress: ") + ";  ".join(parts)

func _num(x: float) -> String:
	return str(int(x)) if absf(x - roundf(x)) < 0.01 else "%.1f" % x

# --- QUESTS -------------------------------------------------------------------------------------

func _quests() -> void:
	var st = GameState.story
	var main := _main_card(Vector2(518, 54))
	main.position = Vector2(60, 54)
	body.add_child(main)
	var sc := ScrollContainer.new()
	sc.position = Vector2(60, 112)
	sc.size = Vector2(522, 170)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	sc.add_child(grid)
	body.add_child(sc)
	var any := false
	for state in ["active", "done"]:
		for id in st.quests:
			if st.quests[id]["state"] != state:
				continue
			var q: Dictionary = st.side_quest(id)
			if q.is_empty():
				continue
			any = true
			grid.add_child(_mission_card(q, Vector2(254, 62)))
	if not any:
		grid.add_child(UI.label("No jobs yet.", UI.PALE, 8))

# --- ARCHIVE -------------------------------------------------------------------------------------

var notebook: Control = null
func _notebook() -> void:
	var n = load("res://src/scenes/SignNotebook.gd").new()
	n.setup("signs")
	n.closed.connect(func():
		n.queue_free()
		_build())
	notebook = n
	add_child(n)

func _archive() -> void:
	var st = GameState.story
	var L = load("res://src/scenes/SurfaceLife.gd")
	var back := Control.new()
	back.position = SCR.position + Vector2(4, 4)
	back.size = SCR.size - Vector2(8, 8)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.draw.connect(func(): back.draw_rect(Rect2(Vector2.ZERO, back.size), Color(GLOW, 0.03)))
	body.add_child(back)
	_animated.append(back)
	var sc := ScrollContainer.new()
	sc.position = SCR.position + Vector2(8, 6)
	sc.size = SCR.size - Vector2(14, 12)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	sc.add_child(list)
	body.add_child(sc)
	var sb: Dictionary = st.signs
	list.add_child(UI.label("FOREBEAR SIGNS (%d of 14 known, %d of 8 tablets read)" % [sb["known"].size(), sb["tablets"].values().count("full")], UI.GOLD, 9))
	list.add_child(UI.row([UI.label("   The notebook: carvings, guesses and tablets from the ruins.", UI.CREAM, 8), UI.button("Open", _notebook, 60)]))
	list.add_child(UI.label("HISTORY SCENES (%d)" % st.history_seen.size(), UI.GOLD, 9))
	var h: Dictionary = L.data().get("history", {})
	for id in st.history_seen:
		list.add_child(UI.row([UI.label("   " + String(h.get(id, {}).get("title", id)), UI.CREAM, 8), UI.button("Watch", func(): GameState.show_history(id), 60)]))
	list.add_child(UI.label("ARTEFACTS (%d of %d)" % [st.artefacts.size(), L.data()["artefacts"].size()], UI.GOLD, 9))
	for a in st.artefacts:
		var info: Dictionary = L.artefact_info(a)
		var lb := UI.label("   %s — %s" % [info.get("name", a), info.get("text", "")], UI.CREAM, 8)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.custom_minimum_size = Vector2(500, 0)
		list.add_child(lb)
	list.add_child(UI.label("BESTIARY (%d of %d)" % [st.bestiary.size(), L.data()["fauna"].size()], UI.GOLD, 9))
	for f in L.data()["fauna"]:
		var known: bool = f["id"] in st.bestiary
		var lb2 := UI.label(("   %s (%s, food-chain level %d): %s" % [f["name"], f["diet"], int(f["trophic"]), f["fact"]]) if known else "   ? not yet found", UI.CREAM if known else UI.PALE, 8)
		lb2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb2.custom_minimum_size = Vector2(500, 0)
		list.add_child(lb2)

# --- recorded clip: -- --commsdemo --------------------------------------------------------------------

var _demo_step := -1

func _seed_demo() -> void:
	_demo_seeded = true
	var st = GameState.story
	st.day = maxf(st.day, 3.0)           # the clip shows the Union Archive's history message
	st.comms_tick(GameState.ship)
	st.note("mined_sulfur", 3.5)
	st.note("quake", 2.0)
	st.note("scan_ice_shell", 1.0)
	st.send_mail("clue_flare_curves", "Earth Science Council", "Clue: the flares repeat", String(st.qdata.get("clue_mail", {}).get("flare_curves", "")))

func _seed_colonies() -> void:
	# --colonydemo: two colonies already growing, a kit aboard, and the ship in orbit of surveyed Mars
	var s = GameState.ship
	var st = GameState.story
	st.day = 120.0
	for d in [["moon", 10.0], ["europa", 60.0]]:
		var b: Dictionary = GameState.galaxy.body(d[0])
		st.colonies.append(Col.found(b, String(Col.suitability(b, true)["kind"]), d[1], "sol"))
	s.colony_kits = 1
	s.survey["mars"] = {"scan": true, "land": true}
	s.location = "mars"
	page = "colonies"

func _demo() -> void:
	if "--colonydemo" in OS.get_cmdline_user_args():
		if _demo_step < 0:
			_demo_step = 0
			_seed_colonies()
			_build()
		elif _demo_step == 0 and t > 4.0:
			_demo_step = 1
			for c in body.get_children():
				if c is Button and String(c.text).begins_with("Found a colony"):
					c.pressed.emit()
		return
	var steps := [0.3, 2.8, 5.3, 8.0, 11.5, 14.0]
	var n := 0
	for s in steps:
		if t >= s:
			n += 1
	if n - 1 <= _demo_step:
		return
	_demo_step = n - 1
	match _demo_step:
		0: page = "inbox"; sel = 0; _build()
		1: sel = 1; _build()
		2: sel = 3; _build()
		3: page = "quests"; _build()
		4: page = "archive"; _build()
		5: page = "inbox"; sel = 2; _build()

# --- COLONIES (plan §6): found one where you are, watch them grow, collect what they make --------------

func _here_body() -> Dictionary:
	var s = GameState.ship
	if String(s.location) == "" or GameState.galaxy == null:
		return {}
	return GameState.galaxy.body(String(s.location))

func _colony_of(id: String) -> Dictionary:
	for c in GameState.story.colonies:
		if String(c["id"]) == id:
			return c
	return {}

func _star_of(b: Dictionary) -> String:
	return String(b.get("star", "sol"))

func _colonies() -> void:
	var s = GameState.ship
	var st = GameState.story
	# the founding panel: this world, can a colony go here?
	var top := Control.new()
	top.position = SCR.position + Vector2(4, 4)
	top.size = Vector2(SCR.size.x - 8, 62)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := _here_body()
	var su: Dictionary = Col.suitability(b, bool(s.survey.get(String(b.get("id", "")), {}).get("land", false))) if not b.is_empty() else {}
	top.draw.connect(_draw_found.bind(top, b, su))
	body.add_child(top)
	_animated.append(top)
	if not b.is_empty() and String(b.get("id", "")) != "earth":
		_globe(top, b, Rect2(8, 8, 46, 46))
	var already := not _colony_of(String(b.get("id", ""))).is_empty()
	var fb := UI.button("Found a colony here (1 kit)", func():
		var kind: String = su["kind"]
		st.colonies.append(Col.found(b, kind, st.day, _star_of(b)))
		s.colony_kits -= 1
		st.note("colony")
		st.send_mail("colony_" + String(b["id"]), "Colony Office", "Colony founded: " + String(b["name"]),
			"%d settlers have landed on %s. Their %s will grow each day; come back to collect what it makes. Every colony widens Sol's sphere of influence." % [int(Col.SETTLERS), b["name"], String(Col.KIND[kind]["name"]).to_lower()])
		GameState.say("Colony founded on %s." % b["name"])
		GameState.notify()
		_build(), 150)
	fb.add_theme_font_size_override("font_size", 8)
	fb.position = top.position + Vector2(top.size.x - 156, 40)
	fb.disabled = su.is_empty() or not bool(su.get("ok", false)) or s.colony_kits <= 0 or already
	if already:
		fb.text = "A colony is already here"
	body.add_child(fb)
	# one card per colony
	var sc := ScrollContainer.new()
	sc.position = SCR.position + Vector2(4, 70)
	sc.size = Vector2(SCR.size.x - 8, SCR.size.y - 74)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	sc.add_child(list)
	body.add_child(sc)
	if st.colonies.is_empty():
		var l := UI.label("No colonies yet. Build a colony kit at the Spaceport workshop, land on a world and survey it, then found one here.", UI.PALE, 8)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(500, 0)
		list.add_child(l)
		var both := HBoxContainer.new()                  # what the two kinds of colony look like
		both.add_theme_constant_override("separation", 6)
		for kind in ["dome", "open"]:
			var tr := TextureRect.new()
			tr.texture = _colony_art(kind)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.custom_minimum_size = Vector2(240, 130)
			tr.tooltip_text = "A domed colony" if kind == "dome" else "An open-air colony"
			both.add_child(tr)
		list.add_child(both)
	for i in range(st.colonies.size() - 1, -1, -1):     # newest first
		list.add_child(_colony_card(st.colonies[i]))

func _colony_art(kind: String) -> Texture2D:
	return _tex_once("res://assets/colonies/%s.jpg" % ("open" if kind == "open" else "dome"))

func _draw_found(c: Control, b: Dictionary, su: Dictionary) -> void:
	var font := _font()
	var s = GameState.ship
	var st = GameState.story
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(GLOW, 0.05))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(GLOW, 0.25), false, 1.0)
	var x := 62.0
	c.draw_string(font, Vector2(0, 12), "Colony kits: %d  ·  Sol's influence: %s" % [s.colony_kits, str(Col.influence_value(st.colonies, st.day))], HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 8, 7, UI.GOLD)
	if b.is_empty() or String(b.get("id", "")) == "earth":
		c.draw_string(font, Vector2(10, 16), "FOUND A COLONY", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, GLOW)
		c.draw_multiline_string(font, Vector2(10, 30), "Fly to a world, land and survey it, then open this tab in orbit. Open-air colonies need air, warmth and gravity that suit people; anywhere else with solid ground and a bearable temperature can take a domed colony.", HORIZONTAL_ALIGNMENT_LEFT, c.size.x - 170, 7, 3, UI.CREAM)
		return
	c.draw_string(font, Vector2(x, 16), "HERE: %s" % String(b.get("name", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, GLOW)
	var y := 28.0
	for line in su.get("why", []):
		c.draw_string(font, Vector2(x, y), String(line), HORIZONTAL_ALIGNMENT_LEFT, c.size.x - x - 162, 6, UI.CREAM if su.get("ok", false) else UI.PALE)
		y += 9.0

func _colony_card(c: Dictionary) -> Control:
	var card := Control.new()
	card.custom_minimum_size = Vector2(SCR.size.x - 22, 84)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.draw.connect(_draw_colony.bind(card, c))
	_animated.append(card)
	var b: Dictionary = GameState.galaxy.body(String(c["id"])) if GameState.galaxy != null else {}
	_globe(card, b, Rect2(8, 10, 44, 44))
	var s = GameState.ship
	var here := String(s.location) == String(c["id"]) or (String(c["star"]) != "sol" and String(s.star) == String(c["star"]))
	var cb := UI.button("Collect", func():
		var st = GameState.story
		var got := 0.0
		var what: String = Col.daily(c, st.day)["what"]
		var room: float = (s.fuel_cap_t() - s.fuel_t) if what == "FUEL" else (s.cargo_cap_t() - s.cargo_mass_t())
		got = Col.collect(c, st.day, room)
		if what == "FUEL":
			s.fuel_t += got
		elif got > 0.0:
			s.add_cargo(what, got, 0.8)
		GameState.say("Collected %.1f t of %s from %s." % [got, "fuel" if what == "FUEL" else String(s.mineral_table.get(what, {}).get("name", what)).to_lower(), c["name"]] if got > 0.0 else "Nothing to collect yet, or no room aboard.")
		GameState.notify()
		_build(), 58)
	cb.add_theme_font_size_override("font_size", 8)
	cb.position = Vector2(card.custom_minimum_size.x - 64, 58)
	cb.disabled = not here
	cb.tooltip_text = "" if here else "Fly to %s to collect." % c["name"]
	card.add_child(cb)
	return card

func _draw_colony(card: Control, c: Dictionary) -> void:
	var font := _font()
	var st = GameState.story
	var day: float = st.day
	var r := Rect2(Vector2.ZERO, card.size)
	# the place itself, dimmed, behind the figures
	var art := _colony_art(String(c["kind"]))
	card.draw_rect(r, Color("#0e2028"))
	card.draw_texture_rect_region(art, r, Rect2(0, art.get_height() * 0.5, art.get_width(), art.get_width() * r.size.y / r.size.x), Color(0.5, 0.53, 0.58))
	card.draw_rect(Rect2(60, 0, r.size.x - 60, r.size.y), Color(0.03, 0.08, 0.1, 0.55))
	card.draw_rect(r, BRASS, false, 1.0)
	card.draw_circle(Vector2(30, 32), 25.0, Color(OK, 0.08 + 0.04 * sin(t * 2.0)))
	var p: float = Col.population(c, day)
	var k := float(c["k"])
	var rate := float(c["r"])
	card.draw_string(font, Vector2(0, 66), String(Col.KIND[String(c["kind"])]["name"]).replace(" colony", ""), HORIZONTAL_ALIGNMENT_CENTER, 60, 6, GLOW)
	card.draw_string(font, Vector2(0, 76), "day %d" % int(float(c["day0"])), HORIZONTAL_ALIGNMENT_CENTER, 60, 6, UI.PALE)
	# name, people, and a bar to the limit K
	var x := 62.0
	card.draw_string(font, Vector2(x, 13), String(c["name"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.GOLD)
	card.draw_string(font, Vector2(x, 26), "%s people" % _thousands(p), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.CREAM)
	var bar := Rect2(x + 90, 19, 120, 6)
	card.draw_rect(bar, Color("#061016"))
	card.draw_rect(Rect2(bar.position, Vector2(bar.size.x * p / k, bar.size.y)), OK)
	card.draw_string(font, Vector2(bar.end.x + 4, 26), "of K = %s" % _thousands(k), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	# the growth sum, by tier
	var diff := String(st.difficulty)
	var g: float = Col.growth_per_day(c, day)
	var line := ""
	if diff == "support":
		line = "Grows %d%% a day while small: doubles about every %d days (70 ÷ %d)." % [int(rate * 100.0), int(Col.doubling_days(c)), int(rate * 100.0)]
	elif diff == "stretch":
		line = "P(t) = K ÷ (1 + (K − P₀)/P₀ · e^(−rt)) = %s ÷ (1 + %s · e^(−%s × %d)) = %s" % [_thousands(k), _thousands((k - Col.SETTLERS) / Col.SETTLERS), str(rate), int(day - float(c["day0"])), _thousands(p)]
	else:
		line = "Growth ΔP = r·P·(1 − P/K) = %s × %s × (1 − %s/%s) = +%.1f people a day" % [str(rate), _thousands(p), _thousands(p), _thousands(k), g]
	card.draw_string(font, Vector2(x, 38), line, HORIZONTAL_ALIGNMENT_LEFT, card.size.x - x - 100, 6, UI.CREAM)
	# supply and demand
	var d: Dictionary = Col.daily(c, day)
	var stock: float = Col.stock(c, day)
	var sup := ""
	if String(d["what"]) == "FUEL":
		sup = "Fuel: makes %.2f t a day − uses %.2f t = %.2f t spare a day  ·  waiting: %.1f t (stores hold 30 days)" % [d["made"], d["used"], d["net"], stock]
	else:
		var nm := String(GameState.ship.mineral_table.get(String(d["what"]), {}).get("name", d["what"])).to_lower()
		sup = "Dry world: digs %.2f t of %s a day  ·  waiting: %.1f t" % [d["net"], nm, stock]
	card.draw_string(font, Vector2(x, 50), sup, HORIZONTAL_ALIGNMENT_LEFT, card.size.x - x - 100, 6, OK)
	# distance and influence
	var far := ""
	if String(c["star"]) == "sol":
		far = "In the Sol system: shuttles reach it in days. Influence reaches %.1f ly." % Col.influence_ly(c, day)
	else:
		var dist: float = GameState.galaxy.chart.dist_ly("sol", String(c["star"])) if GameState.galaxy != null else 0.0
		far = "%.1f ly from Sol: a freighter at 2 ly a day takes %.1f days (t = d ÷ v). Influence reaches %.1f ly." % [dist, Col.freighter_days(dist), Col.influence_ly(c, day)]
	card.draw_string(font, Vector2(x, 62), far, HORIZONTAL_ALIGNMENT_LEFT, card.size.x - x - 100, 6, UI.PALE)
	# a small growth curve: the S shape of logistic growth, with today marked
	var gr := Rect2(card.size.x - 96, 6, 88, 46)
	card.draw_rect(gr, Color("#04080c"))
	card.draw_rect(gr, Color(GLOW, 0.3), false, 1.0)
	var span := maxf(200.0, (day - float(c["day0"])) * 1.4)
	var pts := PackedVector2Array()
	for i in 41:
		var tt := float(c["day0"]) + span * i / 40.0
		pts.append(Vector2(gr.position.x + 3 + (gr.size.x - 6) * i / 40.0, gr.end.y - 3 - (gr.size.y - 10) * Col.population(c, tt) / k))
	card.draw_polyline(pts, Color(OK, 0.8), 1.0, true)
	card.draw_line(Vector2(gr.position.x + 3, gr.position.y + 7), Vector2(gr.end.x - 3, gr.position.y + 7), Color(UI.GOLD, 0.35), 1.0)
	card.draw_string(font, gr.position + Vector2(3, 6), "K", HORIZONTAL_ALIGNMENT_LEFT, -1, 5, UI.GOLD)
	var nx := gr.position.x + 3 + (gr.size.x - 6) * (day - float(c["day0"])) / span
	var ny := gr.end.y - 3 - (gr.size.y - 10) * p / k
	card.draw_circle(Vector2(nx, ny), 2.0 + 0.8 * sin(t * 4.0), UI.DANGER)
	card.draw_string(font, Vector2(gr.position.x, gr.end.y + 8), "people over time", HORIZONTAL_ALIGNMENT_CENTER, gr.size.x, 5, UI.PALE)

func _thousands(x: float) -> String:
	var n := int(round(x))
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
