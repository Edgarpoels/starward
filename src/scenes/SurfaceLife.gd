extends RefCounted
## Creatures and artefacts on a world's surface. Living worlds teem; harsh
## worlds may hold a few extremophiles. Drive close to a creature to scan it
## for the bestiary; dangerous ones chase the rover. Some worlds hide an
## artefact that the thermal pulse reveals; drive onto it and press E.

const Data = preload("res://src/sim/Data.gd")
const UI = preload("res://src/scenes/ui_kit.gd")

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

func _init(body: Dictionary, seed_key: String, found: Array) -> void:
	b = body
	rng.seed = hash(seed_key + "|life")
	var world := String(b.get("world", ""))
	var fit := []
	for f in data()["fauna"]:
		if world in f["worlds"]:
			fit.append(f)
	var n := 0
	if b.get("life", false) or world == "garden":
		n = rng.randi_range(3, 5)
	elif not fit.is_empty() and rng.randf() < 0.45:
		n = rng.randi_range(1, 2)
	if fit.is_empty() and b.get("life", false):
		fit = data()["fauna"].slice(0, 3)
	for k in n:
		var f: Dictionary = fit[rng.randi() % fit.size()]
		critters.append({"sp": f["id"], "p": Vector2(rng.randf_range(60, 580), rng.randf_range(40, 260)), "v": Vector2.ZERO,
			"a": rng.randf() * TAU, "scan": 0.0, "done": false, "t": rng.randf() * 5.0})
	# an artefact: Forebear ruins always hold one; Triton hides Earth's lost probe; others by chance
	var arng := RandomNumberGenerator.new()
	arng.seed = hash(String(b["id"]) + "|artefact")
	var pick := ""
	if b["id"] == "triton":
		pick = "first_probe"
	elif String(b.get("ruin", "")) != "":
		pick = "forebear_core" if not "forebear_core" in found else "star_disc"
	elif arng.randf() < 0.22:
		var pool := []
		for a in data()["artefacts"]:
			if not a["id"] in ["first_probe", "forebear_core"]:
				pool.append(a["id"])
		pick = pool[arng.randi() % pool.size()]
	if pick != "" and not pick in found:
		artefact = {"id": pick, "p": Vector2(arng.randf_range(70, 570), arng.randf_range(50, 250)), "revealed": false, "taken": false}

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
		match String(f["move"]):
			"wander", "glide", "drift":
				if float(c["t"]) <= 0.0:
					c["t"] = rng.randf_range(2.0, 5.0)
					c["a"] = rng.randf() * TAU
				want = Vector2.from_angle(c["a"]) * (12.0 if f["move"] == "drift" else (30.0 if f["move"] == "glide" else 16.0))
			"flee":
				if d < 110.0:
					want = -to_rover.normalized() * 60.0
				elif float(c["t"]) <= 0.0:
					c["t"] = rng.randf_range(2.0, 4.0)
					c["a"] = rng.randf() * TAU
				else:
					want = Vector2.from_angle(c["a"]) * 14.0
			"chase":
				if d < 130.0:
					want = to_rover.normalized() * 48.0
				elif float(c["t"]) <= 0.0:
					c["t"] = rng.randf_range(2.0, 4.0)
					c["a"] = rng.randf() * TAU
				else:
					want = Vector2.from_angle(c["a"]) * 12.0
		var v: Vector2 = c["v"]
		v = v.lerp(want, clampf(delta * 2.0, 0.0, 1.0))
		c["v"] = v
		p = (p + v * delta).clamp(Vector2(20, 20), Vector2(620, 276))
		c["p"] = p
		if v.length() > 2.0:
			c["a"] = v.angle()
		if int(f["danger"]) > 0 and d < float(f["size"]) * 0.5 + 14.0:
			out["hurt"] = float(out["hurt"]) + delta * 1.5 * int(f["danger"])
		if not c["done"] and d < 75.0:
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
	return not artefact.is_empty() and artefact["revealed"] and not artefact["taken"] and rover.distance_to(artefact["p"]) < 26.0

func draw(ci: CanvasItem, font: Font) -> void:
	if not artefact.is_empty() and artefact["revealed"] and not artefact["taken"]:
		var p: Vector2 = artefact["p"]
		var g := 0.5 + 0.5 * sin(t * 3.0)
		ci.draw_circle(p, 14.0 + g * 3.0, Color(1.0, 0.85, 0.4, 0.18))
		var info := artefact_info(artefact["id"])
		var tx := sprite("artefact", int(info.get("cell", 0)))
		if tx:
			var s := 22.0 / maxf(tx.get_width(), tx.get_height())
			ci.draw_texture_rect(tx, Rect2(p - Vector2(tx.get_width(), tx.get_height()) * s * 0.5, Vector2(tx.get_width(), tx.get_height()) * s), false)
		else:
			ci.draw_circle(p, 5.0, UI.GOLD)
		ci.draw_string(font, p + Vector2(-40, -18), "Artefact — drive on, E", HORIZONTAL_ALIGNMENT_CENTER, 80, 7, UI.GOLD)
	for c in critters:
		var f := species(c["sp"])
		var p: Vector2 = c["p"]
		var sz := float(f["size"])
		var tx := sprite("fauna", int(f["cell"]))
		ci.draw_circle(p + Vector2(3, 4), sz * 0.38, Color(0, 0, 0, 0.25))
		if tx:
			var s := sz / maxf(tx.get_width(), tx.get_height())
			var bob := 0.0 if f["move"] not in ["glide", "drift"] else sin(t * 2.0 + p.x) * 2.0
			ci.draw_set_transform(p + Vector2(0, bob), float(c["a"]) + PI / 2.0, Vector2(s, s))
			ci.draw_texture(tx, -Vector2(tx.get_width(), tx.get_height()) * 0.5)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			ci.draw_circle(p, sz * 0.4, Color(0.4, 0.8, 0.6))
		if c["done"]:
			ci.draw_arc(p, sz * 0.55, 0, TAU, 20, Color(UI.LOGO, 0.6), 1.0)
		elif float(c["scan"]) > 0.0:
			ci.draw_arc(p, sz * 0.55, -PI / 2.0, -PI / 2.0 + TAU * float(c["scan"]), 20, Color(0.4, 1.0, 0.6, 0.9), 2.0)
		if int(f["danger"]) >= 2 and not c["done"]:
			ci.draw_string(font, p + Vector2(-20, -sz * 0.6), "danger", HORIZONTAL_ALIGNMENT_CENTER, 40, 6, Color(1.0, 0.45, 0.35))
