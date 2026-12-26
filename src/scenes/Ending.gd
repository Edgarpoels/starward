extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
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
		# a slow drift, like the Title, and soft edges all round (audit P13)
		var hw := 430.0
		var hh := hw * hero.get_height() / hero.get_width()
		var drift := Vector2(-sin(t * 0.07) * 10.0, -cos(t * 0.05) * 5.0)
		draw_texture_rect(hero, Rect2(Vector2(220, -4) + drift, Vector2(hw, hh)), false, Color(1, 1, 1, a) if kind != "long_night" else Color(1, 0.5, 0.3, a))
		var bg := Color(0.01, 0.02, 0.03)
		var y0 := hh - 70.0
		draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(size.x, y0), Vector2(size.x, hh + 10.0), Vector2(0, hh + 10.0)]),
			PackedColorArray([Color(bg, 0.0), Color(bg, 0.0), bg, bg]))
		draw_rect(Rect2(0, hh + 10.0, size.x, size.y), bg)
	UI.fade_band(self, 270.0, 400.0, size.y, 0.6)
	draw_string(font, Vector2(24, 40), "ENDING", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.PALE)
	draw_string(font, Vector2(22, 68), e.get("title", "").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UI.GOLD if kind != "long_night" else UI.DANGER)
	var shown := String(e.get("text", "")).substr(0, int(t * 60.0))
	draw_multiline_string(font, Vector2(24, 92), shown, HORIZONTAL_ALIGNMENT_LEFT, 290, 9, 14, UI.CREAM)
	var y := 230.0
	var cap_name := String(s.captain).strip_edges()
	if cap_name.to_lower().begins_with("captain"):
		cap_name = cap_name.substr(7).strip_edges()        # never "Captain Captain" (audit P13)
	for ln in [("Captain %s, day %d of %d" % [cap_name, int(st.day), int(st.wave_days())]) if cap_name != "" else ("Your captain, day %d of %d" % [int(st.day), int(st.wave_days())]),
			"Clues found: %d of 9   ·   flares recorded: %d   ·   samples: %d" % [st.clues.size(), st.flares_scanned.size(), st.samples.size()],
			"Credits: %s" % TelemetryExplain.mu(s.credits)]:
		draw_string(font, Vector2(24, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.PALE)
		y += 12.0
	# the crew, in their race colours
	# up to six a row, two rows, always inside the screen (audit P13)
	var per := 6
	var sz := 40.0
	var n: int = mini(s.crew.size(), per * 2)
	for i in n:
		var o: Dictionary = s.crew[i]
		var row_n: int = mini(per, n - (i / per) * per)
		var x0: float = size.x - 12.0 - row_n * (sz + 6.0)
		CK.draw_member(self, Rect2(x0 + (i % per) * (sz + 6.0), 240.0 + (i / per) * (sz + 8.0), sz, sz), o)

func smoke_test() -> void:
	queue_redraw()
