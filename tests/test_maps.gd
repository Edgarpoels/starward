extends Node
## The two sorts of mining map (owner, 23 Dec). A big world gives one landing area with edges nothing can cross;
## a small world is drawn whole and joins up east to west, so you can drive right round it.
##   godot --headless --path . --fixed-fps 30 res://tests/test_maps.tscn -- --boardtest

const T = preload("res://src/sim/Terrain.gd")
var passes := 0
var fails := 0
var main: Node
var hurt := 0.0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _land(id: String, site: Vector2, trip := {}) -> Node:
	GameState.ship.location = id
	GameState.ship.hull = 100.0
	GameState.ctx = {"site": site}
	if not trip.is_empty():
		GameState.ctx["trip"] = trip
	GameState.goto("RoverSurface")
	for i in 8:
		await get_tree().process_frame
	main.current.overview_t = 0.0
	return main.current

func _ready() -> void:
	GameState.testing = true
	get_window().size = Vector2i(1280, 720)
	main = load("res://src/scenes/Main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	for i in 20:
		await get_tree().process_frame
	GameState.new_game()
	_grids()
	await _scanned()
	for w in [["moon", Vector2(0.42, 0.4)], ["mars", Vector2(0.3, 0.45)], ["titan", Vector2(0.6, 0.5)]]:
		await _edges(w[0], w[1])
	for w in [["ceres", Vector2(0.42, 0.4)], ["phobos", Vector2(0.98, 0.5)], ["enceladus", Vector2(0.1, 0.55)]]:
		await _round(w[0], w[1])
	await _old_save()
	await _thumbs()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(0 if fails == 0 else 1)

func _grids() -> void:
	var g = GameState.galaxy
	var small := []
	for id in g.order:
		var b: Dictionary = g.body(id)
		if not b.get("landable", false):
			continue
		for site in [Vector2(0.4, 0.4), Vector2(0.02, 0.6), Vector2(0.7, 0.04)]:
			var gr: Dictionary = T.site_grid(b, site)
			var W: float = gr["size"]
			var hi := INF           # the least climb at the back, and the least drop in front
			var lo := INF
			for k in range(6, int(W / 8.0) - 6):
				var x := k * 8.0
				hi = minf(hi, T.ground(gr, Vector2(x, 2)) - T.ground(gr, Vector2(x, 34)))
				lo = minf(lo, T.ground(gr, Vector2(x, W - 34)) - T.ground(gr, Vector2(x, W - 2)))
			if gr["wrap"]:
				var step := 0.0
				for y in range(4, int(W), 8):
					step = maxf(step, absf(T.ground(gr, Vector2(W - 0.01, y)) - T.ground(gr, Vector2(0.01, y))))
				check("%s: the map joins up, east to west" % id, step < 0.05, "%.2f m step" % step)
				check("%s: a spot is the same after a lap" % id, absf(T.ground(gr, Vector2(100, 200)) - T.ground(gr, Vector2(100 + W * 3.0, 200))) < 0.02)
				check("%s: you land where you picked" % id, absf(wrapf(Vector2(gr["lander"]).x / W - site.x, -0.5, 0.5)) < 0.02)
			check("%s: cliffs at the back" % id, hi > 0.0, "%.1f m" % hi)
			check("%s: a drop in front" % id, lo > 15.0, "%.1f m" % lo)
		if T.whole(b):
			small.append(id)
	check("the small worlds are drawn whole", small.has("ceres") and small.has("phobos") and small.has("charon"), str(small))
	check("the big ones are not", not small.has("moon") and not small.has("mars") and not small.has("pluto"))

func _drive(r: Node, way: Vector2, secs: float, stop: Callable) -> float:
	var t := 0.0
	GameState.ship.hull = 100.0
	while t < secs and not stop.call():
		r.auto_goal = r.rp + way * 60.0
		await get_tree().process_frame
		t += 1.0 / 30.0
	r.auto_goal = Vector2(-1, -1)
	hurt = 100.0 - GameState.ship.hull
	return t

func _edges(id: String, site: Vector2) -> void:
	var r: Node = await _land(id, site)
	check("%s: one landing area" % id, not r.round_world and r.lander_pos.distance_to(Vector2(r.W, r.W) * 0.5) < 9.0)
	for way in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var from: Vector2 = Vector2(r.W, r.W) * 0.5 + way * (r.W * 0.5 - 45.0)
		r.rp = from
		r.rz = T.surface(r.grid, from)
		r.vel = way * 12.0
		r.heading = way.angle()
		await _drive(r, way, 8.0, func(): return false)
		var p: Vector2 = r.rp
		check("%s: the edge stops the TV (%s)" % [id, way], minf(minf(p.x, p.y), r.W - maxf(p.x, p.y)) >= T.RIM - 0.01, str(p))
		check("%s: at the foot of the cliff, not up it" % id, absf(T.surface(r.grid, p) - T.surface(r.grid, p - way * 10.0)) < 9.0)
		check("%s: and the TV is safe" % id, is_finite(r.rz) and r.rz > T.surface(r.grid, p) - 1.0)
	check("%s: it says why, and to land elsewhere" % id, r.said.has("edge0") or r.said.has("edge1"))

func _round(id: String, site: Vector2) -> void:
	var r: Node = await _land(id, site)
	check("%s: the whole world" % id, r.round_world)
	check("%s: ore to find" % id, r.deposits.size() >= 4, str(r.deposits.size()))
	var start: Vector2 = r.lander_pos
	var far := 0.0
	r.rp = start + Vector2(14, 0)
	r.heading = 0.0
	var watch := func():
		for d in r.deposits:
			far = maxf(far, absf(Vector2(d["pos"]).x - r.rp.x))
		return r.laps >= 1
	var x0: float = r.rp.x
	var took: float = await _drive(r, Vector2.RIGHT, 240.0, watch)
	check("%s: the TV drives right round" % id, r.laps >= 1, "got %.0f of %.0f m in %.0f s" % [r.rp.x - x0, r.W, took])
	check("%s: ground a TV can cross: a lap costs little hull" % id, hurt < 25.0, "%.0f%% lost" % hurt)
	print("  %s: %.0f%% hull lost, once round in %.0f s, %d deposits" % [id, hurt, took, r.deposits.size()])
	check("%s: nothing is ever more than half the world away" % id, r.lander_pos.x - r.rp.x < r.W * 0.5 + 8.0)
	check("%s: the lander is back in front of you" % id, absf(r.lander_pos.x - start.x - r.W * roundf((r.lander_pos.x - start.x) / r.W)) < 0.01 and absf(r.lander_pos.x - r.rp.x) < 40.0, "%s %s" % [r.lander_pos, r.rp])
	for way in [Vector2.UP, Vector2.DOWN]:
		r.rp = Vector2(r.rp.x, r.W * 0.5 + way.y * (r.W * 0.5 - 45.0))
		r.rz = T.surface(r.grid, r.rp)
		r.vel = way * 10.0
		r.heading = way.angle()
		await _drive(r, way, 8.0, func(): return false)
		check("%s: the poles stop it" % id, r.rp.y >= T.RIM - 0.01 and r.rp.y <= r.W - T.RIM + 0.01, str(r.rp))
	# a save made after a lap comes back to the same place
	r.last_dry = r.lander_pos + Vector2(30, 12)
	var st: Dictionary = JSON.parse_string(JSON.stringify(r.trip_state()))
	var n: int = r.deposits.size()
	r = await _land(id, site, st)
	check("%s: a save after a lap" % id, r.rp.distance_to(r.lander_pos + Vector2(30, 12)) < 2.0 and r.deposits.size() == n, "%s %s" % [r.rp, r.lander_pos])

## a trip saved on a small world before 23 Dec (512 m map, lander in the middle)
func _old_save() -> void:
	var at := {"world": "ceres", "site": [0.8, 0.4], "rp": [286.0, 256.0], "heading": 0.0, "load_t": 0.4, "find_done": false,
		"deposits": [{"id": "water_ice", "pos": [300.0, 200.0], "tonnes": 2.0, "purity": 0.8, "revealed": true, "buried": false}]}
	var r: Node = await _land("ceres", Vector2(0.8, 0.4), at)
	check("an old save still opens beside the lander", r.rp.distance_to(r.lander_pos + Vector2(30, 0)) < 2.0, "%s %s" % [r.rp, r.lander_pos])
	check("with its ore where it was", r.deposits.size() >= 1 and Vector2(r.deposits[0]["pos"]).distance_to(r.lander_pos + Vector2(44, -56)) < 2.0)

## by touch (owner, 24 Dec): DRIVE goes, REVERSE goes back, the stick only steers, and it steers to where it points
func _hold(label: String, on: bool) -> void:
	for i in TouchPad.buttons.size():
		if TouchPad.buttons[i]["label"] == label:
			if on: TouchPad._press(i, 50 + i)
			else: TouchPad._unpress(50 + i)

func _thumbs() -> void:
	TouchPad.active = true
	var r: Node = await _land("moon", Vector2(0.42, 0.4))
	TouchPad._rebuild()
	var labels: Array = TouchPad.buttons.map(func(b): return b["label"])
	for want in ["DRIVE", "REVERSE", "FIRE", "JETS", "SCAN", "BOOST", "ACTION", "GUIDE", "MAP", "WEAPON"]:
		check("the rover pad has %s" % want, want in labels, str(labels))
	for a in TouchPad.buttons:
		for b in TouchPad.buttons:
			if a != b:
				check("%s and %s do not touch" % [a["label"], b["label"]], Vector2(a["centre"]).distance_to(b["centre"]) > float(a["r"]) + float(b["r"]))
	var stick := func(v: Vector2):
		TouchPad.stick = {} if v == Vector2.ZERO else {"idx": 9, "origin": Vector2(95, 255), "pos": Vector2(95, 255) + v * TouchPad.px(60.0), "engaged": true, "t": 1.0, "keys": []}
	var run := func(n: int):
		for i in n:
			await get_tree().process_frame
	# the stick alone turns it but does not drive it
	for way in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		r.vel = Vector2.ZERO
		var p0: Vector2 = r.rp
		stick.call(way)
		await run.call(50)
		var nose := Vector2.from_angle(r.heading)
		var on_screen := Vector2(nose.x - nose.y, (nose.x + nose.y) * 0.5).normalized()
		check("the nose turns to where the stick points %s" % way, on_screen.dot(way) > 0.97, str(on_screen))
		check("the stick alone does not drive", r.rp.distance_to(p0) < 4.0, "%.1f m" % r.rp.distance_to(p0))
	stick.call(Vector2.ZERO)
	r.rp = r.lander_pos + Vector2(40, 40)
	r.vel = Vector2.ZERO
	await run.call(10)
	_hold("DRIVE", true)
	await run.call(45)
	var fv: float = r.vel.dot(Vector2.from_angle(r.heading))
	check("DRIVE goes forwards", fv > 4.0, "%.1f m/s" % fv)
	_hold("DRIVE", false)
	await run.call(75)
	check("let go and it stops", r.vel.length() < 1.5, "%.1f m/s" % r.vel.length())
	_hold("REVERSE", true)
	await run.call(45)
	fv = r.vel.dot(Vector2.from_angle(r.heading))
	check("REVERSE goes back", fv < -2.0, "%.1f m/s" % fv)
	stick.call(Vector2.LEFT)
	await run.call(60)
	var n2 := Vector2.from_angle(r.heading)
	check("backing up, the nose still turns to the stick", Vector2(n2.x - n2.y, (n2.x + n2.y) * 0.5).normalized().dot(Vector2.LEFT) > 0.9, str(n2))
	_hold("REVERSE", false)
	stick.call(Vector2.ZERO)
	await run.call(60)
	r.rp = r.lander_pos + Vector2(20, 20)
	r.vel = Vector2.ZERO
	r.heading = r.lander_pos.angle_to_point(r.rp)
	_hold("BOOST", true)
	await run.call(30)
	check("BOOST drives by itself", r.vel.dot(Vector2.from_angle(r.heading)) > 4.0 and r.boost < 0.9, "%s m/s boost %.2f grounded %s hold %s ctl %s" % [r.vel.dot(Vector2.from_angle(r.heading)), r.boost, r.grounded, r.boost_hold, r._controls()])
	_hold("BOOST", false)
	TouchPad._release_all()
	TouchPad.active = false

## the scanned ground (docs/look.md): Mars has it, others keep theirs, and it changes nothing you can bump into
func _scanned() -> void:
	var r = await _land("mars", Vector2(0.4, 0.3))
	check("Mars: scanned ground is on", r.scan and String(r.ground_mat.shader.resource_path).ends_with("ground_scan.gdshader") and r.dusty)
	check("... with its pictures", r.rock_tex != null and r.ground_mat.get_shader_parameter("t_scan") != null and r.ground_mat.get_shader_parameter("w_form") != null)
	var g: Dictionary = T.site_grid(r.b, Vector2(0.4, 0.3))
	check("... the boulders are where they were", r.grid["boulders"].size() == g["boulders"].size())
	check("... small stones lie on dry ground, clear of the lander", r.pebbles.size() > 100 and r.pebbles.all(func(p): return p["p"].distance_to(r.lander_pos) > r.lander_r() and absf(float(p["z"]) - T.ground(r.grid, p["p"])) < 0.01))
	var im: Image = r._form_map()
	var lit := 0.0
	var dark := 0
	for j in im.get_height():
		for i in im.get_width():
			lit += im.get_pixel(i, j).r * 1.6
			dark += 1 if im.get_pixel(i, j).g > 0.5 else 0
	var px := float(im.get_width() * im.get_height())
	check("... mostly in the sun, with some shade", lit / px > 0.75 and lit / px < 1.25 and dark / px > 0.002 and dark / px < 0.4, "%.2f, %.3f" % [lit / px, dark / px])
	# every world of the Sol system you can stand on has a look, and airless ones have no dusty sky
	for id in GameState.galaxy.bodies:
		var b: Dictionary = GameState.galaxy.bodies[id]
		if not bool(b.get("landable", false)) or T.has_biomes(b):
			continue
		var w := String(T.site_grid(b, Vector2(0.4, 0.3)).get("world", ""))
		if w != "":
			check("%s (%s) has a look" % [id, w], r.LOOKS.has(w) and ResourceLoader.exists("res://assets/surface/scan/%s.png" % r.LOOKS[w]["pack"]))
	r = await _land("moon", Vector2(0.4, 0.3))
	check("the Moon: moon dust, black sky, no ripples", r.scan and not r.dusty and r.look["pack"] == "moon" and float(r.ground_mat.get_shader_parameter("ripples")) == 0.0)
	r = await _land("mimas", Vector2(0.4, 0.3))
	im = r._form_map()
	var jump := 0.0
	var step := 0.0
	for j in im.get_height():
		jump += absf(im.get_pixel(0, j).r - im.get_pixel(1, j).r)
		step += absf(im.get_pixel(40, j).r - im.get_pixel(41, j).r)
	check("Mimas: the light has no seam where the map joins", r.round_world and jump < step * 2.0 + 0.5, "%.2f against %.2f" % [jump, step])
	check("... and ice without Europa's rust", float(r.ground_mat.get_shader_parameter("grey")) > 0.5)
	r = await _land("europa", Vector2(0.4, 0.3))
	check("Europa keeps its rust", r.look["pack"] == "ice" and float(r.ground_mat.get_shader_parameter("grey")) == 0.0)
	# a canyon still shows its layers (lower = older), in red sandstone on Mars only
	for id in ["mars", "moon"]:
		var cb: Dictionary = GameState.galaxy.bodies[id]
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for k in 4000:
			var at := Vector2(rng.randf(), rng.randf_range(0.15, 0.85))
			if T.classify(cb, at)["cls"] == "canyon":
				r = await _land(id, at)
				var st: Vector3 = r.ground_mat.get_shader_parameter("strata")
				check("%s: the canyon's layers show" % id, int(st.x) == T.STRATA.size() and st.y == T.LAYER_M and float(r.ground_mat.get_shader_parameter("strata_own")) == (0.0 if id == "mars" else 1.0))
				break
