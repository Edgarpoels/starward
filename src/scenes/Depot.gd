extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## The Trade Depot at the Earth Spaceport: the hold (a card for every mined resource with its
## element, samples, where it was mined, uses, density and price), the refinery (ore hopper →
## furnace → ingots, with the sums shown as it runs) and the workshop (stores on shelves, parts
## built on the bench) and the market (sell ore, refined metal and things you made, with what each
## step of work adds). Opened from the TRADE DEPOT door in StarportDeck; emits `closed`.
## Every number on screen comes from the ship: nothing here is a quiz.

signal closed

const UI = preload("res://src/scenes/ui_kit.gd")
const MA = preload("res://src/render/MineralArt.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")
const Data = preload("res://src/sim/Data.gd")
const Reactions = preload("res://src/sim/Reactions.gd")
const ReactArt = preload("res://src/render/ReactArt.gd")
const LabArt = preload("res://src/render/LabArt.gd")
const ChemLab = preload("res://src/scenes/ChemLab.gd")

const W := 640.0
const H := 334.0
const OLIVE := Color("#34402a")
const OLIVE_D := Color("#20291b")
const OLIVE_L := Color("#4b5a3a")
const BRASS := Color("#c9a24a")
const BRASS_D := Color("#7a5f24")
const SCREEN := Color("#0b1820")
const SCREEN_L := Color("#12303d")
const GLOW := Color("#7fd0ff")
const OK := Color("#7ddc8a")
const SHELF_ORDER := ["iron", "steel", "titanium", "magnesium", "neodymium", "sulfuric_acid", "glass", "optics", "catalyst"]
const REFINE_TIME := 4.2
const BUILD_TIME := 3.0

var tab := "hold"
var sel := 0
var bench_sel := 0
var t := 0.0
var ui: Control
var globe: Sprite2D = null
var refine_fx := {}
var xp_fx := {}         # a "+N XP Crafting" that rises from where it was earned
var build_fx := {}
var _sol := {}

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for b in Data.load_json("res://src/data/sol_bodies.json"):
		_sol[b["id"]] = b
	for arg in OS.get_cmdline_user_args():       # recordings and checks: open on a tab (--depottab=refinery|workshop)
		if arg.begins_with("--depottab="):
			tab = arg.substr(11)
	_build()

func _process(delta: float) -> void:
	t += delta
	if "--depotdemo" in OS.get_cmdline_user_args():
		_demo()
	var busy := (not refine_fx.is_empty() and t - float(refine_fx["t0"]) < REFINE_TIME) or (not build_fx.is_empty() and t - float(build_fx["t0"]) < BUILD_TIME)
	if _was_busy and not busy:
		_build()
	_was_busy = busy
	queue_redraw()
	if ui:
		for c in _animated:
			if is_instance_valid(c):
				c.queue_redraw()

# --- building the buttons for a tab ---------------------------------------------------

var _animated: Array = []
var _was_busy := false

func _build() -> void:
	if ui:
		ui.queue_free()
	if globe:
		globe.queue_free()
		globe = null
	_animated.clear()
	ui = Control.new()
	ui.size = Vector2(W, H)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	var s = GameState.ship
	# header: tabs and the way out
	var x := 130.0
	for tb in [["hold", "HOLD"], ["refinery", "REFINERY"], ["lab", "LAB"], ["workshop", "WORKSHOP"], ["market", "MARKET"]]:
		var id: String = tb[0]
		var b := _btn(tb[1], func(): tab = id; ask = {}; _build(), Vector2(x, 3), 58)
		if tab == id:
			b.add_theme_stylebox_override("normal", UI.key(true))
			b.add_theme_color_override("font_color", UI.INK)
		x += 61.0
	_btn("Back to the deck", func(): closed.emit(), Vector2(436, 3), 100)
	# fuel strip
	_btn("Buy 5 t", func():
		s.buy_fuel(5.0)
		_changed(), Vector2(330, 30), 0)
	_btn("Fill tank", func():
		s.buy_fuel(999.0)
		_changed(), Vector2(386, 30), 0)
	_btn("Refine ice → fuel", func():
		var xp0 := _craft_xp()
		var made: float = s.refine_ice()
		GameState.say(("Refined %.1f t of propellant." % made + _xp_gained(xp0, Vector2(500, 60))) if made > 0.0 else "No ice to refine, or the tank is full.")
		_changed(), Vector2(450, 30), 0)
	var hb := UI.help(func(): TelemetryExplain.show_card("electrolysis", {"water_t": _water_in_hold()}))
	_place(hb, Vector2(560, 30))
	match tab:
		"hold": _build_hold()
		"refinery": _build_refinery()
		"workshop": _build_workshop()
		"market": _build_market()
		"lab":
			var lab := ChemLab.new()
			lab.changed.connect(GameState.notify)
			ui.add_child(lab)

func _btn(text: String, cb: Callable, at: Vector2, w: float) -> Button:
	var b := UI.button(text, cb, w)
	b.add_theme_font_size_override("font_size", 8)
	_place(b, at)
	return b

func _place(c: Control, at: Vector2) -> void:
	c.position = at
	ui.add_child(c)

func _changed() -> void:
	GameState.notify()
	_build()

func _water_in_hold() -> float:
	var w := 0.0
	for lot in GameState.ship.cargo:
		if lot["id"] == "water_ice":
			w += float(lot["tonnes"]) * float(lot["purity"])
	return w

# --- facts about a lot ---------------------------------------------------------------------

static func sub(f: String) -> String:
	var out := ""
	for ch in f:
		out += "₀₁₂₃₄₅₆₇₈₉"[int(ch)] if ch >= "0" and ch <= "9" else ch
	return out

func _md(id: String) -> Dictionary:
	return GameState.ship.mineral_table.get(id, {})

func _to_name(to: String) -> String:
	if to == "FUEL":
		return "propellant"
	return String(GameState.ship.craft_data()["materials"].get(to, to))

func _body_name(id: String) -> String:
	if _sol.has(id):
		return String(_sol[id]["name"])
	var b: Dictionary = GameState.galaxy.body(id) if GameState.galaxy != null else {}
	return String(b.get("name", id.capitalize()))

static func site_text(site) -> String:
	if not site is Array or site.size() < 2:
		return ""
	var lat := (0.5 - float(site[1])) * 180.0
	var lon := (float(site[0]) - 0.5) * 360.0
	return "site %d°%s %d°%s" % [absi(roundi(lat)), "N" if lat >= 0.0 else "S", absi(roundi(lon)), "E" if lon >= 0.0 else "W"]

func _found_on(id: String, but: String) -> Array:
	var out := []
	for bid in _sol:
		if bid != but and _sol[bid].get("minerals", {}).has(id):
			out.append(String(_sol[bid]["name"]).replace("The ", ""))
	return out

func _game_use(id: String) -> String:
	var cd: Dictionary = GameState.ship.craft_data()
	var r: Dictionary = cd["refine"].get(id, {})
	if r.is_empty():
		return "Sold whole: the Depot has no process for it yet."
	if r["to"] == "FUEL":
		return "Refined straight into the fuel tank as propellant."
	var uses := []
	for b in cd["build"] + cd["goods"]:
		if b["needs"].has(r["to"]):
			uses.append(String(b["name"]).get_slice(" (", 0))
	return "Refines to %s for %s." % [_to_name(r["to"]).to_lower(), ", ".join(uses) if not uses.is_empty() else "the stores"]

# --- drawing: frame, header, fuel ------------------------------------------------------------

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(0, 0, W, H), OLIVE_D)
	# riveted olive wall panels
	for i in 8:
		var px := i * 80.0
		draw_rect(Rect2(px + 1, 24, 78, H - 26), OLIVE if i % 2 == 0 else OLIVE.darkened(0.06))
		for yy in [30.0, H - 8.0]:
			draw_circle(Vector2(px + 6, yy), 1.3, BRASS_D)
			draw_circle(Vector2(px + 74, yy), 1.3, BRASS_D)
	# header bar with brass trim
	draw_rect(Rect2(0, 0, W, 24), Color("#1a2216"))
	draw_line(Vector2(0, 24), Vector2(W, 24), BRASS, 1.5)
	draw_line(Vector2(0, 1), Vector2(W, 1), BRASS_D, 1.0)
	draw_string(font, Vector2(10, 16), "TRADE DEPOT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.GOLD)
	draw_string(font, Vector2(98, 16), "· LEO", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(UI.GOLD, 0.6))
	_draw_fuel(font)
	match tab:
		"hold": _draw_hold(font)
		"refinery": _draw_refinery(font)
		"workshop": _draw_workshop(font)
		"market": _draw_market(font)
	_draw_xp_fx(font)

func _draw_fuel(font: Font) -> void:
	var s = GameState.ship
	var r := Rect2(8, 28, 316, 26)
	_panel(r, Color("#152019"))
	draw_string(font, Vector2(14, 44), "FUEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	# a tank on its side, filled to the level
	var tank := Rect2(44, 34, 120, 14)
	var f := clampf(s.fuel_t / maxf(1.0, s.fuel_cap_t()), 0.0, 1.0)
	draw_rect(tank, Color("#0a1014"))
	draw_rect(Rect2(tank.position, Vector2(tank.size.x * f, tank.size.y)), Color("#3f8fd0"))
	draw_rect(Rect2(tank.position, Vector2(tank.size.x * f, 4)), Color("#7fc8ff"))
	for k in range(1, 4):
		draw_line(tank.position + Vector2(tank.size.x * k / 4.0, 0), tank.position + Vector2(tank.size.x * k / 4.0, 3), Color(1, 1, 1, 0.35), 1.0)
	draw_rect(tank, BRASS, false, 1.0)
	draw_string(font, Vector2(170, 40), "%.1f / %d t" % [s.fuel_t, int(s.fuel_cap_t())], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.CREAM)
	draw_string(font, Vector2(170, 50), "%s per t" % TelemetryExplain.mu(s.FUEL_PRICE), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	var need: float = s.fuel_cap_t() - s.fuel_t
	draw_string(font, Vector2(232, 40), "to fill:", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	draw_string(font, Vector2(232, 50), "%.1f t × %d = %s" % [need, int(s.FUEL_PRICE), TelemetryExplain.mu(need * s.FUEL_PRICE)], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD if need > 0.05 else UI.PALE)

func _panel(r: Rect2, bg: Color, lit := false) -> void:
	draw_rect(r.grow(1.5), Color(0, 0, 0, 0.4))
	draw_rect(r, bg)
	draw_rect(r, BRASS if lit else BRASS_D, false, 1.0)
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		draw_rect(Rect2(c - Vector2(2, 2), Vector2(4, 4)), BRASS)

func _screen(r: Rect2) -> void:
	_panel(r, SCREEN)
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, r.size.y * 0.3)), Color(SCREEN_L, 0.35))
	var y := r.position.y + 2.0
	while y < r.end.y:
		draw_line(Vector2(r.position.x + 1, y), Vector2(r.end.x - 1, y), Color(GLOW, 0.025), 1.0)
		y += 3.0

# --- HOLD: cargo chips and the element card ------------------------------------------------------

func _build_hold() -> void:
	var s = GameState.ship
	if s.cargo.is_empty():
		return
	sel = clampi(sel, 0, s.cargo.size() - 1)
	var sc := ScrollContainer.new()
	sc.position = Vector2(8, 60)
	sc.size = Vector2(172, 266)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	sc.add_child(v)
	ui.add_child(sc)
	for i in s.cargo.size():
		var lot: Dictionary = s.cargo[i]
		var c := Control.new()
		c.custom_minimum_size = Vector2(162, 36)
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.draw.connect(_draw_chip.bind(c, i, lot))
		c.add_to_group("pad_click")            # a controller can step onto it
		c.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				sel = i
				_build())
		v.add_child(c)
		_animated.append(c)
	var cur: Dictionary = s.cargo[sel]
	var md := _md(cur["id"])
	_btn("Sell %s" % TelemetryExplain.mu(s.lot_value(cur)), func():
		s.sell_lot(sel)
		sel = maxi(0, sel - 1)
		_changed(), Vector2(196, 304), 92)
	var p: Dictionary = s.refine_preview(cur)
	if not p.is_empty():
		var i0 := sel
		var rv: float = s.refined_value(cur)
		_btn("Refine → %s%s" % [_to_name(p["to"]), " (worth %s)" % TelemetryExplain.mu(rv) if rv > 0.0 else ""], func():
			tab = "refinery"
			_refine(i0), Vector2(294, 304), 0)
	var hb := UI.help(func(): TelemetryExplain.show_card("trade", {"name": md["name"], "tonnes": float(cur["tonnes"]), "purity": float(cur["purity"]), "price": float(md["price"])}))
	_place(hb, Vector2(596, 304))
	# where it was mined: the body, drawn with the planet shader
	var from: String = cur.get("from", "")
	if from != "":
		var b: Dictionary = GameState.galaxy.body(from) if GameState.galaxy != null else {}
		if b.is_empty() and _sol.has(from):
			b = _sol[from]
		if not b.is_empty():
			globe = PlanetShade.sprite(self, PlanetArt.globe(b), PlanetArt.tex_key(b), Vector2(-0.8, -0.55), b)
			globe.show_behind_parent = false
			PlanetShade.place(globe, Rect2(440, 84, 44, 44))

func _draw_chip(c: Control, i: int, lot: Dictionary) -> void:
	var font := get_theme_default_font()
	var md := _md(lot["id"])
	var r := Rect2(Vector2.ZERO, c.size)
	var on := i == sel
	c.draw_rect(r, Color("#1b2618") if not on else Color("#26361f"))
	c.draw_rect(r, BRASS if on else BRASS_D, false, 1.5 if on else 1.0)
	if on:
		c.draw_rect(Rect2(0, 0, 3, r.size.y), UI.GOLD)
	MA.draw_ore(c, Rect2(4, 2, 34, 32), lot["id"], Color(String(md.get("colour", "#888888"))), t)
	c.draw_string(font, Vector2(42, 12), String(md.get("name", lot["id"])), HORIZONTAL_ALIGNMENT_LEFT, 118, 8, UI.GOLD if on else UI.CREAM)
	c.draw_string(font, Vector2(42, 22), "%.1f t · %s" % [float(lot["tonnes"]), sub(String(md.get("formula", "")))], HORIZONTAL_ALIGNMENT_LEFT, 118, 7, UI.PALE)
	var pu := float(lot["purity"])
	c.draw_rect(Rect2(42, 26, 80, 4), Color("#0a1010"))
	c.draw_rect(Rect2(42, 26, 80 * pu, 4), Color("#3da24b").lerp(Color("#e0b23e"), 1.0 - pu))
	c.draw_string(font, Vector2(126, 31), "%d%%" % int(pu * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)

func _draw_hold(font: Font) -> void:
	var s = GameState.ship
	if s.cargo.is_empty():
		_screen(Rect2(8, 60, 624, 266))
		_draw_empty_hold(font)
		return
	_panel(Rect2(6, 58, 176, 270), Color("#141c12"))
	var lot: Dictionary = s.cargo[clampi(sel, 0, s.cargo.size() - 1)]
	var id: String = lot["id"]
	var md := _md(id)
	var oi := MA.ore(id)
	var col := Color(String(md.get("colour", "#888888")))
	var card := Rect2(188, 60, 444, 266)
	_screen(card)
	var tonnes := float(lot["tonnes"])
	var pu := float(lot["purity"])
	var price := float(md.get("price", 0.0))
	draw_string(font, Vector2(196, 74), "%s  ·  %s" % [String(md.get("name", id)).to_upper(), sub(String(md.get("formula", "")))], HORIZONTAL_ALIGNMENT_LEFT, 300, 11, UI.GOLD)
	# periodic tile of the element it is mined for
	if not oi.is_empty():
		MA.tile(self, font, Rect2(196, 82, 50, 58), oi["el"], int(oi["z"]), float(oi["ar"]), oi["el_name"], oi["family"])
		draw_string(font, Vector2(196, 150), "mined for %s" % String(oi["el_name"]).to_lower(), HORIZONTAL_ALIGNMENT_LEFT, 60, 6, UI.PALE)
	# ore sample → refined sample
	var p: Dictionary = s.refine_preview(lot)
	_sample_box(Rect2(254, 82, 66, 58), "ORE SAMPLE")
	MA.draw_ore(self, Rect2(258, 84, 58, 50), id, col, t)
	if not p.is_empty():
		draw_string(font, Vector2(320, 106), "→", HORIZONTAL_ALIGNMENT_CENTER, 24, 12, UI.GOLD)
		draw_string(font, Vector2(318, 118), "×%s" % _pct(float(p["yield"])), HORIZONTAL_ALIGNMENT_CENTER, 28, 6, UI.PALE)
		_sample_box(Rect2(344, 82, 66, 58), _to_name(p["to"]).to_upper())
		MA.draw_product(self, Rect2(348, 86, 58, 48), p["to"], t, 3)
	else:
		draw_string(font, Vector2(318, 110), "sold whole", HORIZONTAL_ALIGNMENT_LEFT, 90, 7, UI.PALE)
	# where it was mined
	var from: String = lot.get("from", "")
	draw_string(font, Vector2(420, 78), "WHERE IT WAS MINED", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, GLOW)
	if from != "":
		draw_circle(Vector2(462, 106), 24, Color(GLOW, 0.06 + 0.03 * sin(t * 2.0)))
		draw_string(font, Vector2(490, 98), _body_name(from), HORIZONTAL_ALIGNMENT_LEFT, 140, 9, UI.CREAM)
		var st := site_text(lot.get("site", null))
		draw_string(font, Vector2(490, 110), st if st != "" else "in orbit / salvage", HORIZONTAL_ALIGNMENT_LEFT, 140, 7, UI.PALE)
		# pin
		draw_circle(Vector2(470, 98), 2.5, UI.DANGER)
		draw_line(Vector2(470, 98), Vector2(470, 104), UI.DANGER, 1.0)
	else:
		draw_string(font, Vector2(420, 100), "Not logged (older cargo or salvage).", HORIZONTAL_ALIGNMENT_LEFT, 210, 7, UI.PALE)
	var others := _found_on(id, from)
	if not others.is_empty():
		draw_string(font, Vector2(420, 140), "Also found on: " + ", ".join(others.slice(0, 4)), HORIZONTAL_ALIGNMENT_LEFT, 210, 7, UI.PALE)
	# three numbers: density, price, grade
	_stat(font, Rect2(196, 158, 140, 34), "DENSITY", "%.2f t/m³" % float(oi.get("density", 0.0)),
		"1 m³ crate = %.1f t (water: 1.0 t)" % float(oi.get("density", 0.0)))
	_stat(font, Rect2(342, 158, 140, 34), "PRICE", "%s per t" % TelemetryExplain.mu(price), "pure ore, at the Depot")
	_stat(font, Rect2(488, 158, 136, 34), "GRADE", "%d%% pure" % int(pu * 100.0), "the rest is rock and dust")
	draw_rect(Rect2(546, 168, 70, 4), Color("#0a1010"))
	draw_rect(Rect2(546, 168, 70 * pu, 4), OK)
	# the sums, shown not tested
	var y := 206.0
	draw_string(font, Vector2(196, y), "Sale value", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, GLOW)
	draw_string(font, Vector2(252, y), "%.1f t × %d%% pure × %s per t = %s" % [tonnes, int(pu * 100.0), TelemetryExplain.mu(price), TelemetryExplain.mu(s.lot_value(lot))], HORIZONTAL_ALIGNMENT_LEFT, 370, 8, UI.CREAM)
	if not p.is_empty():
		draw_string(font, Vector2(196, y + 12), "Refined", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, GLOW)
		draw_string(font, Vector2(252, y + 12), "%.1f t × %d%% = %.2f t pure → × %s = %.2f t %s%s" % [tonnes, int(pu * 100.0), float(p["pure"]), _pct(float(p["yield"])), float(p["t"]), _to_name(p["to"]),
			" = " + TelemetryExplain.mu(s.refined_value(lot)) if s.refined_value(lot) > 0.0 else ""], HORIZONTAL_ALIGNMENT_LEFT, 370, 8, _better_col(s.lot_value(lot), s.refined_value(lot)))
	y += 28.0
	draw_string(font, Vector2(196, y), "IN THE GAME", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
	draw_multiline_string(font, Vector2(252, y), _game_use(id), HORIZONTAL_ALIGNMENT_LEFT, 372, 7, 2, UI.CREAM)
	draw_string(font, Vector2(196, y + 20), "IN REAL LIFE", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
	draw_multiline_string(font, Vector2(252, y + 20), String(oi.get("real", "")), HORIZONTAL_ALIGNMENT_LEFT, 372, 7, 2, UI.CREAM)
	draw_string(font, Vector2(196, y + 40), "DID YOU KNOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
	draw_multiline_string(font, Vector2(252, y + 40), String(oi.get("fact", "")), HORIZONTAL_ALIGNMENT_LEFT, 372, 7, 2, UI.PALE)

func _pct(f: float) -> String:
	return "%d%%" % roundi(f * 100.0) if f <= 1.0 else "%.2f" % f

func _sample_box(r: Rect2, cap: String) -> void:
	draw_rect(r, Color("#08121a"))
	draw_rect(r, Color(GLOW, 0.35), false, 1.0)
	draw_string(get_theme_default_font(), Vector2(r.position.x, r.end.y + 8), cap, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 6, GLOW)

func _stat(font: Font, r: Rect2, head: String, big: String, small: String) -> void:
	draw_rect(r, Color("#0e222c"))
	draw_rect(r, Color(GLOW, 0.25), false, 1.0)
	draw_string(font, r.position + Vector2(5, 9), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, GLOW)
	draw_string(font, r.position + Vector2(5, 21), big, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 9, UI.CREAM)
	draw_string(font, r.position + Vector2(5, 30), small, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 6, UI.PALE)

func _draw_empty_hold(font: Font) -> void:
	# an empty hold: bare racks, each with a ghost of what a nearby world offers
	var hints := [["moon", "water_ice"], ["mars", "iron_oxide"], ["moon", "ilmenite"], ["ceres", "nickel_iron"], ["europa", "water_ice"]]
	for i in 5:
		var x := 60.0 + i * 110.0
		draw_rect(Rect2(x, 150, 80, 50), Color(GLOW, 0.05))
		var id: String = hints[i][1]
		MA.draw_ore(self, Rect2(x + 16, 154, 48, 40), id, Color(String(_md(id).get("colour", "#888888"))), t)
		draw_rect(Rect2(x, 150, 80, 50), Color(SCREEN, 0.6))
		draw_rect(Rect2(x, 150, 80, 50), Color(GLOW, 0.2), false, 1.0)
		draw_line(Vector2(x, 200), Vector2(x + 80, 200), BRASS_D, 2.0)
		draw_string(font, Vector2(x, 211), _body_name(hints[i][0]).replace("The ", ""), HORIZONTAL_ALIGNMENT_CENTER, 80, 7, UI.PALE)
		draw_string(font, Vector2(x, 220), String(_md(id).get("name", id)).to_lower(), HORIZONTAL_ALIGNMENT_CENTER, 80, 6, Color(UI.PALE, 0.6))
	draw_string(font, Vector2(8, 120), "THE HOLD IS EMPTY", HORIZONTAL_ALIGNMENT_CENTER, 624, 12, UI.GOLD)
	draw_string(font, Vector2(8, 248), "Land on the Moon, Mars, Ceres or Europa and use the rover to mine.", HORIZONTAL_ALIGNMENT_CENTER, 624, 9, UI.CREAM)
	draw_string(font, Vector2(8, 264), "Every sample you bring back gets a card here: its element, where you found it and what it is for.", HORIZONTAL_ALIGNMENT_CENTER, 624, 7, UI.PALE)

# --- REFINERY: hopper → furnace → ingots ------------------------------------------------------------

# --- Crafting experience (ShipState tracks: tiers 0 / 150 / 450 XP) --------------------------------

func _craft_xp() -> float:
	return float(GameState.ship.track_xp.get("craft", 0.0))

## after an action: float "+N XP Crafting" up from `at`, and return the words for the toast
func _xp_gained(before: float, at: Vector2) -> String:
	var n := _craft_xp() - before
	if n <= 0.05:
		return ""
	xp_fx = {"t0": t, "n": n, "at": at}
	return " +%d XP Crafting." % roundi(n)

func _draw_xp_fx(font: Font) -> void:
	if xp_fx.is_empty():
		return
	var k := (t - float(xp_fx["t0"])) / 2.2
	if k < 0.0 or k > 1.0:
		return
	var at: Vector2 = xp_fx["at"] - Vector2(0, 26.0 * k)
	var txt := "+%d XP Crafting" % roundi(float(xp_fx["n"]))
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0
	var a := 1.0 - maxf(0.0, k - 0.6) / 0.4
	draw_rect(Rect2(at.x - w * 0.5, at.y - 10, w, 13), Color(0.03, 0.08, 0.04, 0.75 * a))
	draw_rect(Rect2(at.x - w * 0.5, at.y - 10, w, 13), Color(OK, 0.8 * a), false, 1.0)
	draw_string(font, Vector2(at.x - w * 0.5, at.y), txt, HORIZONTAL_ALIGNMENT_CENTER, w, 9, Color(OK, a))

## the Crafting badge: tier name, a bar to the next tier, and the Shipwright's licence
func _xp_badge(font: Font, r: Rect2) -> void:
	var s = GameState.ship
	var tier: int = s.track_tier("craft")
	var xp := _craft_xp()
	var nxt: float = s.xp_to_next("craft")
	draw_rect(r, Color(0.03, 0.06, 0.04, 0.82))
	draw_rect(r, BRASS_D, false, 1.0)
	for k in 3:
		draw_circle(r.position + Vector2(7 + k * 7, 9), 2.5, UI.GOLD if k < tier else Color(1, 1, 1, 0.15))
	draw_string(font, r.position + Vector2(30, 11), "CRAFTING · %s" % s.tier_name("craft"), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 32, 7, UI.GOLD)
	var lo: float = s.TIER_XP[tier - 1]
	var hi: float = s.TIER_XP[tier] if tier < s.TIER_XP.size() else lo
	var f := 1.0 if nxt < 0.0 else clampf((xp - lo) / maxf(1.0, hi - lo), 0.0, 1.0)
	var bar := Rect2(r.position.x + 5, r.position.y + 15, r.size.x - 10, 4)
	draw_rect(bar, Color("#061010"))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), OK)
	var line := "%d XP · %d to %s" % [int(xp), int(ceilf(nxt)), s.TRACKS["craft"]["tiers"][tier]] if nxt >= 0.0 else "%d XP · top tier" % int(xp)
	draw_string(font, r.position + Vector2(5, 27), line, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 6, UI.CREAM)
	var lic: String = ("✓ Shipwright's licence" if "craft" in s.licences else "Licence: " + s.licence_progress("craft"))
	draw_string(font, r.position + Vector2(5, 35), lic, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 5, OK if "craft" in s.licences else UI.PALE)

func _refine(i: int) -> void:
	var s = GameState.ship
	if i < 0 or i >= s.cargo.size():
		_build()
		return
	var lot: Dictionary = s.cargo[i].duplicate()
	var md := _md(lot["id"])
	var xp0 := _craft_xp()
	var r: Dictionary = s.refine_lot(i)
	if r.is_empty():
		GameState.say("Nothing refined (is the fuel tank full?).")
		_build()
		return
	refine_fx = {"t0": t, "id": lot["id"], "tonnes": float(lot["tonnes"]), "purity": float(lot["purity"]), "pure": float(r["pure"]),
		"yield": float(r["yield"]), "out": float(r["t"]), "to": String(r["to"]), "name": String(md.get("name", lot["id"])),
		"formula": String(md.get("formula", "")), "why": String(r["why"]), "colour": String(md.get("colour", "#888888"))}
	GameState.say("Refined into %.2f t of %s.%s" % [float(r["t"]), _to_name(r["to"]), _xp_gained(xp0, Vector2(524, 120))])
	sel = 0
	_changed()

## green when the work adds value, amber when the ore is worth more as it is
func _better_col(raw: float, refined: float) -> Color:
	return UI.CREAM if refined <= 0.0 else (OK if refined >= raw else Color("#e0b070"))

func _build_refinery() -> void:
	var s = GameState.ship
	if not s.materials.is_empty():
		_btn("Sell refined metal →", func(): tab = "market"; _build(), Vector2(536, 104), 90)
	var sc := ScrollContainer.new()
	sc.position = Vector2(8, 260)
	sc.size = Vector2(624, 68)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	sc.add_child(v)
	ui.add_child(sc)
	var any := false
	for i in s.cargo.size():
		var lot: Dictionary = s.cargo[i]
		var p: Dictionary = s.refine_preview(lot)
		if p.is_empty():
			continue
		any = true
		var md := _md(lot["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(470, 22)
		ic.draw.connect(func():
			var f := get_theme_default_font()
			MA.draw_ore(ic, Rect2(0, 0, 24, 22), lot["id"], Color(String(md.get("colour", "#888888"))), t)
			ic.draw_string(f, Vector2(28, 14), "%.1f t %s (%d%% pure)  →  %.2f t %s%s" % [float(lot["tonnes"]), md["name"], int(float(lot["purity"]) * 100.0), float(p["t"]), _to_name(p["to"]),
				"  ·  raw %s, refined %s" % [TelemetryExplain.mu(s.lot_value(lot)), TelemetryExplain.mu(s.refined_value(lot))] if s.refined_value(lot) > 0.0 else ""], HORIZONTAL_ALIGNMENT_LEFT, 440, 8, _better_col(s.lot_value(lot), s.refined_value(lot))))
		row.add_child(ic)
		var b := UI.button("Refine", func(): _refine(i), 60)
		b.add_theme_font_size_override("font_size", 8)
		b.disabled = not refine_fx.is_empty() and t - float(refine_fx["t0"]) < REFINE_TIME
		row.add_child(b)
		row.add_child(UI.help(func(): TelemetryExplain.show_custom("Refining %s" % md["name"], "product = pure ore × mass fraction",
			["Ore: %.1f t at %d%% purity = %.2f t of pure %s (%s)." % [float(lot["tonnes"]), int(float(lot["purity"]) * 100.0), float(p["pure"]), md["name"], md["formula"]],
			p["why"], "%.2f t × %s = %.2f t of %s." % [float(p["pure"]), str(p["yield"]), float(p["t"]), _to_name(p["to"])],
			"Mass is never lost in a reaction: atoms are only rearranged. What is not product leaves as other substances."])))
		v.add_child(row)
	if not any:
		v.add_child(UI.label("No ore to refine. Mine on the rover and bring it here.", UI.PALE, 8))

## painted backdrops (Gemini B3, B4 in assets/depot), loaded once
var _arts := {}

func _art(name: String) -> Texture2D:
	if not _arts.has(name):
		var p := "res://assets/depot/%s.png" % name
		_arts[name] = load(p) if ResourceLoader.exists(p) else null
	return _arts[name]

## an oval, for glows on the painted furnace mouth
func _oval(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)

func _plate(font: Font, r: Rect2, text: String, col: Color = UI.GOLD, fs := 7) -> void:
	draw_rect(r, Color(0.04, 0.06, 0.04, 0.78))
	draw_rect(r, BRASS_D, false, 1.0)
	draw_string(font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + fs * 0.38), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)

## the refinery strip is painted 2048 × 512 and drawn into STAGE; places below are on that painting
const STAGE := Rect2(8, 58, 624, 156)
const BELT1 := [130.0, 300.0, 157.0]     # from the hopper chute into the furnace mouth (x0, x1, y of the top)
const BELT2 := [340.0, 466.0, 156.0]     # from the furnace to the output table
const MOUTH := Vector2(319.5, 154.0)
const CHIMNEY := Vector2(320.0, 86.0)
const TABLE := Rect2(492, 128, 64, 30)

func _draw_refinery(font: Font) -> void:
	var s = GameState.ship
	var strip := _art("refinery_strip")
	if strip:
		draw_rect(STAGE.grow(1.5), Color(0, 0, 0, 0.5))
		draw_texture_rect(strip, STAGE, false)
		draw_rect(STAGE, BRASS_D, false, 1.0)
	else:
		_panel(STAGE, Color("#1a2116"))
	var fx := refine_fx
	var k := -1.0
	if not fx.is_empty():
		k = (t - float(fx["t0"])) / REFINE_TIME
	var running := k >= 0.0 and k < 1.0
	var to: String = fx.get("to", "")
	var ore_col := Color(String(fx.get("colour", "#888888")))
	# the furnace: banked low when idle, roaring while it smelts
	var heat := 0.25
	if running:
		heat = clampf(sin(clampf((k - 0.2) / 0.6, 0.0, 1.0) * PI), 0.0, 1.0) * 0.75 + 0.25
	var flick := 0.08 * sin(t * 23.0) + 0.06 * sin(t * 13.0)
	_oval(MOUTH, 19, 12, Color(0.05, 0.02, 0.0, clampf((0.75 - heat) * 0.8, 0.0, 0.6)))
	_oval(MOUTH, 40.0 * heat, 26.0 * heat, Color(1.0, 0.5, 0.12, 0.10 * heat))
	_oval(MOUTH, 17, 10, Color(1.0, 0.6, 0.2, clampf(heat - 0.3, 0.0, 1.0) * 0.4 + flick))
	_oval(MOUTH + Vector2(0, 2), 9, 5, Color(1.0, 0.92, 0.6, clampf(heat - 0.4, 0.0, 1.0) * 0.6 + flick))
	for j in 4:
		var ph := fmod(t * 0.35 + j * 0.25, 1.0)
		draw_circle(CHIMNEY + Vector2(ph * 26.0, -ph * 24.0), 3.0 + ph * 8.0, Color(0.65, 0.65, 0.65, (0.18 + heat * 0.25) * (1.0 - ph)))
	# belts move only while there is something on them
	_belt_marks(BELT1, running and k < 0.45)
	_belt_marks(BELT2, running and k > 0.55)
	if running and k < 0.45:
		# chunks drop from the chute and ride into the fire
		for j in 6:
			var ph := fmod(k / 0.45 * 1.8 + j / 6.0, 1.0)
			var x := lerpf(BELT1[0] + 14.0, BELT1[1], ph)
			var y: float = BELT1[2] - 5.0
			if ph < 0.08:
				y -= (0.08 - ph) * 120.0
			MA.draw_ore(self, Rect2(x - 7, y - 6, 14, 12), fx["id"], ore_col, t)
	if running and k > 0.55 and to != "":
		for j in 3:
			var ph := fmod((k - 0.55) / 0.45 * 1.4 + j / 3.0, 1.0)
			MA.draw_product(self, Rect2(lerpf(BELT2[0], BELT2[1], ph) - 9, BELT2[2] - 14, 18, 14), to, t, 1)
	# the new batch on the output table
	if to != "":
		var shown := clampf((k - 0.6) / 0.35, 0.0, 1.0) if running else 1.0
		if shown > 0.0:
			_oval(TABLE.get_center(), 36, 18, Color(OK, 0.12 * shown + 0.04 * sin(t * 3.0)))
			MA.draw_product(self, TABLE.grow(4), to, t, maxi(1, roundi(clampf(float(fx["out"]) / 0.5, 1.0, 6.0) * shown)))
	# name plates on the floor and the assay screen hung in the roof
	_plate(font, Rect2(56, 198, 92, 12), "ORE HOPPER")
	_plate(font, Rect2(276, 198, 88, 12), "FURNACE  %d °C" % int(300.0 + heat * 1300.0 + flick * 100.0), Color(1, 0.75 + 0.25 * (1.0 - heat), 0.35))
	_plate(font, Rect2(484, 198, 82, 12), "OUTPUT")
	_xp_badge(font, Rect2(14, 62, 150, 39))
	# what the atoms are doing, over the furnace: the lot in the fire, or the first one waiting
	var rid := String(fx.get("id", ""))
	if rid == "":
		for lot in s.cargo:
			if not s.refine_preview(lot).is_empty():
				rid = String(lot["id"])
				break
	var react: Dictionary = Reactions.of("refine:" + rid)
	if not react.is_empty():
		var rr := Rect2(168, 61, 280, 52)
		_screen(rr)
		ReactArt.draw(self, font, rr, react, clampf((k - 0.2) / 0.6, 0.0, 1.0) if running else clampf(fmod(t, 5.0) / 3.0 - 0.2, 0.0, 1.0), t)
	var ro := Rect2(452, 62, 176, 40)
	_screen(ro)
	draw_string(font, ro.position + Vector2(5, 10), "ASSAY", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, GLOW)
	if not fx.is_empty():
		var a := clampf(k / 0.35, 0.0, 1.0) if running else 1.0
		var b := clampf((k - 0.45) / 0.4, 0.0, 1.0) if running else 1.0
		draw_string(font, ro.position + Vector2(5, 21), "ore %.1f t · grade %d%%" % [float(fx["tonnes"]), int(float(fx["purity"]) * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
		draw_string(font, ro.position + Vector2(5, 33), "pure %.2f t × %s" % [float(fx["pure"]) * a, _pct(float(fx["yield"]))], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
		draw_string(font, ro.position + Vector2(104, 33), "= %.2f t" % (float(fx["out"]) * b), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, OK)
		draw_string(font, ro.position + Vector2(104, 21), _to_name(to), HORIZONTAL_ALIGNMENT_LEFT, 70, 7, OK)
	else:
		draw_string(font, ro.position + Vector2(5, 27), "idle: choose a lot below", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	# the chain written out underneath
	var eq := Rect2(8, 218, 624, 38)
	_screen(eq)
	if not fx.is_empty():
		var l1 := "%.1f t %s × %d%% grade = %.2f t pure %s" % [float(fx["tonnes"]), fx["name"], int(float(fx["purity"]) * 100.0), float(fx["pure"]), sub(String(fx["formula"]))]
		var l2 := "  →  %.2f t × %s = %.2f t %s" % [float(fx["pure"]), _pct(float(fx["yield"])), float(fx["out"]), _to_name(to)]
		var a2 := 1.0 if not running else clampf((k - 0.1) / 0.2, 0.0, 1.0)
		var b2 := 1.0 if not running else clampf((k - 0.55) / 0.2, 0.0, 1.0)
		draw_string(font, Vector2(16, 231), l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(UI.CREAM, a2))
		draw_string(font, Vector2(16 + font.get_string_size(l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x, 231), l2, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(OK, b2))
		draw_string(font, Vector2(16, 241), String(fx["why"]), HORIZONTAL_ALIGNMENT_LEFT, 608, 7, Color(UI.PALE, b2))
		if not react.is_empty():
			draw_string(font, Vector2(16, 251), "%s: %s" % [react["kind"], react["note"]], HORIZONTAL_ALIGNMENT_LEFT, 608, 6, Color(GLOW, b2))
	else:
		draw_string(font, Vector2(16, 233), "Choose a lot below. The hopper feeds the furnace; the ore's metal comes out by its mass fraction.", HORIZONTAL_ALIGNMENT_LEFT, 608, 8, UI.PALE)
		draw_string(font, Vector2(16, 247), "pure ore = ore × grade      product = pure ore × mass fraction", HORIZONTAL_ALIGNMENT_LEFT, 608, 8, GLOW)

## moving tread marks on a painted belt
func _belt_marks(belt: Array, moving: bool) -> void:
	if not moving:
		return
	var off := fmod(t * 40.0, 10.0)
	var x: float = belt[0] + off
	while x < belt[1]:
		draw_line(Vector2(x, belt[2] + 1), Vector2(x + 3, belt[2] + 1), Color(0, 0, 0, 0.45), 1.0)
		x += 10.0

# --- WORKSHOP: shelves of stores and the build bench -------------------------------------------------

## the sum on a market row. Each piece sold brings the price of the next one down a little, so the row
## adds them up one by one: "40 + 36 =" and never "2 × 40 = 76"
func _sale_sum(e: Dictionary) -> String:
	var s = GameState.ship
	var n := int(e["n"])
	if n == 1:
		return "1 × %s" % TelemetryExplain.mu(e["each"])
	var bits := []
	var prev := 0
	for k in n:
		var upto := roundi(s.goods_value(e["gk"], k + 1))
		bits.append(str(upto - prev))
		prev = upto
	return " + ".join(bits) if n <= 4 else "all %d: %s, %s … %s" % [n, bits[0], bits[1], bits[-1]]

## a need laid on the bench: metal, an element's bottle, or something made before
func _draw_need(r: Rect2, key: String) -> void:
	if key.begins_with("el:"):
		LabArt.draw(self, r, "tank", Color(String(GameState.ship.element(key.substr(3))["colour"])), key.substr(3))
	elif key.contains(":"):
		draw_good(self, r, key.get_slice(":", 1))
	else:
		MA.draw_product(self, r, key, t, 2)

func _build_workshop() -> void:
	var s = GameState.ship
	var cd: Dictionary = s.craft_data()
	bench_rows = []
	if not ask.is_empty():
		_build_ask()
		return
	var list := _recipes()
	if not build_fx.is_empty() and list.has(build_fx["r"]) and t - float(build_fx["t0"]) < BUILD_TIME:
		bench_sel = list.find(build_fx["r"])         # stay with the one being made
	bench_sel = clampi(bench_sel, 0, list.size() - 1)
	var sc := ScrollContainer.new()
	sc.position = Vector2(12, 217)
	sc.size = Vector2(346, 108)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	sc.add_child(v)
	ui.add_child(sc)
	_keep_scroll(sc)
	var busy: bool = not build_fx.is_empty() and t - float(build_fx["t0"]) < BUILD_TIME
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 4)
	for kd in [["ship", "SHIP PARTS"], ["guns", "SHIP GUNS"], ["goods", "THINGS TO SELL"]]:
		var kid: String = kd[0]
		var kb := UI.button(kd[1], func(): bench_list = kid; _pick(0); bench_scroll = 0; _build(), 103)
		kb.add_theme_font_size_override("font_size", 8)
		if bench_list == kid:
			kb.add_theme_stylebox_override("normal", UI.key(true))
			kb.add_theme_color_override("font_color", UI.INK)
		kinds.add_child(kb)
	v.add_child(kinds)
	if bench_list == "guns":
		_gun_rows(v)
	for i in list.size():
		var r: Dictionary = list[i]
		if r.has("none"):
			var hint := UI.label(String(r["text"]), UI.CREAM, 8)
			hint.custom_minimum_size = Vector2(320, 0)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(hint)
			continue
		var lock := _lock_of(r)
		var ok: bool = s.can_build(r, GameState.story.artefacts) and lock == ""
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var c := Control.new()
		c.custom_minimum_size = Vector2(266, 26 if lock == "" else 42)
		c.tooltip_text = ("Locked: " + lock) if lock != "" else ""
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.draw.connect(_draw_recipe.bind(c, i, r, ok, lock))
		c.add_to_group("pad_click")            # a controller can step onto it
		c.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_pick(i)
				_build())
		row.add_child(c)
		var most: int = int(s.how_many(r, GameState.story.artefacts)["n"]) if ok else 0
		if i == bench_sel:
			bench_n = clampi(bench_n, 1, maxi(1, most))
		var word := "Make" if r.has("price") else "Build"
		var bb := UI.button((word if i != bench_sel or bench_n == 1 else "%s %d" % [word, bench_n]) if lock == "" else "Locked", func():
			_pick(i)
			_make(r, bench_n), 50)
		bb.add_theme_font_size_override("font_size", 8)
		bb.tooltip_text = c.tooltip_text
		bb.disabled = not ok or busy
		row.add_child(bb)
		v.add_child(row)
		if i == bench_sel and lock == "":
			_amount_rows(v, r, most, busy)

var bench_n := 1                # how many of the chosen thing to make
var bench_scroll := 0           # the list stays where it was when the page is built again
var ask := {}                   # {r, n, safe, lost}: "this would use up what you need for ...": waiting for an answer

func _pick(i: int) -> void:
	if i != bench_sel:
		bench_n = 1
	bench_sel = i

func _keep_scroll(sc: ScrollContainer) -> void:
	var at := bench_scroll
	await get_tree().process_frame
	if is_instance_valid(sc):
		sc.scroll_vertical = at
		sc.get_v_scroll_bar().value_changed.connect(func(x): bench_scroll = int(x))

## under the chosen thing: how many, the sum behind ALL, and what else the material is good for
func _amount_rows(v: VBoxContainer, r: Dictionary, most: int, busy: bool) -> void:
	var s = GameState.ship
	if most > 1:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var l := UI.label("How many: %d" % bench_n, UI.GOLD, 8)
		l.custom_minimum_size = Vector2(72, 0)
		row.add_child(l)
		for step in [["−", -1], ["+", 1], ["ALL (%d)" % most, 999]]:
			var d: int = step[1]
			var b := UI.button(step[0], func(): bench_n = clampi(bench_n + d, 1, most); _build(), 58 if d == 999 else 34)
			b.add_theme_font_size_override("font_size", 8)
			b.disabled = busy or (bench_n <= 1 if d < 0 else bench_n >= most)
			row.add_child(b)
		var sum := UI.label(_all_sum(r), UI.PALE, 7)
		sum.custom_minimum_size = Vector2(110, 0)
		sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(sum)
		v.add_child(row)
	var others: Array = s.other_uses(r)
	if others.is_empty():
		return
	var lost: Array = s.used_up_for(r, bench_n, GameState.story.artefacts) if most > 0 else []
	var rest: Array = others.filter(func(o): return not o in lost)
	var also := "" if rest.is_empty() else "Its materials also make: %s." % _names(rest)
	var u := UI.label(("⚠ Making %s leaves too little for: %s. %s" % ["it" if bench_n == 1 else "these %d" % bench_n, _names(lost), also]) if not lost.is_empty() else also, Color("#ffb060") if not lost.is_empty() else UI.PALE, 7)
	u.custom_minimum_size = Vector2(320, 0)
	u.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(u)

## "10.4 t ÷ 2 t = 5, 0.4 t left": the material that runs out first decides
func _all_sum(r: Dictionary) -> String:
	var s = GameState.ship
	var h: Dictionary = s.how_many(r, GameState.story.artefacts)
	var k := String(h["k"])
	if k == "":
		return ""
	var have: float = s.have_need(k)
	var each := float(r["needs"][k])
	var left := have - each * int(h["n"])
	if k.contains(":") and not k.begins_with("el:"):
		return "%s: %d ÷ %d = %d" % [String(s.good(k.get_slice(":", 1))["name"]), int(have), int(each), int(h["n"])]
	return "%s: %s t ÷ %s t = %d, %s t left" % [_need_name(k), _num(have), _num(each), int(h["n"]), _num(left)]

func _num(x: float) -> String:
	return str(snappedf(maxf(0.0, x), 0.01))

func _need_name(k: String) -> String:
	var s = GameState.ship
	return String(s.element(k.substr(3))["name"]) if k.begins_with("el:") else String(s.craft_data()["materials"].get(k, k))

func _names(list: Array, most := 3) -> String:
	var out := []
	for o in list.slice(0, most):
		out.append(String(o["name"]).get_slice(" (", 0))
	return ", ".join(out) + (" and %d more" % (list.size() - most) if list.size() > most else "")

## the button: asks first when the material is wanted elsewhere. One alone only asks for the ship's sake, a batch for anything
func _make(r: Dictionary, n: int) -> void:
	var s = GameState.ship
	var art: Array = GameState.story.artefacts
	var lost: Array = s.used_up_for(r, n, art)
	if n == 1:
		lost = lost.filter(func(o): return not o.has("price"))
	if lost.is_empty():
		_make_now(r, n)
		return
	var safe := n
	while safe > 0 and not s.used_up_for(r, safe, art).is_empty():
		safe -= 1
	ask = {"r": r, "n": n, "safe": safe, "lost": lost}
	Sound.play("click", -4.0)
	_build()

func _make_now(r: Dictionary, n: int) -> void:
	var s = GameState.ship
	var xp0 := _craft_xp()
	ask = {}
	var got: Dictionary = s.build_many(r, GameState.story.artefacts, n)
	var made := int(got["n"])
	if made > 0:
		var xp := _xp_gained(xp0, Vector2(470, 196))
		if r.has("gun"):
			GameState.say(_gun_said(r, xp))
		elif r.has("price"):
			GameState.say(_made_said(r, xp) if made == 1 else _batch_said(r, got, xp))
		else:
			GameState.say("Built: %s%s. %s%s" % ["" if made == 1 else "%d × " % made, r["name"], r["text"], xp])
		GameState.story.note("crafted")
		build_fx = {"t0": t, "r": r, "n": made}
		bench_n = 1
	elif _lock_of(r) != "":
		GameState.say(_lock_of(r))
	_changed()

func _batch_said(r: Dictionary, got: Dictionary, xp: String) -> String:
	var s = GameState.ship
	var bits := []
	var qs: Array = got["q"].keys()
	qs.sort()
	for q in qs:
		bits.append("%d %s" % [int(got["q"][q]), s.QUALITY[q]])
	return "Made %d × %s: %s, by %s.%s" % [int(got["n"]), r["name"], ", ".join(bits), String(s.last_made["maker"]), xp]

## in place of the list: what would be lost, and three ways to answer
func _build_ask() -> void:
	var r: Dictionary = ask["r"]
	var n := int(ask["n"])
	var safe := int(ask["safe"])
	var v := VBoxContainer.new()
	v.position = Vector2(16, 219)
	v.size = Vector2(338, 104)
	v.add_theme_constant_override("separation", 5)
	ui.add_child(v)
	var left := []
	for k in r["needs"]:
		if not String(k).contains(":"):
			left.append("%s t of %s" % [_num(GameState.ship.have_need(String(k)) - n * float(r["needs"][k])), _need_name(String(k)).to_lower()])
	var words := "%s × %s%s." % [n, String(r["name"]).get_slice(" (", 0), " leaves " + " and ".join(left) if not left.is_empty() else ""]
	for line in [["⚠ You may want to keep some", UI.GOLD, 10], [words, UI.CREAM, 8], ["Then there is too little for: %s." % _names(ask["lost"], 5), Color("#ffb060"), 8]]:
		var l := UI.label(line[0], line[1], line[2])
		l.custom_minimum_size = Vector2(338, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var answers := [["Make %s anyway" % ("it" if n == 1 else "all %d" % n), n]]
	if safe > 0 and safe < n:
		answers.push_front(["Make only %d" % safe, safe])
	answers.append(["Go back", 0])
	for a in answers:
		var k: int = a[1]
		var b := UI.button(a[0], func():
			if k > 0:
				_make_now(r, k)
			else:
				ask = {}
				_build(), 104)
		b.add_theme_font_size_override("font_size", 9)
		row.add_child(b)
	v.add_child(row)

var bench_list := "ship"        # which recipes the bench shows: parts for the ship, or things to sell
func _recipes() -> Array:
	if bench_list == "guns":
		var out: Array = GameState.ship.gun_recipes()
		return out if not out.is_empty() else [{"id": "none", "name": "No blueprint yet", "needs": {}, "gives": "none", "none": true,
			"text": "Board another ship and take her: her guns come home with you, and Earth draws up the blueprint."}]
	if bench_list == "goods":
		# what can be made now comes first
		var s = GameState.ship
		if bench_rows.is_empty():
			var all: Array = s.craft_data()["goods"]
			bench_rows = all.filter(func(g): return s.can_build(g, [])) + all.filter(func(g): return not s.can_build(g, []))
		return bench_rows
	return GameState.ship.craft_data()["build"]
var bench_rows: Array = []     # the goods in the order shown; worked out afresh each time the page is built

## FIRE 1 and FIRE 2 as they are now, and the guns on the rack with a button for each mount
func _gun_rows(v: VBoxContainer) -> void:
	var s = GameState.ship
	var hp: Array = s.hardpoints()
	var now := HBoxContainer.new()
	now.add_theme_constant_override("separation", 4)
	var words := []
	for k in 2:
		words.append("FIRE %d:  %s" % [k + 1, String(s.module_table[hp[k]]["name"]) if hp[k] != "" else "empty"])
	var l := UI.label("\n".join(words), UI.GOLD, 9)
	l.custom_minimum_size = Vector2(262, 0)
	now.add_child(l)
	var sw := UI.button("Swap", func(): s.swap_hardpoints(); _changed(), 54)
	sw.add_theme_font_size_override("font_size", 8)
	sw.disabled = hp.has("")
	now.add_child(sw)
	v.add_child(now)
	for id in s.gun_rack:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var nm := UI.label("On the rack:  %s" % s.module_table[id]["name"], UI.CREAM, 8)
		nm.custom_minimum_size = Vector2(196, 0)
		row.add_child(nm)
		for k in 2:
			var b := UI.button("→ FIRE %d" % (k + 1), func():
				if s.fit_gun(id, k):
					Sound.play("click", 0.0)
					GameState.say("FIRE %d is now the %s." % [k + 1, s.module_table[id]["name"]])
				_changed(), 58)
			b.add_theme_font_size_override("font_size", 8)
			row.add_child(b)
		v.add_child(row)

## how good it came out, who made it and what it is worth
func _made_said(r: Dictionary, xp: String) -> String:
	var s = GameState.ship
	var m: Dictionary = s.last_made
	return "%s: %s, made by %s (%s %d). Worth %s.%s" % [String(s.QUALITY[int(m["q"])]), r["name"], String(m["maker"]), m["skill"], int(m["level"]), TelemetryExplain.mu(s.good_price(r["id"], int(m["q"]))), xp]

func _gun_said(r: Dictionary, xp: String) -> String:
	var at: int = GameState.ship.hardpoints().find(r["id"])
	return "Built: %s. %s%s" % [r["name"], "Fitted as FIRE %d." % (at + 1) if at >= 0 else "It is on the rack: choose FIRE 1 or FIRE 2.", xp]

## why the yard would not let this part be built yet ("" if it may be); repairs and reloads are never locked
func _lock_of(r: Dictionary) -> String:
	var s = GameState.ship
	var g := String(r["gives"])
	return s.lock_reason(g) if s.module_table.has(g) else ""

func _need_text(k: String, amt) -> String:
	if k.begins_with("artefact:"):
		return "the " + String(load("res://src/scenes/SurfaceLife.gd").artefact_info(k.substr(9)).get("name", k))
	if k.begins_with("el:"):
		return "%s t %s" % [str(amt), String(GameState.ship.element(k.substr(3))["name"]).to_lower()]
	if k.contains(":"):
		return "%d %s" % [int(amt), String(GameState.ship.good(k.get_slice(":", 1))["name"]).to_lower()]
	return "%s t %s" % [str(amt), String(GameState.ship.craft_data()["materials"].get(k, k)).to_lower()]

func _draw_recipe(c: Control, i: int, r: Dictionary, ok: bool, lock := "") -> void:
	var font := get_theme_default_font()
	var s = GameState.ship
	var on := i == bench_sel
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#26361f") if on else Color("#1b2618"))
	if lock != "":
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0, 0, 0, 0.35))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), BRASS if on else BRASS_D, false, 1.0)
	var cls: int = int(s.module_table.get(String(r["gives"]), {}).get("class", 0))
	var title := String(r["name"]) + ("  · class %d" % cls if cls > 0 and not r.has("gun") else "")
	var n := bench_n if on and lock == "" else 1
	if r.has("price"):
		title += "  · sells for %s" % TelemetryExplain.mu(s.good_price(String(r["id"]))) if n == 1 else "  · %d sell for %s" % [n, TelemetryExplain.mu(s.goods_value("%s@1" % r["id"], n))]
	c.draw_string(font, Vector2(5, 10), title, HORIZONTAL_ALIGNMENT_LEFT, 258, 8, UI.GOLD if ok else (Color(UI.PALE, 0.6) if lock != "" else UI.CREAM))
	if r.has("price"):
		# who would make it, and how well it should come out
		var mk: Dictionary = s.best_maker(String(r["skill"]))
		var q: int = s.quality_of(s.make_score(int(mk["level"]), s.BENCH_HAND, []))
		c.draw_string(font, Vector2(150, 10), "%s %d: %s" % [r["skill"], int(mk["level"]), s.QUALITY[q]], HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 155, 6, ChemLab.quality_col(q))
	if lock != "":
		c.draw_multiline_string(font, Vector2(5, 31), "Locked: " + lock, HORIZONTAL_ALIGNMENT_LEFT, 258, 5, 2, Color("#e0b070"))
	var x := 5.0
	for k in r["needs"]:
		var have := true
		if String(k).begins_with("artefact:"):
			have = String(k).substr(9) in GameState.story.artefacts
		else:
			have = s.have_need(String(k)) >= n * float(r["needs"][k]) - 0.0001
		var txt := _need_text(String(k), r["needs"][k] if n == 1 else snappedf(n * float(r["needs"][k]), 0.001))
		c.draw_string(font, Vector2(x, 21), ("✓ " if have else "✗ ") + txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, OK if have else Color("#e08a7a"))
		x += font.get_string_size(("✓ " if have else "✗ ") + txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x + 8.0

## the workshop wall is painted 2048 × 1024; the part from y 40 to 913 is drawn into the stage below
const WALL := Rect2(8, 60, 624, 266)
const WALL_SRC := Rect2(0, 40, 2048, 873)
const BOARDS := [102.6, 139.2, 175.8, 211.1]     # shelf boards on the painting (stage y)
const SHELF_X := [32.4, 451.6]
const BENCH_Y := 258.0                            # the bench top
const BENCH_X := [366.0, 616.0]

func _draw_workshop(font: Font) -> void:
	var s = GameState.ship
	var cd: Dictionary = s.craft_data()
	var wall := _art("workshop_wall")
	if wall:
		draw_rect(WALL.grow(1.5), Color(0, 0, 0, 0.5))
		draw_texture_rect_region(wall, WALL, WALL_SRC)
		draw_rect(WALL, BRASS_D, false, 1.0)
	else:
		_panel(WALL, Color("#1d2418"))
	_plate(font, Rect2(32, 64, 236, 13), "STORES  ·  refined materials on the shelves", UI.GOLD, 7)
	_xp_badge(font, Rect2(300, 61, 148, 39))
	# stock on the painted shelves: three bays on each of three shelves
	var bw: float = (SHELF_X[1] - SHELF_X[0]) / 3.0
	for i in SHELF_ORDER.size():
		var m: String = SHELF_ORDER[i]
		var col := i % 3
		var row := i / 3
		var x0: float = SHELF_X[0] + col * bw
		var top: float = BOARDS[row]
		var bottom: float = BOARDS[row + 1]
		var tonnes := float(s.materials.get(m, 0.0))
		var n := clampi(ceili(tonnes / 1.0), 1, 3) if tonnes > 0.0 else 0
		for j in n:
			MA.draw_product(self, Rect2(x0 + 6 + j * 13, bottom - 31, 40, 32), m, t, 2)
		var p := MA.product(m)
		var lab := Rect2(x0 + 58, top + 4, 58, 29)
		draw_rect(lab, Color(0, 0, 0, 0.5 if n > 0 else 0.3))
		draw_string(font, lab.position + Vector2(3, 9), String(cd["materials"].get(m, m)), HORIZONTAL_ALIGNMENT_LEFT, 56, 7, UI.CREAM if n > 0 else Color(UI.PALE, 0.55))
		draw_string(font, lab.position + Vector2(3, 19), "%.2f t" % tonnes, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD if n > 0 else Color(UI.PALE, 0.45))
		if tonnes > 0.0 and not p.is_empty():
			draw_string(font, lab.position + Vector2(3, 27), "= %.2f m³" % (tonnes / float(p["density"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 5, UI.PALE)
		if not p.is_empty():
			MA.tile(self, font, Rect2(x0 + bw - 21, top + 5, 17, 22), p["el"], int(p["z"]), float(p["ar"]), "", MA.family_of(p["el"]))
	# recipes sit on a dark board under the shelves
	draw_rect(Rect2(8, 214, 352, 112), Color(0.03, 0.05, 0.03, 0.72))
	# the bench: the plate on the wall says what is being built
	var list := _recipes()
	var r: Dictionary = list[clampi(bench_sel, 0, list.size() - 1)]
	var fx := build_fx
	var k := 2.0
	if not fx.is_empty() and fx["r"]["id"] == r["id"]:
		k = (t - float(fx["t0"])) / BUILD_TIME
	var plate := Rect2(456, 62, 172, 40)
	draw_rect(plate, Color(0.04, 0.06, 0.04, 0.82))
	draw_rect(plate, BRASS_D, false, 1.0)
	draw_string(font, plate.position + Vector2(5, 10), "BENCH · " + String(r["name"]), HORIZONTAL_ALIGNMENT_LEFT, 164, 7, UI.GOLD)
	var lock_r := _lock_of(r)
	if lock_r != "":
		draw_multiline_string(font, plate.position + Vector2(5, 20), "Locked: " + lock_r, HORIZONTAL_ALIGNMENT_LEFT, 164, 6, 3, Color("#e0b070"))
	else:
		draw_multiline_string(font, plate.position + Vector2(5, 20), String(r["text"]), HORIZONTAL_ALIGNMENT_LEFT, 164, 6, 3, UI.PALE)
	# the parts laid out on the bench top (they drop in during a build)
	var needs: Array = r["needs"].keys()
	# the chemistry: how each material was made (one after the other), and what the bench itself does to the atoms
	var makers: Array = []
	for key in needs:
		var mk: String = Reactions.maker(String(key), cd["refine"])
		if mk != "" and String(Reactions.of(mk).get("eq", "")) != "":
			makers.append([key, mk])
	var chem_r := Rect2(456, 104, 172, 58)
	if not makers.is_empty():
		var mk: Array = makers[int(t / 5.0) % makers.size()]
		_screen(chem_r)
		draw_string(font, chem_r.position + Vector2(5, 8), "HOW THE %s WAS MADE" % String(cd["materials"].get(mk[0], mk[0])).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 162, 6, UI.GOLD)
		ReactArt.draw(self, font, Rect2(chem_r.position + Vector2(0, 8), chem_r.size - Vector2(0, 8)), Reactions.of(mk[1]), clampf(fmod(t, 5.0) / 3.0 - 0.2, 0.0, 1.0), t)
	var note_r := Rect2(366, 282, 262, 40)
	draw_rect(note_r, Color(0.04, 0.06, 0.04, 0.82))
	draw_rect(note_r, BRASS_D, false, 1.0)
	draw_string(font, note_r.position + Vector2(5, 10), "ON THE BENCH", HORIZONTAL_ALIGNMENT_LEFT, 250, 7, UI.GOLD)
	draw_multiline_string(font, note_r.position + Vector2(5, 19), Reactions.bench(r["needs"]), HORIZONTAL_ALIGNMENT_LEFT, 252, 7, 2, UI.CREAM)
	var centre := Vector2(470, BENCH_Y - 12)
	for j in needs.size():
		var key: String = needs[j]
		var home := Vector2(BENCH_X[0] + 18 + j * 46, BENCH_Y - 12)
		var appear := clampf((k - j * 0.15) / 0.2, 0.0, 1.0) if k < 1.0 else 1.0
		var pos := home
		if k < 1.0:
			pos = Vector2(home.x, 150).lerp(home, appear)
			if k > 0.55:
				pos = home.lerp(centre, clampf((k - 0.55) / 0.15, 0.0, 1.0))
		if k < 1.0 and k > 0.7:
			continue
		if key.begins_with("artefact:"):
			draw_circle(pos, 9, Color(0.6, 0.4, 1.0, 0.6 * appear + 0.2))
			draw_circle(pos, 4, Color(1, 1, 1, appear))
		else:
			_draw_need(Rect2(pos - Vector2(18, 16), Vector2(36, 30)), key)
		if k >= 1.0 or k < 0.55:
			var nt := _need_text(key, r["needs"][key])
			var w := font.get_string_size(nt, HORIZONTAL_ALIGNMENT_LEFT, -1, 5).x + 6.0
			draw_rect(Rect2(home.x - w * 0.5, BENCH_Y + 4, w, 8), Color(0, 0, 0, 0.6))
			draw_string(font, Vector2(home.x - w * 0.5, BENCH_Y + 10), nt, HORIZONTAL_ALIGNMENT_CENTER, w, 5, UI.PALE)
	if k < 1.0 and k > 0.55:
		# welding sparks where the parts meet
		for j in 10:
			var a := float(j) * 0.63 + t * 9.0
			var d := fmod(t * 60.0 + j * 7.0, 18.0)
			draw_line(centre + Vector2(cos(a), sin(a)) * d, centre + Vector2(cos(a), sin(a)) * (d + 3.0), Color(1, 0.9, 0.4, 1.0 - d / 18.0), 1.0)
		draw_circle(centre, 5.0 + 2.0 * sin(t * 30.0), Color(0.8, 0.9, 1.0, 0.8))
	if k >= 0.7 and k < 2.0:
		var a := clampf((k - 0.7) / 0.3, 0.0, 1.0)
		if r.has("gun"):
			_draw_part("laser", centre - Vector2(0, 4), a)
		elif r.has("price"):
			draw_circle(centre - Vector2(0, 4), 34.0, Color(1, 0.9, 0.5, 0.12 * a))
			draw_good(self, Rect2(centre - Vector2(26, 26), Vector2(52, 44)), String(r["id"]))
		else:
			_draw_part(String(r["gives"]), centre - Vector2(0, 4), a)
		if k < 1.6:
			_plate(font, Rect2(centre.x - 34, 196, 68, 13), "BUILT ✓" if int(fx.get("n", 1)) == 1 else "%d BUILT ✓" % int(fx["n"]), Color(OK, a), 8)

# --- MARKET: sell ore, refined metal and finished goods ------------------------------------------------

var mk := ""                    # the row looked at: "ore:3", "mat:iron" or "good:beams"

## everything on the shelves and in the hold that somebody would buy
func _stock() -> Array:
	var s = GameState.ship
	var out := []
	var keys: Array = s.goods.keys()
	keys.sort_custom(func(a, b): return s.goods_value(a, int(s.goods[a])) > s.goods_value(b, int(s.goods[b])))
	for key in keys:
		var id: String = s.gid(key)
		var g: Dictionary = s.good(id)
		if g.is_empty():
			continue
		out.append({"key": "good:" + String(key), "gk": key, "q": s.gq(key), "kind": "good", "id": id, "name": g["name"], "n": int(s.goods[key]),
			"each": s.good_price(id, s.gq(key)), "mu": s.goods_value(key, int(s.goods[key]))})
	for sym in s.elements:
		if float(s.elements[sym]) >= 0.005:
			out.append({"key": "el:" + String(sym), "kind": "el", "id": sym, "name": s.element(sym)["name"], "n": float(s.elements[sym]), "each": s.element_price(sym), "mu": float(s.elements[sym]) * s.element_price(sym)})
	for m in SHELF_ORDER:
		var have := float(s.materials.get(m, 0.0))
		if have > 0.0:
			out.append({"key": "mat:" + m, "kind": "mat", "id": m, "name": _to_name(m), "n": have, "each": s.material_price(m), "mu": have * s.material_price(m)})
	for i in s.cargo.size():
		var lot: Dictionary = s.cargo[i]
		out.append({"key": "ore:%d" % i, "kind": "ore", "id": lot["id"], "name": String(_md(lot["id"]).get("name", lot["id"])), "n": float(lot["tonnes"]), "i": i, "lot": lot, "mu": s.lot_value(lot)})
	return out

func _build_market() -> void:
	var s = GameState.ship
	var stock := _stock()
	if stock.is_empty():
		return
	if not stock.any(func(e): return e["key"] == mk):
		mk = stock[0]["key"]
	var sc := ScrollContainer.new()
	sc.position = Vector2(10, 78)
	sc.size = Vector2(372, 246)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	sc.add_child(v)
	ui.add_child(sc)
	for e in stock:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var c := Control.new()
		c.custom_minimum_size = Vector2(238, 30)
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.draw.connect(_draw_stock.bind(c, e))
		c.add_to_group("pad_click")            # a controller can step onto it
		c.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				mk = e["key"]
				_build())
		row.add_child(c)
		_animated.append(c)
		var some: bool = float(e["n"]) > 1.0 and e["kind"] != "ore"
		var one := UI.button("Sell 1" + (" t" if e["kind"] in ["mat", "el"] else ""), func(): _sell(e, 1.0), 50)
		one.add_theme_font_size_override("font_size", 8)
		one.disabled = not some
		one.modulate.a = 1.0 if some else 0.0            # keeps the column straight
		row.add_child(one)
		var all := UI.button("Sell all" if some else "Sell", func(): _sell(e, float(e["n"])), 56)
		all.add_theme_font_size_override("font_size", 8)
		row.add_child(all)
		v.add_child(row)
	_place(UI.help(_market_card), Vector2(604, 304))

func _sell(e: Dictionary, n: float) -> void:
	var s = GameState.ship
	var mu := 0.0
	match String(e["kind"]):
		"good": mu = s.sell_good(e["gk"], int(n))
		"el": mu = s.sell_element(e["id"], n)
		"mat": mu = s.sell_material(e["id"], n)
		_: mu = s.sell_lot(int(e["i"]))
	if mu > 0.0:
		Sound.play("zz_reward", -8.0)
		var what := "%d × %s" % [int(n), e["name"]] if e["kind"] == "good" else "%.2f t of %s" % [minf(n, float(e["n"])), String(e["name"]).to_lower()]
		GameState.say("Sold %s for %s." % [what, TelemetryExplain.mu(mu)])
	_changed()

func _draw_stock(c: Control, e: Dictionary) -> void:
	var font := get_theme_default_font()
	var on: bool = e["key"] == mk
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#26361f") if on else Color("#1b2618"))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), BRASS if on else BRASS_D, false, 1.5 if on else 1.0)
	var ic := Rect2(4, 2, 30, 26)
	match String(e["kind"]):
		"good": draw_good(c, ic, e["id"])
		"mat": MA.draw_product(c, ic, e["id"], t, 2)
		"el": LabArt.draw(c, ic, "tank", Color(String(GameState.ship.element(e["id"])["colour"])), e["id"])
		_: MA.draw_ore(c, ic, e["id"], Color(String(_md(e["id"]).get("colour", "#888888"))), t)
	var tag: String = {"good": String(GameState.ship.QUALITY[int(e.get("q", 1))]).to_upper(), "mat": "REFINED", "el": "ELEMENT", "ore": "RAW ORE"}[e["kind"]]
	var sum := ""
	match String(e["kind"]):
		"good":
			sum = _sale_sum(e)
		"mat", "el": sum = "%.2f t × %s" % [float(e["n"]), TelemetryExplain.mu(e["each"])]
		_: sum = "%.1f t × %d%% × %s" % [float(e["n"]), int(float(e["lot"]["purity"]) * 100.0), TelemetryExplain.mu(float(_md(e["id"]).get("price", 0.0)) * GameState.ship.diff_sell)]
	c.draw_string(font, Vector2(38, 12), e["name"], HORIZONTAL_ALIGNMENT_LEFT, 150, 8, UI.GOLD if on else UI.CREAM)
	c.draw_string(font, Vector2(38, 23), sum + " =", HORIZONTAL_ALIGNMENT_LEFT, 140, 7, UI.PALE)
	c.draw_string(font, Vector2(150, 12), tag, HORIZONTAL_ALIGNMENT_RIGHT, 82, 5, ChemLab.quality_col(int(e["q"])) if e["kind"] == "good" else (GLOW if e["kind"] in ["mat", "el"] else UI.PALE))
	c.draw_string(font, Vector2(150, 24), TelemetryExplain.mu(e["mu"]), HORIZONTAL_ALIGNMENT_RIGHT, 82, 9, UI.GOLD)

## the chain a thing belongs to: {ore, metal, good}, any of them "" when there is none
func _chain(e: Dictionary) -> Dictionary:
	var cd: Dictionary = GameState.ship.craft_data()
	var out := {"ore": "", "metal": "", "good": ""}
	match String(e["kind"]):
		"ore":
			out["ore"] = e["id"]
			out["metal"] = String(cd["refine"].get(e["id"], {}).get("to", ""))
		"mat": out["metal"] = e["id"]
		_:
			out["good"] = e["id"]
			# the metal that costs most in it
			var top := -1.0
			var needs: Dictionary = GameState.ship.good(e["id"])["needs"]
			for k in needs:
				var v: float = float(needs[k]) * GameState.ship.material_price(k)
				if v > top:
					top = v
					out["metal"] = k
	if out["ore"] == "":
		var gain := -1.0
		for o in cd["refine"]:                      # the ore this metal is best made from
			var r: Dictionary = cd["refine"][o]
			if r["to"] == out["metal"] and float(r["yield"]) / float(_md(o).get("price", 1.0)) > gain:
				gain = float(r["yield"]) / float(_md(o).get("price", 1.0))
				out["ore"] = o
	if out["good"] == "":
		var gain2 := -1.0
		for g in cd["goods"]:
			if g["needs"].has(out["metal"]) and not _made_of(g) and float(g["price"]) / GameState.ship.needs_value(g) > gain2:
				gain2 = float(g["price"]) / GameState.ship.needs_value(g)
				out["good"] = g["id"]
	return out

func _draw_market(font: Font) -> void:
	var stock := _stock()
	if stock.is_empty():
		_screen(Rect2(8, 60, 624, 266))
		draw_string(font, Vector2(8, 150), "NOTHING TO SELL YET", HORIZONTAL_ALIGNMENT_CENTER, 624, 12, UI.GOLD)
		draw_string(font, Vector2(8, 172), "Mine ore, refine it here, then make things from the metal in the workshop.", HORIZONTAL_ALIGNMENT_CENTER, 624, 9, UI.CREAM)
		draw_string(font, Vector2(8, 188), "Each step of work makes it worth more.", HORIZONTAL_ALIGNMENT_CENTER, 624, 9, OK)
		return
	_panel(Rect2(8, 60, 376, 266), Color("#141c12"))
	var sum := 0.0
	var cur: Dictionary = stock[0]
	for e in stock:
		sum += float(e["mu"])
		if e["key"] == mk:
			cur = e
	draw_string(font, Vector2(14, 72), "ALL YOU CAN SELL: %s" % TelemetryExplain.mu(sum), HORIZONTAL_ALIGNMENT_LEFT, 360, 8, UI.GOLD)
	_screen(Rect2(392, 60, 240, 266))
	var s = GameState.ship
	if cur["kind"] == "el" or (cur["kind"] == "good" and _made_of(s.good(cur["id"]))):
		_draw_recipe_value(font, cur)
		return
	var ch := _chain(cur)
	var tier := String(GameState.story.difficulty)
	draw_string(font, Vector2(400, 74), "WHAT YOUR WORK ADDS", HORIZONTAL_ALIGNMENT_LEFT, 220, 9, UI.GOLD)
	var steps := _steps(ch)
	var top := 1.0
	for st in steps:
		top = maxf(top, float(st["mu"]))
	var y := 82.0
	for i in steps.size():
		var st: Dictionary = steps[i]
		var ic := Rect2(400, y + 2, 36, 32)
		match i:
			0: MA.draw_ore(self, ic, ch["ore"], Color(String(_md(ch["ore"]).get("colour", "#888888"))), t)
			1: MA.draw_product(self, ic, ch["metal"], t, 2)
			_: draw_good(self, ic, ch["good"])
		draw_string(font, Vector2(442, y + 10), st["name"], HORIZONTAL_ALIGNMENT_LEFT, 184, 8, UI.CREAM)
		draw_string(font, Vector2(442, y + 20), st["sum"], HORIZONTAL_ALIGNMENT_LEFT, 184, 6, UI.PALE)
		var bw := 118.0 * float(st["mu"]) / top
		draw_rect(Rect2(442, y + 25, 118, 8), Color("#0a1010"))
		draw_rect(Rect2(442, y + 25, bw, 8), [Color("#8a7a5a"), Color("#4f9fd0"), OK][i])
		draw_string(font, Vector2(564, y + 32), TelemetryExplain.mu(st["mu"]), HORIZONTAL_ALIGNMENT_LEFT, 64, 7, UI.GOLD)
		y += 40.0
		if i < steps.size() - 1:
			var gain: float = float(steps[i + 1]["mu"]) / maxf(0.01, float(st["mu"])) - 1.0
			var word: String = ("↓ refine it" if i == 0 else "↓ make something of it") + (": worth more" if gain > 0.0 else ": worth LESS, sell this one raw")
			if tier != "support":
				word = ("↓ refine it" if i == 0 else "↓ make something of it") + ":  (%s − %s) ÷ %s = %+d%%" % [_n(steps[i + 1]["mu"]), _n(st["mu"]), _n(st["mu"]), roundi(gain * 100.0)]
			draw_string(font, Vector2(404, y + 6), word, HORIZONTAL_ALIGNMENT_LEFT, 224, 7, OK if gain > 0.0 else Color("#e0b070"))
			y += 14.0
	if ch["metal"] == "FUEL":
		draw_multiline_string(font, Vector2(404, y + 12), "This one refines into fuel. It goes straight into your tank, which saves you %s a tonne." % TelemetryExplain.mu(s.FUEL_PRICE), HORIZONTAL_ALIGNMENT_LEFT, 220, 8, 4, UI.CREAM)
	elif ch["metal"] == "":
		draw_multiline_string(font, Vector2(404, y + 12), "The Depot cannot refine this one yet, so it is sold as it is.", HORIZONTAL_ALIGNMENT_LEFT, 220, 8, 3, UI.CREAM)
	elif cur["kind"] == "good":
		var dm: float = s.demand(cur["id"])
		draw_string(font, Vector2(400, y + 12), "%s: %s × %s%s = %s" % [String(s.QUALITY[int(cur["q"])]), TelemetryExplain.mu(float(s.good(cur["id"])["price"]) * s.diff_sell), str(s.QUALITY_X[int(cur["q"])]),
			" × %.2f demand" % dm if dm < 0.95 else "", TelemetryExplain.mu(cur["each"])], HORIZONTAL_ALIGNMENT_LEFT, 226, 7, ChemLab.quality_col(int(cur["q"])))
		draw_multiline_string(font, Vector2(400, y + 26), String(s.good(ch["good"])["text"]), HORIZONTAL_ALIGNMENT_LEFT, 196, 7, 4, UI.PALE)
	elif ch["good"] != "":
		var bits := []
		for k in s.good(ch["good"])["needs"]:
			bits.append(_need_text(String(k), s.good(ch["good"])["needs"][k]))
		draw_multiline_string(font, Vector2(400, y + 12), "%s: needs %s. Make it in the WORKSHOP." % [String(s.good(ch["good"])["name"]), " and ".join(bits)], HORIZONTAL_ALIGNMENT_LEFT, 196, 7, 4, UI.PALE)

## made from more than plain metal: show its own sum instead of the ore-to-metal chain
func _made_of(g: Dictionary) -> bool:
	return g.has("formula") or g["needs"].keys().any(func(k): return String(k).contains(":"))

func _draw_recipe_value(font: Font, e: Dictionary) -> void:
	var s = GameState.ship
	var y := 92.0
	if e["kind"] == "el":
		draw_string(font, Vector2(400, y), "%s, element %d" % [e["name"], int(s.element(e["id"])["z"])], HORIZONTAL_ALIGNMENT_LEFT, 220, 9, UI.CREAM)
		draw_multiline_string(font, Vector2(400, y + 16), "An element on its own is cheap. Join it with others in the LAB: %s are waiting to be found." % ("%d substances" % (s.craft_data()["chem"].size() - s.known.size())), HORIZONTAL_ALIGNMENT_LEFT, 224, 8, 5, UI.PALE)
		return
	var g: Dictionary = s.good(e["id"])
	draw_good(self, Rect2(400, 80, 44, 40), e["id"])
	draw_string(font, Vector2(450, 92), String(g["name"]), HORIZONTAL_ALIGNMENT_LEFT, 176, 9, UI.CREAM)
	draw_string(font, Vector2(450, 104), LabArt.formula(g["formula"]) if g.has("formula") else String(s.QUALITY[int(e["q"])]), HORIZONTAL_ALIGNMENT_LEFT, 176, 8, ChemLab.quality_col(int(e["q"])))
	y = 134.0
	var total := 0.0
	var needs: Dictionary = s.chem_needs(g) if g.has("formula") else g["needs"]
	for k in needs:
		var key: String = "el:" + String(k) if g.has("formula") else String(k)
		var v: float = s.needs_value({"needs": {key: needs[k]}})
		total += v
		draw_string(font, Vector2(400, y), _need_text(key, snappedf(float(needs[k]), 0.001)), HORIZONTAL_ALIGNMENT_LEFT, 170, 7, UI.PALE)
		draw_string(font, Vector2(564, y), TelemetryExplain.mu(v), HORIZONTAL_ALIGNMENT_LEFT, 64, 7, UI.GOLD)
		y += 12.0
	draw_line(Vector2(400, y - 7), Vector2(624, y - 7), Color(UI.GOLD, 0.4), 1.0)
	var worth: float = s.good_price(e["id"], int(e["q"]))
	y += 5.0
	draw_string(font, Vector2(400, y), "%s × %s for %s%s = %s" % [TelemetryExplain.mu(float(g["price"]) * s.diff_sell), str(s.QUALITY_X[int(e["q"])]), String(s.QUALITY[int(e["q"])]).to_lower(),
		" × %.2f demand" % s.demand(e["id"]) if s.demand(e["id"]) < 0.95 else "", TelemetryExplain.mu(worth)], HORIZONTAL_ALIGNMENT_LEFT, 226, 7, UI.CREAM)
	if String(GameState.story.difficulty) != "support" and total > 0.5:
		draw_string(font, Vector2(400, y + 13), "(%s − %s) ÷ %s = %+d%%" % [_n(worth), _n(total), _n(total), roundi((worth / total - 1.0) * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, 226, 7, OK if worth > total else Color("#e0b070"))
	draw_multiline_string(font, Vector2(400, y + 32), String(g["text"]), HORIZONTAL_ALIGNMENT_LEFT, 200, 7, 5, UI.PALE)

static func _n(v: float) -> String:
	return str(roundi(v))

## the value of the same tonne of pure ore at each step: as ore, as metal, as finished goods
func _steps(ch: Dictionary) -> Array:
	var s = GameState.ship
	var out := []
	var price: float = float(_md(ch["ore"]).get("price", 0.0)) * s.diff_sell
	out.append({"name": "1 t of pure %s" % String(_md(ch["ore"]).get("name", ch["ore"])).to_lower(), "sum": "sold as it is", "mu": price})
	if ch["metal"] in ["", "FUEL"]:
		return out
	var yl := float(s.craft_data()["refine"][ch["ore"]]["yield"])
	var mp: float = s.material_price(ch["metal"])
	out.append({"name": "%s t of %s" % [str(snappedf(yl, 0.001)), _to_name(ch["metal"]).to_lower()], "sum": "%s t × %s a tonne" % [str(snappedf(yl, 0.001)), TelemetryExplain.mu(mp)], "mu": yl * mp})
	if ch["good"] == "":
		return out
	var g: Dictionary = s.good(ch["good"])
	var k: float = s.good_price(ch["good"]) / s.needs_value(g)
	out.append({"name": String(g["name"]), "sum": "metal worth %s sells for %s" % [_n(s.needs_value(g)), TelemetryExplain.mu(s.good_price(ch["good"]))], "mu": yl * mp * k})
	return out

func _market_card() -> void:
	TelemetryExplain.show_custom("Adding value", "profit % = (new value − old value) ÷ old value × 100", [
		"Ore is cheap because most of it is waste: rock, and oxygen joined to the metal.",
		"Refining takes the waste out, so a tonne of metal is worth more than a tonne of ore.",
		"Making something people need adds more again. The bars follow the same tonne of ore through each step.",
		"Quality counts: price × 0.7 for rough work, 1 for good, 1.3 for fine, 1.7 for superb and 2.3 for a masterwork. Skilled officers make better things.",
		"Sell many of one thing and its price falls: the market has enough. It recovers with time, so make different things.",
		"It is not always worth it. Sulfate salts are only 20% magnesium: they sell better raw.",
		"Keep back what you need for your own ship before you sell."])

## a finished thing to sell, drawn from simple shapes
static func draw_good(ci: CanvasItem, r: Rect2, id: String) -> void:
	var c := r.get_center()
	var u := minf(r.size.x, r.size.y * 1.1) / 30.0
	var steel := Color("#a9b4c0")
	var dark := Color("#4a535e")
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 10) * u, c + Vector2(13, 10) * u, c + Vector2(10, 13) * u, c + Vector2(-10, 13) * u]), Color(0, 0, 0, 0.35))
	match id:
		"beams":
			for j in 3:
				var o := c + Vector2(-12 + j * 2, 7 - j * 7) * u
				ci.draw_rect(Rect2(o, Vector2(22, 1.8) * u), steel)
				ci.draw_rect(Rect2(o + Vector2(0, 1.8) * u, Vector2(22, 1.8) * u), dark)
				ci.draw_rect(Rect2(o + Vector2(0, 3.6) * u, Vector2(22, 1.6) * u), steel.darkened(0.2))
		"motors":
			ci.draw_rect(Rect2(c + Vector2(-10, -7) * u, Vector2(17, 14) * u), Color("#3f7a5a"))
			for j in 5:
				ci.draw_line(c + Vector2(-8 + j * 3.4, -7) * u, c + Vector2(-8 + j * 3.4, 7) * u, Color("#2a5540"), 1.2 * u)
			ci.draw_rect(Rect2(c + Vector2(7, -2) * u, Vector2(6, 4) * u), steel)
			ci.draw_rect(Rect2(c + Vector2(-8, 7) * u, Vector2(13, 2.5) * u), dark)
		"greenhouse":
			for q in [Vector2(-12, -8), Vector2(0.5, -8), Vector2(-12, 1), Vector2(0.5, 1)]:
				ci.draw_rect(Rect2(c + q * u, Vector2(11.5, 8) * u), Color(0.6, 0.9, 0.85, 0.75))
				ci.draw_line(c + (q + Vector2(2, 6)) * u, c + (q + Vector2(6, 2)) * u, Color(1, 1, 1, 0.6), 1.0 * u)
				ci.draw_rect(Rect2(c + q * u, Vector2(11.5, 8) * u), Color("#d9dde2"), false, 1.0 * u)
		"hips":
			ci.draw_circle(c + Vector2(5, -7) * u, 5.0 * u, Color("#d5dae2"))
			ci.draw_circle(c + Vector2(3.6, -8.4) * u, 1.6 * u, Color.WHITE)
			ci.draw_line(c + Vector2(3, -4) * u, c + Vector2(-3, 1) * u, steel, 4.0 * u)
			ci.draw_line(c + Vector2(-3, 0) * u, c + Vector2(-5, 11) * u, steel.darkened(0.15), 4.5 * u)
		"fertiliser":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 10) * u, c + Vector2(9, 10) * u, c + Vector2(8, -7) * u, c + Vector2(-8, -7) * u]), Color("#d8c79a"))
			ci.draw_rect(Rect2(c + Vector2(-8, -10) * u, Vector2(16, 3.5) * u), Color("#b39d68"))
			ci.draw_line(c + Vector2(0, 6) * u, c + Vector2(0, -2) * u, Color("#3d8a45"), 1.6 * u)
			ci.draw_circle(c + Vector2(-3, -1) * u, 2.4 * u, Color("#4fae58"))
			ci.draw_circle(c + Vector2(3, -3) * u, 2.4 * u, Color("#4fae58"))
		"telescope":
			for q in [Vector2(-5, 1), Vector2(6, -1)]:
				ci.draw_circle(c + q * u, 7.5 * u, Color("#c9a24a"))
				ci.draw_circle(c + q * u, 6.0 * u, Color("#9fd8f2"))
				ci.draw_circle(c + (q + Vector2(-2, -2)) * u, 1.8 * u, Color(1, 1, 1, 0.85))
		"fuel_cells":
			for j in 3:
				var o2 := c + Vector2(-12 + j * 8.4, -8) * u
				ci.draw_rect(Rect2(o2, Vector2(7, 17) * u), Color("#39536b"))
				ci.draw_rect(Rect2(o2 + Vector2(1.2, 7) * u, Vector2(4.6, 8) * u), Color("#7fd0ff"))
				ci.draw_rect(Rect2(o2 + Vector2(2, -2.5) * u, Vector2(3, 2.5) * u), steel)
		_:
			var g: Dictionary = GameState.ship.good(id)
			LabArt.draw(ci, r, String(g.get("look", "box")), Color(String(g.get("colour", "#9aa2ab"))))

## a finished part on the bench, drawn by what it is
func _draw_part(gives: String, c: Vector2, a: float) -> void:
	var col := Color(0.75, 0.8, 0.88, a)
	var dark := Color(0.3, 0.34, 0.4, a)
	draw_circle(c, 34.0, Color(1, 0.9, 0.5, 0.12 * a))
	var kit_tex := MA.painted("product", gives)      # the colony kit has its own picture
	if kit_tex != null:
		draw_texture_rect(kit_tex, Rect2(c - Vector2(30, 30), Vector2(60, 60)), false, Color(1, 1, 1, a))
		return
	if gives.begins_with("tank"):
		draw_rect(Rect2(c.x - 30, c.y - 12, 60, 24), col)
		draw_circle(Vector2(c.x - 30, c.y), 12, dark)
		draw_circle(Vector2(c.x + 30, c.y), 12, col.lightened(0.2))
	elif gives.begins_with("cargo"):
		draw_rect(Rect2(c.x - 26, c.y - 18, 52, 36), col.darkened(0.2))
		draw_rect(Rect2(c.x - 26, c.y - 18, 52, 36), dark, false, 2.0)
		draw_line(Vector2(c.x - 26, c.y), Vector2(c.x + 26, c.y), dark, 2.0)
	elif gives.begins_with("armour") or gives == "repair":
		for j in 3:
			draw_rect(Rect2(c.x - 28 + j * 4, c.y - 16 + j * 8, 50, 10), col.darkened(j * 0.12))
	elif gives.begins_with("drill"):
		draw_colored_polygon(PackedVector2Array([c + Vector2(-10, -20), c + Vector2(10, -20), c + Vector2(0, 22)]), col)
		for j in 4:
			draw_line(c + Vector2(-9 + j * 2, -16 + j * 9), c + Vector2(9 - j * 2, -12 + j * 9), dark, 1.5)
	elif gives.begins_with("laser"):
		draw_rect(Rect2(c.x - 26, c.y - 8, 40, 16), col)
		draw_circle(Vector2(c.x + 16, c.y), 8, Color(0.6, 0.9, 1.0, a))
		draw_line(Vector2(c.x + 20, c.y), Vector2(c.x + 40, c.y), Color(1, 0.3, 0.3, a), 2.0)
	elif gives == "missiles":
		for j in 2:
			var y := c.y - 8 + j * 14
			draw_rect(Rect2(c.x - 24, y - 4, 40, 8), col)
			draw_colored_polygon(PackedVector2Array([Vector2(c.x + 16, y - 4), Vector2(c.x + 26, y), Vector2(c.x + 16, y + 4)]), Color(0.85, 0.3, 0.25, a))
	else:
		draw_arc(c, 20, 0, TAU, 24, col, 4.0)
		draw_arc(c, 12, 0, TAU, 24, Color(0.6, 0.5, 1.0, a), 3.0)
		draw_circle(c, 5, col)

# --- scripted tour for the recorded clip (-- --door=trade --depotdemo) ------------------------------------

var _demo_step := -1

func _demo() -> void:
	var steps := [0.5, 2.6, 4.7, 6.8, 7.4, 12.6, 13.2, 18.2, 19.0, 20.0, 23.5]
	var n := 0
	for st in steps:
		if t >= st:
			n += 1
	if n - 1 <= _demo_step:
		return
	_demo_step = n - 1
	match _demo_step:
		0: sel = 0; _build()
		1: sel = 1; _build()
		2: sel = 2; _build()
		3: tab = "refinery"; _build()
		4: _refine(0)
		6: _refine(0)
		7: tab = "workshop"; bench_sel = 2; _build()
		8:
			var r: Dictionary = GameState.ship.craft_data()["build"][2]
			var xp0 := _craft_xp()
			if GameState.ship.build(r, GameState.story.artefacts):
				build_fx = {"t0": t, "r": r}
				GameState.say("Built: %s.%s" % [r["name"], _xp_gained(xp0, Vector2(470, 196))])
			_changed()
		10: tab = "hold"; sel = 0; _build()
