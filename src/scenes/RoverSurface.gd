extends Control
## Terrain Vehicle (TV) expedition, seen from an isometric camera.
## The ground around the landing site comes from Terrain.local_grid(): hills,
## valleys, craters, boulders, and seas of water, methane or lava where the
## world has them. The TV obeys real mechanics for this world's gravity and air:
##   push  F = min(motor, μ × m × g × cosθ)   (grip falls with gravity!)
##   slope pulls back with g sinθ, air drags with ½ ρ v² Cd A
##   jets lift only if thrust > weight; shells fly v² ÷ g at 45°.
## W/S or Up/Down drive, A/D or Left/Right steer, Space fires the jump jets,
## Q pulses the mineral scanner, F fires (hold to charge lobbed shots),
## R changes weapon, E mines / pumps / boards.

const PlanetArt = preload("res://src/render/PlanetArt.gd")
const SurfaceEvents = preload("res://src/scenes/SurfaceEvents.gd")
const SurfaceLife = preload("res://src/scenes/SurfaceLife.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const Terrain = preload("res://src/sim/Terrain.gd")
const RoverView3D = preload("res://src/render/RoverView3D.gd")
const LaunchSequence = preload("res://src/scenes/LaunchSequence.gd")
const FieldGuide = preload("res://src/scenes/FieldGuide.gd")
const Sizes = preload("res://src/sim/Sizes.gd")
const Ecology = preload("res://src/sim/Ecology.gd")

const K := 3.4                 # screen pixels per metre
const SCR_C := Vector2(320, 150)
const CD_A := 3.5              # drag coefficient × frontal area (m²)
const CRR := 0.06              # rolling resistance on dust and rock
const STEER_K := 3.6           # the tyres bite this much harder sideways than real ones: tight, quick turns
const TURN_RATE := 3.4         # rad/s, the quickest it swings round
const BOOST_V := 1.5           # top speed and push while boosting
const BOOST_S := 2.5           # seconds of boost in a full tank
const BOOST_FILL_S := 5.0
const SMASH_R := 1.7           # m: rocks up to this size burst when hit fast enough
const SMASH_V := 12.0
# tiny worlds (Phobos, Deimos): gravity too weak for wheels to grip (friction = μ m g ≈ 0).
# Like real small-body landers, the TV runs on spiked wheels on a winched anchor line from the
# lander: the line presses it down, its jets only puff, and the winch reels it back after a hop.
const MICRO_G := 0.05          # m/s²: below this the anchor line is needed
const ANCHOR_N := 2500.0       # how hard the winched line presses the TV down (N)
const MICRO_JET := 0.05        # share of the jets' thrust a micro-gravity puff uses
const DRILL_KW := 450.0        # the stock drill: 450 kW. Upgrades multiply it (class 2 ×1.6 … class 5 ×6)
# energy to break and lift one tonne (MJ/t): ices are soft, rock ores hard, liquids just pumped
const DIG_MJ_T := {"water_ice": 0.5, "ammonia_ice": 0.45, "nitrogen_ice": 0.4, "hydrocarbons": 0.5, "sulfur": 0.6,
	"sulfate_salts": 0.5, "diamond": 1.6, "platinum": 1.2, "nickel_iron": 1.2}
const DIG_MJ_ROCK := 0.8
const RARE := ["platinum", "iridium"]   # the class 5 gamma-ray mapper marks these across the whole site
const PUMP_MJ_T := 0.4

var b: Dictionary
var site := Vector2(0.5, 0.5)
var grid: Dictionary
var W := 512.0
var round_world := false        # a small world drawn whole: drive east and you come back from the west
var rewrap_x := INF             # where the TV was when everything was last moved to its side of the map
var gone_x := 0.0               # metres driven east (+) or west (−) since landing
var laps := 0
var mesh: ArrayMesh
var atlas: ImageTexture
var ground_mod := Color.WHITE
var sky := Color(0.02, 0.02, 0.04)
var stars: Array = []
var liquid_spots: Array = []
var lander_tex: Texture2D
var model := RoverView3D.new()
var t := 0.0

# --- the TV's state (metres, seconds) ---
var rp := Vector2.ZERO          # position on the ground plane
var rz := 0.0                   # height
var vel := Vector2.ZERO
var vz := 0.0
var heading := -PI * 0.75
var grounded := true
var jet_fuel := 1.0
var jets_on := false
var jets_hold := false
var boost := 1.0                # what is left in the boost tank, 0..1
var boost_on := false
var boost_hold := false         # demos and the test pilot hold it down
var boost_look := 0.0           # the flame behind, easing in and out
var spin := 0.0
var wheel_dz := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var load_t := 0.0               # ore in the TV's bin this trip
var wheelspin := false
var last_dry := Vector2.ZERO
var air_t := 0.0
var hop_peak := 0.0
var hud_hop := ""
var said := {}
var tv: Vector2:
	get: return rp
	set(v):
		rp = v
		rz = Terrain.surface(grid, v)
		vel = Vector2.ZERO

var cam := Vector2.ZERO
var cam_z := 0.0
var tracks: Array = []
var parts: Array = []           # dust, sparks, blasts: {p, z, v, vz, life, col, r}
var shots: Array = []           # {kind, p, z, v, vz, life}
var weapons: Array = ["stun"]
var weapon_i := 0
var fire_cd := 0.0
var charge := -1.0
var laser_t := 0.0
var sonic_r := -1.0

var deposits: Array = []
var lander_pos := Vector2.ZERO
var pulse_r := -1.0
var pulse_cd := 0.0
var mining := -1
var mine_t := 0.0               # seconds drilling this deposit
var dug_t := 0.0                # tonnes cut so far from this deposit
var chunks: Array = []          # ore lumps flying from the drill bit into the bin: {f, col}
var chunk_acc := 0.0
var pops: Array = []            # "+0.4 t" numbers rising from the bin: {y, life, text}
var arm := 0.0
var drill_a := 0.0
var hud: Label
var hud2: Label
var geo_label: Label             # the landform's science, worked out where you stand
var dialog: PanelContainer
var dialog_box: VBoxContainer
var nearest_r := 999.0
var find_pos := Vector2(-999, -999)
var find_kind := ""
var find_done := false
var ev: SurfaceEvents
var life: SurfaceLife
var storm_t := 0.0
var storm_noted := false
var auto_goal := Vector2(-1, -1)   # autopilot target (autoplay test pilot and demos)
var auto_stuck := 0.0
var auto_back := 0.0
var auto_turn := 0.0
var input_on := true
var launching: Control = null   # the launch sequence, once it is playing

func _ready() -> void:
	add_to_group("pad_scene")
	b = GameState.galaxy.body(GameState.ship.location)
	site = GameState.ctx.get("site", Vector2(0.5, 0.5))
	if site.x < 0.0:
		site = Vector2(0.5, 0.5)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(model)
	model.setup(GameState.ship)
	grid = Terrain.site_grid(b, site)
	W = float(grid["size"])
	round_world = bool(grid["wrap"])
	ground_mod = PlanetArt.ground_tint(b)
	plant_atlas = load("res://assets/life/plants_atlas.png")
	lander_tex = load("res://assets/surface/lander_pod.png")   # tools/surface/render_lander.gd
	_sky()
	_build_mesh(PlanetArt.ground(b))
	_ground_layers()
	lander_pos = grid["lander"]
	rp = lander_pos + Vector2(1, 1).normalized() * (lander_r() + 6.0)    # the TV rolls off the lander's ramp
	heading = (rp - lander_pos).angle()          # facing away from the lander: forwards drives off, not into it
	rz = Terrain.surface(grid, rp)
	last_dry = rp
	cam = rp
	cam_z = rz
	weapons = GameState.ship.rover_weapons()
	var key := "%s|%d|%d" % [b["id"], int(site.x * 1000.0), int(site.y * 1000.0)]
	for arg in OS.get_cmdline_user_args():      # demo: --scanner=5 fits that mineral scanner class
		if arg.begins_with("--scanner=") and not ("scanner_" + arg.substr(10)) in GameState.ship.modules:
			GameState.ship.modules.append("scanner_" + arg.substr(10))
	var drill_demo := ""
	for arg in OS.get_cmdline_user_args():      # demo: --drill=3 fits that drill class
		if arg.begins_with("--drill="):
			drill_demo = "drill_" + arg.substr(8)
	if drill_demo == "" and "--roverdemo" in OS.get_cmdline_user_args() and not "--minedemo" in OS.get_cmdline_user_args():
		drill_demo = "drill_3"                  # the brisk rover demo runs a class 3 drill; --minedemo keeps the stock one
	if drill_demo != "" and GameState.ship.module_table.has(drill_demo) and not drill_demo in GameState.ship.modules:
		GameState.ship.modules.append(drill_demo)
	_make_deposits()
	var trip: Dictionary = GameState.ctx.get("trip", {})
	var back_again := not trip.is_empty()          # the same trip going on: after Continue, or out of the ruins
	if back_again:
		_restore_trip(trip)
	_rare_sweep()
	if GameState.ship.survey_mark(b["id"], "land"):
		GameState.story.note("land_" + String(b["id"]))
		GameState.story.note("land_" + String(b.get("world", "")))
	if not back_again:
		_note_geography()             # once a landing, so contracts do not count it twice
	ev = SurfaceEvents.new(b, key, Vector2(W, W))
	var bio: Dictionary = grid.get("biome", {})
	life = SurfaceLife.new(b, key, GameState.story.artefacts, Vector2(W, W), 0.4, 0.22, {
		"biome": String(bio.get("id", "")), "biome_name": String(bio.get("name", "")), "cls": String(grid["info"]["cls"]),
		"temp_c": float(grid["info"].get("temp_c", 15.0)), "g_rel": float(b.get("g", 1.0)), "area_m2": W * W,
		"lon": site.x * 360.0 - 180.0})
	for c in life.critters:
		c["p"] = _dry_spot(c["p"])
		if SurfaceLife.species(c["sp"]).get("draw", "") == "rockeater" and not deposits.is_empty():
			# a silicon rock-eater sits on ore for years: a living ore marker
			c["p"] = Vector2(deposits[randi() % deposits.size()]["pos"]) + Vector2(3, 3)
	life.round_world = round_world
	if not life.artefact.is_empty():
		life.artefact["p"] = _dry_spot(life.artefact["p"])
	if not life.critters.is_empty():
		if SurfaceLife.is_sol(b):
			_msg("Life scanner, PREDICTED life: no life has been found beyond Earth. These %d are what science says could live here. Drive close to scan them." % life.critters.size())
		else:
			_msg("Life scanner: %d creatures moving nearby. Drive close to scan them." % life.critters.size())
	elif SurfaceLife.is_sol(b) and b.has("ocean"):
		_msg("Life scanner: nothing on the surface. %s" % String(b["ocean"]))
	if "--roverdemo" in OS.get_cmdline_user_args():
		var wet := 0
		for v in grid["h"]:
			if v < float(grid["sea"]): wet += 1
		print("rover grid: ", info_name(), " sea ", grid["sea"], " pad ", grid["pad"], " wet ", wet, " of ", (grid["h"] as PackedFloat32Array).size(), " liquid ", grid["liquid"].get("kind", "none"))
		if "--tricks" in OS.get_cmdline_user_args():   # the old showcase: a quake, a storm, vents
			ev.quake_cd = minf(ev.quake_cd, 6.0)
			ev.target = 0.9
			for v in ev.vents:
				v["cd"] = 1.0
	if b.has("ruin"):
		find_kind = "ruin"
	elif b.get("life", false):
		find_kind = "life"
	if find_kind != "":
		var fr := RandomNumberGenerator.new()
		fr.seed = hash(b["id"])
		var a := fr.randf() * TAU
		find_pos = _dry_spot(lander_pos + Vector2.from_angle(a) * fr.randf_range(60.0, 130.0))
		_msg("Sensors: %s on the surface!" % ("regular structures — ruins?" if find_kind == "ruin" else "movement and warmth — something alive?"))
	var info: Dictionary = grid["info"]
	if GameState.ctx.get("from_ruin", false) and find_kind == "ruin":
		find_done = true
		tv = _dry_spot(find_pos + Vector2(10, 10))
		cam = rp
		overview_t = 0.0
		var got := String(GameState.ctx.get("ruin_artefact", ""))
		var art := ""
		if got != "":
			art = ", artefact recovered: %s" % String(SurfaceLife.artefact_info(got).get("name", got))
		_msg("Back out of the ruins: %d%% explored%s. The TV waits at the entrance." % [int(round(float(GameState.ctx.get("ruin_explored", 0.0)) * 100.0)), art])
	elif back_again:
		find_done = bool(trip.get("find_done", false))
		overview_t = 0.0
		_msg("Welcome back, Captain. You are still on %s, where you left off." % String(b["name"]))
	else:
		_msg("Landed on %s. %s" % [String(info["name"]).to_lower(), info["text"]])
		if round_world:
			_msg("%s is small enough to drive right round. Its real girth is 2πr = 2 × π × %s km = %s km; this map shrinks it to %d m." % [String(b["name"]), _km(float(b["radius_m"])), _km(TAU * float(b["radius_m"])), int(W)])
		if micro_g():
			_msg("%s: gravity %.4f m/s², so friction μ m g is almost nothing. The downthrusters and an anchor line from the lander press the TV down instead (+%.1f kN). Jump jets only puff: escape speed is %.1f m/s." % [String(b["name"]), _g(), (_down_n() + ANCHOR_N) / 1000.0, escape_ms()])
	_rewrap(true)
	hud = UI.label("", UI.CREAM, 8)
	hud.position = Vector2(12, 292)
	add_child(hud)
	hud2 = UI.label("", UI.PALE, 7)
	hud2.position = Vector2(8, 3)
	add_child(hud2)
	geo_label = UI.label("", UI.GOLD, 7)
	geo_label.position = Vector2(8, 13)
	add_child(geo_label)
	# the maths and science cards: a row of [?] at the bottom right; by touch that corner is under JETS
	# and FIRE, so there one [?] under the scanner opens a list of them (owner, 23 Dec)
	var cards := [["Driving and grip", _card_drive], ["Jumping", _card_jump], ["Throwing and range", _card_shot],
		["Quakes", func(): TelemetryExplain.show_card("quake", ev.last_quake if not ev.last_quake.is_empty() else {"geo": ev.geo})],
		["Weather", func(): TelemetryExplain.show_card("weather", {"body": b, "level": ev.level})]]
	helps = UI.row(cards.map(func(c): return UI.help(c[1])))
	helps.position = Vector2(498, 300)
	add_child(helps)
	help_list = VBoxContainer.new()
	help_list.add_theme_constant_override("separation", 3)
	help_list.position = Vector2(228, 26)
	help_list.visible = false
	for c in cards:
		var hb := UI.button("?  " + String(c[0]), func():
			help_list.visible = false
			(c[1] as Callable).call(), 170)
		hb.custom_minimum_size.y = 42
		help_list.add_child(hb)
	help_btn = UI.help(func(): help_list.visible = not help_list.visible)
	help_btn.custom_minimum_size = Vector2(46, 44)
	help_btn.position = Vector2(588, 142)
	add_child(help_btn)
	add_child(help_list)
	ruin_btn = UI.button("ENTER RUINS", func(): enter_ruins(), 100)
	ruin_btn.position = Vector2(390, 300)
	ruin_btn.visible = false
	add_child(ruin_btn)
	_place_keys()
	dialog = PanelContainer.new()
	dialog.position = Vector2(150, 60)
	dialog.visible = false
	dialog_box = VBoxContainer.new()
	dialog.add_child(dialog_box)
	dialog.add_to_group("pad_menu")
	add_child(dialog)
	_save_trip()

## what a save needs to put the player back on this spot (owner, 22 Dec: closing the browser on a
## planet lost the trip). Saved on landing, after each deposit, find and artefact, and at the ruin's door.
func trip_state() -> Dictionary:
	var deps := []
	for d in deposits:
		if d.get("pump", false):
			continue
		var c: Dictionary = (d as Dictionary).duplicate()
		c["pos"] = [Vector2(d["pos"]).x, Vector2(d["pos"]).y]
		deps.append(c)
	return {"world": String(b["id"]), "site": [site.x, site.y], "rp": [last_dry.x, last_dry.y], "heading": heading, "map_m": W,
		"load_t": load_t, "find_done": find_done, "deposits": deps}

func _restore_trip(at: Dictionary) -> void:
	deposits.clear()
	# saves from before small worlds were drawn whole have places on the old 512 m map, lander in the middle
	var shift := Vector2.ZERO
	if round_world and not at.has("map_m"):
		shift = lander_pos - Vector2(256, 256)
	for d in at.get("deposits", []):
		var c: Dictionary = (d as Dictionary).duplicate()
		c["pos"] = keep_in(Vector2(float(d["pos"][0]), float(d["pos"][1])) + shift)
		deposits.append(c)
	load_t = float(at.get("load_t", 0.0))
	heading = float(at.get("heading", heading))
	var p := Vector2(float(at["rp"][0]), float(at["rp"][1])) + shift
	rp = keep_in(p)
	rz = Terrain.surface(grid, rp)
	last_dry = rp
	cam = rp
	cam_z = rz

func _save_trip() -> void:
	GameState.save_game(1, trip_state())

func info_name() -> String:
	return String(grid["info"]["cls"])

func _sky() -> void:
	var bar := float(b.get("pressure_bar", 0.0))
	if bar > 0.05:
		var cols: Array = b.get("colours", [])
		var base := Color(cols[1]) if cols.size() > 1 else ground_mod
		sky = base.lerp(Color(0.5, 0.6, 0.75), 0.3).darkened(0.55)
	elif bar > 0.003 and String(grid.get("world", "")) == "desert":
		dusty = true
		sky = Color(0.66, 0.48, 0.34)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for k in 70:
		stars.append(Vector2(r.randf() * 640.0, r.randf() * 290.0))

static func _km(m: float) -> String:
	return ("%.1f" % (m / 1000.0)) if m < 100000.0 else ("%d" % int(round(m / 1000.0)))

## inside the edges of the map: all four on a landing area, only the poles on a world drawn whole
func keep_in(p: Vector2, rim := Terrain.RIM) -> Vector2:
	return Vector2(p.x if round_world else clampf(p.x, rim, W - rim), clampf(p.y, rim, W - rim))

## the same spot, on the copy of the map nearest the TV
func _near_me(p: Vector2) -> Vector2:
	return Vector2(p.x + W * roundf((rp.x - p.x) / W), p.y)

## a world drawn whole has no left or right edge: everything on it is kept on the TV's side of the join, so
## distances, the scanner and the drawing all just work
func _rewrap(force := false) -> void:
	if not round_world or (not force and absf(rp.x - rewrap_x) < 6.0):
		return
	rewrap_x = rp.x
	for list in [grid["boulders"], life.critters, ev.vents]:
		for o in list:
			o["p"] = _near_me(o["p"])
	for d in deposits:
		d["pos"] = _near_me(d["pos"])
	lander_pos = _near_me(lander_pos)
	if find_kind != "":
		find_pos = _near_me(find_pos)
	if not life.artefact.is_empty():
		life.artefact["p"] = _near_me(life.artefact["p"])
	if has_goal():
		auto_goal = _near_me(auto_goal)

func has_goal() -> bool:
	return auto_goal != Vector2(-1, -1)

func _lap(dx: float) -> void:
	gone_x += dx
	if absf(gone_x) >= W * (laps + 1):
		laps += 1
		var km := TAU * float(b["radius_m"]) / 1000.0
		_msg("Once round %s! %s km to a lap on the real thing: at your %d m/s that is %.1f hours of driving." % [String(b["name"]), _km(km * 1000.0), int(maxf(vel.length(), 1.0)), km * 1000.0 / maxf(vel.length(), 1.0) / 3600.0])
		if laps == 1:
			GameState.ship.xp_for("Science", 15.0)

func _dry_spot(p: Vector2) -> Vector2:
	# move a point off liquid and away from the edge
	var r := RandomNumberGenerator.new()
	r.seed = int(p.x * 13.0 + p.y * 7.0)
	var q := keep_in(p)
	for k in 40:
		if Terrain.ground(grid, q) > float(grid["sea"]) + 1.0:
			return q
		q = (p + Vector2(r.randf_range(-1, 1), r.randf_range(-1, 1)) * (20.0 + k * 8.0))
		q = keep_in(q)
	return lander_pos + Vector2(30, 0)

func _rare_sweep() -> void:
	# gamma rays: each element glows at its own energy, so a class 5 mapper picks out
	# platinum and iridium anywhere on the site, buried or not
	if not GameState.ship.rare_scan():
		return
	var n := 0
	for d in deposits:
		if String(d["id"]) in RARE:
			d["revealed"] = true
			d["rare"] = true
			n += 1
	if n > 0:
		_msg("Gamma-ray mapper: %d rare deposit%s on this site — marked in violet." % [n, "" if n == 1 else "s"])

static func _tn(x: float) -> String:
	return "%.1f" % x if x < 1.0 else "%.0f" % x

func assay(d: Dictionary) -> String:
	# class 4+ reads purity before drilling: pure mass = tonnes × purity
	if d.get("pump", false) or not GameState.ship.assay_scan():
		return ""
	var tn := float(d["tonnes"])
	var pu := float(d["purity"])
	return "%.1f t × %d%% = %.1f t pure" % [tn, int(round(pu * 100.0)), tn * pu]

func _make_deposits() -> void:
	var info: Dictionary = grid["info"]
	deposits = GameState.galaxy.site_deposits(b["id"], site, W, W)
	var r := RandomNumberGenerator.new()
	r.seed = hash(String(b["id"]) + "|dep|" + str(site))
	# the kind of ground changes what lies on it: mountains show more ore, plains less
	var want := int(round(deposits.size() * float(info["ore"])))
	if round_world:                        # a whole world to search: more ore, spread right round it
		want = int(round(want * 1.6))
	while deposits.size() > maxi(want, 2):
		deposits.remove_at(r.randi() % deposits.size())
	var base := deposits.duplicate()
	while deposits.size() < want and not base.is_empty():
		var d: Dictionary = (base[r.randi() % base.size()] as Dictionary).duplicate()
		d["pos"] = Vector2(r.randf_range(30, W - 30), r.randf_range(30, W - 30))
		d["tonnes"] = snappedf(float(d["tonnes"]) * r.randf_range(0.6, 1.2), 0.1)
		deposits.append(d)
	var seen_n := 0
	for d in deposits:
		# ore lies within a short drive of the lander, as the orbital map promised
		# (by a shore the liquid is in the way, so the salts lie on the near, dry side)
		var pull := 0.45 if info["cls"] == "shore" else 0.7
		var from := Vector2(W, W) * 0.5
		if round_world:
			seen_n += 1
			pull = 0.5 if seen_n % 2 == 1 else 1.0
			d["pos"] = _dry_spot(Vector2(lander_pos.x + (Vector2(d["pos"]).x - from.x) * pull, lerpf(Vector2(d["pos"]).y, lander_pos.y, 1.0 - pull)))
		else:
			d["pos"] = _dry_spot(lander_pos + (Vector2(d["pos"]) - from) * pull)
		if info["cls"] == "mountains":
			d["purity"] = minf(0.98, float(d["purity"]) + 0.1)
			d["buried"] = false
		elif info["cls"] in ["canyon", "volcano"]:
			d["buried"] = false                 # fresh cliffs and lava rock show their ore
		elif info["cls"] == "valley":
			d["buried"] = r.randf() < 0.55       # washed-down ore lies under the silt
	# where the water went: heavy grains where the river slowed, salts where it dried up
	var mins: Dictionary = b.get("minerals", {})
	if Terrain.placer_here(b, site):
		var heavy := ""
		for m in Terrain.HEAVY:
			if mins.has(m):
				heavy = m
				break
		if heavy == "":
			heavy = "ilmenite"
		for k in 2:
			var pp := _dry_spot(lander_pos + Vector2.from_angle(r.randf() * TAU) * r.randf_range(25.0, 60.0))
			deposits.append({"id": heavy, "pos": pp, "tonnes": snappedf(r.randf_range(1.0, 2.5), 0.1), "purity": snappedf(r.randf_range(0.8, 0.95), 0.01),
				"revealed": false, "buried": false, "placer": true})
	var evap := Terrain.evaporite_here(b, site)
	if evap != "":
		for k in 2:
			var ep := _dry_spot(lander_pos + Vector2.from_angle(r.randf() * TAU) * r.randf_range(20.0, 55.0))
			deposits.append({"id": evap, "pos": ep, "tonnes": snappedf(r.randf_range(2.0, 4.0), 0.1), "purity": snappedf(r.randf_range(0.7, 0.9), 0.01),
				"revealed": true, "buried": false, "evaporite": true})

# --- the ground as one textured mesh -----------------------------------------------

# --- the landing overview: the whole site from above, so the landform can be seen ------------
const OVERVIEW_Z := 0.3
var overview_t := 3.5            # seconds of overview left after touchdown
var overview_on := false         # Z toggles it

func _ov_zoom() -> float:
	if overview_on:
		return OVERVIEW_Z
	return lerpf(1.0, OVERVIEW_Z, clampf(overview_t / 0.8, 0.0, 1.0))

func _ov_pt(p: Vector2, z: float, zoom: float) -> Vector2:
	var centre := lander_pos.lerp(cam, (zoom - OVERVIEW_Z) / (1.0 - OVERVIEW_Z))
	var cz := Terrain.ground(grid, centre)
	return SCR_C + Vector2(0, 30) * (1.0 - (zoom - OVERVIEW_Z) / (1.0 - OVERVIEW_Z)) + (_iso_raw(p.x, p.y, z) - _iso_raw(centre.x, centre.y, cz)) * zoom

func _draw_overview() -> void:
	var zoom := _ov_zoom()
	var font := get_theme_default_font()
	# trees as dots, so forests and groves show as patches
	for bo in grid["boulders"]:
		if bo.has("plant"):
			draw_circle(_ov_pt(bo["p"], Terrain.ground(grid, bo["p"]) + 3.0, zoom), maxf(1.0, float(bo.get("d", 5.0)) * 0.4 * K * zoom),
				Color(0.55, 0.3, 0.6, 0.9) if bo["plant"] == "alien" else Color(0.2, 0.42, 0.22, 0.9))
	for c in life.critters:
		if not SurfaceLife.species(c["sp"]).get("pit", false):
			draw_circle(_ov_pt(c["p"], Terrain.ground(grid, c["p"]), zoom), 1.6, Color(1.0, 0.85, 0.4))
	draw_rect(Rect2(_ov_pt(lander_pos, Terrain.ground(grid, lander_pos), zoom) - Vector2(3, 3), Vector2(6, 6)), UI.GOLD)
	draw_circle(_ov_pt(rp, rz, zoom), 2.0, Color(0.5, 0.8, 1.0))
	# callouts for the landform, worked out from the same shapes local_grid made
	var info: Dictionary = grid["info"]
	var tile := float(grid["tile"])
	var c0 := lander_pos
	var dir: Vector2 = grid.get("dir", Vector2.RIGHT)
	var notes := []
	match String(info["cls"]):
		"plateau": notes.append([c0 + dir * 12.0 * tile, "cliff edge: 40 m drop"])
		"canyon":
			notes.append([c0 + dir.orthogonal() * 9.0 * tile, "canyon wall"])
			notes.append([c0 - dir.orthogonal() * 9.0 * tile, "canyon wall"])
		"volcano": notes.append([c0 + dir * 15.0 * tile, "caldera"])
		"lake": notes.append([c0 + dir.rotated(1.2) * 10.0 * tile, "lake"])
		"delta": notes.append([c0 - dir * 12.0 * tile, "channels to the sea"])
		"dunes": notes.append([c0 + dir * 14.0 * tile, "ridges across the wind →"])
		"glacier": notes.append([c0 + dir * 14.0 * tile, "crevasses"])
	for nt in notes:
		var q := _ov_pt(nt[0], Terrain.ground(grid, nt[0]), zoom)
		draw_line(q, q + Vector2(14, -18), Color(1, 1, 1, 0.8), 1.0)
		draw_string(font, q + Vector2(16, -20), nt[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)
	draw_rect(Rect2(150, 40, 340, 16), Color(0, 0, 0, 0.6))
	var hint := "close view" if overview_on else "keep this view"
	var head := UI.words("SITE OVERVIEW — %s, %d m across   (Z: %s)") % [String(info["name"]).to_lower(), int(W), hint]
	if round_world:
		head = UI.words("THE WHOLE OF %s — once round = %s km, drawn as %d m   (Z: %s)") % [String(b["name"]).to_upper(), _km(TAU * float(b["radius_m"])), int(W), hint]
	draw_string(font, Vector2(150, 52), head,
		HORIZONTAL_ALIGNMENT_CENTER, 340, 8, UI.GOLD)

func _iso_raw(x: float, y: float, z: float) -> Vector2:
	return Vector2((x - y) * K, (x + y) * 0.5 * K - z * K)

func P(p: Vector2, z: float) -> Vector2:
	var d := p - cam
	return Vector2((d.x - d.y) * K, (d.x + d.y) * 0.5 * K - (z - cam_z) * K) + SCR_C

func P3(v: Vector3) -> Vector2:
	return P(Vector2(v.x, v.y), v.z)

func PG(p: Vector2, lift := 0.0) -> Vector2:
	return P(p, Terrain.surface(grid, p) + lift)

func plane(p: Vector2, lift := 0.0) -> Transform2D:
	# maps ground-plane metres at p to the screen (for decals and flat sprites)
	return Transform2D(Vector2(K, K * 0.5), Vector2(-K, K * 0.5), PG(p, lift))

# --- the ground's layers: sky, then the textured ground mesh, behind everything else --

class Layer extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)

var sky_layer: Layer
var ground_layer: Layer
var ground_mat: ShaderMaterial

func _redraw() -> void:
	queue_redraw()
	if sky_layer:
		sky_layer.queue_redraw()
		ground_layer.queue_redraw()

func _draw_sky(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 334), sky)
	if dusty:                                    # Mars by day: fine dust in thin air, palest near the ground
		for k in 12:
			ci.draw_rect(Rect2(0, k * 28.0, 640, 28.5), sky.lerp(Color(0.86, 0.70, 0.54), k / 11.0))
	elif _rho() < 0.05:
		for st in stars:
			ci.draw_circle(st, 0.8, Color(1, 1, 1, 0.5))

func ground_xform() -> Transform2D:
	# where the ground mesh sits on screen: the close view, or the zoomed-out overview
	if overview_t > 0.0 or overview_on:
		var zoom := _ov_zoom()
		return Transform2D(0.0, Vector2(zoom, zoom), 0.0, _ov_pt(Vector2.ZERO, 0.0, zoom) - _iso_raw(0, 0, 0) * zoom)
	return Transform2D(0.0, SCR_C - _iso_raw(cam.x, cam.y, cam_z))

func _draw_ground(ci: CanvasItem) -> void:
	var x := ground_xform()
	if not round_world:
		ci.draw_mesh(mesh, atlas, x)
		return
	# the map again to the east and west of itself, back to front: only the copies in view
	var zoom := x.get_scale().x
	var k0 := floori((lander_pos.x if zoom < 0.99 else cam.x) / W)
	for k in [k0 - 1, k0, k0 + 1]:
		var at := x.translated_local(_iso_raw(W * k, 0.0, 0.0))
		if zoom > 0.99:
			var near := Rect2(Vector2(0, 0), Vector2(W, W)).grow(140.0)      # m: as far as the screen reaches
			if not near.has_point(Vector2(cam.x - W * k, clampf(cam.y, 0.0, W))):
				continue
		ci.draw_mesh(mesh, atlas, at)

# the ground pictures as one stack, in the order ground.gdshaderinc names them: a phone's shader has room for eight pictures, not twenty
const GROUND := ["beach", "scree", "volcanic", "salt_flat", "seabed", "deep_water", "shallow_water", "river"]
static var ground_stack: Texture2DArray

static func _stack() -> Texture2DArray:
	if ground_stack == null:
		var ims: Array[Image] = []
		for id in GROUND:
			var im: Image = (load(Terrain.texture_path(id)) as Texture2D).get_image()
			if im.is_compressed():
				im.decompress()
			im.convert(Image.FORMAT_RGB8)
			if im.get_size() != Vector2i(512, 512):
				im.resize(512, 512)
			im.generate_mipmaps()
			ims.append(im)
		ground_stack = Texture2DArray.new()
		ground_stack.create_from_images(ims)
	return ground_stack

func _ground_layers() -> void:
	# real ground textures (beach, scree, lava rock, salt, marsh, forest floor, seabed and
	# water) blended over the world's painting by the weights Terrain.ground_layers gives
	var gl := Terrain.ground_layers(grid, Terrain.evaporite_here(b, site))
	var n := int(grid["n"])
	var L: Dictionary = gl["layers"]
	var maps := []
	for ids in [["beach", "scree", "volcanic", "salt_flat"], ["biome", "shallow_water", "seabed", "river"]]:
		var im := Image.create(n + 1, n + 1, false, Image.FORMAT_RGBA8)
		for j in n + 1:
			for i in n + 1:
				var v := [0.0, 0.0, 0.0, 0.0]
				for c in 4:
					if ids[c] != "":
						v[c] = clampf(float(L[ids[c]][j * (n + 1) + i]), 0.0, 1.0)
				im.set_pixel(i, j, Color(v[0], v[1], v[2], v[3]))
		maps.append(ImageTexture.create_from_image(im))
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = load("res://src/render/ground.gdshader")
	ground_mat.set_shader_parameter("w_land", maps[0])
	ground_mat.set_shader_parameter("w_life", maps[1])
	if String(gl["biome_tex"]) != "":
		ground_mat.set_shader_parameter("t_biome", load(Terrain.texture_path(String(gl["biome_tex"]))))
	ground_mat.set_shader_parameter("wn", float(n))
	ground_mat.set_shader_parameter("reps", W / Terrain.TEX_M)
	var bio: Dictionary = grid.get("biome", {})
	if not bio.is_empty():
		var wc := Color(String(bio["wash"]))
		ground_mat.set_shader_parameter("wash", Color(wc.r, wc.g, wc.b, float(bio["wa"])))
	var liq: Dictionary = grid["liquid"]
	if bool(gl["water"]):
		var lc := Color(liq["col"])
		# water keeps its own look; other liquids (methane, ammonia) are tinted strongly
		ground_mat.set_shader_parameter("liq", Color(lc.r, lc.g, lc.b, 0.15 if String(liq["kind"]) == "water" else 0.55))
		ground_mat.set_shader_parameter("water_on", 1.0)
	ground_mat.set_shader_parameter("flow", gl["flow"])
	ground_mat.set_shader_parameter("gmod", ground_mod)
	ground_mat.set_shader_parameter("site_m", W)
	ground_mat.set_shader_parameter("whole", 1.0 if round_world else 0.0)
	if grid.get("lava_pool", false):              # the lava lake in a caldera (lava worlds)
		ground_mat.set_shader_parameter("cald", Vector2(grid["caldera"]) / W)
		ground_mat.set_shader_parameter("cald_r", 4.0 * float(grid["tile"]) / W)
	_scan_look()
	if not scan or bool(gl["water"]):              # (dry scanned ground has no use for it)
		ground_mat.set_shader_parameter("t_ground", _stack())
	sky_layer = Layer.new()
	sky_layer.fn = _draw_sky
	ground_layer = Layer.new()
	ground_layer.fn = _draw_ground
	ground_layer.material = ground_mat
	for k in 2:
		var ly: Layer = [sky_layer, ground_layer][k]
		ly.show_behind_parent = true          # drawn before this node's own _draw, sky first
		ly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(ly)
		move_child(ly, k)

# --- scanned ground: real materials and one sun (owner, 28 Dec: Mars, then "do the other worlds") ------------------------------
# Poly Haven scans (CC0), packed by tools/surface/pack_scan.py and render_rocks.gd. The check list is docs/look.md.
# One look for each kind of world. pack: the scans; rock: the boulders' colour; low, high, bare, stone: what the painting is multiplied by in
# hollows, on crests, on bare rock, among stones; shade, sun: the light (no air = black shade; ice glows blue in it).
const LOOKS := {
	"desert": {"pack": "desert", "rock": Color(0.86, 0.54, 0.38), "low": Vector3(0.92, 0.86, 0.82), "high": Vector3(1.16, 1.17, 1.15), "bare": Vector3(0.76, 0.74, 0.76),
		"stone": Vector3(0.86, 0.80, 0.78), "shade": Vector3(0.46, 0.44, 0.50), "sun": Vector3(1.14, 1.10, 1.03), "ripples": 0.7, "rough": 1.0, "bare_from": 0.60},
	"rock": {"pack": "moon", "rock": Color(0.66, 0.65, 0.64), "low": Vector3(0.84, 0.84, 0.86), "high": Vector3(1.16, 1.15, 1.13), "bare": Vector3(0.80, 0.79, 0.78),
		"stone": Vector3(1.04, 1.03, 1.01), "shade": Vector3(0.24, 0.25, 0.29), "sun": Vector3(1.20, 1.18, 1.14), "ripples": 0.0, "rough": 2.0, "bare_from": 0.62},
	"carbon": {"pack": "moon", "rock": Color(0.50, 0.48, 0.46), "low": Vector3(1.40, 1.40, 1.43), "high": Vector3(1.96, 1.93, 1.85), "bare": Vector3(1.22, 1.21, 1.22),
		"stone": Vector3(1.68, 1.66, 1.63), "shade": Vector3(0.24, 0.24, 0.28), "sun": Vector3(1.16, 1.13, 1.08), "ripples": 0.0, "rough": 1.6, "bare_from": 0.55},
	"ice_shell": {"pack": "ice", "rock": Color(1.20, 1.32, 1.46), "low": Vector3(0.84, 0.93, 1.02), "high": Vector3(1.10, 1.12, 1.14), "bare": Vector3(0.78, 0.92, 1.08),
		"stone": Vector3(0.92, 1.00, 1.08), "shade": Vector3(0.34, 0.42, 0.56), "sun": Vector3(1.03, 1.03, 1.03), "ripples": 0.0, "rough": 1.05, "bare_from": 0.50},
	"geyser": {"pack": "ice", "rock": Color(1.22, 1.30, 1.42), "low": Vector3(0.88, 0.93, 1.00), "high": Vector3(1.10, 1.11, 1.12), "bare": Vector3(0.82, 0.93, 1.06),
		"stone": Vector3(0.94, 1.00, 1.06), "shade": Vector3(0.36, 0.42, 0.54), "sun": Vector3(1.04, 1.04, 1.03), "ripples": 0.0, "rough": 0.95, "bare_from": 0.56},
	"volcanic": {"pack": "moon", "rock": Color(0.52, 0.45, 0.34), "low": Vector3(1.20, 1.09, 0.92), "high": Vector3(1.60, 1.57, 1.43), "bare": Vector3(0.84, 0.76, 0.64),
		"stone": Vector3(1.26, 1.18, 1.04), "shade": Vector3(0.28, 0.25, 0.26), "sun": Vector3(1.16, 1.13, 1.04), "ripples": 0.0, "rough": 1.5, "bare_from": 0.52},
	"hazy": {"pack": "desert", "rock": Color(0.62, 0.50, 0.36), "low": Vector3(0.86, 0.82, 0.78), "high": Vector3(1.10, 1.08, 1.02), "bare": Vector3(0.74, 0.72, 0.70),
		"stone": Vector3(0.90, 0.88, 0.84), "shade": Vector3(0.62, 0.58, 0.54), "sun": Vector3(1.06, 1.02, 0.96), "ripples": 0.8, "rough": 0.8, "bare_from": 0.64},
	# round other stars (lava worlds keep their painting: its cracks glow)
	"iron": {"pack": "moon", "rock": Color(0.58, 0.50, 0.46), "low": Vector3(0.82, 0.80, 0.80), "high": Vector3(1.20, 1.14, 1.10), "bare": Vector3(0.74, 0.70, 0.70),
		"stone": Vector3(1.02, 0.96, 0.92), "shade": Vector3(0.26, 0.25, 0.29), "sun": Vector3(1.22, 1.17, 1.12), "ripples": 0.0, "rough": 1.9, "bare_from": 0.50},
	"diamond": {"pack": "moon", "rock": Color(0.56, 0.58, 0.62), "low": Vector3(1.05, 1.08, 1.14), "high": Vector3(1.50, 1.52, 1.58), "bare": Vector3(1.05, 1.08, 1.16),
		"stone": Vector3(1.40, 1.42, 1.50), "shade": Vector3(0.28, 0.29, 0.34), "sun": Vector3(1.20, 1.18, 1.16), "ripples": 0.0, "rough": 1.9, "bare_from": 0.52},
	"super_earth": {"pack": "desert", "rock": Color(0.72, 0.60, 0.50), "low": Vector3(0.90, 0.86, 0.84), "high": Vector3(1.14, 1.13, 1.10), "bare": Vector3(0.76, 0.74, 0.74),
		"stone": Vector3(0.90, 0.87, 0.84), "shade": Vector3(0.54, 0.54, 0.58), "sun": Vector3(1.10, 1.07, 1.02), "ripples": 0.5, "rough": 0.9, "bare_from": 0.56},
}
const SCAN_SUN := Vector3(-0.70, 0.15, 0.62)      # towards the sun: ground x, y, up. Low, from the left of the screen
const ROCK_CELL := 128.0
const ROCK_FOOT := Vector2(0.5, 0.62)             # where a rock stands in its cell
const ROCK_M := 1.7                               # rock widths across a cell
## how much of the borrowed painting's colour to take out: Europa's rust belongs to Europa, Triton and Pluto are a little pink
const GREY := {"europa": 0.0, "triton": 0.25, "pluto": 0.35, "enceladus": 0.9}
const GREY_ICE := 0.8
var scan := false
var look := {}
var dusty := false                                # the sky by day on a world with thin, dusty air
var rock_tex: Texture2D
var pebbles: Array = []                           # small stones: only to look at, the wheels ignore them

func _scan_look() -> void:
	look = LOOKS.get(String(grid.get("world", "")), {})
	scan = not look.is_empty() and (grid.get("biome", {}) as Dictionary).is_empty()      # (living worlds keep their grass and forest)
	if not scan:
		return
	rock_tex = load("res://assets/surface/scan/rocks.png")
	ground_mat.shader = load("res://src/render/ground_scan.gdshader")      # (its own shader: phones allow 16 pictures in one)
	ground_mat.set_shader_parameter("t_scan", load("res://assets/surface/scan/%s.png" % look["pack"]))
	ground_mat.set_shader_parameter("w_form", ImageTexture.create_from_image(_form_map()))
	var fn := FastNoiseLite.new()
	fn.seed = 3
	fn.frequency = 0.0625                            # about 16 bumps across the picture
	fn.fractal_octaves = 3
	var ni := fn.get_seamless_image(256, 256)
	ni.generate_mipmaps()
	ground_mat.set_shader_parameter("t_noise", ImageTexture.create_from_image(ni))
	ground_mat.set_shader_parameter("form_w", float(int(grid["n"]) * 2))
	ground_mat.set_shader_parameter("wind", Vector2(grid.get("dir", Vector2.RIGHT)))
	for pair in [["c_low", "low"], ["c_high", "high"], ["c_rock", "bare"], ["c_stone", "stone"], ["c_shade", "shade"], ["c_sun", "sun"], ["rough", "rough"], ["bare_from", "bare_from"]]:
		ground_mat.set_shader_parameter(pair[0], look[pair[1]])
	ground_mat.set_shader_parameter("grey", float(GREY.get(String(b["id"]), GREY_ICE if look["pack"] == "ice" else 0.0)))
	var cls := String(grid["info"]["cls"])
	ground_mat.set_shader_parameter("ripples", 1.0 if cls == "dunes" else float(look["ripples"]))
	if cls == "canyon":                               # its walls show their layers, youngest on top
		var bands := PackedVector3Array()
		for k in Terrain.STRATA.size():
			var own: bool = not String(grid["world"]) in ["desert", "hazy"]        # no red sandstone on the Moon or on ice
			ground_mat.set_shader_parameter("strata_own", 1.0 if own else 0.0)
			var grey: float = (Terrain.STRATA[k] as Color).get_luminance()
			var band: Color = Color(grey, grey, grey) if own else Terrain.STRATA[k]
			bands.append(Vector3(band.r, band.g, band.b))
		ground_mat.set_shader_parameter("bands", bands)
		ground_mat.set_shader_parameter("strata", Vector3(Terrain.STRATA.size(), Terrain.LAYER_M, float(grid["pad"])))
	elif cls == "volcano":
		ground_mat.set_shader_parameter("ash", Vector2(float(grid["pad"]), 1.0))
	ground_mat.set_shader_parameter("blow", 0.8 if dusty else 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s %s" % [b["id"], site])
	for k in int(W * W / 900.0):
		var heap := Vector2(rng.randf(), rng.randf()) * W
		for j in rng.randi_range(1, 4):               # stones lie in families
			var p := heap + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 7.0)
			if p.x > 1.0 and p.y > 1.0 and p.x < W - 1.0 and p.y < W - 1.0 and p.distance_to(lander_pos) > lander_r() + 3.0 and not Terrain.wet(grid, p):
				pebbles.append({"p": p, "r": 0.25 + 0.75 * pow(rng.randf(), 3.0), "seed": rng.randi(), "z": Terrain.ground(grid, p)})
	pebbles.sort_custom(func(x, y): return Vector2(x["p"]).x + Vector2(x["p"]).y < Vector2(y["p"]).x + Vector2(y["p"]).y)

## the light on the landform, twice as fine as the height grid so slopes look round: sun, cast shadow, slope, hollow or crest
func _form_map() -> Image:
	var n := int(grid["n"])
	var hg: PackedFloat32Array = grid["h"]
	var tile := float(grid["tile"])
	var m := n * 2
	var hs := PackedFloat32Array()                     # heights at the picture's own points, softened a little
	hs.resize(m * m)
	for j in m:
		for i in m:
			var p := Vector2((i + 0.5) * 0.5, (j + 0.5) * 0.5) * tile
			var east := Vector2(p.x + tile * 0.4, p.y)
			var west := Vector2(p.x - tile * 0.4, p.y)
			if round_world:                             # the map joins up here
				east.x = fposmod(east.x, W)
				west.x = fposmod(west.x, W)
			hs[j * m + i] = (Terrain.ground(grid, p) * 2.0 + Terrain.ground(grid, east.clampf(0.0, W)) + Terrain.ground(grid, west.clampf(0.0, W))
				+ Terrain.ground(grid, (p + Vector2(0, tile * 0.4)).clampf(0.0, W)) + Terrain.ground(grid, (p - Vector2(0, tile * 0.4)).clampf(0.0, W))) / 6.0
	var at := func(i: int, j: int) -> float:
		return hs[clampi(j, 0, m - 1) * m + (posmod(i, m) if round_world else clampi(i, 0, m - 1))]
	var L := SCAN_SUN.normalized()
	var stp := Vector2(L.x, L.y).normalized()
	var rise := L.z / Vector2(L.x, L.y).length() * tile * 0.5       # how fast a sunbeam climbs, per step
	var img := Image.create(m + 2, m, false, Image.FORMAT_RGBA8)      # a spare column at each side: the far edge again on a round world
	for j in m:
		for i in m:
			var h0: float = hs[j * m + i]
			var dx: float = (at.call(i + 1, j) - at.call(i - 1, j)) / tile
			var dy: float = (at.call(i, j + 1) - at.call(i, j - 1)) / tile
			var sun := maxf(0.0, Vector3(-dx, -dy, 1.0).normalized().dot(L)) / L.z       # flat ground = 1
			var shut := 0.0
			for k in range(1, 15):
				var over: float = at.call(roundi(i + stp.x * k), roundi(j + stp.y * k)) - h0 - rise * k
				shut = maxf(shut, smoothstep(0.0, 1.6, over))
			var around: float = (at.call(i + 3, j) + at.call(i - 3, j) + at.call(i, j + 3) + at.call(i, j - 3)) * 0.25
			img.set_pixel(i + 1, j, Color(clampf(sun / 1.6, 0.0, 1.0), shut, clampf(Vector2(dx, dy).length(), 0.0, 1.0), clampf(0.5 + (h0 - around) / 6.0, 0.0, 1.0)))
		img.set_pixel(0, j, img.get_pixel(m if round_world else 1, j))
		img.set_pixel(m + 1, j, img.get_pixel(1 if round_world else m, j))
	return img

## maps a picture that stands on the ground (its foot at the origin, up = −y, in screen pixels) to its shadow lying there
func _shade_x(foot: Vector2) -> Transform2D:
	var per_m := -Vector2(SCAN_SUN.x, SCAN_SUN.y) / SCAN_SUN.z                # metres of shadow for each metre of height
	return Transform2D(Vector2(1, 0), -Vector2(per_m.x - per_m.y, (per_m.x + per_m.y) * 0.5) / 1.2247, foot)

func _draw_rock(foot: Vector2, r: float, seed_: int, shade_a := 0.42) -> void:
	var px := 2.0 * r * K * sqrt(2.0) * ROCK_M
	var src := Rect2(Vector2(seed_ % 4, (seed_ >> 2) % 2) * ROCK_CELL, Vector2(ROCK_CELL, ROCK_CELL))
	var dst := Rect2(-ROCK_FOOT * px, Vector2(px, px))
	draw_set_transform_matrix(_shade_x(foot))
	draw_texture_rect_region(rock_tex, dst, src, Color(0.08, 0.03, 0.03, shade_a))
	draw_set_transform_matrix(Transform2D())
	var v: Color = Color(look["rock"]) * (0.80 + 0.2 * float((seed_ >> 4) % 16) / 15.0)      # no two quite the same
	draw_texture_rect_region(rock_tex, Rect2(foot + dst.position, dst.size), src, Color(v, 1.0))

func _draw_pebbles() -> void:
	for pb in pebbles:
		var at: Vector2 = pb["p"]
		if round_world:
			at.x += W * roundf((cam.x - at.x) / W)      # the copy in view
		var q := P(at, pb["z"])
		if q.x > -12.0 and q.x < 652.0 and q.y > 0.0 and q.y < 300.0:
			_draw_rock(q, pb["r"], pb["seed"], 0.36)

func _build_mesh(gtex: Texture2D) -> void:
	var n := int(grid["n"])
	var tile := float(grid["tile"])
	var sea := float(grid["sea"])
	var hg: PackedFloat32Array = grid["h"]
	var liq: Dictionary = grid["liquid"]
	# atlas: the painted ground on the left, the liquid on the right
	var gi := gtex.get_image()
	if gi.is_compressed():
		gi.decompress()
	gi.convert(Image.FORMAT_RGBA8)
	gi.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
	var wash := Terrain.paint_blend(grid)
	if wash.a > 0.0:                      # glacier ice and dune sand over the world's own ground
		var over := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
		over.fill(wash)
		gi.blend_rect(over, Rect2i(0, 0, 1024, 1024), Vector2i.ZERO)
	var img := Image.create(2048, 1024, false, Image.FORMAT_RGBA8)
	img.blit_rect(gi, Rect2i(0, 0, 1024, 1024), Vector2i(0, 0))
	if not liq.is_empty():
		var nz := FastNoiseLite.new()
		nz.frequency = 0.03
		var c0 := Color(liq["col"])
		var c1 := Color(liq["deep"])
		var lava := String(liq["kind"]) == "lava"
		var li := Image.create(512, 512, false, Image.FORMAT_RGBA8)
		for y in 512:
			for x in 512:
				var v := nz.get_noise_2d(x * 0.5, y)
				var col := c1.lerp(c0, v)
				if lava:
					col = Color(0.25, 0.08, 0.04).lerp(c0, clampf((v - 0.35) * 2.5, 0.0, 1.0))
				else:
					col = col.lerp(Color(1, 1, 1), clampf((v - 0.82) * 2.0, 0.0, 0.35))
				li.set_pixel(x, y, col)
		li.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
		img.blit_rect(li, Rect2i(0, 0, 1024, 1024), Vector2i(1024, 0))
	img.generate_mipmaps()
	atlas = ImageTexture.create_from_image(img)
	var water_tex := not liq.is_empty() and String(liq["kind"]) != "lava"
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var L := Vector3(-0.6, -0.25, 0.76).normalized()
	var hmin := 1e9
	for v in hg:
		hmin = minf(hmin, v)
	var shade := PackedFloat32Array()
	shade.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			var hx := hg[j * (n + 1) + mini(i + 1, n)] - hg[j * (n + 1) + maxi(i - 1, 0)]
			if round_world and (i == 0 or i == n):
				hx = hg[j * (n + 1) + 1] - hg[j * (n + 1) + n - 1]
			var hy := hg[mini(j + 1, n) * (n + 1) + i] - hg[maxi(j - 1, 0) * (n + 1) + i]
			var nrm := Vector3(-hx / (2.0 * tile), -hy / (2.0 * tile), 1.0).normalized()
			shade[j * (n + 1) + i] = clampf(0.45 + 0.75 * nrm.dot(L), 0.35, 1.25)
	# back-to-front: tiles with equal i + j are at the same depth
	for s in range(0, 2 * n - 1):
		for i in range(maxi(0, s - n + 1), mini(s, n - 1) + 1):
			var j := s - i
			var idx := [j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i]
			var ij := [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]
			var wet := false
			for k in 4:
				if hg[idx[k]] < sea:
					wet = true
			var q := []
			var quv := []
			var qc := []
			for k in 4:
				var g: Vector2 = ij[k]
				q.append(_iso_raw(g.x * tile, g.y * tile, hg[idx[k]]))
				quv.append(Vector2(g.x / n * 0.5, g.y / n))
				var sh := shade[idx[k]]
				var tn := Terrain.tint(grid, hg[idx[k]])
				var c := Color(ground_mod.r * sh, ground_mod.g * sh, ground_mod.b * sh)
				if tn.a > 0.0:
					c = c.lerp(Color(tn.r * sh, tn.g * sh, tn.b * sh), tn.a)
				c = c.darkened(_relief_dark(int(g.x), int(g.y), hg, n))
				if hg[idx[k]] < sea + 1.0:    # damp ground near the shore
					c = c.darkened(0.18)
				qc.append(c)
			for k in [0, 1, 2, 0, 2, 3]:
				verts.append(q[k]); uvs.append(quv[k]); cols.append(qc[k])
			if wet:
				# the water: the part of this tile below the liquid's surface, cut at the exact
				# waterline (marching squares), so the shore follows the ground smoothly
				var wp := []
				var wuv := []
				var wc := []
				for k in 4:
					var ga: Vector2 = ij[k]
					var gb: Vector2 = ij[(k + 1) % 4]
					var ha := hg[idx[k]]
					var hb := hg[idx[(k + 1) % 4]]
					if ha < sea:
						wp.append(_iso_raw(ga.x * tile, ga.y * tile, sea))
						wuv.append(Vector2(0.5 + ga.x / n * 0.5, ga.y / n))
						var dk := clampf((sea - ha) / 6.0, 0.0, 1.0)
						# textured water is clear enough near the shore to show the seabed
						wc.append(Color(Color(1, 1, 1).darkened(dk * 0.25), lerpf(0.68, 1.0, dk) if water_tex else 1.0))
					if (ha < sea) != (hb < sea):
						var f := (sea - ha) / (hb - ha)
						var gm := ga.lerp(gb, f)
						wp.append(_iso_raw(gm.x * tile, gm.y * tile, sea))
						wuv.append(Vector2(0.5 + gm.x / n * 0.5, gm.y / n))
						wc.append(Color(Color(1.0, 1.0, 1.0).lerp(Color(0.92, 0.96, 1.0), 0.5), 0.5 if water_tex else 1.0))   # pale edge: foam or crust
				for k in range(1, wp.size() - 1):
					for kk in [0, k, k + 1]:
						verts.append(wp[kk]); uvs.append(wuv[kk]); cols.append(wc[kk])
	# the cut edge of the diorama, facing the camera
	var bottom := hmin - 25.0
	for e in ([1] if round_world else [0, 1]):
		for k in n:
			var a: Vector2
			var c: Vector2
			if e == 0:
				a = Vector2(n, k); c = Vector2(n, k + 1)
			else:
				a = Vector2(k, n); c = Vector2(k + 1, n)
			var ha := maxf(hg[int(a.y) * (n + 1) + int(a.x)], sea)
			var hc := maxf(hg[int(c.y) * (n + 1) + int(c.x)], sea)
			var q := [_iso_raw(a.x * tile, a.y * tile, ha), _iso_raw(c.x * tile, c.y * tile, hc),
				_iso_raw(c.x * tile, c.y * tile, bottom), _iso_raw(a.x * tile, a.y * tile, bottom)]
			var col := Color(ground_mod.darkened(0.55 if e == 0 else 0.4), 0.99)     # (not scanned ground: see the shader)
			for kk in [0, 1, 2, 0, 2, 3]:
				verts.append(q[kk]); uvs.append(Vector2(0.25, 0.25 + 0.1 * (kk % 2))); cols.append(col)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if not liq.is_empty():
		for j in n:
			for i in n:
				if hg[j * (n + 1) + i] < sea - 0.5:
					liquid_spots.append(Vector2(i + 0.5, j + 0.5) * tile)

func _relief_dark(i: int, j: int, hg: PackedFloat32Array, n: int) -> float:
	# extra shading that makes the landform readable: steep cliff faces fall into shadow,
	# dune slip faces (the steep lee side) are darker than the gentle windward side,
	# crevasses are dark cracks in the ice
	i = clampi(i, 0, n)
	j = clampi(j, 0, n)
	var tile := float(grid["tile"])
	var h0 := hg[j * (n + 1) + i]
	var hx := hg[j * (n + 1) + mini(i + 1, n)] - hg[j * (n + 1) + maxi(i - 1, 0)]
	var hy := hg[mini(j + 1, n) * (n + 1) + i] - hg[maxi(j - 1, 0) * (n + 1) + i]
	var steep := Vector2(hx, hy).length() / (2.0 * tile)
	var out := clampf((steep - 0.7) * 0.4, 0.0, 0.3)
	match String(grid["info"]["cls"]):
		"dunes":
			var dir: Vector2 = grid.get("dir", Vector2.RIGHT)
			var along := Vector2(hx, hy).dot(dir) / (2.0 * tile)
			if along < -0.4:
				out += 0.22                    # the slip face
			elif along > 0.0 and along < 0.25:
				out -= 0.0
		"glacier":
			var avg := (hg[j * (n + 1) + mini(i + 1, n)] + hg[j * (n + 1) + maxi(i - 1, 0)] + hg[mini(j + 1, n) * (n + 1) + i] + hg[maxi(j - 1, 0) * (n + 1) + i]) * 0.25
			if h0 < avg - 1.5:
				out += 0.35                    # a crevasse
	return clampf(out, 0.0, 0.5)

# --- physics ---------------------------------------------------------------------

func _mass_kg() -> float:
	return (GameState.ship.rover_mass_t() + load_t) * 1000.0

func _g() -> float:
	return float(b["g_ms2"])

## Set by the jets, until the wheels touch again: a jump you meant is this world's own gravity, so you go four times
## as high on the Moon as on Mars (owner, 28 Dec: check the gravity). A bump is still pressed back down at once.
var jumped := false
const JUMP_G := 0.9             # m/s²: on the smallest worlds the downthrusters bring a jump back at least this fast

func micro_g() -> bool:
	return _g() < MICRO_G

func _press_n(m: float, cos_t: float = 1.0) -> float:
	# what presses the wheels on the ground: weight, plus the anchor line on a tiny world
	return m * _g() * cos_t + (ANCHOR_N if micro_g() and not jets_on else 0.0)

func _g_down() -> float:
	# what pulls the TV back down: gravity, plus the winch on a tiny world
	if jumped and not micro_g():
		return _g() if jets_on else maxf(_g(), JUMP_G)
	return _g() + (ANCHOR_N / _mass_kg() if micro_g() and not jets_on else 0.0)

func escape_ms() -> float:
	# v = √(2 g R): faster than this and the TV never comes back
	return sqrt(2.0 * _g() * float(b["radius_m"]))

func _rho() -> float:
	return float(b.get("rho", 0.0))

func _surface_mu() -> float:
	# ice is slippery; Titan's damp sand a little
	var w := String(b.get("world", ""))
	var m: float = GameState.ship.rover_grip() * float(grid["info"].get("grip", 1.0))   # sand and glacier ice: less grip
	if w in ["ice_shell", "geyser"]:
		m *= 0.6
	elif w == "hazy":
		m *= 0.85
	return m

## what presses the tyres down: weight plus the downthrusters (off while the jump jets lift)
func _down_n() -> float:
	return 0.0 if jets_on or jumped else GameState.ship.rover_down_kn() * 1000.0

func _grip_n(cos_t := 1.0) -> float:
	return _surface_mu() * (_press_n(_mass_kg(), cos_t) + _down_n())

func _lava() -> bool:
	return String(grid["liquid"].get("kind", "")) == "lava"

func _controls() -> Vector3:
	# x = throttle (-1..1), y = steer (-1..1), z = jets (0/1)
	if has_goal():
		var a := _autopilot()
		return Vector3(a.x, a.y, maxf(a.z, 1.0 if jets_hold else 0.0))
	if not input_on or dialog.visible or mining >= 0:
		return Vector3(0, 0, 1.0 if jets_hold else 0.0)
	var thr := 0.0
	var st := 0.0
	var jet := 1.0 if jets_hold else 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): thr += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): thr -= 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): st -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): st += 1.0
	if Input.is_key_pressed(KEY_SPACE): jet = 1.0
	boost_hold = Input.is_key_pressed(KEY_SHIFT)
	var js: Vector2 = Pad.stick()
	if js != Vector2.ZERO:                 # a controller: as hard as the stick is pushed
		thr = -js.y if absf(js.y) > 0.15 else 0.0
		st = signf(js.x) * js.x * js.x if absf(js.x) > 0.12 else 0.0
	if TouchPad.active and thr == 0.0 and st == 0.0:
		return _thumbs(jet)
	return Vector3(thr, st, jet)

var thumb_thr := 0.0            # which way DRIVE or REVERSE last sent it
## by touch, like the ship (owner, 24 Dec): DRIVE goes forwards, REVERSE goes back, and the nose swings round to
## where the stick points on the screen. BOOST drives too, and JETS or FIRE keep it rolling, as one thumb works them all.
func _thumbs(jet: float) -> Vector3:
	if TouchPad.held("reverse"):
		thumb_thr = -1.0
	elif TouchPad.held("drive") or boost_hold:
		thumb_thr = 1.0
	elif jet == 0.0 and not Input.is_key_pressed(KEY_F):
		thumb_thr = 0.0
	var st := 0.0
	var v: Vector2 = TouchPad.stick_vector()
	if v != Vector2.ZERO:
		# the picture is tilted: right on the screen is +x −y on the ground, down is +x +y
		var to := Vector2(v.x * 0.5 + v.y, v.y - v.x * 0.5)
		st = clampf(wrapf(to.angle() - heading, -PI, PI) * 2.5, -1.0, 1.0)
		if grounded and vel.dot(Vector2.from_angle(heading)) < -0.3:
			st = -st                              # going backwards the wheels turn the nose the other way
	return Vector3(thumb_thr, st, jet)

func _autopilot() -> Vector3:
	# steer to auto_goal; back off and hop when stuck; keep out of liquids we cannot cross
	if mining >= 0 or dialog.visible:
		return Vector3.ZERO
	var to := auto_goal - rp
	var fv := vel.dot(Vector2.from_angle(heading))
	if to.length() < 4.0:
		return Vector3(-clampf(fv, -1.0, 1.0), 0, 0)
	var want := to.angle()
	if auto_turn > 0.0:
		want = heading + 1.4
	elif _blocked_liquid(rp + Vector2.from_angle(heading) * 14.0) or _blocked_liquid(rp + Vector2.from_angle(want) * 14.0):
		auto_turn = 1.0
	var obst := [[lander_pos, lander_r() + 2.0]]
	for bo in grid["boulders"]:
		obst.append([bo["p"], float(bo["r"]) + 3.0])
	for ob in obst:
		var op: Vector2 = ob[0]
		var od := op - rp
		if od.length() < float(ob[1]) + 10.0 and od.length() < to.length():
			var side := signf(Vector2.from_angle(want).cross(od))
			want -= side * 0.9 * clampf((float(ob[1]) + 10.0 - od.length()) / 10.0, 0.0, 1.0)
	var diff := wrapf(want - heading, -PI, PI)
	var thr := 1.0 if absf(diff) < 1.0 else 0.6
	# brake only when the stopping distance v² ÷ 2a (a = μ g, the most the tyres can give) reaches the goal
	var a_brake := maxf(_grip_n() / _mass_kg() * 0.6, 0.3)   # margin: on bumps in low g the wheels leave the ground
	var stop_d := fv * fv / (2.0 * a_brake) + 3.0
	if to.length() < stop_d:
		thr = -1.0 if fv > 1.5 else 0.3
	elif to.length() < stop_d + 6.0:
		thr = minf(thr, 0.5)
	if to.length() < 12.0 and absf(diff) > 1.0:
		thr = -0.5 if fv > 1.0 else 0.2        # facing away and close: slow down and turn, do not circle
	if fv > 16.0 + 3.0 * _g():
		thr = minf(thr, 0.0)                   # low gravity: the TV leaves the ground on bumps, so cruise slower
	if auto_back > 0.0:
		return Vector3(-1.0, -signf(diff), 0.0)
	var jet := 1.0 if auto_stuck > 1.5 else 0.0
	return Vector3(thr, clampf(diff * 2.0, -1.0, 1.0), jet)

func _blocked_liquid(p: Vector2) -> bool:
	if not Terrain.wet(grid, p):
		return false
	if _lava():
		return true
	return not GameState.ship.rover_floats() and float(grid["sea"]) - Terrain.ground(grid, p) > 0.8

func _stand_h(p: Vector2) -> float:
	# the height the TV's wheels (or floats) rest at
	if not Terrain.wet(grid, p) or _lava():
		return Terrain.ground(grid, p)
	if GameState.ship.rover_floats():
		return float(grid["sea"]) - 0.3
	return maxf(Terrain.ground(grid, p), float(grid["sea"]) - 0.8)

## what stops the TV here, and what to do about it
func _edge_say(p: Vector2) -> void:
	var front := p.y > W * 0.5 if round_world else maxf(p.x, p.y) > W - minf(p.x, p.y)
	var what := "The ground falls away in a sheer drop: the TV brakes itself." if front else "Cliffs: far too steep for any wheels."
	if front and float(grid["sea"]) > -1.0e8 and Terrain.ground(grid, p + (p - Vector2(W, W) * 0.5).normalized() * 10.0) < float(grid["sea"]):
		what = "Open %s from here on: too far for the TV." % String(grid["liquid"].get("name", "sea"))
	if round_world:
		_say_once("edge%d" % int(front), "The %s pole. %s Go east or west instead: that way leads right round." % ["south" if front else "north", what])
	else:
		_say_once("edge%d" % int(front), "%s This landing area ends here. For more ore, take off and land somewhere else on %s." % [what, String(b["name"])])

const STOP_A := 11.0            # m/s²: letting go or braking slows it at least this fast on any ground
const KNOCK_MAX := 5.0          # % of the hull: the most one bump or fall can cost
func _physics(delta: float) -> void:
	var s = GameState.ship
	var c := _controls()
	var m := _mass_kg()
	var g := _g()
	var fwd := Vector2.from_angle(heading)
	var slope := Terrain.slope_vec(grid, rp)
	var cos_t := 1.0 / sqrt(1.0 + slope.length_squared())
	var floating: bool = Terrain.wet(grid, rp) and s.rover_floats() and not _lava()
	var a := Vector2.ZERO
	var spd := vel.length()
	var fv := vel.dot(fwd)
	wheelspin = false
	boost_on = boost_hold and c.x > 0.0 and boost > 0.0 and grounded
	boost = maxf(0.0, boost - delta / BOOST_S) if boost_on else minf(1.0, boost + delta / BOOST_FILL_S)
	if boost_on and boost <= 0.0:
		boost_hold = false
	boost_look = move_toward(boost_look, 1.0 if boost_on else 0.0, delta * 6.0)
	if grounded:
		var grip := _grip_n(cos_t)
		if floating:
			grip = 1500.0                      # a propeller in the liquid, not wheels
		var bk := BOOST_V if boost_on else 1.0
		var want: float = c.x * s.rover_motor_kn() * 1000.0 * bk
		if boost_on:
			grip *= 1.4
		if c.x * fv > 0.0 and absf(fv) > s.rover_vmax() * bk:
			want = 0.0                         # governor: faster than the springs can follow
		if c.x * fv < -0.2:
			want = c.x * maxf(grip, STOP_A * m) # braking: wheels brake only as hard as they grip
		if absf(want) > grip and c.x * fv >= -0.2:
			wheelspin = c.x * fv >= 0.0
			want = signf(want) * grip
		a += fwd * want / m
		if absf(c.x) < 0.05 and not floating:     # let go and the motor brakes: it stops in a few lengths
			var hold := maxf(grip / m * 0.9, STOP_A)      # (the thrusters help it stop, even on ice)
			a -= fwd * clampf(fv / delta, -hold, hold)
		if not floating:                       # the slope pulls you downhill: g sinθ along the ground
			a -= slope * g / (1.0 + slope.length_squared())
		if spd > 0.05:                         # rolling resistance (or water drag on the floats)
			a -= vel / spd * minf(CRR * g * cos_t * (4.0 if floating else 1.0), spd / delta)
		# sideways grip: the tyres stop the TV sliding, up to μ g
		var side := fwd.orthogonal()
		var vs := vel.dot(side)
		var side_a := grip / m * STEER_K * (0.3 if floating else 1.0)
		var lat := side_a * delta
		vel -= side * clampf(vs, -lat, lat)
		# steering: as quick as the tyres can hold (turn rate ω = a ÷ v), and it swings round on the spot
		var rate := minf(TURN_RATE, side_a * 1.25 / maxf(absf(fv), 0.1)) * (1.0 if fv >= -0.3 else -1.0)
		heading += c.y * rate * delta
	else:
		# in the air the side thrusters still steer it: never a passenger
		heading += c.y * (1.8 if not jets_on else 1.0) * delta
		var aside := fwd.orthogonal()
		vel -= aside * clampf(vel.dot(aside), -12.0 * delta, 12.0 * delta)
		if absf(fv) < s.rover_vmax():
			a += fwd * c.x * 5.0
		if absf(c.x) < 0.05:
			a -= fwd * clampf(fv / delta, -9.0, 9.0)
	if spd > 0.01:                             # air drag: ½ ρ v² Cd A
		a -= vel / spd * minf(0.5 * _rho() * spd * spd * CD_A / m, spd / delta)
	vel += a * delta
	var wx: Dictionary = ev.update(delta, rp)
	# wind: the air pushes like drag, ½ ρ w² Cd A, where w is the wind speed (m/s)
	var wind: Vector2 = ev.wind_ms()
	var rel := wind - vel
	vel += rel * rel.length() * 0.5 * _rho() * CD_A / m * delta
	# geysers and plumes shove the TV directly
	vel += (Vector2(wx["push"]) - ev.wind) * 0.15 * delta
	_events(wx, delta)
	# jump jets
	jets_on = false
	var jet_n: float = s.rover_jet_kn() * 1000.0 * (MICRO_JET if micro_g() else 1.0)
	if c.z > 0.0 and jet_fuel > 0.0:
		jets_on = true
		jet_fuel = maxf(0.0, jet_fuel - delta * 0.45)
		if jet_n <= m * g and grounded:
			_say_once("jetweak", "Jets push %.1f kN but the TV weighs %.1f kN here: too heavy to lift off. (Better jets, or a lighter load.)" % [jet_n / 1000.0, m * g / 1000.0])
		if grounded and jet_n > m * g:
			grounded = false
			jumped = true
			vz = maxf(vz, 0.5)
			hop_peak = rz
			air_t = 0.0
		if not grounded:
			vz += jet_n / m * delta
			vel += fwd * jet_n * 0.25 / m * delta     # the nozzles tilt back a little
			if micro_g() and vz > escape_ms() * 0.35:
				vz = escape_ms() * 0.35          # the anchor line pays out no faster than this
				_say_once("escape", "Gentle! Escape speed here is only v = √(2gR) = %.1f m/s: a full burn would throw the TV into space. The anchor line holds it." % escape_ms())
	elif grounded:
		jet_fuel = minf(1.0, jet_fuel + delta * 0.12)
	# move
	var np := rp + vel * delta
	var inside := keep_in(np)
	if inside != np:                           # the edge of the map: cliffs at the back, a drop in front
		if inside.x != np.x: vel.x *= -0.2
		if inside.y != np.y: vel.y *= -0.2
		np = inside
		_edge_say(np)
	_lap(np.x - rp.x)
	# lava always stops a driving TV; deep water stops it without pontoons
	if grounded and _blocked_liquid(np) and not _blocked_liquid(rp):
		np = rp
		vel = -vel * 0.25
		var liq: Dictionary = grid["liquid"]
		_say_once("liq", "Lava ahead! The TV would melt. Jump narrow channels with the jets." if _lava() \
			else "Too deep: the TV would flood in the %s. Pontoons (at the Yard) let it float." % liq["name"])
	if np.distance_to(lander_pos) < lander_r() and rz < Terrain.ground(grid, lander_pos) + 16.0:   # the lander's legs
		var ln := (np - lander_pos).normalized()
		np = lander_pos + ln * lander_r()
		if vel.dot(ln) < 0.0:
			vel -= ln * vel.dot(ln) * 1.2
	for bo in grid["boulders"]:
		var bp: Vector2 = bo["p"]
		var rr := float(bo["r"]) + 1.8
		if np.distance_to(bp) < rr and rz < Terrain.ground(grid, bp) + float(bo["r"]) * 1.5:
			var nrm := (np - bp).normalized()
			np = bp + nrm * rr
			var vn := vel.dot(nrm)
			if float(bo["r"]) <= SMASH_R and vel.length() > SMASH_V:      # small rocks and bushes burst: drive on
				bo["hp"] = 0.0
				_hit_boulder(bo, 1.0)
				vel *= 0.94
				Sound.play("punch", -6.0)
				break
			if vn < 0.0:
				if -vn > 18.0:
					s.damage(minf(KNOCK_MAX, (-vn - 18.0) * 0.3))
					_burst(np, rz + 1.0, Color(1.0, 0.85, 0.5), 8)
					_msg("Crunch! Hit a boulder at %.0f m/s." % -vn)
				vel -= nrm * vn * 1.3
	var gh := _stand_h(np)
	if grounded:
		var follow := (gh - rz) / delta        # vertical speed needed to stay on the ground
		var g_down := _g_down() + _down_n() / m * 3.0      # the downthrusters hold it on over small bumps
		if follow < vz - g_down * delta * 1.5 and vel.length() > 2.0:
			grounded = false                   # the ground drops away faster than gravity pulls: airborne!
			hop_peak = rz
			air_t = 0.0
			vz -= _g_down() * delta
			rz += vz * delta
		else:
			vz = clampf(follow, -30.0, 30.0)
			rz = gh
	else:
		air_t += delta
		vz -= (_g_down() + _down_n() / m * 1.5) * delta    # and bring it back down sooner
		if _rho() > 0.0:
			vz -= signf(vz) * minf(0.5 * _rho() * vz * vz * CD_A / m * delta, absf(vz))
		rz += vz * delta
		hop_peak = maxf(hop_peak, rz)
		if rz <= gh:
			# what the springs feel is the speed into the ground, not straight down:
			# landing on a slope that falls away the way you are going is gentler
			var gsl := Terrain.slope_vec(grid, rp)
			# (driving fast into a rise is mostly the wheels climbing it: only a third of that reaches the springs)
			var rise := gsl.dot(vel)
			var impact := maxf(0.0, (rise * 0.35 if rise > 0.0 else rise) - vz) / sqrt(1.0 + gsl.length_squared())
			rz = gh
			grounded = true
			jumped = false
			_burst(np, gh, ground_mod.lightened(0.2), int(clampf(impact * 3.0, 3.0, 20.0)))
			if impact > s.rover_tol() and air_t > 0.45:      # (a real fall, not a bump taken fast)
				s.damage(minf(KNOCK_MAX, (impact - s.rover_tol()) * 0.5))
				_msg("Hard landing at %.1f m/s (springs take %.0f m/s). Hull damaged." % [impact, s.rover_tol()])
			if air_t > 0.6:
				GameState.story.note("rover_jump")
				hud_hop = "last hop %.1f s, %.1f m high" % [air_t, hop_peak - gh]
			vz = 0.0
			if Terrain.wet(grid, np) and _lava():
				s.damage(12.0)
				_msg("The TV came down in lava! Heavy damage. It scrambles back to solid ground.")
				np = last_dry
				vel = Vector2.ZERO
				rz = Terrain.ground(grid, np)
	rp = np
	_rewrap()
	if not Terrain.wet(grid, rp):
		last_dry = rp
	# suspension: each wheel follows the ground under it
	var fx := Vector2.from_angle(heading)
	var fy := fx.orthogonal()
	var xs := [1.15, 0.0, -1.15]
	for i in 3:
		for k in 2:
			var side := 1.1 if k == 0 else -1.1
			var wp := rp + (fx * float(xs[i]) + fy * side) * model.S
			var target := clampf((_stand_h(wp) - rz) / model.S, -0.25, 0.25) if grounded else -0.18
			wheel_dz[i * 2 + k] = lerpf(wheel_dz[i * 2 + k], target, clampf(delta * 14.0, 0.0, 1.0))
	spin += vel.dot(fwd) / 0.45 * delta / model.S * (1.6 if wheelspin else 1.0)
	if grounded and (vel.length() > 3.0 or wheelspin) and randf() < delta * (6.0 + vel.length() * 1.6 + (20.0 if boost_on else 0.0)):
		var back := rp - fwd * 1.6 * model.S
		parts.append({"p": back, "z": Terrain.surface(grid, back), "v": -vel * 0.2 + Vector2(randf_range(-2, 2), randf_range(-2, 2)),
			"vz": randf_range(1.0, 3.0), "life": 0.9, "col": ground_mod.lightened(0.25), "r": 1.6 + vel.length() * 0.05, "dust": true})
	if grounded and vel.length() > 0.5 and (tracks.is_empty() or tracks[-1]["p"].distance_to(rp) > 2.5):
		tracks.append({"p": rp, "a": heading})
		if tracks.size() > 300:
			tracks.pop_front()
	if has_goal():                     # the autopilot notices being stuck
		if vel.length() < 0.6 and c.x != 0.0 and mining < 0:
			auto_stuck += delta
		else:
			auto_stuck = maxf(0.0, auto_stuck - delta)
		if auto_stuck > 3.0:
			auto_back = 1.2
			auto_stuck = 0.0
		auto_back = maxf(0.0, auto_back - delta)
		auto_turn = maxf(0.0, auto_turn - delta)

# --- messages: the toast line is one line across the 640 px screen, so long messages are
# split at a sentence or clause break and shown one after the other
var msg_q: Array = []
var msg_t := 0.0
const MSG_W := 620.0
const MSG_SIZE := 10

## by touch the messages go at the top, between the left-hand buttons and the scanner: at the bottom
## they lay under FIRE, ACTION and the stick. There they wrap in full, so they are not split up either.
func toast_area() -> Rect2:
	if not TouchPad.active:
		return Rect2()
	var x0 := 8.0
	for r in TouchPad.pad_rects():
		if (r as Rect2).get_center().x < 160.0 and (r as Rect2).position.y < 200.0:
			x0 = maxf(x0, (r as Rect2).end.x + 6.0)
	return Rect2(x0, 42.0, 480.0 - x0, 120.0)

## a panel is open (the lander, a find): no thumb buttons over its own ones
func touch_controls() -> Dictionary:
	return {} if dialog != null and dialog.visible else TouchPad.LAYOUTS["RoverSurface"]

func _msg(text: String) -> void:
	var parts := [UI.words(text)] if TouchPad.active else _split_msg(UI.words(text))
	if TouchPad.active and t <= 0.0:          # still landing: wait a frame, or it is put where the buttons are
		msg_q.append_array(parts)
		return
	if msg_t <= 0.0 and msg_q.is_empty():
		msg_t = _read_s(parts[0])
		GameState.say(parts.pop_front())
	msg_q.append_array(parts)

func _split_msg(text: String) -> Array:
	var font := get_theme_default_font()
	var out := []
	var rest := text.strip_edges()
	while font.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1, MSG_SIZE).x > MSG_W:
		var cut := -1
		var best_rank := 9
		for i in range(rest.length() - 1, 0, -1):
			if font.get_string_size(rest.substr(0, i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, MSG_SIZE).x > MSG_W:
				continue
			# prefer the end of a sentence, then a clause, then any space
			var ch := rest[i]
			var rank := 0 if (ch in ".!?" and rest.substr(i + 1, 1) == " ") else (1 if (ch in ";:" and rest.substr(i + 1, 1) == " ") else (2 if ch == "," else (3 if ch == " " else 9)))
			if rank < best_rank:
				best_rank = rank
				cut = i
			if rank == 0 or i < rest.length() / 3:
				break
		if cut < 0:
			break
		out.append(rest.substr(0, cut + 1).strip_edges())
		rest = rest.substr(cut + 1).strip_edges()
	out.append(rest)
	return out

func _read_s(text: String) -> float:
	return clampf(text.length() / 18.0, 3.0, 8.0) if TouchPad.active else 3.0

func _tick_msgs(delta: float) -> void:
	if msg_t > 0.0:
		msg_t -= delta
	elif not msg_q.is_empty():
		msg_t = _read_s(msg_q[0]) * (1.0 if msg_q.size() < 3 else 0.6)     # a backlog moves faster
		GameState.say(msg_q.pop_front())

func _say_once(key: String, text: String) -> void:
	if float(said.get(key, -99.0)) + 12.0 < t:
		said[key] = t
		_msg(text)

## Weather and wildlife wear the hull down, but never below 10%: the last plating is the
## pressure cabin, and the crew are warned to leave rather than left with a dead ship.
func _hazard(pc: float) -> void:
	var s = GameState.ship
	if s.hull <= 10.0:
		_say_once("hull_low", "Hull critical. The cabin is holding, but lift off and get repairs.")
		return
	s.damage(pc)
	s.hull = maxf(s.hull, 10.0)

func _events(wx: Dictionary, delta: float) -> void:
	var s = GameState.ship
	if float(wx["hurt"]) > 0.0:
		_hazard(float(wx["hurt"]))
	if String(wx["say"]) != "":
		_msg(wx["say"])
	if float(wx.get("quake", 0.0)) > 0.0:
		GameState.story.note("quake")
		if float(wx["quake"]) >= 5.0:
			GameState.story.note("quake5")
		if grounded and mining < 0:            # the ground jolts the TV
			grounded = false
			vz = minf(float(wx["quake"]) * 0.4, 3.0)
	if ev.level > 0.6:
		storm_t += delta
		if storm_t > 8.0 and not storm_noted:
			storm_noted = true
			GameState.story.note("storm_drive")
			_msg("You drove through the storm. The Weather Office will want this data.")
	if wx["stop_mining"] and mining >= 0:
		mining = -1
		mine_t = 0.0
	if wx["uncover"]:
		for d in deposits:
			if d.get("buried", false) and d["pos"].distance_to(rp) < 120.0:
				d["buried"] = false
				d["revealed"] = true

# --- weapons -------------------------------------------------------------------------

func _weapon() -> String:
	return weapons[weapon_i % weapons.size()]

func _muzzle_v(kind: String) -> float:
	return {"mortar": lerpf(8.0, 30.0, clampf(charge, 0.0, 1.0)), "net": lerpf(6.0, 20.0, clampf(charge, 0.0, 1.0))}.get(kind, 45.0)

func _fire() -> void:
	var kind := _weapon()
	var fwd := Vector2.from_angle(heading)
	var mz := model.muzzle
	var p0 := Vector2(mz.x, mz.y)
	if p0 == Vector2.ZERO:
		p0 = rp
		mz = Vector3(rp.x, rp.y, rz + 3.0)
	match kind:
		"stun":
			shots.append({"kind": kind, "p": p0, "z": mz.z, "v": fwd * 45.0 + vel, "vz": 0.0, "life": 1.4})
			fire_cd = 0.4
		"mortar", "net":
			var v := _muzzle_v(kind)
			var ang := deg_to_rad(45.0 if kind == "mortar" else 25.0)
			shots.append({"kind": kind, "p": p0, "z": mz.z, "v": fwd * v * cos(ang) + vel, "vz": v * sin(ang), "life": 30.0})
			fire_cd = 1.2 if kind == "mortar" else 0.8
		"laser":
			laser_t = 0.6
			fire_cd = 0.7
		"sonic":
			if _rho() < 0.001:
				_msg("No air here: the sonic pulse makes no sound at all. Sound needs something to travel through.")
			else:
				sonic_r = 0.0
			fire_cd = 1.5
	charge = -1.0

func _update_shots(delta: float) -> void:
	var g := _g()
	for sh in shots.duplicate():
		sh["life"] = float(sh["life"]) - delta
		var p: Vector2 = sh["p"]
		if sh["kind"] == "stun":
			p += Vector2(sh["v"]) * delta
			sh["z"] = maxf(float(sh["z"]) - delta * 1.0, Terrain.surface(grid, p) + 1.0)
		else:
			sh["vz"] = float(sh["vz"]) - g * delta
			p += Vector2(sh["v"]) * delta
			sh["z"] = float(sh["z"]) + float(sh["vz"]) * delta
		sh["p"] = p
		var hit := false
		for c in life.critters:
			if c["p"].distance_to(p) < 5.0 and absf(float(sh["z"]) - Terrain.surface(grid, c["p"])) < 6.0:
				_hit_critter(c, String(sh["kind"]))
				hit = true
				break
		if not hit:
			for bo in grid["boulders"]:
				if Vector2(bo["p"]).distance_to(p) < float(bo["r"]) + 1.0 and float(sh["z"]) < Terrain.ground(grid, bo["p"]) + float(bo["r"]) * 2.0:
					_hit_boulder(bo, 3.0 if sh["kind"] == "mortar" else 0.6)
					hit = true
					break
		if hit or float(sh["z"]) <= Terrain.surface(grid, p) or float(sh["life"]) <= 0.0 or p.y < 0 or p.y > W or (not round_world and (p.x < 0 or p.x > W)):
			if sh["kind"] == "mortar":
				_blast(p)
			elif sh["kind"] == "net" and not hit:
				_burst(p, Terrain.surface(grid, p), Color(0.6, 0.9, 0.6), 5)
			shots.erase(sh)
	if laser_t > 0.0:
		laser_t -= delta
		var fwd := Vector2.from_angle(heading)
		for c in life.critters:
			var off: Vector2 = c["p"] - rp
			if off.dot(fwd) > 0.0 and off.dot(fwd) < 35.0 and absf(off.dot(fwd.orthogonal())) < 4.0:
				_hit_critter(c, "laser")
		for bo in (grid["boulders"] as Array).duplicate():
			var off: Vector2 = Vector2(bo["p"]) - rp
			if off.dot(fwd) > 0.0 and off.dot(fwd) < 35.0 and absf(off.dot(fwd.orthogonal())) < float(bo["r"]) + 1.0:
				_hit_boulder(bo, delta * 4.0)
	if sonic_r >= 0.0:
		sonic_r += 40.0 * delta
		for c in life.critters:
			var off: Vector2 = c["p"] - rp
			if absf(off.length() - sonic_r) < 3.0:
				c["v"] = off.normalized() * 14.0
				c["stun"] = maxf(float(c.get("stun", 0.0)), 1.5)
		if sonic_r > 32.0:
			sonic_r = -1.0

func _hit_critter(c: Dictionary, kind: String) -> void:
	var st = GameState.story
	if kind == "net":
		var f := SurfaceLife.species(c["sp"])
		if not c["sp"] in st.bestiary:
			c["done"] = true
			c["scan"] = 1.0
			_catalogue(String(c["sp"]))
		var key := "specimen_" + String(c["sp"])
		if not st.flag(key):
			st.set_flag(key)
			st.note("specimen")
			GameState.ship.credits += 600.0
			_msg("Netted a live %s for the Zoological Society: +600 MU. It is released after study." % f["name"])
		else:
			_msg("Another %s: the Society already has one. You let it go." % f["name"])
		c["stun"] = 6.0
		_burst(c["p"], Terrain.surface(grid, c["p"]) + 1.0, Color(0.6, 0.9, 0.6), 10)
		return
	c["stun"] = maxf(float(c.get("stun", 0.0)), 5.0 if kind != "laser" else 3.0)
	_burst(c["p"], Terrain.surface(grid, c["p"]) + 2.0, Color(0.6, 0.8, 1.0), 6)

func _hit_boulder(bo: Dictionary, dmg: float) -> void:
	bo["hp"] = float(bo["hp"]) - dmg
	if randf() < 0.3:
		_burst(bo["p"], Terrain.ground(grid, bo["p"]) + float(bo["r"]), Color(0.75, 0.7, 0.6), 3)
	if float(bo["hp"]) <= 0.0 and bo in grid["boulders"] and bo.has("plant"):
		grid["boulders"].erase(bo)
		_burst(bo["p"], Terrain.ground(grid, bo["p"]) + 2.0, Color(0.35, 0.55, 0.3), 14)
		return                                  # a felled tree holds no ore
	if float(bo["hp"]) <= 0.0 and bo in grid["boulders"]:
		grid["boulders"].erase(bo)
		_burst(bo["p"], Terrain.ground(grid, bo["p"]) + 1.0, Color(0.8, 0.75, 0.65), 18)
		var mins: Dictionary = b.get("minerals", {})
		if not mins.is_empty() and randf() < 0.7:
			var id: String = mins.keys()[randi() % mins.size()]
			deposits.append({"id": id, "pos": bo["p"], "tonnes": snappedf(randf_range(0.4, 1.2), 0.1), "purity": snappedf(randf_range(0.5, 0.9), 0.01),
				"revealed": true, "buried": false})
			_msg("The boulder splits open: ore chips inside!")

func _blast(p: Vector2) -> void:
	var z := Terrain.surface(grid, p)
	for k in 26:
		parts.append({"p": p, "z": z, "v": Vector2.from_angle(randf() * TAU) * randf_range(2, 10), "vz": randf_range(3, 12),
			"life": randf_range(0.8, 2.0), "col": Color(1.0, randf_range(0.5, 0.9), 0.3) if k < 10 else ground_mod.lightened(0.1), "r": 2.5})
	for bo in (grid["boulders"] as Array).duplicate():
		if Vector2(bo["p"]).distance_to(p) < 9.0:
			_hit_boulder(bo, 5.0)
	for c in life.critters:
		if c["p"].distance_to(p) < 10.0:
			_hit_critter(c, "mortar")
	if p.distance_to(rp) < 6.0:
		GameState.ship.damage(4.0)
	# seismic echo: sound from the blast reflects off denser rock below
	var n := 0
	for d in deposits:
		if not d["revealed"] and d["pos"].distance_to(p) < 45.0:
			d["revealed"] = true
			d["buried"] = false
			n += 1
	_msg("Seismic echo from the blast: %s." % ("%d buried deposits mapped" % n if n > 0 else "nothing dense below"))
	GameState.story.note("seismic_shot")

func _burst(p: Vector2, z: float, col: Color, n: int) -> void:
	for k in n:
		parts.append({"p": p, "z": z, "v": Vector2.from_angle(randf() * TAU) * randf_range(1, 5), "vz": randf_range(1, 5),
			"life": randf_range(0.4, 1.0), "col": col, "r": 1.6})

func _update_parts(delta: float) -> void:
	var g := maxf(_g(), 0.3)
	for p in parts.duplicate():
		p["life"] = float(p["life"]) - delta
		if p.get("dust", false) and _rho() > 0.0:
			p["vz"] = float(p["vz"]) * (1.0 - delta * 1.5)      # dust hangs in air...
		else:
			p["vz"] = float(p["vz"]) - g * delta               # ...but flies in a clean arc where there is none
		p["p"] = Vector2(p["p"]) + Vector2(p["v"]) * delta
		p["z"] = maxf(float(p["z"]) + float(p["vz"]) * delta, Terrain.surface(grid, p["p"]))
		if float(p["life"]) <= 0.0:
			parts.erase(p)
	if parts.size() > 400:
		parts = parts.slice(parts.size() - 400)

# --- main loop ------------------------------------------------------------------------

func _scan_range() -> float:
	return (110.0 + GameState.ship.scan_bonus_px() * 0.4) * (ev.scan_mult() if ev != null else 1.0)      # wide enough for a rover that covers 30 m a second

func _process(delta: float) -> void:
	_place_keys()
	if launching != null:
		position = Vector2.ZERO
		return
	delta = minf(delta, 0.05)
	overview_t = maxf(0.0, overview_t - delta)
	_tick_msgs(delta)
	t += delta
	var s = GameState.ship
	if "--launchdemo" in OS.get_cmdline_user_args():
		if t > 1.0:
			_launch()
			return
	elif "--enterruins" in OS.get_cmdline_user_args():   # demo: survey the ruin and go in
		if t > 1.5 and find_kind == "ruin" and not said.has("ruin_in") and not GameState.ctx.get("from_ruin", false):
			said["ruin_in"] = true
			tv = find_pos + Vector2(6, 6)
			_find()
			_save_trip()
			print("RUIN enter: ", ruins_open(), " rooms ", ruin_rooms())
			if ruins_open():
				enter_ruins()
	elif "--minedemo" in OS.get_cmdline_user_args():
		overview_t = 0.0                         # the drill is the point of this clip
		_mine_demo()
	elif "--fieldguide" in OS.get_cmdline_user_args():   # demo: scan everything here, then open the guide
		if not said.has("fg_setup"):
			said["fg_setup"] = true
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--tier="):
					GameState.story.difficulty = a.substr(7)
				if a.begins_with("--meet="):          # demo: make sure that species is here
					var want := a.substr(7)
					var has := false
					for c in life.critters:
						has = has or c["sp"] == want
					if not has and not SurfaceLife.species(want).is_empty():
						life._spawn(SurfaceLife.species(want), keep_in(rp + Vector2(60, -40)))
		if t > 0.8 and not said.has("fg_drive") and not life.critters.is_empty():
			said["fg_drive"] = true
			var target: Dictionary = life.critters[0]
			for a in OS.get_cmdline_user_args():      # --meet=thornback drives up to that species
				if a.begins_with("--meet="):
					for c in life.critters:
						if c["sp"] == a.substr(7):
							target = c
			var fl := float(SurfaceLife.species(target["sp"]).get("flight_m", 0.0))
			tv = keep_in(Vector2(target["p"]) + Vector2(1, 1).normalized() * maxf(fl * 1.3, 12.0))
			cam = rp
		if t > 3.5 and not said.has("fg"):
			said["fg"] = true
			for c in life.critters:
				c["done"] = true
				_catalogue(c["sp"])
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--tier="):
					GameState.story.difficulty = a.substr(7)
			open_field_guide()
			if "--temper" in OS.get_cmdline_user_args():
				var fg = get_child(get_child_count() - 1)
				fg.page = "temper"
				fg.tab_btn.text = "FOOD WEB"
	elif "--touchsteer" in OS.get_cmdline_user_args():     # demo: two pretend thumbs drive it
		overview_t = 0.0
	elif "--drivedemo" in OS.get_cmdline_user_args():     # demo: a fast lap round the site, boosting on the straights
		_drive_demo()
	elif "--roverdemo" in OS.get_cmdline_user_args():
		_demo()
	for k in 2:
		_physics(delta * 0.5)
	if charge >= 0.0:
		charge = minf(1.0, charge + delta * 0.7)
	fire_cd = maxf(0.0, fire_cd - delta)
	_update_shots(delta)
	_update_parts(delta)
	for c in chunks:
		c["f"] = float(c["f"]) + delta * 2.6
	for c in chunks.filter(func(c): return float(c["f"]) >= 1.0):
		pops.append({"y": 0.0, "life": 0.7, "text": "+0.1 t"})
	chunks = chunks.filter(func(c): return float(c["f"]) < 1.0)
	for pp in pops:
		pp["y"] = float(pp["y"]) - delta * 22.0
		pp["life"] = float(pp["life"]) - delta
	pops = pops.filter(func(pp): return float(pp["life"]) > 0.0)
	var lr: Dictionary = life.update(delta, rp)
	if float(lr["hurt"]) > 0.0:
		_hazard(float(lr["hurt"]))
	if String(lr["scanned"]) != "":
		_catalogue(String(lr["scanned"]))
	if String(lr["warn"]) != "":
		_creature_warning(String(lr["warn"]))
	if String(lr["tip"]) != "" and grounded and vel.length() > 1.5:
		# driving onto a pancake crawler: it is heavy and does not move, so the rover lurches up
		vz = 3.0
		grounded = false
		_hazard(0.6)
		_say_once("tip_" + String(lr["tip"]), "The pancake crawler did not move! The rover bucks over its shell. Drive round indifferent creatures.")
	position = ev.offset()
	if pulse_cd > 0.0:
		pulse_cd -= delta
	if pulse_r >= 0.0:
		pulse_r += 170.0 * delta
		for d in deposits:
			if not d["revealed"] and rp.distance_to(d["pos"]) <= pulse_r and pulse_r <= _scan_range() \
					and (not d.get("buried", false) or s.deep_scan()):
				d["revealed"] = true
		if pulse_r <= _scan_range() and life.reveal(rp, pulse_r):
			_msg("The pulse finds something regular and very old under the dust. An artefact?")
		if pulse_r > _scan_range():
			pulse_r = -1.0
	# the drill arm unfolds before the bit can bite
	arm = move_toward(arm, 1.0 if mining >= 0 else 0.0, delta * 4.5)
	if mining >= 0:
		vel = vel.move_toward(Vector2.ZERO, delta * 12.0)
		if arm >= 1.0:
			var d: Dictionary = deposits[mining]
			var rate := dig_rate(d)
			var room: float = maxf(s.cargo_cap_t() - s.cargo_mass_t(), 0.0)
			var want := minf(float(d["tonnes"]), room)
			drill_a += delta * 42.0
			mine_t += delta
			var step := minf(rate * delta, want - dug_t)
			dug_t += maxf(step, 0.0)
			chunk_acc += maxf(step, 0.0)
			var hard: bool = not d.get("pump", false) and _dig_mj(d) >= 0.7
			var ore_col := _ore_col(d)
			# sparks on hard rock, a spray of grit and crystals on soft ground or ice
			for i in int(ceil(delta * (55.0 if hard else 35.0))):
				var back := rp + Vector2.from_angle(heading) * 2.5 * model.S      # the drill works in front of the cab
				var spark := hard and randf() < 0.55
				parts.append({"p": back, "z": Terrain.surface(grid, back) + 0.2, "v": Vector2.from_angle(randf() * TAU) * randf_range(2, 7 if spark else 4),
					"vz": randf_range(3, 9 if spark else 6), "life": 0.35 if spark else 0.8, "col": Color(1.0, 0.9, 0.5) if spark else ore_col.lerp(ground_mod, 0.4), "r": 0.8 if spark else 1.4})
			# a lump of ore pops up into the bin for every 0.1 t cut
			while chunk_acc >= 0.1:
				chunk_acc -= 0.1
				chunks.append({"f": 0.0, "col": ore_col, "spin": randf() * TAU, "off": randf_range(-4.0, 4.0)})
			if dug_t >= want - 0.001:
				_finish_mine()
	# the camera eases after the TV, looking a little ahead
	var look := rp + (vel * 0.75).limit_length(24.0)      # further ahead the faster it goes: you see what is coming
	var k2 := 1.0 - exp(-delta * 4.5)
	cam = cam.lerp(look, k2)
	cam_z = lerpf(cam_z, rz, k2)
	nearest_r = 999.0
	for d in deposits:
		nearest_r = minf(nearest_r, rp.distance_to(d["pos"]))
	if "--texpan" in OS.get_cmdline_user_args():   # demo: the camera sweeps a slow arc over the site
		# glide from the lander to the nearest liquid (or the caldera), then circle it
		var goal := lander_pos + Vector2(W * 0.2, 0.0)
		var best := 1e9
		for q in liquid_spots:
			if Vector2(q).distance_to(lander_pos) < best:
				best = Vector2(q).distance_to(lander_pos)
				goal = q
		if Vector2(grid["caldera"]).x >= 0.0:
			goal = grid["caldera"]
		var a := t * 0.3
		cam = lander_pos.lerp(goal, clampf(t / 4.0, 0.0, 1.0)) + Vector2(cos(a), sin(a)) * minf(t * 6.0, 45.0)
		cam_z = Terrain.ground(grid, cam)
	_hud()
	_redraw()

func biome_text() -> String:
	# the Whittaker chart worked out for this spot: warmth and wetness pick the plants
	var bio: Dictionary = grid.get("biome", {})
	if bio.is_empty():
		return ""
	return "BIOME  %s: mean %d °C and wetness %d%% → %s on the Whittaker chart (warmth × wetness decide the plants)" % [
		String(bio["name"]).to_upper(), int(round(float(bio["temp_c"]))), int(float(bio["wet"]) * 100.0), bio["name"]]

func geo_text() -> String:
	var info: Dictionary = grid["info"]
	var hh := Terrain.ground(grid, rp)
	match String(info["cls"]):
		"canyon":
			var depth: float = float(grid["pad"]) + 48.0 - hh
			return "CANYON  layer %d m below the rim: age = depth ÷ rate = %d m ÷ %d m per million years ≈ %.1f million years (deeper = older)" % [
				int(maxf(depth, 0.0)), int(maxf(depth, 0.0)), int(Terrain.SEDIMENT_M_PER_MYR), Terrain.layer_age_myr(grid, hh)]
		"plateau":
			var alt: float = Terrain.alt_m(float(info["h"]))
			if float(b.get("pressure_bar", 0.0)) > 0.01:
				return "PLATEAU  %d m up: air cools 6.5 °C per km, so %.1f km × 6.5 = %d °C cooler than at sea level" % [int(alt), alt / 1000.0, int(alt / 1000.0 * 6.5)]
			return "PLATEAU  %d m up. No air here, so height does not make it colder" % int(alt)
		"dunes":
			return "DUNES  soft sand: grip × %.2f. Wind blows up the gentle side and sand slides down the steep side" % float(info["grip"])
		"glacier":
			return "%s  %d °C: snow packs into ice. Grip × %.2f, so push = μ m g falls too" % [String(info["name"]).to_upper(), int(info["temp_c"]), float(info["grip"])]
		"volcano":
			return "VOLCANO  the cone is layers of lava from many eruptions; the caldera formed when the magma below drained and the top collapsed"
		"delta":
			return "DELTA  the river slows where it meets the %s, so it drops its load: heavy grains first, then sand, then fine mud" % String(info["liquid"].get("name", "sea"))
		"lake":
			return "LAKE  a hollow with no outlet: liquid gathers, and as it evaporates, salts are left round the shore"
	return _water_text()

func _water_text() -> String:
	for d in deposits:
		if d.get("placer", false):
			return "PLACER  the stream slowed here as the slope flattened: heavy grains (dense %s) dropped first, light sand was carried on" % GameState.galaxy.minerals[d["id"]]["name"].to_lower()
		if d.get("evaporite", false):
			return "SALT FLAT  water pooled in this hollow with no way out and dried up; the dissolved %s stayed behind" % GameState.galaxy.minerals[d["id"]]["name"].to_lower()
	return ""

func _hud() -> void:
	var s = GameState.ship
	if ruin_btn:
		ruin_btn.visible = ruins_open() and find_done and rp.distance_to(find_pos) < 14.0 and launching == null
	var gt := geo_text()
	var bt := biome_text()
	geo_label.text = gt + ("\n" if gt != "" and bt != "" else "") + bt
	var m := _mass_kg()
	var g := _g()
	var wpn := _weapon()
	var lift: String = "lifts" if s.rover_jet_kn() * 1000.0 > m * g else "too weak"
	if micro_g():
		lift = "puffs %d%%, escape %.1f m/s" % [int(MICRO_JET * 100.0), escape_ms()]
	hud.text = ("" if TouchPad.active else "W/S A/D drive  Shift boost  Space jets  Q scan  F fire  R weapon  E use   ") + "Hull %d%%  Cargo %.1f/%d t %s\n%s   %.0f m/s   boost %d%%   slope %d°   %s%s" % [
		int(s.hull), s.cargo_mass_t() + (dug_t if mining >= 0 else 0.0), int(s.cargo_cap_t()), " DRILLING…" if mining >= 0 else (" WHEELSPIN" if wheelspin else ""),
		ev.hud(), vel.length(), int(boost * 100.0), int(rad_to_deg(atan(Terrain.slope_vec(grid, rp).length()))), wpn.to_upper(),
		("  range v²/g = %d m" % int(pow(_muzzle_v(wpn), 2) / g)) if wpn == "mortar" else ""]
	if mining >= 0:
		var d: Dictionary = deposits[mining]
		var cls: int = GameState.ship.fitted_class("drill")
		hud2.text = "DRILL  rate = power ÷ energy per tonne = %.2f MW ÷ %.2f MJ/t = %.2f t/s%s   %s %.1f of %.1f t" % [
			drill_kw() / 1000.0, _dig_mj(d), dig_rate(d), ("  (class %d: ×%s)" % [cls, _mult_txt(GameState.ship.drill_speed())]) if cls > 1 else "  (stock drill)",
			"pumped" if d.get("pump", false) else "cut", dug_t, float(d["tonnes"])]
		return
	hud2.text = "TV %.1f t (bin %.1f t)  weight %.1f kN  grip %.1f kN  motor %d kN  jets %d kN (%s) %d%%  g %.2f m/s²  %s" % [
		m / 1000.0, load_t, m * g / 1000.0, _grip_n() / 1000.0, int(s.rover_motor_kn()), int(s.rover_jet_kn()), lift, int(jet_fuel * 100.0), g, hud_hop]
	if micro_g():
		hud2.text += "   ANCHOR LINE +%.1f kN: grip = μ (m g + D + F)" % (ANCHOR_N / 1000.0)

func _drive_demo() -> void:
	overview_t = 0.0
	for a in OS.get_cmdline_user_args():           # --go=east drives one way for ever: to the edge, or right round
		if a.begins_with("--go="):
			var way: Vector2 = {"east": Vector2.RIGHT, "west": Vector2.LEFT, "north": Vector2.UP, "south": Vector2.DOWN}.get(a.substr(5), Vector2.RIGHT)
			auto_goal = rp + way * 60.0
			return
	var pts := [Vector2(0.72, 0.62), Vector2(0.8, 0.3), Vector2(0.45, 0.2), Vector2(0.2, 0.4), Vector2(0.3, 0.75), Vector2(0.6, 0.82)]
	var k := int(said.get("lap", 0))
	auto_goal = _dry_spot(Vector2(pts[k % pts.size()]) * W)
	if rp.distance_to(auto_goal) < 45.0:
		said["lap"] = k + 1
	var off := absf(wrapf((auto_goal - rp).angle() - heading, -PI, PI))
	boost_hold = off < 0.25 and rp.distance_to(auto_goal) > 80.0
	if int(t * 30.0) % 15 == 0:
		print("DRIVE t=%.1f v=%.1f boost=%.2f grounded=%s lap=%d hull=%d at=%s" % [t, vel.length(), boost, str(grounded), k, int(GameState.ship.hull), str(rp.round())])

func _demo() -> void:
	# --roverdemo: scan, drive briskly to ore, drill, drive back to the lander (about 12 s).
	# Add --tricks for the old showcase: a seismic shell and a hop with the jets.
	if t < 0.2 and pulse_r < 0.0:
		pulse_r = 0.0
		pulse_cd = 1.2
		overview_t = minf(overview_t, 1.0)
	if t > 0.9 and not has_goal() and mining < 0 and not said.has("demo_mined"):
		var best := -1
		for i in deposits.size():
			var dd := rp.distance_to(deposits[i]["pos"])
			# ore about 25 m away: far enough to see the TV get up to speed, near enough for a quick loop
			if dd > 12.0 and (best < 0 or absf(dd - 25.0) < absf(rp.distance_to(deposits[best]["pos"]) - 25.0)):
				best = i
		if best < 0:
			for i in deposits.size():
				if deposits[i]["revealed"] and (best < 0 or rp.distance_to(deposits[i]["pos"]) < rp.distance_to(deposits[best]["pos"])):
					best = i
		if best >= 0:
			deposits[best]["revealed"] = true
		auto_goal = deposits[best]["pos"] if best >= 0 else rp + Vector2(-60, -40)
	if has_goal() and rp.distance_to(auto_goal) < 6.5 and mining < 0 and not said.has("demo_mined"):
		auto_goal = Vector2(-1, -1)
		vel = Vector2.ZERO
		said["demo_mined"] = t
		_interact()
	if "--aptrace" in OS.get_cmdline_user_args() and int(t * 30.0) % 30 == 0:
		print("RV t=%.1f v=%.1f goal=%.0f m mining=%d grounded=%s thr=%s dialog=%s back=%.1f stuck=%.1f" % [t, vel.length(), rp.distance_to(auto_goal) if has_goal() else -1.0, mining, str(grounded), str(_controls()), str(dialog.visible), auto_back, auto_stuck])
	if not "--tricks" in OS.get_cmdline_user_args():
		# drill done: drive back to the lander and stop
		if said.has("demo_mined") and mining < 0 and arm < 0.3 and not said.has("demo_home"):
			said["demo_home"] = t
			auto_goal = lander_pos + Vector2(1, 1).normalized() * (lander_r() + 8.0)
		if said.has("demo_home") and rp.distance_to(auto_goal) < 6.0 and not said.has("demo_back"):
			said["demo_back"] = t
			auto_goal = Vector2(-1, -1)
			print("ROVERDEMO back at the lander at t = %.1f s" % t)
		if (said.has("demo_back") and t > float(said["demo_back"]) + 1.0) or t > 20.0:
			get_tree().quit()
		return
	if (said.has("demo_mined") or t > 16.0) and mining < 0 and arm < 0.05 and t > 3.0 and not said.has("demo_shot"):
		said["demo_shot"] = t
		auto_goal = Vector2(-1, -1)
		if not "mortar" in weapons:
			weapons.append("mortar")
		weapon_i = weapons.find("mortar")
		charge = 0.0
	if said.has("demo_shot") and charge >= 0.7:
		_fire()
	if said.has("demo_shot") and t > float(said["demo_shot"]) + 4.0 and not said.has("demo_hop"):
		said["demo_hop"] = t
		auto_goal = rp + Vector2.from_angle(heading + 0.5) * 80.0
	jets_hold = said.has("demo_hop") and t > float(said["demo_hop"]) + 1.5 and t < float(said["demo_hop"]) + 2.4
	if t > 30.0:
		get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or dialog.visible:
		return
	if event.pressed and not event.echo and event.keycode == KEY_Z:
		overview_on = not overview_on
		overview_t = 0.0
		_redraw()
		return
	if event.pressed and not event.echo and event.keycode == KEY_G and launching == null:
		open_field_guide()
		return
	if event.keycode == KEY_F:
		if _weapon() in ["mortar", "net"]:
			if event.pressed and not event.echo and fire_cd <= 0.0:
				charge = 0.0
			elif not event.pressed and charge >= 0.0:
				_fire()
		elif event.pressed and not event.echo and fire_cd <= 0.0:
			_fire()
		return
	if not (event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_Q, KEY_TAB:
			if pulse_cd <= 0.0:
				pulse_r = 0.0
				pulse_cd = 1.2
		KEY_R:
			weapon_i = (weapon_i + 1) % weapons.size()
			charge = -1.0
			_msg("Weapon: %s." % {"stun": "stun bolt", "mortar": "seismic mortar (hold F to charge)", "net": "specimen net (hold F)", "laser": "cutting laser", "sonic": "sonic pulse"}.get(_weapon(), _weapon()))
		KEY_E, KEY_ENTER:
			_interact()

# --- interactions ----------------------------------------------------------------------

## for a controller (autoload/Pad.gd): the stick drives, the D-pad steps through the buttons on screen
func pad_state() -> String:
	return "dpad" if launching == null and input_on else ""

# --- ruins: the RuinExplore scene (built by the ruins session) ---------------------------
const RUIN_SCENE := "res://src/scenes/RuinExplore.tscn"
var ruin_btn: Button
var helps: Control               # the [?] row (mouse and keys)
var help_btn: Button             # one [?] for them all (touch)
var help_list: VBoxContainer

func _place_keys() -> void:
	helps.visible = not TouchPad.active
	help_btn.visible = TouchPad.active
	if not TouchPad.active:
		help_list.visible = false
	ruin_btn.position = Vector2(270, 264) if TouchPad.active else Vector2(390, 300)      # by touch, clear of ACTION

func ruins_open() -> bool:
	return find_kind == "ruin" and ResourceLoader.exists(RUIN_SCENE)

func _ruin_prompt() -> void:
	if ruins_open():
		_msg("%s %s to go inside." % ["An airlock, half buried." if String(b.get("ruin", "")) == "lost_colony" else "A way in under the carvings.", "Tap ENTER RUINS" if TouchPad.active else "Press E (or ENTER RUINS)"])

func ruin_rooms() -> int:
	# the same ruin every visit: its size comes from the world
	return 8 + posmod(hash(String(b["id"]) + "|ruin"), 13)

func enter_ruins() -> void:
	# hand over to RuinExplore; it returns with GameState.ctx = {"site": .., "from_ruin": true}
	# Mars: the lost colony is the old Federation's work; every other ruin is the Forebears'
	GameState.ctx["ruin"] = {"world": String(b["id"]), "kind": "federation" if String(b.get("ruin", "")) == "lost_colony" else "forebear", "rooms": ruin_rooms()}
	GameState.ctx["ruin_return"] = {"scene": "RoverSurface", "site": site, "world": String(b["id"])}
	GameState.ctx["site"] = site
	GameState.ctx["ruin_return"]["trip"] = trip_state()
	_save_trip()
	GameState.goto("RuinExplore")

func _find() -> void:
	find_done = true
	var st = GameState.story
	var s = GameState.ship
	if find_kind == "life":
		if not b["id"] in st.samples:
			st.samples.append(b["id"])
		s.xp_for("Medicine", 30.0)
		s.credits += 1200.0
		s.xp_for("Science", 20.0)
		_msg("The Doctor seals a sample of living cells (%d samples). They are already adapting to the flares' radiation." % st.samples.size())
	else:
		if st.flags.has("ruin_surveyed_" + String(b["id"])):
			_ruin_prompt()
			return
		st.flags["ruin_surveyed_" + String(b["id"])] = true
		s.xp_for("Science", 40.0)
		s.credits += 2000.0
		_msg("Earth's Science Council wires a 2,000 MU grant for the ruin survey.")
		_ruin_prompt()
		match String(b["ruin"]):
			"lost_colony":
				_msg("★ The first Mars colony! It went silent when the old Federation fell, two centuries ago. Its archive may still be inside.")
			"forebears":
				if st.add_clue("forebears"):
					_msg("★ New clue: Forebear ruins! Carvings of a ring of machines round a dark star, breathing fire into old suns.")
				else:
					_msg("More Forebear carvings: the same ring of machines.")
			"array_fault_ruin":
				st.set_flag("fault_ruin")
				if st.has_clue("forebears") and st.add_clue("array_fault"):
					_msg("★ New clue: an aiming dial on the ruin's wall, set 0.3° off its mark. The Kindling's aim has drifted!")
				else:
					_msg("A Forebear aiming dial, set 0.3° off its mark. What does it aim? (Learn about the Forebears first.)")

var demo_next := 0.6
func _mine_demo() -> void:
	# --roverdemo --minedemo: park beside a deposit and drill it, then the next one
	if mining >= 0 or t < demo_next or deposits.is_empty():
		if t > 13.0:
			get_tree().quit()
		return
	var best := 0
	for i in deposits.size():
		if rp.distance_to(deposits[i]["pos"]) < rp.distance_to(deposits[best]["pos"]):
			best = i
	var d: Dictionary = deposits[best]
	d["revealed"] = true
	tv = Vector2(d["pos"]) + Vector2(2.5, 2.5)
	heading = (Vector2(d["pos"]) - tv).angle() + PI
	cam = rp
	_interact()
	demo_next = t + 0.3 + float(d["tonnes"]) / dig_rate(d) + 1.4

func _interact() -> void:
	if mining >= 0:
		return
	# ore right under the drill comes first, even beside the lander
	var ore_near := false
	for d in deposits:
		if d["revealed"] and rp.distance_to(d["pos"]) < 7.0 and rp.distance_to(d["pos"]) < rp.distance_to(lander_pos):
			ore_near = true
	if rp.distance_to(lander_pos) < lander_r() + 7.0 and not ore_near:
		if load_t > 0.0:
			_msg("Unloaded %.1f t of ore from the TV's bin into the lander's hold." % load_t)
			load_t = 0.0
		_launch_dialog()
		return
	if life.artefact_near(rp):
		_take_artefact()
		return
	if find_kind != "" and not find_done and rp.distance_to(find_pos) < 14.0:
		_find()
		_save_trip()
		return
	if find_kind == "ruin" and find_done and rp.distance_to(find_pos) < 14.0 and ruins_open():
		enter_ruins()
		return
	for i in deposits.size():
		var d: Dictionary = deposits[i]
		if d["revealed"] and rp.distance_to(d["pos"]) < 7.0:
			_note_drill_upgrade()
			mining = i
			mine_t = 0.0
			dug_t = 0.0
			return
	for i in deposits.size():
		var d: Dictionary = deposits[i]
		if not d["revealed"] and rp.distance_to(d["pos"]) < 8.0:
			d["revealed"] = true
			_msg("Digging blind… struck ore! A deposit your scanner %s." % ("missed" if d.get("buried", false) else "had not reached"))
			mining = i
			mine_t = 0.0
			dug_t = 0.0
			return
	# at the edge of a lake: pump the liquid for the Spaceport to refine
	var liq: Dictionary = grid["liquid"]
	if String(liq.get("fuel", "")) != "":
		var ahead := rp + Vector2.from_angle(heading) * 8.0
		if Terrain.wet(grid, ahead) or Terrain.wet(grid, rp):
			deposits.append({"id": liq["fuel"], "pos": rp, "tonnes": 2.0, "purity": 0.97, "revealed": true, "buried": false, "pump": true})
			mining = deposits.size() - 1
			mine_t = 0.0
			dug_t = 0.0
			_msg("Lowering the pump hose into the %s…" % liq["name"])
			return
	_msg("Test dig: only bare rock here. Scan first (Q).")

func _note_geography() -> void:
	# events for geography contracts: where you landed, by landform, height and coordinates
	var st = GameState.story
	var info: Dictionary = grid["info"]
	var cls := String(info["cls"])
	var alt: float = Terrain.alt_m(float(info["h"]))
	var lat: float = Terrain.lat_deg(site)
	st.note("landform_" + cls)
	if cls == "delta" and alt < 200.0:
		st.note("delta_low")
	if cls == "plateau" and alt > 2000.0 and absf(lat - 30.0) <= 7.5:
		st.note("plateau_2km_30n")
	var bio: Dictionary = grid.get("biome", {})
	if not bio.is_empty():
		st.note("biome_" + String(bio["id"]))

func _creature_warning(sp: String) -> void:
	# the warning sign, told by tier: Support names the temperament, Core and Stretch only the behaviour
	var f: Dictionary = SurfaceLife.species(sp)
	var tm := String(f.get("temperament", ""))
	var txt := String(f.get("warn", ""))
	if String(GameState.story.difficulty) == "support":
		txt = "%s — %s, keep %d m away. %s" % [f["name"], tm.capitalize(), int(f.get("flight_m", 0)), txt]
	_say_once("warn_" + sp, txt)

func open_field_guide() -> void:
	var fg = FieldGuide.new()
	fg.setup(life, Ecology.shape_lines(float(b.get("g", 1.0)), float(grid["info"].get("temp_c", 15.0))))
	add_child(fg)

func _catalogue(sp: String) -> void:
	var st = GameState.story
	var f: Dictionary = SurfaceLife.species(sp)
	var s = GameState.ship
	if String(grid.get("biome", {}).get("id", "")) in ["grassland", "savanna"]:   # each animal recorded counts
		st.note("grassland_grazer" if int(f["trophic"]) == 2 else ("grassland_predator" if int(f["trophic"]) >= 3 else "grassland_plant"))
	if sp in st.bestiary:
		return
	st.bestiary.append(sp)
	st.note("fauna")
	s.xp_for("Medicine", 25.0)
	s.xp_for("Science", 15.0)
	s.credits += 400.0
	_msg("New species: %s (%s)%s! Bestiary %d of %d, +400 MU. Press G: field guide." % [
		SurfaceLife.display_name(f, b), f["diet"], (" — PREDICTED: not found yet, built on real science" if SurfaceLife.is_sol(b) else (" — HYPOTHETICAL, built on a real idea" if f.get("hypothetical", false) else "")), st.bestiary.size(), SurfaceLife.data()["fauna"].size()])
	if f.get("draw", "") == "rockeater":
		for c in life.critters:
			if c["sp"] == sp:
				for d in deposits:
					if Vector2(d["pos"]).distance_to(c["p"]) < 12.0:
						d["revealed"] = true

func _take_artefact() -> void:
	var st = GameState.story
	var s = GameState.ship
	var a: Dictionary = SurfaceLife.artefact_info(life.artefact["id"])
	life.artefact["taken"] = true
	if a["id"] in st.artefacts:
		return
	st.artefacts.append(a["id"])
	st.note("artefact")
	s.credits += float(a.get("mu", 0))
	s.xp_for("Science", 40.0)
	if a.has("lex") and st.lexicon.has(String(a["race"])):
		st.learn(String(a["race"]), float(a["lex"]))
	_msg("Artefact found: %s. %s" % [a["name"], a["text"]])
	# the peaceful road: each artefact carries old designs for one track; two earn its licence
	var tr := String(s.ARTEFACT_DESIGNS.get(String(a["id"]), ""))
	if tr != "":
		var tn := String(s.TRACKS[tr]["name"])
		_msg("It carries old %s designs: +%d %s XP (%s now)." % [tn, int(s.ARTEFACT_XP), tn, s.tier_name(tr)])
		if s.design_count(tr) == s.ARTEFACTS_FOR_LICENCE and s.has_licence(tr):
			_msg("Two designs: the %s is yours." % String(s.LICENCES[tr]["name"]))
	GameState.show_history(String(a.get("history", "")))
	_save_trip()

func _dig_mj(d: Dictionary) -> float:
	if d.get("pump", false):
		return PUMP_MJ_T
	return float(DIG_MJ_T.get(String(d["id"]), DIG_MJ_ROCK))

static func _mult_txt(x: float) -> String:
	return ("%d" % int(round(x))) if absf(x - round(x)) < 0.05 else ("%.1f" % x)

func _note_drill_upgrade() -> void:
	# the first drill after an upgrade says how much faster it is than the stock drill
	var st = GameState.story
	var cls: int = GameState.ship.fitted_class("drill")
	var seen := int(st.flags.get("drill_seen_class", 1))
	if cls > seen:
		st.flags["drill_seen_class"] = cls
		_msg("New drill (class %d): +%d%% faster than stock." % [cls, int(round((GameState.ship.drill_speed() - 1.0) * 100.0))])

func drill_kw() -> float:
	var s = GameState.ship
	return DRILL_KW * s.drill_speed() * (1.0 + 0.15 * (s.skill("Engineering") - 1))

func dig_rate(d: Dictionary) -> float:
	# tonnes a second = power ÷ energy per tonne:  t/s = (kW ÷ 1000) MJ/s ÷ MJ/t
	return drill_kw() / 1000.0 / _dig_mj(d)

func _ore_col(d: Dictionary) -> Color:
	var md: Dictionary = GameState.galaxy.minerals.get(String(d["id"]), {})
	return Color(String(md.get("colour", "#b08a60")))

func _finish_mine() -> void:
	var s = GameState.ship
	var d: Dictionary = deposits[mining]
	var md: Dictionary = GameState.galaxy.minerals[d["id"]]
	var got: float = s.add_cargo(d["id"], dug_t, float(d["purity"]))
	if got <= 0.0:
		_msg("Cargo hold full. Sell or refine at the Spaceport.")
	else:
		var pur := " at %d%% purity" % int(float(d["purity"]) * 100.0) if s.skill("Science") >= 2 or s.assay_scan() else " (train Science to read purity)"
		if d.get("pump", false):
			_msg("Pumped %.1f t of %s%s. The Spaceport refines it into fuel." % [got, grid["liquid"]["name"], pur])
		else:
			_msg("Mined %.1f t of %s (%s)%s. The TV is heavier now." % [got, md["name"], md["formula"], pur])
		var erng := RandomNumberGenerator.new()
		erng.randomize()
		var els: Dictionary = s.trace_elements(String(d["id"]), got, erng)
		_msg("Elements in the rock dust, for the LAB: %s." % ", ".join(els.keys().map(func(k): return "%s %d kg" % [String(s.element(k)["name"]).to_lower(), roundi(float(els[k]) * 1000.0)])))
		GameState.story.note("mined_" + String(d["id"]), got)
		if d.get("placer", false): GameState.story.note("mined_placer", got)
		if d.get("evaporite", false): GameState.story.note("mined_evaporite", got)
		load_t += got
		d["tonnes"] = float(d["tonnes"]) - got
		if float(d["tonnes"]) <= 0.05 or d.get("pump", false):
			Sound.play("mine")
			deposits.remove_at(mining)
		s.xp_for("Engineering", 10.0)
		if "--roverdemo" in OS.get_cmdline_user_args():
			print("MINED %.2f t of %s in %.1f s (%.2f t/s)" % [got, d["id"], mine_t, got / maxf(mine_t, 0.01)])
	mining = -1
	dug_t = 0.0
	chunk_acc = 0.0
	GameState.notify()
	_save_trip()

func _launch_dialog() -> void:
	var s = GameState.ship
	for c in dialog_box.get_children():
		c.queue_free()
	var need: float = s.takeoff_fuel_t(float(b["g_ms2"]), float(b["radius_m"]))
	var v: float = sqrt(float(b["g_ms2"]) * float(b["radius_m"])) / 1000.0
	dialog_box.add_child(UI.label("Launch back to orbit", UI.GOLD, 12))
	dialog_box.add_child(UI.label("Orbit speed here: √(g r) = %.2f km/s. A booster gives you the first ¾ of it." % v))
	dialog_box.add_child(UI.label("Your engines do the last ¼, %.2f km/s with %.1f t to lift: %.1f t of fuel (you have %.1f t)." % [v * s.OWN_CLIMB, s.total_mass_t(), need, s.fuel_t]
		if s.fuel_t >= need else "Your engines need %.1f t for the last ¼ and you have %.1f t: the booster burns on and covers the rest." % [need, s.fuel_t], UI.PALE, 8))
	dialog_box.add_child(UI.button("Launch", func(): _launch(), 120))
	dialog_box.add_child(UI.row([UI.button("Keep exploring", func(): dialog.visible = false),
		UI.help(func(): TelemetryExplain.show_card("ascent", {"g_ms2": float(b["g_ms2"]), "radius_m": float(b["radius_m"]), "mass_t": s.total_mass_t()}))]))
	dialog.visible = true

func _launch() -> void:
	# lift-off, gravity turn, orbit and docking, played as a short skippable sequence
	var s = GameState.ship
	var m0: float = s.total_mass_t() * 1000.0
	dialog.visible = false
	s.fuel_t = maxf(0.0, s.fuel_t - s.takeoff_fuel_t(float(b["g_ms2"]), float(b["radius_m"])))
	input_on = false
	var seq = LaunchSequence.new()
	seq.setup(b, m0, s.retro_thrust_kn() * 1000.0, s.RETRO_VE, func(): GameState.goto("OrbitalScan"))
	add_child(seq)
	launching = seq

# --- [?] cards for the TV's mechanics ------------------------------------------------------

func _card_drive() -> void:
	var s = GameState.ship
	var m := _mass_kg()
	var g := _g()
	var down: float = s.rover_down_kn()
	var grip := _surface_mu() * (m * g + down * 1000.0)
	var push: float = minf(s.rover_motor_kn() * 1000.0, grip)
	var climb := rad_to_deg(atan(minf(grip, s.rover_motor_kn() * 1000.0) / (m * g)))
	TelemetryExplain.show_custom("Driving: force, grip and mass", "a = F ÷ m,   F ≤ μ × (m × g + D)", [
		"TV mass m = %.1f t (bin %.1f t).  Gravity g = %.2f m/s².  Weight = m × g = %.1f kN." % [m / 1000.0, load_t, g, m * g / 1000.0],
		"Downthrusters press it onto the ground with D = %d kN more, so the tyres grip even in weak gravity." % int(down),
		"Grip = μ × (weight + D) = %.2f × %.1f = %.1f kN. The motor gives %d kN, so the push is %.1f kN." % [_surface_mu(), m * g / 1000.0 + down, grip / 1000.0, int(s.rover_motor_kn()), push / 1000.0],
		"Acceleration a = F ÷ m = %.0f ÷ %.0f = %.1f m/s²: 0 to %d m/s in about %.1f s." % [push, m, push / m, int(s.rover_vmax()), s.rover_vmax() * m / push],
		"Without the downthrusters the grip here would be only %.1f kN. (Real rovers crawl at 0.05 m/s; ours is built for speed.)" % (_surface_mu() * m * g / 1000.0),
		"Steepest climb: tan θ ≤ push ÷ weight, so about %d° here." % int(climb),
		"Air drag = ½ ρ v² Cd A. With ρ = %.2f kg/m³, at 30 m/s that is %.0f N." % [_rho(), 0.5 * _rho() * 900.0 * CD_A]])

func _card_jump() -> void:
	var s = GameState.ship
	var m := _mass_kg()
	var g := _g()
	var tn: float = s.rover_jet_kn() * 1000.0
	var up := tn / m - g
	var v := maxf(up, 0.0)
	var h := v * 0.5 + v * v / (2.0 * g)
	TelemetryExplain.show_custom("Jump jets", "lift if T > m × g;   time up = v ÷ g", [
		"Jet thrust T = %.1f kN. Weight m × g = %.1f kN." % [tn / 1000.0, m * g / 1000.0],
		("Net upward acceleration = T ÷ m − g = %.2f m/s². A 1 s burn reaches %.1f m/s and about %.1f m high." % [up, v, h]) if up > 0.0 else "Thrust is less than weight: the jets cannot lift the TV here.",
		"After the burn it coasts up for v ÷ g = %.1f s, then falls: hops last much longer on small worlds." % (v / g if up > 0.0 else 0.0),
		"Landing faster than %.0f m/s damages the TV (suspension rating). Falling h metres gives v = √(2 g h)." % s.rover_tol(),
		"The jets empty their tank in about 2 s and refill on the ground."])

func _card_shot() -> void:
	var g := _g()
	var rows := []
	for v in [10.0, 20.0, 30.0]:
		rows.append("Launch at %d m/s and 45°: range v² ÷ g = %d m, flight time %.1f s." % [int(v), int(v * v / g), v * sqrt(2.0) / g])
	TelemetryExplain.show_custom("Lobbing shells and nets", "range = v² sin(2θ) ÷ g", [
		"Here g = %.2f m/s². Hold F to charge the mortar: more speed, more range." % g] + rows + [
		"On the Moon (g 1.62) the same shot flies six times further than on Earth (g 9.81).",
		"A seismic shell's blast sends sound into the rock; echoes from denser ore map buried deposits within 45 m.",
		"No air here, so no drag: the arc is a perfect parabola." if _rho() < 0.001 else "Air drag shortens real shots a little; the game uses the simple formula."])

# --- drawing ---------------------------------------------------------------------------------

func _draw() -> void:
	drawn_tufts = 0
	drawn_trees = 0
	var t0 := Time.get_ticks_usec()
	_draw_scene()
	if "--plantcount" in OS.get_cmdline_user_args() and Engine.get_frames_drawn() % 15 == 0:   # demo: the phone budget
		print("PLANTS drawn: trees %d, low plants %d; _draw %.2f ms; draw calls %d" % [drawn_trees, drawn_tufts, (Time.get_ticks_usec() - t0) / 1000.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])

func _draw_scene() -> void:
	# the sky and the ground mesh are drawn by the two layers behind this node
	if overview_t > 0.0 or overview_on:
		_draw_overview()
		return
	_draw_pebbles()
	if not scan:                                 # (the scanned ground has its own ripples)
		_draw_tufts()
	var font := get_theme_default_font()
	var liq: Dictionary = grid["liquid"]
	if not liquid_spots.is_empty():               # liquid shimmer
		var lava := _lava()
		for k in mini(liquid_spots.size(), 220):
			var sp: Vector2 = liquid_spots[(k * 37 + int(t * 2.0) * 11) % liquid_spots.size()]
			var q := P(sp, float(grid["sea"]))
			if q.x < -20 or q.x > 660 or q.y < -20 or q.y > 300:
				continue
			var ph := sin(t * 2.0 + sp.x * 0.3 + sp.y * 0.2)
			if lava:
				draw_circle(q, 3.0 + ph * 1.5, Color(1.0, 0.8, 0.3, 0.25 + 0.2 * ph))
			else:
				draw_line(q + Vector2(-4 - ph * 2, 0), q + Vector2(4 + ph * 2, 0), Color(1, 1, 1, 0.18 + 0.12 * ph), 1.0)
	for i in tracks.size():                      # tyre tracks
		var tr: Dictionary = tracks[i]
		var n := Vector2.from_angle(tr["a"] + PI / 2.0) * 1.1 * model.S
		var a := 0.06 + 0.2 * float(i) / tracks.size()
		draw_circle(PG(tr["p"] + n), 1.3, Color(0, 0, 0, a))
		draw_circle(PG(tr["p"] - n), 1.3, Color(0, 0, 0, a))
	if pulse_r >= 0.0:                           # scanner pulse ring, flat on the ground
		draw_set_transform_matrix(plane(rp))
		for k in 3:
			var rr := pulse_r - k * 2.5
			if rr > 0.0:
				draw_arc(Vector2.ZERO, rr, 0, TAU, 96, Color(0.45, 0.75, 1.0, 0.75 - k * 0.22), 0.8 - k * 0.2, true)
		draw_set_transform_matrix(Transform2D())
	if sonic_r >= 0.0:
		draw_set_transform_matrix(plane(rp))
		draw_arc(Vector2.ZERO, sonic_r, 0, TAU, 64, Color(0.9, 0.9, 1.0, 0.6 * (1.0 - sonic_r / 32.0)), 1.0, true)
		draw_set_transform_matrix(Transform2D())
	for d in deposits:                           # blue thermal glow round found ore
		if d["revealed"]:
			draw_set_transform_matrix(plane(d["pos"]))
			var r := 5.0 + 0.8 * sin(t * 2.5 + float(d["pos"].x))
			for k in 4:
				draw_circle(Vector2.ZERO, r * (1.0 - k * 0.22), Color(0.35, 0.7, 1.0, 0.1 + 0.06 * k))
			draw_set_transform_matrix(Transform2D())
	if charge >= 0.0 and _weapon() in ["mortar", "net"]:
		_draw_arc_preview()
	# things that stand up, back to front
	var objs := []
	for bo in grid["boulders"]:
		# only what is near the camera: a forest of hundreds of trees stays cheap to sort and draw
		if Vector2(bo["p"]).distance_squared_to(cam) > 150.0 * 150.0:
			continue
		objs.append([Vector2(bo["p"]).x + Vector2(bo["p"]).y, 0, bo])
	for d in deposits:
		if d["revealed"]:
			objs.append([d["pos"].x + d["pos"].y, 1, d])
	objs.append([lander_pos.x + lander_pos.y, 2, null])
	if find_kind != "":
		objs.append([find_pos.x + find_pos.y, 3, null])
	for c in life.critters:
		objs.append([c["p"].x + c["p"].y, 4, c])
	if not life.artefact.is_empty():
		objs.append([life.artefact["p"].x + life.artefact["p"].y, 5, null])
	objs.append([rp.x + rp.y + 0.1, 6, null])
	objs.sort_custom(func(x, y): return x[0] < y[0])
	for o in objs:
		if o[1] != 6:
			var q: Vector2 = _obj_pos(o)
			if q.x < -80 or q.x > 720 or q.y < -100 or q.y > 400:
				continue
		match o[1]:
			0: _draw_boulder(o[2])
			1: _draw_deposit(o[2], font)
			2: _draw_lander(font)
			3: _draw_find(font)
			4: life.draw_critter(self, font, o[2], PG, plane)
			5: life.draw_artefact(self, font, PG, plane)
			6: _draw_rover()
	ev.draw(self, PG, plane)
	for sh in shots:
		var p: Vector2 = sh["p"]
		var q := P(p, sh["z"])
		draw_circle(PG(p), 2.0, Color(0, 0, 0, 0.3))
		match String(sh["kind"]):
			"stun":
				draw_line(q, P(p - Vector2(sh["v"]).normalized() * 4.0, sh["z"]), Color(0.5, 0.8, 1.0), 2.5)
				draw_circle(q, 2.5, Color(0.8, 0.95, 1.0))
			"mortar":
				draw_circle(q, 2.8, Color(0.25, 0.25, 0.25))
				draw_circle(q + Vector2(-0.8, -0.8), 1.0, Color(0.8, 0.8, 0.8))
			"net":
				draw_arc(q, 4.0, 0, TAU, 12, Color(0.6, 0.9, 0.6), 1.0)
				draw_line(q - Vector2(4, 0), q + Vector2(4, 0), Color(0.6, 0.9, 0.6), 0.8)
				draw_line(q - Vector2(0, 4), q + Vector2(0, 4), Color(0.6, 0.9, 0.6), 0.8)
	if laser_t > 0.0:
		var e := rp + Vector2.from_angle(heading) * 35.0
		var ez := Terrain.surface(grid, e) + 1.0
		var w := 1.0 + laser_t * 3.0
		draw_line(P3(model.muzzle), P(e, ez), Color(1.0, 0.3, 0.2, 0.5), w + 2.0)
		draw_line(P3(model.muzzle), P(e, ez), Color(1.0, 0.85, 0.8), w * 0.5)
	for p in parts:
		var q := P(p["p"], p["z"])
		draw_circle(q, float(p["r"]) * clampf(float(p["life"]), 0.3, 1.0), Color(p["col"], clampf(float(p["life"]), 0.0, 1.0)))
	ev.draw_weather(self)
	_draw_scanner_panel(font)
	draw_rect(Rect2(0, 0, 640, 24 if scan and geo_label != null and geo_label.text != "" else 13), Color(0, 0, 0, 0.45))     # (bright sand hides the second line)
	UI.strip().draw(get_canvas_item(), Rect2(0, 288, 640, 46))

func _obj_pos(o: Array) -> Vector2:
	match o[1]:
		0: return PG(o[2]["p"])
		1: return PG(o[2]["pos"])
		2: return PG(lander_pos)
		3: return PG(find_pos)
		4: return PG(o[2]["p"])
		5: return PG(life.artefact["p"])
	return P(rp, rz)

func _draw_arc_preview() -> void:
	var kind := _weapon()
	var v := _muzzle_v(kind)
	var ang := deg_to_rad(45.0 if kind == "mortar" else 25.0)
	var fwd := Vector2.from_angle(heading)
	var p0 := Vector2(model.muzzle.x, model.muzzle.y)
	var p := p0
	var z := model.muzzle.z
	var hv := fwd * v * cos(ang) + vel
	var vv := v * sin(ang)
	var g := _g()
	var last := P(p, z)
	for k in 200:
		var dt := 0.08
		p += hv * dt
		vv -= g * dt
		z += vv * dt
		var q := P(p, z)
		if k % 2 == 0:
			draw_line(last, q, Color(1.0, 0.85, 0.4, 0.8), 1.0)
		last = q
		if z <= Terrain.surface(grid, p) or p.y < 0 or p.y > W or (not round_world and (p.x < 0 or p.x > W)):
			draw_set_transform_matrix(plane(p))
			draw_arc(Vector2.ZERO, 4.0, 0, TAU, 24, Color(1.0, 0.5, 0.3), 0.8)
			draw_set_transform_matrix(Transform2D())
			draw_string(get_theme_default_font(), q + Vector2(6, -6), "%d m" % int(p.distance_to(p0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
			break

# plant sprites: one atlas, 8 variants across, one kind per row (tools/surface/plant_atlas.py)
const PLANT_KINDS := ["grass", "alien", "jungle", "reed", "acacia", "cactus", "shrub", "conifer", "broadleaf", "moss"]
const PLANT_CELL := 128.0
const PLANT_FIT := 120.0
const PLANT_SHADOW := Rect2(0, 1280, 128, 128)         # the last atlas row: a soft shadow
const PLANT_SOLID := Rect2(128 + 32, 1280 + 32, 64, 64)   # and a plain white square (trunks)
# how far the crown is lifted off the ground, per metre of its width: enough to stand
# the tree up in this view, with a short stub of trunk showing below the crown
const PLANT_TALL := {"conifer": 0.45, "broadleaf": 0.35, "jungle": 0.4, "acacia": 0.3, "alien": 0.25, "cactus": 0.15, "shrub": 0.08}
const TREE_DRAW_K := 1.5    # trees drawn 1.5x life size so they read beside the TV (drawn model.S = 2.4x)
var plant_atlas: Texture2D

func plant_draw_m(d: float) -> float:
	# everything on the surface is drawn bigger than life so it reads on screen: small
	# plants as much as the TV, trees (6 m and more) a little less
	return d * lerpf(model.S, TREE_DRAW_K, smoothstep(1.0, 6.0, d))

func _plant_sprite(p: Vector2, kind: String, d: float, v: int, rot: float, alpha := 1.0, z := -1.0e9) -> void:
	# z: the ground height if known (tufts carry it), else it is looked up
	var row := PLANT_KINDS.find(kind)
	if row < 0 or plant_atlas == null:
		return
	var ds := plant_draw_m(d)
	var lift := ds * float(PLANT_TALL.get(kind, 0.05))
	var base := P(p, z) if z > -1.0e8 else PG(p)
	var gp := Transform2D(Vector2(K, K * 0.5), Vector2(-K, K * 0.5), base)
	# shadow on the ground, then a trunk up to the crown, then the crown seen from above: all
	# three are pieces of the plant atlas, so the plants draw in one batch
	var sr := ds * 0.42 * PLANT_CELL / PLANT_FIT
	draw_set_transform_matrix(gp)
	draw_texture_rect_region(plant_atlas, Rect2(Vector2(ds * 0.12, ds * 0.08) - Vector2(sr, sr), Vector2(sr, sr) * 2.0), PLANT_SHADOW, Color(1, 1, 1, 0.3))
	draw_set_transform_matrix(Transform2D())
	if lift > 1.5:
		var tw := clampf(ds * 0.1, 1.5, 4.0)
		draw_texture_rect_region(plant_atlas, Rect2(base.x - tw * 0.5, base.y - lift * K, tw, lift * K), PLANT_SOLID, Color(0.3, 0.22, 0.16, alpha))
	draw_set_transform_matrix(Transform2D(Vector2(K, K * 0.5), Vector2(-K, K * 0.5), base - Vector2(0, lift * K)) * Transform2D(rot, Vector2.ONE * ds / PLANT_FIT, 0.0, Vector2.ZERO))
	draw_texture_rect_region(plant_atlas, Rect2(-PLANT_CELL * 0.5, -PLANT_CELL * 0.5, PLANT_CELL, PLANT_CELL),
		Rect2(v * PLANT_CELL, row * PLANT_CELL, PLANT_CELL, PLANT_CELL), Color(1, 1, 1, alpha))
	draw_set_transform_matrix(Transform2D())

func _draw_plant(bo: Dictionary) -> void:
	# a tree or cactus standing on the ground: its crown seen from above, on its trunk
	var p: Vector2 = bo["p"]
	var q := PG(p)
	if q.x < -80 or q.x > 720 or q.y < -60 or q.y > 420:
		return
	var d := float(bo.get("d", float(bo["r"]) * 2.5))
	# see-through when the crown stands in front of the TV and would hide it
	var ds := plant_draw_m(d)
	var crown := q - Vector2(0, ds * float(PLANT_TALL.get(String(bo["plant"]), 0.05)) * K)
	var near := p.x + p.y > rp.x + rp.y and crown.distance_to(PG(rp)) < ds * K * 0.8 + 10.0
	_plant_sprite(p, String(bo["plant"]), d, int(bo.get("v", 0)), float(bo.get("rot", 0.0)), 0.4 if near else 1.0)
	drawn_trees += 1

var drawn_tufts := 0       # plant sprites drawn this frame (measured for the phone budget)
var drawn_trees := 0

func _draw_tufts() -> void:
	# low plants that do not block the rover: grass, moss, shrubs, reeds
	var tf: Array = grid.get("tufts", [])
	if tf.is_empty():
		return
	for tu in tf:
		var p: Vector2 = tu["p"]
		var q := P(p, float(tu["z"]) if tu.has("z") else Terrain.ground(grid, p))
		if q.x < -20 or q.x > 660 or q.y < -20 or q.y > 300:
			continue
		var sc := float(tu["s"]) * K * 2.0
		if tu.has("d"):                         # a plant sprite: grass, moss, shrub, reed, alien
			_plant_sprite(p, String(tu["kind"]), float(tu["d"]), int(tu["v"]), float(tu["rot"]), 1.0, float(tu.get("z", -1.0e9)))
			drawn_tufts += 1
			continue
		match String(tu["kind"]):
			"ripple":
				# wind ripples: short wavy crests across the wind
				var d2: Vector2 = Vector2(grid.get("dir", Vector2.RIGHT)).orthogonal()
				var a := PG(p - d2 * 2.0 * float(tu["s"]))
				var c2 := PG(p + d2 * 2.0 * float(tu["s"]))
				draw_line(a, (a + c2) * 0.5 + Vector2(0, -1.0), Color(0.45, 0.3, 0.18, 0.35), 1.0)
				draw_line((a + c2) * 0.5 + Vector2(0, -1.0), c2, Color(0.45, 0.3, 0.18, 0.35), 1.0)
			"sastrugi":
				# wind-carved ridges in the snow, lined up with the wind
				var d3: Vector2 = grid.get("dir", Vector2.RIGHT)
				draw_line(PG(p - d3 * 3.0 * float(tu["s"])), PG(p + d3 * 3.0 * float(tu["s"])), Color(0.55, 0.65, 0.8, 0.45), 1.0)


func _draw_boulder(bo: Dictionary) -> void:
	if bo.has("plant"):
		_draw_plant(bo)
		return
	var p: Vector2 = bo["p"]
	var r := float(bo["r"])
	var base := P(p, Terrain.ground(grid, p))
	if scan:
		_draw_rock(base, r, int(bo["seed"]))
		return
	draw_set_transform_matrix(plane(p))
	draw_circle(Vector2(1.2, 0.8), r * 1.1, Color(0, 0, 0, 0.3))
	draw_set_transform_matrix(Transform2D())
	var rr := RandomNumberGenerator.new()
	rr.seed = int(bo["seed"])
	var pts := PackedVector2Array()
	for k in 9:
		var a := PI + k * PI / 8.0
		var rad := r * K * rr.randf_range(0.8, 1.15)
		pts.append(base + Vector2(cos(a) * rad, sin(a) * rad * 0.85))
	pts.append(base + Vector2(0, r * K * 0.35))
	var col := ground_mod.darkened(0.25)
	draw_colored_polygon(pts, col)
	var hl := PackedVector2Array([base + Vector2(-r * K * 0.6, -r * K * 0.4), base + Vector2(-r * K * 0.1, -r * K * 0.75), base + Vector2(r * K * 0.2, -r * K * 0.45)])
	draw_colored_polygon(hl, col.lightened(0.25))

func _draw_deposit(d: Dictionary, font: Font) -> void:
	var md: Dictionary = GameState.galaxy.minerals[d["id"]]
	var base := PG(d["pos"])
	var col := Color(md["colour"])
	for k in 3:
		var dx := (k - 1) * 3.0
		var h := 6.0 + (k % 2) * 4.0
		draw_colored_polygon(PackedVector2Array([base + Vector2(dx - 2, 0), base + Vector2(dx, -h), base + Vector2(dx + 2, 0)]), col.lightened(0.15 * k))
	if d.get("rare", false):
		var pr := 9.0 + 2.0 * sin(t * 4.0)
		draw_arc(base + Vector2(0, -4), pr, 0, TAU, 24, Color(0.8, 0.5, 1.0, 0.9), 1.5, true)
		_tag(font, base + Vector2(-20, -24 - pr), "RARE", 40, 7, Color(0.85, 0.6, 1.0))
	if rp.distance_to(d["pos"]) < 60.0:
		var tag := " (placer)" if d.get("placer", false) else (" (salt flat)" if d.get("evaporite", false) else "")
		_tag(font, base + Vector2(-44, -16), "%s ~%s t%s" % [_ore_name(d), _tn(float(d["tonnes"])), tag], 88, 7, UI.PAPER)
		var a := assay(d)
		if a != "":
			_tag(font, base + Vector2(-50, -7), a, 100, 6, UI.GOLD)

func lander_r() -> float:
	# the lander's footprint between its legs (m), drawn at the same exaggerated scale as the TV
	return Sizes.LANDER_M * model.S * 0.32

# the pod sprite (rendered from HangarModels.build_lander): its width in metres, and the
# point in it (fractions) where the pod's centre stands on the ground
const POD_IMG_M := 15.9
const POD_ANCHOR := Vector2(0.5, 0.738)

## a label lying on the ground: a dark edge keeps it readable on pale ice and bright sand
func _tag(font: Font, at: Vector2, text: String, w: float, size_: int, col: Color) -> void:
	if scan:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, w, size_, 3, Color(0, 0, 0, 0.75))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, w, size_, col)

func _draw_lander(font: Font) -> void:
	# the lander and the TV come from the one size table (Sizes.gd): both are drawn model.S
	# times life size so the TV reads on screen, which keeps the lander 14 m : TV 3.6 m
	var base := PG(lander_pos)
	var lw := POD_IMG_M * model.S * K
	var lh := lw * lander_tex.get_height() / lander_tex.get_width()
	var top := base - Vector2(lw * POD_ANCHOR.x, lh * POD_ANCHOR.y)
	if scan:
		draw_set_transform_matrix(_shade_x(base))
		draw_texture_rect(lander_tex, Rect2(top - base, Vector2(lw, lh)), false, Color(0.08, 0.03, 0.03, 0.42))
	else:
		draw_set_transform_matrix(plane(lander_pos))
		draw_circle(Vector2(1.5, 1), lander_r() * 0.9, Color(0, 0, 0, 0.25))
	draw_set_transform_matrix(Transform2D())
	var see_through := rp.x + rp.y < lander_pos.x + lander_pos.y and rp.distance_to(lander_pos) < lander_r() + 14.0
	draw_texture_rect(lander_tex, Rect2(top, Vector2(lw, lh)), false, Color(1, 1, 1, 0.45 if see_through else 1.0))
	if rp.distance_to(lander_pos) < lander_r() + 24.0:
		var ly := top.y - base.y - 10.0 if top.y > 40.0 else lh * (1.0 - POD_ANCHOR.y) + 10.0     # under the feet when the top would hide under the HUD
		_tag(font, base + Vector2(-60, ly), UI.words("Lander — E to unload / launch"), 120, 7, UI.GOLD)
		_tag(font, base + Vector2(-60, ly + 9), Sizes.line("lander", "rover"), 120, 7, UI.CREAM)

func _draw_find(font: Font) -> void:
	var base := PG(find_pos)
	if find_kind == "ruin":
		draw_set_transform_matrix(plane(find_pos))
		draw_circle(Vector2.ZERO, 7.0, Color(0.08, 0.07, 0.1))
		draw_arc(Vector2.ZERO, 7.0, 0, TAU, 32, Color(1.0, 0.6, 0.25, 0.4 + 0.3 * sin(t * 2.0)), 0.8)
		draw_set_transform_matrix(Transform2D())
		var cols := []
		for k in 9:
			var an := k * TAU / 9.0
			var wp := find_pos + Vector2(cos(an), sin(an)) * 11.0
			cols.append([wp.x + wp.y, wp, 16.0 if k % 3 else 6.0])
		cols.sort_custom(func(x, y): return x[0] < y[0])
		for c in cols:
			var q := PG(c[1])
			var h: float = c[2]
			draw_rect(Rect2(q + Vector2(-3, -h), Vector2(6, h)), Color(0.62, 0.6, 0.55))
			draw_rect(Rect2(q + Vector2(-3, -h), Vector2(6, 2)), Color(0.82, 0.8, 0.74))
			draw_rect(Rect2(q + Vector2(1, -h), Vector2(2, h)), Color(0.45, 0.43, 0.4))
		if not find_done:
			_tag(font, base + Vector2(-50, -34), "Forebear ruins — drive in, E", 100, 7, UI.GOLD)
	else:
		for k in 14:
			var an := k * 2.4
			var wp := find_pos + Vector2(cos(an), sin(an)) * (1.5 + k * 0.5)
			var g := 0.5 + 0.5 * sin(t * 3.0 + k)
			var q := PG(wp, 0.5 + g)
			draw_circle(q, 3.5 - k * 0.12, Color(0.3, 0.75 + g * 0.2, 0.55, 0.85))
			draw_circle(q, 1.2, Color(0.8, 1.0, 0.7, g))
		if not find_done:
			_tag(font, base + Vector2(-50, -26), "Living colony — drive in, E", 100, 7, UI.GOLD)

func _draw_rover() -> void:
	var s = GameState.ship
	var n := Vector3(0, 0, 1)
	if grounded:
		var sl := Terrain.slope_vec(grid, rp)
		n = Vector3(-sl.x, -sl.y, 1.0).normalized()
	# shadow on the ground (smaller and fainter as the TV flies higher)
	var gz := Terrain.surface(grid, rp)
	var hgt := maxf(rz - gz, 0.0)
	draw_set_transform_matrix(plane(rp) * Transform2D(heading, Vector2(1, 0.6) / (1.0 + hgt * 0.05), 0.0, Vector2.ZERO))
	draw_circle(Vector2.ZERO, 1.8 * model.S, Color(0, 0, 0, (0.18 if scan else 0.32) / (1.0 + hgt * 0.1)))
	draw_set_transform_matrix(Transform2D())
	var bounce := sin(t * 18.0) * 0.03 if grounded and vel.length() > 2.0 else 0.0
	model.build(Vector3(rp.x, rp.y, rz + bounce), heading, n, {
		"spin": spin, "wheel_dz": wheel_dz, "arm": arm, "drill": drill_a, "load": clampf(load_t / 6.0, 0.0, 1.0),
		"weapon": _weapon(), "boost": boost_look}, P3)
	if scan:                                     # its own outline as the shadow, sliding away from the sun as it jumps
		var off := -Vector2(SCAN_SUN.x, SCAN_SUN.y) / SCAN_SUN.z * hgt
		draw_set_transform_matrix(_shade_x(P(rp + off, gz)))
		model.draw_shade(self, Color(0.08, 0.03, 0.03, 0.42 / (1.0 + hgt * 0.06)))
		draw_set_transform_matrix(Transform2D())
	if jets_on:                                  # jet flames under the pods
		for jp in model.jet_pts:
			var q := P3(jp)
			var fl := 8.0 + randf() * 6.0
			draw_colored_polygon(PackedVector2Array([q + Vector2(-3, 0), q + Vector2(3, 0), q + Vector2(0, fl)]), Color(1.0, 0.75, 0.3, 0.9))
			draw_colored_polygon(PackedVector2Array([q + Vector2(-1.5, 0), q + Vector2(1.5, 0), q + Vector2(0, fl * 0.6)]), Color(1.0, 1.0, 0.85))
	model.draw(self)
	if mining >= 0 or not chunks.is_empty() or not pops.is_empty():
		_draw_mining()

func _draw_mining() -> void:
	var s = GameState.ship
	var font := get_theme_default_font()
	var bin := P3(model._w(Vector3(-0.85, 0, 1.5)))
	var tip: Vector2 = model.tip_screen if mining >= 0 and arm >= 0.99 else bin + Vector2(-14, 14)
	# lumps of ore arc from the bit up into the bin
	for c in chunks:
		var f := float(c["f"])
		var q := tip.lerp(bin, f) + Vector2(float(c["off"]) * (1.0 - f), -sin(f * PI) * 34.0)
		var r := 3.3
		var a := float(c["spin"]) + f * 9.0
		var pts := PackedVector2Array()
		for k in 5:
			pts.append(q + Vector2.from_angle(a + k * TAU / 5.0) * r * (0.75 + 0.35 * float(k % 2)))
		draw_colored_polygon(pts, Color(c["col"]))
		draw_polyline(pts, Color(0, 0, 0, 0.5), 1.0)
	for pp in pops:
		draw_string(font, bin + Vector2(-16, -10 + float(pp["y"])), String(pp["text"]), HORIZONTAL_ALIGNMENT_CENTER, 32, 7, Color(UI.GOLD, clampf(float(pp["life"]), 0.0, 1.0)))
	if mining < 0:
		return
	# the cargo bar fills live, with the rate worked out from the drill's power
	var d: Dictionary = deposits[mining]
	var cap: float = s.cargo_cap_t()
	var have: float = s.cargo_mass_t() + dug_t
	var q := P(rp, rz) + Vector2(-46, -64)
	draw_rect(Rect2(q - Vector2(3, 12), Vector2(98, 28)), Color(UI.INK, 0.75))
	draw_rect(Rect2(q, Vector2(92, 6)), Color(UI.CREAM, 0.15))
	draw_rect(Rect2(q, Vector2(92 * clampf(s.cargo_mass_t() / cap, 0, 1), 6)), Color(UI.GOLD, 0.55))
	draw_rect(Rect2(q + Vector2(92 * clampf(s.cargo_mass_t() / cap, 0, 1), 0), Vector2(maxf(92 * clampf(dug_t / cap, 0, 1), 1.0), 6)), Color(1.0, 0.85, 0.35))
	draw_rect(Rect2(q, Vector2(92, 6)), Color(UI.CREAM, 0.5), false, 1.0)
	var rate := dig_rate(d) if arm >= 0.99 else 0.0
	draw_string(font, q + Vector2(0, -3), "CARGO %.1f / %d t" % [have, int(cap)], HORIZONTAL_ALIGNMENT_LEFT, 92, 7, UI.CREAM)
	draw_string(font, q + Vector2(0, 14), ("+%.2f t/s" % rate) if rate > 0.0 else "arm out…", HORIZONTAL_ALIGNMENT_LEFT, 92, 7, UI.GOLD)

func _ore_name(d: Dictionary) -> String:
	var s = GameState.ship
	if d.get("pump", false):
		return String(grid["liquid"]["name"])
	if s.scanner_class() >= 2 or s.skill("Science") >= 2:
		return GameState.galaxy.minerals[d["id"]]["name"]
	return "Unknown ore"

func _draw_scanner_panel(font: Font) -> void:
	# the mineral scanner: a radar turned to match the view (up the screen = up the radar)
	var s = GameState.ship
	var r := Rect2(486, 16, 150, 122)
	UI.screen().draw(get_canvas_item(), r)
	var cls: int = s.scanner_class()
	draw_string(font, Vector2(498, 32), "MINERAL SCANNER  C%d" % cls, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	var c := Vector2(524, 72)
	var rad := 28.0
	draw_circle(c, rad, Color(0.02, 0.1, 0.06, 0.9))
	draw_arc(c, rad, 0, TAU, 48, Color(UI.LOGO, 0.6), 1.0, true)
	draw_arc(c, rad * 0.5, 0, TAU, 32, Color(UI.LOGO, 0.25), 1.0, true)
	var sweep := fmod(t * 2.2, TAU)
	for k in 10:
		draw_line(c, c + Vector2.from_angle(sweep - k * 0.06) * rad, Color(UI.LOGO, 0.5 - k * 0.05), 1.0, true)
	var sc := rad / _scan_range()
	var near := []
	for d in deposits:
		if d["revealed"]:
			var off: Vector2 = (d["pos"] - rp)
			var so := Vector2(off.x - off.y, (off.x + off.y) * 0.5)
			if off.length() <= _scan_range():
				draw_circle(c + so * sc * 0.7, 2.0 if d.get("rare", false) else 1.6, Color(0.85, 0.55, 1.0) if d.get("rare", false) else Color(0.5, 0.8, 1.0))
			elif d.get("rare", false):
				draw_circle(c + so.normalized() * rad, 2.0, Color(0.85, 0.55, 1.0))
			near.append(d)
	var lo := lander_pos - rp
	var lso := Vector2(lo.x - lo.y, (lo.x + lo.y) * 0.5) * sc * 0.7
	if lso.length() < rad:
		draw_rect(Rect2(c + lso - Vector2(1.5, 1.5), Vector2(3, 3)), UI.GOLD)
	else:
		draw_circle(c + lso.normalized() * rad, 2.0, UI.GOLD)
	draw_circle(c, 1.5, UI.CREAM)
	_draw_find_way(font, c, rad, sc)
	near.sort_custom(func(a, bb): return rp.distance_to(a["pos"]) < rp.distance_to(bb["pos"]))
	draw_string(font, Vector2(558, 54), "range %d m" % int(_scan_range()), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	draw_string(font, Vector2(558, 64), "found %d" % near.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	draw_string(font, Vector2(558, 74), "deep: %s%s" % ["yes" if s.deep_scan() else "no", "  assay" if s.assay_scan() else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	if s.rare_scan():
		draw_string(font, Vector2(558, 94), "● rare", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(0.85, 0.55, 1.0))
	draw_string(font, Vector2(558, 84), "■ lander", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
	var y := 108.0
	for d in near.slice(0, 2):
		var pur := ("  %d%%" % int(round(float(d["purity"]) * 100.0))) if s.assay_scan() and not d.get("pump", false) else ""
		draw_string(font, Vector2(496, y), "%s ~%s t%s  %d m" % [_ore_name(d), _tn(float(d["tonnes"])), pur, int(rp.distance_to(d["pos"]))], HORIZONTAL_ALIGNMENT_LEFT, 136, 6, Color(0.85, 0.6, 1.0) if d.get("rare", false) else UI.CREAM)
		y += 9.0
	if near.is_empty():
		draw_string(font, Vector2(496, y), "Tap SCAN to pulse" if TouchPad.active else "Press Q to pulse", HORIZONTAL_ALIGNMENT_LEFT, 136, 7, UI.PALE)

## The way to the ruin (or the living colony), all the time until you are inside: a star on the scanner, and a gold
## arrow by the TV with the distance (owner, 30 Dec: the sensors did not show where the ruin on Mars was).
func find_way_text() -> String:
	if find_kind == "" or launching != null or (find_kind == "life" and find_done):
		return ""
	var d := rp.distance_to(find_pos)
	var what := "RUINS" if find_kind == "ruin" else "LIFE"
	if d < 14.0:
		return "" if find_done else "%s: %s" % [what, "tap ACTION" if TouchPad.active else "press E"]
	return "%s  %d m" % [what, int(d)]

func _draw_find_way(font: Font, c: Vector2, rad: float, sc: float) -> void:
	var txt := find_way_text()
	if txt == "":
		return
	var o := find_pos - rp
	var so := Vector2(o.x - o.y, (o.x + o.y) * 0.5)
	var at := c + so * sc * 0.7
	if (at - c).length() > rad:
		at = c + so.normalized() * rad
	draw_circle(at, 3.2, Color(UI.GOLD, 0.35 + 0.25 * sin(t * 4.0)))
	draw_circle(at, 1.8, UI.GOLD)
	var from := P(rp, rz) + Vector2(0, -8)
	var u := (PG(find_pos) - from).normalized()
	var tip := from + u * 58.0
	if o.length() >= 14.0:
		var side := u.orthogonal() * 6.0
		draw_colored_polygon(PackedVector2Array([tip + u * 2.0, tip - u * 13.0 + side * 1.35, tip - u * 9.0, tip - u * 13.0 - side * 1.35]), Color(UI.INK, 0.8))
		draw_colored_polygon(PackedVector2Array([tip, tip - u * 11.0 + side, tip - u * 8.0, tip - u * 11.0 - side]), UI.GOLD)
	var l := from + u * 76.0 + Vector2(-50, 3)
	draw_string_outline(font, l, txt, HORIZONTAL_ALIGNMENT_CENTER, 100, 8, 4, Color(0, 0, 0, 0.8))
	draw_string(font, l, txt, HORIZONTAL_ALIGNMENT_CENTER, 100, 8, UI.GOLD)

func smoke_test() -> void:
	var parts := _split_msg("Thornback defender — Defensive, keep 25 m away. Black and yellow stripes, then it shakes its thorns and snorts; inside 25 m it charges.")
	print("SMOKE msg split into %d: %s" % [parts.size(), " | ".join(parts)])
	if deposits.size() > 0:
		tv = deposits[0]["pos"]
	pulse_r = 0.0
	for i in 30:
		_process(0.05)
	_interact()
	for i in 80:
		_process(0.05)
	weapon_i = 0
	_fire()
	jets_hold = true
	for i in 20:
		_process(0.05)
	jets_hold = false
	tv = lander_pos
	_launch_dialog()
	var seq = LaunchSequence.new()
	seq.setup(b, 60000.0, 450000.0, 9000.0, func(): pass)
	add_child(seq)
	for i in 160:
		seq._process(0.1)
	seq.queue_free()
	for id in ["moon", "mars", "mercury", "ceres", "europa", "titan", "enceladus"]:   # the climb flown on each world
		var q = LaunchSequence.new()
		q.setup(GameState.galaxy.body(id), 60000.0, 450000.0, 9000.0, func(): pass)
		var last: Array = q.samples[q.samples.size() - 1]
		print("SMOKE launch %-9s meco %4.0f s  h %3.0f km (target %3.0f)  up %4.0f m/s  across %4.0f (v_c %4.0f)%s" % [id, q.t_meco, float(last[2]) / 1000.0, q.h_t / 1000.0, float(last[4]), float(last[3]), q.v_c, " BOOSTED" if q.boosted else ""])
		q.free()
	print("SMOKE rover cargo t = ", GameState.ship.cargo_mass_t(), " grid ", grid["info"]["cls"])
