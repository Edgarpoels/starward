extends CanvasLayer
## Game controller support for every version (Windows, web, Android).
## Like the touch pad, it turns the controller into the key presses every screen already
## understands, so each scene needs no controller code of its own.
##
##   Left stick / D-pad  → arrow keys (steer, walk, turn)
##   A                   → Space (fire, thrust, next). When the pointer is showing, A clicks instead.
##   B                   → Esc (back)
##   X                   → X (brake)        Y → E (enter, orbit, use a door)
##   LB                  → Q (special)      RB → F
##   LT                  → G                RT → Space (fire)
##   Back/View           → V (view)         Start/Menu → M (map)
##   L3 → Z     R3 → D
##   Right stick         → moves a pointer for menus and buttons
## F11 on the keyboard switches full screen on and off.
##
## Menus: a screen in the group "pad_menu" (the title screen) has no ship to steer, so there the
## left stick and D-pad step the pointer from button to button and A presses the button.
## A pop-over with its own buttons joins that group too: it is the menu for as long as it is on screen.
## A screen that is sometimes a menu and sometimes not (the orbit view, the rover) joins "pad_scene" and answers
## pad_state(): "menu" (all of it is a menu now), "dpad" (the stick flies or drives; the D-pad steps through the
## buttons on screen and A presses them) or "" (every button of the controller belongs to the game).
## What the buttons do is written along the green line at the foot of the screen, where it covers nothing.
## A browser only shows a controller to the page after one of its buttons is pressed, and a
## controller the browser does not know arrives with the web's own button numbers: both handled below.

const DEAD := 0.45
const POINTER_SPEED := 300.0          # canvas pixels a second at full tilt
const POINTER_SHOW_S := 4.0           # the pointer hides after this long without moving

const BUTTON_KEYS := {
	JOY_BUTTON_A: KEY_SPACE,
	JOY_BUTTON_B: KEY_ESCAPE,
	JOY_BUTTON_X: KEY_X,
	JOY_BUTTON_Y: KEY_E,
	JOY_BUTTON_LEFT_SHOULDER: KEY_Q,
	JOY_BUTTON_RIGHT_SHOULDER: KEY_F,
	JOY_BUTTON_BACK: KEY_V,
	JOY_BUTTON_START: KEY_M,
	JOY_BUTTON_LEFT_STICK: KEY_Z,
	JOY_BUTTON_RIGHT_STICK: KEY_D,
	JOY_BUTTON_DPAD_UP: KEY_UP,
	JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
	JOY_BUTTON_DPAD_LEFT: KEY_LEFT,
	JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT,
}

var held := {}                        # key → true while the controller holds it
var pointer := Vector2(320, 180)      # in canvas pixels (640 × 360)
var pointer_t := 0.0                  # seconds the pointer stays visible
var a_clicked := false                # A went down as a click, so its release is a click too
var cursor: Control
var note: Label                       # "Controller connected" for a few seconds
var note_t := 0.0
var menu_was: Node = null             # the menu screen the pointer was last placed on

# A controller the browser cannot name arrives unmapped, with the W3C "standard gamepad" numbers.
const WEB_BUTTONS := {0: JOY_BUTTON_A, 1: JOY_BUTTON_B, 2: JOY_BUTTON_X, 3: JOY_BUTTON_Y,
	4: JOY_BUTTON_LEFT_SHOULDER, 5: JOY_BUTTON_RIGHT_SHOULDER, 8: JOY_BUTTON_BACK, 9: JOY_BUTTON_START,
	10: JOY_BUTTON_LEFT_STICK, 11: JOY_BUTTON_RIGHT_STICK,
	12: JOY_BUTTON_DPAD_UP, 13: JOY_BUTTON_DPAD_DOWN, 14: JOY_BUTTON_DPAD_LEFT, 15: JOY_BUTTON_DPAD_RIGHT}
const WEB_TRIGGERS := {6: KEY_G, 7: KEY_SPACE}

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	cursor = Control.new()
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.size = Vector2(640, 360)
	cursor.draw.connect(_draw_cursor)
	add_child(cursor)
	note = Label.new()
	note.add_theme_font_size_override("font_size", 7)
	note.add_theme_color_override("font_color", Color(0.94, 0.93, 0.89))
	note.position = Vector2(214, 349)
	note.size = Vector2(420, 11)
	note.clip_text = true
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.visible = false
	add_child(note)
	Input.joy_connection_changed.connect(_on_joy)
	if "--padtest" in OS.get_cmdline_user_args():
		_padtest.call_deferred()

## A check without a real controller: D-pad down, then A, on the title screen.
func _padtest() -> void:
	await get_tree().create_timer(2.0).timeout
	var steps := [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A]
	if "--padmap" in OS.get_cmdline_user_args():       # the star map: step to a star, pick it, then B twice
		GameState.goto("StarMap")
		await get_tree().create_timer(1.0).timeout
		steps = [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_B]
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--padshot="):
				get_viewport().get_texture().get_image().save_png(arg.substr(10))
	for step in steps:
		for down in [true, false]:
			var ev := InputEventJoypadButton.new()
			ev.button_index = step
			ev.pressed = down
			Input.parse_input_event(ev)
			await get_tree().create_timer(0.2).timeout
		var over := ""
		var list: Array = []
		if _menu() != null:
			_buttons(_menu(), list)
		for b in list:
			if _rect(b).has_point(pointer) and b is Button:
				over = (b as Button).text
		if step == JOY_BUTTON_A:
			for b in list:
				if b is Button:
					print("  ", (b as Button).text, " ", _rect(b))
		var where := ""
		for sc in get_tree().get_nodes_in_group("pad_menu"):
			where = "%s sel=%s" % [sc.name, sc.get("sel")]
		print("PADTEST at ", where)
		print("PADTEST button %d -> pointer %s on '%s', buttons %d" % [step, pointer, over, list.size()])
	get_tree().quit()

const HINTS := {
	"Encounter": "Stick: turn · A thrust · B or RT fire · Y gun 2 · LB missile · RB shields · X brake · LT warp · Start pause · Select board",
	"SpaceFlight": "Stick: fly · A thrust · X brake · Y orbit or dock · Start bridge · Select star map · D-pad then A: the buttons",
	"RoverSurface": "Stick: drive · A jets · Y action · LB scan · RB fire · LT field guide · Start bridge · D-pad then A: the buttons",
	"StarportDeck": "Stick: walk, push further to run · Y go in at a lit door · Start or Select: all stations · B back",
	"OrbitalScan": "Stick: turn, steer · A burn · Start bridge",
	"RuinExplore": "Stick: walk · R-stick or RT: aim, shoot · Y strike · X roll · B medkit · A use · LT grenade · LB/RB person · Start: gear, menu",
	"WarpCore": "Stick: walk · LB/RB change person · A tune the nearest coil · D-pad then A: the buttons",
}
const MENU_HINT := "Stick or D-pad: choose · A press · B back"
var scene_now := ""
## Main calls this on every change of scene
func scene_hint(scene_name: String) -> void:
	scene_now = scene_name

## what the buttons do here, along the foot of the screen (only with a controller connected)
func hint_text() -> String:
	if note_t > 0.0:
		return note_line
	if not on():
		return ""
	var m := _menu()
	if m != null:
		return String(m.call("pad_hint")) if m.has_method("pad_hint") else MENU_HINT
	var sc := _scene()
	if sc != null and sc.has_method("pad_hint") and String(sc.call("pad_hint")) != "":
		return sc.call("pad_hint")
	return HINTS.get(scene_now, "")

var note_line := ""
func _on_joy(device: int, connected: bool) -> void:
	note_line = ("Controller connected: %s" % Input.get_joy_name(device)) if connected else "Controller disconnected"
	note_t = 6.0

## a pretend controller for tests and pictures: fake = true, and fake_axes[JOY_AXIS_…] for the sticks
var fake := false
var fake_axes := {}
func on() -> bool:
	return fake or not Input.get_connected_joypads().is_empty()

func axis(a: int) -> float:
	if fake:
		return float(fake_axes.get(a, 0.0))
	var pads := Input.get_connected_joypads()
	return Input.get_joy_axis(pads[0], a) if not pads.is_empty() else 0.0

## which button a scene that reads the controller itself was sent, whatever the browser calls it (-1: none we know)
const LT := 100
const RT := 101
func code(event: InputEventJoypadButton) -> int:
	if OS.has_feature("web") and not Input.is_joy_known(event.device):
		if WEB_TRIGGERS.has(event.button_index):
			return LT if event.button_index == 6 else RT
		return WEB_BUTTONS.get(event.button_index, -1)
	return event.button_index

## The menu on top: the last screen or panel of the group "pad_menu" that is showing, else a screen that says it is one.
func _menu() -> Node:
	var top: Node = null
	for n in get_tree().get_nodes_in_group("pad_menu"):
		if n.is_inside_tree() and not n.is_queued_for_deletion() and (not n is CanvasItem or (n as CanvasItem).is_visible_in_tree()):
			top = n
	if top == null:
		var sc := _scene()
		if sc != null and String(sc.call("pad_state")) == "menu":
			top = sc
	return top

func _scene() -> Node:
	var top: Node = null
	for n in get_tree().get_nodes_in_group("pad_scene"):
		if n.is_inside_tree() and not n.is_queued_for_deletion() and (n as CanvasItem).is_visible_in_tree():
			top = n
	return top

## where the D-pad steps from button to button: the menu, or a screen whose stick is busy
func _stepper() -> Node:
	var m := _menu()
	if m != null:
		return m
	var sc := _scene()
	return sc if sc != null and String(sc.call("pad_state")) == "dpad" else null

## every place the pointer can step to on a menu: its buttons, and any points it offers (the stars of the map)
func _spots(m: Node, who: Array = []) -> Array:
	var list: Array = []
	_buttons(m, list)
	for extra in get_tree().get_nodes_in_group("pad_extra"):     # the guide's own button
		_buttons(extra, list)
	var out: Array = []
	for b in list:
		out.append(_rect(b))
		who.append(b)
	if m.has_method("pad_points"):
		for p in m.call("pad_points"):
			out.append(Rect2(Vector2(p) - Vector2(4, 4), Vector2(8, 8)))
	return out

const BACK_WORDS := ["back", "close", "leave", "done", "cancel", "exit", "skip", "not now", "x", "✕", "×"]
## B on a menu: press its way-out button if it has one. Returns false when there is none (then B is Esc).
func _press_back(m: Node) -> bool:
	var list: Array = []
	_buttons(m, list)
	for word in BACK_WORDS:
		for b in list:
			if b is Button:
				var t := (b as Button).text.strip_edges().to_lower()
				if t == word or t.begins_with(word + " ") or t.begins_with(word + "("):
					(b as BaseButton).pressed.emit()
					return true
	return false

func _buttons(root: Node, out: Array) -> void:
	for ch in root.get_children():
		if ch is CanvasItem and not (ch as CanvasItem).visible:
			continue
		if ch is Control and (ch is BaseButton and not (ch as BaseButton).disabled or ch.is_in_group("pad_click")) and (ch as Control).is_visible_in_tree():
			out.append(ch)
		_buttons(ch, out)

## Where a button is on the 640 x 360 canvas, whatever its parents' position and scale.
func _rect(b: Control) -> Rect2:
	var t := b.get_global_transform_with_canvas()
	return Rect2(t * Vector2.ZERO, t.basis_xform(b.size))

var aim: Control = null                # the button the pointer was stepped onto: it stays on it if the list scrolls
## Step the pointer to the nearest button in a direction (or to the first button when it is on none).
## Buttons a screen wants for itself while you fly (owner, 28 Dec: "the button for thrust does not work"), as
## {button: key}. A worn right stick used to bring the pointer up, and then A clicked instead of flying the ship.
var pressed_as := {}
var went_as := {}              # what each button was when it went down: it comes up as the same key
const SPACE := ["SpaceFlight", "StarMap", "OrbitalScan", "RoverSurface"]
func _own_keys() -> Dictionary:
	if _menu() != null:
		return {}
	var sc := _scene()
	return sc.call("pad_keys") if sc != null and sc.has_method("pad_keys") else {}

func _snap(dir: Vector2) -> void:
	var m := _stepper()
	if m == null:
		return
	var who: Array = []
	var list := _spots(m, who)
	if list.is_empty():
		return
	var on_one := false
	for b in list:
		if (b as Rect2).has_point(pointer):
			on_one = true
	var best = null
	var best_s := INF
	if not on_one:                      # not on a button yet: start on the top one
		for b in list:
			var c0: Vector2 = (b as Rect2).get_center()
			if best == null or c0.y * 4.0 + c0.x < best_s:
				best_s = c0.y * 4.0 + c0.x
				best = b
	for b in (list if on_one else []):
		var c: Vector2 = (b as Rect2).get_center()
		var d := c - pointer
		var s := d.length()
		if on_one and dir != Vector2.ZERO:
			var along := d.dot(dir)
			if along < 3.0:
				continue
			s = along + 2.5 * absf(d.dot(dir.orthogonal()))
		if s < best_s:
			best_s = s
			best = b
	if best == null:
		return
	pointer = (best as Rect2).get_center()
	aim = null
	var bi := list.find(best)
	if bi < who.size():
		aim = who[bi]
		var up: Node = (aim as Node).get_parent()
		while up != null and up != m.get_parent():
			if up is ScrollContainer:                # a button below the fold: the list moves to show it
				(up as ScrollContainer).ensure_control_visible(aim)
			up = up.get_parent()
	pointer_t = POINTER_SHOW_S
	_motion()
	cursor.queue_redraw()

## put the pointer on a place of the 640 x 360 canvas, ready for A
func step_to(p: Vector2) -> void:
	aim = null
	pointer = p
	pointer_t = POINTER_SHOW_S
	_motion()

## A direction from the stick or D-pad: a step between buttons on a menu, an arrow key anywhere else.
func _dir(key: Key, down: bool) -> void:
	if _menu() != null and not bool(held.get(key, false)):
		if down and not bool(held.get(-int(key), false)):
			_snap({KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN, KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT}[key])
		held[-int(key)] = down          # remembers the stick is held, so one push is one step
		return
	if down:
		pointer_t = 0.0
	_hold(key, down)

func _draw_cursor() -> void:
	if pointer_t <= 0.0:
		return
	var p := pointer
	var pts := PackedVector2Array([p, p + Vector2(0, 11), p + Vector2(3, 8), p + Vector2(6, 13), p + Vector2(8, 12), p + Vector2(5, 7), p + Vector2(9, 7)])
	cursor.draw_colored_polygon(pts, Color(0.94, 0.93, 0.89))
	pts.append(p)
	cursor.draw_polyline(pts, Color(0.11, 0.17, 0.13), 1.0, true)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton:
		var b: int = event.button_index
		if OS.has_feature("web") and not Input.is_joy_known(event.device):
			if WEB_TRIGGERS.has(b):
				_hold(WEB_TRIGGERS[b], event.pressed)
				get_viewport().set_input_as_handled()
				return
			b = WEB_BUTTONS.get(b, -1)
		var own: Dictionary = _own_keys()
		if own.has(b) or pressed_as.has(b):              # the ship's own buttons: A is the engine whatever the pointer does
			if event.pressed and not (b == JOY_BUTTON_A and aim != null and pointer_t > 0.0):
				pressed_as[b] = own[b] if own.has(b) else pressed_as[b]
				_hold(pressed_as[b], true)
				get_viewport().set_input_as_handled()
				return
			if not event.pressed and pressed_as.has(b):  # let go of what it pressed, even if the screen has changed since
				_hold(pressed_as[b], false)
				pressed_as.erase(b)
				get_viewport().set_input_as_handled()
				return
		if b == JOY_BUTTON_A and _menu() != null and pointer_t <= 0.0 and not a_clicked:
			_snap(Vector2.ZERO)             # first press on a menu: go to a button, then press it
		if b == JOY_BUTTON_B and event.pressed and _menu() != null and _press_back(_menu()):
			get_viewport().set_input_as_handled()
			return
		if b >= JOY_BUTTON_DPAD_UP and b <= JOY_BUTTON_DPAD_RIGHT and BUTTON_KEYS.has(b):
			if _menu() == null and _stepper() != null and not bool(held.get(BUTTON_KEYS[b], false)):
				if event.pressed:
					_snap({KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN, KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT}[BUTTON_KEYS[b]])
			else:
				_dir(BUTTON_KEYS[b], event.pressed)
		elif b == JOY_BUTTON_A and (pointer_t > 0.0 or a_clicked):
			if event.pressed:
				a_clicked = true
			_click(event.pressed)
			if not event.pressed:
				a_clicked = false
		elif BUTTON_KEYS.has(b):
			var k: int = BUTTON_KEYS[b]
			if b == JOY_BUTTON_START and scene_now in SPACE:
				k = KEY_B                           # out in space Start is the bridge and the captain's quarters (owner, 30 Dec)
			elif b == JOY_BUTTON_BACK and scene_now == "SpaceFlight":
				k = KEY_M                           # and Select the star map
			if event.pressed:
				went_as[b] = k
			_hold(int(went_as.get(b, k)), event.pressed)
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion:
		var v: float = event.axis_value
		match event.axis:
			JOY_AXIS_LEFT_X:
				_dir(KEY_LEFT, v < -DEAD)
				_dir(KEY_RIGHT, v > DEAD)
			JOY_AXIS_LEFT_Y:
				_dir(KEY_UP, v < -DEAD)
				_dir(KEY_DOWN, v > DEAD)
			JOY_AXIS_TRIGGER_LEFT:
				_hold(KEY_G, v > 0.5)
			JOY_AXIS_TRIGGER_RIGHT:
				_hold(KEY_SPACE, v > 0.5)
		if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] and absf(v) > DEAD and _menu() == null:
			pointer_t = 0.0

func _process(delta: float) -> void:
	if note_t > 0.0:
		note_t -= delta
	note.text = hint_text()
	note.visible = note.text != ""
	if not on():
		if pointer_t > 0.0:
			pointer_t = 0.0
			cursor.queue_redraw()
		return
	var m := _menu()
	if m != null:
		if m != menu_was or pointer_t <= 0.0:
			_snap(Vector2.ZERO)              # arriving at a menu: the pointer starts on a button
		pointer_t = POINTER_SHOW_S          # and stays in view while the menu is up
	elif menu_was != null:
		pointer_t = 0.0                     # left the menu: A is the fire and next button again
	menu_was = m
	if aim != null and (not is_instance_valid(aim) or not aim.is_visible_in_tree()):
		aim = null
	if aim != null and pointer_t > 0.0 and not _rect(aim).has_point(pointer):
		pointer = _rect(aim).get_center()
		_motion()
	var sc := _scene()
	var st := Vector2(axis(JOY_AXIS_RIGHT_X), axis(JOY_AXIS_RIGHT_Y))
	if m == null and sc != null and sc.has_method("pad_view") and bool(sc.call("pad_view")):
		st = Vector2.ZERO                   # this screen turns its own camera with the right stick
	if st.length() > 0.3:
		aim = null
		pointer = (pointer + st * st.length() * POINTER_SPEED * delta).clamp(Vector2.ZERO, Vector2(639, 359))
		pointer_t = POINTER_SHOW_S
		_motion()
	elif pointer_t > 0.0:
		pointer_t -= delta
	cursor.queue_redraw()

## The left stick as it is, for screens that walk freely (the spaceport ring): any direction, any
## strength 0..1. Zero inside the dead zone, with no controller, and while a menu is up.
const STICK_DEAD := 0.22
func stick() -> Vector2:
	if not on() or _menu() != null:
		return Vector2.ZERO
	var v := Vector2(axis(JOY_AXIS_LEFT_X), axis(JOY_AXIS_LEFT_Y))
	var m := v.length()
	if m < STICK_DEAD:
		return Vector2.ZERO
	return v / m * minf((m - STICK_DEAD) / (0.95 - STICK_DEAD), 1.0)

func _hold(key: Key, down: bool) -> void:
	if bool(held.get(key, false)) == down:
		return
	held[key] = down
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = down
	Input.parse_input_event(ev)

func _window_pos() -> Vector2:
	# canvas pixels → window pixels, through the stretch the game is drawn with
	return get_tree().root.get_final_transform() * pointer

func _motion() -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _window_pos()
	ev.global_position = ev.position
	Input.parse_input_event(ev)

func _click(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = _window_pos()
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(ev)

static func toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
