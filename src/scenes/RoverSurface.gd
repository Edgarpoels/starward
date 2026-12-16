extends Control
## Terrain Vehicle (TV) expedition around the landing site.
## WASD / arrows drive. Space pulses the blue thermal mineral scanner.
## E next to a revealed deposit mines it; E at the lander offers launch.

const PlanetArt = preload("res://src/render/PlanetArt.gd")
const SurfaceEvents = preload("res://src/scenes/SurfaceEvents.gd")
const SurfaceLife = preload("res://src/scenes/SurfaceLife.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const ART = preload("res://src/render/PixelArtGen.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")

const TW := 160
const TH := 84
const SCALE := 4.0
const BASE_SCAN := 150.0

var b: Dictionary
var site := Vector2(0.5, 0.5)
var ground: Texture2D
var ground_mod := Color.WHITE
var rover_tex: Texture2D
var lander_tex: Texture2D
var glow_tex: Texture2D
var tracks: Array = []
var t := 0.0
const ROVER_W := 46.0
var deposits: Array = []
var tv := Vector2(340, 170)
var tv_angle := 0.0
var lander_pos := Vector2(320, 167)
var pulse_r := -1.0
var pulse_cd := 0.0
var mining := -1
var mine_t := 0.0
var hud: Label
var dialog: PanelContainer
var dialog_box: VBoxContainer
var nearest_r := 999.0
var find_pos := Vector2(-999, -999)     # Forebear ruin or living colony, if this world has one
var find_kind := ""
var find_done := false
var ev: SurfaceEvents
var life: SurfaceLife
var storm_t := 0.0
var storm_noted := false

func _ready() -> void:
	b = GameState.galaxy.body(GameState.ship.location)
	site = GameState.ctx.get("site", Vector2(0.5, 0.5))
	if site.x < 0.0:
		site = Vector2(0.5, 0.5)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ground = PlanetArt.ground(b)
	ground_mod = PlanetArt.ground_tint(b)
	rover_tex = load("res://assets/surface/rover_top.png")
	lander_tex = load("res://assets/surface/lander_top.png")
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(0.35, 0.7, 1.0, 0.75)); gr.set_color(1, Color(0.2, 0.5, 1.0, 0.0))
	gt.gradient = gr
	glow_tex = gt
	deposits = GameState.galaxy.site_deposits(b["id"], site, 640.0, 300.0)   # keep ore above the HUD, where the rover can drive
	if GameState.ship.survey_mark(b["id"], "land"):
		GameState.story.note("land_" + String(b["id"]))
		GameState.story.note("land_" + String(b.get("world", "")))
	ev = SurfaceEvents.new(b, "%s|%d|%d" % [b["id"], int(site.x * 1000.0), int(site.y * 1000.0)])
	life = SurfaceLife.new(b, "%s|%d|%d" % [b["id"], int(site.x * 1000.0), int(site.y * 1000.0)], GameState.story.artefacts)
	if not life.critters.is_empty():
		GameState.say("Life scanner: %d creatures moving nearby. Drive close to scan them." % life.critters.size())
	if "--roverdemo" in OS.get_cmdline_user_args():
		ev.quake_cd = minf(ev.quake_cd, 3.0)
		ev.target = 0.9
		for v in ev.vents:
			v["cd"] = 1.0
	if b.has("ruin"):
		find_kind = "ruin"
	elif b.get("life", false):
		find_kind = "life"
	if find_kind != "":
		var fr := RandomNumberGenerator.new()
		fr.seed = hash(b["id"])
		find_pos = Vector2(fr.randf_range(90, 560), fr.randf_range(60, 260))
		if find_pos.distance_to(lander_pos) < 90.0:
			find_pos.x = 560.0 if find_pos.x > lander_pos.x else 90.0
		GameState.say("Sensors: %s on the surface!" % ("regular structures — ruins?" if find_kind == "ruin" else "movement and warmth — something alive?"))
	hud = UI.label("", UI.CREAM, 9)
	hud.position = Vector2(14, 295)
	add_child(hud)
	var helps := UI.row([
		UI.help(func(): TelemetryExplain.show_card("scanner", {"r": nearest_r})),
		UI.help(func(): TelemetryExplain.show_card("quake", ev.last_quake if not ev.last_quake.is_empty() else {"geo": ev.geo})),
		UI.help(func(): TelemetryExplain.show_card("weather", {"body": b, "level": ev.level})),
		UI.help(func(): var s = GameState.ship; TelemetryExplain.show_card("ascent", {"g_ms2": float(b["g_ms2"]), "radius_m": float(b["radius_m"]), "mass_t": s.total_mass_t()})),
	])
	helps.position = Vector2(536, 300)
	add_child(helps)
	dialog = PanelContainer.new()
	dialog.position = Vector2(150, 60)
	dialog.visible = false
	dialog_box = VBoxContainer.new()
	dialog.add_child(dialog_box)
	add_child(dialog)

func _scan_range() -> float:
	return (BASE_SCAN + GameState.ship.scan_bonus_px()) * (ev.scan_mult() if ev != null else 1.0)

var demo_done := false
func _demo_dir() -> Vector2:
	if t < 0.3 and pulse_r < 0.0 and pulse_cd <= 0.0:
		pulse_r = 0.0; pulse_cd = 1.2
	if t > 2.5 and t < 2.7 and pulse_cd <= 0.0:
		pulse_r = 0.0; pulse_cd = 1.2
	var best := -1
	for i in deposits.size():
		if deposits[i]["revealed"] and (best < 0 or tv.distance_to(deposits[i]["pos"]) < tv.distance_to(deposits[best]["pos"])):
			best = i
	if t > 12.0:
		get_tree().quit()
	if best < 0 or mining >= 0 or demo_done:
		return Vector2(1, 0.3).normalized() if best < 0 and t < 6.0 else Vector2.ZERO
	var to: Vector2 = deposits[best]["pos"] - tv
	if to.length() < 12.0:
		_interact(); demo_done = t > 9.0
		return Vector2.ZERO
	return to.normalized()

func _process(delta: float) -> void:
	t += delta
	var s = GameState.ship
	if "--roverdemo" in OS.get_cmdline_user_args() and not dialog.visible and mining < 0:
		var dd := _demo_dir()
		if dd != Vector2.ZERO:
			tv_angle = dd.angle()
			tv = (tv + dd * 100.0 * delta).clamp(Vector2(14, 14), Vector2(626, 280))
			if tracks.is_empty() or tracks[-1]["p"].distance_to(tv) > 5.0:
				tracks.append({"p": tv, "a": tv_angle})
	if not dialog.visible and mining < 0:
		var dir := Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y += 1.0
		if dir != Vector2.ZERO:
			dir = dir.normalized()
			tv_angle = dir.angle()
			# lower gravity = more bounce and less grip, so the TV is a bit quicker
			var speed := 90.0 + 40.0 * (1.0 - clampf(float(b["g"]) / 0.4, 0.0, 1.0))
			# thicker air = more drag, so the TV is slower (Mars barely, Venus a crawl)
			speed /= 1.0 + float(b["rho"]) * 0.5
			speed *= GameState.ship.wheel_speed()
			tv = (tv + dir * speed * delta).clamp(Vector2(14, 14), Vector2(626, 280))
			if tracks.is_empty() or tracks[-1]["p"].distance_to(tv) > 5.0:
				tracks.append({"p": tv, "a": tv_angle})
				if tracks.size() > 260:
					tracks.pop_front()
	var wx: Dictionary = ev.update(delta, tv)
	tv = (tv + Vector2(wx["push"]) * delta).clamp(Vector2(14, 14), Vector2(626, 280))
	if float(wx["hurt"]) > 0.0:
		s.damage(float(wx["hurt"]))
	if String(wx["say"]) != "":
		GameState.say(wx["say"])
	if float(wx.get("quake", 0.0)) > 0.0:
		GameState.story.note("quake")
		if float(wx["quake"]) >= 5.0:
			GameState.story.note("quake5")
	if ev.level > 0.6:
		storm_t += delta
		if storm_t > 8.0 and not storm_noted:
			storm_noted = true
			GameState.story.note("storm_drive")
			GameState.say("You drove through the storm. The Weather Office will want this data.")
	var lr: Dictionary = life.update(delta, tv)
	if float(lr["hurt"]) > 0.0:
		s.damage(float(lr["hurt"]))
	if String(lr["scanned"]) != "":
		_catalogue(String(lr["scanned"]))
	if wx["stop_mining"] and mining >= 0:
		mining = -1
		mine_t = 0.0
	if wx["uncover"]:
		for d in deposits:
			if d.get("buried", false) and d["pos"].distance_to(tv) < 260.0:
				d["buried"] = false
				d["revealed"] = true
	position = ev.offset()
	if pulse_cd > 0.0:
		pulse_cd -= delta
	if pulse_r >= 0.0:
		pulse_r += 380.0 * delta
		for d in deposits:
			if not d["revealed"] and tv.distance_to(d["pos"]) <= pulse_r and pulse_r <= _scan_range() \
					and (not d.get("buried", false) or s.deep_scan()):
				d["revealed"] = true
		if pulse_r <= _scan_range() and life.reveal(tv, pulse_r):
			GameState.say("The pulse finds something regular and very old under the dust. An artefact?")
		if pulse_r > _scan_range():
			pulse_r = -1.0
	if mining >= 0:
		mine_t += delta * 1.8 * (1.0 + 0.15 * (s.skill("Engineering") - 1)) * s.drill_speed()
		if mine_t >= 1.2:
			_finish_mine()
	nearest_r = 999.0
	for d in deposits:
		nearest_r = minf(nearest_r, tv.distance_to(d["pos"]))
	var found := 0
	for d in deposits:
		if d["revealed"]:
			found += 1
	hud.text = "Space: pulse  E: mine / board   Found %d   Cargo %.1f / %d t  Hull %d%%  %s\n%s" % [
		found, s.cargo_mass_t(), int(s.cargo_cap_t()), int(s.hull), "MINING…" if mining >= 0 else "", ev.hud()]
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or dialog.visible:
		return
	if event.keycode == KEY_SPACE and pulse_cd <= 0.0:
		pulse_r = 0.0
		pulse_cd = 1.2
	elif event.keycode in [KEY_E, KEY_ENTER]:
		_interact()

func _find() -> void:
	find_done = true
	var st = GameState.story
	var s = GameState.ship
	if find_kind == "life":
		if not b["id"] in st.samples:
			st.samples.append(b["id"])
		s.xp_for("Medicine", 30.0)
		s.credits += 1200.0
		s.xp_for("Science", 20.0)
		GameState.say("The Doctor seals a sample of living cells (%d samples). They are already adapting to the flares' radiation." % st.samples.size())
	else:
		s.xp_for("Science", 40.0)
		s.credits += 2000.0
		GameState.say("Earth's Science Council wires a 2,000 MU grant for the ruin survey.")
		match String(b["ruin"]):
			"forebears":
				if st.add_clue("forebears"):
					GameState.say("★ New clue: Forebear ruins! Carvings of a ring of machines round a dark star, breathing fire into old suns.")
				else:
					GameState.say("More Forebear carvings: the same ring of machines.")
			"array_fault_ruin":
				st.set_flag("fault_ruin")
				if st.has_clue("forebears") and st.add_clue("array_fault"):
					GameState.say("★ New clue: an aiming dial on the ruin's wall, set 0.3° off its mark. The Kindling's aim has drifted!")
				else:
					GameState.say("A Forebear aiming dial, set 0.3° off its mark. What does it aim? (Learn about the Forebears first.)")

func _interact() -> void:
	if mining >= 0:
		return
	if tv.distance_to(lander_pos) < 22.0:
		_launch_dialog()
		return
	if life.artefact_near(tv):
		_take_artefact()
		return
	if find_kind != "" and not find_done and tv.distance_to(find_pos) < 26.0:
		_find()
		return
	for i in deposits.size():
		var d: Dictionary = deposits[i]
		if d["revealed"] and tv.distance_to(d["pos"]) < 16.0:
			mining = i
			mine_t = 0.0
			return
	# no scanner contact here: dig blind, like the old prospectors
	for i in deposits.size():
		var d: Dictionary = deposits[i]
		if not d["revealed"] and tv.distance_to(d["pos"]) < 18.0:
			d["revealed"] = true
			GameState.say("Digging blind… struck ore! A deposit your scanner %s." % ("missed" if d.get("buried", false) else "had not reached"))
			mining = i
			mine_t = 0.0
			return
	GameState.say("Test dig: only bare rock here. Scan first (Space).")

func _catalogue(sp: String) -> void:
	var st = GameState.story
	var f: Dictionary = SurfaceLife.species(sp)
	var s = GameState.ship
	if sp in st.bestiary:
		GameState.say("%s scanned again: already in the bestiary." % f["name"])
		return
	st.bestiary.append(sp)
	st.note("fauna")
	s.xp_for("Medicine", 25.0)
	s.xp_for("Science", 15.0)
	s.credits += 400.0
	GameState.say("New species: %s (%s)! Bestiary %d of 9. +400 MU from the Zoological Society." % [f["name"], f["diet"], st.bestiary.size()])

func _take_artefact() -> void:
	var st = GameState.story
	var s = GameState.ship
	var a: Dictionary = SurfaceLife.artefact_info(life.artefact["id"])
	life.artefact["taken"] = true
	if a["id"] in st.artefacts:
		return
	st.artefacts.append(a["id"])
	st.note("artefact")
	s.credits += float(a.get("mu", 0))
	s.xp_for("Science", 40.0)
	if a.has("lex") and st.lexicon.has(String(a["race"])):
		st.learn(String(a["race"]), float(a["lex"]))
	GameState.say("Artefact found: %s. %s" % [a["name"], a["text"]])
	GameState.show_history(String(a.get("history", "")))

func _finish_mine() -> void:
	var s = GameState.ship
	var d: Dictionary = deposits[mining]
	var md: Dictionary = GameState.galaxy.minerals[d["id"]]
	var got: float = s.add_cargo(d["id"], float(d["tonnes"]), float(d["purity"]))
	if got <= 0.0:
		GameState.say("Cargo hold full. Sell or refine at the Spaceport.")
	else:
		var pur := " at %d%% purity" % int(float(d["purity"]) * 100.0) if s.skill("Science") >= 2 else " (train Science to read purity)"
		GameState.say("Mined %.1f t of %s (%s)%s" % [got, md["name"], md["formula"], pur])
		GameState.story.note("mined_" + String(d["id"]), got)
		d["tonnes"] = float(d["tonnes"]) - got
		if float(d["tonnes"]) <= 0.05:
			deposits.remove_at(mining)
		s.xp_for("Engineering", 10.0)
	mining = -1
	GameState.notify()

func _launch_dialog() -> void:
	var s = GameState.ship
	for c in dialog_box.get_children():
		c.queue_free()
	var need: float = s.ascent_fuel_t(float(b["g_ms2"]), float(b["radius_m"]))
	dialog_box.add_child(UI.label("Launch back to orbit", UI.GOLD, 12))
	dialog_box.add_child(UI.label("Ship mass %.1f t. Fuel needed %.1f t, fuel on board %.1f t." % [s.total_mass_t(), need, s.fuel_t]))
	var go := UI.button("Launch", func():
		s.fuel_t -= s.ascent_fuel_t(float(b["g_ms2"]), float(b["radius_m"]))
		GameState.notify()
		GameState.goto("OrbitalScan"), 120)
	go.disabled = need > s.fuel_t
	dialog_box.add_child(go)
	if need > s.fuel_t and not s.cargo.is_empty():
		dialog_box.add_child(UI.button("Dump the heaviest cargo lot", func():
			var idx := 0
			for i in s.cargo.size():
				if float(s.cargo[i]["tonnes"]) > float(s.cargo[idx]["tonnes"]):
					idx = i
			s.cargo.remove_at(idx)
			GameState.notify()
			_launch_dialog()))
	if need > s.fuel_t:
		dialog_box.add_child(UI.button("Call a rescue tow (900 MU)", func():
			s.rescue_tow()
			GameState.goto("StarportDeck")))
	dialog_box.add_child(UI.row([UI.button("Keep exploring", func(): dialog.visible = false),
		UI.help(func(): TelemetryExplain.show_card("ascent", {"g_ms2": float(b["g_ms2"]), "radius_m": float(b["radius_m"]), "mass_t": s.total_mass_t()}))]))
	dialog.visible = true

func _draw() -> void:
	# painted ground of this world, cropped to fill the view
	var src_h := ground.get_width() * 334.0 / 640.0
	draw_texture_rect_region(ground, Rect2(0, 0, 640, 334), Rect2(0, (ground.get_height() - src_h) * 0.5, ground.get_width(), src_h), ground_mod)
	# tyre tracks left in the dust
	for i in tracks.size():
		var tr: Dictionary = tracks[i]
		var n := Vector2.from_angle(tr["a"] + PI / 2.0) * 7.0
		var a := 0.05 + 0.18 * float(i) / tracks.size()
		draw_circle(tr["p"] + n, 1.6, Color(0, 0, 0, a))
		draw_circle(tr["p"] - n, 1.6, Color(0, 0, 0, a))
	var font := get_theme_default_font()
	if find_kind == "ruin":
		# a broken ring of Forebear pillars round a dark disc
		draw_circle(find_pos + Vector2(2, 3), 24.0, Color(0, 0, 0, 0.3))
		draw_circle(find_pos, 13.0, Color(0.08, 0.07, 0.1))
		draw_arc(find_pos, 13.0, 0, TAU, 32, Color(1.0, 0.6, 0.25, 0.4 + 0.3 * sin(t * 2.0)), 1.5)
		for k in 9:
			var an := k * TAU / 9.0
			var pp := find_pos + Vector2(cos(an), sin(an) * 0.8) * 21.0
			var h := 6.0 if k % 3 else 2.5
			draw_rect(Rect2(pp - Vector2(2.5, h), Vector2(5, h + 2)), Color(0.62, 0.6, 0.55))
			draw_rect(Rect2(pp - Vector2(2.5, h), Vector2(5, 1.5)), Color(0.82, 0.8, 0.74))
		if not find_done:
			draw_string(font, find_pos + Vector2(-40, -30), "Forebear ruins — drive in, E", HORIZONTAL_ALIGNMENT_CENTER, 80, 7, UI.GOLD)
	elif find_kind == "life":
		for k in 14:
			var an := k * 2.4
			var pp := find_pos + Vector2(cos(an), sin(an)) * (4.0 + k * 1.3)
			var g := 0.5 + 0.5 * sin(t * 3.0 + k)
			draw_circle(pp, 3.5 - k * 0.12, Color(0.3, 0.75 + g * 0.2, 0.55, 0.85))
			draw_circle(pp, 1.2, Color(0.8, 1.0, 0.7, g))
		if not find_done:
			draw_string(font, find_pos + Vector2(-40, -26), "Living colony — drive in, E", HORIZONTAL_ALIGNMENT_CENTER, 80, 7, UI.GOLD)
	# blue thermal glow around revealed deposits (brighter = more tonnes)
	for d in deposits:
		if d["revealed"]:
			var md: Dictionary = GameState.galaxy.minerals[d["id"]]
			var strength := clampf(float(d["tonnes"]) / 4.0, 0.35, 1.0)
			var r := 22.0 + 3.0 * sin(t * 2.5 + float(d["pos"].x))
			draw_texture_rect(glow_tex, Rect2(d["pos"] - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, strength))
			draw_circle(d["pos"], 3.0, Color(md["colour"]))
			draw_arc(d["pos"], 3.5, 0, TAU, 16, Color(UI.PAPER, 0.8), 1.0, true)
			draw_string(font, d["pos"] + Vector2(-34, -12), "%s ~%.0f t" % [_ore_name(d), float(d["tonnes"])], HORIZONTAL_ALIGNMENT_CENTER, 68, 7, UI.PAPER)
	if pulse_r >= 0.0:
		for k in 3:
			var rr := pulse_r - k * 6.0
			if rr > 0.0:
				draw_arc(tv, rr, 0, TAU, 96, Color(0.45, 0.75, 1.0, 0.75 - k * 0.22), 2.0 - k * 0.5, true)
	var lw := 42.0
	draw_texture_rect(lander_tex, Rect2(lander_pos - Vector2(lw, lw) * 0.5, Vector2(lw, lw)), false)
	var rh := ROVER_W * rover_tex.get_height() / rover_tex.get_width()
	draw_set_transform(tv, tv_angle, Vector2.ONE)
	draw_texture_rect(rover_tex, Rect2(-ROVER_W * 0.5, -rh * 0.5, ROVER_W, rh), false)
	if mining >= 0:   # drill sparks
		for k in 4:
			draw_circle(Vector2(ROVER_W * 0.5 + randf() * 4.0, (randf() - 0.5) * rh), 0.9, Color(1.0, 0.85, 0.4))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if mining >= 0:
		draw_rect(Rect2(tv + Vector2(-14, -18), Vector2(28, 3)), Color(UI.INK, 0.7))
		draw_rect(Rect2(tv + Vector2(-14, -18), Vector2(28 * clampf(mine_t / 1.2, 0, 1), 3)), UI.GOLD)
	life.draw(self, font)
	ev.draw(self)
	_draw_scanner_panel(font)
	UI.strip().draw(get_canvas_item(), Rect2(0, 290, 640, 44))

func _ore_name(d: Dictionary) -> String:
	# class 2+ scanners (or a trained Science officer) read the mineral's spectrum
	var s = GameState.ship
	if s.scanner_class() >= 2 or s.skill("Science") >= 2:
		return GameState.galaxy.minerals[d["id"]]["name"]
	return "Unknown ore"

func _draw_scanner_panel(font: Font) -> void:
	# the mineral scanner screen: a sweeping radar and a list of contacts
	var s = GameState.ship
	var r := Rect2(470, 4, 166, 150)
	UI.screen().draw(get_canvas_item(), r)
	var cls: int = s.scanner_class()
	draw_string(font, Vector2(484, 22), "MINERAL SCANNER  C%d" % cls, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	var c := Vector2(512, 62)
	var rad := 30.0
	draw_circle(c, rad, Color(0.02, 0.1, 0.06, 0.9))
	draw_arc(c, rad, 0, TAU, 48, Color(UI.LOGO, 0.6), 1.0, true)
	draw_arc(c, rad * 0.5, 0, TAU, 32, Color(UI.LOGO, 0.25), 1.0, true)
	var sweep := fmod(t * 2.2, TAU)
	for k in 10:
		draw_line(c, c + Vector2.from_angle(sweep - k * 0.06) * rad, Color(UI.LOGO, 0.5 - k * 0.05), 1.0, true)
	var scale_px := rad / _scan_range()
	var near := []
	for d in deposits:
		if d["revealed"]:
			var off: Vector2 = (d["pos"] - tv)
			if off.length() <= _scan_range():
				draw_circle(c + off * scale_px, 1.6, Color(0.5, 0.8, 1.0))
			near.append(d)
	draw_circle(c, 1.5, UI.CREAM)
	near.sort_custom(func(a, bb): return tv.distance_to(a["pos"]) < tv.distance_to(bb["pos"]))
	draw_string(font, Vector2(548, 40), "range %d m" % int(_scan_range() * 2.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	draw_string(font, Vector2(548, 52), "found %d" % near.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	draw_string(font, Vector2(548, 64), "deep: %s" % ("yes" if s.deep_scan() else "no"), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	var y := 104.0
	for d in near.slice(0, 4):
		var off: Vector2 = d["pos"] - tv
		var brg := int(fposmod(rad_to_deg(off.angle()) + 90.0, 360.0))
		draw_string(font, Vector2(482, y), "%s  ~%.0f t  %d m  %03d°" % [_ore_name(d), float(d["tonnes"]), int(off.length() * 2.0), brg], HORIZONTAL_ALIGNMENT_LEFT, 150, 7, UI.CREAM)
		y += 10.0
	if near.is_empty():
		draw_string(font, Vector2(482, y), "Press Space to pulse", HORIZONTAL_ALIGNMENT_LEFT, 150, 7, UI.PALE)

func smoke_test() -> void:
	tv = deposits[0]["pos"] if deposits.size() > 0 else tv
	pulse_r = 0.0
	for i in 30:
		_process(0.05)
	_interact()
	for i in 40:
		_process(0.05)
	tv = lander_pos
	_launch_dialog()
	print("SMOKE rover cargo t = ", GameState.ship.cargo_mass_t())
