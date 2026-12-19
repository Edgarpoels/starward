extends RefCounted
## Creatures and artefacts on a world's surface. Living worlds teem; harsh
## worlds may hold a few extremophiles. Drive close to a creature to scan it
## for the bestiary; dangerous ones chase the rover. Some worlds hide an
## artefact that the thermal pulse reveals; drive onto it and press E.

const Data = preload("res://src/sim/Data.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const Ecology = preload("res://src/sim/Ecology.gd")

static var _data := {}
static var _tex := {}

var b: Dictionary
var rng := RandomNumberGenerator.new()
var critters: Array = []      # {sp, p, v, a, scan, done, t}
var artefact := {}            # {id, p, revealed, taken}
var t := 0.0

static func data() -> Dictionary:
	if _data.is_empty():
		_data = Data.load_json("res://src/data/life.json")
	return _data

static func species(id: String) -> Dictionary:
	for f in data()["fauna"]:
		if f["id"] == id:
			return f
	return {}

static func artefact_info(id: String) -> Dictionary:
	for a in data()["artefacts"]:
		if a["id"] == id:
			return a
	return {}

static func sprite(kind: String, cell: int) -> Texture2D:
	var key := "%s_%d" % [kind, cell]
	if not _tex.has(key):
		var p := "res://assets/life/%s.png" % key
		_tex[key] = load(p) if ResourceLoader.exists(p) else null
	return _tex[key]

var area := Vector2(640, 300)
var kd := 1.0     # distance scale (world units per old screen pixel)
var ks := 1.0     # speed scale

var web := {}                 # this site's food web: {biome, levels: [{level, kj, est, species}]}
var env := {}                 # {biome, cls, temp_c, g_rel, area_m2}

func _init(body: Dictionary, seed_key: String, found: Array, world_area := Vector2(640, 300), dist_k := 1.0, speed_k := 1.0, site_env: Dictionary = {}) -> void:
	b = body
	area = world_area
	kd = dist_k
	ks = speed_k
	env = site_env
	rng.seed = hash(seed_key + "|life")
	var world := String(b.get("world", ""))
	var biome := String(env.get("biome", ""))
	var cls := String(env.get("cls", ""))
	var fit := []
	var local := []               # those that fit this biome or landform, not just the world
	for f in data()["fauna"]:
		if world in f["worlds"]:
			fit.append(f)
			if biome in f.get("biomes", []) or cls in f.get("landforms", []):
				local.append(f)
	if not local.is_empty():
		fit = local
	if biome != "" and not fit.is_empty():
		_food_web(fit, biome)
		_place_artefact(found)
		return
	var n := 0
	if b.get("life", false) or world == "garden":
		n = rng.randi_range(3, 5)
	elif not fit.is_empty() and rng.randf() < 0.45:
		n = rng.randi_range(1, 2)
	if fit.is_empty() and b.get("life", false):
		fit = data()["fauna"].slice(0, 3)
	for k in n:
		var f: Dictionary = fit[rng.randi() % fit.size()]
		_spawn(f, Vector2(rng.randf_range(0.1, 0.9) * area.x, rng.randf_range(0.1, 0.9) * area.y))
	_place_artefact(found)

func _spawn(f: Dictionary, p: Vector2) -> void:
	# body shape follows the world: smaller in high g, bigger and rounder in the cold
	var g_rel := float(env.get("g_rel", float(b.get("g", 1.0))))
	var tc := float(env.get("temp_c", 15.0))
	critters.append({"sp": f["id"], "p": p, "v": Vector2.ZERO, "a": rng.randf() * TAU, "scan": 0.0, "done": false,
		"t": rng.randf() * 5.0, "stun": 0.0, "scale": Ecology.size_factor(g_rel, tc), "leg": Ecology.leg_factor(g_rel),
		"limb": Ecology.limb_factor(tc)})

func _food_web(fit: Array, biome: String) -> void:
	# how many of each level the site's plants can feed (10% rule, Kleiber), then a
	# handful of each to meet: many plant-eaters, a few predators, a top predator rarely
	var area_m2 := float(env.get("area_m2", area.x * area.y))
	web = {"biome": biome, "area_m2": area_m2, "levels": []}
	for lv in range(1, 5):
		var sp := []
		var mass := 0.0
		for f in fit:
			if int(f["trophic"]) == lv:
				sp.append(f["id"])
				mass += float(f.get("mass_kg", 50.0))
		var est := Ecology.carrying(biome, area_m2, lv, mass / sp.size()) if not sp.is_empty() else 0.0
		web["levels"].append({"level": lv, "kj": Ecology.level_kj(biome, area_m2, lv), "est": est, "species": sp,
			"mass": mass / maxf(sp.size(), 1)})
	for L in web["levels"]:
		var lv := int(L["level"])
		if (L["species"] as Array).is_empty() or lv == 1:
			continue
		var est := float(L["est"])
		var n := 0
		match lv:
			2: n = clampi(1 + int(log(est + 1.0) / log(10.0)), 1, 5)
			3: n = (1 if est >= 1.0 else 0) + (1 if est >= 20.0 and rng.randf() < 0.5 else 0)
			4: n = 1 if est >= 1.0 and rng.randf() < 0.7 else 0
		for k in n:
			var f := species(L["species"][rng.randi() % (L["species"] as Array).size()])
			var c0 := Vector2(rng.randf_range(0.15, 0.85) * area.x, rng.randf_range(0.15, 0.85) * area.y)
			var herd := 4 if bool(f.get("herd", false)) else 1
			for h in herd:                     # herd animals keep together
				_spawn(f, (c0 + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14)) * kd * 3.0).clamp(area * 0.05, area * 0.95))

func _place_artefact(found: Array) -> void:
	# an artefact: Forebear ruins always hold one; Triton hides Earth's lost probe; others by chance
	var arng := RandomNumberGenerator.new()
	var pick := artefact_for(b, found, arng)
	if pick != "" and not pick in found:
		artefact = {"id": pick, "p": Vector2(arng.randf_range(0.12, 0.88) * area.x, arng.randf_range(0.12, 0.88) * area.y), "revealed": false, "taken": false}

## Which artefact (if any) lies buried on this world. Also used from orbit, so a careful
## sensor sweep can tell the crew that something regular is down there.
static func artefact_for(b: Dictionary, found: Array, arng: RandomNumberGenerator = null) -> String:
	if arng == null:
		arng = RandomNumberGenerator.new()
	arng.seed = hash(String(b["id"]) + "|artefact")
	var pick := ""
	if b["id"] == "triton":
		pick = "first_probe"
	elif String(b.get("ruin", "")) != "":
		pick = "forebear_core" if not "forebear_core" in found else "star_disc"
	elif arng.randf() < 0.3:
		var pool := []
		for a in data()["artefacts"]:
			if not a["id"] in ["first_probe", "forebear_core"]:
				pool.append(a["id"])
		pick = pool[arng.randi() % pool.size()]
	return pick

func update(delta: float, rover: Vector2) -> Dictionary:
	# returns {"hurt": float, "scanned": species id or "", "near": scan progress of the closest creature}
	t += delta
	var out := {"hurt": 0.0, "scanned": "", "near": -1.0}
	for c in critters:
		var f := species(c["sp"])
		var p: Vector2 = c["p"]
		var to_rover := rover - p
		var d := to_rover.length()
		var want := Vector2.ZERO
		c["t"] = float(c["t"]) - delta
		if float(c.get("stun", 0.0)) > 0.0:       # stunned: it sits still and harms nobody
			c["stun"] = float(c["stun"]) - delta
			c["v"] = Vector2(c["v"]) * 0.9
			c["p"] = p + Vector2(c["v"]) * delta
			if not c["done"] and d < 75.0 * kd:
				c["scan"] = float(c["scan"]) + delta / 2.5
				if float(c["scan"]) >= 1.0:
					c["done"] = true
					out["scanned"] = c["sp"]
			continue
		match String(f["move"]):
			"wander", "glide", "drift":
				if float(c["t"]) <= 0.0:
					c["t"] = rng.randf_range(2.0, 5.0)
					c["a"] = rng.randf() * TAU
				want = Vector2.from_angle(c["a"]) * (12.0 if f["move"] == "drift" else (30.0 if f["move"] == "glide" else 16.0)) * ks
			"flee":
				if d < 110.0 * kd:
					want = -to_rover.normalized() * 60.0 * ks
				elif float(c["t"]) <= 0.0:
					c["t"] = rng.randf_range(2.0, 4.0)
					c["a"] = rng.randf() * TAU
				else:
					want = Vector2.from_angle(c["a"]) * 14.0 * ks
			"chase":
				if d < 130.0 * kd:
					want = to_rover.normalized() * 48.0 * ks
				elif float(c["t"]) <= 0.0:
					c["t"] = rng.randf_range(2.0, 4.0)
					c["a"] = rng.randf() * TAU
				else:
					want = Vector2.from_angle(c["a"]) * 12.0 * ks
		var v: Vector2 = c["v"]
		v = v.lerp(want, clampf(delta * 2.0, 0.0, 1.0))
		c["v"] = v
		p = (p + v * delta).clamp(area * 0.03, area * 0.97)
		c["p"] = p
		if v.length() > 2.0:
			c["a"] = v.angle()
		if int(f["danger"]) > 0 and d < (float(f["size"]) * 0.5 + 14.0) * kd:
			out["hurt"] = float(out["hurt"]) + delta * 1.5 * int(f["danger"])
		if not c["done"] and d < 75.0 * kd:
			c["scan"] = float(c["scan"]) + delta / 2.5
			out["near"] = maxf(float(out["near"]), float(c["scan"]))
			if float(c["scan"]) >= 1.0:
				c["done"] = true
				out["scanned"] = c["sp"]
	return out

func reveal(rover: Vector2, pulse_r: float) -> bool:
	if artefact.is_empty() or artefact["revealed"]:
		return false
	if rover.distance_to(artefact["p"]) <= pulse_r:
		artefact["revealed"] = true
		return true
	return false

func artefact_near(rover: Vector2) -> bool:
	return not artefact.is_empty() and artefact["revealed"] and not artefact["taken"] and rover.distance_to(artefact["p"]) < 26.0 * kd

func draw_artefact(ci: CanvasItem, font: Font, proj: Callable, plane: Callable) -> void:
	if artefact.is_empty() or not artefact["revealed"] or artefact["taken"]:
		return
	var p: Vector2 = artefact["p"]
	var g := 0.5 + 0.5 * sin(t * 3.0)
	ci.draw_set_transform_matrix(plane.call(p))
	ci.draw_circle(Vector2.ZERO, 6.0 + g * 1.5, Color(1.0, 0.85, 0.4, 0.22))
	ci.draw_set_transform_matrix(Transform2D())
	var sp: Vector2 = proj.call(p) + Vector2(0, -6.0 - g * 3.0)
	var info := artefact_info(artefact["id"])
	var tx := sprite("artefact", int(info.get("cell", 0)))
	if tx:
		var s := 20.0 / maxf(tx.get_width(), tx.get_height())
		ci.draw_texture_rect(tx, Rect2(sp - Vector2(tx.get_width(), tx.get_height()) * s * 0.5, Vector2(tx.get_width(), tx.get_height()) * s), false)
	else:
		ci.draw_circle(sp, 5.0, UI.GOLD)
	ci.draw_string(font, sp + Vector2(-40, -16), "Artefact — drive on, E", HORIZONTAL_ALIGNMENT_CENTER, 80, 7, UI.GOLD)

func draw_critter(ci: CanvasItem, font: Font, c: Dictionary, proj: Callable, plane: Callable) -> void:
	# painted top-down sprite laid on the ground plane, turned to face where it goes
	var f := species(c["sp"])
	var p: Vector2 = c["p"]
	var sz := float(f["size"]) * 0.32 * float(c.get("scale", 1.0))   # metres, sized for this world's g and climate
	var tx := sprite("fauna", int(f["cell"])) if int(f["cell"]) >= 0 else null
	var bob := 0.0 if f["move"] not in ["glide", "drift"] else 2.0 + sin(t * 2.0 + p.x) * 1.0
	var gp: Transform2D = plane.call(p)
	ci.draw_set_transform_matrix(gp)
	ci.draw_circle(Vector2.ZERO, sz * 0.42, Color(0, 0, 0, 0.28))
	var lift := Transform2D(0.0, Vector2(0, -bob * 2.5 - sz * 0.6))
	if tx:
		var s := sz / maxf(tx.get_width(), tx.get_height())
		var wob := sin(t * 9.0 + p.y) * 0.08 * clampf(Vector2(c["v"]).length(), 0.0, 1.0)
		ci.draw_set_transform_matrix(lift * gp * Transform2D(float(c["a"]) + PI / 2.0 + wob, Vector2(s, s), 0.0, Vector2.ZERO))
		ci.draw_texture(tx, -Vector2(tx.get_width(), tx.get_height()) * 0.5, Color(0.7, 0.7, 1.0) if float(c.get("stun", 0.0)) > 0.0 else Color.WHITE)
	else:
		ci.draw_set_transform_matrix(lift * gp * Transform2D(float(c["a"]) + PI / 2.0, Vector2.ZERO))
		_draw_shape(ci, String(f.get("draw", "")), sz, float(c.get("leg", 1.0)), float(c.get("limb", 1.0)), float(c.get("stun", 0.0)) > 0.0)
	ci.draw_set_transform_matrix(gp)
	if c["done"]:
		ci.draw_arc(Vector2.ZERO, sz * 0.6, 0, TAU, 20, Color(UI.LOGO, 0.6), 0.6)
	elif float(c["scan"]) > 0.0:
		ci.draw_arc(Vector2.ZERO, sz * 0.6, -PI / 2.0, -PI / 2.0 + TAU * float(c["scan"]), 20, Color(0.4, 1.0, 0.6, 0.9), 1.0)
	ci.draw_set_transform_matrix(Transform2D())
	var sp: Vector2 = proj.call(p)
	if float(c.get("stun", 0.0)) > 0.0:
		for k in 3:
			var a := t * 4.0 + k * TAU / 3.0
			ci.draw_circle(sp + Vector2(cos(a) * 8.0, -sz * 2.6 + sin(a) * 3.0), 1.5, Color(0.7, 0.85, 1.0))
	elif int(f["danger"]) >= 2 and not c["done"]:
		ci.draw_string(font, sp + Vector2(-20, -sz * 2.8), "danger", HORIZONTAL_ALIGNMENT_CENTER, 40, 6, Color(1.0, 0.45, 0.35))

func _draw_shape(ci: CanvasItem, kind: String, sz: float, leg: float, limb: float, stunned: bool) -> void:
	# top-down creatures drawn in metres, head towards −y. Leg width follows √(g × length)
	# (square–cube law); ears, tails and limbs follow the climate (Allen's rule)
	var r := sz * 0.5
	var lw := maxf(0.25, r * 0.12 * leg)
	var tint := Color(0.7, 0.7, 1.0) if stunned else Color.WHITE
	var step := sin(t * 10.0) * 0.25
	match kind:
		"grazer", "stalker":
			var body := Color(0.62, 0.5, 0.36) if kind == "grazer" else Color(0.32, 0.3, 0.34)
			for k in 4:   # legs at the corners, swinging as it walks
				var sx := -1.0 if k % 2 == 0 else 1.0
				var sy := -0.45 if k < 2 else 0.5
				var sw := step * (1.0 if (k == 0 or k == 3) else -1.0)
				ci.draw_line(Vector2(sx * r * 0.35, sy * r), Vector2(sx * r * 0.62 * limb, (sy + sw) * r), body.darkened(0.3) * tint, lw)
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.45, r * 0.8), body * tint)
			ci.draw_circle(Vector2(0, -r * 0.95), r * 0.28, body.darkened(0.15) * tint)
			ci.draw_line(Vector2(0, r * 0.75), Vector2(0, r * (0.75 + 0.45 * limb)), body.darkened(0.2) * tint, lw * 0.8)
			if kind == "grazer":
				for sx in [-1.0, 1.0]:
					ci.draw_line(Vector2(sx * r * 0.12, -r * 1.1), Vector2(sx * r * 0.35, -r * (1.1 + 0.2 * limb)), Color(0.85, 0.8, 0.7) * tint, lw * 0.7)
			else:
				ci.draw_circle(Vector2(0, -r * 1.15), r * 0.12, Color(0.85, 0.3, 0.25) * tint)
		"glider":
			var c0 := Color(0.55, 0.42, 0.3) * tint
			var flap := 1.0 + step * 0.3
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-r * flap, -r * 0.3), Vector2(r * flap, -r * 0.3), Vector2(r * 0.8 * flap, r * 0.45), Vector2(-r * 0.8 * flap, r * 0.45)]), Color(0.7, 0.55, 0.4, 0.8) * tint)
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.25, r * 0.55), c0)
			ci.draw_circle(Vector2(0, -r * 0.6), r * 0.2, c0)
			ci.draw_line(Vector2(0, r * 0.5), Vector2(0, r * (0.5 + 0.7 * limb)), c0, lw * 0.6)
		"wader":
			var c1 := Color(0.85, 0.85, 0.82) * tint
			for k in 2:
				var sx := -1.0 if k == 0 else 1.0
				ci.draw_line(Vector2(sx * r * 0.1, 0), Vector2(sx * r * 0.3, r * (0.9 + step * sx) * limb), Color(0.9, 0.55, 0.3) * tint, maxf(0.2, lw * 0.4))
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.3, r * 0.45), c1)
			ci.draw_circle(Vector2(0, -r * 0.55), r * 0.15, c1)
			ci.draw_line(Vector2(0, -r * 0.65), Vector2(0, -r * 1.3), Color(0.25, 0.25, 0.25) * tint, maxf(0.2, lw * 0.4))
		"burrower":
			var c2 := Color(0.75, 0.7, 0.62) * tint
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.55, r * 0.6), c2)
			for sx in [-1.0, 1.0]:
				ci.draw_circle(Vector2(sx * r * 0.25, -r * 0.5), r * 0.12 * limb, c2.darkened(0.2))
			ci.draw_circle(Vector2(0, -r * 0.55), r * 0.08, Color(0.2, 0.15, 0.15) * tint)
		"nester":
			var c3 := Color(0.45, 0.42, 0.4) * tint
			var spread := r * (1.2 + step * 0.4)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -r * 0.2), Vector2(-spread, r * 0.25), Vector2(-r * 0.2, r * 0.2)]), c3)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -r * 0.2), Vector2(spread, r * 0.25), Vector2(r * 0.2, r * 0.2)]), c3)
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.18, r * 0.5), c3.lightened(0.15))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-r * 0.06, -r * 0.5), Vector2(r * 0.06, -r * 0.5), Vector2(0, -r * 0.72)]), Color(0.9, 0.75, 0.3) * tint)
		"vent":
			for k in 7:
				var a := k * TAU / 7.0
				var q := Vector2.from_angle(a) * r * (0.25 + 0.2 * (k % 2))
				ci.draw_circle(q, r * 0.14, Color(0.9, 0.88, 0.82) * tint)
				ci.draw_circle(q, r * 0.09 * (1.0 + 0.2 * sin(t * 3.0 + k)), Color(0.85, 0.15, 0.2) * tint)
		_:
			ci.draw_circle(Vector2.ZERO, r * 0.8, Color(0.4, 0.8, 0.6) * tint)

static func _ellipse(ci: CanvasItem, c: Vector2, rad: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 16:
		var a := k * TAU / 16.0
		pts.append(c + Vector2(cos(a) * rad.x, sin(a) * rad.y))
	ci.draw_colored_polygon(pts, col)
