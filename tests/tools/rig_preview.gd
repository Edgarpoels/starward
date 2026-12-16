extends SceneTree
## Renders cut-out rigs walking: godot --path . --resolution 1800x700 --write-movie out/f.png
##   --fixed-fps 30 --quit-after 40 --script tests/tools/rig_preview.gd -- --keys=a,b,c
## Top row: standing. Bottom row: walking (left-facing), each at its own stride.
class V extends Node2D:
	var rigs := []
	var names := []
	var d := 0.0
	func _process(delta: float) -> void:
		d += 40.0 * delta
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 640, 360), Color(0.2, 0.24, 0.23))
		var f := ThemeDB.fallback_font
		for i in rigs.size():
			if rigs[i] == null:
				continue
			var x := 38.0 + (i % 9) * 70.0
			var y := 172.0 + (i / 9) * 180.0
			rigs[i].draw(self, Vector2(x, y), -1.0, 0.25 if "--ampramp" in OS.get_cmdline_user_args() else fposmod(d / rigs[i].cycle + i * 0.13, 1.0), (i % 9) / 8.0 if "--ampramp" in OS.get_cmdline_user_args() else 1.0)
			draw_string(f, Vector2(x - 35, y - 160), names[i], HORIZONTAL_ALIGNMENT_CENTER, 70, 6)

func _initialize() -> void:
	var keys := ["human_aurel_m"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--keys="):
			keys = Array(a.substr(7).split(","))
		if a.begins_with("--rest="):
			CutoutRig.ARM_REST = float(a.substr(7))
		if a.begins_with("--elbow="):
			CutoutRig.ELBOW = float(a.substr(8))
	var v := V.new()
	for k in keys:
		v.rigs.append(CutoutRig.load_for(k, 150.0))
		v.names.append(k)
	root.add_child(v)
