extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## A coil pylon's panel in the warp core: make the wave in the ring stand still (v = f × λ).
## The ring is drawn with the wave the setting gives. When a whole number of waves fits round the ring, the
## wave stands still and the coil can be locked; otherwise it drifts round, and the further off, the faster.
##   Support: set the number of waves to match the pylon's picture.
##   Core:    f = v ÷ λ with λ given, on the dial in Hz.
##   Stretch: λ = ring ÷ waves first, then f from v in km/s, on the dial in kHz.
## A wrong lock costs time (the coil resets for 3 s), never health. Touch: every control is a button.

signal tuned(k: int)
signal closed

const UI = preload("res://src/scenes/ui_kit.gd")
const WarpStation = preload("res://src/sim/WarpStation.gd")
const BOX := Rect2(130, 40, 380, 236)

var k := 0                     # which coil (0, 1, 2)
var tier := "core"
var value := 1.0
var t := 0.0
var drift := 0.0
var reset_t := 0.0
var show_sum := false
var said := ""
var buttons: Array = []

func open(coil: int, tier_name: String) -> void:
	k = coil
	tier = tier_name
	value = {"support": 1.0, "stretch": 1.0, "core": 1000.0}.get(tier, 1000.0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _steps() -> Array:
	match tier:
		"support":
			return [["− a wave", -1.0], ["+ a wave", 1.0]]
		"stretch":
			return [["−0.1", -0.1], ["−0.025", -0.025], ["+0.025", 0.025], ["+0.1", 0.1]]
		_:
			return [["−100", -100.0], ["−25", -25.0], ["+25", 25.0], ["+100", 100.0]]

func _build() -> void:
	for b in buttons:
		(b as Node).queue_free()
	buttons.clear()
	var x := BOX.position.x + 172.0
	var y := BOX.position.y + 120.0
	var row := 0
	for st in _steps():
		var d: float = st[1]
		var b := UI.button(String(st[0]), func(): _nudge(d), 42)
		b.add_theme_font_size_override("font_size", 8)
		b.position = Vector2(x + (row % 4) * 45.0, y)
		b.focus_mode = Control.FOCUS_NONE
		add_child(b)
		buttons.append(b)
		row += 1
	var lock := UI.button("LOCK COIL", _lock, 90)
	lock.position = Vector2(x, y + 30)
	lock.focus_mode = Control.FOCUS_NONE
	add_child(lock)
	buttons.append(lock)
	var help := UI.button("[?]", func(): show_sum = not show_sum, 28)
	help.position = Vector2(x + 96, y + 30)
	help.focus_mode = Control.FOCUS_NONE
	add_child(help)
	buttons.append(help)
	var out := UI.button("Leave", func(): closed.emit(), 56)
	out.position = Vector2(x + 128, y + 30)
	out.focus_mode = Control.FOCUS_NONE
	add_child(out)
	buttons.append(out)

func _nudge(d: float) -> void:
	if reset_t > 0.0:
		return
	match tier:
		"support":
			value = clampf(value + d, 1.0, 6.0)
		"stretch":
			value = clampf(snappedf(value + d, 0.025), 0.1, 3.0)
		_:
			value = clampf(value + d, 100.0, 3000.0)
	queue_redraw()

func _lock() -> void:
	if reset_t > 0.0:
		return
	if WarpStation.tuned(tier, k, value):
		said = "The coil sings. It holds."
		tuned.emit(k)
	else:
		said = "The wave drifts: not yet. The coil resets for 3 s."
		reset_t = 3.0
		Sound.play("wc_coil_wrong", -4.0)

func set_value(v: float) -> void:
	value = v
	queue_redraw()

func _process(delta: float) -> void:
	t += delta
	reset_t = maxf(0.0, reset_t - delta)
	var w := WarpStation.waves_for(tier, value)
	drift += (w - round(w)) * 2.5 * delta            # off by a fraction of a wave: it creeps round
	queue_redraw()

func _wave_ring(c: Vector2, r: float, waves: float, ph: float, col: Color, amp: float) -> void:
	var pts := PackedVector2Array()
	var n := 96
	for i in n + 1:
		var a := TAU * i / float(n)
		var standing := cos(t * 6.0) if absf(waves - round(waves)) < 0.01 else 1.0
		var rr := r + amp * sin(waves * a + ph) * standing
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_polyline(pts, col, 2.0, true)

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	draw_rect(BOX, Color(0.03, 0.06, 0.1, 0.97))
	draw_rect(BOX, Color(0.75, 0.4, 1.0, 0.8), false, 1.5)
	var n: int = WarpStation.COILS[k]
	draw_string(font, BOX.position + Vector2(10, 16), "COIL %d — make the wave in the ring stand still" % (k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.GOLD)
	# the ring and the wave this setting gives
	var c := BOX.position + Vector2(82, 104)
	draw_arc(c, 52, 0, TAU, 64, Color(0.3, 0.4, 0.55), 6.0, true)
	var w := WarpStation.waves_for(tier, value)
	var ok := absf(w - round(w)) < 0.01 and WarpStation.tuned(tier, k, value)
	_wave_ring(c, 52, w, drift, Color(0.55, 1.0, 0.7) if ok else Color(0.75, 0.55, 1.0), 9.0 + (4.0 if reset_t > 0.0 else 0.0) * sin(t * 30.0))
	draw_string(font, c + Vector2(-40, 70), "ring: %.0f m round" % WarpStation.RING_L, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	# what this tier is told, and the setting
	var x := BOX.position.x + 172.0
	var lines: Array = []
	match tier:
		"support":
			lines = ["The pylon's picture shows the wave it needs.", "Match the number of waves round the ring."]
			draw_string(font, Vector2(x, BOX.position.y + 84), "Picture:", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
			_wave_ring(Vector2(x + 70, BOX.position.y + 80), 16, float(n), 0.0, Color(1.0, 0.85, 0.5), 4.0)
			draw_string(font, Vector2(x, BOX.position.y + 112), "Waves now: %d" % int(value), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.CREAM)
		"stretch":
			lines = ["v = 5.7 km/s through the crystal.", "%d waves must fit round the %.0f m ring." % [n, WarpStation.RING_L], "Find λ, then f. Set the dial in kHz."]
			draw_string(font, Vector2(x, BOX.position.y + 112), "f = %.3f kHz" % value, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.CREAM)
		_:
			lines = ["v = %s m/s through the crystal." % _thousands(WarpStation.V), "λ = %.0f m for this coil (%d waves round)." % [WarpStation.wavelength(n), n], "f = v ÷ λ. Set the dial in Hz."]
			draw_string(font, Vector2(x, BOX.position.y + 112), "f = %s Hz" % _thousands(value), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.CREAM)
	var ly := BOX.position.y + 34.0
	for l in lines:
		draw_string(font, Vector2(x, ly), String(l), HORIZONTAL_ALIGNMENT_LEFT, 180, 7, UI.CREAM)
		ly += 11.0
	var foot := WarpStation.working(tier, k) if show_sum else said
	if foot != "":
		draw_multiline_string(font, BOX.position + Vector2(10, 214), foot, HORIZONTAL_ALIGNMENT_LEFT, BOX.size.x - 20, 7, 2, UI.LOGO if show_sum else UI.PALE)

static func _thousands(v: float) -> String:
	var s := str(int(round(v)))
	return s if s.length() <= 3 else s.left(s.length() - 3) + "," + s.right(3)
