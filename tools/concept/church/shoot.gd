extends SceneTree
# Sample pictures only. args: level, shots file
const D := "/tmp/claude-0/s/028556328740/scratchpad/church/"
var W: Node3D
var cam: Camera3D
var tex := {}
var sty := 1
var mats := {}
func img(p: String) -> Texture2D:
	if not tex.has(p):
		var i := Image.load_from_file(p); i.generate_mipmaps(); tex[p] = ImageTexture.create_from_image(i)
	return tex[p]
const MT := {"stone": "sandstone_cracks", "plaster": "worn_plaster_wall", "slab": "sandstone_cracks", "wood": "medieval_wood", "sand": "red_sand", "hill": "red_sand", "metal": "rusty_metal_02", "rock": "rubble", "flag": "monastery_stone_floor", "bronze": "rusty_metal_02", "bone": "", "ice": "", "deck": "metal_plate", "basalt": "dark_rock_02"}
func mat(n: String, lv: int) -> Material:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.9
	var t: String = MT.get(n, "")
	if lv > 1 and n == "stone": t = "rough_plaster_broken" if lv == 9 else "sandstone_cracks"
	if t != "":
		m.albedo_texture = img(D + "ph/t/%s_d.jpg" % t)
		m.normal_enabled = true; m.normal_texture = img(D + "ph/t/%s_n.jpg" % t); m.normal_scale = 1.3
		m.orm_texture = null
		m.roughness_texture = img(D + "ph/t/%s_a.jpg" % t); m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN; m.roughness = 1.0
		m.ao_enabled = true; m.ao_texture = img(D + "ph/t/%s_a.jpg" % t); m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		if n in ["stone", "slab"]: m.albedo_color = Color(1.05, 1.16, 1.42) if lv == 1 else Color(1.15, 1.45, 2.0)
	match n:
		"glass", "glassw":
			m.emission_enabled = true; m.emission = Color.WHITE; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.8, 0.8, 0.8)
			if n == "glassw": m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(1, 1, 1, 0.55)
		"beam", "patch":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(1, 1, 1, (0.055 if lv == 1 else 0.02) if n == "beam" else 0.20)
		"neon": m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(1.9, 1.9, 1.9)
		"holo", "pod":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.albedo_color = Color(1, 1, 1, 0.42 if n == "holo" else 0.20)
		"bone": m.albedo_color = Color(0.62, 0.58, 0.5)
		"rock": m.albedo_color = Color(0.9, 0.85, 0.9)
		"basalt": m.albedo_color = Color(3.0, 2.9, 3.0); m.roughness_texture = null; m.roughness = 0.62
		"hill", "sand": m.albedo_color = [Color(0.62, 0.62, 0.66), Color(0.66, 0.60, 0.62), Color(0.36, 0.40, 0.46)][sty - 1]
		"crystal": m.roughness = 0.15; m.emission_enabled = true; m.emission = Color.WHITE; m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL; m.emission = Color(0.16, 0.12, 0.30); m.rim_enabled = true; m.rim = 1.0; m.emission_energy_multiplier = 1.3; m.albedo_color = Color(1.5, 1.5, 1.5)
		"panel", "trim", "slab":
			m.normal_texture = img(D + "ph/t/metal_plate_02_n.jpg"); m.normal_enabled = true; m.normal_scale = 0.25; m.metallic = 0.2; m.roughness = {"panel": 0.55, "trim": 0.36, "slab": 0.30}[n]; m.albedo_color = Color(0.66, 0.68, 0.72) if lv == 1 else Color(0.50, 0.52, 0.56)
		"deck": m.albedo_color = Color(1.0, 0.98, 1.0) if lv == 1 else Color(0.85, 0.83, 0.85); m.albedo_texture = null; m.normal_texture = img(D + "ph/t/metal_plate_02_n.jpg"); m.normal_scale = 0.2; m.metallic = 0.25; m.roughness_texture = null; m.roughness = 0.3; m.ao_enabled = false
		"panel_old": m.albedo_color = Color(2.3, 2.3, 2.4); m.metallic = 0.25; m.roughness_texture = null; m.roughness = 0.46
		"deck_old": m.albedo_color = Color(3.9, 3.3, 3.7); m.metallic = 0.1; m.roughness_texture = null; m.roughness = 0.28
		"flame": m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(2.2, 2.0, 1.7)
		"visor": m.metallic = 0.9; m.roughness = 0.18
		"bronze": m.metallic = 0.75; m.roughness = 0.55; m.albedo_texture = null; m.roughness_texture = null
		"metal": m.metallic = 0.5; m.albedo_color = Color(0.9, 0.95, 1.1)
		"suit", "wax": m.roughness = 0.5
		"water": m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(1, 1, 1, 0.72); m.roughness = 0.06; m.metallic = 0.3; m.normal_enabled = true; m.normal_texture = wave(); m.normal_scale = 0.35
		"ice": m.roughness = 0.12; m.emission_enabled = true; m.emission = Color(0.10, 0.34, 0.52); m.emission_energy_multiplier = 0.9; m.rim_enabled = true; m.rim = 0.8
		"glow": m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(1.6, 1.6, 1.6)
	return m
func wave() -> Texture2D:
	var n := FastNoiseLite.new(); n.frequency = 0.02; var i := n.get_seamless_image(256, 256); i.bump_map_to_normal_map(4.0); i.generate_mipmaps(); return ImageTexture.create_from_image(i)
func load_glb(p: String) -> Node3D:
	var d := GLTFDocument.new(); var s := GLTFState.new()
	if d.append_from_file(p, s) != OK: return null
	return d.generate_scene(s)
func meshes(n: Node, out: Array) -> Array:
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): meshes(c, out)
	return out
func xf(n: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D()
	var k: Node = n
	while k != top: t = (k as Node3D).transform * t; k = k.get_parent()
	return t
func _initialize() -> void: go()
func go() -> void:
	var a := OS.get_cmdline_user_args(); var code := a[0]; var lv := int(a[0][0]); sty = int(a[0][1])
	var shots: Array = JSON.parse_string(FileAccess.get_file_as_string(D + "shots%d.json" % lv))
	if a.size() > 1: shots = shots.filter(func(s): return s["n"] in a)
	await process_frame
	for c in root.get_children():
		if c is CanvasLayer or c is CanvasItem: c.visible = false
	var vp := SubViewport.new(); vp.size = Vector2i(3200, 1800); vp.own_world_3d = true; vp.msaa_3d = Viewport.MSAA_2X; vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.positional_shadow_atlas_size = 4096
	root.add_child(vp); W = Node3D.new(); vp.add_child(W)
	RenderingServer.directional_shadow_atlas_set_size(4096, false)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA); RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#05060b")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = [Color("#7380a8"), Color("#8098b4"), Color("#7c7cae")][sty - 1]; e.ambient_light_energy = [0.42, 0.50, 0.50][lv - 1] * [1.0, 2.0, 1.2][sty - 1] * (1.0 if lv == 1 else 1.9)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.tonemap_white = 2.2; e.tonemap_exposure = 1.2
	e.glow_enabled = true; e.glow_intensity = 0.7; e.glow_bloom = 0.04; e.glow_hdr_threshold = 0.95
	e.fog_enabled = true; e.fog_density = 0.006 if lv == 1 else 0.004; e.fog_light_color = [Color("#141a2a"), Color("#0c1c28"), Color("#1a1230")][sty - 1]; e.fog_sky_affect = 0.0
	e.adjustment_enabled = true; e.adjustment_contrast = 1.08; e.adjustment_saturation = 1.12
	var we := WorldEnvironment.new(); we.environment = e; W.add_child(we)
	if lv == 1:
		var s := DirectionalLight3D.new(); s.light_color = [Color("#8fb0ff"), Color("#b4d4ff"), Color("#8fa4ff")][sty - 1]; s.light_energy = [0.55, 1.15, 0.75][sty - 1]; s.shadow_enabled = true; s.shadow_blur = 3.0; s.directional_shadow_max_distance = 90; s.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL; s.shadow_blur = 1.3; s.shadow_bias = 0.04
		W.add_child(s); s.look_at_from_position(Vector3.ZERO, Vector3(0.22, -0.95, 1.05))
	var g := load_glb(D + "out/l%s.glb" % code)
	for m: MeshInstance3D in meshes(g, []):
		var st := SurfaceTool.new(); st.create_from(m.mesh, 0)
		var nm := String(m.name).get_slice("__", 0)
		if MT.get(nm, "") != "" or nm in ["water", "panel", "trim"]: st.generate_tangents()
		m.mesh = st.commit(); if not mats.has(nm): mats[nm] = mat(nm, lv)
		m.material_override = mats[nm]
		if nm in ["beam", "patch", "flame", "glass", "glassw", "water", "glow", "neon", "holo", "pod"]: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	W.add_child(g)
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(D + "out/l%s.json" % code))
	var src := {}
	for p in j["props"]:
		var k: String = p["m"]
		if not src.has(k):
			var n := load_glb(D + "ph/g/%s.glb" % k); var box := AABB(); var first := true
			for m: MeshInstance3D in meshes(n, []):
				var b: AABB = xf(m, n) * m.get_aabb(); box = b if first else box.merge(b); first = false
				for s in m.mesh.get_surface_count():
					var sm := m.mesh.surface_get_material(s) as StandardMaterial3D
					if sm: sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			src[k] = [n, box]; print(k, " ", box.size)
		var bx: AABB = src[k][1]; var h := Node3D.new(); var c: Node3D = src[k][0].duplicate(); var s: float = float(p["h"]) / bx.size.y
		c.scale *= s; c.position = -Vector3(bx.get_center().x, bx.position.y, bx.get_center().z) * s
		h.add_child(c); h.position = Vector3(p["p"][0], p["p"][1], p["p"][2]); h.rotation = Vector3(p["rx"], p["ry"], p["rz"]); W.add_child(h)
		if lv == 1 and k in ["boulder_01", "namaqualand_boulder_03"]:
			for m: MeshInstance3D in meshes(c, []):
				var sm := (m.mesh.surface_get_material(0) as StandardMaterial3D).duplicate(); sm.albedo_color = [Color(0.62, 0.42, 0.38), Color(0.85, 0.55, 0.48), Color(0.34, 0.30, 0.44)][sty - 1]; m.material_override = sm
	for l in j["lights"]:
		var o := OmniLight3D.new(); o.position = Vector3(l["p"][0], l["p"][1], l["p"][2]); o.light_color = Color(l["c"][0], l["c"][1], l["c"][2]); o.light_energy = float(l["e"]) * 1.4; o.omni_range = float(l["r"]); o.omni_attenuation = 1.2; o.shadow_enabled = bool(l["s"]); o.shadow_blur = 2.5; W.add_child(o)
	var F = load("res://src/render/Fighter3D.gd")
	for q in shots[0].get("who", []):
		var f = F.new(); W.add_child(f); f.load_model("res://assets/models/" + String(q[0])); f.position = Vector3(q[1], q[2], q[3]); f.rotation.y = float(q[4]); f.set_tint(Color(0.9, 0.9, 0.9), false)
		for m: MeshInstance3D in meshes(f, []):
			for i in m.get_surface_override_material_count():
				var sm := m.get_surface_override_material(i) as StandardMaterial3D
				if sm: print("crew ", sm.emission_enabled, sm.emission, sm.metallic, sm.albedo_color); sm.emission_enabled = false; sm.metallic = 0.0; sm.metallic_specular = 0.2; sm.rim_enabled = false
		for i in 12: f.step(0.05)
	cam = Camera3D.new(); W.add_child(cam); cam.current = true; cam.fov = 30.0; cam.far = 200
	for s in shots:
		var at := Vector3(s["at"][0], s["at"][1], s["at"][2]); var pr := deg_to_rad(float(s["pitch"])); var yr := deg_to_rad(float(s.get("yaw", 0)))
		cam.fov = float(s.get("fov", 30)); cam.position = at + Vector3(cos(pr) * sin(yr), sin(pr), cos(pr) * cos(yr)) * float(s["d"]); cam.look_at(at)
		if s.has("map"): e.fog_enabled = false; cam.far = 400
		for i in 3:
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE; await process_frame; await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.resize(1600, 900, Image.INTERPOLATE_LANCZOS); im.save_png(D + "out/%s_%d.png" % [s["n"], sty]); print("saved ", s["n"])
	quit()
