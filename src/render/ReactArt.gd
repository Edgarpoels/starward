extends RefCounted
## A reaction drawn with its atoms: the molecules on the left come apart, every ball flies across, and the same balls
## join up again on the right. Nothing is lost and nothing is new: that is the point of the picture.

const COL := {"H": Color("#f2f6fa"), "C": Color("#55565c"), "N": Color("#6f7dff"), "O": Color("#ff5f4f"), "Mg": Color("#a8d58a"), "Si": Color("#d8b88a"),
	"P": Color("#ff9d3a"), "S": Color("#f0d83a"), "Ti": Color("#b9c2cf"), "Fe": Color("#c9743e"), "Nd": Color("#b783d6"), "Pt": Color("#e8ecf4")}
const RAD := {"H": 0.62, "C": 0.95, "N": 0.9, "O": 0.9}
static var _cache := {}

## the balls of one molecule about its middle, in ball widths: [[symbol, offset]...]
static func molecule(f: Dictionary) -> Array:
	var syms := f.keys()
	var out: Array = []
	if syms.size() == 1:
		var n := int(f[syms[0]])
		for k in n:
			out.append([syms[0], Vector2((k - (n - 1) * 0.5) * 0.95, 0)])
		return out
	# the one with the fewest atoms sits in the middle, the rest go round it (hydrogen outermost)
	var core: String = syms[0]
	for s in syms:
		if int(f[s]) < int(f[core]) or (int(f[s]) == int(f[core]) and (core == "H" or (core == "O" and s != "H"))):
			core = s
	if core == "H":
		core = "O"
	var nc := int(f[core])
	for k in nc:
		out.append([core, Vector2((k - (nc - 1) * 0.5) * 1.2, 0)])
	var rest: Array = []
	for s in syms:
		if s != core:
			for k in int(f[s]): rest.append(s)
	for k in rest.size():
		var a := TAU * k / rest.size() + (0.5 if rest.size() == 2 else -PI * 0.5)
		if rest.size() == 2:
			a = 0.65 if k == 0 else PI - 0.65
			if core == "C": a = 0.0 if k == 0 else PI             # carbon dioxide is straight, water is bent
		out.append([rest[k], Vector2(cos(a) * (1.0 + 0.6 * (nc - 1) + 0.05 * rest.size()), sin(a) * (1.0 + 0.04 * rest.size()))])
	return out

## where every ball of one side stands, in ball widths from the left, copies of one molecule stacked up to `tall` high:
## {balls: [[sym, at]], w, h}
static func lay(side: Array, tall: float) -> Dictionary:
	var balls: Array = []
	var x := 0.0
	var h := 1.0
	for sp in side:
		var m := molecule(sp[1])
		var hw := 0.5
		var hh := 0.5
		for b in m:
			hw = maxf(hw, absf(b[1].x) + 0.75)
			hh = maxf(hh, absf(b[1].y) + 0.75)
		var n := int(sp[0])
		var rows := clampi(int(tall / (hh * 2.0)), 1, n)
		var cols := ceili(float(n) / rows)
		h = maxf(h, rows * hh * 2.0)
		for k in n:
			var c := k / rows
			var in_col := mini(rows, n - c * rows)
			var y := (k % rows - (in_col - 1) * 0.5) * hh * 2.0
			for b in m:
				balls.append([b[0], Vector2(x + hw * (1 + 2 * c), y) + b[1]])
		x += hw * 2.0 * cols + 0.7
	return {"balls": balls, "w": x - 0.7, "h": h}

const GAP := 3.2
## the layout that lets the balls be biggest in this much room
static func plan(r: Dictionary, room: Vector2) -> Dictionary:
	var key := "%s|%d|%d" % [r["eq"], int(room.x), int(room.y)]
	if _cache.has(key):
		return _cache[key]
	var best := {}
	for tall in [1.6, 3.2, 4.8, 6.4, 9.0]:
		var a := lay(r["left"], tall)
		var b := lay(r["right"], tall)
		var u := minf(room.x / (float(a["w"]) + float(b["w"]) + GAP), room.y / maxf(float(a["h"]), float(b["h"])))
		if best.is_empty() or u > float(best["u"]) + 0.01:
			best = {"u": u, "a": a, "b": b}
	# each ball on the left has one of its own kind to become on the right
	var free: Array = best["b"]["balls"].duplicate()
	var pairs: Array = []
	for x in best["a"]["balls"]:
		for k in free.size():
			if free[k][0] == x[0]:
				pairs.append([x[0], x[1], free[k][1]])
				free.remove_at(k)
				break
	best["pairs"] = pairs
	_cache[key] = best
	return best

## k: 0 = before, 1 = after. The equation goes underneath when `words` is on.
static func draw(ci: CanvasItem, font: Font, r: Rect2, react: Dictionary, k: float, t: float, words := true) -> void:
	if String(react.get("eq", "")) == "":
		ci.draw_string(font, r.position + Vector2(4, 9), String(react.get("kind", "")), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 7, Color("#e0b23e"))
		ci.draw_multiline_string(font, r.position + Vector2(4, 18), String(react.get("note", "")), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 6, maxi(2, int((r.size.y - 14) / 8.0)), Color("#d6e4d9"))
		return
	var foot := 11.0 if words else 0.0
	var area := Rect2(r.position + Vector2(4, 2), r.size - Vector2(8, 4 + foot))
	var p := plan(react, area.size)
	var gap := GAP
	var u: float = minf(float(p["u"]), 15.0)
	var total: float = (float(p["a"]["w"]) + float(p["b"]["w"]) + gap) * u
	var y := area.get_center().y
	var x0 := area.get_center().x - total * 0.5
	var x1 := x0 + (float(p["a"]["w"]) + gap) * u
	var ax := x0 + float(p["a"]["w"]) * u + gap * u * 0.5
	ci.draw_line(Vector2(ax - u * 0.9, y), Vector2(ax + u * 0.7, y), Color("#e0b23e"), 1.2, true)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(ax + u * 1.1, y), Vector2(ax + u * 0.4, y - u * 0.45), Vector2(ax + u * 0.4, y + u * 0.45)]), Color("#e0b23e"))
	# faint rings where each ball starts and ends
	for b in p["pairs"]:
		ci.draw_arc(Vector2(x0, y) + b[1] * u, u * 0.42, 0, TAU, 10, Color(1, 1, 1, 0.13), 1.0)
		ci.draw_arc(Vector2(x1, y) + b[2] * u, u * 0.42, 0, TAU, 10, Color(1, 1, 1, 0.13), 1.0)
	var n: int = p["pairs"].size()
	for j in n:
		var b: Array = p["pairs"][j]
		var late := 0.45 * float(j) / maxf(1.0, n - 1)
		var m := smoothstep(late, late + 0.55, k)
		var at: Vector2 = (Vector2(x0, y) + b[1] * u).lerp(Vector2(x1, y) + b[2] * u, m) + Vector2(0, -sin(m * PI) * area.size.y * 0.12)
		at += Vector2(sin(t * 5.0 + j * 1.7), cos(t * 4.3 + j)) * 0.05 * u          # atoms never stand still
		var rad: float = u * 0.56 * float(RAD.get(b[0], 1.0))
		var col: Color = COL.get(b[0], Color("#9ad0c0"))
		ci.draw_circle(at, rad + 0.7, Color(0.03, 0.05, 0.05, 0.9))
		ci.draw_circle(at, rad, col)
		ci.draw_circle(at - Vector2(rad, rad) * 0.3, rad * 0.35, Color(1, 1, 1, 0.5))
		if u >= 7.5:
			ci.draw_string(font, at + Vector2(-rad, rad * 0.42), String(b[0]), HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0, int(maxf(4.0, u * 0.55)), Color(0.05, 0.05, 0.08) if col.get_luminance() > 0.45 else Color.WHITE)
	if words:
		ci.draw_string(font, Vector2(r.position.x, r.end.y - 3.5), String(react["eq"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 9, Color("#efede3"))
