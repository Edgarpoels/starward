extends RefCounted
## Drawn mineral samples, refined products and periodic-table tiles for the Trade Depot.
## Procedural placeholders until the painted Gemini samples arrive (prompts in docs/depot-comms-art-prompts.md).
## Every function draws onto any CanvasItem inside the given rect.

const Data = preload("res://src/sim/Data.gd")
const LIGHT := Vector2(-0.6, -0.8)

const FAMILY := {
	"nonmetal": Color("#4f9fd0"), "transition": Color("#d08a5a"), "alkaline": Color("#d2b04a"),
	"metalloid": Color("#6fb884"), "lanthanide": Color("#b783d6"), "noble": Color("#d070a8"),
}

static var _info := {}

static func info() -> Dictionary:
	if _info.is_empty():
		_info = Data.load_json("res://src/data/minerals_info.json")
	return _info

static func ore(id: String) -> Dictionary:
	return info().get("ores", {}).get(id, {})

static func product(id: String) -> Dictionary:
	return info().get("products", {}).get(id, {})

# --- the periodic-table tile ----------------------------------------------------

static func family_of(sym: String) -> String:
	if sym in ["H", "C", "N", "O", "S"]:
		return "nonmetal"
	if sym in ["Si", "B"]:
		return "metalloid"
	if sym in ["Mg", "Ca"]:
		return "alkaline"
	if sym in ["Nd", "Ce", "La"]:
		return "lanthanide"
	return "transition"

static func tile(ci: CanvasItem, font: Font, r: Rect2, sym: String, z: int, ar: float, el_name: String, family: String) -> void:
	var c: Color = FAMILY.get(family, Color("#8a9a8a"))
	var small := r.size.y < 40.0
	ci.draw_rect(r.grow(1.0), Color(0, 0, 0, 0.5))
	ci.draw_rect(r, c.darkened(0.55))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.5)), Color(c.darkened(0.35), 0.6))
	ci.draw_rect(r, c, false, 1.0 if small else 1.5)
	var zs := 5 if small else 7
	ci.draw_string(font, r.position + Vector2(2 if small else 4, zs + 1), str(z) if z > 0 else "", HORIZONTAL_ALIGNMENT_LEFT, -1, zs, Color(1, 1, 1, 0.9))
	var fs := int(r.size.y * (0.38 if small else 0.42))
	ci.draw_string(font, r.position + Vector2(0, r.size.y * (0.66 if small else 0.58)), sym, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color.WHITE)
	if not small and el_name != "":
		ci.draw_string(font, r.position + Vector2(0, r.size.y - 12), el_name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 6, Color(1, 1, 1, 0.85))
	ci.draw_string(font, r.position + Vector2(0, r.size.y - (1 if small else 3)), "" if z <= 0 else ("%.2f" % ar if ar < 100.0 else "%.1f" % ar), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 4 if small else 6, c.lightened(0.5))

# --- small helpers ----------------------------------------------------------------

static func _rng(key: String) -> RandomNumberGenerator:
	var g := RandomNumberGenerator.new()
	g.seed = hash(key)
	return g

static func _blob(c: Vector2, rx: float, ry: float, n: int, jitter: float, g: RandomNumberGenerator) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n) + g.randf_range(-0.15, 0.15)
		var k := 1.0 + g.randf_range(-jitter, jitter)
		pts.append(c + Vector2(cos(a) * rx * k, sin(a) * ry * k))
	return pts

## a faceted lump: each wedge from the middle is shaded by how much it faces the light
static func _facets(ci: CanvasItem, c: Vector2, pts: PackedVector2Array, col: Color, contrast := 0.45) -> void:
	# a bevelled lump: an outer ring of faces shaded by the way each faces the light, a flatter top
	ci.draw_colored_polygon(pts, col)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(c + (p - c) * 0.6 + Vector2(-1.0, -1.5))
	for i in pts.size():
		var j := (i + 1) % pts.size()
		var mid := ((pts[i] + pts[j]) * 0.5 - c).normalized()
		var lit := mid.dot(LIGHT.normalized())
		var shade := col.lightened(lit * contrast) if lit > 0.0 else col.darkened(-lit * contrast * 1.2)
		ci.draw_colored_polygon(PackedVector2Array([pts[i], pts[j], inner[j], inner[i]]), shade)
	ci.draw_colored_polygon(inner, col.lightened(0.12))
	var hi := PackedVector2Array()
	for p in inner:
		hi.append(c + (p - c) * 0.45 + Vector2(-2.0, -2.5))
	ci.draw_colored_polygon(hi, Color(col.lightened(0.3), 0.6))
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_polyline(outline, col.darkened(0.6), 1.0, true)

static func _shrink(pts: PackedVector2Array, c: Vector2, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + (p - c) * k + Vector2(-1.5, -1.5))
	return out

static func _shadow(ci: CanvasItem, r: Rect2) -> void:
	var c := Vector2(r.get_center().x, r.end.y - r.size.y * 0.1)
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(c + Vector2(cos(a) * r.size.x * 0.42, sin(a) * r.size.y * 0.07))
	ci.draw_colored_polygon(pts, Color(0, 0, 0, 0.35))

# --- painted samples (Gemini sheets B1 and B2, cut by tools/depot_art/cut_sheets.py) ---------

static var _painted := {}

## the painted picture of an ore or product, or null when there is none (then it is drawn by hand)
static func painted(kind: String, id: String) -> Texture2D:
	var key := "%s_%s" % [kind, id]
	if not _painted.has(key):
		var path := "res://assets/depot/%s.png" % key
		_painted[key] = load(path) if ResourceLoader.exists(path) else null
	return _painted[key]

static func _draw_fit(ci: CanvasItem, r: Rect2, tex: Texture2D) -> void:
	var side := minf(r.size.x, r.size.y) * 1.08
	ci.draw_texture_rect(tex, Rect2(r.get_center() - Vector2(side, side) * 0.5, Vector2(side, side)), false)

# --- ore samples -------------------------------------------------------------------

static func draw_ore(ci: CanvasItem, r: Rect2, id: String, col: Color, t := 0.0) -> void:
	var tex := painted("ore", id)
	if tex != null:
		_draw_fit(ci, r, tex)
		return
	var look: String = ore(id).get("look", "rock")
	var g := _rng(id)
	var c := r.get_center()
	var rx := r.size.x * 0.4
	var ry := r.size.y * 0.36
	_shadow(ci, r)
	match look:
		"rock":
			var pts := _blob(c, rx, ry, 9, 0.22, g)
			_facets(ci, c, pts, col)
			for i in 7:
				var sp := c + Vector2(g.randf_range(-rx, rx) * 0.6, g.randf_range(-ry, ry) * 0.6)
				ci.draw_circle(sp, maxf(0.6, r.size.x * 0.018), col.darkened(0.45) if i % 2 == 0 else col.lightened(0.35))
		"crystal":
			var base := _blob(c + Vector2(0, ry * 0.35), rx, ry * 0.6, 8, 0.2, g)
			_facets(ci, c + Vector2(0, ry * 0.35), base, col.darkened(0.35), 0.3)
			for i in 4:
				var bx := c.x + (float(i) - 1.5) * rx * 0.42 + g.randf_range(-2, 2)
				var h := ry * g.randf_range(1.0, 1.6)
				var w := rx * 0.22
				var tilt := (float(i) - 1.5) * 0.22
				_prism(ci, Vector2(bx, c.y + ry * 0.4), w, h, tilt, col)
		"ice":
			for i in 3:
				var cc := c + Vector2((float(i) - 1.0) * rx * 0.55, g.randf_range(-ry, ry) * 0.25 + (ry * 0.2 if i != 1 else -ry * 0.1))
				var pts := _blob(cc, rx * 0.5, ry * 0.62, 6, 0.18, g)
				ci.draw_colored_polygon(pts, Color(col.darkened(0.15), 0.85))
				ci.draw_colored_polygon(_shrink(pts, cc, 0.6), Color(col.lightened(0.4), 0.7))
				var outline := pts.duplicate()
				outline.append(pts[0])
				ci.draw_polyline(outline, Color(1, 1, 1, 0.8), 1.0, true)
				ci.draw_line(cc + Vector2(-rx * 0.25, -ry * 0.3), cc + Vector2(-rx * 0.05, -ry * 0.42), Color(1, 1, 1, 0.9), 1.0)
				ci.draw_circle(cc + Vector2(rx * 0.1, ry * 0.15), 1.0, Color(1, 1, 1, 0.6))
		"metal":
			var pts := _blob(c, rx, ry * 0.85, 14, 0.12, g)
			ci.draw_colored_polygon(pts, col.darkened(0.35))
			ci.draw_colored_polygon(_shrink(pts, c, 0.75), col)
			ci.draw_colored_polygon(_shrink(pts, c + Vector2(-rx * 0.2, -ry * 0.25), 0.35), col.lightened(0.45))
			ci.draw_circle(c + Vector2(-rx * 0.35, -ry * 0.35), r.size.x * 0.05, Color(1, 1, 1, 0.85))
			for i in 4:
				ci.draw_circle(c + Vector2(g.randf_range(-rx, rx) * 0.6, g.randf_range(0, ry) * 0.6), r.size.x * 0.025, col.darkened(0.55))
		"powder":
			var pts := PackedVector2Array()
			for i in 13:
				var a := PI + PI * float(i) / 12.0
				pts.append(c + Vector2(cos(a) * rx, ry * 0.5 + sin(a) * ry * 1.1))
			ci.draw_colored_polygon(pts, col.darkened(0.2))
			ci.draw_colored_polygon(_shrink(pts, c + Vector2(0, ry * 0.5), 0.7), col)
			ci.draw_colored_polygon(_shrink(pts, c + Vector2(-rx * 0.1, ry * 0.2), 0.35), col.lightened(0.3))
			for i in 18:
				var gp := c + Vector2(g.randf_range(-rx, rx) * 0.85, g.randf_range(-ry * 0.3, ry * 0.5))
				ci.draw_circle(gp, 0.7, col.lightened(0.4) if i % 3 else col.darkened(0.4))
		"gem":
			var top := c + Vector2(0, -ry)
			var bot := c + Vector2(0, ry)
			var l := c + Vector2(-rx * 0.8, -ry * 0.2)
			var rr := c + Vector2(rx * 0.8, -ry * 0.2)
			var m := c + Vector2(rx * 0.1, -ry * 0.25)
			ci.draw_colored_polygon(PackedVector2Array([top, l, m]), col.lightened(0.2))
			ci.draw_colored_polygon(PackedVector2Array([top, m, rr]), col.darkened(0.15))
			ci.draw_colored_polygon(PackedVector2Array([l, bot, m]), col.darkened(0.3))
			ci.draw_colored_polygon(PackedVector2Array([m, bot, rr]), Color("#9fb8d8"))
			ci.draw_polyline(PackedVector2Array([top, l, bot, rr, top]), Color("#ffffff"), 1.0, true)
			var sp := c + Vector2(-rx * 0.35, -ry * 0.5)
			var s := 3.0 + 1.5 * sin(t * 4.0)
			ci.draw_line(sp - Vector2(s, 0), sp + Vector2(s, 0), Color.WHITE, 1.0)
			ci.draw_line(sp - Vector2(0, s), sp + Vector2(0, s), Color.WHITE, 1.0)
		"liquid":
			_flask(ci, r, col, t)

static func _prism(ci: CanvasItem, foot: Vector2, w: float, h: float, tilt: float, col: Color) -> void:
	var up := Vector2(sin(tilt), -cos(tilt))
	var side := Vector2(cos(tilt), sin(tilt))
	var a := foot - side * w
	var b := foot
	var d := foot + side * w
	var tip := foot + up * (h + w * 0.8)
	var a2 := a + up * h
	var b2 := b + up * h
	var d2 := d + up * h
	ci.draw_colored_polygon(PackedVector2Array([a, b, b2, a2]), col.lightened(0.25))
	ci.draw_colored_polygon(PackedVector2Array([b, d, d2, b2]), col.darkened(0.3))
	ci.draw_colored_polygon(PackedVector2Array([a2, b2, tip]), col.lightened(0.5))
	ci.draw_colored_polygon(PackedVector2Array([b2, d2, tip]), col.darkened(0.05))
	ci.draw_polyline(PackedVector2Array([a, a2, tip, d2, d]), col.darkened(0.6), 1.0, true)

static func _flask(ci: CanvasItem, r: Rect2, col: Color, t: float) -> void:
	var c := r.get_center() + Vector2(0, r.size.y * 0.1)
	var rad := minf(r.size.x, r.size.y) * 0.3
	var neck := Rect2(c.x - rad * 0.3, c.y - rad * 2.1, rad * 0.6, rad * 1.3)
	ci.draw_rect(neck, Color(0.8, 0.9, 1.0, 0.25))
	ci.draw_circle(c, rad, Color(0.8, 0.9, 1.0, 0.25))
	# liquid: the lower part of the bulb
	var pts := PackedVector2Array()
	for i in 13:
		var a := -0.25 + (PI + 0.5) * float(i) / 12.0
		pts.append(c + Vector2(cos(a), sin(a)) * rad * 0.92)
	ci.draw_colored_polygon(pts, Color(col, 0.9))
	ci.draw_line(pts[0], pts[pts.size() - 1], col.lightened(0.4), 1.0)
	for i in 3:
		var ph := fmod(t * 0.7 + i * 0.33, 1.0)
		ci.draw_circle(c + Vector2((i - 1) * rad * 0.35, rad * 0.7 - ph * rad * 0.9), 1.0, Color(1, 1, 1, 0.6 * (1.0 - ph)))
	ci.draw_arc(c, rad, -PI * 0.5 + 0.35, PI * 1.5 - 0.35, 24, Color(1, 1, 1, 0.7), 1.0, true)
	ci.draw_line(neck.position, neck.position + Vector2(0, neck.size.y), Color(1, 1, 1, 0.7), 1.0)
	ci.draw_line(neck.position + Vector2(neck.size.x, 0), neck.end, Color(1, 1, 1, 0.7), 1.0)
	ci.draw_arc(c + Vector2(-rad * 0.35, -rad * 0.3), rad * 0.45, PI * 1.05, PI * 1.45, 6, Color(1, 1, 1, 0.8), 1.0)

# --- refined products ------------------------------------------------------------------

static func draw_product(ci: CanvasItem, r: Rect2, id: String, t := 0.0, count := 3) -> void:
	var tex := painted("product", id)
	if tex != null:
		_draw_fit(ci, r, tex)
		return
	var p := product(id)
	var col := Color(String(p.get("colour", "#9aa2ab")))
	var look: String = p.get("look", "ingot")
	var c := r.get_center()
	_shadow(ci, r)
	match look:
		"ingot":
			var w := r.size.x * 0.5
			var h := r.size.y * 0.22
			var spots := [Vector2(-0.27, 0.25), Vector2(0.27, 0.25), Vector2(0, -0.05), Vector2(-0.27, -0.35), Vector2(0.27, -0.35), Vector2(0, -0.65)]
			for i in clampi(count, 1, spots.size()):
				ingot(ci, c + Vector2(spots[i].x * r.size.x, spots[i].y * r.size.y * 0.55), w, h, col)
		"plate":
			for i in clampi(count + 1, 2, 6):
				var y := c.y + r.size.y * 0.25 - i * r.size.y * 0.09
				var pts := PackedVector2Array([Vector2(c.x - r.size.x * 0.4, y), Vector2(c.x + r.size.x * 0.3, y),
					Vector2(c.x + r.size.x * 0.42, y - r.size.y * 0.1), Vector2(c.x - r.size.x * 0.28, y - r.size.y * 0.1)])
				ci.draw_colored_polygon(pts, col.lightened(0.15 if i % 2 else 0.0))
				ci.draw_rect(Rect2(pts[0], Vector2(r.size.x * 0.7, r.size.y * 0.04)), col.darkened(0.4))
		"magnet":
			for i in clampi(count + 1, 2, 5):
				var cc := c + Vector2((i - 2) * r.size.x * 0.17, r.size.y * 0.12)
				var rad := r.size.x * 0.1
				ci.draw_rect(Rect2(cc.x - rad, cc.y - rad * 1.4, rad * 2, rad * 1.4), col.darkened(0.25))
				ci.draw_circle(cc - Vector2(0, rad * 1.4), rad, col.lightened(0.25))
				ci.draw_circle(cc, rad, col.darkened(0.4))
				ci.draw_string(ThemeDB.fallback_font, cc + Vector2(-rad, -rad * 1.0), "N", HORIZONTAL_ALIGNMENT_CENTER, rad * 2, 5, Color("#d9534f"))
		"drum":
			var w := r.size.x * 0.42
			var h := r.size.y * 0.62
			var rr := Rect2(c.x - w * 0.5, c.y - h * 0.5, w, h)
			ci.draw_rect(rr, col.darkened(0.2))
			ci.draw_rect(Rect2(rr.position, Vector2(w * 0.3, h)), col.lightened(0.15))
			ci.draw_rect(Rect2(rr.position.x, rr.position.y + h * 0.35, w, h * 0.22), Color("#1d2b22"))
			ci.draw_string(ThemeDB.fallback_font, Vector2(rr.position.x, rr.position.y + h * 0.53), "H₂SO₄", HORIZONTAL_ALIGNMENT_CENTER, w, 6, col.lightened(0.3))
			for yy in [rr.position.y, rr.end.y]:
				ci.draw_line(Vector2(rr.position.x - 1, yy), Vector2(rr.end.x + 1, yy), col.darkened(0.55), 2.0)
		"lens":
			var rad := minf(r.size.x, r.size.y) * 0.32
			ci.draw_circle(c, rad + 2, Color("#c9a227"))
			ci.draw_circle(c, rad, Color(col, 0.55))
			ci.draw_arc(c + Vector2(-rad * 0.2, -rad * 0.2), rad * 0.6, PI * 1.0, PI * 1.5, 8, Color.WHITE, 1.5)
			var s := 2.5 + 1.5 * sin(t * 3.0)
			ci.draw_line(c + Vector2(rad * 0.3 - s, rad * 0.2), c + Vector2(rad * 0.3 + s, rad * 0.2), Color.WHITE, 1.0)
		"pane":
			var pts := PackedVector2Array([c + Vector2(-r.size.x * 0.3, r.size.y * 0.3), c + Vector2(r.size.x * 0.15, r.size.y * 0.3),
				c + Vector2(r.size.x * 0.32, -r.size.y * 0.32), c + Vector2(-r.size.x * 0.13, -r.size.y * 0.32)])
			ci.draw_colored_polygon(pts, Color(col, 0.45))
			var o := pts.duplicate()
			o.append(pts[0])
			ci.draw_polyline(o, col.lightened(0.5), 1.0, true)
			ci.draw_line(pts[3].lerp(pts[0], 0.2) + Vector2(4, 0), pts[3].lerp(pts[2], 0.6) + Vector2(0, 6), Color(1, 1, 1, 0.7), 1.0)
		"gauze":
			var rr := Rect2(c - r.size * Vector2(0.28, 0.25), r.size * Vector2(0.56, 0.5))
			ci.draw_rect(rr, Color(col, 0.15))
			var n := 7
			for i in n + 1:
				var f := float(i) / n
				ci.draw_line(Vector2(rr.position.x + rr.size.x * f, rr.position.y), Vector2(rr.position.x + rr.size.x * f, rr.end.y), col.darkened(0.1), 1.0)
				ci.draw_line(Vector2(rr.position.x, rr.position.y + rr.size.y * f), Vector2(rr.end.x, rr.position.y + rr.size.y * f), col.darkened(0.1), 1.0)
			ci.draw_rect(rr, Color("#c9a227"), false, 1.0)
		"tank":
			var w := r.size.x * 0.66
			var h := r.size.y * 0.36
			var rr := Rect2(c.x - w * 0.5, c.y - h * 0.5, w, h)
			ci.draw_rect(rr, Color("#d8dde4"))
			ci.draw_circle(Vector2(rr.position.x, c.y), h * 0.5, Color("#b8bec8"))
			ci.draw_circle(Vector2(rr.end.x, c.y), h * 0.5, Color("#e8ecf2"))
			ci.draw_rect(Rect2(rr.position.x + w * 0.1, rr.position.y + h * 0.3, w * 0.8, h * 0.4), col.darkened(0.2))
			ci.draw_string(ThemeDB.fallback_font, Vector2(rr.position.x, c.y + 3), "H₂ + O₂", HORIZONTAL_ALIGNMENT_CENTER, w, 6, Color.WHITE)

static func ingot(ci: CanvasItem, c: Vector2, w: float, h: float, col: Color) -> void:
	var top := PackedVector2Array([c + Vector2(-w * 0.38, -h * 0.5), c + Vector2(w * 0.38, -h * 0.5), c + Vector2(w * 0.3, -h * 0.85), c + Vector2(-w * 0.3, -h * 0.85)])
	var front := PackedVector2Array([c + Vector2(-w * 0.5, h * 0.5), c + Vector2(w * 0.5, h * 0.5), c + Vector2(w * 0.38, -h * 0.5), c + Vector2(-w * 0.38, -h * 0.5)])
	ci.draw_colored_polygon(front, col)
	ci.draw_colored_polygon(top, col.lightened(0.35))
	ci.draw_line(front[0], front[1], col.darkened(0.5), 1.0)
	ci.draw_line(c + Vector2(-w * 0.3, -h * 0.1), c + Vector2(w * 0.1, -h * 0.1), Color(1, 1, 1, 0.45), 1.0)

## an icon for anything in the stores or a recipe: a refined material or a whole ore
static func draw_material(ci: CanvasItem, r: Rect2, id: String, t := 0.0, count := 1) -> void:
	if not product(id).is_empty():
		draw_product(ci, r, id, t, count)
	else:
		draw_ore(ci, r, id, ore_colour(id), t)

static var _min := {}

static func ore_colour(id: String) -> Color:
	if _min.is_empty():
		_min = Data.load_json("res://src/data/elements.json").get("minerals", {})
	return Color(String(_min.get(id, {}).get("colour", "#888888")))
