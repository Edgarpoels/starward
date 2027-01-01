extends Control
## Orbit of one world: telemetry + spectral analyser, colony survey log,
## colour-coded altitude map for choosing a landing site, then a powered
## thruster descent (hold Space / Up, or hold the on-screen button).

const UI = preload("res://src/scenes/ui_kit.gd")
const ART = preload("res://src/render/PixelArtGen.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")
const Terrain = preload("res://src/sim/Terrain.gd")
const Sizes = preload("res://src/sim/Sizes.gd")
const SurfaceLife = preload("res://src/scenes/SurfaceLife.gd")
const Approach = preload("res://src/scenes/Approach.gd")   # space and parachute, before the lander game
const NoLanding = preload("res://src/sim/NoLanding.gd")   # why some worlds are closed to the lander

const MAP_W := 384
const MAP_H := 192
const MAP_RECT := Rect2(110, 34, 420, 210)
const CD := 1.2
const AREA := 40.0

var mode := "scan"
var b: Dictionary
var globe: ImageTexture
var map_tex: ImageTexture
var heights: PackedFloat32Array
var site := Vector2(-1, -1)
var ui_root: Control
var info: Label
var st: Dictionary = {}
var burn_hold := false
var landed := false
var lander: Texture2D
var backdrop: Texture2D
var horizon: Texture2D
var globe_tex: Texture2D
var flame_tex: Texture2D
var ground_tex: Texture2D
var ship_tex: Texture2D
var lander_top: Texture2D
var chance := 0
var chance_runs := 12
var t := 0.0
var back: Control
var globe_sp: Sprite2D
const GLOBE_RECT := Rect2(22, 22, 140, 140)
const INFO_RECT := Rect2(172, 2, 462, 176)

func _ready() -> void:
	add_to_group("pad_scene")
	if "--classtable" in OS.get_cmdline_user_args():
		visible = false
		set_process(false)
		_class_table()
		return
	b = GameState.galaxy.body(GameState.ship.location)
	for arg in OS.get_cmdline_user_args():      # demo: --scanner=5 fits that mineral scanner class
		if arg.begins_with("--scanner=") and not ("scanner_" + arg.substr(10)) in GameState.ship.modules:
			GameState.ship.modules.append("scanner_" + arg.substr(10))
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	globe_tex = PlanetArt.globe(b)
	back = PlanetShade.make_back(self, _draw_back)
	globe_sp = PlanetShade.sprite(self, globe_tex, PlanetArt.tex_key(b), Vector2(-0.8, -0.55), b)
	globe_sp.visible = false
	backdrop = load("res://assets/map/backdrop.jpg")
	horizon = PlanetArt.horizon(b)
	lander = load("res://assets/surface/lander_pod_side.png")   # tools/surface/render_lander.gd --side
	ship_tex = load(GameState.ship.sprite_path())
	lander_top = load("res://assets/surface/lander_top.png")
	ground_tex = PlanetArt.ground(b)
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1.0, 0.92, 0.7, 1.0)); gr.set_color(1, Color(1.0, 0.5, 0.15, 0.0))
	gt.gradient = gr
	flame_tex = gt
	ui_root = Control.new()
	add_child(ui_root)
	_scan_mode()

func _class_table() -> void:
	# dev aid: how much of each world is each kind of ground (-- --surfdemo --classtable)
	for id in ["tau_ceti_2", "krell_prime_2", "procyon_1", "mars", "alpha_cen_0", "europa", "io", "titan", "moon", "lumen_0"]:
		var bd: Dictionary = GameState.galaxy.body(id)
		var cnt := {}
		var n := 400
		for k in n:
			var sp := Vector2(fposmod(k * 0.618034, 1.0), 0.04 + 0.92 * fposmod(k * 0.7548777, 1.0))
			var c: String = Terrain.classify(bd, sp)["cls"]
			cnt[c] = int(cnt.get(c, 0)) + 1
		var parts := []
		for c in cnt:
			parts.append("%s %d%%" % [c, int(100.0 * cnt[c] / n)])
		print("CLASSES %-14s %-12s %s" % [id, bd.get("world", ""), ", ".join(parts)])
	get_tree().quit()

func _clear_ui() -> void:
	for c in ui_root.get_children():
		c.queue_free()

func _place(node: Control, p: Vector2) -> Control:
	node.position = p
	ui_root.add_child(node)
	return node

# --- Orbit console (Starflight-style: sit in orbit, choose what to do) --------

var page := "scan"
var cloud_life: Array = []      # hypothetical cloud creatures for gas giants and Venus-like worlds

func _key(text: String, lit: bool, cb: Callable, w: float = 0.0, enabled: bool = true) -> Button:
	var k := UI.button(text, cb, w)
	if lit:
		k.add_theme_stylebox_override("normal", UI.key(true))
		k.add_theme_color_override("font_color", UI.INK)
	k.disabled = not enabled
	return k

func _console() -> void:
	# the ship's orbit console: one panel of keys along the bottom
	var s = GameState.ship
	var logged: bool = b["id"] in s.logged
	var keys := [
		_key("SCAN", page == "scan", _scan_mode, 66),
		_key("ANALYSE", page == "analyse", _analyse_mode, 76),
		_key("MAP", page == "map", _map_mode, 56),
		(_key("NO LANDING: WHY?", false, _why_no_landing, 122) if NoLanding.closed(b) else _key("LAND", page == "entry", _land_pressed, 60)) if not Scoop.giant(b) else _key("SCOOP FUEL", false, _scoop, 86, Scoop.room(s) >= 0.1),
		_key("LOGGED ✓" if logged else "LOG SURVEY", false, func():
			s.logged.append(b["id"])
			s.xp_for("Science", 40.0)
			GameState.say("Survey of %s logged. Report it at Operations." % b["name"])
			_refresh(), 92, not logged),
		_key("LEAVE ORBIT", false, func(): GameState.goto("SpaceFlight" if s.star == "sol" else "StarMap"), 96),
	]
	if b["id"] in s.landed and float(b["g_ms2"]) >= 0.05:
		keys.insert(4, _key("FLY DOWN", false, _fly_down, 70))
	if Scoop.giant(b):
		keys.insert(4, UI.help(func(): TelemetryExplain.show_custom("Scooping fuel", "time = tonnes ÷ rate", Scoop.card(s, Scoop.GIANT_T_DAY, String(GameState.story.difficulty), String(b["name"])))))
	if b.has("station"):
		keys.insert(4, _key("OUTPOST", false, _outpost, 76))
	_place(UI.row(keys), Vector2(14, 293))

# --- an outpost in orbit (Ganymede): fuel, repairs, buying your cargo ----------------
# Smaller and dearer than Earth's Spaceport: everything has to come a long way out, or be made
# here (fuel from the moon's ice). The sums are shown at Core and Stretch; Support in words.

var outpost_box: Control

func outpost_fuel_cost(t: float) -> float:
	return roundf(t * float(b["station"]["fuel_mu"]))

func outpost_repair_cost() -> float:
	return roundf(GameState.ship.repair_cost() * float(b["station"]["repair_x"]))

func outpost_lot_price(lot: Dictionary) -> float:
	var st: Dictionary = b["station"]
	var x := float(st["wants_x"]) if String(lot["id"]) in st["wants"] else float(st["sell_x"])
	return roundf(GameState.ship.lot_value(lot) * x)

func _outpost() -> void:
	if outpost_box:
		outpost_box.queue_free()
	var s = GameState.ship
	var st: Dictionary = b["station"]
	var tier := String(GameState.story.difficulty)
	var need := snappedf(maxf(0.0, s.fuel_cap_t() - s.fuel_t), 0.1)
	var fuel_c := outpost_fuel_cost(need)
	var rep_c := outpost_repair_cost()
	var sell_total := 0.0
	for lot in s.cargo:
		sell_total += outpost_lot_price(lot)
	var lines := [String(st["real"])]
	if tier == "support":
		lines.append("Fuel costs more out here than at Earth (%d MU a tonne instead of %d). Filling up costs %d MU." % [int(st["fuel_mu"]), int(s.FUEL_PRICE), int(fuel_c)])
		lines.append("Repairs cost more too: %d MU for your hull." % int(rep_c))
		lines.append("They pay less than Earth for most cargo, but more for water, salts and natron: the people here need them to live.")
	else:
		lines.append("Fuel: %.1f t × %d MU/t = %d MU   (Earth: %d MU/t)" % [need, int(st["fuel_mu"]), int(fuel_c), int(s.FUEL_PRICE)])
		lines.append("Repair: Earth's price %d MU × %.1f = %d MU" % [int(s.repair_cost()), float(st["repair_x"]), int(rep_c)])
		lines.append("Cargo: Earth's value × %.1f, or × %.1f for what they need (%s): %d MU for your hold" % [float(st["sell_x"]), float(st["wants_x"]), ", ".join(st["wants"]).replace("_", " "), int(sell_total)])
	var buttons := [
		["FILL FUEL", func():
			if need > 0.0 and s.credits >= fuel_c:
				s.credits -= fuel_c
				s.fuel_t += need
				GameState.say("Fuelled at %s: %.1f t for %d MU." % [st["name"], need, int(fuel_c)])
			else:
				GameState.say("Nothing to fill, or not enough MU.")
			GameState.notify()
			_outpost()],
		["REPAIR", func():
			if rep_c > 0.0 and s.credits >= rep_c:
				s.credits -= rep_c
				s.hull = 100.0
				GameState.say("Hull repaired at %s for %d MU." % [st["name"], int(rep_c)])
			else:
				GameState.say("No repairs needed, or not enough MU.")
			GameState.notify()
			_outpost()],
		["SELL CARGO", func():
			var got := 0.0
			while not s.cargo.is_empty():
				got += outpost_lot_price(s.cargo[0])
				s.cargo.remove_at(0)
			s.credits += got
			GameState.say("Sold your cargo at %s for %d MU." % [st["name"], int(got)] if got > 0.0 else "The hold is empty.")
			GameState.notify()
			_outpost()],
		["UNDOCK", func():
			if outpost_box:
				outpost_box.queue_free()
			outpost_box = null],
	]
	outpost_box = _card(String(st["name"]).to_upper(), lines, buttons)

func _refresh() -> void:
	match page:
		"scan": _scan_mode()
		"analyse": _analyse_mode()
		"map": _map_mode()
		"entry": _entry_mode()

## a world that cannot be landed on says why, and what there is to do instead
var why_box: Control
func _why_no_landing() -> void:
	if is_instance_valid(why_box):
		why_box.queue_free()
	var c := NoLanding.card(b, String(GameState.story.difficulty))
	why_box = _card(c["title"], c["lines"], [["BACK", func():
		if is_instance_valid(why_box):
			why_box.queue_free()
		why_box = null]])

## the whole landing by hand on a world the computer already knows
func _fly_down() -> void:
	if site.x < 0.0 or Terrain.classify(b, site)["cls"] == "sea":
		_land_pressed()                        # (says what is wrong with the site)
		return
	_entry_mode()

## A world with a ruin shows the way from orbit (owner, 30 Dec: "the main sensor did not pick up where to land to find
## the ruins on Mars"): SCAN says so, the MAP has a gold ring, and LAND goes there unless another place was chosen.
var _ruin_at := Vector2(-1, -1)
func ruin_site() -> Vector2:
	if not b.has("ruin") or _ruin_at.x >= 0.0:
		return _ruin_at
	var r := RandomNumberGenerator.new()
	r.seed = hash(String(b["id"]) + "|ruin site")
	for k in 60:
		var at := Vector2(r.randf_range(0.12, 0.88), r.randf_range(0.3, 0.7))
		_ruin_at = at
		if String(Terrain.classify(b, at)["cls"]) in ["plains", "dunes", "valley", "plateau"]:
			break
		if k > 30 and String(Terrain.classify(b, at)["cls"]) != "sea":
			break
	return _ruin_at

func _ruin_name() -> String:
	return "the lost colony" if String(b.get("ruin", "")) == "lost_colony" else "an old station" if String(b.get("ruin", "")) == "warp_station" else "a Forebear ruin"

func _land_pressed() -> void:
	if site.x < 0.0 and b.has("ruin"):
		site = ruin_site()
		GameState.say("Landing by %s, at the gold ring on the MAP." % _ruin_name())
	if NoLanding.closed(b):
		_why_no_landing()
	elif site.x < 0.0:
		GameState.say("Choose a landing site on the MAP first.")
		_map_mode()
	elif Terrain.classify(b, site)["cls"] == "sea":
		GameState.say("That site is open %s. Choose dry ground or a shoreline." % Terrain.liquid(b)["name"])
		_map_mode()
	elif float(b["g_ms2"]) < 0.05:
		_anchor_landing()
	elif b["id"] in GameState.ship.landed:
		_auto_land()
	else:
		_entry_mode()

## You have landed on this world before, so the computer does it (owner, 28 Dec: "only do the full landing once"):
## straight to the last few hundred metres, a few seconds to watch. FLY DOWN still flies it by hand, all the way.
const AUTO_H := 420.0
const AUTO_S := 5.5
var auto_down := false
var auto_t := 0.0
func _auto_land() -> void:
	_auto_plan()
	auto_down = true
	auto_t = 0.0
	_descent_mode(0.0, 0.0)
	var s = GameState.ship
	var stop_kg := PE.fuel_for_delta_v(float(plan["speed"]) + 40.0, s.RETRO_VE, s.total_mass_t() * 1000.0)   # what stopping from there burns
	s.fuel_t = maxf(0.0, s.fuel_t - stop_kg / 1000.0)
	st["x"] = target
	st["alt"] = _contact_h(target) + AUTO_H
	_view_reset()
	GameState.say("The computer has landed on %s before: it is taking you down." % b["name"])

func _auto_step(delta: float) -> void:
	auto_t += delta
	var k := clampf(auto_t / AUTO_S, 0.0, 1.0)
	var h := AUTO_H * (1.0 - k) * (1.0 - k)
	st["vy"] = -maxf(1.5, 2.0 * AUTO_H * (1.0 - k) / AUTO_S)
	st["vx"] = 0.0
	st["angle"] = 0.0
	st["alt"] = _contact_h(target) + h
	burn_hold = true
	if h < 70.0:
		_dust_puff(target, 1.0 - h / 70.0)
	queue_redraw()
	if k >= 1.0:
		_touchdown()

## hydrogen from a gas giant's clouds (src/sim/Scoop.gd)
const Scoop = preload("res://src/sim/Scoop.gd")
var scoop_from := -1.0
var scoop_t := 0.0
func _scoop() -> void:
	if scoop_from >= 0.0 or Scoop.room(GameState.ship) < 0.1:
		return
	scoop_from = GameState.ship.fuel_t
	scoop_t = 0.0
	GameState.say("Dipping into the cloud tops of %s. Scoop open." % b["name"])

func _scoop_step(delta: float) -> void:
	if scoop_from < 0.0:
		return
	var s = GameState.ship
	scoop_t += delta
	Sound.loop("sp_warp_loop", 0.4, 0.6 + 0.3 * scoop_t, -10.0)
	s.fuel_t = lerpf(scoop_from, s.fuel_cap_t(), clampf(scoop_t / 2.5, 0.0, 1.0))
	if scoop_t >= 2.5:
		s.fuel_t = scoop_from
		var got: Dictionary = Scoop.fill(s, GameState.story, Scoop.GIANT_T_DAY)
		scoop_from = -1.0
		Sound.play("zz_reward", -6.0)
		GameState.say("%.1f t of hydrogen scooped from %s in %.1f days. Tank full." % [float(got["t"]), b["name"], float(got["days"])])
		s.xp_for("Science", 5.0)
		GameState.save_game(1)
		_refresh()
	GameState.notify()

func _exit_tree() -> void:
	if scoop_from >= 0.0:                      # left half way: keep what was in the tank before
		GameState.ship.fuel_t = scoop_from

func _anchor_landing() -> void:
	# a tiny world (Phobos, Deimos) is not landed on but docked with: the lander matches its
	# speed, drifts down at walking pace and fires harpoon anchors, as Philae did on comet 67P
	var g := float(b["g_ms2"])
	var v_esc := sqrt(2.0 * g * float(b["radius_m"]))
	var s = GameState.ship
	s.fuel_t = maxf(0.0, s.fuel_t - 0.1)
	GameState.say("%s pulls with only %.4f m/s² (escape speed %.1f m/s). The lander matches its speed, drifts down at 0.3 m/s and fires harpoon anchors. 0.1 t of fuel." % [b["name"], g, v_esc])
	GameState.ctx = {"site": site}
	GameState.goto("RoverSurface")

func _world_lines() -> Array:
	var wd: Dictionary = GameState.galaxy.chart.WORLDS.get(b.get("world", ""), {})
	var geo := float(b.get("geo", 0.0))
	var out := []
	if not wd.is_empty():
		out.append("Type: %s — %s" % [wd["name"], wd["real"]])
	out.append("Geology: %s    Weather: %s" % [["dead (no quakes)", "quiet", "active (quakes)", "very active (volcanoes, quakes)"][clampi(int(geo * 3.99), 0, 3)],
		{"none": "none", "dust": "dust storms", "storms": "storms", "methane_rain": "methane rain", "acid": "acid rain",
		"plumes": "volcano plumes", "geysers": "geysers", "ash": "lava and ash"}.get(String(b.get("weather", "none")), "none")])
	if b.has("real"):
		out.append(String(b["real"]))
	return out

func _scan_mode() -> void:
	mode = "scan"
	page = "scan"
	_clear_ui()
	Sound.play("scan", -4.0)
	if GameState.ship.survey_mark(b["id"], "scan"):
		var st = GameState.story
		st.note("scan_" + String(b.get("world", b["id"])))
		var star_id := String(b.get("star", "sol"))
		if GameState.galaxy.chart.star(star_id).get("minor", false) and not st.counts.has("ms_" + star_id):
			st.note("ms_" + star_id)
			st.note("minor_star")
	var atm: Dictionary = b["atmosphere"]
	var lines := [
		"ORBITAL SURVEY — %s" % String(b["name"]).to_upper(),
		"Mass %s kg    Radius %d km" % [TelemetryExplain.sci(float(b["mass_kg"])), int(float(b["radius_m"]) / 1000.0)],
		"Surface gravity %.3f g  (%.2f m/s²)" % [float(b["g"]), float(b["g_ms2"])],
		"Orbital speed here %d m/s" % int(PE.orbital_speed(float(b["g_ms2"]), float(b["radius_m"]))),
		"Air pressure %s bar%s" % [str(b["pressure_bar"]), "  (vacuum)" if atm.is_empty() else ""],
		"Temperature %d °C to %d °C" % [int(b["temp_min_c"]), int(b["temp_max_c"])],
		"Sunlight %.2f × Earth's" % PE.stellar_flux(float(b.get("lum", 1.0)), float(b["orbit_au"])),
		_difficulty_text(),
	]
	if b.has("ruin"):
		lines.insert(1, "★ RUIN FOUND: %s. Press MAP, then LAND at the gold ring." % _ruin_name())
	lines.append_array(_world_lines())
	cloud_life = SurfaceLife.orbit_life(b)
	if not cloud_life.is_empty():
		var names := []
		for f in cloud_life:
			names.append(String(f["name"]))
			if not f["id"] in GameState.story.bestiary:
				GameState.story.bestiary.append(f["id"])
		lines.append("HYPOTHETICAL LIFE in the clouds (%s): %s. Not found; logged in the bestiary as ideas to test." % [
			"Sagan and Salpeter, 1976" if String(b.get("world", "")) == "gas" else "a hypothesis debated today", ", ".join(names)])
	info = UI.label("\n".join(lines), UI.CREAM, 8 if not cloud_life.is_empty() else 9)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(430, 0)
	_place(info, Vector2(190, 16))
	var s = GameState.ship
	var tag: String = s.survey.get(b["id"], {}).get("tag", "")
	var helps := [
		UI.label("Cards:", UI.PALE, 9),
		UI.help(func(): TelemetryExplain.show_card("gravity", {"body": b})),
		UI.help(func(): TelemetryExplain.show_card("flux", {"au": float(b["orbit_au"])})),
		UI.help(func(): TelemetryExplain.show_card("world_type", {"body": b, "world": GameState.galaxy.chart.WORLDS.get(b.get("world", ""), {})})),
		UI.help(func(): TelemetryExplain.show_card("habitable", {"body": b, "checks": PE.habitable_checks(b)})),
	]
	if String(b.get("world", "")) in ["volcanic", "geyser", "ice_shell"] or b["id"] in ["io", "europa", "enceladus", "ganymede"]:
		helps.append(UI.help(func(): TelemetryExplain.show_card("tidal", {})))
	helps.append(UI.label(" Tag it:", UI.PALE, 9))
	helps.append(_key("HABITABLE", tag == "habitable", func(): s.survey_tag(b["id"], "habitable"); GameState.say("Tagged %s as habitable." % b["name"]); _scan_mode(), 76))
	helps.append(_key("HOSTILE", tag == "hostile", func(): s.survey_tag(b["id"], "hostile"); GameState.say("Tagged %s as hostile." % b["name"]); _scan_mode(), 62))
	_place(UI.row(helps), Vector2(176, 252))
	_console()
	queue_redraw()

func _analyse_mode() -> void:
	mode = "analyse"
	page = "analyse"
	_clear_ui()
	var s = GameState.ship
	var sci: int = s.skill("Science")
	var atm: Dictionary = b["atmosphere"]
	var gas_txt := "none — vacuum"
	if not atm.is_empty():
		var parts := []
		for gid in atm:
			parts.append("%s %s%%" % [gid, str(atm[gid])])
		gas_txt = ", ".join(parts)
	s.survey_mark(b["id"], "analyse")
	var lines := ["SENSOR ANALYSIS — %s" % String(b["name"]).to_upper(), "Atmosphere: " + gas_txt + (" (%s)" % b["atm_note"] if b.has("atm_note") else "")]
	if sci >= 2:
		var ms := []
		for mid in b["minerals"]:
			ms.append(GameState.galaxy.minerals[mid]["name"])
		lines.append("Science L%d: surface shows %s" % [sci, ", ".join(ms) if ms.size() > 0 else "nothing to mine"])
	else:
		lines.append("Train your Science officer to read surface minerals from orbit.")
	var buried: String = preload("res://src/scenes/SurfaceLife.gd").artefact_for(b, GameState.story.artefacts)
	if buried != "" and not buried in GameState.story.artefacts and not (b.get("minerals", {}) as Dictionary).is_empty():
		if sci >= 2 or s.scanner_class() >= 2:
			lines.append("! ANOMALY: radar shows straight edges under the surface. Nature does not make right angles. Land and use the thermal pulse to find it.")
		else:
			lines.append("Radar: a faint echo that Science cannot read yet.")
	var wts: Dictionary = b.get("minerals", {})
	var tot := 0.0
	for k in wts:
		tot += float(wts[k])
	# minerals on the left, the gas spectrum on the right (they used to print over each other)
	var mins := ["MINERAL DENSITY"]
	if wts.is_empty():
		mins.append("  no solid surface to read")
	for k in wts:
		var nm: String = GameState.galaxy.minerals[k]["name"] if sci >= 2 or GameState.ship.scanner_class() >= 2 else "signal %s" % ["A", "B", "C", "D", "E", "F"][wts.keys().find(k) % 6]
		mins.append("  %-14s %s %d%%" % [nm, "█".repeat(int(round(float(wts[k]) / tot * 12.0))), int(float(wts[k]) / tot * 100.0)])
	var top := UI.label("\n".join(lines), UI.CREAM, 9)
	top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.custom_minimum_size = Vector2(426, 0)
	_place(top, Vector2(190, 14))
	_place(UI.label("\n".join(mins), UI.CREAM, 9), Vector2(190, 106))
	_place(UI.row([UI.label("How it works:", UI.PALE, 9),
		UI.help(func(): TelemetryExplain.show_card("orbit_minerals", {"rich": 0.5})),
		UI.help(func(): TelemetryExplain.show_card("spectrum", {"atmosphere": b["atmosphere"]}))]), Vector2(190, 238))
	_console()
	queue_redraw()

func _draw_spectrum(r: Rect2) -> void:
	UI.screen().draw(get_canvas_item(), r.grow(10))
	var font := get_theme_default_font()
	# visible band colours
	for i in int(r.size.x):
		var nm := 250.0 + 550.0 * i / r.size.x
		var c := Color.from_hsv(clampf((700.0 - nm) / 330.0, 0.0, 1.0) * 0.75, 0.8, 0.85) if nm > 380.0 and nm < 720.0 else Color(0.12, 0.12, 0.14)
		draw_rect(Rect2(r.position.x + i, r.end.y - 10, 1, 8), c)
	var atm: Dictionary = b["atmosphere"]
	var gases: Dictionary = TelemetryExplain.gases
	for gid in atm:
		var g: Dictionary = gases[gid]
		for nm in g["lines_nm"]:
			var x: float = r.position.x + (float(nm) - 250.0) / 550.0 * r.size.x
			var h := clampf(float(atm[gid]) / 100.0, 0.15, 1.0) * (r.size.y - 26)
			draw_line(Vector2(x, r.end.y - 12), Vector2(x, r.end.y - 12 - h), Color(g["colour"]), 2.0)
	for nm in [300, 400, 500, 600, 700, 800]:
		var x: float = r.position.x + (nm - 250.0) / 550.0 * r.size.x
		draw_string(font, Vector2(x - 8, r.end.y + 9), "%d" % nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	draw_string(font, r.position + Vector2(4, 10), "Gas spectrum (nm)" if not atm.is_empty() else "No air, so no gas spectrum", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)

# --- Landing map -------------------------------------------------------------

func _relief_tex() -> ImageTexture:
	# painted relief: the world's own colours, lit from the upper left, ice at the poles
	var cols: Array = b.get("colours", [])
	if cols.size() < 2:          # generated worlds may carry no colours: use the world's tint
		var tn := PlanetArt.tint(b)
		cols = [tn.darkened(0.3).to_html(), tn.lightened(0.2).to_html()]
	var c0 := Color(cols[0]).darkened(0.35)
	var c1 := Color(cols[1]).lightened(0.1)
	var icy := bool(b.get("polar_ice", false)) or bool(b.get("ice_caps", false))
	var img := Image.create(MAP_W, MAP_H, false, Image.FORMAT_RGB8)
	for y in MAP_H:
		for x in MAP_W:
			var v := heights[y * MAP_W + x]
			var e := heights[y * MAP_W + mini(x + 1, MAP_W - 1)]
			var s := heights[mini(y + 1, MAP_H - 1) * MAP_W + x]
			var shade := clampf(1.0 + (v - e) * 18.0 + (v - s) * 18.0, 0.55, 1.4)
			var col := c0.lerp(c1, clampf(v * 1.3 - 0.15, 0.0, 1.0))
			col = Color(col.r * shade, col.g * shade, col.b * shade)
			if icy:
				var pole := minf(float(y) / MAP_H, 1.0 - float(y) / MAP_H)
				col = col.lerp(Color(0.92, 0.95, 1.0), clampf((0.1 - pole) / 0.06, 0.0, 0.85))
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _difficulty_text() -> String:
	if NoLanding.closed(b):
		return "Closed to the lander"
	var s = GameState.ship
	var twr: float = _engine_n() / (s.total_mass_t() * 1000.0 * float(b["g_ms2"]))
	var d := PE.landing_difficulty(float(b["g_ms2"]), float(b["pressure_bar"]), twr)
	var air := "no air, no wind" if float(b["pressure_bar"]) <= 0.0 else "thin air: little braking, dusty gusts" if float(b["pressure_bar"]) < 0.1 else "thick air: slows you, wind drags you"
	return "Landing difficulty %s   (gravity %.2f m/s², engine/weight %.1f, %s)" % ["★".repeat(d) + "☆".repeat(5 - d), float(b["g_ms2"]), twr, air]

var show_minerals := false
var show_biomes := false
var bio_tex: ImageTexture
var show_contours := false
var con_tex: ImageTexture
var con_labels: Array = []      # [map pixel, "2000 m"]
var show_flow := false
var flow := {}                  # Terrain.flow_path result for the chosen site
var flow_guess := -1            # Stretch: where the player thinks heavy grains drop (path index)
const CONTOUR_M := 500.0        # a contour line every 500 m of height; a bold one every 2 km
var min_tex: ImageTexture
var liq_tex: ImageTexture
var site_info := {}
var hover_info := {}
var hover_at := Vector2(-1, -1)

func _liquid_tex() -> ImageTexture:
	# seas, lakes and lava drawn over the relief, from the same height map
	var l := Terrain.liquid(b)
	if l.is_empty():
		return null
	var sea := Terrain.sea_level(b)
	var hazy := String(b.get("world", "")) == "hazy"
	var img := Image.create(MAP_W, MAP_H, false, Image.FORMAT_RGBA8)
	var c0 := Color(l["col"])
	var c1 := Color(l["deep"])
	for y in MAP_H:
		var lv := sea
		if hazy:
			var pole := minf(float(y) / MAP_H, 1.0 - float(y) / MAP_H)
			lv += clampf((0.18 - pole) / 0.18, 0.0, 1.0) * 0.08
		for x in MAP_W:
			var v := heights[y * MAP_W + x]
			if v < lv:
				var dd := clampf((lv - v) / 0.12, 0.0, 1.0)
				img.set_pixel(x, y, Color(c0.lerp(c1, dd), 0.92))
			elif v < lv + 0.012:
				img.set_pixel(x, y, Color(c0.lightened(0.35), 0.5))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _contour_tex() -> ImageTexture:
	# a line wherever the height crosses a multiple of 500 m: close lines = steep, far apart = flat
	if heights.is_empty():
		heights = GameState.galaxy.height_map(b["id"], MAP_W, MAP_H)
	var sea := Terrain.sea_level(b)
	var img := Image.create(MAP_W, MAP_H, false, Image.FORMAT_RGBA8)
	con_labels.clear()
	for y in MAP_H - 1:
		for x in MAP_W - 1:
			var hv := heights[y * MAP_W + x]
			if hv < sea:
				continue
			var a := floori(Terrain.alt_m(hv) / CONTOUR_M)
			var r := floori(Terrain.alt_m(heights[y * MAP_W + x + 1]) / CONTOUR_M)
			var d := floori(Terrain.alt_m(heights[(y + 1) * MAP_W + x]) / CONTOUR_M)
			if a != r or a != d:
				var top := maxi(a, maxi(r, d))
				var bold := posmod(top, 4) == 0
				img.set_pixel(x, y, Color(0.25, 0.15, 0.08, 0.95) if bold else Color(0.3, 0.2, 0.1, 0.55))
				if bold and x % 40 == 7 and y % 6 == 0 and con_labels.size() < 24:
					con_labels.append([Vector2(x, y), "%d m" % (top * int(CONTOUR_M))])
	return ImageTexture.create_from_image(img)

func _hide_placer() -> bool:
	return String(GameState.story.difficulty) == "stretch" and flow_guess < 0

func _trace_flow() -> void:
	if heights.is_empty():
		heights = GameState.galaxy.height_map(b["id"], MAP_W, MAP_H)
	var start := Vector2i(clampi(int(site.x * MAP_W), 0, MAP_W - 1), clampi(int(site.y * MAP_H), 0, MAP_H - 1))
	var sea := Terrain.sea_level(b)
	flow = Terrain.flow_path(heights, MAP_W, MAP_H, start, sea if sea >= 0.0 else -1.0)

func _flow_screen(p: Vector2i) -> Vector2:
	return MAP_RECT.position + (Vector2(p) + Vector2(0.5, 0.5)) / Vector2(MAP_W, MAP_H) * MAP_RECT.size

func _flow_km(i0: int, i1: int) -> float:
	# distance along the path: each map pixel is 1/384 of the way round the world (less towards the poles)
	var km := 0.0
	var pts: Array = flow["pts"]
	var px_km := TAU * float(b["radius_m"]) / 1000.0 / MAP_W
	for i in range(i0 + 1, i1 + 1):
		var a: Vector2i = pts[i - 1]
		var c: Vector2i = pts[i]
		var lat := deg_to_rad((0.5 - float(c.y) / MAP_H) * 180.0)
		var dx := absi(c.x - a.x)
		if dx > MAP_W / 2:
			dx = MAP_W - dx
		km += Vector2(dx * cos(lat), absi(c.y - a.y)).length() * px_km
	return km

func _draw_flow_inset(pts: Array, col: Color) -> void:
	# a ×4 magnifier round the river: on the map each pixel is tens of kilometres
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in pts:
		lo = lo.min(Vector2(p))
		hi = hi.max(Vector2(p))
	if hi.x - lo.x > MAP_W / 2:
		return                                # the river wraps round the map's edge: skip the inset
	var mid := (lo + hi) * 0.5
	var half := maxf(maxf(hi.x - lo.x, hi.y - lo.y) * 0.5 + 4.0, 10.0)
	var src := Rect2(mid - Vector2(half, half), Vector2(half, half) * 2.0)
	var dst := Rect2(MAP_RECT.end.x - 104.0, MAP_RECT.position.y + 16.0, 96.0, 96.0)
	draw_rect(dst.grow(2.0), Color(0, 0, 0, 0.8))
	draw_texture_rect_region(map_tex, dst, src)
	if con_tex and show_contours:
		draw_texture_rect_region(con_tex, dst, src)
	var k := dst.size.x / src.size.x
	for i in range(1, pts.size()):
		var a := dst.position + (Vector2(pts[i - 1]) + Vector2(0.5, 0.5) - src.position) * k
		var c := dst.position + (Vector2(pts[i]) + Vector2(0.5, 0.5) - src.position) * k
		draw_line(a, c, Color(0, 0, 0, 0.6), 4.0, true)
		draw_line(a, c, col, 2.0, true)
		if i % 3 == 0:
			var d := (c - a).normalized()
			draw_colored_polygon(PackedVector2Array([c + d * 5.0, c - d * 2.0 + d.orthogonal() * 3.5, c - d * 2.0 - d.orthogonal() * 3.5]), col)
	var pl := int(flow["placer"])
	if pl >= 0 and not _hide_placer():
		draw_arc(dst.position + (Vector2(pts[pl]) + Vector2(0.5, 0.5) - src.position) * k, 5.0, 0, TAU, 16, UI.GOLD, 1.5, true)
	draw_rect(dst, Color(col, 0.8), false, 1.0)
	draw_string(get_theme_default_font(), dst.position + Vector2(3, 9), "river ×%d" % int(round(k)), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, col)

func _draw_flow(font: Font) -> void:
	var pts: Array = flow["pts"]
	var col := Color(0.2, 1.0, 1.0)
	for i in range(1, pts.size()):
		var a := _flow_screen(pts[i - 1])
		var c := _flow_screen(pts[i])
		if a.distance_to(c) < 20.0:       # skip the jump where the river wraps round the map's edge
			draw_line(a, c, Color(0, 0, 0, 0.6), 4.0, true)
			draw_line(a, c, col, 2.0, true)
			if i % 6 == 0:                 # arrowheads show which way the water runs
				var d := (c - a).normalized()
				draw_colored_polygon(PackedVector2Array([c + d * 4.0, c - d * 2.0 + d.orthogonal() * 3.0, c - d * 2.0 - d.orthogonal() * 3.0]), col)
	_draw_flow_inset(pts, col)
	var end_p := _flow_screen(pts[pts.size() - 1])
	var drop := Terrain.alt_m(heights[pts[0].y * MAP_W + pts[0].x]) - Terrain.alt_m(heights[pts[pts.size() - 1].y * MAP_W + pts[pts.size() - 1].x])
	var wet := not Terrain.liquid(b).is_empty() and String(Terrain.liquid(b)["kind"]) != "lava"
	var end_txt: String = {"sea": "reaches the sea: a delta forms", "basin": "ends in a hollow: %s" % ("a lake" if wet else "a salt flat (evaporites)"), "edge": "runs on"}[flow["end"]]
	draw_circle(end_p, 3.0, Color(0.9, 0.9, 1.0) if flow["end"] != "basin" or wet else Color(1.0, 1.0, 0.9))
	var lines := ["WATER FROM THE SITE runs %d km downhill, dropping %d m; it %s" % [int(_flow_km(0, pts.size() - 1)), int(drop), end_txt]]
	var pl := int(flow["placer"])
	if _hide_placer():
		lines.append(UI.words("Where will heavy grains drop? Click a point on the blue line."))
	elif pl >= 0:
		var pp := _flow_screen(pts[pl])
		draw_circle(pp, 3.5, UI.GOLD)
		draw_arc(pp, 6.0, 0, TAU, 16, UI.GOLD, 1.0, true)
		lines.append("Gold ring: the slope flattens %d km downstream, so the river slows and drops heavy grains (placer). Land there for dense ore." % int(_flow_km(0, pl)))
		if flow_guess >= 0:
			draw_circle(_flow_screen(pts[flow_guess]), 3.0, Color(1, 1, 1))
			lines.append("Your guess was %d km from it." % int(absf(_flow_km(0, flow_guess) - _flow_km(0, pl))))
	else:
		lines.append("No sharp change of slope on this river: no placer spot.")
	var y := MAP_RECT.end.y - 6.0 - 9.0 * (lines.size() - 1)
	draw_rect(Rect2(MAP_RECT.position.x, y - 8, MAP_RECT.size.x, 9.0 * lines.size() + 4), Color(0, 0, 0, 0.65))
	for ln in lines:
		draw_string(font, Vector2(MAP_RECT.position.x + 4, y), ln, HORIZONTAL_ALIGNMENT_LEFT, MAP_RECT.size.x - 8, 6, Color(0.75, 0.88, 1.0))
		y += 9.0

func _biome_tex() -> ImageTexture:
	# the Whittaker chart over the whole world: warmth from latitude and height (lapse rate),
	# wetness from distance to the sea and the rain belts
	if heights.is_empty():
		heights = GameState.galaxy.height_map(b["id"], MAP_W, MAP_H)
	var sea := Terrain.sea_level(b)
	var datum := Terrain.datum_h(b)
	var air := float(b.get("pressure_bar", 0.0)) > 0.01
	# distance to water on a coarse grid (cells), found by spreading out from the sea
	var gw := 96
	var gh := 48
	var dist := PackedInt32Array()
	dist.resize(gw * gh)
	var front: Array = []
	for j in gh:
		for i in gw:
			var hv := heights[int(j * MAP_H / gh) * MAP_W + int(i * MAP_W / gw)]
			var k := j * gw + i
			dist[k] = 0 if hv < sea else 999
			if hv < sea:
				front.append(k)
	while not front.is_empty():
		var nxt: Array = []
		for k in front:
			var i: int = k % gw
			var j: int = k / gw
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var ni: int = posmod(i + d[0], gw)
				var nj: int = j + d[1]
				if nj < 0 or nj >= gh:
					continue
				var nk := nj * gw + ni
				if dist[nk] > dist[k] + 1:
					dist[nk] = dist[k] + 1
					nxt.append(nk)
		front = nxt
	var img := Image.create(MAP_W, MAP_H, false, Image.FORMAT_RGBA8)
	for y in MAP_H:
		var lat := (0.5 - float(y) / MAP_H) * 180.0
		var t_lat := Terrain.lat_temp_c(b, lat)
		var belt := Terrain.rain_belt(lat)
		for x in MAP_W:
			var hv := heights[y * MAP_W + x]
			if hv < sea:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var t := t_lat
			if air:
				t -= Terrain.LAPSE_C_PER_KM * maxf(Terrain.alt_m(hv) - Terrain.alt_m(datum), 0.0) / 1000.0
			var dc := dist[int(y * gh / MAP_H) * gw + int(x * gw / MAP_W)]
			var near := 1.0 if dc <= 2 else (0.7 if dc <= 5 else (0.4 if dc <= 10 else 0.0))
			var w := clampf(0.55 * near + 0.45 * belt, 0.0, 1.0)
			img.set_pixel(x, y, Color(String(Terrain.BIOMES[Terrain.biome_id(t, w)]["col"])))
	return ImageTexture.create_from_image(img)

func _draw_biome_key(font: Font) -> void:
	var y := MAP_RECT.end.y - 4.0 - 8.0 * 11
	var x := MAP_RECT.end.x - 96.0
	draw_rect(Rect2(x - 4, y - 8, 98, 8.0 * 11 + 6), Color(0, 0, 0, 0.6))
	for id in ["rainforest", "savanna", "hot_desert", "temperate_rain", "forest", "shrubland", "grassland", "cold_desert", "taiga", "tundra", "ice"]:
		draw_rect(Rect2(x, y - 6, 6, 6), Color(String(Terrain.BIOMES[id]["col"])))
		draw_string(font, Vector2(x + 9, y), String(Terrain.BIOMES[id]["name"]), HORIZONTAL_ALIGNMENT_LEFT, 86, 6, UI.CREAM)
		y += 8.0

func _mineral_tex() -> ImageTexture:
	# orbital spectrometer map: dark blue = poor, gold = rich
	var w := 96
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for j in h:
		for i in w:
			var r: float = GameState.galaxy.richness(b["id"], Vector2((i + 0.5) / w, (j + 0.5) / h))
			var col := Color(0.1, 0.25, 0.6, 0.15).lerp(Color(1.0, 0.75, 0.2, 0.85), clampf((r - 0.3) / 0.6, 0.0, 1.0))
			img.set_pixel(i, j, col)
	return ImageTexture.create_from_image(img)

func _map_mode() -> void:
	mode = "map"
	page = "map"
	_clear_ui()
	if b.has("ruin") and site.x < 0.0:
		site = ruin_site()                   # ready to LAND by the ruin; a click chooses somewhere else
	if map_tex == null:
		if heights.is_empty():
			heights = GameState.galaxy.height_map(b["id"], MAP_W, MAP_H)
		map_tex = _relief_tex()
		liq_tex = _liquid_tex()
	var tip := UI.label("Click the map to look at a place. Nobody can land here: NO LANDING: WHY? tells you the reason." if NoLanding.closed(b) else "Click to choose a landing site. Mountains hold more ore but are hard to land and drive on.", UI.PALE, 9)
	_place(tip, Vector2(96, 4))
	_place(UI.label(_difficulty_text(), UI.GOLD, 9), Vector2(96, 14))
	_console()
	_place(UI.row([_key("MINERALS " + ("ON" if show_minerals else "OFF"), show_minerals, func():
		show_minerals = not show_minerals
		if show_minerals and min_tex == null:
			min_tex = _mineral_tex()
		_map_mode(), 96),
		UI.help(func(): TelemetryExplain.show_card("orbit_minerals", {"rich": GameState.galaxy.richness(b["id"], site) if site.x >= 0.0 else 0.5}))]), Vector2(8, 252))
	_place(_key("CONTOURS " + ("ON" if show_contours else "OFF"), show_contours, func():
		show_contours = not show_contours
		if show_contours and con_tex == null:
			con_tex = _contour_tex()
		_map_mode(), 96), Vector2(8, 192))
	_place(_key("FLOW " + ("ON" if show_flow else "OFF"), show_flow, func():
		show_flow = not show_flow
		if show_flow and site.x < 0.0:
			GameState.say("Choose a site first: FLOW traces where water from it would run.")
		_map_mode(), 96), Vector2(8, 212))
	if b.has("ruin"):
		_place(_key("★ RUIN", site == ruin_site(), func():
			site = ruin_site()
			_map_mode(), 96), Vector2(8, 172))
	if show_flow and site.x >= 0.0:
		_trace_flow()
	if Terrain.has_biomes(b):
		_place(_key("BIOMES " + ("ON" if show_biomes else "OFF"), show_biomes, func():
			show_biomes = not show_biomes
			if show_biomes and bio_tex == null:
				bio_tex = _biome_tex()
			_map_mode(), 96), Vector2(8, 232))
	if site.x >= 0.0:
		var lat := (0.5 - site.y) * 180.0
		var lon := site.x * 360.0 - 180.0
		var alt := heights[int(site.y * (MAP_H - 1)) * MAP_W + int(site.x * (MAP_W - 1))]
		_place(UI.label("Site %.1f°%s %.1f°%s   altitude %d m%s" % [absf(lat), "N" if lat >= 0 else "S", absf(lon), "E" if lon >= 0 else "W",
			int((alt - 0.5) * 8000.0), "   (polar)" if GameState.galaxy.is_polar(site) else ""], UI.GOLD, 9), Vector2(230, 256))
		var rich: float = GameState.galaxy.richness(b["id"], site)
		site_info = Terrain.classify(b, site)
		_place(UI.label("Mineral reading here: %s (%d%%)" % [["very poor", "poor", "fair", "good", "rich"][clampi(int(rich * 5.0), 0, 4)], int(rich * 100.0)], UI.CREAM, 9), Vector2(230, 268))
		var bio := Terrain.biome(b, site, site_info)
		var tl := UI.label("%s: %s%s" % [site_info["name"], site_info["text"], ("\nBiome: %s (%d °C, wetness %d%%)" % [bio["name"], int(round(float(bio["temp_c"]))), int(float(bio["wet"]) * 100.0)]) if not bio.is_empty() else ""], UI.DANGER if site_info["cls"] == "sea" else UI.PALE, 7)
		tl.custom_minimum_size = Vector2(200, 0)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_place(tl, Vector2(430, 252))
		assay_txt = _assay_line()
	queue_redraw()

var assay_txt := ""

func _assay_line() -> String:
	# class 4 neutron spectrometer: purity of the ore here, read from orbit (pure = tonnes × purity);
	# class 5 gamma-ray mapper also names the rare metals (each element glows at its own gamma energy)
	var s = GameState.ship
	if not s.assay_scan():
		return ""
	var deps: Array = GameState.galaxy.site_deposits(b["id"], site, 512.0, 512.0)
	if deps.is_empty():
		return "Assay: no ore here"
	var tot := 0.0
	var pure := 0.0
	var rare := 0
	for d in deps:
		tot += float(d["tonnes"])
		pure += float(d["tonnes"]) * float(d["purity"])
		if String(d["id"]) in ["platinum", "iridium", "rift_crystal"]:
			rare += 1
	var out := "Assay: %.1f t ore × %d%% average purity = %.1f t pure" % [tot, int(round(pure / tot * 100.0)), pure]
	if s.rare_scan():
		out += "   Rare: %s" % (("%d deposit%s" % [rare, "" if rare == 1 else "s"]) if rare > 0 else "none")
	return out

func _gui_input(event: InputEvent) -> void:
	if mode == "map" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if MAP_RECT.has_point(event.position):
			# Stretch: the first click on the traced river is a guess at where the heavy grains drop
			if show_flow and _hide_placer() and flow_guess < 0 and not flow.is_empty():
				var best := -1
				var bd := 9.0
				for i in (flow["pts"] as Array).size():
					var dd: float = _flow_screen(flow["pts"][i]).distance_to(event.position)
					if dd < bd:
						bd = dd
						best = i
				if best >= 0:
					flow_guess = best
					queue_redraw()
					return
			site = (event.position - MAP_RECT.position) / MAP_RECT.size
			flow_guess = -1
			_map_mode()

# --- Entry: set the angle and braking before the lander drops out of orbit -----
# The lander leaves orbit at orbital speed. A shallow angle gives the air and the
# engine more time to slow you (but too shallow skips off the air); a steep angle is
# quick but arrives fast and hot. Heavier landers keep more speed (bigger momentum
# for the same drag) and get less push from the same engine.

const ENTRY_CD := 1.7          # heat shield (aeroshell) during entry
const ENTRY_AREA := 80.0
const HANDOVER_M := 2100.0       # you take over here: where Perseverance let go of its parachute (JPL)
const BOOSTER_TO := 90.0         # m/s: the landing boosters bring you to this by the hand-over, whatever you carry
const BRAKE_MIN := 6.0           # m/s²: ... and then top the engine up, so a burn slows you by up to this
const BRAKE_X := 2.0             # but never to more than twice your own engine
var entry_angle := 3.0
var entry_throttle := 1.0
var use_chute := true
var plan: Dictionary = {}
var approach: Control          # the space and parachute steps, while they run
var warp := 1                  # time warp for the high, dull part of the descent
var dust: Array = []           # {x, alt, vx, vy, life} kicked up by the engine and the landing
var leg_c := 0.0               # how far the landing legs are squashed (px)
var leg_v := 0.0
var since_touch := -1.0

func _entry_params(angle: float, thr: float, chute: bool) -> Dictionary:
	var s = GameState.ship
	return {"g": float(b["g_ms2"]), "radius_m": float(b["radius_m"]), "rho0": float(b["rho"]), "scale_h": _scale_h(),
		"mass_kg": s.total_mass_t() * 1000.0, "fuel_kg": s.fuel_t * 1000.0, "cd": ENTRY_CD, "area_m2": ENTRY_AREA,
		"thrust_n": s.retro_thrust_kn() * 1000.0, "ve": s.RETRO_VE, "angle_deg": angle, "throttle": thr,
		"handover_m": HANDOVER_M, "chute": chute and float(b["rho"]) > 0.0 and s.has_chute(), "chute_cda": s.chute_cda(), "booster_to": booster_to()}

func _scale_h() -> float:
	var temp_k := 273.15 + (float(b["temp_min_c"]) + float(b["temp_max_c"])) * 0.5
	return PE.scale_height_m(temp_k, PE.molar_mass_kg(b["atmosphere"]), float(b["g_ms2"])) if float(b["rho"]) > 0.0 else 1.0e9

func _entry_mode() -> void:
	# LAND: the way down starts (src/scenes/Approach.gd), then the lander game takes over at HANDOVER_M
	mode = "entry"
	page = "entry"
	_clear_ui()
	approach = Approach.new()
	auto_down = false
	approach.setup(self)
	approach.arrived.connect(_finish_entry)
	approach.left.connect(_map_mode)
	ui_root.add_child(approach)
	queue_redraw()

func _safe(e: Dictionary) -> bool:
	return e["outcome"] == "ok" and float(e["speed"]) <= 150.0 and float(e["peak_q_kw"]) <= GameState.ship.heat_limit_kw() \
		and float(e["peak_g"]) <= 8.0 and float(e["fuel_used_kg"]) < GameState.ship.fuel_t * 1000.0 - 1.0

func _entry_chance() -> int:
	# Monte Carlo: fly the plan again with small errors in angle, air and engine
	var ok := 0
	for i in chance_runs:
		var p := _entry_params(entry_angle + [-0.4, 0.4, 0.0][i % 3] * (1.0 + i / 6), entry_throttle, use_chute)
		p["rho0"] = float(p["rho0"]) * [1.0, 0.8, 1.25, 0.9][i % 4]
		p["thrust_n"] = float(p["thrust_n"]) * [1.0, 0.95, 1.0, 0.92][(i / 3) % 4]
		if _safe(PE.entry_sim(p)):
			ok += 1
	return int(round(100.0 * ok / chance_runs))

func _entry_verdicts() -> Array:
	# [text, colour] warnings for the current plan
	var out := []
	var s = GameState.ship
	if plan["outcome"] == "skip":
		out.append(["Too shallow: skips off the air back to orbit", UI.DANGER])
	elif plan["outcome"] == "orbit":
		out.append(["Too shallow: never comes down", UI.DANGER])
	if float(plan["peak_q_kw"]) > s.heat_limit_kw():
		out.append(["Heat shield overload — hull damage", UI.DANGER])
	elif float(plan["peak_q_kw"]) > s.heat_limit_kw() * 0.5:
		out.append(["Hot entry — heat shield working hard", UI.GOLD])
	if float(plan["peak_g"]) > 8.0:
		out.append(["%.0f g — crew injuries" % float(plan["peak_g"]), UI.DANGER])
	if float(plan["fuel_used_kg"]) >= s.fuel_t * 1000.0 - 1.0:
		out.append(["Fuel runs out on the way down!", UI.DANGER])
	var sp := float(plan["speed"])
	if sp > 300.0:
		out.append(["Arrives at %d m/s — far too fast to land" % int(sp), UI.DANGER])
	elif sp > 140.0:
		out.append(["Arrives fast (%d m/s) — hard to stop" % int(sp), UI.GOLD])
	else:
		out.append(["Arrival speed %d m/s — good" % int(sp), UI.LOGO])
	return out

func _auto_plan() -> void:
	# the ship's computer tries every setting and picks the cheapest safe one
	var cands := []
	var pick := [entry_angle, entry_throttle, use_chute]
	var s = GameState.ship
	for ang in [1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0]:
		for thr in [0.0, 0.25, 0.5, 0.75, 1.0]:
			for ch in ([true, false] if float(b["rho"]) > 0.0 and s.has_chute() else [false]):
				var e := PE.entry_sim(_entry_params(ang, thr, ch))
				var score := float(e["fuel_used_kg"]) / 1000.0 + float(e["booster_dv"]) * 0.01 + maxf(0.0, float(e["speed"]) - 110.0) * 0.3
				score += maxf(0.0, float(e["peak_q_kw"]) - 300.0) * 0.05 + maxf(0.0, float(e["peak_g"]) - 5.0) * 4.0
				if ch:
					score -= 1.5                   # with air, the parachute is part of the way down
				if e["outcome"] != "ok" or float(e["fuel_used_kg"]) >= s.fuel_t * 1000.0 - 1.0:
					score += 1000.0
				cands.append([score, ang, thr, ch])
	cands.sort_custom(func(x, y): return x[0] < y[0])
	var best_c := -10                     # even with no safe plan, take the least bad one
	for c in cands.slice(0, 8):
		entry_angle = c[1]
		entry_throttle = c[2]
		use_chute = c[3]
		var ch_pc := _entry_chance()
		if ch_pc > best_c + 5:   # more safety wins; ties go to the cheaper plan
			best_c = ch_pc
			pick = [c[1], c[2], c[3]]
	entry_angle = pick[0]
	entry_throttle = pick[1]
	use_chute = pick[2]
	plan = PE.entry_sim(_entry_params(entry_angle, entry_throttle, use_chute))
	chance = maxi(best_c, 0)
	print("PLAN %s angle %.1f throttle %.2f chute %s chance %d" % [b["id"], entry_angle, entry_throttle, use_chute, best_c])

func _finish_entry(res: Dictionary) -> void:
	# the approach is over: what was really flown decides the heat, the load, the fuel and the speed
	var s = GameState.ship
	plan = res["plan"]
	approach = null
	var q := float(plan["peak_q_kw"])
	if q > s.heat_limit_kw():
		s.damage((q - s.heat_limit_kw()) / 20.0)
		s.hull = maxf(5.0, s.hull)
		GameState.say("Heat shield overloaded on entry (%d kW/m²) — hull damaged." % int(q))
	if float(plan["peak_g"]) > 8.0:
		s.damage(10.0)
		s.hull = maxf(5.0, s.hull)
		GameState.say("%.0f g on entry — the crew are shaken and the frame strained." % float(plan["peak_g"]))
	if float(plan.get("booster_dv", 0.0)) > 1.0:
		GameState.say("The landing boosters took off %d m/s that the air and your engine could not. You have %d m/s left to stop." % [int(plan["booster_dv"]), int(plan["speed"])])
	_descent_mode(float(res["off_m"]), float(res["vx"]))

# --- Descent: a 2D gravity lander game ----------------------------------------
# It starts at HANDOVER_M in real time with two views (owner, 22 Dec): the lander from the side
# (only sky at first) and the floor straight below; both zoom in until the ground comes up.
# The world is 12 km wide. Steer onto the gold pad:
# tilt with Left/Right, fire the engine with Up/W/Space. Gravity pulls harder on
# bigger worlds; air adds drag (helps slow you) and wind gusts (push you off course).

const WORLD_M := 12000.0
const LANDER_VIEW := Rect2(6, 40, 330, 222)
const FLOOR_VIEW := Rect2(342, 40, 292, 222)
var kz := 0.14               # lander view: pixels per metre, slowly zooming in on the way down
var ref_alt := 0.0           # the ground height the view hangs on (smoothed over the bumps)
var view_side: Control
var sky_top := Color(0, 0, 0, 0)
var view_floor: Control
const N_PTS := 481
const FOOT := 150.0          # distance between the lander's outer feet (m)
const SAFE_SLOPE := 8.0      # degrees: settles fine
const MAX_SLOPE := 16.0      # degrees: the legs cope; steeper = hard landing
const TIP_SLOPE := 32.0      # degrees: tips over
var terrain := PackedFloat32Array()
var zones: Array = []        # safe stretches found by the landing radar: [{a, b}] in metres
var target := 2100.0
var target_half := 50.0
var settled := false
var rot_hold := 0
var wind := 0.0
var result := ""
var scale_h := 1.0e9
var rho_now := 0.0
var cam_x := 0.0
# a crash: the lander tumbles, sparks fly, then a CRASH card explains why and offers a choice
const SAFE_DOWN := 5.0       # m/s: a soft landing is slower than this
const SAFE_SIDE := 4.0       # m/s sideways
const SAFE_TILT := 18.0      # degrees from upright
const CRASH_DOWN := 14.0     # beyond these it is a crash, not just a hard landing
const CRASH_SIDE := 11.0
const CRASH_TILT := 45.0
# With your hands off the tilt, the computer levels the lander and its side jets ease off the slide (owner, 28 Dec:
# "crashed on Europa because of a small angle"). [radians a second, m/s²]
const STEADY := {"support": [1.6, 3.0], "core": [1.2, 1.8], "stretch": [0.6, 0.6]}
const RETRY_FUEL_T := 0.3    # the lander climbs back to the hand-over point to try again
var crash_t := -1.0
var crash_box: Control
var guide_box: Control
var st0 := {}                # the descent's start, for RETRY
var spin := 0.0              # the wreck's tumble (rad/s)
var sparks: Array = []
var crash_info := {}
var retries := 0

func _ground_at(x: float) -> float:
	var f := clampf(x / WORLD_M, 0.0, 1.0) * (N_PTS - 1)
	var i := mini(int(f), N_PTS - 2)
	return lerpf(terrain[i], terrain[i + 1], f - i)

func _slope_deg(x: float) -> float:
	var hl := _ground_at(x - FOOT * 0.5)
	var hr := _ground_at(x + FOOT * 0.5)
	return rad_to_deg(atan(absf(hr - hl) / FOOT))

func _rough_m(x: float) -> float:
	# biggest bump under the lander compared with a straight line between its feet
	var hl := _ground_at(x - FOOT * 0.5)
	var hr := _ground_at(x + FOOT * 0.5)
	var worst := 0.0
	for k in range(1, 6):
		var f := k / 6.0
		worst = maxf(worst, absf(_ground_at(x - FOOT * 0.5 + FOOT * f) - lerpf(hl, hr, f)))
	return worst

func _twr() -> float:
	var s = GameState.ship
	return _engine_n() / (s.total_mass_t() * 1000.0 * float(b["g_ms2"]))

func _build_terrain() -> void:
	# Procedural: every world and every site gives different ground. Rugged everywhere,
	# with a few naturally flat stretches (crater floors, lava plains, ice sheets).
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%.3f:%.3f" % [b["id"], site.x, site.y])
	var raw: PackedFloat32Array = GameState.galaxy.local_heights(b["id"], site, N_PTS, 1)
	var mean := 0.0
	for v in raw:
		mean += v
	mean /= N_PTS
	# smaller worlds keep steeper, rougher ground (weaker gravity, no air to wear it down)
	var rugged := clampf(1.6 - float(b["g_ms2"]) / 8.0, 0.8, 1.5) * (0.85 if float(b["pressure_bar"]) > 0.0 else 1.0)
	var tinfo := Terrain.classify(b, site)
	rugged *= maxf(float(tinfo["rough"]), 0.5)        # mountains are rough, plains and shores smooth
	terrain.resize(N_PTS)
	for i in N_PTS:
		terrain[i] = (raw[i] - mean) * 1100.0 * rugged
	for pass_i in 2:
		var sm := terrain.duplicate()
		for i in range(1, N_PTS - 1):
			sm[i] = (terrain[i - 1] + 2.0 * terrain[i] + terrain[i + 1]) * 0.25
		terrain = sm
	for i in N_PTS:   # boulders and small craters
		terrain[i] = clampf(terrain[i] + rng.randf_range(-6.0, 6.0) * rugged, -130.0, 180.0)
	# 1-4 flat stretches, some of them slightly tilted
	var n := rng.randi_range(4, 8)
	match String(tinfo["cls"]):
		"mountains": n = rng.randi_range(2, 3)
		"hills": n = rng.randi_range(3, 5)
		"plains", "shore": n = rng.randi_range(6, 9)
	for z in n:
		var c := rng.randf_range(1500.0, WORLD_M - 600.0)
		var half := rng.randf_range(90.0, 220.0)
		var tilt := 0.0 if z == 0 else rng.randf_range(-9.0, 9.0)
		var h0 := _ground_at(c)
		for i in N_PTS:
			var x := WORLD_M * i / (N_PTS - 1)
			var d := absf(x - c)
			var flat := h0 + tan(deg_to_rad(tilt)) * (x - c) + rng.randf_range(-0.6, 0.6)
			if d <= half:
				terrain[i] = flat
			elif d <= half + 120.0:
				terrain[i] = lerpf(flat, terrain[i], (d - half) / 120.0)
	_find_zones()

func _find_zones() -> void:
	# the landing radar: stretches where the slope and bumps under all four feet are safe
	zones.clear()
	var start := -1.0
	var x := FOOT
	while x <= WORLD_M - FOOT:
		var ok := _slope_deg(x) <= SAFE_SLOPE and _rough_m(x) <= 4.0
		if ok and start < 0.0:
			start = x
		if (not ok or x + 10.0 > WORLD_M - FOOT) and start >= 0.0:
			if x - start >= 30.0:
				zones.append({"a": start, "b": x})
			start = -1.0
		x += 10.0
	# demo pilot aims for a wide safe stretch a bit beyond where it can stop
	var best := -1.0e9
	var vx0 := absf(float(st.get("vx", 40.0)))
	var a_h := maxf(GameState.ship.retro_thrust_kn() * 1000.0 / (GameState.ship.total_mass_t() * 1000.0) * 0.6, 1.0)
	var aim := float(st.get("x", 600.0)) + vx0 * vx0 / (2.0 * a_h) + 500.0
	for z in zones:
		var w := float(z["b"]) - float(z["a"])
		var c := (float(z["a"]) + float(z["b"])) * 0.5
		var score := w * 2.0 - absf(c - aim) * 0.3
		if score > best:
			best = score
			target = c
			target_half = w * 0.5

func _descent_mode(off_m: float = -260.0, vx: float = 0.0) -> void:
	mode = "descent"
	landed = false
	result = ""
	dust.clear()
	leg_c = 0.0
	leg_v = 0.0
	since_touch = -1.0
	_clear_ui()
	settled = false
	var s = GameState.ship
	scale_h = _scale_h()
	if plan.is_empty():
		plan = PE.entry_sim(_entry_params(entry_angle, entry_throttle, use_chute))
	# the lander arrives from the entry with its speed and lighter by the fuel it burned
	s.fuel_t = maxf(0.0, s.fuel_t - float(plan["fuel_used_kg"]) / 1000.0)
	st = {"x": 4000.0, "alt": HANDOVER_M, "vx": 0.0, "vy": -float(plan["speed"]), "angle": 0.0,
		"mass_kg": s.total_mass_t() * 1000.0, "fuel_kg": s.fuel_t * 1000.0, "drag_n": 0.0}
	crash_t = -1.0
	spin = 0.0
	sparks.clear()
	crash_box = null
	_build_terrain()
	# where you let go of the parachute, measured from the pad
	st["x"] = clampf(target + off_m, 200.0, WORLD_M - 200.0)
	st["vx"] = clampf(vx, -30.0, 30.0)
	st["alt"] = _contact_h(target) + HANDOVER_M
	rho_now = PE.rho_at(float(b["rho"]), HANDOVER_M, scale_h) if float(b["rho"]) > 0.0 else 0.0
	st0 = st.duplicate()
	_view_reset()
	GameState.notify()
	_descent_controls()
	if not auto_down and _want_guide():
		_show_guide()

func guide_quiet() -> bool:
	return mode == "descent" or (mode == "entry" and approach != null and approach.step != "ready")

## Touch, on the way down: a stick to tilt and a big BURN, because both thumbs work at once there.
## (Two of the scene's own buttons cannot be held together by touch: the second finger let go of the
## first, so BURN died whenever you tilted. 22 Dec audit.)
func touch_controls() -> Dictionary:
	if mode == "entry" and approach != null:
		return approach.touch_controls()
	if mode == "descent" and not landed and not auto_down and guide_box == null and crash_box == null:
		return {"stick": "h", "primary": ["BURN", KEY_SPACE]}
	return {}

func _view_reset() -> void:
	ref_alt = _contact_h(float(st["x"]))
	kz = _zoom_for(float(st["alt"]) - ref_alt)

func _zoom_for(h: float) -> float:
	return lerpf(0.36, 0.14, pow(clampf(h / 1400.0, 0.0, 1.0), 0.7))

func _descent_controls() -> void:
	view_side = _view(LANDER_VIEW, _draw_side)
	view_floor = _view(FLOOR_VIEW, _draw_floor)
	# the buttons say what they do: hold LEFT / RIGHT to tilt, hold BURN to fire the engine
	var none := func(): pass
	var reach := maxf(0.0, TouchPad.px(48.0) - UI.SLIM_H - 4.0) if TouchPad.active else 0.0
	var left := UI.slim("◀ LEFT", none, 58)
	left.button_down.connect(func(): rot_hold = -1)
	left.button_up.connect(func(): rot_hold = 0)
	var hold := UI.slim("BURN", none, 90, true)
	hold.button_down.connect(func(): burn_hold = true)
	hold.button_up.connect(func(): burn_hold = false)
	var right := UI.slim("RIGHT ▶", none, 58)
	right.button_down.connect(func(): rot_hold = 1)
	right.button_up.connect(func(): rot_hold = 0)
	for k in [left, hold, right]:
		k.visible = not TouchPad.active      # the pad has them
	var row := UI.row([left, hold, right,
		UI.slim("falling ?", func(): TelemetryExplain.show_card("descent", {"rho": rho_now, "v": float(st["vy"]), "mass_kg": float(st["mass_kg"]), "g_ms2": float(b["g_ms2"])}), 56, false, reach),
		UI.slim("engine ?", func(): TelemetryExplain.show_card("twr", {"thrust_kn": _engine_n() / 1000.0, "mass_t": float(st["mass_kg"]) / 1000.0, "g_ms2": float(b["g_ms2"])}), 56, false, reach),
		UI.slim("radar ?", func(): TelemetryExplain.show_card("radar", {"foot": FOOT}), 52, false, reach)])
	_place(row, Vector2(126 if TouchPad.active else 8, UI.BAR.position.y + (UI.BAR.size.y - UI.SLIM_H) * 0.5))

func _view(r: Rect2, cb: Callable) -> Control:
	var v := Control.new()
	v.size = r.size
	v.clip_contents = true
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.texture_repeat = CanvasItem.TEXTURE_REPEAT_MIRROR      # some of the ground pictures do not tile
	v.draw.connect(cb.bind(v))
	_place(v, r.position)
	return v

func _want_guide() -> bool:
	# the first descent shows what each control does (not in recorded demos or test runs)
	var args := OS.get_cmdline_user_args()
	if "--surfdemo" in args or "--noguide" in args or "--autoplay" in args:
		return false
	return not GameState.story.flags.has("seen_lander_guide")

func _show_guide() -> void:
	var tier := String(GameState.story.difficulty)
	var lines := [
		"BURN (hold, or ▲ / W / Space): fires the engine. It pushes up through the lander's legs,",
		"   so while you are upright it slows your fall.",
		"◀ LEFT / RIGHT ▶ (hold, or A / D): tilts the lander. Tilted, a burn also pushes you sideways:",
		"   tilt against a drift and burn to stop it. Let go and it levels itself.",
		"Fly to the gold PAD. Low down, the radar paints flat ground green.",
		"Touch down slower than %d m/s down and %d m/s sideways, less than %d° from upright." % [int(SAFE_DOWN), int(SAFE_SIDE), int(SAFE_TILT)],
		"   The readout turns green when you are safe, amber when it will hurt, red for a crash.",
	]
	if tier == "support":
		lines.append("When BURN NOW flashes, hold BURN until you are slow.")
	else:
		lines.append("A burn slows you when engine/weight is above 1: a = T ÷ m − g (%.2f m/s² here)." % maxf(0.0, _spare_push()))
	if _engine_n() > GameState.ship.retro_thrust_kn() * 1001.0:
		lines.append("You are heavy: the landing boosters push along with your engine whenever you burn.")
	if TouchPad.active:
		lines[0] = "BURN (hold): fires the engine. It pushes up through the lander's legs,"
		lines[2] = "The stick (push left or right): tilts the lander. Tilted, a burn also pushes you sideways:"
	guide_box = _card("LANDING THE LANDER", lines, [["START DESCENT", func():
		GameState.story.flags["seen_lander_guide"] = true
		if guide_box:
			guide_box.queue_free()
		guide_box = null]])

func _card(title: String, lines: Array, buttons: Array, title_col: Color = UI.GOLD) -> Control:
	# a panel in the middle of the descent view: a title, lines of text, a row of buttons
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.screen())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	pc.add_child(vb)
	vb.add_child(UI.label(title, title_col, 14))
	for ln in lines:
		var l := UI.label(String(ln), UI.CREAM, 8)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(426, 0)
		vb.add_child(l)
	var btns := []
	for bt in buttons:
		btns.append(UI.button(String(bt[0]), bt[1], 110))
	vb.add_child(UI.row(btns))
	pc.position = Vector2(94, 40)           # over the views; the numbers below stay readable
	pc.custom_minimum_size = Vector2(452, 0)
	pc.add_to_group("pad_menu")
	ui_root.add_child(pc)
	return pc
var demo_step := 0
func _demo() -> void:
	var k := 0.3 if "--quickland" in OS.get_cmdline_user_args() else 1.0   # --quickland: straight to the landing
	if "--outpost" in OS.get_cmdline_user_args() and b.has("station"):    # demo: open the outpost and stay
		if demo_step == 0 and t > 1.0:
			demo_step = 99
			GameState.ship.hull = 70.0
			GameState.ship.fuel_t = 18.0
			GameState.ship.add_cargo("water_ice", 4.0, 0.9)
			GameState.ship.add_cargo("olivine", 3.0, 0.8)
			_outpost()
		return
	if "--descentnow" in OS.get_cmdline_user_args() and demo_step == 0:     # stills of the lander game
		demo_step = 5
		_entry_mode()
		approach.skip_down()
		return
	if demo_step == 0 and t > 3.0 * k:
		demo_step = 1; _analyse_mode()
	elif demo_step == 1 and t > 6.0 * k:
		demo_step = 2; site = Vector2(0.42, 0.08); show_minerals = true; min_tex = _mineral_tex()
		if "--biomes" in OS.get_cmdline_user_args() and Terrain.has_biomes(b):   # the BIOMES layer instead
			site = Vector2(0.3, 0.42); show_minerals = false; show_biomes = true; bio_tex = _biome_tex()
		if "--geomap" in OS.get_cmdline_user_args():     # contours and a river traced from high ground
			var best := -1.0
			for kk in 300:
				var sp := Vector2(fposmod(kk * 0.618034, 1.0), 0.25 + 0.5 * fposmod(kk * 0.7548777, 1.0))
				var hv := Terrain.site_h(b, sp)
				if hv > best:
					best = hv
					site = sp
			show_minerals = false; show_contours = true; con_tex = _contour_tex(); show_flow = true
		_map_mode()
	elif demo_step == 2 and t > 8.5 * k:
		demo_step = 5
		_entry_mode()
		if k < 1.0:
			approach.skip_down()
		else:
			approach.computer(true)
	elif demo_step == 5 and mode == "descent" and "--crashdemo" in OS.get_cmdline_user_args() and retries == 0:
		# the recorded crash: no burn at all, then the CRASH card, then RETRY
		if crash_box != null and crash_t > 5.0:
			retry_descent()
	elif demo_step == 5 and mode == "descent" and not landed:
		_autopilot()

var computer_flies := false    # the recorded demo pilot steers with the same keys, and wants no help
func _autopilot() -> void:
	computer_flies = true
	# demo pilot: fly across, hover once low, settle straight down on the radar's safe ground.
	# Its braking uses the real spare thrust, so it adapts to each world's gravity.
	var x := float(st["x"])
	var vx := float(st["vx"])
	var hg := _contact_h(target)
	for k in 10:   # look ahead along the flight path for rising ground
		hg = maxf(hg, _contact_h(x + vx * 0.8 * k))
	var dx := target - x
	# while still far from the pad, hold some height over the hills (less as it gets close)
	var h := float(st["alt"]) - hg - minf(170.0, absf(dx) * 0.1)
	if absf(dx) < maxf(10.0, target_half * 0.4) and absf(vx) < 2.0 and _slope_deg(x) <= SAFE_SLOPE and _rough_m(x) <= 4.0:
		settled = true
	var settle := settled
	var vx_t := signf(dx) * minf(80.0, sqrt(2.0 * 1.0 * absf(dx)))
	# weak gravity = lots of spare thrust, so lean further over to brake without climbing
	var lean := clampf(acos(minf(1.0, 1.3 / _twr())), 0.5, 1.2)
	var ang_t := clampf((vx_t - vx) * 0.08, -lean, lean)
	if settle:
		ang_t = clampf(-vx * 0.08, -0.25, 0.25)
	var ang := float(st["angle"])
	rot_hold = 0 if absf(ang_t - ang) < 0.04 else (1 if ang_t > ang else -1)
	var a_net := maxf(_spare_push(), 0.5)
	var vy_t := -(2.0 + sqrt(2.0 * a_net * 0.45 * maxf(h, 0.0)))
	if h < 90.0 and not settle:
		vy_t = 0.5 if h > 0.0 else 4.0
	if "--aptrace" in OS.get_cmdline_user_args() and int(t * 30.0) % 60 == 0:
		print("AP w=%d t=%.0f x=%.0f h=%.0f vx=%.1f vy=%.1f ang=%.2f burn=%s target=%.0f" % [warp, t, x, h, vx, float(st["vy"]), ang, str(burn_hold), target])
	var steer := absf(vx_t - vx) > (2.0 if h < 90.0 else 4.0) and not settle
	burn_hold = float(st["vy"]) < vy_t or (steer and float(st["vy"]) < (2.0 if h < 90.0 else -6.0))

func _keys_burn() -> bool:
	return burn_hold or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)

func _contact_h(x: float) -> float:
	return maxf(_ground_at(x), maxf(_ground_at(x - FOOT * 0.5), _ground_at(x + FOOT * 0.5)))

func _process(delta: float) -> void:
	t += delta
	if "--surfdemo" in OS.get_cmdline_user_args():
		_demo()
	_scoop_step(delta)
	if mode != "descent":
		queue_redraw()
	if mode == "descent":
		_update_view(delta)
		_update_dust(delta)
		_update_crash(delta)
	if mode != "descent" or landed or guide_box != null:
		if landed:
			since_touch += delta
		if mode == "descent":
			queue_redraw()                   # the guide card waits; the wreck still tumbles
		return
	if auto_down:
		_auto_step(delta)
		return
	var s = GameState.ship
	# real time all the way, except a long slow fall (thick air or almost no gravity) with the engine off
	var h0 := float(st["alt"]) - _contact_h(float(st["x"]))
	var left_s := _fall_s(h0)
	warp = 1 if h0 < 250.0 or _keys_burn() else (4 if left_s > 70.0 else (2 if left_s > 40.0 else 1))
	var sim_dt := delta * warp
	var rot := rot_hold
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): rot = -1
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): rot = 1
	var js: Vector2 = Pad.stick()
	var near := clampf(1.0 - h0 / 60.0, 0.0, 1.0)              # close to the ground it will not lean right over
	if js != Vector2.ZERO:                                     # a controller: it leans as far as the stick is pushed
		st["angle"] = move_toward(float(st["angle"]), clampf(js.x if absf(js.x) > 0.15 else 0.0, -1.0, 1.0) * lerpf(0.8, 0.35, near), 1.6 * delta)
		rot = 1 if absf(js.x) > 0.15 else 0
	else:
		st["angle"] = clampf(float(st["angle"]) + rot * 1.1 * delta, -1.2, 1.2)
	if rot == 0 and not computer_flies:
		var steady: Array = STEADY.get(String(GameState.story.difficulty), STEADY["core"])
		st["angle"] = move_toward(float(st["angle"]), 0.0, float(steady[0]) * delta)
		if h0 < 900.0:
			st["vx"] = move_toward(float(st["vx"]), 0.0, float(steady[1]) * delta)
	var burn := _keys_burn()
	var thrust: float = _engine_n() if burn else 0.0
	wind = PE.gust_ms(float(b["pressure_bar"]), t)
	# the air gets thinner the higher you are (scale height); the map's datum is 0 m
	rho_now = PE.rho_at(float(b["rho"]), maxf(float(st["alt"]), 0.0), scale_h)
	var steps := 4 * warp
	for i in steps:
		st = PE.lander_step(st, sim_dt / steps, float(b["g_ms2"]), thrust, rho_now, CD, AREA, s.RETRO_VE * maxf(1.0, thrust / (s.retro_thrust_kn() * 1000.0)), wind)      # the boosters bring their own propellant
	# the engine blast kicks up dust once it is close to the ground
	if burn and s.fuel_t > 0.0 and h0 < 70.0:
		var n := int(ceil((70.0 - h0) / 12.0))
		for i in n:
			_dust_puff(float(st["x"]), 1.0 - h0 / 70.0)
	if float(st["x"]) < 60.0 or float(st["x"]) > WORLD_M - 60.0:
		st["x"] = clampf(float(st["x"]), 60.0, WORLD_M - 60.0)
		st["vx"] = 0.0
	s.fuel_t = float(st["fuel_kg"]) / 1000.0
	var h := float(st["alt"]) - _contact_h(float(st["x"]))
	GameState.notify()
	queue_redraw()
	if h <= 0.0:
		st["alt"] = _contact_h(float(st["x"]))
		_touchdown()

func _fall_s(h: float) -> float:
	# seconds to the ground if you just let go
	var g := maxf(float(b["g_ms2"]), 0.05)
	var v := maxf(0.0, -float(st["vy"]))
	var free := (sqrt(v * v + 2.0 * g * maxf(h, 0.0)) - v) / g
	var vt := PE.terminal_velocity(float(st["mass_kg"]), g, rho_now, CD, AREA) if rho_now > 0.0 else 1.0e9
	return maxf(free, h / maxf(vt, 0.1))

func _update_view(delta: float) -> void:
	var g := _contact_h(float(st["x"]))
	ref_alt = lerpf(ref_alt, g, 1.0 - exp(-2.5 * delta))
	kz = lerpf(kz, _zoom_for(float(st["alt"]) - g), 1.0 - exp(-2.0 * delta))
	cam_x = float(st["x"])

func dust_colour() -> Color:
	var cols: Array = b.get("colours", [])
	return (Color(cols[0]) if not cols.is_empty() else Color(0.6, 0.55, 0.5)).lerp(Color(0.8, 0.76, 0.68), 0.45)

func _dust_puff(x: float, strength: float) -> void:
	var side := -1.0 if randf() < 0.5 else 1.0
	# the blast throws dust out fast (Apollo saw ejecta at hundreds of m/s); this view is 5 m per pixel
	var sp := randf_range(110.0, 320.0) * (0.4 + strength)
	dust.append({"x": x + side * randf_range(10.0, 60.0), "alt": _ground_at(x) + randf_range(0.0, 10.0),
		"vx": side * sp, "vy": randf_range(10.0, 60.0) * (0.4 + strength), "life": randf_range(0.8, 1.8), "r": randf_range(1.2, 2.6) * (1.0 + 0.6 * strength)})
	if dust.size() > 260:
		dust.pop_front()

func _update_dust(delta: float) -> void:
	# in vacuum the grains fly in clean arcs and drop; in air they slow and hang as a cloud
	var air := float(b["rho"]) > 0.0
	var gv := float(b["g_ms2"])
	for d in dust:
		d["life"] = float(d["life"]) - delta
		if air:
			d["vx"] = float(d["vx"]) * exp(-delta * 1.3) + wind * delta * 0.6
			d["vy"] = float(d["vy"]) * exp(-delta * 1.3) - gv * 0.1 * delta
			d["r"] = float(d["r"]) + delta * 4.0
		else:
			d["vy"] = float(d["vy"]) - gv * delta * 4.0
		d["x"] = float(d["x"]) + float(d["vx"]) * delta
		d["alt"] = maxf(float(d["alt"]) + float(d["vy"]) * delta, _ground_at(float(d["x"])) - 1.0)
	dust = dust.filter(func(d): return float(d["life"]) > 0.0)
	# the landing legs: a damped spring that settles a little squashed under the lander's weight
	if landed:
		var rest := 2.0
		var acc := -260.0 * (leg_c - rest) - 16.0 * leg_v
		leg_v += acc * delta
		leg_c = clampf(leg_c + leg_v * delta, 0.0, 9.0)

func _touchdown() -> void:
	landed = true
	burn_hold = false
	warp = 1
	since_touch = 0.0
	var s = GameState.ship
	var vy := absf(float(st["vy"]))
	leg_v = 30.0 + vy * 14.0                     # the legs squash harder the faster you land
	for i in 80:
		_dust_puff(float(st["x"]), 1.3)
	var vx := absf(float(st["vx"]))
	var tilt := absf(rad_to_deg(float(st["angle"])))
	var slope := _slope_deg(float(st["x"]))
	var rough := _rough_m(float(st["x"]))
	if auto_down:
		vx = 0.0
		tilt = 0.0
		slope = minf(slope, MAX_SLOPE)
		rough = 0.0
	var why := "%.1f m/s down, %.1f m/s sideways, tilt %d°, ground slope %d°" % [vy, vx, int(tilt), int(slope)]
	crash_info = {"down": vy, "side": vx, "tilt": tilt, "slope": slope, "rough": rough}
	if vy > CRASH_DOWN or vx > CRASH_SIDE or tilt > CRASH_TILT or slope > TIP_SLOPE:
		s.damage(40.0)
		result = "CRASH"
		GameState.say("Crash! %s — heavy hull damage." % why)
	elif vy > SAFE_DOWN or vx > SAFE_SIDE or tilt > SAFE_TILT or slope > MAX_SLOPE or rough > 14.0:
		s.damage(10.0)
		result = "HARD LANDING"
		GameState.say("Hard landing (%s) — landing legs damaged.%s" % [why, " Look for green on the landing radar: flatter ground." if slope > MAX_SLOPE or rough > 14.0 else ""])
	else:
		result = "SOFT LANDING"
		GameState.say("Soft landing (%s). Rover ready." % why)
	if auto_down:
		result = "SOFT LANDING"
	if result != "CRASH" and s.hull > 0.0 and not b["id"] in s.landed:
		s.landed.append(b["id"])
		GameState.say("%s is charted: from now on the computer can land you here." % b["name"])
	print("LANDING ", result, " ", why, " t=%.1f" % t)
	GameState.notify()
	queue_redraw()
	if result == "CRASH" or s.hull <= 0.0:
		# no silent jump: the wreck tumbles, then the CRASH card says why and asks what next
		result = "CRASH"
		s.hull = maxf(0.0, s.hull)
		crash_t = 0.0
		var dir := signf(float(st["vx"])) if absf(float(st["vx"])) > 0.5 else (signf(float(st["angle"])) if absf(float(st["angle"])) > 0.05 else 1.0)
		spin = dir * (2.0 + minf(vy, 30.0) * 0.12)
		for i in 70:
			var a := randf_range(PI * 0.1, PI * 0.9)
			var sp := randf_range(40.0, 160.0) * (0.6 + minf(vy, 30.0) / 30.0)
			sparks.append({"x": float(st["x"]), "alt": float(st["alt"]) + 8.0, "vx": cos(a) * sp, "vy": sin(a) * sp,
				"life": randf_range(0.6, 1.6), "hot": randf() < 0.6})
		return
	GameState.ctx = {"site": site}
	get_tree().create_timer(2.0).timeout.connect(func():
		if is_inside_tree() and result != "CRASH":
			GameState.goto("RoverSurface"))

func _update_crash(delta: float) -> void:
	# the wreck tips over and slides to a stop; sparks and debris arc out and fall
	if crash_t < 0.0:
		return
	crash_t += delta
	st["angle"] = clampf(float(st["angle"]) + spin * delta, -1.9, 1.9)
	spin *= exp(-2.2 * delta)
	st["x"] = float(st["x"]) + float(st["vx"]) * 0.3 * exp(-crash_t * 3.0) * delta
	st["alt"] = _contact_h(float(st["x"]))
	var gv := float(b["g_ms2"])
	for d in sparks:
		d["life"] = float(d["life"]) - delta
		d["vy"] = float(d["vy"]) - maxf(gv, 1.0) * 12.0 * delta
		d["x"] = float(d["x"]) + float(d["vx"]) * delta
		d["alt"] = maxf(float(d["alt"]) + float(d["vy"]) * delta, _ground_at(float(d["x"])))
	sparks = sparks.filter(func(d): return float(d["life"]) > 0.0)
	if crash_t < 0.4 and int(crash_t * 30.0) % 3 == 0:
		for i in 6:
			_dust_puff(float(st["x"]), 1.5)
	if crash_t > 1.3 and crash_box == null:
		_show_crash_card()

func crash_lines(tier: String) -> Array:
	# why it crashed, worked by tier, from the touchdown numbers
	var ci := crash_info
	var down := float(ci.get("down", 0.0))
	var side := float(ci.get("side", 0.0))
	var tilt := float(ci.get("tilt", 0.0))
	var slope := float(ci.get("slope", 0.0))
	var lines := []
	if tier == "support":
		# the biggest problem first, in words
		var worst := [[down / CRASH_DOWN, "You hit the ground at %d m/s. A safe landing is under %d m/s: hold BURN earlier to slow your fall." % [int(round(down)), int(SAFE_DOWN)]],
			[side / CRASH_SIDE, "You were sliding sideways at %d m/s (safe is under %d). Tilt against the slide and burn to stop it.%s" % [int(round(side)), int(SAFE_SIDE), " The wind pushes you too: watch the Wind line." if float(b.get("pressure_bar", 0.0)) > 0.0 else ""]],
			[tilt / CRASH_TILT, "The lander was tipped %d° over (safe is under %d°). Let go of LEFT / RIGHT and it levels itself." % [int(round(tilt)), int(SAFE_TILT)]],
			[slope / TIP_SLOPE, "The ground was too steep (%d°) and the lander toppled. Land on the gold pad, where the radar is green." % int(round(slope))]]
		worst.sort_custom(func(a, c): return float(a[0]) > float(c[0]))
		lines.append(worst[0][1])
		if float(worst[1][0]) >= 1.0:
			lines.append(worst[1][1])
		return lines
	var mark := func(v: float, safe: float, bad: float) -> String:
		return "✓ safe" if v <= safe else ("hard" if v <= bad else "✗ CRASH")
	lines.append("Down %.1f m/s (safe < %d, crash > %d): %s" % [down, int(SAFE_DOWN), int(CRASH_DOWN), mark.call(down, SAFE_DOWN, CRASH_DOWN)])
	lines.append("Sideways %.1f m/s (safe < %d, crash > %d): %s" % [side, int(SAFE_SIDE), int(CRASH_SIDE), mark.call(side, SAFE_SIDE, CRASH_SIDE)])
	lines.append("Tilt %d° (safe < %d°, crash > %d°): %s" % [int(tilt), int(SAFE_TILT), int(CRASH_TILT), mark.call(tilt, SAFE_TILT, CRASH_TILT)])
	lines.append("Ground slope %d° (safe < %d°, topples > %d°): %s" % [int(slope), int(MAX_SLOPE), int(TIP_SLOPE), mark.call(slope, MAX_SLOPE, TIP_SLOPE)])
	if tier == "stretch":
		var a_net: float = _spare_push()
		if a_net > 0.05 and down > 2.0:
			var s_need := (down * down - 4.0) / (2.0 * a_net)
			lines.append("v² = u² + 2as: from u = %.1f m/s down to v = 2 m/s, your engine brakes at a = T ÷ m − g = %.2f m/s²," % [down, a_net])
			lines.append("so s = (u² − v²) ÷ 2a = (%.1f − 4) ÷ %.2f = %d m. Start the burn at least %d m up." % [down * down, 2.0 * a_net, int(ceil(s_need)), int(ceil(s_need))])
			if rho_now > 0.0:
				lines.append("The air (%.3f kg/m³) also brakes you with drag, so this is the most burn you need; wind gusts push you sideways." % rho_now)
		else:
			lines.append("Here the engine cannot out-push gravity (a = T ÷ m − g ≤ 0): lighten the lander or land somewhere with less gravity.")
	return lines

func _show_crash_card() -> void:
	var s = GameState.ship
	var tier := String(GameState.story.difficulty)
	var lines := crash_lines(tier)
	var buttons := []
	if s.hull > 0.0:
		lines.append("Hull now %d%%. RETRY: the lander climbs back to %.1f km and tries again (%.1f t of fuel). ROVER: the battered lander stays here and the rover rolls out." % [int(s.hull), HANDOVER_M / 1000.0, RETRY_FUEL_T])
		buttons.append(["RETRY DESCENT", func(): retry_descent()])
		buttons.append(["TO THE ROVER", func():
			GameState.ctx = {"site": site}
			GameState.goto("RoverSurface")])
	else:
		lines.append("The hull is breached: the lander cannot fly. A rescue tow takes you back to Earth (and costs MU).")
		buttons.append(["CALL A TOW", func():
			s.hull = 10.0
			s.rescue_tow()
			GameState.say("Hull breached. Rescue tow back to Earth charged.")
			GameState.goto("StarportDeck")])
	crash_box = _card("CRASH", lines, buttons, UI.DANGER)

func retry_descent() -> void:
	# back to the hand-over point with the same speed and angle; the climb costs fuel
	var s = GameState.ship
	s.fuel_t = maxf(0.0, s.fuel_t - RETRY_FUEL_T)
	if crash_box:
		crash_box.queue_free()
	crash_box = null
	st = st0.duplicate()
	st["fuel_kg"] = s.fuel_t * 1000.0
	st["mass_kg"] = s.total_mass_t() * 1000.0
	landed = false
	result = ""
	crash_t = -1.0
	spin = 0.0
	sparks.clear()
	dust.clear()
	leg_c = 0.0
	leg_v = 0.0
	since_touch = -1.0
	settled = false
	burn_hold = false
	rot_hold = 0
	retries += 1
	_view_reset()
	GameState.say("Retry: the lander climbs back to %.1f km (%.1f t of fuel)." % [HANDOVER_M / 1000.0, RETRY_FUEL_T])
	GameState.notify()

# --- Draw --------------------------------------------------------------------

func _w2s(x: float, alt: float) -> Vector2:
	# metres to the lander view. High up the lander hangs in the upper part and the ground is out of
	# sight below; from about 600 m the ground is in the picture and the lander comes down to it
	var ground_y := maxf(190.0, 85.0 + (float(st.get("alt", 0.0)) - ref_alt) * kz)
	return Vector2((x - cam_x) * kz + LANDER_VIEW.size.x * 0.5, ground_y - (alt - ref_alt) * kz)

func _draw_back(c: Control) -> void:
	if mode != "descent":
		c.draw_texture_rect(backdrop, Rect2(-40, -20, 720, 405), false)

func _draw() -> void:
	var ci := get_canvas_item()
	back.queue_redraw()
	globe_sp.visible = mode in ["analyse", "scan"]
	match mode:
		"analyse":
			_draw_globe()
			UI.screen().draw(ci, Rect2(176, 4, 458, 268))
			_draw_spectrum(Rect2(408, 116, 204, 104))
			UI.strip().draw(ci, Rect2(0, 284, 640, 50))
		"scan":
			_draw_globe(true)
			UI.screen().draw(ci, Rect2(176, 4, 458, 268))
			_draw_cloud_life()
			UI.strip().draw(ci, Rect2(0, 284, 640, 50))
		"map":
			UI.strip().draw(ci, Rect2(0, 284, 640, 50))
			UI.screen().draw(ci, MAP_RECT.grow(12))
			draw_texture_rect(map_tex, MAP_RECT, false)
			draw_texture_rect(ground_tex, MAP_RECT, false, Color(1, 1, 1, 0.22))
			if liq_tex:
				var glow := 1.0 if Terrain.liquid(b).get("kind", "") != "lava" else 0.85 + 0.15 * sin(t * 3.0)
				draw_texture_rect(liq_tex, MAP_RECT, false, Color(glow, glow, glow))
			if show_biomes and bio_tex:
				draw_texture_rect(bio_tex, MAP_RECT, false, Color(1, 1, 1, 0.8))
				_draw_biome_key(get_theme_default_font())
			if show_minerals and min_tex:
				draw_texture_rect(min_tex, MAP_RECT, false)
			var font := get_theme_default_font()
			for k in range(1, 6):   # latitude lines every 30°
				var yy := MAP_RECT.position.y + MAP_RECT.size.y * k / 6.0
				draw_line(Vector2(MAP_RECT.position.x, yy), Vector2(MAP_RECT.end.x, yy), Color(UI.LOGO, 0.22), 1.0)
				draw_string(font, Vector2(MAP_RECT.position.x - 22, yy + 3), "%d°" % (90 - 30 * k), HORIZONTAL_ALIGNMENT_RIGHT, 18, 7, UI.PALE)
			for k in range(1, 12):  # longitude every 30°
				var xx := MAP_RECT.position.x + MAP_RECT.size.x * k / 12.0
				draw_line(Vector2(xx, MAP_RECT.position.y), Vector2(xx, MAP_RECT.end.y), Color(UI.LOGO, 0.16), 1.0)
				if k % 2 == 0:
					var lon := k * 30 - 180
					draw_string(font, Vector2(xx - 15, MAP_RECT.end.y + 9), "%d°%s" % [absi(lon), "" if lon == 0 else ("E" if lon > 0 else "W")], HORIZONTAL_ALIGNMENT_CENTER, 30, 6, UI.PALE)
			if show_contours and con_tex:
				draw_texture_rect(con_tex, MAP_RECT, false)
				for lb in con_labels:
					var lp: Vector2 = MAP_RECT.position + Vector2(lb[0]) / Vector2(MAP_W, MAP_H) * MAP_RECT.size
					draw_string(font, lp + Vector2(-12, 3), lb[1], HORIZONTAL_ALIGNMENT_CENTER, 24, 6, Color(1.0, 0.92, 0.75))
			if show_flow and not flow.is_empty():
				_draw_flow(font)
			var mp := get_local_mouse_position()
			if MAP_RECT.has_point(mp):
				draw_arc(mp, 5, 0, TAU, 16, Color(UI.CREAM, 0.5), 1.0, true)
				var hs := ((mp - MAP_RECT.position) / MAP_RECT.size).snapped(Vector2(0.01, 0.01))
				if hs != hover_at:
					hover_at = hs
					hover_info = Terrain.classify(b, hs)
				var nm := String(hover_info.get("name", ""))
				if String(GameState.story.difficulty) == "support":     # Support reads the grid for you
					var hl := (0.5 - hs.y) * 180.0
					var ho := hs.x * 360.0 - 180.0
					nm += "  %d°%s %d°%s" % [absi(int(round(hl))), "N" if hl >= 0 else "S", absi(int(round(ho))), "E" if ho >= 0 else "W"]
				var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x + 6
				var bx := mp + Vector2(8, -14)
				if bx.x + tw > MAP_RECT.end.x: bx.x = mp.x - 8 - tw
				draw_rect(Rect2(bx, Vector2(tw, 10)), Color(0, 0, 0, 0.7))
				draw_string(font, bx + Vector2(3, 8), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.DANGER if hover_info.get("cls", "") == "sea" else UI.CREAM)
			if site.x >= 0.0 and assay_txt != "":
				draw_rect(Rect2(MAP_RECT.position, Vector2(MAP_RECT.size.x, 12)), Color(0, 0, 0, 0.7))
				draw_string(font, MAP_RECT.position + Vector2(4, 9), assay_txt, HORIZONTAL_ALIGNMENT_LEFT, MAP_RECT.size.x - 8, 7, UI.GOLD)
			if b.has("ruin"):
				var rq := MAP_RECT.position + ruin_site() * MAP_RECT.size
				draw_circle(rq, 5.0, Color(UI.INK, 0.7))
				draw_string_outline(font, rq + Vector2(-50, -14), "★ RUIN", HORIZONTAL_ALIGNMENT_CENTER, 100, 8, 4, Color(0, 0, 0, 0.85))
				draw_string(font, rq + Vector2(-50, -14), "★ RUIN", HORIZONTAL_ALIGNMENT_CENTER, 100, 8, UI.GOLD)
				draw_circle(rq, 3.0, UI.GOLD)
			if site.x >= 0.0:
				var p := MAP_RECT.position + site * MAP_RECT.size
				draw_arc(p, 6 + sin(t * 5.0), 0, TAU, 24, UI.GOLD, 2.0, true)
				draw_line(p - Vector2(12, 0), p - Vector2(4, 0), UI.GOLD, 1.5)
				draw_line(p + Vector2(4, 0), p + Vector2(12, 0), UI.GOLD, 1.5)
				draw_line(p - Vector2(0, 12), p - Vector2(0, 4), UI.GOLD, 1.5)
				draw_line(p + Vector2(0, 4), p + Vector2(0, 12), UI.GOLD, 1.5)
		"descent":
			_draw_descent(ci)

func _draw_cloud_life() -> void:
	# little drawings of the hypothetical cloud creatures under the globe
	var font := get_theme_default_font()
	var x := 18.0
	for f in cloud_life:
		draw_set_transform(Vector2(x + 23.0, 214.0), 0.0, Vector2.ONE)
		var tx := SurfaceLife.sprite("fauna", int(f.get("cell", -1))) if int(f.get("cell", -1)) >= 0 else null
		if tx:
			# the painting, fitted to a 26 px box and bobbing gently in the cloud deck
			var k := 26.0 / maxf(tx.get_width(), tx.get_height())
			draw_set_transform(Vector2(x + 23.0, 214.0 + sin(t * 1.5 + x) * 1.5), 0.0, Vector2(k, k))
			draw_texture(tx, -Vector2(tx.get_width(), tx.get_height()) * 0.5)
		else:
			SurfaceLife.draw_cloud_life(self, String(f["draw"]), 12.0, t)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_string(font, Vector2(x, 240), String(f["name"]), HORIZONTAL_ALIGNMENT_CENTER, 48, 6, UI.CREAM)
		draw_string(font, Vector2(x, 248), String(f.get("temperament", "")), HORIZONTAL_ALIGNMENT_CENTER, 48, 6, UI.PALE)
		x += 50.0
	if not cloud_life.is_empty():
		draw_string(font, Vector2(14, 196), "HYPOTHETICAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)

func _orbit_pos(a: float, c: Vector2, rad: float) -> Vector2:
	return c + Vector2(cos(a) * (rad + 22.0), sin(a) * (rad * 0.32 + 6.0)).rotated(-0.35)

func _draw_ship_on_orbit(c: Vector2, rad: float, far_side: bool) -> void:
	# the ship circles the world, like the Starflight orbit view
	var a := fmod(t * 0.6, TAU)
	if (sin(a) < 0.0) != far_side:
		return
	var p := _orbit_pos(a, c, rad)
	var nxt := _orbit_pos(a + 0.05, c, rad)
	var sz := 22.0 if not far_side else 16.0
	var col := Color.WHITE if not far_side else Color(0.6, 0.6, 0.65)
	draw_set_transform(p, (nxt - p).angle() + PI / 2.0, Vector2.ONE)
	draw_texture_rect(ship_tex, Rect2(-sz * 0.5, -sz * 0.57, sz, sz * 1.15), false, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_globe(scanning: bool = false) -> void:
	var gc := GLOBE_RECT.get_center()
	var grad := GLOBE_RECT.size.x * 0.5
	var ring := PackedVector2Array()
	for k in 65:
		ring.append(_orbit_pos(TAU * k / 64.0, gc, grad))
	draw_polyline(ring, Color(UI.GOLD, 0.25), 1.0, true)
	_draw_ship_on_orbit(gc, grad, true)
	# globe with a sweeping scanner beam and a faint survey grid
	var g := GLOBE_RECT
	draw_circle(g.get_center(), g.size.x * 0.5 + 6.0, Color(0.35, 0.65, 1.0, 0.06))
	PlanetShade.place(globe_sp, g, PlanetArt.tint(b))
	var c := g.get_center()
	var rad := g.size.x * 0.5
	for k in range(1, 6):
		var yy := g.position.y + g.size.y * k / 6.0
		var hw := sqrt(maxf(rad * rad - pow(yy - c.y, 2.0), 0.0))
		draw_line(Vector2(c.x - hw, yy), Vector2(c.x + hw, yy), Color(UI.LOGO, 0.18), 1.0, true)
	var sweep := fmod(t * 0.35, 1.0) if scanning else 1.0
	var sy := g.position.y + g.size.y * sweep
	var sw := sqrt(maxf(rad * rad - pow(sy - c.y, 2.0), 0.0))
	draw_line(Vector2(c.x - sw, sy), Vector2(c.x + sw, sy), Color(0.55, 1.0, 0.7, 0.9), 1.5, true)
	draw_rect(Rect2(c.x - sw, sy - 6.0, sw * 2.0, 6.0), Color(0.45, 1.0, 0.6, 0.12))
	draw_arc(c, rad + 3.0, -PI / 2.0, -PI / 2.0 + TAU * sweep, 64, Color(UI.GOLD, 0.7), 1.5, true)
	draw_string(get_theme_default_font(), Vector2(g.position.x, g.end.y + 14), "SCANNING  %d%%" % int(sweep * 100.0),
		HORIZONTAL_ALIGNMENT_CENTER, g.size.x, 8, UI.LOGO)
	_draw_ship_on_orbit(c, rad, false)

func deorbit_dv() -> Array:
	# from a circular orbit to an ellipse whose low point touches the ground:
	# v = √(GM ÷ r₁) now, and v = √(2GM r₂ ÷ (r₁ (r₁ + r₂))) on the new ellipse (vis-viva)
	var gm := float(b["g_ms2"]) * pow(float(b["radius_m"]), 2.0)
	var r2 := float(b["radius_m"])
	var r1 := r2 + float(plan.get("h0", 100000.0))
	var v1 := sqrt(gm / r1)
	var va := sqrt(2.0 * gm * r2 / (r1 * (r1 + r2)))
	return [v1, va, v1 - va]

func _draw_descent(ci: RID) -> void:
	# the panel round the two views: what to do next at the top, the numbers underneath
	draw_rect(Rect2(0, 0, 640, 334), Color("#14211b"))
	for r in [LANDER_VIEW, FLOOR_VIEW]:
		draw_rect(r.grow(2.0), Color("#2b4437"))
	var font := get_theme_default_font()
	Approach.banner(self, font, descent_words())
	# each number coloured against its limit (green safe, amber hard, red crash)
	var x := float(st.get("x", 0.0))
	var h := maxf(0.0, float(st.get("alt", 0.0)) - _contact_h(x))
	var vy := float(st.get("vy", 0.0))
	var vx := float(st.get("vx", 0.0))
	var tilt := rad_to_deg(float(st.get("angle", 0.0)))
	var slope := _slope_deg(x)
	var s = GameState.ship
	# high up a fast fall is fine as long as the engine can still stop you in the height that is left
	var fall_col := _safe_col(maxf(0.0, -vy), SAFE_DOWN, CRASH_DOWN)
	if fall_col == UI.DANGER and h > _stop_m() * 1.35 + 20.0 and result == "":
		fall_col = UI.GOLD
	var cells := [
		["Height", "%d m" % int(h), "pad %d m %s" % [int(absf(target - x)), "▶" if target > x else "◀"], UI.CREAM],
		["Falling m/s" if vy <= 0.5 else "Rising m/s", "%.1f" % absf(vy), "safe under %d" % int(SAFE_DOWN), fall_col],
		["Sideways m/s", "%.1f %s" % [absf(vx), "▶" if vx > 0.5 else ("◀" if vx < -0.5 else "")], "safe under %d" % int(SAFE_SIDE), _safe_col(absf(vx), SAFE_SIDE, CRASH_SIDE)],
		["Tilt", "%d°" % int(absf(tilt)), "safe under %d°" % int(SAFE_TILT), _safe_col(absf(tilt), SAFE_TILT, CRASH_TILT)],
		["Ground slope", "%d°" % int(slope), "safe under %d°" % int(MAX_SLOPE), _safe_col(slope, MAX_SLOPE, TIP_SLOPE)],
		["Fuel", "%.2f t" % s.fuel_t, "", UI.DANGER if s.fuel_t < 0.3 else UI.CREAM],
		["Wind", "none" if float(b["pressure_bar"]) <= 0.0 else "%.0f m/s %s" % [absf(wind), "▶" if wind > 0 else "◀"], "", UI.CREAM],
	]
	var x0 := 124.0 if TouchPad.active else 10.0
	var w := ((556.0 if TouchPad.active else 634.0) - x0) / cells.size()
	for i in cells.size():
		var at := Vector2(x0 + i * w, 272)
		draw_string(font, at, cells[i][0], HORIZONTAL_ALIGNMENT_LEFT, w - 2.0, 7, UI.PALE)
		draw_string(font, at + Vector2(0, 15), cells[i][1], HORIZONTAL_ALIGNMENT_LEFT, w - 2.0, 13, cells[i][3])
		draw_string(font, at + Vector2(0, 26), cells[i][2], HORIZONTAL_ALIGNMENT_LEFT, w - 2.0, 7, UI.PALE)
	UI.strip().draw(ci, UI.BAR)
	draw_string(font, Vector2(330, UI.BAR.position.y + 16), "gravity %.2f m/s²   engine ÷ weight %.1f   %s" % [float(b["g_ms2"]), _twr(), "no air" if rho_now <= 0.0 else "air %.3f kg/m³" % rho_now],
		HORIZONTAL_ALIGNMENT_RIGHT, 216 if TouchPad.active else 298, 7, UI.PALE)
	view_side.queue_redraw()
	view_floor.queue_redraw()

## how fast the landing boosters may leave you: what your engine (topped up) stops in a third of the height you have
func booster_to() -> float:
	var s = GameState.ship
	var a := maxf(s.retro_thrust_kn() / s.total_mass_t() - float(b["g_ms2"]), BRAKE_MIN)
	return maxf(BOOSTER_TO, sqrt(2.0 * a * HANDOVER_M / 3.0))

## the push you land on, in newtons: your engine, topped up by the landing boosters when the load is too heavy for it
func _engine_n() -> float:
	var own: float = GameState.ship.retro_thrust_kn() * 1000.0
	var m := float(st.get("mass_kg", GameState.ship.total_mass_t() * 1000.0))
	var v := float(plan.get("speed", BOOSTER_TO)) if not plan.is_empty() else BOOSTER_TO
	var need := clampf(v * v / 1400.0, 1.0, BRAKE_MIN)      # enough to stop in the last 700 m; a tiny world needs no more push
	return clampf(m * (float(b["g_ms2"]) + need), own, own * BRAKE_X)

## for a controller (autoload/Pad.gd): in orbit everything is a menu; on the way down the stick and A fly the lander
func pad_keys() -> Dictionary:
	return {JOY_BUTTON_A: KEY_SPACE} if mode == "descent" and not landed and guide_box == null and crash_box == null else {}

func pad_state() -> String:
	return "" if mode in ["descent", "landing"] or (mode == "entry" and approach != null and approach.step != "ready") else "menu"

## the landing map: a grid of places to put the pointer (the right stick moves it anywhere)
func pad_points() -> Array:
	var out: Array = []
	if mode == "map":
		for y in 4:
			for x in 7:
				out.append(get_global_transform_with_canvas() * (MAP_RECT.position + MAP_RECT.size * Vector2((x + 0.5) / 7.0, (y + 0.5) / 4.0)))
	return out

func _spare_push() -> float:
	return _engine_n() / maxf(1.0, float(st.get("mass_kg", 1000.0))) - float(b["g_ms2"])

func _stop_m() -> float:
	# height the engine needs to slow you to 2 m/s: s = (v² − u²) ÷ 2a
	var v := maxf(0.0, -float(st.get("vy", 0.0)))
	return maxf(0.0, (v * v - 4.0) / (2.0 * maxf(_spare_push(), 0.05)))

func _touch_x() -> float:
	# where you will touch down if you brake evenly from here
	var h := maxf(0.0, float(st["alt"]) - _contact_h(float(st["x"])))
	return float(st["x"]) + float(st["vx"]) * minf(2.0 * h / maxf(2.0, -float(st["vy"]) + 3.0), 40.0)

## the line that says what to do next, and why
func descent_words() -> Array:
	var h := maxf(0.0, float(st["alt"]) - _contact_h(float(st["x"])))
	var v := -float(st["vy"])
	var stick := TouchPad.active
	if auto_down and result == "":
		return ["The computer is landing", "It has been down here before. Sit back: %d m to go. FLY DOWN in orbit lets you do it yourself." % int(h), UI.LOGO]
	match result:
		"SOFT LANDING": return ["Soft landing", "The rover rolls out.", UI.LOGO]
		"HARD LANDING": return ["Hard landing. The legs took a knock", "The rover rolls out.", UI.GOLD]
		"CRASH": return ["Crash", "The card says what went wrong, and what to change next time.", UI.DANGER]
	var a := _spare_push()
	if a <= 0.05:
		return ["The engine cannot hold this lander up here", "Thrust ÷ mass is less than gravity, so burning only softens the fall. Hold BURN all the way.", UI.DANGER]
	if String(GameState.story.difficulty) == "stretch":
		return ["Land on the gold pad", "Your engine slows you by a = T ÷ m − g = %.1f m/s². Use v² = u² + 2as to choose when to burn." % a, UI.GOLD]
	var need := _stop_m()
	var why := "At %d m/s the engine needs %d m to stop you. You have %d m." % [int(v), int(ceil(need)), int(h)]
	# sideways: a slide that you can still stop over the pad, v = √(2as) again with a gentle a = 0.8 m/s²
	var vx := float(st["vx"])
	var dx := target - float(st["x"])
	var over := absf(dx) < target_half * (0.6 if h > 60.0 else 0.85)      # low down, over the pad is over the pad
	var want := 0.0 if over else signf(dx) * minf(40.0, sqrt(2.0 * 0.8 * absf(dx)))
	var dv := want - vx
	var lean := "" if absf(dv) < ((1.2 if target_half < 40.0 else 2.0) if h < 120.0 else 4.0) else ("right" if dv > 0.0 else "left")
	var stop_slide := lean != "" and dv * vx < 0.0
	var why_lean := ("You are sliding at %d m/s. The legs need less than %d when you touch down." % [int(absf(vx)), int(SAFE_SIDE)]) if stop_slide else ("The pad is %d m to the %s." % [int(absf(dx)), "right" if dx > 0.0 else "left"])
	if v > 3.0 and h < need * 1.35 + 20.0:
		if lean != "" and h > 40.0:                 # one burn does both: slows the fall and turns the slide
			return ["Hold BURN now, leaning %s" % lean, why + " " + why_lean, UI.DANGER]
		return ["Hold BURN now", why, UI.DANGER]
	if v < -5.0 or (v < -0.5 and lean == "" and (over or h > 80.0)):
		return ["Let go of BURN", "You are going up again, and that wastes fuel.", UI.GOLD]
	var tilt := rad_to_deg(float(st["angle"]))
	if lean == "" and h < 120.0 and absf(tilt) > SAFE_TILT:
		return ["Level the lander: tilt %s" % ("left" if tilt > 0.0 else "right"), "The legs need to land flat, within %d° of upright." % int(SAFE_TILT), UI.GOLD]
	if lean != "":
		return ["%s %s and burn to %s" % ["Push" if stick else "Tilt", lean, "stop the slide" if stop_slide else "slide over the pad"], why_lean, UI.GOLD]
	if not over and h < 80.0 and v > 0.5:
		return ["Hold BURN: stay up until you are over the pad", why_lean, UI.GOLD]
	if h < 60.0:
		return ["Gently down: tap BURN to stay under %d m/s" % int(SAFE_DOWN), "Gravity adds %.1f m/s every second you are not burning." % float(b["g_ms2"]), UI.LOGO]
	return ["Good. Let it fall, and be ready to burn", why, UI.LOGO]

func _tag(c: Control, text: String) -> void:
	var font := get_theme_default_font()
	c.draw_rect(Rect2(5, 5, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10, 14), Color(UI.INK, 0.8))
	c.draw_string(font, Vector2(10, 15), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.CREAM)

func _draw_side(c: Control) -> void:
	# the lander from the side
	var font := get_theme_default_font()
	var sz := LANDER_VIEW.size
	_draw_descent_sky(c)
	if absf(wind) > 0.5:      # dust streaks on the wind (only where there is air)
		for i in 16:
			var yy := fmod(i * 37.0, 200.0) + 10.0
			var xx := fposmod(i * 91.0 + t * wind * 6.0, sz.x + 60.0) - 30.0
			c.draw_line(Vector2(xx, yy), Vector2(xx - signf(wind) * minf(absf(wind), 30.0) * 0.6, yy), Color(0.9, 0.8, 0.65, 0.3), 1.0)
	# terrain: textured polygon with a lit rim, only when it is in the picture
	var half_m := sz.x * 0.5 / kz + 30.0
	var i0 := clampi(int((cam_x - half_m) / WORLD_M * (N_PTS - 1)) - 1, 0, N_PTS - 1)
	var i1 := clampi(int((cam_x + half_m) / WORLD_M * (N_PTS - 1)) + 2, 0, N_PTS - 1)
	var ms := PackedVector2Array()
	if cam_x - half_m < 0.0:
		ms.append(Vector2(cam_x - half_m, terrain[0]))
	for i in range(i0, i1 + 1):
		ms.append(Vector2(WORLD_M * i / (N_PTS - 1), terrain[i]))
	if cam_x + half_m > WORLD_M:
		ms.append(Vector2(cam_x + half_m, terrain[N_PTS - 1]))
	var pts := PackedVector2Array()
	var top := 1.0e9
	for m in ms:
		pts.append(_w2s(m.x, m.y))
		top = minf(top, pts[pts.size() - 1].y)
	var h := float(st.get("alt", 0.0)) - _contact_h(float(st.get("x", 0.0)))
	if top < sz.y:
		var rim := pts.duplicate()
		var low := ms[0].y
		for m in ms:
			low = minf(low, m.y)
		low -= 400.0 / kz
		for e in [Vector2(ms[ms.size() - 1].x, low), Vector2(ms[0].x, low)]:
			ms.append(e)
			pts.append(_w2s(e.x, e.y))
		var uvs := PackedVector2Array()
		for m in ms:
			uvs.append(Vector2(m.x, -m.y) / 4500.0)
		c.draw_polygon(pts, PackedColorArray([Color(0.8, 0.78, 0.76)]), uvs, ground_tex)
		c.draw_polyline(rim, Color(1, 1, 1, 0.22), 1.0, true)
		# landing radar: once low enough it paints the ground green (safe), gold (marginal) or nothing
		var a := _radar_a(h)
		if a > 0.0:
			var xx := maxf(FOOT, floorf((cam_x - half_m) / 10.0) * 10.0)
			while xx <= minf(WORLD_M - FOOT, cam_x + half_m):
				var col := _radar_col(xx, a)
				if col.a > 0.0:
					c.draw_line(_w2s(xx - 5.0, _ground_at(xx - 5.0)) + Vector2(0, -2), _w2s(xx + 5.0, _ground_at(xx + 5.0)) + Vector2(0, -2), col, 2.0)
				xx += 10.0
	_draw_pad(c)
	# height tape: it runs past as you fall, even with only sky in the picture
	var step := 100.0 if kz < 0.25 else 50.0
	var k0 := ceilf((h - (sz.y - _w2s(0.0, float(st["alt"])).y) / kz) / step)
	for i in 24:
		var m := (k0 + i) * step
		var y := _w2s(0.0, float(st["alt"]) - h + m).y
		if y < 24.0:
			break
		if m >= 0.0:
			var big := int(m) % int(step * 5.0) == 0
			c.draw_line(Vector2(sz.x - (12.0 if big else 6.0), y), Vector2(sz.x, y), Color(UI.CREAM, 0.7), 1.0)
			if big:
				c.draw_string(font, Vector2(sz.x - 46, y + 3), "%d m" % int(m), HORIZONTAL_ALIGNMENT_RIGHT, 31, 7, Color(UI.CREAM, 0.8))
	# lander, rotated about its feet; the legs (the lower 30% of the picture) squash on touchdown
	var lw := FOOT * kz * 1.334
	var u := lw / 40.0
	var lh := lw * lander.get_height() / lander.get_width()
	var feet := _w2s(float(st.get("x", 0.0)), float(st.get("alt", 0.0)))
	var gy := _w2s(float(st.get("x", 0.0)), _ground_at(float(st.get("x", 0.0)))).y
	if gy - feet.y > 6.0:
		c.draw_dashed_line(feet + Vector2(0, 3), Vector2(feet.x, minf(gy, sz.y)), Color(UI.LOGO, 0.4), 1.0, 4.0)
	c.draw_set_transform(feet, float(st.get("angle", 0.0)), Vector2.ONE)
	if _keys_burn() and GameState.ship.fuel_t > 0.0 and not landed:
		c.draw_texture_rect(flame_tex, Rect2(-7 * u, -lh * 0.16, 14 * u, (18.0 + randf() * 9.0) * u), false)
	var tw := lander.get_width()
	var th := lander.get_height()
	var split := 0.70
	var leg_h := lh * (1.0 - split)
	c.draw_texture_rect_region(lander, Rect2(-lw * 0.5, -leg_h + leg_c, lw, leg_h - leg_c), Rect2(0, th * split, tw, th * (1.0 - split)))
	c.draw_texture_rect_region(lander, Rect2(-lw * 0.5, -lh + leg_c, lw, lh * split), Rect2(0, 0, tw, th * split))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# dust from the engine blast and the landing
	var dcol := dust_colour()
	for d in dust:
		var q := _w2s(float(d["x"]), float(d["alt"])) - Vector2(0, float(d["r"]) * u)   # sits on the ground, not in it
		c.draw_circle(q, float(d["r"]) * u, Color(dcol, clampf(float(d["life"]), 0.0, 1.0) * 0.32))
	# a crash: a fireball at first, then sparks and debris
	if crash_t >= 0.0 and crash_t < 0.7:
		var fb := _w2s(float(st.get("x", 0.0)), float(st.get("alt", 0.0)) + 10.0)
		var rr := (6.0 + crash_t * 60.0) * u
		c.draw_texture_rect(flame_tex, Rect2(fb - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, Color(1, 1, 1, 1.0 - crash_t / 0.7))
		c.draw_circle(fb, rr * 0.6, Color(1.0, 0.75, 0.35, 0.6 * (1.0 - crash_t / 0.7)))
	for d in sparks:
		var a2 := clampf(float(d["life"]), 0.0, 1.0)
		c.draw_circle(_w2s(float(d["x"]), float(d["alt"])), 1.4 * u, Color(1.0, 0.7, 0.3, a2) if d["hot"] else Color(0.45, 0.42, 0.4, a2))
	_tag(c, "Lander" + ("   time ×%d" % warp if warp > 1 else ""))
	# Support: BURN NOW when the engine needs all the height that is left to stop you
	if not landed and String(GameState.story.difficulty) == "support" and not _keys_burn() and _spare_push() > 0.05:
		if float(st["vy"]) < -3.0 and h < _stop_m() * 1.4 + 20.0:
			c.draw_rect(Rect2(85, 24, 160, 26), Color(UI.INK, 0.7))       # a dark tab so it reads over a bright sky
			c.draw_string(font, Vector2(85, 44), "BURN NOW", HORIZONTAL_ALIGNMENT_CENTER, 160, 20, Color(UI.DANGER, 0.6 + 0.4 * sin(t * 14.0)))
	if result != "" and crash_box == null:
		c.draw_string(font, Vector2(0, 70), result, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 20, UI.LOGO if result == "SOFT LANDING" else (UI.GOLD if result == "HARD LANDING" else UI.DANGER))

func _radar_a(h: float) -> float:
	return clampf((GameState.ship.radar_m() - h) / 300.0, 0.0, 1.0) * (0.75 + 0.25 * sin(t * 4.0))

func _radar_col(x: float, a: float) -> Color:
	var sl := _slope_deg(x)
	var rgh := _rough_m(x)
	if sl <= SAFE_SLOPE and rgh <= 4.0:
		return Color(0.35, 1.0, 0.45, 0.85 * a)
	if sl <= MAX_SLOPE and rgh <= 14.0:
		return Color(UI.GOLD, 0.6 * a)
	return Color(0, 0, 0, 0)

func _rock(c: Control, at: Vector2, r: float, seed_i: int) -> void:
	# a boulder from above: a rough outline, its lit side and the shadow it throws
	if r < 1.6:
		c.draw_circle(at, r, dust_colour().darkened(0.55))
		return
	var pts := PackedVector2Array()
	for j in 7:
		pts.append(Vector2.from_angle(TAU * j / 7.0 + seed_i % 6) * r * (0.72 + 0.28 * float((seed_i >> (j * 2)) % 4) / 3.0))
	var base := PlanetArt.ground_tint(b) * dust_colour()
	for lay in [[Vector2(0.55, 0.45), 1.0, Color(0, 0, 0, 0.4)], [Vector2.ZERO, 1.0, Color(base.darkened(0.5), 1.0)], [Vector2(-0.18, -0.2), 0.62, Color(base.darkened(0.15), 1.0)]]:
		var q := PackedVector2Array()
		for p in pts:
			q.append(at + (lay[0] as Vector2) * r + p * float(lay[1]))
		c.draw_colored_polygon(q, lay[2])

func _draw_floor(c: Control) -> void:
	# straight down: the pad, rough ground and where you will touch down. The ground under this view
	# is the same strip of terrain as the side view; the rocks mark its steep and bumpy stretches
	var font := get_theme_default_font()
	var sz := FLOOR_VIEW.size
	var mid := sz * 0.5
	var x := float(st["x"])
	var h := maxf(0.0, float(st["alt"]) - _contact_h(x))
	var half_m := lerpf(280.0, 1100.0, pow(clampf(h / HANDOVER_M, 0.0, 1.0), 0.62))
	var z := mid.x / half_m                          # pixels per metre
	var tex_m := 3000.0                              # one ground picture covers this many metres
	var px := ground_tex.get_width() / tex_m
	c.draw_texture_rect_region(ground_tex, Rect2(Vector2.ZERO, sz), Rect2((x - half_m) * px, 600.0 * px, 2.0 * half_m * px, 2.0 * mid.y / z * px), PlanetArt.ground_tint(b) * Color(0.95, 0.95, 0.95))
	var i0 := int(floorf((x - half_m) / 40.0)) - 1
	for i in range(i0, i0 + int(half_m / 20.0) + 4):
		var wx := i * 40.0
		if wx < FOOT or wx > WORLD_M - FOOT:
			continue
		var sl := _slope_deg(wx)
		if sl <= MAX_SLOPE and _rough_m(wx) <= 14.0:
			continue
		for k in 9:
			var hs := absi(hash(Vector2i(i, k)))
			var at := mid + Vector2((wx - x + hs % 40) * z, ((hs / 41) % 1900 - 950) * z)
			if at.y > -12.0 and at.y < sz.y + 12.0:
				_rock(c, at, clampf((7.0 + (hs / 7) % 15 + sl * 0.3) * z, 0.8, 9.0), hs)
	var a := _radar_a(h)
	if a > 0.0:
		var xx := maxf(FOOT, floorf((x - half_m) / 10.0) * 10.0)
		var from := xx
		var run := Color(0, 0, 0, 0)
		while xx <= minf(WORLD_M - FOOT, x + half_m) + 10.0:      # one tinted strip per stretch of the same kind
			var col := _radar_col(xx, a)
			if col != run or xx > x + half_m:
				if run.a > 0.0:
					c.draw_rect(Rect2(mid.x + (from - 5.0 - x) * z, mid.y - 36.0, (xx - from) * z, 72.0), Color(run, run.a * 0.3))
				from = xx
				run = col
			xx += 10.0
		c.draw_string(font, Vector2(8, sz.y - 6), "radar: green flat and safe, gold risky, none too steep", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(UI.CREAM, a))
	# the pad
	var p := mid + Vector2((target - x) * z, 0)
	var pr := maxf(target_half * z, 5.0)
	if p.x + pr > 0.0 and p.x - pr < sz.x:
		c.draw_circle(p, pr, Color(UI.GOLD, 0.12))
		c.draw_arc(p, pr, 0, TAU, 48, Color(UI.GOLD, 0.75 + 0.25 * sin(t * 3.0)), 2.0, true)
		c.draw_string(font, p + Vector2(-30, -pr - 5), "PAD", HORIZONTAL_ALIGNMENT_CENTER, 60, 8, UI.GOLD)
	else:
		var side := signf(p.x - mid.x)
		var e := Vector2(mid.x + side * (mid.x - 12.0), mid.y)
		c.draw_colored_polygon(PackedVector2Array([e + Vector2(side * 8, 0), e + Vector2(-side * 6, -8), e + Vector2(-side * 6, 8)]), UI.GOLD)
	# your shadow, straight below you, and the crosshair where you will touch down
	c.draw_circle(mid, FOOT * 0.5 * z, Color(0, 0, 0, clampf(0.5 - h / 1600.0, 0.12, 0.5)))
	if not landed:
		var t_x := clampf(mid.x + (_touch_x() - x) * z, 10.0, sz.x - 10.0)
		var on := absf(_touch_x() - target) <= target_half
		var cc := UI.LOGO if on else UI.CREAM
		var q := Vector2(t_x, mid.y)
		c.draw_arc(q, 9.0, 0, TAU, 32, cc, 1.5, true)
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			c.draw_line(q + d * 5.0, q + d * 16.0, cc, 1.5)
	else:
		var lw := FOOT * 1.3 * z
		c.draw_texture_rect(lander_top, Rect2(mid - Vector2(lw, lw) * 0.5, Vector2(lw, lw)), false)
	_tag(c, "Floor")

# --- the descent backdrop: each world's own sky -----------------------------------
# A world with its own horizon painting (Moon, Mars, Europa, Ceres) shows it whole. Any other
# world borrows only the ground band of a painting and gets its own sky: black and starry
# without air, a haze in the world's colours with air (Titan's orange smog, Venus's yellow).

const HORIZON_LINE := 0.66        # where the ground starts in the horizon paintings (fraction of height)

func _own_horizon() -> bool:
	return ResourceLoader.exists("res://assets/surface/%s_horizon.jpg" % PlanetArt.tex_key(b))

func sky_colours() -> Array:
	# [top, horizon] of the sky; black for an airless world
	var bar := float(b.get("pressure_bar", 0.0))
	if bar <= 0.001:
		return [Color(0, 0, 0), Color(0.02, 0.02, 0.03)]
	var key := PlanetArt.tex_key(b)
	var cols: Array = b.get("colours", [])
	if cols.size() < 2:
		cols = PlanetArt.STYLE.get(key, PlanetArt.STYLE.get(String(b.get("world", "")), ["#8a8f9a", "#c8d0dc"]))
	var hz := Color(cols[1]).lerp(Color(0.85, 0.85, 0.9), 0.15)
	# thin air: a dark sky overhead; thick haze stays bright right up to the top
	var thick := clampf(log(1.0 + bar) / log(11.0), 0.0, 1.0)
	var top := Color(cols[0]).darkened(lerpf(0.75, 0.2, thick))
	return [top, hz]

func _sky_top() -> Color:
	# the average colour along the top of the horizon painting
	if sky_top.a == 0.0:
		var img := horizon.get_image()
		if img.is_compressed():
			img.decompress()
		var sum := Color(0, 0, 0)
		for i in 32:
			sum += img.get_pixel(img.get_width() * i / 32, 1)
		sky_top = Color(sum.r / 32.0, sum.g / 32.0, sum.b / 32.0)
	return sky_top

func _draw_descent_sky(c: Control) -> void:
	# into the lander view: only sky up high; the far horizon rises into the picture as you come down
	var w := LANDER_VIEW.size.x
	var h := float(st.get("alt", 0.0)) - ref_alt
	var y_line := lerpf(140.0, 300.0, smoothstep(0.0, 1.0, clampf(h / 1100.0, 0.0, 1.0)))
	var tint := PlanetArt.ground_tint(b)
	var tw := float(horizon.get_width())
	var th := float(horizon.get_height())
	var pw := maxf(w, 440.0)                      # the painting's width on screen, a little drift across
	var ph := pw * th / tw
	var px := -(pw - w) * clampf(cam_x / WORLD_M, 0.0, 1.0)
	if _own_horizon():
		var top := y_line - HORIZON_LINE * ph
		c.draw_texture_rect(horizon, Rect2(px, top, pw, ph), false, tint)
		if top > 0.0:                             # above the painting: its own top colour, faded in
			var tc := _sky_top() * tint
			c.draw_rect(Rect2(0, 0, w, top + 1.0), tc)
			c.draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(w, top), Vector2(w, top + 60), Vector2(0, top + 60)]),
				PackedColorArray([tc, tc, Color(tc, 0.0), Color(tc, 0.0)]))
		return
	var sc := sky_colours()
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, y_line + 4), Vector2(0, y_line + 4)]),
		PackedColorArray([sc[0], sc[0], sc[1], sc[1]]))
	var air := float(b.get("pressure_bar", 0.0)) > 0.001
	if not air:
		var r := RandomNumberGenerator.new()
		r.seed = hash(String(b.get("id", "")) + "|stars")
		for k in 60:
			c.draw_circle(Vector2(r.randf() * w, r.randf() * y_line), r.randf_range(0.4, 1.1), Color(1, 1, 1, r.randf_range(0.25, 0.8)))
		c.draw_circle(Vector2(w - 60, 40), 4.0, Color(1.0, 0.97, 0.88))           # the Sun, small and hard-edged
	else:
		c.draw_circle(Vector2(w - 60, 50), 7.0, Color(sc[1].lightened(0.5), 0.35))    # the Sun, a pale smudge in the haze
	# only the ground band of the borrowed painting, tinted toward this world
	c.draw_texture_rect_region(horizon, Rect2(px, y_line, pw, ph * (1.0 - HORIZON_LINE)), Rect2(0, th * HORIZON_LINE, tw, th * (1.0 - HORIZON_LINE)), tint)
	if air:
		# haze over the far ground, fading towards the viewer
		c.draw_polygon(PackedVector2Array([Vector2(0, y_line), Vector2(w, y_line), Vector2(w, y_line + 40), Vector2(0, y_line + 40)]),
			PackedColorArray([Color(sc[1], 0.75), Color(sc[1], 0.75), Color(sc[1], 0.0), Color(sc[1], 0.0)]))

func _safe_col(v: float, safe: float, bad: float) -> Color:
	return UI.LOGO if v <= safe else (UI.GOLD if v <= bad else UI.DANGER)

func _draw_pad(c: Control) -> void:
	# the landing pad the radar picked: gold posts at its ends, a line along it and its name;
	# out of the picture, an arrow at the edge with the distance
	var font := get_theme_default_font()
	var w := LANDER_VIEW.size.x
	var pa := _w2s(target - target_half, _ground_at(target - target_half))
	var pc := _w2s(target + target_half, _ground_at(target + target_half))
	if pc.x < 0.0 or pa.x > w or minf(pa.y, pc.y) > LANDER_VIEW.size.y:
		var off := target - float(st.get("x", 0.0))
		if absf(off) < target_half:
			return                             # straight below, out of sight: the floor view shows it
		var q := signf(off)
		var tip := Vector2(w - 60.0 if q > 0.0 else 14.0, 60.0)
		var text := "PAD %d m" % int(absf(off))
		c.draw_rect(Rect2(tip.x - (54.0 if q > 0.0 else 6.0), tip.y - 9, 68, 18), Color(UI.INK, 0.75))
		c.draw_colored_polygon(PackedVector2Array([tip + Vector2(8 * q, 0), tip + Vector2(0, -6), tip + Vector2(0, 6)]), UI.GOLD)
		c.draw_string(font, tip + Vector2(-50 if q > 0.0 else 6, 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
		return
	var pulse := 0.75 + 0.25 * sin(t * 3.0)
	c.draw_line(pa + Vector2(0, -3), pc + Vector2(0, -3), Color(UI.GOLD, 0.9 * pulse), 3.0)
	for q in [pa, pc]:
		c.draw_line(q, q + Vector2(0, -16), UI.GOLD, 1.5)
		c.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -16), q + Vector2(8, -13), q + Vector2(0, -10)]), Color(UI.GOLD, pulse))
	c.draw_string(font, (pa + pc) * 0.5 + Vector2(-30, 14), "LANDING PAD", HORIZONTAL_ALIGNMENT_CENTER, 60, 8, UI.GOLD)

func smoke_test() -> void:
	_analyse_mode()
	_map_mode()
	site = Vector2(0.4, 0.05)
	_map_mode()
	_entry_mode()
	var way := approach
	for i in 40:                      # begin, space, the parachute, and the hand-over
		if mode != "entry":
			break
		way.press()
		way._process(2.0)
	_process(0.1)
	mode = "scan"
	_scan_mode()
