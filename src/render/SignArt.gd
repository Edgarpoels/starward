extends RefCounted
## Drawing for the Forebear signs and the carvings above them (SignBook.gd), shared by the Speaking Wall door,
## the notebook and the stone slabs in the ruins.

const SignBook = preload("res://src/sim/SignBook.gd")
const COLS := [Color(1.0, 0.78, 0.25), Color(0.4, 0.75, 1.0), Color(1.0, 0.42, 0.38)]
const PLAIN := Color(0.85, 0.82, 0.74)
## strokes on a 0–10 square
const SIGNS := [
	[[[2, 1], [2, 9]], [[2, 3], [8, 5], [2, 7]]], [[[1, 2], [5, 8], [9, 2]], [[5, 8], [5, 3]]], [[[2, 2], [8, 2], [8, 8], [2, 8]], [[5, 2], [5, 5]]],
	[[[1, 5], [4, 2], [6, 8], [9, 5]]], [[[5, 1], [5, 9]], [[1, 4], [9, 4]], [[3, 7], [7, 7]]], [[[2, 9], [2, 2], [8, 2], [8, 6], [5, 6]]],
	[[[5, 1], [9, 5], [5, 9], [1, 5], [5, 1]], [[5, 4], [5, 6]]], [[[1, 2], [9, 2]], [[3, 2], [3, 9]], [[7, 2], [7, 6]]], [[[1, 8], [5, 1], [9, 8]], [[3, 5], [7, 5]]],
	[[[2, 2], [8, 8]], [[8, 2], [2, 8]]], [[[1, 3], [5, 3], [5, 8], [9, 8]], [[8, 2], [8, 4]]], [[[8, 1], [3, 1], [3, 5], [8, 5], [8, 9], [3, 9]]],
	[[[1, 9], [1, 4], [5, 1], [9, 4], [9, 9]]], [[[2, 1], [5, 5], [2, 9]], [[8, 1], [5, 5], [8, 9]], [[5, 5], [9, 5]]]]

static func strokes(g: int) -> Array:
	return SIGNS[SignBook.SHAPE[g]]

static func sign(ci: CanvasItem, g: int, r: Rect2, col: Color, w := 2.0) -> void:
	for l in strokes(g):
		var pts := PackedVector2Array()
		for q in l:
			pts.append(r.position + Vector2(q[0], q[1]) * r.size * 0.1)
		ci.draw_polyline(pts, Color(0, 0, 0, 0.5 * col.a), w * 2.0, true)
		ci.draw_polyline(pts, col, w, true)

## the picture above a row of signs
static func carving(ci: CanvasItem, c: Dictionary, r: Rect2) -> void:
	if bool(c.get("ring", false)):
		var mid := r.get_center() - Vector2(r.size.x * 0.2 if c.has("feeds") else 0.0, 0)
		var rad := r.size.y * (0.26 if c.has("feeds") else 0.4)
		ci.draw_arc(mid, rad, 0, TAU, 32, Color(PLAIN, 0.5), 1.0, true)
		for k in 8:                                    # a ring of machines
			var p := mid + Vector2.from_angle(TAU * k / 8.0) * rad
			ci.draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), PLAIN)
	if c.has("feeds"):
		var y := r.get_center().y
		if c.has("a"):
			_things(ci, c["a"], Rect2(r.position, Vector2(r.size.x * 0.42, r.size.y)), false, 1.5)
		var x0 := r.position.x + r.size.x * 0.48
		for k in 3:                                    # something streaming from one to the other
			ci.draw_line(Vector2(x0, y + (k - 1) * 5.0), Vector2(x0 + r.size.x * 0.13, y + (k - 1) * 2.0), COLS[0], 1.5, true)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x0 + r.size.x * 0.12, y - 5), Vector2(x0 + r.size.x * 0.2, y), Vector2(x0 + r.size.x * 0.12, y + 5)]), COLS[0])
		_things(ci, c["feeds"], Rect2(r.position + Vector2(r.size.x * 0.64, 0), Vector2(r.size.x * 0.36, r.size.y)), false, 1.5)
	elif c.has("a"):
		_things(ci, c["a"], r, bool(c.get("dark", false)), 0.62 if bool(c.get("ring", false)) else 1.0)
	if bool(c.get("home", false)):                     # a little house with a lit door
		var h := r.size.y * 0.15
		var p := Vector2(r.end.x - h * 2.0, r.end.y - h * 0.8)
		ci.draw_rect(Rect2(p - Vector2(h, h), Vector2(h * 2, h * 1.5)), PLAIN)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-h * 1.4, -h), p + Vector2(0, -h * 2.2), p + Vector2(h * 1.4, -h)]), PLAIN)
		ci.draw_rect(Rect2(p + Vector2(-h * 0.35, -h * 0.4), Vector2(h * 0.7, h * 0.9)), COLS[0])

static func _things(ci: CanvasItem, a: Array, r: Rect2, dark: bool, k_size: float) -> void:
	var n := maxi(1, int(a[1]))
	var col: Color = COLS[int(a[2])] if int(a[2]) >= 0 else PLAIN
	if dark:
		col = Color(0.27, 0.26, 0.32)
	for i in n:
		var m := r.get_center() + Vector2((i - (n - 1) * 0.5) * r.size.x * 0.3, 0)
		var h: float = r.size.x * [0.2, 0.13, 0.09][n - 1] * k_size
		if int(a[0]) == 0 or int(a[0]) == 1:
			h = minf(h, r.size.y * 0.27)
		match int(a[0]):
			0:                                        # a sun
				if not dark:
					for k in 8:
						var d := Vector2.from_angle(TAU * k / 8.0)
						ci.draw_line(m + d * h * 1.15, m + d * h * 1.6, col, 1.5, true)
				ci.draw_circle(m, h * 0.9, col)
			1:                                        # a ringed world
				ci.draw_circle(m, h * 0.8, col)
				ci.draw_set_transform(m, -0.35, Vector2(1.0, 0.3))
				ci.draw_arc(Vector2.ZERO, h * 1.45, 0, TAU, 30, col.lightened(0.15 if dark else 0.45), 2.0, true)
				ci.draw_set_transform(Vector2.ZERO)
			2:                                        # a ship
				ci.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -h * 1.5), m + Vector2(h * 0.55, 0), m + Vector2(h * 0.45, h), m + Vector2(-h * 0.45, h), m + Vector2(-h * 0.55, 0)]), col)
				ci.draw_colored_polygon(PackedVector2Array([m + Vector2(h * 0.4, h * 0.2), m + Vector2(h * 1.1, h * 1.3), m + Vector2(h * 0.4, h)]), col.darkened(0.25))
				ci.draw_colored_polygon(PackedVector2Array([m + Vector2(-h * 0.4, h * 0.2), m + Vector2(-h * 1.1, h * 1.3), m + Vector2(-h * 0.4, h)]), col.darkened(0.25))
			_:                                        # a tree
				ci.draw_rect(Rect2(m + Vector2(-h * 0.15, 0), Vector2(h * 0.3, h * 1.4)), col.darkened(0.3))
				for q in [Vector2(0, -0.8), Vector2(-0.6, -0.1), Vector2(0.6, -0.1)]:
					ci.draw_circle(m + q * h, h * 0.62, col)
		if dark:                                      # a cold rim, so it still shows
			ci.draw_arc(m, h * (0.9 if int(a[0]) < 2 else 1.7), 0, TAU, 28, Color(0.6, 0.62, 0.75), 1.2, true)

## a slab's face in 3D: rows of glowing signs, as one mesh in the plane z = 0 facing +z
static func slab_mesh(rows: Array, w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rh := h / rows.size()
	for y in rows.size():
		var n: int = (rows[y] as Array).size()
		var s := minf(rh * 0.8, w / maxf(3.0, n) * 0.8)
		for x in n:
			var o := Vector2((x - (n - 1) * 0.5) * s * 1.25 - s * 0.5, h * 0.5 - (y + 0.5) * rh + s * 0.5)
			for l in strokes(int(rows[y][x])):
				for i in (l as Array).size() - 1:
					var a := o + Vector2(l[i][0], -l[i][1]) * s * 0.1
					var b := o + Vector2(l[i + 1][0], -l[i + 1][1]) * s * 0.1
					var side := (b - a).orthogonal().normalized() * s * 0.055
					var q := [a - side, b - side, b + side, a + side]
					for k in [0, 2, 1, 0, 3, 2]:
						st.set_normal(Vector3(0, 0, 1))
						st.add_vertex(Vector3(q[k].x, q[k].y, 0))
	return st.commit()
