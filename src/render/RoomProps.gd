extends RefCounted
## Furniture and machines for the cutaway rooms in close combat, drawn top-down
## in the room's own rectangle so every ship layout gets them. Each system room
## reads at a glance, like the rooms in FTL-style games: turbines in the engine
## room, a glowing core in the reactor, tanks in O2, beds in the medbay.
## nose: +1 if the ship's nose points right, -1 if left. lit: 0..1 power.

const STEEL := Color(0.52, 0.56, 0.6)
const DARKS := Color(0.16, 0.18, 0.21)
const MIDS := Color(0.3, 0.33, 0.37)
const HI := Color(0.82, 0.85, 0.88)

static func floor_tile(cv: CanvasItem, r: Rect2, base: Color, hall: bool, seed_i: int) -> void:
	# metal deck plates with seams and rivets; corridors are grating
	cv.draw_rect(r.grow(-0.4), base)
	var T := r.size.x
	if hall:
		var k := 1.0
		while k < T - 0.5:
			cv.draw_line(r.position + Vector2(k, 1), r.position + Vector2(k, T - 1), Color(0, 0, 0, 0.28), 1.0)
			k += maxf(T / 6.0, 2.0)
		cv.draw_line(r.position + Vector2(1, T * 0.5), r.end - Vector2(1, T * 0.5), Color(0, 0, 0, 0.3), 1.0)
	else:
		# diamond tread on alternate plates
		if seed_i % 3 == 0:
			for j in 3:
				for i in 3:
					var c := r.position + Vector2(i + 0.5, j + 0.5) * T / 3.0
					cv.draw_line(c - Vector2(1.2, 0.6), c + Vector2(1.2, 0.6), Color(1, 1, 1, 0.07), 1.0)
		cv.draw_line(r.position + Vector2(1, 1), r.position + Vector2(T - 1, 1), Color(1, 1, 1, 0.1), 1.0)
		cv.draw_line(r.position + Vector2(1, 1), r.position + Vector2(1, T - 1), Color(1, 1, 1, 0.06), 1.0)
		for k in 4:
			var cp := r.position + Vector2(2.2 if k % 2 == 0 else T - 2.2, 2.2 if k < 2 else T - 2.2)
			cv.draw_circle(cp, 0.55, Color(0, 0, 0, 0.35))
	cv.draw_rect(r.grow(-0.4), Color(0, 0, 0, 0.25), false, 1.0)

static func light(cv: CanvasItem, rr: Rect2, col: Color, lit: float, glow: Texture2D) -> void:
	# a ceiling lamp pooling light on the floor
	if glow == null:
		return
	var s := maxf(rr.size.x, rr.size.y) * 1.1
	cv.draw_texture_rect(glow, Rect2(rr.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(col.r, col.g, col.b, 0.22 * lit))

static func _box(cv: CanvasItem, r: Rect2, col: Color) -> void:
	# a raised block: body, light top edge, dark shadow edge
	cv.draw_rect(Rect2(r.position + Vector2(1, 1.5), r.size), Color(0, 0, 0, 0.35))
	cv.draw_rect(r, col)
	cv.draw_line(r.position, Vector2(r.end.x, r.position.y), col.lightened(0.35), 1.0)
	cv.draw_line(Vector2(r.position.x, r.end.y), r.end, col.darkened(0.4), 1.0)

static func _screen(cv: CanvasItem, r: Rect2, col: Color, t: float, lit: float) -> void:
	cv.draw_rect(r, Color(0.04, 0.06, 0.07))
	var g := Color(col.r, col.g, col.b, (0.55 + 0.35 * sin(t * 2.3 + r.position.x)) * lit)
	cv.draw_rect(r.grow(-0.6), g)
	if r.size.x > 4.0 and lit > 0.3:
		for k in 2:
			var y := r.position.y + r.size.y * (0.35 + 0.3 * k)
			cv.draw_line(Vector2(r.position.x + 1, y), Vector2(r.position.x + 1 + (r.size.x - 2) * fposmod(t * 0.3 + k * 0.4, 1.0), y), Color(1, 1, 1, 0.5), 0.6)

static func draw(cv: CanvasItem, rn: String, rr: Rect2, T: float, nose: float, t: float, lit: float, hp: int) -> void:
	var c := rr.get_center()
	var front_x := rr.end.x if nose > 0.0 else rr.position.x     # wall nearest the nose
	var back_x := rr.position.x if nose > 0.0 else rr.end.x
	var dead := hp <= 0
	var lt := lit * (0.25 if dead else 1.0)
	match rn:
		"BRIDGE":
			# a curved console under the forward window, two seats facing it
			var wy0 := rr.position.y + T * 0.4
			var wy1 := rr.end.y - T * 0.4
			cv.draw_rect(Rect2(Vector2(front_x - nose * T * 0.18 - T * 0.09, wy0), Vector2(T * 0.18, wy1 - wy0)), Color(0.05, 0.08, 0.16))
			for k in 6:
				var sy := lerpf(wy0, wy1, fposmod(k * 0.37, 1.0))
				cv.draw_circle(Vector2(front_x - nose * T * 0.18, sy), 0.5, Color(1, 1, 1, 0.8))
			var arc_c := Vector2(front_x - nose * T * 1.3, c.y)
			var a0 := -0.9 if nose > 0.0 else PI - 0.9
			cv.draw_arc(arc_c, T * 0.95, a0, a0 + 1.8, 14, DARKS, T * 0.32)
			cv.draw_arc(arc_c, T * 0.95, a0 + 0.1, a0 + 1.7, 14, Color(0.3, 0.9, 0.85, 0.55 * lt), T * 0.12)
			for k in 2:
				var sp := Vector2(front_x - nose * T * 1.35, c.y + (k - 0.5) * T * 0.9)
				cv.draw_circle(sp + Vector2(1, 1.5), T * 0.24, Color(0, 0, 0, 0.35))
				cv.draw_circle(sp, T * 0.24, Color(0.55, 0.22, 0.18))
				cv.draw_rect(Rect2(sp + Vector2(-nose * T * 0.3 - T * 0.07, -T * 0.22), Vector2(T * 0.14, T * 0.44)), Color(0.4, 0.15, 0.12))
		"WEAPONS":
			# two gun breeches against the outer wall, racks of shells behind
			for k in 2:
				var gp := Vector2(front_x - nose * T * 0.75, rr.position.y + rr.size.y * (0.3 + 0.4 * k))
				cv.draw_circle(gp + Vector2(1, 1.5), T * 0.42, Color(0, 0, 0, 0.35))
				cv.draw_circle(gp, T * 0.42, MIDS)
				cv.draw_circle(gp, T * 0.3, DARKS)
				cv.draw_rect(Rect2(gp + Vector2(0.0 if nose > 0.0 else -T * 0.55, -T * 0.1), Vector2(T * 0.55, T * 0.2)), STEEL)
				var heat := Color(1.0, 0.45, 0.15, (0.3 + 0.3 * sin(t * 5.0 + k)) * lt)
				cv.draw_circle(gp, T * 0.16, heat)
			for j in 2:
				for k in 5:
					var sp := Vector2(back_x + nose * T * (0.35 + j * 0.22), rr.position.y + T * 0.35 + k * (rr.size.y - T * 0.7) / 4.0)
					cv.draw_rect(Rect2(sp - Vector2(T * 0.08, T * 0.13), Vector2(T * 0.16, T * 0.26)), Color(0.8, 0.62, 0.25))
					cv.draw_rect(Rect2(sp - Vector2(T * 0.08, T * 0.13), Vector2(T * 0.16, T * 0.07)), Color(0.6, 0.6, 0.62))
		"SHIELDS":
			# a generator: emitters round a humming orb
			for k in 4:
				var an := PI / 4.0 + k * PI / 2.0
				var ep := c + Vector2(cos(an), sin(an)) * T * 0.95
				_box(cv, Rect2(ep - Vector2(T * 0.16, T * 0.16), Vector2(T * 0.32, T * 0.32)), MIDS)
				cv.draw_circle(ep, T * 0.08, Color(0.5, 0.8, 1.0, 0.8 * lt))
				cv.draw_line(ep, c, Color(0.5, 0.8, 1.0, 0.25 * lt), 1.0)
			cv.draw_circle(c, T * 0.55, DARKS)
			for k in 3:
				var rad := T * (0.2 + 0.12 * k) + sin(t * 3.0 + k) * 0.8
				cv.draw_arc(c, rad, 0, TAU, 20, Color(0.45, 0.75, 1.0, (0.8 - 0.2 * k) * lt), 1.2)
			cv.draw_circle(c, T * 0.16, Color(0.75, 0.9, 1.0, lt))
		"O2":
			# tall gas tanks in a row with a manifold pipe
			var n := maxi(2, int(rr.size.x / (T * 0.75)))
			var py := rr.position.y + T * 0.75
			cv.draw_line(Vector2(rr.position.x + T * 0.3, py + T * 0.55), Vector2(rr.end.x - T * 0.3, py + T * 0.55), STEEL, 2.0)
			for k in n:
				var tp := Vector2(lerpf(rr.position.x + T * 0.55, rr.end.x - T * 0.55, float(k) / maxf(n - 1, 1)), py)
				cv.draw_circle(tp + Vector2(1, 1.5), T * 0.3, Color(0, 0, 0, 0.35))
				cv.draw_circle(tp, T * 0.3, Color(0.75, 0.82, 0.88))
				cv.draw_circle(tp, T * 0.2, Color(0.45, 0.65, 0.85))
				cv.draw_circle(tp + Vector2(-T * 0.08, -T * 0.08), T * 0.07, Color(1, 1, 1, 0.8))
			# bubbling scrubber
			var sp := Vector2(c.x, rr.end.y - T * 0.6)
			_box(cv, Rect2(sp - Vector2(T * 0.6, T * 0.25), Vector2(T * 1.2, T * 0.5)), MIDS)
			for k in 3:
				var bx := sp + Vector2((k - 1) * T * 0.3, -fposmod(t * 0.8 + k * 0.33, 1.0) * T * 0.2)
				cv.draw_circle(bx, 0.9, Color(0.7, 0.95, 1.0, 0.8 * lt))
		"ENGINES":
			# two turbines spinning, hot glow at the back wall
			cv.draw_rect(Rect2(Vector2(back_x - (T * 0.3 if nose > 0.0 else 0.0), rr.position.y + T * 0.2), Vector2(T * 0.3, rr.size.y - T * 0.4)),
				Color(1.0, 0.5, 0.15, (0.35 + 0.2 * sin(t * 7.0)) * lt))
			for k in 2:
				var tp := Vector2(back_x + nose * T * 1.0, rr.position.y + rr.size.y * (0.28 + 0.44 * k))
				cv.draw_circle(tp + Vector2(1, 1.5), T * 0.55, Color(0, 0, 0, 0.35))
				cv.draw_circle(tp, T * 0.55, MIDS)
				cv.draw_circle(tp, T * 0.45, DARKS)
				for j in 6:
					var an := t * 9.0 * lt + j * TAU / 6.0 + k
					cv.draw_line(tp, tp + Vector2(cos(an), sin(an)) * T * 0.42, STEEL, 1.5)
				cv.draw_circle(tp, T * 0.12, Color(1.0, 0.6, 0.2, 0.9 * lt + 0.1))
				cv.draw_line(tp + Vector2(nose * T * 0.55, 0), tp + Vector2(nose * T * 1.1, 0), STEEL, 2.0)
		"REACTOR":
			# a glowing core in a containment ring, hazard stripes round it
			var rad := T * 0.85
			for k in 16:
				var an := k * TAU / 16.0
				cv.draw_arc(c, rad + T * 0.12, an, an + TAU / 32.0, 3, Color(0.95, 0.8, 0.2, 0.8) if k % 2 == 0 else Color(0.1, 0.1, 0.1, 0.8), T * 0.14)
			cv.draw_circle(c, rad, DARKS)
			cv.draw_circle(c, rad * 0.75, MIDS)
			var pulse := 0.75 + 0.25 * sin(t * 4.0)
			cv.draw_circle(c, rad * 0.5, Color(0.2, 0.9, 0.6, 0.6 * lt * pulse + 0.1))
			cv.draw_circle(c, rad * 0.28, Color(0.8, 1.0, 0.9, 0.9 * lt * pulse + 0.1))
			for k in 3:
				var an := t * 1.5 + k * TAU / 3.0
				cv.draw_arc(c, rad * 0.62, an, an + 0.8, 6, Color(0.6, 1.0, 0.85, 0.7 * lt), 1.2)
		"LAB":
			# benches along two walls with flasks and a microscope
			var bench := Rect2(rr.position + Vector2(T * 0.15, T * 0.15), Vector2(rr.size.x - T * 0.3, T * 0.45))
			_box(cv, bench, Color(0.7, 0.72, 0.74))
			var cols := [Color(0.3, 0.9, 0.5), Color(0.9, 0.4, 0.8), Color(0.3, 0.6, 1.0), Color(1.0, 0.8, 0.3)]
			for k in 5:
				var fp := bench.position + Vector2(T * 0.3 + k * (bench.size.x - T * 0.6) / 4.0, bench.size.y * 0.5)
				cv.draw_circle(fp, T * 0.1, cols[k % 4])
				cv.draw_circle(fp + Vector2(-0.6, -0.6), T * 0.04, Color(1, 1, 1, 0.8))
			var mp := Vector2(c.x, rr.end.y - T * 0.6)
			_box(cv, Rect2(mp - Vector2(T * 0.5, T * 0.3), Vector2(T, T * 0.6)), Color(0.65, 0.67, 0.7))
			cv.draw_circle(mp, T * 0.16, DARKS)
			_screen(cv, Rect2(mp + Vector2(T * 0.2, -T * 0.2), Vector2(T * 0.25, T * 0.4)), Color(0.4, 1.0, 0.6), t, lt)
		"QUARTERS":
			# bunks with pillows and blankets, lockers on the end wall
			var nb := maxi(2, int(rr.size.y / (T * 0.9)))
			for k in nb:
				var by := rr.position.y + T * 0.2 + k * (rr.size.y - T * 0.4) / nb
				var bed := Rect2(Vector2(rr.position.x + T * 0.2, by), Vector2(rr.size.x * 0.55, (rr.size.y - T * 0.4) / nb - T * 0.15))
				_box(cv, bed, Color(0.35, 0.45, 0.6))
				cv.draw_rect(Rect2(bed.position + Vector2(1, 1), Vector2(T * 0.35, bed.size.y - 2)), Color(0.9, 0.9, 0.86))
				cv.draw_line(bed.position + Vector2(bed.size.x * 0.55, 1), bed.position + Vector2(bed.size.x * 0.55, bed.size.y - 1), Color(0.25, 0.32, 0.45), 1.0)
			for k in 3:
				_box(cv, Rect2(Vector2(rr.end.x - T * 0.55, rr.position.y + T * 0.2 + k * T * 0.6), Vector2(T * 0.4, T * 0.5)), Color(0.45, 0.5, 0.55))
		"MEDBAY":
			# two beds with scanners and a green cross on the floor
			for k in 2:
				var bp := Vector2(rr.position.x + rr.size.x * (0.3 + 0.4 * k), c.y)
				var bed := Rect2(bp - Vector2(T * 0.3, T * 0.65), Vector2(T * 0.6, T * 1.3))
				_box(cv, bed, Color(0.88, 0.9, 0.9))
				cv.draw_rect(Rect2(bed.position + Vector2(1, 1), Vector2(bed.size.x - 2, T * 0.3)), Color(0.75, 0.85, 0.95))
				cv.draw_arc(bp, T * 0.5, -PI * 0.15, PI * 1.15, 12, Color(0.3, 1.0, 0.6, (0.4 + 0.3 * sin(t * 2.0 + k)) * lt), 1.0)
		"COMMS":
			# a console bank and a rotating antenna dish
			var dp := Vector2(back_x + nose * T * 0.8, c.y)
			cv.draw_circle(dp + Vector2(1, 1.5), T * 0.5, Color(0, 0, 0, 0.35))
			cv.draw_circle(dp, T * 0.5, Color(0.72, 0.74, 0.78))
			var an := t * 0.8
			cv.draw_line(dp, dp + Vector2(cos(an), sin(an)) * T * 0.55, DARKS, 2.0)
			cv.draw_circle(dp + Vector2(cos(an), sin(an)) * T * 0.55, 1.2, Color(1.0, 0.3, 0.3, lt))
			for k in 3:
				var sr := Rect2(Vector2(front_x - nose * T * 0.5 - T * 0.2, rr.position.y + T * 0.25 + k * T * 0.55), Vector2(T * 0.4, T * 0.4))
				_screen(cv, sr, Color(0.95, 0.75, 0.3), t + k, lt)
		_:
			pass
