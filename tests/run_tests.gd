extends SceneTree
## Headless test runner:
##   godot --headless --path . --script tests/run_tests.gd
## Exits 0 when every check passes, 1 otherwise.

const PE = preload("res://src/sim/PhysicsEconomy.gd")
const GalaxyScript = preload("res://src/sim/GalaxyGenerator.gd")
const ShipScript = preload("res://src/sim/ShipState.gd")
const StoryScript = preload("res://src/sim/StoryState.gd")
const ChartScript = preload("res://src/sim/StarChart.gd")

var passes := 0
var fails := 0

const DPz = preload("res://src/sim/DoorPuzzles.gd")

func _init() -> void:
	_physics()
	_galaxy()
	_ship()
	_full_loop()
	_upgrades()
	_story()
	_pixel_crew()
	_ecology()
	_terrain()
	_sol_moons()
	_twin_engines()
	_fauna_art()
	_colonies()
	_station_prices()
	_lock_instruments()
	_halls()
	_signs()
	_squad()
	_ruins()
	_ruin_rules()
	_ruin_finds()
	_ruin_foes()
	_ruin_foe_bands()
	_tracker_weld()
	_sentry_throw()
	_d20()
	_step12()
	_locomotion()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	quit(1 if fails > 0 else 0)

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func _physics() -> void:
	var g := GalaxyScript.new(1991)
	var e: Dictionary = g.body("earth")
	var m: Dictionary = g.body("moon")
	check("Earth 1.00 g", near(e["g"], 1.0, 0.01), str(e["g"]))
	check("Moon 0.165 g", near(m["g"], 0.165, 0.003), str(m["g"]))
	check("Mars 0.38 g", near(g.body("mars")["g"], 0.38, 0.01), str(g.body("mars")["g"]))
	check("Ceres under 0.03 g", float(g.body("ceres")["g"]) < 0.03)
	check("Jupiter over 2.5 g", float(g.body("jupiter")["g"]) > 2.5)
	# mass-dependent fuel burn
	var light := PE.fuel_for_delta_v(1000.0, 9000.0, 50000.0)
	var heavy := PE.fuel_for_delta_v(1000.0, 9000.0, 90000.0)
	check("heavier ship burns more fuel", heavy > light * 1.7)
	check("cargo lowers delta-v", PE.delta_v(60000.0, 80.0, 50.0) < PE.delta_v(60000.0, 60.0, 30.0))
	check("a = F/m", near(PE.acceleration(20000.0, 40000.0), 0.5, 1e-6))
	# chemistry: mass conserved
	var r := PE.electrolysis(10.0)
	check("electrolysis keeps mass", near(r["h2_t"] + r["o2_t"], 10.0, 0.001))
	check("electrolysis H2 share", near(r["h2_t"], 1.119, 0.01), str(r["h2_t"]))
	# descent: vacuum vs air
	var s := {"alt": 1000.0, "v": 0.0, "mass_kg": 60000.0, "fuel_kg": 1000.0}
	var s2 := PE.descent_step(s, 1.0, 1.62, 0.0, 0.0, 1.2, 40.0, 9000.0)
	check("Moon free fall 1 s", near(s2["v"], -1.62, 1e-4))
	check("no drag in vacuum", s2["drag_n"] == 0.0)
	check("Mars air gives drag", PE.drag_force(0.020, 40.0, 1.2, 40.0) > 0.0)
	var s3 := PE.descent_step(s, 1.0, 1.62, 450000.0, 0.0, 1.2, 40.0, 9000.0)
	check("thrust burns mdot = F/ve", near(1000.0 - float(s3["fuel_kg"]), 50.0, 0.01))
	# 2D lander: tilted thrust pushes sideways, wind only in air
	var l := {"x": 0.0, "alt": 1000.0, "vx": 0.0, "vy": 0.0, "angle": 0.3, "mass_kg": 60000.0, "fuel_kg": 1000.0}
	var l2 := PE.lander_step(l, 1.0, 1.62, 450000.0, 0.0, 1.2, 40.0, 9000.0)
	check("lander tilt right pushes right", float(l2["vx"]) > 2.0)
	var l3 := PE.lander_step(l, 1.0, 1.62, 0.0, 0.0, 1.2, 40.0, 9000.0)
	check("lander free fall matches", near(l3["vy"], -1.62, 1e-4) and l3["vx"] == 0.0)
	check("no wind in vacuum", PE.gust_ms(0.0, 3.0) == 0.0)
	check("Earth scale height ~8.4 km", near(PE.scale_height_m(288.0, PE.molar_mass_kg({"N2": 78, "O2": 21, "Ar": 1}), 9.81), 8450.0, 150.0))
	check("air thins with height", PE.rho_at(1.2, 8450.0, 8450.0) < 0.45)
	check("thick air = slow terminal speed", PE.terminal_velocity(60000.0, 8.87, 65.0, 1.2, 40.0) < 25.0)
	check("vacuum = no terminal speed", PE.terminal_velocity(60000.0, 1.62, 0.0, 1.2, 40.0) == INF)
	check("Mars harder than the Moon", PE.landing_difficulty(3.72, 0.006) > PE.landing_difficulty(1.62, 0.0))
	# entry from orbit: air brakes Mars, nothing brakes the Moon without fuel
	var ep := {"g": 1.62, "radius_m": 1.7374e6, "rho0": 0.0, "scale_h": 1.0e9, "mass_kg": 60000.0, "fuel_kg": 25000.0,
		"cd": 1.2, "area_m2": 40.0, "thrust_n": 450000.0, "ve": 9000.0, "angle_deg": 5.0, "throttle": 0.0, "handover_m": 1150.0}
	var moon_e := PE.entry_sim(ep)
	check("Moon entry: no fuel, arrives near orbital speed", float(moon_e["speed"]) > 1500.0 and float(moon_e["fuel_used_kg"]) == 0.0)
	ep["throttle"] = 1.0
	ep["angle_deg"] = 2.0
	var moon_b := PE.entry_sim(ep)
	check("Moon entry: braking burn slows it and costs fuel", float(moon_b["speed"]) < 200.0 and float(moon_b["fuel_used_kg"]) > 5000.0, str(moon_b["speed"]))
	ep["angle_deg"] = 15.0
	check("steep entry arrives much faster", float(PE.entry_sim(ep)["speed"]) > float(moon_b["speed"]) * 3.0)
	var mp := ep.duplicate()
	mp.merge({"g": 3.72, "radius_m": 3.3895e6, "rho0": 0.020, "scale_h": 11000.0, "throttle": 0.0, "angle_deg": 4.0,
		"cd": 1.7, "area_m2": 80.0, "chute": true}, true)
	var mars_e := PE.entry_sim(mp)
	check("Mars entry: the air removes most of the orbital speed", float(mars_e["speed"]) < float(mars_e["v0"]) * 0.4, str(mars_e["speed"]))
	check("Mars entry heats up", float(mars_e["peak_q_kw"]) > 50.0)
	mp["mass_kg"] = 120000.0
	check("heavier lander keeps more speed", float(PE.entry_sim(mp)["speed"]) > float(mars_e["speed"]))
	# light, money, crew
	check("Mars sunlight 0.43", near(PE.stellar_flux(1.0, 1.524), 0.43, 0.01))
	var hz := PE.habitable_zone(1.0)
	check("Earth inside habitable zone", hz.x < 1.0 and hz.y > 1.0)
	check("compound interest", near(PE.compound(5000.0, 0.02, 3), 5306.04, 0.01))
	check("xp curve L1", near(PE.xp_next(1), 100.0, 1e-6))
	check("xp curve L4", near(PE.xp_next(4), 800.0, 1e-6))
	check("10% trophic rule", near(PE.trophic_energy(1000.0, 2), 10.0, 1e-6))

func _galaxy() -> void:
	var a := GalaxyScript.new(1991)
	var b := GalaxyScript.new(1991)
	var c := GalaxyScript.new(7)
	check("same seed same map", a.map_pos("mars") == b.map_pos("mars"))
	check("other seed other map", a.map_pos("mars") != c.map_pos("mars"))
	check("moon sits near Earth", a.map_pos("moon").distance_to(a.map_pos("earth")) < 80.0)
	var d1: Array = a.site_deposits("moon", Vector2(0.4, 0.05), 640, 334)
	var d2: Array = b.site_deposits("moon", Vector2(0.4, 0.05), 640, 334)
	check("deposits deterministic", d1.size() >= 4 and d1.size() == d2.size() and d1[3]["pos"] == d2[3]["pos"])
	check("richer sites hold more deposits", a.site_deposits("moon", Vector2(0.4, 0.05), 640, 334).size() == 4 + int(round(a.richness("moon", Vector2(0.4, 0.05)) * 10.0)))
	check("airless gas giant has no mineral reading", a.richness("jupiter", Vector2(0.5, 0.5)) == 0.0)
	var ice := 0
	for d in d1:
		if d["id"] == "water_ice":
			ice += 1
	check("Moon pole has water ice", ice >= 2, str(ice))
	check("gas giant has no deposits", a.site_deposits("jupiter", Vector2(0.5, 0.5), 640, 334).is_empty())
	var hm := a.height_map("mars", 64, 32)
	var ok := hm.size() == 64 * 32
	for v in hm:
		if v < 0.0 or v > 1.0:
			ok = false
	check("height map in 0..1", ok)
	_sol_mining(a)

## Sol's ore (owner, 22 Dec): about four trips inside Sol pay for the first upgrades; a better world pays more, sooner
func _sol_mining(g) -> void:
	var info: Dictionary = load("res://src/sim/Data.gd").load_json("res://src/data/minerals_info.json")["ores"]
	var full := {}
	var stops := {}
	for id in g.order:
		var b: Dictionary = g.body(id)
		for m in b["minerals"]:
			check("ore %s on %s has a price and a Depot card" % [m, id], g.minerals.has(m) and info.has(m))
		if bool(b["landable"]):
			var p: Dictionary = g.prospect(id)
			full[id] = float(p["per_t"]) * 20.0
			stops[id] = 20.0 / float(p["each_t"])
			var kg := 0.0       # the table's average against the real deposits of 40 sites
			var mu := 0.0
			for k in 40:
				for d in g.site_deposits(id, Vector2(fmod(k * 0.37, 1.0), 0.2 + fmod(k * 0.21, 0.6)), 512.0, 512.0):
					kg += float(d["tonnes"])
					mu += float(d["tonnes"]) * float(d["purity"]) * float(g.minerals[d["id"]]["price"])
			check("%s: the mining table is honest (within 15%%)" % id, absf(mu / kg * 20.0 / float(full[id]) - 1.0) < 0.15, "%.0f real, %.0f shown" % [mu / kg * 20.0, full[id]])
	check("a full Moon load pays for its fuel twice over", full["moon"] > 2.0 * 455.0, str(full["moon"]))
	check("Ceres and Mercury beat the Moon", full["ceres"] > 1.5 * full["moon"] and full["mercury"] > 1.5 * full["moon"])
	check("and their holds fill in fewer stops", stops["ceres"] < stops["moon"] and stops["mercury"] < stops["moon"], str(stops))
	check("four good trips buy the first four class 2 parts", 4.0 * (full["ceres"] - 455.0) >= 4600.0, str(4.0 * (full["ceres"] - 455.0)))
	check("Pluto pays best of all", full.keys().all(func(k): return k == "pluto" or full[k] < full["pluto"]))
	check("Mars has the lost colony, Ganymede a Forebear ruin", g.body("mars")["ruin"] == "lost_colony" and g.body("ganymede")["ruin"] == "forebears")
	check("Pluto's gravity is 0.06 g", near(float(g.body("pluto")["g"]), 0.063, 0.003), str(g.body("pluto")["g"]))

func _ship() -> void:
	var s := ShipScript.new()
	s.unlock_all()   # tiers and licences have their own tests
	var before: float = s.credits
	s.fuel_t = 10.0
	var got: float = s.buy_fuel(5.0)
	check("buy fuel", near(got, 5.0, 1e-6) and near(s.credits, before - 125.0, 1e-6))
	check("fuel cap respected", near(s.buy_fuel(999.0), 15.0, 1e-6))
	check("cargo cap respected", near(s.add_cargo("olivine", 50.0, 0.5), 20.0, 1e-6))
	s.cargo.clear()
	check("install cargo pod", s.install("cargo_pod") and near(s.cargo_cap_t(), 40.0, 1e-6) and near(s.dry_mass_t(), 34.0, 1e-6))
	s.add_cargo("platinum", 0.2, 0.9)
	s.take_loan(5000.0)
	s.start_trip()
	var saved := s.to_dict()
	var t := ShipScript.new()
	t.unlock_all()   # tiers and licences have their own tests
	t.from_dict(saved)
	check("save round trip", JSON.stringify(t.to_dict()) == JSON.stringify(saved))
	check("loan compounds per trip", near(t.loan, 5100.0, 0.01))
	var lvl_before: int = s.crew[0]["level"]
	s.train(0)
	s.train(0)
	check("training levels up", int(s.crew[0]["level"]) == lvl_before + 1)

func _full_loop() -> void:
	# Earth Spaceport fit-out -> Moon landing & ice mining -> refining -> sale
	var g := GalaxyScript.new(1991)
	var s := ShipScript.new()
	s.unlock_all()   # tiers and licences have their own tests
	check("start at Earth", s.location == "earth")
	s.accept("moon_ice")
	s.fuel_t = 20.0
	s.buy_fuel(10.0)
	var start_mu: float = s.credits
	s.start_trip()
	# cruise to the Moon: burn 4 s of play (= 4 hours of ship time)
	s.burn_cruise(4.0 * 3600.0)
	s.location = "moon"
	check("cruise used fuel", s.fuel_t < 30.0)
	# powered descent with a simple controller
	var moon: Dictionary = g.body("moon")
	var st := {"alt": 1200.0, "v": -40.0, "mass_kg": s.total_mass_t() * 1000.0, "fuel_kg": s.fuel_t * 1000.0}
	var steps := 0
	while float(st["alt"]) > 0.0 and steps < 10000:
		var burn: bool = float(st["v"]) < -3.0 and float(st["alt"]) < 600.0
		st = PE.descent_step(st, 0.05, moon["g_ms2"], (s.retro_thrust_kn() * 1000.0) if burn else 0.0, moon["rho"], 1.2, 40.0, s.RETRO_VE)
		steps += 1
	s.fuel_t = float(st["fuel_kg"]) / 1000.0
	check("soft Moon landing", float(st["v"]) > -4.0, str(st["v"]))
	# mine ice at a polar site until the contract is covered
	var deps: Array = g.site_deposits("moon", Vector2(0.4, 0.05), 640, 334)
	for d in deps:
		if d["id"] == "water_ice":
			s.add_cargo("water_ice", d["tonnes"], d["purity"])
	var extra := 0
	while s.held("water_ice") < 8.0 and extra < 10:
		s.add_cargo("water_ice", 2.0, 0.8)   # further pulses at the next crater
		extra += 1
	check("mined 8 t ice", s.held("water_ice") >= 8.0)
	var need: float = s.ascent_fuel_t(moon["g_ms2"], moon["radius_m"])
	check("enough fuel to reach orbit", need < s.fuel_t, "need %.1f have %.1f" % [need, s.fuel_t])
	s.fuel_t -= need
	s.burn_cruise(4.0 * 3600.0)
	s.location = "earth"
	check("deliver contract", s.complete("moon_ice"))
	s.add_cargo("water_ice", 3.0, 0.9)
	var fuel_before: float = s.fuel_t
	var made: float = s.refine_ice()
	check("refine ice into fuel", made > 0.0 and s.fuel_t > fuel_before)
	s.add_cargo("ilmenite", 2.0, 0.7)
	var sale: float = s.sell_lot(s.cargo.size() - 1)
	check("sell ilmenite", near(sale, 168.0, 0.01))
	check("trip made a profit", s.credits > start_mu, "%.0f vs %.0f" % [s.credits, start_mu])
	check("upgrade after trip", s.install("fuel_tank"))


func _upgrades() -> void:
	var s = ShipScript.new()
	s.unlock_all()   # tiers and licences have their own tests
	s.credits = 20000.0
	check("starter ship: engine class 1, no parachute", s.fitted_class("engine") == 1 and s.fitted_class("chute") == 0)
	var t0: float = s.retro_thrust_kn()
	check("fit engine class 2", s.install("heavy_thrusters") and s.retro_thrust_kn() > t0)
	var before: float = s.credits
	check("class 3 replaces class 2 with a half-price trade-in", s.install("engine_3") and s.modules.count("heavy_thrusters") == 0 and s.fitted_class("engine") == 3)
	check("trade-in paid", absf((before - s.credits) - (4200.0 - 900.0)) < 0.01, str(before - s.credits))
	check("upgrades add mass", s.dry_mass_t() > s.BASE_DRY_T)
	s.install("armour_2")
	s.hull = 100.0
	s.damage(20.0)
	check("armour class 2 cuts damage by 20%", absf(s.hull - 84.0) < 0.01, str(s.hull))
	s.install("chute_1")
	var mp := {"g": 3.72, "radius_m": 3.3895e6, "rho0": 0.020, "scale_h": 11000.0, "mass_kg": 60000.0, "fuel_kg": 30000.0,
		"cd": 1.7, "area_m2": 80.0, "thrust_n": 450000.0, "ve": 9000.0, "angle_deg": 3.0, "throttle": 1.0, "handover_m": 1150.0}
	var no_chute := PE.entry_sim(mp)
	mp["chute"] = true
	mp["chute_cda"] = s.chute_cda()
	check("parachute saves fuel on Mars", float(PE.entry_sim(mp)["fuel_used_kg"]) < float(no_chute["fuel_used_kg"]))

	_combat()

func _combat() -> void:
	var s = ShipScript.new()
	s.unlock_all()   # tiers and licences have their own tests
	s.credits = 99999.0
	check("starter ship is unarmed, no shields", s.laser_mw() == 0.0 and s.shield_mj() == 0.0 and s.missiles == 0)
	s.install("laser_2"); s.install("missile_1"); s.install("deflector_1")
	check("laser, missile rack and shields fitted", s.laser_mw() == 10.0 and s.missiles == 4 and s.shield_mj() == 30.0)
	var m0: float = s.dry_mass_t()
	s.install("armour_5")
	check("armour class 5 adds 25 t (square law)", absf(s.dry_mass_t() - m0 - 25.0) < 0.01)
	s.hull = 100.0
	s.damage_mj(100.0)
	check("100 MJ through class 5 armour = 10% hull", absf(s.hull - 90.0) < 0.01, str(s.hull))
	check("laser full power inside 120 m", absf(PE.laser_hit_mj(10.0, 100.0) - 5.0) < 0.001)
	check("laser at 240 m lands a quarter", absf(PE.laser_hit_mj(10.0, 240.0) - 1.25) < 0.001)
	check("laser beyond 480 m does nothing", PE.laser_hit_mj(10.0, 500.0) == 0.0)

func _story() -> void:
	# languages: nothing known -> all alien; everything known -> plain; numbers always plain
	var syl := ["tk", "kra", "ix"]
	var line := "The wave moves 14 light years every day."
	check("garble none", StoryScript.garble(line, "krellid", 1.0, syl) == line)
	var g0 := StoryScript.garble(line, "krellid", 0.0, syl)
	check("garble all", g0 != line and "14" in g0, g0)
	check("garble stable", StoryScript.garble(line, "krellid", 0.5, syl) == StoryScript.garble(line, "krellid", 0.5, syl))
	var st := StoryScript.new()
	var before := st.understands("sylvari")
	st.learn("sylvari", 0.1)
	check("lexicon grows", st.understands("sylvari") > before)
	for k in 400:
		st.learn("sylvari", 0.1)
	check("lexicon caps at 1", st.understands("sylvari") <= 1.0)
	check("clue once", st.add_clue("forebears") and not st.add_clue("forebears"))
	check("clock", near(st.days_left(), 450.0, 0.01))
	# ciphers: the answer is among the options and the explanation is there
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for kind in ["sequence", "binary", "resonance"]:
		for k in 5:
			var c := StoryScript.cipher(kind, rng)
			check("cipher %s has answer" % kind, int(c["a"]) in c["opts"], str(c))
			check("cipher %s is an instrument to tune, not a choice (audit P3)" % kind, c.has("data") and c.has("kind") and not String(c["q"]).ends_with("?"), String(c["q"]))
	# the chart: Pythagoras, the wave reaches Sol on day 900, Core flared before day 0
	var ch := ChartScript.new()
	var d := ch.dist_ly("sol", "alpha_cen")
	check("alpha cen ~4.4 ly", near(d, 4.37, 0.1), str(d))
	check("wave at Sol day 450", near(ch.sol_day(), 450.0, 1.0), str(ch.sol_day()))
	check("core already flaring", ch.flaring("swarmnest", 0.0))
	check("perseus not yet", not ch.flaring("veil", 400.0))
	var jc := ch.jump_cost("sol", "sirius", 1)
	check("jump fuel", near(jc["fuel"], jc["ly"] * 0.3, 0.01))
	var tc: Array = ch.planets("tau_ceti")
	check("planets made: 3 story worlds + outer ones", tc.size() >= 5 and tc.size() <= 7, str(tc.size()))
	var lifes := tc.filter(func(x): return x.get("life", false))
	check("life world is a landable garden", lifes.size() == 1 and lifes[0]["world"] == "garden" and lifes[0]["landable"])
	var PEt = load("res://src/sim/PhysicsEconomy.gd")
	check("sun luminosity 1", near(PEt.luminosity("G2"), 1.0, 0.25), str(PEt.luminosity("G2")))
	check("earth equilibrium about 15 C with greenhouse", near(PEt.equilibrium_temp_c(1.0, 1.0, 0.3, 33.0), 15.0, 4.0), str(PEt.equilibrium_temp_c(1.0, 1.0, 0.3, 33.0)))
	var earth := {"temp_min_c": -10, "temp_max_c": 40, "pressure_bar": 1.0, "g": 1.0, "atmosphere": {"N2": 78, "O2": 21}}
	check("earth habitable", PEt.is_habitable(earth))
	check("mars not habitable", not PEt.is_habitable({"temp_min_c": -125, "temp_max_c": 20, "pressure_bar": 0.006, "g": 0.38, "atmosphere": {"CO2": 95}}))
	check("ruin placed", ch.planets("old_lantern")[0].get("ruin", "") == "forebears")
	# officers: race ceilings stop training; XP goes to the post's skill
	var s := ShipScript.new()
	s.unlock_all()   # tiers and licences have their own tests
	s.credits = 1e7
	s.crew[0] = s.make_officer("Test", "vaurak", 0, "Science")
	for k in 200:
		s.train(0)
	check("vaurak science ceiling", s.skill("Science") == s.max_level("vaurak", "Science"), str(s.skill("Science")))
	s.xp_for("Science", 50.0)
	check("level mirrors skill", int(s.crew[0]["level"]) == s.skill("Science"))
	# boarding gear: armour divides damage, momentum is shared, vent force is Δp × A, the shop buys and swaps
	var GearT = load("res://src/sim/Gear.gd")
	var a: Dictionary = GearT.stats({"hand": "cutter_knife", "gun": "carbine", "suit": "", "armour": "", "helmet": false}, "terran")
	var b: Dictionary = GearT.stats({"hand": "stun_baton", "gun": "", "suit": "suit_3", "armour": "armour_2", "helmet": true}, "vaurak")
	check("armour 0.6 divides damage by 1.6", near(GearT.dps(a, b, true, false), 16.0 / 1.6, 1e-6))
	check("arc pistol useless in vacuum", GearT.dps(GearT.stats({"gun": "arc_pistol", "hand": "stun_baton"}, "terran"), b, true, true) == 0.0)
	var v: Array = GearT.push(30.0, 45.0, 140.0)
	check("zero-g push: m1v1 = m2v2", near(45.0 * float(v[0]), 140.0 * float(v[1]), 1e-6) and float(v[0]) > float(v[1]))
	check("vent force 101 kPa × 0.5 m² ≈ 50 kN", near(GearT.vent_force_kn(101.0, 0.5), 50.5, 1e-6))
	check("suit 3 has magnetic boots", bool(b["mag"]) and near(float(b["air"]), 300.0, 1e-6))
	var sg := ShipScript.new()
	sg.unlock_all()   # tiers and licences have their own tests
	sg.credits = 5000.0
	check("buy a sidearm", sg.buy_gear(0, "sidearm") and String(sg.crew[0]["gear"]["gun"]) == "sidearm" and near(sg.credits, 4400.0, 1e-6))
	check("swap sells the old one back at half", sg.buy_gear(0, "foam_gun") and near(sg.credits, 4400.0 - 800.0 + 300.0, 1e-6))
	check("kit packs", sg.buy_kit("breach_charge") and int(sg.kit["breach_charge"]) == 3 and sg.use_kit("breach_charge") and int(sg.kit["breach_charge"]) == 2)
	check("gear survives a save", (ShipScript.new() as Object) != null and JSON.stringify(sg.to_dict()).contains("foam_gun"))
	check("stretch foes carry better guns", String(GearT.foe_gear("terran", true)["gun"]) == "carbine")
	# weapon tiers (17 Dec): 8 per family, tier 1 is the old item, damage and price climb
	var t8: Dictionary = GearT.item("pistol_t8")
	check("pistol tier 8 exists", String(t8.get("name", "")) == "Grav pistol" and int(t8["tier"]) == 8)
	check("tier 8 damage = base × 3.24", near(float(t8["dmg"]), 10.0 * 3.24, 1e-6))
	check("tier 1 is the old sidearm", GearT.family_of("sidearm") == ["pistol", 1] and GearT.tier_id("pistol", 1) == "sidearm")
	check("lasers barely kick", float(GearT.item("pistol_t3")["recoil"]) < float(GearT.item("sidearm")["recoil"]))
	check("armour tiers keep the old ids", GearT.tier_id("armour", 2) == "armour_2" and near(float(GearT.item("armour_t8")["armour"]), 3.0, 1e-6))
	check("late-era Krellid carry tier-5 blades", String(GearT.foe_gear("krellid", false, 4)["hand"]) == "blade_t5")
	var st8: Dictionary = GearT.stats({"hand": "blade_t8", "gun": "rifle_t8", "suit": "", "armour": "armour_t8", "helmet": false}, "terran")
	check("tier-8 fighter outclasses tier 1", GearT.power(st8) > 5.0 * GearT.power(GearT.stats(GearT.default_gear(), "terran")))
	var sb := ShipScript.new()
	sb.unlock_all()   # tiers and licences have their own tests
	sb.credits = 1e6
	check("buy a tier-4 rifle", sb.buy_gear(0, "rifle_t4") and String(sb.crew[0]["gear"]["gun"]) == "rifle_t4")
	# found gear (22 Dec): one string carries rarity and abilities, and every rule reads it
	var fid: String = GearT.make_id("rifle_t4", 3, ["burn", "long"])
	var fit: Dictionary = GearT.item(fid)
	check("a find is its plain item × its rarity", near(float(fit["dmg"]), float(GearT.item("rifle_t4")["dmg"]) * 1.25, 1e-6), str(fit))
	check("a find keeps its family and tier", GearT.family_of(fid) == ["rifle", 4] and GearT.abilities_of(fid) == ["burn", "long"] and GearT.rarity_of(fid) == 3)
	var lst: Dictionary = GearT.stats({"hand": "stun_baton", "gun": fid}, "terran")
	check("Far-reaching adds 2 tiles", int(lst["range"]) == int(GearT.item("rifle_t4")["range"]) + 2)
	check("head, body and legs armour add up", near(float(GearT.stats({"armour": "armour_1", "head": "head_t3", "legs": "legs_t2"}, "terran")["armour"]), 0.3 + 0.2 + 0.12, 1e-6))
	var pst: Dictionary = GearT.stats({"hand": "blade_t2~2.pierce"}, "terran")
	var tough: Dictionary = GearT.stats({"armour": "armour_3"}, "terran")
	check("Piercing ignores half the armour", near(GearT.dps(pst, tough, false, false), float(pst["melee"]) / 1.5, 1e-6))
	var lm := {"st": GearT.stats({"hand": "blade~2.leech"}, "terran"), "hp": 50.0, "hp_max": 100.0}
	var lf := {"st": GearT.stats({}, "terran"), "hp": 100.0}
	GearT.on_hit(lm, lf, 20.0, false)
	check("Leeching heals 15% of the damage", near(float(lm["hp"]), 53.0, 1e-6))
	lf["burn"] = 3.0
	lf["burn_t"] = 4.0
	for bk in 50:
		GearT.tick(lf, 0.1)
	check("burning does 3 a second for 4 s", near(float(lf["hp"]), 88.0, 0.35), str(lf["hp"]))
	var od: Array = GearT.rarity_odds(0.0)
	check("rarity odds add up to 1 and fall", near(float(od[0]) + float(od[1]) + float(od[2]) + float(od[3]) + float(od[4]), 1.0, 1e-9) and float(od[0]) > float(od[1]) and float(od[3]) > float(od[4]))
	var lr := RandomNumberGenerator.new()
	lr.seed = 5
	var kinds := {}
	var ok_all := true
	var gm = load("res://src/render/GearModel.gd")
	for k in 400:
		var gid: String = GearT.roll(lr, 1 + k % 8, 0.5)
		var gi: Dictionary = GearT.item(gid)
		ok_all = ok_all and not gi.is_empty() and GearT.abilities_of(gid).size() == int(GearT.rarity(GearT.rarity_of(gid))["n"])
		if not GearT.wearable(String(gi["slot"])):
			ok_all = ok_all and gm.weapon(gid) != null
		kinds[GearT.family_of(gid)[0]] = true
	check("400 random finds are all real items with the right number of abilities, and every weapon has a model", ok_all)
	check("finds come from every family", kinds.size() == GearT.data()["families"].size() - 1, str(kinds.size()))
	check("every weapon family and tier has a model and a picture", _gear_art(GearT, gm))
	var sl := ShipScript.new()
	sl.add_loot("rifle_t2~4.burn.crit")
	sl.add_loot("head_t2~1.vital")
	var bf: Array = sl.best_for("rifle_t2~4.burn.crit")
	check("the locker says who gains most", not bf.is_empty())
	check("equipping moves it out of the locker", sl.equip_loot(sl.crew[0], 0) and String(sl.crew[0]["gear"]["gun"]) == "rifle_t2~4.burn.crit" and sl.locker.size() == 1)
	sl.take_off(sl.crew[0], "gun")
	check("taking it off puts it back", sl.locker.size() == 2 and String(sl.crew[0]["gear"]["gun"]) == "")
	var cr0: float = sl.credits
	var got: float = sl.sell_loot(0)
	check("selling a find pays its value", got > 0.0 and near(sl.credits, cr0 + got, 1e-6) and sl.locker.size() == 1)
	var sl2 := ShipScript.new()
	sl2.from_dict(sl.to_dict())
	check("the locker is saved", sl2.locker.size() == 1)
	check("an older save's crew is armed on loading, each with something", sl2.crew.all(func(c): return String(c["gear"]["gun"]) != "" or String(c["gear"]["hand"]) != "stun_baton"))
	# the rover is quick everywhere (22 Dec): even on the Moon the downthrusters give it grip
	var moon_m: float = sl.rover_mass_t() * 1000.0
	var moon_grip: float = sl.rover_grip() * (moon_m * 1.62 + sl.rover_down_kn() * 1000.0)
	check("rover: 0 to 20 m/s in under 3 s on the Moon", 20.0 * moon_m / minf(moon_grip, sl.rover_motor_kn() * 1000.0) < 3.0)
	check("rover: top speed at least 30 m/s", sl.rover_vmax() >= 30.0)
	# handling is a = F ÷ m (owner, 18 Dec): mass and upgrades must be felt
	var hs := ShipScript.new()
	hs.unlock_all()   # tiers and licences have their own tests
	hs.credits = 1e7
	var h0: Dictionary = hs.combat_handling()
	check("stock scout pushes about 70 m/s²", near(float(h0["acc"]), 70.0, 0.5))
	hs.install("armour_5")
	var h1: Dictionary = hs.combat_handling()
	check("heavy armour is clearly sluggish (a = F ÷ m)", float(h1["acc"]) < 0.75 * float(h0["acc"]) and float(h1["turn"]) < float(h0["turn"]))
	var hs2 := ShipScript.new()
	hs2.unlock_all()   # tiers and licences have their own tests
	hs2.credits = 1e7
	hs2.install("thruster_4")
	check("class 4 thrusters are clearly quicker", float(hs2.combat_handling()["acc"]) > 2.0 * float(h0["acc"]))
	var hs3 := ShipScript.new()
	hs3.unlock_all()   # tiers and licences have their own tests
	hs3.fuel_t = 5.0
	check("an empty tank makes the ship lighter and quicker", float(hs3.combat_handling()["acc"]) > float(h0["acc"]))
	var hs4 := ShipScript.new()
	hs4.unlock_all()   # tiers and licences have their own tests
	hs4.credits = 1e7
	hs4.buy_hull("vanguard")
	hs4.fuel_t = hs4.fuel_cap_t()
	check("a full Vanguard turns slower than a scout but stays playable", float(hs4.combat_handling()["turn"]) < float(h0["turn"]) and float(hs4.combat_handling()["turn"]) >= 90.0)
	# enemies obey a = F ÷ m and fit upgrades as the game goes on (FoeFit)
	var FF = load("res://src/sim/FoeFit.gd")
	var raid := {"id": "raiders", "mass_t": 55.0, "accel": 4.5, "turn_dps": 110.0, "top_speed": 55.0, "hull_mj": 120.0, "shield_mj": 40.0, "shield_mw": 4.0,
		"weapon": {"kind": "laser", "mw": 8.0}, "laser_mw": 8.0, "missiles": 2, "missile_mj": 20.0}
	var f0: Dictionary = FF.fit(raid, 0)
	var f5: Dictionary = FF.fit(raid, 5)
	check("threat 0 leaves a ship as it was", near(float(f0["accel"]), 4.5, 0.01) and near(float(f0["hull_mj"]), 120.0, 0.01))
	check("an upgraded foe still obeys a = F ÷ m", near(float(f5["accel"]), float(f5["thrust_kn"]) / float(f5["mass_t"]), 0.001))
	check("late foes are tougher and better armed", float(f5["hull_mj"]) > 1.5 * 120.0 and float(f5["weapon"]["mw"]) > 8.0 and int(f5["missiles"]) > 2)
	var fst = StoryScript.new()
	fst.day = 0.0
	check("threat starts at 0 on Core", FF.level(fst) == 0)
	fst.day = 130.0
	fst.clues = ["a", "b", "c"]
	check("threat rises with days and clues", FF.level(fst) == 3)
	fst.difficulty = "stretch"
	check("Stretch is one threat level harder", FF.level(fst) == 4)
	# experience: three tracks, three tiers, a licence quest each (owner, 19 Dec)
	var ex := ShipScript.new()
	ex.credits = 1e7
	check("a new captain starts at tier 1 in every track", ex.track_tier("craft") == 1 and ex.track_tier("combat") == 1 and ex.track_tier("science") == 1)
	check("class 1-2 parts are open to anyone", ex.lock_reason("laser_2") == "" and ex.lock_reason("wide_scanner") == "")
	check("class 3 needs tier 2 in its track", ex.lock_reason("laser_3").contains("tier 2") and not ex.install("laser_3"))
	ex.gain("craft", 150.0)
	check("150 Crafting XP: tier 2 opens class 3 crafting parts, not combat ones", ex.track_tier("craft") == 2 and ex.lock_reason("engine_3") == "" and ex.lock_reason("laser_3") != "")
	ex.gain("combat", 450.0)
	check("tier 3 alone is not enough for class 4: it needs the licence quest", ex.track_tier("combat") == 3 and ex.lock_reason("laser_4").contains("Fleet combat licence"))
	ex.deed("wins", 3.0)
	check("the quest shows how far along it is", ex.licence_progress("combat") == "wins 3/3 · captures 0/1")
	ex.deed("captures")
	check("3 wins and a capture earn the Fleet combat licence", "combat" in ex.licences and ex.lock_reason("laser_4") == "" and ex.install("laser_4"))
	check("a weapon on a hardpoint obeys the same lock", not ex.install_weapon("missile_4") or ex.lock_reason("missile_4") == "")
	var ex2 := ShipScript.new()
	ex2.cargo = [{"id": "iron_oxide", "tonnes": 4.0, "purity": 0.7}]
	ex2.refine_lot(0)
	check("refining ore gives Crafting XP and counts towards the Shipwright's licence", float(ex2.track_xp["craft"]) > 10.0 and float(ex2.deeds.get("refined_t", 0.0)) == 4.0)
	ex2.survey_mark("mars", "scan"); ex2.survey_mark("mars", "analyse"); ex2.survey_mark("mars", "land")
	check("scan, analyse and land on a world: 80 Analysis XP and one full survey", is_equal_approx(float(ex2.track_xp["science"]), 80.0) and float(ex2.deeds.get("full_surveys", 0.0)) == 1.0)
	check("doing the same step again gives nothing", not ex2.survey_mark("mars", "scan") and is_equal_approx(float(ex2.track_xp["science"]), 80.0))
	check("personal weapons: tier 4 needs Combat tier 2", ex2.gear_lock_reason("rifle_t4") != "" and ex2.gear_lock_reason("rifle_t3") == "" and not ex2.buy_gear(0, "rifle_t4"))
	var ex3 := ShipScript.new()
	ex3.unlock_all()
	ex3.credits = 1e6
	check("the mineral scanner goes to class 5", ex3.install("scanner_5") and ex3.scanner_class() == 5 and ex3.assay_scan() and ex3.rare_scan() and ex3.deep_scan())
	ex3.survey_mark("moon", "scan")
	var ex4 := ShipScript.new()
	ex4.survey_mark("moon", "scan")
	check("a better scanner speeds up Analysis XP", float(ex3.track_xp["science"]) > float(ex4.track_xp["science"]) + 0.0)
	var mb := {"id": "moon", "habitable": false}
	check("a better scanner makes survey data worth more", float(ex3.survey_value("moon", mb)["mu"]) > float(ex4.survey_value("moon", mb)["mu"]))
	var ex5 := ShipScript.new()
	ex5.from_dict(ex.to_dict())
	check("experience, quest counters and licences are saved", ex5.track_tier("combat") == 3 and "combat" in ex5.licences and float(ex5.deeds.get("wins", 0.0)) == 3.0)
	var ex6 := ShipScript.new()
	ex6.from_dict({"credits": 100.0, "modules": ["laser_3"]})
	check("a save from before experience starts at tier 2, so class 3 stays open", ex6.track_tier("craft") == 2 and ex6.lock_reason("engine_3") == "")
	# the Vaurak breacher's ram charge (owner, 20 Dec)
	var RM = load("res://src/sim/Ram.gd")
	check("ram: the telegraph lasts at least 2 s", RM.SPOOL_S >= 2.0)
	check("ram: you must clear half the two ships' widths", is_equal_approx(RM.clear_distance(40.0, 60.0), 50.0))
	check("ram: a sideways dodge of that much makes it miss", not RM.will_hit(Vector2.ZERO, Vector2.RIGHT, Vector2(300, 51), 50.0) and RM.will_hit(Vector2.ZERO, Vector2.RIGHT, Vector2(300, 20), 50.0))
	check("ram: behind the prow is safe", not RM.will_hit(Vector2.ZERO, Vector2.RIGHT, Vector2(-100, 0), 50.0))
	check("ram: time to impact = distance ÷ closing speed", is_equal_approx(RM.time_to_impact(520.0, 260.0), 2.0))
	check("ram: a = 2s ÷ t² (50 m in 2 s needs 25 m/s²)", is_equal_approx(RM.accel_needed(50.0, 2.0), 25.0))
	var sp0: Dictionary = RM.split(100.0)
	check("ram: the prow takes less and the target more", float(sp0["target_mj"]) > 100.0 and float(sp0["ram_mj"]) < 100.0)
	check("ram: after a miss it needs time to turn (your window)", RM.RECOVER_S >= 3.0)
	check("ram: the clamp stops the prow at 60% of your hull, so a hit leads to boarding, not a wreck", is_equal_approx(float(RM.split(2500.0, 200.0)["target_mj"]), 120.0))
	var brc := {}
	for cc1 in JSON.parse_string(FileAccess.get_file_as_string("res://src/data/contacts.json")):
		if String(cc1["id"]) == "vaurak_breacher":
			brc = cc1
	# every race flies its own ships (owner, 20 Dec): no trader or special borrows the frigate picture
	var own_art := true
	for cc2 in JSON.parse_string(FileAccess.get_file_as_string("res://src/data/contacts.json")):
		var cid2 := String(cc2["id"])
		if cid2.ends_with("_trader") or cid2 == "vaurak_breacher":
			var sp: String = ChartScript.contact_sprite(cc2)
			if sp.ends_with("_middle.png") or not ResourceLoader.exists(sp):
				own_art = false
				print("  borrows: ", cid2, " ", sp)
	check("traders and the breacher fly their own pictures", own_art)
	# race special ships (owner, 20 Dec) and their Rain Hollow rules (src/sim/Specials.gd)
	var SP = load("res://src/sim/Specials.gd")
	var cmap := {}
	for cc3 in JSON.parse_string(FileAccess.get_file_as_string("res://src/data/contacts.json")):
		cmap[String(cc3["id"])] = cc3
	var all_there := true
	for race3 in ChartScript.SPECIAL_FRIGATE:
		var sid3: String = ChartScript.SPECIAL_FRIGATE[race3]
		if not cmap.has(sid3) or String(cmap[sid3]["race"]) != race3 or not ChartScript.contact_sprite(cmap[sid3]).contains("special") and not ChartScript.contact_sprite(cmap[sid3]).contains("cinder"):
			all_there = false
			print("  special ship missing or borrowing: ", sid3)
	check("every race has its own special frigate, with its own picture", all_there and cmap.has("pyre_mother") and ChartScript.contact_sprite(cmap["pyre_mother"]).ends_with("pyre_mother.png"))
	check("special ships count as frigates (the mother as a battleship)", ChartScript.class_of("krellid_brood") == "frigate" and ChartScript.class_of("pyre_mother") == "battleship")
	check("specials: tell → active → recover in order, aim locked for the last part of the tell",
		SP.phase("salvo", 0.1) == "tell" and not SP.locked("salvo", 0.1) and SP.locked("salvo", 1.0) and SP.phase("salvo", 1.7) == "active" and SP.phase("salvo", 3.0) == "recover" and SP.phase("salvo", 9.0) == "")
	check("dodge maths: arrives in d ÷ v; clear in √(2s ÷ a)", is_equal_approx(SP.eta(340.0, 170.0), 2.0) and is_equal_approx(SP.clear_time(32.0, 64.0), 1.0))
	check("you can dodge a 2 s salvo with 64 m/s² (1 s to slide 32 m), not with 8 m/s² (2.8 s)", SP.can_dodge(340.0, 170.0, 32.0, 64.0) and not SP.can_dodge(340.0, 170.0, 32.0, 8.0))
	check("the salvo's fan widens with range: 2 d tan(spread)", SP.salvo_width("salvo", 400.0) > SP.salvo_width("salvo", 200.0) * 1.9)
	check("a missing picture falls back to the race's frigate", ChartScript.contact_sprite({"race": "oort", "sprite": "res://nope.png"}).ends_with("oort_middle.png"))
	check("the Vaurak breacher is a ramming, boarding frigate", String(brc.get("special", "")) == "ram" and bool(brc.get("boarders", false)) and ChartScript.class_of("vaurak_breacher") == "frigate")
	# stances, gifts and frontiers (plan §5)
	var DP = load("res://src/sim/Diplomacy.gd")
	var sd0 = StoryScript.new()
	check("history sets the start: Oort friendly-neutral, Vaurak defensive, Pyre aggressive",
		DP.stance(sd0, "oort") == "neutral" and DP.stance(sd0, "vaurak") == "defensive" and DP.stance(sd0, "pyre") == "aggressive")
	sd0.stand("vaurak", -30.0)
	check("firing on them sours it: Vaurak turn aggressive", DP.stance(sd0, "vaurak") == "aggressive")
	sd0.stand("oort", 60.0)
	check("standing 60+: allied, with better prices", DP.stance(sd0, "oort") == "allied" and DP.price_factor(sd0, "oort") < 1.0)
	var gx = GalaxyScript.new()
	sd0.colonies.append(load("res://src/sim/Colonies.gd").found(gx.body("mars"), "dome", 0.0, "sol"))
	sd0.day = 2000.0
	check("Sol's colonies worry the defensive Sylvari more than the Oort", DP.worry(sd0, "sylvari") > DP.worry(sd0, "oort") * 5.0, "%f %f" % [DP.worry(sd0, "sylvari"), DP.worry(sd0, "oort")])
	check("the working shows at every tier", DP.explain(sd0, "sylvari", "core").contains("worry") and DP.explain(sd0, "sylvari", "stretch").contains("−") and DP.explain(sd0, "sylvari", "support").contains("worried"))
	sd0.artefacts.append("sylvari_seed")
	var sylv0: float = float(sd0.standing.get("sylvari", 0.0))
	check("return a race its own relic: +30, once", DP.give_gift(sd0, "sylvari") == "sylvari_seed" and float(sd0.standing["sylvari"]) - sylv0 == 30.0 and DP.give_gift(sd0, "sylvari") == "")
	check("each race has a past and an aim", DP.HISTORY["aethel"]["past"].contains("Federation") and DP.HISTORY["vaurak"]["agenda"].contains("Kindling"))
	var chd := ChartScript.new()
	var kf: Array = DP.charted(sd0, chd, "vaurak")
	check("the Vaurak have frontier wormholes to chart", int(kf[1]) >= 1 and int(kf[0]) == 0, str(kf))
	check("no charts from a race that is not allied", DP.share_charts(sd0, chd, "vaurak").is_empty())
	sd0.stand("vaurak", 200.0)
	var shared: Array = DP.share_charts(sd0, chd, "vaurak")
	var kf2: Array = DP.charted(sd0, chd, "vaurak")
	check("allies share their charts: every Vaurak frontier gate marked, once", shared.size() == int(kf[1]) and int(kf2[0]) == int(kf2[1]) and DP.share_charts(sd0, chd, "vaurak").is_empty(), "%s %s" % [str(shared), str(kf2)])
	# ship classes and danger zones (plan §4)
	var chz := ChartScript.new()
	check("danger rises with distance from Sol: Sol 1, Spur 2, Sagittarius 3, Scutum 4, Core 5",
		chz.region_danger("sol") == 1 and chz.region_danger("spur") == 2 and chz.region_danger("sagittarius") == 3 and chz.region_danger("scutum") == 4 and chz.region_danger("core") == 5)
	var near_sol := {"scout": 0, "trader": 0, "frigate": 0, "battleship": 0}
	var far_out := {"scout": 0, "trader": 0, "frigate": 0, "battleship": 0}
	for k in 200:
		near_sol[ChartScript.pick_class(1, (k + 0.5) / 200.0)] += 1
		far_out[ChartScript.pick_class(5, (k + 0.5) / 200.0)] += 1
	check("around Sol: only scouts and traders", near_sol["frigate"] == 0 and near_sol["battleship"] == 0 and near_sol["trader"] > 60)
	check("at the Core: mostly frigates and battleships, no traders", far_out["battleship"] >= 90 and far_out["trader"] == 0)
	check("a frontier wormhole is often guarded by a battleship", ChartScript.pick_class(2, 0.1, true) == "battleship")
	check("classes map onto the contacts", ChartScript.class_of("krellid_early") == "scout" and ChartScript.class_of("vaurak_late") == "battleship" and ChartScript.class_of("oort_trader") == "trader")
	var cids := {}
	for cc0 in JSON.parse_string(FileAccess.get_file_as_string("res://src/data/contacts.json")):
		cids[String(cc0["id"])] = cc0
	var every := true
	for race in ["terran", "krellid", "sylvari", "vaurak", "aethel", "oort"]:
		for suffix in ["_early", "_middle", "_late", "_trader"]:
			if not cids.has(race + suffix):
				every = false
	check("every race has scout, frigate, battleship and trader ships", every)
	check("traders are unarmed civilians", String(cids["oort_trader"]["weapon"]["kind"]) == "none" and bool(cids["oort_trader"].get("civilian", false)))
	var rr := RandomNumberGenerator.new()
	rr.seed = 7
	var bad := ""
	for k in 400:
		var star_id: String = ["tau_ceti", "vessa", "kessi", "verdant", "clanhold", "coreward"][k % 6]
		var who: String = chz.encounter_for(star_id, rr, 200.0)
		if who != "" and not cids.has(who):
			bad = who
	check("every meeting picks a ship that exists", bad == "", bad)
	# collisions (plan §1): a 2-D elastic collision
	var CO = load("res://src/sim/Collide.gd")
	var cr: Dictionary = CO.elastic(80.0, Vector2(30, 0), 180.0, Vector2(-10, 0), Vector2.RIGHT)
	var p0 := 80.0 * 30.0 + 180.0 * -10.0
	var p1: float = 80.0 * Vector2(cr["v1"]).x + 180.0 * Vector2(cr["v2"]).x
	check("crash: momentum is conserved", absf(p0 - p1) < 1e-3, "%f %f" % [p0, p1])
	var ke0 := 0.5 * 80.0 * 900.0 + 0.5 * 180.0 * 100.0
	var ke1: float = 0.5 * 80.0 * Vector2(cr["v1"]).length_squared() + 0.5 * 180.0 * Vector2(cr["v2"]).length_squared()
	check("crash: kinetic energy is conserved (elastic)", absf(ke0 - ke1) < 0.05)
	check("crash: damage E = ½ μ v², μ = m1 m2 ÷ (m1 + m2)", absf(float(cr["e_mj"]) - 0.5 * (80.0 * 180.0 / 260.0) * 1600.0 / 1000.0) < 1e-6)
	check("crash: the lighter ship is thrown further", absf(Vector2(cr["v1"]).x - 30.0) > absf(Vector2(cr["v2"]).x + 10.0))
	var cr7: Dictionary = CO.elastic(80.0, Vector2(30, 5), 180.0, Vector2(-10, 0), Vector2.RIGHT, 0.7)
	var vrel_after: float = (Vector2(cr7["v1"]) - Vector2(cr7["v2"])).dot(Vector2.RIGHT)
	check("crash: with restitution 0.7 they bounce apart at 0.7 of the closing speed", absf(vrel_after + 0.7 * 40.0) < 1e-3, str(vrel_after))
	check("crash: the sideways speed is kept, so they slide past each other", is_equal_approx(Vector2(cr7["v1"]).y, 5.0))
	check("crash: ships moving apart do not collide", float(CO.elastic(80.0, Vector2(-5, 0), 180.0, Vector2(5, 0), Vector2.RIGHT)["e_mj"]) == 0.0)
	var sk: Dictionary = CO.soak(60.0, 10.0)
	check("crash: shields soak first but are mostly wiped out", is_equal_approx(float(sk["soak"]), 10.0) and float(sk["shield_left"]) <= 18.0 + 1e-6 and float(sk["hull_mj"]) == 0.0)
	check("point-blank shots mostly miss; 100 m is fine", CO.point_blank_k(30.0) < 0.5 and CO.point_blank_k(100.0) == 1.0)
	# the peaceful road: artefacts carry the designs (owner, 19 Dec)
	var pz0 := ShipScript.new()
	pz0.credits = 1e7
	pz0.gain("combat", 150.0)                     # e.g. practice fights, which stop at tier 2
	pz0.test_artefacts = ["vaurak_blade"]
	check("an artefact adds its designs: +100 XP to its track", is_equal_approx(pz0.tier_xp("combat"), 250.0) and pz0.track_tier("combat") == 2)
	check("one artefact is not a licence", not pz0.has_licence("combat") and pz0.lock_reason("laser_4").contains("artefacts"))
	pz0.test_artefacts = ["vaurak_blade", "pyre_shard", "forebear_core"]
	check("three combat artefacts and practice: Ace and the licence without a real fight", pz0.track_tier("combat") == 3 and pz0.has_licence("combat") and pz0.lock_reason("laser_5") == "" and pz0.lock_reason("deflector_4") == "")
	check("artefacts open only their own track", pz0.track_tier("craft") == 1 and not pz0.has_licence("science"))
	check("high-tier crew weapons open too", pz0.gear_lock_reason("rifle_t6") == "")
	# taken prisoner: the Federation skiff (owner, 19 Dec)
	var pz := ShipScript.new()
	pz.credits = 1e7
	pz.install("laser_3"); pz.install("thruster_3")
	pz.cargo = [{"id": "platinum", "tonnes": 5.0, "purity": 0.9}]
	var pz_mods: Array = pz.modules.duplicate()
	var cap0: float = pz.fuel_cap_t()
	pz.credits = 0.0
	pz.take_prisoner()
	check("prisoner: you fly the skiff, fittings and cargo gone", pz.hull_id == "skiff" and pz.modules.is_empty() and pz.cargo.is_empty())
	check("the skiff has a smaller tank and hold", pz.fuel_cap_t() < cap0 * 0.5 and pz.cargo_cap_t() < 10.0 and pz.fuel_t <= pz.fuel_cap_t())
	check("the skiff is lighter, so it is nimble (a = F ÷ m)", pz.total_mass_t() < 40.0)
	var hz: Dictionary = pz.combat_handling()
	check("the skiff's small thrusters keep it sane: push under 130 m/s², turn under 500 °/s", hz["acc"] < 130.0 and hz["turn"] < 500.0, "%.0f m/s² %.0f °/s" % [hz["acc"], hz["turn"]])
	var ransom: float = pz.impound["ransom"]
	check("ransom = ⅓ hull price + ½ fittings, at least 2,500 MU", ransom >= 2500.0)
	check("no ransom money, no ship back", not pz.buy_back() and pz.hull_id == "skiff")
	check("a scout is not free from a skiff", not pz.buy_hull("scout"))
	pz.credits = ransom
	check("pay the ransom: the old ship and all its fittings come back", pz.buy_back() and pz.hull_id == "scout" and pz.modules == pz_mods and pz.impound.is_empty() and pz.credits == 0.0)
	var pz2 := ShipScript.new()
	pz2.take_prisoner()
	pz2.credits = pz2.NEW_SCOUT_PRICE
	check("or buy a bare scout instead", pz2.buy_hull("scout") and pz2.hull_id == "scout" and pz2.credits == 0.0)
	var pz3 := ShipScript.new()
	pz3.take_prisoner()
	var d3: Dictionary = pz3.to_dict()
	var pz4 := ShipScript.new()
	pz4.from_dict(d3)
	check("the skiff and the impounded ship are saved", pz4.hull_id == "skiff" and not pz4.impound.is_empty())
	var old_save := ShipScript.new()
	old_save.from_dict({"credits": 10.0})
	check("old saves load with nothing impounded", old_save.impound.is_empty())
	# two weapon hardpoints (owner, 18 Dec)
	var w1 := ShipScript.new()
	w1.unlock_all()   # tiers and licences have their own tests
	w1.credits = 1e7
	check("a new ship has two empty hardpoints", w1.hardpoints() == ["", ""])
	w1.install("laser_2")
	w1.install("missile_2")
	check("laser then launcher fill hardpoints 1 and 2", w1.hardpoints() == ["laser_2", "missile_2"])
	w1.install("laser_3")
	check("a better laser replaces the laser, not the launcher", w1.hardpoints() == ["laser_3", "missile_2"])
	w1.install_weapon("laser_3", 1)
	check("two lasers at once", w1.hardpoints() == ["laser_3", "laser_3"] and w1.launchers() == 0 and w1.laser_mw() > w1.slot_laser_mw(0))
	w1.install_weapon("missile_3", 0)
	w1.swap_hardpoints()
	check("swap the two hardpoints", w1.hardpoints() == ["laser_3", "missile_3"])
	var w2 := ShipScript.new()
	w2.unlock_all()   # tiers and licences have their own tests
	w2.credits = 1e7
	w2.install_weapon("missile_2", 0)
	var one: int = w2.missile_load()
	w2.install_weapon("missile_2", 1)
	check("two launchers carry twice the missiles", w2.missile_load() == 2 * one)
	var w3 := ShipScript.new()
	w3.unlock_all()   # tiers and licences have their own tests
	w3.from_dict({"modules": ["deflector_2", "laser_2", "armour_2", "missile_2"]})
	check("an old save's laser and launcher become hardpoints 1 and 2", w3.hardpoints() == ["laser_2", "missile_2"])
	# fight animation (18 Dec): race timing, a seamless run loop, a stable body spring, combos
	var FA = load("res://src/render/FightAnim.gd")
	var hu = FA.new("human")
	var va = FA.new("vaurak")
	var kr = FA.new("krellid")
	hu.play("roundhouse")
	va.play("roundhouse")
	kr.play("roundhouse")
	check("vaurak wind-ups are longer than human", float(va.evs[0][0]) > float(hu.evs[0][0]))
	check("krellid wind-ups are shorter than human", float(kr.evs[0][0]) < float(hu.evs[0][0]))
	var r0: Array = FA.run_leg(0.0)
	var r1: Array = FA.run_leg(0.9999)
	check("run cycle loops seamlessly", near(float(r0[0]), float(r1[0]), 0.5) and near(float(r0[1]), float(r1[1]), 0.5))
	check("swing knee folds past 100°", float(FA.run_leg(0.55)[1]) > 100.0)
	check("a jab snaps the head, a knee folds the body", FA.react_for("jab", 1, false) == "hit_head" and FA.react_for("knee", 2, false) == "hit_fold")
	check("a sweep takes the legs; a finisher knocks down", FA.react_for("sweep", 2, false) == "knockdown" and FA.react_for("uppercut", 3, false) == "knockdown")
	check("a blade reaches further than bare hands", float(GearT.stats({"hand": "blade_t3"}, "human")["reach"]) > float(GearT.stats({"hand": "none"}, "human")["reach"]))
	check("the owner's mix: the jab is motion capture, the roundhouse hand-made", FA._clips()["jab"].get("mocap", false) and not FA._clips()["roundhouse"].get("mocap", false))
	var pa = FA.new("human")
	pa.play("parry", "block")
	check("parry is a short one-shot that sends a spark", pa.busy() and float(pa.evs[0][0]) == 0.0)
	var sp = FA.new("krellid")
	sp.play("flurry")
	sp.step(0.9)                      # one long frame (loading)
	var finite := true
	for k in sp.pose:
		if is_nan(float(sp.pose[k])) or absf(float(sp.pose[k])) > 1000.0:
			finite = false
	check("body spring survives a long frame", finite)
	var chn = FA.new("human")
	chn.play_chain(["jab", "cross", "hook"])
	var seen := {}
	for k in 120:
		chn.step(1.0 / 60.0)
		seen[chn.clip] = true
	check("combo chains jab → cross → hook", seen.has("cross") and seen.has("hook"))
	var hits := 0
	var hb = FA.new("human")
	hb.play("flurry")
	for k in 90:
		for ev in hb.step(1.0 / 60.0):
			if ev == "hit":
				hits += 1
	check("krellid flurry lands four blows", hits == 4)


## HD-2D crew sprites: the facing row follows the camera, sheets load, Gemini grids are cut right
func _pixel_crew() -> void:
	var PC = load("res://src/render/PixelCrew.gd")
	var cam := Basis()                     # camera looking down -z
	check("facing the camera picks row 0 (front)", PC.dir_row(Vector3(0, 0, 1), cam) == 0)
	check("facing screen right picks row 2", PC.dir_row(Vector3(1, 0, 0), cam) == 2)
	check("facing away picks row 4 (back)", PC.dir_row(Vector3(0, 0, -1), cam) == 4)
	var turned := Basis(Vector3.UP, PI / 2.0)  # the camera turned 90°: the same heading shows another side
	check("turning the camera turns the figure", PC.dir_row(Vector3(1, 0, 0), turned) == 0)
	var all_ok := true
	for race in ["human", "krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]:
		var d: Dictionary = PC.sheet_for({"race": race, "sex": "f", "team": 0, "role": "Science"})
		var tx: Texture2D = d["tex"]
		if tx == null or (bool(d["indexed"]) and tx.get_width() != PC.CELL.x * PC.COLS):
			all_ok = false
	check("a sprite sheet for every race", all_ok)
	# a Gemini-style sheet: magenta background, 12 x 8 grid of 100 x 120 cells, one block per cell
	var src := Image.create(1200, 960, false, Image.FORMAT_RGBA8)
	src.fill(Color(1, 0, 1))
	for r in 8:
		for c in 12:
			src.fill_rect(Rect2i(c * 100 + 40, r * 120 + 30, 20, 70), Color(0.2, 0.4, 0.8))
	var out: Image = PC.cut_sheet(src, 12, 8)
	var cw: int = PC.GEM_CELL.x
	var ch: int = PC.GEM_CELL.y
	var centre := out.get_pixel(5 * cw + cw / 2, 3 * ch + ch / 2)
	var corner := out.get_pixel(5 * cw + 2, 3 * ch + 2)
	# a frame drawn facing right in every row: the left rows get it mirrored
	var one := Image.create(cw * 12, ch * 8, false, Image.FORMAT_RGBA8)
	one.fill_rect(Rect2i(2 * cw + 60, 2 * ch + 20, 10, 60), Color(1, 0, 0))     # right row, column 2: a mark on the right
	PC.fix_right_only(one, [2])
	check("right-only frames mirrored for the left rows", one.get_pixel(2 * cw + cw - 1 - 65, 6 * ch + 50).a > 0.5 and one.get_pixel(2 * cw + 65, 6 * ch + 50).a < 0.5)
	# race attacks: a Krellid flurry is three quick blows, a Vaurak blow is one slow heavy one
	var PS = load("res://src/render/PixelSprite3D.gd")
	var kr = PS.new()
	kr.race = "krellid"
	var va = PS.new()
	va.race = "vaurak"
	var kp: Dictionary = kr.melee_plan()
	var vpl: Dictionary = va.melee_plan()
	check("Krellid four-arm flurry: three quick strikes", int(kp["n"]) == 3 and float(kp["gap"]) < 0.2)
	check("Vaurak heavy blow: one strike, longer wind-up, bigger push", int(vpl["n"]) == 1 and float(vpl["wind"]) > float(kp["wind"]) and float(vpl["power"]) > float(kp["power"]) * 3.0)
	kr.free()
	va.free()
	check("Gemini sheet: cut into the 12 x 8 grid, background keyed out", out.get_width() == cw * 12 and out.get_height() == ch * 8 and centre.a > 0.5 and corner.a < 0.5)

func _ecology() -> void:
	# food webs, Kleiber's law and body shapes (src/sim/Ecology.gd)
	var E = load("res://src/sim/Ecology.gd")
	var area := 512.0 * 512.0
	check("10% rule: each level holds a tenth of the one below", absf(E.level_kj("grassland", area, 2) / E.level_kj("grassland", area, 1) - 0.1) < 1e-6)
	check("top predators get 0.1% of the plants' energy", absf(E.level_kj("forest", area, 4) / E.level_kj("forest", area, 1) - 0.001) < 1e-6)
	check("rainforest grows more than tundra", E.npp("rainforest") > 10.0 * E.npp("tundra"))
	check("Kleiber: 16× the mass needs 8× the food", absf(E.need_kj(160.0) / E.need_kj(10.0) - 8.0) < 0.01)
	check("fewer predators than plant-eaters of the same size", E.carrying("grassland", area, 3, 100.0) < E.carrying("grassland", area, 2, 100.0) * 0.11)
	check("square-cube: high g makes animals smaller", E.size_factor(2.0, 15.0) < E.size_factor(1.0, 15.0))
	check("square-cube: legs thicker in high g", absf(E.leg_factor(4.0) - 2.0) < 1e-6)
	check("Bergmann: bigger in the cold", E.size_factor(1.0, -20.0) > E.size_factor(1.0, 30.0))
	check("Allen: shorter limbs in the cold", E.limb_factor(-20.0) < E.limb_factor(30.0))
	var L: Array = E.pyramid("savanna", area)
	check("pyramid has four levels, shrinking", L.size() == 4 and float(L[3]["kj"]) < float(L[0]["kj"]))
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/data/life.json"))
	var ok := true
	for f in d["fauna"]:
		if not (f.has("mass_kg") and f.has("biomes") and f.has("landforms") and int(f["trophic"]) >= 1 and int(f["trophic"]) <= 4):
			ok = false
	check("every creature has a mass, biomes, landforms and a food level 1-4", ok)
	# temperaments in Earth-like shares: mostly timid, few dangerous (addendum, 19 Dec)
	var cnt := {"timid": 0, "indifferent": 0, "defensive": 0, "predatory": 0}
	var all_have := true
	for f in d["fauna"]:
		var tm := String(f.get("temperament", ""))
		if not cnt.has(tm) or not f.has("warn") or not f.has("flight_m"):
			all_have = false
		else:
			cnt[tm] += 1
	var n := float(d["fauna"].size())
	check("every creature has a temperament, a warning sign and a flight distance", all_have)
	check("about 60% timid (at least half)", cnt["timid"] / n >= 0.5, str(cnt))
	check("defensive about 12% (5-20%)", cnt["defensive"] / n >= 0.05 and cnt["defensive"] / n <= 0.2, str(cnt))
	check("predatory rare (under 10%)", cnt["predatory"] / n < 0.1, str(cnt))
	var hyp := 0
	for f in d["fauna"]:
		if f.get("hypothetical", false):
			hyp += 1
	check("at least ten hypothetical-science creatures, flagged", hyp >= 10, str(hyp))

func _terrain() -> void:
	# landforms, biomes and water flow (src/sim/Terrain.gd), without the GameState autoload
	var T = load("res://src/sim/Terrain.gd")
	var G = GalaxyScript.new()
	T.galaxy = G
	var sites := {}     # "body|cls" -> first site found
	for id in ["mars", "io", "moon", "tau_ceti_2", "procyon_1", "titan", "alpha_cen_0", "europa"]:
		var bd: Dictionary = G.body(id)
		for k in 260:
			var sp := Vector2(fposmod(k * 0.618034, 1.0), 0.04 + 0.92 * fposmod(k * 0.7548777, 1.0))
			var c: String = T.classify(bd, sp)["cls"]
			if not sites.has(id + "|" + c):
				sites[id + "|" + c] = sp
	check("Mars has dunes, canyons and ice caps", sites.has("mars|dunes") and sites.has("mars|canyon") and sites.has("mars|glacier"), str(sites.keys()))
	check("Io has volcanoes", sites.has("io|volcano"))
	check("the Moon has no dunes, glaciers or volcanoes", not (sites.has("moon|dunes") or sites.has("moon|glacier") or sites.has("moon|volcano")))
	check("an Earth-like world has deltas", sites.has("tau_ceti_2|delta") or sites.has("procyon_1|delta"))
	check("Europa (no air) has no dunes", not sites.has("europa|dunes"))
	var mars: Dictionary = G.body("mars")
	if sites.has("mars|glacier"):
		var gs: Vector2 = sites["mars|glacier"]
		check("Mars ice caps lie at the poles", gs.y < 0.15 or gs.y > 0.85, str(gs))
		check("glaciers are below -12 °C", float(T.classify(mars, gs)["temp_c"]) < -12.0)
	if sites.has("alpha_cen_0|plateau"):
		var ac: Dictionary = G.body("alpha_cen_0")
		var pi: Dictionary = T.classify(ac, sites["alpha_cen_0|plateau"])
		check("a plateau is high ground", float(pi["h"]) > T.q(ac, 0.72))
	check("dunes give less grip", float(T.classify(mars, sites.get("mars|dunes", Vector2(0.5, 0.5)))["grip"]) < 1.0)
	# the ground shapes
	for key in [["mars|canyon", "walls"], ["io|volcano", "cone"], ["mars|dunes", "ridges"], ["alpha_cen_0|plateau", "cliff"]]:
		if not sites.has(key[0]):
			continue
		var bd: Dictionary = G.body(String(key[0]).get_slice("|", 0))
		var g: Dictionary = T.local_grid(bd, sites[key[0]])
		var hs: PackedFloat32Array = g["h"]
		var hmax := -1e9
		var hmin := 1e9
		for v in hs:
			hmax = maxf(hmax, v)
			hmin = minf(hmin, v)
		var pad := float(g["pad"])
		match key[1]:
			"walls": check("canyon walls stand 30 m above the floor", hmax - pad > 30.0, "%.1f" % (hmax - pad))
			"cone": check("a volcano cone rises 30 m above the pad", hmax - pad > 30.0, "%.1f" % (hmax - pad))
			"ridges": check("dune ridges are at least 6 m high", hmax - hmin > 6.0, "%.1f" % (hmax - hmin))
			"cliff": check("a plateau ends in a 30 m cliff", pad - hmin > 30.0, "%.1f" % (pad - hmin))
	# biomes: the Whittaker table
	check("hot and wet: tropical rainforest", T.biome_id(26.0, 0.9) == "rainforest")
	check("hot and dry: hot desert", T.biome_id(26.0, 0.1) == "hot_desert")
	check("mild and fairly wet: temperate forest", T.biome_id(10.0, 0.65) == "forest")
	check("cold: tundra", T.biome_id(-6.0, 0.6) == "tundra")
	check("a warm delta is wetland", T.biome_id(12.0, 0.5, "delta") == "wetland")
	check("rain belts: wet at the equator, dry near 30°", absf(T.rain_belt(0.0) - 1.0) < 1e-4 and T.rain_belt(30.0) < 1e-4)
	check("plants on an Earth-like world, none on Mars", T.has_biomes(G.body("tau_ceti_2")) and not T.has_biomes(mars))
	check("air cools with height (lapse rate)", T.site_temp_c(G.body("tau_ceti_2"), Vector2(0.5, 0.5), 0.9) < T.site_temp_c(G.body("tau_ceti_2"), Vector2(0.5, 0.5), 0.55))
	# where does the water go: a steep slope that flattens, ending in a hollow
	var w := 40
	var hm := PackedFloat32Array()
	hm.resize(w * 3)
	for x in w:
		var hv := 1.0 - x * 0.04 if x < 15 else 0.4 - (x - 15) * 0.004
		if x == w - 1:
			hv = 1.1                       # a rim higher than the start (maps wrap east–west)
		for y in 3:
			hm[y * w + x] = hv
	var fp: Dictionary = T.flow_path(hm, w, 3, Vector2i(0, 1), -1.0)
	check("water runs downhill to a hollow", String(fp["end"]) == "basin", str(fp["end"]))
	var pl := int(fp["placer"])
	check("heavy grains drop where the slope flattens", pl >= 13 and pl <= 17, str(pl))
	_ground_textures(T, G, sites)
	T.galaxy = null

func _ground_textures(T, G, sites: Dictionary) -> void:
	# the painted ground textures (assets/surface/biome) and where Terrain lays them
	for id in ["beach", "scree", "volcanic", "salt_flat", "seabed"] + T.WATER_TEX + T.BIOME_TEX.values():
		var tx = load(T.texture_path(id))
		check("ground texture %s loads" % id, tx is Texture2D and tx.get_width() >= 256, T.texture_path(id))
	for bid in T.BIOMES:
		check("biome %s has its own ground texture" % bid, T.biome_texture(bid) == bid)
	check("an unknown biome keeps the world's own painting", T.biome_texture("vent") == "")
	# plants: the sprite kind follows the biome, sized in metres from the plant type
	var prng := RandomNumberGenerator.new()
	prng.seed = 5
	var conifers := 0
	for k in 400:
		if T.plant_kind("broadleaf", false, prng) == "conifer":
			conifers += 1
	check("temperate forest is mostly broadleaf with some conifers", conifers > 40 and conifers < 160, str(conifers))
	check("plants on a stranger world are alien", T.plant_kind("conifer", true, prng) == "alien")
	check("taiga plants are conifers", T.plant_kind("conifer", false, prng) == "conifer")
	var ok_size := true
	for kind in T.PLANT_M:
		for k in 50:
			var d: float = T.plant_size(kind, prng)
			if d < float(T.PLANT_M[kind][0]) or d > float(T.PLANT_M[kind][1]):
				ok_size = false
	check("plant sizes stay in their ranges (jungle 12-20 m, moss 0.3-1 m)", ok_size)
	var atlas = load("res://assets/life/plants_atlas.png")
	check("plant atlas loads: 8 variants x 10 kinds of 128 px, plus the shadow row", atlas is Texture2D and atlas.get_width() == 1024 and atlas.get_height() == 1408)
	var mx := func(a: PackedFloat32Array) -> float:
		var m := 0.0
		for v in a:
			m = maxf(m, v)
		return m
	if sites.has("io|volcano"):
		var g: Dictionary = T.local_grid(G.body("io"), sites["io|volcano"])
		var L: Dictionary = T.ground_layers(g)["layers"]
		check("a volcano is volcanic rock", mx.call(L["volcanic"]) > 0.95)
		check("lava gets no water textures", mx.call(L["shallow_water"]) == 0.0 and mx.call(L["beach"]) == 0.0)
	if sites.has("mars|canyon"):
		var g: Dictionary = T.local_grid(G.body("mars"), sites["mars|canyon"])
		check("scree on steep canyon walls", mx.call(T.ground_layers(g)["layers"]["scree"]) > 0.5)
	# a coast: seabed under the water, sand just above it, shallow water at the edge only
	var coast := ""
	for k in sites.keys():
		if String(k).ends_with("|shore") and String(T.liquid(G.body(String(k).get_slice("|", 0))).get("kind", "")) == "water":
			coast = k
	check("found a watery coast to test", coast != "")
	if coast != "":
		var g: Dictionary = T.local_grid(G.body(coast.get_slice("|", 0)), sites[coast])
		var gl: Dictionary = T.ground_layers(g)
		var L: Dictionary = gl["layers"]
		var hg: PackedFloat32Array = g["h"]
		var sea := float(g["sea"])
		var ok_bed := true
		var ok_beach := false
		var deep_seen := false
		for k in hg.size():
			if hg[k] < sea and L["seabed"][k] < 1.0:
				ok_bed = false
			if hg[k] > sea and hg[k] < sea + 0.8 and L["beach"][k] > 0.9:
				ok_beach = true
			if hg[k] < sea - 10.0:
				deep_seen = deep_seen or L["shallow_water"][k] < 0.05
		check("seabed lies under all the water", ok_bed)
		check("a sandy beach just above the waterline", ok_beach)
		check("deep water is not shallow", deep_seen or mx.call(L["shallow_water"]) > 0.0)
		check("the coast has water textures", bool(gl["water"]))
	# a river: the river texture on the water, flowing along the valley
	var tg: Dictionary = {}
	var titan: Dictionary = G.body("titan")
	for k in 1500:
		var sp := Vector2(fposmod(k * 0.618034, 1.0), 0.1 + 0.8 * fposmod(k * 0.381966 * 1.7, 1.0))
		if T.classify(titan, sp)["cls"] == "valley":
			tg = T.local_grid(titan, sp)
			break
	check("Titan has a river valley", not tg.is_empty())
	if not tg.is_empty():
		var gl: Dictionary = T.ground_layers(tg)
		check("a valley river uses the river texture", mx.call(gl["layers"]["river"]) == 1.0)
		check("the river flows along the valley", Vector2(gl["flow"]).is_equal_approx(Vector2(tg["dir"]).normalized()))
	# a lake with no way out dries to a ring of salt
	var lk := {"n": 2, "tile": 8.0, "h": PackedFloat32Array([0, 0, 0, 0, -5, 0, 0, 0, 0]), "sea": -1.0, "liquid": {"kind": "water"},
		"info": {"cls": "lake"}, "biome": {}, "world": "desert", "caldera": Vector2(-1, -1), "dir": Vector2.RIGHT}
	var ll: Dictionary = T.ground_layers(lk, "sulfate_salts")["layers"]
	check("salt crust rings a lake with no outlet", ll["salt_flat"][0] > 0.5 and ll["beach"][0] == 0.0, str(ll["salt_flat"]))
	check("seabed under the lake", ll["seabed"][4] == 1.0)
	lk["biome"] = {"id": "wetland"}
	var lw: Dictionary = T.ground_layers(lk)
	check("a wetland site shows the wetland texture", String(lw["biome_tex"]) == "wetland" and lw["layers"]["biome"][0] > 0.3)

func _fauna_art() -> void:
	# painted creatures: every species with a cell has its picture; the rest keep a drawing
	# (reads life.json directly: SurfaceLife needs the GameState autoload)
	var fauna: Array = JSON.parse_string(FileAccess.get_file_as_string("res://src/data/life.json"))["fauna"]
	var painted := 0
	var cells := {}
	for f in fauna:
		var cell := int(f["cell"])
		cells[String(f["id"])] = cell
		if cell >= 0:
			check("%s has its painting (fauna_%d)" % [f["id"], cell], load("res://assets/life/fauna_%d.png" % cell) is Texture2D)
			painted += 1
		else:
			check("%s keeps its drawing" % f["id"], String(f.get("draw", "")) != "")
	var wanted := 0
	for f in fauna:
		if String(f.get("art", "")) == "wanted":
			wanted += 1
			check("%s waits for its painting and is drawn meanwhile" % f["id"], int(f["cell"]) < 0 and String(f.get("draw", "")) != "")
	check("every creature is painted (but %d waiting for art)" % wanted, painted == fauna.size() - wanted, "%d of %d" % [painted, fauna.size()])
	# Sol: only predicted life, on the worlds real science names
	var sol := {}
	for f in fauna:
		for w in f.get("sol", []):
			sol[w] = sol.get(w, []) + [String(f["id"])]
	check("Europa and Enceladus: predicted vent life", sol.get("europa", []).size() >= 2 and sol.get("enceladus", []).size() >= 2, str(sol))
	check("Mars: a predicted brine mat; Titan: methane life; Venus: cloud life", "brinemat" in sol.get("mars", []) and "methanecrawler" in sol.get("titan", []) and "acidmote" in sol.get("venus", []))
	check("no predicted life on the Moon, Mercury, Callisto or Ganymede's surface", not sol.has("moon") and not sol.has("mercury") and not sol.has("callisto") and not sol.has("ganymede"))
	var hyp_ok := true
	for f in fauna:
		if not (f.get("sol", []) as Array).is_empty() and not f.get("hypothetical", false):
			hyp_ok = false
	check("every Sol species is marked hypothetical", hyp_ok)
	var want := {"canopyglider": 9, "herdrunner": 10, "stiltwader": 11, "burrower": 12, "cliffnester": 13, "ridgestalker": 14,
		"ventcolony": 15, "driftbladder": 16, "sinkseed": 17, "cloudhunter": 18, "acidmote": 19, "methanecrawler": 20,
		"spiregrazer": 21, "pancakecrawler": 22, "kitestrider": 23, "twilightgrazer": 24, "rockeater": 25, "thornback": 26, "lurkpit": 27}
	for id in want:
		check("%s uses fauna_%d" % [id, want[id]], int(cells.get(id, -1)) == int(want[id]))


func _colonies() -> void:
	# colonies (plan §6): suitability, logistic growth, supply and demand, influence, the kit
	var C = load("res://src/sim/Colonies.gd")
	var g = GalaxyScript.new()
	var mars: Dictionary = g.body("mars")
	check("colony: Earth is not a colony site", not C.suitability(g.body("earth"), true)["ok"])
	check("colony: no colony on a gas giant", not C.suitability(g.body("jupiter"), true)["ok"])
	check("colony: must land and survey first", not C.suitability(mars, false)["ok"])
	var su: Dictionary = C.suitability(mars, true)
	check("colony: Mars takes a domed colony with water", su["ok"] and su["kind"] == "dome" and su["water"], str(su))
	var c: Dictionary = C.found(mars, "dome", 10.0, "sol")
	check("colony: starts with 100 settlers", near(C.population(c, 10.0), 100.0, 0.01))
	var p30: float = C.population(c, 40.0)
	check("colony: grows by the logistic rule", p30 > 100.0 and p30 < float(c["k"]), str(p30))
	check("colony: levels off near K", near(C.population(c, 2000.0), float(c["k"]), 1.0))
	check("colony: rule of 70 (2%% a day doubles in 35 days)", near(C.doubling_days(c), 35.0, 0.01))
	var dly: Dictionary = C.daily(c, 40.0)
	check("colony: supply minus demand is net fuel", dly["what"] == "FUEL" and near(dly["net"], dly["made"] - dly["used"], 1e-6))
	check("colony: nothing to collect on day one", near(C.stock(c, 10.0), 0.0, 1e-6))
	check("colony: stock grows with time", C.stock(c, 60.0) > C.stock(c, 30.0))
	check("colony: the store holds 30 days at most", C.stock(c, 3000.0) <= float(C.daily(c, 3000.0)["net"]) * 30.0 + 1e-6)
	check("colony: influence widens as it grows", C.influence_ly(c, 300.0) > C.influence_ly(c, 10.0))
	check("colony: freighter time = distance ÷ speed", near(C.freighter_days(10.0, 2.0), 5.0, 1e-6))
	var s = ShipScript.new()
	s.materials = {"steel": 3.0, "glass": 1.5, "titanium": 0.5, "magnesium": 0.5}
	var kit: Dictionary = {}
	for r in s.craft_data()["build"]:
		if r["id"] == "colony_kit":
			kit = r
	check("colony: the workshop builds a colony kit", not kit.is_empty() and s.build(kit, []) and s.colony_kits == 1)
	var st = StoryScript.new()
	st.colonies.append(c)
	var back = StoryScript.new()
	back.from_dict(st.to_dict())
	check("colony: colonies are saved", back.colonies.size() == 1 and String(back.colonies[0]["id"]) == "mars")

## ruins: the same world gives the same map, every room can be reached, the fog remembers,
## grid distance and the map's scale
func _ruins() -> void:
	var RG = load("res://src/sim/RuinGen.gd")
	var FogS = load("res://src/sim/Fog.gd")
	var a: Dictionary = RG.generate("tau_ceti_2", 12, "forebear")
	var b: Dictionary = RG.generate("tau_ceti_2", 12, "forebear")
	var c: Dictionary = RG.generate("garden_1", 12, "forebear")
	check("the same world seed gives the same ruin", str(a["rooms"]) == str(b["rooms"]) and str(a["doors"]) == str(b["doors"]))
	check("another world gives another ruin", str(a["rooms"]) != str(c["rooms"]))
	var all_ok := true
	var sizes_ok := true
	for seed in ["a", "b", "c", "d", "e", "f", "g", "h"]:
		for n in [8, 14, 20]:
			var L: Dictionary = RG.generate(seed, n, "federation" if n == 14 else "forebear")
			if L["rooms"].size() < 6:
				sizes_ok = false
			var start: Vector2i = L["console"]["R1"]
			var got: Dictionary = RG.reachable(L, start)
			for rn in L["rooms"]:
				if not got.has(L["console"][rn]):
					all_ok = false
	check("every room of every ruin can be reached from the entrance", all_ok)
	check("ruins have rooms enough to explore", sizes_ok)
	var L2: Dictionary = a
	var fog = FogS.new()
	var s0: Vector2i = L2["console"]["R1"]
	var fresh: int = fog.reveal(L2, [s0])
	check("looking round the entrance reveals tiles", fresh > 4 and fog.state(s0) == 2)
	var far: Vector2i = L2["console"][L2["rooms"].keys()[L2["rooms"].size() - 1]]
	fog.reveal(L2, [far])
	check("tiles once seen stay on the map after the party moves on", fog.state(s0) == 1)
	var d: Dictionary = fog.to_dict()
	var fog2 = FogS.new()
	fog2.from_dict(d)
	check("the explored map saves and loads", fog2.seen.size() == fog.seen.size() and fog2.state(s0) == 1)
	# sight stops at walls: a tile in a far room is not seen from the entrance
	var fog3 = FogS.new()
	fog3.reveal(L2, [s0])
	check("walls block sight (a far room stays unknown)", fog3.state(far) == 0)
	check("grid distance is |dx| + |dy|", RG.manhattan(Vector2i(1, 2), Vector2i(4, 6)) == 7)
	check("straight-line distance is Pythagoras × 2 m per tile", is_equal_approx(RG.straight_m(Vector2i(0, 0), Vector2i(3, 4)), 10.0))
	var walked: Array = RG.path(L2, s0, far)
	check("the walked path is never shorter than the grid distance", walked.size() >= RG.manhattan(s0, far))


## step 6: traps, hazards, puzzles and locks
func _ruin_rules() -> void:
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	var near_ok := true
	var open_ok := true
	var has_lock := true
	var puz_ok := true
	var wrong_ok := true
	var tier_ok := true
	var key_ok := true
	for seed in ["a", "b", "c", "d", "e", "f"]:
		for kind in ["forebear", "federation"]:
			var L: Dictionary = RG.generate(seed, 12, kind)
			RR.dress(L)
			if L["locks"].is_empty():
				has_lock = false
			if not RR.all_reachable_when_open(L):
				open_ok = false
			var got: Dictionary = RG.reachable(L, L["console"]["R1"])
			var kinds_here := {}
			for lk in L["locks"]:
				if not got.has(lk["door"][0]):
					near_ok = false            # the near side of every lock can be reached with all locks shut
				if lk.has("key"):
					var kt: Vector2i = L["keys"][lk["key"]]["tile"]
					if not got.has(kt):
						key_ok = false
				if lk.has("puzzle"):
					var pz: Dictionary = lk["puzzle"]
					if not DPz.INFO.has(pz["kind"]) or kinds_here.has(pz["kind"]):
						puz_ok = false
					kinds_here[pz["kind"]] = true
	check("every ruin has at least one locked door", has_lock)
	check("each lock can be reached before it is opened", near_ok)
	check("each key lies where the party can reach it", key_ok)
	check("with the locks open, every room can be reached", open_ok)
	check("no two puzzle doors in a ruin are the same kind", puz_ok)
	var L2: Dictionary = RG.generate("tau_ceti_2", 12, "forebear")
	RR.dress(L2)
	var L3: Dictionary = RG.generate("tau_ceti_2", 12, "forebear")
	RR.dress(L3)
	check("traps and locks are the same on every visit", str(L2["traps"].keys()) == str(L3["traps"].keys()) and str(L2["locks"]) == str(L3["locks"]))
	# a locked door really blocks the way until it opens
	var lk: Dictionary = L2["locks"][0]
	check("a locked door is not a step until it opens", not (L2["adj"][lk["door"][0]] as Array).has(lk["door"][1]))
	RR.open_lock(L2, lk)
	check("opening it puts the step back", (L2["adj"][lk["door"][0]] as Array).has(lk["door"][1]))
	# traps
	check("the energy field is on 2 s of every 4 s", RR.field_on(0.5) and RR.field_on(1.9) and not RR.field_on(2.5) and RR.field_on(4.2))
	var plate := {"kind": "plate", "spotted": false, "done": false}
	var hit: Dictionary = RR.trigger(plate, 0.0)
	check("a pressure plate stings once and is spent", float(hit.get("dmg", 0.0)) > 0.0 and bool(plate["done"]))
	var field := {"kind": "field", "spotted": true, "done": false}
	check("an energy field only hurts while it is on", RR.trigger(field, 3.0).is_empty() and not RR.trigger(field, 1.0).is_empty())
	# hazards: air left = start − rate × t; dose = rate × t
	check("suit air: 60 s − 2 × 10 s = 40 s", is_equal_approx(RR.air_left(60.0, 10.0), 40.0) and RR.air_left(60.0, 40.0) == 0.0)
	check("radiation dose = 4 mSv/s × 25 s = 100 mSv", is_equal_approx(RR.dose(25.0), 100.0))

## every door puzzle (DoorPuzzles.gd): the same each visit, never solved at the start, always solvable, and the
## hints alone lead home, even after the player has made a mess of it
func _lock_instruments() -> void:
	for kd in DPz.INFO:
		for lv in 3:
			var bad := ""
			for sd in 12:
				var s: Dictionary = DPz.make(kd, lv, sd)
				if str(s) != str(DPz.make(kd, lv, sd)):
					bad += " %d:differs" % sd
				if s.size() < 4 or DPz.solved(s):
					bad += " %d:no puzzle" % sd
					continue
				var rg := RandomNumberGenerator.new()
				rg.seed = sd
				for k in 6:                                   # a few wild moves first
					if not DPz.solved(s):
						DPz.apply(s, _wild(s, rg))
				var n := 0
				while not DPz.solved(s) and n < 90:
					var mv = DPz.next_move(s)
					if mv == null or not DPz.apply(s, mv):
						break
					n += 1
				if not DPz.solved(s):
					bad += " %d:stuck" % sd
			check("door puzzle %s, level %d: fair, and the hints solve it" % [kd, lv], bad == "", bad)
	check("the first door is a step easier, and the tiers differ", DPz.level_for("stretch", 0) == 1 and DPz.level_for("stretch", 1) == 2 and DPz.level_for("support", 2) == 0)

## the hall of light: every ruin's hall can be made, starts unsolved, and its hints solve it from anywhere
func _halls() -> void:
	var LH = load("res://src/sim/LightHall.gd")
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	var RS = load("res://src/render/RuinStone.gd")
	var bad := ""
	var made := 0
	for kd in ["forebear", "federation"]:
		for sd in 14:
			var L: Dictionary = RG.from_space("hall_test_%d" % sd, 12, kd, "", 1)
			if L.is_empty():
				continue
			L["level"] = 1
			L["dist_ly"] = 5.0
			RR.dress(L)
			if L["hall"].is_empty():
				bad += " %s%d:none" % [kd, sd]
				continue
			var room: String = L["hall"]["room"]
			if room == "R1" or room == String(L["find"]["room"]) or L["traps"].keys().any(func(c): return L["walk"].get(c, "") == room):
				bad += " %s%d:room" % [kd, sd]
			if kd == "forebear" and (L["slabs"].size() != 2 or L["slabs"].any(func(x): return L["walk"][x["tile"]] == room or L["walk"].has(x["tile"] + Vector2i(0, -1)))):
				bad += " %s%d:slabs" % [kd, sd]
			var no: Dictionary = RS.busy_tiles(L)
			for lv in 3:
				var h: Dictionary = LH.make(L["tiles"][room], L["walk"], no, lv, int(L["hall"]["seed"]))
				if h.is_empty() or LH.solved(h):
					bad += " %s%d/%d:not made" % [kd, sd, lv]
					continue
				made += 1
				var rg := RandomNumberGenerator.new()
				rg.seed = sd
				for k in 12:                              # muddle it first
					LH.apply(h, ["push", rg.randi() % h["st"].size(), rg.randi() % 4] if rg.randf() < 0.7 else ["turn", rg.randi() % h["st"].size()])
				var n := 0
				while not LH.solved(h) and n < 120:
					var mv: Array = LH.next_move(h)
					if mv.is_empty() or not LH.apply(h, mv):
						break
					n += 1
				if not LH.solved(h):
					bad += " %s%d/%d:stuck" % [kd, sd, lv]
				if h["st"].any(func(x): return no.has(x["at"])):
					bad += " %s%d/%d:in the way" % [kd, sd, lv]
	check("halls of light: made in every ruin, fair, and the hints solve them (%d)" % made, bad == "" and made >= 30, bad)

## the Forebear signs: everything can be worked out, guesses lock in threes, and the save keeps it
func _signs() -> void:
	var S = load("res://src/sim/SignBook.gd")
	var b: Dictionary = S.fresh()
	for k in S.WALLS.size():
		check("the next carved wall is number %d" % k, S.next_wall(b) == k) if k in [0, 5] else null
		S.find_wall(b, k)
	check("with every wall found, every sign can be worked out", range(14).all(func(g): return S.sure(b, g)))
	check("no wall left after the last", S.next_wall(b) == -1)
	check("one and two right guesses lock nothing", S.guess(b, S.SUN, S.SUN).is_empty() and S.guess(b, S.ONE, S.ONE).is_empty())
	check("a wrong third does not either", S.guess(b, S.RED, S.BLUE).is_empty() and b["known"].is_empty())
	check("three right lock in together", S.guess(b, S.RED, S.RED).size() == 3 and b["known"].size() == 3)
	b["tablets"][0] = "part"
	check("a tablet stays unread while a word is missing", S.newly_read(b).is_empty())
	for g in S.WORDS.size():
		S.tell(b, g)
	check("...and reads itself when the last word is known", S.newly_read(b) == [0] and String(b["tablets"][0]) == "full")
	var st = StoryScript.new()
	st.signs = b
	var st2 = StoryScript.new()
	st2.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check("the notebook survives a save", str(st2.signs["known"]) == str(b["known"]) and int(st2.signs["guess"][S.RED]) == S.RED and st2.signs["tablets"][0] == "full" and st2.signs["seen"].size() == b["seen"].size())
	st2.from_dict({"day": 3})
	check("an old save opens with an empty notebook", st2.signs["seen"].is_empty() and st2.signs["tablets"].is_empty())
	var used := {}
	for t in S.TABLETS:
		for l in t["lines"]:
			for g in l:
				used[g] = true
	check("every sign is needed for the tablets", used.size() == 14, str(used.keys()))
	check("fourteen different shapes", range(14).all(func(g): return S.SHAPE.count(S.SHAPE[g]) == 1))

func _wild(s: Dictionary, rg: RandomNumberGenerator):
	match String(s["kind"]):
		"light": return s["mir"].keys()[rg.randi() % s["mir"].size()]
		"grid": return s["mask"].keys()[rg.randi() % s["mask"].size()]
		"wheels": return [rg.randi() % s["at"].size(), 1 if rg.randf() < 0.5 else -1]
		"glyphs": return s["bank"][rg.randi() % s["bank"].size()]
		"glide": return rg.randi() % 4
		"pour": return DPz.POURS[rg.randi() % 6]
	var mv: Array = DPz._crate_moves(s, s["at"])
	return mv[rg.randi() % mv.size()]

func _station_prices() -> void:
	# alien stations: base price × Diplomacy.price_factor (allied 0.85 … aggressive 1.2); selling ÷ the factor
	var P = load("res://src/sim/StationPrices.gd")
	var st = StoryScript.new()
	st.difficulty = "core"
	var f: float = P.factor(st, "oort")
	check("prices: a neutral race charges the base fuel price", near(f, 1.0, 1e-6) and near(P.fuel(st, "oort"), 84.0, 0.5), str(f))
	st.stand("oort", 80.0)
	check("prices: allies charge 0.85 × for fuel", st.allied("oort") and near(P.fuel(st, "oort"), roundf(84.0 * 0.85), 0.5), str(P.fuel(st, "oort")))
	check("prices: allies pay more for cargo (÷ 0.85)", near(P.sell_mult(st, "oort", true), 1.7 / 0.85, 1e-6))
	check("prices: repairs follow the factor", near(P.repair(st, "oort", 1000.0), roundf(1000.0 * 1.5 * 0.85), 0.5))
	st.standing["vaurak"] = -60.0
	check("prices: an aggressive race charges 1.2 ×", near(P.factor(st, "vaurak"), 1.2, 1e-6) and P.sell_mult(st, "vaurak", false) < 0.85)
	check("prices: Earth's own stations have no stance factor", near(P.factor(st, "terran"), 1.0, 1e-6))
	check("prices: the price line shows the reason and the sum", P.note(st, "oort", 84.0, "MU a tonne").begins_with("Allied: ×0.85") and "84 × 0.85 = 71" in P.note(st, "oort", 84.0, "MU a tonne"), P.note(st, "oort", 84.0, "MU a tonne"))
	st.difficulty = "support"
	check("prices: Support says it in words", "better price" in P.note(st, "oort", 84.0, "MU a tonne"))
	st.difficulty = "stretch"
	check("prices: Stretch adds where the stance comes from", "attitude" in P.note(st, "oort", 84.0, "MU a tonne"))

## step 7: one find per ruin, in the deepest room; artefacts not found before come first; archives need the language
func _ruin_finds() -> void:
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	var Ship = load("res://src/sim/ShipState.gd")
	var one_ok := true
	var deep_ok := true
	for seed in ["a", "b", "c", "d"]:
		for kind in ["forebear", "federation"]:
			var L: Dictionary = RG.generate(seed, 12, kind)
			RR.dress(L)
			if not L.has("find") or not L["rooms"].has(L["find"]["room"]):
				one_ok = false
				continue
			# the deepest room: no room is further from the entrance (all locks open)
			for lk in L["locks"]:
				RR.open_lock(L, lk)
			var far: int = RG.path(L, L["console"]["R1"], L["find"]["tile"]).size()
			for rn in L["rooms"]:
				if RG.path(L, L["console"]["R1"], L["console"][rn]).size() > far + 0:
					deep_ok = false
	check("every ruin holds one find", one_ok)
	check("the find is in the room furthest from the entrance", deep_ok)
	var L2: Dictionary = RG.generate("tau_ceti_2", 12, "federation")
	RR.dress(L2)
	var first: String = RR.artefact_for(L2, [])
	var second: String = RR.artefact_for(L2, [first])
	check("an artefact already found is not found twice", first != "" and second != "" and first != second)
	check("Federation ruins hold race artefacts, Forebear ruins Forebear ones", RR.FEDERATION_FINDS.has(first))
	var all_found: Array = RR.FEDERATION_FINDS.duplicate()
	check("with every artefact found, the vault holds salvage", RR.artefact_for(L2, all_found) == "")
	check("Federation ruins have archive terminals", not L2["terminals"].is_empty())
	var e := {"race": "krellid"}
	check("an archive in Krellid is read in full by a Krellid crew member", RR.can_read(e, ["terran", "krellid"], {}))
	check("…or with half their words learned", RR.can_read(e, ["terran"], {"krellid": 0.55}))
	check("…and only in part without", not RR.can_read(e, ["terran"], {"krellid": 0.2}))
	# artefacts feed the experience tracks (the peaceful road)
	var sh = Ship.new()
	sh.test_artefacts = []
	var before: float = sh.tier_xp("science")
	sh.test_artefacts.append("aethel_lens")
	check("a science artefact adds 100 science experience", is_equal_approx(sh.tier_xp("science") - before, 100.0))
	sh.test_artefacts.append("star_disc")
	check("two science artefacts earn the science licence", sh.has_licence("science"))


## step 9: hostiles in about a third of ruins, never at the entrance, a pack guarding the find
func _ruin_foes() -> void:
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	var with_foes := 0
	var n := 0
	var entrance_ok := true
	var guard_ok := true
	var kind_ok := true
	for k in 60:
		var w := "world_%d" % k
		var kind := "forebear" if k % 2 == 0 else "federation"
		var L: Dictionary = RG.generate(w, 10, kind)
		RR.dress(L)
		n += 1
		if L["foes"].is_empty():
			continue
		with_foes += 1
		var guards := 0
		for f in L["foes"]:
			if String(f["room"]) == "R1":
				entrance_ok = false
			if String(f["room"]) == String(L["find"]["room"]):
				guards += 1
			if (kind == "forebear") != (String(f["kind"]) == "guardian"):
				kind_ok = false
		if guards < 2:
			guard_ok = false
	var share := float(with_foes) / float(n)
	check("about a third of ruins have hostiles", share > 0.2 and share < 0.47, "%d of %d" % [with_foes, n])
	check("never in the entrance room", entrance_ok)
	check("a pack of two or more guards the find", guard_ok)
	check("Forebear ruins have guardians, Federation ruins scavengers", kind_ok)
	var a: Dictionary = RG.generate("world_3", 10, "federation")
	RR.dress(a)
	var b: Dictionary = RG.generate("world_3", 10, "federation")
	RR.dress(b)
	check("the same world has the same hostiles every visit", str(a["foes"]) == str(b["foes"]))

## packs grow with distance from Sol: near 1–2, no elite, no Hard-hitting; far up to 4 with an elite
func _ruin_foe_bands() -> void:
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	var near_ok := true
	var far_max := 0
	var far_elite := true
	for k in 80:
		for d in [2.0, 13.0]:
			var L: Dictionary = RG.generate("w%d" % k, 10, "forebear")
			L["dist_ly"] = d
			RR.dress(L)
			if L["foes"].is_empty():
				continue
			if d < 5.0:
				if L["foes"].size() > 2:
					near_ok = false
				for f in L["foes"]:
					if bool(f["elite"]) or String(f["trait"]) == "Hard-hitting":
						near_ok = false
			else:
				far_max = maxi(far_max, L["foes"].size())
				var has_elite := false
				for f in L["foes"]:
					if bool(f["elite"]):
						has_elite = true
				if not has_elite:
					far_elite = false
	check("near Sol: 1–2 foes, no elite, never Hard-hitting", near_ok)
	check("far out: packs of up to 4 and more, led by an elite", far_max >= 4 and far_elite, "max %d" % far_max)
	check("danger bands: under 5 ly, 5–10 ly, over 10 ly", RR.danger_band(2.0) == 0 and RR.danger_band(7.0) == 1 and RR.danger_band(12.0) == 2)

## step 10: tracker and welding maths
func _tracker_weld() -> void:
	var T = load("res://src/sim/Tactics.gd")
	check("time to contact = distance ÷ closing speed (12 m at 3 m/s = 4 s)", is_equal_approx(T.time_to_contact(12.0, 3.0), 4.0))
	check("a contact that is not closing has no time to contact", T.time_to_contact(12.0, -1.0) < 0.0)
	check("tracker pings quicken as contacts close", T.ping_period(2.0) < T.ping_period(20.0))
	check("cut time = strength ÷ rate (60 ÷ 4 = 15 s)", is_equal_approx(T.cut_time(60.0, 4.0), 15.0))

## step 11: sentry cover time and throws
func _sentry_throw() -> void:
	var T = load("res://src/sim/Tactics.gd")
	check("a sentry's cover = rounds ÷ fire rate (60 ÷ 4 = 15 s)", is_equal_approx(T.sentry_seconds(60.0, 4.0), 15.0))
	check("range = v² sin 2θ ÷ g (12 m/s at 45° on Earth ≈ 14.7 m)", absf(T.throw_range(12.0, 45.0, 9.81) - 14.68) < 0.05)
	var th: float = T.throw_angle(10.0, 12.0, 9.81)
	check("the angle found lands the throw where aimed", th > 0.0 and absf(T.throw_range(12.0, th, 9.81) - 10.0) < 0.01)
	check("too far to reach gives no angle", T.throw_angle(30.0, 12.0, 9.81) < 0.0)
	check("on the Moon (g = 1.62) the same throw goes 6 times further", absf(T.max_range(12.0, 1.62) / T.max_range(12.0, 9.81) - 6.06) < 0.05)
	check("the blast is strongest at the centre and nothing beyond its radius", T.blast(0.0) > T.blast(1.0) and T.blast(2.0) == 0.0)

## step 12: high ground, ranks, rarity, deeper levels
func _step12() -> void:
	var T = load("res://src/sim/Tactics.gd")
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	check("from a 1.2 m dais a 6-square gun reaches 7.2 squares", is_equal_approx(T.high_range(6.0, 1.2, 0.0), 7.2) and is_equal_approx(T.high_range(6.0, 0.0, 1.2), 6.0))
	check("ranks by missions survived: 0 Recruit, 2 Trained, 5 Veteran, 9 Elite", T.rank_name(0) == "Recruit" and T.rank_name(2) == "Trained" and T.rank_name(5) == "Veteran" and T.rank_name(12) == "Elite")
	check("missions to the next rank (3 → Veteran at 5: 2 to go)", T.to_next_rank(3) == 2 and T.to_next_rank(9) == 0)
	check("each rank adds 5% damage and 5 health", is_equal_approx(T.rank_bonus(5)["dmg"], 1.1) and is_equal_approx(T.rank_bonus(5)["hp"], 10.0))
	check("a rare cache is worth 3 × 200 = 600 MU", is_equal_approx(RR.cache_value(1), 600.0) and is_equal_approx(RR.cache_value(0), 200.0))
	var L: Dictionary = RG.generate("deep_w", 10, "forebear")
	RR.dress(L)
	check("level 1 has a lift down in the find's room", not L["lift"].is_empty() and String(L["walk"][L["lift"]["tile"]]) == String(L["find"]["room"]))
	var L3: Dictionary = RG.generate("deep_w|L3", 12, "forebear")
	L3["level"] = 3
	RR.dress(L3)
	check("the deepest level has no lift further down", L3["lift"].is_empty())
	var hi := 0
	var ca := 0
	for k in 10:
		var Lk: Dictionary = RG.generate("h%d" % k, 12, "forebear")
		RR.dress(Lk)
		hi += Lk["high"].size()
		ca += Lk["caches"].size()
	check("ruins have daises and loot caches", hi > 0 and ca > 0)

func _squad() -> void:
	# the X-COM squad: 5 officers + fighters, bunks, wounds and the medbay, deaths and the memorial, wages, recruits
	var s = ShipScript.new()
	check("squad: a new crew is 5 officers and 3 fighters", s.crew.size() == 8 and s.officer("Medicine") >= 0 and String(s.crew[7]["role"]) == "Fighter")
	check("squad: the scout has 8 bunks, the Vanguard 14", s.bunks() == 8 and int(s.BUNKS["vanguard"]) == 14 and int(s.BUNKS["skiff"]) == 10)
	check("squad: everyone starts fit to deploy", s.deployable().size() == 8)
	# making room (audit P6): with the bunks full on day 0, a recruit can still be hired by letting a fighter go
	var sw = ShipScript.new()
	sw.credits = 5000.0
	sw.refresh_pool(0.0, {}, [])
	check("recruits: on day 0 the bunks are full (no plain hire)", sw.hire_block(0) != "" and sw.crew.size() >= sw.bunks())
	var wf0: int = sw.weakest_fighter()
	var leaving: String = String(sw.crew[wf0]["name"]) if wf0 >= 0 else ""
	var mu0: float = sw.credits
	var fee0: float = float(sw.pool[0]["fee"]) if sw.pool.size() > 0 else 0.0
	var pay0: float = sw.payoff(wf0) if wf0 >= 0 else 0.0
	var got: Dictionary = sw.hire_swap(0, 0.0)
	check("recruits: a swap lets the weakest fighter go (a week's pay) and hires into the bunk", not got.is_empty() and sw.crew.size() == sw.bunks() and is_equal_approx(mu0 - sw.credits, fee0 + pay0) and sw.crew.filter(func(c): return c["name"] == leaving).is_empty(), "%s %f" % [leaving, mu0 - sw.credits])
	check("recruits: officers are never let go in a swap", sw.officer("Medicine") >= 0 and sw.officer("Science") >= 0)
	# faces agree with the sex on the card (audit P4): default crew, recruits, and old saves repaired
	var faces_ok := true
	for cm in s.crew:
		var fp := int(cm.get("portrait", 0))
		if not cm.has("sex") or fp < 100 or ShipScript.SEXES[(fp / 10) % 10 % 3] != String(cm["sex"]):
			faces_ok = false
			print("  face/sex mismatch: ", cm["name"], " ", cm.get("sex", "?"), " ", fp)
	check("faces: every starting crew member's face matches their sex", faces_ok)
	check("faces: Juno is shown female and Ezra male, with faces to match", String(s.crew[3]["sex"]) == "f" and ShipScript.face_for("terran", "f", 0) == int(s.crew[3]["portrait"]) and String(s.crew[4]["sex"]) == "m")
	s.refresh_pool(0.0, {}, [])
	var pool_ok := true
	for pm in s.pool:
		var pp := int(pm.get("portrait", 0))
		if pp < 100 or ShipScript.SEXES[(pp / 10) % 10 % 3] != String(pm.get("sex", "")):
			pool_ok = false
	check("faces: recruits' faces match their sex", pool_ok, str(s.pool.size()))
	var old_save := {"name": "Old Juno", "race": "terran", "portrait": 3}
	ShipScript.fix_face(old_save)
	check("faces: an old save's portrait 3 (a man's face) becomes a male card with a male face", String(old_save["sex"]) == "m" and int(old_save["portrait"]) >= 100 and ShipScript.SEXES[(int(old_save["portrait"]) / 10) % 10 % 3] == "m")
	var old2 := {"name": "Old Ezra", "race": "terran", "portrait": 0, "sex": "m"}
	ShipScript.fix_face(old2)
	check("faces: a male card on an old female portrait gets a male face", ShipScript.SEXES[(int(old2["portrait"]) / 10) % 10 % 3] == "m")
	var old := {"name": "Old Hand", "race": "terran", "role": "Science", "level": 2, "xp": 0.0}
	s._ensure_skills(old)
	check("squad: old saves get the new fields", old["state"] == "ok" and float(old["hp"]) == 100.0 and old["skills"].has("Combat"))
	var hr: float = s.heal_rate("core")
	s.wound(5, 40.0, "core")
	check("squad: recover days = HP missing ÷ heal rate", near(float(s.crew[5]["recover_days"]), snappedf(60.0 / hr, 0.1), 0.01) and s.deployable().size() == 7, str(s.crew[5]["recover_days"]))
	check("squad: Stretch heals slower", s.heal_rate("stretch") < hr)
	# the MEDBAY ship upgrade (Yard): heal rate ×1.5, so the same wound takes 1 ÷ 1.5 of the days
	var mb = ShipScript.new()
	check("medbay: sold at the Yard as a class 2 module", mb.module_table.has("medbay") and int(mb.module_table["medbay"]["class"]) == 2 and mb.lock_reason("medbay") == "")
	mb.credits = 10000.0
	check("medbay: can be fitted", mb.install("medbay") and "medbay" in mb.modules)
	check("medbay: heal rate ×1.5", near(mb.heal_rate("core"), hr * 1.5, 0.001), "%.2f vs %.2f" % [mb.heal_rate("core"), hr])
	mb.wound(6, 40.0, "core")
	check("medbay: 60 HP missing heals in 60 ÷ (1.5 × rate) days", near(float(mb.crew[6]["recover_days"]), snappedf(60.0 / (hr * 1.5), 0.1), 0.01), str(mb.crew[6]["recover_days"]))
	var c0: float = s.credits
	var r: Dictionary = s.crew_tick(30.0, "core")
	check("squad: the medbay heals in time", String(s.crew[5]["state"]) == "ok" and (r["healed"] as Array).size() == 1)
	check("squad: wages are paid each day", near(c0 - s.credits, s.wages_per_day() * 30.0, 0.01))
	check("squad: Support never loses anyone", s.downed(0, true, "support") == "wounded" and s.crew.size() == 8)
	var sci_before: String = String(s.crew[s.officer("Science")]["name"])
	var out: String = s.downed(s.officer("Science"), true, "core", "bled out on a boarding")
	check("squad: Core loses those who bleed out", out == "dead" and s.crew.size() == 7 and s.memorial.size() == 1 and String(s.memorial[0]["name"]) == sci_before)
	check("squad: the best of the rest takes the dead officer's post", s.officer("Science") >= 0 and String(s.crew[s.officer("Science")]["name"]) != sci_before)
	check("squad: bleed-out is shorter on Stretch", float(s.BLEED_OUT_S["stretch"]) < float(s.BLEED_OUT_S["core"]))
	# recruits
	s.credits = 5000.0
	s.refresh_pool(40.0, {"krellid": 70.0}, ["krellid"])
	check("squad: 3 to 6 recruits wait at the Spaceport", s.pool.size() >= 3 and s.pool.size() <= 6)
	check("squad: the pool is the same until 30 days pass", not s.refresh_pool(50.0, {}, []) and s.refresh_pool(71.0, {}, []))
	var races: Array = s.recruit_races({"krellid": 70.0, "sylvari": 25.0}, ["krellid"])
	check("squad: allies and friends send recruits", races.count("krellid") == 2 and races.count("sylvari") == 1 and not races.has("vaurak"))
	var n0: int = s.crew.size()
	var hired: Dictionary = s.hire(0, 71.0)
	check("squad: hiring pays the fee and fills a bunk", not hired.is_empty() and s.crew.size() == n0 + 1 and s.credits < 5000.0)
	while s.crew.size() < s.bunks():
		s.crew.append(s.make_fighter("Extra", "terran", 0, 1))
	s.refresh_pool(200.0, {}, [])
	check("squad: no hiring without a free bunk", s.hire_block(0).begins_with("No free bunk"))
	s.cap = {"race": "terran", "state": "wounded", "hp": 30.0, "hp_max": 100.0}
	s.crew_tick(s.crew_day + 60.0, "core")
	check("squad: a wounded captain heals in the medbay too", String(s.cap["state"]) == "ok" and float(s.cap["hp"]) == 100.0)
	var back = ShipScript.new()
	back.from_dict(s.to_dict())
	check("squad: the memorial and the pool are saved", back.memorial.size() == 1 and back.pool.size() == s.pool.size())


## movement feel (owner, 20 Dec): ramps, walk and run, turn then go
func _locomotion() -> void:
	var LM = load("res://src/sim/Locomotion.gd")
	var dt := 1.0 / 30.0
	# from standing, along a long straight path: full walking speed after about 0.45 s, not at once
	var m := {"face": Vector2(1, 0)}
	var first: float = LM.advance(m, dt, LM.WALK_MS, Vector2(1, 0), 20.0) / dt
	check("no jump from standing to full speed", first < LM.WALK_MS * 0.2, "%.2f m/s on the first frame" % first)
	var t := 0.0
	while float(m["spd"]) < LM.WALK_MS - 0.01 and t < 2.0:
		LM.advance(m, dt, LM.WALK_MS, Vector2(1, 0), 20.0)
		t += dt
	check("full walking speed after about 0.45 s", t > 0.35 and t < 0.6, "%.2f s" % t)
	# braking: it stops at the end instead of overshooting
	var left := 1.0
	var moved := 0.0
	for k in 120:
		var d: float = LM.advance(m, dt, LM.WALK_MS, Vector2(1, 0), maxf(0.0, left - moved))
		moved += d
	check("eases to a stop at the end of the path", moved <= left + 0.25, "%.2f m for 1 m" % moved)
	# an about-turn: no ground covered until they have turned (about a third of a second)
	var m2 := {"face": Vector2(1, 0), "spd": 0.0}
	var back := 0.0
	for k in 6:
		back += LM.advance(m2, dt, LM.WALK_MS, Vector2(-1, 0), 20.0)
	check("they turn before they go", back < 0.02, "%.3f m in 0.2 s" % back)
	check("…and the turn takes about a third of a second", Vector2(m2["face"]).dot(Vector2(-1, 0)) < 0.9)
	# walk and run
	check("walk 1.4 m/s, run 3.5 m/s", is_equal_approx(LM.top_ms({}), 1.4) and is_equal_approx(LM.top_ms({"run": true}), 3.5) and is_equal_approx(LM.top_ms({"under_fire": 2.0}), 3.5))

	_no_stacking()
	_readable_melee()
	_strikes()

func _no_stacking() -> void:
	var LM = load("res://src/sim/Locomotion.gd")
	var FS = LM
	# up to 8 on one tile: every pair at least 0.7 m apart
	var worst := INF
	for n in range(2, 9):
		var sl: Array = FS.slots(n)
		for a in n:
			for b in range(a + 1, n):
				worst = minf(worst, Vector2(sl[a]).distance_to(Vector2(sl[b])))
	check("no two figures on one tile closer than 0.7 m", worst >= 0.7, "%.2f m" % worst)
	var off: Dictionary = FS.slot_offsets({0: Vector2(3, 3), 1: Vector2(3.1, 2.9), 2: Vector2(5, 5)})
	check("figures sharing a tile get different places; one alone keeps the middle", Vector3(off[0]) != Vector3(off[1]) and Vector3(off[2]) == Vector3.ZERO)
	# a doorway takes one at a time
	var L := {"walk": {Vector2i(0, 0): "A", Vector2i(1, 0): "B"}, "doors": [[Vector2i(0, 0), Vector2i(1, 0)]]}
	var crossing := {"tile": Vector2i(0, 0), "pos": Vector2(0.3, 0), "path": [Vector2i(1, 0)]}
	var waiting := {"tile": Vector2i(0, 0), "pos": Vector2(0, 0), "path": [Vector2i(1, 0)]}
	var busy: Dictionary = LM.doors_busy(L, [crossing, waiting])
	var wm := {}
	check("the next one waits while someone is in the doorway", LM.wait_at_door(L, waiting, wm, busy, 1.0 / 30.0))
	wm["door_wait"] = 2.0
	check("…but never more than 1.5 s (no lock-ups)", not LM.wait_at_door(L, waiting, wm, busy, 1.0 / 30.0))
	check("…and walks through once the doorway is clear", not LM.wait_at_door(L, waiting, {}, {}, 1.0 / 30.0))


func _readable_melee() -> void:
	var T = load("res://src/sim/Tactics.gd")
	var LM = load("res://src/sim/Locomotion.gd")
	var dt := 1.0 / 30.0
	var m := {}
	var t := 0.0
	var t_wind := -1.0
	var t_land := -1.0
	var dealt := 0.0
	var hits := 0
	var misses := 0
	var rolls := [0.1, 0.5, 0.9, 0.3]
	for k in int(60.0 / dt):
		var sw: Dictionary = T.melee_step(m, dt, 10.0, 1, 0, rolls[(hits + misses) % rolls.size()])
		t += dt
		match String(sw.get("ev", "")):
			"windup":
				if t_wind < 0.0:
					t_wind = t
			"hit":
				if t_land < 0.0:
					t_land = t
				dealt += float(sw["dmg"])
				hits += 1
			"miss":
				if t_land < 0.0:
					t_land = t
				misses += 1
	check("each blow has a 0.3 s wind-up before it lands", absf((t_land - t_wind) - T.WINDUP_S) < 0.05, "%.2f s" % (t_land - t_wind))
	check("one blow every 1.6 s, not a stream", hits + misses >= 35 and hits + misses <= 38, "%d blows in 60 s" % (hits + misses))
	check("misses happen (shown as a dodge or block)", misses > 0)
	check("same damage per second on average as before", absf(dealt / 60.0 - 10.0 * float(hits) / float(hits + misses) / T.HIT_P) < 1.0, "%.1f per s" % (dealt / 60.0))
	var a := {}
	var b := {}
	T.melee_step(a, dt, 10.0, 1, 0, 0.5)
	T.melee_step(b, dt, 10.0, 1, 7, 0.5)
	check("pairs start their swings at different moments", not is_equal_approx(float(a["swing"]), float(b["swing"])))
	var off = LM.square_up(Vector2(3, 3), Vector2(3.2, 3), 0)
	var spot := Vector2(3, 3) * 2.0 + Vector2(off.x, off.z)
	var other := Vector2(3.2, 3) * 2.0 - Vector2(off.x, off.z)       # the foe's mirror place
	check("a melee pair squares up at arm's length (1.1 m)", is_equal_approx(spot.distance_to(other), 1.1))


## StrikeClock in the scenes (Strikes.gd): the same blow, replayed with fixed inputs
func _strike_run(case: String) -> Dictionary:
	var S = load("res://src/sim/Strikes.gd")
	var dt := 1.0 / 30.0
	var a := {"name": "V", "race": "human", "hp": 100.0, "pos": Vector2(0, 0), "face": Vector2(0, 1), "team": 1}
	var t := {"name": "R", "hp": 100.0, "pos": Vector2(0, 0.55), "face": Vector2(0, -1), "team": 0, "stance": "guard" if case == "block" else "attack"}
	var evs: Array = []
	var locked := -1.0
	var time := 0.0
	for k in 120:
		time += dt
		if case == "door" and locked >= 0.0:
			a["cover_m"] = 0.4
		if case == "dodge" and locked >= 0.0:
			t["dodge_t"] = 0.5
		for e in S.engage(a, t, 10.0, dt, "core", [a], 0.5):
			evs.append(String(e["ev"]))
			if String(e["ev"]) == "lock":
				locked = time
				if case == "sidestep":
					t["pos"] = Vector2(1.2, 0.55)              # steps 2.4 m off the line after the lock
			if String(e["ev"]) == "hit":
				t["hp"] = float(t["hp"]) - float(e["dmg"])
		if "ready" in evs:
			break
	return {"evs": evs, "t": t, "a": a}

func _strikes() -> void:
	var S = load("res://src/sim/Strikes.gd")
	var still: Dictionary = _strike_run("still")
	check("replay: stand still and the blow lands", "hit" in still["evs"] and float(still["t"]["hp"]) < 100.0, str(still["evs"]))
	check("…after a wind-up and an aim lock, never without", still["evs"].find("windup") < still["evs"].find("lock") and still["evs"].find("lock") < still["evs"].find("hit"))
	var side: Dictionary = _strike_run("sidestep")
	check("replay: step off the line after the lock and it misses", "miss" in side["evs"] and not "hit" in side["evs"], str(side["evs"]))
	var door: Dictionary = _strike_run("door")
	check("replay: a door shut in the way stops it", "cover" in door["evs"] and not "hit" in door["evs"], str(door["evs"]))
	var blk: Dictionary = _strike_run("block")
	check("a raised guard blocks it, at a cost in stamina", "block" in blk["evs"] and float(blk["t"].get("stamina", 100.0)) < 100.0)
	var dg: Dictionary = _strike_run("dodge")
	check("a roll's i-frames dodge it", "dodge" in dg["evs"])
	check("then the attacker recovers: the punish window", "recover" in still["evs"] and "ready" in still["evs"])
	# three attackers at most on one crew member
	var t := {"hp": 100.0, "pos": Vector2(0, 0.55), "team": 0}
	var foes: Array = []
	for k in 4:
		foes.append({"name": "F%d" % k, "race": "human", "hp": 100.0, "pos": Vector2(0, 0), "team": 1})
	var started := 0
	for f in foes:
		for e in S.engage(f, t, 10.0, 1.0 / 30.0, "core", foes, 0.5):
			if String(e["ev"]) == "windup":
				started += 1
	check("up to three may attack one crew member at once; a fourth waits", started == 3, str(started))
	# from behind ×2, and poise breaks into a stagger
	var att := {"pos": Vector2(0, 0)}
	check("a blow from behind does ×2", S.behind(att, {"pos": Vector2(0, 0.55), "face": Vector2(0, 1)}) and not S.behind(att, {"pos": Vector2(0, 0.55), "face": Vector2(0, -1)}))
	var tough := {"name": "R", "hp": 1000.0, "pos": Vector2(0, 0.55), "face": Vector2(0, -1), "team": 0}
	var hitter := {"name": "V", "race": "vaurak", "hp": 100.0, "pos": Vector2(0, 0), "team": 1}
	var staggered := false
	for k in 30 * 12:
		for e in S.engage(hitter, tough, 10.0, 1.0 / 30.0, "core", [hitter], 0.5):
			if String(e["ev"]) == "hit" and bool(e["stagger"]):
				staggered = true
	check("enough heavy blows break poise into a stagger", staggered)
	var aim := {"strike": {"state": "windup", "tick": 20, "move": {"half_angle": 0.45}, "clock": {"impact": 60}}}
	check("the dodge sum shows on Core and not on Stretch", S.dodge_text(aim, "core").contains(" m ÷ 3.5 = ") and S.dodge_text(aim, "stretch") == "")

func _twin_engines() -> void:
	# twin engines in fights (src/sim/TwinEngine.gd): an uneven push turns the ship
	var TE = load("res://src/sim/TwinEngine.gd")
	check("forward: both engines full", TE.split(1.0, 0.0) == Vector2(1, 1))
	var left: Vector2 = TE.split(0.0, -1.0)
	check("turn left: right engine full, left engine off", left.y == 1.0 and left.x == 0.0, str(left))
	var right: Vector2 = TE.split(1.0, 0.5)
	check("turn right under thrust: left full, right cut back", right.x == 1.0 and right.y < 1.0, str(right))
	var wm := deg_to_rad(180.0)
	var st: Dictionary = TE.new_state()
	for k in 30:
		TE.step(st, wm, 0.0, wm, 0, "core", 1.0 / 30.0)
	check("asking for a right turn fires the left engine", float(st["L"]) > float(st["R"]))
	check("the spin builds up to the rated turn rate", absf(float(st["w"]) - wm) < wm * 0.1, str(st["w"]))
	check("a hard turn from rest drifts forward a little", float(st["push"]) > 0.0 and float(st["push"]) < 0.5, str(st["push"]))
	# letting go: the computer fires the other engine to stop the spin
	TE.step(st, 0.0, 0.0, wm, 0, "core", 1.0 / 30.0)
	check("letting go fires the other engine", float(st["R"]) > float(st["L"]))
	for k in 30:
		TE.step(st, 0.0, 0.0, wm, 0, "core", 1.0 / 30.0)
	check("and the spin stops", absf(float(st["w"])) < 0.05, str(st["w"]))
	check("RCS damps a spin; more on the Support tier", TE.damping(3, "core") > TE.damping(0, "core") and TE.damping(3, "support") > TE.damping(3, "core"))
	# facing a direction: never so fast that it cannot stop in time (v² = 2 a s)
	var a: float = TE.alpha_max(wm, "core") * TE.BRAKE
	check("the turn slows near the target", absf(TE.want_rate(0.05, wm, "core", 1.0) - minf(sqrt(2.0 * a * 0.05), 0.05)) < 1e-4 and TE.want_rate(2.0, wm, "core") == wm)
	check("one tick never carries the nose past the target", TE.want_rate(0.01, wm, "core", 1.0 / 30.0) * (1.0 / 30.0) <= 0.01 + 1e-6)
	# the card's numbers: τ = (F_L − F_R) × r and α = τ ÷ I
	var s2 := {"L": 1.0, "R": 0.25, "w": 0.0}
	var n: Dictionary = TE.numbers(s2, 400.0, 10.0, wm, "core")
	check("torque τ = (F_L − F_R) × r", near(float(n["tau"]), (200.0 - 50.0) * 10.0, 1e-3), str(n["tau"]))
	check("α = τ ÷ I", near(float(n["alpha"]), float(n["tau"]) / float(n["I"]), 1e-6))
	check("full split gives the rated α", near(TE.numbers({"L": 1.0, "R": 0.0}, 400.0, 10.0, wm, "core")["alpha"], TE.alpha_max(wm, "core"), 1e-3))
	# side thrusters: the pod on the far side from the move fires; they ease off a slide (a = F ÷ m)
	var s3: Dictionary = TE.new_state()
	var dv: float = TE.side_pods(s3, 10.0, 50.0, "core", 0.1)
	check("sliding right: the right side pod fires and pushes left", float(s3["SR"]) > 0.0 and float(s3["SL"]) == 0.0 and dv < 0.0, str(s3))
	check("side thrusters push at most 12% of the main a", absf(dv) <= TE.side_acc(50.0) * 0.1 + 1e-6)
	var s4: Dictionary = TE.new_state()
	check("Support eases a slide off harder", absf(TE.side_pods(s4, 10.0, 50.0, "support", 0.1)) > absf(TE.side_pods(TE.new_state(), 10.0, 50.0, "stretch", 0.1)))
	var s5: Dictionary = TE.new_state()
	TE.step(s5, -wm, 0.0, wm, 0, "core", 1.0 / 30.0)
	TE.side_pods(s5, 0.0, 50.0, "core", 1.0 / 30.0)
	check("turning left: the right side pod puffs", float(s5["SR"]) > 0.0 and float(s5["SL"]) == 0.0)
	# the engine pods: main engines and side thrusters per ship sprite
	var pods: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/data/engine_pods.json"))
	var scout: Dictionary = pods.get("res://assets/map/ship.png", {})
	check("scout: main engines at its back corners, side pods at mid-height", absf(float(scout["main"][0]) - 0.42) < 0.01 and absf(float(scout["side"][0]) - 0.44) < 0.01 and absf(float(scout["side"][1])) < 0.01)
	var all_ok := true
	for k in pods:
		var mp: Array = pods[k]["main"]
		var sp: Array = pods[k]["side"]
		if float(mp[0]) < 0.05 or float(mp[0]) > 0.5 or float(mp[1]) < 0.2 or float(mp[1]) > 0.52 or float(sp[0]) < 0.1 or absf(float(sp[1])) > 0.2:
			all_ok = false
	check("every ship sprite has main engines behind the middle and side pods near it (%d sprites)" % pods.size(), all_ok and pods.size() >= 40)

func _gear_art(GearT, gm) -> bool:
	for f in GearT.data()["families"]:
		if String(f).begins_with("_"):
			continue
		for t in range(1, 9):
			if not GearT.wearable(String(GearT.data()["families"][f]["slot"])) and gm.weapon(GearT.tier_id(f, t)) == null:
				return false
		for l in range(1, 5):
			if not ResourceLoader.exists("res://assets/gear/%s_%d.png" % [f, l]):
				print("no picture for ", f, " ", l)
				return false
			if gm.PAINTED.has(f) and gm.art("hand", f, l - 1) == null:
				print("no hand picture for ", f, " ", l)
				return false
	for part in ["helm", "torso", "shoulder", "thigh", "shin"]:
		for l in 4:
			if gm.art("worn", part, l) == null:
				print("no worn picture for ", part, " ", l + 1)
				return false
	return true

func _sol_moons() -> void:
	# the Sol system's moons (src/data/sol_bodies.json): real sizes, all orbitable and landable
	var bodies: Array = JSON.parse_string(FileAccess.get_file_as_string("res://src/data/sol_bodies.json"))
	var by := {}
	for bd in bodies:
		by[String(bd["id"])] = bd
	for id in ["uranus", "miranda", "ariel", "umbriel", "titania", "oberon", "mimas", "tethys", "dione", "rhea", "iapetus", "phobos", "deimos", "charon"]:
		check("%s is in the Sol system" % id, by.has(id))
	for id in ["miranda", "ariel", "umbriel", "titania", "oberon", "mimas", "tethys", "dione", "rhea", "iapetus", "phobos", "deimos", "charon"]:
		var bd: Dictionary = by.get(id, {})
		check("%s is a landable moon with a fact and minerals" % id, bd.get("landable", false) and bd.has("real") and not (bd.get("minerals", {}) as Dictionary).is_empty())
	check("Uranus is a gas giant you cannot land on", by["uranus"]["type"] == "gas_giant" and not by["uranus"]["landable"])
	check("Titania is Uranus's biggest moon", float(by["titania"]["radius_m"]) > float(by["oberon"]["radius_m"]) and float(by["titania"]["radius_m"]) > float(by["ariel"]["radius_m"]))
	# Phobos: its sphere of influence r = a (m ÷ M)^(2/5) lies inside its own surface, so no well of its own
	var r_soi := 9.376e6 * pow(float(by["phobos"]["mass_kg"]) / 6.417e23, 0.4)
	check("Phobos's sphere of influence is inside it (%.0f km < %.0f km), so it has no well" % [r_soi / 1000.0, float(by["phobos"]["radius_m"]) / 1000.0], r_soi < float(by["phobos"]["radius_m"]) and by["phobos"].get("no_well", false))
	var gan: Dictionary = by["ganymede"]
	check("Ganymede has its outpost, dearer fuel than Earth", gan.has("station") and float(gan["station"]["fuel_mu"]) > 25.0)
	# moons sit in order outwards round each planet on the map
	var order_ok := true
	for p in ["jupiter", "saturn", "uranus"]:
		var px := []
		for bd in bodies:
			if bd.get("parent", "") == p:
				px.append([float(bd["orbit_au"]), float(bd.get("moon_px", 0))])
		for k in px.size():
			if float(px[k][1]) <= 0.0:
				order_ok = false
	check("every moon has its distance on the map", order_ok)
	check("Saturn's moons in real order: Mimas, Enceladus, Tethys, Dione, Rhea, Titan, Iapetus", float(by["mimas"]["moon_px"]) < float(by["enceladus"]["moon_px"]) and float(by["enceladus"]["moon_px"]) < float(by["tethys"]["moon_px"]) and float(by["rhea"]["moon_px"]) < float(by["titan"]["moon_px"]) and float(by["titan"]["moon_px"]) < float(by["iapetus"]["moon_px"]))

## the fight dice (src/sim/D20.gd): the rules, and that the rolls follow the odds they show
func _d20() -> void:
	var D = load("res://src/sim/D20.gd")
	var G = load("res://src/sim/Gear.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mk := func(race: String, gear: Dictionary, sh: Dictionary) -> Dictionary:
		var g: Dictionary = G.default_gear()
		g.merge(gear, true)
		return {"name": "T", "race": race, "hp": 100.0, "stance": "", "team": 0, "gear": g, "st": G.stats(g, "terran" if race == "human" else race), "d20": sh}
	var plain := {"str": 10, "dex": 10, "con": 10, "level": 2, "bab": 2, "fort": 3, "ref": 0}
	var a: Dictionary = mk.call("human", {"gun": "carbine"}, plain)
	var b: Dictionary = mk.call("human", {}, plain)
	check("ability 10 gives 0, 15 gives +2, 7 gives -2", D.mod(10) == 0 and D.mod(15) == 2 and D.mod(7) == -2)
	check("bare defence is 10", D.total(D.defence(b, {})) == 10)
	check("cover adds 4", D.total(D.defence(b, {"cover": true})) == 14)
	check("a hit from behind adds 2 to the roll", D.total(D.to_hit(a, false, {"flank": true})) - D.total(D.to_hit(a, false, {})) == 2)
	b["stance"] = "guard"
	check("guard adds 5 defence and takes 5 off the roll", D.total(D.defence(b, {})) == 15 and D.total(D.to_hit(b, false, {})) == -3)
	b["stance"] = ""
	var sh: Dictionary = mk.call("human", {"hand": "riot_shield"}, plain)
	check("a riot shield is +4 from the front, nothing from behind", D.total(D.defence(sh, {})) == 14 and D.total(D.defence(sh, {"flank": true})) == 10)
	check("armour adds less each time: 0.3, 1 and 3 give 3, 6 and 8", D.armour_bonus(0.3) == 3 and D.armour_bonus(1.0) == 6 and D.armour_bonus(3.0) == 8)
	check("needing 8 is 65%", near(D.chance(2, 10), 0.65, 1e-6))
	check("a 20 always hits and a 1 always misses: 5% to 95%", near(D.chance(0, 60), 0.05, 1e-6) and near(D.chance(60, 10), 0.95, 1e-6))
	var worst := 0.0
	for k in range(4, 90):
		worst = maxf(worst, absf(D.avg(D.dice_for(float(k))) - k))
	check("the damage dice average what the weapon should do (within 1.5)", worst <= 1.5)
	for tgt in [b, sh]:
		var hits := 0
		var dmg := 0
		var last := {}
		for k in 4000:
			last = D.attack(a, tgt, true, 1.5, 1.8, {"no_crit": true}, rng)
			hits += int(last["hit"])
			dmg += int(last["dmg"])
		var p: float = D.chance(last["bonus"], last["def"])
		check("4000 rolls hit as often as the card says (%.0f%%)" % (p * 100), absf(hits / 4000.0 - p) < 0.03)
		check("and do the average it says", absf(dmg / 4000.0 / (p * D.avg(last["dice"])) - 1.0) < 0.06)
	var foam: Dictionary = mk.call("human", {"gun": "foam_gun"}, plain)
	var fr: Dictionary = {}
	for k in 60:
		fr = D.attack(foam, b, true, 1.0, 1.8, {"touch": true}, rng)
		if int(fr["dmg"]) != 0:
			break
	check("a foam gun does no damage, and its card says so", int(fr["dmg"]) == 0 and "no damage" in str(D.card(foam, b, fr, fr, 1.0, 1.0, "core")))
	var crits := 0
	for k in 4000:
		crits += int(D.attack(a, b, true, 1.5, 1.8, {}, rng)["crit"])
	check("a critical is a 20 and a second roll that hits (about 3.5%)", absf(crits / 4000.0 - 0.05 * 0.7) < 0.012)
	# an old save: crew with no D20 numbers of their own get them from what the save already has
	var old := {"name": "Rin", "race": "human", "src": {"role": "Medicine", "skills": {"Combat": {"level": 3}}, "missions": 0}}
	var s1: Dictionary = D.sheet(old)
	check("an old save's crew get a sheet from their Combat level", int(s1["level"]) == 4 and int(s1["bab"]) == 3)
	check("the sheet is the same every time", D.sheet({"name": "Rin", "race": "human", "src": old["src"]}) == s1)
	for tier in ["support", "core", "stretch"]:
		var x: Dictionary = D.attack(a, b, true, 1.5, 1.8, {}, rng)
		check("the %s card has its lines" % tier, D.card(a, b, x, x, 1.5, 1.5, tier).size() >= 4 and D.line(a, b, x, tier) != "")
	# ships: a shot on target always lands; the roll says how well
	var S = load("res://src/sim/D20Ship.gd")
	var usual := {"crew": 2, "pilot": 1, "scanned": true, "r": 150.0, "across": 30.0, "mass_t": 60.0}      # 10 + 1 + 1 against + 4: needs 8
	var sum := 0.0
	var low := 99.0
	for k in 6000:
		var sh2: Dictionary = S.shot(10.0, usual, rng)
		sum += float(sh2["mj"])
		low = minf(low, float(sh2["mj"]))
	check("the usual ship shot averages what it did before the dice (%.2f of 10 MJ)" % (sum / 6000.0), absf(sum / 6000.0 - 10.0) < 0.5)
	check("the worst shot on target still lands a quarter", near(low, 2.5, 1e-6))
	var n0: int = S.shot(10.0, usual, rng)["need"]
	var far: Dictionary = usual.duplicate()
	far["r"] = 450.0
	check("450 m is 4 harder than 150 m", int(S.shot(10.0, far, rng)["need"]) == n0 + 4)
	var dodge: Dictionary = usual.duplicate()
	dodge["across"] = 80.0
	check("dodging hard across the line of fire is 2 harder again", int(S.shot(10.0, dodge, rng)["need"]) == n0 + 2)
	check("the fight log uses words, not dice", S.words({"crit": false, "hit": false}) == " (glances off)")
	D.forget()
	check("no rolls: the DICE card says so", not D.rolled() and "No dice" in String(D.review("core")[0]))
	for k in 30:
		D.note_attack(a, b, D.attack(a, b, true, 1.5, 1.8, {}, rng))
	check("after the fight the DICE card adds up both sides", int(D.sides[0].get("n", 0)) + int(D.sides[1].get("n", 0)) == 30)
	check("it sets the hits against the odds", "The odds said" in str(D.review("core")) and "ΣP" in str(D.review("stretch")) and not "odds" in str(D.review("support")))
	check("it shows the best hit with its working", "Bonus:" in str(D.review("core")) and not "Bonus:" in str(D.review("support")))
	D.forget()
