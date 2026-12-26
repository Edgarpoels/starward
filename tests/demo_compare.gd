extends Node3D
## Two models side by side through the same moves, to judge a change (a demo, not a test):
##   godot --path . --write-movie OUT.avi --fixed-fps 30 --quit-after 600 res://tests/demo_compare.tscn -- --a=<glb path> --b=<glb path> [--gun=<id>] [--hand=<id>] [--game] [--close]
## a = left, b = right. --game looks down at the boarding camera's angle. A path may be res:// or a file on disk.
const F3 = preload("res://src/render/Fighter3D.gd")
const SC = preload("res://src/sim/StrikeClock.gd")
const SHOW := [["Standing", 0.0, 3.0, ""], ["Walking", 1.4, 4.0, ""], ["Running", 3.5, 3.0, ""], ["A blow", 0.0, 3.0, "blade"], ["Taking a hit", 0.0, 1.6, "flinch"]]
var fs: Array = []
var cam := Camera3D.new()
var lab := Label.new()
var k := -1
var t := 9.0
var z := 0.0
func _arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.substr(n.length() + 3)
	return d
func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.3, 0.33, 0.38)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE
	we.environment.ambient_light_energy = 0.75
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	add_child(sun)
	for i in 80:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(8, 0.02, 0.98)
		mi.mesh = b
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.34, 0.36, 0.4) if i % 2 else Color(0.29, 0.31, 0.35)
		mi.material_override = m
		mi.position = Vector3(0, -0.01, i - 6)
		add_child(mi)
	for i in 2:
		var p := _arg("ab"[i], "")
		if p == "":
			continue
		var f := F3.new()
		f.manual = true
		f.model_path = p
		f.tint = Color(0.72, 0.35, 0.28)                                      # as the game tints a Vaurak
		add_child(f)
		f.weapon_scale = 1.25
		f.wear({"gun": _arg("gun", ""), "hand": _arg("hand", "")})
		f.use("gun" if _arg("gun", "") != "" else ("hand" if _arg("hand", "") != "" else ""))
		f.position.x = -0.85 if i == 0 else 0.85
		fs.append(f)
	add_child(cam)
	cam.fov = 28
	add_child(lab)
	lab.position = Vector2(24, 16)
	lab.add_theme_font_size_override("font_size", 26)
func _process(delta: float) -> void:
	t += delta
	if k < 0 or t > float(SHOW[k][2]):
		k = (k + 1) % SHOW.size()
		t = 0.0
		lab.text = SHOW[k][0]
		var mv: String = SHOW[k][3]
		for f in fs:
			f.act = {}
			if mv == "blade":
				f.attack(SC.move("blade", "core"))
			elif mv != "":
				f.play(mv)
	z += float(SHOW[k][1]) * delta
	for f in fs:
		f.set_ground_speed(float(SHOW[k][1]))
		f.position.z = z
		f.step(delta)
	if "--close" in OS.get_cmdline_user_args():
		cam.fov = 14
	if "--game" in OS.get_cmdline_user_args():
		cam.position = Vector3(3.6, 5.6, z + 3.4)
		cam.look_at(Vector3(0, 0.8, z))
	else:
		var a := 0.55 + 0.5 * sin(k * 1.9)
		cam.position = Vector3(sin(a) * 6.3, 1.7, z + cos(a) * 6.3)
		cam.look_at(Vector3(0, 0.95, z))
