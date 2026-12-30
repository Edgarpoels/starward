extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## The LAB in the Trade Depot (owner, 24 Dec: "this is our chemistry game"). Three things to do:
##   SPLIT ore from the hold into its elements,
##   JOIN atoms: tap the elements to write a formula; if a real substance has it, you have found it,
##   HEAT it by hand: keep the needle in the green band. The steadier the hand and the better the officer,
##   the better the quality, and quality sets the price.
## The mass sums stand on the screen as you build. Nothing is lost by trying: a wrong formula only gets a hint.

const UI = preload("res://src/scenes/ui_kit.gd")
const LabArt = preload("res://src/render/LabArt.gd")
const MA = preload("res://src/render/MineralArt.gd")
const HOLD_NEED := 3.5         # s in the green band
const BAND := 0.66             # where the band sits on the scale
const MAX_ATOMS := 24
const GREEN := Color("#7ddc8a")
const GLOW := Color("#7fd0ff")

signal changed

var flask := {}                # symbol -> atoms, in the order they were put in
var mode := "mix"              # mix, heat, done
var made := {}                 # the result shown when done
var chem := {}                 # what is being heated
var heat := 0.0                # 0..1 on the scale
var in_band := 0.0             # s
var since := -1.0              # s since the band was first reached
var over := 0.0                # s far too hot
var hint := ""
var t := 0.0
var tiles := {}
var pressing := ""             # the element tile held down: atoms keep coming
var press_t := 0.0
var row: Control
var side: Control              # split list
var book: VBoxContainer
var panel: Control             # the flask's own buttons
var heat_btn: Button
const Reactions = preload("res://src/sim/Reactions.gd")
const ReactArt = preload("res://src/render/ReactArt.gd")
var shelf := "chem"            # the book is open at the substances ("chem") or the reactions ("react")
var react_sel := ""            # the reaction being shown in the middle

func _ready() -> void:
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var els: Array = GameState.ship.craft_data()["elements"]
	for i in els.size():
		var sym := String(els[i]["sym"])
		var c := Control.new()
		c.name = "El_" + sym
		c.position = Vector2(10 + (i % 4) * 61, 62 + (i / 4) * 44)
		c.size = Vector2(58, 41)
		c.draw.connect(_draw_tile.bind(c, els[i]))
		c.add_to_group("pad_click")            # a controller can step onto it
		c.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
				pressing = sym if ev.pressed else ""
				press_t = 0.45
				if ev.pressed:
					add_atom(sym))
		add_child(c)
		tiles[sym] = c
	var clear := UI.button("CLEAR", func(): _reset({}), 58)
	clear.position = Vector2(10 + 3 * 61, 62 + 2 * 44)
	clear.add_theme_font_size_override("font_size", 8)
	add_child(clear)
	panel = Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	side = Control.new()
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(side)
	var sc := ScrollContainer.new()
	sc.position = Vector2(448, 74)
	sc.size = Vector2(184, 252)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var turn := UI.button("REACTIONS", func():
		shelf = "react" if shelf == "chem" else "chem"
		react_sel = ""
		_reset({}), 66)
	turn.name = "Turn"
	turn.add_theme_font_size_override("font_size", 7)
	turn.position = Vector2(564, 57)
	add_child(turn)
	book = VBoxContainer.new()
	book.add_theme_constant_override("separation", 2)
	sc.add_child(book)
	add_child(sc)
	_fill()

func tier() -> String:
	return String(GameState.story.difficulty)

func _reset(f: Dictionary) -> void:
	flask = f.duplicate()
	react_sel = ""
	mode = "mix"
	hint = ""
	chem = {}
	_fill()

func add_atom(sym: String) -> void:
	if mode == "heat":
		return
	if mode == "done":
		flask = {}
		mode = "mix"
	react_sel = ""
	hint = where_from(sym) if GameState.ship.el_have(sym) < 0.0005 else ""
	if int(flask.get(sym, 0)) < MAX_ATOMS and (flask.has(sym) or flask.size() < 4):
		flask[sym] = int(flask.get(sym, 0)) + 1
		Sound.play("click", -8.0)
	_fill_panel()

## an element you have none of: which ores bring it
func where_from(sym: String) -> String:
	var s = GameState.ship
	var ores: Array = []
	var cd: Dictionary = s.craft_data()
	for id in cd["split"]:
		if cd["split"][id]["parts"].has(sym): ores.append(id)
	for id in cd["refine"]:
		var made: String = cd["refine"][id]["to"]
		if (cd["refine"][id].get("also", {}).has(sym) or made == String(s.element(sym).get("material", "-"))) and not id in ores: ores.append(id)
	return "No %s yet. Mine %s: every load you dig also brings up a few elements." % [String(s.element(sym)["name"]).to_lower(), " or ".join(ores.slice(0, 3).map(func(o): return String(s.mineral_table[o]["name"]).to_lower()))]

func _less(sym: String) -> void:
	flask[sym] = int(flask[sym]) - 1
	if int(flask[sym]) <= 0:
		flask.erase(sym)
	hint = ""
	_fill_panel()

## the substance with exactly these atoms, {} if there is none in the book
func match_formula(f: Dictionary) -> Dictionary:
	for c in GameState.ship.craft_data()["chem"]:
		if c["formula"].size() == f.size() and f.keys().all(func(s): return int(c["formula"].get(s, 0)) == int(f[s])):
			return c
	return {}

## what to say about a formula that is not in the book: the elements first, then the numbers
func advice(f: Dictionary) -> String:
	if f.is_empty():
		return "Tap the elements to write a formula."
	var near := {}
	var off := 1 << 20
	for c in GameState.ship.craft_data()["chem"]:
		if c["formula"].size() != f.size() or not f.keys().all(func(s): return c["formula"].has(s)):
			continue
		var d := 0
		for s in f:
			d += absi(int(c["formula"][s]) - int(f[s]))
		if d < off:
			off = d
			near = c
	if not near.is_empty():
		var bits := []
		for s in f:
			var gap := int(f[s]) - int(near["formula"][s])
			if gap != 0:
				bits.append("too %s %s" % ["many" if gap > 0 else "few", s])
		return "The right elements, the wrong numbers: %s." % " and ".join(bits)
	for c in GameState.ship.craft_data()["chem"]:
		if f.size() < c["formula"].size() and f.keys().all(func(s): return c["formula"].has(s)):
			return "These can join, but one more element is missing."
	return "Nothing stable is made of just those. Try another mix."

func mix() -> void:
	chem = match_formula(flask)
	if chem.is_empty():
		hint = advice(flask)
		_fill_panel()
		return
	var s = GameState.ship
	var lack: String = s.chem_short(chem)
	if lack != "":
		hint = "%s! But you need %s of %s and have %s. SPLIT or refine some ore." % [chem["name"] if chem["id"] in s.known else "That is a real one", _kg(s.chem_needs(chem)[lack]), String(s.element(lack)["name"]).to_lower(), _kg(s.el_have(lack))]
		chem = {}
		_fill_panel()
		return
	mode = "heat"
	heat = 0.0
	in_band = 0.0
	since = -1.0
	over = 0.0
	hint = ""
	_fill_panel()

func half_band() -> float:
	return 0.055 + 0.009 * int(GameState.ship.best_maker(String(chem.get("skill", "Science")))["level"]) + (0.03 if tier() == "support" else 0.0)

## one moment of heating: burn = the burner is on
func cook(delta: float, burn: bool) -> void:
	heat = clampf(heat + (0.36 if burn else -0.24) * delta + 0.03 * sin(t * 1.7) * delta, 0.0, 1.0)
	var w := half_band()
	if absf(heat - BAND) <= w:
		in_band += delta
		since = maxf(since, 0.0)
	if since >= 0.0:
		since += delta
	if heat > BAND + w + 0.08:
		over += delta
	if in_band >= HOLD_NEED:
		_finish(hand())

## how well it was held: 1 = never left the green
func hand() -> float:
	return clampf(HOLD_NEED / maxf(since, HOLD_NEED) - over * 0.2, 0.1, 1.0)

## a crew that knows the substance can make it alone: fair, never the best
func auto() -> void:
	_finish(0.35 + 0.04 * int(GameState.ship.best_maker(String(chem["skill"]))["level"]))

func _finish(h: float) -> void:
	var s = GameState.ship
	made = s.make_chem(chem, h)
	if made.is_empty():
		mode = "mix"
		_fill()
		return
	mode = "done"
	Sound.play("zz_reward", -5.0)
	GameState.story.note("crafted")
	if made["first"]:
		GameState.say("DISCOVERY! %s. The Federation pays %s for the notes." % [chem["name"], TelemetryExplain.mu(s.DISCOVERY_MU)])
	changed.emit()
	_fill()

func _process(delta: float) -> void:
	t += delta
	if pressing != "":
		press_t -= delta
		if press_t <= 0.0:
			press_t = 0.11
			add_atom(pressing)
	if mode == "heat":
		cook(delta, heat_btn != null and is_instance_valid(heat_btn) and heat_btn.is_pressed() or Input.is_key_pressed(KEY_SPACE))
	queue_redraw()
	for s in tiles:
		tiles[s].queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER and mode == "mix":
		mix()

static func _kg(tn: float) -> String:
	return "%d kg" % roundi(tn * 1000.0) if tn < 0.9995 else "%.2f t" % tn

# --- buttons ----------------------------------------------------------------------------------------

func _fill() -> void:
	_fill_panel()
	_fill_split()
	_fill_book()

func _small(text: String, cb: Callable, w: float, at: Vector2, into: Control) -> Button:
	var b := UI.button(text, cb, w)
	b.add_theme_font_size_override("font_size", 8)
	b.position = at
	into.add_child(b)
	return b

func _fill_panel() -> void:
	for c in panel.get_children():
		c.queue_free()
	heat_btn = null
	var s = GameState.ship
	if react_sel != "" and mode == "mix":
		return
	match mode:
		"mix":
			var i := 0
			for sym in flask:
				_small("%s −1" % sym, _less.bind(sym), 40, Vector2(262 + i * 44, 176), panel)
				i += 1
			var b := _small("JOIN THEM", mix, 176, Vector2(262, 204), panel)
			b.disabled = flask.is_empty()
		"heat":
			heat_btn = _small("HOLD TO HEAT", func(): pass, 100, Vector2(262, 292), panel)
			heat_btn.custom_minimum_size = Vector2(100, 32)
			if chem["id"] in s.known:
				_small("CREW DOES IT", auto, 72, Vector2(366, 296), panel)
		"done":
			_small("AGAIN", func():
				flask = chem["formula"].duplicate()
				mix(), 84, Vector2(262, 296), panel)
			_small("NEW MIX", func(): _reset({}), 84, Vector2(352, 296), panel)

func _fill_split() -> void:
	for c in side.get_children():
		c.queue_free()
	var s = GameState.ship
	var sc := ScrollContainer.new()
	sc.position = Vector2(12, 214)
	sc.size = Vector2(238, 112)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	sc.add_child(v)
	side.add_child(sc)
	var any := false
	for i in s.cargo.size():
		var p: Dictionary = s.split_preview(s.cargo[i])
		if p.is_empty():
			continue
		any = true
		var lot: Dictionary = s.cargo[i]
		var nm := String(s.mineral_table[lot["id"]]["name"])
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 3)
		var bits := []
		for sym in p["parts"]:
			bits.append("%s %s" % [_kg(p["parts"][sym]), sym])
		var l := UI.label("%.1f t %s\n→ %s" % [float(lot["tonnes"]), nm.to_lower(), " + ".join(bits)], UI.CREAM, 7)
		l.custom_minimum_size = Vector2(154, 0)
		l.clip_text = true
		r.add_child(l)
		var b := UI.button("SPLIT", func():
			var got: Dictionary = s.split_lot(i)
			if not got.is_empty():
				Sound.play("zz_reward", -10.0)
				GameState.say("Split: %s." % " + ".join(bits))
			changed.emit()
			_fill(), 40)
		b.add_theme_font_size_override("font_size", 8)
		r.add_child(b)
		r.add_child(UI.help(func(): TelemetryExplain.show_custom("Splitting %s" % nm.to_lower(), "mass of element = pure ore × its share", [String(p["why"]), "%.2f t pure → %s." % [float(p["pure"]), " + ".join(bits)], "The masses on both sides are the same: atoms are never lost, only parted."])))
		v.add_child(r)
	if not any:
		var l := UI.label("Bring ice, hydrocarbons, basalt or sulfur in the hold: here they come apart into elements. The furnace in the REFINERY sends its leftover oxygen, silicon and sulfur here too.", UI.PALE, 7)
		l.custom_minimum_size = Vector2(222, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)

func _fill_book() -> void:
	for c in book.get_children():
		c.queue_free()
	var s = GameState.ship
	if shelf == "react":
		for key in Reactions.keys():
			var rc := Control.new()
			rc.name = "React_" + String(key).replace(":", "_")
			rc.custom_minimum_size = Vector2(174, 27)
			rc.draw.connect(_draw_react.bind(rc, String(key)))
			rc.add_to_group("pad_click")
			rc.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and mode != "heat":
					flask = {}
					mode = "mix"
					react_sel = String(key)
					_fill_panel())
			book.add_child(rc)
		return
	for ch in s.craft_data()["chem"]:
		var c := Control.new()
		c.name = "Book_" + String(ch["id"])
		c.custom_minimum_size = Vector2(174, 27 if ch["id"] in s.known else 34)
		c.draw.connect(_draw_page.bind(c, ch))
		c.add_to_group("pad_click")            # a controller can step onto it
		c.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and mode != "heat":
				if ch["id"] in s.known:
					_reset(ch["formula"])                 # a known one fills the flask at once
				else:
					hint = String(ch["clue"])
					mode = "mix"
					_fill_panel())
		book.add_child(c)

# --- drawing ------------------------------------------------------------------------------------------

func _draw_tile(c: Control, e: Dictionary) -> void:
	var font := get_theme_default_font()
	var sym := String(e["sym"])
	var have: float = GameState.ship.el_have(sym)
	var r := Rect2(Vector2.ZERO, c.size)
	var col: Color = MA.FAMILY.get(String(e["family"]), Color("#8a9a8a"))
	var lit := have > 0.0005
	c.draw_rect(r, col.darkened(0.55) if lit else Color("#161c1c"))
	c.draw_rect(r, UI.GOLD if pressing == sym else (col if lit else Color(col, 0.35)), false, 1.5)
	c.draw_string(font, Vector2(3, 9), str(int(e["z"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1, 1, 1, 0.8 if lit else 0.35))
	c.draw_string(font, Vector2(0, 9), str(int(e["ar"])), HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 3, 6, Color(1, 1, 1, 0.8 if lit else 0.35))
	c.draw_string(font, Vector2(0, 23), sym, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 15, Color(1, 1, 1, 1.0 if lit else 0.4))
	c.draw_string(font, Vector2(0, 30), String(e["name"]), HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 5, Color(1, 1, 1, 0.8 if lit else 0.35))
	c.draw_string(font, Vector2(0, 38), _kg(have) if lit else "none", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 6, UI.GOLD if lit else Color(UI.PALE, 0.5))

func _draw_page(c: Control, ch: Dictionary) -> void:
	var font := get_theme_default_font()
	var s = GameState.ship
	var have: bool = ch["id"] in s.known
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#1d2a24") if have else Color("#12181a"))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#7a5f24"), false, 1.0)
	if have:
		LabArt.draw(c, Rect2(2, 1, 24, 24), ch["look"], Color(String(ch["colour"])))
		c.draw_string(font, Vector2(30, 11), String(ch["name"]), HORIZONTAL_ALIGNMENT_LEFT, 100, 8, UI.GOLD)
		c.draw_string(font, Vector2(30, 22), LabArt.formula(ch["formula"]), HORIZONTAL_ALIGNMENT_LEFT, 90, 8, UI.CREAM)
		var n := int(s.have_need("chem:" + String(ch["id"])))
		c.draw_string(font, Vector2(110, 11), TelemetryExplain.mu(s.good_price(ch["id"])), HORIZONTAL_ALIGNMENT_RIGHT, 60, 7, UI.PALE)
		c.draw_string(font, Vector2(110, 22), "have %d" % n if n > 0 else "", HORIZONTAL_ALIGNMENT_RIGHT, 60, 7, GREEN)
		return
	c.draw_string(font, Vector2(0, 23), "?", HORIZONTAL_ALIGNMENT_CENTER, 24, 16, Color(UI.GOLD, 0.5))
	var clue := String(ch["clue"])
	if tier() == "support":
		clue = "%s: %s" % [LabArt.formula(ch["formula"]), clue]
	elif tier() == "core":
		clue = "%s: %s" % [" ".join(ch["formula"].keys()), clue]
	c.draw_multiline_string(font, Vector2(24, 9), clue, HORIZONTAL_ALIGNMENT_LEFT, 146, 6, 3, UI.PALE)

func _draw_react(c: Control, key: String) -> void:
	var font := get_theme_default_font()
	var s = GameState.ship
	var seen: bool = key in s.reacts
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#1d2a24") if seen else Color("#12181a"))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), UI.GOLD if react_sel == key else Color("#7a5f24"), false, 1.0)
	var r: Dictionary = Reactions.of(key)
	var nm := String(s.mineral_table.get(key.get_slice(":", 1), {}).get("name", key))
	c.draw_string(font, Vector2(5, 11), nm + ("  ✓" if seen else ""), HORIZONTAL_ALIGNMENT_LEFT, 90, 7, UI.GOLD if seen else UI.PALE)
	c.draw_string(font, Vector2(90, 11), "in the furnace" if key.begins_with("refine") else "in the LAB", HORIZONTAL_ALIGNMENT_RIGHT, 80, 6, UI.PALE)
	c.draw_string(font, Vector2(5, 22), String(r["eq"]), HORIZONTAL_ALIGNMENT_LEFT, 166, 7, UI.CREAM)

## one reaction in the middle panel: its atoms on the move, the count on each side, and what kind it is
func _show_react(font: Font) -> void:
	var r: Dictionary = Reactions.of(react_sel)
	var k := clampf(fmod(t, 5.0) / 3.0 - 0.2, 0.0, 1.0)
	draw_rect(Rect2(262, 74, 176, 92), Color("#07141a"))
	ReactArt.draw(self, font, Rect2(262, 74, 176, 92), r, k, t)
	draw_string(font, Vector2(264, 180), String(r["kind"]), HORIZONTAL_ALIGNMENT_LEFT, 172, 9, UI.GOLD)
	var a: Dictionary = Reactions.atoms(r["left"])
	var y := 194.0
	for sym in a:
		draw_string(font, Vector2(264, y), "%s:  %d before  =  %d after" % [GameState.ship.element(sym).get("name", {"P": "Phosphorus"}.get(sym, sym)), a[sym], Reactions.atoms(r["right"])[sym]], HORIZONTAL_ALIGNMENT_LEFT, 172, 8, GREEN)
		y += 11.0
	draw_multiline_string(font, Vector2(264, y + 6.0), String(r["note"]), HORIZONTAL_ALIGNMENT_LEFT, 172, 8, 6, UI.CREAM)

func _box(r: Rect2, title: String) -> void:
	draw_rect(r, Color("#0b1820"))
	draw_rect(r, Color("#7a5f24"), false, 1.0)
	draw_string(get_theme_default_font(), r.position + Vector2(5, 10), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)

func _draw() -> void:
	var font := get_theme_default_font()
	var s = GameState.ship
	draw_rect(Rect2(6, 58, 248, 138), Color("#101a14"))
	draw_rect(Rect2(6, 58, 248, 138), Color("#7a5f24"), false, 1.0)
	_box(Rect2(6, 200, 248, 128), "TAKE APART: ore in the hold")
	_box(Rect2(258, 58, 184, 270), "WHAT THE ATOMS DO" if react_sel != "" else "JOIN: write a formula" if mode == "mix" else ("HEAT: keep the needle in the green" if mode == "heat" else "DONE"))
	_box(Rect2(446, 58, 188, 270), "SUBSTANCES  %d of %d" % [s.known.size(), s.craft_data()["chem"].size()] if shelf == "chem" else "REACTIONS  %d of %d" % [Reactions.keys().filter(func(x): return x in s.reacts).size(), Reactions.keys().size()])
	if react_sel != "":
		_show_react(font)
		return
	var f: Dictionary = flask if mode == "mix" else chem["formula"]
	var hit := match_formula(f)
	_flask(Vector2(350, 134), f)
	var ft := LabArt.formula(f)
	draw_string(font, Vector2(262, 84), ft if ft != "" else "…", HORIZONTAL_ALIGNMENT_LEFT, 176, 14, UI.CREAM)
	# the mass sum, as it grows
	if not f.is_empty():
		var bits := []
		for sym in f:
			bits.append("%d×%d" % [int(f[sym]), int(s.element(sym)["ar"])])
		draw_string(font, Vector2(262, 95), "mass  %s = %d" % [" + ".join(bits), s.formula_mass(f)], HORIZONTAL_ALIGNMENT_LEFT, 176, 6, GLOW)
	if mode == "mix":
		if not hit.is_empty() and hit["id"] in s.known:
			draw_string(font, Vector2(262, 170), "%s: %s a batch" % [hit["name"], _kg(hit["mass"])], HORIZONTAL_ALIGNMENT_CENTER, 176, 8, GREEN)
		var y := 240.0
		if hint != "":
			draw_multiline_string(font, Vector2(264, y), hint, HORIZONTAL_ALIGNMENT_LEFT, 172, 8, 5, Color("#ffd98a"))
		elif not hit.is_empty() and hit["id"] in s.known:
			var need: Dictionary = s.chem_needs(hit)
			for sym in need:
				var ok: bool = s.el_have(sym) >= float(need[sym]) - 0.00005
				draw_string(font, Vector2(264, y), "%s %s: %d×%d ÷ %d = %d%% → %s" % ["✓" if ok else "✗", sym, int(f[sym]), int(s.element(sym)["ar"]), s.formula_mass(f), roundi(100.0 * float(need[sym]) / float(hit["mass"])), _kg(need[sym])],
					HORIZONTAL_ALIGNMENT_LEFT, 174, 7, GREEN if ok else Color("#e08a7a"))
				y += 11.0
			draw_multiline_string(font, Vector2(264, y + 4.0), String(hit["text"]), HORIZONTAL_ALIGNMENT_LEFT, 172, 7, 4, UI.PALE)
		else:
			draw_multiline_string(font, Vector2(264, y), "Tap an element to add an atom; hold it for many. Clues are in the book. A wrong try costs nothing.", HORIZONTAL_ALIGNMENT_LEFT, 172, 8, 5, UI.PALE)
		return
	var mk: Dictionary = s.best_maker(String(chem["skill"]))
	if mode == "heat":
		var bar := Rect2(264, 222, 172, 14)
		var w := half_band()
		draw_rect(bar, Color("#1b2a4a"))
		draw_rect(Rect2(bar.position + Vector2(bar.size.x * (BAND + w), 0), Vector2(bar.size.x * (1.0 - BAND - w), bar.size.y)), Color("#7a2a1a"))
		draw_rect(Rect2(bar.position + Vector2(bar.size.x * (BAND - w), 0), Vector2(bar.size.x * w * 2.0, bar.size.y)), Color("#3da24b"))
		draw_rect(bar, UI.GOLD, false, 1.0)
		var nx := bar.position.x + bar.size.x * heat
		draw_colored_polygon(PackedVector2Array([Vector2(nx, bar.position.y - 1), Vector2(nx - 4, bar.position.y - 8), Vector2(nx + 4, bar.position.y - 8)]), Color.WHITE)
		draw_line(Vector2(nx, bar.position.y), Vector2(nx, bar.end.y), Color.WHITE, 1.5)
		var now := lerpf(20.0, float(chem["temp"]), heat / BAND) if heat < BAND else float(chem["temp"]) * heat / BAND
		draw_string(font, Vector2(264, 248), "%d °C   (it wants %d °C)" % [roundi(now), int(chem["temp"])], HORIZONTAL_ALIGNMENT_LEFT, 172, 8, UI.CREAM)
		var pr := Rect2(264, 256, 172, 6)
		draw_rect(pr, Color("#0a1010"))
		draw_rect(Rect2(pr.position, Vector2(pr.size.x * clampf(in_band / HOLD_NEED, 0.0, 1.0), pr.size.y)), GREEN)
		draw_string(font, Vector2(264, 274), "steady hand %d%%" % roundi(hand() * 100.0) if since >= 0.0 else "get it into the green, then hold it there", HORIZONTAL_ALIGNMENT_LEFT, 172, 7, GLOW)
		draw_string(font, Vector2(264, 285), "%s · %s %d" % [String(mk["name"]), chem["skill"], int(mk["level"])], HORIZONTAL_ALIGNMENT_LEFT, 172, 7, UI.PALE)
		return
	# done: the quality and who made it
	var q := int(made["q"])
	draw_string(font, Vector2(262, 196), String(chem["name"]), HORIZONTAL_ALIGNMENT_CENTER, 176, 10, UI.GOLD)
	draw_string(font, Vector2(262, 212), String(s.QUALITY[q]).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 176, 12, quality_col(q))
	var bar2 := Rect2(272, 218, 156, 6)
	draw_rect(bar2, Color("#0a1010"))
	draw_rect(Rect2(bar2.position, Vector2(bar2.size.x * float(made["score"]) / 100.0, 6)), quality_col(q))
	for k in range(1, 5):
		draw_line(bar2.position + Vector2(bar2.size.x * float(s.QUALITY_AT[k]) / 100.0, -2), bar2.position + Vector2(bar2.size.x * float(s.QUALITY_AT[k]) / 100.0, 8), Color.WHITE, 1.0)
	var worth := "in the workshop's drums" if chem.has("material") else "worth %s (price × %s)" % [TelemetryExplain.mu(s.good_price(chem["id"], q)), str(s.QUALITY_X[q])]
	draw_string(font, Vector2(262, 238), worth, HORIZONTAL_ALIGNMENT_CENTER, 176, 8, UI.CREAM)
	draw_string(font, Vector2(262, 250), "%s: +%d %s XP%s" % [made["maker"], int(made["xp"]), made["skill"], "  LEVEL UP!" if made["better"] else ""], HORIZONTAL_ALIGNMENT_CENTER, 176, 7, GREEN)
	var why := ""
	if q < 4 and float(made["score"]) >= float(made["cap"]) - 0.5:
		why = "That is the best %s can do at %s %d. More experience, better work." % [String(made["maker"]).split(" ")[0], made["skill"], int(made["level"])]
	elif q < 4:
		why = "A steadier hand would make it better."
	draw_multiline_string(font, Vector2(264, 264), why if why != "" else String(chem["text"]), HORIZONTAL_ALIGNMENT_CENTER, 172, 7, 3, UI.PALE)

static func quality_col(q: int) -> Color:
	return [Color("#b0a090"), Color("#cfe8d5"), Color("#7fd0ff"), Color("#c79bff"), Color("#ffd24a")][q]

## a round flask: a ball for every atom, joined up, and the flame under it
func _flask(c: Vector2, f: Dictionary) -> void:
	var glass := Color(0.7, 0.88, 0.95, 0.35)
	draw_rect(Rect2(c + Vector2(-7, -32), Vector2(14, 16)), glass)
	draw_circle(c, 27.0, Color(0.1, 0.18, 0.22, 0.9))
	var liquid := Color(0.3, 0.5, 0.6, 0.5)
	if mode != "mix":
		liquid = Color(String(chem["colour"]), 0.55)
	if not f.is_empty():
		draw_circle(c + Vector2(0, 3), 23.0, liquid)
	draw_arc(c, 27.0, 0, TAU, 40, Color(0.8, 0.95, 1.0, 0.8), 1.5, true)
	draw_arc(c, 23.0, PI * 1.05, PI * 1.35, 10, Color(1, 1, 1, 0.7), 2.0, true)
	if mode == "done":
		LabArt.draw(self, Rect2(c - Vector2(20, 20), Vector2(40, 40)), chem["look"], Color(String(chem["colour"])))
		return
	var balls := []
	for sym in f:
		for k in int(f[sym]):
			balls.append(sym)
	var spin := t * (0.3 if mode == "mix" else 0.6 + heat * 4.0)
	var pts := []
	for i in balls.size():
		var rad := 20.0 * sqrt((i + 0.5) / maxf(6.0, balls.size()))
		pts.append(c + Vector2.from_angle(i * 2.39996 + spin) * rad)
	for i in range(1, pts.size()):
		draw_line(pts[i - 1], pts[i], Color(1, 1, 1, 0.25), 1.0)
	for i in pts.size():
		var e: Dictionary = GameState.ship.element(balls[i])
		var br := (3.2 if String(balls[i]) == "H" else 5.0) * (1.0 if balls.size() < 14 else 0.8)
		draw_circle(pts[i], br + 0.8, Color(0, 0, 0, 0.6))
		draw_circle(pts[i], br, Color(String(e["colour"])))
		if br > 3.5:
			draw_string(get_theme_default_font(), pts[i] + Vector2(-6, 2.5), String(balls[i]), HORIZONTAL_ALIGNMENT_CENTER, 12, 6, Color(0, 0, 0, 0.85))
	if mode == "heat" and (heat_btn != null and is_instance_valid(heat_btn) and heat_btn.is_pressed() or Input.is_key_pressed(KEY_SPACE)):
		for k in 5:
			var x := -12.0 + k * 6.0
			var h := 10.0 + 5.0 * sin(t * 18.0 + k * 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(x - 3, 42), c + Vector2(x + 3, 42), c + Vector2(x, 42 - h)]), Color(1.0, 0.6, 0.2, 0.85))
			draw_colored_polygon(PackedVector2Array([c + Vector2(x - 1.5, 42), c + Vector2(x + 1.5, 42), c + Vector2(x, 42 - h * 0.5)]), Color(0.6, 0.85, 1.0, 0.9))
