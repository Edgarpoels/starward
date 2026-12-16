extends Control
## One of the five endings, with the numbers of your career.

const UI = preload("res://src/scenes/ui_kit.gd")
const CK = preload("res://src/scenes/crew_kit.gd")

var kind := "cure"
var e: Dictionary = {}
var t := 0.0
var hero: Texture2D

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	kind = GameState.ctx.get("ending", "cure")
	var st = GameState.story
	e = st.data.get("endings", {}).get(kind, {"title": kind, "text": ""})
	if kind != "long_night":
		st.ending = kind
	hero = load("res://art/gemini/ship/ship-hero.jpg")
	var row := UI.row([])
	if kind == "long_night":
		row.add_child(UI.button("Keep flying", func(): GameState.goto("StarMap" if GameState.ship.star != "sol" else "StarportDeck"), 120))
	row.add_child(UI.button("Back to the title", func(): GameState.goto("Title"), 130))
	row.position = Vector2(24, 300)
	add_child(row)
	GameState.save_game(1)

func _process(delta: float) -> void:
	t += delta
	queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	var st = GameState.story
	var s = GameState.ship
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.03))
	if hero:
		var a := clampf(t * 0.3, 0.0, 0.45)
		draw_texture_rect(hero, Rect2(240, 0, 400, 400 * hero.get_height() / hero.get_width()), false, Color(1, 1, 1, a) if kind != "long_night" else Color(1, 0.5, 0.3, a))
	draw_rect(Rect2(0, 0, 330, size.y), Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(24, 40), "ENDING", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.PALE)
	draw_string(font, Vector2(22, 68), e.get("title", "").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UI.GOLD if kind != "long_night" else UI.DANGER)
	var shown := String(e.get("text", "")).substr(0, int(t * 60.0))
	draw_multiline_string(font, Vector2(24, 92), shown, HORIZONTAL_ALIGNMENT_LEFT, 290, 9, 14, UI.CREAM)
	var y := 230.0
	for ln in ["Captain %s, day %d of %d" % [s.captain, int(st.day), int(st.wave_days())],
			"Clues found: %d of 9   ·   flares recorded: %d   ·   samples: %d" % [st.clues.size(), st.flares_scanned.size(), st.samples.size()],
			"Credits: %s" % TelemetryExplain.mu(s.credits)]:
		draw_string(font, Vector2(24, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.PALE)
		y += 12.0
	# the crew, in their race colours
	for i in s.crew.size():
		var o: Dictionary = s.crew[i]
		CK.draw_portrait(self, Rect2(350 + i * 56, 250, 48, 48), o.get("race", "terran"), int(o.get("portrait", 0)))

func smoke_test() -> void:
	queue_redraw()
