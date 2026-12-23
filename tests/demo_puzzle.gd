extends Control
## One door puzzle on its own, or played by itself for a clip:
##   godot --path . res://tests/demo_puzzle.tscn -- --puzzle=light --plevel=1 --pseed=3 [--phint=2] [--pplay] [--pplace=federation]
const PP = preload("res://src/scenes/PuzzlePanel.gd")
var p: Control
var t := 0.0
var queue: Array = []
var auto := false

func _arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.split("=")[1]
	return d

func _ready() -> void:
	theme = load("res://src/scenes/ui_kit.gd").make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	queue = Array(_arg("puzzle", "light").split(","))
	auto = "--pplay" in OS.get_cmdline_user_args()
	_next()
	for k in int(_arg("phint", "0")):
		p._hint()

func _next() -> void:
	if p:
		p.queue_free()
		p = null
	if queue.is_empty():
		get_tree().quit()
		return
	var kind: String = queue.pop_front()
	p = PP.new()
	p.setup(kind, int(_arg("plevel", "1")), int(_arg("pseed", "3")), _arg("pplace", "federation" if kind in ["grid", "crates"] else "forebear"))
	p.solved.connect(func(_c): _next.call_deferred())
	add_child(p)
	t = 0.0

func _process(delta: float) -> void:
	t += delta
	if auto and p and not p.done and t > (0.32 if p.s["kind"] == "grid" else 0.75) + (0.8 if p.past.is_empty() else 0.0):
		t = 0.0
		var mv = p.DP.next_move(p.s)
		if p.play(mv) and p.s["kind"] == "grid":
			p.show_v[mv] = -1.0
