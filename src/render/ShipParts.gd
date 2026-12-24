extends RefCounted
## Bolt-on parts drawn over the painted ship, so upgrades show on the hull.
## Local frame: ship centred on (0, 0), nose up (−y), w × h the sprite size.
## Call inside the same draw transform used for the ship sprite.

const HULL := Color(0.8, 0.82, 0.84)
const DARK := Color(0.28, 0.31, 0.34)
const GREEN := Color(0.24, 0.48, 0.37)
const GOLD := Color(0.72, 0.62, 0.36)
const BLUE := Color(0.45, 0.75, 1.0)

static func classes(modules: Array, table: Dictionary) -> Dictionary:
	var out := {}
	for id in modules:
		var m: Dictionary = table.get(id, {})
		var g: String = m.get("group", "")
		if g != "":
			out[g] = maxi(int(out.get(g, 0)), int(m.get("class", 1)))
	return out

static func draw(ci: CanvasItem, modules: Array, table: Dictionary, w: float, h: float, t: float = 0.0) -> void:
	if GameState.ship != null and GameState.ship.hull_id != "scout":
		return        # the fitted parts are placed for the scout; the cruiser carries hers painted on
	var c := classes(modules, table)
	var u := h / 100.0                                   # one unit = 1% of ship length
	# armour: plating round the rim, thicker per class
	var ar: int = c.get("armour", 0)
	if ar >= 2:
		for k in ar - 1:
			var rr := Vector2(w * 0.47 + k * u * 1.2, h * 0.47 + k * u * 1.2)
			var pts := PackedVector2Array()
			for j in 41:
				var a := TAU * j / 40.0
				pts.append(Vector2(cos(a) * rr.x, sin(a) * rr.y))
			ci.draw_polyline(pts, Color(DARK, 0.55), u * 0.9)
			ci.draw_polyline(pts, Color(HULL, 0.25), u * 0.3)
	# fuel tanks: cylinders along both flanks
	var tk: int = c.get("tank", 0)
	if tk >= 2:
		var tl := h * (0.26 + 0.1 * (tk - 2))
		for sx in [-1.0, 1.0]:
			var r := Rect2(Vector2(sx * w * 0.5 - (u * 7.0 if sx > 0 else 0.0), h * 0.05 - tl * 0.5), Vector2(u * 7.0, tl))
			ci.draw_rect(r, HULL)
			ci.draw_rect(Rect2(r.position + Vector2(u * 1.5, 0), Vector2(u * 1.6, r.size.y)), Color(1, 1, 1, 0.35))
			ci.draw_rect(r, DARK, false, u * 0.6)
			for b in 3:
				var y := r.position.y + r.size.y * (0.2 + 0.3 * b)
				ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), GREEN, u * 0.8)
	# cargo pods: boxes at the rear corners (2 for class 2, 4 for class 3)
	var cg: int = c.get("cargo", 0)
	if cg >= 2:
		var rows := 1 if cg == 2 else 2
		for row in rows:
			for sx in [-1.0, 1.0]:
				var p := Vector2(sx * w * 0.36, h * (0.36 - row * 0.15))
				var r := Rect2(p - Vector2(u * 6.5, u * 5.5), Vector2(u * 13.0, u * 11.0))
				ci.draw_rect(r, Color(0.62, 0.58, 0.48))
				ci.draw_rect(r, DARK, false, u * 0.6)
				ci.draw_line(r.position, r.end, Color(DARK, 0.6), u * 0.4)
				ci.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), Color(DARK, 0.6), u * 0.4)
	# landing engines: extra nozzle bells at the stern
	var en: int = c.get("engine", 1)
	if en >= 2:
		var n := en - 1
		for k in n:
			var x := (k - (n - 1) * 0.5) * u * 9.0
			var top := Vector2(x, h * 0.46)
			ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-u * 2.5, 0), top + Vector2(u * 2.5, 0), top + Vector2(u * 3.8, u * 6.0), top + Vector2(-u * 3.8, u * 6.0)]), DARK)
			ci.draw_line(top + Vector2(-u * 3.8, u * 6.0), top + Vector2(u * 3.8, u * 6.0), Color(1.0, 0.55, 0.25, 0.8), u * 1.0)
	# parachute canister: a small drum at the stern
	if c.has("chute"):
		ci.draw_rect(Rect2(Vector2(-u * 3.0, h * 0.44), Vector2(u * 6.0, u * 4.0)), Color(0.78, 0.5, 0.28))
		ci.draw_rect(Rect2(Vector2(-u * 3.0, h * 0.44), Vector2(u * 6.0, u * 4.0)), DARK, false, u * 0.5)
	# deflector emitters: glowing studs round the hull, more per class
	var df: int = c.get("deflector", 0)
	if df >= 1:
		var n2 := 2 + df * 2
		for k in n2:
			var a := TAU * (k + 0.5) / n2
			var p := Vector2(cos(a) * w * 0.4, sin(a) * h * 0.4)
			ci.draw_circle(p, u * 2.4, DARK)
			ci.draw_circle(p, u * 1.4, Color(BLUE, 0.6 + 0.4 * sin(t * 3.0 + k)))
	# two weapon hardpoints (owner, 18 Dec): 1 on the dorsal nose, 2 amidships; each draws what it holds
	var hp: Array = []
	for id in modules:
		if table.has(id) and String(table[id].get("group", "")) in ["laser", "missile", "cannon"] and hp.size() < 2:
			hp.append(id)
	for k in hp.size():
		var g: String = table[hp[k]]["group"]
		var cl: int = int(table[hp[k]].get("class", 1))
		var base := Vector2(0, -h * 0.3) if k == 0 else Vector2(0, h * 0.02)
		if g in ["laser", "cannon"]:
			# laser turret: barrel grows with class, twin barrels from class 3
			var bl := u * (8.0 + cl * 4.0)
			for sx in ([0.0] if cl < 3 else [-1.0, 1.0]):
				ci.draw_line(base + Vector2(sx * u * 2.0, 0), base + Vector2(sx * u * 2.0, -bl), DARK, u * 2.2)
				ci.draw_line(base + Vector2(sx * u * 2.0, -bl * 0.6), base + Vector2(sx * u * 2.0, -bl), GOLD, u * 1.2)
			ci.draw_circle(base, u * (4.0 + cl * 0.6), DARK)
			ci.draw_circle(base, u * 2.6, GOLD)
		else:
			# missile pod: a block of tubes, one more pair per class
			var n := 1 + cl
			for j in n:
				for sx in [-1.0, 1.0]:
					var p := base + Vector2(sx * (u * 2.0 + j * u * 2.8), u * 1.0)
					ci.draw_rect(Rect2(p - Vector2(u * 1.2, u * 5.0), Vector2(u * 2.4, u * 9.0)), DARK)
					ci.draw_circle(p - Vector2(0, u * 5.0), u * 1.2, Color(0.85, 0.25, 0.2))
		# a small number plate so the player can tell the hardpoints apart
		ci.draw_circle(base + Vector2(u * 7.0, u * 4.0), u * 2.0, Color(DARK, 0.85))
		ci.draw_string(ThemeDB.fallback_font, base + Vector2(u * 6.0, u * 5.2), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(6, int(u * 3.0)), GOLD)
	# scanners and radar: dishes and masts on the nose
	var sc: int = c.get("scanner", 0)
	if sc >= 2:
		var p := Vector2(-w * 0.12, -h * 0.42)
		ci.draw_circle(p, u * (2.5 + sc), HULL)
		ci.draw_arc(p, u * (2.5 + sc), 0, TAU, 18, DARK, u * 0.6)
		ci.draw_line(p, p + Vector2(cos(t * 2.0), sin(t * 2.0)) * u * (2.5 + sc), GREEN, u * 0.8)
	var rd: int = c.get("radar", 0)
	if rd >= 2:
		var p := Vector2(w * 0.12, -h * 0.42)
		ci.draw_line(p, p + Vector2(0, -u * (4.0 + rd * 2.0)), DARK, u * 0.8)
		ci.draw_circle(p + Vector2(0, -u * (4.0 + rd * 2.0)), u * 1.2, Color(1.0, 0.3, 0.25) if fmod(t, 1.0) < 0.5 else DARK)
	var dr: int = c.get("drill", 0)
	if dr >= 2:
		var p := Vector2(0, h * 0.5)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-u * 2.0, -u * 3.0), p + Vector2(u * 2.0, -u * 3.0), p + Vector2(0, u * (2.0 + dr * 1.5))]), GOLD if dr >= 3 else HULL)
