extends Control
## A find that matters, shown as a painting with a few lines under it. Everything behind it waits until you go on.

const UI = preload("res://src/scenes/ui_kit.gd")
var picture: Texture2D
var title := ""
var text := ""
var behind: Node

static func open(over: Node, pic: String, head: String, words: String) -> void:
	var c = load("res://src/scenes/FoundCard.gd").new()
	c.picture = load(pic) if ResourceLoader.exists(pic) else null
	c.title = head
	c.text = words
	c.behind = over
	over.get_parent().add_child(c)

func _init() -> void:
	add_to_group("pad_menu")
	add_to_group("whole_screen")          # (TouchPad.gd: no stick over it)

func touch_controls() -> Dictionary:
	return {}

func _ready() -> void:
	position = (behind as Control).position
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	behind.process_mode = Node.PROCESS_MODE_DISABLED
	behind.tree_exiting.connect(queue_free)
	var b := UI.button("GO ON", _shut, 90)
	b.position = Vector2(540, 298)
	add_child(b)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_E, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		_shut()

func _shut() -> void:
	if is_instance_valid(behind):
		behind.process_mode = Node.PROCESS_MODE_INHERIT
		behind.tree_exiting.disconnect(queue_free)
	queue_free()

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0d1512"))
	if picture:
		draw_texture_rect(picture, Rect2(0, -26, 640, 360), false)
	draw_rect(Rect2(0, 262, 640, 72), Color(0.02, 0.04, 0.04, 0.86))
	draw_line(Vector2(0, 262), Vector2(640, 262), Color("#7a5f24"), 1.0)
	draw_string(font, Vector2(14, 279), title, HORIZONTAL_ALIGNMENT_LEFT, 510, 13, UI.GOLD)
	draw_multiline_string(font, Vector2(14, 294), text, HORIZONTAL_ALIGNMENT_LEFT, 512, 9, 4, UI.CREAM)
