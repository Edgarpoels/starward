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
		_key("LAND", page == "entry", _land_pressed, 60, bool(b["landable"])),
		_key("LOGGED ✓" if logged else "LOG SURVEY", false, func():
			s.logged.append(b["id"])
			s.xp_for("Science", 40.0)
			GameState.say("Survey of %s logged. Report it at Operations." % b["name"])
			_refresh(), 92, not logged),
		_key("LEAVE ORBIT", false, func(): GameState.goto("SpaceFlight" if s.star == "sol" else "StarMap"), 96),
	]
	_place(UI.row(keys), Vector2(14, 293))

func _refresh() -> void:
	match page:
		"scan": _scan_mode()
		"analyse": _analyse_mode()
		"map": _map_mode()
		"entry": _entry_mode()

func _land_pressed() -> void:
	if site.x < 0.0:
		GameState.say("Choose a landing site on the MAP first.")
		_map_mode()
	elif Terrain.classify(b, site)["cls"] == "sea":
		GameState.say("That site is open %s. Choose dry ground or a shoreline." % Terrain.liquid(b)["name"])
		_map_mode()
	else:
		_entry_mode()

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
	if not String(lines.back()).begins_with("!") and not String(lines.back()).begins_with("Radar"):
		lines.append("")          # the radar line, when there is one, takes the place of the gap
	lines.append("MINERAL DENSITY (gamma-ray and neutron spectrometer)")
	if wts.is_empty():
		lines.append("  no solid surface to read")
	for k in wts:
		var nm: String = GameState.galaxy.minerals[k]["name"] if sci >= 2 or GameState.ship.scanner_class() >= 2 else "signal %s" % ["A", "B", "C", "D", "E", "F"][wts.keys().find(k) % 6]
		lines.append("  %-14s %s %d%%" % [nm, "█".repeat(int(round(float(wts[k]) / tot * 12.0))), int(float(wts[k]) / tot * 100.0)])
	_place(UI.label("\n".join(lines), UI.CREAM, 9), Vector2(190, 16))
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
	draw_string(font, r.position + Vector2(4, 10), "Spectral analyser: emission lines (nm)" + ("" if not atm.is_empty() else " — no atmosphere"), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)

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
	var s = GameState.ship
	var twr: float = s.retro_thrust_kn() * 1000.0 / (s.total_mass_t() * 1000.0 * float(b["g_ms2"]))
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
		lines.append("Where will heavy grains drop? Click a point on the blue line.")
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
	if map_tex == null:
		if heights.is_empty():
			heights = GameState.galaxy.height_map(b["id"], MAP_W, MAP_H)
		map_tex = _relief_tex()
		liq_tex = _liquid_tex()
	var tip := UI.label("Click to choose a landing site. Mountains hold more ore but are hard to land and drive on.", UI.PALE, 9)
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
const HANDOVER_M := 1150.0
var entry_angle := 3.0
var entry_throttle := 1.0
var use_chute := true
var plan: Dictionary = {}
var anim_t := -1.0
var entry_info: Label
const DEORBIT_T := 1.8         # the deorbit-burn cut-in, then the fall along the path
const ENTRY_ANIM_T := 5.4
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
		"handover_m": HANDOVER_M, "chute": chute and float(b["rho"]) > 0.0 and s.has_chute(), "chute_cda": s.chute_cda()}

func _scale_h() -> float:
	var temp_k := 273.15 + (float(b["temp_min_c"]) + float(b["temp_max_c"])) * 0.5
	return PE.scale_height_m(temp_k, PE.molar_mass_kg(b["atmosphere"]), float(b["g_ms2"])) if float(b["rho"]) > 0.0 else 1.0e9

func _entry_mode() -> void:
	mode = "entry"
	page = "entry"
	anim_t = -1.0
	_clear_ui()
	plan = PE.entry_sim(_entry_params(entry_angle, entry_throttle, use_chute))
	chance = _entry_chance()
	var air: bool = float(b["rho"]) > 0.0 and GameState.ship.has_chute()
	var keys := [
		_key("ANGLE −", false, func(): entry_angle = maxf(0.5, entry_angle - (0.5 if entry_angle <= 4.0 else 1.0)); _entry_mode(), 62),
		_key("ANGLE +", false, func(): entry_angle = minf(40.0, entry_angle + (0.5 if entry_angle < 4.0 else 1.0)); _entry_mode(), 62),
		_key("BRAKE −", false, func(): entry_throttle = maxf(0.0, entry_throttle - 0.25); _entry_mode(), 62),
		_key("BRAKE +", false, func(): entry_throttle = minf(1.0, entry_throttle + 0.25); _entry_mode(), 62),
		_key("CHUTE " + ("ON" if use_chute and air else ("OFF" if air else "—")), use_chute and air, func(): use_chute = not use_chute; _entry_mode(), 74, air),
		_key("COMPUTER", false, _auto_plan, 78),
		_key("COMMIT", true, _commit_entry, 68),
		_key("BACK", false, _map_mode, 50),
	]
	_place(UI.row(keys), Vector2(10, 293))
	entry_info = UI.label(_entry_text(), UI.CREAM, 8)
	_place(entry_info, Vector2(424, 14))
	var s = GameState.ship
	_place(UI.label("Why?", UI.PALE, 8), Vector2(424, 250))
	_place(UI.row([
		UI.help(func(): TelemetryExplain.show_card("orbit", {"g_ms2": float(b["g_ms2"]), "radius_m": float(b["radius_m"]), "name": b["name"]})),
		UI.help(func(): TelemetryExplain.show_card("entry", {"angle": entry_angle, "v0": float(plan["v0"])})),
		UI.help(func(): TelemetryExplain.show_card("heat", {"q": float(plan["peak_q_kw"]), "gload": float(plan["peak_g"]), "limit": s.heat_limit_kw()})),
		UI.help(func(): TelemetryExplain.show_card("chute", {})),
		UI.help(func(): TelemetryExplain.show_card("chance", {"runs": chance_runs, "ok": int(round(chance * chance_runs / 100.0))})),
	]), Vector2(450, 246))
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

func _entry_why() -> String:
	# one plain sentence on what the current settings are doing
	var bits := []
	if plan["outcome"] == "skip":
		bits.append("So shallow that the lander bounces off the air.")
	elif entry_angle <= 2.0:
		bits.append("Shallow: a long glide that gives the brakes time to work.")
	elif entry_angle >= 8.0:
		bits.append("Steep: fast and short, so little time to slow down.")
	else:
		bits.append("Medium angle: a balance of time and heating.")
	if entry_throttle <= 0.0:
		bits.append("No engine braking: only the air can slow you.")
	elif float(b["rho"]) > 0.0:
		bits.append("The engine fires only when you are too fast to stop in time.")
	else:
		bits.append("No air here: only the engine can slow you.")
	return " ".join(bits)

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

func _entry_text() -> String:
	var s = GameState.ship
	return "ENTRY PLAN — %s   chance of a safe entry %d%%\nLander mass %.1f t   weight %d kN\nOrbital speed %d m/s from %d km\nEntry angle %.1f°   braking %d%%%s\n\nPeak heating %d kW/m² (shield %d)\nPeak load %.1f g\nFuel for descent %.1f t of %.1f t\nTime to landing zone %d s\nArrives %d m/s  (%d across, %d down)" % [
		String(b["name"]).to_upper(), chance, s.total_mass_t(), int(s.total_mass_t() * float(b["g_ms2"])),
		int(plan["v0"]), int(float(plan["h0"]) / 1000.0), entry_angle, int(entry_throttle * 100.0),
		("   chute at %.1f km" % (float(plan["chute_h"]) / 1000.0)) if float(plan["chute_h"]) > 0.0 else "",
		int(plan["peak_q_kw"]), int(s.heat_limit_kw()), float(plan["peak_g"]), float(plan["fuel_used_kg"]) / 1000.0, s.fuel_t,
		int(plan["t"]), int(plan["speed"]), int(absf(float(plan["vx"]))), int(absf(float(plan["vy"])))]

func _auto_plan() -> void:
	# the ship's computer tries every setting and picks the cheapest safe one
	var cands := []
	var pick := [entry_angle, entry_throttle, use_chute]
	var s = GameState.ship
	for ang in [1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0]:
		for thr in [0.0, 0.25, 0.5, 0.75, 1.0]:
			for ch in ([true, false] if float(b["rho"]) > 0.0 and s.has_chute() else [false]):
				var e := PE.entry_sim(_entry_params(ang, thr, ch))
				var score := float(e["fuel_used_kg"]) / 1000.0 + maxf(0.0, float(e["speed"]) - 110.0) * 0.3
				score += maxf(0.0, float(e["peak_q_kw"]) - 300.0) * 0.05 + maxf(0.0, float(e["peak_g"]) - 5.0) * 4.0
				if e["outcome"] != "ok" or float(e["fuel_used_kg"]) >= s.fuel_t * 1000.0 - 1.0:
					score += 1000.0
				cands.append([score, ang, thr, ch])
	cands.sort_custom(func(x, y): return x[0] < y[0])
	var best_c := -1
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
	print("PLAN %s angle %.1f throttle %.2f chute %s chance %d" % [b["id"], entry_angle, entry_throttle, use_chute, best_c])
	GameState.say("Computer: entry angle %.1f°, braking %d%%%s." % [entry_angle, int(entry_throttle * 100.0), ", parachute on" if use_chute and float(b["rho"]) > 0.0 else ""])
	_entry_mode()

func _commit_entry() -> void:
	if plan["outcome"] != "ok":
		var s = GameState.ship
		s.fuel_t = maxf(0.0, s.fuel_t - float(plan["fuel_used_kg"]) / 1000.0)
		GameState.say("The lander %s and climbs back to the ship. Fuel used: %.1f t." % ["skipped off the air" if plan["outcome"] == "skip" else "never dropped low enough", float(plan["fuel_used_kg"]) / 1000.0])
		GameState.notify()
		_entry_mode()
		return
	_clear_ui()
	entry_info = UI.label(_entry_text(), UI.CREAM, 8)
	_place(entry_info, Vector2(424, 14))
	anim_t = 0.0

func _finish_entry() -> void:
	var s = GameState.ship
	var q := float(plan["peak_q_kw"])
	if q > s.heat_limit_kw():
		s.damage((q - s.heat_limit_kw()) / 20.0)
		s.hull = maxf(5.0, s.hull)
		GameState.say("Heat shield overloaded on entry (%d kW/m²) — hull damaged." % int(q))
	if float(plan["peak_g"]) > 8.0:
		s.damage(10.0)
		s.hull = maxf(5.0, s.hull)
		GameState.say("%.0f g on entry — the crew are shaken and the frame strained." % float(plan["peak_g"]))
	_descent_mode()

# --- Descent: a 2D gravity lander game ----------------------------------------
# World is 3200 m wide, drawn at K px per metre. Steer onto the gold pad:
# tilt with Left/Right, fire the engine with Up/W/Space. Gravity pulls harder on
# bigger worlds; air adds drag (helps slow you) and wind gusts (push you off course).

const K := 0.2
const WORLD_M := 12000.0
const BASE_Y := 252.0
const LW := 40.0
const N_PTS := 481
const FOOT := 150.0          # distance between the lander's outer feet (m)
const SAFE_SLOPE := 8.0      # degrees: settles fine
const MAX_SLOPE := 12.0      # degrees: legs cope (Apollo-style limit), steeper = hard landing
const TIP_SLOPE := 20.0      # degrees: tips over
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
const SAFE_DOWN := 4.0       # m/s: a soft landing is slower than this
const SAFE_SIDE := 3.0       # m/s sideways
const SAFE_TILT := 12.0      # degrees from upright
const CRASH_DOWN := 10.0     # beyond these it is a crash, not just a hard landing
const CRASH_SIDE := 6.0
const CRASH_TILT := 26.0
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
	return s.retro_thrust_kn() * 1000.0 / (s.total_mass_t() * 1000.0 * float(b["g_ms2"]))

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

func _descent_mode() -> void:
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
	var vx := float(plan["vx"])
	var vy := float(plan["vy"])
	st = {"x": 600.0, "alt": HANDOVER_M, "vx": vx, "vy": vy, "angle": clampf(atan2(-vx, -vy), -1.2, 1.2),
		"mass_kg": s.total_mass_t() * 1000.0, "fuel_kg": s.fuel_t * 1000.0, "drag_n": 0.0}
	st0 = st.duplicate()
	crash_t = -1.0
	spin = 0.0
	sparks.clear()
	crash_box = null
	_build_terrain()
	GameState.notify()
	_descent_controls()
	if _want_guide():
		_show_guide()

## Touch, on the way down: a stick to tilt and a big BURN, because both thumbs work at once there.
## (Two of the scene's own buttons cannot be held together by touch: the second finger let go of the
## first, so BURN died whenever you tilted. 22 Dec audit.)
func touch_controls() -> Dictionary:
	if mode == "descent" and not landed and guide_box == null and crash_box == null:
		return {"stick": "h", "primary": ["BURN", KEY_SPACE]}
	return {}

func _descent_controls() -> void:
	# the buttons say what they do: hold LEFT / RIGHT to tilt, hold BURN to fire the engine
	var left := UI.button("◀ LEFT", func(): pass, 58)
	left.button_down.connect(func(): rot_hold = -1)
	left.button_up.connect(func(): rot_hold = 0)
	var hold := UI.button("BURN", func(): pass, 90)
	hold.button_down.connect(func(): burn_hold = true)
	hold.button_up.connect(func(): burn_hold = false)
	var right := UI.button("RIGHT ▶", func(): pass, 58)
	right.button_down.connect(func(): rot_hold = 1)
	right.button_up.connect(func(): rot_hold = 0)
	for k in [left, hold, right]:
		k.visible = not TouchPad.active      # the pad has them
	_place(UI.row([left, hold, right,
		UI.help(func(): TelemetryExplain.show_card("descent", {"rho": rho_now, "v": float(st["vy"]), "mass_kg": float(st["mass_kg"]), "g_ms2": float(b["g_ms2"])})),
		UI.help(func(): TelemetryExplain.show_card("twr", {"thrust_kn": GameState.ship.retro_thrust_kn(), "mass_t": float(st["mass_kg"]) / 1000.0, "g_ms2": float(b["g_ms2"])})),
		UI.help(func(): TelemetryExplain.show_card("radar", {"foot": FOOT}))]), Vector2(14, 292))
	var how := "Stick: tilt   BURN: fires the engine" if TouchPad.active else "LEFT / RIGHT (A, D) tilt   BURN (▲, W, Space) fires the engine"
	_place(UI.label(how + "\nLand on the gold PAD: under 4 m/s down, 3 m/s sideways, 12° tilt", UI.PALE, 8), Vector2(230 if TouchPad.active else 352, 292))
	info = UI.label("", UI.CREAM, 8)
	info.visible = false                 # the readout is drawn, coloured against the safe limits
	_place(info, Vector2(482, 16))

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
		"   tilt against a drift and burn to stop it.",
		"Fly to the gold PAD. Low down, the radar paints flat ground green.",
		"Touch down slower than 4 m/s down and 3 m/s sideways, less than 12° from upright.",
		"   The readout turns green when you are safe, amber when it will hurt, red for a crash.",
	]
	if tier == "support":
		lines.append("When BURN NOW flashes, hold BURN until you are slow.")
	else:
		lines.append("A burn slows you when engine/weight is above 1: a = T ÷ m − g (%.2f m/s² here)." % maxf(0.0, GameState.ship.retro_thrust_kn() * 1000.0 / (GameState.ship.total_mass_t() * 1000.0) - float(b["g_ms2"])))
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
	pc.position = Vector2(10, 34)           # left of the readout, so the numbers stay in view
	pc.custom_minimum_size = Vector2(452, 0)
	ui_root.add_child(pc)
	return pc
var demo_step := 0
func _demo() -> void:
	var k := 0.3 if "--quickland" in OS.get_cmdline_user_args() else 1.0   # --quickland: straight to the landing
	if "--descentnow" in OS.get_cmdline_user_args() and demo_step == 0:     # stills of the descent backdrop
		demo_step = 5
		_entry_mode(); _auto_plan(); _commit_entry(); _finish_entry()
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
		demo_step = 3; _entry_mode()
	elif demo_step == 3 and t > 11.0 * k:
		demo_step = 4; _auto_plan()
	elif demo_step == 4 and t > 14.0 * k:
		demo_step = 5; _commit_entry()
	elif demo_step == 5 and mode == "descent" and "--crashdemo" in OS.get_cmdline_user_args() and retries == 0:
		# the recorded crash: no burn at all, then the CRASH card, then RETRY
		if crash_box != null and crash_t > 5.0:
			retry_descent()
	elif demo_step == 5 and mode == "descent" and not landed:
		_autopilot()

func _autopilot() -> void:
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
	var a_net := maxf(GameState.ship.retro_thrust_kn() * 1000.0 / float(st["mass_kg"]) - float(b["g_ms2"]), 0.5)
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
	if mode == "entry" and anim_t >= 0.0:
		anim_t += delta
		if anim_t >= ENTRY_ANIM_T:
			anim_t = -1.0
			_finish_entry()
			return
	if mode != "descent":
		queue_redraw()
	if mode == "descent":
		_update_dust(delta)
		_update_crash(delta)
	if mode != "descent" or landed or guide_box != null:
		if landed:
			since_touch += delta
		if mode == "descent":
			queue_redraw()                   # the guide card waits; the wreck still tumbles
		return
	var s = GameState.ship
	# time warp: the long coast high up runs ×8 or ×4, the last few hundred metres in real time
	var h0 := float(st["alt"]) - _contact_h(float(st["x"]))
	var far := absf(target - float(st["x"])) > 450.0
	warp = 8 if h0 > 700.0 else (4 if h0 > 280.0 or (far and h0 > 120.0) else (2 if h0 > 60.0 else 1))
	var sim_dt := delta * warp
	var rot := rot_hold
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): rot = -1
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): rot = 1
	st["angle"] = clampf(float(st["angle"]) + rot * 1.4 * delta, -1.2, 1.2)
	var burn := _keys_burn()
	var thrust: float = s.retro_thrust_kn() * 1000.0 if burn else 0.0
	wind = PE.gust_ms(float(b["pressure_bar"]), t)
	# the air gets thinner the higher you are (scale height); the map's datum is 0 m
	rho_now = PE.rho_at(float(b["rho"]), maxf(float(st["alt"]), 0.0), scale_h)
	var steps := 4 * warp
	for i in steps:
		st = PE.lander_step(st, sim_dt / steps, float(b["g_ms2"]), thrust, rho_now, CD, AREA, s.RETRO_VE, wind)
	# the engine blast kicks up dust once it is close to the ground
	if burn and s.fuel_t > 0.0 and h0 < 70.0:
		var n := int(ceil((70.0 - h0) / 12.0))
		for i in n:
			_dust_puff(float(st["x"]), 1.0 - h0 / 70.0)
	if float(st["x"]) < 60.0 or float(st["x"]) > WORLD_M - 60.0:
		st["x"] = clampf(float(st["x"]), 60.0, WORLD_M - 60.0)
		st["vx"] = 0.0
	cam_x = clampf(float(st["x"]) - 0.35 * 640.0 / K, 0.0, WORLD_M - 640.0 / K)
	s.fuel_t = float(st["fuel_kg"]) / 1000.0
	var h := float(st["alt"]) - _contact_h(float(st["x"]))
	var vt := PE.terminal_velocity(float(st["mass_kg"]), float(b["g_ms2"]), rho_now, CD, AREA)
	info.text = ("TIME ×%d\n" % warp if warp > 1 else "TIME ×1 (real)\n") + "Height %d m\nDown %.1f m/s\nSideways %.1f m/s %s\nTilt %d°\nGround slope %d°\nFuel %.2f t\nGravity %.2f m/s²\nEngine/weight %.1f\n%s\nWind %s" % [
		maxi(0, int(h)), maxf(0.0, -float(st["vy"])), absf(float(st["vx"])), "→" if float(st["vx"]) > 0.5 else ("←" if float(st["vx"]) < -0.5 else ""),
		int(rad_to_deg(float(st["angle"]))), int(_slope_deg(float(st["x"]))), s.fuel_t, float(b["g_ms2"]), _twr(),
		"Air none (vacuum)" if rho_now <= 0.0 else "Air %.3f kg/m³, fall limit %d m/s" % [rho_now, int(vt)],
		"none" if float(b["pressure_bar"]) <= 0.0 else "%.0f m/s %s" % [absf(wind), "→" if wind > 0 else "←"]]
	GameState.notify()
	queue_redraw()
	if h <= 0.0:
		st["alt"] = _contact_h(float(st["x"]))
		_touchdown()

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
	var why := "%.1f m/s down, %.1f m/s sideways, tilt %d°, ground slope %d°" % [vy, vx, int(tilt), int(slope)]
	crash_info = {"down": vy, "side": vx, "tilt": tilt, "slope": slope, "rough": rough}
	if vy > CRASH_DOWN or vx > CRASH_SIDE or tilt > CRASH_TILT or slope > TIP_SLOPE:
		s.damage(60.0)
		result = "CRASH"
		GameState.say("Crash! %s — heavy hull damage." % why)
	elif vy > SAFE_DOWN or vx > SAFE_SIDE or tilt > SAFE_TILT or slope > MAX_SLOPE or rough > 8.0:
		s.damage(20.0)
		result = "HARD LANDING"
		GameState.say("Hard landing (%s) — landing legs damaged.%s" % [why, " Look for green on the landing radar: flatter ground." if slope > MAX_SLOPE or rough > 8.0 else ""])
	else:
		result = "SOFT LANDING"
		GameState.say("Soft landing (%s). Rover ready." % why)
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
		var worst := [[down / CRASH_DOWN, "You hit the ground at %d m/s. A safe landing is under 4 m/s: hold BURN earlier to slow your fall." % int(round(down))],
			[side / CRASH_SIDE, "You were sliding sideways at %d m/s (safe is under 3). Tilt against the slide and burn to stop it.%s" % [int(round(side)), " The wind pushes you too: watch the Wind line." if float(b.get("pressure_bar", 0.0)) > 0.0 else ""]],
			[tilt / CRASH_TILT, "The lander was tipped %d° over (safe is under 12°). Level it with LEFT / RIGHT before you touch down." % int(round(tilt))],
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
		var a_net: float = GameState.ship.retro_thrust_kn() * 1000.0 / maxf(1.0, float(st.get("mass_kg", 1000.0))) - float(b["g_ms2"])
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
	GameState.say("Retry: the lander climbs back to %.1f km (%.1f t of fuel)." % [HANDOVER_M / 1000.0, RETRY_FUEL_T])
	GameState.notify()

# --- Draw --------------------------------------------------------------------

func _w2s(x: float, alt: float) -> Vector2:
	return Vector2((x - cam_x) * K, BASE_Y - alt * K)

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
			_draw_spectrum(Rect2(196, 80, 418, 150))
			UI.strip().draw(ci, Rect2(0, 284, 640, 50))
		"entry":
			_draw_entry(ci)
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

func _draw_entry(ci: RID) -> void:
	# side view: the curve of the world, its air, and the predicted path down
	var cx := 300.0
	var rad := 560.0
	var cy := 250.0 + rad
	draw_texture_rect(globe_tex, Rect2(cx - rad, cy - rad, rad * 2.0, rad * 2.0), false, PlanetArt.tint(b))
	if float(b["rho"]) > 0.0:
		var glow := Color(b.get("glow", "#9fc7ff"))
		for k in 10:
			draw_arc(Vector2(cx, cy), rad + 2.0 + k * 3.0, PI, TAU, 96, Color(glow, 0.10 - k * 0.009), 3.0)
	var pts: PackedVector2Array = plan.get("points", PackedVector2Array())
	var d_max := maxf(float(plan.get("downrange_m", 1.0)), 1.0)
	var h0 := float(plan.get("h0", 15000.0))
	var path := PackedVector2Array()
	for p in pts:
		var xs := 40.0 + p.x / d_max * 340.0
		var ys := cy - sqrt(maxf(rad * rad - pow(xs - cx, 2.0), 0.0)) - p.y / h0 * 190.0
		path.append(Vector2(xs, ys))
	if path.size() > 1:
		draw_polyline(path, Color(UI.GOLD, 0.85), 1.5, true)
		draw_string(get_theme_default_font(), path[0] + Vector2(-4, 18), "leave orbit", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
		draw_string(get_theme_default_font(), path[path.size() - 1] + Vector2(-30, -10), "landing zone", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
		# lander marker: start of the path, or flying along it once committed
		var f := clampf((anim_t - DEORBIT_T) / (ENTRY_ANIM_T - DEORBIT_T), 0.0, 1.0) if anim_t >= 0.0 else 0.0
		var idx := f * (path.size() - 1)
		var a := path[int(idx)]
		var bq := path[mini(int(idx) + 1, path.size() - 1)]
		var pos := a.lerp(bq, idx - int(idx))
		var mv := (bq - a).normalized() if bq != a else Vector2.RIGHT
		# entry heating: only where there is air. Hot plasma builds in front of the heat shield
		# and streams off behind; it peaks part-way down, where speed and air together are greatest
		var heat := 0.0
		if anim_t >= DEORBIT_T and float(b["rho"]) > 0.0:
			heat = clampf(float(plan.get("peak_q_kw", 0.0)) / 400.0, 0.15, 1.0) * pow(sin(f * PI), 1.5)
		if heat > 0.03:
			for k in 6:
				var tp := pos - mv * (6.0 + k * 7.0 * (1.0 + heat))
				draw_circle(tp, (5.0 - k * 0.6) * (0.6 + heat), Color(1.0, 0.45 + 0.06 * k, 0.2, heat * (0.5 - k * 0.07)))
			draw_texture_rect(flame_tex, Rect2(pos + mv * 3.0 - Vector2(14, 14) * (1.0 + heat), Vector2(28, 28) * (1.0 + heat)), false, Color(1, 0.55, 0.35, heat))
			draw_arc(pos, 9.0 + heat * 3.0, mv.angle() - 1.1, mv.angle() + 1.1, 16, Color(1.0, 0.85, 0.6, heat), 2.0, true)
			draw_string(get_theme_default_font(), pos + Vector2(12, -12), "PLASMA %d kW/m²" % int(float(plan["peak_q_kw"]) * pow(sin(f * PI), 1.5)), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(1.0, 0.7, 0.4))
		elif anim_t >= DEORBIT_T and f < 0.6:
			draw_string(get_theme_default_font(), pos + Vector2(12, -12), "no air: no heating", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
		# the ship stays in orbit at the start; the lander drops away from it
		var sh := path[0] + Vector2(-26.0 * f * 4.0 if anim_t >= 0.0 else 0.0, -8.0)
		draw_set_transform(sh, PI / 2.0, Vector2.ONE)
		var ek := 30.0 / Sizes.SHIP_M                    # entry view: ship 30 px long, lander to the same scale
		draw_texture_rect(ship_tex, Rect2(-15.0 * ship_tex.get_width() / ship_tex.get_height(), -15, 30.0 * ship_tex.get_width() / ship_tex.get_height(), 30), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var lpx := Sizes.LANDER_M * 30.0 / Sizes.SHIP_M
		draw_texture_rect(lander_top, Rect2(pos - Vector2(lpx, lpx) * 0.5, Vector2(lpx, lpx)), false)
		draw_arc(pos, 8.0, 0, TAU, 16, Color(UI.GOLD, 0.8), 1.0, true)
	if anim_t >= 0.0 and anim_t < DEORBIT_T:
		_draw_deorbit(ci, anim_t / DEORBIT_T)
	UI.screen().draw(ci, Rect2(410, 2, 226, 270))
	var font := get_theme_default_font()
	var y := 170.0
	for v in _entry_verdicts():
		draw_string(font, Vector2(426, y), v[0], HORIZONTAL_ALIGNMENT_LEFT, 200, 8, v[1])
		y += 12.0
	# chance meter
	var cc := UI.LOGO if chance >= 80 else (UI.GOLD if chance >= 50 else UI.DANGER)
	draw_rect(Rect2(426, 236, 196, 6), Color(UI.INK, 0.8))
	draw_rect(Rect2(426, 236, 196 * chance / 100.0, 6), cc)
	# plain-English explanation, bottom left
	draw_rect(Rect2(8, 8, 396, 30), Color(UI.INK, 0.7))
	draw_multiline_string(font, Vector2(14, 20), _entry_why(), HORIZONTAL_ALIGNMENT_LEFT, 386, 8, 2, UI.CREAM)
	UI.strip().draw(ci, Rect2(0, 284, 640, 50))

func deorbit_dv() -> Array:
	# from a circular orbit to an ellipse whose low point touches the ground:
	# v = √(GM ÷ r₁) now, and v = √(2GM r₂ ÷ (r₁ (r₁ + r₂))) on the new ellipse (vis-viva)
	var gm := float(b["g_ms2"]) * pow(float(b["radius_m"]), 2.0)
	var r2 := float(b["radius_m"])
	var r1 := r2 + float(plan.get("h0", 100000.0))
	var v1 := sqrt(gm / r1)
	var va := sqrt(2.0 * gm * r2 / (r1 * (r1 + r2)))
	return [v1, va, v1 - va]

func _draw_deorbit(ci: RID, f: float) -> void:
	# cut-in: the lander leaves the ship, turns tail-first and fires against its motion
	var box := Rect2(14, 46, 260, 150)
	draw_rect(box, Color(0.01, 0.015, 0.03, 0.94))
	draw_rect(box, Color(UI.GOLD, 0.7), false, 1.0)
	var font := get_theme_default_font()
	# the world's limb along the bottom of the box (we are in orbit above it)
	var lc := Vector2(box.get_center().x, box.end.y + 560.0)
	var limb := PackedVector2Array()
	for i in 41:
		var xx := box.position.x + box.size.x * i / 40.0
		limb.append(Vector2(xx, maxf(lc.y - sqrt(maxf(600.0 * 600.0 - pow(xx - lc.x, 2.0), 0.0)), box.position.y)))
	var top := limb.duplicate()
	limb.append(box.end)
	limb.append(Vector2(box.position.x, box.end.y))
	draw_colored_polygon(limb, dust_colour().darkened(0.35))
	if float(b["rho"]) > 0.0:
		draw_polyline(top, Color(b.get("glow", "#9fc7ff"), 0.6), 2.0, true)
	var ship_p := Vector2(box.position.x + 60.0 + f * 20.0, box.position.y + 58.0)
	draw_set_transform(ship_p, PI / 2.0, Vector2.ONE)
	var dk := 60.0 / Sizes.SHIP_M                         # cut-in: ship 60 px long, lander and bar to the same scale
	var dh := Sizes.SHIP_M * dk
	var dw := dh * ship_tex.get_width() / ship_tex.get_height()
	draw_texture_rect(ship_tex, Rect2(-dw * 0.5, -dh * 0.5, dw, dh), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# separation, turn round, burn
	var sep := smoothstep(0.0, 0.35, f)
	var turn := smoothstep(0.25, 0.5, f)
	var lp := ship_p + Vector2(18.0 + 50.0 * sep + 30.0 * smoothstep(0.5, 1.0, f), 20.0 + 16.0 * sep + 22.0 * smoothstep(0.5, 1.0, f))
	var ang := lerpf(PI / 2.0, -PI / 2.0, turn)      # nose forward, then engine forward
	if f > 0.5:
		var fl := 14.0 + randf() * 6.0
		draw_set_transform(lp, ang, Vector2.ONE)
		draw_texture_rect(flame_tex, Rect2(-5, 6, 10, fl), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_set_transform(lp, ang, Vector2.ONE)
	var lw2 := Sizes.LANDER_M * 60.0 / Sizes.SHIP_M
	draw_texture_rect(lander_top, Rect2(-lw2 * 0.5, -lw2 * 0.5, lw2, lw2), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var dv := deorbit_dv()
	draw_string(font, box.position + Vector2(8, 14), "DEORBIT BURN" if f > 0.5 else ("UNDOCK" if f < 0.3 else "TURN TAIL-FIRST"), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.GOLD)
	draw_string(font, box.position + Vector2(8, 96), "orbit v = √(GM ÷ r) = %d m/s" % int(dv[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	draw_string(font, box.position + Vector2(8, 108), "slow to %d m/s: the low point drops to the ground" % int(dv[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	draw_string(font, box.position + Vector2(8, 122), "Δv = %d m/s" % int(dv[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	draw_string(font, box.position + Vector2(150, 14), Sizes.line("ship", "lander"), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	Sizes.draw_bar(self, font, box.position + Vector2(150, 22), 60.0 / Sizes.SHIP_M, 10.0)

func _draw_descent(ci: RID) -> void:
	_draw_descent_sky()
	# wind-blown dust streaks (only where there is air)
	if absf(wind) > 0.5:
		for i in 26:
			var yy := fmod(i * 37.0, 230.0) + 20.0
			var xx := fposmod(i * 91.0 + t * wind * 6.0, 700.0) - 30.0
			draw_line(Vector2(xx, yy), Vector2(xx - signf(wind) * minf(absf(wind), 30.0) * 0.6, yy), Color(0.9, 0.8, 0.65, 0.25), 1.0)
	# terrain: textured polygon with a lit rim
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var i0 := maxi(0, int(cam_x / WORLD_M * (N_PTS - 1)) - 1)
	var i1 := mini(N_PTS - 1, int((cam_x + 640.0 / K) / WORLD_M * (N_PTS - 1)) + 2)
	for i in range(i0, i1 + 1):
		pts.append(_w2s(WORLD_M * i / (N_PTS - 1), terrain[i]))
	var n_top := pts.size()
	pts.append(Vector2(pts[n_top - 1].x, 360)); pts.append(Vector2(pts[0].x, 360))
	for p in pts:
		uvs.append(Vector2((p.x + cam_x * K) / 900.0, p.y / 900.0))
	draw_polygon(pts, PackedColorArray([Color(0.8, 0.78, 0.76)]), uvs, ground_tex)
	draw_polyline(pts.slice(0, n_top), Color(1, 1, 1, 0.22), 1.0, true)
	# landing radar: once low enough it paints the ground green (safe), gold (marginal) or nothing
	var h_now := float(st.get("alt", 0.0)) - _contact_h(float(st.get("x", 0.0)))
	var r_m: float = GameState.ship.radar_m()
	if h_now < r_m:
		var a := clampf((r_m - h_now) / 300.0, 0.0, 1.0) * (0.75 + 0.25 * sin(t * 4.0))
		var xx := maxf(FOOT, floorf(cam_x / 10.0) * 10.0)
		while xx <= minf(WORLD_M - FOOT, cam_x + 640.0 / K):
			var sl := _slope_deg(xx)
			var rgh := _rough_m(xx)
			var c := Color(0, 0, 0, 0)
			if sl <= SAFE_SLOPE and rgh <= 4.0:
				c = Color(0.35, 1.0, 0.45, 0.85 * a)
			elif sl <= MAX_SLOPE and rgh <= 8.0:
				c = Color(UI.GOLD, 0.6 * a)
			if c.a > 0.0:
				var p0 := _w2s(xx - 5.0, _ground_at(xx - 5.0)) + Vector2(0, -2)
				var p1 := _w2s(xx + 5.0, _ground_at(xx + 5.0)) + Vector2(0, -2)
				draw_line(p0, p1, c, 2.0)
			xx += 10.0
		draw_string(get_theme_default_font(), Vector2(14, 34), "LANDING RADAR  green = flat, safe   gold = risky   none = too steep or rocky", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(UI.LOGO, a))
	_draw_pad()
	# lander, rotated about its feet; the legs (the lower 30% of the picture) squash on touchdown
	var lh := LW * lander.get_height() / lander.get_width()
	var feet := _w2s(float(st.get("x", 0.0)), float(st.get("alt", 0.0)))
	draw_set_transform(feet, float(st.get("angle", 0.0)), Vector2.ONE)
	if _keys_burn() and GameState.ship.fuel_t > 0.0 and not landed:
		var fl := 16.0 + randf() * 8.0
		draw_texture_rect(flame_tex, Rect2(-7, -lh * 0.16, 14, fl), false)
	var tw := lander.get_width()
	var th := lander.get_height()
	var split := 0.70
	var leg_h := lh * (1.0 - split)
	draw_texture_rect_region(lander, Rect2(-LW * 0.5, -leg_h + leg_c, LW, leg_h - leg_c), Rect2(0, th * split, tw, th * (1.0 - split)))
	draw_texture_rect_region(lander, Rect2(-LW * 0.5, -lh + leg_c, LW, lh * split), Rect2(0, 0, tw, th * split))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# dust from the engine blast and the landing
	var dcol := dust_colour()
	for d in dust:
		var q := _w2s(float(d["x"]), float(d["alt"])) - Vector2(0, float(d["r"]))   # sits on the ground, not in it
		draw_circle(q, float(d["r"]), Color(dcol, clampf(float(d["life"]), 0.0, 1.0) * 0.32))
	# a crash: a fireball at first, then sparks and debris
	if crash_t >= 0.0 and crash_t < 0.7:
		var fb := _w2s(float(st.get("x", 0.0)), float(st.get("alt", 0.0)) + 10.0)
		var rr := 6.0 + crash_t * 60.0
		draw_texture_rect(flame_tex, Rect2(fb - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, Color(1, 1, 1, 1.0 - crash_t / 0.7))
		draw_circle(fb, rr * 0.6, Color(1.0, 0.75, 0.35, 0.6 * (1.0 - crash_t / 0.7)))
	for d in sparks:
		var q2 := _w2s(float(d["x"]), float(d["alt"]))
		var a2 := clampf(float(d["life"]), 0.0, 1.0)
		draw_circle(q2, 1.4, Color(1.0, 0.7, 0.3, a2) if d["hot"] else Color(0.45, 0.42, 0.4, a2))
	if warp > 1:
		draw_string(get_theme_default_font(), Vector2(0, 58), "TIME ×%d  ▸▸" % warp, HORIZONTAL_ALIGNMENT_CENTER, 470, 16, Color(UI.GOLD, 0.9))
		draw_string(get_theme_default_font(), Vector2(0, 72), "speeded up — real time for the last 60 m", HORIZONTAL_ALIGNMENT_CENTER, 470, 7, UI.PALE)
	# shadow / height line straight down to the ground
	var gy := _w2s(float(st.get("x", 0.0)), _ground_at(float(st.get("x", 0.0)))).y
	if gy - feet.y > 6.0:
		draw_dashed_line(feet + Vector2(0, 3), Vector2(feet.x, gy), Color(UI.LOGO, 0.35), 1.0, 4.0)
	# readout bezel: each number coloured against its limit (green safe, amber hard, red crash)
	var vy := absf(float(st.get("vy", 0.0)))
	var vx := absf(float(st.get("vx", 0.0)))
	var tilt := absf(rad_to_deg(float(st.get("angle", 0.0))))
	var slope_now := _slope_deg(float(st.get("x", 0.0)))
	var going_down := float(st.get("vy", 0.0)) < 0.0
	var c_down := _safe_col(vy if going_down else 0.0, SAFE_DOWN, CRASH_DOWN)
	var c_side := _safe_col(vx, SAFE_SIDE, CRASH_SIDE)
	var c_tilt := _safe_col(tilt, SAFE_TILT, CRASH_TILT)
	var c_slope := _safe_col(slope_now, MAX_SLOPE, TIP_SLOPE)
	var worst := UI.LOGO
	for cc in [c_down, c_side, c_tilt]:
		if cc == UI.DANGER or (cc == UI.GOLD and worst == UI.LOGO):
			worst = cc
	UI.screen().draw(ci, Rect2(470, 4, 164, 190))
	draw_rect(Rect2(482, 11, 140, 2), worst)
	var font := get_theme_default_font()
	var s2 = GameState.ship
	var rows := [
		["TIME ×%d%s" % [warp, " (real)" if warp == 1 else ""], UI.PALE],
		["Height %d m" % maxi(0, int(h_now)), UI.CREAM],
		["Down %.1f m/s   (safe < 4)" % (vy if going_down else 0.0) + ("   ↑ rising" if not going_down and vy > 0.5 else ""), c_down],
		["Sideways %.1f m/s %s (safe < 3)" % [vx, "→" if float(st.get("vx", 0.0)) > 0.5 else ("←" if float(st.get("vx", 0.0)) < -0.5 else " ")], c_side],
		["Tilt %d°   (safe < 12°)" % int(tilt), c_tilt],
		["Ground slope %d°   (safe < 12°)" % int(slope_now), c_slope],
		["Fuel %.2f t" % s2.fuel_t, UI.DANGER if s2.fuel_t < 0.3 else UI.CREAM],
		["Gravity %.2f m/s²   Engine/weight %.1f" % [float(b["g_ms2"]), _twr()], UI.PALE],
		["Air none (vacuum)" if rho_now <= 0.0 else "Air %.3f kg/m³" % rho_now, UI.PALE],
		["Wind " + ("none" if float(b["pressure_bar"]) <= 0.0 else "%.0f m/s %s" % [absf(wind), "→" if wind > 0 else "←"]), UI.PALE],
	]
	for k in rows.size():
		draw_string(font, Vector2(480, 26 + k * 16), String(rows[k][0]), HORIZONTAL_ALIGNMENT_LEFT, 150, 8, rows[k][1])
	draw_rect(Rect2(8, 8, 452, 16), Color(UI.INK, 0.75))
	draw_string(font, Vector2(14, 20), _difficulty_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	# Support: BURN NOW when the engine needs all the height that is left to stop you
	if not landed and going_down and String(GameState.story.difficulty) == "support" and not _keys_burn():
		var a_net: float = s2.retro_thrust_kn() * 1000.0 / maxf(1.0, float(st.get("mass_kg", 1000.0))) - float(b["g_ms2"])
		if a_net > 0.05:
			var s_need := (vy * vy - 4.0) / (2.0 * a_net)
			if vy > 3.0 and h_now < s_need * 1.4 + 20.0:
				var fl := 0.6 + 0.4 * sin(t * 14.0)
				draw_rect(Rect2(70, 124, 330, 48), Color(UI.INK, 0.7))       # a dark tab so it reads over a bright sky
				draw_string(font, Vector2(0, 150), "BURN NOW", HORIZONTAL_ALIGNMENT_CENTER, 470, 26, Color(UI.DANGER, fl))
				draw_string(font, Vector2(0, 166), "hold BURN: you need %d m to slow down and %d m are left" % [int(ceil(s_need)), int(h_now)], HORIZONTAL_ALIGNMENT_CENTER, 470, 8, UI.CREAM)
	if result != "":
		var rc := UI.LOGO if result == "SOFT LANDING" else (UI.GOLD if result == "HARD LANDING" else UI.DANGER)
		if crash_box == null:
			draw_string(font, Vector2(0, 120), result, HORIZONTAL_ALIGNMENT_CENTER, 470, 22, rc)
		if result != "CRASH":
			draw_string(font, Vector2(0, 136), "the rover rolls out…", HORIZONTAL_ALIGNMENT_CENTER, 470, 8, UI.CREAM)
	UI.strip().draw(ci, Rect2(0, 284, 640, 50))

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

func _draw_descent_sky() -> void:
	var tint := PlanetArt.ground_tint(b)
	if _own_horizon():
		draw_texture_rect(horizon, Rect2(0, -70, 640, 360), false, tint)
		return
	var sc := sky_colours()
	var y_line := -70.0 + HORIZON_LINE * 360.0
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(640, 0), Vector2(640, y_line + 4), Vector2(0, y_line + 4)]),
		PackedColorArray([sc[0], sc[0], sc[1], sc[1]]))
	var air := float(b.get("pressure_bar", 0.0)) > 0.001
	if not air:
		var r := RandomNumberGenerator.new()
		r.seed = hash(String(b.get("id", "")) + "|stars")
		for k in 90:
			draw_circle(Vector2(r.randf() * 640.0, r.randf() * y_line), r.randf_range(0.4, 1.1), Color(1, 1, 1, r.randf_range(0.25, 0.8)))
		draw_circle(Vector2(560, 40), 4.0, Color(1.0, 0.97, 0.88))           # the Sun, small and hard-edged
	else:
		draw_circle(Vector2(560, 60), 7.0, Color(sc[1].lightened(0.5), 0.35))    # the Sun, a pale smudge in the haze
	# only the ground band of the borrowed painting, tinted toward this world
	var tw := float(horizon.get_width())
	var th := float(horizon.get_height())
	draw_texture_rect_region(horizon, Rect2(0, y_line, 640, 290.0 - y_line), Rect2(0, th * HORIZON_LINE, tw, th * (1.0 - HORIZON_LINE)), tint)
	if air:
		# haze over the far ground, fading towards the viewer
		draw_polygon(PackedVector2Array([Vector2(0, y_line), Vector2(640, y_line), Vector2(640, y_line + 50), Vector2(0, y_line + 50)]),
			PackedColorArray([Color(sc[1], 0.75), Color(sc[1], 0.75), Color(sc[1], 0.0), Color(sc[1], 0.0)]))

func _safe_col(v: float, safe: float, bad: float) -> Color:
	return UI.LOGO if v <= safe else (UI.GOLD if v <= bad else UI.DANGER)

func _draw_pad() -> void:
	# the landing pad the radar picked: gold posts at its ends, a line along it and its name;
	# off screen, an arrow at the edge with the distance
	var font := get_theme_default_font()
	var a := target - target_half
	var c := target + target_half
	var y_a := _ground_at(a)
	var y_c := _ground_at(c)
	var pa := _w2s(a, y_a)
	var pc := _w2s(c, y_c)
	if pc.x < 0.0 or pa.x > 470.0:
		var right := pa.x > 470.0
		var d_km := absf(target - float(st.get("x", 0.0))) / 1000.0
		# up in the sky, on a dark tab, so it reads over any ground
		var ex := 452.0 if right else 18.0
		var ty := 96.0
		draw_rect(Rect2(ex - (66.0 if right else 4.0), ty - 10, 74, 22), Color(UI.INK, 0.75))
		var tip := Vector2(ex + (8.0 if right else -8.0), ty)
		draw_colored_polygon(PackedVector2Array([tip, Vector2(ex, ty - 6), Vector2(ex, ty + 6)]), UI.GOLD)
		draw_string(font, Vector2(ex - (62.0 if right else -6.0), ty + 4), "PAD %.1f km" % d_km, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
		return
	var pulse := 0.75 + 0.25 * sin(t * 3.0)
	draw_line(pa + Vector2(0, -3), pc + Vector2(0, -3), Color(UI.GOLD, 0.9 * pulse), 3.0)
	for q in [pa, pc]:
		draw_line(q, q + Vector2(0, -16), UI.GOLD, 1.5)
		draw_colored_polygon(PackedVector2Array([q + Vector2(0, -16), q + Vector2(8, -13), q + Vector2(0, -10)]), Color(UI.GOLD, pulse))
	draw_string(font, (pa + pc) * 0.5 + Vector2(-30, -22), "LANDING PAD", HORIZONTAL_ALIGNMENT_CENTER, 60, 8, UI.GOLD)

func smoke_test() -> void:
	_analyse_mode()
	_map_mode()
	site = Vector2(0.4, 0.05)
	_map_mode()
	_entry_mode()
	_auto_plan()
	_commit_entry()
	_finish_entry()
	_process(0.1)
	mode = "scan"
	_scan_mode()
