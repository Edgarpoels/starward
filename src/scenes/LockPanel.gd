extends PanelContainer
## Maths in the scene, never a quiz (owner rule; audit P3). A lock or a signal is an instrument the
## player adjusts until it works, and the picture shows the physics live:
##   beam       turn the mirror: the reflected ray is drawn; it lights the crystal when out = in
##   sequence   set the next glyph bar: the bars and the ratio to the last one are drawn
##   binary     switch light lines (16 8 4 2 1): the readout adds the lit place values
##   power      route 5 MW reactor bars to the motor: its gauge fills
##   lever      slide the block: the beam tilts by the difference in turning moments (mass × distance)
##   resonance  tune your second tone: both rhythms are drawn; they lock when the ratio matches
## No answer buttons and no penalty: the door (or the alien) answers when the setting is right.
## `pz` = {kind, data, hint, working, q}; emits solved() after the right setting is held 0.6 s.

signal solved
signal closed

const UI = preload("res://src/scenes/ui_kit.gd")
const W := 400.0
const PIC_H := 130.0

var pz: Dictionary = {}
var tier := "core"
var value := 0.0             # the slider instruments (beam, sequence, lever, resonance)
var bits: Array = []          # binary: the lit lines; power: the routed bars
var hold := 0.0
var done := false
var pic: Control
var readout: Label
var slider: HSlider

func setup(p: Dictionary, tier_name: String) -> void:
	pz = p
	tier = tier_name
	var d: Dictionary = pz["data"]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_child(UI.label(String(pz.get("title", "LOCKED DOOR")), UI.GOLD, 10))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var xb := UI.button("Leave it", func(): closed.emit(), 64)
	xb.add_theme_font_size_override("font_size", 8)
	head.add_child(xb)
	v.add_child(head)
	var q := UI.label(String(pz["q"]), UI.CREAM, 8)
	q.autowrap_mode = TextServer.AUTOWRAP_WORD
	q.custom_minimum_size = Vector2(W, 0)
	v.add_child(q)
	pic = Control.new()
	pic.custom_minimum_size = Vector2(W, PIC_H)
	pic.draw.connect(_draw_pic)
	v.add_child(pic)
	match String(pz["kind"]):
		"binary", "power":
			var n: int = 5 if pz["kind"] == "binary" else int(d.get("bars", 8))
			bits.resize(n)
			bits.fill(false)
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			for i in n:
				var k: int = i
				var lab := str(int(pow(2, n - 1 - i))) if pz["kind"] == "binary" else "bar %d" % (i + 1)
				var b := UI.button(lab, func(): _toggle(k), 44)
				b.add_theme_font_size_override("font_size", 8)
				row.add_child(b)
			v.add_child(row)
		_:
			slider = HSlider.new()
			slider.custom_minimum_size = Vector2(W, 14)
			slider.min_value = float(d["min"])
			slider.max_value = float(d["max"])
			slider.step = float(d["step"])
			slider.value = float(d["start"])
			value = slider.value
			slider.value_changed.connect(func(x: float):
				value = x
				pic.queue_redraw()
				_update())
			v.add_child(slider)
	readout = UI.label("", UI.CREAM, 8)
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD
	readout.custom_minimum_size = Vector2(W, 0)
	v.add_child(readout)
	if tier != "stretch":
		var h := UI.label("Hint: " + String(pz["hint"]), UI.PALE, 7)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD
		h.custom_minimum_size = Vector2(W, 0)
		v.add_child(h)
	_update()

func _toggle(i: int) -> void:
	if done:
		return
	bits[i] = not bits[i]
	pic.queue_redraw()
	_update()

## what the instrument reads now, and whether it is right
func current() -> float:
	var d: Dictionary = pz["data"]
	match String(pz["kind"]):
		"binary":
			var s := 0
			for i in bits.size():
				if bits[i]:
					s += int(pow(2, bits.size() - 1 - i))
			return float(s)
		"power":
			return float(bits.count(true) * int(d["per"]))
	return value

func target() -> float:
	return float(pz["data"]["target"])

func is_right() -> bool:
	return absf(current() - target()) < 0.001

func _update() -> void:
	var d: Dictionary = pz["data"]
	var c := current()
	match String(pz["kind"]):
		"beam":
			readout.text = "Light in: %d° to the mirror. Light out: %d°. %s" % [int(d["inc"]), int(c), "It lands on the crystal." if is_right() else "It misses the crystal."]
		"sequence":
			var last: float = float((d["seq"] as Array).back())
			readout.text = "Your bar: %d.  %d ÷ %d = %.2f  (each bar so far is %s the one before)" % [int(c), int(c), int(last), c / maxf(1.0, last), "×%d" % int(d["r"]) if tier == "support" else "a fixed number of times"]
		"binary":
			var parts: Array = []
			for i in bits.size():
				if bits[i]:
					parts.append(str(int(pow(2, bits.size() - 1 - i))))
			readout.text = "Lit: %s = %d.  The lock wants %d." % [" + ".join(parts) if not parts.is_empty() else "none", int(c), int(target())]
		"power":
			readout.text = "%d bars × %d MW = %d MW to the motor; it needs %d MW. %s" % [bits.count(true), int(d["per"]), int(c), int(target()), "Too much: it would burn out." if c > target() else ""]
		"lever":
			var left: float = float(d["m1"]) * float(d["d1"])
			var right: float = float(d["m2"]) * c
			readout.text = "Left: %d kg × %d m = %d.  Right: %d kg × %.1f m = %.0f.  %s" % [int(d["m1"]), int(d["d1"]), int(left), int(d["m2"]), c, right, "Balanced." if is_right() else ("Tips left." if left > right else "Tips right.")]
		"resonance":
			readout.text = "They: %d Hz then %d Hz.  You: %d Hz then %d Hz.  Their ratio %.3f, yours %.3f." % [int(d["base"]), int(d["hi"]), int(d["mine"]), int(c), float(d["hi"]) / float(d["base"]), c / float(d["mine"])]
	if is_right() and not done:
		readout.text += "  ✓"

func _process(delta: float) -> void:
	if done or pz.is_empty():
		return
	if is_right():
		hold += delta
		if hold >= 0.6:
			done = true
			readout.text = "✓ " + String(pz["working"])
			pic.queue_redraw()
			solved.emit()
	else:
		hold = 0.0

func _draw_pic() -> void:
	var d: Dictionary = pz["data"]
	var r := Rect2(Vector2.ZERO, pic.size)
	pic.draw_rect(r, Color(0.02, 0.04, 0.06, 0.9))
	var ok := is_right()
	var good := Color(0.4, 1.0, 0.55)
	var font := pic.get_theme_default_font()
	match String(pz["kind"]):
		"beam":
			# the mirror lies flat at the bottom centre; light comes in from the upper left at `inc` to its face
			var m := Vector2(r.size.x * 0.5, r.size.y - 18.0)
			pic.draw_line(m - Vector2(70, 0), m + Vector2(70, 0), Color(0.75, 0.85, 1.0), 3.0)
			var inc: float = deg_to_rad(float(d["inc"]))
			var src := m + Vector2(-cos(inc), -sin(inc)) * 150.0
			pic.draw_line(src, m, Color(1.0, 0.9, 0.4), 2.0)
			var out: float = deg_to_rad(current())
			var end := m + Vector2(cos(out), -sin(out)) * 150.0
			pic.draw_line(m, end, Color(1.0, 0.9, 0.4, 0.85), 2.0)
			var cryst := m + Vector2(cos(inc), -sin(inc)) * 150.0
			pic.draw_circle(cryst, 8.0, good if ok else Color(0.5, 0.4, 0.7))
			pic.draw_arc(cryst, 12.0, 0, TAU, 16, Color(good, 0.8) if ok else Color(0.6, 0.5, 0.8, 0.5), 1.5)
			pic.draw_string(font, m + Vector2(-60, -6), "%d°" % int(d["inc"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.9, 0.4))
			pic.draw_string(font, m + Vector2(40, -6), "%d°" % int(current()), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.9, 0.4))
		"sequence":
			var seq: Array = (d["seq"] as Array) + [current()]
			var top: float = maxf(float(d["max"]), 1.0)
			for i in seq.size():
				var h: float = (r.size.y - 26.0) * float(seq[i]) / top
				var x: float = 40.0 + i * 70.0
				var col := Color(0.45, 0.75, 1.0) if i < seq.size() - 1 else (good if ok else Color(1.0, 0.8, 0.35))
				pic.draw_rect(Rect2(x, r.size.y - 14.0 - h, 36.0, h), col)
				pic.draw_string(font, Vector2(x, r.size.y - 2.0), str(int(seq[i])), HORIZONTAL_ALIGNMENT_CENTER, 36, 8, UI.CREAM)
		"binary":
			for i in bits.size():
				var x: float = 40.0 + i * 70.0
				var lit: bool = bits[i]
				pic.draw_rect(Rect2(x, 20.0, 36.0, r.size.y - 50.0), Color(0.55, 0.85, 1.0) if lit else Color(0.12, 0.16, 0.22))
				pic.draw_string(font, Vector2(x, r.size.y - 14.0), str(int(pow(2, bits.size() - 1 - i))), HORIZONTAL_ALIGNMENT_CENTER, 36, 8, UI.CREAM)
			pic.draw_string(font, Vector2(r.size.x - 60.0, 14.0), "= %d" % int(current()), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, good if ok else UI.GOLD)
		"power":
			for i in bits.size():
				var x: float = 16.0 + i * 30.0
				pic.draw_rect(Rect2(x, 30.0, 22.0, 60.0), Color(1.0, 0.75, 0.3) if bits[i] else Color(0.2, 0.16, 0.1))
			var gx := r.size.x - 120.0
			var frac := clampf(current() / maxf(1.0, float(d["target"]) * 1.5), 0.0, 1.0)
			pic.draw_rect(Rect2(gx, 20.0, 100.0, 90.0), Color(0.1, 0.1, 0.12))
			pic.draw_rect(Rect2(gx, 110.0 - 90.0 * frac, 100.0, 90.0 * frac), good if ok else (UI.DANGER if current() > target() else Color(1.0, 0.75, 0.3)))
			var need_y := 110.0 - 90.0 * (1.0 / 1.5)
			pic.draw_line(Vector2(gx - 4, need_y), Vector2(gx + 104, need_y), UI.CREAM, 1.5)
			pic.draw_string(font, Vector2(gx, need_y - 3.0), "needs %d MW" % int(d["target"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
		"lever":
			var piv := Vector2(r.size.x * 0.5, r.size.y * 0.62)
			var scale_px: float = 170.0 / float(d["max"])        # the whole arm fits the panel
			var tq: float = float(d["m2"]) * current() - float(d["m1"]) * float(d["d1"])
			var tilt := clampf(tq / (float(d["m1"]) * float(d["d1"])) * 0.35, -0.35, 0.35)
			var dir := Vector2(cos(tilt), sin(tilt))
			pic.draw_colored_polygon(PackedVector2Array([piv, piv + Vector2(-10, 18), piv + Vector2(10, 18)]), Color(0.5, 0.5, 0.55))
			pic.draw_line(piv - dir * 180.0, piv + dir * 180.0, good if ok else Color(0.8, 0.75, 0.6), 4.0)
			var lp := piv - dir * float(d["d1"]) * scale_px
			var rp := piv + dir * current() * scale_px
			pic.draw_rect(Rect2(lp - Vector2(10, 22), Vector2(20, 20)), Color(0.6, 0.6, 0.7))
			pic.draw_rect(Rect2(rp - Vector2(10, 22), Vector2(20, 20)), Color(1.0, 0.8, 0.35))
			pic.draw_string(font, lp + Vector2(-14, -26), "%d kg" % int(d["m1"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
			pic.draw_string(font, rp + Vector2(-14, -26), "%d kg" % int(d["m2"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
		"resonance":
			var mid := r.size.y * 0.5
			for row in 2:
				var a: float = float(d["base"]) if row == 0 else float(d["mine"])
				var b: float = float(d["hi"]) if row == 0 else current()
				var y0 := 30.0 + row * 60.0
				var pts := PackedVector2Array()
				for k in 200:
					var x := float(k) * r.size.x / 200.0
					var f: float = a if x < r.size.x * 0.5 else b
					pts.append(Vector2(x, y0 + sin(x * f / 2200.0) * 16.0))
				pic.draw_polyline(pts, (Color(1.0, 0.5, 0.35) if row == 0 else (good if ok else Color(0.55, 0.8, 1.0))), 1.5)
			pic.draw_string(font, Vector2(6, 12), "theirs", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(1.0, 0.5, 0.35))
			pic.draw_string(font, Vector2(6, mid + 4.0), "yours", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.55, 0.8, 1.0))
