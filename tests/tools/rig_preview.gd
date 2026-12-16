extends SceneTree
## Renders the cut-out rig walking: godot --path . --resolution 900x360 --write-movie out/f.png
##   --fixed-fps 30 --quit-after 60 --script tests/tools/rig_preview.gd -- --key=human_aurel_m
class V extends Node2D:
	var rig: CutoutRig
	var d := 0.0
	func _process(delta: float) -> void:
		d += 70.0 * delta
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 900, 360), Color(0.13, 0.16, 0.15))
		draw_line(Vector2(0, 330), Vector2(900, 330), Color(0.5, 0.5, 0.45), 2.0)
		rig.draw(self, Vector2(150, 330), -1.0, -1.0)
		rig.draw(self, Vector2(450, 330), -1.0, fposmod(d / rig.cycle, 1.0))
		rig.draw(self, Vector2(750, 330), 1.0, fposmod(d / rig.cycle + 0.3, 1.0))

func _initialize() -> void:
	var key := "human_aurel_m"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="):
			key = a.substr(6)
		if a.begins_with("--rest="):
			CutoutRig.ARM_REST = float(a.substr(7))
		if a.begins_with("--elbow="):
			CutoutRig.ELBOW = float(a.substr(8))
	var v := V.new()
	v.rig = CutoutRig.load_for(key, 280.0)
	print("rig ", v.rig != null, " cycle ", v.rig.cycle if v.rig else 0.0)
	root.add_child(v)
