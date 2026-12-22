extends Control
## The way down from orbit to 2.1 km (owner, 22 Dec; design: docs/landing-design/README.md).
##   space  a round window from the exosphere: keep the needle in the green corridor. That is the aiming.
##   wait   the parachute (or, without air, the braking engine) is ready: press to use it
##   chute  the window starts close on the lander and slowly zooms out to the canopy, the ground and
##          the pad, while you move the lander across, against the wind
## then `arrived` hands over to the lander game in OrbitalScan. Heights, speeds, heat and fuel are read
## off the real entry simulation (PhysicsEconomy.entry_sim with "trace"), sped up; the angle you held
## on average is flown through the same simulation to give the arrival speed, heat, load and fuel.

signal arrived(res: Dictionary)      # {plan, off_m (+ = right of the pad), vx}
signal left

const UI = preload("res://src/scenes/ui_kit.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")

const C := Vector2(320, 172)         # the round window
const R := 126.0
const SPACE_S := 22.0
const CHUTE_S := 24.0
const WAIT_S := 7.0                  # then the computer does it for you
const CHUTE_MAX_V := 500.0
const LINED_UP_M := 45.0
const SIDE_MS := 62.0                # how fast you can move across under the canopy

var host                             # OrbitalScan: the world, the ship's numbers, the pictures
var b: Dictionary
var step := "ready"
var t := 0.0                         # time in this step
var tt := 0.0
var auto := false                    # the ship's computer flies
var tier := "core"
var air := false
var canopy := false                  # there is air and a parachute
var rows: Array = []                 # [t, height, speed, density, heat kW/m², fuel used kg]
var plan: Dictionary = {}
var mid := 3.0                       # corridor centre and half-width, degrees
var half := 1.0
var u := 0.35                        # the needle: 0 = centre, ±1 = the edges of the green
var u_sum := 0.0
var u_t := 0.0
var miss := 0.0                      # metres of aim lost outside the corridor
var skip := 0.0
var h_open := 8000.0
var off := 0.0                       # metres right of the pad
var vx := 0.0
var wind := 0.0
var now := {"h": 0.0, "v": 0.0, "rho": 0.0, "q": 0.0, "fuel": 0.0}
var warp_now := 1.0
var back: Control
var globe: Sprite2D
var frame: Control
var bar: Control
var stars := PackedVector2Array()
var fuel0 := 0.0                      # tonnes when you left orbit; the ship's gauge follows the simulation

func setup(h) -> void:
	host = h
	b = h.b
	tier = String(GameState.story.difficulty) if GameState.story else "core"
	air = float(b["rho"]) > 0.0
	fuel0 = GameState.ship.fuel_t
	host._auto_plan()
	canopy = air and host.use_chute and GameState.ship.has_chute()
	_corridor()
	_trace(mid)

func _ready() -> void:
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(b["id"]) + "|approach")
	for i in 110:
		stars.append(C + Vector2.from_angle(rng.randf() * TAU) * R * sqrt(rng.randf()))
	back = PlanetShade.make_back(self, _draw_back)
	globe = PlanetShade.sprite(self, host.globe_tex, PlanetArt.tex_key(b), Vector2(-0.6, -0.75), b)
	frame = Control.new()
	frame.size = size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(_draw_frame)
	add_child(frame)
	bar = Control.new()
	add_child(bar)
	_keys()

# --- the plan ----------------------------------------------------------------

func _params(ang: float) -> Dictionary:
	var p: Dictionary = host._entry_params(ang, host.entry_throttle, host.use_chute)
	p["trace"] = true
	return p

func _corridor() -> void:
	# the angles that the real simulation lands safely, kept to a band a person can fly
	var best: float = host.entry_angle
	var lo := best
	var hi := best
	while lo > 0.6 and best - lo < 1.6 and host._safe(PE.entry_sim(host._entry_params(lo - 0.25, host.entry_throttle, host.use_chute))):
		lo -= 0.25
	while hi - best < 1.6 and host._safe(PE.entry_sim(host._entry_params(hi + 0.25, host.entry_throttle, host.use_chute))):
		hi += 0.25
	half = maxf((hi - lo) * 0.5, 0.5)
	mid = maxf((lo + hi) * 0.5, half + 0.3)

func _trace(ang: float) -> void:
	GameState.ship.fuel_t = fuel0
	plan = PE.entry_sim(_params(ang))
	if plan["outcome"] != "ok":                  # never a dead end: the computer pulls it back to a path that lands
		plan = PE.entry_sim(_params(host.entry_angle))
	rows = plan["rows"]
	if step == "ready":
		h_open = float(plan["chute_h"]) if canopy and float(plan["chute_h"]) > 0.0 else clampf(float(plan["h0"]) * 0.5, 5000.0, 8000.0)
	_read(float(rows[0][1]))

func _read(h: float) -> void:
	# the simulation's numbers at this height (heights only fall)
	var lo := 0
	var hi := rows.size() - 1
	while hi - lo > 1:
		var m := (lo + hi) / 2
		if float(rows[m][1]) > h:
			lo = m
		else:
			hi = m
	var a: Array = rows[lo]
	var c: Array = rows[hi]
	var k := clampf(inverse_lerp(float(a[1]), float(c[1]), h), 0.0, 1.0) if float(a[1]) != float(c[1]) else 0.0
	now = {"h": h, "time": lerpf(a[0], c[0], k), "v": lerpf(a[2], c[2], k), "rho": lerpf(a[3], c[3], k), "q": lerpf(a[4], c[4], k), "fuel": lerpf(a[5], c[5], k)}

func _input_dir() -> Vector2:
	var d := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): d.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): d.x += 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W): d.y -= 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S): d.y += 1.0
	return d

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and step in ["ready", "wait"]:
		get_viewport().set_input_as_handled()
		press()

## the big button: begin, then the parachute or the engine
func press() -> void:
	if step == "ready":
		_go("space")
	elif step == "wait":
		_open()

func _go(s: String) -> void:
	step = s
	t = 0.0
	_keys()

func _open() -> void:
	var side := -1.0 if u_sum >= 0.0 else 1.0        # a steep entry falls short, a shallow one runs long
	off = side * (260.0 + minf(miss, 500.0))
	vx = 0.0
	Sound.play("zz_pod_launch" if not canopy else "zz_bulkhead", -6.0)
	_go("chute")

## demos and tests: straight to the hand-over, as the computer would arrive
func skip_down() -> void:
	step = "done"
	GameState.ship.fuel_t = fuel0
	arrived.emit({"plan": plan, "off_m": -260.0, "vx": 0.0})

func computer(on: bool) -> void:
	auto = on
	if auto and step == "ready":
		press()
	_keys()

func _process(delta: float) -> void:
	tt += delta
	t += delta
	var d := _input_dir()
	match step:
		"space": _space(delta, d.y)
		"wait":
			if t > (1.0 if auto else WAIT_S):
				_open()
		"chute": _chute(delta, d.x)
	if step in ["space", "wait", "chute"]:
		GameState.ship.fuel_t = maxf(0.0, fuel0 - float(now["fuel"]) / 1000.0)
		GameState.notify()
	back.queue_redraw()
	queue_redraw()
	frame.queue_redraw()

func _space(delta: float, push: float) -> void:
	var p := clampf(t / SPACE_S, 0.0, 1.0)
	var h0 := float(plan["h0"])
	var time0 := float(now.get("time", 0.0))
	_read(lerpf(h0, h_open, pow(p, 0.8)))
	warp_now = lerpf(warp_now, (float(now["time"]) - time0) / maxf(delta, 0.001), 0.1)
	if auto:
		push = clampf(-u * 4.0, -1.0, 1.0)
	var drift := 0.55 * sin(t * 0.9 + 0.6) + 0.35 * sin(t * 0.37) + 0.1
	if tier == "stretch":
		drift *= 1.35
	elif tier == "support" and push == 0.0:
		u -= signf(u) * minf(absf(u), delta * 0.9)       # Support: the computer steadies it when you let go
		drift *= 0.5
	u = clampf(u + delta * (drift + 1.7 * push), -3.5, 3.5)
	u_sum += u * delta
	u_t += delta
	if absf(u) > 1.0:
		miss += delta * 80.0
	skip = clampf(skip + delta * (26.0 * (-1.0 - u) if u < -1.0 else -12.0), 0.0, 100.0)
	if p >= 1.0:
		# fly the angle that was really held through the simulation: that is what you arrive with
		var held := u_sum / maxf(u_t, 0.01)
		var h := float(now["h"])
		_trace(clampf(mid + clampf(held, -2.5, 2.5) * half, 0.5, 40.0))
		_read(h)
		_go("wait")

func _chute(delta: float, push: float) -> void:
	var p := clampf(t / CHUTE_S, 0.0, 1.0)
	var time0 := float(now.get("time", 0.0))
	_read(lerpf(h_open, host.HANDOVER_M, pow(p, 0.75)))
	warp_now = lerpf(warp_now, (float(now["time"]) - time0) / maxf(delta, 0.001), 0.1)
	wind = clampf(PE.gust_ms(float(b["pressure_bar"]), tt), -12.0, 12.0) if air else 0.0
	if auto:
		push = clampf(-off / 60.0 - (vx + wind * 0.3) * 0.02, -1.0, 1.0)
	elif tier == "support" and push == 0.0:
		wind *= 0.4
	vx += (SIDE_MS * push + wind - vx) * minf(1.0, delta * 1.6)
	off = clampf(off + vx * delta, -1300.0, 1300.0)
	if p >= 1.0:
		step = "done"
		GameState.ship.fuel_t = fuel0        # OrbitalScan takes off what the flight really used
		arrived.emit({"plan": plan, "off_m": off, "vx": vx})

# --- keys --------------------------------------------------------------------

func touch_controls() -> Dictionary:
	match step:
		"ready": return {"primary": ["BEGIN", KEY_SPACE]}
		"space": return {"stick": "all"}
		"wait": return {"primary": ["CHUTE" if canopy else "ENGINE", KEY_SPACE]}
		"chute": return {"stick": "h"}
	return {}

func _keys() -> void:
	for c in bar.get_children():
		c.queue_free()
	var reach := maxf(0.0, TouchPad.px(48.0) - UI.SLIM_H - 4.0) if TouchPad.active else 0.0
	var ks: Array = []
	if step == "ready":
		if not TouchPad.active:
			ks.append(UI.slim("BEGIN (Space)", press, 100, true, reach))
		ks.append(UI.slim("BACK", func(): left.emit(), 56, false, reach))
	elif step == "wait" and not TouchPad.active:
		ks.append(UI.slim("OPEN PARACHUTE (Space)" if canopy else "START ENGINE (Space)", press, 150, true, reach))
	ks.append(UI.slim("COMPUTER" + (" ON" if auto else ""), func(): computer(not auto), 86, auto, reach))
	var s = GameState.ship
	var cards := [["orbit", func(): TelemetryExplain.show_card("orbit", {"g_ms2": float(b["g_ms2"]), "radius_m": float(b["radius_m"]), "name": b["name"]})],
		["angle", func(): TelemetryExplain.show_card("entry", {"angle": mid + u * half, "v0": float(plan["v0"])})],
		["heat", func(): TelemetryExplain.show_card("heat", {"q": float(plan["peak_q_kw"]), "gload": float(plan["peak_g"]), "limit": s.heat_limit_kw()})],
		["chute", func(): TelemetryExplain.show_card("chute", {})]]
	if not air:
		cards = cards.slice(0, 2)
	if step == "ready":
		cards.append(["chance", func(): TelemetryExplain.show_card("chance", {"runs": host.chance_runs, "ok": int(round(host.chance * host.chance_runs / 100.0))})])
	for cd in cards:
		ks.append(UI.slim(String(cd[0]) + " ?", cd[1], 44, false, reach))
	var row := UI.row(ks)
	row.position = Vector2(126 if TouchPad.active else 8, UI.BAR.position.y + (UI.BAR.size.y - UI.SLIM_H) * 0.5)
	bar.add_child(row)

# --- what to do next ---------------------------------------------------------

func words() -> Array:
	var stick := TouchPad.active
	match step:
		"ready":
			var bad: Array = host._entry_verdicts().filter(func(v): return v[1] == UI.DANGER)
			if not bad.is_empty():
				return ["Think twice: " + String(bad[0][0]), "The computer gives this landing a %d%% chance. You can go back and lighten the lander or choose another world." % host.chance, UI.DANGER]
			return ["You are %d km up, above %s" % [int(float(plan["h0"]) / 1000.0), b["name"]], "Slowing by %d m/s (Δv) drops your orbit to the ground. The computer gives a %d%% chance of a safe way down." % [int(host.deorbit_dv()[2]), host.chance], UI.GOLD]
		"space":
			if auto:
				return ["The computer is flying", "It holds %.1f°, the middle of the angles that work here. Press COMPUTER to take over." % mid, UI.LOGO]
			if u > 1.0:
				return ["Too steep. %s to lift the nose" % ("Push the stick up" if stick else "Hold ▲"), "You dive into thick air too fast: heating grows with speed cubed." if air else "You fall too fast for the engine to stop you in time.", UI.DANGER]
			if u < -1.0:
				return ["Too shallow. %s to drop the nose" % ("Push the stick down" if stick else "Hold ▼"), "The lander skips off the air like a stone on water." if air else "You will fly over the landing site.", UI.DANGER]
			return ["Good. Keep the needle in the green", "Drag = ½ρv²CdA: the air gets thicker as you fall, and that slows you down." if air else "There is no air here, so only the engine can slow you down.", UI.LOGO]
		"wait":
			if canopy:
				return ["Open the parachute now" if tier != "stretch" else "%d m/s. Is it safe to open?" % int(now["v"]), "It is safe below %d m/s. Any faster and it would tear." % int(CHUTE_MAX_V), UI.GOLD]
			return ["Start the braking engine now", "No air means no parachute. The engine does all the work." if not air else "The air here is too thin or too thick for the parachute to help, so the engine does it.", UI.GOLD]
		"chute":
			var left_s := (1.0 - clampf(t / CHUTE_S, 0.0, 1.0)) * CHUTE_S
			if left_s < 3.0:
				return ["%s in %d" % ["Parachute lets go" if canopy else "You take the engine", int(ceil(left_s))], "Get ready: at %.1f km the lander is yours." % (host.HANDOVER_M / 1000.0), UI.GOLD]
			if absf(off) < LINED_UP_M:
				return ["Lined up. Hold it there", "The wind pushes you %s. Lean back against it." % ("right" if wind > 0.0 else "left") if absf(wind) > 2.0 else "Keep the dot under you on the pad.", UI.LOGO]
			return ["%s to move over the pad" % (("Push right" if off < 0.0 else "Push left") if stick else ("Hold ▶" if off < 0.0 else "Hold ◀")), "%d m to go. %s" % [int(absf(off)), "The canopy's huge area gives huge drag, so you fall slowly enough to steer." if canopy else "The engine holds you up while you slide across."], UI.GOLD]
	return ["", "", UI.CREAM]

# --- drawing -----------------------------------------------------------------

func _zoom() -> float:
	return smoothstep(0.0, 0.9, t / CHUTE_S)

func _draw_back(c: Control) -> void:
	c.draw_rect(Rect2(0, 0, 640, 360), Color(0.015, 0.025, 0.045))
	var low := step == "chute"
	var p := clampf(t / SPACE_S, 0.0, 1.0) if step == "space" else (0.0 if step == "ready" else 1.0)
	for i in stars.size():
		c.draw_circle(stars[i], 0.5 + (i % 3) * 0.3, Color(1, 1, 1, (0.35 + (i % 4) * 0.15) * (1.0 - (0.9 * p if air else 0.0))))
	if air:
		var sc: Array = host.sky_colours()
		var a := 1.0 if low else 0.9 * pow(p, 1.6)
		c.draw_polygon(PackedVector2Array([Vector2(190, 40), Vector2(450, 40), Vector2(450, 305), Vector2(190, 305)]),
			PackedColorArray([Color(sc[0], a * (1.0 if low else 0.4)), Color(sc[0], a * (1.0 if low else 0.4)), Color(sc[1], a), Color(sc[1], a)]))

func _ground(rect: Rect2, scroll: float, shade: float) -> void:
	# the painted ground of this world, scrolling under the window, hazy at its far edge
	var tint: Color = PlanetArt.ground_tint(b) * Color(shade, shade, shade)
	tint.a = 1.0
	var tex: Texture2D = host.ground_tex
	draw_texture_rect_region(tex, rect, Rect2(scroll, tex.get_height() * 0.15, tex.get_width() * 0.75, tex.get_height() * 0.6), tint)
	var hz: Color = (host.sky_colours()[1] as Color) if air else Color(0.02, 0.02, 0.03)
	draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.position.y + 34), Vector2(rect.position.x, rect.position.y + 34)]),
		PackedColorArray([Color(hz, 0.8), Color(hz, 0.8), Color(hz, 0.0), Color(hz, 0.0)]))

func _lander(tex: Texture2D, at: Vector2, w: float, ang: float, burn: bool) -> void:
	var h := w * tex.get_height() / tex.get_width()
	draw_set_transform(at, ang, Vector2.ONE)
	if burn:
		var fl := w * (0.45 + 0.15 * randf())
		draw_texture_rect(host.flame_tex, Rect2(-w * 0.12, h * 0.34, w * 0.24, fl), false)
	draw_texture_rect(tex, Rect2(-w * 0.5, -h * 0.5, w, h), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _flag(at: Vector2, z: float) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		pts.append(at + Vector2(cos(TAU * i / 24.0) * z, sin(TAU * i / 24.0) * z * 0.5))
	draw_polyline(pts, UI.GOLD, 2.0, true)
	draw_line(at, at + Vector2(0, -16), UI.GOLD, 1.5)
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -16), at + Vector2(9, -12.5), at + Vector2(0, -9)]), UI.GOLD)

func _draw() -> void:
	if step == "chute" or step == "done":
		globe.visible = false
		_draw_chute()
	else:
		_draw_space(0.0 if step == "ready" else (1.0 if step == "wait" else clampf(t / SPACE_S, 0.0, 1.0)))

func _draw_space(p: float) -> void:
	var rr := lerpf(230.0, 1000.0, pow(p, 1.4))
	var top := lerpf(226.0, 202.0, p)
	globe.visible = true
	PlanetShade.place(globe, Rect2(C.x - rr, top, rr * 2.0, rr * 2.0), PlanetArt.tint(b))
	if p > 0.35:
		var a := clampf((p - 0.35) * 2.2, 0.0, 1.0)
		if a > 0.98:
			_ground(Rect2(C.x - R - 4, top + 4, R * 2.0 + 8, 110), 60.0, 0.9)
		else:
			var tint: Color = PlanetArt.ground_tint(b)
			tint.a = a
			var tex: Texture2D = host.ground_tex
			draw_texture_rect_region(tex, Rect2(C.x - R - 4, top + 4, R * 2.0 + 8, 110), Rect2(60, tex.get_height() * 0.15, tex.get_width() * 0.75, tex.get_height() * 0.6), tint)
	var pad := Vector2(C.x + lerpf(52.0, 18.0, p), 268.0)
	var at := Vector2(C.x - lerpf(52.0, 15.0, p), lerpf(98.0, 116.0, p))
	var base := (pad - at).angle()
	var l := at.distance_to(pad) * 0.86
	var k := 0.13
	draw_colored_polygon(PackedVector2Array([at, at + Vector2.from_angle(base - k) * l, at + Vector2.from_angle(base) * l * 1.01, at + Vector2.from_angle(base + k) * l]), Color(UI.LOGO, 0.24))
	for q in [-k, k]:
		draw_line(at, at + Vector2.from_angle(base + q) * l, Color(UI.LOGO, 0.9), 1.5, true)
	var ok := absf(u) <= 1.0
	draw_dashed_line(at, at + Vector2.from_angle(base + u * k) * l, UI.GOLD if ok else UI.DANGER, 2.5, 7.0)
	_flag(pad, 9.0)
	var heat := clampf(_heat(), 0.0, 1.3)
	if heat > 0.04:
		var hr := 18.0 + 22.0 * heat
		draw_texture_rect(host.flame_tex, Rect2(at + Vector2(6, 8) - Vector2(hr, hr), Vector2(hr, hr) * 2.0), false, Color(1, 0.75, 0.55, minf(0.95, 0.35 + heat)))
	_lander(host.lander_top, at, 40.0, u * k - 0.2, not air and step == "space")

func _heat() -> float:
	# this moment's heating as a share of what the shield can take; steeper is hotter
	if step not in ["space", "wait"]:
		return 0.0
	return float(now["q"]) * (1.0 + 0.35 * maxf(0.0, u)) / maxf(1.0, GameState.ship.heat_limit_kw())

func _draw_chute() -> void:
	var z := _zoom()
	var low := 1.0 - clampf((float(now["h"]) - host.HANDOVER_M) / maxf(1.0, h_open - host.HANDOVER_M), 0.0, 1.0)
	var gy := lerpf(C.y + R + 70.0, C.y + R * 0.42, z)
	var sc := lerpf(0.42, 0.13, z)
	if gy < C.y + R:
		_ground(Rect2(C.x - R - 4, gy, R * 2.0 + 8, 120), off * lerpf(0.6, 1.2, low) + 700.0, 0.95)
	var w := lerpf(112.0, 30.0, z)
	var at := Vector2(C.x, lerpf(C.y + 16.0, C.y - R * 0.26, z))
	var floor_y := gy + 26.0
	var lined := absf(off) < LINED_UP_M
	draw_dashed_line(at + Vector2(0, w * 0.5), Vector2(C.x, floor_y), Color(UI.LOGO if lined else UI.CREAM, 0.9), 1.5, 5.0)
	draw_circle(Vector2(C.x, floor_y), 3.5, UI.LOGO if lined else UI.CREAM)
	var px := C.x - off * sc
	if absf(px - C.x) < R * 0.8:
		_flag(Vector2(px, floor_y), lerpf(20.0, 11.0, z))
	elif z > 0.25:
		var q := signf(px - C.x)
		var ax := C.x + q * (R * 0.8)
		draw_colored_polygon(PackedVector2Array([Vector2(ax + q * 10, floor_y), Vector2(ax - q * 5, floor_y - 8), Vector2(ax - q * 5, floor_y + 8)]), UI.GOLD)
	if absf(wind) > 1.0:
		var q2 := signf(wind)
		for i in 5:
			var a := C + Vector2(fposmod(tt * q2 * 60.0 + i * 77.0, R * 2.0) - R, -86.0 + i * 36.0)
			if a.distance_to(C) < R - 6:
				draw_line(a, a - Vector2(q2 * 16.0, 0), Color(1, 1, 1, 0.45), 1.5)
	var sway := clampf((vx - wind) * 0.004, -0.22, 0.22) + sin(tt * 1.4) * 0.03
	if canopy:
		var k := clampf(t * 1.3, 0.0, 1.0)
		var up := Vector2.from_angle(-PI * 0.5 + sway)
		var neck := at + up * w * 0.42
		var rad := w * lerpf(0.2, 0.95, k)
		var hub := neck + up * rad * 1.35
		for i in range(-3, 4):
			draw_line(neck, hub + up.orthogonal() * rad * i / 3.05, Color(0.92, 0.9, 0.82, 0.9), 1.0, true)
		for i in 6:
			var a0 := up.angle() - PI * 0.5 + PI * i / 6.0
			var pts := PackedVector2Array([hub])
			for j in 5:
				pts.append(hub + Vector2.from_angle(a0 + PI / 6.0 * j / 4.0) * rad)
			draw_colored_polygon(pts, Color("#e9e4d2") if i % 2 else Color("#d2622f"))
	_lander(host.lander, at, w, sway, not canopy)

func _draw_frame() -> void:
	# the panel round the window, as a ring of quads so the middle stays clear
	var f := frame
	var panel := Color("#14211b")
	for i in 72:
		var a := Vector2.from_angle(TAU * i / 72.0)
		var c2 := Vector2.from_angle(TAU * (i + 1) / 72.0)
		f.draw_colored_polygon(PackedVector2Array([C + a * R, C + c2 * R, C + c2 * 460.0, C + a * 460.0]), panel)
	f.draw_arc(C, R + 6.0, 0, TAU, 96, Color("#2b4437"), 12.0, true)
	f.draw_arc(C, R + 0.5, 0, TAU, 96, UI.GOLD, 2.0, true)
	for i in 12:
		f.draw_circle(C + Vector2.from_angle(TAU * i / 12.0 + 0.26) * (R + 6.5), 1.8, Color("#6d8174"))
	var font := get_theme_default_font()
	banner(f, font, words())
	var s = GameState.ship
	var h := float(now["h"])
	var v := float(now["v"])
	var fuel_left := float(s.fuel_t)
	var l: Array
	var r2: Array
	if step == "chute":
		l = [["Height", "%.2f km" % (h / 1000.0), UI.CREAM], ["Falling at", "%d m/s" % int(v), UI.LOGO if v < 150.0 else UI.GOLD], ["Sideways", "%d m/s %s" % [int(absf(vx)), "▶" if vx > 1.0 else ("◀" if vx < -1.0 else "")], UI.CREAM]]
		r2 = [["To the pad", "%d m" % int(absf(off)), UI.LOGO if absf(off) < LINED_UP_M else UI.GOLD], ["Wind", ("%d m/s %s" % [int(absf(wind)), "▶" if wind > 0.0 else "◀"]) if absf(wind) >= 1.0 else ("calm" if air else "no air"), UI.CREAM], ["Fuel", "%.1f t" % fuel_left, UI.CREAM if fuel_left > 2.0 else UI.DANGER]]
	else:
		l = [["Height", "%.1f km" % (h / 1000.0), UI.CREAM], ["Speed", "%d m/s" % int(v), UI.LOGO if v < CHUTE_MAX_V else UI.CREAM], ["Angle", "%.1f°  (%.1f–%.1f)" % [mid + u * half, mid - half, mid + half], UI.LOGO if absf(u) <= 1.0 else UI.DANGER]]
		r2 = [["Air", ("%.4f kg/m³" % float(now["rho"])) if air else "none", UI.CREAM], ["Gravity", "%.2f m/s²" % float(b["g_ms2"]), UI.CREAM], ["Fuel", "%.1f t" % fuel_left, UI.CREAM if fuel_left > 2.0 else UI.DANGER]]
	for i in 3:
		_cell(f, font, Vector2(12, 48 + i * 44), l[i])
		_cell(f, font, Vector2(500, 48 + i * 44), r2[i])
	if step in ["space", "wait", "ready"]:
		_gauge(f, font, Vector2(12, 182), "Heat" if air else "No air: no heating", clampf(_heat(), 0.0, 1.0), UI.DANGER if _heat() > 0.7 else UI.GOLD)
		_gauge(f, font, Vector2(12, 203), "Bounce" if air else "Overshoot", skip / 100.0, Color("#7cc4ff"))
	if warp_now > 1.5 and step in ["space", "chute"]:
		f.draw_string(font, Vector2(500, 190), "time ×%d" % int(round(warp_now)), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.PALE)
	# how far down: space at the top, the ground at the bottom, the hand-over marked
	var lad := Rect2(476, 48, 8, 248)
	var sky: Color = (host.sky_colours()[1] as Color) if air else Color("#23262c")
	f.draw_polygon(PackedVector2Array([lad.position, Vector2(lad.end.x, lad.position.y), Vector2(lad.end.x, lad.get_center().y), Vector2(lad.position.x, lad.get_center().y)]), PackedColorArray([Color("#04070c"), Color("#04070c"), sky, sky]))
	f.draw_rect(Rect2(lad.position.x, lad.get_center().y, 8, lad.size.y * 0.5), sky.darkened(0.25))
	f.draw_rect(lad, Color("#4d6b5b"), false, 1.0)
	f.draw_line(Vector2(lad.position.x - 4, lad.end.y - 44), Vector2(lad.end.x + 4, lad.end.y - 44), UI.GOLD, 2.0)
	var y: float = lerpf(0.5, 0.0, clampf((h - h_open) / maxf(1.0, float(plan["h0"]) - h_open), 0.0, 1.0)) if h > h_open else lerpf(0.82, 0.5, clampf((h - host.HANDOVER_M) / maxf(1.0, h_open - host.HANDOVER_M), 0.0, 1.0))
	f.draw_texture_rect(host.lander, Rect2(lad.get_center().x - 9, lad.position.y + y * lad.size.y - 8, 18, 16), false)
	UI.strip().draw(f.get_canvas_item(), UI.BAR)

## the line at the top that says what to do next, and why (the lander game uses it too)
static func banner(ci: CanvasItem, font: Font, w: Array) -> void:
	ci.draw_rect(Rect2(6, 2, 628, 34), Color("#1d3328"))
	ci.draw_string(font, Vector2(14, 17), String(w[0]), HORIZONTAL_ALIGNMENT_LEFT, 612, 13, w[2])
	ci.draw_string(font, Vector2(14, 30), String(w[1]), HORIZONTAL_ALIGNMENT_LEFT, 612, 8, UI.CREAM)

func _cell(ci: CanvasItem, font: Font, at: Vector2, c: Array) -> void:
	ci.draw_string(font, at + Vector2(0, 8), String(c[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.PALE)
	ci.draw_string(font, at + Vector2(0, 26), String(c[1]), HORIZONTAL_ALIGNMENT_LEFT, 134, 14, c[2])

func _gauge(ci: CanvasItem, font: Font, at: Vector2, name: String, k: float, col: Color) -> void:
	ci.draw_string(font, at + Vector2(0, 7), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	ci.draw_rect(Rect2(at + Vector2(0, 10), Vector2(120, 6)), Color(UI.INK, 0.9))
	ci.draw_rect(Rect2(at + Vector2(0, 10), Vector2(120 * k, 6)), col)
