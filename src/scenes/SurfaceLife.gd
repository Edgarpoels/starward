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
var round_world := false      # the map joins up east to west (Terrain.world_grid)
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
	if is_sol(b):
		# our own Solar System: no life has been found anywhere but Earth. Only the life real
		# science predicts for this world appears (each species lists its Sol worlds), labelled
		# "predicted"; everywhere else in Sol stays empty
		var sol_fit := sol_species(b)
		var ns := rng.randi_range(2, 4) if not sol_fit.is_empty() else 0
		for k in ns:
			_spawn(sol_fit[rng.randi() % sol_fit.size()], Vector2(rng.randf_range(0.1, 0.9) * area.x, rng.randf_range(0.1, 0.9) * area.y))
		_place_artefact(found)
		return
	var fit := []
	var local := []               # those that fit this biome or landform, not just the world
	for f in data()["fauna"]:
		if world in f["worlds"] and suits(b, f, env):
			fit.append(f)
			var anywhere: bool = (f.get("biomes", []) as Array).is_empty() and (f.get("landforms", []) as Array).is_empty()
			if biome in f.get("biomes", []) or cls in f.get("landforms", []) or anywhere:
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

static func suits(body: Dictionary, f: Dictionary, e: Dictionary) -> bool:
	# the hypothetical creatures need the conditions their hypothesis needs
	if f.get("orbit", false):
		return false                          # cloud life: seen from orbit only
	var g := float(body.get("g", 1.0))
	if f.has("g_min") and g < float(f["g_min"]):
		return false
	if f.has("g_max") and g > float(f["g_max"]):
		return false
	if f.get("hot", false) and float(body.get("temp_max_c", 0.0)) < 300.0:
		return false
	if f.get("twilight", false):
		# a world close to a dim star turns one face to it (tidally locked); life keeps to the dusk ring
		var locked := float(body.get("lum", 1.0)) < 0.05 and float(body.get("orbit_au", 1.0)) < 0.4
		var lon := absf(float(e.get("lon", 0.0)))
		if not locked or absf(lon - 90.0) > 25.0:
			return false
	return true

static func orbit_life(body: Dictionary) -> Array:
	# hypothetical cloud life for a gas giant or a Venus-like world (scanned from orbit)
	var out := []
	for f in data()["fauna"]:
		if not f.get("orbit", false):
			continue
		if (is_sol(body) and String(body.get("id", "")) in f.get("sol", [])) or (not is_sol(body) and String(body.get("world", "")) in f["worlds"]):
			out.append(f)
	return out

static func is_sol(body: Dictionary) -> bool:
	# the Sol system's bodies come from sol_bodies.json and carry no "star"
	return not body.has("star") or String(body.get("star", "")) == "sol"

static func sol_species(body: Dictionary) -> Array:
	# the surface life real science predicts for this Sol world
	var out := []
	for f in data()["fauna"]:
		if not f.get("orbit", false) and String(body.get("id", "")) in f.get("sol", []):
			out.append(f)
	return out

static func display_name(f: Dictionary, body: Dictionary) -> String:
	# in our own Solar System every creature is a prediction: say so
	var nm := String(f["name"])
	if is_sol(body) and not nm.contains("predicted"):
		nm += " (predicted)"
	return nm

func _spawn(f: Dictionary, p: Vector2) -> void:
	if f.get("temperament", "") == "predatory":
		for c in critters:                    # predators are rare: one per site at most
			if species(c["sp"]).get("temperament", "") == "predatory":
				return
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
	# an artefact: Forebear ruins always hold one; Triton hides Earth's lost probe; a quest
	# can plant one (force_artefact); others by chance
	var sites := artefact_sites(b, found)
	if not sites.is_empty():
		artefact = {"id": sites[0]["kind"], "p": Vector2(sites[0]["pos"]) * area, "revealed": false, "taken": false}

## Where artefacts lie on this body, as data (for quests and other scenes):
## [{body, site_seed, kind, name, race, pos, forced}] — empty if none, or if it was found.
## kind is the artefact id (life.json "artefacts"). The artefact is not tied to one spot on
## the globe: it lies in the rover's patch round whichever site the lander picks, at pos
## (fractions 0..1 of that patch; RoverSurface then nudges it off any liquid). site_seed is
## the seed its placement uses. Pass found = GameState.story.artefacts to skip taken ones.
static func artefact_sites(b: Dictionary, found: Array = []) -> Array:
	var arng := RandomNumberGenerator.new()
	var pick := artefact_for(b, found, arng)
	if pick == "" or pick in found:
		return []
	var info := artefact_info(pick)
	return [{"body": String(b["id"]), "site_seed": hash(String(b["id"]) + "|artefact"), "kind": pick,
		"name": String(info.get("name", pick)), "race": String(info.get("race", "")),
		"pos": Vector2(arng.randf_range(0.12, 0.88), arng.randf_range(0.12, 0.88)), "forced": forced_artefact(String(b["id"])) != ""}]

## A quest plants an artefact on a body: it lies there (seen from orbit, found by the
## thermal pulse) until it is taken. Saved with the story. artefact_id "" clears it.
static func force_artefact(body_id: String, artefact_id: String) -> void:
	var key := "quest_artefact_" + body_id
	if artefact_id == "":
		GameState.story.flags.erase(key)
	else:
		GameState.story.flags[key] = artefact_id

static func forced_artefact(body_id: String) -> String:
	var gs = Engine.get_main_loop().root.get_node_or_null("GameState") if Engine.get_main_loop() is SceneTree else null
	if gs == null:
		return ""
	return String(gs.story.flags.get("quest_artefact_" + body_id, ""))

## Which artefact (if any) lies buried on this world. Also used from orbit, so a careful
## sensor sweep can tell the crew that something regular is down there.
static func artefact_for(b: Dictionary, found: Array, arng: RandomNumberGenerator = null) -> String:
	if arng == null:
		arng = RandomNumberGenerator.new()
	arng.seed = hash(String(b["id"]) + "|artefact")
	var pick := ""
	var forced := forced_artefact(String(b["id"]))
	if forced != "":
		pick = forced                         # a quest put it here
	elif b["id"] == "triton":
		pick = "first_probe"
	elif not String(b.get("ruin", "")) in ["", "lost_colony"]:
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
	var out := {"hurt": 0.0, "scanned": "", "near": -1.0, "warn": "", "tip": ""}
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
		var wander := Vector2.ZERO
		if String(f["move"]) != "still":
			if float(c["t"]) <= 0.0:
				c["t"] = rng.randf_range(2.0, 5.0)
				c["a"] = rng.randf() * TAU
			wander = Vector2.from_angle(c["a"]) * (12.0 if f["move"] == "drift" else (30.0 if f["move"] == "glide" else 16.0)) * ks
		want = wander
		var fl := float(f.get("flight_m", 0.0))
		var mode := String(c.get("mode", ""))
		match String(f.get("temperament", "timid")):
			"timid":
				# flees once you are inside its flight distance
				if d < maxf(fl, 12.0):
					want = -to_rover.normalized() * 60.0 * ks
					c["mode"] = "flee"
				else:
					c["mode"] = ""
			"indifferent":
				# carries on; a pancake crawler is so heavy and low that driving onto it tips the rover
				if f.get("draw", "") == "pancake" and d < float(f["size"]) * 0.32 * 0.5 * float(c.get("scale", 1.0)):
					out["tip"] = c["sp"]
			"defensive":
				# warns first (display), then charges if you stay inside its flight distance
				var cd := float(c.get("cd", 0.0))
				c["cd"] = maxf(0.0, cd - delta)
				if mode == "charge":
					c["ct"] = float(c.get("ct", 0.0)) + delta
					want = to_rover.normalized() * 75.0 * ks
					if float(c["ct"]) > 1.6:
						c["mode"] = "retreat"; c["ct"] = 0.0; c["cd"] = 3.0
				elif mode == "retreat":
					want = -to_rover.normalized() * 30.0 * ks
					if float(c["cd"]) <= 0.0:
						c["mode"] = ""
				elif d < fl * 1.7:
					want = Vector2.ZERO                         # stands its ground and displays
					c["a"] = to_rover.angle()
					if mode != "warn":
						c["mode"] = "warn"; c["wt"] = 0.0
						out["warn"] = c["sp"]
					c["wt"] = float(c.get("wt", 0.0)) + delta
					if d < fl and float(c["wt"]) > 0.9:
						c["mode"] = "charge"; c["ct"] = 0.0
				else:
					c["mode"] = ""
			"predatory":
				# the lurk-pit waits in its hollow and lunges at whatever comes close
				if mode == "lunge":
					c["ct"] = float(c.get("ct", 0.0)) + delta
					want = to_rover.normalized() * 85.0 * ks
					if float(c["ct"]) > 1.0:
						c["mode"] = "back"; c["ct"] = 0.0
				elif mode == "back":
					var home: Vector2 = c.get("home", p)
					want = (home - p).limit_length(1.0) * 40.0 * ks
					if p.distance_to(home) < 1.0:
						c["mode"] = ""
				else:
					want = Vector2.ZERO if f.get("pit", false) else (to_rover.normalized() * 10.0 * ks if d < 120.0 else wander)
					if d < fl:
						c["mode"] = "lunge"; c["ct"] = 0.0
						c["home"] = c.get("home", p)
						out["warn"] = c["sp"]
		var v: Vector2 = c["v"]
		v = v.lerp(want, clampf(delta * 2.0, 0.0, 1.0))
		c["v"] = v
		p += v * delta
		p = p.clamp(Vector2(-1.0e9 if round_world else area.x * 0.065, area.y * 0.065), Vector2(1.0e9 if round_world else area.x * 0.935, area.y * 0.935))
		c["p"] = p
		if v.length() > 2.0:
			c["a"] = v.angle()
		var biting: bool = String(c.get("mode", "")) in ["charge", "lunge"] or (f.get("temperament", "") == "indifferent" and int(f["danger"]) > 0)
		if biting and int(f["danger"]) > 0 and d < (float(f["size"]) * 0.5 + 14.0) * kd:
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
	var mode := String(c.get("mode", ""))
	var tm := String(f.get("temperament", ""))
	# flight distance, once scanned: keep outside the ring and it leaves you alone
	var fl := float(f.get("flight_m", 0.0))
	if c["done"] and fl > 0.0:
		var rc: Color = {"timid": Color(0.6, 1.0, 0.7), "defensive": Color(1.0, 0.75, 0.3), "predatory": Color(1.0, 0.35, 0.3)}.get(tm, Color.WHITE)
		ci.draw_arc(Vector2.ZERO, fl, 0, TAU, 48, Color(rc, 0.45), 0.5)
	if f.get("pit", false):
		# the pit is the warning: a smooth round hollow with a dark centre
		ci.draw_circle(Vector2.ZERO, sz * 0.8, Color(0, 0, 0, 0.18))
		ci.draw_arc(Vector2.ZERO, sz * 0.8, 0, TAU, 24, Color(1, 0.95, 0.8, 0.25), 0.6)
		ci.draw_circle(Vector2.ZERO, sz * 0.18, Color(0.05, 0.04, 0.03, 0.8))
		if not mode in ["lunge", "back"]:
			ci.draw_set_transform_matrix(Transform2D())
			if c["done"] and _tier() == "support":
				ci.draw_string(font, Vector2(proj.call(p)) + Vector2(-40, -sz * 2.6), "Predatory: keep %d m" % int(fl), HORIZONTAL_ALIGNMENT_CENTER, 80, 6, Color(1.0, 0.45, 0.35))
			return
	if mode == "warn":
		# warning display: it puffs up and flashes its colours (aposematism)
		var pulse := 0.5 + 0.5 * sin(t * 12.0)
		ci.draw_circle(Vector2.ZERO, sz * (0.7 + 0.15 * pulse), Color(1.0, 0.8, 0.2, 0.25 + 0.25 * pulse))
	ci.draw_circle(Vector2.ZERO, sz * 0.42, Color(0, 0, 0, 0.28))
	var lift := Transform2D(0.0, Vector2(0, -bob * 2.5 - sz * 0.6))
	if tx:
		var s := sz / maxf(tx.get_width(), tx.get_height())
		var wob := sin(t * 9.0 + p.y) * 0.08 * clampf(Vector2(c["v"]).length(), 0.0, 1.0)
		ci.draw_set_transform_matrix(lift * gp * Transform2D(float(c["a"]) + PI / 2.0 + wob, Vector2(s, s), 0.0, Vector2.ZERO))
		ci.draw_texture(tx, -Vector2(tx.get_width(), tx.get_height()) * 0.5, Color(0.7, 0.7, 1.0) if float(c.get("stun", 0.0)) > 0.0 else Color.WHITE)
	else:
		ci.draw_set_transform_matrix(lift * gp * Transform2D(float(c["a"]) + PI / 2.0, Vector2.ZERO))
		draw_shape(ci, String(f.get("draw", "")), sz, float(c.get("leg", 1.0)), float(c.get("limb", 1.0)), float(c.get("stun", 0.0)) > 0.0, t)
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
	elif mode == "warn":
		ci.draw_string(font, sp + Vector2(-20, -sz * 2.8), "!", HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(1.0, 0.8, 0.2))
	elif c["done"] and _tier() == "support":
		# Support: the scan tag names the temperament and the distance to keep
		var tag: String = {"timid": "Timid: runs inside %d m", "indifferent": "Indifferent: ignores you", "defensive": "Defensive: keep %d m",
			"predatory": "Predatory: keep %d m"}.get(tm, "")
		if tag.contains("%d"):
			tag = tag % int(fl)
		ci.draw_string(font, sp + Vector2(-45, -sz * 2.8), tag, HORIZONTAL_ALIGNMENT_CENTER, 90, 6, Color(1.0, 0.45, 0.35) if tm in ["defensive", "predatory"] else UI.CREAM)

static func _tier() -> String:
	return String(GameState.story.difficulty)

static func draw_shape(ci: CanvasItem, kind: String, sz: float, leg: float, limb: float, stunned: bool, t: float) -> void:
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
		"mat":
			# a crust of salt and microbe mat over a brine seep: dark patches, white salt rim
			var mc := Color(0.32, 0.26, 0.2) * tint
			for k in 6:
				var a := k * TAU / 6.0 + 0.3
				ci.draw_circle(Vector2.from_angle(a) * r * 0.35, r * (0.3 + 0.06 * (k % 3)), mc.lerp(Color(0.25, 0.35, 0.22) * tint, 0.15 * (k % 2)))
			ci.draw_arc(Vector2.ZERO, r * 0.78, 0, TAU, 24, Color(0.95, 0.93, 0.88, 0.85) * tint, maxf(0.3, r * 0.08))
		"vent":
			for k in 7:
				var a := k * TAU / 7.0
				var q := Vector2.from_angle(a) * r * (0.25 + 0.2 * (k % 2))
				ci.draw_circle(q, r * 0.14, Color(0.9, 0.88, 0.82) * tint)
				ci.draw_circle(q, r * 0.09 * (1.0 + 0.2 * sin(t * 3.0 + k)), Color(0.85, 0.15, 0.2) * tint)
		"thornback":
			var tb := Color(0.5, 0.42, 0.3) * tint
			for k in 4:
				var sx := -1.0 if k % 2 == 0 else 1.0
				var sy := -0.4 if k < 2 else 0.45
				ci.draw_line(Vector2(sx * r * 0.4, sy * r), Vector2(sx * r * 0.62, (sy + step * sx * 0.5) * r), tb.darkened(0.3), lw * 1.2)
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.5, r * 0.85), tb)
			for k in 5:          # warning stripes and a ridge of thorns
				var yy := (-0.6 + 0.3 * k) * r
				ci.draw_line(Vector2(-r * 0.42, yy), Vector2(r * 0.42, yy), Color(0.95, 0.8, 0.15, 0.9) * tint if k % 2 == 0 else Color(0.08, 0.08, 0.08) * tint, r * 0.12)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-r * 0.08, yy), Vector2(r * 0.08, yy), Vector2(0, yy - r * 0.25)]), Color(0.9, 0.88, 0.8) * tint)
			ci.draw_circle(Vector2(0, -r * 1.0), r * 0.3, tb.darkened(0.2))
		"lurkpit":
			var lp := Color(0.55, 0.45, 0.32) * tint
			for k in 6:
				var a := PI + k * PI / 5.0
				ci.draw_line(Vector2.ZERO, Vector2.from_angle(a) * r * 0.9, lp.darkened(0.3), lw)
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.4, r * 0.5), lp)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-r * 0.3, -r * 0.4), Vector2(-r * 0.05, -r * 0.95), Vector2(0, -r * 0.45)]), Color(0.85, 0.8, 0.7) * tint)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(r * 0.3, -r * 0.4), Vector2(r * 0.05, -r * 0.95), Vector2(0, -r * 0.45)]), Color(0.85, 0.8, 0.7) * tint)
		"pancake":
			# flat and low with many short legs: in high g, more legs share the weight
			var pc := Color(0.42, 0.45, 0.38) * tint
			for k in 12:
				var a := k * TAU / 12.0
				ci.draw_line(Vector2.from_angle(a) * r * 0.75, Vector2.from_angle(a + step * 0.2) * r * 0.95, pc.darkened(0.35), lw * 1.3)
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.8, r * 0.75), pc)
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.5, r * 0.45), pc.lightened(0.12))
		"kite":
			# tall and light: thin stilts and a membrane kite above
			var kc := Color(0.7, 0.55, 0.75) * tint
			for k in 4:
				var a := PI / 4.0 + k * PI / 2.0
				ci.draw_line(Vector2.ZERO, Vector2.from_angle(a) * r * 1.1 * limb, Color(0.35, 0.3, 0.35) * tint, maxf(0.15, lw * 0.4))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -r * 0.9), Vector2(r * 0.7 * (1.0 + step * 0.2), 0), Vector2(0, r * 0.4), Vector2(-r * 0.7 * (1.0 + step * 0.2), 0)]), Color(kc, 0.75))
			ci.draw_circle(Vector2.ZERO, r * 0.15, kc.darkened(0.3))
		"twilight":
			var tc2 := Color(0.45, 0.4, 0.55) * tint
			for k in 4:
				var sx := -1.0 if k % 2 == 0 else 1.0
				var sy := -0.45 if k < 2 else 0.5
				ci.draw_line(Vector2(sx * r * 0.3, sy * r), Vector2(sx * r * 0.55, (sy + step * sx) * r), tc2.darkened(0.3), lw)
			_ellipse(ci, Vector2.ZERO, Vector2(r * 0.4, r * 0.75), tc2)
			ci.draw_circle(Vector2(0, -r * 0.9), r * 0.25, tc2)
			for sx in [-1.0, 1.0]:   # big eyes for the dim light of dusk
				ci.draw_circle(Vector2(sx * r * 0.12, -r * 1.0), r * 0.09, Color(1.0, 0.85, 0.4) * tint)
		"rockeater":
			var rc2 := Color(0.5, 0.48, 0.46) * tint
			for k in 7:
				var a := k * TAU / 7.0
				ci.draw_circle(Vector2.from_angle(a) * r * 0.45, r * 0.32, rc2.lightened(0.05 * (k % 3)))
			ci.draw_circle(Vector2.ZERO, r * 0.35, Color(0.9, 0.55, 0.25) * tint)       # hot glowing core
		"crawler", "snail":
			var cc := (Color(0.75, 0.6, 0.35) if kind == "crawler" else Color(0.85, 0.85, 0.8)) * tint
			for k in 5:
				ci.draw_circle(Vector2(0, (-0.6 + 0.3 * k) * r), r * (0.32 - 0.03 * k), cc.darkened(0.06 * k))
			if kind == "snail":
				ci.draw_arc(Vector2(0, r * 0.1), r * 0.35, 0, TAU * 0.8, 16, cc.darkened(0.3), lw)
			else:
				for sx in [-1.0, 1.0]:
					ci.draw_line(Vector2(sx * r * 0.1, -r * 0.7), Vector2(sx * r * 0.35, -r * 1.1), cc.darkened(0.3), maxf(0.15, lw * 0.4))
		"bladder", "seed", "hunter", "mote":
			draw_cloud_life(ci, kind, r, t, tint)
		_:
			ci.draw_circle(Vector2.ZERO, r * 0.8, Color(0.4, 0.8, 0.6) * tint)

static func _ellipse(ci: CanvasItem, c: Vector2, rad: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 16:
		var a := k * TAU / 16.0
		pts.append(c + Vector2(cos(a) * rad.x, sin(a) * rad.y))
	ci.draw_colored_polygon(pts, col)

static func draw_cloud_life(ci: CanvasItem, kind: String, r: float, t: float, tint := Color.WHITE) -> void:
	# hypothetical cloud life (seen from orbit): floaters, sinkers, hunters, acid motes
	match kind:
		"bladder":
			ci.draw_circle(Vector2.ZERO, r, Color(0.85, 0.7, 0.55, 0.45) * tint)
			ci.draw_arc(Vector2.ZERO, r, 0, TAU, 32, Color(1.0, 0.9, 0.75, 0.8) * tint, 1.0)
			for k in 6:
				ci.draw_line(Vector2(-r * 0.6 + k * r * 0.24, r * 0.6), Vector2(-r * 0.6 + k * r * 0.24, r * (1.2 + 0.1 * sin(t * 2.0 + k))), Color(0.9, 0.8, 0.7, 0.6) * tint, 0.6)
		"seed":
			for k in 5:
				ci.draw_circle(Vector2(sin(k * 2.1) * r, cos(k * 1.7) * r + fmod(t * 6.0 + k * 3.0, r * 2.0) - r), r * 0.18, Color(0.65, 0.5, 0.35) * tint)
		"hunter":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -r), Vector2(r * 0.35, r * 0.3), Vector2(0, r * 0.15), Vector2(-r * 0.35, r * 0.3)]), Color(0.75, 0.3, 0.25) * tint)
			ci.draw_circle(Vector2(0, r * 0.45 + sin(t * 8.0) * 1.0), r * 0.15, Color(1.0, 0.85, 0.6, 0.6) * tint)
		"mote":
			for k in 24:
				var a := k * 2.399
				ci.draw_circle(Vector2.from_angle(a + t * 0.3) * r * sqrt(float(k) / 24.0), 0.8, Color(0.95, 0.95, 0.6, 0.7) * tint)

