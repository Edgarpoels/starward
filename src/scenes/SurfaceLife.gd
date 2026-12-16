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

var area := Vector2(640, 300)
var kd := 1.0     # distance scale (world units per old screen pixel)
var ks := 1.0     # speed scale

func _init(body: Dictionary, seed_key: String, found: Array, world_area := Vector2(640, 300), dist_k := 1.0, speed_k := 1.0) -> void:
	b = body
	area = world_area
	kd = dist_k
	ks = speed_k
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
		critters.append({"sp": f["id"], "p": Vector2(rng.randf_range(0.1, 0.9) * area.x, rng.randf_range(0.1, 0.9) * area.y), "v": Vector2.ZERO,
			"a": rng.randf() * TAU, "scan": 0.0, "done": false, "t": rng.randf() * 5.0, "stun": 0.0})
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
	var sz := float(f["size"]) * 0.32          # metres
	var tx := sprite("fauna", int(f["cell"]))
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
		ci.draw_circle(Vector2.ZERO, sz * 0.4, Color(0.4, 0.8, 0.6))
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
