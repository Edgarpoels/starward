extends Control
## Exploring a ruin on foot (docs/boarding-ruins-plan.md §5): the HD-2D diorama of a generated
## dungeon, the landing party as pixel sprites, fog of war that fills in as they look round,
## and a map (M) that keeps what has been seen, with a grid and a scale bar.
##
## Start: GameState.ctx["ruin"] = {world, kind: "forebear" | "federation", rooms}, then Main._goto("RuinExplore");
## or -- --ruindemo [--ruinkind=federation] [--ruinworld=<id>].
## Steps 6–7 add traps, hazards, puzzles, artefacts and archives on top of this.

const PuzzlePanel = preload("res://src/scenes/PuzzlePanel.gd")
const RuinHall = preload("res://src/scenes/RuinHall.gd")
const RuinSigns = preload("res://src/scenes/RuinSigns.gd")
const SignBook = preload("res://src/sim/SignBook.gd")
const DoorPuzzles = preload("res://src/sim/DoorPuzzles.gd")
const RuinGen = preload("res://src/sim/RuinGen.gd")
const RuinRules = preload("res://src/sim/RuinRules.gd")
const SurfaceLifeData = preload("res://src/scenes/SurfaceLife.gd")
const Gear = preload("res://src/sim/Gear.gd")
const LootCard = preload("res://src/scenes/LootCard.gd")
const ShotFx = preload("res://src/render/ShotFx.gd")
const GearModel = preload("res://src/render/GearModel.gd")
const Tactics = preload("res://src/sim/Tactics.gd")
const Fog = preload("res://src/sim/Fog.gd")
const Ship3D = preload("res://src/render/Ship3D.gd")
const PixelSprite3D = preload("res://src/render/PixelSprite3D.gd")
const FighterSprites = preload("res://src/render/FighterSprites.gd")
const Downed = preload("res://src/sim/Downed.gd")
const Locomotion = preload("res://src/sim/Locomotion.gd")
const RuinStone = preload("res://src/render/RuinStone.gd")
const ShipLayout = preload("res://src/sim/ShipLayout.gd")
const Strikes = preload("res://src/sim/Strikes.gd")
const SpaceMood = preload("res://src/render/SpaceMood.gd")
const EnvKit = preload("res://src/render/EnvKit.gd")
const RuinDoors = preload("res://src/render/RuinDoors.gd")
const StrikeClock = preload("res://src/sim/StrikeClock.gd")
const WarpStation = preload("res://src/sim/WarpStation.gd")
const RuinDrive = preload("res://src/scenes/RuinDrive.gd")
const MAX_SQUAD := 4                         # the most any ruin takes (owner, 27 Dec); easier ones take 2 or 3: squad_max()
const UI = preload("res://src/scenes/ui_kit.gd")
const TILT := preload("res://src/render/tiltshift.gdshader")
const VIEW := Rect2(0, 18, 640, 268)
const SS := 2
const PITCH := -52.0
const WALK := 2.6                          # tiles per second
const RACE_SKIN := {"sylvari": Color(0.45, 0.72, 0.35), "vaurak": Color(0.72, 0.35, 0.28), "aethel": Color(0.75, 0.6, 1.0),
	"krellid": Color(0.85, 0.6, 0.22), "oort": Color(0.62, 0.74, 0.92), "pyre": Color(1.0, 0.55, 0.2)}
const ROLE_COL := {"Navigation": Color(0.95, 0.78, 0.3), "Communications": Color(0.7, 0.55, 0.95), "Science": Color(0.35, 0.75, 0.95),
	"Medicine": Color(0.45, 0.85, 0.5), "Engineering": Color(0.95, 0.55, 0.25), "captain": Color(0.95, 0.8, 0.35)}

var params := {}
var drive = RuinDrive.new(self)               # walking by hand, changing person, the way ahead
var L: Dictionary
var kind := "forebear"
var world := "ruin"
var fog = Fog.new()
var party: Array = []                      # {m (crew dict), spr, tile, pos, path}
var vp: SubViewport
var cam: Camera3D
var deck: Node3D
var fog_mm: MultiMesh
var fog_tiles: Array = []
var show: TextureRect
var yaw_i := 0
var yaw := 0.0
var zoom := 1.6
var zoom_to := 2.9 if "--closeup" in OS.get_cmdline_user_args() else 1.6     # --closeup: recordings of the figures
var focus := Vector3.ZERO
var map_open := false
var overlay: Control                       # drawn over the 3D picture: the map
var t := 0.0
var log_lines: Array = []
var keys_held: Array = []                  # keys the party carries
var pops: Array = []                       # floating numbers: {at (Vector3), text, col, life}
var puzzle_lock := {}                      # the lock whose puzzle is on screen
var puzzle_box: Control
var hall: Node3D                           # the hall of light, if this level has one
var slabs: Node3D                          # the Forebears' carved walls and tablets
var puzzle_wait := 0.0                     # after leaving a puzzle: a moment before it comes up again
var trap_nodes := {}                       # tile -> MeshInstance3D (spotted traps)
var ruin_doors: Node3D                       # the sliding doors (RuinDoors)
var lock_nodes: Array = []                 # [lock, glow material]
var disarm := {}                           # {tile, who, left}
var hazard_told := {}
var find_node: Node3D
var term_nodes := {}
var archive_entries: Array = []
var exit_tile := Vector2i.ZERO              # the way out, at the entrance (the rover waits outside)
var recalling := false                      # EXIT pressed away from the entrance: walking back first
var leaving := false
var exit_btn: Button
var foes: Array = []                       # hostiles: {m, spr, tile, pos, path, aggro, repath}
var kit_info := {}                         # the env kit's walls (cutaway), when the kit is in use
var fill: DirectionalLight3D
var stone := false                         # Forebear stone art (assets/ruins) in use
var stone_props: Array = []                # [{tile, prop, node}] corner props (the big ones block their tile)
var fighters: Array = []                   # every fighter's dict (party first, then foes), for the shared rules
var bolts: Array = []
var dmg_acc := {}
var torches: Array = []                    # per party member: [spot (torch), omni (helmet light)]
var welds := {}                            # "ax,ay|bx,by" -> {door: [a, b], hp, cutter}
var weld_marks := {}
var track := {}                            # foe index -> {d (m), v (m/s closing), ping}
var track_sweep := 0.0
var callout_t := -99.0
var briefing: Control
var briefed := false
var grenades_left := 3
var throws: Array = []                     # grenades in flight: {node, a, b, t, T, vy, vx}
var debris: Array = []
var sentry := {}                           # {tile, rounds, cd, node}
var swarm_t := 6.0
var swarmers := 0
var g_ms2 := 9.81
var level := 1                              # 1 = the top level; lifts lead to 2 and 3 (harder)
var save_key := ""                          # where this level is kept in the save (world, or world|L2…)
var foes_beaten := 0                        # this visit: for veterancy
var station := false                         # Pluto's warp station: two levels, then the lift to the warden (WarpCore)
var demo_i := 0
var demo_t := 0.0

func setup(p: Dictionary) -> void:
	params = p

func _ready() -> void:
	var hand: Dictionary = GameState.ctx.get("ruin", {})
	if int(hand.get("level", 1)) <= 1 and String(hand.get("arrive", "")) == "":
		D20.forget()                           # a new visit; the lift between levels keeps the count
	dice_rng.seed = randi()                    # (a test that sets the seed gets the same rolls again)
	add_to_group("pad_scene")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if params.is_empty():
		params = GameState.ctx.get("ruin", {})       # the rover's hand-off: {world, kind, rooms}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ruinkind="):
			params["kind"] = a.substr(11)
		elif a.begins_with("--ruinworld="):
			params["world"] = a.substr(12)
		elif a.begins_with("--ruinrooms="):
			params["rooms"] = int(a.substr(12))
		elif a.begins_with("--ruintheme="):
			params["theme"] = a.substr(12)
		elif a.begins_with("--shipinterior="):
			params["gen"] = "ship"                        # preview a ship interior: --shipinterior=<race>
			params["race"] = a.substr(15)
			params["kind"] = "federation"
	kind = String(params.get("kind", "forebear"))
	world = String(params.get("world", "tau_ceti_2"))
	station = WarpStation.is_station(world)
	if station:                                       # the old Federation's Sol gate, gone to crystal
		kind = "federation"
		params["kind"] = kind
		params["theme"] = "station"
		params["rooms"] = 10
	level = int(params.get("level", 1))
	save_key = world if level <= 1 else "%s|L%d" % [world, level]
	# SpaceDungeon floors (the Rain Hollow port): temple for Forebear sites, derelict for Federation wrecks,
	# or the site's own theme (mine, brig, station); gen "bsp" keeps the old generator
	L = {}
	if String(params.get("gen", "")) == "ship":
		L = ShipLayout.generate(save_key, String(params.get("race", "terran")))   # a ship's interior (boarding preview)
	elif String(params.get("gen", "")) != "bsp" and not "--oldruins" in OS.get_cmdline_user_args():
		L = RuinGen.from_space(save_key, int(params.get("rooms", 12)) + 2 * (level - 1), kind, String(params.get("theme", "")), level)
	if L.is_empty():
		L = RuinGen.generate(save_key, int(params.get("rooms", 12)) + 2 * (level - 1), kind)
	L["level"] = level
	L["dist_ly"] = _dist_from_sol() + 3.0 * (level - 1)       # each level down is as hard as 3 ly further out
	g_ms2 = _gravity()
	RuinRules.dress(L)
	stone = kind == "forebear" and RuinStone.available() and not "--nostone" in OS.get_cmdline_user_args()
	if stone:
		stone_props = RuinStone.place_corner_props(L)    # before anyone paths: blocking props leave the grid
	var af := FileAccess.open("res://src/data/federation_archives.json", FileAccess.READ)
	archive_entries = JSON.parse_string(af.get_as_text())["entries"]
	_load_state()
	_build_3d()
	if not "--nocover" in OS.get_cmdline_user_args():
		stone_props.append_array(RuinStone.place_cover(L, vp, deck, _envkit_style()))      # waist-high walls to fight behind
		_paint_fog()
	_make_party()
	_make_torches()
	_make_foes()
	hall = RuinHall.new()
	vp.add_child(hall)
	if not hall.setup(self):
		hall.queue_free()
		hall = null
		L["hall"] = {}
	slabs = RuinSigns.new()
	vp.add_child(slabs)
	slabs.setup(self)
	_look()
	_brief()
	_say("%s RUINS. " % ("SOL GATE" if station else ("FOREBEAR" if kind == "forebear" else "FEDERATION")) + ("Left stick: walk. Right stick: aim. RB (R1): shoot. LB (L1): strike. X: roll. B: medkit. Y: gear. LT / RT: turn the view. D-pad: change person. Start: the rest." if Pad.on() else "W A S D or the arrow keys walk. Hold the mouse button on an enemy to shoot. Shift: roll. R: strike. H: medkit. I: gear. Tab: change person."))

# --- the diorama ---------------------------------------------------------------------------
func _build_3d() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(VIEW.size * SS)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color8(72, 80, 108)    # dark and cold (Rain Hollow, in space): the lamps make the pools
	e.ambient_light_energy = 0.5       # (0.22 was so dark that walls and floor were one black: owner, 27 Dec, "did not know the way")
	e.fog_enabled = true                          # haze gathering in the distance
	e.fog_light_color = Color(0.05, 0.06, 0.1)
	e.fog_density = 0.012
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.8
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.light_energy = 0.08
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL     # one shadow pass, not four (3D crew: 4× fewer shadow triangles)
	sun.directional_shadow_max_distance = 60.0
	vp.add_child(sun)
	deck = Ship3D.new()
	vp.add_child(deck)
	deck.build(L, "R", 0)
	var envkit := _envkit_style()                     # the env kit (assets/env) in place of the ship kit / stone (--oldkit: before)
	if envkit != "":
		RuinStone.calm_kit(envkit)
		kit_info = EnvKit.dress_deck(deck, L, envkit)
		RuinStone.grime(deck, L)
		RuinStone.chunk_kit(kit_info)                  # lights redraw only the blocks they reach
		if not (L.get("drops", {}) as Dictionary).is_empty():
			EnvKit.pit(deck, envkit, L["drops"])
	elif stone:
		RuinStone.dress(deck, L)                       # stone floors and walls in place of the ship kit
	if envkit == "":
		RuinStone.pits(deck, L)                        # breaches, shafts and channels under the gantries
	if not "--nomood" in OS.get_cmdline_user_args():
		var mood = SpaceMood.new()                     # lamp pools, flicker and strobes, the glow layer, rain in space
		vp.add_child(mood)
		if String(L.get("theme", "")) == "ship":
			mood.pool_att = 1.1
			mood.halls_lit = true
			if kit_info.is_empty():
				SpaceMood.darken(deck, SpaceMood.DECK_TINT.get(String(L["race"]), SpaceMood.DECK_TINT["terran"]))
		mood.setup(deck, L, String(L.get("race", "")) if String(L.get("theme", "")) == "ship" else String(L.get("theme", "temple" if kind == "forebear" else "derelict")), OS.has_feature("mobile") or OS.has_feature("web"))
	# Forebear halls glow teal and violet like their crystals; Federation decks are cold light with amber emergency lamps
	var k := 0
	for rn in deck.room_lights:
		var lt: OmniLight3D = deck.room_lights[rn]
		if kind == "forebear":
			lt.light_color = [Color(0.5, 1.0, 0.9), Color(0.75, 0.6, 1.0)][k % 2]
		else:
			lt.light_color = [Color(0.85, 0.92, 1.0), Color(1.0, 0.7, 0.35)][k % 2]
		lt.light_energy = 0.45                         # dim old lamps and crystal glow
		k += 1
	ruin_doors = RuinDoors.new()
	vp.add_child(ruin_doors)
	ruin_doors.setup(deck, L, kit_info, kind == "forebear")
	ruin_doors.moved.connect(_door_sound)
	_props()
	_lock_marks()
	_find_marks()
	_exit_mark()
	_extras_marks()
	fill = RuinStone.fill_light(vp)
	_fog_mesh()
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.far = 500.0
	vp.add_child(cam)
	show = TextureRect.new()
	show.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	show.stretch_mode = TextureRect.STRETCH_SCALE
	show.texture = vp.get_texture()
	show.position = VIEW.position
	show.size = VIEW.size
	show.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = TILT
	sm.set_shader_parameter("hq", not (OS.has_feature("mobile") or OS.has_feature("web")))
	sm.set_shader_parameter("band", 0.3)
	sm.set_shader_parameter("strength", 2.0)
	show.material = sm
	add_child(show)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_on_overlay_draw)
	add_child(overlay)

## "--envkit" (the floor's own theme) or "--envkit=<style>": try the env kit here; "" = off
func _envkit_style() -> String:
	var args := OS.get_cmdline_user_args()
	if "--oldkit" in args:
		return ""                                     # the ship kit / stone, for comparison
	for a in args:
		if a.begins_with("--envkit="):
			return a.substr(9)
	# the default: the floor's own style (a ship interior: its race's deck)
	var th := String(L.get("theme", "temple" if kind == "forebear" else "derelict"))
	if th == "ship":
		th = String(L.get("race", "terran"))
	elif th == "derelict" and kind == "federation":
		th = "fed"                                    # the derelict kit in the Federation ruins' own textures
	return th if EnvKit.available(th) else ""

func _glow(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	return m

## room dressing from simple shapes: crystal pillars (Forebear) or crates and terminals (Federation)
func _props() -> void:
	if stone:
		var blob: Texture2D = PixelSprite3D._blob()
		for sp in stone_props:
			sp["node"] = RuinStone.prop(vp, sp["prop"], (deck as Node3D).tile3(Vector2(sp["tile"])), blob)
		# the heart of the ruin: a crystal shrine where the find lies
		var ft := Vector2(L["find"]["tile"])
		stone_props.append({"tile": Vector2i(ft), "node": RuinStone.prop(vp, RuinStone.SHRINE, (deck as Node3D).tile3(ft) + Vector3(0, 0, -0.55), blob)})
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(world + "props")
	for rn in L["rooms"]:
		var r: Rect2i = L["rooms"][rn]
		var corners := [r.position, Vector2i(r.end.x - 1, r.position.y), Vector2i(r.position.x, r.end.y - 1), r.end - Vector2i.ONE]
		for c in corners:
			if rng.randf() < 0.5:
				continue
			var mi := MeshInstance3D.new()
			var p: Vector3 = (deck as Node3D).tile3(Vector2(c))
			if kind == "forebear":
				var pm := PrismMesh.new()
				pm.size = Vector3(0.5, rng.randf_range(1.2, 2.2), 0.5)
				pm.material = _glow(Color(0.45, 0.9, 1.0) if rng.randf() < 0.5 else Color(0.7, 0.5, 1.0), 1.4)
				mi.mesh = pm
				mi.position = p + Vector3(0, pm.size.y * 0.5, 0)
				mi.rotation.y = rng.randf() * TAU
			else:
				var bm := BoxMesh.new()
				bm.size = Vector3(0.8, 0.6, 0.6)
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(0.4, 0.42, 0.46)
				bm.material = mat
				mi.mesh = bm
				mi.position = p + Vector3(0, 0.3, 0)
			vp.add_child(mi)

## fog of war: a dark tile over every floor tile; black where nobody has looked, dim where seen before
func _fog_mesh() -> void:
	fog_mm = MultiMesh.new()
	fog_mm.transform_format = MultiMesh.TRANSFORM_3D
	fog_mm.use_colors = true
	var qm := QuadMesh.new()
	qm.size = Vector2(Ship3D.TILE * 1.02, Ship3D.TILE * 1.02)
	qm.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = m
	fog_mm.mesh = qm
	fog_tiles = L["walk"].keys() + (L.get("drops", {}) as Dictionary).keys()     # drops too: no peeking at the layout
	fog_mm.instance_count = fog_tiles.size()
	for k in fog_tiles.size():
		fog_mm.set_instance_transform(k, Transform3D(Basis(), (deck as Node3D).tile3(Vector2(fog_tiles[k])) + Vector3(0, (2.6 if not kit_info.is_empty() else Ship3D.WALL_H + 0.05), 0)))
		fog_mm.set_instance_color(k, Color(0, 0, 0, 1))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = fog_mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)

func _paint_fog() -> void:
	for k in fog_tiles.size():
		var st: int = fog.state(fog_tiles[k])
		if not L["walk"].has(fog_tiles[k]):               # a drop: as clear as the clearest floor beside it
			st = 0
			for dv in RuinGen.DIRS:
				st = maxi(st, fog.state(Vector2i(fog_tiles[k]) + dv))
		fog_mm.set_instance_color(k, Color(0, 0, 0, [1.0, 0.55, 0.0][st]))
	# props stand on tiles off the grid: they show once a tile next to them has been seen
	for sp in stone_props:
		if sp.has("node") and is_instance_valid(sp["node"]):
			var seen: bool = fog.seen.has(Vector2i(sp["tile"]))
			for dv in RuinGen.DIRS:
				seen = seen or fog.seen.has(Vector2i(sp["tile"]) + dv)
			(sp["node"] as Node3D).visible = seen

# --- the party -------------------------------------------------------------------------------
func _make_party() -> void:
	var s = GameState.ship
	var people: Array = []
	var srcs: Array = []
	if not GameState.test_mode("--ruintest"):
		s.arm_crew()
	if not s.cap.is_empty():
		srcs.append(s.cap)
		var cp: Dictionary = s.cap.duplicate()
		cp["role"] = "captain"
		cp["name"] = String(s.captain).split(" ")[-1]
		people.append(cp)
	var carried: Dictionary = params.get("carry", {})
	if not carried.is_empty() and not srcs.is_empty() and not carried.has(String(people[0]["name"]).split(" ")[0]):
		people.clear()                           # the captain stayed on the rover this time
		srcs.clear()
	for i in Downed.deployable():                # the wounded stay in the medbay
		if people.size() >= (squad_max() if GameState.test_mode("--ruintest") else 8):      # the briefing picks from up to eight
			break
		if not carried.is_empty() and not carried.has(String(s.crew[i].get("name", "Crew")).split(" ")[0]):
			continue                             # down (or up) a lift: only the people who came in
		people.append(s.crew[i])
		srcs.append(s.crew[i])
	if people.is_empty():
		people = [{"name": "Rin", "race": "terran", "sex": "f", "role": "Science"}, {"name": "Tomas", "race": "terran", "sex": "m", "role": "Engineering"}]
	var start: Array = L["tiles"]["R1"]
	if String(params.get("arrive", "")) == "lift" and not L["lift"].is_empty():
		start = [L["lift"]["tile"]]
		for dv in RuinGen.DIRS:
			if L["walk"].has(Vector2i(L["lift"]["tile"]) + dv):
				start.append(Vector2i(L["lift"]["tile"]) + dv)
	for k in people.size():
		var p: Dictionary = people[k]
		var race := String(p.get("race", "terran"))
		var m := {"name": String(p.get("name", "Crew")).split(" ")[0], "team": 0, "race": "human" if race in ["terran", "sol"] else race,
			"sex": String(p.get("sex", "x")), "role": String(p.get("role", "")), "hp": 100.0, "col": ROLE_COL.get(String(p.get("role", "")), Color(0.7, 0.7, 0.7)),
			"face": Vector2(1, 0), "path": [], "act": "", "air": RuinRules.SUIT_AIR_S, "dose": 0.0, "stun": 0.0}
		var g: Dictionary = (p.get("gear", Gear.default_gear()) as Dictionary).duplicate()
		m["gear"] = g
		m["st"] = Gear.stats(g, "terran" if m["race"] == "human" else String(m["race"]))
		m["stance"] = "attack"
		m["ship"] = 0
		m["move"] = 0.0
		var spr := FighterSprites.make(m, {"skin": RACE_SKIN.get(m["race"], Color(0.8, 0.6, 0.45)), "hair": Color(0.2, 0.14, 0.1), "uniform": m["col"],
			"trim": Color(0.95, 0.8, 0.35), "feature": Color(0.8, 0.8, 0.8)})
		vp.add_child(spr)
		var tl: Vector2i = start[k % start.size()]
		var src: Dictionary = srcs[k] if k < srcs.size() else {}
		var rb: Dictionary = Tactics.rank_bonus(int(src.get("missions", 0)))
		m["hp"] = 100.0 + float(rb["hp"]) + float(m["st"].get("hp", 0.0))
		m["rank_dmg"] = float(rb["dmg"])
		m["src"] = src                             # their Combat level and missions, for the dice
		m["missions"] = int(src.get("missions", 0))
		m["hp_max"] = float(m["hp"])
		var carry: Dictionary = (params.get("carry", {}) as Dictionary).get(String(m["name"]), {})
		if bool(carry.get("dead", false)):
			spr.queue_free()
			continue                                   # fell on the level above
		if not carry.is_empty():
			for key in ["hp", "downed", "bleed", "bleed0", "stab_t", "stable"]:
				if carry.has(key):
					m[key] = carry[key]
		party.append({"m": m, "spr": spr, "tile": tl, "pos": Vector2(tl), "path": [], "repath": 0.0, "aggro": true, "src": src})

func _eyes() -> Array:
	var out: Array = []
	for p in party:
		out.append(p["tile"])
	return out

func _look() -> void:
	var fresh: int = fog.reveal(L, _eyes())
	_paint_fog()
	if fresh > 0:
		_save_state()
	if fresh > 0:
		for rn in L["rooms"]:
			if fog.seen.has(L["console"][rn]) and not has_meta("seen_" + rn):
				set_meta("seen_" + rn, true)
				if rn != "R1":
					_say("Found: %s." % String(L["names"][rn]))

## walk the party to a tile: the leader goes there, the others to the free tiles nearest it
func go_to(tile: Vector2i) -> void:
	if not L["walk"].has(tile):
		return
	drive.leading = false                         # an order for everyone
	if hall:
		hall.job = {}                             # a new order: whoever was off to a statue goes too
		tile = hall.free_near(tile)
	var taken := {}
	var order: Array = range(party.size())
	if sel >= 0 and sel < party.size():
		order.erase(sel)
		order.push_front(sel)                     # the one you drive goes to the spot, the others round it
	for n in order.size():
		var k: int = order[n]
		var p: Dictionary = party[k]
		var goal := tile
		if n > 0:
			var best := tile
			var bd := INF
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var c := tile + Vector2i(dx, dy)
					if L["walk"].has(c) and not taken.has(c) and c != tile and not (hall and LightHallS.at(hall.h, c) >= 0) and String(L["walk"][c]) == String(L["walk"][tile]):
						var d := Vector2(dx, dy).length()
						if d < bd:
							bd = d
							best = c
			goal = best
		taken[goal] = true
		if bool((p["m"] as Dictionary).get("downed", false)):
			continue                                   # the downed can't walk
		p["path"] = RuinGen.path(L, p["tile"], goal)

# --- camera and input ------------------------------------------------------------------------
func _place_cam(delta: float) -> void:
	var k := 1.0 - exp(-delta * 6.0)
	yaw = lerpf(yaw, yaw_i * 90.0, k)
	var hv: Array = hall.view() if hall and briefed else []
	zoom = lerpf(zoom, zoom_to if hv.is_empty() else minf(zoom_to, hv[1]), k)
	var c := Vector3.ZERO
	if (sel >= 0 or drive.leading) and not drive.me().is_empty():
		c = (drive.me()["spr"] as Node3D).position      # with the one you drive
	else:
		for p in party:
			c += (p["spr"] as Node3D).position
		c /= maxf(1.0, float(party.size()))
	if not hv.is_empty():
		c = hv[0]
	focus = focus.lerp(c, 1.0 - exp(-delta * 4.0)) if focus != Vector3.ZERO else c    # a soft follow, no jumps
	var yr := deg_to_rad(yaw)
	var pr := deg_to_rad(PITCH)
	var dist := 34.0 / zoom
	cam.position = focus + Vector3(cos(pr) * sin(yr), -sin(pr), cos(pr) * cos(yr)) * dist
	cam.look_at(focus, Vector3.UP)
	if fill:
		fill.global_transform.basis = cam.global_transform.basis      # the fill shines from where we look
	_doors(delta)
	if not "--nocut" in OS.get_cmdline_user_args():
		# the walls that would hide floor are low everywhere and stay low: they change only when the view is turned
		var steady := {"walk": L["walk"], "dir": Vector2i(roundi(sin(yaw_i * PI * 0.5)), roundi(cos(yaw_i * PI * 0.5)))}
		if deck.has_meta("env_info"):
			EnvKit.cutaway(deck.get_meta("env_info"), focus, cam.global_position, delta, steady)
		elif not kit_info.is_empty():
			EnvKit.cutaway(kit_info, focus, cam.global_position, delta, steady)   # the kit's walls sink into their sills
		else:
			RuinStone.cutaway(deck, focus, cam.global_position, delta, steady)   # walls in front of the squad lower
	if shake > 0.0:                                # hit feel: a short shake on a heavy blow
		cam.position += Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * shake * 0.3
		shake = maxf(0.0, shake - delta * 1.5)

func screen_to_tile(p: Vector2) -> Vector2i:
	var lp: Vector2 = (p - VIEW.position) * float(SS)
	var o := cam.project_ray_origin(lp)
	var d := cam.project_ray_normal(lp)
	if absf(d.y) < 0.0001:
		return Vector2i(-1, -1)
	var hit := o + d * (-o.y / d.y)
	return Vector2i(int(floorf(hit.x / Ship3D.TILE)), int(floorf(hit.z / Ship3D.TILE)))

## the same spot as a place on the floor, in tiles (whole numbers are the middles of tiles)
func floor_at(p: Vector2) -> Vector2:
	var lp: Vector2 = (p - VIEW.position) * float(SS)
	var o := cam.project_ray_origin(lp)
	var d := cam.project_ray_normal(lp)
	var hit := o + d * (-o.y / minf(d.y, -0.0001))
	return Vector2(hit.x, hit.z) / Ship3D.TILE - Vector2(0.5, 0.5)

func pointer_at() -> Vector2:
	return get_local_mouse_position()

## working the hall of light: the pointer and the D-pad choose statues there
func in_hall() -> bool:
	return hall != null and not hall.done and hall.inside() and not _threat_seen()

## for the controller (autoload/Pad.gd): the ruin has its own buttons, except the pointer among the statues
func pad_state() -> String:
	return "dpad" if briefed and puzzle_box == null and in_hall() else ""

func pad_view() -> bool:
	return briefed and not in_hall()

func pad_points() -> Array:
	var out: Array = []
	if in_hall():
		for m in hall.marks():
			out.append(Vector2(m[0]) + global_position)
		for i in (hall.h["st"] as Array).size():
			if fog.seen.has(hall.h["st"][i]["at"]) and i != hall.sel:
				out.append(hall._to_screen(hall._at3(hall.h["st"][i]["at"], 1.1)) + global_position)
	return out

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:         # touch: pinch to zoom, like the wheel
		zoom_to = clampf(zoom_to * event.factor, 0.6, 3.0)
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_to = clampf(zoom_to * 1.15, 0.6, 3.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_to = clampf(zoom_to / 1.15, 0.6, 3.0)
		elif event.button_index == MOUSE_BUTTON_LEFT and event.position.x >= 418.0 and event.position.y >= VIEW.end.y and not party.is_empty():
			# tap a name in the party strip: drive that one (tap again for the whole squad)
			var k := int((event.position.y - VIEW.end.y - 4.0) / minf(10.0, 72.0 / maxf(1.0, float(party.size()))))
			if k >= 0 and k < party.size():
				sel = -1 if sel == k else k
				drive.way_t = 0.0
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and VIEW.has_point(event.position) and not map_open:
			var tl := screen_to_tile(event.position)
			if aiming_grenade:
				aiming_grenade = false
				throw_at(tl)
				return
			if hall and not _threat_seen() and hall.tap(event.position):      # in a fight a click is for the enemy or the floor
				return
			if event.button_index == MOUSE_BUTTON_LEFT and by_hand():      # in a fight the button (or a finger) aims and shoots
				drive.arms.press()
				return
			for k in foes.size():
				if float((foes[k]["m"] as Dictionary)["hp"]) > 0.0 and fog.now.has(Vector2i(foes[k]["tile"])) and Vector2i(foes[k]["tile"]) == tl:
					attack(k)
					return
			if fog.state(tl) != Fog.UNKNOWN or _next_to_seen(tl):
				go_to(tl)
				drive.hold = event.button_index == MOUSE_BUTTON_LEFT      # kept down: they walk towards it
				drive.hold_t = 0.0

## somebody is in the player's hands and an enemy is in sight
func by_hand() -> bool:
	return briefed and _threat_seen() and (sel >= 0 or drive.leading) and RuinDrive.up(drive.me())

## the locker was opened or a find was handed over: what everyone here wears and does now
func gear_changed() -> void:
	for p in party:
		var src: Dictionary = p.get("src", {})
		if src.is_empty() or not src.has("gear"):
			continue
		var m: Dictionary = p["m"]
		var was := float(m["st"].get("hp", 0.0))
		m["gear"] = (src["gear"] as Dictionary).duplicate()
		m["st"] = Gear.stats(m["gear"], "terran" if m["race"] == "human" else String(m["race"]))
		var more := float(m["st"].get("hp", 0.0)) - was
		m["hp_max"] = float(m.get("hp_max", 100.0)) + more
		if float(m["hp"]) > 0.0:
			m["hp"] = clampf(float(m["hp"]) + more, 1.0, float(m["hp_max"]))

var gear_box: Control
## I, GEAR: what everyone wears, how good it is and what is in the locker; the ruin waits
func open_gear() -> void:
	if gear_box != null or not briefed or leaving:
		return
	var was := paused
	paused = true
	var a = load("res://src/scenes/Armoury.gd").new()
	a.field = self
	a.who = maxi(0, drive.wearers().find(drive.me().get("src", {})))
	a.z_index = 60
	a.closed.connect(func():
		gear_box = null
		a.queue_free()
		paused = was
		gear_changed())
	gear_box = a
	add_child(a)

func _next_to_seen(tl: Vector2i) -> bool:
	for dv in RuinGen.DIRS:
		if fog.seen.has(tl + dv):
			return true
	return false

func _input(event: InputEvent) -> void:
	if gear_box != null:
		if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_I]:
			gear_box.closed.emit()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and briefed and puzzle_box == null and not leaving and Pad._menu() == null:
		if drive.button(Pad.code(event), event.pressed):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and briefed and puzzle_box == null and not leaving and Pad._menu() == null:
		var tb: int = Pad.LT if event.axis == JOY_AXIS_TRIGGER_LEFT else Pad.RT
		if (event.axis_value > 0.5) != bool(drive.swallowed.get(tb, false)):
			drive.button(tb, event.axis_value > 0.5)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and not leaving:
		match event.keycode:
			KEY_SPACE, KEY_P:
				if briefed and puzzle_box == null:
					toggle_pause()
					get_viewport().set_input_as_handled()
			KEY_U:
				GameState.set_auto_pause(not GameState.auto_pause)
				_say("Auto-pause %s." % ("on: the ruin stops when an enemy is first seen or someone falls" if GameState.auto_pause else "off"))
			KEY_M: map_open = not map_open
			KEY_B: RuinSigns.open_on(self)
			KEY_H:                                        # W A S D walk (RuinDrive), so the tools moved: F, V, C
				if hall and hall.box.visible:
					hall.hint()
				else:
					drive.arms.heal()
			KEY_F: drive.use()
			KEY_V: weld_nearest()
			KEY_C: deploy_sentry()
			KEY_I: open_gear()
			KEY_R: drive.strike()
			KEY_SHIFT: dodge()
			KEY_L: take_lift()
			KEY_G: throw_at(screen_to_tile(get_viewport().get_mouse_position() - global_position))
			KEY_Q: yaw_i -= 1
			KEY_E: yaw_i += 1
			KEY_N: dodge()
			KEY_0, KEY_QUOTELEFT: sel = -1
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				var k: int = event.keycode - KEY_1
				drive.pick(k)                             # drive this one; the rest follow
			KEY_TAB:
				drive.switch(1)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if map_open:
					map_open = false
				elif briefed and puzzle_box == null:
					drive.open_menu()

var sel := -1                                  # the crew member driven directly (1–8), -1: the whole squad
var shake := 0.0

## N: roll out of the line of whoever is winding up (the selected one, or everyone being aimed at)
func dodge() -> void:
	if drive.leading and not drive.me().is_empty() and RuinDrive.up(drive.me()):
		drive.arms.roll()                             # the one in your hands really rolls, the way you push
		return
	for k in party.size():
		if sel >= 0 and k != sel:
			continue
		var p: Dictionary = party[k]
		var m: Dictionary = p["m"]
		if float(m["hp"]) <= 0.0 or float(m.get("dodge_t", 0.0)) > 0.0:
			continue
		var aimed := false
		var away := Vector2(0, 1)
		for o in fighters:
			if is_same(o.get("strike_on", null), m) and o.get("strike") != null and String(o["strike"]["state"]) in ["windup", "swing"]:
				var d: Vector2 = Vector2(p["pos"]) - Vector2(o["pos"])
				away = Vector2(-d.y, d.x).normalized() if d.length() > 0.01 else away
				aimed = true
		if not aimed and sel < 0:
			continue
		m["dodge_t"] = Strikes.DODGE_S
		var off: Vector2 = Vector2(p["pos"]) + away * Strikes.DODGE_M / Ship3D.TILE - Vector2(p["tile"])
		p["pos"] = Vector2(p["tile"]) + off.limit_length(0.45)       # a roll stays on their tile
		Tactics.push_ev(m, {"ev": "roll"})

var said_t := {}
## the pad: nothing while the briefing, a history picture or the map is up; otherwise the two TURN
## buttons up the left edge, clear of the crew bars, the log and the tracker along the bottom
func touch_controls() -> Dictionary:
	var main := get_tree().current_scene
	var hist = main.get("history") if main and main != self else null
	if briefing != null or map_open or (hist is CanvasItem and (hist as CanvasItem).visible):
		return {}
	var lay: Dictionary = TouchPad.LAYOUTS["RuinExplore"]
	if in_hall():                                  # the statues are tapped: nothing lies over them
		return {"stick": "analog", "word": "WALK", "top": lay["top"], "top_side": "left"}
	return lay

func _say(text: String) -> void:
	text = UI.words(text)
	if said_t.has(text) and t - float(said_t[text]) < 3.0:
		return                                   # the same line for each of the party: once is enough
	said_t[text] = t
	log_lines.append(text)
	if log_lines.size() > 3:
		log_lines.pop_front()
	if "--ruindemo" in OS.get_cmdline_user_args():
		print("  ruin %5.1f  %s" % [t, text])

# --- the dice and the pause (src/sim/D20.gd, docs/d20-fights.md) ---------------------------------------------
const D20 = preload("res://src/sim/D20.gd")
var dice_rng := RandomNumberGenerator.new()
var dice_line := {}              # {text, life}: why the ruin paused itself
var paused := false              # Space: the ruin stops, orders still work (like the boarding fights)
var pause_btn: Button
var seen_foe := false

func _dmg_k(m: Dictionary, gun: bool) -> float:
	return Tactics.CLASH * (1.15 if String(m["race"]) == "krellid" and not gun else 1.0)

func _rolled(m: Dictionary, f: Dictionary, at: Dictionary, a: Dictionary) -> void:
	if not bool(a["hit"]):
		pops.append({"at": at["spr"].position + Vector3(0, 2.4, 0), "text": "miss", "col": Color(0.75, 0.8, 0.8), "life": 0.8})
	D20.note_attack(m, f, a)

## DICE, on the squad report: the rolls are never shown while you play
func _dice_card() -> void:
	TelemetryExplain.show_custom("What the dice did", "d20 + bonus ≥ defence → a hit", D20.review(_tier()))

func toggle_pause() -> void:
	paused = not paused
	if pause_btn:
		pause_btn.text = "GO ON" if paused else "PAUSE"
	dice_line = {"text": "PAUSED. Orders still work; Space goes on.", "life": 4.0} if paused else {}

func _auto_pause(why: String) -> void:
	if not GameState.auto_pause or paused or leaving or GameState.test_mode("--ruintest") or GameState.test_mode("--boardtest") or "--ruindemo" in OS.get_cmdline_user_args():
		return
	toggle_pause()
	dice_line = {"text": "PAUSED: %s. Give your orders, then PAUSE to go on." % why, "life": 6.0}

# --- every frame -----------------------------------------------------------------------------
func _process(delta: float) -> void:
	if not dice_line.is_empty():
		dice_line["life"] = float(dice_line["life"]) - delta
		if float(dice_line["life"]) <= 0.0:
			dice_line = {}
	if not briefed:
		_place_cam(delta)
		if "--ruindemo" in OS.get_cmdline_user_args() and t > 2.0:
			begin()
		t += delta
		return
	t += delta
	if puzzle_box != null:                         # the ruin waits while a door puzzle is up: no air used, nobody hurt
		if "--ruindemo" in OS.get_cmdline_user_args():
			_demo(delta)
		return
	if paused:                                         # everything waits; the camera and your orders do not
		t -= delta
		_place_cam(delta)
		queue_redraw()
		overlay.queue_redraw()
		return
	var moved := false
	var threat := _threat_seen()
	if threat and not seen_foe:
		seen_foe = true
		_auto_pause("enemy in sight")
	delta *= drive.arms.pace(delta, threat)            # a fight runs a little slower while you fight it yourself
	_slots()
	if drive.step(delta):
		moved = true
	drive.follow(delta, threat)
	drive.find_way(delta)
	for p in party:
		var m: Dictionary = p["m"]
		m["stun"] = maxf(0.0, float(m["stun"]) - delta)
		_under_fire(m, delta)
		if not bool(p.get("driven", false)):
			m["run"] = threat or recalling or drive.hurry(p)      # walk while it is quiet; run when something is coming
		var here_rn: String = L["walk"].get(p["tile"], "")
		var top := Locomotion.top_ms(m) * (RuinRules.FLOOD_SLOW if L["hazards"].get(here_rn, "") == "flood" else 1.0)
		if float(m["stun"]) > 0.0 or float(m["hp"]) <= 0.0:
			top = 0.0
			Locomotion.stop(m)
		if not bool(p.get("driven", false)) and _move_unit(p, delta, top):
			moved = true
		var spr = p["spr"]
		spr.y_stretch = clampf(cos(deg_to_rad(28.0)) / cos(deg_to_rad(90.0 + PITCH)), 1.0, 1.45)
		spr.step(m, delta, _spread_pos(p, delta), cam)
	if moved:
		_look()
	_casualties(delta)
	for fm in fighters:
		Strikes.tick_timers(fm, delta)
	_hazards(delta)
	_traps(delta)
	_locks_near()
	if hall:
		hall.step(delta)
	slabs.step(delta)
	_finds(delta)
	_exit_check()
	_combat(delta)
	_step_throws(delta)
	_step_sentry(delta)
	_vents(delta)
	_extras()
	_torches()
	_tracker(delta)
	_cutting(delta)
	for pp in pops:
		pp["life"] = float(pp["life"]) - delta
	pops = pops.filter(func(pp): return float(pp["life"]) > 0.0)
	puzzle_wait = maxf(0.0, puzzle_wait - delta)
	if "--ruindemo" in OS.get_cmdline_user_args() and not leaving:
		_demo(delta)
	_place_cam(delta)
	queue_redraw()
	overlay.queue_redraw()

# --- step 6: hazards, traps, locks and puzzles ---------------------------------------------------
func _tier() -> String:
	return String(GameState.story.difficulty) if GameState.story else "core"

func _hurt(p: Dictionary, dmg: float, why: String) -> void:
	var m: Dictionary = p["m"]
	m["hp"] = maxf(0.0, float(m["hp"]) - dmg)
	pops.append({"at": (p["spr"] as Node3D).position + Vector3(0, 2.4, 0), "text": "-%d" % int(dmg), "col": Color(1, 0.6, 0.4), "life": 1.0})
	p["spr"].react(-Vector3(Vector2(m["face"]).x, 0, Vector2(m["face"]).y), 0.3)
	if why != "":
		_say(why)

## thin air drains the suits (air left = start − rate × t); radiation builds a dose (dose = rate × t)
func _hazards(delta: float) -> void:
	for p in party:
		var m: Dictionary = p["m"]
		var rn: String = L["walk"].get(p["tile"], "")
		var hz: String = L["hazards"].get(rn, "")
		if hz != "" and not hazard_told.has(rn):
			hazard_told[rn] = true
			_tell_hazard(hz)
		match hz:
			"thin_air":
				if String(m["race"]) != "oort":
					m["air"] = maxf(0.0, float(m["air"]) - float(RuinRules.AIR_RATE["thin_air"]) * delta)
					if float(m["air"]) <= 0.0:
						m["hp"] = maxf(0.0, float(m["hp"]) - 5.0 * delta)
			"radiation":
				m["dose"] = float(m["dose"]) + RuinRules.DOSE_RATE * delta
				if float(m["dose"]) > RuinRules.DOSE_LIMIT:
					m["hp"] = maxf(0.0, float(m["hp"]) - 3.0 * delta)
			_:
				m["air"] = minf(RuinRules.SUIT_AIR_S, float(m["air"]) + 4.0 * delta)     # good air refills the suits

func _tell_hazard(hz: String) -> void:
	var tier := _tier()
	match hz:
		"thin_air":
			if tier == "support":
				_say("THIN AIR: suits on. The suit bars show how long the air lasts.")
			else:
				_say("THIN AIR: %d s of suit air, used at %d s per second while working: %d ÷ %d = %d s here." % [int(RuinRules.SUIT_AIR_S), int(RuinRules.AIR_RATE["thin_air"]), int(RuinRules.SUIT_AIR_S), int(RuinRules.AIR_RATE["thin_air"]), int(RuinRules.SUIT_AIR_S / RuinRules.AIR_RATE["thin_air"])])
		"radiation":
			if tier == "support":
				_say("RADIATION: don't stay long. The dose bar fills while you are here.")
			else:
				_say("RADIATION: %d mSv a second; the limit is %d mSv, so %d s is the most anyone should stay." % [int(RuinRules.DOSE_RATE), int(RuinRules.DOSE_LIMIT), int(RuinRules.DOSE_LIMIT / RuinRules.DOSE_RATE)])
		"flood":
			_say("FLOODED: wading at half speed.")

## traps: spotted within 2 tiles (then shown, and D disarms them); stepped on, they go off
func _traps(delta: float) -> void:
	for tl in L["traps"]:
		var tr: Dictionary = L["traps"][tl]
		if bool(tr["done"]):
			continue
		if not bool(tr["spotted"]):
			for p in party:
				if RuinGen.manhattan(p["tile"], tl) <= RuinRules.SPOT_TILES and fog.now.has(tl):
					tr["spotted"] = true
					_say("Trap spotted: %s. %s to disarm it." % [{"plate": "a pressure plate", "field": "an energy field (on 2 s, off 2 s)", "floor": "a weak floor"}[tr["kind"]], "Stand by it and press A" if Pad.on() else ("Stand by it and tap USE" if TouchPad.active else "Press F")])
					break
		for p in party:
			if Vector2i(p["tile"]) == tl and Vector2(p["pos"]).distance_to(Vector2(tl)) < 0.3:
				var r: Dictionary = RuinRules.trigger(tr, t)
				if not r.is_empty() and not p.has("trap_cd"):
					_hurt(p, float(r["dmg"]), String(r["msg"]))
					(p["m"] as Dictionary)["stun"] = float(r["stun"])
					p["trap_cd"] = 1.0
		_trap_mark(tl, tr)
	for p in party:
		if p.has("trap_cd"):
			p["trap_cd"] = float(p["trap_cd"]) - delta
			if float(p["trap_cd"]) <= 0.0:
				p.erase("trap_cd")
	if not disarm.is_empty():
		disarm["left"] = float(disarm["left"]) - delta
		if float(disarm["left"]) <= 0.0:
			var tr2: Dictionary = L["traps"][disarm["tile"]]
			tr2["done"] = true
			_trap_mark(disarm["tile"], tr2)
			_say("%s disarms the trap." % String((party[int(disarm["who"])]["m"] as Dictionary)["name"]))
			disarm = {}

## F (A on the controller): the nearest spotted trap within reach is disarmed (an engineer is quickest)
func disarm_nearest() -> void:
	var best := Vector2i(-99, -99)
	var bd := 99
	for tl in L["traps"]:
		var tr: Dictionary = L["traps"][tl]
		if bool(tr["spotted"]) and not bool(tr["done"]):
			var d := RuinGen.manhattan(party[0]["tile"], tl)
			if d < bd:
				bd = d
				best = tl
	if bd > 3:
		_say("No spotted trap within reach.")
		return
	var who := 0
	for k in party.size():
		if String((party[k]["m"] as Dictionary)["role"]) == "Engineering":
			who = k
	disarm = {"tile": best, "who": who, "left": 1.2 if who > 0 or String((party[0]["m"] as Dictionary)["role"]) == "Engineering" else 2.4}
	Tactics.push_ev(party[who]["m"], {"ev": "work", "s": float(disarm["left"]) + 0.2})
	_say("%s starts to disarm it…" % String((party[who]["m"] as Dictionary)["name"]))

func _trap_mark(tl: Vector2i, tr: Dictionary) -> void:
	if not bool(tr["spotted"]):
		return
	if not trap_nodes.has(tl):
		var mi := MeshInstance3D.new()
		if String(tr["kind"]) == "field":
			var bm := BoxMesh.new()
			bm.size = Vector3(Ship3D.TILE * 0.9, 1.8, 0.12)
			mi.mesh = bm
			mi.position = (deck as Node3D).tile3(Vector2(tl)) + Vector3(0, 0.9, 0)
		else:
			var qm := QuadMesh.new()
			qm.size = Vector2(1.2, 1.2)
			qm.orientation = PlaneMesh.FACE_Y
			mi.mesh = qm
			mi.position = (deck as Node3D).tile3(Vector2(tl)) + Vector3(0, 0.05, 0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.35, 0.2, 0.7)
		mi.material_override = m
		vp.add_child(mi)
		trap_nodes[tl] = mi
	var mi2: MeshInstance3D = trap_nodes[tl]
	if bool(tr["done"]):
		mi2.visible = false
	elif String(tr["kind"]) == "field":
		mi2.visible = RuinRules.field_on(t)
		(mi2.material_override as StandardMaterial3D).albedo_color = Color(0.5, 0.8, 1.0, 0.45)

## a glowing sill on every locked door: red while locked, green when open
func _lock_marks() -> void:
	for lk in L["locks"]:
		var a: Vector2i = lk["door"][0]
		var b: Vector2i = lk["door"][1]
		var mid: Vector3 = ((deck as Node3D).tile3(Vector2(a)) + (deck as Node3D).tile3(Vector2(b))) * 0.5
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.25, 0.12, 1.3) if a.x != b.x else Vector3(1.3, 0.12, 0.25)
		var m := _glow(Color(1.0, 0.25, 0.2), 1.6)
		bm.material = m
		mi.mesh = bm
		mi.position = mid + Vector3(0, 0.08, 0)
		vp.add_child(mi)
		lock_nodes.append([lk, m])

## every door slides open for whoever comes near (enemies too), unless it is locked or welded
func _doors(delta: float) -> void:
	var here: Array = []
	for u in party + foes:
		if not bool(u.get("fled", false)):
			here.append(u["pos"])
	ruin_doors.step(delta, here, fog.seen, {"walk": L["walk"], "dir": Vector2i(roundi(sin(yaw_i * PI * 0.5)), roundi(cos(yaw_i * PI * 0.5)))}, _door_state)

func _door_state(a: Vector2i, b: Vector2i) -> String:
	for lk in L["locks"]:
		if not bool(lk["open"]) and Vector2i(lk["door"][0]) in [a, b] and Vector2i(lk["door"][1]) in [a, b]:
			return "locked"
	for k in welds:
		if Vector2i(welds[k]["door"][0]) in [a, b] and Vector2i(welds[k]["door"][1]) in [a, b]:
			return "welded"
	return ""

func _door_sound(key: String, opening: bool) -> void:
	var d: Dictionary = ruin_doors.doors[key]
	if opening and briefed and (fog.now.has(d["a"]) or fog.now.has(d["b"])):
		Sound.play_gap("door", 0.4, -14.0)

## standing at a locked door: a key opens it, or the puzzle comes up
func _locks_near() -> void:
	for ln in lock_nodes:
		var lk: Dictionary = ln[0]
		var m: StandardMaterial3D = ln[1]
		var col := Color(0.35, 1.0, 0.5) if bool(lk["open"]) else Color(1.0, 0.25, 0.2)
		m.albedo_color = col
		m.emission = col
	for kk in L["keys"]:
		var key: Dictionary = L["keys"][kk]
		if not bool(key["taken"]):
			for p in party:
				if Vector2i(p["tile"]) == Vector2i(key["tile"]):
					key["taken"] = true
					keys_held.append(kk)
					_say("Found a key: a %s door-seal." % ("crystal" if kind == "forebear" else "keycard"))
	if not puzzle_lock.is_empty() or puzzle_wait > 0.0:
		return
	for lk in L["locks"]:
		if bool(lk["open"]):
			continue
		for p in party:
			if Vector2i(p["tile"]) == Vector2i(lk["door"][0]) and (p["path"] as Array).is_empty():
				if lk.has("key"):
					if keys_held.has(lk["key"]):
						RuinRules.open_lock(L, lk)
						_say("The key fits: the door opens.")
					elif not lk.has("told"):
						lk["told"] = true
						_say("Locked. The door wants a key: search the rooms you can reach.")
				elif not _threat_seen():               # not with something bearing down on them
					_open_puzzle(lk)
				return

func _open_puzzle(lk: Dictionary) -> void:
	puzzle_lock = lk
	_shut_puzzle()
	puzzle_lock = lk
	var pz: Dictionary = lk["puzzle"]
	var pp := PuzzlePanel.new()
	pp.setup(String(pz["kind"]), DoorPuzzles.level_for(_tier(), int(pz["nth"])), int(pz["seed"]), kind, _tier())
	if String(pz["kind"]) == "glyphs":              # the door speaks the same signs as the walls: into the notebook
		var b: Dictionary = GameState.story.signs
		SignBook.see(b, (pp.s["shown"] as Array).map(func(c): return "d%d,%d,%d" % [c[0], int(c[1]) + 1, c[2]]))
		pp.known = b["known"]
	pp.solved.connect(_puzzle_done)
	pp.closed.connect(func():
		_shut_puzzle()
		puzzle_wait = 3.0)                    # step away; it comes up again when you stand there
	add_child(pp)
	puzzle_box = pp

func _shut_puzzle() -> void:
	puzzle_lock = {}
	if puzzle_box:
		puzzle_box.queue_free()
		puzzle_box = null

## solved: the door opens; with no hints there was something behind the panel worth having
const CLEAN_MU := 75.0
func _puzzle_done(clean: bool) -> void:
	RuinRules.open_lock(L, puzzle_lock)
	_shut_puzzle()
	Sound.play("door", -4.0)
	_say("The door grinds open." if not clean else "The door grinds open. Solved without a hint: %d MU of old coin behind the panel." % int(CLEAN_MU))
	if clean and GameState.ship:
		GameState.ship.credits += CLEAN_MU

## how far this ruin is from Sol (ly): the further out, the tougher the guardians
func _dist_from_sol() -> float:
	if params.has("dist_ly"):
		return float(params["dist_ly"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ruinly="):
			return float(a.substr(9))
	if GameState.galaxy and GameState.galaxy.chart and GameState.ship:
		return float(GameState.galaxy.chart.dist_ly("sol", String(GameState.ship.star)))
	return 8.0

# --- step 10: briefing, darkness, the motion tracker, welded doors ----------------------------------
## the short briefing before going in (Myth): what we are here for and what is known
func _brief() -> void:
	if GameState.test_mode("--ruintest"):
		briefed = true
		return
	var most := squad_max()
	var order: Array = range(1, party.size())      # the first to lead; where something moves, the fighters come before the officers
	if not foes.is_empty():
		order.sort_custom(func(a, b): return int(String(party[a]["m"]["role"]) == "Fighter") * 100 - a > int(String(party[b]["m"]["role"]) == "Fighter") * 100 - b)
	for k in order.slice(most - 1):
		left_behind[k] = true
	var v := VBoxContainer.new()
	v.add_child(UI.label("BRIEFING — %s ruins, %s" % [kind.capitalize(), world.replace("_", " ")], UI.GOLD, 11))
	var lines: Array = [
		"Objective: reach the heart of the ruin (the deepest room), take what it holds, and get back to the entrance." if not station else "Objective: take the lifts down to the gate's core and free it from what holds it shut.",
		"Known: the entrance. Scans suggest about %d rooms. Sensors: %s." % [L["rooms"].size(), "MOVEMENT deeper in (%s)" % ("guardian machines" if kind == "forebear" else "scavengers") if not foes.is_empty() else "nothing moving"],
		"It is dark in there: the torches light the way, and the gold arrow points to the nearest place nobody has looked. Traps show within 2 squares.",
				("Left stick walks, right stick aims, RB shoots, LT / RT turn the view, D-pad left and right change person, A uses what is there. Start: every command." if Pad.on() else "W A S D (or hold on the floor) walks. In a fight hold the button to aim and shoot, from behind the low walls. EXIT brings everyone back."),
	]
	if station:
		lines = WarpStation.BRIEF + lines
	for l in lines:
		var lb := UI.label(String(l), UI.CREAM, 9)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD
		lb.custom_minimum_size = Vector2(440, 0)
		v.add_child(lb)
	# the squad (X-COM): everyone fit is picked; click a name to leave them on the rover
	v.add_child(UI.label("This ruin takes %d. You have %d fit: pick who goes in." % [most, party.size()], UI.GOLD, 9))
	var row := HFlowContainer.new()
	row.custom_minimum_size = Vector2(440, 0)
	for k in party.size():
		var b: Button = UI.button("", func(): pass, 100)
		b.pressed.connect(_toggle_pick.bind(k, b))
		_pick_label(k, b)
		row.add_child(b)
	v.add_child(row)
	v.add_child(UI.button("BEGIN", begin, 90))
	var pc := PanelContainer.new()
	pc.add_child(v)
	pc.position = Vector2(80, 60)
	pc.add_to_group("pad_menu")
	add_child(pc)
	briefing = pc

## how many this ruin takes: 2 near home, 3 further out or somewhere big, 4 in the hard ones and the Sol gate
func squad_max() -> int:
	if station:
		return MAX_SQUAD
	var base: Dictionary = params.get("carry", {})
	if not base.is_empty():
		return clampi(base.size(), 1, MAX_SQUAD)         # whoever came in goes on down
	return clampi(2 + RuinRules.danger_band(_dist_from_sol()) + (1 if int(params.get("rooms", 12)) >= 15 else 0), 2, MAX_SQUAD)

var left_behind := {}                         # party index -> true: not picked in the briefing

func _pick_label(k: int, b: Button) -> void:
	var m: Dictionary = party[k]["m"]
	var role := String(m.get("role", ""))
	b.text = ("✗ " if left_behind.has(k) else "✓ ") + String(m["name"]) + (" (fighter)" if role == "Fighter" else "")

func _toggle_pick(k: int, b: Button) -> void:
	if left_behind.has(k):
		if party.size() - left_behind.size() >= squad_max():      # full: the last one picked makes room
			for j in range(party.size() - 1, -1, -1):
				if not left_behind.has(j) and j != k:
					left_behind[j] = true
					_pick_label(j, b.get_parent().get_child(j))
					break
		left_behind.erase(k)
	elif party.size() - left_behind.size() > 1:
		left_behind[k] = true
	_pick_label(k, b)

func begin() -> void:
	briefed = true
	if briefing:
		briefing.queue_free()
		briefing = null
	# those left behind wait on the rover
	var keys: Array = left_behind.keys()
	keys.sort()
	keys.reverse()
	for k in keys:
		var gone: Dictionary = party[k]["m"]
		fighters = fighters.filter(func(x): return not is_same(x, gone))
		(party[k]["spr"] as Node3D).queue_free()
		for lt in torches[k]:
			(lt as Node3D).queue_free()
		party.remove_at(k)
		torches.remove_at(k)
	left_behind.clear()
	if not keys.is_empty():
		_look()
	if not GameState.test_mode("--ruintest") and int(GameState.ship.kit.get("medkit", 0)) < 2:
		GameState.ship.kit["medkit"] = 2                  # nobody goes in without: the rover carries two
		_say("Two medkits packed from the rover.")
	if sel < 0 and not GameState.test_mode("--ruintest") and not "--ruindemo" in OS.get_cmdline_user_args():
		drive.pick(0)                                 # somebody is always in your hands

## each of the party carries a torch (a cone where they face) and a small helmet light
func _make_torches() -> void:
	for p in party:
		var sp := SpotLight3D.new()
		sp.spot_range = 10.0
		sp.spot_angle = 30.0
		sp.light_energy = 3.0
		sp.light_color = Color(1.0, 0.95, 0.8)
		sp.shadow_enabled = false
		vp.add_child(sp)
		var om := OmniLight3D.new()
		om.omni_range = 2.6
		om.light_energy = 0.7
		om.light_color = Color(0.85, 0.9, 1.0)
		vp.add_child(om)
		om.visible = not (OS.has_feature("mobile") or OS.has_feature("web"))    # phones: the torch cones only (fewer real lights)
		torches.append([sp, om])

func _torches() -> void:
	for k in party.size():
		var p: Dictionary = party[k]
		var m: Dictionary = p["m"]
		var at: Vector3 = (p["spr"] as Node3D).position
		var f := Vector2(m["face"])
		var sp: SpotLight3D = torches[k][0]
		var om: OmniLight3D = torches[k][1]
		var on: bool = float(m["hp"]) > 0.0
		sp.visible = on
		sp.position = at + Vector3(0, 1.5, 0)
		var aim := at + Vector3(f.x, 0, f.y) * 4.0 + Vector3(0, 0.2, 0)
		if aim.distance_to(sp.position) > 0.1:
			sp.look_at(aim, Vector3.UP)
		om.position = at + Vector3(0, 2.0, 0)

## the motion tracker (Aliens): contacts that move, through walls, up to 30 m; pings quicken as they close;
## the callout gives the time to contact = distance ÷ closing speed
func _tracker(delta: float) -> void:
	track_sweep = fposmod(track_sweep + delta * 2.4, TAU)
	if foes.is_empty() or party.is_empty():
		return
	var me: Vector2 = drive.me()["pos"]
	var nearest := -1
	var nd := INF
	for k in foes.size():
		var f: Dictionary = foes[k]
		var m: Dictionary = f["m"]
		var moving := not (f["path"] as Array).is_empty()
		var d := Vector2(f["pos"]).distance_to(me) * RuinGen.TILE_M
		if float(m["hp"]) <= 0.0 or d > Tactics.TRACKER_M or not (moving or bool(f["aggro"])):
			track.erase(k)
			continue
		var tr: Dictionary = track.get(k, {"d": d, "v": 0.0, "ping": 0.0})
		var v_now := (float(tr["d"]) - d) / maxf(delta, 0.001)
		tr["v"] = lerpf(float(tr["v"]), v_now, 1.0 - exp(-delta * 3.0))
		tr["d"] = d
		tr["ping"] = float(tr["ping"]) - delta
		if float(tr["ping"]) <= 0.0:
			tr["ping"] = Tactics.ping_period(d)
			if k == nearest or nearest < 0:
				Sound.play("click", -18.0)
		track[k] = tr
		if d < nd:
			nd = d
			nearest = k
	if nearest >= 0 and t - callout_t > 3.5:
		var tr2: Dictionary = track[nearest]
		var v := float(tr2["v"])
		if v > 0.3:
			callout_t = t
			var ttc := Tactics.time_to_contact(nd, v)
			match _tier():
				"support": _say("Movement! %d m and closing." % int(nd))
				"stretch": _say("Movement! %d m, closing at %.1f m/s: t = d ÷ v = %d ÷ %.1f = %.0f s." % [int(nd), v, int(nd), v, ttc])
				_: _say("Movement! %d m and closing at %.1f m/s — contact in about %.0f s." % [int(nd), v, ttc])

func _draw_tracker() -> void:
	if foes.is_empty():
		return
	var c := Vector2(VIEW.end.x - 46, VIEW.end.y - 46) if not TouchPad.active else Vector2(244, VIEW.position.y + 46)      # a phone has SHOOT there
	var r := 38.0
	overlay.draw_circle(c, r, Color(0.02, 0.08, 0.05, 0.8))
	overlay.draw_arc(c, r, 0, TAU, 40, Color(0.3, 1.0, 0.5, 0.8), 1.5, true)
	overlay.draw_arc(c, r * 0.5, 0, TAU, 30, Color(0.3, 1.0, 0.5, 0.3), 1.0, true)
	overlay.draw_line(c, c + Vector2(cos(track_sweep), sin(track_sweep)) * r, Color(0.3, 1.0, 0.5, 0.5), 1.0)
	var me: Vector2 = drive.me()["pos"]
	var yr := deg_to_rad(yaw)
	for k in track:
		var f: Dictionary = foes[k]
		var rel: Vector2 = (Vector2(f["pos"]) - me) * RuinGen.TILE_M / Tactics.TRACKER_M * r
		rel = rel.rotated(yr)                      # turn with the camera: up on the tracker is up on screen
		var tr: Dictionary = track[k]
		var blink := clampf(1.0 - float(tr["ping"]) / maxf(0.01, Tactics.ping_period(float(tr["d"]))), 0.0, 1.0)
		overlay.draw_circle(c + rel, 2.5 + 2.0 * (1.0 - blink), Color(0.5, 1.0, 0.6, 1.0 - blink * 0.6))
	var font := get_theme_default_font()
	var near := INF
	for k in track:
		near = minf(near, float(track[k]["d"]))
	overlay.draw_string(font, c + Vector2(-r, r + 9), "TRACKER" + ("  %d m" % int(near) if near < INF else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(0.5, 1.0, 0.6))

## V: weld the door nearest the leader (within 2 squares) shut, or cut a weld of ours open again
func weld_nearest() -> void:
	var me: Vector2i = party[0]["tile"]
	var best: Array = []
	var bd := 3
	for dr in L["doors"]:
		var locked := false
		for lk in L["locks"]:
			if not bool(lk["open"]) and ((lk["door"][0] == dr[0] and lk["door"][1] == dr[1]) or (lk["door"][0] == dr[1] and lk["door"][1] == dr[0])):
				locked = true
		if locked:
			continue
		var d := mini(RuinGen.manhattan(me, dr[0]), RuinGen.manhattan(me, dr[1]))
		if d < bd:
			bd = d
			best = dr
	if best.is_empty():
		_say("No door within 2 squares to weld.")
		return
	var key := "%d,%d|%d,%d" % [best[0].x, best[0].y, best[1].x, best[1].y]
	if welds.has(key):
		_unweld(key)
		_say("Weld cut open again.")
		return
	welds[key] = {"door": best, "hp": Tactics.WELD_STRENGTH, "cutter": -1}
	(L["adj"][best[0]] as Array).erase(best[1])
	(L["adj"][best[1]] as Array).erase(best[0])
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.3, 1.4, 1.4) if best[0].x != best[1].x else Vector3(1.4, 1.4, 0.3)
	bm.material = _glow(Color(1.0, 0.55, 0.2), 1.4)
	mi.mesh = bm
	mi.position = ((deck as Node3D).tile3(Vector2(best[0])) + (deck as Node3D).tile3(Vector2(best[1]))) * 0.5 + Vector3(0, 0.7, 0)
	vp.add_child(mi)
	weld_marks[key] = mi
	Tactics.push_ev(party[0]["m"], {"ev": "work", "s": 1.6})
	_say("Door welded shut: strength %d. A guardian cuts %d a second: %d ÷ %d = %d s to get through." % [int(Tactics.WELD_STRENGTH), int(Tactics.CUT_RATE["guardian"]), int(Tactics.WELD_STRENGTH), int(Tactics.CUT_RATE["guardian"]), int(Tactics.cut_time(Tactics.WELD_STRENGTH, Tactics.CUT_RATE["guardian"]))])

func _unweld(key: String) -> void:
	var w: Dictionary = welds[key]
	var a: Vector2i = w["door"][0]
	var b: Vector2i = w["door"][1]
	if not (L["adj"][a] as Array).has(b):
		L["adj"][a].append(b)
	if not (L["adj"][b] as Array).has(a):
		L["adj"][b].append(a)
	welds.erase(key)
	if weld_marks.has(key):
		(weld_marks[key] as Node3D).queue_free()
		weld_marks.erase(key)

## hostiles who cannot reach the party go to a welded door and cut it (strength ÷ rate seconds)
func _cutting(delta: float) -> void:
	for key in welds.keys():
		var w: Dictionary = welds[key]
		var cutting := false
		for k in foes.size():
			var f: Dictionary = foes[k]
			var m: Dictionary = f["m"]
			if float(m["hp"]) <= 0.0 or not bool(f["aggro"]):
				continue
			var at_door := Vector2i(f["tile"]) == Vector2i(w["door"][0]) or Vector2i(f["tile"]) == Vector2i(w["door"][1])
			if at_door:
				cutting = true
				if int(w["cutter"]) != k:
					w["cutter"] = k
					var rate: float = Tactics.CUT_RATE.get(String(L["foes"][int(f["i"])]["kind"]) if int(f["i"]) >= 0 else "scavenger", 4.0)
					_say("%s is cutting through the weld: %d ÷ %d = %d s." % [m["name"], int(w["hp"]), int(rate), int(Tactics.cut_time(float(w["hp"]), rate))])
				w["hp"] = float(w["hp"]) - float(Tactics.CUT_RATE.get(String(L["foes"][int(f["i"])]["kind"]) if int(f["i"]) >= 0 else "scavenger", 4.0)) * delta
			elif (f["path"] as Array).is_empty():
				# no way to the party: go to whichever side of the weld they can reach
				for side_t in w["door"]:
					var pth: Array = RuinGen.path(L, f["tile"], side_t)
					if not pth.is_empty():
						f["path"] = pth
						break
		if weld_marks.has(key):
			(weld_marks[key] as MeshInstance3D).scale = Vector3.ONE * clampf(float(w["hp"]) / Tactics.WELD_STRENGTH, 0.15, 1.0)
		if float(w["hp"]) <= 0.0:
			_unweld(key)
			_say("They're through the door!")

# --- step 11: sentries, grenades and vents ---------------------------------------------------------
## the world's surface gravity (m/s²): a grenade flies much further on a small moon
func _gravity() -> float:
	if params.has("g"):
		return float(params["g"]) * 9.81
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ruing="):
			return float(a.substr(8)) * 9.81
	if GameState.galaxy and GameState.ship:
		var b: Dictionary = GameState.galaxy.body(String(GameState.ship.location))
		if b.has("g"):
			return float(b["g"]) * 9.81
	return 9.81

## G: throw a grenade at a tile. The angle comes from R = v² sin 2θ ÷ g; it flies a real arc;
## the blast hurts everyone near it, friend or foe, and knocks them back
func throw_at(tile: Vector2i) -> void:
	if grenades_left <= 0:
		_say("No grenades left.")
		return
	if not L["walk"].has(tile):
		return
	var from: Vector2 = party[0]["pos"]
	var R := Vector2(tile).distance_to(from) * RuinGen.TILE_M
	var th := Tactics.throw_angle(R, Tactics.THROW_V, g_ms2)
	if th < 0.0:
		_say("Out of reach: the furthest throw here is v² ÷ g = %d² ÷ %.1f = %.0f m." % [int(Tactics.THROW_V), g_ms2, Tactics.max_range(Tactics.THROW_V, g_ms2)])
		return
	grenades_left -= 1
	Tactics.push_ev(party[0]["m"], {"ev": "throw", "from": 0.7})
	if from.distance_to(Vector2(tile)) > 0.1:
		(party[0]["m"] as Dictionary)["face"] = (Vector2(tile) - from).normalized()
	var v := Tactics.THROW_V
	var vx := v * cos(deg_to_rad(th))
	var vy := v * sin(deg_to_rad(th))
	var T := R / maxf(0.01, vx)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.3
	sm.material = _glow(Color(1.0, 0.6, 0.2), 1.5)
	mi.mesh = sm
	vp.add_child(mi)
	var a3: Vector3 = (deck as Node3D).tile3(from) + Vector3(0, 1.4, 0)
	var b3: Vector3 = (deck as Node3D).tile3(Vector2(tile))
	throws.append({"node": mi, "a": a3, "b": b3, "t": 0.0, "T": T, "vy": vy, "tile": tile})
	match _tier():
		"support": _say("Grenade away! (%d left)" % grenades_left)
		"stretch": _say("Grenade: R = %.0f m, sin 2θ = R g ÷ v² = %.0f × %.1f ÷ %d² → θ = %.0f°, flight %.1f s. (%d left)" % [R, R, g_ms2, int(v), th, T, grenades_left])
		_: _say("Grenade at %.0f m: thrown at %.0f° (R = v² sin 2θ ÷ g). %d left." % [R, th, grenades_left])

func _step_throws(delta: float) -> void:
	for th in throws:
		th["t"] = float(th["t"]) + delta
		var k := clampf(float(th["t"]) / float(th["T"]), 0.0, 1.0)
		var tt: float = th["t"]
		var p: Vector3 = Vector3(th["a"]).lerp(th["b"], k)
		p.y = Vector3(th["a"]).y * (1.0 - k) + float(th["vy"]) * tt - 0.5 * g_ms2 * tt * tt
		p.y = maxf(p.y, 0.15)
		(th["node"] as Node3D).position = p
		if k >= 1.0:
			(th["node"] as Node3D).queue_free()
			_blast(th["tile"])
	throws = throws.filter(func(th): return float(th["t"]) < float(th["T"]))
	for d in debris:
		d["v"] = Vector3(d["v"]) + Vector3(0, -g_ms2, 0) * delta
		(d["node"] as Node3D).position += Vector3(d["v"]) * delta
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0 or (d["node"] as Node3D).position.y < 0.0:
			(d["node"] as Node3D).queue_free()
			d["life"] = 0.0
	debris = debris.filter(func(d): return float(d["life"]) > 0.0)

func _blast(tile: Vector2i) -> void:
	var c: Vector3 = (deck as Node3D).tile3(Vector2(tile))
	Sound.play("explosion", -6.0)
	var hit := 0
	var friends := 0
	var units: Array = []
	for p in party:
		units.append(p)
	for f in foes:
		units.append(f)
	for u in units:
		var m: Dictionary = u["m"]
		if float(m["hp"]) <= 0.0:
			continue
		var d := Vector2(u["pos"]).distance_to(Vector2(tile))
		var dmg := Tactics.blast(d)
		if dmg <= 0.0:
			continue
		m["hp"] = maxf(0.0, float(m["hp"]) - dmg)
		m["stun"] = maxf(float(m.get("stun", 0.0)), 0.6)
		var away: Vector3 = (u["spr"] as Node3D).position - c
		u["spr"].react(away if away.length() > 0.05 else Vector3(1, 0, 0), 0.6)
		pops.append({"at": (u["spr"] as Node3D).position + Vector3(0, 2.4, 0), "text": "-%d" % int(dmg), "col": Color(1, 0.7, 0.3), "life": 1.2})
		if int(m["team"]) == 0:
			friends += 1
		else:
			hit += 1
			u["aggro"] = true
	# debris: chunks flung out on real arcs
	for k in 14:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, 0.12)
		bm.material = _glow(Color(1.0, 0.75, 0.35), 2.5) if k % 3 == 0 else _glow(Color(0.45, 0.45, 0.5), 0.2)
		mi.mesh = bm
		mi.position = c + Vector3(0, 0.3, 0)
		vp.add_child(mi)
		var an := TAU * k / 14.0
		debris.append({"node": mi, "v": Vector3(cos(an) * randf_range(2, 5), randf_range(3, 7), sin(an) * randf_range(2, 5)), "life": 1.5})
	_say("BOOM — %d hostile%s hit%s." % [hit, "" if hit == 1 else "s", (" — and %d of ours (friendly fire!)" % friends) if friends > 0 else ""])

## C: set a sentry gun down where the leader stands: it fires at hostiles it can see until its rounds run out
func deploy_sentry() -> void:
	if not sentry.is_empty():
		_say("The sentry is already set up (%d rounds left)." % int(sentry["rounds"]))
		return
	var tl: Vector2i = party[0]["tile"]
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = 0.35
	cm.height = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.5, 0.55)
	cm.material = mat
	mi.mesh = cm
	mi.position = (deck as Node3D).tile3(Vector2(tl)) + Vector3(0.6, 0.45, 0.4)
	vp.add_child(mi)
	sentry = {"tile": tl, "rounds": float(Tactics.SENTRY_ROUNDS), "cd": 0.0, "node": mi}
	_say("Sentry up: %d rounds at %d a second = %d s of cover." % [Tactics.SENTRY_ROUNDS, int(Tactics.SENTRY_RATE), int(Tactics.sentry_seconds(Tactics.SENTRY_ROUNDS, Tactics.SENTRY_RATE))])

func _step_sentry(delta: float) -> void:
	if sentry.is_empty() or float(sentry["rounds"]) <= 0.0:
		return
	sentry["cd"] = float(sentry["cd"]) - delta
	if float(sentry["cd"]) > 0.0:
		return
	var best := -1
	var bd := INF
	for k in foes.size():
		var f: Dictionary = foes[k]
		if float((f["m"] as Dictionary)["hp"]) <= 0.0:
			continue
		var d := Vector2(f["pos"]).distance_to(Vector2(sentry["tile"]))
		if d < bd and _sees(sentry["tile"], f["tile"], Tactics.SENTRY_RANGE):
			bd = d
			best = k
	if best < 0:
		return
	sentry["cd"] = 1.0 / Tactics.SENTRY_RATE
	sentry["rounds"] = float(sentry["rounds"]) - 1.0
	var fm: Dictionary = foes[best]["m"]
	fm["hp"] = maxf(0.0, float(fm["hp"]) - Tactics.SENTRY_DMG)
	foes[best]["aggro"] = true
	_bolt((sentry["node"] as Node3D).position + Vector3(0, 0.3, 0), foes[best]["spr"].chest(), Color(1.0, 0.95, 0.6))
	if float(fm["hp"]) <= 0.0:
		_say("The sentry drops %s." % fm["name"])
	if float(sentry["rounds"]) <= 0.0:
		_say("Sentry: out of rounds.")

## vents: once the pack is roused, small swarmers crawl out every few seconds (at most four)
func _vents(delta: float) -> void:
	if (L.get("vents", []) as Array).is_empty() or swarmers >= 4:
		return
	var roused := false
	for f in foes:
		if bool(f["aggro"]) and float((f["m"] as Dictionary)["hp"]) > 0.0:
			roused = true
	if not roused:
		return
	swarm_t -= delta
	if swarm_t > 0.0:
		return
	swarm_t = 6.0
	var tl: Vector2i = L["vents"][0]
	var m := {"name": "Swarmer %d" % (swarmers + 1), "team": 1, "race": "krellid", "sex": "x", "role": "boarder", "hp": 30.0,
		"col": Color(0.6, 0.5, 0.3), "face": Vector2(1, 0), "path": [], "act": "", "stun": 0.0, "stance": "attack", "ship": 0, "move": 0.0,
		"gear": Gear.default_gear()}
	m["st"] = Gear.stats(m["gear"], "krellid")
	var spr := PixelSprite3D.new()
	spr.setup(m, {"skin": Color(0.6, 0.55, 0.3), "hair": Color(0.2, 0.2, 0.2), "uniform": m["col"], "trim": Color(0.2, 0.15, 0.1), "feature": Color(0.8, 0.7, 0.4)})
	spr.scale = Vector3.ONE * 0.7
	vp.add_child(spr)
	foes.append({"m": m, "spr": spr, "tile": tl, "pos": Vector2(tl), "path": [], "aggro": true, "repath": 0.0, "i": -1, "swarm": true})
	fighters.append(m)
	swarmers += 1
	if swarmers == 1:
		_say("Something is coming through the vents!")

# --- step 12: high ground, loot colours, lifts to deeper levels, veterancy --------------------------
func _h(tl) -> float:
	return float(L.get("high", {}).get(Vector2i(tl), 0.0))

func party_up() -> int:
	var n := 0
	for p in party:
		if float((p["m"] as Dictionary)["hp"]) > 0.0:
			n += 1
	return n

var cache_nodes: Array = []
var lift_node: Node3D
func _extras_marks() -> void:
	for tl in L["high"]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(Ship3D.TILE, float(L["high"][tl]), Ship3D.TILE)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.32, 0.34, 0.4) if kind == "federation" else Color(0.3, 0.42, 0.45)
		bm.material = m
		mi.mesh = bm
		mi.position = (deck as Node3D).tile3(Vector2(tl)) + Vector3(0, float(L["high"][tl]) * 0.5, 0)
		vp.add_child(mi)
	var taken: Array = (GameState.story.ruins.get(save_key, {}) as Dictionary).get("caches", []) if GameState.story else []
	for k in L["caches"].size():
		var c: Dictionary = L["caches"][k]
		if taken.has(k):
			c["taken"] = true
		var col: Color = RuinRules.RARITY[int(c["rarity"])][2]
		var mi2 := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(0.5, 0.35, 0.4)
		bm2.material = _glow(col, 1.2)
		mi2.mesh = bm2
		mi2.position = (deck as Node3D).tile3(Vector2(c["tile"])) + Vector3(0, 0.2 + _h(c["tile"]), 0)
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.08
		cm.bottom_radius = 0.2
		cm.height = 2.4
		var bmat := _glow(col, 1.0)
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.albedo_color = Color(col, 0.35)
		cm.material = bmat
		beam.mesh = cm
		beam.position = Vector3(0, 1.2, 0)
		mi2.add_child(beam)
		mi2.visible = not bool(c["taken"])
		vp.add_child(mi2)
		cache_nodes.append(mi2)
		if stone:
			bm2.size = Vector3(0.01, 0.01, 0.01)              # the chest (or, rare, a sarcophagus) stands in for the box
			RuinStone.prop(mi2, RuinStone.SARCO if int(c["rarity"]) > 0 else RuinStone.CHEST, Vector3(0, -0.2, 0), PixelSprite3D._blob())
	if not L["lift"].is_empty():
		var lm := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.55
		tm.outer_radius = 0.75
		tm.material = _glow(Color(0.4, 0.6, 1.0), 2.0)
		lm.mesh = tm
		lm.position = (deck as Node3D).tile3(Vector2(L["lift"]["tile"])) + Vector3(0, 0.08, 0)
		vp.add_child(lm)
		lift_node = lm

func _caches_taken() -> Array:
	var out: Array = []
	for k in L.get("caches", []).size():
		if bool(L["caches"][k]["taken"]):
			out.append(k)
	return out

## loot: walk onto a cache to take it; its colour says how rare (value × rarity)
func _extras() -> void:
	for k in L["caches"].size():
		var c: Dictionary = L["caches"][k]
		if bool(c["taken"]):
			continue
		for p in party:
			if Vector2i(p["tile"]) == Vector2i(c["tile"]):
				c["taken"] = true
				(cache_nodes[k] as Node3D).visible = false
				var r: int = c["rarity"]
				var v := RuinRules.cache_value(r)
				GameState.ship.credits += v
				_say("%s cache: %s" % [String(RuinRules.RARITY[r][0]).capitalize(), "%d MU." % int(v) if r == 0 else "%d × %d = %d MU." % [int(RuinRules.CACHE_MU), int(RuinRules.RARITY[r][1]), int(v)]])
				if hash("%s|kit|%d" % [save_key, k]) % 2 == 0:
					_medkit(p)
				# rare caches always hold a piece of gear, common ones about one time in three
				if r > 0 or hash("%s|cache|%d" % [save_key, k]) % 3 == 0:
					_found(mini(4, r + 1) if r > 0 else 0, k)
				_save_state()
				break
	if lift_node:
		lift_node.rotation.y += 0.02
		lift_node.visible = not _guarded()

## a medkit turns up (B or H uses one)
func _medkit(at: Dictionary) -> void:
	GameState.ship.kit["medkit"] = int(GameState.ship.kit.get("medkit", 0)) + 1
	_say("Found a medkit: %d now." % int(GameState.ship.kit["medkit"]))
	pops.append({"at": (at["spr"] as Node3D).position + Vector3(0, 2.0, 0), "text": "+1 medkit", "col": Color(0.5, 1.0, 0.6), "life": 1.6})

## a piece of gear turns up: into the ship's locker, with a card to show it
func _found(least: int, salt: int) -> void:
	if GameState.ship == null:
		return
	var lr := RandomNumberGenerator.new()
	lr.seed = hash("%s|loot|%d" % [save_key, salt])
	var id := Gear.roll(lr, GameState.ship.loot_level(int(_dist_from_sol() / 4.0)), 0.2, least)
	GameState.ship.add_loot(id)
	_say("Found: %s (%s)." % [Gear.item(id)["name"], String(Gear.rarity(Gear.rarity_of(id))["name"]).to_lower()])
	if not GameState.test_mode("--ruintest"):
		LootCard.show_on(self, [id])

## L (or standing on the lift): down a level, where it is as hard as 3 ly further out from Sol
func take_lift() -> void:
	if L["lift"].is_empty():
		_say("This is the deepest level.")
		return
	if _guarded():
		_say("The guardians stand between you and the lift.")
		return
	var on := false
	for p in party:
		if RuinGen.manhattan(p["tile"], L["lift"]["tile"]) <= 1:
			on = true
	if not on:
		go_to(L["lift"]["tile"])
		set_meta("lift_wanted", true)
		return
	if station and int(L["lift"]["to"]) >= 3:
		_to_warp_core()
		return
	_say("The lift grinds down to level %d. Deeper is harder." % int(L["lift"]["to"]))
	_save_state()
	_veterancy()
	_go_level(int(L["lift"]["to"]), "")

## Pluto: the second level's lift goes down to the warp core, where the warden waits (src/scenes/WarpCore.gd)
func _to_warp_core() -> void:
	_say("The lift grinds down into the warp core.")
	_save_state()
	_veterancy()
	leaving = true
	var keep: Dictionary = GameState.ctx.get("ruin_return", {})
	var carry := {}
	for p in party:
		var m: Dictionary = p["m"]
		carry[String(m["name"])] = {"hp": 0.0 if bool(m.get("downed", false)) else float(m["hp"]), "dead": m.get("dead", false)}
	GameState.ctx = {"warp_core": {"carry": carry, "ruin": {"world": world, "kind": kind, "rooms": int(params.get("rooms", 10)),
		"theme": params.get("theme", ""), "gen": params.get("gen", ""), "dist_ly": _dist_from_sol(), "g": g_ms2 / 9.81}}}
	if not keep.is_empty():
		GameState.ctx["ruin_return"] = keep
	GameState.goto("WarpCore")

func _go_level(n: int, arrive: String) -> void:
	leaving = true
	var keep: Dictionary = GameState.ctx.get("ruin_return", {})
	GameState.ctx = {"ruin": {"world": world, "kind": kind, "rooms": int(params.get("rooms", 12)), "level": n, "arrive": arrive,
		"dist_ly": _dist_from_sol() if not params.has("dist_ly") else float(params["dist_ly"]), "g": g_ms2 / 9.81, "clue": params.get("clue", ""),
		"gen": params.get("gen", ""), "theme": params.get("theme", "")}}
	if not keep.is_empty():
		GameState.ctx["ruin_return"] = keep
	var carry := {}                                   # health and the downed go down (or up) the lift with them
	for p in party:
		var m: Dictionary = p["m"]
		carry[String(m["name"])] = {"hp": m["hp"], "downed": m.get("downed", false), "bleed": m.get("bleed", 0.0), "bleed0": m.get("bleed0", 0.0),
			"stab_t": m.get("stab_t", 0.0), "stable": m.get("stable", false), "dead": m.get("dead", false)}
	(GameState.ctx["ruin"] as Dictionary)["carry"] = carry
	GameState.goto("RuinExplore")

# --- X-COM casualties: downed, bleeding out, stabilised, killed ------------------------------------
## at 0 health one of ours falls and the bleed-out clock starts; a squadmate beside them for 3 s saves them
func _casualties(delta: float) -> void:
	var tr := Downed.tier()
	for p in party:
		var m: Dictionary = p["m"]
		if float(m["hp"]) <= 0.0 and not bool(m.get("downed", false)):
			Downed.fall(m, tr)
			p["path"] = []
			m["path"] = []
			_say("%s is down! %s" % [m["name"], "Get someone beside them for %d s." % int(Downed.STAB_S) if not is_inf(float(m["bleed"])) else "They will be carried out."])
			_auto_pause("%s is down" % m["name"])
		if not bool(m.get("downed", false)):
			continue
		match Downed.step(m, delta, _nearest_up(p) if not is_inf(float(m["bleed"])) else INF):
			"stable":
				_say("%s is stable: down, but they will live." % m["name"])
			"dead":
				_say("%s has bled out." % m["name"])

## how far (tiles) the nearest squadmate still standing is from this one
func _nearest_up(p: Dictionary) -> float:
	var best := INF
	for q in party:
		if is_same(q, p) or float((q["m"] as Dictionary)["hp"]) <= 0.0:
			continue
		best = minf(best, Vector2(q["pos"]).distance_to(Vector2(p["pos"])))
	return best

## leaving: the squad report (who is fine, wounded and for how long, or killed), written to the roster.
## Returns true when there is nothing to show (everyone fine) or the report has been read.
var report_rows: Array = []
var report_box: Control
func _squad_report() -> bool:
	if not report_rows.is_empty():
		return true
	var entries: Array = []
	var all_down := party_up() == 0
	for p in party:
		var m: Dictionary = p["m"]
		if all_down and bool(m.get("downed", false)) and not bool(m.get("dead", false)):
			m["stable"] = true                         # carried out by the rover crew
		entries.append({"m": m, "src": p.get("src", {}), "hp_max": float(m.get("hp_max", 100.0)), "role": String(m.get("role", ""))})
	report_rows = Downed.write_back(entries, Downed.tier())
	GameState.ctx["squad_report"] = report_rows
	var hurt := false
	for r in report_rows:
		if String(r["result"]) != "ok":
			hurt = true
	if not (hurt or D20.rolled()) or GameState.test_mode("--ruintest"):      # after a fight there is always a report
		return true
	var v := VBoxContainer.new()
	v.add_child(UI.label("SQUAD REPORT", UI.GOLD, 11))
	for r in report_rows:
		var res := String(r["result"])
		var txt := "%s — %s" % [r["name"], {"ok": "fit", "wounded": "wounded", "killed": "killed in action"}.get(res, res)]
		if res == "wounded" and float(r["days"]) > 0.0:
			txt += " (medbay %.0f days)" % float(r["days"])
		v.add_child(UI.label(txt, UI.DANGER if res == "killed" else (UI.GOLD if res == "wounded" else UI.CREAM), 9))
	var foot := [UI.button("CONTINUE", _leave_now, 100)]
	if D20.rolled():
		foot.append(UI.button("DICE", _dice_card, 60))
	v.add_child(UI.row(foot))
	var pc := PanelContainer.new()
	pc.add_child(v)
	pc.position = Vector2(200, 80)
	pc.add_to_group("pad_menu")
	add_child(pc)
	report_box = pc
	if "--ruindemo" in OS.get_cmdline_user_args():
		get_tree().create_timer(4.0).timeout.connect(_leave_now)
	return false

## veterancy (Myth): everyone who walks out of a fight they won gains a mission; ranks carry over
func _veterancy() -> void:
	if foes_beaten <= 0:
		return
	GameState.ship.gain("combat", 10.0 * foes_beaten)
	for p in party:
		var src: Dictionary = p["src"]
		var m: Dictionary = p["m"]
		if src.is_empty() or float(m["hp"]) <= 0.0:
			continue
		var before := int(src.get("missions", 0))
		src["missions"] = before + 1
		if Tactics.rank_of(before + 1) > Tactics.rank_of(before):
			_say("%s is now %s." % [m["name"], Tactics.rank_name(before + 1)])

# --- step 9: the way out (Diablo-style recall to the entrance) -------------------------------------
func _exit_mark() -> void:
	var tl: Array = L["tiles"]["R1"]
	exit_tile = tl[0]
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.7
	cm.height = 0.12
	cm.material = _glow(Color(0.35, 1.0, 0.55), 1.8)
	mi.mesh = cm
	mi.position = (deck as Node3D).tile3(Vector2(exit_tile)) + Vector3(0, 0.06, 0)
	vp.add_child(mi)
	exit_btn = UI.button("EXIT ⇧", exit_ruin, 70)
	exit_btn.position = Vector2(566, VIEW.position.y + 4)
	exit_btn.add_theme_font_size_override("font_size", 8)
	add_child(exit_btn)
	_touch_bar()

## touch (the APK has no keys): the same commands as buttons along the top bar
var aiming_grenade := false
func _touch_bar() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	var cmds := [["PAUSE", toggle_pause], ["MAP", func(): map_open = not map_open], ["USE", func(): drive.use()], ["WELD", weld_nearest],
		["SENTRY", deploy_sentry], ["GRENADE", func(): aiming_grenade = true; _say("Tap where the grenade should land.")],
		["ROLL", dodge], ["HEAL", func(): drive.arms.heal()], ["GEAR", open_gear], ["NEXT", func(): drive.switch(1)], ["EXIT ⇧", exit_ruin]]
	for c in cmds:
		var b: Button = UI.button(String(c[0]), c[1], 36)
		b.add_theme_font_size_override("font_size", 6)
		b.custom_minimum_size = Vector2(36, 13)
		b.focus_mode = Control.FOCUS_NONE
		row.add_child(b)
		if String(c[0]) == "PAUSE":
			pause_btn = b
	add_child(row)
	row.position = Vector2(637.0 - row.get_combined_minimum_size().x, 2)      # twelve buttons: hard against the right edge
	exit_btn.visible = false                     # EXIT is the last button of the bar now

## EXIT: at the entrance the party leaves now; anywhere else they walk back to it first
func exit_ruin() -> void:
	if leaving:
		return
	var at_entrance := true                  # everyone still standing is in the entrance room
	for p in party:
		if String(L["walk"].get(p["tile"], "")) != "R1" and float((p["m"] as Dictionary)["hp"]) > 0.0:
			at_entrance = false
	if at_entrance:
		_leave()
		return
	recalling = true
	go_to(exit_tile)
	_say("Recall: back to the entrance, where the rover waits.")

func _exit_check() -> void:
	if leaving:
		return
	if has_meta("lift_wanted"):
		var busy := false
		for p in party:
			if not (p["path"] as Array).is_empty():
				busy = true
		if not busy:
			remove_meta("lift_wanted")
			take_lift()
	if recalling:
		var all_in := true
		for p in party:
			if String(L["walk"].get(p["tile"], "")) != "R1" and float((p["m"] as Dictionary)["hp"]) > 0.0:
				all_in = false
		if all_in:
			_leave()

## out of the ruin: the state is saved, and we go back where we came from (the rover), or to the title in a demo
func _leave() -> void:
	leaving = true
	_save_state()
	_veterancy()
	if level > 1 and party_up() > 0:
		# deeper levels: the way out is the lift back up
		_go_level(level - 1, "lift")
		return
	if not _squad_report():
		return                                        # the report is up: CONTINUE finishes leaving
	_leave_now()

func _leave_now() -> void:
	var rr: Dictionary = GameState.ctx.get("ruin_return", {})
	if rr.is_empty():
		_say("Out of the ruins.")
		if not "--ruindemo" in OS.get_cmdline_user_args() and not GameState.test_mode("--ruintest"):
			GameState.goto("Title")
		return
	if rr.has("world"):
		GameState.ship.location = String(rr["world"])
	GameState.ctx = {"site": rr.get("site", Vector2.ZERO), "from_ruin": true, "ruin_world": world, "trip": rr.get("trip", {}),
		"ruin_artefact": String(get_meta("artefact", "")), "ruin_explored": fog.explored_share(L)}
	GameState.goto(String(rr.get("scene", "RoverSurface")))

# --- step 7: the finds, the archives, and what is kept between visits --------------------------------
## what this world's ruin remembers (saved with the game): seen tiles, opened locks, spent traps, keys, loot
func _load_state() -> void:
	var st = GameState.story
	if st == null or not st.ruins.has(save_key):
		return
	var d: Dictionary = st.ruins[save_key]
	fog.from_dict(d)
	for k in L["locks"].size():
		if (d.get("locks", []) as Array).has(k):
			RuinRules.open_lock(L, L["locks"][k])
	for tl in L["traps"]:
		if (d.get("traps", []) as Array).has("%d,%d" % [tl.x, tl.y]):
			L["traps"][tl]["done"] = true
	for kk in L["keys"]:
		if (d.get("keys", []) as Array).has(kk):
			L["keys"][kk]["taken"] = true
			keys_held.append(kk)
	L["find"]["taken"] = bool(d.get("loot", false))
	if L["hall"].has("room"):
		L["hall"]["done"] = bool(d.get("hall", false))
	for id in L["terminals"]:
		if (d.get("terms", []) as Array).has(id):
			L["terminals"][id]["read"] = true

func _save_state() -> void:
	var st = GameState.story
	if st == null:
		return
	var d: Dictionary = fog.to_dict()
	var lk: Array = []
	for k in L["locks"].size():
		if bool(L["locks"][k]["open"]):
			lk.append(k)
	var tr: Array = []
	for tl in L["traps"]:
		if bool(L["traps"][tl]["done"]):
			tr.append("%d,%d" % [tl.x, tl.y])
	var terms: Array = []
	for id in L["terminals"]:
		if bool(L["terminals"][id]["read"]):
			terms.append(id)
	d["locks"] = lk
	d["traps"] = tr
	d["keys"] = keys_held.duplicate()
	d["loot"] = bool(L["find"]["taken"])
	d["hall"] = bool(L["hall"].get("done", false))
	d["slabs"] = L.get("slab_k", (st.ruins.get(save_key, {}) as Dictionary).get("slabs", {}))
	d["terms"] = terms
	var down: Array = []
	for f in foes:
		if float((f["m"] as Dictionary)["hp"]) <= 0.0 and int(f["i"]) >= 0:
			down.append(int(f["i"]))
	d["foes_down"] = down
	d["kind"] = kind
	d["caches"] = _caches_taken()
	st.ruins[save_key] = d

## where on its tile a terminal stands (metres): in the corner, out of the way of anyone walking through
const TERM_AT := Vector2(-0.66, -0.7)
func terminal_on(tl: Vector2i) -> bool:
	for id in L["terminals"]:
		if Vector2i(L["terminals"][id]["tile"]) == tl:
			return true
	return false

func _find_marks() -> void:
	if not bool(L["find"]["taken"]):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.35
		sm.height = 0.7
		sm.radial_segments = 6
		sm.rings = 3
		sm.material = _glow(Color(1.0, 0.85, 0.4), 2.2)
		mi.mesh = sm
		mi.position = (deck as Node3D).tile3(Vector2(L["find"]["tile"])) + Vector3(0, 1.0, 0)
		vp.add_child(mi)
		find_node = mi
	for id in L["terminals"]:
		var tm: Dictionary = L["terminals"][id]
		var mi2 := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 1.2, 0.3)
		bm.material = _glow(Color(0.35, 0.8, 1.0) if not bool(tm["read"]) else Color(0.3, 0.35, 0.4), 0.9)
		mi2.mesh = bm
		mi2.position = (deck as Node3D).tile3(Vector2(tm["tile"])) + Vector3(TERM_AT.x, 0.6, TERM_AT.y)
		vp.add_child(mi2)
		term_nodes[id] = mi2

func _finds(delta: float) -> void:
	if find_node:
		find_node.rotation.y += delta * 1.5
		find_node.position.y = 1.0 + 0.1 * sin(t * 2.0)
	for p in party:
		if not bool(L["find"]["taken"]) and Vector2i(p["tile"]) == Vector2i(L["find"]["tile"]):
			if _guarded():
				_say("The %s stand over it: beat them first." % ("guardians" if kind == "forebear" else "scavengers"))
			else:
				_take_find()
		for id in L["terminals"]:
			var tm: Dictionary = L["terminals"][id]
			if not bool(tm["read"]) and Vector2i(p["tile"]) == Vector2i(tm["tile"]):
				_read_terminal(id)

## the artefact in the deepest room: it joins the collection, and carries one track's designs
func _take_find() -> void:
	L["find"]["taken"] = true
	if find_node:
		find_node.visible = false
	var st = GameState.story
	var s = GameState.ship
	var id := RuinRules.artefact_for(L, st.artefacts)
	if id == "":
		s.credits += 1500.0
		_say("The vault holds old salvage: 1 500 MU.")
	else:
		var a: Dictionary = SurfaceLifeData.artefact_info(id)
		st.artefacts.append(id)
		set_meta("artefact", id)
		st.note("artefact")
		s.credits += float(a.get("mu", 0))
		s.xp_for("Science", 40.0)
		if a.has("lex") and st.lexicon.has(String(a["race"])):
			st.learn(String(a["race"]), float(a["lex"]))
		var track := String(s.ARTEFACT_DESIGNS.get(id, ""))
		_say("Artefact found: %s. %s" % [a.get("name", id), a.get("text", "")])
		if track != "":
			_say("It carries old %s designs: +%d %s experience%s." % [track, int(s.ARTEFACT_XP), track, (" — and with it the %s licence!" % track) if s.has_licence(track) else ""])
		GameState.show_history(String(a.get("history", "")))
	_found(3, 900)                      # the vault also holds one epic or legendary piece
	_ruin_clue()
	_save_state()

## the clue ruins already on the map give the same clue as before, now at the heart of the ruin
func _ruin_clue() -> void:
	var st = GameState.story
	match String(params.get("clue", "")):
		"forebears":
			if st.add_clue("forebears"):
				_say("★ New clue: Forebear ruins! Carvings of a ring of machines round a dark star, breathing fire into old suns.")
		"array_fault_ruin":
			st.set_flag("fault_ruin")
			if st.has_clue("forebears") and st.add_clue("array_fault"):
				_say("★ New clue: an aiming dial on the ruin's wall, set 0.3° off its mark. The Kindling's aim has drifted!")

## the first order of the main quest: the old computer under Mars names the peoples who lived nearest
func _mars_computer() -> void:
	var st = GameState.story
	if world == "mars" and not st.flag("mars_computer"):
		st.set_flag("mars_computer")
		st.write_log("The old computer under Mars still works. It lists our neighbours from before the split: the Krellid at Wolf 359 are the nearest.")
		GameState.say("★ The old computer wakes: a list of our nearest neighbours from before the split. The Krellid, at Wolf 359.")
		if not GameState.testing and not GameState.test_mode("--boardtest") and not GameState.test_mode("--ruintest"):
			load("res://src/scenes/FoundCard.gd").open(self, "res://assets/bridge/mars_computer.jpg", "The old computer wakes",
				"A list, two hundred years old: every people of the old Federation and where they lived. The nearest are the Krellid, at Wolf 359, 7.9 light years from the Sun. The last line reads: \"Keep in touch.\"")

## a Federation archive terminal: an entry for the Captain's Log (in COMMS); in full only with the language
func _read_terminal(id: String) -> void:
	var tm: Dictionary = L["terminals"][id]
	tm["read"] = true
	if term_nodes.has(id):
		((term_nodes[id] as MeshInstance3D).mesh.material as StandardMaterial3D).emission = Color(0.3, 0.35, 0.4)
	var st = GameState.story
	var e: Dictionary = RuinRules.archive_for(archive_entries, st.archives, int(tm["n"]) + absi(hash(world)) % 4)
	if e.is_empty():
		_mars_computer()
		_say("The terminal holds nothing new.")
		return
	var races: Array = st.crew_races.duplicate()
	for p in party:
		races.append(String((p["m"] as Dictionary)["race"]))
	var full := RuinRules.can_read(e, races, st.lexicon)
	st.archives[e["id"]] = "full" if full else "part"
	_mars_computer()
	var body: String = String(e["text"]) if full else String(e["short"]) + "  (Written in %s: a %s crew member, or half their words, would read it all.)" % [String(e["race"]).capitalize(), String(e["race"]).capitalize()]
	st.send_mail("fed_" + String(e["id"]) + ("" if full else "_part"), "Federation archive", String(e["title"]), body)
	_say("Federation archive: \"%s\" — %s (in COMMS)." % [e["title"], "read in full" if full else "only partly read"])
	_save_state()

# --- step 9: hostiles (guardian constructs or scavengers), fought with the boarding rules -------------
func _make_foes() -> void:
	var dead: Array = (GameState.story.ruins.get(save_key, {}) as Dictionary).get("foes_down", []) if GameState.story else []
	for k in L["foes"].size():
		var fd: Dictionary = L["foes"][k]
		var guardian := String(fd["kind"]) == "guardian"
		var race := String(fd["race"])
		var g: Dictionary = Gear.foe_gear("pyre" if guardian else race, bool(fd["elite"]), 0, 0 if guardian else k)
		var m := {"name": ("Warden" if guardian else race.capitalize()) + " %d" % (k + 1), "team": 1, "race": "construct" if guardian else race, "kind": String(fd["kind"]), "kit_role": ["", "heavy", "", "scout"][k % 4],
			"sex": "x", "role": "boarder", "hp": 120.0 if guardian else 100.0, "col": Color(0.4, 0.9, 1.0) if guardian else Color(0.85, 0.4, 0.3),
			"face": Vector2(-1, 0), "path": [], "act": "", "stun": 0.0, "stance": "attack", "ship": 0, "move": 0.0, "gear": g}
		m["st"] = Gear.stats(g, "terran" if guardian else race)
		Gear.tame(m["st"], g)
		match String(fd["trait"]):
			"Shielded": m["st"]["armour"] = float(m["st"]["armour"]) + 0.5
			"Hard-hitting": m["st"]["melee"] = float(m["st"]["melee"]) * 1.4
			"Sharpshooters": m["st"]["range"] = float(m["st"]["range"]) + 2.0
		if bool(fd["elite"]):
			m["name"] = "%s, the %s" % [m["name"], String(fd["trait"])]
			m["hp"] = float(m["hp"]) * 1.5
			m["hp_max"] = float(m["hp"])
			if not guardian:
				m["captain"] = true                       # the band's leader: he can choose to run
		if dead.has(k):
			m["hp"] = 0.0
		var look := m.duplicate()
		look["race"] = "aethel" if guardian else race          # constructs wear the crystal body
		var colours := {"skin": Color(0.5, 0.95, 1.0) if guardian else RACE_SKIN.get(race, Color(0.7, 0.6, 0.5)), "hair": Color(0.2, 0.2, 0.25),
			"uniform": m["col"], "trim": Color(0.2, 0.1, 0.12), "feature": Color(0.6, 1.0, 1.0) if guardian else Color(0.8, 0.8, 0.8)}
		var spr: Node3D
		if guardian:                                           # crystal guardians have no painted rig: they keep the crystal sprite
			var crystal := PixelSprite3D.new()
			crystal.setup(look, colours)
			spr = crystal
		else:
			spr = FighterSprites.make(look, colours)
		vp.add_child(spr)
		foes.append({"m": m, "spr": spr, "tile": fd["tile"], "pos": Vector2(fd["tile"]), "path": [], "aggro": false, "repath": 0.0, "i": k})
	fighters = []
	for p in party:
		fighters.append(p["m"])
	for f in foes:
		fighters.append(f["m"])
	if not foes.is_empty() and dead.size() < foes.size():
		var fd0: Dictionary = L["foes"][0]
		_say("Something moves deeper in. (%s: %s — %s)" % ["Guardian constructs" if fd0["kind"] == "guardian" else "%s scavengers" % String(fd0["race"]).capitalize(), fd0["trait"], fd0["trait_text"]])

func _guarded() -> bool:
	for f in foes:
		if float((f["m"] as Dictionary)["hp"]) > 0.0 and not bool((f["m"] as Dictionary).get("yield", false)) and String(L["walk"].get(f["tile"], "")) == String(L["find"]["room"]):
			return true
	return false

func _sees(a: Vector2i, b: Vector2i, rng_tiles: float) -> bool:
	return Vector2(a - b).length() <= rng_tiles and fog._line_clear(L, a, b)

# --- making up their own minds (Mind.gd, docs/fighter-minds.md) --------------------------------------
const Mind = preload("res://src/sim/Mind.gd")
const HEAR := {"support": 5, "core": 9, "stretch": 12}      # steps: how far a shout carries between hostiles
const SEARCH_S := 5.0       # how long they look round the place they last saw us
const STROLL_S := [8.0, 20.0]
var minds := true           # off: everyone only does as they are told (tests that place people by hand)
var side_say := [{}, {}]

func _speak(m: Dictionary, what: String) -> void:
	if minds:
		Mind.speak(m, what, side_say[int(m["team"])], t, randf())

## the one the player drives: they never act by themselves
func _driven(u: Dictionary) -> bool:
	return is_same(u, drive.me() if sel >= 0 or drive.leading else party[0])

## the fall of a fighter shakes their friends and heartens the others
func _mind_falls(all: Array) -> void:
	for u in all:
		var m: Dictionary = u["m"]
		if float(m["hp"]) > 0.0:
			m["fell_seen"] = false
			continue
		if bool(m.get("fell_seen", true)):                     # (already down when we came in: nobody saw it)
			continue
		m["fell_seen"] = true
		var spoke := {}
		for v in all:
			var o: Dictionary = v["m"]
			if float(o["hp"]) <= 0.0 or Vector2(v["pos"]).distance_to(Vector2(u["pos"])) > 6.0:
				continue
			var ours: bool = int(o["team"]) == int(m["team"])
			Mind.feel(o, ("leader_down" if bool(m.get("captain", false)) else "mate_down") if ours else "foe_down")
			if not spoke.has(ours):
				spoke[ours] = true
				_speak(o, "man_down" if ours else "foe_down")

## one of theirs has seen us: those who can hear the shout come too, each after their own moment
func _shout(u: Dictionary, at: Vector2i) -> void:
	for f in foes:
		var o: Dictionary = f["m"]
		if is_same(f, u) or bool(f["aggro"]) or f.has("heard") or float(o["hp"]) <= 0.0:
			continue
		var n: int = RuinGen.path(L, f["tile"], u["tile"]).size()
		if n > 0 and n <= int(HEAR.get(_tier(), 9)):
			f["heard"] = {"at": at, "t": (0.5 + 0.12 * n + 0.6 * randf()) * float(Mind.of(o)["quick"])}

## which of the enemies in sight to take on
func _mind_pick(u: Dictionary, seen: Array, all: Array) -> Dictionary:
	var on := {}
	for v in all:
		var o: Dictionary = v["m"]
		if not is_same(v, u) and int(o["team"]) == int((u["m"] as Dictionary)["team"]) and float(o["hp"]) > 0.0 and String(o["act"]) in ["fight", "close_in"]:
			on[int(o.get("foe_i", -1))] = int(on.get(int(o.get("foe_i", -1)), 0)) + 1
	var best: Dictionary = seen[0]
	var bs := -1.0
	for v in seen:
		var fi := fighters.find(v["m"])
		var sc := Mind.foe_score(u["m"], v["m"], int(on.get(fi, 0)), fi == int((u["m"] as Dictionary).get("foe_i", -1)))
		if sc > bs:
			bs = sc
			best = v
	return best

## somebody with an enemy in sight. True: this frame is used up (noticing, running, or stepping to a better place)
func _mind_fight(u: Dictionary, best: Dictionary, seen: Array, all: Array, delta: float) -> bool:
	var m: Dictionary = u["m"]
	var f: Dictionary = best["m"]
	var theirs: bool = int(m["team"]) == 1
	if theirs:
		u["last_seen"] = best["tile"]
		u["search_t"] = SEARCH_S
		u.erase("heard")
		if _run_off(u):
			return true
	var fresh := not bool(m.get("alert", false))
	if not Mind.noticed(m, delta, _tier(), randf()):
		if theirs:
			u["path"] = []
		if (u["path"] as Array).is_empty() and not bool(u.get("driven", false)):
			Locomotion.turn_to(m, Vector2(best["pos"]) - Vector2(u["pos"]), delta)
		return true
	if fresh:
		_speak(m, "notice")
		if theirs:
			_shout(u, best["tile"])
	if u.has("plan_to"):
		u["plan_s"] = float(u.get("plan_s", 0.0)) + delta
		if not (u["path"] as Array).is_empty() and float(u["plan_s"]) < 3.0 and ((u["path"] as Array)[-1] as Vector2i) == Vector2i(u["plan_to"]):
			m["act"] = "close_in"
			return true
		u.erase("plan_to")
		m["aim_t"] = float(m.get("aim_t", 0.0)) * 0.4
	if float(m["think_t"]) > 0.0 or float(m["commit_t"]) > 0.0 or Strikes.busy(m) or bool(u.get("swarm", false)):
		return false
	if not theirs and (_driven(u) or not (u["path"] as Array).is_empty()):
		return false
	var rn := String(L["walk"].get(u["tile"], ""))
	if rn == "" or not L["tiles"].has(rn):
		return false
	var taken := {}
	var mates := 0
	var busy := false
	var fi := fighters.find(f)
	var hurt: Dictionary = {}
	for v in all:
		if is_same(v, u):
			continue
		var o: Dictionary = v["m"]
		if float(o["hp"]) > 0.0:
			taken[Vector2i(v["tile"])] = true
			if v.has("plan_to"):
				taken[Vector2i(v["plan_to"])] = true
			if int(o["team"]) == int(m["team"]):
				mates += 1
				busy = busy or (int(o.get("foe_i", -1)) == fi and String(o["act"]) == "fight")
		elif not theirs and _bleeding(v) and String(L["walk"].get(v["tile"], "")) == rn:
			hurt = v
	var st: Dictionary = m["st"]
	var view := {"gun": bool(m.get("gun_on", false)), "has_gun": String(st["gun"]) != "", "foe_gun": String(f["st"]["gun"]) != "",
		"dist": Vector2(best["pos"]).distance_to(Vector2(u["pos"])), "hp_k": float(m["hp"]) / float(m.get("hp_max", 100.0)), "mates": mates, "foes": seen.size(),
		"in_cover": Tactics.in_cover(L, u["tile"]), "flanking": Tactics.flanked(m, f), "foe_busy": busy,
		"spots": Mind.spots(L, rn, m, f, taken, maxf(2.0, float(st["range"])))}
	if not hurt.is_empty():
		var by := _next_to(u, hurt["tile"], taken)
		if by.x >= 0:
			view["help"] = by
	var d: Dictionary = Mind.decide(m, view, randf())
	if d["at"] == null or String(d["do"]) == "attack":
		return false
	var pth: Array = RuinGen.path(L, u["tile"], d["at"])
	if pth.is_empty() or pth.size() > 6:
		return false
	u["path"] = pth
	u["plan_to"] = Vector2i(d["at"])
	u["plan_s"] = 0.0
	m["act"] = "close_in"
	if bool(d["new"]):
		_speak(m, String(d["do"]))
	return true

func _bleeding(v: Dictionary) -> bool:
	var o: Dictionary = v["m"]
	return bool(o.get("downed", false)) and not bool(o.get("stable", false)) and not bool(o.get("dead", false)) and _nearest_up(v) > Downed.NEXT_TO

func _next_to(u: Dictionary, at: Vector2i, taken: Dictionary) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := INF
	for n in L["adj"].get(at, []):
		var d := Vector2(n).distance_to(Vector2(u["pos"]))
		if not taken.has(Vector2i(n)) and d < bd:
			bd = d
			best = n
	return best

## nerve gone: away from us, as far as they can get; never more than a third at once; cornered, they turn and fight
func _run_off(u: Dictionary) -> bool:
	var m: Dictionary = u["m"]
	if not Mind.broken(m):
		if bool(u.get("running", false)):
			u["running"] = false
			_speak(m, "steady")
		return false
	if bool(u.get("running", false)):
		if not (u["path"] as Array).is_empty():
			m["act"] = ""
			return true
	var up := 0
	var off := 0
	for f in foes:
		if float((f["m"] as Dictionary)["hp"]) > 0.0:
			up += 1
			off += int(bool(f.get("running", false)) and not is_same(f, u))
	var best := Vector2i(-1, -1)
	var bs := 3.0
	if off < maxi(1, up / 3):
		for rn in L["rooms"]:
			var c: Vector2i = L["console"][rn]
			if not L["walk"].has(c):
				continue
			var near := INF
			for p in party:
				if float((p["m"] as Dictionary)["hp"]) > 0.0:
					near = minf(near, float(RuinGen.path(L, p["tile"], c).size()))
			var mine: int = RuinGen.path(L, u["tile"], c).size()
			if mine > 0 and float(mine) < near and near - 0.3 * mine > bs:      # they get there before we do
				bs = near - 0.3 * mine
				best = c
	if best.x < 0:
		u["running"] = false
		m["nerve"] = Mind.RALLY + 5.0
		m["broken"] = false
		return false
	u["running"] = true
	u.erase("plan_to")
	m["strike"] = null
	m["act"] = ""
	u["path"] = RuinGen.path(L, u["tile"], best)
	_speak(m, "break")
	return true

## nobody in sight. Theirs: come to a shout, search where they last saw us, go home, stroll. Ours: see to the fallen, look about.
func _mind_quiet(u: Dictionary, delta: float) -> void:
	var m: Dictionary = u["m"]
	u.erase("plan_to")
	if not (u["path"] as Array).is_empty():
		return
	if int(m["team"]) == 0:
		if _driven(u) or recalling:
			return
		if drive.leading and Vector2(u["pos"]).distance_to(Vector2(drive.me()["pos"])) > RuinDrive.FOLLOW:
			return                                     # coming along behind
		u["quiet_t"] = float(u.get("quiet_t", 0.0)) + delta if Vector2i(u.get("quiet_at", Vector2i(-9, -9))) == Vector2i(u["tile"]) else 0.0
		u["quiet_at"] = u["tile"]
		if float(m["think_t"]) <= 0.0:
			m["think_t"] = 0.6
			for q in party:
				if is_same(q, u) or not _bleeding(q) or _someone_goes(q, u):
					continue
				var pth: Array = RuinGen.path(L, u["tile"], q["tile"])
				if pth.size() > 1 and pth.size() <= 12:
					pth.pop_back()
					u["path"] = pth
					_speak(m, "help")
					return
		if float(u["quiet_t"]) > 1.5:
			_glance(u, delta)
		return
	if bool(u.get("swarm", false)):
		return
	if u.has("heard"):
		u["heard"]["t"] = float(u["heard"]["t"]) - delta
		if float(u["heard"]["t"]) <= 0.0:
			u["last_seen"] = u["heard"]["at"]
			u["search_t"] = SEARCH_S
			u["aggro"] = true
			u.erase("heard")
			_speak(m, "join")
	if not u.has("home"):
		u["home"] = u["tile"]
	if bool(u.get("running", false)):
		_run_off(u)                                        # out of sight: they wait until their nerve is back
		if bool(u.get("running", false)) or not (u["path"] as Array).is_empty():
			return
	if bool(u["aggro"]):
		if not u.has("last_seen"):                         # hit by something they never saw: they come and look
			u["last_seen"] = party[0]["tile"]
			u["search_t"] = SEARCH_S
		if Vector2i(u["last_seen"]) != Vector2i(u["tile"]) and not bool(u.get("looked", false)):
			u["looked"] = true
			u["path"] = RuinGen.path(L, u["tile"], u["last_seen"])
			return
		if not welds.is_empty():
			return                                         # there is a door between us: they work on that
		var was := float(u.get("search_t", 0.0))
		u["search_t"] = was - delta
		if was > SEARCH_S - 1.0 and float(u["search_t"]) <= SEARCH_S - 1.0:
			_speak(m, "lost")
		_glance(u, delta * 2.0)
		if float(u["search_t"]) <= 0.0:
			u["aggro"] = false
			u["looked"] = false
			u.erase("last_seen")
			_speak(m, "home")
			u["path"] = RuinGen.path(L, u["tile"], u["home"])
		return
	_glance(u, delta)
	if not u.has("stroll_t"):
		u["stroll_t"] = lerpf(STROLL_S[0], STROLL_S[1], randf())
	u["stroll_t"] = float(u["stroll_t"]) - delta
	if float(u["stroll_t"]) <= 0.0:                        # a few steps and back: a guard, not a statue
		u.erase("stroll_t")
		var goal: Vector2i = u["home"]
		if Vector2i(u["tile"]) == goal:
			var near: Array = (L["tiles"].get(String(L["walk"].get(goal, "")), []) as Array).filter(func(x): return Vector2(x).distance_to(Vector2(goal)) in [1.0, 2.0])
			if near.is_empty():
				return
			goal = near[randi() % near.size()]
		for f in foes:
			if not is_same(f, u) and Vector2i(f["tile"]) == goal:
				return
		u["path"] = RuinGen.path(L, u["tile"], goal)

func _someone_goes(q: Dictionary, but: Dictionary) -> bool:
	for p in party:
		if not is_same(p, but) and not is_same(p, q) and not (p["path"] as Array).is_empty() and Vector2((p["path"] as Array)[-1]).distance_to(Vector2(q["tile"])) < 1.5:
			return true
	return false

func _glance(u: Dictionary, delta: float) -> void:
	var m: Dictionary = u["m"]
	m["pos"] = u["pos"]
	var pts: Array = L["adj"].get(Vector2i(u["tile"]), [])
	var look := Mind.glance(m, delta, pts, randf())
	if look != Vector2.ZERO:
		Locomotion.turn_to(m, look, delta * 0.4)

## everyone standing fights a foe they can see (Mind picks which): a gun if it reaches, else they close in for a blow.
## Damage per second comes from the boarding rules (Tactics: cover, flanking, doorways, race).
func _combat(delta: float) -> void:
	if foes.is_empty() or leaving:
		return
	_leader_step()
	var all: Array = []
	for p in party:
		all.append(p)
	for f in foes:
		all.append(f)
	for u in all:
		var m: Dictionary = u["m"]
		m["tile"] = u["tile"]
		m["pos"] = u["pos"]
		m["room"] = L["walk"].get(u["tile"], "")
		m["move"] = 0.0 if (u["path"] as Array).is_empty() and not bool(u.get("driven", false)) else 1.0
	if minds:
		_mind_falls(all)
	for u in all:
		var m: Dictionary = u["m"]
		Gear.tick(m, delta)
		if float(m["hp"]) <= 0.0 or float(m["stun"]) > 0.0 or bool(m.get("fleeing", false)) or bool(m.get("yield", false)):
			continue
		if drive.arms.busy() and is_same(u, drive.me()):
			continue                                      # aiming and shooting by hand (TwinStick)
		if m["act"] in ["fight", "close_in"]:
			m["act"] = ""
		# the nearest enemy in sight
		var best: Dictionary = {}
		var bd := INF
		var seen: Array = []
		for v in all:
			var e: Dictionary = v["m"]
			if int(e["team"]) == int(m["team"]) or float(e["hp"]) <= 0.0 or bool(e.get("yield", false)) or bool(e.get("fleeing", false)):
				continue
			var d := Vector2(u["pos"]).distance_to(Vector2(v["pos"]))
			if (minds or d < bd) and _sees(u["tile"], v["tile"], 7.0):
				seen.append(v)
				if d < bd:
					bd = d
					best = v
		if minds:
			Mind.step(m, delta, seen.is_empty())
			if best.is_empty():
				_mind_quiet(u, delta)
				continue
			best = _mind_pick(u, seen, all)
			bd = Vector2(u["pos"]).distance_to(Vector2(best["pos"]))
			u["looked"] = false
			if int(m["team"]) == 1 and not u.has("home"):
				u["home"] = u["tile"]
			if _mind_fight(u, best, seen, all, delta):
				continue
		if best.is_empty():
			continue
		var e2: Dictionary = best["m"]
		if int(m["team"]) == 1 and not bool(u["aggro"]):
			u["aggro"] = true
			_say("Movement! %s — %d m and closing." % [m["name"], int(bd * RuinGen.TILE_M)])
		var st: Dictionary = m["st"]
		var h_me := _h(u["tile"])
		var h_them := _h(best["tile"])
		var use_gun: bool = String(st["gun"]) != "" and bd <= Tactics.high_range(float(st["range"]), h_me, h_them) and bd > 1.2
		var reach := 1.15 + float(st.get("reach", 0.0))
		if (u["path"] as Array).is_empty() and not bool(u.get("driven", false)):
			Locomotion.turn_to(m, Vector2(best["pos"]) - Vector2(u["pos"]), delta)    # square up, no snap
		m["foe_i"] = fighters.find(e2)
		m["foe_at"] = best["pos"]
		m["gun_on"] = use_gun
		if not use_gun and bd > reach:
			# close in: foes always; our crew only if they are not walking somewhere on an order
			if int(m["team"]) == 1 or (u["path"] as Array).is_empty() and not (_driven(u) and drive.leading and (drive.hands_t < 4.0 or String(st["gun"]) != "")):      # (with a gun they keep the cover you gave them)
				u["repath"] = float(u["repath"]) - delta
				if float(u["repath"]) <= 0.0:
					u["repath"] = 0.5
					var pth: Array = RuinGen.path(L, u["tile"], best["tile"])
					if pth.size() > 1:
						pth.pop_back()                     # stop next to them, not on them
					u["path"] = pth
				m["act"] = "close_in"
			continue
		if not (u["path"] as Array).is_empty() and int(m["team"]) == 1:
			u["path"] = []
		m["act"] = "fight"
		var mods: Dictionary = Tactics.hit_mods(L, fighters, m, e2, use_gun)
		var ei: int = fighters.find(e2)
		var hp_before := float(e2["hp"])
		var sit := D20.situation(m, e2, use_gun, mods, Mind.aim(m, delta) if minds and use_gun else 1.0, Downed.tier())
		sit["high"] = use_gun and h_me > h_them + 0.5
		if float(mods["mult"]) <= 0.0:
			continue                                      # waiting behind a comrade at a doorway
		if use_gun:
			var by_eye: bool = int(m["team"]) == 1 and drive.leading and is_same(best, drive.me())
			if by_eye and "gun_t" in u["spr"]:
				u["spr"].gun_t = 9.0                      # their shots at you are real ones (TwinStick), not tracers
			if D20.gun_step(m, delta, ei) and not (by_eye and drive.arms.foe_shot(u, best)):
				var a := D20.attack(m, e2, true, D20.gun_s(m), _dmg_k(m, true), sit, dice_rng)
				_rolled(m, e2, best, a)
				if bool(a["hit"]):
					var dmg := float(a["dmg"]) * (1.0 + Gear.ab(st, true, "finish") if float(e2["hp"]) < 30.0 else 1.0)
					dmg *= drive.arms.soft(best)
					e2["hp"] = float(e2["hp"]) - dmg
					Gear.on_hit(m, e2, dmg, true)
					for sp in Gear.splash(m, e2, fighters):
						var e4: Dictionary = sp[0]
						e4["hp"] = float(e4["hp"]) - dmg * float(sp[1])
						dmg_acc[fighters.find(e4)] = float(dmg_acc.get(fighters.find(e4), 0.0)) + dmg * float(sp[1])
					dmg_acc[ei] = float(dmg_acc.get(ei, 0.0)) + dmg
			Tactics.melee_reset(m)
			m["strike"] = null
		else:
			# hand to hand through StrikeClock: wind-up with a glint, aim lock, one strike, recovery (punish window);
			# a blow that reaches them is one roll of the d20
			for ev in Strikes.engage(m, e2, 1.0, delta, Downed.tier(), fighters, randf()):
				match String(ev["ev"]):
					"windup":
						Tactics.push_ev(m, {"ev": "windup", "foe": ei, "impact_s": ev["impact_s"], "glint_s": ev["glint_s"], "move": ev["move"]})
					"lock":
						Tactics.push_ev(m, {"ev": "lock", "foe": ei})
					"hit":
						var a2 := D20.attack(m, e2, false, D20.blow_s(m, Downed.tier()), _dmg_k(m, false), sit, dice_rng)
						_rolled(m, e2, best, a2)
						if not bool(a2["hit"]):
							Tactics.push_ev(e2, {"ev": "block", "from": fighters.find(m)})
							continue
						var hit := float(a2["dmg"]) * float(ev["mult"]) * (1.0 + Gear.ab(st, false, "finish") if float(e2["hp"]) < 30.0 else 1.0)
						hit *= drive.arms.soft(best)
						e2["hp"] = float(e2["hp"]) - hit
						Gear.on_hit(m, e2, hit, false)
						Tactics.push_ev(e2, {"ev": "hurt", "dmg": hit, "from": fighters.find(m), "mult": ev["mult"], "stagger": ev["stagger"]})
						var note := "" if float(ev["mult"]) <= 1.0 else (" ×2" if bool(ev["behind"]) else " ×1.6")
						pops.append({"at": best["spr"].position + Vector3(0, 2.4, 0), "text": "-%d%s" % [roundi(hit), note], "col": Color(1, 0.6, 0.4) if int(e2["team"]) == 0 else Color(1, 0.95, 0.75), "life": 1.0})
						if bool(a2["crit"]) or note != "" or bool(ev["stagger"]):
							_say("%s %s %s (−%d)%s%s" % [m["name"], "lands a critical on" if bool(a2["crit"]) else "hits", e2["name"], roundi(hit), " from behind" if bool(ev["behind"]) else "", " — staggered!" if bool(ev["stagger"]) else ""])
						shake = maxf(shake, 0.1 if note == "" and not bool(a2["crit"]) else 0.2)
					"block":
						Tactics.push_ev(e2, {"ev": "block", "from": fighters.find(m)})
					"dodge":
						Tactics.push_ev(e2, {"ev": "dodge", "from": fighters.find(m)})
						_say("%s dodges %s's blow." % [e2["name"], m["name"]])
					"miss", "cover":
						Tactics.push_ev(m, {"ev": "miss"})
					"recover":
						Tactics.push_ev(m, {"ev": "open"})
		if float(e2["hp"]) <= 0.0 and hp_before > 0.0:
			_felled(best)
	# damage numbers every half second
	if int(t * 2.0) != int((t - delta) * 2.0):
		for ei2 in dmg_acc:
			if float(dmg_acc[ei2]) >= 1.0:
				var e3: Dictionary = fighters[ei2]
				pops.append({"at": _spr_of(e3).position + Vector3(0, 2.4, 0), "text": "-%d" % int(dmg_acc[ei2]), "col": Color(1, 0.6, 0.4) if int(e3["team"]) == 0 else Color(1, 0.95, 0.75), "life": 1.0})
		dmg_acc.clear()
	# foes walk their paths; every sprite plays its part (shots become tracers, blows make the foe flinch)
	for f in foes:
		var m: Dictionary = f["m"]
		if float(m["hp"]) > 0.0:
			_walk_unit(f, delta, 2.2)
		f["spr"].y_stretch = clampf(cos(deg_to_rad(28.0)) / cos(deg_to_rad(90.0 + PITCH)), 1.0, 1.45)
		f["spr"].step(m, delta, _spread_pos(f, delta), cam)
		(f["spr"] as Node3D).visible = not bool(f.get("fled", false)) and (fog.now.has(Vector2i(f["tile"])) or float(m["hp"]) <= 0.0 and fog.seen.has(Vector2i(f["tile"])))
	for u in all:
		var ps = u["spr"]
		var m: Dictionary = u["m"]
		var fi: int = int(m.get("foe_i", -1))
		if ps.shots > 0:
			ps.shots = 0
			if fi >= 0:
				_bolt(ps.muzzle(), _spr_of(fighters[fi]).chest(), GearModel.glow_colour(String(m["gear"].get("gun", ""))), String(m["gear"].get("gun", "")))
		for stk in ps.strikes:
			if fi >= 0:
				var vs = _spr_of(fighters[fi])
				vs.hit_later(0.05, vs.global_position - ps.global_position, float(stk["power"]))
		ps.strikes.clear()
		ps.struck = false
	_step_bolts(delta)
	# everyone of ours down: they are carried out
	var up := 0
	for p in party:
		if float((p["m"] as Dictionary)["hp"]) > 0.0:
			up += 1
	if up == 0 and not leaving:
		_say("The whole party is down. The rover crew drag them out.")
		_leave()

## somebody's health is gone: theirs drop what they carry
func _felled(v: Dictionary) -> void:
	var m: Dictionary = v["m"]
	m["hp"] = 0.0
	if int(m["team"]) != 1:
		return
	_say("%s is down." % m["name"])
	foes_beaten += 1
	var fk := foes.find(v)
	var h := hash("%s|drop|%d" % [save_key, fk]) % 3
	if bool((L["foes"][int(v.get("i", 0))] as Dictionary).get("elite", false)):
		_found(2, 500 + fk)            # their leader carries something good
	elif h == 0:
		_found(0, 600 + fk)
	if h == 1:
		_medkit(v)
	_save_state()

var door_busy := {}

## everyone's place on their tile this frame (FighterSprites.slots): nobody stands inside anyone, the downed included
func _slots() -> void:
	var units: Array = party + foes
	door_busy = Locomotion.doors_busy(L, units)
	var spots := {}
	for k in units.size():
		var u: Dictionary = units[k]
		if (u["spr"] as Node3D).visible or float((u["m"] as Dictionary)["hp"]) > 0.0:
			spots[k] = Vector2(u["pos"])
	var off: Dictionary = Locomotion.slot_offsets(spots)
	for k in units.size():
		units[k]["slot_want"] = off.get(k, Vector3.ZERO)
	# hand-to-hand pairs square up at arm's length, face to face
	for u in units:
		var um: Dictionary = u["m"]
		var fi := int(um.get("foe_i", -1))
		if fi < 0 or fi >= fighters.size() or bool(um.get("gun_on", false)) or not String(um.get("act", "")) in ["fight", "close_in"] or float(um["hp"]) <= 0.0:
			continue
		for v in units:
			if is_same(v["m"], fighters[fi]) and float((v["m"] as Dictionary)["hp"]) > 0.0:
				var sq = Locomotion.square_up(Vector2(u["pos"]), Vector2(v["pos"]), units.find(u))
				if sq != null:
					u["slot_want"] = sq
				break

## where a figure is drawn: its spot on the floor plus its place on the tile, eased apart from anyone too close
func _spread_pos(u: Dictionary, delta: float) -> Vector3:
	var want: Vector3 = u.get("slot_want", Vector3.ZERO)
	u["slot"] = Vector3(u.get("slot", want)).lerp(want, 1.0 - exp(-delta * 6.0))
	var p: Vector3 = (deck as Node3D).tile3(Vector2(u["pos"])) + Vector3(0, _h(u["tile"]), 0) + Vector3(u["slot"])
	var others: Array = []
	for q in party + foes:
		if not is_same(q, u) and q.has("spot"):
			others.append(Vector3(q["spot"]) + Vector3(q.get("off", Vector3.ZERO)))
	u["spot"] = p
	u["off"] = FighterSprites.spread(p + Vector3(u.get("off", Vector3.ZERO)), u.get("off", Vector3.ZERO), others, int(String((u["m"] as Dictionary)["name"]).hash() % 97), delta)
	return p + Vector3(u["off"])

func _spr_of(m: Dictionary) -> Node3D:
	for p in party:
		if p["m"] == m:
			return p["spr"]
	for f in foes:
		if f["m"] == m:
			return f["spr"]
	return null

## hostiles: they walk while they wander and run once roused
func _walk_unit(u: Dictionary, delta: float, _speed: float) -> void:
	var m: Dictionary = u["m"]
	_under_fire(m, delta)
	m["run"] = bool(u.get("aggro", false))
	_move_unit(u, delta, Locomotion.top_ms(m) * Mind.pace(m) * Gear.speed_k(m) * (1.2 if bool(u.get("swarm", false)) else 1.0))      # swarmers scuttle a little faster

## one figure along its path: ramped speed, turning before going (Locomotion). Returns true if a tile was reached.
func _move_unit(u: Dictionary, delta: float, top_ms: float) -> bool:
	var m: Dictionary = u["m"]
	var path: Array = u["path"]
	var reached := false
	while not path.is_empty() and Vector2(path[0]).distance_to(Vector2(u["pos"])) < 0.001:
		u["tile"] = path[0]                         # already standing on the next waypoint
		path.pop_front()
		reached = true
	if path.is_empty() or top_ms <= 0.0 or Locomotion.wait_at_door(L, u, m, door_busy, delta):
		Locomotion.stop(m)                          # (or someone else is in the doorway: wait a moment)
		m["path"] = path
		return reached
	var step := Locomotion.advance(m, delta, top_ms, Vector2(path[0]) - Vector2(u["pos"]), Locomotion.path_left_m(u["pos"], path)) / Locomotion.TILE_M
	while step > 0.0 and not path.is_empty():
		var nx := Vector2(path[0])
		var d: Vector2 = nx - Vector2(u["pos"])
		if d.length() <= step:
			u["pos"] = nx
			u["tile"] = path[0]
			path.pop_front()
			step -= d.length()
			reached = true
		else:
			u["pos"] = Vector2(u["pos"]) + d.normalized() * step
			step = 0.0
	m["path"] = path
	return reached

## hit in the last 3 s: they run
func _under_fire(m: Dictionary, delta: float) -> void:
	if float(m["hp"]) < float(m.get("hp_seen", m["hp"])) - 0.5:
		m["under_fire"] = 3.0
	m["hp_seen"] = float(m["hp"])
	m["under_fire"] = maxf(0.0, float(m.get("under_fire", 0.0)) - delta)

# --- the band's leader (owner: no bosses, just the captain, who can choose to flee) -------------------
var leader_state := ""             # "", "fleeing", "caught", "fled"
var leader_goal := Vector2i(-1, -1)

func _leader() -> Dictionary:
	for f in foes:
		if bool((f["m"] as Dictionary).get("captain", false)):
			return f
	return {}

## he runs when it goes badly (StrikeClock.captain_flees): for the room farthest from the squad
func _leader_step() -> void:
	var f := _leader()
	if f.is_empty() or leader_state in ["caught", "fled"]:
		return
	var m: Dictionary = f["m"]
	if float(m["hp"]) <= 0.0:
		return
	if leader_state == "":
		if not bool(f.get("aggro", false)) or float(m["stun"]) > 0.0:
			return
		var total := 0
		var left := 0
		for o in foes:
			if not is_same(o, f) and not bool(o.get("swarm", false)):
				total += 1
				if float((o["m"] as Dictionary)["hp"]) > 0.0:
					left += 1
		if not StrikeClock.captain_flees(float(m["hp"]) / float(m.get("hp_max", 150.0)), float(left) / maxf(1.0, float(total)), false):
			return
		var far := -1
		for rn in L["rooms"]:
			var c: Vector2i = L["console"][rn]
			if not L["walk"].has(c):
				continue
			var dmin := INF
			for p in party:
				dmin = minf(dmin, float(RuinGen.path(L, p["tile"], c).size()))
			if dmin > far and RuinGen.path(L, f["tile"], c).size() > 0:
				far = int(dmin)
				leader_goal = c
		if leader_goal.x < 0:
			return
		leader_state = "fleeing"
		m["fleeing"] = true
		m["strike"] = null
		f["path"] = RuinGen.path(L, f["tile"], leader_goal)
		_say("Their leader runs for it! Cut him off, or let him go.")
		return
	for p in party:
		if float((p["m"] as Dictionary)["hp"]) > 0.0 and Vector2(p["pos"]).distance_to(Vector2(f["pos"])) <= 1.1:
			leader_state = "caught"
			m["fleeing"] = false
			m["yield"] = true
			m["stun"] = 9999.0
			f["path"] = []
			GameState.ship.credits += 250.0
			_say("%s cuts him off: their leader is caught (a ransom of 250 MU, and what he knows)." % (p["m"] as Dictionary)["name"])
			return
	if Vector2i(f["tile"]) == leader_goal and (f["path"] as Array).is_empty():
		leader_state = "fled"
		m["fleeing"] = false
		m["hp"] = 0.0
		(f["spr"] as Node3D).visible = false
		f["fled"] = true
		_say("Their leader got away. The rest lose heart.")

## the chase sum: his time to where he is running against the nearest of ours
func chase_text() -> String:
	var f := _leader()
	if leader_state != "fleeing" or f.is_empty():
		return ""
	var his := Locomotion.path_left_m(f["pos"], f["path"])
	var best := INF
	for p in party:
		if float((p["m"] as Dictionary)["hp"]) > 0.0:
			best = minf(best, float(RuinGen.path(L, p["tile"], leader_goal).size()) * Ship3D.TILE)
	return "" if is_inf(best) else String(StrikeClock.catch_check(his, Locomotion.RUN_MS, best, Locomotion.RUN_MS)["text"])

## a live hostile in sight of the party
func _threat_seen() -> bool:
	for f in foes:
		if float((f["m"] as Dictionary)["hp"]) > 0.0 and fog.now.has(Vector2i(f["tile"])):
			return true
	return false

## a tracer from shooter to target, chest high
func _bolt(a: Vector3, b: Vector3, col: Color, gun := "") -> void:
	if ShotFx.lobbed(gun):
		ShotFx.throw(vp, a, b, gun)
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.06, 0.9)
	bm.material = _glow(col, 4.0)
	mi.mesh = bm
	vp.add_child(mi)
	bolts.append({"node": mi, "a": a, "b": b, "t": 0.0, "life": maxf(0.06, a.distance_to(b) / 45.0)})

func _step_bolts(delta: float) -> void:
	for bo in bolts:
		bo["t"] = float(bo["t"]) + delta
		var k := clampf(float(bo["t"]) / float(bo["life"]), 0.0, 1.0)
		var mi: MeshInstance3D = bo["node"]
		mi.position = Vector3(bo["a"]).lerp(bo["b"], k)
		if mi.position.distance_to(bo["b"]) > 0.02:
			mi.look_at(bo["b"], Vector3.UP)
		if k >= 1.0:
			mi.queue_free()
	bolts = bolts.filter(func(bo): return float(bo["t"]) < float(bo["life"]))

## click a foe: the whole party goes for them
func attack(fi: int) -> void:
	var f: Dictionary = foes[fi]
	go_to(f["tile"])
	_say("Attack %s!" % String((f["m"] as Dictionary)["name"]))

func _put_squad(tile: Vector2i) -> void:
	var rn: String = L["walk"][tile]
	var free: Array = (L["tiles"][rn] as Array).filter(func(c): return c != tile and L["walk"].has(c) and (hall == null or LightHallS.at(hall.h, c) < 0))
	free.sort_custom(func(a, b): return Vector2(a).distance_to(Vector2(tile)) < Vector2(b).distance_to(Vector2(tile)))
	for k in party.size():
		party[k]["tile"] = tile if k == 0 else free[mini(k - 1, free.size() - 1)]
		party[k]["pos"] = Vector2(party[k]["tile"])
		party[k]["path"] = []
	_look()

const LightHallS = preload("res://src/sim/LightHall.gd")
func _hall_demo() -> void:
	if not has_meta("in_hall"):
		set_meta("in_hall", t)
		for d in L["doors"]:
			for e in d:
				if String(L["walk"][e]) == String(L["hall"]["room"]):
					_put_squad(e)
					return
	if hall.done or t - float(get_meta("in_hall")) < 2.0 or not hall.job.is_empty() or not hall.moving.is_empty() or demo_t > 0.0:
		return
	demo_t = 0.5
	var mv: Array = LightHallS.next_move(hall.h)
	if not mv.is_empty():
		hall.sel = mv[1]
		hall.order(mv)

## the recorded demo: walk to the nearest room not yet seen, open the map now and then
func _demo(delta: float) -> void:
	demo_t -= delta
	for a in OS.get_cmdline_user_args():             # recordings: --halldemo, --slabdemo=wall|tablet
		if a == "--halldemo" and hall:
			_hall_demo()
			return
		if a.begins_with("--slabdemo=") and not has_meta("at_slab"):
			set_meta("at_slab", true)
			for s in slabs.slabs:
				if s["what"] == a.substr(11).trim_suffix("-near"):
					_put_squad(s["tile"] + (Vector2i(0, 1) if a.ends_with("-near") else Vector2i.ZERO))
			return
	if "--doordemo" in OS.get_cmdline_user_args() and not has_meta("at_door"):      # recordings: straight to a puzzle door
		set_meta("at_door", true)
		for lk in L["locks"]:
			if lk.has("puzzle"):
				party[0]["tile"] = lk["door"][0]
				party[0]["pos"] = Vector2(lk["door"][0])
				party[0]["path"] = []
				return
	if puzzle_box != null:                        # play it through, a move at a time
		if demo_t <= 0.0 and puzzle_box.has_method("play"):
			demo_t = 0.7
			puzzle_box.play(puzzle_box.DP.next_move(puzzle_box.s))
		return
	# hostiles in sight: set the sentry, lob a grenade at the leader, then fight
	for k in foes.size():
		var fm: Dictionary = foes[k]["m"]
		if float(fm["hp"]) > 0.0 and fog.now.has(Vector2i(foes[k]["tile"])):
			if sentry.is_empty():
				deploy_sentry()
			if grenades_left == 3 and Vector2(foes[k]["pos"]).distance_to(Vector2(party[0]["pos"])) > 2.5:
				throw_at(foes[k]["tile"])
			if demo_t <= 0.0:
				attack(k)
				demo_t = 1.5
			return
	var busy := false
	for p in party:
		if not (p["path"] as Array).is_empty():
			busy = true
	if busy or demo_t > 0.0 or not disarm.is_empty():
		return
	demo_t = 0.6
	demo_i += 1
	# the find is ours: down the lift once (to show it), then home
	if bool(L["find"]["taken"]) and not recalling:
		if level == 1 and not L["lift"].is_empty() and "--ruindeep" in OS.get_cmdline_user_args():
			take_lift()
		else:
			exit_ruin()
		return
	# the tracker shows them coming: weld the nearest door once, to show it (they will cut through)
	if not track.is_empty() and not has_meta("welded_once"):
		set_meta("welded_once", true)
		weld_nearest()
	# a spotted trap close by: disarm it first
	for tl in L["traps"]:
		var tr: Dictionary = L["traps"][tl]
		if bool(tr["spotted"]) and not bool(tr["done"]) and RuinGen.manhattan(party[0]["tile"], tl) <= 3:
			disarm_nearest()
			return
	if demo_i % 7 == 0 and not map_open:
		map_open = true
		demo_t = 2.5
		_say("The map keeps every room you have seen (M).")
		return
	map_open = false
	var here: Vector2i = party[0]["tile"]
	var best := Vector2i(-1, -1)
	var bd := INF
	for rn in L["rooms"]:
		if fog.seen.has(L["console"][rn]):
			continue
		var d: int = RuinGen.path(L, here, L["console"][rn]).size()
		if d > 0 and d < bd:
			bd = d
			best = L["console"][rn]
	if best.x < 0:
		# nothing open left: a key to fetch, or a locked door to work on
		for kk in L["keys"]:
			var key: Dictionary = L["keys"][kk]
			if not bool(key["taken"]) and RuinGen.path(L, here, key["tile"]).size() > 0:
				best = key["tile"]
		if best.x < 0:
			for lk in L["locks"]:
				if not bool(lk["open"]) and (not lk.has("key") or keys_held.has(lk["key"])):
					var d2: int = RuinGen.path(L, here, lk["door"][0]).size()
					if (d2 > 0 or here == Vector2i(lk["door"][0])) and d2 < bd:
						bd = d2
						best = lk["door"][0]
	if best.x >= 0:
		go_to(best)
		if demo_i == 4:
			yaw_i += 1

# --- the HUD and the map -----------------------------------------------------------------------
func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(0, 0, 640, VIEW.position.y), Color(0.02, 0.03, 0.05))
	var title := "%s RUINS" % ("FOREBEAR" if kind == "forebear" else "FEDERATION") + ("  L%d" % level if level > 1 else "")
	draw_string(font, Vector2(6, 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	var share: float = fog.explored_share(L)
	draw_string(font, Vector2(14 + font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x, 13), "%d%% seen" % int(share * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	var kit := "medkits %d  ·  grenades %d" % [int(GameState.ship.kit.get("medkit", 0)), grenades_left] + ("  ·  sentry %d rounds" % int(sentry["rounds"]) if not sentry.is_empty() else "")
	# (the commands are buttons along this bar now: M D W S G N L, 0 for the squad, 1–8 to drive one)
	var ly := VIEW.end.y + 10.0
	draw_rect(Rect2(0, VIEW.end.y, 640, 360 - VIEW.end.y), Color(UI.INK, 0.95))
	draw_string(font, Vector2(8, VIEW.end.y + 44), kit, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	for l in log_lines:
		draw_string(font, Vector2(8, ly), String(l), HORIZONTAL_ALIGNMENT_LEFT, 400, 7, UI.CREAM)
		ly += 11.0
	# the party: health, suit air (in thin air), radiation dose
	var px := 418.0
	var py := VIEW.end.y + 4.0
	for p in party:
		var m: Dictionary = p["m"]
		var rk := Tactics.rank_of(int(m.get("missions", 0)))
		draw_string(font, Vector2(px, py + 7), ("▶ " if is_same(p, drive.me()) else "") + String(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, 36, 6, UI.GOLD if is_same(p, drive.me()) else UI.CREAM)
		for c in rk:                                # one gold chevron per rank above Recruit
			draw_colored_polygon(PackedVector2Array([Vector2(px + 38 + c * 4, py + 2), Vector2(px + 40 + c * 4, py + 5), Vector2(px + 42 + c * 4, py + 2)]), UI.GOLD)
		var hp_max := 100.0 + float(Tactics.rank_bonus(int(m.get("missions", 0)))["hp"])
		draw_rect(Rect2(px + 50, py + 2, 60, 4), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(px + 50, py + 2, 60 * clampf(float(m["hp"]) / hp_max, 0.0, 1.0), 4), UI.LOGO if float(m["hp"]) > 40.0 else UI.DANGER)
		var air_f := float(m["air"]) / RuinRules.SUIT_AIR_S
		if bool(m.get("downed", false)):
			var st := "KILLED" if bool(m.get("dead", false)) else ("STABLE" if bool(m.get("stable", false)) else ("DOWN" if is_inf(float(m["bleed"])) else "DOWN %d s" % ceili(float(m["bleed"]))))
			draw_string(font, Vector2(px + 114, py + 7), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.DANGER if st != "STABLE" else UI.GOLD)
		elif air_f < 0.999:
			draw_rect(Rect2(px + 114, py + 2, 40 * air_f, 4), Color(0.45, 0.8, 1.0))
			draw_string(font, Vector2(px + 156, py + 7), "air %d s" % int(m["air"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
		elif float(m["dose"]) > 0.0:
			draw_string(font, Vector2(px + 114, py + 7), "dose %d mSv" % int(m["dose"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.DANGER if float(m["dose"]) > RuinRules.DOSE_LIMIT else UI.PALE)
		else:                                       # what they are doing just now
			var dw := drive.arms.doing(p) as Array
			draw_string(font, Vector2(px + 114, py + 7), String(dw[0]).to_lower(), HORIZONTAL_ALIGNMENT_LEFT, 104, 6, dw[1])
		py += minf(10.0, 72.0 / maxf(1.0, float(party.size())))      # up to 8 rows in the strip

func _on_overlay_draw() -> void:
	var font := get_theme_default_font()
	if not map_open:
		# health over everyone in a fight or hurt, damage numbers rising
		var units: Array = []
		for p in party:
			units.append(p)
		for f in foes:
			if (f["spr"] as Node3D).visible:
				units.append(f)
		for u in units:
			var m: Dictionary = u["m"]
			if float(m["hp"]) <= 0.0 or (float(m["hp"]) >= 99.0 and int(m["team"]) == 0 and String(m.get("act", "")) != "fight"):
				continue
			var w: Vector3 = (u["spr"] as Node3D).position + Vector3(0, 2.3, 0)
			if cam.is_position_behind(w):
				continue
			var sp: Vector2 = cam.unproject_position(w) / float(SS) + VIEW.position
			var mx := 150.0 if int(m["team"]) == 1 and float(m["hp"]) > 100.0 else 100.0
			overlay.draw_rect(Rect2(sp + Vector2(-9, 0), Vector2(18, 3)), Color(0, 0, 0, 0.75))
			overlay.draw_rect(Rect2(sp + Vector2(-9, 0), Vector2(18 * clampf(float(m["hp"]) / maxf(mx, float(m["hp"])), 0.0, 1.0), 3)), UI.LOGO if int(m["team"]) == 0 else UI.DANGER)
		# who is fighting whom, hand to hand: a thin line between each pair's feet
		for u in party + foes:
			var um: Dictionary = u["m"]
			var fi := int(um.get("foe_i", -1))
			if fi < 0 or fi >= fighters.size() or bool(um.get("gun_on", false)) or String(um.get("act", "")) != "fight" or float(um["hp"]) <= 0.0:
				continue
			var vs = _spr_of(fighters[fi])
			if vs == null or not (vs as Node3D).visible:
				continue
			var a3: Vector3 = (u["spr"] as Node3D).position
			var b3: Vector3 = (vs as Node3D).position
			if cam.is_position_behind(a3) or cam.is_position_behind(b3):
				continue
			var fa: Vector2 = cam.unproject_position(a3) / float(SS) + VIEW.position
			var fb: Vector2 = cam.unproject_position(b3) / float(SS) + VIEW.position
			var pc := Color(1, 1, 1, 0.45) if int(um["team"]) == 0 else Color(1.0, 0.45, 0.4, 0.45)
			overlay.draw_line(fa, fb, pc, 1.0, true)
			overlay.draw_arc(fa, 4.0, 0, TAU, 12, pc, 1.0, true)
		# strikes being read: the dodge sum over ours who are aimed at (not on Stretch), OPEN over a foe recovering
		var font3 := get_theme_default_font()
		for u in party + foes:
			var am: Dictionary = u["m"]
			var sf = am.get("strike", null)
			if sf == null or float(am["hp"]) <= 0.0 or not (u["spr"] as Node3D).visible:
				continue
			var tgt = am.get("strike_on", null)
			if String(sf["state"]) == "windup" and tgt != null and int(tgt["team"]) == 0 and int(sf["tick"]) >= int(sf["clock"]["lock"]):
				var txt := Strikes.dodge_text(am, Downed.tier())
				var ts = _spr_of(tgt)
				if txt != "" and ts != null and not cam.is_position_behind((ts as Node3D).position):
					var hp3: Vector2 = cam.unproject_position((ts as Node3D).position + Vector3(0, 2.3, 0)) / float(SS) + VIEW.position + Vector2(0, -8)
					var tw := font3.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
					overlay.draw_rect(Rect2(hp3 + Vector2(-tw * 0.5 - 3, -9), Vector2(tw + 6, 9)), Color(0.25, 0.02, 0.02, 0.85))
					overlay.draw_string(font3, hp3 + Vector2(-tw * 0.5, -2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
			elif String(sf["state"]) == "recovery" and int(am["team"]) == 1 and not cam.is_position_behind((u["spr"] as Node3D).position):
				var op: Vector2 = cam.unproject_position((u["spr"] as Node3D).position + Vector3(0, 2.7, 0)) / float(SS) + VIEW.position
				overlay.draw_string(font3, op + Vector2(-10, 0), "OPEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
		# their leader running: a marker on him and the chase sum
		var lf := _leader()
		if leader_state == "fleeing" and not lf.is_empty() and (lf["spr"] as Node3D).visible and not cam.is_position_behind((lf["spr"] as Node3D).position):
			var ch: Vector2 = cam.unproject_position((lf["spr"] as Node3D).position + Vector3(0, 3.0, 0)) / float(SS) + VIEW.position
			overlay.draw_colored_polygon(PackedVector2Array([ch + Vector2(-5, -8), ch + Vector2(5, -8), ch]), UI.GOLD)
			var ctx := chase_text()
			if ctx != "":
				var f4 := get_theme_default_font()
				var tw := f4.get_string_size(ctx, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
				overlay.draw_rect(Rect2(ch + Vector2(-tw * 0.5 - 3, -20), Vector2(tw + 6, 9)), Color(0.02, 0.03, 0.05, 0.85))
				overlay.draw_string(f4, ch + Vector2(-tw * 0.5, -13), ctx, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
		# the downed: a bleed-out bar with the time left, and the sum for the nearest squadmate to reach them
		for p in party:
			var dm: Dictionary = p["m"]
			if not bool(dm.get("downed", false)) or bool(dm.get("dead", false)) or bool(dm.get("stable", false)):
				continue
			var wd: Vector3 = (p["spr"] as Node3D).position + Vector3(0, 1.2, 0)
			if cam.is_position_behind(wd):
				continue
			var sd: Vector2 = cam.unproject_position(wd) / float(SS) + VIEW.position
			var left := float(dm["bleed"])
			var share := 1.0 if is_inf(left) else clampf(left / maxf(1.0, float(dm["bleed0"])), 0.0, 1.0)
			overlay.draw_rect(Rect2(sd + Vector2(-22, -4), Vector2(44, 5)), Color(0, 0, 0, 0.8))
			overlay.draw_rect(Rect2(sd + Vector2(-21, -3), Vector2(42 * share, 3)), UI.DANGER.lerp(UI.GOLD, share))
			if float(dm["stab_t"]) > 0.0:
				overlay.draw_rect(Rect2(sd + Vector2(-21, 2), Vector2(42 * clampf(float(dm["stab_t"]) / Downed.STAB_S, 0.0, 1.0), 2)), UI.LOGO)
			var near := _nearest_up(p)
			var txt: String = Downed.reach_text(near * Ship3D.TILE, Locomotion.RUN_MS, left) if not is_inf(near) else "nobody standing"
			var font2 := get_theme_default_font()
			var tw := font2.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
			overlay.draw_rect(Rect2(sd + Vector2(-tw * 0.5 - 3, 5), Vector2(tw + 6, 9)), Color(0, 0, 0, 0.75))
			overlay.draw_string(font2, sd + Vector2(-tw * 0.5, 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
		for u in units:                                     # what they say
			var sm: Dictionary = u["m"]
			var sw: Vector3 = (u["spr"] as Node3D).position + Vector3(0, 2.6, 0)
			if float(sm.get("said_t", 0.0)) > 0.0 and float(sm["hp"]) > 0.0 and not cam.is_position_behind(sw):
				UI.speech(overlay, font, cam.unproject_position(sw) / float(SS) + VIEW.position + Vector2(0, -6), String(sm["said"]), int(sm["team"]) == 0, float(sm["said_t"]))
		if not dice_line.is_empty():
			var dw := font.get_string_size(String(dice_line["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			var dp := Vector2(320.0 - dw * 0.5, VIEW.position.y + 26.0)
			var da := minf(1.0, float(dice_line["life"]))
			overlay.draw_rect(Rect2(dp + Vector2(-6, -9), Vector2(dw + 12, 13)), Color(0.02, 0.06, 0.05, 0.8 * da))
			overlay.draw_string(font, dp, String(dice_line["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(UI.GOLD, da))
		for pp in pops:
			var w2: Vector3 = pp["at"]
			if cam.is_position_behind(w2):
				continue
			var sp2: Vector2 = cam.unproject_position(w2) / float(SS) + VIEW.position + Vector2(14, 4 - (1.0 - float(pp["life"])) * 14.0)    # damage numbers: a lane right of the bar
			overlay.draw_string_outline(font, sp2, String(pp["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(0, 0, 0, minf(1.0, float(pp["life"]) * 2.0)))
			overlay.draw_string(font, sp2, String(pp["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(pp["col"], minf(1.0, float(pp["life"]) * 2.0)))
	if briefed:
		_draw_tracker()
		if not map_open:
			drive.draw_over(overlay, font)
			drive.draw_mini(overlay, font)
	if hall and not map_open:
		hall.draw_over(overlay)
	if map_open:
		_draw_map(font)

## the explored plan: floor that has been seen, doors, the party, room names, a grid and a scale bar
func _draw_map(font: Font) -> void:
	var box := Rect2(60, 30, 520, 244)
	overlay.draw_rect(box, Color(0.03, 0.05, 0.08, 0.95))
	overlay.draw_rect(box, UI.GOLD, false, 1.0)
	var s := minf((box.size.x - 20) / float(L["W"]), (box.size.y - 34) / float(L["H"]))
	var o := box.position + Vector2(10, 22)
	overlay.draw_string(font, box.position + Vector2(8, 13), "MAP — %s ruins, %s" % [kind.capitalize(), world.replace("_", " ")], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	for x in range(0, int(L["W"]) + 1, 5):
		overlay.draw_line(o + Vector2(x * s, 0), o + Vector2(x * s, L["H"] * s), Color(1, 1, 1, 0.05), 1.0)
	for y in range(0, int(L["H"]) + 1, 5):
		overlay.draw_line(o + Vector2(0, y * s), o + Vector2(L["W"] * s, y * s), Color(1, 1, 1, 0.05), 1.0)
	for tl in fog.seen:
		var hall: bool = String(L["walk"][tl]) == "HALL"
		var col := Color(0.42, 0.46, 0.52) if not hall else Color(0.3, 0.32, 0.36)
		if fog.now.has(tl):
			col = col.lightened(0.25)
		overlay.draw_rect(Rect2(o + Vector2(tl) * s, Vector2(s, s)), col)
	for dr in L["doors"]:
		if fog.seen.has(dr[0]) or fog.seen.has(dr[1]):
			var mid := (Vector2(dr[0]) + Vector2(dr[1]) + Vector2.ONE) * 0.5 * s + o
			overlay.draw_rect(Rect2(mid - Vector2(s, s) * 0.25, Vector2(s, s) * 0.5), Color(0.95, 0.75, 0.25))
	for rn in L["rooms"]:
		if fog.seen.has(L["console"][rn]):
			var r: Rect2i = L["rooms"][rn]
			overlay.draw_string(font, o + Vector2(r.position) * s + Vector2(1, -2), String(L["names"][rn]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
	for p in party:
		overlay.draw_circle(o + (Vector2(p["pos"]) + Vector2(0.5, 0.5)) * s, maxf(2.0, s * 0.4), UI.LOGO)
	# scale bar: 5 tiles = 10 m
	var sb := Vector2(box.end.x - 10 - 5 * s, box.end.y - 8)
	overlay.draw_line(sb, sb + Vector2(5 * s, 0), UI.CREAM, 2.0)
	overlay.draw_line(sb + Vector2(0, -3), sb + Vector2(0, 3), UI.CREAM, 1.0)
	overlay.draw_line(sb + Vector2(5 * s, -3), sb + Vector2(5 * s, 3), UI.CREAM, 1.0)
	overlay.draw_string(font, sb + Vector2(0, -5), "10 m  (1 square = %d m)" % int(RuinGen.TILE_M), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
