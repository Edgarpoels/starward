extends Control
## The ship's own rooms, from anywhere (owner, 30 Dec): the BRIDGE for orders, messages, hails, calls and supplies, and the
## CAPTAIN'S QUARTERS for the journal. Painted rooms and buttons, no walking. Everything outside waits while you are here.

const UI = preload("res://src/scenes/ui_kit.gd")
const MQ = preload("res://src/sim/MainQuest.gd")
const Supply = preload("res://src/sim/SupplyPod.gd")
const Cargo = preload("res://src/sim/CargoPod.gd")
const BRASS := Color("#7a5f24")
const GLASS := Color("#07141a")
const GLOW := Color("#7fd0ff")
const SHOW := Rect2(122, 24, 510, 302)      # the main screen
const LEFT_X := 6.0
## the painted bridge, set so that its own big screen fills the stage beside the keys (0..1 of the picture)
const PIC_SCREEN := Rect2(0.2155, 0.2385, 0.5650, 0.4115)
const VIEW := Rect2(134, 26, 494, 202)      # where that screen lands on the stage

signal messages
var main: Control                # Main.gd: who is on stage
var page := "orders"
var body: Control
var t := 0.0
var fuel := 0.0
var shells := 0
var leaf := 0                    # the journal's page
var call_sel := 0
var _tex := {}

func _init() -> void:
	add_to_group("pad_menu")
	add_to_group("whole_screen")          # (TouchPad.gd: no stick over it)
	visible = false

func _ready() -> void:
	position = Vector2(0, 16)
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true                     # the painting is bigger than the stage: money and fuel stay in view
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func touch_controls() -> Dictionary:
	return {}

func open(p := "orders") -> void:
	page = p
	leaf = 0
	visible = true
	var r := Supply.room(GameState.ship)
	fuel = float(r["fuel"])
	shells = int(r["missiles"])
	_build()

func close() -> void:
	visible = false

func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	queue_redraw()
	if is_instance_valid(body):
		for c in body.get_children():
			if c.has_meta("live"): c.queue_redraw()

func _art(p: String) -> Texture2D:
	if not _tex.has(p):
		_tex[p] = load(p) if ResourceLoader.exists(p) else null
	return _tex[p]

func _font() -> Font:
	return get_theme_default_font()

# --- the page ----------------------------------------------------------------------------------------

func _build() -> void:
	if is_instance_valid(body):
		body.queue_free()
	body = Control.new()
	body.size = size
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	var st = GameState.story
	var y := 26.0
	for e in [["orders", "ORDERS"], ["mail", "MESSAGES (%d)" % st.unread() if st.unread() > 0 else "MESSAGES"], ["hails", "HAILS (%d)" % st.hails().size() if not st.hails().is_empty() else "HAILS"],
			["call", "CALL A PORT"], ["supply", "SUPPLIES"], ["journal", "CAPTAIN'S QUARTERS" if page != "journal" else "BRIDGE"]]:
		var id: String = e[0]
		var b := _key(String(e[1]), func():
			if id == "mail":
				messages.emit()
			else:
				page = "orders" if id == "journal" and page == "journal" else id
				_build(), Vector2(LEFT_X, y), 110)
		b.name = "Key_" + id
		if page == id and id != "journal":
			b.add_theme_stylebox_override("normal", UI.key(true))
			b.add_theme_color_override("font_color", UI.INK)
		y += 34.0
	_key("BACK  (B)", close, Vector2(LEFT_X, 300), 110)
	match page:
		"orders": _orders()
		"hails": _hails()
		"call": _call()
		"supply": _supply()
		"journal": _journal()

func _key(text: String, cb: Callable, at: Vector2, w: float) -> Button:
	var b := UI.button(text, cb, w)
	b.add_theme_font_size_override("font_size", 8)
	b.position = at
	body.add_child(b)
	return b

func _text(s: String, at: Vector2, w: float, fs := 9, col: Color = UI.CREAM) -> Label:
	var l := UI.label(s, col, fs)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART        # (before its size, or the line stays as long as its words)
	l.add_theme_constant_override("line_spacing", 0)
	l.position = at
	l.custom_minimum_size = Vector2(w, 0)
	l.size = Vector2(w, 0)
	body.add_child(l)
	return l

func _height(s: String, w: float, fs: int) -> float:
	return _font().get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y

# --- orders: what to do next, and why ------------------------------------------------------------------

func _orders() -> void:
	var st = GameState.story
	var q: Dictionary = MQ.now(st)
	if q.is_empty():
		_text("The wave has been answered. The galaxy is yours to explore.", Vector2(SHOW.position.x + 120, 60), 370)
		return
	var x := VIEW.position.x + 112.0
	_text(String(q["title"]), Vector2(x, 32), 370, 13, UI.GOLD)
	var say := "“%s”" % q["say"]
	_text(say, Vector2(x, 53), 372, 8)
	var y := 59.0 + _height(say, 372, 8)
	_text("WHAT TO DO", Vector2(x, y), 200, 8, GLOW)
	y += 12.0
	for i in (q["do"] as Array).size():
		var line := "%d.  %s" % [i + 1, q["do"][i]]
		_text(line, Vector2(x, y), 372, 9)
		y += _height(line, 372, 9) + 2.0
	if String(q["where"]) != "" or MQ.TELLS.has(String(q["id"])):
		var goal := String(q["where"])
		if not GameState.galaxy.bodies.has(goal):
			var ld: Array = MQ.lead(st, GameState.galaxy.chart, GameState.ship.star, GameState.ship.skill("Navigation"))
			goal = String(ld[0])
			var way: Array = ld[1]
			if way.size() > 1:
				_text("%d jumps. The star map shows each one: next is %s." % [way.size(), place_name(String(way[0]))], Vector2(x + 198, 246), 176, 7)
		var w := place_name(goal)
		var b := _key("SET COURSE FOR " + w.to_upper(), func(): set_course(goal), Vector2(x, 244), 190)
		b.name = "Course"
	else:
		_key("OPEN THE STAR MAP", func(): _leave_for("StarMap"), Vector2(x, 244), 150)

func place_name(id: String) -> String:
	return String(GameState.galaxy.body(id)["name"]) if GameState.galaxy.bodies.has(id) else String(GameState.galaxy.chart.star(id).get("name", id))

func _flying() -> bool:
	return main != null and main.current != null and main.current.name in ["SpaceFlight", "StarMap"]

func set_course(id: String) -> void:
	var s = GameState.ship
	var here: bool = GameState.galaxy.bodies.has(id)
	if here:
		s.dest = id
	if here and s.star == "sol" and main != null and main.current != null and main.current.name == "SpaceFlight":
		main.current._dest_text()
		GameState.say("Course set for %s. Follow the green line." % place_name(id))
		close()
		return
	GameState.ctx["map_sel"] = "sol" if here else id
	if _flying() and not (here and s.star == "sol"):
		GameState.say("%s is marked on the star map." % place_name(id if not here else "sol"))
		_leave_for("StarMap")
	else:
		GameState.say("Course noted: %s. It is set when you leave here." % place_name(id))
		close()

func _leave_for(sc: String) -> void:
	if not _flying():
		GameState.say("First leave here: the star map opens in flight.")
		close()
		return
	close()
	GameState.goto(sc)

# --- hails: jobs nobody has to take ----------------------------------------------------------------------

func _hails() -> void:
	var st = GameState.story
	var list: Array = st.hails()
	var x := SHOW.position.x + 10.0
	_text("HAILS  ·  jobs you may take or leave", Vector2(x, 32), 400, 11, UI.GOLD)
	if list.is_empty():
		_text("Nobody is calling. New hails come in as the days pass. The jobs you have taken are in MESSAGES, under QUESTS.", Vector2(x, 56), 480)
		return
	var y := 54.0
	for i in mini(3, list.size()):
		var id: String = list[i]
		var q: Dictionary = st.side_quest(id)
		var say := "“%s”" % q["text"]
		_text(String(q["from"]) + "  ·  " + String(q["title"]), Vector2(x + 58, y), 420, 9, UI.GOLD)
		_text(say, Vector2(x + 58, y + 13), 424, 8)
		_key("TAKE IT  ·  %d MU" % int(float(q["reward"]) * float(st.d("reward"))), func(): st.answer_hail(id, true); GameState.notify(); _build(), Vector2(x + 58, y + 54), 130).name = "Take_%d" % i
		_key("NO, THANK YOU", func(): st.answer_hail(id, false); GameState.notify(); _build(), Vector2(x + 196, y + 54), 100)
		y += 86.0

# --- calling a port: what they pay for, before you fly there ---------------------------------------------

func ports() -> Array:
	var out: Array = [{"name": MQ.giver()["name"], "kind": "council"}, {"name": "Earth Orbital Spaceport", "kind": "earth"}]
	for id in GameState.galaxy.order:
		var b: Dictionary = GameState.galaxy.body(id)
		if b.has("station"):
			out.append({"name": b["station"]["name"], "kind": "station", "b": b})
	for c in GameState.story.colonies:
		out.append({"name": "%s colony" % c["name"], "kind": "colony", "c": c})
	return out

func _call() -> void:
	var s = GameState.ship
	var list := ports()
	call_sel = clampi(call_sel, 0, list.size() - 1)
	var x := SHOW.position.x + 10.0
	_text("CALL A PORT", Vector2(x, 32), 200, 11, UI.GOLD)
	for i in mini(8, list.size()):
		var b := _key(String(list[i]["name"]), func(): call_sel = i; _build(), Vector2(x, 54 + i * 30), 150)
		b.clip_text = true
		b.custom_minimum_size.x = 150
		b.size.x = 150
		if i == call_sel:
			b.add_theme_stylebox_override("normal", UI.key(true))
			b.add_theme_color_override("font_color", UI.INK)
	var p: Dictionary = list[call_sel]
	var says := ""
	var go := ""
	match String(p["kind"]):
		"council":
			var q: Dictionary = MQ.now(GameState.story)
			says = "“%s, Captain. %s” " % ["Still the same order", q["do"][0]] if not q.is_empty() else "“You did it, Captain.”"
			says += "\n\n%d days before the wave reaches Sol. You have found %d of 9 clues." % [int(GameState.story.days_left()), GameState.story.clues.size()]
		"earth":
			says = "“Spaceport here. We buy everything at Earth's price, refine it, and mend your ship. Fuel is %d MU a tonne.”\n\nYour hold would fetch %d MU as it is." % [int(s.FUEL_PRICE), roundi(_hold_mu())]
			go = "earth"
		"station":
			var stn: Dictionary = p["b"]["station"]
			var wants: Array = (stn["wants"] as Array).map(func(m): return String(GameState.galaxy.minerals.get(m, {}).get("name", m)).to_lower())
			says = "“%s calling. We pay %d%% of Earth's price, and %d%% for %s. Fuel is %d MU a tonne.”" % [stn["name"], roundi(float(stn["sell_x"]) * 100), roundi(float(stn.get("wants_x", 1.0)) * 100), ", ".join(wants), int(stn["fuel_mu"])]
			go = String(p["b"]["id"])
		"colony":
			var C = load("res://src/sim/Colonies.gd")
			var c: Dictionary = p["c"]
			says = "“All well here, Captain. We are %d people now, and growing.”\n\nIn store for you: %.1f t. Call in to collect it." % [int(C.population(c, GameState.story.day)), C.stock(c, GameState.story.day)]
			go = String(c["id"]) if GameState.galaxy.bodies.has(String(c["id"])) else String(c.get("star", ""))
	_text(String(p["name"]), Vector2(x + 166, 54), 320, 11, UI.GOLD)
	_text(says, Vector2(x + 166, 76), 322, 9)
	if go != "":
		_key("SET COURSE", func(): set_course(go), Vector2(x + 166, 292), 110)

func _hold_mu() -> float:
	var mu := 0.0
	for lot in GameState.ship.cargo: mu += GameState.ship.lot_value(lot)
	return mu

# --- supplies: a pod with fuel and missiles, and the pod that takes ore home ---------------------------------

func _supply() -> void:
	var s = GameState.ship
	var x := SHOW.position.x + 10.0
	_text("SUPPLIES, SENT OUT TO YOU", Vector2(x, 32), 400, 11, UI.GOLD)
	_text("A pod flies out with what you need. It costs %d times the Spaceport's price, and %d MU for the call." % [int(Supply.SUPPLY_X), int(Supply.CALL_MU)], Vector2(x, 52), 480, 9)
	var ly := _ly()
	if Supply.waiting(s):
		var w := Control.new()
		w.set_meta("live", true)
		w.position = Vector2(x, 84)
		w.draw.connect(func():
			if not Supply.waiting(s):
				_build.call_deferred()
				return
			w.draw_string(_font(), Vector2(0, 12), "On its way: %.0f t of fuel, %d missiles. Alongside in %d s." % [float(s.supply["fuel"]), int(s.supply["missiles"]), ceili(float(s.supply["left"]))], HORIZONTAL_ALIGNMENT_LEFT, 480, 10, GLOW))
		body.add_child(w)
	else:
		var r := Supply.room(s)
		fuel = clampf(fuel, 0.0, float(r["fuel"]))
		shells = clampi(shells, 0, int(r["missiles"]))
		_text("Fuel", Vector2(x, 82), 60, 10)
		_key("−", func(): fuel -= 5.0; _build(), Vector2(x + 62, 78), 26)
		_text("%.0f t" % fuel, Vector2(x + 96, 82), 50, 10, UI.GOLD)
		_key("+", func(): fuel += 5.0; _build(), Vector2(x + 146, 78), 26)
		_text("%.0f × %d MU = %d MU" % [fuel, int(Supply.fuel_mu(s)), int(fuel * Supply.fuel_mu(s))], Vector2(x + 190, 82), 280, 9, UI.PALE)
		_text("Missiles", Vector2(x, 112), 60, 10)
		_key("−", func(): shells -= 4; _build(), Vector2(x + 62, 108), 26)
		_text("%d" % shells, Vector2(x + 96, 112), 50, 10, UI.GOLD)
		_key("+", func(): shells += 4; _build(), Vector2(x + 146, 108), 26)
		_text("%d × %d MU = %d MU" % [shells, int(Supply.missile_mu()), int(shells * Supply.missile_mu())] if s.fitted_class("missile") > 0 else "no launcher fitted", Vector2(x + 190, 112), 280, 9, UI.PALE)
		var mu := Supply.cost(s, fuel, shells)
		_text("With the call: %d MU.   You have %d MU." % [int(mu), int(s.credits)] if mu > 0.0 else "The tank and the racks are full.", Vector2(x, 140), 480, 9)
		var b := _key("SEND IT", func():
			if Supply.order(s, GameState.story, fuel, shells, ly):
				Sound.play("zz_pod_launch", -4.0)
				GameState.say("Supply pod on its way. It finds you wherever you are.")
				GameState.notify()
			_build(), Vector2(x, 158), 110)
		b.name = "Order"
		b.disabled = mu <= 0.0 or s.credits < mu
	_text("SEND YOUR ORE HOME", Vector2(x, 206), 400, 11, UI.GOLD)
	if not Cargo.owned(s):
		_text("With a cargo pod of your own you can sell ore without flying back. It costs %d MU in the Spaceport's hangar." % int(Cargo.PRICE), Vector2(x, 226), 480, 9, UI.PALE)
	elif s.cargo.is_empty() and Cargo.state(s) == "home":
		_text("The cargo pod is aboard and the hold is empty.", Vector2(x, 226), 480, 9, UI.PALE)
	else:
		var cb := _key(Cargo.label(s), func():
			var p: Dictionary = Cargo.send(s, GameState.story, ly)
			if not p.is_empty():
				Sound.play("zz_pod_launch", -4.0)
				GameState.say("Pod away: %.1f t of ore for Earth." % float(p["t"]))
				GameState.notify()
			_build(), Vector2(x, 226), 260)
		cb.disabled = Cargo.state(s) != "home"

func _ly() -> float:
	return GameState.galaxy.chart.dist_ly("sol", GameState.ship.star)

# --- the captain's quarters: the journal --------------------------------------------------------------------

const PAGE_L := Rect2(150, 44, 226, 250)
const PAGE_R := Rect2(384, 44, 226, 250)
const INK_COL := Color("#33291c")
const PER_LEAF := 5

func _journal() -> void:
	var st = GameState.story
	var log: Array = st.journal
	var leaves := maxi(1, ceili(log.size() / float(PER_LEAF)))
	leaf = clampi(leaf, 0, leaves - 1)
	var y := PAGE_L.position.y + 26.0
	if log.is_empty():
		_ink("Day %d. A new command, and clean pages." % int(st.day), Vector2(PAGE_L.position.x + 12, y), 202, 9)
	for e in log.slice(leaf * PER_LEAF, (leaf + 1) * PER_LEAF):
		var line := "Day %d.  %s" % [int(e["day"]), e["text"]]
		var room := PAGE_L.end.y - 24.0 - y
		if room < 20.0:
			break
		var l := _ink(line, Vector2(PAGE_L.position.x + 12, y), 202, 8)
		var h := minf(_height(line, 202, 8), room)
		l.clip_text = false
		l.max_lines_visible = maxi(1, int(room / 11.0))
		y += h + 6.0
	if leaf < leaves - 1:
		_key("◀ EARLIER", func(): leaf += 1; _build(), Vector2(PAGE_L.position.x + 8, 272), 70)
	if leaf > 0:
		_key("LATER ▶", func(): leaf -= 1; _build(), Vector2(PAGE_L.end.x - 78, 272), 70)
	# the right-hand page: what stands now, and a line of your own
	var q: Dictionary = MQ.now(st)
	var x := PAGE_R.position.x + 12.0
	y = PAGE_R.position.y + 26.0
	if not q.is_empty():
		_ink("%s." % q["title"], Vector2(x, y), 202, 10)
		y += 16.0
		for line in q["do"]:
			_ink("•  " + String(line), Vector2(x, y), 202, 8)
			y += _height("•  " + String(line), 202, 8) + 2.0
	y += 8.0
	var open_jobs: Array = st.quests.keys().filter(func(id): return st.quests[id]["state"] == "active" and not st.quests[id].get("hail", false))
	_ink("Jobs in hand: %s" % (", ".join(open_jobs.slice(0, 5).map(func(id): return String(st.side_quest(id).get("title", id)))) if not open_jobs.is_empty() else "none") + (" and %d more." % (open_jobs.size() - 5) if open_jobs.size() > 5 else "."), Vector2(x, y), 202, 8)
	var note := LineEdit.new()
	note.name = "Note"
	note.placeholder_text = "Write a line of your own"
	note.max_length = 140
	note.add_theme_font_size_override("font_size", 8)
	for sn in ["normal", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.45)
		sb.border_color = INK_COL
		sb.border_width_bottom = 1
		sb.content_margin_left = 3
		note.add_theme_stylebox_override(sn, sb)
	note.add_theme_color_override("font_color", INK_COL)
	note.add_theme_color_override("caret_color", INK_COL)
	note.add_theme_color_override("font_placeholder_color", Color(INK_COL, 0.55))
	note.position = Vector2(x, 240)
	note.custom_minimum_size = Vector2(200, 18)
	note.size = Vector2(200, 18)
	note.text_submitted.connect(func(s: String): _keep(s))
	body.add_child(note)
	_key("KEEP IT", func(): _keep(note.text), Vector2(x, 270), 70)

func _keep(s: String) -> void:
	if s.strip_edges() == "":
		return
	GameState.story.write_log(s.strip_edges(), true)
	leaf = 0
	_build()

func _ink(s: String, at: Vector2, w: float, fs: int) -> Label:
	return _text(s, at, w, fs, INK_COL)

# --- drawing ----------------------------------------------------------------------------------------------

func _draw() -> void:
	var font := _font()
	var art := _art("res://assets/bridge/%s.jpg" % ("quarters" if page == "journal" else "bridge"))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0d1512"))
	if art and page != "journal":
		var ps := VIEW.size / PIC_SCREEN.size
		draw_texture_rect(art, Rect2(VIEW.position - PIC_SCREEN.position * ps, ps), false)
		if page != "orders":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.05, 0.5))
	elif art:
		draw_texture_rect(art, Rect2(0, -13, 640, 360), false)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.05, 0.2))
	elif page == "journal":
		draw_rect(Rect2(0, 0, 640, 200), Color("#2a2118"))
		draw_rect(Rect2(0, 200, 640, 134), Color("#4a3420"))
	else:
		for k in 60:
			var h := absi(hash(k * 7919))
			draw_rect(Rect2(h % 640, (h / 640) % 334, 1, 1), Color(1, 1, 1, 0.2 + 0.5 * float(h % 97) / 97.0))
	draw_rect(Rect2(0, 0, 122, 334), Color(0.03, 0.06, 0.05, 0.82))
	draw_line(Vector2(122, 0), Vector2(122, 334), BRASS, 1.0)
	draw_string(font, Vector2(8, 16), "THE BRIDGE" if page != "journal" else "THE QUARTERS", HORIZONTAL_ALIGNMENT_LEFT, 112, 10, UI.GOLD)
	if page == "journal":
		_draw_book(font)
		return
	if page != "orders" or art == null:
		draw_rect(SHOW.grow(3), Color("#2c3a31"))
		draw_rect(SHOW.grow(3), BRASS, false, 1.0)
		draw_rect(SHOW, Color(GLASS, 0.93))
	if page == "orders":
		var g := MQ.giver()
		var r := Rect2(VIEW.position + Vector2(8, 10), Vector2(94, 94))
		var face := _art(String(g["face"]))
		if face == null: face = _art(String(g["stand_in"]))
		draw_rect(r, Color("#12303a"))
		if face: draw_texture_rect(face, r, false)
		draw_rect(r, UI.GOLD, false, 1.0)
		draw_string(font, Vector2(r.position.x, r.end.y + 13), String(g["name"]), HORIZONTAL_ALIGNMENT_LEFT, 108, 8, UI.GOLD)
		draw_string(font, Vector2(r.position.x, r.end.y + 24), String(g["post"]), HORIZONTAL_ALIGNMENT_LEFT, 108, 7, UI.PALE)
		var n := MQ.number(GameState.story)
		var all: int = MQ.data()["steps"].size()
		draw_string(font, Vector2(r.position.x, r.end.y + 44), "Order %d of %d" % [mini(n + 1, all), all], HORIZONTAL_ALIGNMENT_LEFT, 108, 8, GLOW)
		for k in all:
			draw_rect(Rect2(r.position.x + k * 10, r.end.y + 50, 8, 4), UI.GOLD if k < n else Color(UI.PALE, 0.25))
		draw_multiline_string(font, Vector2(r.position.x, r.end.y + 74), "%d days until the wave reaches Sol" % int(GameState.story.days_left()), HORIZONTAL_ALIGNMENT_LEFT, 100, 8, 3, UI.CREAM)
	elif page == "hails":
		var list: Array = GameState.story.hails()
		var miner := _art("res://assets/bridge/hail_miner.jpg")
		for i in mini(3, list.size()):
			var r := Rect2(SHOW.position.x + 10, 54 + i * 86, 50, 50)
			var face2: Texture2D = main.comms._face(String(GameState.story.side_quest(list[i])["from"])) if main != null and main.comms != null else miner
			draw_rect(r, Color("#12303a"))
			if face2: draw_texture_rect(face2, r, false)
			draw_rect(r, Color(GLOW, 0.5 + 0.4 * sin(t * 4.0 + i)), false, 1.0)

func _draw_book(font: Font) -> void:
	draw_rect(Rect2(PAGE_L.position - Vector2(10, 8), Vector2(480, 268)), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(PAGE_L.position - Vector2(7, 6), Vector2(474, 262)), Color("#5a3a20"))
	for r in [PAGE_L, PAGE_R]:
		draw_rect(r, Color("#efe4c8"))
		for k in 12:
			draw_line(Vector2(r.position.x + 10, r.position.y + 34 + k * 17), Vector2(r.end.x - 10, r.position.y + 34 + k * 17), Color(0.45, 0.35, 0.2, 0.10), 1.0)
	for k in 8:
		draw_line(Vector2(376 + k, 44), Vector2(376 + k, 294), Color(0.25, 0.15, 0.08, 0.55 - 0.05 * absf(k - 4)), 1.0)
	draw_string(font, PAGE_L.position + Vector2(12, 17), "CAPTAIN'S LOG", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#7a4a1c"))
	draw_string(font, PAGE_R.position + Vector2(12, 17), "WHAT TO DO NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#7a4a1c"))
