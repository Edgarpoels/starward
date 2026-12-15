extends Control
## Title: the ship over a starfield, New career / Continue, and one line of story.

const UI = preload("res://src/scenes/ui_kit.gd")

var hero: Texture2D
var t := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hero = load("res://art/gemini/ship/ship-hero.jpg")
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.position = Vector2(24, 176)
	col.add_child(UI.button("NEW CAREER", _new, 150))
	var cont := UI.button("CONTINUE", _continue, 150)
	cont.disabled = not GameState.has_save(1)
	col.add_child(cont)
	add_child(col)

func _new() -> void:
	GameState.new_game()
	GameState.goto("CrewCreate")

func _continue() -> void:
	if GameState.load_game(1):
		GameState.goto("StarportDeck")

func _process(delta: float) -> void:
	t += delta
	queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), UI.SPACE)
	if hero:
		var w := size.x * 1.08
		var h := w * hero.get_height() / hero.get_width()
		var drift := Vector2(-sin(t * 0.07) * 12.0, -cos(t * 0.05) * 6.0)
		draw_texture_rect(hero, Rect2(Vector2(-(w - size.x) * 0.5, (size.y - h) * 0.5) + drift, Vector2(w, h)), false)
	# a dark band for the words
	draw_rect(Rect2(0, 0, 300, size.y), Color(0, 0, 0, 0.55))
	draw_string(font, Vector2(24, 64), "PROJECT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.PALE)
	draw_string(font, Vector2(22, 100), "STARWARD", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, UI.GOLD)
	draw_multiline_string(font, Vector2(24, 124), "The stars are flaring, one after another, in a wave that is coming this way. Find out why — and stop it.",
		HORIZONTAL_ALIGNMENT_LEFT, 250, 9, 4, UI.CREAM)
	draw_string(font, Vector2(24, 318), "Made by DNEP Education", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(UI.PALE, 0.7))

func smoke_test() -> void:
	queue_redraw()
