extends RefCounted
## The galaxy beyond Sol: regions, stars (real ones near the Sun, our own beyond),
## FTL jumps, wormholes and the flare wave. Pure rules, no SceneTree.
## Planets round each star are made from the star's seed the first time you
## arrive and added to the galaxy's body table, so the orbit and rover scenes
## work on them like on Sol's worlds.

const Data = preload("res://src/sim/Data.gd")

const FUEL_PER_LY := 0.3           # tonnes of fuel per light year jumped
const DAYS_PER_LY := 0.25          # cruising inside the jump
const CHARGE_DAYS := 0.5           # charging the drive before each jump

var regions: Dictionary = {}
var stars: Dictionary = {}
var wormholes: Array = []
var wave: Dictionary = {}

# Body templates borrowed from Sol for generated worlds (their art and minerals)
const LOOKS := ["moon", "mars", "ceres", "europa"]

func _init() -> void:
	var d: Dictionary = Data.load_json("res://src/data/stars.json")
	wave = d["wave"]
	for r in d["regions"]:
		regions[r["id"]] = r
	for s in d["stars"]:
		stars[s["id"]] = s
	wormholes = d["wormholes"]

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

func jump_cost(a: String, b: String, nav_level: int) -> Dictionary:
	var d := dist_ly(a, b)
	var fuel := d * FUEL_PER_LY * (1.0 - 0.03 * (nav_level - 1))
	return {"ly": d, "fuel": fuel, "days": CHARGE_DAYS + d * DAYS_PER_LY}

func wormhole_at(id: String) -> Dictionary:
	for w in wormholes:
		if w["a"] == id or w["b"] == id:
			return w
	return {}

func wormhole_other(w: Dictionary, id: String) -> String:
	return w["b"] if w["a"] == id else w["a"]

# --- planets ----------------------------------------------------------------------

func planets(id: String) -> Array:
	var s := star(id)
	var out := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) ^ 1991
	var n := int(s.get("planets", 0))
	var life_left := int(s.get("life", 0))
	for k in n:
		var look: String = LOOKS[rng.randi() % LOOKS.size()]
		var orbit := 0.4 + k * 0.7 + rng.randf() * 0.4
		var radius := rng.randf_range(1.2e6, 5.5e6)
		var density := rng.randf_range(2800.0, 5500.0)
		var mass := density * 4.0 / 3.0 * PI * pow(radius, 3)
		var b := {"id": "%s_%d" % [id, k], "name": "%s %s" % [s["name"].split(" (")[0], ["b", "c", "d", "e"][k]],
			"type": "planet", "parent": id, "orbit_au": orbit, "mass_kg": mass, "radius_m": radius,
			"pressure_bar": 0.0 if look != "mars" else rng.randf_range(0.004, 0.9), "rho": 0.0, "atmosphere": {},
			"temp_min_c": -180 + int(60.0 / orbit), "temp_max_c": -60 + int(120.0 / orbit),
			"landable": true, "colours": [], "tex": look, "star": id,
			"minerals": _minerals(rng, look)}
		if look == "mars":
			b["atmosphere"] = {"CO2": 90, "N2": 7, "Ar": 3}
			b["rho"] = 0.02
		if life_left > 0 and k == n - 1 - (life_left - 1):
			b["life"] = true
			life_left -= 1
		if s.has("ruin") and k == 0:
			b["ruin"] = s["ruin"]
		out.append(b)
	return out

func _minerals(rng: RandomNumberGenerator, look: String) -> Dictionary:
	var pools := {"moon": ["ilmenite", "nickel_iron", "platinum"], "mars": ["iron_oxide", "olivine", "water_ice"],
		"ceres": ["water_ice", "olivine", "platinum"], "europa": ["water_ice", "ilmenite"]}
	var m := {}
	for id in pools.get(look, ["olivine"]):
		m[id] = 1 + rng.randi() % 4
	return m

# --- encounters ---------------------------------------------------------------------

func encounter_for(id: String, rng: RandomNumberGenerator, day: float) -> String:
	# who you meet on arrival: the star's owners, sometimes nobody
	var s := star(id)
	if s.get("home", false) or s.get("kindling", false):
		return ""
	var chance := 0.45
	if flaring(id, day):
		chance = 0.6                        # Pyre follow the flares
	if rng.randf() > chance:
		return ""
	var owner: String = s.get("owner", "terran")
	if flaring(id, day) and rng.randf() < 0.35:
		owner = "pyre"
	var tier: String = region_of(id).get("tier", "early")
	if owner == "pyre" and tier == "early":
		tier = "middle" if day > 300.0 else "early"
	return "%s_%s" % [owner, tier]
