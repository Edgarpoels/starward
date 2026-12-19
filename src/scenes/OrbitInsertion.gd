extends Control
## Arriving at a world: a short cut-in seen from above the pole.
##   1. the ship falls in on a hyperbola (it is going faster than escape speed),
##   2. at the lowest point it turns round and fires a braking burn: the path's
##      eccentricity e falls, the open curve closes into an ellipse, then a circle,
##   3. the ship circles in orbit for a moment, then the scan screen opens.
## All the numbers are real for the world: v at the lowest point from energy
## (v² = v∞² + 2GM ÷ r), the target v = √(GM ÷ r), e = r v² ÷ GM − 1.
## Any key or click skips it.

const UI = preload("res://src/scenes/ui_kit.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")

const C := Vector2(232, 150)     # centre of the world on screen
const R_PX := 58.0               # drawn radius of the world
const RP_PX := 96.0              # drawn radius of the orbit (lowest point of every path)
const T_FALL := 1.8
const T_BURN := 2.2
const T_CIRCLE := 2.6
const PERI := -PI / 2.0          # the lowest point is at the top of the screen

var b: Dictionary
var gm := 0.0
var r_m := 0.0                   # orbit radius from the world's centre
var h_m := 0.0
var v_inf := 0.0                 # m/s, arriving speed far away
var v_p := 0.0                   # m/s at the lowest point before braking
var v_c := 0.0                   # m/s for a circular orbit
var e_in := 0.0
var fuel_t := 0.0
var t := 0.0
var done_cb: Callable
var finished := false
var ship_tex: Texture2D
var flame_tex: Texture2D
var backdrop: Texture2D
var globe_sp: Sprite2D
var back: Control
var trail: Array = []
var docking := false

func setup(body: Dictionary, arrive_kms: float, ship: Texture2D, cb: Callable) -> void:
	b = body
	done_cb = cb
	ship_tex = ship
	docking = bool(b.get("dock", false))
	gm = PE.G * float(b["mass_kg"])
	var rad := float(b["radius_m"])
	h_m = 400000.0 if docking else clampf(rad * 0.08, 100000.0, 500000.0)
	r_m = rad + h_m
	v_inf = maxf(arrive_kms, 0.3) * 1000.0
	v_p = sqrt(v_inf * v_inf + 2.0 * gm / r_m)
	v_c = sqrt(gm / r_m)
	e_in = r_m * v_p * v_p / gm - 1.0
	# the fuel this burn would take by the rocket equation, m_fuel = m (1 − e^(−Δv ÷ ve)),
	# shown for the maths only: the orbital tug does the braking, so nothing comes from your tanks
	var s = GameState.ship
	fuel_t = s.total_mass_t() * (1.0 - exp(-(v_p - v_c) / s.CRUISE_VE))

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	backdrop = load("res://assets/map/backdrop.jpg")
	back = PlanetShade.make_back(self, func(c: Control): c.draw_texture_rect(backdrop, Rect2(-40, -20, 720, 405), false, Color(0.75, 0.75, 0.8)))
	globe_sp = PlanetShade.sprite(self, PlanetArt.globe(b), PlanetArt.tex_key(b), Vector2(-0.9, 0.35), b)
	PlanetShade.place(globe_sp, Rect2(C - Vector2(R_PX, R_PX), Vector2(R_PX, R_PX) * 2.0), PlanetArt.tint(b))
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1.0, 0.95, 0.8, 1.0))
	gr.set_color(1, Color(0.5, 0.75, 1.0, 0.0))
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

func _process(delta: float) -> void:
	t += delta
	if t >= T_FALL + T_BURN + T_CIRCLE:
		_finish()
	queue_redraw()

# --- the path -------------------------------------------------------------------

func _burn_f() -> float:
	return clampf((t - T_FALL) / T_BURN, 0.0, 1.0)

func speed_now() -> float:
	if t < T_FALL:
		# falling in: speed grows with the drop, v² = v∞² + 2GM ÷ r (r shrinking to the orbit)
		var th := _theta()
		var r_px := _r(e_in, th)
		var r := r_m * r_px / RP_PX
		return sqrt(v_inf * v_inf + 2.0 * gm / r)
	return lerpf(v_p, v_c, smoothstep(0.0, 1.0, _burn_f()))

func ecc_now() -> float:
	var v := speed_now()
	return maxf(0.0, r_m * v * v / gm - 1.0) if t >= T_FALL else e_in

func _theta_max() -> float:
	return minf(acos(-1.0 / e_in) - 0.12, 2.3) if e_in > 1.0 else 2.3

func _theta() -> float:
	if t < T_FALL:
		var f := t / T_FALL
		return -_theta_max() * pow(1.0 - f, 1.6)
	if t < T_FALL + T_BURN:
		return 0.45 * _burn_f()
	return 0.45 + (t - T_FALL - T_BURN) * 2.4

static func _r(e: float, th: float) -> float:
	return RP_PX * (1.0 + e) / maxf(1.0 + e * cos(th), 0.02)

static func _pt(e: float, th: float) -> Vector2:
	return C + Vector2.from_angle(PERI + th) * minf(_r(e, th), 900.0)

func _conic(e: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var lim := (acos(-1.0 / e) - 0.03) if e >= 1.0 else PI
	var n := 120
	for i in n + 1:
		var th := -lim + 2.0 * lim * i / n
		out.append(_pt(e, th))
	return out

# --- drawing --------------------------------------------------------------------

func _draw() -> void:
	var font := get_theme_default_font()
	var e := ecc_now()
	var th := _theta()
	var burning := t >= T_FALL and t < T_FALL + T_BURN
	var circling := t >= T_FALL + T_BURN
	# the current path: open (hyperbola) while e ≥ 1, closed (ellipse) once e < 1
	var col := Color(1.0, 0.55, 0.4, 0.75) if e >= 1.0 else (Color(UI.GOLD, 0.85) if e > 0.02 else Color(0.5, 1.0, 0.6, 0.9))
	var path := _conic(e)
	draw_polyline(path, col, 1.5, true)
	if e < 1.0:
		draw_line(path[path.size() - 1], path[0], col, 1.5, true)
	# the target orbit, faint, so you can see the path settle onto it
	draw_arc(C, RP_PX, 0, TAU, 96, Color(0.5, 1.0, 0.6, 0.25), 1.0, true)
	# ship
	var p := _pt(e if not circling else 0.0, th)
	var ahead := _pt(e if not circling else 0.0, th + 0.02)
	var fwd := (ahead - p).normalized()
	trail.append(p)
	if trail.size() > 40:
		trail.pop_front()
	for i in trail.size():
		draw_circle(trail[i], 1.0, Color(0.7, 0.95, 1.0, 0.5 * i / trail.size()))
	var face := fwd.angle() + (PI if burning else 0.0)     # turned round to brake
	if burning:
		var fl := 22.0 + randf() * 8.0
		draw_set_transform(p, fwd.angle() - PI / 2.0, Vector2.ONE)
		draw_texture_rect(flame_tex, Rect2(-6, 6, 12, fl), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_set_transform(p, face + PI / 2.0, Vector2.ONE)
	draw_texture_rect(ship_tex, Rect2(-10, -12, 20, 24), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# readout panel
	var px := 404.0
	UI.screen().draw(get_canvas_item(), Rect2(px - 8, 6, 238, 214))
	var nm := String(b["name"]).to_upper()
	draw_string(font, Vector2(px, 24), ("ORBIT, THEN DOCK — " if docking else "ORBIT INSERTION — ") + nm, HORIZONTAL_ALIGNMENT_LEFT, 224, 9, UI.GOLD)
	var stage := "Falling in: faster than escape speed" if t < T_FALL else ("BRAKING BURN" if burning else ("IN ORBIT ✓" if not docking else "IN ORBIT ✓ — docking"))
	draw_string(font, Vector2(px, 38), stage, HORIZONTAL_ALIGNMENT_LEFT, 224, 8, UI.DANGER if t < T_FALL else (UI.GOLD if burning else UI.LOGO))
	var lines := [
		"Orbit %d km up:  r = R + h = %s km" % [int(h_m / 1000.0), _grp(r_m / 1000.0)],
		"Target  v = √(GM ÷ r)",
		"   = √(%s ÷ %s m) = %.2f km/s" % [_sci(gm), _sci(r_m), v_c / 1000.0],
		"Arrive  v² = v∞² + 2GM ÷ r  →  %.2f km/s" % (v_p / 1000.0),
		"Braking burn  Δv = %.2f km/s  (fuel %.2f t)" % [(v_p - v_c) / 1000.0, fuel_t],
		"The orbital tug brakes you: free, no fuel or MU",
		"Path shape  e = r v² ÷ GM − 1",
	]
	var y := 56.0
	for ln in lines:
		draw_string(font, Vector2(px, y), ln, HORIZONTAL_ALIGNMENT_LEFT, 226, 7, UI.CREAM)
		y += 12.0
	# live speed against the target
	var v := speed_now()
	draw_string(font, Vector2(px, 142), "v  %.2f km/s" % (v / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(font, Vector2(px + 120, 142), "target %.2f" % (v_c / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.5, 1.0, 0.6))
	var vmax := maxf(v_p, v_c) * 1.1
	draw_rect(Rect2(px, 150, 220, 6), Color(UI.INK, 0.8))
	draw_rect(Rect2(px, 150, 220 * v / vmax, 6), UI.GOLD if v > v_c * 1.01 else Color(0.5, 1.0, 0.6))
	draw_line(Vector2(px + 220 * v_c / vmax, 147), Vector2(px + 220 * v_c / vmax, 159), Color(0.5, 1.0, 0.6), 1.5)
	var shape := "open curve: would fly past" if e >= 1.0 else ("ellipse: captured!" if e > 0.02 else "circle: orbit")
	draw_string(font, Vector2(px, 176), "e = %.2f   %s" % [e, shape], HORIZONTAL_ALIGNMENT_LEFT, 226, 9, col)
	draw_string(font, Vector2(px, 194), "e > 1 open   e < 1 closed   e = 0 circle", HORIZONTAL_ALIGNMENT_LEFT, 226, 7, UI.PALE)
	draw_string(font, Vector2(px, 208), "Any key: skip", HORIZONTAL_ALIGNMENT_LEFT, 226, 7, UI.PALE)

static func _sci(x: float) -> String:
	var ex := floori(log(x) / log(10.0))
	var d := "⁰¹²³⁴⁵⁶⁷⁸⁹"
	var sup := ""
	for ch in str(ex):
		sup += "⁻" if ch == "-" else d[int(ch)]
	return "%.2f×10%s" % [x / pow(10.0, ex), sup]

static func _grp(x: float) -> String:
	var s := str(int(round(x)))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += " "
		out += s[i]
	return out
