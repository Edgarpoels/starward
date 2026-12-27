extends Control
## History scenes: painted slides with typed captions, shown over the game
## when an artefact is found (and replayable from the comms ARCHIVE).
## Click, Space or Enter: finish the caption, then next slide; Esc closes.

const UI = preload("res://src/scenes/ui_kit.gd")
const Data = preload("res://src/sim/Data.gd")

var slides: Array = []
var idx := 0
var shown := 0.0
var t := 0.0
var title := ""
var tex: Texture2D

func _ready() -> void:
	add_to_group("pad_menu")                    # A: the next picture, B: close
	position = Vector2(0, 16)
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS     # runs while the game underneath is paused
	visible = false

func play(id: String) -> void:
	var h: Dictionary = Data.load_json("res://src/data/life.json").get("history", {}).get(id, {})
	if h.is_empty():
		return
	title = h["title"]
	slides = h["slides"]
	idx = 0
	_load()
	visible = true
	get_tree().paused = true                    # creatures, quakes and clocks wait while you watch

func close() -> void:
	visible = false
	get_tree().paused = false

func _load() -> void:
	shown = 0.0
	t = 0.0
	var p := "res://art/gemini/history/%s.jpg" % slides[idx][0]
	tex = load(p) if ResourceLoader.exists(p) else load("res://art/gemini/intro/intro1.jpg")

func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	shown += delta * 50.0
	# recordings (--hist=...): turn the page by itself once the caption has been up a few seconds
	var auto := " ".join(OS.get_cmdline_user_args())
	if (auto.contains("--hist=") or auto.contains("--ruindemo")) and shown >= String(slides[idx][1]).length() + 150.0:
		_next()
	queue_redraw()

func _next() -> void:
	var cap: String = slides[idx][1]
	if shown < cap.length():
		shown = cap.length()
		return
	idx += 1
	if idx >= slides.size():
		close()
		return
	_load()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_next()
		accept_event()

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode in [KEY_SPACE, KEY_ENTER]:
		_next()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	if tex:
		var z := 1.0 + t * 0.012
		var w := 640.0 * z
		var h := w * tex.get_height() / tex.get_width()
		draw_texture_rect(tex, Rect2(Vector2(320 - w * 0.5, 150 - h * 0.5), Vector2(w, h)), false)
	draw_rect(Rect2(0, 262, 640, 72), Color(0, 0, 0, 0.72))
	var font := get_theme_default_font()
	draw_string(font, Vector2(16, 278), "HISTORY · " + title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.GOLD)
	var cap: String = slides[idx][1] if idx < slides.size() else ""
	draw_multiline_string(font, Vector2(16, 294), cap.substr(0, int(shown)), HORIZONTAL_ALIGNMENT_LEFT, 608, 10, -1, UI.CREAM)
	draw_string(font, Vector2(500, 328), UI.words("click / Space: next   Esc: close"), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
