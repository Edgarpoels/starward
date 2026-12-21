extends CanvasLayer
## On-screen controls for phones and tablets. Each button presses a real key
## (arrows, Space, E, Esc, X, V, M, G, F, D), so every scene that reads the keyboard
## works by touch with no changes. Multi-touch: steer and fire at the same time.
## Shown when the device has a touch screen, or with --touch. The PAD button hides it.

const PAD := 34.0
var root: Node2D
var shown := true
var toggle: TouchScreenButton
var esc_key: TouchScreenButton
var dpad_on := true

## a scene that walks by tapping (the station ring) hides the pad: only ESC stays
var dpad_owner: Object = null

func set_dpad(on: bool, who: Object = null) -> void:
	if on and who != null and dpad_owner != who:
		return                                       # another scene hid it since: leave it hidden
	dpad_owner = null if on else who
	dpad_on = on
	if root == null:
		return
	for c in root.get_children():
		if c != esc_key:
			(c as CanvasItem).visible = on
	if toggle:
		toggle.visible = on
	root.visible = true if not on else shown

func _ready() -> void:
	layer = 90
	var want := DisplayServer.is_touchscreen_available() or "--touch" in OS.get_cmdline_user_args()
	if not want:
		set_process(false)
		return
	root = Node2D.new()
	add_child(root)
	var vh := 360.0
	var vw := 640.0
	# left: arrows
	var cx := 58.0
	var cy := vh - 72.0
	_key(root, "▲", KEY_UP, Vector2(cx, cy - PAD))
	_key(root, "▼", KEY_DOWN, Vector2(cx, cy + PAD))
	_key(root, "◀", KEY_LEFT, Vector2(cx - PAD, cy))
	_key(root, "▶", KEY_RIGHT, Vector2(cx + PAD, cy))
	# right: actions
	var rx := vw - 44.0
	_key(root, "SPACE", KEY_SPACE, Vector2(rx, cy + 14.0), 1.3)
	_key(root, "E", KEY_E, Vector2(rx - PAD * 1.3, cy + 14.0))
	_key(root, "X", KEY_X, Vector2(rx - PAD * 1.3, cy + 14.0 - PAD))
	esc_key = _key(root, "ESC", KEY_ESCAPE, Vector2(rx, cy + 14.0 - PAD * 1.3))
	# a thin row of extra keys along the right edge
	var y := 70.0
	for k in [["V", KEY_V], ["M", KEY_M], ["G", KEY_G], ["F", KEY_F], ["D", KEY_D], ["Z", KEY_Z], ["⇧", KEY_SHIFT]]:
		_key(root, k[0], k[1], Vector2(vw - 14.0, y), 0.6)
		y += 22.0
	toggle = _key(self, "PAD", KEY_NONE, Vector2(vw - 14.0, 44.0), 0.6)
	toggle.pressed.connect(func():
		shown = not shown
		root.visible = shown)

func _tex(size: float, label: String) -> ImageTexture:
	var s := int(size)
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in s:
		for x in s:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d < size * 0.5 - 1.0:
				img.set_pixel(x, y, Color(0.12, 0.3, 0.23, 0.45))
			elif d < size * 0.5:
				img.set_pixel(x, y, Color(0.88, 0.7, 0.24, 0.7))
	return ImageTexture.create_from_image(img)

func _key(parent: Node, label: String, key: Key, at: Vector2, scale_k: float = 1.0) -> TouchScreenButton:
	var size := PAD * 0.9 * scale_k
	var b := TouchScreenButton.new()
	b.texture_normal = _tex(size, label)
	b.position = at - Vector2(size, size) * 0.5
	b.passby_press = true
	parent.add_child(b)
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", int(clampf(size * 0.32, 6.0, 11.0)))
	l.add_theme_color_override("font_color", Color(0.94, 0.93, 0.89))
	l.size = Vector2(size, size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	if key != KEY_NONE:
		b.pressed.connect(func(): _send(key, true))
		b.released.connect(func(): _send(key, false))
	return b

func _send(key: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = down
	Input.parse_input_event(ev)
