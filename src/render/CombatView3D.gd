extends Control
## The close fight as one HD-2D diorama: both locked ships side by side in the same lit 3D world,
## at the same scale, joined by the boarding tube and grapples. Ours is framed in teal, theirs in red.
## One tilted camera (like a pixel-art RPG): Q / E turn it in 90° steps, the wheel zooms towards
## the pointer, middle-drag or the arrow keys pan. Crew are the painted rigs (RigFighter3D; pixel sprites for bodies without one) that
## pick their facing from the camera, so turning the camera turns the figures with it.
## CloseCombat still runs the fight in its 2D "logic" pixels; this class converts.

const Ship3D = preload("res://src/render/Ship3D.gd")
const EnvKit = preload("res://src/render/EnvKit.gd")
const PixelSprite3D = preload("res://src/render/PixelSprite3D.gd")
const FighterSprites = preload("res://src/render/FighterSprites.gd")
const Locomotion = preload("res://src/sim/Locomotion.gd")
const Fog = preload("res://src/sim/Fog.gd")
const ShotFx = preload("res://src/render/ShotFx.gd")
const GearModel = preload("res://src/render/GearModel.gd")
const SpaceMood = preload("res://src/render/SpaceMood.gd")
const ShipLayout = preload("res://src/sim/ShipLayout.gd")
const RuinStone = preload("res://src/render/RuinStone.gd")

const SS := 2                     # render at twice the 640×360 screen for crisp pixels
const PITCH := -52.0              # the one diorama angle
const GAP := 5.0                  # metres of space between the two hulls (the tube crosses it)
const TONE := {                   # warm rooms where people live and steer, cool where machines work
	"BRIDGE": Color(1.0, 0.86, 0.62), "QUARTERS": Color(1.0, 0.8, 0.6), "MEDBAY": Color(0.95, 0.95, 0.85),
	"LAB": Color(0.75, 0.95, 0.9), "COMMS": Color(1.0, 0.88, 0.7), "BAY": Color(0.95, 0.9, 0.8),
	"WEAPONS": Color(1.0, 0.7, 0.55), "REACTOR": Color(0.55, 1.0, 0.8), "ENGINES": Color(1.0, 0.72, 0.45),
	"SHIELDS": Color(0.6, 0.8, 1.0), "O2": Color(0.65, 0.9, 1.0)}

var cc                            # the CloseCombat scene
var rect: Rect2                   # the battle view on screen
var rects: Array = []             # [rect, rect]: both ships share the one view now
var vp: SubViewport
var vps: Array = []
var cam: Camera3D
var cams: Array = []
var ships: Array = []
var show: TextureRect
var shows: Array = []
var yaw_i := 0                    # 90° steps
var yaw := 0.0
var zoom := 1.0
var zoom_to := 1.0
var pan := Vector3.ZERO           # metres the view has been slid from the middle
var pan_to := Vector3.ZERO
var focus_room := ""              # --focus=ROOM centres the camera on one of our rooms (for close shots)
var only := -1                    # a one-ship boarding: just this deck, under fog of war (cc.one_ship)
var fog: Fog
var fog_mm: MultiMesh
var fog_tiles: Array = []
var cam_c := Vector3.ZERO         # the eased camera aim and distance
var cam_d := 0.0
var spot := {}                    # crew index -> where they stand this frame (before spreading)
var spot_side := {}
var spread_off := {}
var slot_off := {}                # crew index -> eased place on their tile (metres)
var slot_now := {}              # crew index -> eased offset that keeps figures apart
var crew_spr := {}                # crew index -> RigFighter3D (or PixelSprite3D)
var crew_ring := {}               # crew index -> selection ring
var marks: Array = []             # move markers: {node, mat, life}
var sparks: Array = []            # one-shot spark bursts: {node, life}
var frames: Array = []            # per side: {mat, col}
var tube: Node3D
var arcs: Array = []              # swing arcs the overlay draws: {at, dir, side, big, life, team}
var shake := 0.0                  # camera shake (metres), from heavy blows and hits on the hull
var bubbles: Array = []           # shield flashes: {node, mat, life}
var room_spark_t := 0.0
var tube_a := Vector3.ZERO        # the tube's mouth on our hull and on theirs (floor level)
var tube_b := Vector3.ZERO
var t := 0.0
const TILT := preload("res://src/render/tiltshift.gdshader")
# finisher cam (Black Flag, Sifu): when someone is knocked down the camera pushes in on them
# and the fight drops to slow motion for a moment. Timed in unslowed game seconds so slow motion can't stretch it.
const KILLCAM_S := 1.5
var kc_side := -1
var kc_at := Vector3.ZERO
var kc_clock := 0.0              # game seconds, not slowed by the slow motion
var kc_t0 := 0.0                 # kc_clock when it started
var kc_next := 0.0               # not again before this real time
var killcam_on := GameState.finisher_cam and not "--nokillcam" in OS.get_cmdline_user_args()

func setup(combat, view_rect: Rect2, _unused: Rect2 = Rect2()) -> void:
	cc = combat
	rect = view_rect
	rects = [rect, rect]
	kc_next = kc_clock + 4.0      # not for the crew stunned as a boarding starts
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	vp = SubViewport.new()
	vp.size = Vector2i(rect.size * SS)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	vps = [vp, vp]
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.016, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.56, 0.72)
	e.ambient_light_energy = 0.5
	if int(cc.one_ship) >= 0 and not "--brightdeck" in OS.get_cmdline_user_args():
		e.ambient_light_color = Color8(72, 80, 108)   # inside one ship: dark and cold, the lamps make the pools
		e.ambient_light_energy = 0.4
		e.glow_intensity = 0.35                  # less bloom: lamps glow, they don't wash the fight out
		e.glow_hdr_threshold = 1.2
		e.fog_enabled = true
		e.fog_light_color = Color(0.05, 0.06, 0.1)
		e.fog_density = 0.01
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.glow_bloom = 0.08
	e.glow_hdr_threshold = 0.9
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()           # a soft key light from the upper left, with shadows
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.light_energy = 0.55 if int(cc.one_ship) < 0 or "--brightdeck" in OS.get_cmdline_user_args() else 0.12
	sun.light_color = Color(0.85, 0.9, 1.0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL     # one shadow pass, not four (3D crew: 4× fewer shadow triangles)
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_blur = 2.0
	vp.add_child(sun)
	only = int(cc.one_ship)
	if only < 0:
		_stars()
	for side in 2:
		var ship: Node3D = Ship3D.new()
		vp.add_child(ship)
		if side == 1:
			ship.race = String(cc.c.get("race", ""))          # a hull built from that race's painting, if there is one
		var ek := _envkit_style(side)
		ship.shell = ek == ""                             # the env kit lays its own floors and walls
		ship.build(cc.lay[side], _deck_key(side), side)
		if ek != "":
			RuinStone.calm_kit(ek)
			kit_info[side] = EnvKit.dress_deck(ship, cc.lay[side], ek)
			RuinStone.grime(ship, cc.lay[side])
			# low walls seen from far off: half height in the diorama (no cutaway), 1.5 m on a boarded deck
			RuinStone.low_kit(kit_info[side], 0.6 if int(cc.one_ship) == side else 0.5)
			if not "--kitfloor" in OS.get_cmdline_user_args():
				RuinStone.clean_floor(kit_info[side], ek)     # flat plates behind the figures (painted in the race's deck when there is one)
			RuinStone.chunk_kit(kit_info[side])            # lights redraw only the blocks they reach
			if (cc.lay[side].get("drops", {}) as Dictionary).size() > 0:
				EnvKit.pit(ship, ek, cc.lay[side]["drops"])
		ships.append(ship)
	# side by side, same scale, middles level: ours on the left (nose right), theirs on the right (nose left)
	var w0 := float(cc.lay[0]["W"]) * Ship3D.TILE
	var h0 := float(cc.lay[0]["H"]) * Ship3D.TILE
	var h1 := float(cc.lay[1]["H"]) * Ship3D.TILE
	ships[1].position = Vector3(w0 + GAP, 0.0, (h0 - h1) * 0.5)
	for side in 2:
		for rn in (ships[side] as Node3D).room_lights:
			var lt: OmniLight3D = ships[side].room_lights[rn]
			lt.light_color = TONE.get(rn, Color(1, 0.95, 0.88))
	for side in 2:
		# a cutaway diorama: the outer hull model is hidden and each deck sits on a dark plinth
		var hold: Node3D = ships[side].get_child(0)        # Ship3D.build adds the hull holder first
		hold.visible = false
		if only >= 0 and side != only:
			(ships[side] as Node3D).visible = false      # one ship at a time: the other is not drawn at all
			continue
		_plinth(side)
	if only < 0:
		_frame(0, Color(0.25, 0.85, 0.8))
		_frame(1, Color(1.0, 0.22, 0.18))
		_tube()
	else:
		_make_fog()
		if not "--brightdeck" in OS.get_cmdline_user_args():
			_mood()
	_door_marks()
	_hatch_marks()
	_vent_marks()
	fill = RuinStone.fill_light(vp)
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.far = 500.0
	vp.add_child(cam)
	cams = [cam, cam]
	show = TextureRect.new()
	show.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	show.stretch_mode = TextureRect.STRETCH_SCALE
	show.texture = vp.get_texture()
	show.position = rect.position
	show.size = rect.size
	show.mouse_filter = Control.MOUSE_FILTER_IGNORE
	show.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if not "--notilt" in OS.get_cmdline_user_args():
		var sm := ShaderMaterial.new()          # HD-2D tilt-shift and vignette
		sm.shader = TILT
		sm.set_shader_parameter("hq", not (OS.has_feature("mobile") or OS.has_feature("web")))
		sm.set_shader_parameter("band", 0.3)
		sm.set_shader_parameter("strength", 2.0)
		show.material = sm
	add_child(show)
	shows = [show, show]
	_make_crew()
	_place_cam(1.0)

# --- one-ship boarding: fog of war over the deck, as in the ruins ---------------------------------
func _make_fog() -> void:
	fog = Fog.new()
	var L: Dictionary = cc.lay[only]
	fog_mm = MultiMesh.new()
	fog_mm.transform_format = MultiMesh.TRANSFORM_3D
	fog_mm.use_colors = true
	var qm := QuadMesh.new()
	qm.size = Vector2(Ship3D.TILE, Ship3D.TILE) * 1.02
	qm.orientation = PlaneMesh.FACE_Y
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.vertex_color_use_as_albedo = true
	qm.material = fm
	fog_mm.mesh = qm
	fog_tiles = L["walk"].keys()
	fog_mm.instance_count = fog_tiles.size()
	fog_low.clear()
	for k in fog_tiles.size():
		fog_low.append(false)
		_fog_at(k)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = fog_mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)
	_look()

## a tile's dark cover hangs over the walls, so from the camera it falls one tile further back: over whoever walks
## there. Where that tile is better seen, the cover lies on the floor instead (the next one still hides the room).
var fog_low: Array = []
func _fog_at(k: int) -> void:
	var h: float = 0.04 if bool(fog_low[k]) else (2.6 if kit_info.has(only) else Ship3D.WALL_H + 0.05)
	fog_mm.set_instance_transform(k, Transform3D(Basis(), w3(only, Vector2(fog_tiles[k])) + Vector3(0, h, 0)))

## the deck in the dark (Rain Hollow, in space): the white kit takes the race's hull colour, lamps in the
## race's colours with flicker and strobes, the glow layer, drips, steam, sparks and scorch marks
var fill: DirectionalLight3D
var kit_info := {}                # side -> EnvKit.dress_deck info (walls for the cutaway)
var mood: Node3D
var key_light: OmniLight3D
func _mood() -> void:
	var race := "terran" if only == 0 else String(cc.c.get("race", "terran"))
	if race in ["sol", "human"]:
		race = "terran"
	var ship: Node3D = ships[only]
	if not kit_info.has(only):
		SpaceMood.darken(ship, SpaceMood.DECK_TINT.get(race, SpaceMood.DECK_TINT["terran"]))   # the old white kit only
	# a soft key light that follows the fight, so faces and weapons read (no shadows: it is cheap)
	key_light = OmniLight3D.new()
	key_light.light_color = Color(1.0, 0.92, 0.82)
	key_light.light_energy = 0.9
	key_light.omni_range = 8.0
	key_light.omni_attenuation = 1.4
	vp.add_child(key_light)
	mood = SpaceMood.new()
	mood.pool_att = 1.1
	mood.halls_lit = true                              # wider pools than the ruins: the deck plan must still read
	ship.add_child(mood)
	var L: Dictionary = cc.lay[only].duplicate()
	L["seed"] = "%s|%d" % [race, only]
	mood.setup(ship, L, race, OS.has_feature("mobile") or OS.has_feature("web"))

## what our people on this deck can see now (and have seen)
func _look() -> void:
	var eyes: Array = []
	for i in cc.crew.size():
		var m: Dictionary = cc.crew[i]
		if int(m["team"]) == 0 and int(m["ship"]) == only and float(m["hp"]) > 0.0 and float(m["fly"]) <= 0.0:
			eyes.append(Vector2i(m["tile"]))
	fog.reveal(cc.lay[only], eyes)
	var back := Vector2i(Vector2(0, -1).rotated(-yaw_i * PI / 2.0).round())      # away from the camera
	var walk: Dictionary = cc.lay[only]["walk"]
	for k in fog_tiles.size():
		var tl: Vector2i = fog_tiles[k]
		var st: int = fog.state(tl)
		fog_mm.set_instance_color(k, Color(0, 0, 0, [0.97, 0.55, 0.0][st]))
		var low: bool = walk.has(tl + back) and fog.state(tl + back) > st
		if low != bool(fog_low[k]):
			fog_low[k] = low
			_fog_at(k)

## is this person drawn? Ours on this deck always; theirs only where we can see them (the fallen where we saw them)
func crew_shown(i: int) -> bool:
	if only < 0:
		return true
	var m: Dictionary = cc.crew[i]
	if int(m["ship"]) != only or float(m["fly"]) > 0.0:
		return false
	if int(m["team"]) == 0:
		return true
	var tl := Vector2i(m["tile"])
	return fog.now.has(tl) or (float(m["hp"]) <= 0.0 and fog.seen.has(tl))

## has anyone of ours seen into this room?
func room_seen(rn: String) -> bool:
	if only < 0:
		return true
	var r: Rect2i = cc.lay[only]["rooms"][rn]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if fog.seen.has(Vector2i(x, y)):
				return true
	return false

func _deck_key(side: int) -> String:
	if cc.lay[side].get("kind", "") == "ship":
		return "ship"                                 # a full-size deck: none of the small decks' painted rooms
	if side == 0:
		return "S"
	return String(cc.RACE_DECK.get(String(cc.c["race"]), "A"))

## a deck tile (logic tile coordinates) of either ship, in the shared world
func w3(side: int, tp: Vector2) -> Vector3:
	return (ships[side] as Node3D).position + ships[side].tile3(tp)

func ship_box(side: int) -> AABB:
	var L: Dictionary = cc.lay[side]
	return AABB((ships[side] as Node3D).position, Vector3(float(L["W"]) * Ship3D.TILE, 2.5, float(L["H"]) * Ship3D.TILE))

# --- the diorama dressing: star dust below, ship frames, the boarding tube ----------------------
func _stars() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	qm.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	qm.material = m
	mm.mesh = qm
	mm.instance_count = 420 if DisplayServer.get_name() != "headless" else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in mm.instance_count:
		var p := Vector3(rng.randf_range(-60, 130), rng.randf_range(-40, -14), rng.randf_range(-60, 80))
		mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.6, 2.2)), p))
		var b := rng.randf_range(0.35, 1.0)
		mm.set_instance_color(k, Color(b, b, b * 1.1) if rng.randf() > 0.15 else Color(1.0, 0.85, 0.55) * b)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	vp.add_child(mi)

func _glow_mat(col: Color, energy: float = 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func _plinth(side: int) -> void:
	var box := ship_box(side).grow(0.6)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(box.size.x, 1.2, box.size.z)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.09, 0.1, 0.13) if side == 0 else Color(0.13, 0.08, 0.09)
	m.roughness = 0.8
	m.metallic = 0.3
	bm.material = m
	mi.mesh = bm
	mi.position = Vector3(box.get_center().x, -0.62, box.get_center().z)
	vp.add_child(mi)

## a glowing line round the deck, with corner brackets: teal for ours, red for the enemy
func _frame(side: int, col: Color) -> void:
	var box := ship_box(side).grow(0.9)
	var mat := _glow_mat(col, 1.4)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var root := Node3D.new()
	vp.add_child(root)
	var y := 0.08
	var a := box.position
	var b := box.position + box.size
	var edges := [[Vector3(a.x, y, a.z), Vector3(b.x, y, a.z)], [Vector3(b.x, y, a.z), Vector3(b.x, y, b.z)],
		[Vector3(b.x, y, b.z), Vector3(a.x, y, b.z)], [Vector3(a.x, y, b.z), Vector3(a.x, y, a.z)]]
	for ed in edges:
		_bar(root, ed[0], ed[1], 0.07, mat)
	for cx in [a.x, b.x]:
		for cz in [a.z, b.z]:
			_bar(root, Vector3(cx, 0.0, cz), Vector3(cx, 1.6, cz), 0.1, mat)      # corner posts
	frames.append({"mat": mat, "col": col})

func _bar(parent: Node, p0: Vector3, p1: Vector3, thick: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thick, thick, maxf(0.01, p0.distance_to(p1)))
	bm.material = mat
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = (p0 + p1) * 0.5
	if p0.distance_to(p1) > 0.01:
		var up := Vector3.UP if absf((p1 - p0).normalized().y) < 0.99 else Vector3.RIGHT
		mi.look_at_from_position(mi.position, p1, up)
	return mi

## the boarding tube between the hulls, with two grapple cables and a ring every metre
func _tube() -> void:
	tube = Node3D.new()
	vp.add_child(tube)
	var L0: Dictionary = cc.lay[0]
	var L1: Dictionary = cc.lay[1]
	var x0 := float(L0["W"]) * Ship3D.TILE - 0.2
	var x1 := (ships[1] as Node3D).position.x + 0.2
	var z := float(L0["H"]) * Ship3D.TILE * 0.5
	if L0.get("kind", "") == "ship" and L1.get("kind", "") == "ship":
		# full-size decks: the tube runs between the two airlocks, along the outer row past the bows
		var a0: Vector2i = cc._airlock(0)
		var a1: Vector2i = cc._airlock(1)
		x0 = (float(a0.x) + 1.0) * Ship3D.TILE
		x1 = (ships[1] as Node3D).position.x + float(a1.x) * Ship3D.TILE
		z = (float(a0.y) + 0.5) * Ship3D.TILE
	var y := 0.9
	tube_a = Vector3(x0 - 0.6, 0.0, z)
	tube_b = Vector3(x1 + 0.6, 0.0, z)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.55, 0.8, 1.0, 0.22)
	glass.emission_enabled = true
	glass.emission = Color(0.3, 0.6, 0.9)
	glass.emission_energy_multiplier = 0.25
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cy := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.95
	cm.bottom_radius = 0.95
	cm.height = x1 - x0
	cm.material = glass
	cy.mesh = cm
	cy.rotation_degrees = Vector3(0, 0, 90)
	cy.position = Vector3((x0 + x1) * 0.5, y, z)
	cy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tube.add_child(cy)
	var rib := _glow_mat(Color(0.55, 0.85, 1.0), 0.9)
	var n := int((x1 - x0) / 1.0)
	for k in n + 1:
		var r := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.92
		tm.outer_radius = 1.04
		tm.material = rib
		r.mesh = tm
		r.rotation_degrees = Vector3(0, 0, 90)
		r.position = Vector3(lerpf(x0, x1, float(k) / maxf(1.0, n)), y, z)
		tube.add_child(r)
	var cable := _glow_mat(Color(1.0, 0.75, 0.3), 0.6)
	for dz in [-3.2, 3.2]:
		_bar(tube, Vector3(x0 - 1.2, 0.4, z + dz), Vector3(x1 + 1.2, 0.4, z + dz * 0.8), 0.06, cable)
		var claw := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.height = 0.44
		sm.material = cable
		claw.mesh = sm
		claw.position = Vector3(x1 + 1.2, 0.4, z + dz * 0.8)
		tube.add_child(claw)

## doors made obvious: a glowing sill across every doorway, green when open, amber shut, red when sealed
var door_marks: Array = []        # {side, a, b, mat}
func _door_marks() -> void:
	for side in 2:
		for dr in cc.lay[side]["doors"]:
			var a: Vector2i = dr[0]
			var b: Vector2i = dr[1]
			var mid := w3(side, (Vector2(a) + Vector2(b)) * 0.5)
			var along_z := a.x != b.x                  # the wall runs along z, so the sill does too
			var half := Vector3(0, 0, 0.55) if along_z else Vector3(0.55, 0, 0)
			var mat := _glow_mat(Color(1.0, 0.75, 0.25), 1.2)
			_bar(vp, mid - half + Vector3(0, 0.07, 0), mid + half + Vector3(0, 0.07, 0), 0.16, mat)
			door_marks.append({"side": side, "a": a, "b": b, "mat": mat, "signs": _door_signs(side, a, b, mid)})

## full-size decks: a plate over each door with the code of the room it opens into, on the side you
## read it from before going in (Label3D, facing the camera, shown once that spot has been seen)
func _door_signs(side: int, a: Vector2i, b: Vector2i, mid: Vector3) -> Array:
	var out: Array = []
	var L: Dictionary = cc.lay[side]
	if L.get("kind", "") != "ship":
		return out
	for pair in [[a, b], [b, a]]:
		var inside: Vector2i = pair[0]
		var outside: Vector2i = pair[1]
		var rn: String = L["walk"].get(inside, "")
		if not L["rooms"].has(rn):
			continue
		var lb := Label3D.new()
		lb.text = ShipLayout.code(L, rn)
		lb.font_size = 44
		lb.pixel_size = 0.0085
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.modulate = Color(1.0, 0.82, 0.4)
		lb.outline_size = 12
		lb.outline_modulate = Color(0.02, 0.02, 0.03, 0.95)
		lb.position = mid + Vector3(float(outside.x - inside.x), 0.0, float(outside.y - inside.y)) * 0.45 + Vector3(0, 1.95, 0)
		lb.visible = false
		vp.add_child(lb)
		out.append({"label": lb, "at": outside, "dk": ShipLayout.dkey(a, b), "room": rn, "code": lb.text})
	return out

## our lander, set down in the middle of their hangar (the hangar entry): the same model the Hangar shows
func show_lander(side: int) -> void:
	var L: Dictionary = cc.lay[side]
	if not L["rooms"].has("HANGAR"):
		return
	var root := Node3D.new()
	vp.add_child(root)
	var HM = load("res://src/render/HangarModels.gd")
	var s = GameState.ship
	if HM and s:
		HM.new().build_lander(root, s.modules, s.module_table)
	var aabb := AABB()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		aabb = aabb.merge((mi as MeshInstance3D).get_aabb()) if aabb.size != Vector3.ZERO else (mi as MeshInstance3D).get_aabb()
	var r: Rect2i = L["rooms"]["HANGAR"]
	var span := maxf(maxf(aabb.size.x, aabb.size.z), aabb.size.y * 1.4)
	if span > 0.01:
		root.scale = Vector3.ONE * minf(1.0, 5.5 / span)      # 5.5 m across and lower than the walls' view line: the whole pod in frame
	root.position = w3(side, Rect2(r).get_center() - Vector2(0.5, 0.5))
	lander_node = root
var lander_node: Node3D

## keycards on the floor: a small glowing card in its colour, turning slowly
var card_nodes: Array = []
func _step_cards() -> void:
	while card_nodes.size() < cc.card_drops.size():
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.34, 0.03, 0.22)
		mi.mesh = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vp.add_child(mi)
		card_nodes.append(mi)
	for k in card_nodes.size():
		var mi: MeshInstance3D = card_nodes[k]
		mi.visible = k < cc.card_drops.size()
		if not mi.visible:
			continue
		var cd: Dictionary = cc.card_drops[k]
		mi.visible = only < 0 or (int(cd["side"]) == only and fog != null and fog.seen.has(Vector2i(cd["tile"])))
		mi.position = w3(int(cd["side"]), Vector2(cd["tile"])) + Vector3(0, 0.25 + 0.05 * sin(t * 3.0), 0)
		mi.rotation.y = t * 1.5
		mi.material_override = _glow_mat(ShipLayout.CARD_COL[cd["colour"]], 2.0) if mi.get_meta("col", "") != cd["colour"] else mi.material_override
		mi.set_meta("col", cd["colour"])

## the spine's bulkheads (full-size decks): a strip across the corridor at each hatch, amber open,
## red sealed, with the frame number over it
var hatch_marks: Array = []
func _hatch_marks() -> void:
	for side in 2:
		var L: Dictionary = cc.lay[side]
		var hs: Array = L.get("hatches", [])
		for k in hs.size():
			var x := float(hs[k]["x"]) * Ship3D.TILE
			var mid := float(L.get("mid", int(L["H"]) / 2))
			var off: Vector3 = (ships[side] as Node3D).position
			var mat := _glow_mat(Color(1.0, 0.72, 0.22), 1.2)
			for e in hs[k]["edges"]:                 # one strip per corridor tile it crosses (a ring deck: round the chamber, not through it)
				var ex := float(maxi(e[0].x, e[1].x)) * Ship3D.TILE if e[0].y == e[1].y else (float(e[0].x) + 0.5) * Ship3D.TILE
				var ey := float(e[0].y) if e[0].y == e[1].y else float(maxi(e[0].y, e[1].y))
				if e[0].y == e[1].y:
					_bar(vp, off + Vector3(ex, 0.08, ey * Ship3D.TILE + 0.1), off + Vector3(ex, 0.08, (ey + 1.0) * Ship3D.TILE - 0.1), 0.22, mat)
				else:
					_bar(vp, off + Vector3(ex - Ship3D.TILE * 0.5 + 0.1, 0.08, ey * Ship3D.TILE), off + Vector3(ex + Ship3D.TILE * 0.5 - 0.1, 0.08, ey * Ship3D.TILE), 0.22, mat)
			var lb := Label3D.new()
			lb.text = "BULKHEAD %d" % int(hs[k]["frame"])
			lb.font_size = 40
			lb.pixel_size = 0.0085
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.modulate = Color(1.0, 0.82, 0.4)
			lb.outline_size = 12
			lb.outline_modulate = Color(0.02, 0.02, 0.03, 0.95)
			lb.position = off + Vector3(x, 2.1, (float(hs[k]["edges"][0][0].y) + 0.5) * Ship3D.TILE)     # over the first corridor it crosses
			lb.visible = false
			vp.add_child(lb)
			hatch_marks.append({"side": side, "k": k, "mat": mat, "label": lb, "at": Vector2i(int(hs[k]["x"]), int(mid))})

var vent_mats: Array = []
var forge_light: OmniLight3D
func _vent_marks() -> void:
	for side in 2:
		for v in cc.lay[side].get("vents", []):
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.55
			cm.bottom_radius = 0.55
			cm.height = 0.04
			mi.mesh = cm
			var mat := _glow_mat(Color(1.0, 0.35, 0.05), 0.3)
			mi.material_override = mat
			mi.position = w3(side, Vector2(v)) + Vector3(0, 0.05, 0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vp.add_child(mi)
			vent_mats.append(mat)
		# the forge at the heart: its own warm light, so the ring round it reads even at the edge of the view
		var L: Dictionary = cc.lay[side]
		if not (L.get("vents", []) as Array).is_empty() and L["rooms"].has("FORGE"):
			var fr: Rect2i = L["rooms"]["FORGE"]
			var fl := OmniLight3D.new()
			fl.light_color = Color(1.0, 0.5, 0.18)
			fl.light_energy = 2.6
			fl.omni_range = float(fr.size.x) * Ship3D.TILE * 0.9
			fl.omni_attenuation = 1.2
			fl.shadow_enabled = false
			fl.position = w3(side, Rect2(fr).get_center() - Vector2(0.5, 0.5)) + Vector3(0, 2.4, 0)
			vp.add_child(fl)
			forge_light = fl

func _step_doors() -> void:
	if not vent_mats.is_empty():
		# the vents warm up through the last second before a burst, then glare while they burn
		var ph: float = cc.vent_phase()
		var hot: float = 1.0 if cc.vents_hot() else clampf((ph - (cc.VENT_CYCLE - cc.VENT_BURN - 1.0)), 0.0, 1.0) * 0.5
		for vm in vent_mats:
			(vm as StandardMaterial3D).albedo_color = Color(1.0, 0.35, 0.05) * (0.6 + 1.4 * hot)     # unshaded: the colour is the glow; always lit, brighter as it heats
		if forge_light:
			forge_light.light_energy = 2.6 + 2.0 * hot                # the forge breathes with the vents
	for h in hatch_marks:
		var hs: int = h["side"]
		var sealed_h: bool = float(cc.sides[hs]["hatch"][int(h["k"])]) > 0.0
		var hc := Color(1.0, 0.2, 0.15) if sealed_h else Color(1.0, 0.72, 0.22)
		(h["mat"] as StandardMaterial3D).albedo_color = hc
		(h["mat"] as StandardMaterial3D).emission = hc
		(h["label"] as Label3D).visible = only == hs and fog != null and fog.seen.has(h["at"])
		(h["label"] as Label3D).modulate = Color(1.0, 0.45, 0.35) if sealed_h else Color(1.0, 0.82, 0.4)
		(h["label"] as Label3D).text = ("SEALED · %d" if sealed_h else "BULKHEAD %d") % int(cc.lay[hs]["hatches"][int(h["k"])]["frame"])
	for d in door_marks:
		var side: int = d["side"]
		var lock_col := Color(0, 0, 0, 0)
		for sg in d.get("signs", []):
			(sg["label"] as Label3D).visible = only == side and fog != null and fog.seen.has(sg["at"])
			var lk: Dictionary = cc.lay[side].get("locks", {}).get(sg["dk"], {})
			var lst: Dictionary = cc.sides[side].get("locks", {}).get(sg["dk"], {})
			if not lk.is_empty() and String(lk["room"]) == String(sg["room"]) and not bool(lst.get("open", false)):
				var is_card := String(lk["kind"]) == "card"
				lock_col = ShipLayout.CARD_COL[lk["colour"]] if is_card else Color(0.75, 0.45, 1.0)
				(sg["label"] as Label3D).text = "%s · %s" % [sg["code"], ("%s CARD" % lk["colour"]) if is_card else "PUZZLE LOCK"]
				(sg["label"] as Label3D).modulate = lock_col.lightened(0.25)
			else:
				(sg["label"] as Label3D).text = sg["code"]
				(sg["label"] as Label3D).modulate = Color(1.0, 0.82, 0.4)
		var sealed := false
		for tl in [d["a"], d["b"]]:
			var rn: String = cc.lay[side]["walk"].get(tl, "")
			if cc.sides[side]["rooms"].has(rn) and float(cc.sides[side]["rooms"][rn].get("seal", 0.0)) > 0.0:
				sealed = true
		var heavy := false                         # a core door not yet cut: steel blue
		for tl in [d["a"], d["b"]]:
			var hn: String = cc.lay[side]["walk"].get(tl, "")
			if cc.sides[side]["rooms"].has(hn) and float(cc.sides[side]["rooms"][hn].get("heavy", 0.0)) > 0.0:
				heavy = true
		var col := Color(1.0, 0.2, 0.15) if sealed else (Color(0.35, 1.0, 0.55) if cc._door_open(side, d["a"], d["b"]) else (Color(0.45, 0.62, 1.0) if heavy else Color(1.0, 0.72, 0.22)))
		if lock_col.a > 0.0 and not sealed:
			col = lock_col                           # locked: the card's colour (violet for a puzzle lock)
		var m: StandardMaterial3D = d["mat"]
		m.albedo_color = col
		m.emission = col

## a camera cut (no glide): straight to a point and zoom, as an editor cuts to the action
func cut_to(w: Vector3, z: float) -> void:
	look(w, z)
	pan = pan_to
	zoom = zoom_to

## a ship-gun hit lands on a room: a burst, a shake; through the shields it scorches the room
func room_hit(side: int, rn: String, through: bool, missile: bool) -> void:
	var ri: Rect2i = cc.lay[side]["rooms"][rn]
	var c := w3(side, Vector2(ri.position) + Vector2(ri.size) * 0.5 - Vector2(0.5, 0.5)) + Vector3(0, 1.0, 0)
	if through:
		spark(c, Color(1.0, 0.6, 0.25), 26)
		spark(c + Vector3(0.6, 0.3, -0.4), Color(1.0, 0.9, 0.5), 18)
		shake = maxf(shake, 0.5 if missile else 0.3)

## shields take a shot: the ship's bubble flashes for a moment where it was struck
func shield_flash(side: int, rn: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var box := ship_box(side).grow(1.6)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 32
	sm.rings = 16
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mat.albedo_color = Color(0.4, 0.75, 1.0, 0.35)
	sm.material = mat
	mi.mesh = sm
	mi.scale = Vector3(box.size.x, 4.0, box.size.z)
	mi.position = box.get_center()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)
	bubbles.append({"node": mi, "mat": mat, "life": 0.35})
	var ri: Rect2i = cc.lay[side]["rooms"][rn]
	spark(w3(side, Vector2(ri.position) + Vector2(ri.size) * 0.5) + Vector3(0, 2.2, 0), Color(0.5, 0.85, 1.0), 14)

func _step_fx(delta: float) -> void:
	for b in bubbles:
		b["life"] = float(b["life"]) - delta
		(b["mat"] as StandardMaterial3D).albedo_color.a = 0.35 * clampf(float(b["life"]) / 0.35, 0.0, 1.0)
		if float(b["life"]) <= 0.0:
			(b["node"] as Node3D).queue_free()
	bubbles = bubbles.filter(func(b): return float(b["life"]) > 0.0)
	for a in arcs:
		a["life"] = float(a["life"]) - delta
	arcs = arcs.filter(func(a): return float(a["life"]) > 0.0)
	# broken systems spit sparks now and then
	room_spark_t -= delta
	if room_spark_t <= 0.0:
		room_spark_t = 0.45
		for side in 2:
			for rn in cc.sides[side]["rooms"]:
				var r: Dictionary = cc.sides[side]["rooms"][rn]
				if int(r["hp"]) < cc.ROOM_HP and randf() < 0.6:
					var ri: Rect2i = cc.lay[side]["rooms"][rn]
					var p := w3(side, Vector2(ri.position) + Vector2(randf() * (ri.size.x - 1), randf() * (ri.size.y - 1)))
					spark(p + Vector3(0, randf_range(0.6, 1.4), 0), Color(1.0, 0.8, 0.35), 8)

## salvage crates: on the floor where they lie, or carried over the head of whoever has one
var crate_nodes: Array = []
func _step_crates() -> void:
	while crate_nodes.size() < cc.crates.size():
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.7, 0.5, 0.5)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.75, 0.55, 0.25)
		m.emission_enabled = true
		m.emission = Color(0.9, 0.6, 0.2)
		m.emission_energy_multiplier = 0.35
		bm.material = m
		mi.mesh = bm
		vp.add_child(mi)
		crate_nodes.append(mi)
	for k in cc.crates.size():
		var cr: Dictionary = cc.crates[k]
		var mi2: MeshInstance3D = crate_nodes[k]
		mi2.visible = not bool(cr["delivered"])
		var ci: int = cr["carried"]
		if ci >= 0 and crew_spr.has(ci):
			mi2.position = (crew_spr[ci] as Node3D).position + Vector3(0, 2.3, 0)
		else:
			mi2.position = w3(1, Vector2(cr["tile"])) + Vector3(0, 0.25, 0)

## slide and zoom the camera to a point (the recorded demo uses this)
func look(w: Vector3, z: float) -> void:
	var a := ship_box(0).merge(ship_box(1))
	var c := a.get_center()
	pan_to = Vector3(w.x - c.x, 0.0, w.z - c.z)
	zoom_to = z

## the screen point over a ship's frame corner (for its name plate)
func frame_label_at(side: int) -> Vector2:
	var box := ship_box(side).grow(0.9)
	var best := Vector2(INF, INF)
	for cx in [box.position.x, box.end.x]:
		for cz in [box.position.z, box.end.z]:
			var s := world_to_screen(side, Vector3(cx, 1.6, cz))
			if s.y < best.y - 0.5 or (absf(s.y - best.y) <= 0.5 and s.x < best.x):
				best = s
	return best

# --- camera ------------------------------------------------------------------------------
func turn(dir: int) -> void:
	yaw_i += dir
	if posmod(yaw_i, 2) == 1 and pan_to.length() < 3.0:
		# side-on the ships stand one behind the other: look at ours rather than the gap between them
		var base := ship_box(0).merge(ship_box(1)).get_center()
		var c0 := ship_box(0).get_center()
		pan_to = Vector3(c0.x - base.x, 0.0, c0.z - base.z)

func view_name() -> String:
	return ["N", "E", "S", "W"][posmod(yaw_i, 4)]

func next_view() -> void:
	turn(1)

func set_view(i: int) -> void:
	yaw_i = i
	yaw = yaw_i * 90.0

func orbit(rel: Vector2) -> void:
	# middle-drag pans the diorama
	var right := cam.global_transform.basis.x
	right.y = 0.0
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	var k := 0.06 / zoom
	pan_to += (-right.normalized() * rel.x + fwd.normalized() * rel.y) * k

func pan_by(v: Vector2) -> void:
	orbit(v)

func zoom_at(f: float, screen_p: Vector2) -> void:
	var old := zoom_to
	zoom_to = clampf(zoom_to * f, 0.85, 4.0)
	var hit := _floor_hit(screen_p)
	if hit.x > -9000.0 and zoom_to != old:
		# keep the point under the pointer roughly where it is
		var c := _centre()
		pan_to += (hit - c) * (1.0 - old / zoom_to)

func _centre() -> Vector3:
	if only >= 0:
		if cc.drive and cc.drive.leading and cc.drive.who() >= 0:
			return w3(only, Vector2(cc.drive.me()["pos"])) * Vector3(1, 0, 1)      # the one you walk
		# follow our people on this deck (the ship's middle if none are standing)
		var c0 := Vector3.ZERO
		var n := 0
		for pass_i in 2:                           # ours who are fighting first; if none, the whole squad
			for i in cc.crew.size():
				var m: Dictionary = cc.crew[i]
				if int(m["team"]) == 0 and int(m["ship"]) == only and float(m["hp"]) > 0.0 and float(m["fly"]) <= 0.0 \
						and (pass_i == 1 or String(m.get("act", "")) in ["fight", "close_in"]):
					c0 += w3(only, Vector2(m["pos"]))
					n += 1
			if n > 0:
				break
		c0 = c0 / float(n) if n > 0 else ship_box(only).get_center()
		c0.y = 0.0
		return c0                                  # the diorama's pans and cuts don't apply: it follows the squad
	var a := ship_box(0).merge(ship_box(1))
	var c := a.get_center()
	c.y = 0.0
	return c + pan

func _place_cam(delta: float) -> void:
	var k := 1.0 - exp(-delta * 7.0)
	yaw = lerpf(yaw, yaw_i * 90.0, k)
	zoom = lerpf(zoom, zoom_to, k)
	pan = pan.lerp(pan_to, k)
	var c := _centre()
	var both := _fit_box(c)
	var fs := only if only >= 0 else 0
	if focus_room != "" and cc.lay[fs]["rooms"].has(focus_room):
		var fr: Rect2i = cc.lay[fs]["rooms"][focus_room]
		c = w3(fs, Vector2(fr.position) + Vector2(fr.size) * 0.5 - Vector2(0.5, 0.5))
	var yr := deg_to_rad(yaw)
	var pr := deg_to_rad(PITCH)
	var dist := _dist_for(both, yaw) / zoom
	if only >= 0:
		dist = 22.0 / clampf(zoom, 0.7, 1.8)       # close over the squad, as in the ruins
	var w := _killcam_w()
	if w > 0.0:
		c = c.lerp(kc_at + Vector3(0, 0.8, 0), w)
		dist = lerpf(dist, minf(dist, 11.0), w)
	var dir := Vector3(cos(pr) * sin(yr), -sin(pr), cos(pr) * cos(yr))
	# ease the aim and the distance, so a new focus (a room, a fight) glides rather than jumps
	var ke := 1.0 - exp(-delta * 4.0)
	if cam_d <= 0.0:
		cam_c = c
		cam_d = dist
	cam_c = cam_c.lerp(c, ke)
	cam_d = lerpf(cam_d, dist, ke)
	c = cam_c
	dist = cam_d
	if shake > 0.0:
		c += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * shake
		shake = maxf(0.0, shake - delta * 1.5)
	cam.position = c + dir * dist
	cam.look_at(c, Vector3.UP)
	if fill:
		fill.global_transform.basis = cam.global_transform.basis
	if key_light:
		var tc := (cam.global_position - c)
		tc.y = 0.0
		key_light.position = c + tc.normalized() * 1.5 + Vector3(0, 3.2, 0)    # above and a little towards us
	if only >= 0 and not "--nocut" in OS.get_cmdline_user_args():
		if kit_info.has(only):
			EnvKit.cutaway(kit_info[only], c - (ships[only] as Node3D).position, cam.global_position - (ships[only] as Node3D).position, delta)
		else:
			RuinStone.cutaway(ships[only], c - (ships[only] as Node3D).position, cam.global_position - (ships[only] as Node3D).position, delta)

## what zoom 1 shows: both ships side by side; turned 90° (one ship behind the other) only the nearer ship
func _fit_box(c: Vector3) -> AABB:
	if posmod(yaw_i, 2) == 0:
		return ship_box(0).merge(ship_box(1))
	var d0 := ship_box(0).get_center().distance_to(c)
	var d1 := ship_box(1).get_center().distance_to(c)
	return ship_box(0) if d0 <= d1 else ship_box(1)

## camera distance that just fits a box at this turn of the camera
func _dist_for(box: AABB, yaw_deg: float) -> float:
	var yr := deg_to_rad(yaw_deg)
	var pr := deg_to_rad(PITCH)
	var half_w := 0.5 * (box.size.x * absf(cos(yr)) + box.size.z * absf(sin(yr)))
	var half_d := 0.5 * (box.size.x * absf(sin(yr)) + box.size.z * absf(cos(yr)))
	var half_v := half_d * sin(absf(pr)) + box.size.y * 0.5 * cos(pr) + 0.6
	var aspect := rect.size.x / rect.size.y
	var vt := tan(deg_to_rad(cam.fov * 0.5))
	return maxf(half_w / (vt * aspect), half_v / vt) * 1.04

## frame one box (a room or a few rooms) tightly: it fills about `fill` of the view
func look_box(box: AABB, fill: float = 0.8) -> void:
	var c := box.get_center()
	c.y = 0.0
	var base := ship_box(0).merge(ship_box(1)).get_center()
	pan_to = Vector3(c.x - base.x, 0.0, c.z - base.z)
	var yw := float(yaw_i) * 90.0
	zoom_to = clampf(_dist_for(_fit_box(c), yw) / (_dist_for(box, yw) / fill), 0.85, 4.0)

# --- crew -------------------------------------------------------------------------------
func _make_crew() -> void:
	for i in cc.crew.size():
		var m: Dictionary = cc.crew[i]
		var ps := FighterSprites.make(m, _colours(m))       # the painted rig where the body has one
		crew_spr[i] = ps
		crew_ring[i] = _ring(int(m["team"]))

func _colours(m: Dictionary) -> Dictionary:
	var race := String(m["race"])
	var skin: Color = cc.RACE_SKIN.get(race, m.get("skin", Color(0.8, 0.6, 0.45)))
	var hs: Array = cc.hair_for(m)
	var mine := int(m["team"]) == 0
	var feature: Color = {"vaurak": Color(0.92, 0.86, 0.7), "sylvari": Color(0.4, 0.8, 0.3), "aethel": Color(0.85, 0.78, 1.0),
		"oort": Color(0.65, 0.88, 1.0), "krellid": Color(0.95, 0.75, 0.3), "pyre": Color(1.0, 0.5, 0.15)}.get(race, Color(0.8, 0.8, 0.8))
	return {"skin": skin, "hair": Color(hs[1]) if Color(hs[1]).a > 0.5 else Color(0.2, 0.15, 0.1), "uniform": Color(m["col"]),
		"trim": Color(0.95, 0.8, 0.35) if mine else Color(0.22, 0.12, 0.14), "feature": feature}

func _ring(team: int) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.6
	tm.rings = 24
	var rm := _glow_mat(Color(0.35, 1.0, 0.55) if team == 0 else Color(1.0, 0.25, 0.2), 1.2)
	tm.material = rm
	ring.mesh = tm
	ring.scale = Vector3(1, 0.25, 1)
	ring.visible = false
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(ring)
	return ring

## a move marker: a ring that shrinks onto the spot and fades (Myth-style order feedback)
func mark(side: int, tp: Vector2, attack: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.38
	tm.outer_radius = 0.48
	var mat := _glow_mat(Color(1.0, 0.3, 0.2) if attack else Color(0.4, 1.0, 0.6), 1.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.material = mat
	mi.mesh = tm
	mi.position = w3(side, tp) + Vector3(0, 0.06, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)
	marks.append({"node": mi, "mat": mat, "life": 0.9})

func _step_marks(delta: float) -> void:
	for mk in marks:
		mk["life"] = float(mk["life"]) - delta
		var k: float = clampf(float(mk["life"]) / 0.9, 0.0, 1.0)
		(mk["node"] as MeshInstance3D).scale = Vector3.ONE * (0.6 + 1.2 * k) * Vector3(1, 0.3, 1)
		var c: Color = (mk["mat"] as StandardMaterial3D).albedo_color
		c.a = k
		(mk["mat"] as StandardMaterial3D).albedo_color = c
		if float(mk["life"]) <= 0.0:
			(mk["node"] as Node3D).queue_free()
	marks = marks.filter(func(mk): return float(mk["life"]) > 0.0)

## a burst of sparks where a shot or blow lands (bright, brief, no gore)
func spark(at: Vector3, col: Color = Color(1.0, 0.85, 0.4), n: int = 14) -> void:
	if sparks.size() > 40 or DisplayServer.get_name() == "headless":
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = n
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.direction = Vector3(0, 1, 0)
	p.spread = 80.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 0.05)
	bm.material = _glow_mat(col, 3.0)
	p.mesh = bm
	p.position = at
	vp.add_child(p)
	sparks.append({"node": p, "life": 0.6})

func _step_sparks(delta: float) -> void:
	for s in sparks:
		s["life"] = float(s["life"]) - delta
		if float(s["life"]) <= 0.0:
			(s["node"] as Node3D).queue_free()
	sparks = sparks.filter(func(s): return float(s["life"]) > 0.0)


## Teleport (owner, 18 Dec): a light column where they stand, a scan ring riding up with the build
## line, sparks rising, and a sound as each half starts. fly: 2 → 1 leaving, 1 → 0 arriving.
var beams := {}                  # crew index -> {node, col_mat, ring, ring_mat, sparks, phase}
func _beam_fx(i: int, side: int, p: Vector3, fly: float) -> void:
	if fly <= 0.0:
		if beams.has(i):
			(beams[i]["node"] as Node3D).queue_free()
			beams.erase(i)
		return
	var phase := 0 if fly > 1.0 else 1
	if not beams.has(i) or int(beams[i]["phase"]) != phase:
		if beams.has(i):
			(beams[i]["node"] as Node3D).queue_free()
		var root := Node3D.new()
		var col := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.42
		cm.bottom_radius = 0.55
		cm.height = 3.2
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(0.45, 0.9, 1.0, 0.0)
		cm.material = mat
		col.mesh = cm
		col.position = Vector3(0, 1.6, 0)
		root.add_child(col)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.5
		tm.outer_radius = 0.62
		var rm := mat.duplicate()
		rm.albedo_color = Color(0.8, 1.0, 1.0, 0.9)
		tm.material = rm
		ring.mesh = tm
		root.add_child(ring)
		var sparks: Array = []
		for k in 10:
			var sp3 := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.04
			sm.height = 0.08
			sm.material = rm
			sp3.mesh = sm
			root.add_child(sp3)
			sparks.append([sp3, randf() * TAU, randf_range(0.25, 0.6), randf()])
		vps[side].add_child(root)
		beams[i] = {"node": root, "col_mat": mat, "ring": ring, "sparks": sparks, "phase": phase}
		Sound.play("scan", -8.0)
	var b: Dictionary = beams[i]
	var root2: Node3D = b["node"]
	if root2.get_parent() != vps[side]:
		root2.get_parent().remove_child(root2)
		vps[side].add_child(root2)
	root2.position = p
	var u := fly - 1.0 if phase == 0 else fly          # 1 → 0 within this half
	var build := u if phase == 0 else 1.0 - u          # how much of the figure is there
	var glow := sin(PI * clampf(1.0 - u, 0.0, 1.0))    # the column flares up and fades within the half
	(b["col_mat"] as StandardMaterial3D).albedo_color = Color(0.45, 0.9, 1.0, 0.3 * glow + 0.04)
	(b["ring"] as MeshInstance3D).position = Vector3(0, 2.2 * build, 0)
	for sk in b["sparks"]:
		var sp4: MeshInstance3D = sk[0]
		var h := fposmod(float(sk[3]) + t * 0.9, 1.0) * 2.8
		var an := float(sk[1]) + t * 3.0
		sp4.position = Vector3(cos(an) * float(sk[2]), h, sin(an) * float(sk[2]))
		sp4.visible = glow > 0.15


## A tracer from shooter to target: a bright streak at chest height that crosses at 45 m/s,
## a muzzle flare where it leaves and sparks where it lands. Tier 1 is a yellow tracer.
var bolts: Array = []           # {node, a, b, t, life, col, side}
func _bolt(side: int, a: Vector3, b: Vector3, col: Color, victim: int = -1, gun := "") -> void:
	if ShotFx.lobbed(gun):
		ShotFx.throw(vp, a, b, gun)
		return
	if bolts.size() > 24:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.06, 0.9)
	bm.material = _glow_mat(col.lightened(0.35), 4.0)
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)
	var fl := MeshInstance3D.new()                     # muzzle flare
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	sm.material = _glow_mat(Color(1.0, 0.9, 0.6), 5.0)
	fl.mesh = sm
	fl.position = a
	vp.add_child(fl)
	var life := maxf(0.06, a.distance_to(b) / 45.0)
	bolts.append({"node": mi, "flare": fl, "a": a, "b": b, "t": 0.0, "life": life, "col": col, "victim": victim})

func _step_bolts(delta: float) -> void:
	for bo in bolts:
		bo["t"] = float(bo["t"]) + delta
		var k := clampf(float(bo["t"]) / float(bo["life"]), 0.0, 1.0)
		var mi: MeshInstance3D = bo["node"]
		var a: Vector3 = bo["a"]
		var b: Vector3 = bo["b"]
		mi.position = a.lerp(b, k)
		if mi.position.distance_to(b) > 0.02:
			mi.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
		if bo["flare"] != null:
			var fl: MeshInstance3D = bo["flare"]
			fl.scale = Vector3.ONE * maxf(0.0, 1.0 - float(bo["t"]) / 0.08)
			if float(bo["t"]) > 0.08:
				fl.queue_free()
				bo["flare"] = null
		if k >= 1.0:
			if bo["flare"] != null:
				(bo["flare"] as Node3D).queue_free()
				bo["flare"] = null
			var vi: int = int(bo.get("victim", -1))
			if vi >= 0 and crew_spr.has(vi) and float(cc.crew[vi]["hp"]) > 0.0:
				crew_spr[vi].react(b - a, 0.22)     # the sprite throws its own sparks
			else:
				spark(b, Color(bo["col"]).lightened(0.3), 10)
			mi.queue_free()
	bolts = bolts.filter(func(bo): return float(bo["t"]) < float(bo["life"]))

func _update_crew(delta: float) -> void:
	# places on the tiles: one set per ship (the downed take a place too: they are obstacles)
	slot_now = {}
	for side in 2:
		var spots := {}
		for i in cc.crew.size():
			var m0: Dictionary = cc.crew[i]
			if int(m0["ship"]) == side and float(m0["fly"]) <= 0.0:
				spots[i] = Vector2(m0["pos"])
		slot_now.merge(Locomotion.slot_offsets(spots))
	# hand-to-hand pairs square up at arm's length, face to face (over their tile places)
	for i in cc.crew.size():
		var m1: Dictionary = cc.crew[i]
		var j := int(m1.get("foe_i", -1))
		if j < 0 or j >= cc.crew.size() or bool(m1.get("gun_on", false)) or not String(m1.get("act", "")) in ["fight", "close_in"]:
			continue
		var o1: Dictionary = cc.crew[j]
		if int(o1["ship"]) != int(m1["ship"]) or float(o1["hp"]) <= 0.0 or float(m1["hp"]) <= 0.0 or float(m1["fly"]) > 0.0:
			continue
		var sq = Locomotion.square_up(Vector2(m1["pos"]), Vector2(o1["pos"]), i)
		if sq != null:
			slot_now[i] = sq
	if cc.drive and cc.drive.pushing:
		slot_now[cc.sel] = Vector3.ZERO              # walked by hand: just where you put them
	# their crew give up when morale breaks, they offer terms or the ship is taken
	var gave_up: bool = cc.offer or String(cc.done) in ["surrendered", "captured"] or float(cc.morale) < 35.0
	var ys := clampf(cos(deg_to_rad(28.0)) / cos(deg_to_rad(90.0 + PITCH)), 1.0, 1.45)
	for i in cc.crew.size():
		var m: Dictionary = cc.crew[i]
		if not bool(m.get("captain", false)):
			m["yield"] = gave_up and int(m["team"]) == 1      # their captain decides for himself: flee, or give up when caught
		var ps = crew_spr[i]
		var ring: MeshInstance3D = crew_ring[i]
		if ps.get_parent() != vp:
			vp.add_child(ps)
		# beaming across takes 2 s: the first second dissolves them where they stand, the second builds them at the far end
		var fly: float = float(m["fly"])
		var arriving: bool = fly > 0.0 and fly <= 1.0
		var side: int = m["to_ship"] if arriving else m["ship"]
		var tp: Vector2 = Vector2(m["dest"]) if arriving else Vector2(m["pos"])
		var p: Vector3 = w3(side, tp)
		if fly > 0.0 and cc.tube_walk:
			# running the boarding tube, mouth to mouth (2 s)
			var k := clampf(1.0 - fly / maxf(0.1, float(m.get("fly0", 2.0))), 0.0, 1.0)
			var outward := int(m["ship"]) == 0
			p = tube_a.lerp(tube_b, k) if outward else tube_b.lerp(tube_a, k)
			p.z += 0.35 * sin(float(i) * 1.7)              # not all in single file
			m["face"] = Vector2(1, 0) if outward else Vector2(-1, 0)
			ps.beam = 1.0
		else:
			var bm := 1.0
			if fly > 1.0:
				bm = clampf(fly - 1.0, 0.0, 1.0)          # leaving: 1 → 0
			elif fly > 0.0:
				bm = clampf(1.0 - fly, 0.0, 1.0)          # arriving: 0 → 1
			ps.beam = bm
			_beam_fx(i, side, p, fly)
		if fly <= 0.0:
			p = _on_floor(side, tp, p)
			var others: Array = []
			for j in spot.keys():
				if j != i and int(spot_side.get(j, -1)) == side:
					others.append(Vector3(spot[j]) + Vector3(spread_off.get(j, Vector3.ZERO)))
			# each has their own place on the tile (slots), eased so nobody pops; then kept apart from the neighbours
			var want_slot: Vector3 = slot_now.get(i, Vector3.ZERO)
			slot_off[i] = Vector3(slot_off.get(i, want_slot)).lerp(want_slot, 1.0 - exp(-delta * 6.0))
			p += Vector3(slot_off[i])
			spread_off[i] = FighterSprites.spread(p + Vector3(spread_off.get(i, Vector3.ZERO)), spread_off.get(i, Vector3.ZERO), others, i, delta)
			spot[i] = p
			spot_side[i] = side
			if not (cc.drive and cc.drive.pushing and i == cc.sel):
				p += spread_off[i]
			else:
				spread_off[i] = Vector3(spread_off[i]).lerp(Vector3.ZERO, 1.0 - exp(-delta * 6.0))
				p += spread_off[i]
		else:
			spot.erase(i)
		var walking := not (m.get("path", []) as Array).is_empty()
		if walking:
			var fw := (Vector2(m["path"][0]) - tp)
			if fw.length() > 0.05:
				m["face"] = fw.normalized()
		ps.y_stretch = ys
		ps.tint = _room_tint(side, String(m.get("to_room", "")) if arriving else String(m.get("room", "")))
		ps.selected = cc.is_selected(i)
		ps.step(m, delta, p, cam)
		ps.visible = crew_shown(i) and not bool(m.get("fled", false))
		ring.position = p + Vector3(0, 0.05, 0)
		ring.visible = ps.visible and fly <= 0.0 and float(m["hp"]) > 0.0 and (ps.selected or int(m["team"]) == 1)    # theirs always ringed (faint), so they read on any deck
		if int(m["team"]) == 1 and ring.mesh is TorusMesh:
			var rmat := (ring.mesh as TorusMesh).material as StandardMaterial3D
			if rmat:
				rmat.albedo_color = Color(1.0, 0.25, 0.2) if cc.is_target(i) else Color(0.6, 0.14, 0.1)     # a picked target burns brighter
		if ring.visible:
			ring.scale = Vector3(1.0 + 0.06 * sin(t * 6.0), 0.25, 1.0 + 0.06 * sin(t * 6.0))
		# turn-taking: the foe answers only after this exchange has played out
		var fi: int = int(m.get("foe_i", -1))
		if ps.struck:
			ps.struck = false
			if fi >= 0 and crew_spr.has(fi) and String(m.get("act", "")) in ["fight", "grapple", "sabotage"]:
				var vr = crew_spr[fi]
				vr.atk_t = maxf(vr.atk_t, PixelSprite3D.strike_len() + 0.6)
		# each blow: a swing arc in front of the striker, and the foe flinches and is pushed back
		for st in ps.strikes:
			arcs.append({"at": ps.chest(), "dir": ps.face3, "side": int(st["side"]), "big": bool(st["big"]), "life": 0.22, "team": int(m["team"])})
			if fi >= 0 and crew_spr.has(fi) and float(cc.crew[fi]["hp"]) > -50.0:
				var vr2 = crew_spr[fi]
				vr2.hit_later(0.05, vr2.global_position - ps.global_position, float(st["power"]))
				if bool(st["big"]):
					shake = maxf(shake, 0.35)
		ps.strikes.clear()
		if fi >= 0 and crew_spr.has(fi):
			ps.foe_hurt = float(cc.crew[fi]["hp"]) < 40.0
		if ps.shots > 0:
			ps.shots = 0
			if m.has("foe_at") and bool(m.get("gun_on", false)):
				var target: Vector3 = crew_spr[fi].chest() if fi >= 0 and crew_spr.has(fi) else w3(int(m["ship"]), Vector2(m["foe_at"])) + Vector3(0, 1.0, 0)
				_bolt(side, ps.muzzle(), target, GearModel.glow_colour(String(m.get("gear", {}).get("gun", ""))), fi, String(m.get("gear", {}).get("gun", "")))
		for at in ps.blows:
			spark(at, Color(1.0, 0.92, 0.6), 8)
		ps.blows.clear()
		if ps.felled:
			ps.felled = false
			if float(m.get("fly", 0.0)) <= 0.0:
				_killcam(side, p)

## a figure is only ever drawn on its ship's floor: a spot off the deck (mid-cut, a hull tile)
## shows them on the nearest floor tile instead
func _on_floor(side: int, tp: Vector2, p: Vector3) -> Vector3:
	var walk: Dictionary = cc.lay[side]["walk"]
	var tl := Vector2i(roundi(tp.x), roundi(tp.y))
	if walk.has(tl):
		return p
	var best := Vector2i(-999, -999)
	var bd := INF
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var c := tl + Vector2i(dx, dy)
			if walk.has(c) and Vector2(c).distance_to(tp) < bd:
				bd = Vector2(c).distance_to(tp)
				best = c
	return p if best.x == -999 else w3(side, Vector2(best))

## the light a person stands in: the room's warm or cool lamp, dimmer without power, red when the ship is dead
func _room_tint(side: int, rn: String) -> Color:
	var base: Color = Color(1, 0.96, 0.92).lerp(TONE.get(rn, Color(1, 0.95, 0.9)), 0.35)
	if not cc.sides[side]["rooms"].has(rn):
		return base * 0.9
	var r: Dictionary = cc.sides[side]["rooms"][rn]
	if (side == 1 and bool(cc.enc.dead)) or (side == 0 and float(cc.enc.my_dead_t) > 0.0):
		base = Color(1.0, 0.55, 0.5) * 0.8
	elif rn in cc.SYS and cc._eff(side, rn) <= 0:
		base *= 0.72
	if float(r["fire"]) > 0.0:
		base = base.lerp(Color(1.0, 0.7, 0.45), 0.5)
	base.a = 1.0
	return base

# --- the fight's 2D logic pixels <-> screen ----------------------------------------
func logic_to_screen(side: int, p: Vector2) -> Vector2:
	var L: Dictionary = cc.lay[side]
	var tp := (p - Vector2(L["o"])) / float(L["T"]) - Vector2(0.5, 0.5)
	return world_to_screen(side, w3(side, tp))

func world_to_screen(_side: int, w: Vector3) -> Vector2:
	if cam.is_position_behind(w):
		return Vector2(-9999, -9999)
	return rect.position + cam.unproject_position(w) / float(SS)

func _floor_hit(p: Vector2) -> Vector3:
	if not rect.has_point(p):
		return Vector3(-9999, 0, -9999)
	var lp: Vector2 = (p - rect.position) * float(SS)
	var o := cam.project_ray_origin(lp)
	var d := cam.project_ray_normal(lp)
	if absf(d.y) < 0.0001:
		return Vector3(-9999, 0, -9999)
	return o + d * (-o.y / d.y)

## which ship's deck is under this screen point (-1: neither)
func screen_side(p: Vector2) -> int:
	var hit := _floor_hit(p)
	for side in 2:
		var b := ship_box(side).grow(0.4)
		if hit.x >= b.position.x and hit.x <= b.end.x and hit.z >= b.position.z and hit.z <= b.end.z:
			return side
	return -1

func screen_to_logic(p: Vector2) -> Vector2:
	var side := screen_side(p)
	if side < 0:
		return Vector2(-9999, -9999)
	var hit := _floor_hit(p) - (ships[side] as Node3D).position
	var L: Dictionary = cc.lay[side]
	return Vector2(L["o"]) + Vector2(hit.x, hit.z) / Ship3D.TILE * float(L["T"])

## the deck tile under a screen point, as [side, tile] (side -1: none)
func screen_to_tile(p: Vector2) -> Array:
	var side := screen_side(p)
	if side < 0:
		return [-1, Vector2i.ZERO]
	var hit := _floor_hit(p) - (ships[side] as Node3D).position
	return [side, Vector2i(int(floorf(hit.x / Ship3D.TILE)), int(floorf(hit.z / Ship3D.TILE)))]


## where on the deck a screen point is, in tiles (whole numbers are the tiles' middles)
func floor_tile(p: Vector2) -> Vector2:
	var hit := _floor_hit(p) - (ships[maxi(only, 0)] as Node3D).position
	return Vector2(hit.x, hit.z) / Ship3D.TILE - Vector2(0.5, 0.5)

## 0..1: how far the finisher cam is pushed in right now (eases in, holds, eases out).
func _killcam_w() -> float:
	if kc_side < 0:
		return 0.0
	var e := kc_clock - kc_t0
	if e >= KILLCAM_S:
		return 0.0
	return smoothstep(0.0, 0.18, e) * (1.0 - smoothstep(KILLCAM_S - 0.45, KILLCAM_S, e))

func _killcam(side: int, at: Vector3) -> void:
	var now := kc_clock
	if not killcam_on or not GameState.finisher_cam or now < kc_next:
		return
	kc_side = side
	kc_at = at
	kc_t0 = now
	kc_next = now + 7.0            # rare enough to stay special
	if OS.is_debug_build() and "--fightdemo" in OS.get_cmdline_user_args():
		print("  finisher cam at %.1f s" % kc_clock)

func _killcam_time() -> void:
	# slow motion for the first part of the push-in, back to full speed as it pulls out
	if kc_side < 0:
		return
	var e := kc_clock - kc_t0
	if e >= KILLCAM_S:
		kc_side = -1
		Engine.time_scale = 1.0
	else:
		Engine.time_scale = lerpf(0.3, 1.0, smoothstep(0.35, KILLCAM_S - 0.2, e))

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _process(delta: float) -> void:
	# the finisher cam keeps its own clock, so slow motion always ends even if the fight stops refreshing
	kc_clock += delta / maxf(Engine.time_scale, 0.05)
	_killcam_time()

func refresh(delta: float) -> void:
	t += delta
	_step_bolts(delta)
	_step_marks(delta)
	_step_sparks(delta)
	_place_cam(delta)
	for side in 2:
		var ship = ships[side]
		ship.tone = TONE
		ship.emergency = (side == 1 and bool(cc.enc.dead)) or (side == 0 and float(cc.enc.my_dead_t) > 0.0)
		for rn in cc.sides[side]["rooms"]:
			var r: Dictionary = cc.sides[side]["rooms"][rn]
			var lit: bool = not (rn in cc.SYS and cc._eff(side, rn) <= 0)
			ship.show_room(rn, int(r["hp"]), cc.ROOM_HP, float(r["fire"]), bool(r["breach"]), bool(r["vent"]), float(r["o2"]), r["hole"], lit)
		for dr in cc.lay[side]["doors"]:
			ship.set_door(dr[0], dr[1], cc._door_open(side, dr[0], dr[1]), delta)
	# the frames say whose ship is whose from afar; close in they fade so they don't cut across the room
	var fa := 1.0 - 0.85 * smoothstep(1.3, 2.2, zoom)
	for k in frames.size():
		var fm: StandardMaterial3D = frames[k]["mat"]
		fm.albedo_color.a = fa
		fm.emission_energy_multiplier = (1.2 + (0.5 * sin(t * 3.0) if k == 1 else 0.2)) * fa
	if only >= 0:
		_look()
	_step_doors()
	_step_cards()
	_step_fx(delta)
	_step_crates()
	_update_crew(delta)

## "--envkit": each deck in its race's env-kit style (ours terran, theirs their race), or
## "--envkit=<style>" for both; "" = off (the ship kit, as before)
func _envkit_style(side: int) -> String:
	var args := OS.get_cmdline_user_args()
	if "--oldkit" in args:
		return ""                                     # the old ship kit, for comparison
	for a in args:
		if a.begins_with("--envkit="):
			return a.substr(9)
	# the default: each deck in its race's style (ours terran, theirs their race)
	var r := "terran" if side == 0 else String(cc.c.get("race", "derelict")).to_lower()
	if r in ["sol", "human"]:
		r = "terran"
	return r if EnvKit.available(r) else ("derelict" if EnvKit.available("derelict") else "")
