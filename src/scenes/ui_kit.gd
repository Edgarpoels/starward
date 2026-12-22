extends RefCounted
## DNEP house palette, theme and small widget helpers shared by every scene.

const GREEN := Color("#1E4D3B")
const DEEP := Color("#2C3A31")
const MID := Color("#3E7A5E")
const LOGO := Color("#3DA24B")
const GOLD := Color("#E0B23E")
const INK := Color("#1D2B22")
const CREAM := Color("#EFEDE3")
const PAPER := Color("#F6F4EC")
const LINE := Color("#E3DFD0")
const PALE := Color("#D6E4D9")
const MIST := Color("#E7EFE6")
const SPACE := Color("#0b1210")
const DANGER := Color("#d9534f")

static func _box(bg: Color, border: Color, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb

# Painted ship-console parts (Gemini art, cut out in art/gemini/port): nine-sliced at any size.
const NINE = preload("res://src/scenes/nine_style.gd")
const KEY_M := [54, 48, 54, 48]
const SCREEN_M := [72, 62, 72, 62]
const STRIP_M := [46, 44, 46, 44]

static func key(lit: bool, dim: bool = false) -> StyleBox:
	return NINE.make("res://assets/ui/%s.png" % ("key_on" if lit else "key_off"), KEY_M, 0.085, [9, 4, 9, 4],
		Color(1, 1, 1, 0.45) if dim else Color.WHITE)

static func screen() -> StyleBox:
	return NINE.make("res://assets/ui/screen.png", SCREEN_M, 0.12, [14, 12, 14, 12])

static func strip() -> StyleBox:
	return NINE.make("res://assets/ui/strip.png", STRIP_M, 0.1, [8, 2, 8, 2])

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 10
	t.set_stylebox("normal", "Button", key(false))
	t.set_stylebox("hover", "Button", key(true))
	t.set_stylebox("pressed", "Button", key(true))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", key(false, true))
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(CREAM, 0.4))
	var panel := screen()
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_color("font_color", "Label", CREAM)
	return t

static func button(text: String, cb: Callable, min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if min_w > 0.0:
		b.custom_minimum_size = Vector2(min_w, 0)
	b.pressed.connect(func(): _click())
	b.pressed.connect(cb)
	return b

static func _click() -> void:
	var ml := Engine.get_main_loop()
	var snd: Node = (ml as SceneTree).root.get_node_or_null("Sound") if ml is SceneTree else null
	if snd:
		snd.play("click", -6.0)

static func help(cb: Callable) -> Button:
	var b := button("[?]", cb)
	b.tooltip_text = "How this works"
	return b

static func label(text: String, colour: Color = CREAM, size: int = 10) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	l.add_theme_font_size_override("font_size", size)
	return l

## a dark band that is solid up to x0 and fades out by x1: no hard seam over a painting
static func fade_band(ci: CanvasItem, x0: float, x1: float, h: float, a: float, col: Color = Color.BLACK) -> void:
	ci.draw_rect(Rect2(0, 0, x0, h), Color(col, a))
	ci.draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, h), Vector2(x0, h)]),
		PackedColorArray([Color(col, a), Color(col, 0.0), Color(col, 0.0), Color(col, a)]))

static func row(children: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	for c in children:
		h.add_child(c)
	return h
