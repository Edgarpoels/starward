extends Control
## The opening: five painted slides with captions (the old Federation, its fall, then the flare wave). Click or Space to go on.

const UI = preload("res://src/scenes/ui_kit.gd")

const SLIDES := [
	["res://art/gemini/history/hist_forebears.jpg", "Long ago the old races (the Aethel, the Sylvari, the Oort, the Krellid and others) formed a Galactic Federation. They shared what they learned from the ruins of the Forebears, and they kept the peace. Sol was its youngest and most distant member."],
	["res://art/gemini/history/hist_clans.jpg", "Two centuries ago the Federation broke apart. Its members fought over Forebear relics: the Vaurak and the Pyre wanted the power of a lost Forebear machine. Trust failed, the trade routes went dark, and every race drew back behind its own frontier. Sol was cut off. The Union is what is left of our Federation government."],
	["res://art/gemini/intro/intro1.jpg", "The Union had only just begun to reach out again when the stars began to flare: one after another, in a wave of fire spreading out from the heart of the galaxy. Each flare strips the air from every world round that star."],
	["res://art/gemini/intro/intro2.jpg", "Earth's scientists have done the sums. At this speed the wave reaches the Sun on day %d. The Union can spare one ship, five officers, and you, Captain."],
	["res://art/gemini/intro/intro3.jpg", "Beyond Neptune, the Continuum Flux opens a path to the stars. Out there are old allies who no longer trust us, ruins older than any of them, and the Federation's lost archives. Find out why the stars are burning. Then stop it."],
]

var idx := 0
var t := 0.0
var tex: Array = []

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_STOP
	for sl in SLIDES:
		var p: String = sl[0]
		tex.append(load(p) if ResourceLoader.exists(p) else load("res://art/gemini/ship/ship-hero.jpg"))
	var skip := UI.button("Skip ▶▶", _done, 70)
	skip.position = Vector2(560, 6)
	add_child(skip)

func _next() -> void:
	if idx >= SLIDES.size():
		return
	var cap: String = String(SLIDES[idx][1]).replace("%d", str(int(GameState.story.wave_days())))
	if t * 55.0 < cap.length():
		t = 999.0                     # show the whole caption first
		return
	idx += 1
	t = 0.0
	if idx >= SLIDES.size():
		_done()

func _done() -> void:
	GameState.goto("CrewCreate")       # first scene on the spaceport: Personnel, captain first

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_next()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER]:
		_next()

func _process(delta: float) -> void:
	t += delta
	if "--introdemo" in OS.get_cmdline_user_args() and t > 7.5:
		_next()
	queue_redraw()

func _draw() -> void:
	if idx >= SLIDES.size():
		return
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var tx: Texture2D = tex[idx]
	if tx:
		# slow push-in (Ken Burns)
		var k := 1.0 + minf(t, 20.0) * 0.006
		var w := size.x * k
		var h := w * tx.get_height() / tx.get_width()
		if h < size.y * k:
			h = size.y * k
			w = h * tx.get_width() / tx.get_height()
		var a := clampf(t * 1.5, 0.0, 1.0)
		draw_texture_rect(tx, Rect2((size - Vector2(w, h)) * 0.5, Vector2(w, h)), false, Color(1, 1, 1, a))
	draw_rect(Rect2(0, size.y - 78, size.x, 78), Color(0, 0, 0, 0.72))
	var cap: String = String(SLIDES[idx][1]).replace("%d", str(int(GameState.story.wave_days())))
	draw_multiline_string(font, Vector2(30, size.y - 56), cap.substr(0, int(t * 55.0)), HORIZONTAL_ALIGNMENT_LEFT, size.x - 60, 10, 5, UI.CREAM)
	draw_string(font, Vector2(size.x - 150, size.y - 8), UI.words("click or Space  (%d / %d)") % [idx + 1, SLIDES.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)

func smoke_test() -> void:
	_next()
	queue_redraw()
