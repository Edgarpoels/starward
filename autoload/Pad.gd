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

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	cursor = Control.new()
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.size = Vector2(640, 360)
	cursor.draw.connect(_draw_cursor)
	add_child(cursor)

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
		if b == JOY_BUTTON_A and (pointer_t > 0.0 or a_clicked):
			if event.pressed:
				a_clicked = true
			_click(event.pressed)
			if not event.pressed:
				a_clicked = false
		elif BUTTON_KEYS.has(b):
			_hold(BUTTON_KEYS[b], event.pressed)
			if b >= JOY_BUTTON_DPAD_UP:
				pointer_t = 0.0
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion:
		var v: float = event.axis_value
		match event.axis:
			JOY_AXIS_LEFT_X:
				_hold(KEY_LEFT, v < -DEAD)
				_hold(KEY_RIGHT, v > DEAD)
			JOY_AXIS_LEFT_Y:
				_hold(KEY_UP, v < -DEAD)
				_hold(KEY_DOWN, v > DEAD)
			JOY_AXIS_TRIGGER_LEFT:
				_hold(KEY_G, v > 0.5)
			JOY_AXIS_TRIGGER_RIGHT:
				_hold(KEY_SPACE, v > 0.5)
		if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] and absf(v) > DEAD:
			pointer_t = 0.0

func _process(delta: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		if pointer_t > 0.0:
			pointer_t = 0.0
			cursor.queue_redraw()
		return
	var dev: int = pads[0]
	var st := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
	if st.length() > 0.2:
		pointer = (pointer + st * st.length() * POINTER_SPEED * delta).clamp(Vector2.ZERO, Vector2(639, 359))
		pointer_t = POINTER_SHOW_S
		_motion()
	elif pointer_t > 0.0:
		pointer_t -= delta
	cursor.queue_redraw()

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
