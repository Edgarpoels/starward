extends PanelContainer
## The ship's comms console: an inbox of messages (main story leads, job
## offers, payments) and a QUESTS page that tracks every job's progress.
## Opened from the COMMS key on the bridge strip, or with C.

const UI = preload("res://src/scenes/ui_kit.gd")

const EVENT_NAMES := {
	"quake": "quakes recorded", "quake5": "quakes of magnitude 5+", "storm_drive": "storms driven through",
	"habitable_found": "habitable worlds found", "minor_star": "uncharted stars surveyed", "worlds_sold": "worlds' data sold",
	"fauna": "creatures catalogued", "artefact": "artefacts found", "land_triton": "landings on Triton",
}

var page := "inbox"
var sel := 0
var body: VBoxContainer

func _ready() -> void:
	position = Vector2(40, 24)
	custom_minimum_size = Vector2(560, 300)
	size = custom_minimum_size
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 3)
	add_child(body)
	visible = false

func open() -> void:
	visible = true
	sel = 0
	_build()

func _build() -> void:
	for c in body.get_children():
		c.queue_free()
	var st = GameState.story
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs.add_child(UI.label("SHIP'S COMMS", UI.GOLD, 12))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(40, 0)
	tabs.add_child(spacer)
	tabs.add_child(_tab("INBOX (%d new)" % st.unread(), "inbox"))
	tabs.add_child(_tab("QUESTS", "quests"))
	tabs.add_child(_tab("ARCHIVE", "archive"))
	tabs.add_child(UI.button("Close", func(): visible = false, 60))
	body.add_child(tabs)
	if page == "inbox":
		_inbox()
	elif page == "quests":
		_quests()
	else:
		_archive()

func _tab(text: String, id: String) -> Button:
	var b := UI.button(text, func(): page = id; sel = 0; _build(), 110)
	if page == id:
		b.add_theme_stylebox_override("normal", UI.key(true))
		b.add_theme_color_override("font_color", UI.INK)
	return b

func _inbox() -> void:
	var st = GameState.story
	if st.mail.is_empty():
		body.add_child(UI.label("No messages yet.", UI.PALE, 9))
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(220, 250)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(list)
	row.add_child(sc)
	sel = clampi(sel, 0, st.mail.size() - 1)
	for i in st.mail.size():
		var m: Dictionary = st.mail[i]
		var mark := "● " if not m["read"] else "   "
		var b := UI.button("%sDay %d · %s" % [mark, int(m["day"]), String(m["subject"])], func(): sel = i; _build(), 214)
		b.add_theme_font_size_override("font_size", 7)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		if i == sel:
			b.add_theme_color_override("font_color", UI.GOLD)
		list.add_child(b)
	var m: Dictionary = st.mail[sel]
	m["read"] = true
	var v := VBoxContainer.new()
	v.add_child(UI.label("From: %s   ·   Day %d" % [m["from"], int(m["day"])], UI.PALE, 8))
	v.add_child(UI.label(String(m["subject"]), UI.GOLD, 10))
	var t := UI.label(String(m["text"]), UI.CREAM, 9)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(310, 0)
	v.add_child(t)
	var qid: String = m.get("quest", "")
	if qid != "":
		var q: Dictionary = st.side_quest(qid)
		v.add_child(UI.label(_progress_text(q), UI.LOGO if st.quests.get(qid, {}).get("state", "") == "done" else UI.PALE, 8))
	row.add_child(v)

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

func _quests() -> void:
	var st = GameState.story
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(540, 250)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	sc.add_child(list)
	body.add_child(sc)
	list.add_child(UI.label("MAIN QUEST — stop the flare wave (%d of 9 clues; Captain's Log at Operations)" % st.clues.size(), UI.GOLD, 9))
	var last := ""
	for c in st.clues:
		last = st.qdata.get("clue_mail", {}).get(c, "")
	var lead := UI.label("Latest lead: " + (last if last != "" else "Scan flaring stars and talk to every race you meet."), UI.CREAM, 8)
	lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lead.custom_minimum_size = Vector2(520, 0)
	list.add_child(lead)
	list.add_child(UI.label("JOBS", UI.GOLD, 9))
	var any := false
	for state in ["active", "done"]:
		for id in st.quests:
			if st.quests[id]["state"] != state:
				continue
			var q: Dictionary = st.side_quest(id)
			if q.is_empty():
				continue
			any = true
			list.add_child(UI.label(("✓ " if state == "done" else "◆ ") + "%s  (%s, %d MU)" % [q["title"], q["from"], int(q["reward"])], UI.LOGO if state == "done" else UI.CREAM, 9))
			if state == "active":
				list.add_child(UI.label("      " + _progress_text(q), UI.PALE, 8))
	if not any:
		list.add_child(UI.label("No jobs yet.", UI.PALE, 8))

func _archive() -> void:
	var st = GameState.story
	var L = load("res://src/scenes/SurfaceLife.gd")
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(540, 250)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	sc.add_child(list)
	body.add_child(sc)
	list.add_child(UI.label("HISTORY SCENES (%d)" % st.history_seen.size(), UI.GOLD, 9))
	var h: Dictionary = L.data().get("history", {})
	for id in st.history_seen:
		list.add_child(UI.row([UI.label("   " + String(h.get(id, {}).get("title", id)), UI.CREAM, 8), UI.button("Watch", func(): GameState.show_history(id), 60)]))
	list.add_child(UI.label("ARTEFACTS (%d of 9)" % st.artefacts.size(), UI.GOLD, 9))
	for a in st.artefacts:
		var info: Dictionary = L.artefact_info(a)
		var lb := UI.label("   %s — %s" % [info.get("name", a), info.get("text", "")], UI.CREAM, 8)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.custom_minimum_size = Vector2(520, 0)
		list.add_child(lb)
	list.add_child(UI.label("BESTIARY (%d of 9)" % st.bestiary.size(), UI.GOLD, 9))
	for f in L.data()["fauna"]:
		var known: bool = f["id"] in st.bestiary
		var lb2 := UI.label(("   %s (%s, food-chain level %d): %s" % [f["name"], f["diet"], int(f["trophic"]), f["fact"]]) if known else "   ? not yet found", UI.CREAM if known else UI.PALE, 8)
		lb2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb2.custom_minimum_size = Vector2(520, 0)
		list.add_child(lb2)
