extends SceneTree
## What the gl_compatibility renderer (Godot 4.3) really does, measured rather than guessed:
## each feature is rendered twice (on / off) into a SubViewport and the two frames are compared.
## A feature "works" when switching it changes the picture. Run with a display (not --headless):
##   xvfb-run -a godot --path . --script tools/env/probe_compat.gd
## Prints one line per feature: PROBE <name> diff=<mean abs diff 0..255> -> works / NO EFFECT

const SIZE := Vector2i(256, 256)
var results := []

func _initialize() -> void:
	_run.call_deferred()

func _vp() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	return vp

func _env(vp: Node, mod: Callable = Callable()) -> Environment:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.3, 0.3, 0.35)
	e.ambient_light_energy = 0.5
	if mod.is_valid():
		mod.call(e)
	we.environment = e
	vp.add_child(we)
	return e

func _cam(vp: Node, pos: Vector3, at: Vector3) -> void:
	var c := Camera3D.new()
	vp.add_child(c)
	c.position = pos
	c.look_at_from_position(pos, at, Vector3.UP if absf((at - pos).normalized().y) < 0.99 else Vector3.FORWARD)
	c.current = true

func _mesh(vp: Node, m: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	vp.add_child(mi)
	return mi

func _noise_tex(normal: bool, freq := 0.08) -> Texture2D:
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = normal
	nt.bump_strength = 12.0
	var n := FastNoiseLite.new()
	n.frequency = freq
	nt.noise = n
	return nt

func _grab(vp: SubViewport) -> Image:
	for k in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img

## mean abs difference (0..255) and the share of pixels that changed by more than 8 levels
func _diff(a: Image, b: Image) -> Vector2:
	var s := 0.0
	var changed := 0
	var da := a.get_data()
	var db := b.get_data()
	var n := da.size() / 3
	for p in n:
		var d := 0.0
		for c in 3:
			d = maxf(d, absf(float(da[p * 3 + c]) - float(db[p * 3 + c])))
		s += d
		if d > 8.0:
			changed += 1
	return Vector2(s / float(n), 100.0 * float(changed) / float(n))

## build(vp, on) makes the scene with the feature on or off
func _probe(name: String, build: Callable, note := "") -> void:
	var imgs := []
	for on in [false, true]:
		var vp := _vp()
		await build.call(vp, on)
		imgs.append(await _grab(vp))
		imgs[-1].save_png("user://probe_%s_%s.png" % [name, "on" if on else "off"])
		vp.queue_free()
	var d := _diff(imgs[0], imgs[1])
	var verdict := "works" if d.y > 0.3 else "NO EFFECT"
	results.append([name, d, verdict, note])
	print("PROBE %-22s diff=%6.2f changed=%5.1f%% -> %s %s" % [name, d.x, d.y, verdict, note])

func _floor_scene(vp: Node, mat: Material, light := "dir") -> void:
	_env(vp)
	_cam(vp, Vector3(0, 3, 3), Vector3.ZERO)
	var pm := PlaneMesh.new()
	pm.size = Vector2(4, 4)
	_mesh(vp, pm, mat)
	if light == "dir":
		var d := DirectionalLight3D.new()
		d.rotation_degrees = Vector3(-15, 60, 0)          # grazing
		vp.add_child(d)

func _run() -> void:
	print("renderer: ", ProjectSettings.get_setting("rendering/renderer/rendering_method"), " / ", RenderingServer.get_video_adapter_name(), " / ", RenderingServer.get_video_adapter_api_version())
	# normal map
	await _probe("normal_map", func(vp, on):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.6, 0.6, 0.6)
		if on:
			m.normal_enabled = true
			m.normal_texture = _noise_tex(true)
		_floor_scene(vp, m))
	# roughness value (specular highlight)
	await _probe("roughness", func(vp, on):
		_env(vp)
		_cam(vp, Vector3(0, 0, 3), Vector3.ZERO)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.3, 0.3, 0.3)
		m.roughness = 0.25 if on else 0.9
		var sm := SphereMesh.new()
		_mesh(vp, sm, m)
		var o := OmniLight3D.new()
		o.light_energy = 4.0
		o.position = Vector3(1, 1.5, 2)
		vp.add_child(o))
	# roughness texture (per pixel)
	await _probe("roughness_texture", func(vp, on):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.3, 0.3, 0.3)
		m.metallic = 0.6
		m.roughness = 1.0
		if on:
			m.roughness_texture = _noise_tex(false, 0.03)
		_floor_scene(vp, m, "none")
		var o := OmniLight3D.new()
		o.position = Vector3(0, 0.6, -0.8)
		o.omni_range = 6
		o.light_energy = 3
		vp.add_child(o))
	# metallic
	await _probe("metallic", func(vp, on):
		_env(vp)
		_cam(vp, Vector3(0, 0, 3), Vector3.ZERO)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.8, 0.5, 0.3)
		m.metallic = 1.0 if on else 0.0
		m.roughness = 0.35
		_mesh(vp, SphereMesh.new(), m)
		var o := OmniLight3D.new()
		o.position = Vector3(1, 1.5, 2)
		vp.add_child(o))
	# ORM material (ao + rough + metal in one texture) — AO affects only ambient light
	await _probe("orm_material_ao", func(vp, on):
		var m := ORMMaterial3D.new()
		m.albedo_color = Color(0.7, 0.7, 0.7)
		if on:
			var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
			img.fill(Color(0.0, 0.8, 0.0))               # ao 0 everywhere
			m.orm_texture = ImageTexture.create_from_image(img)
		_floor_scene(vp, m, "none"))
	await _probe("ao_texture_std", func(vp, on):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.7, 0.7, 0.7)
		if on:
			m.ao_enabled = true
			m.ao_texture = _noise_tex(false, 0.05)
			m.ao_light_affect = 0.0
		_floor_scene(vp, m, "none"), "(ambient only)")
	await _probe("ao_light_affect", func(vp, on):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.7, 0.7, 0.7)
		m.ao_enabled = true
		m.ao_texture = _noise_tex(false, 0.05)
		m.ao_light_affect = 1.0 if on else 0.0
		_floor_scene(vp, m, "dir"), "(AO on direct light)")
	# triplanar
	await _probe("triplanar", func(vp, on):
		_env(vp)
		_cam(vp, Vector3(2, 2, 3), Vector3.ZERO)
		var m := StandardMaterial3D.new()
		m.albedo_texture = _noise_tex(false, 0.1)
		m.uv1_triplanar = on
		m.uv1_world_triplanar = on
		var bm := BoxMesh.new()
		bm.size = Vector3(1.5, 1.5, 1.5)
		_mesh(vp, bm, m)
		var d := DirectionalLight3D.new()
		d.rotation_degrees = Vector3(-40, 30, 0)
		vp.add_child(d))
	# parallax / height map
	await _probe("heightmap_parallax", func(vp, on):
		var m := StandardMaterial3D.new()
		m.albedo_texture = _noise_tex(false, 0.1)
		if on:
			m.heightmap_enabled = true
			m.heightmap_texture = _noise_tex(false, 0.05)
			m.heightmap_scale = 16.0
		_floor_scene(vp, m))
	# decals
	await _probe("decal", func(vp, on):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.6, 0.6, 0.6)
		_floor_scene(vp, m)
		if on:
			var dc := Decal.new()
			var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
			img.fill(Color(1, 0, 0, 1))
			dc.texture_albedo = ImageTexture.create_from_image(img)
			dc.size = Vector3(2, 1, 2)
			vp.add_child(dc))
	# glow
	await _probe("glow", func(vp, on):
		_env(vp, func(e):
			e.glow_enabled = on
			e.glow_intensity = 1.5
			e.glow_hdr_threshold = 0.8)
		_cam(vp, Vector3(0, 0, 4), Vector3.ZERO)
		var m := StandardMaterial3D.new()
		m.emission_enabled = true
		m.emission = Color(1, 0.6, 0.2)
		m.emission_energy_multiplier = 6.0
		var sm := SphereMesh.new()
		sm.radius = 0.3
		sm.height = 0.6
		_mesh(vp, sm, m))
	# depth fog
	await _probe("fog_depth", func(vp, on):
		_env(vp, func(e):
			e.fog_enabled = on
			e.fog_density = 0.15
			e.fog_light_color = Color(0.3, 0.35, 0.5))
		_cam(vp, Vector3(0, 1, 5), Vector3(0, 0, -5))
		var pm := PlaneMesh.new()
		pm.size = Vector2(20, 40)
		_mesh(vp, pm, StandardMaterial3D.new())
		var d := DirectionalLight3D.new()
		d.rotation_degrees = Vector3(-50, 0, 0)
		vp.add_child(d))
	# height fog (env.fog_height_density) — compare density 0 vs strong with the same depth fog
	await _probe("fog_height", func(vp, on):
		_env(vp, func(e):
			e.fog_enabled = true
			e.fog_density = 0.001
			e.fog_height = 0.5
			e.fog_height_density = 4.0 if on else 0.0
			e.fog_light_color = Color(0.3, 0.35, 0.5))
		_cam(vp, Vector3(0, 3, 5), Vector3(0, 0, 0))
		var pm := PlaneMesh.new()
		pm.size = Vector2(20, 40)
		_mesh(vp, pm, StandardMaterial3D.new())
		var bm := BoxMesh.new()
		bm.size = Vector3(1, 3, 1)
		_mesh(vp, bm, StandardMaterial3D.new(), Vector3(0, 1.5, 0))
		var d := DirectionalLight3D.new()
		d.rotation_degrees = Vector3(-50, 0, 0)
		vp.add_child(d))
	# SSAO
	await _probe("ssao", func(vp, on):
		_env(vp, func(e):
			e.ambient_light_energy = 1.5
			e.ssao_enabled = on
			e.ssao_intensity = 6.0)
		_cam(vp, Vector3(1.5, 2, 2.5), Vector3.ZERO)
		var pm := PlaneMesh.new()
		pm.size = Vector2(6, 6)
		_mesh(vp, pm, StandardMaterial3D.new())
		_mesh(vp, BoxMesh.new(), StandardMaterial3D.new(), Vector3(0, 0.5, 0)))
	# SSR
	await _probe("ssr", func(vp, on):
		_env(vp, func(e): e.ssr_enabled = on)
		_cam(vp, Vector3(0, 1.0, 3), Vector3(0, 0.3, 0))
		var pm := PlaneMesh.new()
		pm.size = Vector2(6, 6)
		var fm := StandardMaterial3D.new()
		fm.metallic = 1.0
		fm.roughness = 0.0
		_mesh(vp, pm, fm)
		var em := StandardMaterial3D.new()
		em.emission_enabled = true
		em.emission = Color(1, 0.2, 0.2)
		_mesh(vp, BoxMesh.new(), em, Vector3(0, 0.6, 0)))
	# volumetric fog
	await _probe("volumetric_fog", func(vp, on):
		_env(vp, func(e):
			e.volumetric_fog_enabled = on
			e.volumetric_fog_density = 0.3)
		_cam(vp, Vector3(0, 1, 4), Vector3.ZERO)
		var pm := PlaneMesh.new()
		pm.size = Vector2(6, 6)
		_mesh(vp, pm, StandardMaterial3D.new())
		var o := SpotLight3D.new()
		o.position = Vector3(0, 3, 0)
		o.rotation_degrees = Vector3(-90, 0, 0)
		o.light_energy = 5
		vp.add_child(o))
	# omni shadows
	for kind in ["omni", "spot", "dir"]:
		await _probe("shadow_" + kind, func(vp, on):
			_env(vp)
			_cam(vp, Vector3(0, 4, 3), Vector3.ZERO)
			var pm := PlaneMesh.new()
			pm.size = Vector2(6, 6)
			_mesh(vp, pm, StandardMaterial3D.new())
			_mesh(vp, BoxMesh.new(), StandardMaterial3D.new(), Vector3(0, 0.8, 0))
			var l: Light3D
			if kind == "omni":
				l = OmniLight3D.new()
				l.position = Vector3(0.4, 2.6, -0.3)
				(l as OmniLight3D).omni_range = 8
			elif kind == "spot":
				l = SpotLight3D.new()
				l.position = Vector3(0.4, 2.6, -0.3)
				l.rotation_degrees = Vector3(-80, 0, 0)
				(l as SpotLight3D).spot_range = 8
				(l as SpotLight3D).spot_angle = 60
			else:
				l = DirectionalLight3D.new()
				l.rotation_degrees = Vector3(-50, 20, 0)
			l.light_energy = 2.0 if kind != "dir" else 0.5
			l.shadow_enabled = on
			vp.add_child(l))
	# light projector texture (shaped spill) on a spot light
	await _probe("spot_projector", func(vp, on):
		_env(vp)
		_cam(vp, Vector3(0, 4, 3), Vector3.ZERO)
		var pm := PlaneMesh.new()
		pm.size = Vector2(6, 6)
		_mesh(vp, pm, StandardMaterial3D.new())
		var l := SpotLight3D.new()
		l.position = Vector3(0, 2.6, 0)
		l.rotation_degrees = Vector3(-90, 0, 0)
		l.spot_range = 8
		l.spot_angle = 50
		l.light_energy = 3
		if on:
			l.light_projector = _noise_tex(false, 0.05)
		vp.add_child(l))
	# reflection probe
	await _probe("reflection_probe", func(vp, on):
		_env(vp, func(e): e.ambient_light_energy = 0.1)
		_cam(vp, Vector3(0, 0, 2.5), Vector3.ZERO)
		var m := StandardMaterial3D.new()
		m.metallic = 1.0
		m.roughness = 0.05
		_mesh(vp, SphereMesh.new(), m)
		var em := StandardMaterial3D.new()
		em.emission_enabled = true
		em.emission = Color(0.2, 1, 0.3)
		em.emission_energy_multiplier = 2.0
		var bm := BoxMesh.new()
		bm.size = Vector3(6, 6, 0.2)
		_mesh(vp, bm, em, Vector3(0, 0, 3.5))
		if on:
			var rp := ReflectionProbe.new()
			rp.size = Vector3(12, 12, 12)
			rp.update_mode = ReflectionProbe.UPDATE_ALWAYS
			vp.add_child(rp))
	# sky reflections (environment radiance) as the cheap substitute for probes
	await _probe("sky_reflection", func(vp, on):
		_env(vp, func(e):
			if on:
				e.background_mode = Environment.BG_SKY
				var sky := Sky.new()
				var psm := ProceduralSkyMaterial.new()
				psm.sky_top_color = Color(1.0, 0.5, 0.1)
				psm.ground_bottom_color = Color(0.1, 0.4, 1.0)
				sky.sky_material = psm
				e.sky = sky
				e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY)
		_cam(vp, Vector3(0, 0, 2.5), Vector3.ZERO)
		var m := StandardMaterial3D.new()
		m.metallic = 1.0
		m.roughness = 0.1
		_mesh(vp, SphereMesh.new(), m))
	# vertex colours as albedo (baked AO in vertex colour)
	await _probe("vertex_color", func(vp, on):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [Vector3(-2, 0, -2), Vector3(2, 0, -2), Vector3(0, 0, 2)]:
			st.set_color(Color(0.1, 0.1, 0.1) if v.z > 0 else Color.WHITE)
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = on
		_floor_scene(vp, m)
		vp.get_child(vp.get_child_count() - 2).mesh = st.commit())
	# custom spatial shader (height fog, light cone)
	await _probe("custom_shader", func(vp, on):
		var sm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nuniform bool on;\nvoid fragment(){ ALBEDO = on ? vec3(1.0,0.2,0.2) : vec3(0.5); }"
		sm.shader = sh
		sm.set_shader_parameter("on", on)
		_floor_scene(vp, sm))
	# LightmapGI: baking is an editor-only operation; check the class can at least be instanced
	var lm := LightmapGI.new()
	print("PROBE lightmap_gi class=%s (bake needs the editor; not measurable headless)" % (lm != null))
	lm.free()
	print("PROBE max_lights_per_object=", ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object"),
		" max_renderable_lights=", ProjectSettings.get_setting("rendering/limits/opengl/max_renderable_lights"))
	quit(0)
