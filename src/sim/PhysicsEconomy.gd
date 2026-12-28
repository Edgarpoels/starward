extends RefCounted
## Pure physics, chemistry, biology and money maths for Starward.
## Every function is static and deterministic, so the [?] cards and the
## headless tests use exactly the same numbers as the game.

const G := 6.674e-11        # gravitational constant, N m^2 / kg^2
const G0 := 9.80665         # 1 g in m/s^2

# --- Gravity -----------------------------------------------------------------

static func surface_gravity_ms2(mass_kg: float, radius_m: float) -> float:
	if radius_m <= 0.0:
		return 0.0
	return G * mass_kg / (radius_m * radius_m)

static func surface_gravity_g(mass_kg: float, radius_m: float) -> float:
	return surface_gravity_ms2(mass_kg, radius_m) / G0

static func orbital_speed(g_ms2: float, radius_m: float) -> float:
	# speed for a low circular orbit: v = sqrt(g r)
	return sqrt(maxf(g_ms2, 0.0) * maxf(radius_m, 0.0))

# --- Rocketry ----------------------------------------------------------------

static func acceleration(force_n: float, mass_kg: float) -> float:
	if mass_kg <= 0.0:
		return 0.0
	return force_n / mass_kg

static func delta_v(ve: float, m_full: float, m_empty: float) -> float:
	# Tsiolkovsky rocket equation: dv = ve ln(m_full / m_empty)
	if m_empty <= 0.0 or m_full <= m_empty:
		return 0.0
	return ve * log(m_full / m_empty)

static func fuel_for_delta_v(dv: float, ve: float, m_start: float) -> float:
	# fuel a ship of starting mass m_start burns to change speed by dv
	if ve <= 0.0:
		return 0.0
	return m_start * (1.0 - exp(-dv / ve))

static func fuel_flow(thrust_n: float, ve: float) -> float:
	# mass flow in kg/s: thrust = mdot * ve
	if ve <= 0.0:
		return 0.0
	return thrust_n / ve

# --- Atmosphere and descent --------------------------------------------------

static func drag_force(rho: float, v: float, cd: float, area_m2: float) -> float:
	return 0.5 * rho * v * v * cd * area_m2

static func kinetic_energy(mass_kg: float, v: float) -> float:
	return 0.5 * mass_kg * v * v

static func descent_step(s: Dictionary, dt: float, g_ms2: float, thrust_n: float,
		rho: float, cd: float, area_m2: float, ve: float) -> Dictionary:
	# s = {alt (m), v (m/s, + is up), mass_kg, fuel_kg}
	var m: float = s["mass_kg"]
	var v: float = s["v"]
	var fuel: float = s["fuel_kg"]
	var f: float = thrust_n if fuel > 0.0 else 0.0
	var drag: float = drag_force(rho, v, cd, area_m2)
	var a: float = -g_ms2 + f / m - signf(v) * drag / m
	var burned: float = minf(f * dt / ve, fuel)
	var out: Dictionary = s.duplicate()
	out["v"] = v + a * dt
	out["alt"] = float(s["alt"]) + float(out["v"]) * dt
	out["fuel_kg"] = fuel - burned
	out["mass_kg"] = m - burned
	out["a"] = a
	out["drag_n"] = drag
	return out

static func lander_step(s: Dictionary, dt: float, g_ms2: float, thrust_n: float,
		rho: float, cd: float, area_m2: float, ve: float, wind_ms: float = 0.0) -> Dictionary:
	# 2D lander: s = {x, alt (m), vx, vy (m/s, + is right / up), angle (rad, 0 = upright,
	# + leans right so thrust pushes right), mass_kg, fuel_kg}. Wind blows along x.
	var m: float = s["mass_kg"]
	var fuel: float = s["fuel_kg"]
	var f: float = thrust_n if fuel > 0.0 else 0.0
	var ang: float = s["angle"]
	var rel := Vector2(float(s["vx"]) - wind_ms, float(s["vy"]))   # velocity through the air
	var drag: float = drag_force(rho, rel.length(), cd, area_m2)
	var d_acc := -rel.normalized() * drag / m if rel.length() > 0.0 else Vector2.ZERO
	var ax: float = sin(ang) * f / m + d_acc.x
	var ay: float = cos(ang) * f / m - g_ms2 + d_acc.y
	var burned: float = minf(f * dt / ve, fuel)
	var out: Dictionary = s.duplicate()
	out["vx"] = float(s["vx"]) + ax * dt
	out["vy"] = float(s["vy"]) + ay * dt
	out["x"] = float(s["x"]) + float(out["vx"]) * dt
	out["alt"] = float(s["alt"]) + float(out["vy"]) * dt
	out["fuel_kg"] = fuel - burned
	out["mass_kg"] = m - burned
	out["drag_n"] = drag
	return out

const GAS_MOLAR_KG := {"CO2": 0.044, "N2": 0.028, "O2": 0.032, "Ar": 0.040, "H2": 0.002, "He": 0.004, "CH4": 0.016, "H2O": 0.018, "SO2": 0.064, "NH3": 0.017, "Na": 0.023, "Ne": 0.020}

static func molar_mass_kg(atmosphere: Dictionary) -> float:
	# average mass of one mole of the air, weighted by each gas's share
	var total := 0.0
	var m := 0.0
	for gid in atmosphere:
		total += float(atmosphere[gid])
		m += float(atmosphere[gid]) * float(GAS_MOLAR_KG.get(gid, 0.029))
	return m / total if total > 0.0 else 0.029

static func scale_height_m(temp_k: float, molar_kg: float, g_ms2: float) -> float:
	# height over which the air gets e (2.7) times thinner: H = RT / (M g)
	return 8.314 * temp_k / (molar_kg * g_ms2) if g_ms2 > 0.0 else 1.0e9

static func rho_at(rho0: float, h_m: float, scale_h_m: float) -> float:
	return rho0 * exp(-h_m / scale_h_m)

static func terminal_velocity(mass_kg: float, g_ms2: float, rho: float, cd: float, area_m2: float) -> float:
	# falling speed where drag equals weight; infinite in a vacuum
	if rho <= 0.0:
		return INF
	return sqrt(2.0 * mass_kg * g_ms2 / (rho * cd * area_m2))

static func surface_wind_ms(pressure_bar: float) -> float:
	# typical gust strength near the ground. Thin air (Mars) gusts fast but pushes weakly;
	# thick air (Venus, Titan) moves slowly but pushes hard, because force goes with density.
	if pressure_bar <= 0.0:
		return 0.0
	return 12.0 / (1.0 + pow(pressure_bar, 0.6))

static func gust_ms(pressure_bar: float, t: float) -> float:
	var amp := surface_wind_ms(pressure_bar)
	return amp * (0.6 * sin(t * 0.7) + 0.4 * sin(t * 2.3 + 1.0))

const BOOSTER_ACC := 45.0      # m/s²: the most the landing boosters slow you by (4.6 g)
const BOOSTER_NET := 25.0      # m/s²: what they plan on, after gravity
static func entry_sim(p: Dictionary) -> Dictionary:
	# From low orbit down to the start of the landing (handover height), in 2D.
	# p: g, radius_m, rho0, scale_h, mass_kg, fuel_kg, cd, area_m2, thrust_n, ve,
	#    angle_deg (flight path below the horizon), throttle (0..1 retro-burn on the way down),
	#    handover_m, trace (also return "rows": [time, height, speed, air density, heating, fuel used]
	#    at every step, for the approach to replay). Gravity weakens with height; the curve of the planet ("centrifugal" term)
	#    is why orbital speed keeps you up. Drag uses density at each height.
	if float(p.get("booster_to", 0.0)) > 0.0 and not p.has("booster_on"):
		# the boosters stay cold if air, parachute and engine do the job by themselves
		var cold := p.duplicate()
		cold["booster_to"] = 0.0
		var r := entry_sim(cold)
		if float(r["speed"]) <= float(p["booster_to"]) * 1.25 or r["outcome"] != "ok":
			return r
		p = p.duplicate()
		p["booster_on"] = true
	var g: float = p["g"]
	var R: float = p["radius_m"]
	var rho0: float = p["rho0"]
	var H: float = p["scale_h"]
	var m: float = p["mass_kg"]
	var fuel: float = p["fuel_kg"]
	var h0: float = clampf(H * 7.0, 15000.0, 120000.0) if rho0 > 0.0 else 15000.0
	var v0: float = sqrt(g * R * R / (R + h0))
	var ang := deg_to_rad(float(p["angle_deg"]))
	var vx: float = v0 * cos(ang)
	var vy: float = -v0 * sin(ang)
	var h := h0
	var x := 0.0
	var tt := 0.0
	var dt := 0.5
	var peak_g := 0.0
	var peak_q := 0.0
	var fuel0 := fuel
	var pts := PackedVector2Array([Vector2(0.0, h0)])
	var outcome := "ok"
	var chute_open := false
	var chute_h := 0.0
	var booster_dv := 0.0
	var f_max: float = float(p["thrust_n"]) * float(p["throttle"])
	var trace := bool(p.get("trace", false))
	var rows := []
	while h > float(p["handover_m"]):
		var v := Vector2(vx, vy)
		var sp := v.length()
		var rho := rho_at(rho0, h, H) if rho0 > 0.0 else 0.0
		var a := Vector2.ZERO
		if sp > 0.0:
			var cda: float = float(p["cd"]) * float(p["area_m2"])
			# supersonic parachute: opens below about Mach 2 (~500 m/s) and 12 km, adds lots of drag
			if bool(p.get("chute", false)) and rho > 0.0 and sp < 500.0 and h < 12000.0:
				if not chute_open:
					chute_open = true
					chute_h = h
				cda += float(p.get("chute_cda", 450.0))
			a -= v / sp * 0.5 * rho * sp * sp * cda / m
		# descent computer: burn only while faster than the speed it could still stop from
		# at this height (with a margin), so fuel is not wasted hovering high up
		var a_av := maxf(f_max / m - g, 0.3)
		var v_cap := 60.0 + sqrt(2.0 * a_av * 0.6 * maxf(h - float(p["handover_m"]), 0.0))
		var f := f_max if fuel > 0.0 and sp > v_cap else 0.0
		if f > 0.0 and sp > 0.0:
			a -= v / sp * f / m
			var burned := minf(f * dt / float(p["ve"]), fuel)
			fuel -= burned
			m -= burned
		# the landing boosters (owner, 27 Dec: a full hold came down on Mars far too fast to stop): a stage of its
		# own that fires only when air, parachute and engine leave you faster than you could still stop from here
		var to_v: float = float(p.get("booster_to", 0.0))
		if to_v > 0.0:
			var b_cap := sqrt(to_v * to_v + 2.0 * BOOSTER_NET * maxf(h - float(p["handover_m"]), 0.0))
			if sp > b_cap:
				var b_a := minf(BOOSTER_ACC, (sp - b_cap) / dt + g)
				a -= v / sp * b_a
				booster_dv += b_a * dt
		peak_g = maxf(peak_g, a.length() / 9.81)
		# stagnation heating (Sutton-Graves, 1 m nose radius), kW per m²
		var q := 1.74e-4 * sqrt(rho) * sp * sp * sp / 1000.0
		peak_q = maxf(peak_q, q)
		if trace:
			rows.append([tt, h, sp, rho, q, fuel0 - fuel])
		a.y += -g * pow(R / (R + h), 2.0) + vx * vx / (R + h)
		# a slow, steady fall through thick air (Titan) can be stepped faster without losing accuracy
		dt = 2.0 if rho > 0.0 and f <= 0.0 and sp > 8.0 * g and h - float(p["handover_m"]) > 500.0 and sp < 60.0 else 0.5
		vx += a.x * dt
		vy += a.y * dt
		h += vy * dt
		x += vx * dt
		tt += dt
		if int(tt * 2.0) % 8 == 0:
			pts.append(Vector2(x, h))
		if h > h0 * 1.02 and vy > 0.0:
			outcome = "skip"
			break
		if tt > 8000.0:
			outcome = "orbit"
			break
	pts.append(Vector2(x, maxf(h, float(p["handover_m"]))))
	return {"outcome": outcome, "vx": vx, "vy": vy, "speed": Vector2(vx, vy).length(), "t": tt,
		"peak_g": peak_g, "peak_q_kw": peak_q, "fuel_used_kg": fuel0 - fuel, "mass_kg": m,
		"downrange_m": x, "points": pts, "h0": h0, "v0": v0, "chute_h": chute_h, "rows": rows, "booster_dv": booster_dv}

static func landing_difficulty(g_ms2: float, pressure_bar: float, twr: float = 2.0) -> int:
	# 1 = easy ... 5 = very hard.
	# Gravity: stronger pull, less spare engine power (thrust-to-weight), faster falls.
	# Thin air (like Mars) is the worst case: it heats you but cannot slow you, and dust and
	# gusts blur the radar. Thick air slows you a lot (helps) but drags you sideways with the wind.
	var score := g_ms2 / 2.5
	if twr < 1.5:
		score += 2.0
	if pressure_bar > 0.0 and pressure_bar < 0.1:
		score += 1.5
	elif pressure_bar >= 0.1:
		score += 0.5
	return clampi(1 + int(score), 1, 5)

# --- Stars and light ---------------------------------------------------------

static func stellar_flux(luminosity_sun: float, distance_au: float) -> float:
	# inverse-square law, relative to Earth (1.0 at 1 AU from the Sun)
	if distance_au <= 0.0:
		return 0.0
	return luminosity_sun / (distance_au * distance_au)

static func habitable_zone(luminosity_sun: float) -> Vector2:
	# inner and outer edge in AU (flux 1.1 and 0.53 of Earth's)
	return Vector2(sqrt(luminosity_sun / 1.1), sqrt(luminosity_sun / 0.53))

static func luminosity(spectral: String) -> float:
	# rough luminosity (Sun = 1) from the spectral class letter and number
	if spectral == "" or spectral == "BH":
		return 0.0
	var base := {"O": 40000.0, "B": 800.0, "A": 20.0, "F": 3.0, "G": 1.0, "K": 0.35, "M": 0.03}
	var next := {"O": 800.0, "B": 20.0, "A": 3.0, "F": 1.0, "G": 0.35, "K": 0.03, "M": 0.001}
	var c := spectral.substr(0, 1)
	var n := clampf(float(spectral.substr(1)) / 10.0, 0.0, 1.0) if spectral.length() > 1 else 0.0
	var a: float = base.get(c, 1.0)
	var b: float = next.get(c, 0.5)
	return a * pow(b / a, n)

static func equilibrium_temp_c(lum: float, au: float, albedo: float, greenhouse_k: float = 0.0) -> float:
	# T = 278 K × L^¼ × (1 − albedo)^¼ / √d, plus any greenhouse warming
	if au <= 0.0:
		return 0.0
	return 278.0 * pow(lum, 0.25) * pow(1.0 - albedo, 0.25) / sqrt(au) + greenhouse_k - 273.15

static func habitable_checks(b: Dictionary) -> Array:
	# the four tests for a world people could live on outside a dome
	var t_lo := float(b.get("temp_min_c", -100))
	var t_hi := float(b.get("temp_max_c", -100))
	var mid := (t_lo + t_hi) * 0.5
	var bar := float(b.get("pressure_bar", 0.0))
	var g := float(b.get("g", 1.0))
	var o2 := float((b.get("atmosphere", {}) as Dictionary).get("O2", 0.0))
	return [
		{"ok": mid > 0.0 and mid < 50.0, "text": "Temperature: average %d °C (needs 0–50 °C for liquid water)" % int(mid)},
		{"ok": bar >= 0.5 and bar <= 3.0, "text": "Air pressure: %s bar (needs 0.5–3 bar)" % str(snappedf(bar, 0.001))},
		{"ok": g >= 0.4 and g <= 1.6, "text": "Gravity: %.2f g (needs 0.4–1.6 g for human bodies)" % g},
		{"ok": o2 >= 15.0 and bar >= 0.5, "text": "Oxygen: %d%% of the air (needs 15%% or more to breathe)" % int(o2)},
	]

static func is_habitable(b: Dictionary) -> bool:
	for c in habitable_checks(b):
		if not c["ok"]:
			return false
	return true

static func signal_strength(source: float, distance: float) -> float:
	# thermal scanner reading falls off as 1 / r^2
	return source / maxf(distance * distance, 1.0)

# --- Chemistry ---------------------------------------------------------------

const M_H2O := 18.015
const M_H2 := 2.016
const M_O2 := 31.998

static func electrolysis(water_t: float) -> Dictionary:
	# 2 H2O -> 2 H2 + O2  (36.03 g -> 4.032 g + 31.998 g)
	var total := 2.0 * M_H2O
	return {"h2_t": water_t * 2.0 * M_H2 / total, "o2_t": water_t * M_O2 / total}

static func pure_mass(tonnes: float, purity: float) -> float:
	return tonnes * clampf(purity, 0.0, 1.0)

# --- Money -------------------------------------------------------------------

static func assay_value(tonnes: float, purity: float, price_per_t: float) -> float:
	return tonnes * clampf(purity, 0.0, 1.0) * price_per_t

static func compound(principal: float, rate: float, periods: int) -> float:
	return principal * pow(1.0 + rate, periods)

static func net_profit(sale: float, fuel_cost: float, interest: float) -> float:
	return sale - fuel_cost - interest

# --- Crew and ecology --------------------------------------------------------

static func xp_next(level: int) -> float:
	return 100.0 * pow(float(level), 1.5)

static func trophic_energy(base: float, level: int) -> float:
	# 10% rule: each step up the food web keeps about a tenth of the energy
	return base * pow(0.1, level)


# --- ship weapons -------------------------------------------------------------
const LASER_FULL_M := 120.0
const LASER_MAX_M := 480.0

static func laser_hit_mj(mw: float, r: float, pulse_s: float = 0.5, full_m: float = LASER_FULL_M) -> float:
	# energy one pulse delivers: power × time × the share of the spread-out beam that lands
	if r > LASER_MAX_M:
		return 0.0
	return mw * pulse_s * minf(1.0, pow(full_m / maxf(r, 1.0), 2.0))
