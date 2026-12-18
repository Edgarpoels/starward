extends Control
## The spaceport hangar: the ship (or the Terrain Vehicle) stands in a 3D bay, and every
## upgrade is fitted onto the model, so you see what you are buying before you buy it.
## Pick a part on the right, pick a class: the model shows it fitted (the new part glows)
## and the numbers under the picture show what changes (before → after).
## Three bays: SHIP (flying and fighting), LANDER (the ship from below, on the lifting
## cradle: landing engine, heat shield, parachute, radar) and ROVER (the TV).
## Opened from the Ship & TV Yard door (StarportDeck); emits `closed` when you leave.
## Drag (or touch-drag) to turn the model, mouse wheel to zoom, Q / E to turn,
## 1 / 2 / 3 for the bays, Esc to go back.

signal closed

const UI = preload("res://src/scenes/ui_kit.gd")
const Models = preload("res://src/render/HangarModels.gd")

const BAYS := {
	"ship": {"tab": "SHIP", "groups": ["thruster", "gravdrive", "laser", "lens", "capacitor", "missile", "deflector", "armour", "tank", "cargo"],
		"target": Vector3(0, 7.0, 0), "dist": 64.0, "pitch": 0.36, "zoom": [30.0, 110.0]},
	"lander": {"tab": "LANDER", "groups": ["engine", "shield", "chute", "radar", "tank"],
		"target": Vector3(0, 12.0, 0), "dist": 48.0, "pitch": -0.18, "zoom": [26.0, 90.0]},
	"rover": {"tab": "ROVER", "groups": ["wheels", "rv_motor", "rv_susp", "rv_jets", "drill", "scanner", "rv_float", "rv_mortar", "rv_net", "rv_laser", "rv_sonic"],
		"target": Vector3(0, 1.1, 0), "dist": 8.5, "pitch": 0.32, "zoom": [4.5, 16.0]},
}
const NAMES := {
	"thruster": "Combat thrusters", "gravdrive": "Antigravity hold", "laser": "Laser", "lens": "Laser focusing mirror", "capacitor": "Laser capacitor bank",
	"missile": "Missile rack", "deflector": "Deflector shields", "armour": "Hull armour", "tank": "Fuel tank",
	"cargo": "Cargo hold", "engine": "Landing engine", "shield": "Heat shield", "chute": "Parachute", "radar": "Landing radar",
	"wheels": "Wheels", "rv_motor": "Motor", "rv_susp": "Suspension", "rv_jets": "Jump jets", "drill": "Drill",
	"scanner": "Rover scanner", "rv_float": "Pontoons", "rv_mortar": "Seismic mortar", "rv_net": "Specimen net",
	"rv_laser": "Cutting laser", "rv_sonic": "Sonic pulse",
}
## what the ship carries with no upgrade in that group (class 0 = nothing fitted)
const STANDARD := {
	"thruster": "standard thrusters", "armour": "standard hull", "tank": "30 t tank", "cargo": "20 t hold",
	"engine": "450 kN landing engine", "shield": "600 kW/m² heat shield", "radar": "sees 900 m", "wheels": "grip 0.65",
	"rv_motor": "6 kN motor", "rv_susp": "lands from 4 m/s", "rv_jets": "6 kN jets", "drill": "steel bit", "scanner": "standard",
}
const MOON_G := 1.62
const MARS_G := 3.72
const EARTH_G := 9.81
const VIEW_RECT := Rect2(8, 24, 376, 194)

var bay := "ship"
var group := ""            # the part picked on the right
var preview := ""          # module id being tried on ("" = as fitted, "std" = the standard part)

var view: SubViewport
var view_tex: TextureRect
var world: Node3D
var model_root: Node3D
var cam: Camera3D
var cradle: Node3D
var models := Models.new()
var glow: StandardMaterial3D
var tabs := {}
var credits_lbl: Label
var stats_grid: GridContainer
var detail: VBoxContainer
var list: VBoxContainer

var yaw := 0.7
var pitch := 0.36
var dist := 64.0
var target := Vector3.ZERO
var dragging := false
var idle_t := 0.0
var t := 0.0
var cycle_t := -1.0         # --hangarcycle: step through the classes of the picked part, for recordings

func _ready() -> void:
	size = Vector2(640, 334)          # the stage under the HUD (Main.STAGE_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(UI.SPACE, 0.98)
	bg.size = size
	add_child(bg)
	_build_world()
	_build_ui()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--hangarpreview="):
			var id := a.substr(16)
			if GameState.ship.module_table.has(id):
				group = String(GameState.ship.module_table[id]["group"])
				preview = id
	_set_bay(bay, group == "")
	if "--hangarcycle" in args:
		cycle_t = 0.0

# --- the 3D bay ----------------------------------------------------------------

func _build_world() -> void:
	view = SubViewport.new()
	view.size = Vector2i(int(VIEW_RECT.size.x) * 2, int(VIEW_RECT.size.y) * 2)   # drawn at twice the size, so it stays sharp
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	world = Node3D.new()
	view.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.07, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.62)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	for p in [Vector3(-30, 26, 20), Vector3(30, 26, -20), Vector3(0, 6, 40)]:
		var o := OmniLight3D.new()
		o.position = p
		o.omni_range = 80.0
		o.light_energy = 0.9
		o.light_color = Color(1.0, 0.95, 0.85)
		world.add_child(o)
	_build_hangar()
	model_root = Node3D.new()
	world.add_child(model_root)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 600.0
	world.add_child(cam)
	glow = StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(0.4, 1.0, 0.85, 0.3)
	glow.cull_mode = BaseMaterial3D.CULL_BACK

## floor with a grid, the landing pad, back walls, a gantry and light strips
func _build_hangar() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.fill(Color(0.16, 0.18, 0.19))
	for i in 64:
		for k in [0, 1]:
			img.set_pixel(i, k, Color(0.24, 0.27, 0.28))
			img.set_pixel(k, i, Color(0.24, 0.27, 0.28))
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = ImageTexture.create_from_image(img)
	fm.uv1_scale = Vector3(40, 40, 1)
	fm.roughness = 0.85
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(200, 200)
	var fl := MeshInstance3D.new()
	fl.mesh = floor_mesh
	fl.material_override = fm
	world.add_child(fl)
	models.parts.clear()
	models.cyl(world, Vector3(0, 0.02, 0), 31.0, 31.0, 0.04, Models.GOLD, Vector3.ZERO, 0.3, 64)
	models.cyl(world, Vector3(0, 0.04, 0), 29.5, 29.5, 0.04, Color(0.22, 0.25, 0.26), Vector3.ZERO, 0.0, 64)
	for k in 8:               # hazard chevrons round the pad
		var a := TAU * k / 8.0
		models.box(world, Vector3(cos(a) * 30.2, 0.07, sin(a) * 30.2), Vector3(1.6, 0.03, 3.0), Color(0.12, 0.12, 0.12), Vector3(0, -a, 0))
	models.box(world, Vector3(0, 22, -55), Vector3(200, 44, 1), Color(0.2, 0.23, 0.25))
	models.box(world, Vector3(-60, 22, 0), Vector3(1, 44, 200), Color(0.19, 0.21, 0.23))
	models.box(world, Vector3(0, 2.0, -54.4), Vector3(200, 1.2, 0.2), Models.GOLD, Vector3.ZERO, 0.4)
	for x in [-40.0, -20.0, 0.0, 20.0, 40.0]:
		models.box(world, Vector3(x, 22, -53.5), Vector3(2.4, 44, 2.4), Color(0.3, 0.33, 0.35))
		models.box(world, Vector3(x, 40, 0), Vector3(1.2, 0.5, 110), Color(1.0, 0.97, 0.9), Vector3.ZERO, 1.8)
	models.box(world, Vector3(0, 34, 0), Vector3(90, 1.5, 2.0), Color(0.35, 0.37, 0.4))     # gantry crane
	cradle = Node3D.new()                                                                  # lifting cradle for the lander bay
	world.add_child(cradle)
	for z in [-12.0, 12.0]:
		models.box(cradle, Vector3(0, 23, z), Vector3(1.0, 22, 1.0), Color(0.35, 0.37, 0.4))
		models.box(cradle, Vector3(0, 12.4, z), Vector3(30, 0.8, 1.4), Models.GOLD)
	models.parts.clear()

func _rebuild_model() -> void:
	for c in model_root.get_children():
		c.free()
	var s = GameState.ship
	var mods := _trial()
	if bay == "rover":
		models.build_rover(model_root, mods, s.module_table)
	else:
		var h: Node3D = models.build_ship(model_root, mods, s.module_table, s.hull_id)
		if bay == "lander":
			h.position.y += 9.0          # up on the cradle, so you can see underneath
	cradle.visible = bay == "lander"
	for mi in models.parts.get(group, []):
		(mi as MeshInstance3D).material_overlay = glow

func _place_camera() -> void:
	var off := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw)) * dist
	cam.position = target + off
	cam.look_at(target, Vector3.UP)

# --- the screen around it ------------------------------------------------------------

func _build_ui() -> void:
	add_child(_at(UI.label("HANGAR · Earth orbital spaceport", UI.GOLD, 12), Vector2(10, 3)))
	var x := 238.0
	for b in ["ship", "lander", "rover"]:
		var key := "%d" % (["ship", "lander", "rover"].find(b) + 1)
		var tb := UI.button("%s  [%s]" % [BAYS[b]["tab"], key], func(): _set_bay(b, true), 72)
		add_child(_at(tb, Vector2(x, 1)))
		tabs[b] = tb
		x += 78.0
	credits_lbl = UI.label("", UI.CREAM, 10)
	add_child(_at(credits_lbl, Vector2(476, 5)))
	add_child(_at(UI.button("Back (Esc)", _leave, 62), Vector2(570, 1)))
	view_tex = TextureRect.new()
	view_tex.texture = view.get_texture()
	view_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view_tex.stretch_mode = TextureRect.STRETCH_SCALE
	view_tex.position = VIEW_RECT.position
	view_tex.size = VIEW_RECT.size
	view_tex.mouse_filter = Control.MOUSE_FILTER_STOP
	view_tex.gui_input.connect(_view_input)
	add_child(view_tex)
	add_child(_at(UI.label("Drag to turn · wheel to zoom · Q / E", UI.PALE, 8), Vector2(14, 205)))
	var sb := ColorRect.new()
	sb.color = Color(UI.DEEP, 0.85)
	sb.position = Vector2(8, 222)
	sb.size = Vector2(376, 108)
	add_child(sb)
	stats_grid = GridContainer.new()
	stats_grid.columns = 3
	stats_grid.position = Vector2(13, 224)
	stats_grid.size = Vector2(366, 104)
	stats_grid.add_theme_constant_override("h_separation", 8)
	stats_grid.add_theme_constant_override("v_separation", 0)
	add_child(stats_grid)
	var rb := ColorRect.new()
	rb.color = Color(UI.DEEP, 0.85)
	rb.position = Vector2(390, 24)
	rb.size = Vector2(244, 306)
	add_child(rb)
	detail = VBoxContainer.new()
	detail.position = Vector2(396, 26)
	detail.size = Vector2(232, 150)
	detail.add_theme_constant_override("separation", 2)
	add_child(detail)
	var sc := ScrollContainer.new()
	sc.position = Vector2(394, 180)
	sc.size = Vector2(238, 148)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	list = VBoxContainer.new()
	list.custom_minimum_size = Vector2(226, 0)
	list.add_theme_constant_override("separation", 1)
	sc.add_child(list)

func _at(c: Control, p: Vector2) -> Control:
	c.position = p
	return c

func _wrap(text: String, colour: Color, sz: int = 9) -> Label:
	var l := UI.label(text, colour, sz)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(228, 0)
	return l

func _set_bay(b: String, reset_pick: bool) -> void:
	bay = b
	var cfg: Dictionary = BAYS[b]
	target = cfg["target"]
	dist = cfg["dist"]
	pitch = cfg["pitch"]
	if reset_pick or not group in cfg["groups"]:
		group = String(cfg["groups"][0])
		preview = ""
	for k in tabs:
		(tabs[k] as Button).text = ("▶ " if k == b else "") + "%s  [%d]" % [BAYS[k]["tab"], ["ship", "lander", "rover"].find(k) + 1]
	_refresh()

func _pick(g: String) -> void:
	group = g
	preview = ""
	_refresh()

func _try(id: String) -> void:
	preview = id
	_refresh()

func _refresh() -> void:
	var s = GameState.ship
	credits_lbl.text = TelemetryExplain.mu(s.credits)
	_rebuild_model()
	_place_camera()
	_fill_stats()
	_fill_detail()
	_fill_list()

## the modules as they would be with the part being tried on
func _trial() -> Array:
	var s = GameState.ship
	var out: Array = s.modules.duplicate()
	if preview == "":
		return out
	for id in s.modules:
		if String(s.module_table[id].get("group", "")) == group:
			out.erase(id)
	if preview != "std":
		out.append(preview)
	return out

func _group_modules(g: String) -> Array:
	var s = GameState.ship
	var out := []
	for id in s.module_table:
		if String(s.module_table[id].get("group", "")) == g:
			out.append(s.module_table[id])
	out.sort_custom(func(a, b): return int(a["class"]) < int(b["class"]))
	return out

func _fitted_id(g: String) -> String:
	var s = GameState.ship
	for id in s.modules:
		if String(s.module_table[id].get("group", "")) == g:
			return String(id)
	return ""

## empty when the part can be bought; otherwise why not (weapon tiers unlock with
## experience and quests: the ship answers through tier_lock_reason() once it has one)
func _lock_reason(id: String) -> String:
	var s = GameState.ship
	if s.has_method("tier_lock_reason"):
		return String(s.tier_lock_reason(id))
	return ""

func _fill_detail() -> void:
	for c in detail.get_children():
		c.free()
	var s = GameState.ship
	var fitted := _fitted_id(group)
	detail.add_child(UI.label(NAMES.get(group, group), UI.GOLD, 11))
	var now_txt: String = String(s.module_table[fitted]["name"]) if fitted != "" else String(STANDARD.get(group, "not fitted"))
	detail.add_child(_wrap("Fitted: %s" % now_txt, UI.PALE))
	# class buttons: try any of them on
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	if STANDARD.has(group) or fitted == "":
		var sel_std := preview == "std" or (preview == "" and fitted == "")
		row.add_child(_class_button("STD" if STANDARD.has(group) else "NONE", sel_std, func(): _try("std" if fitted != "" else "")))
	for m in _group_modules(group):
		var id := String(m["id"])
		var sel := preview == id or (preview == "" and fitted == id)
		row.add_child(_class_button("C%d" % int(m["class"]), sel, func(): _try(id if id != fitted else "")))
	detail.add_child(row)
	if preview == "" or preview == "std":
		var tip := "Pick a class above to try it on: the ship shows the part, and the numbers below show the change."
		if preview == "std" and fitted != "":
			tip = "The standard part, for comparison. Fitting a better part trades the old one in for half its price."
		detail.add_child(_wrap(tip, UI.CREAM))
		return
	var m: Dictionary = s.module_table[preview]
	detail.add_child(_wrap(String(m.get("text", "")), UI.CREAM))
	var cost: float = float(m["price"]) - s.trade_in(preview)
	var lock := _lock_reason(preview)
	var fit_text := "Fit it: %s" % TelemetryExplain.mu(cost)
	if lock != "":
		fit_text = "Locked: %s" % lock
	var fb := UI.button(fit_text, func(): _fit(preview), 150)
	fb.disabled = lock != "" or cost > s.credits
	if lock == "" and cost > s.credits:
		fb.tooltip_text = "Not enough MU yet: exploring, surveys and contracts pay."
	detail.add_child(UI.row([fb, UI.help(func(): TelemetryExplain.show_card("upgrade", {"module": m, "ship_t": s.total_mass_t()}))]))

func _class_button(text: String, selected: bool, cb: Callable) -> Button:
	var b := UI.button(("▶" if selected else "") + text, cb, 34)
	b.add_theme_font_size_override("font_size", 9)
	if selected:
		b.add_theme_color_override("font_color", UI.GOLD)
	return b

func _fill_list() -> void:
	for c in list.get_children():
		c.free()
	var s = GameState.ship
	for g in BAYS[bay]["groups"]:
		var fc: int = s.fitted_class(g)
		var txt := "%s%s · %s" % ["▶ " if g == group else "", NAMES.get(g, g), ("class %d" % fc) if fc > 0 else "none"]
		var b := UI.button(txt, func(): _pick(g), 226)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 9)
		if g == group:
			b.add_theme_color_override("font_color", UI.GOLD)
		list.add_child(b)

func _fit(id: String) -> void:
	var s = GameState.ship
	if s.install(id):
		GameState.say("Fitted: %s." % s.module_table[id]["name"])
		var snd: Node = get_tree().root.get_node_or_null("Sound")
		if snd:
			snd.play("click", 0.0)
		preview = ""
	else:
		GameState.say("Not enough MU.")
	GameState.notify()
	_refresh()

# --- the numbers -------------------------------------------------------------------------

## rows of [name, value, unit, decimals, higher is better]
func _stats_for(mods: Array) -> Array:
	var s = GameState.ship
	var keep: Array = s.modules
	s.modules = mods
	var out: Array = []
	match bay:
		"ship": out = _ship_rows(s)
		"lander": out = _lander_rows(s)
		"rover": out = _rover_rows(s)
	s.modules = keep
	return out

static func handling(s) -> Dictionary:
	return Models.handling(s)

func _ship_rows(s) -> Array:
	var h := handling(s)
	return [
		["Mass (now)", h["mass_t"], "t", 1, false],
		["Push", h["acc"], "m/s²", 0, true],
		["Turn rate", h["turn"], "°/s", 0, true],
		["Top speed", h["top"], "m/s", 0, true],
		["Push, hold full", _full_hold_push(s, h, false), "m/s²", 0, true],
		["…antigravity on", _full_hold_push(s, h, true), "m/s²", 0, true],
		["Antigravity time", s.grav_seconds() if s.grav_store_mj() > 0.0 else 0.0, "s", 0, true],
		["Armour", s.armour() * 100.0, "%", 0, true],
		["Shields", s.shield_mj(), "MJ", 0, true],
		["Shield recharge", s.shield_mw(), "MW", 0, true],
		["Laser", s.laser_mw(), "MW", 0, true],
		["Missile", s.missile_mj(), "MJ", 0, true],
		["Fuel tank", s.fuel_cap_t(), "t", 0, true],
		["Cargo hold", s.cargo_cap_t(), "t", 0, true],
	]

## push with the hold filled to the brim (and, with antigravity on, with that cargo weighing nothing)
func _full_hold_push(s, h: Dictionary, anti: bool) -> float:
	var f: float = h.get("force_kn", float(h["acc"]) * float(h["mass_t"]))
	var m_full: float = float(h["mass_t"]) - s.cargo_mass_t() + s.cargo_cap_t()
	if anti and s.grav_store_mj() > 0.0:
		m_full -= s.cargo_cap_t()
	return f / maxf(1.0, m_full)

func _lander_rows(s) -> Array:
	var m: float = s.dry_mass_t() + s.fuel_cap_t() + s.cargo_mass_t()     # tank full, as you set off
	var f: float = s.retro_thrust_kn()
	return [
		["Mass (full tank)", m, "t", 1, false],
		["Thrust", f, "kN", 0, true],
		["Moon spare push", f / m - MOON_G, "m/s²", 1, true],
		["Mars spare push", f / m - MARS_G, "m/s²", 1, true],
		["Earth spare push", f / m - EARTH_G, "m/s²", 1, true],
		["Heat shield", s.heat_limit_kw(), "kW/m²", 0, true],
		["Radar sees", s.radar_m(), "m", 0, true],
		["Parachute", s.chute_cda(), "m²", 0, true],
		["Fuel tank", s.fuel_cap_t(), "t", 0, true],
		["Dry mass", s.dry_mass_t(), "t", 1, false],
	]

func _rover_rows(s) -> Array:
	var m: float = s.rover_mass_t()
	var w: Array = s.rover_weapons() if s.has_method("rover_weapons") else []
	return [
		["Rover mass", m, "t", 1, false],
		["Motor", s.rover_motor_kn(), "kN", 0, true],
		["Push (F ÷ m)", s.rover_motor_kn() / m, "m/s²", 1, true],
		["Grip", s.rover_grip(), "μ", 2, true],
		["Top speed", s.rover_vmax(), "m/s", 0, true],
		["Lands from", s.rover_tol(), "m/s", 0, true],
		["Jets", s.rover_jet_kn(), "kN", 0, true],
		["Moon jet lift", s.rover_jet_kn() / (m * MOON_G), "× weight", 1, true],
		["Drill speed", s.drill_speed(), "×", 1, true],
		["Weapons", float(w.size()), "", 0, true],
	]

func _fill_stats() -> void:
	for c in stats_grid.get_children():
		c.free()
	var s = GameState.ship
	var before := _stats_for(s.modules.duplicate())
	var after := _stats_for(_trial())
	for i in before.size():
		var r: Array = before[i]
		var a: float = after[i][1]
		var b: float = r[1]
		var fmt := "%." + str(int(r[3])) + "f"
		var txt := "%s  %s" % [r[0], fmt % b]
		var col := UI.CREAM
		if absf(a - b) > 0.0001:
			txt += " → " + fmt % a
			var better: bool = (a > b) == bool(r[4])
			col = Color(0.5, 0.95, 0.55) if better else Color(1.0, 0.5, 0.45)
		txt += " " + String(r[2])
		stats_grid.add_child(UI.label(txt, col, 8))
	var card_btn := UI.button("[?] the physics", _explain, 0)
	card_btn.add_theme_font_size_override("font_size", 8)
	stats_grid.add_child(card_btn)

## the [?] card for this bay, with the numbers for the part being tried on
func _explain() -> void:
	var s = GameState.ship
	var keep: Array = s.modules
	s.modules = _trial()
	match bay:
		"ship":
			var h := handling(s)
			TelemetryExplain.show_card("handling", {"mass_t": h["mass_t"], "acc": h["acc"], "turn": h["turn"]})
		"lander":
			TelemetryExplain.show_card("twr", {"mass_t": s.dry_mass_t() + s.fuel_cap_t(), "thrust_kn": s.retro_thrust_kn(), "g_ms2": MARS_G, "body": GameState.galaxy.body("mars")})
		"rover":
			var m: float = s.rover_mass_t()
			var f: float = s.rover_motor_kn()
			TelemetryExplain.show_custom("Driving on another world", "a = F ÷ m      grip limit = μ g",
				["Motor %s kN ÷ rover %s t = %s m/s² of push on the flat." % [str(int(f)), "%.1f" % m, "%.1f" % (f / m)],
				"But the wheels can only push as hard as they grip: at most μ × g.",
				"On the Moon (g = 1.62 m/s²) with μ = %s that is %s m/s², so a bigger motor spins the wheels unless the grip is better too." % ["%.2f" % s.rover_grip(), "%.1f" % (s.rover_grip() * MOON_G)],
				"Jump jets: %s kN against a weight of %s kN on the Moon. More than 1 × weight and you lift off." % [str(int(s.rover_jet_kn())), "%.1f" % (m * MOON_G)]])
	s.modules = keep

# --- input and motion ---------------------------------------------------------------------

func _view_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			dragging = ev.pressed
		elif ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var z: Array = BAYS[bay]["zoom"]
			dist = clampf(dist * (0.9 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), z[0], z[1])
			idle_t = 0.0
	elif (ev is InputEventMouseMotion and dragging) or ev is InputEventScreenDrag:
		yaw -= ev.relative.x * 0.01
		pitch = clampf(pitch + ev.relative.y * 0.006, -0.35 if bay == "lander" else 0.05, 1.2)
		idle_t = 0.0

func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	match ev.keycode:
		KEY_ESCAPE: _leave()
		KEY_1: _set_bay("ship", true)
		KEY_2: _set_bay("lander", true)
		KEY_3: _set_bay("rover", true)
		_: return
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	t += delta
	idle_t += delta
	var turn := 0.0
	if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
		turn += 1.0
	if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_RIGHT):
		turn -= 1.0
	if turn != 0.0:
		yaw += turn * 1.4 * delta
		idle_t = 0.0
	elif idle_t > 3.0 and not dragging:
		yaw += 0.18 * delta          # a slow turntable when nobody is touching it
	glow.albedo_color.a = 0.18 + 0.14 * sin(t * 4.0)
	if cycle_t >= 0.0:
		cycle_t += delta
		if cycle_t > 1.6:
			cycle_t = 0.0
			var ids: Array = ["std"]
			for m in _group_modules(group):
				ids.append(String(m["id"]))
			var i := ids.find(preview if preview != "" else "std")
			preview = String(ids[(i + 1) % ids.size()])
			_refresh()
	_place_camera()

func _leave() -> void:
	closed.emit()
	queue_free()
