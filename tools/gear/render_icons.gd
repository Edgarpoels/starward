extends Node3D
## Renders every weapon and armour look (family × 4) from GearModel into assets/gear/<family>_<1-4>.png.
##   xvfb-run godot --path . --rendering-driver opengl3 res://tools/gear/render_icons.tscn
## The owner's Gemini pictures (set D) take the same file names when they arrive.
const GearModel = preload("res://src/render/GearModel.gd")
const Gear = preload("res://src/sim/Gear.gd")
func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 200)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_CLEAR_COLOR
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE
	we.environment.ambient_light_energy = 0.7
	vp.add_child(we)
	for r in [Vector3(-0.8, -0.5, 0), Vector3(-0.3, 2.4, 0)]:
		var l := DirectionalLight3D.new()
		l.rotation = r
		l.light_energy = 0.9
		vp.add_child(l)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var body := {"key": "icon", "head": AABB(Vector3(-0.09, 1.52, -0.1), Vector3(0.18, 0.26, 0.2)), "chest": AABB(Vector3(-0.17, 0.98, -0.11), Vector3(0.34, 0.5, 0.22)),
		"shoulder_l": Vector3(0.19, 1.42, 0), "shoulder_r": Vector3(-0.19, 1.42, 0)}
	for sd in [["l", 0.1], ["r", -0.1]]:
		body["shin_" + sd[0]] = AABB(Vector3(float(sd[1]) - 0.055, 0.1, -0.06), Vector3(0.11, 0.38, 0.12))
		body["thigh_" + sd[0]] = AABB(Vector3(float(sd[1]) - 0.08, 0.48, -0.08), Vector3(0.16, 0.4, 0.16))
	var n := 0
	var jobs := []
	for f in GearModel.HOLD:
		if f != "foam":
			jobs.append(f)
	for f in jobs + ["foam", "head", "armour", "legs"]:
		for look in 4:
			if f == "foam" and look > 0:
				continue
			var id: String = "foam_gun" if f == "foam" else Gear.tier_id(f, look * 2 + 2)
			if f == "blade" and look == 0:
				id = "blade_t2"
			var root := Node3D.new()
			vp.add_child(root)
			var meshes := []
			if f in ["head", "armour", "legs"]:
				meshes = GearModel.armour(f, id, body).values()
			else:
				meshes = [GearModel.weapon(id)]
			var box := AABB()
			for k in meshes.size():
				var mi := MeshInstance3D.new()
				mi.mesh = meshes[k]
				root.add_child(mi)
				box = meshes[k].get_aabb() if k == 0 else box.merge(meshes[k].get_aabb())
			var c := box.get_center()
			var from := Vector3(-3, 0.5, 0.35)                      # weapons: from the side, pointing right
			var wide := box.size.z
			if f in ["head", "armour", "legs", "shield"]:
				from = Vector3(-0.9, 0.35, 3)
				wide = box.size.x
			elif f == "gauntlet":
				from = Vector3(-2, 1.6, 1.4)
			elif f == "thrown":
				from = Vector3(-1.6, 3, 0.6)
			cam.size = maxf(box.size.y * 1.12, wide * 200.0 / 320.0) * 1.12
			if f == "thrown":
				cam.size = 0.42
			cam.look_at_from_position(c + from, c)
			for i in 3:
				await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.resize(160, 100, Image.INTERPOLATE_LANCZOS)
			img.save_png("res://assets/gear/%s_%d.png" % [f, look + 1])
			root.free()
			n += 1
	print("icons ", n)
	get_tree().quit()
