extends SceneTree
## Phones and tablets let one shader read 16 pictures and draw nothing at all past that, and the engine keeps places 9 to 15 for its own
## (normal map, shine, shadows, the screen). So ours may have 8 at most: a ninth lands on the engine's and comes out wrong, only on
## phones. This machine allows 32 and would never show it.
##   godot --headless --path . --script tests/test_shader_limits.gd
const MOST := 8

func _init() -> void:
	var fails := 0
	var n := 0
	var todo := ["res://src"]
	while not todo.is_empty():
		var dir: String = todo.pop_back()
		for d in DirAccess.get_directories_at(dir):
			todo.append(dir + "/" + d)
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gdshader"):
				continue
			var sh: Shader = load(dir + "/" + f)
			var used := 0
			for u in sh.get_shader_uniform_list():
				if int(u["type"]) == TYPE_OBJECT:
					used += 1
			n += 1
			var ok: bool = used <= MOST
			fails += int(not ok)
			print("%s  %s reads %d pictures of its own (%d at most)" % ["ok  " if ok else "FAIL", f, used, MOST])
	if n < 5:
		fails += 1
		print("FAIL  only %d shaders found" % n)
	print("RESULT passes=%d fails=%d" % [n - fails, fails])
	quit(1 if fails else 0)
