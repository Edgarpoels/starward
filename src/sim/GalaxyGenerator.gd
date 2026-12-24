extends RefCounted
## Seeded Sol System (Milestone 1). Milky Way arms, stars and wormholes come
## in Milestone 2. Same seed -> same map, terrain and mineral deposits.

const Data = preload("res://src/sim/Data.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")
const StarChart = preload("res://src/sim/StarChart.gd")

## The flight map (owner, 24 Dec: too bunched, and 40 s at most from the Sun to the far end). Pluto is 8600 px out:
## with a full hold the starting ship gets there in 40 s (half pushing, half braking), with an empty one in about 34 s.
## Distance is squeezed as AU^(2/3): at true scale the inner worlds would sit on top of the Sun.
const MAP_SCALE := 740.0       # flight-map pixels at 1 AU
const MAP_POW := 2.0 / 3.0
const MOON_SPREAD := 1.7       # moons stand this many times their moon_px from their planet

static func orbit_px(au: float) -> float:
	return MAP_SCALE * pow(au, MAP_POW)

static func au_at(px: float) -> float:
	return pow(px / MAP_SCALE, 1.0 / MAP_POW)

## a place on the flight map -> its true place, in AU from the Sun
static func true_au(p: Vector2) -> Vector2:
	return p.normalized() * au_at(p.length())

var galaxy_seed: int = 1991
var bodies: Dictionary = {}
var order: Array = []
var minerals: Dictionary = {}
var chart: StarChart = StarChart.new()

func _init(p_seed: int = 1991) -> void:
	galaxy_seed = p_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = galaxy_seed
	var list: Array = Data.load_json("res://src/data/sol_bodies.json")
	for b in list:
		var d: Dictionary = b.duplicate(true)
		d["g"] = PE.surface_gravity_g(float(d["mass_kg"]), float(d["radius_m"]))
		d["g_ms2"] = PE.surface_gravity_ms2(float(d["mass_kg"]), float(d["radius_m"]))
		d["angle"] = rng.randf_range(0.0, TAU)
		if d.has("lon_deg"):
			# the worlds that go round the Sun stand where they will really be on 1 January 2251, worked out
			# from their orbits (they were scattered by chance, and Ceres came out beside Earth like a second
			# moon: owner, 23 Dec). Seen from the north they go round anticlockwise; y points down here.
			d["angle"] = -deg_to_rad(float(d["lon_deg"]))
		bodies[d["id"]] = d
		order.append(d["id"])
	# moons: spread evenly round their planet, in order outwards, so none sits on top of another
	var kids := {}
	for id in order:
		if bodies[id]["type"] == "moon":
			if not kids.has(bodies[id]["parent"]):
				kids[bodies[id]["parent"]] = []
			kids[bodies[id]["parent"]].append(id)
	for par in kids:
		var ms: Array = kids[par]
		ms.sort_custom(func(a, c): return float(bodies[a].get("moon_px", 30)) < float(bodies[c].get("moon_px", 30)))
		var a0 := rng.randf_range(0.0, TAU)
		for k in ms.size():
			bodies[ms[k]]["angle"] = a0 + k * TAU / ms.size() + (0.6 if k % 2 == 1 and ms.size() > 3 else 0.0)
	var el: Dictionary = Data.load_json("res://src/data/elements.json")
	minerals = el["minerals"]

func body(id: String) -> Dictionary:
	if not bodies.has(id):
		_make_star_bodies(id.substr(0, id.rfind("_")))
	return bodies.get(id, {})

func star_bodies(star_id: String) -> Array:
	# the planets of another star, made the first time they are needed
	_make_star_bodies(star_id)
	var out := []
	for b in chart.planets(star_id):
		out.append(bodies[b["id"]])
	return out

func _make_star_bodies(star_id: String) -> void:
	if star_id == "" or chart.star(star_id).is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(star_id) ^ galaxy_seed
	for b in chart.planets(star_id):
		if bodies.has(b["id"]):
			continue
		b["g"] = PE.surface_gravity_g(float(b["mass_kg"]), float(b["radius_m"]))
		b["g_ms2"] = PE.surface_gravity_ms2(float(b["mass_kg"]), float(b["radius_m"]))
		b["angle"] = rng.randf_range(0.0, TAU)
		bodies[b["id"]] = b

var _places := {}              # worlds do not move during a game, and flying asks for these thousands of times a second
func map_pos(id: String) -> Vector2:
	if not _places.has(id):
		_places[id] = _map_pos(id)
	return _places[id]

func _map_pos(id: String) -> Vector2:
	var b: Dictionary = bodies[id]
	if b["type"] == "star":
		return Vector2.ZERO
	if b["parent"] != "sun":
		return map_pos(b["parent"]) + Vector2.from_angle(b["angle"]) * float(b.get("moon_px", 30)) * MOON_SPREAD
	return Vector2.from_angle(b["angle"]) * orbit_px(float(b["orbit_au"]))

func _noise(id: String, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = hash(id) ^ galaxy_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_octaves = 4
	n.frequency = freq
	return n

func height_at(n: FastNoiseLite, u: float, v: float) -> float:
	# u = longitude 0..1, v = latitude 0 (north) .. 1 (south); wraps east-west
	var lon := u * TAU
	var lat := (v - 0.5) * PI
	var x := cos(lat) * cos(lon)
	var y := cos(lat) * sin(lon)
	var z := sin(lat)
	return clampf(n.get_noise_3d(x * 100.0, y * 100.0, z * 100.0) * 0.5 + 0.5, 0.0, 1.0)

func site_height(id: String, site: Vector2) -> float:
	return height_at(_noise(id, 0.012), fposmod(site.x, 1.0), clampf(site.y, 0.0, 1.0))

func height_map(id: String, w: int, h: int) -> PackedFloat32Array:
	var n := _noise(id, 0.012)
	var out := PackedFloat32Array()
	out.resize(w * h)
	for j in h:
		for i in w:
			out[j * w + i] = height_at(n, float(i) / w, float(j) / h)
	return out

func local_heights(id: String, site: Vector2, w: int, h: int) -> PackedFloat32Array:
	# a small patch around the landing site, with extra close-up detail
	var n := _noise(id, 0.012)
	var d := _noise(id + "_detail", 0.05)
	var span := 0.03
	var out := PackedFloat32Array()
	out.resize(w * h)
	for j in h:
		for i in w:
			var u := site.x + (float(i) / w - 0.5) * span
			var v := clampf(site.y + (float(j) / h - 0.5) * span * float(h) / w, 0.0, 1.0)
			var base := height_at(n, fposmod(u, 1.0), v)
			out[j * w + i] = clampf(base * 0.5 + d.get_noise_2d(i, j) * 0.35 + 0.25, 0.0, 1.0)
	return out

func is_polar(site: Vector2) -> bool:
	return site.y < 0.15 or site.y > 0.85

func richness(id: String, site: Vector2) -> float:
	# 0..1 mineral richness, as an orbital gamma-ray / neutron spectrometer would map it:
	# high, broken ground (mountains, crater rims) exposes more ore; poles hold ice
	var b := body(id)
	if (b.get("minerals", {}) as Dictionary).is_empty():
		return 0.0
	var hgt := height_at(_noise(id, 0.012), site.x, site.y)
	var ore := height_at(_noise(id + "_ore", 0.03), site.x, site.y)
	var r := 0.45 * hgt + 0.55 * ore
	if is_polar(site) and bool(b.get("polar_ice", false)):
		r += 0.25
	return clampf(r, 0.0, 1.0)

func site_deposits(id: String, site: Vector2, w: float, h: float) -> Array:
	var b := body(id)
	var weights: Dictionary = b.get("minerals", {})
	var out: Array = []
	if weights.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d|%d|%d" % [id, int(site.x * 1000.0), int(site.y * 1000.0), galaxy_seed])
	var keys: Array = weights.keys()
	var polar := is_polar(site) and bool(b.get("polar_ice", false))
	var load_x := float(b.get("rich", 1.0))      # richer worlds have bigger deposits: the hold fills sooner
	var n_dep := 4 + int(round(richness(id, site) * 10.0))
	for k in n_dep:
		var total := 0.0
		for m in keys:
			total += float(weights[m]) * (3.0 if (polar and m == "water_ice") else 1.0)
		var pick := rng.randf() * total
		var chosen: String = keys[0]
		for m in keys:
			pick -= float(weights[m]) * (3.0 if (polar and m == "water_ice") else 1.0)
			if pick <= 0.0:
				chosen = m
				break
		var md: Dictionary = minerals[chosen]
		out.append({
			"id": chosen,
			"pos": Vector2(rng.randf_range(30.0, w - 30.0), rng.randf_range(30.0, h - 30.0)),
			"tonnes": snappedf(rng.randf_range(float(md["t_min"]), float(md["t_max"])) * load_x, 0.1),
			"purity": snappedf(rng.randf_range(0.35, 0.95), 0.01),
			"revealed": false,
			"buried": rng.randf() < 0.35,   # only ground-penetrating radar sees these
		})
	return out

## What an average load from a world is worth, for the prospector's table: {"per_t", "each_t", "best": [ore ids]}
## per_t = MU a tonne at average purity, each_t = tonnes in an average deposit
func prospect(id: String) -> Dictionary:
	var b := body(id)
	var w: Dictionary = b.get("minerals", {})
	var mass := 0.0
	var worth := 0.0
	var n := 0.0
	var by := []
	for m in w:
		var md: Dictionary = minerals[m]
		var t := (float(md["t_min"]) + float(md["t_max"])) * 0.5 * float(w[m])
		mass += t
		worth += t * float(md["price"])
		n += float(w[m])
		by.append([t * float(md["price"]), m])
	if mass <= 0.0:
		return {"per_t": 0.0, "each_t": 0.0, "best": []}
	by.sort_custom(func(p, q): return p[0] > q[0])
	return {"per_t": worth / mass * 0.65, "each_t": mass / n * float(b.get("rich", 1.0)), "best": by.slice(0, 2).map(func(x): return x[1])}
