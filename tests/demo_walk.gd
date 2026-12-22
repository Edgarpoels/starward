extends Node3D
## Close look at how a figure walks, runs, stops and turns (a demo, not a test: record it with
## --write-movie --quit-after 300). Flags: --model=<crew key>, --speed=<m/s>, --front, --gear=<gun id>, --hand=<id>
const F3 = preload("res://src/render/Fighter3D.gd")
var f
var cam := Camera3D.new()
var t := 0.0
var x := 0.0
func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.substr(k.length() + 3)
	return d
func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.55, 0.6, 0.65)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE
	we.environment.ambient_light_energy = 0.5
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	for k in 40:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.98, 0.02, 4)
		mi.mesh = b
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.7, 0.7, 0.66) if k % 2 else Color(0.5, 0.55, 0.5)
		mi.material_override = m
		mi.position = Vector3(k - 5, -0.01, 0)
		add_child(mi)
	f = F3.new()
	f.manual = true
	f.model_path = "res://assets/models/crew/%s.glb" % _arg("model", "captain")
	add_child(f)
	f.heading = PI * 0.5
	if f.has_method("wear"):
		f.wear({"gun": _arg("gun", ""), "hand": _arg("hand", ""), "armour": _arg("armour", ""), "head": _arg("head", ""), "legs": _arg("legs", "")})
		f.use(_arg("use", "gun" if _arg("gun", "") != "" else ("hand" if _arg("hand", "") != "" else "")))
		f.aiming = "--aim" in OS.get_cmdline_user_args()
	add_child(cam)
	cam.fov = 30
func _process(delta: float) -> void:
	t += delta
	var v := float(_arg("speed", "1.4"))
	f.set_ground_speed(v)
	x += v * delta
	f.position.x = x
	if "--swing" in OS.get_cmdline_user_args() and not f.is_busy():
		f.attack(preload("res://src/sim/StrikeClock.gd").move(_arg("move", "blade"), "core"))
	f.step(delta)
	cam.position = Vector3(x, 1.3, 4.6) if not "--front" in OS.get_cmdline_user_args() else Vector3(x + 4.4, 1.5, 1.4)
	cam.look_at(Vector3(x, 0.95, 0))
