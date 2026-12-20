extends SceneTree
## Headless check that crew GLBs import: prints clips, bones, meshes, triangles per file.
##   godot --headless --path . --script res://tools/blender/crew3d/godot_check.gd -- res://assets/models/crew/captain.glb
##   godot --headless --path . --script res://tools/blender/crew3d/godot_check.gd -- res://assets/models/crew/
## (a folder: every .glb in it, one line each). Exit code 1 if any fails to load.

func _paths() -> Array:
	var a := OS.get_cmdline_user_args()
	if a.is_empty():
		a = ["res://assets/models/crew/captain.glb"]
	var out := []
	for p in a:
		if p.ends_with("/"):
			for f in DirAccess.get_files_at(p):
				if f.ends_with(".glb"):
					out.append(p + f)
		else:
			out.append(p)
	return out

func _check(path: String, verbose: bool) -> bool:
	var ps: PackedScene = load(path)
	if ps == null:
		print(path, ": LOAD FAILED")
		return false
	var root = ps.instantiate()
	var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false)
	var sk: Skeleton3D = null
	for n in root.find_children("*", "Skeleton3D", true, false): sk = n
	var meshes := 0
	var tris := 0
	for m in root.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
		var mesh: Mesh = m.mesh
		for s in mesh.get_surface_count():
			var arr = mesh.surface_get_arrays(s)
			tris += arr[Mesh.ARRAY_INDEX].size() / 3
	var clips: Array = ap.get_animation_list() if ap else []
	var tail := sk != null and sk.find_bone("Tail.01") >= 0
	print("%-36s bones %d  meshes %d  triangles %d  clips %d%s" % [path.get_file(), sk.get_bone_count() if sk else 0,
		meshes, tris, clips.size(), "  tail" if tail else ""])
	if verbose:
		print("  clips: ", clips)
		# Godot drops a "_Loop" suffix on import and marks the clip as looping.
		for clip in ["Walk", "Melee_Hook"]:
			if ap and ap.has_animation(clip):
				var an: Animation = ap.get_animation(clip)
				print("  ", clip, " length ", an.length, " tracks ", an.get_track_count(), " loop ", an.loop_mode)
	var good := sk != null and meshes > 0
	root.free()                      # (sk is freed with it: test before)
	return good

func _initialize():
	var paths := _paths()
	var ok := true
	for p in paths:
		ok = _check(p, paths.size() == 1) and ok
	print("%d checked, %s" % [paths.size(), "all loaded" if ok else "SOME FAILED"])
	quit(0 if ok else 1)
