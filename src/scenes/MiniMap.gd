extends Control
## The whole star system in the corner while you fly (owner, 23 Dec), seen from an isometric height
## (35° above the plane), so you always know where you are: the Sun, every orbit and world, you with your
## heading, and any ships your sensors see. Up on this map is up on the screen.
## Tap it, click it or press N for the big one with names; again to shrink it.
## Distances are squeezed twice (the flight map shows AU^(2/3), this one squeezes the far worlds once more), or
## the inner worlds would all hide behind the Sun.

const UI = preload("res://src/scenes/ui_kit.gd")
const TILT := 0.577            # sin 35.3°, the isometric angle: circles become ellipses this flat
const SQUEEZE := 0.465
const LIFT := 9.0              # px: the ship's marker floats this high over the plane on a stem
const COL := {"mercury": Color(0.65, 0.6, 0.56), "venus": Color(0.95, 0.8, 0.5), "earth": Color(0.35, 0.65, 1.0), "mars": Color(0.95, 0.45, 0.25),
	"ceres": Color(0.82, 0.8, 0.74), "jupiter": Color(0.9, 0.72, 0.5), "saturn": Color(0.95, 0.85, 0.6), "uranus": Color(0.6, 0.92, 0.95),
	"neptune": Color(0.35, 0.5, 1.0), "pluto": Color(0.85, 0.75, 0.68)}

var flight: Control            # the SpaceFlight scene
var big := false
var far := 1.0                 # flight-map px from the Sun to the edge of the system
var plate: Control             # panel, grid and orbits: drawn once for each size, not every frame

func _ready() -> void:
	var g = GameState.galaxy
	for id in g.order:
		far = maxf(far, g.map_pos(id).length())
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "The whole system. Click or press N to make it bigger."
	plate = Control.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.show_behind_parent = true
	plate.draw.connect(_draw_plate)
	add_child(plate)
	_lay()

func toggle() -> void:
	big = not big
	_lay()

func _lay() -> void:
	if big:
		size = Vector2(400, 246) if not TouchPad.active else Vector2(368, 246)     # clear of the thumb buttons
		position = Vector2(120 if not TouchPad.active else 128, 22)
	else:
		size = Vector2(172, 114)
		# on touch the pad's MAP button has the corner
		position = Vector2(640 - 172 - 6, 6) if not TouchPad.active else Vector2(640 - 172 - 60, 6)
	plate.size = size
	plate.queue_redraw()
	queue_redraw()

func _enter_tree() -> void:
	add_to_group("pad_click")              # a controller can step onto it

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		toggle()
		accept_event()

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func mid() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.5 + (6.0 if big else 5.0))

func reach() -> float:
	return size.x * 0.5 - (22.0 if big else 8.0)

## a spot on the flight map → a spot on this map
func at(p: Vector2) -> Vector2:
	var r := p.length()
	if r < 0.01:
		return mid()
	var q := p / r * pow(minf(r / far, 1.05), SQUEEZE) * reach()
	return mid() + Vector2(q.x, q.y * TILT)

func _ring(on: Control, r: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 65:
		pts.append(at(Vector2.from_angle(TAU * i / 64.0) * r))
	on.draw_polyline(pts, col, w, true)

func _draw_plate() -> void:
	plate.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.08, 0.9 if big else 0.72))
	plate.draw_rect(Rect2(Vector2.ZERO, size), Color(UI.GOLD, 0.55), false, 1.0)
	# the plane of the planets: an isometric grid
	var c := mid()
	var n := 4
	for i in range(-n, n + 1):
		var k := float(i) / n
		for sgn in [1.0, -1.0]:
			var a := Vector2(k - 1.0, (k + 1.0) * sgn) * 0.5
			var b := Vector2(k + 1.0, (k - 1.0) * sgn) * 0.5
			plate.draw_line(c + Vector2(a.x, a.y * TILT) * reach(), c + Vector2(b.x, b.y * TILT) * reach(), Color(0.45, 0.75, 0.9, 0.12), 0.5, true)
	var g = GameState.galaxy
	for id in g.order:
		var b: Dictionary = g.body(id)
		if b["type"] != "star" and b["parent"] == "sun":
			_ring(plate, g.map_pos(id).length(), Color(UI.GOLD, 0.42 if big else 0.36), 0.5)

	# the asteroid belt, where Ceres lives
	for r in flight.belt_rocks(420 if big else 220):
		plate.draw_circle(at(r[0]), 0.55 if big else 0.4, Color(r[2], 0.75))
	if big:
		plate.draw_string(get_theme_default_font(), at(Vector2.from_angle(-1.0) * flight.GalaxyGen.orbit_px(2.7)) + Vector2(-30, 3), "asteroid belt", HORIZONTAL_ALIGNMENT_CENTER, 60, 6, Color(UI.CREAM, 0.55))

func nearest() -> String:
	var g = GameState.galaxy
	var best := ""
	for id in g.order:
		if best == "" or flight.pos.distance_to(g.map_pos(id)) < flight.pos.distance_to(g.map_pos(best)):
			best = id
	return best

func _draw() -> void:
	if flight == null:
		return
	var g = GameState.galaxy
	var font := get_theme_default_font()
	var near := nearest()
	var near_world: String = near
	if near != "sun" and g.body(near)["parent"] != "sun":
		near_world = g.body(near)["parent"]
	# the piece of the system on the screen now
	var half: Vector2 = flight.size * 0.5 / flight.zoom
	var fr := PackedVector2Array()
	for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		fr.append(at(flight.pos + q * half))
	draw_polyline(fr, Color(1, 1, 1, 0.4), 0.5, true)
	# the Sun, then the worlds from back to front
	var k := 1.7 if big else 1.0
	draw_circle(at(Vector2.ZERO), 5.5 * k, Color(1.0, 0.8, 0.35, 0.25))
	draw_circle(at(Vector2.ZERO), 3.0 * k, Color(1.0, 0.88, 0.5))
	var ids: Array = g.order.filter(func(id): return id != "sun" and (big or g.body(id)["parent"] == "sun"))
	ids.sort_custom(func(a, b): return g.map_pos(a).y < g.map_pos(b).y)
	for id in ids:
		var b: Dictionary = g.body(id)
		var p := at(g.map_pos(id))
		if b["parent"] != "sun":
			draw_circle(p, 1.2, Color(0.8, 0.85, 0.9, 0.7))
			continue
		var r := (3.0 if b["type"] == "gas_giant" else (1.5 if id in ["ceres", "pluto", "mercury"] else 2.1)) * k
		var col: Color = COL.get(id, Color(0.8, 0.8, 0.8))
		draw_circle(p, r, col.darkened(0.45))
		draw_circle(p + (at(Vector2.ZERO) - p).normalized() * r * 0.25, r * 0.75, col)        # lit from the Sun
		if id == near_world:
			draw_arc(p, r + 2.5, 0, TAU, 24, Color(UI.GOLD, 0.9), 1.0, true)
		if big:
			draw_string(font, p + Vector2(-30, -r - 3 if id == "mercury" or p.y > size.y - 18.0 else r + 9), b["name"], HORIZONTAL_ALIGNMENT_CENTER, 60, 8, UI.GOLD if id == near_world else Color(UI.CREAM, 0.85))
	for ct in flight.contacts:
		var q := at(ct["p"])
		var col := Color(1.0, 0.45, 0.35) if ct["hostile"] else Color(0.6, 0.95, 1.0)
		draw_rect(Rect2(q - Vector2(1.5, 1.5) * k, Vector2(3, 3) * k), Color(col, 0.55 + 0.45 * sin(flight.t * 5.0)))
	# where you are going: green, with a dashed line from you to it
	var to: String = GameState.ship.dest
	if to != "":
		var q := at(g.map_pos(to))
		draw_dashed_line(at(flight.pos), q, Color(flight.GO, 0.9), 1.0, 3.0, true)
		draw_arc(q, 5.0 * k + sin(flight.t * 4.0), 0, TAU, 24, flight.GO, 1.2, true)
	# you: a shadow on the plane, a stem, and an arrow the way the nose points
	var foot := at(flight.pos)
	var tip := foot - Vector2(0, LIFT * (1.4 if big else 1.0))
	draw_line(foot, tip, Color(1, 1, 1, 0.55), 1.0, true)
	draw_circle(foot, 1.3, Color(1, 1, 1, 0.6))
	var d := Vector2.from_angle(flight.heading)
	d = Vector2(d.x, d.y * TILT).normalized()
	var s := 4.2 * (1.5 if big else 1.0)
	draw_colored_polygon(PackedVector2Array([tip + d * s, tip - d * s * 0.6 + d.orthogonal() * s * 0.6, tip - d * s * 0.6 - d.orthogonal() * s * 0.6]), Color(0.45, 1.0, 0.6))
	# words: where you are, and how far from the Sun
	var au: float = flight.GalaxyGen.au_at(flight.pos.length())
	var name_ := String(g.body(near)["name"])
	draw_string(font, Vector2(6, 11 if not big else 14), "NEAR " + name_.to_upper().trim_prefix("THE "), HORIZONTAL_ALIGNMENT_LEFT, -1, 7 if not big else 10, UI.GOLD)
	draw_string(font, Vector2(6, 20 if not big else 26), ("%.1f AU from the Sun" % au) + ("  (1 AU = 150 million km)" if big else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 7 if not big else 8, Color(UI.CREAM, 0.8))
	draw_string(font, Vector2(size.x - 66, 11 if not big else 14), "+" if not big else ("tap to shrink" if TouchPad.active else "N: shrink"), HORIZONTAL_ALIGNMENT_RIGHT, 60, 8, Color(UI.CREAM, 0.7))
