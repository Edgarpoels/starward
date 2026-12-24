extends RefCounted
## Small pictures for what the LAB and the workshop make, drawn from their "look" and "colour" (src/data/crafting.json).

static func draw(ci: CanvasItem, r: Rect2, look: String, col: Color, mark := "") -> void:
	var c := r.get_center()
	var u := minf(r.size.x, r.size.y * 1.1) / 30.0
	var dark := col.darkened(0.45)
	var line := Color(0.08, 0.1, 0.1, 0.9)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-12, 10) * u, c + Vector2(12, 10) * u, c + Vector2(9, 13) * u, c + Vector2(-9, 13) * u]), Color(0, 0, 0, 0.35))
	match look:
		"bottle":
			ci.draw_rect(Rect2(c + Vector2(-2.5, -12) * u, Vector2(5, 6) * u), Color(0.8, 0.9, 0.95, 0.8))
			ci.draw_rect(Rect2(c + Vector2(-3.5, -13) * u, Vector2(7, 2.5) * u), Color("#7a5f24"))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-2.5, -6) * u, c + Vector2(2.5, -6) * u, c + Vector2(7, 0) * u, c + Vector2(7, 11) * u, c + Vector2(-7, 11) * u, c + Vector2(-7, 0) * u]), Color(0.75, 0.88, 0.95, 0.55))
			ci.draw_rect(Rect2(c + Vector2(-6, 1) * u, Vector2(12, 9.2) * u), Color(col, 0.9))
			ci.draw_line(c + Vector2(-4.5, 2) * u, c + Vector2(-4.5, 9) * u, Color(1, 1, 1, 0.7), 1.2 * u)
		"jar":
			ci.draw_rect(Rect2(c + Vector2(-7, -6) * u, Vector2(14, 17) * u), Color(0.8, 0.9, 0.95, 0.5))
			ci.draw_rect(Rect2(c + Vector2(-6, -1) * u, Vector2(12, 11) * u), col)
			ci.draw_rect(Rect2(c + Vector2(-7.5, -10) * u, Vector2(15, 4) * u), Color("#c9a24a"))
			for k in 6:
				ci.draw_circle(c + Vector2(-4 + (k % 3) * 4, 2 + (k / 3) * 4) * u, 1.5 * u, col.lightened(0.35))
		"tank":
			ci.draw_rect(Rect2(c + Vector2(-6, -7) * u, Vector2(12, 18) * u), col.darkened(0.15))
			ci.draw_circle(c + Vector2(0, -7) * u, 6.0 * u, col.darkened(0.15))
			ci.draw_rect(Rect2(c + Vector2(-4.5, -7) * u, Vector2(2.5, 17) * u), Color(1, 1, 1, 0.35))
			ci.draw_rect(Rect2(c + Vector2(-2, -14) * u, Vector2(4, 3) * u), Color("#9aa2ab"))
			ci.draw_rect(Rect2(c + Vector2(-6, 0) * u, Vector2(12, 3) * u), dark)
		"drum":
			ci.draw_rect(Rect2(c + Vector2(-8, -9) * u, Vector2(16, 20) * u), col)
			for y in [-9.0, -1.0, 9.0]:
				ci.draw_rect(Rect2(c + Vector2(-9, y) * u, Vector2(18, 2) * u), dark)
		"sack":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -8) * u, c + Vector2(5, -8) * u, c + Vector2(10, 11) * u, c + Vector2(-10, 11) * u]), Color("#c9b48a"))
			ci.draw_rect(Rect2(c + Vector2(-5, -11) * u, Vector2(10, 3) * u), Color("#a08a5c"))
			ci.draw_circle(c + Vector2(0, 3) * u, 5.0 * u, col)
			ci.draw_arc(c + Vector2(0, 3) * u, 5.0 * u, 0, TAU, 20, line, 0.8 * u)
		"box":
			ci.draw_rect(Rect2(c + Vector2(-11, -7) * u, Vector2(22, 18) * u), col.darkened(0.1))
			ci.draw_rect(Rect2(c + Vector2(-11, -7) * u, Vector2(22, 5) * u), col.lightened(0.2))
			ci.draw_rect(Rect2(c + Vector2(-2, 0) * u, Vector2(4, 9) * u), Color.WHITE if col.r > 0.7 and col.g < 0.5 else dark)
			ci.draw_rect(Rect2(c + Vector2(-4.5, 2.5) * u, Vector2(9, 4) * u), Color.WHITE if col.r > 0.7 and col.g < 0.5 else dark)
			ci.draw_rect(Rect2(c + Vector2(-11, -7) * u, Vector2(22, 18) * u), line, false, 0.8 * u)
		"suit":
			ci.draw_circle(c + Vector2(0, -8) * u, 5.0 * u, col)
			ci.draw_circle(c + Vector2(0, -8) * u, 3.4 * u, Color("#3a78a8"))
			ci.draw_rect(Rect2(c + Vector2(-6, -3) * u, Vector2(12, 9) * u), col)
			ci.draw_rect(Rect2(c + Vector2(-10, -3) * u, Vector2(3.5, 9) * u), col.darkened(0.15))
			ci.draw_rect(Rect2(c + Vector2(6.5, -3) * u, Vector2(3.5, 9) * u), col.darkened(0.15))
			ci.draw_rect(Rect2(c + Vector2(-5.5, 6) * u, Vector2(4.5, 6) * u), col.darkened(0.15))
			ci.draw_rect(Rect2(c + Vector2(1, 6) * u, Vector2(4.5, 6) * u), col.darkened(0.15))
			ci.draw_rect(Rect2(c + Vector2(-3, -1) * u, Vector2(6, 3) * u), Color("#ef5350"))
		"panel":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 8) * u, c + Vector2(9, 8) * u, c + Vector2(13, -8) * u, c + Vector2(-9, -8) * u]), col)
			for k in 4:
				ci.draw_line(c + Vector2(-13 + k * 5.5 + 4, -8) * u, c + Vector2(-13 + k * 5.5, 8) * u, Color(1, 1, 1, 0.5), 0.7 * u)
			ci.draw_line(c + Vector2(-11, 0) * u, c + Vector2(11, 0) * u, Color(1, 1, 1, 0.5), 0.7 * u)
		_:                                       # "disc": rings and round things
			ci.draw_circle(c, 10.0 * u, col)
			ci.draw_arc(c, 10.0 * u, 0, TAU, 28, line, 0.9 * u)
			ci.draw_circle(c, 4.2 * u, Color("#16201c"))
			ci.draw_arc(c, 7.2 * u, PI * 1.05, PI * 1.6, 10, Color(1, 1, 1, 0.65), 1.4 * u)
	if mark != "":
		ci.draw_string(ThemeDB.fallback_font, r.position + Vector2(0, r.size.y - 1), mark, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 6, Color.WHITE)

static func sub(n: int) -> String:
	var out := ""
	for ch in str(n):
		out += "₀₁₂₃₄₅₆₇₈₉"[int(ch)]
	return out if n > 1 else ""

## {"C":2,"H":6,"O":1} -> C₂H₆O
static func formula(f: Dictionary) -> String:
	var out := ""
	for sym in f:
		if int(f[sym]) > 0:
			out += String(sym) + sub(int(f[sym]))
	return out
