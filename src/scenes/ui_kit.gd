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
	b.text = WORDS.button(text) if on_touch() else text
	b.focus_mode = Control.FOCUS_NONE
	if min_w > 0.0:
		b.custom_minimum_size = Vector2(min_w, 0)
	b.pressed.connect(func(): _click())
	b.pressed.connect(cb)
	return b

## The slim command bar of the space fight and space flight: half the old 50 px, so the play
## area gets the rest. BAR is in scene coordinates (the stage is 640 x 334).
const BAR := Rect2(0, 309, 640, 25)
const SLIM_H := 18.0
const SLIM = preload("res://src/scenes/slim_key.gd")

static func slim(text: String, cb: Callable, min_w: float, lit: bool = false, reach: float = 0.0) -> Button:
	var b: Button = SLIM.new()
	b.reach = reach
	b.text = WORDS.button(text) if on_touch() else text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, SLIM_H)
	b.add_theme_font_size_override("font_size", 9)
	for st in [["normal", GREEN if not lit else LOGO, 0.75], ["hover", LOGO, 1.0], ["pressed", GOLD, 1.0], ["disabled", GREEN, 0.25]]:
		var sb := _box(Color(st[1], st[2]), Color(GOLD, 0.7 if st[0] != "disabled" else 0.25), 9)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
		b.add_theme_stylebox_override(st[0], sb)
	if lit:
		b.add_theme_color_override("font_color", INK)
	b.pressed.connect(func(): _click())
	b.pressed.connect(cb)
	return b

const WORDS = preload("res://src/scenes/touch_words.gd")

## what a hint says: the phone's own buttons and gestures while the touch pad is on
static func words(text: String) -> String:
	return WORDS.of(text) if on_touch() else text

static func on_touch() -> bool:
	var ml := Engine.get_main_loop()
	var pad: Node = (ml as SceneTree).root.get_node_or_null("TouchPad") if ml is SceneTree else null
	return pad != null and bool(pad.get("active"))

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
	l.text = words(text)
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

## a short line over somebody's head (Mind.gd): dark plate, green edge for ours, red for theirs; fades at the end
static func speech(ci: CanvasItem, font: Font, at: Vector2, text: String, ours: bool, left: float) -> void:
	var fs := 7
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var a := clampf(left / 0.35, 0.0, 1.0)
	var r := Rect2(at - Vector2(w * 0.5 + 4, 10), Vector2(w + 8, 11))
	var edge: Color = LOGO if ours else DANGER
	ci.draw_rect(r, Color(0.02, 0.03, 0.05, 0.85 * a))
	ci.draw_rect(r, Color(edge, 0.9 * a), false, 1.0)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(at.x - 2.5, r.end.y), Vector2(at.x + 2.5, r.end.y), Vector2(at.x, r.end.y + 3)]), Color(edge, 0.9 * a))
	ci.draw_string(font, r.position + Vector2(4, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
