extends Node
## Puts chosen Mesh2Motion moves (CC0) on our own skeleton, once, and saves them as assets/models/base/moves.res, which
## Fighter3D loads beside the mannequin's clips. Run it again only to add or drop a move:
##   git clone --depth 1 https://github.com/Mesh2Motion/mesh2motion-app DIR
##   python3 -I tools/anim/unpack_meshopt.py DIR/static/assets PLAIN      (Godot cannot read their packed files)
##   godot --headless --path . res://tools/anim/make_moves.tscn -- --m2m=PLAIN
## Watch every move before adding it (sample_m2m.tscn). Never `salute`: it reads as the wrong kind of salute.

const LOOPS := ["walk", "jog", "sprint", "walk-injured", "idle-hurt", "idle-talking", "idle-listening", "idle-foldarms", "fixing-kneeling"]
const ONCE := ["push", "grenade-throw", "victory-fist-pump", "death-b", "death-c"]
const OUT := "res://assets/models/base/moves.res"

func _ready() -> void:
	var conv = load("res://tests/sample_m2m.gd").new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--m2m="):
			conv.dir = a.substr(6)
	var man: Node3D = (load("res://assets/models/base/mannequin.glb") as PackedScene).instantiate()
	var sk: Skeleton3D = conv.find(man, "Skeleton3D")
	var lib := AnimationLibrary.new()
	for n in LOOPS + ONCE:
		var a: Animation = conv.borrow(n, sk, "S")
		a.loop_mode = Animation.LOOP_LINEAR if n in LOOPS else Animation.LOOP_NONE
		_thin(a)
		lib.add_animation("M2M_" + String(n).replace("-", "_"), a)
		print("MOVE %s %.2f s" % [n, a.length])
	var rests := {}
	for b in sk.get_bone_count():
		rests[sk.get_bone_name(b).to_lower().replace(".", "_")] = sk.get_bone_rest(b).origin
	lib.set_meta("rests", rests)
	print("SAVED ", ResourceSaver.save(lib, OUT, ResourceSaver.FLAG_COMPRESS), " ", FileAccess.get_file_as_bytes(OUT).size() / 1024, " KB")
	conv.free()
	man.free()
	get_tree().quit()

## drop keys that the line between their neighbours already gives (still fingers, mostly)
func _thin(a: Animation) -> void:
	for tr in a.get_track_count():
		if a.track_get_type(tr) != Animation.TYPE_ROTATION_3D:
			continue
		var k := 1
		while k < a.track_get_key_count(tr) - 1:
			var t0 := a.track_get_key_time(tr, k - 1)
			var t2 := a.track_get_key_time(tr, k + 1)
			var q0: Quaternion = a.track_get_key_value(tr, k - 1)
			var q1: Quaternion = a.track_get_key_value(tr, k)
			var q2: Quaternion = a.track_get_key_value(tr, k + 1)
			if t2 - t0 < 0.21 and q0.slerp(q2, (a.track_get_key_time(tr, k) - t0) / (t2 - t0)).angle_to(q1) < 0.003:
				a.track_remove_key(tr, k)
			else:
				k += 1
