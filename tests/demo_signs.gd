extends Control
## The Forebear notebook part-way through, for a picture:
##   godot --path . res://tests/demo_signs.tscn -- --page=signs|tablets
func _ready() -> void:
	theme = load("res://src/scenes/ui_kit.gd").make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var S = load("res://src/sim/SignBook.gd")
	var b: Dictionary = S.fresh()
	for k in 5:
		S.find_wall(b, k)
	S.see(b, ["d1,3,0", "d2,2,1"])
	for k in 6:
		b["tablets"][k] = "part"
	b["known"] = [S.SUN, S.WORLD, S.ONE, S.TWO, S.GOLD, S.BLUE, S.RED, S.RING]
	for g in b["known"]:
		b["guess"][g] = g
	b["guess"][S.SHIP] = S.SHIP
	b["guess"][S.DARK] = S.HOME
	b["known"].append(S.FEEDS)
	b["guess"][S.FEEDS] = S.FEEDS
	S.newly_read(b)
	GameState.story.signs = b
	var page := "tablets" if "--page=tablets" in OS.get_cmdline_user_args() else "signs"
	var n = load("res://src/scenes/SignNotebook.gd").new()
	n.setup(page, "", 4 if page == "tablets" else -1)
	n.sel = S.DARK
	add_child(n)
