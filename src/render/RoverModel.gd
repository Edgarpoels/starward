extends RefCounted
## The Terrain Vehicle drawn as a small 3D model of shaded boxes and wheels,
## so it can turn to any heading, tilt with the ground, bounce on its springs,
## spin its wheels and unfold its drill arm. Faces are sorted back to front.
##
## Local frame: x forward, y left, z up (metres). proj turns a world Vector3
## (x, y on the ground, z up) into a screen point.

const LIGHT := Vector3(-0.55, -0.25, 0.8)
const VIEW := Vector3(0.577, 0.577, 0.577)     # towards the isometric camera

var faces: Array = []       # {pts: PackedVector2Array, col, d}
var origin := Vector3.ZERO
var fx := Vector3.RIGHT
var fy := Vector3.UP
var fz := Vector3.BACK
var S := 2.4                # drawn bigger than life so it reads on screen
var proj: Callable
var tip_screen := Vector2.ZERO
var muzzle := Vector3.ZERO
var jet_pts: Array = []

func _w(l: Vector3) -> Vector3:
	return origin + (fx * l.x + fy * l.y + fz * l.z) * S

func _face(ws: Array, col: Color) -> void:
	var w0: Vector3 = ws[0]
	var n: Vector3 = (Vector3(ws[1]) - w0).cross(Vector3(ws[2]) - w0)
	if n.length_squared() < 1e-9:
		return
	n = n.normalized()
	if n.dot(VIEW) <= 0.0:
		return
	var sh := 0.5 + 0.55 * maxf(n.dot(LIGHT.normalized()), 0.0)
	var pts := PackedVector2Array()
	var d := 0.0
	for p in ws:
		pts.append(proj.call(p))
		d += p.x + p.y + p.z
	var area := 0.0
	for k in pts.size():
		var q0: Vector2 = pts[k]
		var q1: Vector2 = pts[(k + 1) % pts.size()]
		area += q0.x * q1.y - q1.x * q0.y
	if absf(area) < 1.0:
		return               # edge-on: nothing to draw
	faces.append({"pts": pts, "col": Color(col.r * sh, col.g * sh, col.b * sh, col.a), "d": d / ws.size()})

func box(c: Vector3, size: Vector3, col: Color, ax := Vector3.RIGHT, ay := Vector3.UP, az := Vector3.BACK, front := Color(0, 0, 0, 0)) -> void:
	# a box centred on c (local), with its own local axes (for arm segments)
	var h := size * 0.5
	var cs := []
	for k in 8:
		var sx := 1.0 if k & 1 else -1.0
		var sy := 1.0 if k & 2 else -1.0
		var sz := 1.0 if k & 4 else -1.0
		cs.append(_w(c + ax * h.x * sx + ay * h.y * sy + az * h.z * sz))
	# outward winding (so the cross product points out of the box)
	_face([cs[1], cs[3], cs[7], cs[5]], front if front.a > 0.0 else col)   # +x (front)
	_face([cs[0], cs[4], cs[6], cs[2]], col)   # -x
	_face([cs[2], cs[6], cs[7], cs[3]], col)   # +y
	_face([cs[0], cs[1], cs[5], cs[4]], col)   # -y
	_face([cs[4], cs[5], cs[7], cs[6]], col.lightened(0.08))   # +z top
	_face([cs[0], cs[2], cs[3], cs[1]], col)   # -z

func wheel(c: Vector3, r: float, w: float, spin: float, col: Color) -> void:
	# an 8-sided wheel turning about the local y axis; tread blocks alternate colour so it visibly rolls
	var n := 10
	var rim_l := []
	var rim_r := []
	for k in n:
		var a := spin + k * TAU / n
		var off := Vector3(cos(a) * r, 0, sin(a) * r)
		rim_l.append(_w(c + off + Vector3(0, w * 0.5, 0)))
		rim_r.append(_w(c + off - Vector3(0, w * 0.5, 0)))
	for k in n:
		var k2 := (k + 1) % n
		_face([rim_r[k], rim_l[k], rim_l[k2], rim_r[k2]], col if k % 2 == 0 else col.darkened(0.45))
	var cap_l := []
	var cap_r := []
	for k in n:
		cap_l.append(rim_l[n - 1 - k])
		cap_r.append(rim_r[k])
	_face(cap_l, Color(0.62, 0.62, 0.6))
	_face(cap_r, Color(0.62, 0.62, 0.6))

func build(pos: Vector3, heading: float, normal: Vector3, st: Dictionary, p: Callable) -> void:
	# st: spin, wheel_dz [6], arm (0..1), drill (angle), load (0..1), jets (bool), weapon, aim (rad), tracks, floats, laser_on
	faces.clear()
	jet_pts.clear()
	proj = p
	origin = pos
	var f := Vector3(cos(heading), sin(heading), 0.0)
	fz = normal.normalized()
	fx = (f - fz * f.dot(fz)).normalized()
	fy = fz.cross(fx)
	var white := Color(0.88, 0.87, 0.82)
	var gold := Color(0.85, 0.66, 0.26)
	var dark := Color(0.2, 0.21, 0.23)
	var tyre := Color(0.17, 0.17, 0.18)
	var dz: Array = st.get("wheel_dz", [0, 0, 0, 0, 0, 0])
	# wheels or tracks
	var xs := [1.15, 0.0, -1.15]
	if st.get("tracks", false):
		for side in [-1.0, 1.0]:
			box(Vector3(0, 1.1 * side, 0.45), Vector3(3.3, 0.42, 0.8), tyre)
			for k in 5:   # moving lugs along the top of the track
				var lx := fposmod(float(st["spin"]) * 0.45 + k * 0.66, 3.3) - 1.65
				box(Vector3(lx, 1.1 * side, 0.87), Vector3(0.12, 0.44, 0.05), Color(0.32, 0.32, 0.33))
	else:
		for i in 3:
			for side in [-1.0, 1.0]:
				var k: int = i * 2 + (0 if side > 0.0 else 1)
				wheel(Vector3(xs[i], 1.1 * side, 0.45 + float(dz[k])), 0.45, 0.36, float(st["spin"]), tyre)
				box(Vector3(xs[i], 0.95 * side, 0.62 + float(dz[k]) * 0.5), Vector3(0.12, 0.3, 0.12), dark)   # suspension leg
	if st.get("floats", false):
		for side in [-1.0, 1.0]:
			box(Vector3(0.1, 1.45 * side, 0.85), Vector3(2.8, 0.32, 0.32), Color(0.95, 0.5, 0.15))
	# body
	box(Vector3(0, 0, 0.78), Vector3(3.2, 1.9, 0.42), white)
	box(Vector3(0.95, 0, 1.25), Vector3(1.05, 1.5, 0.55), white, Vector3.RIGHT, Vector3.UP, Vector3.BACK, Color(0.18, 0.3, 0.38))
	box(Vector3(1.62, 0.6, 0.85), Vector3(0.08, 0.2, 0.12), Color(1.0, 0.95, 0.6))     # headlights
	box(Vector3(1.62, -0.6, 0.85), Vector3(0.08, 0.2, 0.12), Color(1.0, 0.95, 0.6))
	# ore bin, filling up as you mine
	box(Vector3(-0.85, 0, 1.12), Vector3(1.25, 1.6, 0.3), gold)
	var ld := float(st.get("load", 0.0))
	if ld > 0.02:
		box(Vector3(-0.85, 0, 1.28 + ld * 0.12), Vector3(1.1, 1.45, 0.1 + ld * 0.22), Color(0.45, 0.36, 0.3))
	# solar panel and mast with camera head
	box(Vector3(0.15, 0, 1.58), Vector3(0.7, 2.1, 0.05), Color(0.16, 0.24, 0.5))
	box(Vector3(0.55, 0.62, 1.95), Vector3(0.1, 0.1, 0.9), dark)
	box(Vector3(0.6, 0.62, 2.45), Vector3(0.28, 0.4, 0.2), white, Vector3.RIGHT, Vector3.UP, Vector3.BACK, Color(0.1, 0.1, 0.12))
	# jump jets on the flanks
	for side in [-1.0, 1.0]:
		box(Vector3(-0.15, 1.03 * side, 1.05), Vector3(0.55, 0.22, 0.3), Color(0.55, 0.56, 0.58))
		jet_pts.append(_w(Vector3(-0.15, 1.03 * side, 0.88)))
	# weapon turret on the cab roof
	var wpn := String(st.get("weapon", "stun"))
	var aim := float(st.get("aim", 0.0))
	box(Vector3(0.95, 0, 1.62), Vector3(0.45, 0.45, 0.18), dark)
	var ad := Vector3(cos(aim), sin(aim), 0.0)
	var up := 0.0
	match wpn:
		"mortar": up = 0.9
		"net": up = 0.45
	var bd := (ad + Vector3(0, 0, up)).normalized()
	var bside := Vector3(0, 0, 1).cross(bd).normalized()
	var bup := bd.cross(bside)
	var blen: float = {"stun": 0.8, "mortar": 0.75, "net": 0.6, "laser": 1.0, "sonic": 0.3}.get(wpn, 0.8)
	var bw: float = {"mortar": 0.26, "net": 0.34, "sonic": 0.55}.get(wpn, 0.12)
	var bcol: Color = {"laser": Color(0.75, 0.2, 0.2), "net": Color(0.4, 0.6, 0.4), "sonic": Color(0.75, 0.75, 0.8)}.get(wpn, dark)
	box(Vector3(0.95, 0, 1.75) + bd * blen * 0.5, Vector3(blen, bw, bw), bcol, bd, bside, bup)
	muzzle = _w(Vector3(0.95, 0, 1.75) + bd * blen)
	# drill arm from the back: two segments unfold, the bit spins into the ground
	var a := clampf(float(st.get("arm", 0.0)), 0.0, 1.0)
	var e := a * a * (3.0 - 2.0 * a)
	var piv := Vector3(-1.55, 0, 1.05)
	var d1 := Vector3(1.0, 0, 0.12).normalized().lerp(Vector3(-0.7, 0, 0.35).normalized(), e).normalized()
	var j1 := piv + d1 * 1.25
	var d2 := Vector3(-1.0, 0, 0.0).lerp(Vector3(-0.15, 0, -1.0).normalized(), e).normalized()
	var j2 := j1 + d2 * 1.55 * (0.4 + 0.6 * e)
	_segment(piv, j1, 0.22, Color(0.92, 0.75, 0.3))
	_segment(j1, j2, 0.17, Color(0.6, 0.6, 0.62))
	box(j1, Vector3(0.26, 0.3, 0.26), dark)
	if e > 0.05:
		# drill bit: a cone of alternating stripes that turns with st.drill
		var tip := j2 + d2 * 0.55
		var rr := 0.2
		var dr := float(st.get("drill", 0.0))
		var bs := Vector3(0, 1, 0)
		var bu := d2.cross(bs)
		for k in 6:
			var a0 := dr + k * TAU / 6.0
			var a1 := dr + (k + 1) * TAU / 6.0
			var p0 := j2 + (bs * cos(a0) + bu * sin(a0)) * rr
			var p1 := j2 + (bs * cos(a1) + bu * sin(a1)) * rr
			_face([_w(p0), _w(p1), _w(tip)], Color(0.82, 0.82, 0.86) if k % 2 == 0 else Color(0.35, 0.35, 0.38))
			_face([_w(p1), _w(p0), _w(tip)], Color(0.82, 0.82, 0.86) if k % 2 == 0 else Color(0.35, 0.35, 0.38))
		tip_screen = proj.call(_w(tip))
	faces.sort_custom(func(x, y): return x["d"] < y["d"])

func _segment(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := (b - a)
	var ln := d.length()
	if ln < 0.01:
		return
	d /= ln
	var side := Vector3(0, 1, 0)
	var up := d.cross(side)
	box((a + b) * 0.5, Vector3(ln, w, w), col, d, side, up)

func draw(ci: CanvasItem) -> void:
	for fc in faces:
		ci.draw_colored_polygon(fc["pts"], fc["col"])
		ci.draw_polyline(fc["pts"] + PackedVector2Array([fc["pts"][0]]), Color(0, 0, 0, 0.18), 1.0)
