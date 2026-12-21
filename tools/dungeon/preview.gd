extends SceneTree
## godot --headless --path . --script tools/dungeon/preview.gd  → docs/space-dungeons.png
const SD = preload("res://src/sim/SpaceDungeon.gd")
const COL := {0: Color(0.05, 0.05, 0.08), 1: Color(0.42, 0.45, 0.5), 2: Color(0.85, 0.62, 0.2), 3: Color(0.0, 0.0, 0.0)}
const ROLE := {"airlock": Color(0.3, 0.9, 0.4), "lift": Color(0.3, 0.6, 1.0), "cache": Color(1.0, 0.85, 0.2), "captain": Color(0.95, 0.25, 0.2), "pod": Color(0.9, 0.4, 0.9)}
func _init() -> void:
	var S := 3
	var floors := []
	var w := 0
	var h := 0
	for t in SD.THEMES:
		var f := SD.build(t, 9, "west", 3, 17)
		floors.append(f)
		w += f["width"] * S + 12
		h = maxi(h, f["height"] * S)
	var img := Image.create(w, h + 8, false, Image.FORMAT_RGB8)
	img.fill(Color(0.02, 0.02, 0.03))
	var ox := 6
	for f in floors:
		for y in f["height"]:
			for x in f["width"]:
				var c: Color = COL[int(f["cells"][x + y * f["width"]])]
				img.fill_rect(Rect2i(ox + x * S, 4 + y * S, S, S), c)
		for r in f["rooms"]:
			if ROLE.has(r["role"]):
				img.fill_rect(Rect2i(ox + int(r["x"]) * S - 2, 4 + int(r["z"]) * S - 2, S + 4, S + 4), ROLE[r["role"]])
		ox += f["width"] * S + 12
	img.save_png("res://docs/space-dungeons.png")
	print("saved ", img.get_size())
	quit()
