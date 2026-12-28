extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## The notebook of Forebear signs (rules: src/sim/SignBook.gd). Pick a sign: every carving it appears under is shown.
## Pick the word you think it means. When three guesses are right they lock in together. TABLETS shows the stone tablets
## found so far, with the words you know written under them.
##   var n := SignNotebook.new(); n.setup("signs"); n.closed.connect(...)

signal closed

const SignBook = preload("res://src/sim/SignBook.gd")
const SignArt = preload("res://src/render/SignArt.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const GOLD_L := Color(1.0, 0.86, 0.45)
const PAPER := Color(0.93, 0.89, 0.78)

## the order the signs stand in on the page: mixed, or it would match the words
const ROW := [9, 4, 12, 1, 7, 10, 3, 13, 0, 6, 11, 5, 2, 8]

var page := "signs"
var sel := 0
var tab := 0
var b: Dictionary = {}
var tier := "core"
var hints := {}                 # sign -> hints asked for it
var ruled := {}                 # sign -> words a hint has crossed out
var flash := {}                 # sign -> seconds of glow left after it locks in
var heading := ""
var say: Label
var body: Control
var t := 0.0
var btns: Array = []

func setup(which: String, head := "", tablet := -1) -> void:
	page = which
	heading = head
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("puzzle")
	b = GameState.story.signs
	tier = String(GameState.story.difficulty)
	for g in ROW:                                  # start on something still to work out
		if SignBook.met(b, g) and not b["known"].has(g):
			sel = g
			break
	tab = tablet if tablet >= 0 else (int(b["tablets"].keys()[-1]) if not b["tablets"].is_empty() else 0)
	body = Control.new()
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.mouse_filter = Control.MOUSE_FILTER_STOP
	body.draw.connect(_draw_body)
	body.gui_input.connect(_tap)
	add_child(body)
	say = UI.label("", UI.PALE, 10)
	say.position = Vector2(20, 290)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.custom_minimum_size = Vector2(380, 0)
	say.size = Vector2(380, 40)
	add_child(say)
	_buttons()
	_opening_line()

func _opening_line() -> void:
	if page == "signs":
		say.text = "Tap a sign to see every carving it is under. Then tap the word you think it means."
		if b["seen"].is_empty():
			say.text = "Nothing here yet. Look for carved walls in Forebear ruins."
	else:
		say.text = "Work out more signs and the tablets will read themselves." if not b["tablets"].is_empty() else "No tablets found yet. There is one on each level of a Forebear ruin."

func _buttons() -> void:
	for x in btns:
		x.queue_free()
	btns.clear()
	var list: Array = [["TABLETS" if page == "signs" else "SIGNS", _swap, 70], ["CLOSE", func(): closed.emit(), 64]]
	if page == "signs":
		list.push_front(["HINT", _hint, 60])
	var x0 := 620.0
	for k in range(list.size() - 1, -1, -1):
		x0 -= float(list[k][2]) + 4.0
		var bt := UI.button(list[k][0], list[k][1], list[k][2])
		bt.custom_minimum_size = Vector2(list[k][2], 30)
		bt.position = Vector2(x0, 294)
		bt.focus_mode = Control.FOCUS_NONE
		add_child(bt)
		btns.append(bt)

func _swap() -> void:
	page = "tablets" if page == "signs" else "signs"
	heading = ""
	_buttons()
	_opening_line()

func _process(delta: float) -> void:
	t += delta
	for g in flash.keys():
		flash[g] -= delta
		if flash[g] <= 0.0:
			flash.erase(g)
	body.queue_redraw()

func _input(e: InputEvent) -> void:
	if e is InputEventKey and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		if e.is_pressed() and not e.is_echo():
			if e.keycode in [KEY_ESCAPE, KEY_B]:
				closed.emit()
			elif e.keycode == KEY_H and page == "signs":
				_hint()

# --- where things are ---------------------------------------------------------------------------------------------

func _sign_r(g: int) -> Rect2:
	return Rect2(20 + ROW.find(g) * 43.0, 36, 40, 54)

func _word_r(w: int) -> Rect2:
	return Rect2(20 + (w % 7) * 86.0, 226 + (w / 7) * 29.0, 83, 26)

func _tab_r(k: int) -> Rect2:
	return Rect2(20, 36 + k * 30.0, 168, 27)

## where a controller's pointer can step besides the buttons (autoload/Pad.gd)
func pad_points() -> Array:
	var out: Array = []
	if page == "tablets":
		for k in SignBook.TABLETS.size():
			if b["tablets"].has(k):
				out.append(_tab_r(k).get_center())
	else:
		for g in SignBook.WORDS.size():
			if SignBook.met(b, g):
				out.append(_sign_r(g).get_center())
			out.append(_word_r(g).get_center())
	return out.map(func(p): return get_global_transform_with_canvas() * Vector2(p))

func _tap(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	if page == "tablets":
		for k in SignBook.TABLETS.size():
			if _tab_r(k).has_point(e.position) and b["tablets"].has(k):
				tab = k
				Sound.play("click", -8.0)
		return
	for g in SignBook.WORDS.size():
		if _sign_r(g).has_point(e.position) and SignBook.met(b, g):
			sel = g
			Sound.play("click", -8.0)
			_opening_line()
		if _word_r(g).has_point(e.position):
			write(g)

## the player's guess for the sign in hand
func write(meaning: int) -> void:
	if not SignBook.met(b, sel) or b["known"].has(sel) or b["known"].has(meaning) or (ruled.get(sel, []) as Array).has(meaning):
		return
	Sound.play("click", -6.0)
	_locked(SignBook.guess(b, sel, meaning, tier))

func _locked(got: Array) -> void:
	if got.is_empty():
		say.text = "Written down. When %s of your guesses are right, they lock in together." % ("two" if tier == "support" else "three")
		return
	for g in got:
		flash[g] = 2.5
	Sound.play("confirm", -4.0)
	var ws: Array = got.map(func(g): return SignBook.WORDS[g])
	say.text = "It fits! You can now read: %s." % ", ".join(ws)
	var read := SignBook.newly_read(b)
	if not read.is_empty():
		say.text += "  %s can be read. Tap TABLETS." % SignBook.TABLETS[read[0]]["title"]
		reward(read)
	for g in ROW:
		if SignBook.met(b, g) and not b["known"].has(g):
			sel = g
			break

## a tablet read right through: it goes in the log, and pays; the last of the eight pays best
static func reward(read: Array) -> void:
	var st = GameState.story
	var s = GameState.ship
	for k in read:
		var tb: Dictionary = SignBook.TABLETS[k]
		st.send_mail("tablet_%d" % k, "Forebear tablet", String(tb["title"]), String(tb["text"]))
		if s:
			s.credits += SignBook.TABLET_MU
			s.xp_for("Science", 25.0)
	if SignBook.all_read(st.signs) and s and not st.flags.has("tablets_read"):
		st.set_flag("tablets_read")
		var G = load("res://src/sim/Gear.gd")
		var rng := RandomNumberGenerator.new()
		rng.seed = 808
		var id: String = G.roll(rng, s.loot_level(4), 0.2, 4)
		s.add_loot(id)
		st.send_mail("tablets_all", "Science", "All eight tablets read", "The Forebears went looking for a new home, and asked to be found. With the last tablet was a gift: %s. It is in the ship's locker." % G.item(id)["name"])

func _hint() -> void:
	if b["seen"].is_empty() or b["known"].has(sel):
		say.text = "Pick a sign you have not worked out yet."
		return
	var seen: Array = SignBook.with_sign(b, sel)
	if not SignBook.sure(b, sel):
		say.text = "You cannot be sure of this one yet. It needs %s." % ("another carved wall" if not seen.is_empty() else "a carving with this sign on it")
		return
	hints[sel] = int(hints.get(sel, 0)) + 1
	match int(hints[sel]):
		1:
			say.text = "What is in all %d of these pictures, and in none of the others?" % seen.size() if seen.size() > 1 else "Only one picture has this sign. What does it show that no other picture does?"
		2:
			var wrong: Array = []
			for w in SignBook.WORDS.size():
				if w != sel and not b["known"].has(w):
					wrong.append(w)
			var rng := RandomNumberGenerator.new()
			rng.seed = sel
			while wrong.size() > 2:
				wrong.remove_at(rng.randi() % wrong.size())
			ruled[sel] = range(SignBook.WORDS.size()).filter(func(w): return w != sel and not wrong.has(w) and not b["known"].has(w))
			say.text = "It is one of the words still lit."
		_:
			SignBook.tell(b, sel)
			_locked([sel])

# --- drawing --------------------------------------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.045, 0.04, 0.98))
	draw_rect(Rect2(8, 6, 624, 322), Color(0.13, 0.11, 0.09))
	draw_rect(Rect2(8, 6, 624, 322), Color(0.6, 0.47, 0.25), false, 1.5)

func _slab(r: Rect2, c: Color) -> void:
	body.draw_rect(r, c)
	body.draw_rect(Rect2(r.position, Vector2(r.size.x, 1.5)), c.lightened(0.25))
	body.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1.5), Vector2(r.size.x, 1.5)), c.darkened(0.4))

func _draw_body() -> void:
	var f := get_theme_default_font()
	body.draw_string(f, Vector2(20, 26), heading if heading != "" else ("THE FOREBEAR SIGNS" if page == "signs" else "THE STONE TABLETS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.GOLD)
	body.draw_string(f, Vector2(420, 26), "%d of %d signs known  ·  %d of %d tablets read" % [b["known"].size(), SignBook.WORDS.size(), b["tablets"].values().count("full"), SignBook.TABLETS.size()], HORIZONTAL_ALIGNMENT_RIGHT, 200, 8, UI.PALE)
	if page == "signs":
		_draw_signs(f)
	else:
		_draw_tablets(f)

func _draw_signs(f: Font) -> void:
	for g in SignBook.WORDS.size():
		var r := _sign_r(g)
		if not SignBook.met(b, g):
			_slab(r, Color(0.16, 0.14, 0.12))
			body.draw_string(f, r.position + Vector2(0, 30), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color(1, 1, 1, 0.15))
			continue
		var known: bool = b["known"].has(g)
		_slab(r, Color(0.42, 0.33, 0.16) if known else Color(0.3, 0.26, 0.21))
		if flash.has(g):
			body.draw_rect(r, Color(1.0, 0.95, 0.6, minf(0.7, flash[g] * 0.4)))
		SignArt.sign(body, g, Rect2(r.position + Vector2(8, 5), Vector2(24, 26)), GOLD_L if known else PAPER)
		var w: String = SignBook.WORDS[int(b["guess"][g])] if b["guess"].has(g) else ("?" if not known else SignBook.WORDS[g])
		body.draw_string(f, r.position + Vector2(0, 47), w, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 8, GOLD_L if known else Color(PAPER, 0.75))
		if g == sel:
			body.draw_rect(r.grow(2), Color(1.0, 0.95, 0.5), false, 2.0)
	# every carving the sign in hand is under
	var seen: Array = SignBook.with_sign(b, sel)
	var n := mini(6, seen.size())
	for i in n:
		_card(f, Rect2(20 + i * 100.0, 100, 96, 100), String(seen[seen.size() - n + i]), sel)
	if n == 0 and not b["seen"].is_empty():
		body.draw_string(f, Vector2(20, 150), "This sign is on a tablet, but not under any carving you have found.", HORIZONTAL_ALIGNMENT_CENTER, 600, 9, UI.PALE)
	if seen.size() > n:
		body.draw_string(f, Vector2(20, 211), "and %d more" % (seen.size() - n), HORIZONTAL_ALIGNMENT_RIGHT, 600, 7, UI.PALE)
	body.draw_string(f, Vector2(20, 220), "This sign means:", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.CREAM)
	for w in SignBook.WORDS.size():
		var r := _word_r(w)
		var gone: bool = b["known"].has(w) or (ruled.get(sel, []) as Array).has(w)
		var mine: bool = int(b["guess"].get(sel, -1)) == w
		var used: bool = b["guess"].values().has(w)
		_slab(r, Color(0.5, 0.4, 0.18) if mine else (Color(0.15, 0.13, 0.11) if gone else Color(0.24, 0.3, 0.22)))
		body.draw_string(f, r.position + Vector2(0, 17), SignBook.WORDS[w], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 9, Color(1, 1, 1, 0.2) if gone else (GOLD_L if mine else Color(PAPER, 0.6 if used else 1.0)))

## a carving with its signs; words you know are written under them
func _card(f: Font, r: Rect2, key: String, lit := -1) -> void:
	var c := SignBook.carving(key)
	_slab(r, Color(0.34, 0.3, 0.24))
	var pic := Rect2(r.position + Vector2(5, 5), Vector2(r.size.x - 10, 54))
	body.draw_rect(pic, Color(0.08, 0.08, 0.1))
	SignArt.carving(body, c, pic)
	var sg := SignBook.signs_of(c)
	var w := (r.size.x - 6.0) / maxf(3.0, sg.size())
	var x0 := r.get_center().x - w * sg.size() * 0.5
	for i in sg.size():
		var g: int = sg[i]
		var q := Rect2(x0 + i * w + w * 0.5 - minf(10.0, w * 0.42), r.position.y + 64, minf(20.0, w * 0.84), 20)
		if g == lit:
			body.draw_rect(q.grow(2), Color(1.0, 0.95, 0.5, 0.25))
		SignArt.sign(body, g, q, GOLD_L if g == lit else PAPER, 1.6)
		if b["known"].has(g):
			body.draw_string(f, Vector2(x0 + i * w, r.end.y - 5), SignBook.WORDS[g], HORIZONTAL_ALIGNMENT_CENTER, w, 6, GOLD_L)

func _draw_tablets(f: Font) -> void:
	for k in SignBook.TABLETS.size():
		var r := _tab_r(k)
		var have: bool = b["tablets"].has(k)
		var full: bool = String(b["tablets"].get(k, "")) == "full"
		_slab(r, Color(0.42, 0.33, 0.16) if k == tab and have else (Color(0.26, 0.23, 0.19) if have else Color(0.15, 0.13, 0.11)))
		body.draw_string(f, r.position + Vector2(8, 17), String(SignBook.TABLETS[k]["title"]) if have else "not found yet", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 26, 9, (GOLD_L if full else PAPER) if have else Color(1, 1, 1, 0.2))
		if full:
			body.draw_string(f, r.position + Vector2(r.size.x - 16, 17), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, GOLD_L)
	if not b["tablets"].has(tab):
		return
	var tb: Dictionary = SignBook.TABLETS[tab]
	var box := Rect2(200, 36, 420, 238)
	_slab(box, Color(0.36, 0.32, 0.26))
	var ln: Array = tb["lines"]
	var rh := minf(48.0, 178.0 / ln.size())
	for y in ln.size():
		var n: int = (ln[y] as Array).size()
		for x in n:
			var g: int = ln[y][x]
			var cx := box.get_center().x + (x - (n - 1) * 0.5) * 78.0
			var known: bool = b["known"].has(g)
			SignArt.sign(body, g, Rect2(cx - rh * 0.27, box.position.y + 10 + y * rh, rh * 0.54, rh * 0.54), GOLD_L if known else PAPER)
			var w: String = SignBook.WORDS[g] if known else ("(%s?)" % SignBook.WORDS[int(b["guess"][g])].to_lower() if b["guess"].has(g) else "· · ·")
			body.draw_string(f, Vector2(cx - 39, box.position.y + 10 + y * rh + rh * 0.54 + 11), w, HORIZONTAL_ALIGNMENT_CENTER, 78, 8, GOLD_L if known else Color(PAPER, 0.5))
	if String(b["tablets"][tab]) == "full":
		body.draw_multiline_string(f, Vector2(box.position.x + 14, box.end.y - 30), "“%s”" % tb["text"], HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 28, 11, 2, GOLD_L)
