extends SceneTree
## Headless check that a crew GLB imports: prints clips, bones, triangles.
##   godot --headless --path . --script res://tools/blender/crew3d/godot_check.gd -- res://assets/models/crew/captain.glb

func _path() -> String:
	var a := OS.get_cmdline_user_args()
	return a[0] if a.size() > 0 else "res://assets/models/crew/captain.glb"

func _initialize():
	var ps: PackedScene = load(_path())
	if ps == null:
		print("LOAD FAILED"); quit(1); return
	var root = ps.instantiate()
	var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false)
	var sk: Skeleton3D = root.find_child("*", true, false) as Skeleton3D
	for n in root.find_children("*", "Skeleton3D", true, false): sk = n
	var mi_tris := 0
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = m.mesh
		for s in mesh.get_surface_count():
			var arr = mesh.surface_get_arrays(s)
			mi_tris += arr[Mesh.ARRAY_INDEX].size() / 3
	print("animations: ", ap.get_animation_list().size(), " ", ap.get_animation_list())
	print("bones: ", sk.get_bone_count(), " first: ", sk.get_bone_name(0), " ", sk.get_bone_name(1))
	print("triangles: ", mi_tris)
	# Godot drops a "_Loop" suffix on import and marks the clip as looping.
	for clip in ["Walk", "Melee_Hook"]:
		if ap.has_animation(clip):
			var a: Animation = ap.get_animation(clip)
			print(clip, " length ", a.length, " tracks ", a.get_track_count(), " loop ", a.loop_mode)
	root.free()
	quit(0)
