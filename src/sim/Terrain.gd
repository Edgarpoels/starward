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
		var hm: PackedFloat32Array = GameState.galaxy.height_map(id, 96, 48)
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
	return GameState.galaxy.site_height(String(b["id"]), site)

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

static func classify(b: Dictionary, site: Vector2) -> Dictionary:
	# {cls, name, rough (landing), amp (m), ore (deposit multiplier), text}
	var w := String(b.get("world", ""))
	var h := site_h(b, site)
	var dx := absf(site_h(b, site + Vector2(0.006, 0)) - site_h(b, site - Vector2(0.006, 0)))
	var dy := absf(site_h(b, site + Vector2(0, 0.006)) - site_h(b, site - Vector2(0, 0.006)))
	var slope := dx + dy
	var l := liquid(b)
	var cls := "plains"
	if liquid_at(b, site):
		cls = "sea"
	elif not l.is_empty() and (liquid_at(b, site + Vector2(0.012, 0)) or liquid_at(b, site - Vector2(0.012, 0)) \
			or liquid_at(b, site + Vector2(0, 0.012)) or liquid_at(b, site - Vector2(0, 0.012))):
		cls = "shore"
	elif h > q(b, 0.9):
		cls = "mountains"
	elif h > q(b, 0.7) or slope > 0.05:
		cls = "hills"
	elif h < q(b, 0.25):
		cls = "valley"
	var out := {"cls": cls, "liquid": l, "h": h, "slope": slope}
	match cls:
		"sea":
			out.merge({"name": "%s sea" % String(l["name"]).capitalize(), "rough": 0.0, "amp": 0.0, "ore": 0.0,
				"text": "Open %s. The lander cannot set down here." % l["name"]})
		"shore":
			out.merge({"name": "Shoreline", "rough": 0.6, "amp": 5.0, "ore": 1.2,
				"text": "Flat ground by the %s.%s Salts are left where liquid dried." % [l["name"],
					" The rover can pump it as fuel." if String(l["fuel"]) != "" else " Keep the rover out of it!"]})
		"mountains":
			out.merge({"name": "Mountains", "rough": 1.6, "amp": 34.0, "ore": 1.6,
				"text": "Steep, broken rock: hard to land and drive, but ore lies exposed in the cliffs."})
		"hills":
			out.merge({"name": "Ridged ice" if w in ["ice_shell", "geyser"] else "Hills", "rough": 1.2, "amp": 16.0, "ore": 1.25,
				"text": "Rolling slopes. Climbing them takes grip: steep sides need tracks or jets."})
		"valley":
			var wet := not l.is_empty() and String(l["kind"]) != "lava"
			out.merge({"name": "River valley" if wet else ("Dry river bed" if w == "desert" else ("Lava channel" if w in ["lava", "volcanic"] else "Lowland basin")),
				"rough": 0.8, "amp": 9.0, "ore": 1.15,
				"text": ("A river of %s winds through it. " % l["name"] if wet else "") + "Low ground collects ore washed down from the highlands."})
		_:
			var nm := "Plains"
			if w in CRATERED: nm = "Cratered plain"
			elif w in ["volcanic", "lava"]: nm = "Lava plain"
			elif w in ["ice_shell", "geyser"]: nm = "Ice plain"
			out.merge({"name": nm, "rough": 0.7, "amp": 5.0, "ore": 0.8,
				"text": "Flat and safe: an easy landing, easy driving, but less ore on show."})
	return out

# --- the rover's patch of ground ------------------------------------------------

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
	if not l.is_empty() and cls == "shore":
		var arr := Array(hgt)
		arr.sort()
		sea = minf(arr[int(arr.size() * 0.38)], pad - 3.0)
	elif not l.is_empty() and river:
		sea = pad - 7.0
	elif w == "volcanic" and river:
		sea = pad - 7.0
	# boulders: more on rough ground
	var boulders: Array = []
	var nb := int({"mountains": 26, "hills": 18, "valley": 10, "shore": 6}.get(cls, 9))
	for k in nb:
		var p := Vector2(rng.randf_range(2, n - 2), rng.randf_range(2, n - 2))
		if p.distance_to(c) < 7.0:
			continue
		if _h(hgt, n, p.x, p.y) < sea + 0.5:
			continue
		boulders.append({"p": p * tile, "r": rng.randf_range(1.2, 2.8) * (1.3 if cls == "mountains" else 1.0), "hp": 3.0, "seed": rng.randi()})
	return {"n": n, "tile": tile, "h": hgt, "sea": sea, "liquid": l, "info": info, "boulders": boulders,
		"size": n * tile, "pad": pad}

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
