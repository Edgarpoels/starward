extends RefCounted
## Weather and quakes on a world's surface, driven by its "weather" and "geo"
## (0 = geologically dead like Callisto, 1 = Io). The rover scene calls
## update() every frame and draw() after the ground.
##
## Quakes teach seismology: the seismometer hears the fast P-wave first, then
## the slower S-wave; the gap between them gives the distance to the epicentre.

const UI = preload("res://src/scenes/ui_kit.gd")

const VP := 6.0     # km/s, P-wave (push-pull) in rock
const VS := 3.5     # km/s, S-wave (side-to-side)

var b: Dictionary
var kind := "none"
var geo := 0.0
var t := 0.0
var rng := RandomNumberGenerator.new()

# weather
var level := 0.0           # 0 calm .. 1 full storm
var target := 0.0
var change_t := 6.0
var wind := Vector2.ZERO
var drops: Array = []
var flash := 0.0
var vents: Array = []      # geysers / plumes / lava cracks: {p, cd, on, r}

# quakes
var quake_cd := 0.0
var quake_stage := ""      # "", "p", "s"
var quake_t := 0.0
var quake_gap := 0.0
var quake_km := 0.0
var quake_mag := 0.0
var shake := 0.0
var last_quake := {}       # for the [?] card
var log_lines: Array = []

var area := Vector2(640, 300)

func _init(body: Dictionary, seed_key: String, world_area := Vector2(640, 300)) -> void:
	area = world_area
	b = body
	kind = String(b.get("weather", "none"))
	geo = float(b.get("geo", 0.0))
	rng.seed = hash(seed_key)
	quake_cd = _next_quake()
	if kind in ["geysers", "plumes", "ash"]:
		var n := 3 if kind != "ash" else 4
		for k in n:
			vents.append({"p": Vector2(rng.randf_range(0.1, 0.9) * area.x, rng.randf_range(0.1, 0.9) * area.y), "cd": rng.randf_range(3.0, 12.0), "on": 0.0,
				"r": 26.0 if kind == "geysers" else (40.0 if kind == "plumes" else 18.0)})
	for k in 90:
		drops.append(Vector2(rng.randf() * 640.0, rng.randf() * 290.0))

func _next_quake() -> float:
	# active worlds shake often; dead ones (geo near 0) almost never
	if geo < 0.05:
		return 1.0e9
	return rng.randf_range(14.0, 40.0) / geo

func description() -> String:
	return {"none": "Calm: no air to make weather.", "dust": "Dust storms", "storms": "Wind and rain storms",
		"methane_rain": "Methane drizzle", "acid": "Acid rain", "plumes": "Sulfur volcano plumes",
		"geysers": "Ice geysers", "ash": "Lava flows and ash"}.get(kind, kind)

func scan_mult() -> float:
	# haze and dust scatter the scanner's pulse
	if kind in ["dust", "methane_rain", "ash", "storms"]:
		return 1.0 - 0.45 * level
	return 1.0

func update(delta: float, rover_pos: Vector2) -> Dictionary:
	# returns {"push": Vector2, "hurt": float (hull %), "say": String, "uncover": bool, "stop_mining": bool}
	t += delta
	var out := {"push": Vector2.ZERO, "hurt": 0.0, "say": "", "uncover": false, "stop_mining": false, "quake": 0.0}
	# --- weather builds and fades
	if kind in ["dust", "storms", "methane_rain", "acid", "ash"]:
		change_t -= delta
		if change_t <= 0.0:
			change_t = rng.randf_range(10.0, 22.0)
			var was := target
			target = rng.randf_range(0.0, 1.0) if rng.randf() < 0.6 else 0.0
			if target > 0.6 and was < 0.6:
				out["say"] = {"dust": "Dust storm rolling in — the scanner's range is falling.", "storms": "A storm front is coming. Wind rising.",
					"methane_rain": "Methane rain is starting. On this world it falls slowly, like snowflakes.", "acid": "Acid rain! Get the rover under cover.",
					"ash": "Ash is blowing off the lava fields."}.get(kind, "")
		level = move_toward(level, target, delta * 0.12)
		var wspeed := 12.0 / (1.0 + pow(maxf(float(b.get("pressure_bar", 0.0)), 0.001), 0.6))
		var dirn := Vector2.from_angle(0.6 + 0.4 * sin(t * 0.13))
		# thick air pushes harder even when slow: force goes with density × speed²
		var push := wspeed * wspeed * float(b.get("rho", 0.0)) * 0.6 + wspeed * 0.8
		wind = dirn * push * level
		out["push"] = wind
		if kind == "acid" and level > 0.6:
			out["hurt"] = delta * 0.4
		if kind == "storms" and level > 0.7 and rng.randf() < delta * 0.3:
			flash = 1.0
	flash = maxf(0.0, flash - delta * 3.0)
	# --- vents: geysers, Io's plumes, lava cracks
	for v in vents:
		v["cd"] = float(v["cd"]) - delta
		if float(v["on"]) > 0.0:
			v["on"] = float(v["on"]) - delta
			if rover_pos.distance_to(v["p"]) < float(v["r"]):
				out["hurt"] = float(out["hurt"]) + delta * (2.5 if kind != "geysers" else 1.2)
				out["push"] = Vector2(out["push"]) + (rover_pos - Vector2(v["p"])).normalized() * 60.0
		elif float(v["cd"]) <= 0.0:
			v["on"] = 2.5 if kind != "ash" else 4.0
			v["cd"] = rng.randf_range(8.0, 18.0) / maxf(geo, 0.3)
			if rover_pos.distance_to(v["p"]) < 140.0:
				out["say"] = {"geysers": "A geyser erupts nearby — salty water from the ocean below, freezing as it flies.",
					"plumes": "A sulfur plume blasts up from a volcanic vent! Stay clear of the fallout.",
					"ash": "A lava crack flares red. Keep your distance."}.get(kind, "")
	# --- quakes
	quake_cd -= delta
	if quake_stage == "" and quake_cd <= 0.0:
		quake_stage = "p"
		quake_km = snappedf(rng.randf_range(4.0, 60.0), 0.1)
		quake_gap = quake_km / VS - quake_km / VP     # how long the S-wave arrives after the P-wave
		quake_mag = snappedf(clampf(2.0 + geo * 3.5 + rng.randf_range(-0.8, 0.8), 1.5, 6.5), 0.1)
		quake_t = quake_gap
		out["say"] = "Seismometer: P-wave arriving! The S-wave will follow in %.1f s." % quake_gap
		last_quake = {"km": quake_km, "gap": quake_gap, "mag": quake_mag, "vp": VP, "vs": VS}
	elif quake_stage == "p":
		shake = 0.6
		quake_t -= delta
		if quake_t <= 0.0:
			quake_stage = "s"
			quake_t = 2.0 + quake_mag * 0.4
			out["say"] = "S-wave! Magnitude %.1f quake, epicentre %.0f km away (the gap of %.1f s tells us)." % [quake_mag, quake_km, quake_gap]
			out["stop_mining"] = true
			out["quake"] = quake_mag
	elif quake_stage == "s":
		quake_t -= delta
		shake = clampf(quake_mag - 2.0, 0.5, 4.0) * 2.0 * clampf(quake_t, 0.0, 1.0) / maxf(quake_km / 20.0, 1.0)
		if quake_t <= 0.0:
			quake_stage = ""
			shake = 0.0
			quake_cd = _next_quake()
			out["uncover"] = true           # shaken loose: buried ore now shows
			if quake_mag >= 5.0 and quake_km < 25.0:
				out["hurt"] = float(out["hurt"]) + (quake_mag - 4.5) * 3.0
				out["say"] = "The quake rattled the rover: some hull damage. Loose rock has uncovered new deposits."
			else:
				out["say"] = "The ground settles. The shaking has uncovered buried deposits."
	return out

func wind_ms() -> Vector2:
	# the actual wind speed in m/s (thin air blows fast, thick air slow): gusts up to ~25 m/s on Mars, ~2 m/s on Titan
	var wspeed := 25.0 / (1.0 + pow(maxf(float(b.get("pressure_bar", 0.0)), 0.0001) * 10.0, 0.7))
	if not kind in ["dust", "storms", "methane_rain", "acid", "ash"]:
		return Vector2.ZERO
	return Vector2.from_angle(0.6 + 0.4 * sin(t * 0.13)) * wspeed * level

func offset() -> Vector2:
	if shake <= 0.0:
		return Vector2.ZERO
	return Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * shake

func hud() -> String:
	var w := description()
	if kind != "none" and kind not in ["geysers", "plumes"]:
		w += " %d%%" % int(level * 100.0)
	var q := "Seismic: %s" % ["dead", "quiet", "active", "very active"][clampi(int(geo * 3.99), 0, 3)]
	if quake_stage == "p":
		q = "P-WAVE! S in %.1f s" % maxf(quake_t, 0.0)
	elif quake_stage == "s":
		q = "QUAKE M%.1f" % quake_mag
	return "%s   %s" % [w, q]

func draw(ci: CanvasItem, proj: Callable, plane: Callable) -> void:
	# vents on the ground (proj: world point -> screen; plane: ground-plane transform there)
	for v in vents:
		var p: Vector2 = v["p"]
		var on := float(v["on"]) > 0.0
		var sp: Vector2 = proj.call(p)
		if sp.x < -60 or sp.x > 700 or sp.y < -80 or sp.y > 360:
			continue
		ci.draw_set_transform_matrix(plane.call(p))
		match kind:
			"geysers":
				ci.draw_circle(Vector2.ZERO, 3.0, Color(0.75, 0.9, 1.0, 0.7))
				ci.draw_arc(Vector2.ZERO, float(v["r"]) * 0.5, 0, TAU, 24, Color(0.8, 0.95, 1.0, 0.25), 1.0)
			"plumes":
				ci.draw_circle(Vector2.ZERO, 4.0, Color(0.2, 0.12, 0.05, 0.8))
				ci.draw_arc(Vector2.ZERO, 4.0, 0, TAU, 24, Color(0.95, 0.85, 0.2, 0.7), 1.0)
				ci.draw_arc(Vector2.ZERO, float(v["r"]) * 0.5, 0, TAU, 24, Color(0.95, 0.85, 0.2, 0.2), 1.0)
			"ash":
				var glow := clampf(0.4 + 0.4 * sin(t * 2.0 + p.x) + (0.4 if on else 0.0), 0.0, 1.0)
				ci.draw_line(Vector2(-10, -3), Vector2(11, 2), Color(1.0, 0.45, 0.1, glow), 1.5)
				ci.draw_line(Vector2(-2, -1), Vector2(4, 7), Color(1.0, 0.6, 0.15, glow), 1.0)
		ci.draw_set_transform_matrix(Transform2D())
		if on:   # the eruption rises straight up the screen
			var hgt: float = {"geysers": 110.0, "plumes": 150.0, "ash": 50.0}.get(kind, 60.0)
			var col: Color = {"geysers": Color(0.9, 0.97, 1.0, 0.8), "plumes": Color(0.95, 0.88, 0.3, 0.75), "ash": Color(0.35, 0.3, 0.3, 0.7)}.get(kind, Color.WHITE)
			for k in 30:
				var f := rng.randf()
				var spread := f * float(v["r"]) * 0.9
				ci.draw_circle(sp + Vector2(rng.randf_range(-1.0, 1.0) * spread, -f * hgt * (0.6 + 0.4 * rng.randf())), rng.randf_range(1.0, 3.0) * (1.0 + f), col)

func draw_weather(ci: CanvasItem) -> void:
	if level > 0.02:
		var col := Color(0.7, 0.5, 0.3)
		match kind:
			"storms": col = Color(0.4, 0.45, 0.5)
			"methane_rain": col = Color(0.85, 0.55, 0.2)
			"acid": col = Color(0.7, 0.8, 0.3)
			"ash": col = Color(0.25, 0.2, 0.2)
		ci.draw_rect(Rect2(0, 0, 640, 290), Color(col, 0.45 * level))
		var fall := 0.0
		match kind:
			"storms", "acid": fall = 420.0
			"methane_rain": fall = 40.0       # drops fall slowly in thick air and low gravity
		var w := wind * 3.0
		for i in drops.size():
			var d: Vector2 = drops[i]
			d += (Vector2(0, fall) + w) * 0.016
			d.x = fposmod(d.x, 640.0)
			d.y = fposmod(d.y, 290.0)
			drops[i] = d
			if i > int(drops.size() * level):
				continue
			if fall > 100.0:
				ci.draw_line(d, d + Vector2(w.x * 0.02, 6), Color(0.8, 0.85, 0.9, 0.5), 1.0)
			elif fall > 0.0:
				ci.draw_circle(d, 1.2, Color(1.0, 0.8, 0.5, 0.7))
			else:
				ci.draw_line(d, d + w.normalized() * 5.0, Color(col.lightened(0.3), 0.6), 1.0)
	if flash > 0.0:
		ci.draw_rect(Rect2(0, 0, 640, 290), Color(1, 1, 1, flash * 0.5))
