extends RefCounted
## Landing-site terrain. classify() says what kind of ground a point on the
## orbital map is (sea, shore, valley, plains, hills, mountains...); local_grid()
## builds the patch of ground around the lander that the rover drives on:
## heights in metres, liquid level, craters, river beds and boulders.
##
## Which liquids lie on the surface follows the real chemistry of each world:
## water seas need 0–100 °C at about 1 bar; Titan-like worlds have lakes of
## liquid methane and ethane at −180 °C; lava worlds have seas of molten rock.

static var _sea_cache := {}
static var galaxy = null       # tests set this to a GalaxyGenerator; in the game it is GameState.galaxy

static func _gal():
	if galaxy != null:
		return galaxy
	var gs = Engine.get_main_loop().root.get_node_or_null("/root/GameState")
	return gs.galaxy

const LIQUIDS := {
	"garden": {"kind": "water", "name": "water", "cover": 0.42, "col": "#2f6f9a", "deep": "#173f63", "fuel": "water_ice"},
	"super_earth": {"kind": "water", "name": "water", "cover": 0.30, "col": "#2f6a86", "deep": "#183a55", "fuel": "water_ice"},
	"hazy": {"kind": "methane", "name": "liquid methane and ethane", "cover": 0.14, "col": "#3a3020", "deep": "#1c160d", "fuel": "hydrocarbons"},
	"lava": {"kind": "lava", "name": "molten rock", "cover": 0.30, "col": "#ff6a1a", "deep": "#a32a08", "fuel": ""},
	"volcanic": {"kind": "lava", "name": "molten sulfur and lava", "cover": 0.05, "col": "#ff8a2a", "deep": "#8a2a0a", "fuel": ""},
}

const CRATERED := ["rock", "carbon", "iron", "desert", "diamond"]

static func liquid(b: Dictionary) -> Dictionary:
	var w := String(b.get("world", ""))
	if not LIQUIDS.has(w):
		return {}
	if w == "super_earth":
		# water stays liquid only between its freezing and boiling points (about 0–100 °C near 1 bar)
		var mid := (float(b.get("temp_min_c", 0)) + float(b.get("temp_max_c", 0))) * 0.5
		if mid < 0.0 or mid > 100.0 or float(b.get("pressure_bar", 0.0)) < 0.01:
			return {}
	return LIQUIDS[w]

static func _quantiles(b: Dictionary) -> PackedFloat32Array:
	# the world's height map sorted, so "cover 30%" becomes a real sea level
	var id := String(b["id"])
	if not _sea_cache.has(id):
		var hm: PackedFloat32Array = _gal().height_map(id, 96, 48)
		var arr := Array(hm)
		arr.sort()
		_sea_cache[id] = PackedFloat32Array(arr)
	return _sea_cache[id]

static func q(b: Dictionary, f: float) -> float:
	var s := _quantiles(b)
	return s[clampi(int(f * (s.size() - 1)), 0, s.size() - 1)]

static func sea_level(b: Dictionary) -> float:
	var l := liquid(b)
	return q(b, float(l["cover"])) if not l.is_empty() else -1.0

static func site_h(b: Dictionary, site: Vector2) -> float:
	return _gal().site_height(String(b["id"]), site)

static func liquid_at(b: Dictionary, site: Vector2) -> bool:
	var l := liquid(b)
	if l.is_empty():
		return false
	var sea := sea_level(b)
	# Titan's lakes gather near the poles: the sea rises there
	if String(b.get("world", "")) == "hazy":
		var pole := minf(site.y, 1.0 - site.y)
		sea += clampf((0.18 - pole) / 0.18, 0.0, 1.0) * 0.08
	return site_h(b, site) < sea

const LAPSE_C_PER_KM := 6.5      # air cools about 6.5 °C for every km you climb (on Earth)
const ICE_WORLDS := ["ice_shell", "geyser"]
const VOLCANIC := ["volcanic", "lava"]

static func alt_m(h: float) -> float:
	# map height (0..1) as metres, the same scale the orbit map shows
	return (h - 0.5) * 8000.0

static func datum_h(b: Dictionary) -> float:
	# "sea level" for heights: the real sea where there is one, else the middle height
	var sl := sea_level(b)
	return sl if sl >= 0.0 else q(b, 0.5)

static func lat_deg(site: Vector2) -> float:
	return (0.5 - site.y) * 180.0

static func lat_temp_c(b: Dictionary, lat: float) -> float:
	# warmest at the equator, coldest at the poles (sunlight comes in lower)
	var tmin := float(b.get("temp_min_c", 0.0))
	var tmax := float(b.get("temp_max_c", 0.0))
	return tmin + (tmax - tmin) * (0.25 + 0.55 * pow(cos(deg_to_rad(absf(lat))), 0.8))

static func site_temp_c(b: Dictionary, site: Vector2, h: float = -99.0) -> float:
	# T = T(latitude) − lapse rate × height above sea level (only where there is air to cool)
	if h < -50.0:
		h = site_h(b, site)
	var t := lat_temp_c(b, lat_deg(site))
	if float(b.get("pressure_bar", 0.0)) > 0.01:
		t -= LAPSE_C_PER_KM * maxf(alt_m(h) - alt_m(datum_h(b)), 0.0) / 1000.0
	return t

static func has_water(b: Dictionary) -> bool:
	# can ice gather here as glaciers? needs water and enough air to move it as snow
	var l := liquid(b)
	return (not l.is_empty() and String(l["kind"]) == "water") or bool(b.get("ice_caps", false)) \
		or (bool(b.get("polar_ice", false)) and float(b.get("pressure_bar", 0.0)) > 0.001)

static func _ring(b: Dictionary, site: Vector2, r: float) -> Vector2:
	# heights round a circle: x = average, y = lowest
	var tot := 0.0
	var lo := 9.0
	for k in 8:
		var v := site_h(b, site + Vector2.from_angle(k * TAU / 8.0) * Vector2(r, r * 2.0))
		tot += v
		lo = minf(lo, v)
	return Vector2(tot / 8.0, lo)

static func _near_liquid(b: Dictionary, site: Vector2, r: float) -> bool:
	for k in 8:
		if liquid_at(b, site + Vector2.from_angle(k * TAU / 8.0) * Vector2(r, r * 2.0)):
			return true
	return false

static func classify(b: Dictionary, site: Vector2) -> Dictionary:
	# {cls, name, rough (landing), amp (m), ore (deposit multiplier), grip (wheels), text}
	var w := String(b.get("world", ""))
	var h := site_h(b, site)
	var dx := absf(site_h(b, site + Vector2(0.006, 0)) - site_h(b, site - Vector2(0.006, 0)))
	var dy := absf(site_h(b, site + Vector2(0, 0.006)) - site_h(b, site - Vector2(0, 0.006)))
	var slope := dx + dy
	var l := liquid(b)
	var wet_world := not l.is_empty() and String(l["kind"]) != "lava"
	var spread := maxf(q(b, 0.9) - q(b, 0.1), 0.001)
	var ring := _ring(b, site, 0.02)
	var temp := site_temp_c(b, site, h)
	var polar: bool = site.y < 0.15 or site.y > 0.85
	var cls := "plains"
	if liquid_at(b, site):
		cls = "sea"
	elif not l.is_empty() and (liquid_at(b, site + Vector2(0.012, 0)) or liquid_at(b, site - Vector2(0.012, 0)) \
			or liquid_at(b, site + Vector2(0, 0.012)) or liquid_at(b, site - Vector2(0, 0.012))):
		cls = "shore"
	elif wet_world and h < _ring(b, site, 0.012).y and h < q(b, 0.7):
		cls = "lake"            # a hollow lower than everything round it fills with liquid
	elif wet_world and h < sea_level(b) + spread * 0.15 and slope < spread * 0.2 and _near_liquid(b, site, 0.05):
		cls = "delta"           # flat low ground where a river reaches the sea and drops its mud
	elif has_water(b) and not w in ICE_WORLDS and temp < -12.0 and (polar or (h > q(b, 0.8) and float(b.get("pressure_bar", 0.0)) > 0.1)):
		cls = "glacier"
	elif (w in VOLCANIC or float(b.get("geo", 0.0)) >= 0.8) and h > q(b, 0.82):
		cls = "volcano"
	elif ring.x - h > spread * 0.24 and h < q(b, 0.7):
		cls = "canyon"          # a narrow cut far below the ground on either side
	elif h > q(b, 0.72) and slope < spread * 0.07:
		cls = "plateau"         # high and flat: a table of land with cliffs round it
	elif h > q(b, 0.9):
		cls = "mountains"
	elif h > q(b, 0.7) or slope > 0.05:
		cls = "hills"
	elif h < q(b, 0.25):
		cls = "valley"
	elif w == "desert" and float(b.get("pressure_bar", 0.0)) > 0.001 and h < q(b, 0.55) and not polar:
		cls = "dunes"           # wind piles loose sand into ridges
	var out := {"cls": cls, "liquid": l, "h": h, "slope": slope, "temp_c": temp, "grip": 1.0}
	match cls:
		"sea":
			out.merge({"name": "%s sea" % String(l["name"]).capitalize(), "rough": 0.0, "amp": 0.0, "ore": 0.0,
				"text": "Open %s. The lander cannot set down here." % l["name"]}, true)
		"shore":
			out.merge({"name": "Shoreline", "rough": 0.6, "amp": 5.0, "ore": 1.2,
				"text": "Flat ground by the %s.%s Salts are left where liquid dried." % [l["name"],
					" The rover can pump it as fuel." if String(l["fuel"]) != "" else " Keep the rover out of it!"]}, true)
		"lake":
			out.merge({"name": "Crater lake" if w in CRATERED else "Lake basin", "rough": 0.7, "amp": 7.0, "ore": 1.2,
				"text": "A hollow with no way out: %s collects here. As it dries, salts are left round the edge." % l["name"]}, true)
		"delta":
			out.merge({"name": "River delta", "rough": 0.5, "amp": 3.0, "ore": 1.3,
				"text": "The river slows as it meets the %s and drops its load: fans of mud, sand and heavy grains." % l["name"]}, true)
		"glacier":
			out.merge({"name": "Ice cap" if polar else "Glacier", "rough": 0.9, "amp": 10.0, "ore": 0.6, "grip": 0.55,
				"text": "Snow that never melts packs into ice (%d °C here). It flows downhill very slowly. Slippery!" % int(temp)}, true)
		"volcano":
			out.merge({"name": "Volcano caldera", "rough": 1.4, "amp": 22.0, "ore": 1.5,
				"text": "A cone built by eruptions, with a collapsed crater at the top. Fresh rock, sulfur and metal ores."}, true)
		"canyon":
			out.merge({"name": "Canyon", "rough": 1.3, "amp": 6.0, "ore": 1.45,
				"text": "A deep, narrow cut. The walls show rock layers: the deeper the layer, the older it is."}, true)
		"plateau":
			out.merge({"name": "Plateau", "rough": 0.6, "amp": 4.0, "ore": 1.0,
				"text": "High, flat tableland with cliff edges: a safe landing up high (%d m)." % int(alt_m(h))}, true)
		"dunes":
			out.merge({"name": "Sand dunes", "rough": 0.8, "amp": 6.0, "ore": 0.7, "grip": 0.6,
				"text": "Wind heaps loose sand into ridges, gentle on the windward side, steep behind. Soft: wheels sink."}, true)
		"mountains":
			out.merge({"name": "Mountains", "rough": 1.6, "amp": 34.0, "ore": 1.6,
				"text": "Steep, broken rock: hard to land and drive, but ore lies exposed in the cliffs."}, true)
		"hills":
			out.merge({"name": "Ridged ice" if w in ICE_WORLDS else "Hills", "rough": 1.2, "amp": 16.0, "ore": 1.25,
				"text": "Rolling slopes. Climbing them takes grip: steep sides need tracks or jets."}, true)
		"valley":
			var wet := wet_world
			out.merge({"name": "River valley" if wet else ("Dry river bed" if w == "desert" else ("Lava channel" if w in VOLCANIC else "Lowland basin")),
				"rough": 0.8, "amp": 9.0, "ore": 1.15,
				"text": ("A river of %s winds through it. " % l["name"] if wet else "") + "Low ground collects ore washed down from the highlands."}, true)
		_:
			var nm := "Plains"
			if w in CRATERED: nm = "Cratered plain"
			elif w in VOLCANIC: nm = "Lava plain"
			elif w in ICE_WORLDS: nm = "Ice plain"
			out.merge({"name": nm, "rough": 0.7, "amp": 5.0, "ore": 0.8,
				"text": "Flat and safe: an easy landing, easy driving, but less ore on show."}, true)
	return out

# --- the rover's patch of ground ------------------------------------------------
# Two sorts of map (owner, 23 Dec). A small world is drawn whole, as a Mercator-like map that joins up east to
# west: drive far enough and you come back round to the lander. A big world is far too wide for that, so you get
# one landing area with real edges (cliffs behind, a sheer drop in front); for more ore, land somewhere else.

const SMALL_M := 1.0e6                 # radius (m): worlds smaller than this are drawn whole
const CLIFF := 20.0                    # m: how wide the cliffs are, round the edge of a map
const RIM := 33.0                      # m: the TV stops this far from the edge, at the foot of the cliffs

static func whole(b: Dictionary) -> bool:
	return float(b.get("radius_m", 1.0e9)) < SMALL_M and bool(b.get("landable", true)) and liquid(b).is_empty()

static func site_grid(b: Dictionary, site: Vector2) -> Dictionary:
	return world_grid(b, site) if whole(b) else local_grid(b, site)

## edges nothing can drive over: the ground climbs into cliffs at the back and falls away in front, so the
## cliffs never hide the TV. round: the map joins up east to west, so only north and south have edges
static func _edges(hgt: PackedFloat32Array, n: int, tile: float, round_: bool, sd: int) -> void:
	var nz := FastNoiseLite.new()
	nz.seed = sd
	nz.frequency = 0.16
	var r := CLIFF / tile
	var from := hgt.duplicate()
	var q := int(ceil(r + 0.6))             # the cliffs carry on from the last ground you can drive on
	for j in n + 1:
		for i in n + 1:
			var crag := 1.0 + 0.35 * nz.get_noise_2d(i, j) if not round_ else 1.0 + 0.35 * nz.get_noise_3d(cos(TAU * i / n) * n / TAU, sin(TAU * i / n) * n / TAU, j)
			var back := float(j) if round_ else float(mini(i, j))
			var front := float(n - j) if round_ else float(n - maxi(i, j))
			var up := 1.0 - smoothstep(r - 1.6, r + 0.6, back)
			var down := 1.0 - smoothstep(r - 2.0, r + 0.1, front)
			hgt[j * (n + 1) + i] = from[clampi(j, q, n - q) * (n + 1) + (i if round_ else clampi(i, q, n - q))] + (up * 34.0 - down * 70.0) * crag

## the whole of a small world: heights from the same map you saw from orbit, x = longitude, y = latitude
static func world_grid(b: Dictionary, site: Vector2, n: int = 80, tile: float = 8.0) -> Dictionary:
	var info := classify(b, site)
	var cls := String(info["cls"])
	var w := String(b.get("world", ""))
	var id := String(b["id"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + "|whole")
	var nz := FastNoiseLite.new()
	nz.seed = rng.randi()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.fractal_octaves = 4
	nz.frequency = 0.045
	var hm: PackedFloat32Array = _gal().height_map(id, n, n)
	var hgt := PackedFloat32Array()
	hgt.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n:
			var a := TAU * i / n
			hgt[j * (n + 1) + i] = (hm[mini(j, n - 1) * n + i] - 0.5) * 48.0 + nz.get_noise_3d(cos(a) * n / TAU, sin(a) * n / TAU, j) * 5.0
	# the lander stands at the very spot picked on the orbital map (kept off the poles)
	var c := Vector2(int(fposmod(site.x, 1.0) * n), clampi(int(site.y * n), 12, n - 12))
	var dir := Vector2.from_angle(float(hash("%s|%d|%d" % [id, int(c.x), int(c.y)]) % 628) / 100.0)
	var feature := Vector2(c.x + dir.x * 14.0, clampf(c.y + dir.y * 14.0, 10.0, n - 10.0))
	for j in n + 1:
		for i in n:
			var p := Vector2(wrapf(i - c.x, -n * 0.5, n * 0.5), j - c.y)
			var env := 1.0 - smoothstep(15.0, 26.0, p.length())
			if env <= 0.0:
				continue
			var k0 := j * (n + 1) + i
			var along := p.dot(dir)
			var across := p.dot(dir.orthogonal())
			match cls:
				"canyon":
					var half := 5.0 + sin(along * 0.12)
					var raw := smoothstep(half, half + 6.0, absf(across)) * 48.0
					hgt[k0] += (floor(raw / LAYER_M) * LAYER_M + fmod(raw, LAYER_M) * 0.25) * env
				"plateau":
					var edge := 11.0 + sin(across * 0.15) * 2.0
					hgt[k0] += (1.0 - smoothstep(edge, edge + 2.5, p.length())) * 26.0
				"valley":
					hgt[k0] -= 12.0 * env
				"mountains":
					var v := 1.0 - absf(nz.get_noise_2d(p.x * 0.8 + 400.0, p.y * 0.8)) * 2.0
					hgt[k0] += (v * v * 1.4 - 0.3) * 30.0 * env
				"glacier":
					if absf(fposmod(along + sin(across * 0.3) * 1.5, 6.0) - 3.0) < 0.5 and p.length() > 6.5:
						hgt[k0] -= 5.0 * env
				"volcano":
					var d := Vector2(wrapf(i - feature.x, -n * 0.5, n * 0.5), j - feature.y).length()
					hgt[k0] += maxf(0.0, 1.0 - d / 14.0) * 55.0
					if d < 5.0:
						hgt[k0] -= (1.0 - pow(d / 5.0, 2.0)) * 24.0
	# craters: small airless worlds are covered in them. The same ones every time you land
	var holes: Array = []
	for k in 22:
		holes.append([Vector2(rng.randf_range(0, n), rng.randf_range(5, n - 5)), rng.randf_range(2.5, 7.5)])
	for hole in holes:
		var cc: Vector2 = hole[0]
		var r: float = hole[1]
		if Vector2(wrapf(cc.x - c.x, -n * 0.5, n * 0.5), cc.y - c.y).length() < 7.0 + r:
			continue                          # (nobody lands in one)
		for j in range(maxi(0, int(cc.y - r * 1.7)), mini(n, int(cc.y + r * 1.7)) + 1):
			for q in range(int(cc.x - r * 1.7), int(cc.x + r * 1.7) + 1):
				var d := Vector2(q, j).distance_to(cc) / r
				if d < 1.6:
					var k0 := j * (n + 1) + posmod(q, n)
					hgt[k0] += -r * 0.9 * (1.0 - d * d) if d < 1.0 else maxf(r * 0.45 * (1.0 - absf(d - 1.15) / 0.45), 0.0)
	for j in n + 1:
		hgt[j * (n + 1) + n] = hgt[j * (n + 1)]      # east meets west
	var pad := hgt[int(c.y) * (n + 1) + int(c.x)]
	for j in n + 1:
		for i in n + 1:
			var d := Vector2(wrapf(i - c.x, -n * 0.5, n * 0.5), j - c.y).length()
			if d < 6.0:
				var k0 := j * (n + 1) + i
				hgt[k0] = lerpf(hgt[k0], pad, clampf((6.0 - d) / 3.0, 0.0, 1.0))
	_edges(hgt, n, tile, true, hash(id) & 0xffff)
	var boulders: Array = []
	for k in 34:
		var p := Vector2(rng.randf_range(0, n), rng.randf_range(4, n - 4))
		if Vector2(wrapf(p.x - c.x, -n * 0.5, n * 0.5), p.y - c.y).length() < 7.0:
			continue
		boulders.append({"p": p * tile, "r": rng.randf_range(1.2, 2.8), "hp": 3.0, "seed": rng.randi()})
	return {"n": n, "tile": tile, "h": hgt, "sea": -1.0e9, "liquid": {}, "info": info, "boulders": boulders, "size": n * tile, "pad": pad, "dir": dir,
		"biome": {}, "tufts": [], "world": w, "chan": PackedFloat32Array(), "caldera": feature * tile if cls == "volcano" else Vector2(-1, -1), "lava_pool": false,
		"wrap": true, "lander": c * tile}

static func local_grid(b: Dictionary, site: Vector2, n: int = 64, tile: float = 8.0) -> Dictionary:
	var info := classify(b, site)
	var cls := String(info["cls"])
	if cls == "sea":            # never happens in play (LAND is blocked), but stay safe
		cls = "shore"
		info["cls"] = "shore"
	var w := String(b.get("world", ""))
	var amp := float(info["amp"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|grid|%d|%d" % [b["id"], int(site.x * 1000.0), int(site.y * 1000.0)])
	var nz := FastNoiseLite.new()
	nz.seed = rng.randi()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.fractal_octaves = 4
	nz.frequency = 0.045 if cls != "mountains" else 0.035
	var hgt := PackedFloat32Array()
	hgt.resize((n + 1) * (n + 1))
	var c := Vector2(n, n) * 0.5
	var dir := Vector2.from_angle(rng.randf() * TAU)
	for j in n + 1:
		for i in n + 1:
			var v := nz.get_noise_2d(i, j)
			if cls == "mountains":
				v = 1.0 - absf(v) * 2.0           # sharp ridges
				v = v * v * 1.4 - 0.3
			var hh := v * amp
			if cls == "shore":                 # the ground slopes down into the liquid
				hh += (Vector2(i, j) - c).dot(dir) / n * 40.0
			hgt[j * (n + 1) + i] = hh
	var perp0 := dir.orthogonal()
	var chan := PackedFloat32Array()       # 1 along a delta's river channels (they run towards the sea, -dir)
	chan.resize((n + 1) * (n + 1))
	var feature := c + dir * 15.0          # where a cone or lake sits, off the landing pad
	for j in n + 1:
		for i in n + 1:
			var p := Vector2(i, j) - c
			var along := p.dot(dir)
			var across := p.dot(perp0)
			var k0 := j * (n + 1) + i
			match cls:
				"plateau":
					# flat tableland; past the edge the ground falls away down a cliff
					var edge := 11.0 + sin(across * 0.15) * 2.0
					hgt[k0] -= smoothstep(edge, edge + 2.5, along) * 42.0
				"canyon":
					# a narrow floor between steep walls; the canyon runs along dir
					# stepped walls: hard layers stand as cliffs, soft ones weather back into ledges
					var half := 5.0 + sin(along * 0.12) * 1.0
					var raw := smoothstep(half, half + 6.0, absf(across)) * 48.0
					hgt[k0] += floor(raw / LAYER_M) * LAYER_M + fmod(raw, LAYER_M) * 0.25
				"dunes":
					# wind ridges: a long gentle windward slope, a short steep slip face
					var f := fposmod(along / 5.0 + sin(across * 0.21) * 0.35, 1.0)
					var prof := f / 0.75 if f < 0.75 else (1.0 - f) / 0.25
					hgt[k0] = hgt[k0] * 0.3 + prof * 9.0
				"glacier":
					# smooth ice with crevasses across the way it flows
					var cr := absf(fposmod(along + sin(across * 0.3) * 1.5, 6.0) - 3.0)
					if cr < 0.5 and Vector2(i, j).distance_to(c) > 6.5:
						hgt[k0] -= 5.0
				"volcano":
					# a cone with a collapsed crater (caldera) at the top
					var d := Vector2(i, j).distance_to(feature)
					hgt[k0] += maxf(0.0, 1.0 - d / 22.0) * 70.0
					if d < 6.0:
						hgt[k0] -= (1.0 - pow(d / 6.0, 2.0)) * 30.0
				"lake":
					var dl := Vector2(i, j).distance_to(c + dir.rotated(1.2) * 10.0) / 8.0
					if dl < 1.0:
						hgt[k0] -= pow(1.0 - dl, 1.5) * 16.0
				"delta":
					# channels fan out across a gentle slope towards the sea
					hgt[k0] = hgt[k0] * 0.5 + along / n * 18.0
					for fan in [-0.5, 0.0, 0.5]:
						var fd := (-dir).rotated(fan)      # downhill, towards the sea
						var a2 := p.dot(fd)
						var x2 := absf(p.dot(fd.orthogonal()) - sin(a2 * 0.25) * 2.0)
						if a2 > 4.0 and x2 < 1.6:
							hgt[k0] -= (1.0 - x2 / 1.6) * 3.0
						if a2 > 3.0:
							chan[k0] = maxf(chan[k0], 1.0 - smoothstep(1.2, 2.8, x2))
	# river or lava channel through valleys (kept off the landing pad)
	var river := cls == "valley"
	if river:
		var perp := dir.orthogonal()
		var off := rng.randf_range(10.0, 16.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		for j in n + 1:
			for i in n + 1:
				var p := Vector2(i, j) - c
				var along := p.dot(dir)
				var across := p.dot(perp) - off - sin(along * 0.18) * 4.0
				var k := clampf(1.0 - absf(across) / 4.5, 0.0, 1.0)
				hgt[j * (n + 1) + i] -= k * k * 12.0
	# impact craters on airless or thin-aired worlds
	if w in CRATERED or (w in ["ice_shell"] and cls != "hills"):
		for k in rng.randi_range(3, 7):
			var cc := Vector2(rng.randf_range(4, n - 4), rng.randf_range(4, n - 4))
			if cc.distance_to(c) < 7.0:
				continue
			var r := rng.randf_range(3.0, 8.0)
			for j in n + 1:
				for i in n + 1:
					var d := Vector2(i, j).distance_to(cc) / r
					if d < 1.6:
						var dh := -r * 1.4 * (1.0 - d * d) if d < 1.0 else r * 0.9 * (1.0 - absf(d - 1.15) / 0.45)
						hgt[j * (n + 1) + i] += maxf(dh, -r * 1.4) if d < 1.0 else maxf(dh, 0.0)
	# the lander came down on a flat patch: level it
	var pad := hgt[int(c.y) * (n + 1) + int(c.x)]
	for j in n + 1:
		for i in n + 1:
			var d := Vector2(i, j).distance_to(c)
			if d < 6.0:
				var k := clampf((6.0 - d) / 3.0, 0.0, 1.0)
				hgt[j * (n + 1) + i] = lerpf(hgt[j * (n + 1) + i], pad, k)
	# liquid level
	var sea := -1.0e9
	var l: Dictionary = info["liquid"]
	if not l.is_empty() and cls in ["shore", "delta"]:
		var arr := Array(hgt)
		arr.sort()
		sea = minf(arr[int(arr.size() * (0.38 if cls == "shore" else 0.46))], pad - (3.0 if cls == "shore" else 1.2))
	elif not l.is_empty() and cls == "lake":
		sea = pad - 2.5

	elif not l.is_empty() and river:
		sea = pad - 7.0
	elif w == "volcanic" and river:
		sea = pad - 7.0
	_edges(hgt, n, tile, false, hash(b["id"]) & 0xffff)
	# boulders: more on rough ground
	var boulders: Array = []
	var nb := int({"mountains": 26, "hills": 18, "valley": 10, "shore": 6, "canyon": 14, "volcano": 16, "dunes": 2, "glacier": 4, "delta": 3, "lake": 6, "plateau": 8}.get(cls, 9))
	for k in nb:
		var p := Vector2(rng.randf_range(2, n - 2), rng.randf_range(2, n - 2))
		if p.distance_to(c) < 7.0:
			continue
		if _h(hgt, n, p.x, p.y) < sea + 0.5:
			continue
		boulders.append({"p": p * tile, "r": rng.randf_range(1.2, 2.8) * (1.3 if cls == "mountains" else 1.0), "hp": 3.0, "seed": rng.randi()})
	# plants: trees and shrubs stand where the biome grows them (trees block the rover)
	var bio := biome(b, site, info)
	var tufts: Array = []
	if not bio.is_empty() and String(bio["plant"]) != "":
		var kind := String(bio["plant"])
		var alien := bool(b.get("life", false)) or not w in ["garden", "super_earth"]     # alien life: alien plants
		var solid := kind in ["conifer", "broadleaf", "jungle", "acacia", "cactus"]
		# trees grow in groves with clearings between: a noise mask says where
		var grove := FastNoiseLite.new()
		grove.seed = rng.randi()
		grove.frequency = 0.08
		for k in int(bio["n"]) * 2:
			var p := Vector2(rng.randf_range(1, n - 1), rng.randf_range(1, n - 1))
			# closed canopy inside the groves, open clearings between them
			if grove.get_noise_2d(p.x, p.y) < (0.0 if solid else -0.3):
				continue
			if p.distance_to(c) < 7.5 or _h(hgt, n, p.x, p.y) < sea + 0.3:
				continue
			var pk := plant_kind(kind, alien, rng)
			if solid:
				boulders.append({"p": p * tile, "r": rng.randf_range(2.0, 3.2) * (1.3 if kind == "jungle" else (0.7 if kind == "cactus" else 1.0)), "hp": 4.0, "seed": rng.randi(),
					"plant": pk, "d": plant_size(pk, rng), "v": rng.randi_range(0, 7), "rot": rng.randf() * TAU})
			else:
				tufts.append({"p": p * tile, "kind": pk, "s": rng.randf_range(0.7, 1.3), "d": plant_size(pk, rng), "v": rng.randi_range(0, 7), "rot": rng.randf() * TAU})
		if kind == "acacia":
			# savanna: grass between the scattered trees
			for k in int(bio["n"]) * 4:
				var p := Vector2(rng.randf_range(1, n - 1), rng.randf_range(1, n - 1))
				if p.distance_to(c) < 7.5 or _h(hgt, n, p.x, p.y) < sea + 0.3:
					continue
				var gk := "alien" if alien else "grass"
				tufts.append({"p": p * tile, "kind": gk, "s": 1.0, "d": plant_size(gk, rng) * (0.5 if alien else 1.0), "v": rng.randi_range(0, 7), "rot": rng.randf() * TAU})
	if not bio.is_empty() and String(bio["plant"]) in ["grass", "acacia"]:
		# grassland and savanna: a denser sward, 1.5 more grass tufts for every one so far
		var ng := 0
		for tu in tufts:
			if tu["kind"] in ["grass", "alien"]:
				ng += 1
		var gk := "alien" if (bool(b.get("life", false)) or not w in ["garden", "super_earth"]) else "grass"
		for k in int(ng * 1.5):
			var p := Vector2(rng.randf_range(1, n - 1), rng.randf_range(1, n - 1))
			if p.distance_to(c) < 7.5 or _h(hgt, n, p.x, p.y) < sea + 0.3:
				continue
			tufts.append({"p": p * tile, "kind": gk, "s": 1.0, "d": plant_size(gk, rng) * (0.5 if gk == "alien" else 1.0), "v": rng.randi_range(0, 7), "rot": rng.randf() * TAU})
	for tu in tufts:                        # ground height, so drawing needs no lookups
		tu["z"] = _h(hgt, n, Vector2(tu["p"]).x / tile, Vector2(tu["p"]).y / tile)
	if cls in ["dunes", "glacier"]:
		for k in 260:
			var p := Vector2(rng.randf_range(1, n - 1), rng.randf_range(1, n - 1))
			if p.distance_to(c) > 6.5:
				tufts.append({"p": p * tile, "kind": "ripple" if cls == "dunes" else "sastrugi", "s": rng.randf_range(0.7, 1.4)})
	return {"n": n, "tile": tile, "h": hgt, "sea": sea, "liquid": l, "info": info, "boulders": boulders,
		"size": n * tile, "pad": pad, "dir": dir, "biome": bio, "tufts": tufts, "world": w, "chan": chan,
		"caldera": feature * tile if cls == "volcano" else Vector2(-1, -1), "lava_pool": cls == "volcano" and not l.is_empty(),
		"wrap": false, "lander": c * tile}

# --- colour and science of the ground --------------------------------------------

const STRATA := [Color(0.93, 0.78, 0.6), Color(0.68, 0.38, 0.26), Color(0.86, 0.66, 0.45), Color(0.55, 0.36, 0.3), Color(0.95, 0.88, 0.74)]
const LAYER_M := 6.0                   # each rock layer in a canyon wall is about 6 m thick
const SEDIMENT_M_PER_MYR := 20.0       # sediment builds up about 2 cm every thousand years

static func tint(g: Dictionary, hh: float) -> Color:
	# a colour to blend the ground towards at height hh (m); alpha is how strongly:
	# canyon rock layers, glacier ice, wind-blown sand, dark lava rock
	match String(g["info"]["cls"]):
		"canyon":
			var k := int(floor((hh - float(g["pad"])) / LAYER_M))
			var band: Color = STRATA[posmod(k, STRATA.size())]
			return Color(band.r, band.g, band.b, 0.8 if hh > float(g["pad"]) + 2.0 else 0.0)
		"volcano":
			return Color(0.22, 0.19, 0.18, 0.55 * (1.0 - clampf((hh - float(g["pad"])) / 70.0, 0.0, 1.0)))
	return Color(1, 1, 1, 0)

static func paint_blend(g: Dictionary) -> Color:
	# a colour washed over the ground painting itself (alpha = how much): ice and sand
	match String(g["info"]["cls"]):
		"glacier": return Color(0.88, 0.94, 1.0, 0.7)
		"dunes": return Color(0.9, 0.72, 0.45, 0.35)
	var bio: Dictionary = g.get("biome", {})
	if not bio.is_empty() and float(bio["wa"]) > 0.0:
		var wc := Color(String(bio["wash"]))
		return Color(wc.r, wc.g, wc.b, float(bio["wa"]))
	return Color(0, 0, 0, 0)

static func layer_age_myr(g: Dictionary, hh: float) -> float:
	# law of superposition: lower layers were laid down first. The canyon's rim is about
	# 48 m above the floor; a layer d metres below the rim is d ÷ rate old
	var rim := float(g["pad"]) + 48.0
	return maxf(rim - hh, 0.0) / SEDIMENT_M_PER_MYR

static func _h(hgt: PackedFloat32Array, n: int, fi: float, fj: float) -> float:
	fi = clampf(fi, 0.0, n - 0.001)
	fj = clampf(fj, 0.0, n - 0.001)
	var i := int(fi)
	var j := int(fj)
	var u := fi - i
	var v := fj - j
	var a := hgt[j * (n + 1) + i]
	var bb := hgt[j * (n + 1) + i + 1]
	var cc := hgt[(j + 1) * (n + 1) + i]
	var d := hgt[(j + 1) * (n + 1) + i + 1]
	return lerpf(lerpf(a, bb, u), lerpf(cc, d, u), v)

static func ground(g: Dictionary, p: Vector2) -> float:
	# height of the solid ground (m) at world point p (m)
	if g.get("wrap", false):
		p.x = fposmod(p.x, float(g["size"]))
	return _h(g["h"], int(g["n"]), p.x / float(g["tile"]), p.y / float(g["tile"]))

static func surface(g: Dictionary, p: Vector2) -> float:
	# what you stand or float on: ground or the top of the liquid
	return maxf(ground(g, p), float(g["sea"]))

static func wet(g: Dictionary, p: Vector2) -> bool:
	return ground(g, p) < float(g["sea"])

static func slope_vec(g: Dictionary, p: Vector2) -> Vector2:
	# uphill gradient (rise per metre) in x and y
	var e := 1.5
	return Vector2(ground(g, p + Vector2(e, 0)) - ground(g, p - Vector2(e, 0)),
		ground(g, p + Vector2(0, e)) - ground(g, p - Vector2(0, e))) / (2.0 * e)

# --- biomes: the Whittaker chart ----------------------------------------------------
# Which plants grow depends mostly on two things: how warm it is (mean °C) and how wet.
# Warmth falls with latitude and with height; wetness is highest near water and in the
# rainy belts (the equator and about 60°), lowest in the dry belts near 30° and at the poles.

const BIOMES := {
	"ice": {"name": "Ice sheet", "col": "#e8f0f8", "plant": "", "n": 0, "wash": "#e8f0ff", "wa": 0.0},
	"tundra": {"name": "Tundra", "col": "#9aa58a", "plant": "moss", "n": 300, "wash": "#a4ad8a", "wa": 0.4},
	"taiga": {"name": "Boreal forest (taiga)", "col": "#2f5a3e", "plant": "conifer", "n": 560, "wash": "#4c6b46", "wa": 0.4},
	"cold_desert": {"name": "Cold desert", "col": "#b8a888", "plant": "shrub", "n": 90, "wash": "#c0ae88", "wa": 0.55},
	"grassland": {"name": "Temperate grassland", "col": "#9cb35a", "plant": "grass", "n": 520, "wash": "#93ad55", "wa": 0.45},
	"shrubland": {"name": "Shrubland", "col": "#8f9a58", "plant": "shrub", "n": 220, "wash": "#9a9a62", "wa": 0.45},
	"forest": {"name": "Temperate forest", "col": "#3f7a3a", "plant": "broadleaf", "n": 700, "wash": "#557f45", "wa": 0.45},
	"temperate_rain": {"name": "Temperate rainforest", "col": "#2d6a4a", "plant": "conifer", "n": 760, "wash": "#3f6f4c", "wa": 0.5},
	"hot_desert": {"name": "Hot desert", "col": "#dcc08a", "plant": "cactus", "n": 45, "wash": "#e0c48c", "wa": 0.65},
	"savanna": {"name": "Savanna", "col": "#b9b45a", "plant": "acacia", "n": 70, "wash": "#b8ad60", "wa": 0.5},
	"rainforest": {"name": "Tropical rainforest", "col": "#1f6b32", "plant": "jungle", "n": 800, "wash": "#2f6a38", "wa": 0.55},
	"wetland": {"name": "Wetland", "col": "#4f7f6a", "plant": "reed", "n": 320, "wash": "#55705a", "wa": 0.45},
}

static func has_biomes(b: Dictionary) -> bool:
	# plants need liquid water: garden worlds, wet super-Earths, or any world with life on it
	var l := liquid(b)
	var water := not l.is_empty() and String(l["kind"]) == "water"
	return water and (String(b.get("world", "")) in ["garden", "super_earth"] or bool(b.get("life", false)))

static func rain_belt(lat: float) -> float:
	# 1 at the equator and near 60°, 0 in the dry belts near 30° and at the poles
	return 0.5 + 0.5 * cos(deg_to_rad(absf(lat)) * 6.0)

static func wetness(b: Dictionary, site: Vector2) -> float:
	# near water (0..1) blended with the rain belts
	var near := 0.0
	for k in [[0.02, 1.0], [0.05, 0.7], [0.1, 0.4]]:
		if _near_liquid(b, site, float(k[0])):
			near = float(k[1])
			break
	return clampf(0.55 * near + 0.45 * rain_belt(lat_deg(site)), 0.0, 1.0)

static func biome_id(temp_c: float, wet: float, cls: String = "") -> String:
	if cls in ["delta", "lake"] and temp_c > 0.0:
		return "wetland"
	if temp_c < -12.0 or cls == "glacier":
		return "ice"
	if temp_c < -2.0:
		return "tundra"
	if temp_c < 5.0:
		return "taiga" if wet >= 0.3 else "tundra"
	if temp_c < 18.0:
		if wet < 0.2: return "cold_desert"
		if wet < 0.4: return "grassland"
		if wet < 0.55: return "shrubland"
		if wet < 0.8: return "forest"
		return "temperate_rain"
	if wet < 0.25: return "hot_desert"
	if wet < 0.55: return "savanna"
	return "rainforest"

static func biome(b: Dictionary, site: Vector2, info: Dictionary = {}) -> Dictionary:
	# {} on worlds without plants, else the biome with the numbers that chose it
	if not has_biomes(b):
		return {}
	if info.is_empty():
		info = classify(b, site)
	if String(info["cls"]) == "sea":
		return {}
	var t := float(info["temp_c"])
	var w := wetness(b, site)
	var id := biome_id(t, w, String(info["cls"]))
	var out: Dictionary = BIOMES[id].duplicate()
	out.merge({"id": id, "temp_c": t, "wet": w, "lat": lat_deg(site)}, true)
	return out

# --- where does the water go? -----------------------------------------------------
# Water runs downhill, always to the lowest neighbour. Where a river leaves steep ground
# and the slope suddenly flattens, it slows and drops its heaviest grains first: gold,
# platinum, tin and the dark iron-titanium sands collect there (placer deposits).
# Where water ends in a hollow with no way out and dries up, the salts it carried are
# left behind (evaporites), as on Earth's salt flats and in Mars's old lake beds.

const HEAVY := ["platinum", "nickel_iron", "ilmenite", "iron_oxide", "rare_earths"]

static func flow_path(hm: PackedFloat32Array, w: int, h: int, start: Vector2i, sea: float, steps: int = 900) -> Dictionary:
	# steepest descent on a height map; {pts, end: "sea" | "basin" | "edge", placer: index or -1}
	var pts: Array = [start]
	var p := start
	var drops: Array = []
	var end := "edge"
	for k in steps:
		var here := hm[p.y * w + p.x]
		if here < sea:
			end = "sea"
			break
		var best := p
		var best_h := here
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var q := Vector2i(posmod(p.x + d.x, w), clampi(p.y + d.y, 0, h - 1))
			if hm[q.y * w + q.x] < best_h:
				best_h = hm[q.y * w + q.x]
				best = q
		if best == p:
			end = "basin"
			break
		drops.append(here - best_h)
		p = best
		pts.append(p)
	# the placer: the first place where the drop per step falls to a third of the
	# average over the steep stretch just above it
	var placer := -1
	for i in range(6, drops.size()):
		var above := 0.0
		for j in range(i - 6, i):
			above += float(drops[j])
		above /= 6.0
		if above > 0.0015 and float(drops[i]) < above * 0.33:
			placer = i
			break
	return {"pts": pts, "end": end, "placer": placer}

static func placer_here(b: Dictionary, site: Vector2) -> bool:
	# low ground in a valley, delta or canyon floor, below the land round it: streams meet and slow
	var info := classify(b, site)
	if not String(info["cls"]) in ["valley", "delta", "canyon"]:
		return false
	var l := liquid(b)
	var water_world := (not l.is_empty() and String(l["kind"]) != "lava") or String(b.get("world", "")) == "desert"
	var spread := maxf(q(b, 0.9) - q(b, 0.1), 0.001)
	return water_world and _ring(b, site, 0.03).x - float(info["h"]) > spread * 0.04

static func evaporite_here(b: Dictionary, site: Vector2) -> String:
	# a dried-out hollow: the mineral left behind, or "" if none
	var info := classify(b, site)
	var cls := String(info["cls"])
	var w := String(b.get("world", ""))
	var air := float(b.get("pressure_bar", 0.0)) > 0.001
	if not air:
		return ""
	var closed := float(info["h"]) < _ring(b, site, 0.02).y
	if cls == "lake" or (closed and cls in ["valley", "plains", "dunes"] and (w in ["desert", "garden", "super_earth", "hazy"])):
		return "hydrocarbons" if w == "hazy" else "sulfate_salts"
	return ""


# --- plants: which sprite, and how big ----------------------------------------------
# Sizes are the width of the plant seen from above, in metres.

const PLANT_M := {"conifer": [6.0, 10.0], "broadleaf": [8.0, 14.0], "acacia": [10.0, 16.0], "shrub": [1.5, 3.0],
	"grass": [0.5, 1.0], "cactus": [0.5, 2.0], "moss": [0.3, 1.0], "reed": [0.5, 1.5], "jungle": [12.0, 20.0], "alien": [3.0, 8.0]}

static func plant_kind(biome_plant: String, alien: bool, rng: RandomNumberGenerator) -> String:
	# the sprite for a plant of this biome: temperate forests mix in some conifers
	if alien:
		return "alien"
	if biome_plant == "broadleaf" and rng.randf() < 0.25:
		return "conifer"
	return biome_plant

static func plant_size(kind: String, rng: RandomNumberGenerator) -> float:
	var r: Array = PLANT_M.get(kind, [2.0, 4.0])
	return rng.randf_range(float(r[0]), float(r[1]))

# --- painted ground textures ------------------------------------------------------
# Real ground textures laid over the world's own painting where the terrain calls for
# them. Each layer has a weight (0..1) at every grid point; the ground shader blends them.

const TEX_DIR := "res://assets/surface/biome/"
const GROUND_TEX := ["beach", "scree", "volcanic", "salt_flat", "biome", "seabed"]   # "biome": the site's biome texture
const WATER_TEX := ["deep_water", "shallow_water", "river"]
const BIOME_TEX := {"ice": "ice", "tundra": "tundra", "taiga": "taiga", "cold_desert": "cold_desert", "grassland": "grassland",
	"shrubland": "shrubland", "forest": "forest", "temperate_rain": "temperate_rain", "hot_desert": "hot_desert",
	"savanna": "savanna", "rainforest": "rainforest", "wetland": "wetland"}
const TEX_M := 32.0            # metres of ground one texture tile covers
const SCREE_TAN := 0.7         # loose rock piles up on slopes near tan 35°, the angle of repose
const SHALLOW_M := 8.0         # water deeper than this shows the deep-water texture

static func texture_path(id: String) -> String:
	return TEX_DIR + id + ".jpg"

static func biome_texture(biome_id: String) -> String:
	# the ground texture for a biome, or "" if it keeps the world's own painting
	return String(BIOME_TEX.get(biome_id, ""))

static func ground_layers(g: Dictionary, evaporite := "") -> Dictionary:
	# {layers: {layer id: PackedFloat32Array of (n+1)^2 weights}, flow: Vector2, water: bool,
	#  biome_tex: the texture id the "biome" layer shows, or ""}
	# water layers: shallow_water is 1 at the shore and 0 once it is deep; river marks
	# flowing water, whose texture runs along flow (grid directions)
	var n := int(g["n"])
	var tile := float(g["tile"])
	var hg: PackedFloat32Array = g["h"]
	var sea := float(g["sea"])
	var cls := String(g["info"]["cls"])
	var l: Dictionary = g["liquid"]
	var lava := not l.is_empty() and String(l["kind"]) == "lava"
	var has_sea := sea > -1.0e8 and not l.is_empty()
	var bio: Dictionary = g.get("biome", {})
	var btex := biome_texture(String(bio.get("id", "")))
	var w := String(g.get("world", ""))
	var cald: Vector2 = g.get("caldera", Vector2(-1, -1))
	var nz := FastNoiseLite.new()
	nz.seed = 11
	nz.frequency = 0.09
	var out := {}
	for id in GROUND_TEX + WATER_TEX:
		var a := PackedFloat32Array()
		a.resize((n + 1) * (n + 1))
		out[id] = a
	for j in n + 1:
		for i in n + 1:
			var k := j * (n + 1) + i
			var h := hg[k]
			var sx := (hg[j * (n + 1) + mini(i + 1, n)] - hg[j * (n + 1) + maxi(i - 1, 0)]) / (2.0 * tile)
			var sy := (hg[mini(j + 1, n) * (n + 1) + i] - hg[maxi(j - 1, 0) * (n + 1) + i]) / (2.0 * tile)
			var slope := Vector2(sx, sy).length()
			var patch := 0.75 + 0.25 * nz.get_noise_2d(i, j)
			var scree := smoothstep(SCREE_TAN * 0.65, SCREE_TAN * 1.05, slope)
			if cls == "mountains":
				scree = maxf(scree, 0.6 * patch)
			out["scree"][k] = scree
			var volc := 0.0
			if cls == "volcano" and cald.x >= 0.0:
				volc = 1.0 - smoothstep(14.0, 24.0, (Vector2(i, j) * tile).distance_to(cald) / tile)
			if w in VOLCANIC:
				volc = maxf(volc, 0.8)
			out["volcanic"][k] = volc
			if btex != "":
				out["biome"][k] = 0.85 * patch * (1.0 - scree)
			if has_sea and not lava:
				var above := h - sea
				if above < 0.0:
					out["seabed"][k] = 1.0
				# the band just above the water: sand on coasts and river banks,
				# a crust of salt round a lake with no way out
				var band := 1.0 - smoothstep(0.8, 2.4 if cls != "lake" else 4.0, above)
				if above >= -1.0:
					if cls == "lake" and evaporite != "":
						out["salt_flat"][k] = band
					else:
						# deltas are mostly mud: only a little sand on their flats
						out["beach"][k] = band * {"valley": 0.7, "delta": 0.35}.get(cls, 1.0)
				out["shallow_water"][k] = 1.0 - smoothstep(0.5, SHALLOW_M, -above)
				if cls == "valley":
					out["river"][k] = 1.0
				elif cls == "delta":
					out["river"][k] = float(g["chan"][k]) if g.has("chan") else 0.0
			if evaporite != "" and cls != "lake":
				out["salt_flat"][k] = maxf(out["salt_flat"][k], 0.9 * (1.0 - smoothstep(0.08, 0.25, slope)) * patch)
	var flow: Vector2 = g.get("dir", Vector2.RIGHT)
	if cls == "delta":
		flow = -flow                       # delta channels run down to the sea
	return {"layers": out, "flow": flow.normalized(), "water": has_sea and not lava, "biome_tex": btex}
