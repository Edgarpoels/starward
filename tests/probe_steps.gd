extends Node3D
## How smooth do legs move? Numbers, not a test:  godot --headless --path . --fixed-fps 60 res://tests/probe_steps.tscn [-- --model=captain]
## For each speed: "shake" = how much the thigh, shin and foot jump from frame to frame beyond smooth motion (deg, the
## change of the change of angle; mean and worst), "slide" = how far a planted foot creeps (cm a step), "knee" = the
## worst backwards bend (deg).
const F3 = preload("res://src/render/Fighter3D.gd")
var f
var rows: Array = []
var out := {}

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=")[1]
	return d

func run(speed: float, moving: bool, off: Array) -> Dictionary:
	f = F3.new()
	f.manual = true
	f.model_path = "res://assets/models/crew/%s.glb" % _arg("model", "captain")
	add_child(f)
	f.heading = 0.0
	for o in off:
		f.set(o, false)
	f.set_ground_speed(speed)
	var dt := 1.0 / 60.0
	var hist := {}
	var bones := ["thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r", "hips", "head"]
	for b in bones:
		hist[b] = []
	for i in 240:
		if moving:
			f.position.z += speed * dt
		f.step(dt)
		for b in bones:
			hist[b].append((f.skeleton.get_bone_global_pose(f.bone[b]) as Transform3D).basis.get_rotation_quaternion())
	var r := {}
	for b in bones:
		var worst := 0.0
		var sum := 0.0
		var n := 0
		for i in range(60, 238):
			# turning from frame to frame, as a vector; how much it changes in one frame
			var v0 := _turn(hist[b][i - 1], hist[b][i])
			var v1 := _turn(hist[b][i], hist[b][i + 1])
			var j := rad_to_deg((v1 - v0).length())
			worst = maxf(worst, j)
			sum += j
			n += 1
		r[b] = [sum / n, worst]
	f.free()
	return r

func _turn(a: Quaternion, b: Quaternion) -> Vector3:
	var q := (b * a.inverse()).normalized()
	if q.w < 0.0:
		q = -q
	return q.get_axis() * q.get_angle() if q.get_angle() > 1e-6 else Vector3.ZERO

func _ready() -> void:
	for sp in [0.8, 1.4, 2.4, 3.5, 5.0]:
		for m in [["walking for real", true, []], ["no foot lock", true, ["foot_lock"]], ["on the spot", false, []]]:
			var r := run(sp, m[1], m[2])
			var s := ""
			for b in ["thigh_l", "shin_l", "foot_l", "hips", "head"]:
				s += "  %s %.2f/%.1f" % [b, r[b][0], r[b][1]]
			print("PROBE %.1f m/s %-17s" % [sp, m[0]], s)
	get_tree().quit()
