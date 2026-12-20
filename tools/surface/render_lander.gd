extends SceneTree
## Renders the hangar lander pod (HangarModels.build_lander) from the rover surface's
## camera angle into assets/surface/lander_pod.png (transparent), for RoverSurface.
## The surface projection puts ground +x+y nearest the viewer, seen from about 30° up.
## Run (needs a display): xvfb-run -a godot --path . --script tools/surface/render_lander.gd
## Prints the pixel where the pod's centre meets the ground (the sprite's anchor).
## --side renders the side view for the descent and launch scenes (lander_pod_side.png).

const OUT := "res://assets/surface/lander_pod.png"
const PX := 768

func _init() -> void:
	await process_frame
	var vp := SubViewport.new()
	vp.size = Vector2i(PX, PX)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.62, 0.66)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	# the surface's light comes from -x, -y game ground (Godot x, z) and high up
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	world.add_child(sun)
	sun.look_at_from_position(Vector3(-0.6, 0.76, -0.25) * 50.0, Vector3.ZERO)
	var M = load("res://src/render/HangarModels.gd").new()
	var gs = root.get_node("GameState")
	var holder: Node3D = M.build_lander(world, gs.ship.modules.duplicate(), gs.ship.module_table)
	for arg in OS.get_cmdline_user_args():      # --yaw=90 turns the pod (degrees)
		if arg.begins_with("--yaw="):
			holder.rotation.y = deg_to_rad(float(arg.substr(6)))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 19.0
	world.add_child(cam)
	var side := "--side" in OS.get_cmdline_user_args()
	var el := deg_to_rad(6.0 if side else 30.0)
	var az := deg_to_rad(0.0 if side else 45.0)      # side: square on to a face, a leg each side
	var look := Vector3(0, 4.5, 0)
	cam.look_at_from_position(look + Vector3(cos(el) * sin(az), sin(el), cos(el) * cos(az)) * 60.0, look)
	for k in 8:
		await process_frame
	var img := vp.get_texture().get_image()
	var anchor := cam.unproject_position(Vector3.ZERO) * float(PX) / float(vp.size.x)
	var used := img.get_used_rect()
	img = img.get_region(used)
	img.save_png(ProjectSettings.globalize_path(OUT.replace(".png", "_side.png") if side else OUT))
	print("LANDER_POD size ", img.get_size(), " anchor ", (anchor - Vector2(used.position)) / Vector2(img.get_size()),
		" width_m ", float(used.size.x) / PX * cam.size)
	quit()
