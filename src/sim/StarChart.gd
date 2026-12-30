extends RefCounted
## The galaxy beyond Sol: regions, stars (real ones near the Sun, our own beyond),
## FTL jumps, wormholes and the flare wave. Pure rules, no SceneTree.
## Planets round each star are made from the star's seed the first time you
## arrive and added to the galaxy's body table, so the orbit and rover scenes
## work on them like on Sol's worlds.

const Data = preload("res://src/sim/Data.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")

const FUEL_PER_LY := 0.3           # tonnes of fuel per light year jumped
const DAYS_PER_LY := 0.25          # cruising inside the jump
const CHARGE_DAYS := 0.5           # charging the drive before each jump

var regions: Dictionary = {}
var stars: Dictionary = {}
var wormholes: Array = []
var wave: Dictionary = {}
var base_wave_speed := 0.0


func _init() -> void:
	var d: Dictionary = Data.load_json("res://src/data/stars.json")
	wave = d["wave"]
	base_wave_speed = float(wave["speed_ly_day"])
	for r in d["regions"]:
		regions[r["id"]] = r
	for s in d["stars"]:
		stars[s["id"]] = s
	wormholes = d["wormholes"]
	_generate_extra()

# --- the wider chart: ~190 more systems, seeded so every game has the same sky ---
const EXTRA_PER_REGION := 32
const NAME_PARTS := {
	"sol": [],
	"spur": [["Kre", "Vax", "Tchi", "Oor", "Zik", "Hal", "Brr"], ["llid", "ex", "aan", "tik", "oom", "rath"]],
	"perseus": [["Ae", "Sel", "Ith", "Lum", "Ora", "Ves"], ["thel", "iane", "ora", "esse", "ith", "arel"]],
	"sagittarius": [["Syl", "Fen", "Moss", "Vire", "Thal", "Brae"], ["wood", "ari", "en", "oth", "glade", "una"]],
	"scutum": [["Grak", "Dur", "Mor", "Thrag", "Kol", "Vor"], ["hold", "gar", "ak", "dun", "rok", "mar"]],
	"core": [["Ash", "Py", "Cind", "Ember", "Sear", "Fla"], ["rex", "oth", "ix", "al", "ure", "on"]],
}
## Round Sol every star is a real one (owner, 27 Dec: "are the names of the stars correct?"): the 32 nearest ordinary
## star systems after those in stars.json, [name, light years from the Sun, type]. Rounded; catalogues differ by 0.1 or so.
const REAL_NEAR := [["Lalande 21185", 8.3, "M2"], ["UV Ceti", 8.7, "M5"], ["Ross 154", 9.7, "M3"], ["Ross 248", 10.3, "M5"],
	["Lacaille 9352", 10.7, "M1"], ["Ross 128", 11.0, "M4"], ["EZ Aquarii", 11.1, "M5"], ["61 Cygni", 11.4, "K5"],
	["Struve 2398", 11.5, "M3"], ["Groombridge 34", 11.6, "M1"], ["DX Cancri", 11.7, "M6"], ["Epsilon Indi", 11.9, "K5"],
	["Gliese 1061", 12.0, "M5"], ["YZ Ceti", 12.1, "M4"], ["Luyten's Star", 12.3, "M3"], ["Teegarden's Star", 12.5, "M7"],
	["Kapteyn's Star", 12.8, "M1"], ["Lacaille 8760", 12.9, "M0"], ["Kruger 60", 13.1, "M3"], ["Ross 614", 13.4, "M4"],
	["Wolf 1061", 14.0, "M3"], ["Wolf 424", 14.0, "M5"], ["Gliese 1", 14.2, "M1"], ["TZ Arietis", 14.6, "M4"],
	["Gliese 674", 14.8, "M2"], ["Gliese 687", 14.8, "M3"], ["LHS 292", 14.9, "M6"], ["Gliese 876", 15.2, "M3"],
	["Groombridge 1618", 15.9, "K7"], ["AD Leonis", 16.2, "M3"], ["40 Eridani", 16.3, "K1"], ["Altair", 16.7, "A7"]]

func _generate_extra() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 271828
	for rid in regions:
		var ids := in_region(rid)
		if ids.is_empty():
			continue
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		for id in ids:
			lo = Vector2(minf(lo.x, pos(id).x), minf(lo.y, pos(id).y))
			hi = Vector2(maxf(hi.x, pos(id).x), maxf(hi.y, pos(id).y))
		lo -= Vector2(2.5, 2.0)
		hi += Vector2(2.5, 2.0)
		var made := 0
		var tries := 0
		while made < EXTRA_PER_REGION and tries < 2000:
			tries += 1
			var p := Vector2(snappedf(rng.randf_range(lo.x, hi.x), 0.1), snappedf(rng.randf_range(lo.y, hi.y), 0.1))
			var clash := false
			for id in stars:
				if stars[id]["region"] == rid and pos(id).distance_to(p) < 1.3:
					clash = true
					break
			if clash:
				continue
			var roll := rng.randf()
			var ty := "M%d" % rng.randi_range(0, 8)
			if roll > 0.5: ty = "K%d" % rng.randi_range(0, 9)
			if roll > 0.72: ty = "G%d" % rng.randi_range(0, 9)
			if roll > 0.85: ty = "F%d" % rng.randi_range(0, 9)
			if roll > 0.94: ty = "A%d" % rng.randi_range(0, 9)
			if roll > 0.985: ty = "B%d" % rng.randi_range(3, 9)
			var nm := ""
			var parts: Array = NAME_PARTS.get(rid, [])
			if parts.is_empty() or rng.randf() < 0.35:
				# far from home the real catalogues of nearby stars (Ross, Wolf, Gliese) would be wrong: a Federation survey number
				rng.randi()
				nm = "Survey %d" % rng.randi_range(12, 980)
			else:
				nm = "%s%s" % [parts[0][rng.randi() % parts[0].size()], parts[1][rng.randi() % parts[1].size()]]
				if rng.randf() < 0.4:
					nm += " " + ["Prime", "Minor", "II", "IV", "Deep", "Reach"][rng.randi() % 6]
			var id := "x%s_%d" % [rid, made]
			stars[id] = {"id": id, "name": nm, "region": rid, "x": p.x, "y": p.y, "type": ty,
				"owner": regions[rid].get("owner", "terran"), "planets": rng.randi_range(1, 3),
				"life": 1 if rng.randf() < 0.08 else 0, "minor": true}
			made += 1
	_name_the_near()
	_no_twins()

## no two systems with the same name: the later one gets a number (made here, so the dice above stay as they were)
func _no_twins() -> void:
	var used := {}
	for id in stars:
		var nm := String(stars[id]["name"])
		if used.has(nm):
			for tail in ["Secundus", "Tertius", "Far", "Low", "High"]:
				if not used.has(nm + " " + tail):
					nm += " " + tail
					break
			stars[id]["name"] = nm
		used[nm] = true

## the real stars, nearest first, on the chart's places nearest Sol first (ids and places stay, so old saves do too)
func _name_the_near() -> void:
	var near: Array = in_region("sol").filter(func(id): return bool(stars[id].get("minor", false)))
	near.sort_custom(func(a, b): return dist_ly("sol", a) < dist_ly("sol", b))
	for k in mini(near.size(), REAL_NEAR.size()):
		var s: Dictionary = stars[near[k]]
		s["name"] = REAL_NEAR[k][0]
		s["type"] = REAL_NEAR[k][2]
		s["real"] = "%s ly away." % str(REAL_NEAR[k][1])

func count_stars() -> int:
	return stars.size()

func star(id: String) -> Dictionary:
	return stars.get(id, {})

func region_of(id: String) -> Dictionary:
	return regions.get(star(id).get("region", "sol"), {})

func in_region(rid: String) -> Array:
	var out := []
	for id in stars:
		if stars[id]["region"] == rid:
			out.append(id)
	return out

func pos(id: String) -> Vector2:
	var s := star(id)
	return Vector2(float(s.get("x", 0)), float(s.get("y", 0)))

func dist_ly(a: String, b: String) -> float:
	return pos(a).distance_to(pos(b))

# --- the flare wave ---------------------------------------------------------------

func wave_radius(day: float) -> float:
	return float(wave["r0_ly"]) + float(wave["speed_ly_day"]) * day

func core_dist(id: String) -> float:
	# distance of a star from the Galactic Core: its region's distance, nudged by its place in the region
	var r := region_of(id)
	return float(r.get("core_ly", 26000)) + (pos(id).x - 30.0) * 20.0

func flare_day(id: String) -> float:
	return (core_dist(id) - float(wave["r0_ly"])) / float(wave["speed_ly_day"])

func flaring(id: String, day: float) -> bool:
	if star(id).get("type", "") == "BH":
		return false
	return day >= flare_day(id)

func sol_day() -> float:
	return (26000.0 - float(wave["r0_ly"])) / float(wave["speed_ly_day"])

# --- travel -------------------------------------------------------------------------

func jump_range(nav_level: int, extra: float = 0.0) -> float:
	return 8.0 + 0.6 * nav_level + extra

## Pluto's warp station is awake again (the Lattice Brood has fallen): read from the saved story
static func sol_gate_open() -> bool:
	var ml := Engine.get_main_loop()
	var gs: Node = (ml as SceneTree).root.get_node_or_null("GameState") if ml is SceneTree else null
	return gs != null and gs.get("story") != null and bool(gs.story.flags.get("pluto_gate_open", false))

func jump_cost(a: String, b: String, nav_level: int) -> Dictionary:
	var d := dist_ly(a, b)
	var fuel := d * FUEL_PER_LY * (1.0 - 0.03 * (nav_level - 1))
	if a == "sol" and sol_gate_open():
		fuel *= 0.5                                   # Pluto's warp station is awake again (WarpStation)
	return {"ly": d, "fuel": fuel, "days": CHARGE_DAYS + d * DAYS_PER_LY}

func wormhole_at(id: String) -> Dictionary:
	for w in wormholes:
		if w["a"] == id or w["b"] == id:
			return w
	return {}

func wormhole_other(w: Dictionary, id: String) -> String:
	return w["b"] if w["a"] == id else w["a"]

# --- planets ----------------------------------------------------------------------
# World types. "real" ones are modelled on worlds we have measured in the Solar
# System; "predicted" ones are types astronomers expect from exoplanet surveys
# (lava worlds, hycean worlds, carbon planets...). Temperature comes from the
# star's luminosity and the orbit; gravity from radius and density (g = GM/r²).
const WORLDS := {
	"rock": {"name": "Airless rock", "real": "like the Moon, Mercury and Callisto", "tex": ["moon", "mercury", "callisto"], "r": [1.2e6, 3.0e6], "rho": [3000.0, 3600.0], "albedo": 0.12, "gh": [0.0, 0.0], "bar": [0.0, 0.0], "atm": [{}], "geo": [0.0, 0.1], "weather": "none", "min": {"ilmenite": 3, "olivine": 2, "nickel_iron": 1, "platinum": 1, "water_ice": 1}},
	"desert": {"name": "Cold desert", "real": "like Mars", "tex": ["desert", "mars"], "r": [2.4e6, 4.5e6], "rho": [3700.0, 4200.0], "albedo": 0.25, "gh": [2.0, 12.0], "bar": [0.004, 0.3], "atm": [{"CO2": 95, "N2": 3, "Ar": 2}, {"CO2": 80, "N2": 18, "Ar": 2}], "geo": [0.05, 0.3], "weather": "dust", "min": {"iron_oxide": 4, "olivine": 2, "water_ice": 1, "rare_earths": 1}},
	"ice_shell": {"name": "Ice-shell ocean world", "real": "like Europa and Ganymede", "tex": ["europa", "ganymede"], "r": [1.3e6, 2.8e6], "rho": [1800.0, 3000.0], "albedo": 0.6, "gh": [0.0, 0.0], "bar": [0.0, 0.0], "atm": [{}], "geo": [0.2, 0.5], "weather": "none", "min": {"water_ice": 6, "sulfate_salts": 2, "olivine": 1}},
	"carbon": {"name": "Carbon-rich dwarf", "real": "like Ceres", "tex": "ceres", "r": [0.4e6, 1.2e6], "rho": [2000.0, 2600.0], "albedo": 0.09, "gh": [0.0, 0.0], "bar": [0.0, 0.0], "atm": [{}], "geo": [0.0, 0.15], "weather": "none", "min": {"nickel_iron": 3, "water_ice": 2, "olivine": 2, "platinum": 1}},
	"volcanic": {"name": "Tidally heated volcanic world", "real": "like Io", "tex": "io", "r": [1.5e6, 2.2e6], "rho": [3300.0, 3600.0], "albedo": 0.6, "gh": [0.0, 0.0], "bar": [0.0, 0.0], "atm": [{"SO2": 90, "Na": 5, "O2": 5}], "geo": [0.85, 1.0], "weather": "plumes", "min": {"sulfur": 6, "basalt": 3, "rare_earths": 1}},
	"hazy": {"name": "Hazy hydrocarbon world", "real": "like Titan", "tex": "titan", "r": [2.0e6, 3.0e6], "rho": [1800.0, 2000.0], "albedo": 0.22, "gh": [8.0, 25.0], "bar": [0.8, 3.0], "atm": [{"N2": 95, "CH4": 5}, {"N2": 90, "CH4": 8, "H2": 2}], "geo": [0.15, 0.35], "weather": "methane_rain", "min": {"hydrocarbons": 6, "water_ice": 3, "ammonia_ice": 1}},
	"greenhouse": {"name": "Runaway greenhouse", "real": "like Venus", "tex": "venus", "r": [4.5e6, 6.4e6], "rho": [5000.0, 5400.0], "albedo": 0.75, "gh": [400.0, 520.0], "bar": [60.0, 120.0], "atm": [{"CO2": 96, "N2": 3, "SO2": 1}], "geo": [0.3, 0.6], "weather": "acid", "land": false, "min": {"basalt": 4, "sulfur": 2}},
	"geyser": {"name": "Geyser moon", "real": "like Enceladus and Triton", "tex": ["enceladus", "triton"], "r": [0.25e6, 1.4e6], "rho": [1600.0, 2100.0], "albedo": 0.8, "gh": [0.0, 0.0], "bar": [0.0, 0.0001], "atm": [{"H2O": 91, "N2": 4, "CO2": 3, "CH4": 2}, {"N2": 99, "CH4": 1}], "geo": [0.5, 0.75], "weather": "geysers", "min": {"water_ice": 5, "sulfate_salts": 2, "nitrogen_ice": 2, "ammonia_ice": 1}},
	"garden": {"name": "Living world", "real": "like Earth", "tex": ["garden"], "r": [5.0e6, 7.0e6], "rho": [5000.0, 5600.0], "albedo": 0.3, "gh": [25.0, 40.0], "bar": [0.7, 1.6], "atm": [{"N2": 76, "O2": 22, "Ar": 1, "H2O": 1}, {"N2": 70, "O2": 26, "CO2": 2, "H2O": 2}], "geo": [0.3, 0.6], "weather": "storms", "min": {"olivine": 2, "iron_oxide": 2, "water_ice": 1, "rare_earths": 1}},
	"gas": {"name": "Gas giant", "real": "like Jupiter and Saturn", "tex": ["jupiter", "saturn", "neptune"], "r": [2.5e7, 7.5e7], "rho": [700.0, 1400.0], "albedo": 0.34, "gh": [0.0, 0.0], "bar": [1000.0, 1000.0], "atm": [{"H2": 90, "He": 10}, {"H2": 86, "He": 13, "CH4": 1}, {"H2": 80, "He": 18, "CH4": 2}], "geo": [0.0, 0.0], "weather": "storms", "land": false, "min": {}},
	"lava": {"name": "Lava world (predicted)", "real": "predicted for very close-in planets such as 55 Cancri e", "tex": "lava", "r": [5.0e6, 9.0e6], "rho": [5500.0, 6500.0], "albedo": 0.1, "gh": [0.0, 100.0], "bar": [0.0, 0.05], "atm": [{"Na": 60, "SO2": 30, "O2": 10}], "geo": [0.9, 1.0], "weather": "ash", "min": {"basalt": 4, "nickel_iron": 3, "platinum": 2, "rare_earths": 1}},
	"super_earth": {"name": "Super-Earth (predicted)", "real": "predicted rocky planets 1.3–2 times Earth's size, like LHS 1140 b", "tex": ["super_earth"], "r": [8.0e6, 1.1e7], "rho": [5800.0, 7200.0], "albedo": 0.3, "gh": [5.0, 40.0], "bar": [0.5, 5.0], "atm": [{"N2": 80, "CO2": 18, "Ar": 2}, {"CO2": 70, "N2": 28, "H2O": 2}], "geo": [0.4, 0.8], "weather": "storms", "min": {"nickel_iron": 3, "iron_oxide": 2, "olivine": 2, "rare_earths": 1}},
	"hycean": {"name": "Hycean ocean world (predicted)", "real": "predicted: a deep ocean under hydrogen air, as suggested for K2-18 b", "tex": "hycean", "r": [1.2e7, 1.6e7], "rho": [2000.0, 3000.0], "albedo": 0.3, "gh": [60.0, 120.0], "bar": [10.0, 50.0], "atm": [{"H2": 85, "He": 10, "H2O": 3, "CH4": 1, "CO2": 1}], "geo": [0.2, 0.4], "weather": "storms", "land": false, "min": {}},
	"iron": {"name": "Iron planet (predicted)", "real": "predicted from very dense exoplanets such as Kepler-107 c", "tex": "iron", "r": [2.0e6, 5.0e6], "rho": [7800.0, 9500.0], "albedo": 0.1, "gh": [0.0, 0.0], "bar": [0.0, 0.0], "atm": [{}], "geo": [0.1, 0.4], "weather": "none", "min": {"nickel_iron": 6, "platinum": 2, "rare_earths": 1}},
	"diamond": {"name": "Carbon planet (predicted)", "real": "predicted where stars have more carbon than oxygen: graphite crust, diamond below", "tex": "diamond", "r": [3.0e6, 6.0e6], "rho": [3500.0, 4500.0], "albedo": 0.05, "gh": [0.0, 30.0], "bar": [0.0, 0.5], "atm": [{}, {"CO2": 60, "CH4": 30, "N2": 10}], "geo": [0.2, 0.5], "weather": "none", "min": {"diamond": 2, "hydrocarbons": 3, "nickel_iron": 2}},
}

func world_choices(temp_k: float, k: int, n: int) -> Array:
	# which world types fit this temperature (Kelvin, before any greenhouse)
	if temp_k > 900.0: return ["lava", "lava", "iron"]
	if temp_k > 500.0: return ["lava", "iron", "greenhouse", "rock"]
	if temp_k > 330.0: return ["greenhouse", "rock", "rock", "iron", "desert", "desert", "diamond"]
	if temp_k > 220.0: return ["desert", "desert", "super_earth", "hycean", "rock", "rock", "diamond"]
	if temp_k > 150.0: return ["desert", "ice_shell", "carbon", "carbon", "super_earth", "gas", "rock"]
	if temp_k > 90.0: return ["ice_shell", "hazy", "volcanic", "carbon", "geyser", "gas", "gas"]
	return ["geyser", "ice_shell", "hazy", "carbon", "gas"]

func planets(id: String) -> Array:
	var s := star(id)
	var out := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) ^ 1991
	var lum := PE.luminosity(String(s.get("type", "G2")))
	var spread := sqrt(maxf(lum, 0.0005))
	var n := int(s.get("planets", 0))
	var story_n := n
	if lum > 0.0 and n > 0:
		n += 2 + rng.randi() % 3              # outer worlds beyond the story planets: cold giants, ice and hazy moons
	var life_left := int(s.get("life", 0))
	var hot_rng := RandomNumberGenerator.new()    # own dice, so the other worlds stay as they were
	hot_rng.seed = hash(id) ^ 7717
	for k in n:
		var orbit := snappedf(spread * (0.35 + k * 0.6 + rng.randf() * 0.3), 0.001) if lum > 0.0 else 0.5 + k
		if k >= story_n:
			orbit = snappedf(spread * (2.2 + (k - story_n) * 2.6 + rng.randf() * 1.2), 0.001)
		if k == 0 and lum > 0.0 and not s.has("ruin") and life_left == 0 and hot_rng.randf() < 0.3:
			orbit = snappedf(spread * hot_rng.randf_range(0.02, 0.07), 0.0001)   # a scorched world hugging its star
		var t_k := 278.0 * pow(maxf(lum, 0.00001), 0.25) / sqrt(orbit) * 0.917   # albedo 0.3
		var life := life_left > 0 and k == story_n - 1 - (life_left - 1)
		var choices := world_choices(t_k, k, n)
		var w: String = "garden" if life else choices[rng.randi() % choices.size()]
		if w == "garden" and not life:
			w = "desert"
		if s.has("ruin") and k == 0 and not bool(WORLDS[w].get("land", true)):
			w = "desert"                              # a ruin you are sent to is on a world you can land on
		var wd: Dictionary = WORLDS[w]
		var radius := rng.randf_range(wd["r"][0], wd["r"][1])
		var density := rng.randf_range(wd["rho"][0], wd["rho"][1])
		var mass := density * 4.0 / 3.0 * PI * pow(radius, 3)
		var gh := rng.randf_range(wd["gh"][0], wd["gh"][1])
		var tc := PE.equilibrium_temp_c(maxf(lum, 0.00001), orbit, float(wd["albedo"]), gh)
		if w == "garden":
			tc = clampf(tc, 4.0, 28.0)                # life means liquid water: a living world stays mild
		var swing := 15.0 if float(wd["bar"][1]) > 0.5 else 110.0
		if float(wd["bar"][1]) > 50.0:
			swing = 3.0
		var atm: Dictionary = (wd["atm"][rng.randi() % wd["atm"].size()] as Dictionary).duplicate()
		var bar := snappedf(rng.randf_range(wd["bar"][0], wd["bar"][1]), 0.001)
		var geo := snappedf(rng.randf_range(wd["geo"][0], wd["geo"][1]), 0.01)
		var base_name: String = s["name"].split(" (")[0]
		var b := {"id": "%s_%d" % [id, k], "name": "%s %s" % [base_name, ["b", "c", "d", "e", "f", "g", "h"][k]],
			"type": "gas_giant" if w == "gas" else "planet", "parent": id, "orbit_au": orbit, "mass_kg": mass, "radius_m": radius,
			"pressure_bar": bar, "rho": snappedf(bar * 1.2, 0.01) if bar < 900.0 else 0.2, "atmosphere": atm if bar > 0.0 or w in ["volcanic", "geyser", "lava"] else {},
			"temp_min_c": int(tc - swing), "temp_max_c": int(tc + swing),
			"landable": bool(wd.get("land", true)), "colours": [], "tex": (wd["tex"][rng.randi() % wd["tex"].size()] if wd["tex"] is Array else wd["tex"]), "star": id, "lum": lum,
			"world": w, "geo": geo, "weather": wd["weather"], "minerals": _minerals(rng, wd["min"]),
			"tint": Color.from_hsv(rng.randf(), rng.randf_range(0.0, 0.25), 1.0).to_html(false)}
		if w == "desert" and bar < 0.01:
			b["weather"] = "none"
		if life:
			b["life"] = true
			life_left -= 1
		if s.has("ruin") and k == 0:
			b["ruin"] = s["ruin"]
			b["landable"] = true
		out.append(b)
	return out

func _minerals(rng: RandomNumberGenerator, pool: Dictionary) -> Dictionary:
	var m := {}
	for mid in pool:
		if rng.randf() < 0.85:
			m[mid] = maxi(1, int(pool[mid]) + rng.randi_range(-1, 1))
	return m

# --- encounters ---------------------------------------------------------------------

# --- ship classes and danger zones (owner, 20 Dec; plan §4) ------------------------------
# Every race flies scouts, frigates and battleships (the contacts' early, middle and late ships)
# and civilian traders. Near Sol you meet scouts and traders; frigates further out; battleships
# guard the far regions and the wormhole frontiers. Danger rises with distance from Sol.
const CLASS_TIER := {"scout": "early", "frigate": "middle", "battleship": "late"}
## chance of each class by danger level 1-5 (scout, trader, frigate, battleship), in per cent
const CLASS_MIX := {
	1: {"scout": 55, "trader": 45, "frigate": 0, "battleship": 0},
	2: {"scout": 45, "trader": 30, "frigate": 25, "battleship": 0},
	3: {"scout": 20, "trader": 20, "frigate": 50, "battleship": 10},
	4: {"scout": 15, "trader": 10, "frigate": 45, "battleship": 30},
	5: {"scout": 10, "trader": 0, "frigate": 40, "battleship": 50},
}

## where a region's centre sits in the galaxy (light years, the Core at 0,0)
func region_xy(rid: String) -> Vector2:
	var r: Dictionary = regions.get(rid, {})
	var a := deg_to_rad(float(r.get("angle", 90.0)))
	return Vector2(cos(a), sin(a)) * float(r.get("core_ly", 26000.0))

## light years from Sol's region to this one
func region_ly_from_sol(rid: String) -> float:
	return region_xy(rid).distance_to(region_xy("sol"))

## danger 1 (home waters) to 5 (the Core), from the distance to Sol
func region_danger(rid: String) -> int:
	var d := region_ly_from_sol(rid)
	if d < 1000.0: return 1
	if d < 8000.0: return 2
	if d < 19000.0: return 3
	if d < 24000.0: return 4
	return 5

func danger(id: String) -> int:
	return region_danger(String(star(id).get("region", "sol")))

## a wormhole mouth outside Sol's own region is a frontier: battleships stand guard there
func is_frontier(id: String) -> bool:
	if String(star(id).get("region", "sol")) == "sol":
		return false
	for w in wormholes:
		if String(w.get("a", "")) == id or String(w.get("b", "")) == id:
			return true
	return false

## pick a class from the mix for this danger level
static func pick_class(dl: int, roll: float, frontier: bool = false) -> String:
	if frontier and roll < 0.35:
		return "battleship"
	var mix: Dictionary = CLASS_MIX[clampi(dl, 1, 5)]
	var acc := 0.0
	for k in ["scout", "trader", "frigate", "battleship"]:
		acc += float(mix[k]) / 100.0
		if roll < acc:
			return k
	return "frigate"

## the class of a contact id: scout / frigate / battleship / trader / other
const SPECIAL_FRIGATE := {"terran": "terran_lancer", "krellid": "krellid_brood", "sylvari": "sylvari_grove",
	"vaurak": "vaurak_breacher", "aethel": "aethel_blink", "oort": "oort_lantern", "pyre": "pyre_cinder"}
const SPECIAL_SHARE := 0.35
const SPECIAL_SHARE_FRONTIER := 0.5

static func class_of(contact_id: String) -> String:
	if contact_id.ends_with("_trader"): return "trader"
	if contact_id.ends_with("_early"): return "scout"
	if contact_id.ends_with("_middle") or contact_id in SPECIAL_FRIGATE.values(): return "frigate"
	if contact_id.ends_with("_late") or contact_id == "pyre_mother": return "battleship"
	return "other"

func encounter_for(id: String, rng: RandomNumberGenerator, day: float) -> String:
	# who you meet on arrival: the star's owners, sometimes nobody
	var s := star(id)
	if s.get("home", false) or s.get("kindling", false):
		return ""
	# few meetings while you learn the ropes, more as the wave spreads
	var chance := 0.08 if day < 40.0 else (0.18 if day < 120.0 else 0.28)
	if flaring(id, day):
		chance = 0.45                       # Pyre follow the flares
	if rng.randf() > chance:
		return ""
	var owner: String = s.get("owner", "terran")
	if flaring(id, day) and rng.randf() < 0.35:
		owner = "pyre"
	var cls := pick_class(danger(id), rng.randf(), is_frontier(id))
	if owner == "pyre" and cls == "trader":
		cls = "scout"                         # the Swarm does not trade
	if cls == "trader":
		return "%s_trader" % owner
	# each race's special-role ship (owner, 20 Dec): one frigate in three, one in two at a frontier gate;
	# the Pyre's swarm mother flies with their battleships
	var sk: float = SPECIAL_SHARE_FRONTIER if is_frontier(id) else SPECIAL_SHARE
	if cls == "frigate" and SPECIAL_FRIGATE.has(owner) and rng.randf() < sk:
		return String(SPECIAL_FRIGATE[owner])
	if cls == "battleship" and owner == "pyre" and rng.randf() < sk:
		return "pyre_mother"
	return "%s_%s" % [owner, CLASS_TIER[cls]]

## Every race flies its own ships (owner, 20 Dec: "not borrow"): a contact's own picture, or
## while its art is still on its way its sprite_fallback, then its race's frigate.
static func contact_sprite(d: Dictionary) -> String:
	for p in [String(d.get("sprite", "")), String(d.get("sprite_fallback", "")), "res://assets/ships/%s_middle.png" % String(d.get("race", ""))]:
		if p != "" and ResourceLoader.exists(p):
			return p
	return "res://assets/map/ship.png"
