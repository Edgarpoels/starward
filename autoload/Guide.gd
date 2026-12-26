extends CanvasLayer

func _init() -> void:
	add_to_group("pad_extra")     # its Next button is one a controller can step to on a menu (autoload/Pad.gd)
## The guided first voyage (about 20–30 minutes). Chief Ines Marlow of Port Control walks a new
## captain through every screen, one step at a time: what is happening, what we do next, and
## which button does it. Reading steps pause the game; doing steps wait until the player has
## done the thing. Nothing hostile appears while the guide is on. "Skip tutorial" ends it.
## The step number lives in story.flags["tut"], so it is saved with the game.

const W := 640.0
const H := 360.0
const PANEL_W := 300.0

var root: Control
var panel: PanelContainer
var title_l: Label
var body_l: Label
var step_l: Label
var next_b: Button
var skip_b: Button
var scene: Node = null
var scene_name := ""
var hi := Rect2()             # highlight, canvas pixels
var t := 0.0
var memo := {}                # per-step scratch (start position, top speed...)
var shown := -1
var steps: Array = []

func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.draw.connect(_draw_hi)
	add_child(root)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.12, 0.09, 0.94)
	sb.border_color = Color("#E0B23E")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8; sb.content_margin_right = 8
	sb.content_margin_top = 5; sb.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(PANEL_W, 0)
	panel.size = Vector2(PANEL_W, 0)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var who := Label.new()
	who.text = "PORT CONTROL · Chief Ines Marlow"
	who.add_theme_font_size_override("font_size", 7)
	who.add_theme_color_override("font_color", Color("#9FC7AE"))
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(who)
	step_l = Label.new()
	step_l.add_theme_font_size_override("font_size", 7)
	step_l.add_theme_color_override("font_color", Color("#9FC7AE"))
	top.add_child(step_l)
	title_l = Label.new()
	title_l.add_theme_font_size_override("font_size", 10)
	title_l.add_theme_color_override("font_color", Color("#E0B23E"))
	v.add_child(title_l)
	body_l = Label.new()
	body_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_l.custom_minimum_size = Vector2(PANEL_W - 16, 0)
	body_l.add_theme_font_size_override("font_size", 8)
	body_l.add_theme_color_override("font_color", Color("#EFEDE3"))
	v.add_child(body_l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	skip_b = _btn("Skip tutorial", _skip)
	row.add_child(skip_b)
	next_b = _btn("Next ▶  (Space / A)", _next)
	row.add_child(next_b)
	root.visible = false
	steps = _script()

func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 8)
	b.pressed.connect(cb)
	return b

# --- state -----------------------------------------------------------------------------

func active() -> bool:
	var st = GameState.story
	return st != null and st.flags.has("tut") and not st.flags.has("tut_done")

func step_i() -> int:
	return int(GameState.story.flags.get("tut", 0))

## the world the present step sends you to (the flight draws the green way there)
func flight_dest() -> String:
	return String(steps[step_i()].get("dest", "")) if active() and step_i() < steps.size() else ""

func wants(tag: String) -> bool:
	return active() and step_i() < steps.size() and tag in steps[step_i()].get("tags", [])

func begin() -> void:
	# called when a new career starts; demos, tests and autoplay never get the guide
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			return
	GameState.story.flags["tut"] = 0

func on_scene(node: Node, name: String) -> void:
	scene = node
	scene_name = name
	memo = {}
	shown = -1

func _skip() -> void:
	GameState.story.flags["tut_done"] = true
	_hide()
	GameState.say("Tutorial off. Good luck, Captain.")

func _next() -> void:
	_advance()

func _advance() -> void:
	var i := step_i() + 1
	memo = {}
	shown = -1
	if i >= steps.size():
		GameState.story.flags["tut_done"] = true
		_hide()
		return
	GameState.story.flags["tut"] = i

func _hide() -> void:
	root.visible = false
	if get_tree().paused:
		get_tree().paused = false

# --- every frame -----------------------------------------------------------------------

func _process(delta: float) -> void:
	t += delta
	if not active() or scene == null or not is_instance_valid(scene) or step_i() >= steps.size():
		if root.visible:
			_hide()
		return
	var s: Dictionary = steps[step_i()]
	var where: String = s["scene"]
	if where != "any" and where != scene_name:
		if root.visible:
			_hide()
		return
	if scene.has_method("guide_quiet") and scene.guide_quiet():
		# the landing says what to do in its own top line; the card would cover the views
		if root.visible:
			_hide()
		return
	var w = s["wait"]
	var reading: bool = w is String and w == "next"
	if shown != step_i():
		shown = step_i()
		title_l.text = s["title"]
		body_l.text = TOUCH_TEXT.get(s["title"], s["text"]) if TouchPad.active else s["text"]
		next_b.text = "Next ▶" if TouchPad.active else "Next ▶  (Space / A)"
		step_l.text = "step %d of %d" % [step_i() + 1, steps.size()]
		next_b.visible = reading
		panel.reset_size()
	root.visible = true
	if reading and not get_tree().paused:
		get_tree().paused = true
	elif not reading and get_tree().paused:
		get_tree().paused = false
	# done yet?
	if w is Callable and bool(w.call(scene)):
		_advance()
		return
	if w is String and String(w).begins_with("scene:"):
		pass                                   # advanced in on_scene_loaded
	hi = _target_rect(s)
	_place(hi)
	root.queue_redraw()

func scene_loaded(name: String) -> void:
	# a "scene:" step is done as soon as that scene opens
	if not active() or step_i() >= steps.size():
		return
	var w = steps[step_i()]["wait"]
	if w is String and w == "scene:" + name:
		_advance()

func _input(event: InputEvent) -> void:
	if not root.visible or not next_b.visible:
		return
	var go := false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		go = true
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		go = true
	if go:
		get_viewport().set_input_as_handled()
		_advance()

# --- where to point --------------------------------------------------------------------

func _target_rect(s: Dictionary) -> Rect2:
	var tg = s.get("target", "")
	if tg is Rect2:
		return tg
	if tg is Callable:
		return tg.call(scene)
	if String(tg) == "":
		return Rect2()
	var b := _find_button(get_tree().root, String(tg))
	if b:
		return b.get_global_rect()
	return Rect2()

func _find_button(n: Node, prefix: String) -> Button:
	if n is Button and n.is_visible_in_tree() and (n as Button).text.begins_with(prefix) and n != next_b and n != skip_b:
		return n
	for c in n.get_children():
		var r := _find_button(c, prefix)
		if r:
			return r
	return null

func _place(r: Rect2) -> void:
	var ph := panel.size.y
	if active() and step_i() < steps.size() and String(steps[step_i()].get("dock", "")) == "low_right":
		# (audit P5) on Personnel the card sits just above the bottom buttons, over the race notes
		# and skill bars, never over the race buttons, the faces or the crew slots
		panel.position = Vector2(W - PANEL_W - 8.0, 316.0 - ph)
		return
	if active() and step_i() < steps.size() and String(steps[step_i()].get("dock", "")) == "over_begin":
		# at the start of the landing: clear of the top line, the bottom bar and the pad's BEGIN button
		panel.position = Vector2(W - PANEL_W - 8.0, (276.0 if TouchPad.active else 316.0) - ph)
		return
	if active() and step_i() < steps.size() and String(steps[step_i()].get("dock", "")) == "low_left":
		# over the hangar's numbers, clear of its bay tabs, Back button and part list
		panel.position = Vector2(8.0, 344.0 - ph)
		return
	var y := 20.0
	if r.size != Vector2.ZERO and r.get_center().y < 150.0:
		y = H - ph - 26.0
	var x := W - PANEL_W - 8.0
	if r.size != Vector2.ZERO and r.get_center().x > W * 0.55 and r.get_center().y < y + ph + 10.0 and r.end.y > y:
		x = 8.0
	if scene_name == "SpaceFlight":
		x = 8.0                                # the system map has the right-hand corner
		y = 34.0
	panel.position = _clear_corner(Vector2(x, y), r)

## While the player has something to do, the card must not lie over a button they may need
## (22 Dec audit: it covered the Trade Depot's Back button, so the tutorial could not go on).
## Keeps the usual place unless another corner covers fewer buttons. Looked at four times a second.
var corner_t := -1.0
var corner := Vector2.ZERO
var corner_step := -1
func _clear_corner(usual: Vector2, target: Rect2) -> Vector2:
	if next_b.visible:
		return usual                             # reading: the game is paused, nothing else to press
	if corner_step == step_i() and t < corner_t:
		return corner
	corner_step = step_i()
	corner_t = t + 0.25
	var rects: Array = []
	_button_rects(get_tree().root, rects)
	rects.append_array(TouchPad.pad_rects())
	var low := H - panel.size.y - 26.0
	var right := W - PANEL_W - 8.0
	var best := usual
	var best_n := 1000.0
	var tries: Array = [usual]
	if corner != Vector2.ZERO:
		tries.append(corner)                     # stay put rather than swap between equal places
	tries.append_array([Vector2(right, 20.0), Vector2(8.0, 20.0), Vector2(8.0, low), Vector2(right, low)])
	for c in tries:
		var card := Rect2(c, panel.size)
		var n := 0.0
		for b in rects:
			if card.intersects(b):
				n += 1.0
		if target.size != Vector2.ZERO and card.intersects(target):
			n += 3.0
		if n < best_n:
			best_n = n
			best = c
	corner = best
	return best

func _button_rects(n: Node, out: Array) -> void:
	if n is CanvasItem and not n.is_visible_in_tree():
		return
	if n is BaseButton and not n.disabled and n != skip_b and n != next_b:
		var r: Rect2 = n.get_global_rect()
		var sc := n.get_parent()
		while sc != null and not sc is ScrollContainer:
			sc = sc.get_parent()
		if sc != null:
			r = r.intersection((sc as Control).get_global_rect())     # only the part you can see in a list
		if r.size.x > 2.0 and r.size.y > 2.0 and r.intersects(Rect2(0, 0, W, H)):
			out.append(r)
	for c in n.get_children():
		_button_rects(c, out)

func _draw_hi() -> void:
	if hi.size == Vector2.ZERO:
		return
	var a := 0.8 + 0.2 * sin(t * 6.0)
	var g := Color(0.88, 0.70, 0.24, a)
	root.draw_rect(hi.grow(3.0 + 2.0 * sin(t * 6.0)), g, false, 2.0)
	# a small arrow from the panel towards the target
	var from := panel.position + panel.size * 0.5
	var to := hi.get_center()
	var dir := (to - from).normalized()
	var tip := to - dir * (hi.size.length() * 0.5 + 6.0)
	var base := tip - dir * 12.0
	var side := Vector2(-dir.y, dir.x) * 5.0
	root.draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), g)

# --- helpers used by the script ----------------------------------------------------------

static func _door(sc: Node, id: String) -> Rect2:
	if sc.has_method("door_rect"):
		return sc.door_rect(id)                      # the round station: the door's place on screen
	var cam: float = float(sc.get("cam")) if sc.get("cam") != null else 0.0
	for d in sc.get_script().get_script_constant_map()["DOORS"]:
		if d["id"] == id:
			return Rect2(float(d["x"]) - cam - 42.0, 140.0, 84.0, 126.0)
	return Rect2()

func _moved(sc: Node, prop: String, dist: float) -> bool:
	var p = sc.get(prop)
	if p == null:
		return false
	if not memo.has("start"):
		memo["start"] = p
	if p is Vector2:
		return (p as Vector2).distance_to(memo["start"]) > dist
	return absf(float(p) - float(memo["start"])) > dist

## the player fired the engine for about a second (the ship already circles Earth at launch,
## so its speed alone says nothing)
func _pushed(sc: Node) -> bool:
	if bool(sc.thrusting):
		memo["push"] = float(memo.get("push", 0.0)) + get_process_delta_time()
	return float(memo.get("push", 0.0)) > 0.8

func _braked(sc: Node) -> bool:
	var v: float = (sc.vel as Vector2).length()
	memo["top"] = maxf(float(memo.get("top", 0.0)), v)
	return memo["top"] > 0.6 and v < float(memo["top"]) * 0.35

## ore left the hold (not "the money went up": refuel first and it never does)
func _sold(_sc: Node) -> bool:
	var tonnes := 0.0
	for c in GameState.ship.cargo:
		tonnes += float(c.get("tonnes", 0.0))
	var most: float = maxf(float(memo.get("ore", 0.0)), tonnes)
	memo["ore"] = most
	return most <= 0.0 or tonnes < most - 0.01        # nothing to sell: do not wait for it

## The same steps in a phone's words: the pad's buttons, not keys (22 Dec audit).
const TOUCH_TEXT := {
	"Welcome, Captain": "I'm Chief Ines Marlow, Port Control. On this first voyage I'll walk you through everything, one step at a time: what is happening, what we do next, and which button does it. Tap Next when you have read each card. You can skip me at any time.",
	"Faces and names": "Tap a portrait to change it, and type in the box to change a name. 'Random crew' rolls a whole new crew. Take your time — this is your crew for the whole game.",
	"Walking": "Tap the floor where you want to go and your captain walks there. Try it now.",
	"Operations": "Tap the OPERATIONS door: your captain walks there and goes in.",
	"Back to the deck": "Tap BACK to close a room.",
	"The yard": "Tap 'Back to the deck', then walk round to the SHIP & TV YARD.",
	"The airlock": "Tap Back to close the hangar, then BACK to leave the yard, and walk round to the AIRLOCK. Time for your first flight.",
	"The Sol system": "This is your ship, just above Earth. The planets are where they really are around the Sun, only scaled down. The Moon is the small world right next to Earth. The little map shows the whole system, with you as the green arrow: tap it to make it bigger.",
	"Engines": "Push the stick on the left the way you want to go: the ship turns to face it and fires. Push it right to the edge, or hold THRUST, for a full burn. The flame shows the power. The nuclear reactor drives the ship, so flying here uses no fuel. Give it a push now.",
	"Braking": "In space nothing slows you down — there is no air. Hold BRAKE. Speed up a little, then brake.",
	"To the Moon": "Fly to the Moon: follow the green line. Slow down as you get close, then tap ORBIT.",
	"Choose a landing site": "Tap the map to choose where to land. Shorelines let you pump fuel, mountains hold richer ore but are steep, valleys hide buried ore. Seas and lava are no good. MINERALS shows where the ore is.",
	"Touch down gently": "Follow the line at the top: it always says what to do next. In space, push the stick up or down to keep the needle in the green. Then open the parachute or start the engine, and line up with the pad. To land, hold BURN to slow down and push the stick left or right to tilt. COMPUTER can fly you down to the last part.",
	"Driving": "Hold DRIVE to go forwards and REVERSE to back up. The stick only steers: point it where you want to face. JETS fires the jets for a hop. Drive about a bit.",
	"Scanner pulse": "Tap SCAN to send a scanner pulse. Ore deposits glint as the ring passes over them.",
	"Mining": "Drive onto a glinting deposit and tap ACTION to mine it. The ore goes into the TV's bin — and makes it heavier.",
	"Tools": "WEAPON changes tool and FIRE uses it: the stun bolt calms creatures, and later the seismic mortar finds buried ore and the net collects specimens.",
	"Back to the lander": "Drive back to the lander and tap ACTION: the ore goes into the ship's hold. Then launch back to orbit.",
	"Home to Earth": "Fly back to Earth and tap ORBIT to dock at the spaceport.",
	"If it ever comes to a fight": "The stick flies the ship. FIRE and FIRE 2 use your weapons, SHIELDS raises shields, BRAKE slows you and PAUSE stops the clock. You never have to fight: hold WARP to leave.",
	"Carry on": "Finish the conversation, then tap CONTINUE. If they stay near, hold WARP to leave.",
	"The stars are yours": "In flight, MAP opens the star map. Jumping to other stars costs fuel and days, and the wave keeps coming. That's everything, Captain — from here, you decide. Good luck!",
}

# --- the script --------------------------------------------------------------------------

func _script() -> Array:
	var TOP := Rect2(0, 0, 640, 16)
	return [
		# Personnel: making the crew
		{"scene": "CrewCreate", "wait": "next", "dock": "low_right", "title": "Welcome, Captain",
		"text": "I'm Chief Ines Marlow, Port Control. On this first voyage I'll walk you through everything, one step at a time: what is happening, what we do next, and which button does it. Press Next (Space, Enter, or A on a controller) when you have read each card. You can skip me at any time."},
		{"scene": "CrewCreate", "wait": "next", "dock": "low_right", "title": "Your crew",
		"text": "This is Personnel. The first card is you, the captain. The others are your officers: Navigation, Engineering, Science, Medicine and Communications. Each job wears its own uniform colour, so you can tell them apart on the deck."},
		{"scene": "CrewCreate", "wait": "next", "dock": "low_right", "title": "Faces and names", "target": "Random crew",
		"text": "Click a portrait to change it, and type in the box to change a name. 'Random crew' rolls a whole new crew. Take your time — this is your crew for the whole game."},
		{"scene": "CrewCreate", "wait": "scene:StarportDeck", "dock": "low_right", "title": "Ready to start", "target": "LAUNCH CAREER",
		"text": "When you are happy with your crew, press LAUNCH CAREER."},
		# the spaceport deck
		{"scene": "StarportDeck", "wait": "next", "title": "Earth Orbital Spaceport",
		"text": "This deck is your home port, high above Earth. Everything you need is behind these doors, and nothing can attack you here. Let's look round."},
		{"scene": "StarportDeck", "wait": "next", "title": "The status bar", "target": TOP,
		"text": "Along the top: MU is your money. Fuel is in tonnes (t) — the engines burn it. Cargo is what you carry. Hull is your ship's health. Day counts time. And the wave: a flare wave is crossing the galaxy towards Sol. The count shows how many days are left."},
		{"scene": "StarportDeck", "wait": func(sc): return _moved(sc, "px", 90.0), "title": "Walking",
		"text": "Walk round the ring with A and D or the arrow keys (the left stick on a controller). On a phone or tablet, tap the floor where you want to go. Try it now: walk a few steps."},
		{"scene": "StarportDeck", "wait": func(sc): return sc.open_door == "ops", "title": "Operations",
		"target": func(sc): return _door(sc, "ops"),
		"text": "Walk to OPERATIONS and press E (Y on a controller). You can also just click or tap a door: your captain walks there and goes in."},
		{"scene": "StarportDeck", "wait": "next", "title": "Your orders",
		"text": "Operations holds your orders, the Captain's Log and the bank. Read the briefing whenever you like: it explains why Earth is sending you out. You can also save here."},
		{"scene": "StarportDeck", "wait": func(sc): return sc.open_door == "", "title": "Back to the deck", "target": "Back to the deck",
		"text": "Press Esc (B on a controller) or 'Back to the deck' to close a room."},
		{"scene": "StarportDeck", "wait": func(sc): return sc.open_door == "trade", "title": "Trade Depot",
		"target": func(sc): return _door(sc, "trade"),
		"text": "Now walk to the TRADE DEPOT and go in. This is where you buy fuel and sell what you bring home."},
		{"scene": "StarportDeck", "wait": "next", "title": "Fuel", "target": "Fill tank",
		"text": "'Fill tank' buys fuel. Your tank is full today, but after every trip come here first. Fuel costs MU per tonne. Every [?] button in the game shows you the sum behind a number — try one whenever you are curious."},
		{"scene": "StarportDeck", "wait": "next", "title": "Selling",
		"text": "When you come back with ore, you sell it here. Its price is tonnes × price per tonne × purity, so pure ore from a good site is worth far more. Refine it here first and the metal sells for more still, at the MARKET."},
		{"scene": "StarportDeck", "wait": func(sc): return sc.open_door == "yard", "title": "The yard",
		"target": func(sc): return _door(sc, "yard"),
		"text": "Close the depot (Esc) and walk round to the SHIP & TV YARD."},
		{"scene": "StarportDeck", "wait": "next", "dock": "low_left", "title": "Upgrades",
		"text": "This is the hangar. SHIP, LANDER and ROVER at the top choose what you work on; drag to turn it round. Pick a part from the list, then a class (C2, C3…) to try it on: the numbers show the change. The rover is your TV for driving on planets: tracks climb slopes, jets hop, pontoons float. You pay with ore money, and each part opens new worlds."},
		{"scene": "StarportDeck", "wait": func(sc): return sc.open_door == "airlock", "title": "The airlock",
		"target": func(sc): return _door(sc, "airlock"),
		"text": "Close the hangar (Esc) and walk round to the AIRLOCK. Time for your first flight."},
		{"scene": "StarportDeck", "wait": "scene:SpaceFlight", "title": "Launch", "target": "Launch into the Sol System",
		"text": "Press 'Launch into the Sol System'."},
		# flying in Sol
		{"scene": "SpaceFlight", "wait": "next", "title": "The Sol system",
		"target": func(sc): return sc.minimap.get_global_rect(),
		"text": "This is your ship, just above Earth. The planets are where they really are around the Sun, only scaled down. The Moon is the small world right next to Earth. The little map in the corner shows the whole system, with you as the green arrow: click it or press N to make it bigger."},
		{"scene": "SpaceFlight", "wait": func(sc): return _pushed(sc), "title": "Engines",
		"text": "Push the way you want to go with WASD or the arrows (any direction with the stick): the ship turns to face it and fires. The flame shows the power. The nuclear reactor drives the ship, so flying here uses no fuel. Prefer steering? Press V (or CONTROLS) for steer-and-thrust: left/right turn, up forwards, down backwards. Give it a push now."},
		{"scene": "SpaceFlight", "wait": func(sc): return _braked(sc), "title": "Braking",
		"text": "In space nothing slows you down — there is no air. Hold X (or Shift; X on a controller) to brake. Speed up a little, then brake."},
		{"scene": "SpaceFlight", "wait": "next", "title": "Contacts",
		"text": "Ships far away show as arrows at the edge of the screen with their distance. A red ring means a ship that is chasing you. Sol is safe while I'm with you — but later, keep an eye on those arrows."},
		{"scene": "SpaceFlight", "wait": "scene:OrbitalScan", "title": "To the Moon", "dest": "moon",
		"text": "Fly to the Moon: follow the green line. Slow down as you get close — when the label says 'E: enter orbit', press E (Y on a controller)."},
		# orbit and landing
		{"scene": "OrbitalScan", "wait": "next", "title": "In orbit",
		"text": "From orbit your sensors measure the world: gravity, how far it is from the Sun, what kind of world it is. Each [?] opens the maths behind the number. The Moon's gravity is about one sixth of Earth's."},
		{"scene": "OrbitalScan", "wait": func(sc): return sc.mode == "analyse", "title": "Analyse", "target": "ANALYSE",
		"text": "Press ANALYSE to see what the ground and air are made of."},
		{"scene": "OrbitalScan", "wait": func(sc): return sc.mode == "map", "title": "The map", "target": "MAP",
		"text": "Now press MAP to see the whole surface laid out flat."},
		{"scene": "OrbitalScan", "wait": func(sc): return _moved(sc, "site", 0.0001), "title": "Choose a landing site",
		"text": "Click the map to choose where to land. Hover to read the ground: shorelines let you pump fuel, mountains hold richer ore but are steep, valleys hide buried ore. Seas and lava are no good. MINERALS shows where the ore is."},
		{"scene": "OrbitalScan", "wait": func(sc): return sc.mode in ["entry", "descent"], "title": "Land", "target": "LAND",
		"text": "Happy with the site? Press LAND."},
		{"scene": "OrbitalScan", "wait": "scene:RoverSurface", "title": "Touch down gently", "dock": "over_begin",
		"text": "Follow the line at the top: it always says what to do next. In space keep the needle in the green, then open the parachute or start the engine, line up with the pad, and land. For the landing hold BURN (Space, W, or A on a controller) to slow down and use A/D to tilt. COMPUTER can fly you down to the last part."},
		# on the surface
		{"scene": "RoverSurface", "wait": "next", "title": "On the surface",
		"text": "You've landed. This is your TV, the terrain vehicle. Gravity is weak here, so it bounces further and grips less than on Earth."},
		{"scene": "RoverSurface", "wait": func(sc): return _moved(sc, "rp", 25.0), "title": "Driving",
		"text": "W and S drive forwards and back, A and D steer. Space fires the jets for a hop. Drive about a bit."},
		{"scene": "RoverSurface", "wait": func(sc): return float(sc.pulse_cd) > 0.0, "title": "Scanner pulse",
		"text": "Press Q (or Tab; LB on a controller) to send a scanner pulse. Ore deposits glint as the ring passes over them."},
		{"scene": "RoverSurface", "wait": func(sc): return float(sc.load_t) > 0.0, "title": "Mining",
		"text": "Drive onto a glinting deposit and press E (Y) to mine it. The ore goes into the TV's bin — and makes it heavier."},
		{"scene": "RoverSurface", "wait": "next", "title": "Tools",
		"text": "R changes tool and F uses it: the stun bolt calms creatures, and later the seismic mortar finds buried ore and the net collects specimens."},
		{"scene": "RoverSurface", "wait": "scene:OrbitalScan", "title": "Back to the lander",
		"text": "Drive back to the lander and press E: the ore goes into the ship's hold. Then launch back to orbit."},
		{"scene": "OrbitalScan", "wait": "scene:SpaceFlight", "title": "Leave orbit", "target": "LEAVE ORBIT",
		"text": "Press LEAVE ORBIT to fly on."},
		{"scene": "SpaceFlight", "wait": "scene:StarportDeck", "title": "Home to Earth", "dest": "earth",
		"text": "Fly back to Earth and press E to dock at the spaceport."},
		# selling and the loop
		{"scene": "StarportDeck", "wait": func(sc): return _sold(sc), "title": "Sell your ore",
		"target": func(sc): return _door(sc, "trade") if sc.open_door == "" else Rect2(),
		"text": "Go into the TRADE DEPOT and sell your ore."},
		{"scene": "StarportDeck", "wait": "next", "title": "That is the loop",
		"text": "Well done! That is the heart of the game: survey a world, land, mine, bring it home, sell, and buy upgrades that open harder worlds. Next: meeting other ships."},
		{"scene": "StarportDeck", "wait": "scene:SpaceFlight", "title": "Launch again", "tags": ["meet"],
		"target": func(sc): return _door(sc, "airlock") if sc.open_door == "" else Rect2(),
		"text": "Go to the AIRLOCK and launch."},
		{"scene": "SpaceFlight", "wait": "scene:Encounter", "title": "A friendly ship", "tags": ["meet"],
		"text": "A survey ship is waiting just above Earth — follow its arrow and fly into it to meet it."},
		# meeting a ship
		{"scene": "Encounter", "wait": func(sc): return bool(sc.scanned), "title": "Scan first", "target": "SCAN",
		"text": "Press SCAN. The game waits while your sensors work, and then you see their hull, shields and weapons."},
		{"scene": "Encounter", "wait": func(sc): return sc.talk != null or sc.outcome != "", "title": "Hail them", "target": "HAIL",
		"text": "Press HAIL to call them. Wait for a reply. If nobody answers, they are raising their shields — that is the moment to think about leaving."},
		{"scene": "Encounter", "wait": "next", "title": "Talking",
		"text": "Choose what to say. Some races use words you only partly understand: your Communications officer fills in what they can, and you learn more each time you talk."},
		{"scene": "Encounter", "wait": "next", "title": "If it ever comes to a fight",
		"text": "W, A and D fly the ship. Space fires the laser, Q a missile, F raises shields, X brakes and P pauses. You never have to fight: you can always fly away instead."},
		{"scene": "any", "wait": func(sc): return scene_name != "Encounter", "title": "Carry on",
		"text": "Finish the conversation, then press CONTINUE. If they stay near, hold G to warp out."},
		{"scene": "any", "wait": "next", "title": "The stars are yours",
		"text": "In flight, M (Start on a controller) opens the star map. Jumping to other stars costs fuel and days, and the wave keeps coming. That's everything, Captain — from here, you decide. Good luck!"},
	]
