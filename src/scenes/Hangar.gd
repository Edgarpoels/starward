extends Control
## The spaceport hangar: the ship (or the Terrain Vehicle) stands in a 3D bay, and every
## upgrade is fitted onto the model, so you see what you are buying before you buy it.
## Pick a part on the right, pick a class: the model shows it fitted (the new part glows)
## and the numbers under the picture show what changes (before → after).
## Three bays: SHIP (flying and fighting), LANDER (the ship from below, on the lifting
## cradle: landing engine, heat shield, parachute, radar) and ROVER (the TV).
## Opened from the Ship & TV Yard door (StarportDeck); emits `closed` when you leave.
## Drag (or touch-drag) to turn the model, mouse wheel to zoom, Q / E to turn,
## 1 / 2 / 3 for the bays, Esc to go back.

signal closed

const UI = preload("res://src/scenes/ui_kit.gd")
const Models = preload("res://src/render/HangarModels.gd")

const BAYS := {
	"ship": {"tab": "SHIP", "groups": ["hp1", "hp2", "thruster", "gravdrive", "lens", "capacitor", "deflector", "armour", "tank", "cargo", "medbay"],
		"target": Vector3(0, 7.0, 0), "dist": 64.0, "pitch": 0.36, "zoom": [30.0, 110.0]},
	"lander": {"tab": "LANDER", "groups": ["engine", "shield", "chute", "radar", "tank"],
		"target": Vector3(0, 4.8, 0), "dist": 30.0, "pitch": 0.22, "zoom": [14.0, 60.0]},
	"rover": {"tab": "ROVER", "groups": ["wheels", "rv_motor", "rv_susp", "rv_jets", "drill", "scanner", "rv_float", "rv_mortar", "rv_net", "rv_laser", "rv_sonic"],
		"target": Vector3(0, 1.1, 0), "dist": 8.5, "pitch": 0.32, "zoom": [4.5, 16.0]},
}
const NAMES := {
	"hp1": "WEAPON 1: buy and fit (fires with Space)", "hp2": "WEAPON 2: buy and fit (fires with E)",
	"thruster": "Combat thrusters", "gravdrive": "Antigravity hold", "laser": "Laser", "lens": "Laser focusing mirror", "capacitor": "Laser capacitor bank",
	"missile": "Missile rack", "deflector": "Deflector shields", "armour": "Hull armour", "tank": "Fuel tank",
	"cargo": "Cargo hold", "medbay": "Medbay", "engine": "Landing engine", "shield": "Heat shield", "chute": "Parachute", "radar": "Landing radar",
	"wheels": "Wheels", "rv_motor": "Motor", "rv_susp": "Suspension", "rv_jets": "Jump jets", "drill": "Drill",
	"scanner": "Rover scanner", "rv_float": "Pontoons", "rv_mortar": "Seismic mortar", "rv_net": "Specimen net",
	"rv_laser": "Cutting laser", "rv_sonic": "Sonic pulse",
}
## what the ship carries with no upgrade in that group (class 0 = nothing fitted)
const STANDARD := {
	"thruster": "standard thrusters", "armour": "standard hull", "tank": "30 t tank", "cargo": "20 t hold",
	"engine": "450 kN landing engine", "shield": "600 kW/m² heat shield", "radar": "sees 900 m", "wheels": "grip 0.65",
	"rv_motor": "6 kN motor", "rv_susp": "lands from 4 m/s", "rv_jets": "14 kN jets", "drill": "steel bit", "scanner": "standard",
}
const MOON_G := 1.62
const MARS_G := 3.72
const EARTH_G := 9.81
const VIEW_RECT := Rect2(8, 24, 376, 194)

var bay := "ship"
var group := ""            # the part picked on the right
var hp_kind := ""          # on a weapon hardpoint: the kind of weapon whose classes are shown (laser, missile, seeker ...)
var preview := ""          # module id being tried on ("" = as fitted, "std" = the standard part)

var view: SubViewport
var _blob: MeshInstance3D
var view_tex: TextureRect
var world: Node3D
var model_root: Node3D
var cam: Camera3D
var cradle: Node3D
var models := Models.new()
var glow: StandardMaterial3D
var tabs := {}
var credits_lbl: Label
var stats_grid: GridContainer
var detail: VBoxContainer
var list: VBoxContainer

var yaw := 0.7
var pitch := 0.36
var dist := 64.0
var target := Vector3.ZERO
var dragging := false
var idle_t := 0.0
var t := 0.0
var cycle_t := -1.0         # --hangarcycle: step through the classes of the picked part, for recordings

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here; LB / RB turn the model

func _ready() -> void:
	size = Vector2(640, 334)          # the stage under the HUD (Main.STAGE_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(UI.SPACE, 0.98)
	bg.size = size
	add_child(bg)
	_build_world()
	_build_ui()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--hangarview="):             # --hangarview=yaw,pitch,dist: a fixed camera for stills
			var f := a.substr(13).split(",")
			yaw = float(f[0])
			pitch = float(f[1]) if f.size() > 1 else pitch
			dist = float(f[2]) if f.size() > 2 else dist
		if a.begins_with("--hangarpreview="):
			var id := a.substr(16)
			if GameState.ship.module_table.has(id):
				group = String(GameState.ship.module_table[id]["group"])
				if group in ["laser", "missile", "cannon"]:
					group = "hp%d" % (GameState.ship.target_slot(id) + 1) if GameState.ship.has_method("target_slot") else "hp1"
				preview = id
	_set_bay(bay, group == "")
	for a in args:                    # after _set_bay, which resets the camera to the bay's own
		if a.begins_with("--hangarview="):
			var f := a.substr(13).split(",")
			pitch = float(f[1]) if f.size() > 1 else pitch
			dist = float(f[2]) if f.size() > 2 else dist
	if "--hangarcycle" in args:
		cycle_t = 0.0

# --- the 3D bay ----------------------------------------------------------------

func _build_world() -> void:
	view = SubViewport.new()
	view.size = Vector2i(int(VIEW_RECT.size.x) * 2, int(VIEW_RECT.size.y) * 2)   # drawn at twice the size, so it stays sharp
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	world = Node3D.new()
	view.add_child(world)
	var sky_mat := ProceduralSkyMaterial.new()      # never seen: it lights the bay and fills the reflections
	sky_mat.sky_top_color = Color(0.16, 0.2, 0.26)
	sky_mat.sky_horizon_color = Color(0.42, 0.45, 0.48)
	sky_mat.ground_horizon_color = Color(0.3, 0.3, 0.3)
	sky_mat.ground_bottom_color = Color(0.08, 0.09, 0.1)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()            # key light from the ceiling banks
	sun.rotation = Vector3(-0.95, 0.75, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 160.0
	world.add_child(sun)
	var fill := DirectionalLight3D.new()           # cool bounce from the far side
	fill.rotation = Vector3(-0.35, -2.3, 0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.6, 0.75, 1.0)
	world.add_child(fill)
	for p in [Vector3(-26, 30, 18), Vector3(26, 30, -18)]:   # pad spotlights
		var sp := SpotLight3D.new()
		sp.position = p
		sp.look_at_from_position(p, Vector3(0, 3, 0), Vector3.UP)
		sp.spot_range = 70.0
		sp.spot_angle = 32.0
		sp.light_energy = 1.6
		sp.light_color = Color(1.0, 0.93, 0.8)
		world.add_child(sp)
	var rim := OmniLight3D.new()                   # Earthlight through the window
	rim.position = Vector3(0, 18, -46)
	rim.omni_range = 75.0
	rim.light_energy = 1.4
	rim.light_color = Color(0.55, 0.75, 1.0)
	world.add_child(rim)
	_build_hangar()
	model_root = Node3D.new()
	world.add_child(model_root)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 600.0
	world.add_child(cam)
	glow = StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(0.4, 1.0, 0.85, 0.3)
	glow.cull_mode = BaseMaterial3D.CULL_BACK

## polished floor plates, the landing pad, a window wall with Earth outside, ribbed
## side wall, ceiling lamp banks, a gantry, crates and drums
func _build_hangar() -> void:
	models.parts.clear()
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.24, 0.25, 0.26)
	fm.metallic = 0.2
	fm.roughness = 0.5
	Models.panelled(fm, 0.035, "")
	fm.normal_scale = 0.4
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(200, 200)
	var fl := MeshInstance3D.new()
	fl.mesh = floor_mesh
	fl.material_override = fm
	world.add_child(fl)
	Models.plating = 0.0
	models.cyl(world, Vector3(0, 0.02, 0), 31.0, 31.0, 0.04, Models.GOLD, Vector3.ZERO, 0.0, 96)
	for d in [[0.04, 29.5, Color(0.16, 0.18, 0.2)], [0.05, 18.0, Color(0.24, 0.26, 0.28)]]:   # matte pad, no glare
		var pad := models.cyl(world, Vector3(0, d[0], 0), d[1], d[1], 0.04, d[2], Vector3.ZERO, 0.0, 96)
		pad.material_override = Models.mat(d[2], 0.05, 0.85)
	for k in 24:               # hazard stripes and pad lights round the rim
		var a := TAU * k / 24.0
		var stripe := models.box(world, Vector3(cos(a) * 30.25, 0.07, sin(a) * 30.25), Vector3(1.2, 0.03, 2.6), Color(0.1, 0.1, 0.1), Vector3(0, -a + 0.5, 0))
		stripe.material_override = Models.textured("hazard_albedo.jpg", 0.25)
		if k % 3 == 0:
			models.cyl(world, Vector3(cos(a) * 31.6, 0.1, sin(a) * 31.6), 0.35, 0.35, 0.12, Color(0.4, 1.0, 0.8), Vector3.ZERO, 3.0, 12)
	for x in [-70.0, 70.0]:     # taxi lines
		models.box(world, Vector3(x * 0.72, 0.03, 0), Vector3(0.5, 0.02, 200), Models.GOLD)
	Models.plating = 0.035
	Models.skin = "grille"        # vents and pipe runs on the hangar walls
	# --- back wall, with a window onto space ---
	var wall := Color(0.3, 0.33, 0.36)
	models.box(world, Vector3(0, 3.5, -55), Vector3(200, 7, 1.5), wall)
	models.box(world, Vector3(0, 38, -55), Vector3(200, 12, 1.5), wall)
	models.box(world, Vector3(-66, 20, -55), Vector3(68, 24, 1.5), wall)
	models.box(world, Vector3(66, 20, -55), Vector3(68, 24, 1.5), wall)
	for x in [-32.0, -16.0, 0.0, 16.0, 32.0]:
		models.box(world, Vector3(x, 20, -54.6), Vector3(1.4 if absf(x) < 30 else 2.6, 26, 1.8), Color(0.38, 0.4, 0.43))
	for y in [7.0, 32.0]:
		models.box(world, Vector3(0, y, -54.6), Vector3(66, 1.6, 2.0), Color(0.38, 0.4, 0.43))
	models.box(world, Vector3(0, 6.0, -53.8), Vector3(200, 0.4, 0.3), Color(0.5, 0.85, 1.0), Vector3.ZERO, 2.5)
	_space_view()
	# --- side wall: ribs, lamp strips, a gallery walkway ---
	models.box(world, Vector3(-60, 22, 0), Vector3(1.5, 44, 200), Color(0.27, 0.3, 0.32))
	for z in range(-45, 100, 15):
		models.box(world, Vector3(-58.8, 22, z), Vector3(2.2, 44, 1.6), Color(0.36, 0.38, 0.41))
		models.box(world, Vector3(-57.6, 26, z + 7.5), Vector3(0.3, 6.0, 0.6), Color(1.0, 0.92, 0.75), Vector3.ZERO, 2.2)
	models.box(world, Vector3(-55, 16, 20), Vector3(8, 0.6, 150), Color(0.34, 0.36, 0.39))    # gallery
	models.box(world, Vector3(-51.2, 17.2, 20), Vector3(0.2, 1.8, 150), Models.GOLD)
	# --- ceiling: lamp banks and a gantry crane ---
	for x in [-36.0, -12.0, 12.0, 36.0]:
		models.box(world, Vector3(x, 42, -2), Vector3(3.0, 1.0, 100), Color(0.22, 0.24, 0.26))
		models.box(world, Vector3(x, 41.4, -2), Vector3(2.2, 0.2, 98), Color(1.0, 0.97, 0.9), Vector3.ZERO, 3.0)
	models.box(world, Vector3(0, 34, -6), Vector3(110, 2.0, 2.4), Color(0.85, 0.62, 0.2))       # crane beam
	models.box(world, Vector3(8, 32.4, -6), Vector3(4, 1.6, 3.4), Color(0.25, 0.27, 0.3))       # trolley
	models.cyl(world, Vector3(8, 27, -6), 0.12, 0.12, 10.0, Color(0.15, 0.15, 0.15))
	models.box(world, Vector3(8, 21.6, -6), Vector3(1.6, 1.0, 1.6), Color(0.85, 0.62, 0.2))     # hook block
	# --- props along the walls ---
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 9:
		var p := Vector3(-50 + (i % 3) * 3.4, 1.5 + (i / 3) * 3.0, -46 + (i % 2) * 0.6)
		if i / 3 == 2 and i % 3 != 1:
			continue
		models.box(world, p, Vector3(3.2, 3.0, 3.2), [Color(0.3, 0.42, 0.34), Color(0.5, 0.45, 0.32), Color(0.34, 0.38, 0.45)][i % 3], Vector3(0, rng.randf_range(-0.1, 0.1), 0))
	for i in 6:
		var p := Vector3(-52 + (i % 3) * 2.2, 1.6, 30 + (i / 3) * 2.2)
		models.cyl(world, p, 1.0, 1.0, 3.2, Color(0.75, 0.3, 0.15) if i % 2 == 0 else Color(0.2, 0.4, 0.6), Vector3.ZERO, 0.0, 20)
		models.cyl(world, p + Vector3(0, 0.6, 0), 1.03, 1.03, 0.2, Color(0.2, 0.2, 0.2), Vector3.ZERO, 0.0, 20)
	for z in [-30.0, 40.0]:     # tool carts and a fuel bowser
		models.box(world, Vector3(44, 1.6, z), Vector3(4, 1.6, 2.4), Color(0.7, 0.18, 0.15))
		models.box(world, Vector3(44, 2.9, z), Vector3(4, 1.0, 2.4), Color(0.25, 0.27, 0.3))
	models.cyl(world, Vector3(-40, 3.0, 10), 2.6, 2.6, 12.0, Color(0.8, 0.8, 0.78), Vector3(PI / 2, 0, 0), 0.0, 32)
	models.box(world, Vector3(-40, 1.2, 10), Vector3(5.5, 1.8, 13), Color(0.25, 0.27, 0.3))
	# --- the lifting cradle for the lander bay ---
	cradle = Node3D.new()
	world.add_child(cradle)
	for fp in [Vector3(14, 0.4, 12), Vector3(-14, 0.4, -12), Vector3(-12, 0.4, 14)]:     # floor lamps that light the keel
		var up := SpotLight3D.new()
		up.position = fp
		up.look_at_from_position(fp, Vector3(0, 8, 0), Vector3.UP)
		up.spot_range = 45.0
		up.spot_angle = 50.0
		up.light_energy = 3.2
		up.light_color = Color(0.95, 0.95, 1.0)
		cradle.add_child(up)
	for z in [-12.0, 12.0]:
		models.box(cradle, Vector3(0, 23, z), Vector3(1.0, 22, 1.0), Color(0.35, 0.37, 0.4))
		models.box(cradle, Vector3(0, 12.4, z), Vector3(30, 0.8, 1.4), Models.GOLD)
	models.parts.clear()
	Models.plating = 0.13
	Models.skin = "scout"
	_blob = MeshInstance3D.new()                  # soft contact shadow under the craft
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	_blob.mesh = q
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.55))
	g.set_color(1, Color(0, 0, 0, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	bm.albedo_texture = gt
	_blob.material_override = bm
	_blob.position.y = 0.09
	world.add_child(_blob)

## stars and Earth beyond the window: Earth is drawn by PlanetShade in a small 2D view
func _space_view() -> void:
	var img := Image.create(1024, 512, false, Image.FORMAT_RGB8)
	img.fill(Color(0.005, 0.008, 0.015))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 1400:
		var b := pow(rng.randf(), 3.0)
		var c := Color(0.6 + b * 0.4, 0.65 + b * 0.35, 0.8 + b * 0.2) * (0.25 + b * 0.9)
		img.set_pixel(rng.randi_range(0, 1023), rng.randi_range(0, 511), c)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = ImageTexture.create_from_image(img)
	var stars := MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(320, 160)
	stars.mesh = sq
	stars.material_override = sm
	stars.position = Vector3(0, 20, -140)
	world.add_child(stars)
	var pv := SubViewport.new()
	pv.size = Vector2i(512, 512)
	pv.transparent_bg = true
	pv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(pv)
	var holder := Node2D.new()
	pv.add_child(holder)
	var tex: Texture2D = load("res://assets/map/earth.png")
	var sp := PlanetShade.sprite(holder, tex, "earth", Vector2(-0.9, -0.35))
	PlanetShade.place(sp, Rect2(16, 16, 480, 480))
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	em.albedo_texture = pv.get_texture()
	var earth := MeshInstance3D.new()
	var eq := QuadMesh.new()
	eq.size = Vector2(110, 110)
	earth.mesh = eq
	earth.material_override = em
	earth.position = Vector3(14, -18, -120)
	world.add_child(earth)

func _rebuild_model() -> void:
	for c in model_root.get_children():
		c.free()
	var s = GameState.ship
	var mods := _trial()
	if bay == "rover":
		models.build_rover(model_root, mods, s.module_table)
	elif bay == "lander":
		models.build_lander(model_root, mods, s.module_table)     # the pod the ship carries, on its own legs
	else:
		models.build_ship(model_root, mods, s.module_table, s.hull_id)
	cradle.visible = false
	var foot: Vector2 = {"ship": Vector2(62, 48), "lander": Vector2(17, 17), "rover": Vector2(6.5, 5.0)}[bay]
	_blob.scale = Vector3(foot.x, 1, foot.y)
	_blob.material_override.albedo_color = Color(1, 1, 1, 1.0)
	for mi in models.parts.get(group, []):
		(mi as MeshInstance3D).material_overlay = glow

func _place_camera() -> void:
	var off := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw)) * dist
	cam.position = target + off
	cam.position.y = maxf(cam.position.y, 0.4)       # never under the bay floor: look up at the lander's belly instead
	cam.look_at(target, Vector3.UP)

# --- the screen around it ------------------------------------------------------------

## a top-bar button of fixed width that never grows into its neighbour
func _top_button(text: String, cb: Callable, w: float) -> Button:
	var b := UI.button(text, cb, w)
	b.size = Vector2(w, 0)
	return b

func _build_ui() -> void:
	add_child(_at(UI.label("HANGAR · Earth orbital spaceport", UI.GOLD, 12), Vector2(10, 3)))
	var x := 212.0
	for b in ["ship", "lander", "rover"]:
		var key := "%d" % (["ship", "lander", "rover"].find(b) + 1)
		var tb := _top_button("%s [%s]" % [BAYS[b]["tab"], key], func(): _set_bay(b, true), 80.0)
		add_child(_at(tb, Vector2(x, 1)))
		tabs[b] = tb
		x += 82.0
	credits_lbl = UI.label("", UI.CREAM, 10)
	add_child(_at(credits_lbl, Vector2(x + 2.0, 5)))
	var back := _top_button("Back (Esc)", _leave, 72.0)
	add_child(_at(back, Vector2(554, 1)))
	# the bay tabs and Back stay on top of the view and the part panel, which they overlap at
	# the theme's button height: otherwise those took the clicks and taps (22 Dec sweep)
	for top in tabs.values() + [back]:
		(top as CanvasItem).move_to_front.call_deferred()
	view_tex = TextureRect.new()
	view_tex.texture = view.get_texture()
	view_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view_tex.stretch_mode = TextureRect.STRETCH_SCALE
	view_tex.position = VIEW_RECT.position
	view_tex.size = VIEW_RECT.size
	view_tex.mouse_filter = Control.MOUSE_FILTER_STOP
	view_tex.gui_input.connect(_view_input)
	add_child(view_tex)
	add_child(_at(UI.label("Drag to turn · wheel to zoom · Q / E", UI.PALE, 8), Vector2(14, 205)))
	var sb := ColorRect.new()
	sb.color = Color(UI.DEEP, 0.85)
	sb.position = Vector2(8, 222)
	sb.size = Vector2(376, 108)
	add_child(sb)
	stats_grid = GridContainer.new()
	stats_grid.columns = 3
	stats_grid.position = Vector2(13, 224)
	stats_grid.size = Vector2(366, 104)
	stats_grid.add_theme_constant_override("h_separation", 8)
	stats_grid.add_theme_constant_override("v_separation", 0)
	add_child(stats_grid)
	var rb := ColorRect.new()
	rb.color = Color(UI.DEEP, 0.85)
	rb.position = Vector2(390, 24)
	rb.size = Vector2(244, 306)
	add_child(rb)
	var dsc := ScrollContainer.new()      # long texts (a locked part's reason) scroll, not spill
	dsc.position = Vector2(396, 40)       # below the bay tabs and Back, which used to cover the part's name
	dsc.size = Vector2(234, 138)
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(dsc)
	detail = VBoxContainer.new()
	detail.custom_minimum_size = Vector2(226, 0)
	detail.add_theme_constant_override("separation", 2)
	dsc.add_child(detail)
	var sc := ScrollContainer.new()
	sc.position = Vector2(394, 180)
	sc.size = Vector2(238, 148)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	list = VBoxContainer.new()
	list.custom_minimum_size = Vector2(226, 0)
	list.add_theme_constant_override("separation", 1)
	sc.add_child(list)

func _at(c: Control, p: Vector2) -> Control:
	c.position = p
	return c

func _wrap(text: String, colour: Color, sz: int = 9) -> Label:
	var l := UI.label(text, colour, sz)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(228, 0)
	return l

func _set_bay(b: String, reset_pick: bool) -> void:
	bay = b
	var cfg: Dictionary = BAYS[b]
	target = cfg["target"]
	dist = cfg["dist"]
	pitch = cfg["pitch"]
	if reset_pick or not group in cfg["groups"]:
		group = String(cfg["groups"][0])
		preview = ""
	for k in tabs:
		(tabs[k] as Button).text = BAYS[k]["tab"] if TouchPad.active else "%s [%d]" % [BAYS[k]["tab"], ["ship", "lander", "rover"].find(k) + 1]
		(tabs[k] as Button).modulate = Color(1.25, 1.1, 0.6) if k == b else Color(0.8, 0.8, 0.8)    # the open bay lit gold
	_refresh()

func _pick(g: String) -> void:
	group = g
	preview = ""
	_refresh()

func _try(id: String) -> void:
	preview = id
	_refresh()

func _refresh() -> void:
	var s = GameState.ship
	credits_lbl.text = TelemetryExplain.mu(s.credits)
	_rebuild_model()
	_place_camera()
	_fill_stats()
	_fill_detail()
	_fill_list()

## the modules as they would be with the part being tried on
func _trial() -> Array:
	var s = GameState.ship
	var out: Array = s.modules.duplicate()
	if preview == "":
		return out
	if _slot() >= 0:              # a hardpoint: the new weapon takes that slot's place
		var n := -1
		for k in out.size():
			if String(s.module_table[out[k]].get("group", "")) in ["laser", "missile", "cannon"]:
				n += 1
				if n == _slot():
					out[k] = preview
					return out
		out.append(preview)
		return out
	for id in s.modules:
		if String(s.module_table[id].get("group", "")) == group:
			out.erase(id)
	if preview != "std":
		out.append(preview)
	return out

## 0 or 1 when a weapon hardpoint is picked, else -1
func _slot() -> int:
	return int(group.substr(2)) - 1 if group.begins_with("hp") else -1

func _group_modules(g: String) -> Array:
	var s = GameState.ship
	var out := []
	if g.begins_with("hp"):
		return _group_modules("laser") + _group_modules("missile") + _group_modules("cannon")
	for id in s.module_table:
		if String(s.module_table[id].get("group", "")) == g:
			if s.module_table[id].has("plan") and not id in s.gun_rack and not id in s.hardpoints():
				continue                              # a captured kind shows once you have built one
			out.append(s.module_table[id])
	# by kind, then class, so each bought kind of gun (fam) gets its own row
	out.sort_custom(func(a, b): return [String(a.get("fam", "")), int(a["class"])] < [String(b.get("fam", "")), int(b["class"])])
	return out

func _fitted_id(g: String) -> String:
	var s = GameState.ship
	if g.begins_with("hp"):
		return String(Models.hardpoints(s.modules, s.module_table)[int(g.substr(2)) - 1])
	for id in s.modules:
		if String(s.module_table[id].get("group", "")) == g:
			return String(id)
	return ""

## empty when the part can be fitted; otherwise why not (class 3+ unlocks with the
## track's experience tier, class 4-5 also with its licence quest: ShipState.lock_reason)
func _lock_reason(id: String) -> String:
	var s = GameState.ship
	if id == "" or id == "std" or not s.has_method("lock_reason"):
		return ""
	return String(s.lock_reason(id))

func _fill_detail() -> void:
	for c in detail.get_children():
		detail.remove_child(c)
		c.queue_free()                    # never free(): the button being pressed is one of these, and the web version crashes
	var s = GameState.ship
	var fitted := _fitted_id(group)
	detail.add_child(UI.label(NAMES.get(group, group), UI.GOLD, 11))
	var now_txt: String = String(s.module_table[fitted]["name"]) if fitted != "" else String(STANDARD.get(group, "not fitted"))
	detail.add_child(_wrap("Fitted: %s" % now_txt, UI.PALE))
	# class buttons: try any of them on
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	if (STANDARD.has(group) or fitted == "") and _slot() < 0:
		var sel_std := preview == "std" or (preview == "" and fitted == "")
		row.add_child(_class_button("STD" if STANDARD.has(group) else "NONE", sel_std, func(): _try("std" if fitted != "" else "")))
	# A weapon hardpoint: first pick the KIND of weapon, then its class (owner, 26 Dec), so every kind
	# is in view at once and the numbers and the FIT button stay on screen.
	var kind_now := ""
	# a weapon hardpoint has more to show: its panel takes most of the column, the parts list the rest
	var dsc := detail.get_parent() as Control
	var lsc := list.get_parent() as Control
	if dsc and lsc:
		var tall := _slot() >= 0
		dsc.size.y = 222.0 if tall else 138.0
		lsc.position.y = 264.0 if tall else 180.0
		lsc.size.y = 64.0 if tall else 148.0
	if _slot() >= 0:
		var kinds: Array = []
		for m0 in _group_modules(group):
			if not _kind(m0) in kinds:
				kinds.append(_kind(m0))
		var shown := preview if s.module_table.has(preview) else fitted
		kind_now = hp_kind if hp_kind in kinds else (_kind(s.module_table[shown]) if shown != "" else String(kinds[0]))
		hp_kind = kind_now
		detail.add_child(UI.label("1. Kind of weapon", UI.PALE, 8))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 2)
		flow.add_theme_constant_override("v_separation", 2)
		flow.custom_minimum_size = Vector2(224, 0)
		for kd in kinds:
			var kname: String = kd
			flow.add_child(_class_button(kname.to_upper(), kname == kind_now, func():
				hp_kind = kname
				preview = ""
				_refresh()))
		detail.add_child(flow)
		detail.add_child(UI.label("2. Class", UI.PALE, 8))
	for m in _group_modules(group):
		if _slot() >= 0 and _kind(m) != kind_now:
			continue
		var id := String(m["id"])
		var sel := preview == id or (preview == "" and fitted == id)
		var tag := ("L%d" if String(m["group"]) == "laser" else "M%d") if _slot() >= 0 else "C%d"
		if m.has("plan"):
			tag = String(m["name"]).get_slice(" ", 1).to_upper().left(7) + " %d"
		if m.has("fam"):
			tag = String(m["name"]).get_slice(" ", 0).to_upper().left(7) + " %d"
		if _slot() >= 0 and row.get_child_count() > 0 and (String(row.get_meta("fam", "")) != String(m["group"]) + String(m.get("fam", "")) or m.has("plan") and row.get_child_count() >= 3):
			detail.add_child(row)
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 2)
		row.set_meta("fam", String(m["group"]) + String(m.get("fam", "")))
		var cb := _class_button(tag % (int(m["class"]) - (1 if m.has("plan") else 0)), sel, func(): _try(id if id != fitted else ""))
		var why := _lock_reason(id)
		if why != "" and id != fitted:          # can still be tried on, but not fitted
			cb.modulate = Color(0.6, 0.6, 0.6)
			cb.tooltip_text = "Locked: " + why
		row.add_child(cb)
	detail.add_child(row)
	if preview == "" or preview == "std":
		var tip := "Pick a class above to try it on: the ship shows the part, and the numbers below show the change."
		if preview == "std" and fitted != "":
			tip = "The standard part, for comparison. Fitting a better part trades the old one in for half its price."
		detail.add_child(_wrap(tip, UI.CREAM))
		return
	var m: Dictionary = s.module_table[preview]
	var cost: float = float(m["price"]) - s.trade_in(preview)
	if _slot() >= 0:                  # trades in whatever that hardpoint holds
		cost = float(m["price"]) - (roundf(float(s.module_table[fitted]["price"]) * 0.5) if fitted != "" else 0.0)
	# the fit button sits under the classes so a long text never pushes it out of the panel
	var lock := _lock_reason(preview)
	var on_rack: bool = _slot() >= 0 and preview in s.gun_rack
	if on_rack:
		cost = 0.0
	var fit_text := ("Fit it from the rack" if on_rack else "Fit it: %s" % TelemetryExplain.mu(cost)) if lock == "" else "Locked"
	var fb := UI.button(fit_text, func(): _fit(preview), 150)
	fb.disabled = lock != "" or cost > s.credits
	if lock == "" and cost > s.credits:
		fb.tooltip_text = "Not enough MU yet: exploring, surveys and contracts pay."
	detail.add_child(UI.row([fb, UI.help(func(): TelemetryExplain.show_card("upgrade", {"module": m, "ship_t": s.total_mass_t()}))]))
	if lock != "":
		detail.add_child(_wrap(lock, UI.GOLD))
	detail.add_child(_wrap(String(m.get("text", "")), UI.CREAM))

## the kind of weapon a module is: its bought family (seeker, flak ...), the race it was captured from, or laser / missile
func _kind(m: Dictionary) -> String:
	return String(m.get("fam", m.get("plan", m.get("group", ""))))

func _class_button(text: String, selected: bool, cb: Callable) -> Button:
	var b := UI.button(("▶" if selected else "") + text, cb, 34)
	b.add_theme_font_size_override("font_size", 9)
	if selected:
		b.add_theme_color_override("font_color", UI.GOLD)
	return b

func _fill_list() -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()                    # never free(): the button being pressed is one of these, and the web version crashes
	var s = GameState.ship
	for g in BAYS[bay]["groups"]:
		var fc: int = s.fitted_class(g) if not g.begins_with("hp") else 0
		var state := ("class %d" % fc) if fc > 0 else "none"
		if g.begins_with("hp"):
			var wid := _fitted_id(g)
			state = "empty" if wid == "" else "%s %d" % [String(s.module_table[wid]["name"]).get_slice(" ", 1), int(s.module_table[wid]["class"]) - 1] if s.module_table[wid].has("plan") else "%s %d" % ["laser" if String(s.module_table[wid]["group"]) == "laser" else "missiles", int(s.module_table[wid]["class"])]
		var txt := "%s%s · %s" % ["▶ " if g == group else "", NAMES.get(g, g), state]
		var b := UI.button(txt, func(): _pick(g), 226)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 9)
		if g == group:
			b.add_theme_color_override("font_color", UI.GOLD)
		list.add_child(b)

func _fit(id: String) -> void:
	var s = GameState.ship
	var ok: bool = s.fit_gun(id, _slot()) if _slot() >= 0 and id in s.gun_rack else s.install_weapon(id, _slot()) if _slot() >= 0 and s.has_method("install_weapon") else s.install(id)
	if ok:
		GameState.say("Fitted: %s." % s.module_table[id]["name"])
		var snd: Node = get_tree().root.get_node_or_null("Sound")
		if snd:
			snd.play("click", 0.0)
		preview = ""
	else:
		var why := _lock_reason(id)
		GameState.say(("Locked: " + why) if why != "" else "Not enough MU.")
	GameState.notify()
	_refresh()

# --- the numbers -------------------------------------------------------------------------

## rows of [name, value, unit, decimals, higher is better]
func _stats_for(mods: Array) -> Array:
	var s = GameState.ship
	var keep: Array = s.modules
	s.modules = mods
	var out: Array = []
	match bay:
		"ship": out = _ship_rows(s)
		"lander": out = _lander_rows(s)
		"rover": out = _rover_rows(s)
	s.modules = keep
	return out

static func handling(s) -> Dictionary:
	return Models.handling(s)

func _ship_rows(s) -> Array:
	var h := handling(s)
	return [
		["Mass (now)", h["mass_t"], "t", 1, false],
		["Push", h["acc"], "m/s²", 0, true],
		["Turn rate", h["turn"], "°/s", 0, true],
		["Top speed", h["top"], "m/s", 0, true],
		["Push, hold full", _full_hold_push(s, h, false), "m/s²", 0, true],
		["…antigravity on", _full_hold_push(s, h, true), "m/s²", 0, true],
		["Antigravity time", s.grav_seconds() if s.grav_store_mj() > 0.0 else 0.0, "s", 0, true],
		["Armour", s.armour() * 100.0, "%", 0, true],
		["Shields", s.shield_mj(), "MJ", 0, true],
		["Shield recharge", s.shield_mw(), "MW", 0, true],
		["Laser", s.laser_mw(), "MW", 0, true],
		["Missile", s.missile_mj(), "MJ", 0, true],
		["Fuel tank", s.fuel_cap_t(), "t", 0, true],
		["Cargo hold", s.cargo_cap_t(), "t", 0, true],
	]

## push with the hold filled to the brim (and, with antigravity on, with that cargo weighing nothing)
func _full_hold_push(s, h: Dictionary, anti: bool) -> float:
	var f: float = h.get("force_kn", float(h["acc"]) * float(h["mass_t"]))
	var m_full: float = float(h["mass_t"]) - s.cargo_mass_t() + s.cargo_cap_t()
	if anti and s.grav_store_mj() > 0.0:
		m_full -= s.cargo_cap_t()
	return f / maxf(1.0, m_full)

func _lander_rows(s) -> Array:
	var m: float = s.dry_mass_t() + s.fuel_cap_t() + s.cargo_mass_t()     # tank full, as you set off
	var f: float = s.retro_thrust_kn()
	return [
		["Mass (full tank)", m, "t", 1, false],
		["Thrust", f, "kN", 0, true],
		["Moon spare push", f / m - MOON_G, "m/s²", 1, true],
		["Mars spare push", f / m - MARS_G, "m/s²", 1, true],
		["Earth spare push", f / m - EARTH_G, "m/s²", 1, true],
		["Heat shield", s.heat_limit_kw(), "kW/m²", 0, true],
		["Radar sees", s.radar_m(), "m", 0, true],
		["Parachute", s.chute_cda(), "m²", 0, true],
		["Fuel tank", s.fuel_cap_t(), "t", 0, true],
		["Dry mass", s.dry_mass_t(), "t", 1, false],
	]

func _rover_rows(s) -> Array:
	var m: float = s.rover_mass_t()
	var w: Array = s.rover_weapons() if s.has_method("rover_weapons") else []
	return [
		["Rover mass", m, "t", 1, false],
		["Motor", s.rover_motor_kn(), "kN", 0, true],
		["Push (F ÷ m)", s.rover_motor_kn() / m, "m/s²", 1, true],
		["Grip", s.rover_grip(), "μ", 2, true],
		["Top speed", s.rover_vmax(), "m/s", 0, true],
		["Lands from", s.rover_tol(), "m/s", 0, true],
		["Jets", s.rover_jet_kn(), "kN", 0, true],
		["Moon jet lift", s.rover_jet_kn() / (m * MOON_G), "× weight", 1, true],
		["Drill speed", s.drill_speed(), "×", 1, true],
		["Weapons", float(w.size()), "", 0, true],
	]

func _fill_stats() -> void:
	for c in stats_grid.get_children():
		stats_grid.remove_child(c)
		c.queue_free()                    # never free(): the button being pressed is one of these, and the web version crashes
	var s = GameState.ship
	var before := _stats_for(s.modules.duplicate())
	var after := _stats_for(_trial())
	for i in before.size():
		var r: Array = before[i]
		var a: float = after[i][1]
		var b: float = r[1]
		var fmt := "%." + str(int(r[3])) + "f"
		var txt := "%s  %s" % [r[0], fmt % b]
		var col := UI.CREAM
		if absf(a - b) > 0.0001:
			txt += " → " + fmt % a
			var better: bool = (a > b) == bool(r[4])
			col = Color(0.5, 0.95, 0.55) if better else Color(1.0, 0.5, 0.45)
		txt += " " + String(r[2])
		stats_grid.add_child(UI.label(txt, col, 8))
	var card_btn := UI.button("[?] the physics", _explain, 0)
	card_btn.add_theme_font_size_override("font_size", 8)
	stats_grid.add_child(card_btn)
	if bay == "ship":                     # the cargo pod is bought here, or at the airlock
		var pod := UI.button("Buy cargo pod: %d MU" % int(CargoPod.PRICE) if not CargoPod.owned(s) else "Cargo pod: aboard" if CargoPod.state(s) == "home" else "Cargo pod: away", func():
			if CargoPod.buy(GameState.ship):
				Sound.play("zz_reward", -6.0)
				GameState.say("Cargo pod fitted. Out in space, press SEND ORE TO EARTH.")
				GameState.notify()
				GameState.save_game(1)
			_refresh(), 0)
		pod.add_theme_font_size_override("font_size", 8)
		pod.disabled = CargoPod.owned(s) or s.credits < CargoPod.PRICE
		stats_grid.add_child(pod)

const CargoPod = preload("res://src/sim/CargoPod.gd")
## the [?] card for this bay, with the numbers for the part being tried on
func _explain() -> void:
	var s = GameState.ship
	var keep: Array = s.modules
	s.modules = _trial()
	match bay:
		"ship":
			var h := handling(s)
			TelemetryExplain.show_card("handling", {"mass_t": h["mass_t"], "acc": h["acc"], "turn": h["turn"]})
		"lander":
			TelemetryExplain.show_card("twr", {"mass_t": s.dry_mass_t() + s.fuel_cap_t(), "thrust_kn": s.retro_thrust_kn(), "g_ms2": MARS_G, "body": GameState.galaxy.body("mars")})
		"rover":
			var m: float = s.rover_mass_t()
			var f: float = s.rover_motor_kn()
			TelemetryExplain.show_custom("Driving on another world", "a = F ÷ m      grip limit = μ g",
				["Motor %s kN ÷ rover %s t = %s m/s² of push on the flat." % [str(int(f)), "%.1f" % m, "%.1f" % (f / m)],
				"But the wheels can only push as hard as they grip: at most μ × g.",
				"On the Moon (g = 1.62 m/s²) with μ = %s that is %s m/s², so a bigger motor spins the wheels unless the grip is better too." % ["%.2f" % s.rover_grip(), "%.1f" % (s.rover_grip() * MOON_G)],
				"Jump jets: %s kN against a weight of %s kN on the Moon. More than 1 × weight and you lift off." % [str(int(s.rover_jet_kn())), "%.1f" % (m * MOON_G)]])
	s.modules = keep

# --- input and motion ---------------------------------------------------------------------

func _view_input(ev: InputEvent) -> void:
	if ev is InputEventMagnifyGesture:            # touch: pinch to zoom (spread = closer)
		var zr: Array = BAYS[bay]["zoom"]
		dist = clampf(dist / ev.factor, zr[0], zr[1])
		idle_t = 0.0
		return
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			dragging = ev.pressed
		elif ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var z: Array = BAYS[bay]["zoom"]
			dist = clampf(dist * (0.9 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), z[0], z[1])
			idle_t = 0.0
	elif (ev is InputEventMouseMotion and dragging) or ev is InputEventScreenDrag:
		yaw -= ev.relative.x * 0.01
		pitch = clampf(pitch + ev.relative.y * 0.006, -0.25 if bay == "lander" else 0.05, 1.2)
		idle_t = 0.0

func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	match ev.keycode:
		KEY_ESCAPE: _leave()
		KEY_1: _set_bay("ship", true)
		KEY_2: _set_bay("lander", true)
		KEY_3: _set_bay("rover", true)
		_: return
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	t += delta
	idle_t += delta
	var turn := 0.0
	if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
		turn += 1.0
	if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_RIGHT):
		turn -= 1.0
	if turn != 0.0:
		yaw += turn * 1.4 * delta
		idle_t = 0.0
	elif idle_t > 3.0 and not dragging:
		yaw += 0.18 * delta          # a slow turntable when nobody is touching it
	glow.albedo_color.a = 0.18 + 0.14 * sin(t * 4.0)
	if cycle_t >= 0.0:
		cycle_t += delta
		if cycle_t > 1.6:
			cycle_t = 0.0
			var ids: Array = ["std"]
			for m in _group_modules(group):
				ids.append(String(m["id"]))
			var i := ids.find(preview if preview != "" else "std")
			preview = String(ids[(i + 1) % ids.size()])
			_refresh()
	_place_camera()

func _leave() -> void:
	closed.emit()
	queue_free()
