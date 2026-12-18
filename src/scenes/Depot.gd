extends Control
## The Trade Depot at the Earth Spaceport: the hold (a card for every mined resource with its
## element, samples, where it was mined, uses, density and price), the refinery (ore hopper →
## furnace → ingots, with the sums shown as it runs) and the workshop (stores on shelves, parts
## built on the bench). Opened from the TRADE DEPOT door in StarportDeck; emits `closed`.
## Every number on screen comes from the ship: nothing here is a quiz.

signal closed

const UI = preload("res://src/scenes/ui_kit.gd")
const MA = preload("res://src/render/MineralArt.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")
const Data = preload("res://src/sim/Data.gd")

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
var build_fx := {}
var _sol := {}

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for b in Data.load_json("res://src/data/sol_bodies.json"):
		_sol[b["id"]] = b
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
	var x := 150.0
	for tb in [["hold", "HOLD & SALES"], ["refinery", "REFINERY"], ["workshop", "WORKSHOP"]]:
		var id: String = tb[0]
		var b := _btn(tb[1], func(): tab = id; _build(), Vector2(x, 3), 88)
		if tab == id:
			b.add_theme_stylebox_override("normal", UI.key(true))
			b.add_theme_color_override("font_color", UI.INK)
		x += 92.0
	_btn("Back to the deck", func(): closed.emit(), Vector2(436, 3), 100)
	# fuel strip
	_btn("Buy 5 t", func():
		s.buy_fuel(5.0)
		_changed(), Vector2(330, 30), 0)
	_btn("Fill tank", func():
		s.buy_fuel(999.0)
		_changed(), Vector2(386, 30), 0)
	_btn("Refine ice → fuel", func():
		var made: float = s.refine_ice()
		GameState.say("Refined %.1f t of propellant." % made if made > 0.0 else "No ice to refine, or the tank is full.")
		_changed(), Vector2(450, 30), 0)
	var hb := UI.help(func(): TelemetryExplain.show_card("electrolysis", {"water_t": _water_in_hold()}))
	_place(hb, Vector2(560, 30))
	match tab:
		"hold": _build_hold()
		"refinery": _build_refinery()
		"workshop": _build_workshop()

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
	for b in cd["build"]:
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
		_btn("Refine → %s" % _to_name(p["to"]), func():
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
		draw_string(font, Vector2(252, y + 12), "%.1f t × %d%% = %.2f t pure → × %s = %.2f t %s" % [tonnes, int(pu * 100.0), float(p["pure"]), _pct(float(p["yield"])), float(p["t"]), _to_name(p["to"])], HORIZONTAL_ALIGNMENT_LEFT, 370, 8, UI.CREAM)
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

func _refine(i: int) -> void:
	var s = GameState.ship
	if i < 0 or i >= s.cargo.size():
		_build()
		return
	var lot: Dictionary = s.cargo[i].duplicate()
	var md := _md(lot["id"])
	var r: Dictionary = s.refine_lot(i)
	if r.is_empty():
		GameState.say("Nothing refined (is the fuel tank full?).")
		_build()
		return
	refine_fx = {"t0": t, "id": lot["id"], "tonnes": float(lot["tonnes"]), "purity": float(lot["purity"]), "pure": float(r["pure"]),
		"yield": float(r["yield"]), "out": float(r["t"]), "to": String(r["to"]), "name": String(md.get("name", lot["id"])),
		"formula": String(md.get("formula", "")), "why": String(r["why"]), "colour": String(md.get("colour", "#888888"))}
	GameState.say("Refined into %.2f t of %s." % [float(r["t"]), _to_name(r["to"])])
	sel = 0
	_changed()

func _build_refinery() -> void:
	var s = GameState.ship
	var sc := ScrollContainer.new()
	sc.position = Vector2(8, 258)
	sc.size = Vector2(624, 70)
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
			ic.draw_string(f, Vector2(28, 14), "%.1f t %s (%d%% pure)  →  %.2f t %s" % [float(lot["tonnes"]), md["name"], int(float(lot["purity"]) * 100.0), float(p["t"]), _to_name(p["to"])], HORIZONTAL_ALIGNMENT_LEFT, 440, 8, UI.CREAM))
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

func _draw_refinery(font: Font) -> void:
	var s = GameState.ship
	var stage := Rect2(8, 60, 624, 150)
	_panel(stage, Color("#1a2116"))
	# back wall pipes
	for i in 3:
		var y := 68.0 + i * 7.0
		draw_line(Vector2(10, y), Vector2(630, y), Color("#3a4632").darkened(i * 0.1), 3.0)
	var fx := refine_fx
	var k := -1.0
	if not fx.is_empty():
		k = (t - float(fx["t0"])) / REFINE_TIME
	var running := k >= 0.0 and k < 1.0
	# what is in the hopper: the running lot, else the next refinable lot
	var hop_id := ""
	var hop_col := Color("#777777")
	if running:
		hop_id = fx["id"]
		hop_col = Color(String(fx["colour"]))
	else:
		for lot in s.cargo:
			if not s.refine_preview(lot).is_empty():
				hop_id = lot["id"]
				hop_col = Color(String(_md(hop_id).get("colour", "#777777")))
				break
	# 1. hopper
	var hop := PackedVector2Array([Vector2(28, 92), Vector2(128, 92), Vector2(96, 150), Vector2(60, 150)])
	draw_colored_polygon(hop, Color("#4a5438"))
	draw_polyline(PackedVector2Array([hop[0], hop[1], hop[2], hop[3], hop[0]]), BRASS, 1.5)
	var fill := 1.0 - clampf(k * 3.0, 0.0, 1.0) if running else (1.0 if hop_id != "" else 0.0)
	if hop_id != "" and fill > 0.0:
		var top := 150.0 - 50.0 * fill
		for j in 7:
			var gx := 46.0 + float(j % 4) * 16.0 + (8.0 if j >= 4 else 0.0)
			var gy := maxf(top + 6.0, 98.0) + float(j / 4) * 14.0
			if gy < 146.0:
				MA.draw_ore(self, Rect2(gx - 10, gy - 8, 20, 16), hop_id, hop_col, t)
	draw_rect(Rect2(70, 150, 16, 8), Color("#2b3322"))
	draw_string(font, Vector2(28, 86), "ORE HOPPER", HORIZONTAL_ALIGNMENT_CENTER, 100, 7, UI.GOLD)
	# 2. belt to the furnace
	_belt(Vector2(60, 172), Vector2(222, 172), running and k < 0.45)
	if running and k < 0.45:
		for j in 5:
			var ph := fmod(k / 0.45 * 1.6 + j * 0.2, 1.0)
			MA.draw_ore(self, Rect2(70 + ph * 140 - 8, 158, 16, 13), fx["id"], hop_col, t)
	# 3. furnace
	var heat := 0.25
	if running:
		heat = clampf(sin(clampf((k - 0.2) / 0.6, 0.0, 1.0) * PI), 0.0, 1.0) * 0.75 + 0.25
	var fr := Rect2(222, 82, 120, 108)
	draw_rect(fr, Color("#3b2a22"))
	for row in 7:
		for col in 6:
			var bx := fr.position.x + col * 20.0 + (10.0 if row % 2 else 0.0)
			if bx + 19.0 <= fr.end.x:
				draw_rect(Rect2(bx + 1, fr.position.y + row * 15.0 + 1, 18, 13), Color("#5a3a2a").darkened(float((row * 7 + col * 3) % 5) * 0.06))
	draw_rect(Rect2(310, 62, 18, 20), Color("#3b2a22"))
	for j in 3:
		var ph := fmod(t * 0.4 + j * 0.33, 1.0)
		draw_circle(Vector2(319 + ph * 30.0, 62 - ph * 4.0), 4.0 + ph * 7.0, Color(0.6, 0.6, 0.6, (0.25 + heat * 0.2) * (1.0 - ph)))
	var mouth := Rect2(246, 122, 72, 50)
	var flick := 0.08 * sin(t * 23.0) + 0.06 * sin(t * 13.0)
	draw_rect(mouth, Color("#1a0a04"))
	draw_rect(mouth.grow(-3), Color(1.0, 0.35 + heat * 0.4, 0.05, 0.35 + heat * 0.6 + flick))
	draw_rect(mouth.grow(-12), Color(1.0, 0.8, 0.3, heat * 0.8 + flick))
	draw_circle(mouth.get_center(), 40.0 * heat, Color(1.0, 0.5, 0.1, 0.12 * heat))
	draw_rect(mouth, BRASS, false, 1.5)
	draw_string(font, Vector2(222, 98), "FURNACE", HORIZONTAL_ALIGNMENT_CENTER, 120, 8, UI.GOLD)
	draw_string(font, Vector2(222, 112), "%d °C" % int(300.0 + heat * 1300.0 + flick * 100.0), HORIZONTAL_ALIGNMENT_CENTER, 120, 9, Color(1, 0.7 + 0.3 * (1.0 - heat), 0.3))
	# 4. belt out and the mould / store
	_belt(Vector2(342, 172), Vector2(470, 172), running and k > 0.55)
	var to: String = fx.get("to", "")
	if running and k > 0.55 and to != "":
		for j in 3:
			var ph := fmod((k - 0.55) / 0.45 * 1.4 + j * 0.33, 1.0)
			MA.draw_product(self, Rect2(348 + ph * 110 - 12, 150, 24, 22), to, t, 1)
	var outr := Rect2(472, 96, 70, 84)
	draw_rect(outr, Color("#22301e"))
	draw_rect(outr, BRASS_D, false, 1.0)
	draw_string(font, Vector2(472, 92), "OUTPUT", HORIZONTAL_ALIGNMENT_CENTER, 70, 7, UI.GOLD)
	if to != "":
		var shown := clampf((k - 0.6) / 0.35, 0.0, 1.0) if running else 1.0
		var n := clampi(ceili(float(fx["out"]) / 0.5), 1, 6)
		if shown > 0.0:
			MA.draw_product(self, Rect2(474, 110, 66, 60), to, t, maxi(1, roundi(n * shown)))
	# 5. the readout: the numbers as it runs
	var ro := Rect2(550, 82, 78, 108)
	_screen(ro)
	draw_string(font, Vector2(554, 94), "ASSAY", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, GLOW)
	if not fx.is_empty():
		var a := clampf(k / 0.35, 0.0, 1.0) if running else 1.0
		var b := clampf((k - 0.45) / 0.4, 0.0, 1.0) if running else 1.0
		draw_string(font, Vector2(554, 108), "ore %.1f t" % float(fx["tonnes"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
		draw_string(font, Vector2(554, 119), "grade %d%%" % int(float(fx["purity"]) * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
		draw_string(font, Vector2(554, 132), "pure %.2f t" % (float(fx["pure"]) * a), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
		draw_string(font, Vector2(554, 145), "× %s" % _pct(float(fx["yield"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
		draw_string(font, Vector2(554, 160), "%.2f t" % (float(fx["out"]) * b), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OK)
		draw_string(font, Vector2(554, 172), _to_name(to), HORIZONTAL_ALIGNMENT_LEFT, 72, 7, OK)
	else:
		draw_string(font, Vector2(554, 120), "idle", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.PALE)
	# the chain written out underneath
	var eq := Rect2(8, 214, 624, 40)
	_screen(eq)
	if not fx.is_empty():
		var l1 := "%.1f t %s × %d%% grade = %.2f t pure %s" % [float(fx["tonnes"]), fx["name"], int(float(fx["purity"]) * 100.0), float(fx["pure"]), sub(String(fx["formula"]))]
		var l2 := "  →  %.2f t × %s = %.2f t %s" % [float(fx["pure"]), _pct(float(fx["yield"])), float(fx["out"]), _to_name(to)]
		var a2 := 1.0 if not running else clampf((k - 0.1) / 0.2, 0.0, 1.0)
		var b2 := 1.0 if not running else clampf((k - 0.55) / 0.2, 0.0, 1.0)
		draw_string(font, Vector2(16, 228), l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(UI.CREAM, a2))
		draw_string(font, Vector2(16 + font.get_string_size(l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x, 228), l2, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(OK, b2))
		draw_string(font, Vector2(16, 244), String(fx["why"]), HORIZONTAL_ALIGNMENT_LEFT, 608, 7, Color(UI.PALE, b2))
	else:
		draw_string(font, Vector2(16, 230), "Choose a lot below. The hopper feeds the furnace; the ore's metal comes out by its mass fraction.", HORIZONTAL_ALIGNMENT_LEFT, 608, 8, UI.PALE)
		draw_string(font, Vector2(16, 244), "pure ore = ore × grade      product = pure ore × mass fraction", HORIZONTAL_ALIGNMENT_LEFT, 608, 8, GLOW)

func _belt(a: Vector2, b: Vector2, moving: bool) -> void:
	draw_line(a, b, Color("#15180f"), 8.0)
	var off := fmod(t * 40.0, 12.0) if moving else 0.0
	var x := a.x + off
	while x < b.x:
		draw_line(Vector2(x, a.y - 3), Vector2(x + 4, a.y - 3), Color("#5a604a"), 1.0)
		x += 12.0
	for xx in [a.x, b.x]:
		draw_circle(Vector2(xx, a.y), 4.5, Color("#6a6f58"))
		draw_circle(Vector2(xx, a.y), 1.5, BRASS)
	draw_line(Vector2(a.x, a.y + 6), Vector2(b.x, b.y + 6), BRASS_D, 1.0)

# --- WORKSHOP: shelves of stores and the build bench -------------------------------------------------

func _build_workshop() -> void:
	var s = GameState.ship
	var cd: Dictionary = s.craft_data()
	bench_sel = clampi(bench_sel, 0, cd["build"].size() - 1)
	var sc := ScrollContainer.new()
	sc.position = Vector2(10, 194)
	sc.size = Vector2(336, 132)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	sc.add_child(v)
	ui.add_child(sc)
	var busy: bool = not build_fx.is_empty() and t - float(build_fx["t0"]) < BUILD_TIME
	for i in cd["build"].size():
		var r: Dictionary = cd["build"][i]
		var ok: bool = s.can_build(r, GameState.story.artefacts)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var c := Control.new()
		c.custom_minimum_size = Vector2(266, 26)
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.draw.connect(_draw_recipe.bind(c, i, r, ok))
		c.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				bench_sel = i
				_build())
		row.add_child(c)
		var bb := UI.button("Build", func():
			bench_sel = i
			if s.build(r, GameState.story.artefacts):
				GameState.say("Built: %s. %s" % [r["name"], r["text"]])
				GameState.story.note("crafted")
				build_fx = {"t0": t, "r": r}
			_changed(), 50)
		bb.add_theme_font_size_override("font_size", 8)
		bb.disabled = not ok or busy
		row.add_child(bb)
		v.add_child(row)

func _need_text(k: String, amt) -> String:
	if k.begins_with("artefact:"):
		return "the " + String(load("res://src/scenes/SurfaceLife.gd").artefact_info(k.substr(9)).get("name", k))
	return "%s t %s" % [str(amt), String(GameState.ship.craft_data()["materials"].get(k, k)).to_lower()]

func _draw_recipe(c: Control, i: int, r: Dictionary, ok: bool) -> void:
	var font := get_theme_default_font()
	var s = GameState.ship
	var on := i == bench_sel
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#26361f") if on else Color("#1b2618"))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), BRASS if on else BRASS_D, false, 1.0)
	c.draw_string(font, Vector2(5, 10), String(r["name"]), HORIZONTAL_ALIGNMENT_LEFT, 258, 8, UI.GOLD if ok else UI.CREAM)
	var x := 5.0
	for k in r["needs"]:
		var have := true
		if String(k).begins_with("artefact:"):
			have = String(k).substr(9) in GameState.story.artefacts
		else:
			have = float(s.materials.get(k, 0.0)) >= float(r["needs"][k]) - 0.0001
		var txt := _need_text(String(k), r["needs"][k])
		c.draw_string(font, Vector2(x, 21), ("✓ " if have else "✗ ") + txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, OK if have else Color("#e08a7a"))
		x += font.get_string_size(("✓ " if have else "✗ ") + txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x + 8.0

func _draw_workshop(font: Font) -> void:
	var s = GameState.ship
	var cd: Dictionary = s.craft_data()
	# shelves of stores: three boards, three bays each
	var sh := Rect2(8, 60, 624, 128)
	_panel(sh, Color("#1d2418"))
	draw_string(font, Vector2(14, 69), "STORES  ·  refined materials on the shelves (1 bar ≈ 0.5 t)", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
	for i in SHELF_ORDER.size():
		var m: String = SHELF_ORDER[i]
		var col := i % 3
		var row := i / 3
		var bay := Rect2(14 + col * 206, 76 + row * 37, 200, 35)
		var tonnes := float(s.materials.get(m, 0.0))
		draw_rect(Rect2(bay.position.x, bay.end.y - 3, bay.size.x, 4), Color("#7a5a32"))
		draw_rect(Rect2(bay.position.x, bay.end.y - 3, bay.size.x, 1), Color("#a88050"))
		var n := clampi(ceili(tonnes / 0.5), 0, 5) if tonnes > 0.0 else 0
		if n > 0:
			MA.draw_product(self, Rect2(bay.position.x + 2, bay.position.y + 4, 54, 30), m, t, n)
		else:
			draw_rect(Rect2(bay.position.x + 8, bay.position.y + 8, 40, 24), Color(1, 1, 1, 0.08), false, 1.0)
		var p := MA.product(m)
		draw_string(font, bay.position + Vector2(60, 12), String(cd["materials"].get(m, m)), HORIZONTAL_ALIGNMENT_LEFT, 104, 8, UI.CREAM if n > 0 else Color(UI.PALE, 0.6))
		draw_string(font, bay.position + Vector2(60, 23), "%.2f t" % tonnes, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD if n > 0 else Color(UI.PALE, 0.5))
		if tonnes > 0.0 and not p.is_empty():
			draw_string(font, bay.position + Vector2(104, 23), "= %.2f m³" % (tonnes / float(p["density"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
		if not p.is_empty():
			MA.tile(self, font, Rect2(bay.end.x - 26, bay.position.y + 2, 22, 28), p["el"], int(p["z"]), float(p["ar"]), "", MA.family_of(p["el"]))
	# the bench
	var bench := Rect2(352, 194, 280, 132)
	_panel(bench, Color("#1a2116"))
	draw_rect(Rect2(356, 290, 272, 10), Color("#6a5030"))
	draw_rect(Rect2(356, 290, 272, 2), Color("#a8834e"))
	draw_rect(Rect2(370, 300, 8, 24), Color("#3a2a18"))
	draw_rect(Rect2(604, 300, 8, 24), Color("#3a2a18"))
	# lamp
	draw_line(Vector2(600, 196), Vector2(600, 210), Color("#555"), 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(588, 216), Vector2(612, 216), Vector2(606, 208), Vector2(594, 208)]), Color("#3a4632"))
	draw_colored_polygon(PackedVector2Array([Vector2(588, 216), Vector2(612, 216), Vector2(626, 290), Vector2(520, 290)]), Color(1, 0.95, 0.7, 0.05))
	var r: Dictionary = cd["build"][clampi(bench_sel, 0, cd["build"].size() - 1)]
	var fx := build_fx
	var k := 2.0
	if not fx.is_empty() and fx["r"]["id"] == r["id"]:
		k = (t - float(fx["t0"])) / BUILD_TIME
	draw_string(font, Vector2(360, 206), "BENCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	draw_string(font, Vector2(360, 218), String(r["name"]), HORIZONTAL_ALIGNMENT_LEFT, 230, 8, UI.CREAM)
	draw_multiline_string(font, Vector2(360, 229), String(r["text"]), HORIZONTAL_ALIGNMENT_LEFT, 226, 6, 2, UI.PALE)
	# the parts laid out on the bench (they fly in during a build)
	var needs: Array = r["needs"].keys()
	var centre := Vector2(520, 268)
	for j in needs.size():
		var key: String = needs[j]
		var home := Vector2(380 + j * 60, 270)
		var appear := clampf((k - j * 0.15) / 0.2, 0.0, 1.0) if k < 1.0 else 1.0
		var pos := home
		if k < 1.0:
			pos = Vector2(home.x, 180).lerp(home, appear)
			if k > 0.55:
				pos = home.lerp(centre, clampf((k - 0.55) / 0.15, 0.0, 1.0))
		if k < 1.0 and k > 0.7:
			continue
		var rr := Rect2(pos - Vector2(22, 18), Vector2(44, 34))
		if key.begins_with("artefact:"):
			draw_circle(pos, 10, Color(0.6, 0.4, 1.0, 0.6 * appear + 0.2))
			draw_circle(pos, 5, Color(1, 1, 1, appear))
		else:
			MA.draw_product(self, rr, key, t, 2)
		draw_string(font, Vector2(pos.x - 30, 299), _need_text(key, r["needs"][key]) if k >= 1.0 or k < 0.55 else "", HORIZONTAL_ALIGNMENT_CENTER, 60, 6, UI.PALE)
	if k < 1.0 and k > 0.55:
		# welding sparks where the parts meet
		for j in 10:
			var a := float(j) * 0.63 + t * 9.0
			var d := fmod(t * 60.0 + j * 7.0, 18.0)
			draw_line(centre + Vector2(cos(a), sin(a)) * d, centre + Vector2(cos(a), sin(a)) * (d + 3.0), Color(1, 0.9, 0.4, 1.0 - d / 18.0), 1.0)
		draw_circle(centre, 5.0 + 2.0 * sin(t * 30.0), Color(0.8, 0.9, 1.0, 0.8))
	if k >= 0.7 and k < 2.0:
		var a := clampf((k - 0.7) / 0.3, 0.0, 1.0)
		_draw_part(String(r["gives"]), Vector2(520, 266), a)
		if k < 1.6:
			draw_string(font, Vector2(468, 286), "BUILT ✓", HORIZONTAL_ALIGNMENT_CENTER, 104, 9, Color(OK, a))

## a finished part on the bench, drawn by what it is
func _draw_part(gives: String, c: Vector2, a: float) -> void:
	var col := Color(0.75, 0.8, 0.88, a)
	var dark := Color(0.3, 0.34, 0.4, a)
	draw_circle(c, 34.0, Color(1, 0.9, 0.5, 0.12 * a))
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
			if GameState.ship.build(r, GameState.story.artefacts):
				build_fx = {"t0": t, "r": r}
				GameState.say("Built: %s." % r["name"])
			_changed()
		10: tab = "hold"; sel = 0; _build()
