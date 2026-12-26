extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## Leaving a world: countdown, engine flare, lift-off, a gravity turn, the ground
## falling away until the world's curve shows, the engine cuts off at orbital speed,
## then the lander meets the ship and docks. Any key or click skips it.
## The climb is flown for real before it plays: thrust T, mass m (falling as fuel
## burns, ṁ = T ÷ ve), gravity GM ÷ r² and the "lift" of sideways speed v² ÷ r.
## The engine cuts off when sideways speed reaches v = √(GM ÷ r).

const UI = preload("res://src/scenes/ui_kit.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")
const Sizes = preload("res://src/sim/Sizes.gd")

const T_COUNT := 1.6           # countdown and ignition
const T_LIFT := 1.6            # lift-off in real time
const T_CLIMB := 6.4           # the rest of the climb, time-warped
const T_DOCK := 3.2            # meet the ship and dock
const LIFT_SIM := 1.6          # sim seconds shown in real time
const FEET := Vector2(320, 252)
const LW := 40.0

var b: Dictionary
var gm := 0.0
var rad := 0.0
var h_t := 0.0                 # target orbit height
var v_c := 0.0                 # orbital speed there
var thrust := 0.0
var ve := 0.0
var m0 := 0.0
var samples: Array = []        # [t, x, h, vx, vh, pitch, m]
var t_meco := 0.0
var boosted := false           # engine too weak for this world: shown with extra thrust
var t := 0.0
var done_cb: Callable
var finished := false
var lander: Texture2D
var ship_tex: Texture2D
var flame_tex: Texture2D
var ground_tex: Texture2D
var horizon: Texture2D
var backdrop: Texture2D
var globe_sp: Sprite2D
var back: Control
var dust: Array = []

func setup(body: Dictionary, mass_kg: float, thrust_n: float, ve_ms: float, cb: Callable) -> void:
	b = body
	done_cb = cb
	rad = float(b["radius_m"])
	gm = float(b["g_ms2"]) * rad * rad
	h_t = clampf(rad * 0.08, 100000.0, 500000.0)
	v_c = sqrt(gm / (rad + h_t))
	thrust = thrust_n
	ve = ve_ms
	m0 = mass_kg
	if thrust / m0 < float(b["g_ms2"]) * 1.15:
		boosted = true
		thrust = m0 * float(b["g_ms2"]) * 1.6
	_fly()

func _fly() -> void:
	# a gravity turn: straight up first, then the nose tips over towards the horizon
	var x := 0.0
	var h := 0.0
	var vx := 0.0
	var vh := 0.0
	var m := m0
	var tt := 0.0
	var dt := 0.25
	var rise := clampf(h_t * 0.015, 600.0, 4000.0)
	samples.append([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, m, 1.0])
	while tt < 4000.0 and m > m0 * 0.15:
		var r := rad + h
		var a := thrust / m
		var pitch := 0.0
		var thr := 1.0
		if h > rise:
			# guidance: time to go is the longer of "speed up sideways" and "climb the rest";
			# then ask for the upward acceleration that arrives at the orbit's height with
			# no climb left,  a_up = 6 Δh ÷ t² − 4 v_up ÷ t  (plus gravity, less the v² ÷ r "lift"),
			# and the sideways acceleration that reaches v = √(GM ÷ r) in the same time.
			# On small worlds that needs less than full thrust, so the engine throttles down.
			var dh := maxf(h_t - h, 0.0)
			var t_go := maxf(maxf((sqrt(gm / r) - vx) / a, sqrt(6.0 * dh / a)), 2.0)
			var need_up := 6.0 * (h_t - h) / (t_go * t_go) - 4.0 * vh / t_go + gm / (r * r) - vx * vx / r
			var need_x := maxf((sqrt(gm / r) - vx) / t_go, 0.05)
			var mag := Vector2(need_x, need_up).length()
			if mag <= a:
				thr = maxf(mag / a, 0.1)
				pitch = atan2(need_x, need_up)
			else:
				pitch = acos(clampf(need_up / a, -0.4, 1.0))
			pitch = maxf(pitch, deg_to_rad(8.0) * clampf((h - rise) / rise, 0.0, 1.0))
		var ah := a * thr * cos(pitch) - gm / (r * r) + vx * vx / r
		var ax := a * thr * sin(pitch)
		vh += ah * dt
		vx += ax * dt
		h = maxf(0.0, h + vh * dt)
		x += vx * dt
		m -= thrust * thr / ve * dt
		tt += dt
		samples.append([tt, x, h, vx, vh, pitch, m, thr])
		if vx >= sqrt(gm / (rad + h)):
			break
	t_meco = tt

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	lander = load("res://assets/surface/lander_pod_side.png")   # tools/surface/render_lander.gd --side
	ship_tex = load(GameState.ship.sprite_path())
	ground_tex = PlanetArt.ground(b)
	horizon = PlanetArt.horizon(b)
	backdrop = load("res://assets/map/backdrop.jpg")
	back = PlanetShade.make_back(self, _draw_back)
	globe_sp = PlanetShade.sprite(self, PlanetArt.globe(b), PlanetArt.tex_key(b), Vector2(-0.8, 0.6), b)   # lit from the upper left once turned
	globe_sp.visible = false
	globe_sp.rotation = PI / 2.0     # show the equator along the top, not the blurry pole
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1.0, 0.95, 0.75, 1.0))
	gr.set_color(1, Color(1.0, 0.5, 0.15, 0.0))
	gt.gradient = gr
	flame_tex = gt
	var skip := UI.button("SKIP ▸", _finish, 64)
	skip.position = Vector2(566, 300)
	add_child(skip)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_finish()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		_finish()

func _finish() -> void:
	if finished:
		return
	finished = true
	if done_cb.is_valid():
		done_cb.call()

func total_time() -> float:
	return T_COUNT + T_LIFT + T_CLIMB + T_DOCK

func _process(delta: float) -> void:
	t += delta
	_dust_update(delta)
	if t >= total_time():
		_finish()
	queue_redraw()
	back.queue_redraw()

# --- the timeline ---------------------------------------------------------------------

func sim_time() -> float:
	# real seconds → seconds of the flown climb
	if t < T_COUNT:
		return 0.0
	if t < T_COUNT + T_LIFT:
		return (t - T_COUNT) / T_LIFT * LIFT_SIM
	return lerpf(LIFT_SIM, t_meco, clampf((t - T_COUNT - T_LIFT) / T_CLIMB, 0.0, 1.0))

func warp() -> int:
	if t < T_COUNT + T_LIFT or t >= T_COUNT + T_LIFT + T_CLIMB:
		return 1
	return int(round((t_meco - LIFT_SIM) / T_CLIMB))

func state() -> Array:
	var st := sim_time()
	var i := clampi(int(st / 0.25), 0, samples.size() - 1)
	var j := mini(i + 1, samples.size() - 1)
	var a: Array = samples[i]
	var c: Array = samples[j]
	var f := clampf((st - float(a[0])) / 0.25, 0.0, 1.0)
	var out := []
	for k in a.size():
		out.append(lerpf(float(a[k]), float(c[k]), f))
	return out

func _scale(h: float) -> float:
	# pixels per metre: zooms out as you climb, so the ground falls away
	return 0.2 * 300.0 / (300.0 + h)

func _feet_y(h: float) -> float:
	return FEET.y - minf(h * _scale(h), 90.0)

func _engine_on() -> bool:
	return t > T_COUNT - 0.7 and t < T_COUNT + T_LIFT + T_CLIMB

# --- drawing ---------------------------------------------------------------------------

func _draw_back(c: Control) -> void:
	var s := state()
	var h: float = s[2]
	# the sky darkens as the air thins; stars come out
	c.draw_texture_rect(backdrop, Rect2(-40, -20, 720, 405), false)
	var air := float(b["rho"]) > 0.0
	var sky_a := clampf(1.0 - h / (40000.0 if air else 3000.0), 0.0, 1.0)
	if sky_a > 0.0:
		c.draw_texture_rect(horizon, Rect2(0, -70 - h * _scale(h) * 0.5, 640, 360), false, Color(PlanetArt.ground_tint(b), sky_a))

func _draw() -> void:
	var font := get_theme_default_font()
	var s := state()
	var x: float = s[1]
	var h: float = s[2]
	var k := _scale(h)
	var fy := _feet_y(h)
	var gy := fy + h * k                       # the ground line under the lander
	var rs := rad * k                          # the world's radius on screen
	var docking := t >= T_COUNT + T_LIFT + T_CLIMB
	# the ground: flat and textured low down, the whole curved world (planet shader) high up
	var globe_a := clampf((9000.0 - rs) / 6000.0, 0.0, 1.0)
	globe_sp.visible = globe_a > 0.0
	if globe_sp.visible:
		PlanetShade.place(globe_sp, Rect2(Vector2(320 - rs, gy), Vector2(rs, rs) * 2.0), Color(PlanetArt.tint(b), globe_a))
		if float(b["rho"]) > 0.0:
			draw_arc(Vector2(320, gy + rs), rs + 3.0, PI * 1.05, PI * 1.95, 96, Color(b.get("glow", "#9fc7ff"), 0.35 * globe_a), 5.0, true)
	if globe_a < 1.0:
		var off := fposmod(x * k, 900.0)
		var pts := PackedVector2Array([Vector2(0, gy), Vector2(640, gy), Vector2(640, 360), Vector2(0, 360)])
		var uvs := PackedVector2Array()
		for p in pts:
			uvs.append(Vector2((p.x + off) / 900.0, (p.y - gy) / 900.0))
		draw_polygon(pts, PackedColorArray([Color(0.8, 0.78, 0.76, 1.0 - globe_a)]), uvs, ground_tex)
		draw_line(Vector2(0, gy), Vector2(640, gy), Color(1, 1, 1, 0.2 * (1.0 - globe_a)), 1.0)
		# the launch pad, left behind as the lander flies downrange
		var px := 320.0 - x * k
		draw_rect(Rect2(px - 30, gy - 2, 60, 4), Color(UI.GOLD, 0.8 * (1.0 - globe_a)))
	# exhaust trail: where the lander has been (it bends over in the gravity turn)
	if t > T_COUNT and not docking:
		var st := sim_time()
		var n := 26
		for i in n:
			var tb := st * float(i) / n
			var q: Array = samples[clampi(int(tb / 0.25), 0, samples.size() - 1)]
			var sp := Vector2(320.0 + (float(q[1]) - x) * k, fy - (float(q[2]) - h) * k)
			draw_circle(sp, 1.0 + 2.0 * float(i) / n, Color(1.0, 0.8, 0.55, 0.12 + 0.25 * float(i) / n))
	for d in dust:
		draw_circle(Vector2(d["x"], d["y"]), float(d["r"]), Color(_dust_col(), clampf(float(d["life"]), 0.0, 1.0) * 0.55))
	if docking:
		_draw_dock(font, gy, rs)
	else:
		_draw_lander(Vector2(320, fy), float(s[5]))
	_draw_panel(font, s)
	if t < T_COUNT:
		var n := 3 - int(t / (T_COUNT / 3.0))
		draw_string(font, Vector2(0, 120), "%d" % maxi(n, 1) if t < T_COUNT - 0.25 else "LIFT-OFF", HORIZONTAL_ALIGNMENT_CENTER, 470, 26, UI.GOLD)
	if warp() > 1:
		draw_string(font, Vector2(0, 40), "TIME ×%d  ▸▸" % warp(), HORIZONTAL_ALIGNMENT_CENTER, 470, 16, Color(UI.GOLD, 0.9))

func _draw_lander(feet: Vector2, pitch: float, w: float = LW) -> void:
	var lh := w * lander.get_height() / lander.get_width()
	draw_set_transform(feet, pitch, Vector2.ONE)
	if _engine_on():
		var ign := clampf((t - (T_COUNT - 0.7)) / 0.7, 0.0, 1.0)
		var fl := (10.0 + 26.0 * ign) + randf() * 8.0
		draw_texture_rect(flame_tex, Rect2(-9 * ign - 3, -lh * 0.16, 18 * ign + 6, fl), false)
		draw_texture_rect(flame_tex, Rect2(-18 * ign, -lh * 0.1, 36 * ign, fl * 0.5), false, Color(1, 1, 1, 0.5))
	draw_texture_rect(lander, Rect2(-w * 0.5, -lh, w, lh), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

const DOCK_PX_M := 4.0     # docking view: 4 px per metre, the same for ship and lander

func _draw_dock(font: Font, gy: float, rs: float) -> void:
	# in orbit: the ship closes in from ahead, matching speed, and the clamps catch.
	# Ship and lander are drawn from the one table of real lengths (Sizes.gd) at one scale.
	var f := clampf((t - T_COUNT - T_LIFT - T_CLIMB) / (T_DOCK * 0.75), 0.0, 1.0)
	var k := DOCK_PX_M
	var lw := Sizes.LANDER_M * k
	var lh := lw * lander.get_height() / lander.get_width()
	var feet := Vector2(120, 150)
	_draw_lander(feet, PI / 2.0, lw)                  # nose (docking port) to the right
	var port_x := feet.x + lh
	var sh := Sizes.SHIP_M * k                          # ship length on screen
	var sw := sh * ship_tex.get_width() / ship_tex.get_height()
	var gap_m := lerpf(40.0, 0.5, smoothstep(0.0, 1.0, f))
	var sp := Vector2(port_x + gap_m * k + sh * 0.5, feet.y - lerpf(20.0, 0.0, smoothstep(0.0, 1.0, f)))
	draw_set_transform(sp, -PI / 2.0, Vector2.ONE)     # nose towards the lander's docking port
	draw_texture_rect(ship_tex, Rect2(-sw * 0.5, -sh * 0.5, sw, sh), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# the scale: both craft at 4 px per metre
	draw_string(font, Vector2(feet.x - 20, feet.y + sw * 0.5 + 26), Sizes.line("ship", "lander"), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.CREAM)
	Sizes.draw_bar(self, font, Vector2(feet.x - 20, feet.y + sw * 0.5 + 36), k, 10.0)
	var closing := lerpf(4.0, 0.0, f)
	if f < 1.0:
		draw_string(font, Vector2(feet.x - 20, feet.y - sw * 0.5 - 14), "closing %.1f m/s   gap %d m" % [closing, int(gap_m)], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.CREAM)
		if fmod(t, 0.4) < 0.2:
			draw_circle(Vector2(sp.x - sh * 0.5, sp.y), 2.0, Color(0.5, 1.0, 0.6))
	else:
		var fl := clampf((t - T_COUNT - T_LIFT - T_CLIMB - T_DOCK * 0.75) * 3.0, 0.0, 1.0)
		draw_arc(Vector2(port_x, feet.y), 6.0 + 20.0 * fl, 0, TAU, 32, Color(0.6, 1.0, 0.7, 1.0 - fl), 2.0, true)
		draw_string(font, Vector2(0, 250), "DOCKED ✓", HORIZONTAL_ALIGNMENT_CENTER, 470, 18, Color(0.5, 1.0, 0.6))

func _draw_panel(font: Font, s: Array) -> void:
	var px := 478.0
	UI.screen().draw(get_canvas_item(), Rect2(px - 8, 6, 164, 214))
	var g_now := gm / pow(rad + float(s[2]), 2.0)
	var m: float = s[6]
	var lines := [
		["ASCENT — " + String(b["name"]).to_upper(), UI.GOLD, 9],
		["TIME ×%d" % warp() if warp() > 1 else "TIME ×1 (real)", UI.PALE, 7],
		["Height %s km" % ("%.1f" % (float(s[2]) / 1000.0)), UI.CREAM, 8],
		["Up %d m/s   across %d m/s" % [int(s[4]), int(s[3])], UI.CREAM, 8],
		["Nose %d° from upright" % int(rad_to_deg(float(s[5]))), UI.CREAM, 8],
		["Engine ÷ weight  T ÷ mg = %.1f" % (thrust / (m * g_now)), UI.CREAM, 8],
		["Throttle %d%%" % int(float(s[7]) * 100.0) if _engine_on() else ("Engine off" if t > T_COUNT else "Engine starting"), UI.CREAM, 8],
		["Mass %.1f t (fuel burns: ṁ = T ÷ ve)" % (m / 1000.0), UI.CREAM, 7],
		["Orbit %d km up" % int(h_t / 1000.0), UI.CREAM, 8],
		["Target  v = √(GM ÷ r) = %.2f km/s" % (v_c / 1000.0), Color(0.5, 1.0, 0.6), 7],
	]
	var y := 22.0
	for ln in lines:
		draw_string(font, Vector2(px, y), ln[0], HORIZONTAL_ALIGNMENT_LEFT, 152, ln[2], ln[1])
		y += 15.0
	var fr := clampf(float(s[3]) / v_c, 0.0, 1.0)
	draw_rect(Rect2(px, y - 6, 148, 6), Color(UI.INK, 0.8))
	draw_rect(Rect2(px, y - 6, 148 * fr, 6), Color(0.5, 1.0, 0.6) if fr >= 0.999 else UI.GOLD)
	y += 12.0
	var stage := "IGNITION" if t < T_COUNT else ("LIFT-OFF" if t < T_COUNT + T_LIFT else ("GRAVITY TURN" if t < T_COUNT + T_LIFT + T_CLIMB * 0.97 else ("ENGINE CUT-OFF: IN ORBIT" if t < T_COUNT + T_LIFT + T_CLIMB else "DOCKING")))
	draw_string(font, Vector2(px, y), stage, HORIZONTAL_ALIGNMENT_LEFT, 152, 8, UI.GOLD)
	if boosted:
		draw_string(font, Vector2(px, y + 12), "(engine too weak here: shown boosted)", HORIZONTAL_ALIGNMENT_LEFT, 152, 6, UI.DANGER)
	draw_string(font, Vector2(px, 203), "Booster: first ¾ of the speed. You: the last ¼", HORIZONTAL_ALIGNMENT_LEFT, 152, 6, UI.PALE)
	draw_string(font, Vector2(px, 214), "Any key: skip", HORIZONTAL_ALIGNMENT_LEFT, 152, 7, UI.PALE)

func _dust_col() -> Color:
	var cols: Array = b.get("colours", [])
	return (Color(cols[0]) if not cols.is_empty() else Color(0.6, 0.55, 0.5)).lerp(Color(0.8, 0.76, 0.68), 0.45)

# --- dust at lift-off -------------------------------------------------------------------

func _dust_update(delta: float) -> void:
	var s := state()
	var h: float = s[2]
	if _engine_on() and h < 40.0:
		var gy := _feet_y(h) + h * _scale(h)
		for i in 5:
			var side := -1.0 if randf() < 0.5 else 1.0
			dust.append({"x": 320.0 + side * randf_range(4, 20), "y": gy - randf_range(0, 3), "vx": side * randf_range(40, 140),
				"vy": -randf_range(5, 40), "life": randf_range(0.6, 1.3), "r": randf_range(1.5, 3.5)})
	var air := float(b["rho"]) > 0.0
	for d in dust:
		d["life"] = float(d["life"]) - delta
		d["x"] = float(d["x"]) + float(d["vx"]) * delta
		d["y"] = float(d["y"]) + float(d["vy"]) * delta
		if air:
			d["vx"] = float(d["vx"]) * exp(-delta * 2.0)
			d["vy"] = float(d["vy"]) * exp(-delta * 2.0)
			d["r"] = float(d["r"]) + delta * 5.0
		else:
			d["vy"] = float(d["vy"]) + 60.0 * delta
	dust = dust.filter(func(d): return float(d["life"]) > 0.0)
	if dust.size() > 300:
		dust = dust.slice(dust.size() - 300)
