extends SceneTree
## Renders scanned Poly Haven boulders (CC0) from the rover's camera into assets/surface/scan/rocks.png: 8 rocks in a
## 4 x 2 sheet, transparent, lit by the surface's sun. The middle of a rock's foot is at (0.5, 0.62) of its cell and
## CELL_M rock-widths fit across it. Needs a display:
##   xvfb-run -a godot --path . --script tools/surface/render_rocks.gd -- --from=FOLDER   (FOLDER/<name>/<name>.gltf)
const NAMES := ["namaqualand_boulder_02", "namaqualand_boulder_03", "namaqualand_boulder_04", "namaqualand_boulder_05", "namaqualand_boulder_06"]
const TURNS := [[2, 20], [1, 0], [0, 40], [4, 80], [2, 200], [1, 130], [3, 10], [4, 250]]      # which rock, degrees
const PX := 512
const CELL := 128
const CELL_M := 1.7

func _init() -> void:
	await process_frame
	var from := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			from = a.substr(7)
	var vp := SubViewport.new()
	vp.size = Vector2i(PX, PX)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.72, 0.6)
	env.ambient_light_energy = 0.42
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	world.add_child(sun)
	sun.look_at_from_position(Vector3(-0.70, 0.62, 0.15) * 10.0, Vector3.ZERO)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = CELL_M
	cam.far = 40.0
	world.add_child(cam)
	var c30 := cos(deg_to_rad(30.0))
	var look := Vector3(0, 0.12 * CELL_M / c30, 0)          # puts the foot at 0.62 down the cell
	cam.look_at_from_position(look + Vector3(c30 * 0.7071, 0.5, c30 * 0.7071) * 15.0, look)
	var sheet := Image.create(CELL * 4, CELL * 2, false, Image.FORMAT_RGBA8)
	for k in TURNS.size():
		var nm: String = NAMES[TURNS[k][0]]
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file("%s/%s/%s.gltf" % [from, nm, nm], st) != OK:
			print("cannot read ", nm); quit(1); return
		var rock: Node3D = doc.generate_scene(st)
		var turn := Node3D.new()
		world.add_child(turn)
		turn.add_child(rock)
		var box := AABB()
		var first := true
		for mi in rock.find_children("*", "MeshInstance3D", true, false) + ([rock] if rock is MeshInstance3D else []):
			var b2: AABB = turn.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			box = b2 if first else box.merge(b2)
			first = false
		var s := 1.0 / maxf(box.size.x, box.size.z)
		rock.position -= Vector3(box.get_center().x, box.position.y + box.size.y * 0.12, box.get_center().z)      # sunk a little into the sand
		turn.scale = Vector3.ONE * s
		turn.rotation.y = deg_to_rad(float(TURNS[k][1]))
		for f in 6:
			await process_frame
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		im.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(im, Rect2i(0, 0, CELL, CELL), Vector2i((k % 4) * CELL, (k / 4) * CELL))
		turn.free()
	sheet.save_png(ProjectSettings.globalize_path("res://assets/surface/scan/rocks.png"))
	print("ROCKS done")
	quit()
