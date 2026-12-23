extends Control
## A door puzzle on screen (rules: src/sim/DoorPuzzles.gd). You play with the thing itself: tap a mirror, drag a
## crate, spin a ring. The game waits while you think. Nothing punishes a wrong try; Undo and Start again are free.
## HINT gives a nudge, then points at the piece, then plays a move for you as often as you ask; after two played
## moves OPEN IT appears, so nobody is ever shut out. Opening a door with no hints pays a small bonus.
##   var p := PuzzlePanel.new(); p.setup("light", 1, 42, "forebear"); p.solved.connect(...); p.closed.connect(...)

signal solved(clean: bool)      # clean: no hints used
signal closed                   # left it; the door stays shut

const DP = preload("res://src/sim/DoorPuzzles.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const BOARD := Rect2(20, 58, 474, 218)
const STUCK_S := {"support": 25.0, "core": 45.0, "stretch": 75.0}
const GOLD_L := Color(1.0, 0.86, 0.45)
const BEAM := Color(1.0, 0.93, 0.6)
const CYAN := Color(0.45, 0.9, 1.0)
const GREEN := Color(0.45, 1.0, 0.6)
const SIGN_COLS := [Color(1.0, 0.78, 0.25), Color(0.4, 0.75, 1.0), Color(1.0, 0.42, 0.38)]

var s: Dictionary = {}
var place := "forebear"          # forebear (carved stone) · federation / ship (steel)
var tier := "core"
var hints := 0
var played := 0                  # moves the hints played
var done := false
var past: Array = []             # earlier states, for Undo
var first: Dictionary = {}
var mark = null                  # the move a hint points at
var t := 0.0
var idle := 0.0
var done_t := 0.0
var show_v := {}                 # what the eye sees, easing towards the state
var pick := -1                   # pour: the vessel in hand · crates, wheels: the piece being dragged
var grab := Vector2.ZERO
var drag_from := 0
var drag_at := 0.0
var swiped := false
var board: Control
var say: Label
var hint_b: Button
var open_b: Button
var undo_b: Button
var sparks: Array = []

func setup(kind: String, level: int, seed_n: int, where: String, tier_name: String = "core") -> void:
	place = where
	tier = tier_name
	s = DP.make(kind, level, seed_n)
	first = s.duplicate(true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("puzzle")            # the touch pad clears off while one is up
	var info: Dictionary = DP.INFO[kind]
	var title := UI.label(String(info["name"]), UI.GOLD, 14)
	title.position = Vector2(24, 12)
	add_child(title)
	var goal := UI.label(String(info["goal"]), UI.CREAM, 9)
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal.position = Vector2(24, 31)
	goal.custom_minimum_size = Vector2(466, 0)
	goal.size = Vector2(466, 26)
	add_child(goal)
	board = Control.new()
	board.position = BOARD.position
	board.size = BOARD.size
	board.clip_contents = true
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	board.draw.connect(_draw_board)
	board.gui_input.connect(_board_input)
	add_child(board)
	var y := 60.0
	for b in [["HINT", _hint], ["UNDO", _undo], ["START AGAIN", _again], ["LEAVE IT", func(): if not done: closed.emit()], ["OPEN IT", _open_it]]:
		var bt := UI.button(b[0], b[1], 112)
		bt.custom_minimum_size = Vector2(112, 34)
		bt.position = Vector2(508, y)
		bt.focus_mode = Control.FOCUS_NONE
		add_child(bt)
		y += 41.0
		match String(b[0]):
			"HINT": hint_b = bt
			"UNDO": undo_b = bt
			"OPEN IT": open_b = bt
	open_b.visible = false
	say = UI.label("", UI.PALE, 11)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.position = Vector2(24, 282)
	say.custom_minimum_size = Vector2(596, 0)
	say.size = Vector2(596, 40)
	add_child(say)
	_ease(1.0)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.015, 0.03, 0.96))
	var fr := BOARD.grow(4)
	draw_rect(fr, Color(0.5, 0.4, 0.22) if place == "forebear" else Color(0.32, 0.4, 0.3))
	draw_rect(fr, GOLD_L if done else Color(0.75, 0.6, 0.32), false, 1.5)

# --- playing -------------------------------------------------------------------------------------------------

func play(mv, by_hint := false) -> bool:
	if done:
		return false
	var before := s.duplicate(true)
	if not DP.apply(s, mv):
		_snd("zz_card_denied", -16.0)
		return false
	past.append(before)
	idle = 0.0
	mark = null
	if not by_hint and hints > 0 and hints < 3:
		say.text = ""
	_snd({"light": "click", "wheels": "clang", "glyphs": "click", "glide": "swish", "pour": "click", "crates": "swish", "grid": "click"}[s["kind"]], -10.0)
	if DP.solved(s):
		_win()
	elif s["kind"] == "glyphs" and (s["picked"] as Array).size() == 3:
		say.text = "The three signs glow, then fade. That is not what the picture says."
	return true

func _win() -> void:
	done = true
	pick = -1
	hint_b.disabled = true
	undo_b.disabled = true
	open_b.visible = false
	say.add_theme_color_override("font_color", GOLD_L)
	say.text = String(DP.INFO[s["kind"]]["why"])
	_snd("confirm", -4.0)
	for k in 26:
		sparks.append([BOARD.size * 0.5 + Vector2(randf_range(-150, 150), randf_range(-60, 60)), Vector2(randf_range(-40, 40), randf_range(-70, -15)), randf_range(0.6, 1.6)])

func _hint() -> void:
	if done:
		return
	hints += 1
	idle = 0.0
	if hints == 1:
		say.text = String(DP.INFO[s["kind"]]["nudge"])
		return
	mark = DP.next_move(s)
	if mark == null:
		say.text = "There is no way on from here. Press START AGAIN."
		return
	if hints == 2:
		say.text = String(DP.INFO[s["kind"]]["look"])
		if s["kind"] == "glyphs" and (s["picked"] as Array).has(mark):
			say.text = "This sign does not belong. Take it out."
		return
	var mv = mark
	say.text = "Like this. Press HINT again for the next move."
	play(mv, true)
	played += 1
	open_b.visible = played >= 2 and not done

func _open_it() -> void:
	if done:
		return
	for k in 80:
		var mv = DP.next_move(s)
		if mv == null:
			break
		DP.apply(s, mv)
	_win()

func _undo() -> void:
	if done or past.is_empty():
		return
	s = past.pop_back()
	mark = null

func _again() -> void:
	if done:
		return
	past.append(s)
	s = first.duplicate(true)
	mark = null

func _snd(n: String, db: float) -> void:
	if is_inside_tree():
		Sound.play(n, db)

func _process(delta: float) -> void:
	t += delta
	idle += delta
	_ease(1.0 - exp(-delta * 13.0))
	undo_b.disabled = done or past.is_empty()
	if not done and idle > float(STUCK_S.get(tier, 45.0)) and hints < 3:       # stuck? the button offers, it never butts in
		hint_b.modulate = Color(1, 1, 1).lerp(Color(1.6, 1.4, 0.7), 0.5 + 0.5 * sin(t * 4.0))
	else:
		hint_b.modulate = Color.WHITE
	for p in sparks:
		p[0] += p[1] * delta
		p[2] -= delta
	if done:
		done_t += delta
		if done_t > 2.6 and done_t - delta <= 2.6:
			solved.emit(hints == 0)
	board.queue_redraw()
	queue_redraw()

## the drawing eases towards the state, so mirrors swing, stones glide and water runs
func _ease(k: float) -> void:
	match String(s["kind"]):
		"light":
			for c in s["mir"]:
				var a: float = [-PI / 4.0, PI / 4.0][int(s["mir"][c])]
				show_v[c] = lerpf(float(show_v.get(c, a)), a, k)
		"wheels":
			for r in (s["at"] as Array).size():
				var a := TAU * float(s["at"][r]) / float(s["steps"])
				show_v[r] = lerp_angle(float(show_v.get(r, a)), a, k)
		"glide":
			var to := Vector2(s["pos"])
			var at: Vector2 = show_v.get("p", to)
			show_v["p"] = at.move_toward(to, maxf(k * 1.4, 0.01)) if k < 1.0 else to
		"pour":
			for i in 3:
				show_v[i] = lerpf(float(show_v.get(i, s["now"][i])), float(s["now"][i]), k * 0.6)
		"crates":
			for i in (s["at"] as Array).size():
				var to: float = drag_at if i == pick else float(s["at"][i])
				if i == 0 and done:
					to = 7.0
				show_v[i] = lerpf(float(show_v.get(i, to)), to, 1.0 if i == pick else (k * 0.35 if done else k))
		"grid":
			for c in s["mask"]:
				show_v[c] = move_toward(float(show_v.get(c, 0.0)), 0.0, k * 1.6) if k < 1.0 else 0.0

# --- touch and mouse -------------------------------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if not e is InputEventKey:
		return
	get_viewport().set_input_as_handled()            # the ruin or the fight behind must not hear the keys
	if not e.is_pressed() or e.is_echo() or done:
		return
	if s["kind"] == "glide":
		var d := {KEY_RIGHT: 0, KEY_D: 0, KEY_DOWN: 1, KEY_S: 1, KEY_LEFT: 2, KEY_A: 2, KEY_UP: 3, KEY_W: 3}
		if d.has(e.keycode):
			play(d[e.keycode])
	if e.keycode == KEY_H:
		_hint()
	elif e.keycode == KEY_Z:
		_undo()
	elif e.keycode == KEY_ESCAPE:
		closed.emit()

func _board_input(e: InputEvent) -> void:
	if done:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press(e.position)
		else:
			_release(e.position)
		board.accept_event()
	elif e is InputEventMouseMotion and pick >= 0:
		_move(e.position)

func _press(p: Vector2) -> void:
	grab = p
	swiped = false
	match String(s["kind"]):
		"light", "grid":
			var c := _cell_at(p)
			if (s["mir"] if s["kind"] == "light" else s["mask"]).has(c) and play(c) and s["kind"] == "grid":
				show_v[c] = float(show_v.get(c, 0.0)) - 1.0       # it was a quarter turn back: ease it round
		"wheels":
			pick = _ring_at(p)
			drag_at = (p - _mid()).angle()
		"glyphs":
			for g in _bank_rects():
				if (g[1] as Rect2).has_point(p):
					play(g[0])
					return
		"glide":
			pick = 0
		"pour":
			for i in 3:
				if _vessel(i).grow_individual(14, 30, 14, 24).has_point(p):
					if pick >= 0 and pick != i:
						play([pick, i])
						pick = -1
					else:
						pick = -1 if pick == i or int(s["now"][i]) == 0 else i
					return
			pick = -1
		"crates":
			for i in (s["at"] as Array).size():
				if _crate_rect(i, float(s["at"][i])).has_point(p):
					pick = i
					drag_from = int(s["at"][i])
					drag_at = float(drag_from)

func _move(p: Vector2) -> void:
	match String(s["kind"]):
		"crates":
			var r := DP.crate_range(s, s["at"], pick)
			var d := (p - grab).x if int(s["pieces"][pick][3]) == 1 else (p - grab).y
			drag_at = clampf(drag_from + d / _cs(), r.x, r.y)
		"wheels":
			var step := TAU / float(s["steps"])
			var turn := wrapf((p - _mid()).angle() - drag_at, -PI, PI)
			if absf(turn) > step * 0.6:
				swiped = true
				var d2 := signf(turn)
				if play([pick, int(d2)]):
					drag_at += d2 * step

func _release(p: Vector2) -> void:
	match String(s["kind"]):
		"crates":
			if pick >= 0:
				var i := pick
				var to := roundi(drag_at)
				if (p - grab).length() < 4.0:                    # a tap: slide it if there is only one way to go
					var r := DP.crate_range(s, s["at"], i)
					if r.x == drag_from and r.y > drag_from:
						to = r.y
					elif r.y == drag_from and r.x < drag_from:
						to = r.x
				show_v[i] = drag_at
				pick = -1
				if to != drag_from:
					play([i, to])
		"wheels":
			if pick >= 0 and not swiped:
				play([pick, 1 if p.x > _mid().x else -1])
			pick = -1
		"glide":
			var from: Vector2 = grab if (p - grab).length() > 14.0 else _cell_mid(Vector2(s["pos"]))     # a swipe, or a tap to one side
			var v := p - from
			pick = -1
			if v.length() > 8.0:
				play((0 if v.x > 0.0 else 2) if absf(v.x) > absf(v.y) else (1 if v.y > 0.0 else 3))

# --- where things are on the board --------------------------------------------------------------------------------

func _grid_size() -> Vector2:
	return Vector2(6, 6) if s["kind"] == "crates" else Vector2(s["size"])

func _cs() -> float:
	var g := _grid_size()
	return floorf(minf((BOARD.size.x - 60.0) / g.x, (BOARD.size.y - (52.0 if s["kind"] == "light" else 14.0)) / g.y))

func _org() -> Vector2:
	return ((BOARD.size - _grid_size() * _cs()) * 0.5).floor()

func _cell_at(p: Vector2) -> Vector2i:
	return Vector2i(((p - _org()) / _cs()).floor())

func _cell_mid(c: Vector2) -> Vector2:
	return _org() + (c + Vector2(0.5, 0.5)) * _cs()

func _mid() -> Vector2:
	return BOARD.size * 0.5

func _rings() -> Array:                  # radii from the outside in, and the hub
	var n: int = (s["at"] as Array).size()
	var out: Array = []
	for k in n + 1:
		out.append(92.0 - k * (76.0 / n))
	return out

func _ring_at(p: Vector2) -> int:
	var r := p.distance_to(_mid())
	var rr := _rings()
	for k in rr.size() - 1:
		if r <= rr[k] and r > rr[k + 1]:
			return k
	return rr.size() - 2 if r <= rr[-1] else -1

func _vessel(i: int) -> Rect2:
	var h := 15.5 * float(s["caps"][i])
	return Rect2(82.0 + i * 122.0, 188.0 - h, 66.0, h)

func _crate_rect(i: int, at: float) -> Rect2:
	var p: Array = s["pieces"][i]
	var c := _cs()
	var o := Vector2(at, p[1]) if int(p[3]) == 1 else Vector2(p[0], at)
	return Rect2(_org() + o * c, Vector2(int(p[2]), 1) * c if int(p[3]) == 1 else Vector2(1, int(p[2])) * c)

func _bank_rects() -> Array:
	var n: int = (s["bank"] as Array).size()
	var w := minf(36.0, 300.0 / n)
	var out: Array = []
	for i in n:
		out.append([s["bank"][i], Rect2(164.0 + i * (w + 3.0) - 0.0, 172.0, w, 38.0) if n <= 8 else Rect2(130.0 + i * (w + 3.0), 172.0, w, 38.0)])
	return out

# --- drawing ---------------------------------------------------------------------------------------------------

func _draw_board() -> void:
	_backdrop()
	match String(s["kind"]):
		"light": _draw_light()
		"wheels": _draw_wheels()
		"glyphs": _draw_glyphs()
		"glide": _draw_glide()
		"pour": _draw_pour()
		"crates": _draw_crates()
		"grid": _draw_grid()
	if done:
		board.draw_rect(Rect2(Vector2.ZERO, BOARD.size), Color(1.0, 0.9, 0.6, maxf(0.0, 0.35 - done_t)))
	for p in sparks:
		if p[2] > 0.0:
			board.draw_circle(p[0], 1.8, Color(GOLD_L, minf(1.0, p[2])))

func _base() -> Color:
	return Color(0.36, 0.31, 0.24) if place == "forebear" else Color(0.24, 0.29, 0.27)

func _backdrop() -> void:
	var b := _base()
	board.draw_rect(Rect2(Vector2.ZERO, BOARD.size), b.darkened(0.45))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for y in 5:                                    # courses of stone, or steel plates
		for x in 9:
			var off := 26.0 if y % 2 == 1 and place == "forebear" else 0.0
			var r := Rect2(x * 53.0 - off + 1, y * 44.0 + 1, 51, 42)
			board.draw_rect(r, b.darkened(0.42 - rng.randf() * 0.1))
			board.draw_line(r.position, r.position + Vector2(r.size.x, 0), Color(b.lightened(0.15), 0.35), 1.0)
			if place != "forebear":
				for q in [Vector2(4, 4), Vector2(47, 4), Vector2(4, 38), Vector2(47, 38)]:
					board.draw_circle(r.position + q, 1.2, b.lightened(0.1))

func _slab(r: Rect2, c: Color, bevel := 2.0) -> void:
	board.draw_rect(r, c)
	board.draw_rect(Rect2(r.position, Vector2(r.size.x, bevel)), c.lightened(0.22))
	board.draw_rect(Rect2(r.position, Vector2(bevel, r.size.y)), c.lightened(0.12))
	board.draw_rect(Rect2(r.position + Vector2(0, r.size.y - bevel), Vector2(r.size.x, bevel)), c.darkened(0.35))
	board.draw_rect(Rect2(r.position + Vector2(r.size.x - bevel, 0), Vector2(bevel, r.size.y)), c.darkened(0.25))

func _halo(p: Vector2, r: float, c: Color) -> void:
	for k in 4:
		board.draw_circle(p, r * (1.0 - k * 0.2), Color(c, 0.1 + k * 0.05))

func _ptr(r: Rect2) -> void:                       # what a hint points at
	board.draw_rect(r.grow(2.0 + 1.5 * sin(t * 6.0)), Color(1.0, 0.95, 0.5), false, 2.5)

func _floor_cells() -> void:
	var g := Vector2i(_grid_size())
	var c := _cs()
	_slab(Rect2(_org() - Vector2(5, 5), Vector2(g) * c + Vector2(10, 10)), _base().darkened(0.2))
	for y in g.y:
		for x in g.x:
			board.draw_rect(Rect2(_org() + Vector2(x, y) * c + Vector2.ONE, Vector2(c - 2, c - 2)), _base().darkened(0.55 if (x + y) % 2 == 0 else 0.5))

func _draw_light() -> void:
	_floor_cells()
	var c := _cs()
	var tr := DP.trace(s, s["mir"])
	var lit := {}
	for p in tr["path"]:
		lit[p[0]] = true
	for w in s["walls"]:
		_slab(Rect2(_org() + Vector2(w) * c + Vector2(3, 3), Vector2(c - 6, c - 6)), _base().lightened(0.12), 3.0)
	# the lamp on the left and the door's eye where the beam should leave
	var lamp := _cell_mid(Vector2(-1.0, s["row"])) + Vector2(c * 0.3, 0)
	_slab(Rect2(lamp - Vector2(16, 11), Vector2(22, 22)), Color(0.55, 0.42, 0.2))
	var eye := _cell_mid(Vector2(s["eye"]) + Vector2(DP.DIRS[int(s["eye_dir"])]) * 0.72)
	var open: bool = done or (tr["out"] == s["eye"] and int(tr["dir"]) == int(s["eye_dir"]))
	var pts := PackedVector2Array([lamp])
	for p in tr["path"]:
		pts.append(_cell_mid(Vector2(p[0])))
	var last := pts[pts.size() - 1]
	if int(tr["dir"]) >= 0:
		pts.append(last + Vector2(DP.DIRS[int(tr["dir"])]) * c * 0.68)
	for w in [[9.0, 0.1], [5.0, 0.25], [2.0, 1.0]]:
		if pts.size() > 1:
			board.draw_polyline(pts, Color(BEAM, w[1]), w[0], true)
	_halo(lamp + Vector2(6, 0), 12.0, BEAM)
	board.draw_circle(lamp + Vector2(5, 0), 5.0, BEAM)
	if open:
		_halo(eye, 20.0, GREEN)
	board.draw_circle(eye, 9.0, Color(0.5, 0.4, 0.2))
	board.draw_circle(eye, 6.5, GREEN if open else Color(0.12, 0.16, 0.16))
	board.draw_arc(eye, 9.0, 0, TAU, 24, GOLD_L, 1.5, true)
	for q in s["crystals"]:
		var m := _cell_mid(Vector2(q))
		var on: bool = lit.has(q)
		if on:
			_halo(m, c * 0.55, CYAN)
		var h := c * 0.32
		var col := CYAN if on else Color(0.35, 0.42, 0.6)
		board.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -h), m + Vector2(h * 0.6, 0), m + Vector2(0, h), m + Vector2(-h * 0.6, 0)]), col)
		board.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -h), m + Vector2(h * 0.6, 0), m]), col.lightened(0.45))
	for q in s["mir"]:
		var m := _cell_mid(Vector2(q))
		var a: float = show_v.get(q, 0.0)
		var d := Vector2(cos(a), sin(a)) * c * 0.4
		board.draw_circle(m, c * 0.4, Color(0, 0, 0, 0.25))
		board.draw_arc(m, c * 0.4, 0, TAU, 28, Color(0.65, 0.5, 0.26), 1.5, true)
		board.draw_line(m - d, m + d, Color(0.6, 0.45, 0.22), 6.0, true)
		board.draw_line(m - d * 0.94, m + d * 0.94, Color(0.85, 0.95, 1.0) if lit.has(q) else Color(0.6, 0.7, 0.78), 2.5, true)
		if mark != null and q == mark:
			_ptr(Rect2(m - Vector2(c, c) * 0.42, Vector2(c, c) * 0.84))

## three carvings, drawn as lines in polar form: [radius 0–1, angle in turns] points; each ring turns its own part
func _carving(k: int) -> Array:
	var out: Array = []
	match k:
		0:                                           # a sun with long rays
			for i in 9:
				var a := i / 9.0
				out.append([[0.12, a], [1.12, a + (0.03 if i % 2 == 0 else -0.03)]])
			for r in [0.3, 0.62, 0.86]:
				for i in 3:
					out.append([[r, i / 3.0 + r * 0.4], [r, i / 3.0 + r * 0.4 + 0.18]])
		1:                                           # a spiral galaxy
			for arm in 3:
				var l: Array = []
				for i in 30:
					l.append([0.1 + 1.02 * i / 29.0, arm / 3.0 + 0.55 * i / 29.0])
				out.append(l)
			out.append([[1.12, 0.75], [0.15, 0.75]])
		_:                                           # a ship above a world's curve
			out.append([[1.1, 0.75], [0.7, 0.72], [0.35, 0.66], [0.2, 0.55], [0.55, 0.42], [0.75, 0.36]])
			out.append([[1.1, 0.75], [0.7, 0.78], [0.35, 0.84], [0.2, 0.95], [0.55, 0.08], [0.75, 0.14]])
			out.append([[0.75, 0.36], [0.35, 0.3], [0.3, 0.25], [0.35, 0.2], [0.75, 0.14]])
			for i in 3:
				out.append([[0.45, 0.25 + (i - 1) * 0.06], [1.12, 0.25 + (i - 1) * 0.045]])
			out.append([[1.12, 0.03], [0.6, 0.0], [0.5, 0.95]])
			out.append([[1.12, 0.47], [0.6, 0.5], [0.5, 0.55]])
	return out

func _draw_wheels() -> void:
	var m := _mid()
	var rr := _rings()
	var n: int = (s["at"] as Array).size()
	board.draw_circle(m, 107.0, _base().darkened(0.1))
	board.draw_circle(m, 103.0, _base().lightened(0.05))
	for k in n:
		var c := _base().lightened(0.16 if k % 2 == 0 else 0.06)
		board.draw_circle(m, rr[k], Color(0.08, 0.07, 0.06))
		board.draw_circle(m, rr[k] - 1.5, c)
		var a: float = show_v.get(k, 0.0)
		for i in int(s["steps"]):                     # studs, so a turn can be felt and counted
			var ang := a + TAU * i / float(s["steps"])
			board.draw_circle(m + Vector2(cos(ang), sin(ang)) * (rr[k] - 5.0), 1.4, c.darkened(0.45))
	board.draw_circle(m, rr[n], Color(0.08, 0.07, 0.06))
	board.draw_circle(m, rr[n] - 1.5, Color(0.7, 0.55, 0.28))
	var glow := GREEN if done else GOLD_L
	for line in _carving(int(s["picture"])):
		for i in (line as Array).size() - 1:
			var p0: Array = line[i]
			var p1: Array = line[i + 1]
			var steps := maxi(4, int(26.0 * (absf(float(p1[0]) - float(p0[0])) + absf(wrapf(float(p1[1]) - float(p0[1]), -0.5, 0.5)) * 3.0)))
			var run := PackedVector2Array()                # one stroke for each stretch that lies on one ring
			var ring := -9
			for j in steps + 1:
				var a := _polar(p0, p1, float(j) / steps, rr, n)
				if a[1] != ring:
					_stroke(run, glow)
					run = PackedVector2Array()
					ring = a[1]
				run.append(a[0])
			_stroke(run, glow)
	if mark != null:
		var k: int = mark[0]
		var rad: float = (rr[k] + rr[k + 1]) * 0.5
		board.draw_arc(m, rad, 0, TAU, 60, Color(1.0, 0.95, 0.5, 0.35 + 0.2 * sin(t * 6.0)), rr[k] - rr[k + 1] - 3.0, true)
		var side: float = float(mark[1])
		var at := m + Vector2(side * 128.0, 0)
		board.draw_colored_polygon(PackedVector2Array([at + Vector2(-9, -8), at + Vector2(9, -8), at + Vector2(0, 9)]), Color(1.0, 0.95, 0.5))

func _stroke(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() > 1:
		board.draw_polyline(pts, Color(0, 0, 0, 0.5), 5.0, true)
		board.draw_polyline(pts, col, 2.4, true)

## a point on a carving's line, turned with the ring it lies on: [where, ring (−1: the fixed frame)]
func _polar(p0: Array, p1: Array, f: float, rr: Array, n: int) -> Array:
	var r := lerpf(float(p0[0]), float(p1[0]), f) * 92.0
	var a := (float(p0[1]) + wrapf(float(p1[1]) - float(p0[1]), -0.5, 0.5) * f) * TAU
	var ring := -1
	for k in n:
		if r <= rr[k] and r > rr[k + 1]:
			ring = k
	if r <= rr[n]:
		ring = n - 1
	if ring >= 0:
		a += float(show_v.get(ring, 0.0))
	return [_mid() + Vector2(cos(a), sin(a)) * minf(r, 103.0), ring]

const SIGNS := [
	[[[2, 1], [2, 9]], [[2, 3], [8, 5], [2, 7]]], [[[1, 2], [5, 8], [9, 2]], [[5, 8], [5, 3]]], [[[2, 2], [8, 2], [8, 8], [2, 8]], [[5, 2], [5, 5]]],
	[[[1, 5], [4, 2], [6, 8], [9, 5]]], [[[5, 1], [5, 9]], [[1, 4], [9, 4]], [[3, 7], [7, 7]]], [[[2, 9], [2, 2], [8, 2], [8, 6], [5, 6]]],
	[[[5, 1], [9, 5], [5, 9], [1, 5], [5, 1]], [[5, 4], [5, 6]]], [[[1, 2], [9, 2]], [[3, 2], [3, 9]], [[7, 2], [7, 6]]], [[[1, 8], [5, 1], [9, 8]], [[3, 5], [7, 5]]],
	[[[2, 2], [8, 8]], [[8, 2], [2, 8]]], [[[1, 3], [5, 3], [5, 8], [9, 8]], [[8, 2], [8, 4]]], [[[8, 1], [3, 1], [3, 5], [8, 5], [8, 9], [3, 9]]]]

func _sign(g: int, r: Rect2, col: Color) -> void:
	for l in SIGNS[g]:
		var pts := PackedVector2Array()
		for q in l:
			pts.append(r.position + Vector2(q[0], q[1]) * r.size * 0.1)
		board.draw_polyline(pts, Color(0, 0, 0, 0.5), 4.0, true)
		board.draw_polyline(pts, col, 2.0, true)

## a carving: so many things of one kind and colour
func _scene(c: Array, r: Rect2) -> void:
	var n := int(c[1]) + 1
	var col: Color = SIGN_COLS[int(c[2])]
	for i in n:
		var m := r.get_center() + Vector2((i - (n - 1) * 0.5) * r.size.x * 0.3, 0)
		var h: float = r.size.x * [0.2, 0.13, 0.09][n - 1]
		match int(c[0]):
			0:                                        # a sun
				for k in 8:
					var d := Vector2.from_angle(TAU * k / 8.0)
					board.draw_line(m + d * h * 1.15, m + d * h * 1.6, col, 1.5, true)
				board.draw_circle(m, h * 0.9, col)
			1:                                        # a ringed world
				board.draw_circle(m, h * 0.8, col)
				board.draw_set_transform(m, -0.35, Vector2(1.0, 0.3))
				board.draw_arc(Vector2.ZERO, h * 1.45, 0, TAU, 30, col.lightened(0.45), 2.0, true)
				board.draw_set_transform(Vector2.ZERO)
			2:                                        # a ship
				board.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -h * 1.5), m + Vector2(h * 0.55, 0), m + Vector2(h * 0.45, h), m + Vector2(-h * 0.45, h), m + Vector2(-h * 0.55, 0)]), col)
				board.draw_colored_polygon(PackedVector2Array([m + Vector2(h * 0.4, h * 0.2), m + Vector2(h * 1.1, h * 1.3), m + Vector2(h * 0.4, h)]), col.darkened(0.25))
				board.draw_colored_polygon(PackedVector2Array([m + Vector2(-h * 0.4, h * 0.2), m + Vector2(-h * 1.1, h * 1.3), m + Vector2(-h * 0.4, h)]), col.darkened(0.25))
			_:                                        # a tree
				board.draw_rect(Rect2(m + Vector2(-h * 0.15, 0), Vector2(h * 0.3, h * 1.4)), col.darkened(0.3))
				for q in [Vector2(0, -0.8), Vector2(-0.6, -0.1), Vector2(0.6, -0.1)]:
					board.draw_circle(m + q * h, h * 0.62, col)

func _draw_glyphs() -> void:
	var n: int = (s["shown"] as Array).size()
	var w := 82.0
	var x0 := (BOARD.size.x - n * (w + 8.0) + 8.0) * 0.5
	for i in n:
		var r := Rect2(x0 + i * (w + 8.0), 8, w, 96)
		_slab(r, _base().lightened(0.08))
		board.draw_rect(Rect2(r.position + Vector2(5, 5), Vector2(w - 10, 54)), Color(0.08, 0.08, 0.1))
		_scene(s["shown"][i], Rect2(r.position + Vector2(5, 5), Vector2(w - 10, 54)))
		for k in 3:
			_sign(int(s["texts"][i][k]), Rect2(r.position + Vector2(7 + k * 24, 67), Vector2(20, 22)), Color(0.95, 0.9, 0.75))
	# the door: its picture, and three empty places to fill from the row of signs
	var dr := Rect2(16, 114, 100, 96)
	_slab(dr, Color(0.5, 0.4, 0.2) if not done else Color(0.3, 0.6, 0.35))
	board.draw_rect(Rect2(dr.position + Vector2(5, 5), Vector2(90, 86)), Color(0.08, 0.08, 0.1))
	_scene(s["want"], Rect2(dr.position + Vector2(5, 5), Vector2(90, 86)))
	for k in 3:
		var r := Rect2(210 + k * 44, 118, 38, 42)
		_slab(r, _base().darkened(0.35))
		if k < (s["picked"] as Array).size():
			_sign(int(s["picked"][k]), r.grow(-7), GREEN if done else GOLD_L)
	for g in _bank_rects():
		var on: bool = (s["picked"] as Array).has(g[0])
		_slab(g[1], _base().lightened(0.0 if on else 0.18))
		_sign(int(g[0]), (g[1] as Rect2).grow(-7), Color(0.95, 0.9, 0.75, 0.3 if on else 1.0))
		if mark != null and int(mark) == int(g[0]):
			_ptr(g[1])

func _draw_glide() -> void:
	var c := _cs()
	var g := Vector2i(_grid_size())
	_slab(Rect2(_org() - Vector2(8, 8), Vector2(g) * c + Vector2(16, 16)), _base().lightened(0.1), 3.0)
	board.draw_rect(Rect2(_org(), Vector2(g) * c), Color(0.13, 0.22, 0.29))
	for k in 9:                                     # sheen on the ice-smooth floor
		var x := _org().x + k * g.x * c / 9.0
		board.draw_line(Vector2(x, _org().y), Vector2(minf(x + 40.0, _org().x + g.x * c), _org().y + g.y * c), Color(0.6, 0.85, 1.0, 0.05), 9.0)
	for y in g.y:
		for x in g.x:
			board.draw_rect(Rect2(_org() + Vector2(x, y) * c, Vector2(c, c)), Color(0.6, 0.85, 1.0, 0.08), false, 1.0)
	var goal := _cell_mid(Vector2(s["goal"]))
	_halo(goal, c * (0.55 + 0.06 * sin(t * 3.0)), GREEN)
	board.draw_arc(goal, c * 0.34, 0, TAU, 28, GREEN, 2.5, true)
	for w in s["walls"]:
		_slab(Rect2(_org() + Vector2(w) * c + Vector2.ONE, Vector2(c - 2, c - 2)), _base().lightened(0.2), 3.0)
	var p := _cell_mid(show_v.get("p", Vector2(s["pos"])))
	if not done:
		for d in 4:                                   # where a push can go
			if DP._glide(s, s["pos"], d) != s["pos"]:
				var v := Vector2(DP.DIRS[d])
				var e := _cell_mid(Vector2(s["pos"])) + v * c * 0.72
				var hot: bool = mark != null and int(mark) == d
				var sz := 9.0 if hot else 5.0
				board.draw_colored_polygon(PackedVector2Array([e + v * sz, e + v.orthogonal() * sz, e - v.orthogonal() * sz]), Color(1.0, 0.95, 0.5) if hot else Color(1, 1, 1, 0.45))
	board.draw_circle(p + Vector2(1, 3), c * 0.36, Color(0, 0, 0, 0.4))
	board.draw_circle(p, c * 0.36, Color(0.72, 0.56, 0.28))
	board.draw_circle(p - Vector2(1, 2), c * 0.29, Color(0.88, 0.74, 0.42))
	board.draw_circle(p - Vector2(1, 2), c * 0.13, GREEN if done else CYAN)

func _draw_pour() -> void:
	board.draw_rect(Rect2(40, 192, 394, 8), _base().lightened(0.25))
	for i in 3:
		var r := _vessel(i)
		var up := -10.0 if i == pick else 0.0
		r.position.y += up
		var f := clampf(float(show_v.get(i, 0.0)) / float(s["caps"][i]), 0.0, 1.0)
		if i == pick or (mark != null and (mark as Array).has(i)):
			board.draw_rect(r.grow(6), Color(1.0, 0.95, 0.5, 0.16 + 0.08 * sin(t * 6.0)))
		board.draw_rect(r, Color(0.05, 0.08, 0.1, 0.85))
		var h := r.size.y * f
		if f > 0.005:
			var top := r.end.y - h
			board.draw_rect(Rect2(r.position.x, top, r.size.x, h), Color(0.2, 0.55, 0.75))
			var pts := PackedVector2Array()
			for k in 12:
				pts.append(Vector2(r.position.x + r.size.x * k / 11.0, top + sin(t * 3.0 + k * 0.9 + i) * 1.2))
			board.draw_polyline(pts, Color(0.7, 0.95, 1.0), 2.0, true)
			board.draw_rect(Rect2(r.position.x + 6, top + 4, 5, maxf(0.0, h - 9)), Color(1, 1, 1, 0.14))
		for e in [[r.position, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.end], [r.end, Vector2(r.end.x, r.position.y)]]:
			board.draw_line(e[0], e[1], Color(0.8, 0.64, 0.34), 4.0, true)
		board.draw_line(r.position + Vector2(-6, 0), r.position + Vector2(4, 0), Color(0.9, 0.75, 0.45), 4.0)
		board.draw_line(r.position + Vector2(r.size.x - 4, 0), r.position + Vector2(r.size.x + 6, 0), Color(0.9, 0.75, 0.45), 4.0)
		if i == int(s["mark"]):
			var ly := r.end.y - r.size.y * float(s["line"]) / float(s["caps"][i])
			var gc := GREEN if done else GOLD_L
			board.draw_line(Vector2(r.position.x - 12, ly), Vector2(r.end.x + 12, ly), Color(gc, 0.3), 7.0)
			board.draw_line(Vector2(r.position.x - 12, ly), Vector2(r.end.x + 12, ly), gc, 2.0)
		if mark != null and (mark as Array).has(i):
			var nth := (mark as Array).find(i)
			board.draw_string(get_theme_default_font(), Vector2(r.position.x, r.end.y + 20.0 - up), ["pour this", "into this"][nth], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 9, Color(1.0, 0.95, 0.5))

func _draw_crates() -> void:
	var c := _cs()
	_floor_cells()
	var row := int(s["pieces"][0][1])
	var gate := Rect2(_org() + Vector2(6 * c, row * c), Vector2(12, c))
	board.draw_rect(gate, GREEN if done else Color(0.12, 0.35, 0.3))
	for k in 3:                                       # chevrons on the way out
		var x := gate.end.x + 8.0 + k * 13.0
		var col := Color(GREEN, 0.3 + 0.5 * maxf(0.0, sin(t * 4.0 - k)))
		board.draw_polyline(PackedVector2Array([Vector2(x, gate.position.y + 8), Vector2(x + 7, gate.get_center().y), Vector2(x, gate.end.y - 8)]), col, 3.0, true)
	for i in (s["at"] as Array).size():
		var r := _crate_rect(i, float(show_v.get(i, s["at"][i]))).grow(-1.5)
		if i == 0:
			_halo(r.get_center(), c * 1.05, CYAN)
			_slab(r, Color(0.2, 0.35, 0.42), 3.0)
			board.draw_rect(r.grow(-7), Color(CYAN, 0.75 + 0.2 * sin(t * 4.0)))
			board.draw_rect(r.grow(-7), Color(1, 1, 1, 0.5), false, 1.5)
		else:
			var col: Color = [Color(0.38, 0.47, 0.28), Color(0.55, 0.4, 0.22), Color(0.45, 0.45, 0.42)][i % 3]
			_slab(r, col, 3.0)
			board.draw_rect(r.grow(-6), col.darkened(0.2), false, 2.0)
			var g := r.get_center()
			var ax := Vector2(5, 0) if int(s["pieces"][i][3]) == 1 else Vector2(0, 5)
			for q in [-1.0, 0.0, 1.0]:                    # grips across the way it slides
				board.draw_line(g + ax * q - ax.orthogonal(), g + ax * q + ax.orthogonal(), col.lightened(0.35), 1.5)
		if mark != null and int(mark[0]) == i:
			_ptr(r)
			var way := signf(float(mark[1]) - float(s["at"][i]))
			var v := Vector2(way, 0) if int(s["pieces"][i][3]) == 1 else Vector2(0, way)
			var e := r.get_center() + v * (r.size.dot(v.abs()) * 0.5 - 8.0)
			board.draw_colored_polygon(PackedVector2Array([e + v * 9.0, e + v.orthogonal() * 8.0, e - v.orthogonal() * 8.0]), Color(1.0, 0.95, 0.5))

func _draw_grid() -> void:
	_floor_cells()
	var c := _cs()
	var on := DP.powered(s)
	for q in s["mask"]:
		var m := _cell_mid(Vector2(q))
		_slab(Rect2(m - Vector2(c, c) * 0.5 + Vector2(1.5, 1.5), Vector2(c - 3, c - 3)), _base().lightened(0.02))
		var live: bool = on.has(q)
		var turn := float(show_v.get(q, 0.0)) * PI * 0.5
		var col := Color(1.0, 0.82, 0.35) if live else Color(0.42, 0.45, 0.48)
		for d in 4:
			if int(s["mask"][q]) >> d & 1:
				var v := Vector2(DP.DIRS[d]).rotated(turn) * c * 0.48
				board.draw_line(m, m + v, Color(0.05, 0.06, 0.07), 11.0, true)
				board.draw_line(m, m + v, col.darkened(0.25), 7.0, true)
				board.draw_line(m, m + v, col, 3.0, true)
				if live:
					var f := fposmod(t * 1.4 + d * 0.25, 1.0)
					board.draw_circle(m + v * f, 2.0, Color(1, 1, 0.9))
		board.draw_circle(m, 6.0, col.darkened(0.1))
		if q == s["source"]:
			_halo(m, c * 0.5, Color(1.0, 0.75, 0.3))
			board.draw_circle(m, c * 0.27, Color(0.5, 0.38, 0.16))
			board.draw_circle(m, c * 0.2, Color(1.0, 0.85, 0.4))
		elif (s["lamps"] as Array).has(q):
			if live:
				_halo(m, c * 0.55, GREEN)
			board.draw_circle(m, c * 0.23, Color(0.16, 0.2, 0.18))
			board.draw_circle(m, c * 0.17, GREEN if live else Color(0.28, 0.34, 0.32))
		if mark != null and q == mark:
			_ptr(Rect2(m - Vector2(c, c) * 0.44, Vector2(c, c) * 0.88))
