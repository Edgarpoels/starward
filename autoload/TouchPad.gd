extends CanvasLayer
## Touch controls for phones and tablets, built for each scene.
##
## Each scene gets only what it needs (LAYOUTS below):
##   stick     a floating stick on the left: "all" or "h" (left/right only) send the arrow keys;
##             "point" is the same stick for driving: it only says which way to turn, the buttons drive
##             "analog" sends no keys, the scene reads stick_vector() (modern flight controls)
## A button's key may be a name such as "thrust" instead of a key: the scene asks held("thrust").
##   primary   one big button (72 dp) under the right thumb
##   secondary one 56 dp button beside it
##   context   up to three 48 dp buttons above them
##   more      up to two more 48 dp buttons outside that arc
##   lift      canvas pixels the thumb buttons stand higher, clear of a strip along the foot of the scene
## A button whose key is "shoot" keeps the finger that slides off it: aim_vector() says which way it was pushed.
##   top       up to four 48 dp buttons down one edge ("top_side": "left" or "right", under COMMS)
## Menus, talk panels and shop screens get no pad at all.
## A scene or overlay can declare its own layout with func touch_controls() -> Dictionary.
##
## Buttons are named by action (FIRE, WARP), and press real keys through _send(), so scene
## code does not change. A button with a hold time draws a ring that fills while it is held.
## Sizes are in dp from the real screen, so a 72 dp button is the same size on every phone.
##
## No double hits: the pad turns off Godot's own touch-to-mouse copy and makes its own,
## only for touches that do not start on a pad button. A tap on FIRE never also presses
## the scene button underneath it.
##
## Gestures (stage 2), for every scene: two fingers on the scene become Godot's own
## InputEventMagnifyGesture (pinch: factor > 1 when the fingers spread) and InputEventPanGesture
## (delta = how far the two fingers moved, in canvas pixels), so a scene adds a few lines to zoom
## and pan. A layout with "long_press": true holds a scene tap back for a moment: holding still
## for LONG_S is a right-click (boarding: move or attack), a quick tap is a click, moving is a drag.
## On the web on Android a card on the Title offers full screen once per session.
##
## Settings: Touch controls Auto / On / Off, on the Title screen (user://settings.cfg).
## Test flags: --touch (force on), --touchdpi=<scale> (pretend screen density, 2.625 = Pixel 7).

signal mode_changed

const SETTINGS := "user://settings.cfg"
const MODES := ["auto", "on", "off"]
const PRIMARY_DP := 72.0
const SECONDARY_DP := 56.0
const CONTEXT_DP := 48.0
const EDGE_DP := 16.0
const STICK_DP := 60.0          # stick radius: a 120 dp circle
const GAP_DP := 8.0
const DEAD := 0.35              # stick dead zone, as a share of the radius
const TAP_S := 0.3              # a quick tap in the stick zone is passed to the scene as a click
const TAP_MOVE_DP := 10.0
const RIM := 0.95               # the analog stick pushed this far out (of 1) is a full burn, like THRUST
const LONG_S := 0.5             # hold still this long for a long-press (a right-click)

const CREAM := Color(0.94, 0.93, 0.89)
const GOLD := Color(0.88, 0.7, 0.24)
const FILL := Color(0.12, 0.3, 0.23, 0.5)
const FILL_DOWN := Color(0.3, 0.6, 0.45, 0.7)

## Each button: [label, key, hold seconds (0 = none)].
const LAYOUTS := {
	# modern controls in space: push the stick the way you want to go, THRUST (or the stick at its rim) burns along the nose
	"Encounter": {"stick": "analog",
		"primary": ["FIRE", KEY_SPACE], "secondary": ["THRUST", "thrust"],
		"context": [["SHIELDS", KEY_F], ["WARP", KEY_G, 3.0], ["FIRE 2", KEY_E]],
		"top": [["PAUSE", KEY_P], ["SHIP", KEY_TAB], ["BRAKE", KEY_X], ["POWER", KEY_R]], "top_side": "left"},
	# like the ship (owner, 24 Dec): the stick steers, one button goes forwards, one goes back
	"RoverSurface": {"stick": "point",
		"primary": ["DRIVE", "drive"], "secondary": ["REVERSE", "reverse"],
		"context": [["BOOST", KEY_SHIFT], ["FIRE", KEY_F], ["JETS", KEY_SPACE]], "more": [["SCAN", KEY_Q], ["ACTION", KEY_E]],
		"top": [["GUIDE", KEY_G], ["MAP", KEY_Z], ["WEAPON", KEY_R]], "top_side": "left"},
	"SpaceFlight": {"stick": "analog",
		"primary": ["THRUST", "thrust"], "secondary": ["BRAKE", KEY_X],
		"context": [["ORBIT", KEY_E], ["VIEW", KEY_V]], "top": [["MAP", KEY_M]]},
	"StarportDeck": {"stick": "h", "primary": ["ENTER", KEY_E], "secondary": ["RUN", KEY_SHIFT]},
	# fights on foot (owner, 1 Jan): SHOOT held aims by itself at the nearest; slid off the button, the thumb aims
	"RuinExplore": {"stick": "analog", "word": "WALK", "lift": 76.0,
		"primary": ["SHOOT", "shoot"], "secondary": ["ROLL", KEY_N],
		"context": [["STRIKE", KEY_R], null, ["USE", KEY_F]],
		"top": [["TURN ↻", KEY_E], ["HEAL", KEY_H], ["NEXT ▸", KEY_TAB]], "top_side": "left"},
	# boarding: orders are the scene's own buttons; no arrows, so the camera never pans by surprise
	# PAUSE, STANCE and the orders are already on its bar; only FLASH and SEAL are added, up the right edge
	# long-press = right-click: move or attack with the squad you picked; pinch zooms, two fingers pan
	# the stick walks one person (BoardDrive), NEXT is the next one
	"CloseCombat": {"stick": "analog", "word": "WALK", "lift": 126.0,
		"primary": ["SHOOT", "shoot"], "secondary": ["ROLL", KEY_N],
		"context": [["STRIKE", KEY_R], null, ["FLASH", KEY_F]],
		"top": [["TURN ↻", KEY_Q], ["HEAL", KEY_H]], "top_side": "left", "long_press": true},
	# these have their own buttons or drag controls
	"OrbitalScan": {}, "Hangar": {}, "Recruit": {}, "Armoury": {}, "Depot": {}, "TalkPanel": {}, "LockPanel": {},
	"Title": {}, "CrewCreate": {}, "Intro": {}, "StarMap": {}, "Ending": {},
}
## Overlays found inside the current scene that change the layout while they are shown.
const OVERLAYS := ["CloseCombat", "Hangar", "Recruit", "Armoury", "Depot", "TalkPanel", "LockPanel"]

var mode := "auto"
var active := false
var scene_name := ""
var scene: Node
var layout: Dictionary = {}
var layout_key := ""
var buttons: Array = []         # {label, key, hold, centre, r, down_by, t}
var stick := {}                 # {idx, origin, pos, engaged, t, keys}
var stick_mode := ""
var mouse_idx := -1             # the touch that plays the mouse for the scene
var mouse_at := Vector2.ZERO
var pad_touches := {}           # touch index -> button index
var dpi_override := 0.0
var sent: Array = []            # last keys sent, for tests
var draw_node: Node2D
var portrait: Control
var scan_t := 0.0
var demo_steer := "--touchsteer" in OS.get_cmdline_user_args()
var demo_t := 0.0
var last_sig := ""
var free := {}                  # scene touches (not on the pad or stick): index -> where they are
var gesture := {}               # two fingers: {a, b, d (their distance), c (their middle)}
var pending := {}               # a held-back tap in a long-press scene: {idx, pos, t, fired}
var fs_card: Control            # the Android full-screen offer
var fs_asked := false
var fs_force := "--fsprompt" in OS.get_cmdline_user_args()   # show the full-screen offer off Android too (tests, recordings)
const SYNTH_DEVICE := 77     # marks the mouse events the pad makes, so it never eats its own

func _ready() -> void:
	layer = 90
	# the pad must hear touches while the game is paused (a guide card, PAUSE in a fight):
	# it makes the mouse copy of every touch, so without this no tap reaches any button
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--touchdpi="):
			dpi_override = float(a.get_slice("=", 1))
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		mode = str(cfg.get_value("touch", "mode", "auto"))
	draw_node = Node2D.new()
	draw_node.draw.connect(_draw_pad)
	add_child(draw_node)
	_build_portrait()
	_build_fs_card()
	_apply_mode()

# ---------------------------------------------------------------- settings

func wanted() -> bool:
	match mode:
		"on": return true
		"off": return false
	return DisplayServer.is_touchscreen_available() or "--touch" in OS.get_cmdline_user_args()

func set_mode(m: String) -> void:
	mode = m if m in MODES else "auto"
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("touch", "mode", mode)
	cfg.save(SETTINGS)
	_apply_mode()
	mode_changed.emit()

func next_mode() -> void:
	set_mode(MODES[(MODES.find(mode) + 1) % MODES.size()])

func mode_label() -> String:
	return "TOUCH " + {"auto": "AUTO", "on": "ON", "off": "OFF"}[mode]

func _apply_mode() -> void:
	_release_all()
	active = wanted()
	# the pad makes its own mouse copy of touches, so pad taps never reach the scene
	Input.emulate_mouse_from_touch = not active
	set_process(true)
	_rebuild()

# ---------------------------------------------------------------- sizes

## Screen pixels per dp: the screen density.
func density() -> float:
	if dpi_override > 0.0:
		return dpi_override
	var s := DisplayServer.screen_get_scale()
	if OS.has_feature("mobile") and s <= 1.0:
		s = maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	return maxf(s, 1.0)

## Game pixels (the 640 x 360 canvas) for a size in dp.
func px(dp: float) -> float:
	var stretch := get_viewport().get_final_transform().x.x
	if stretch <= 0.0:
		stretch = 1.0
	# kept between 0.6 and 1.5 canvas pixels a dp, so a big monitor or a headless test stays sane
	return clampf(dp * density() / stretch, dp * 0.6, dp * 1.5)

# ---------------------------------------------------------------- scenes

## Main calls this when it changes scene.
func on_scene(node: Node, name: String) -> void:
	scene = node
	scene_name = name
	_rebuild()

## Kept for scenes written for the old pad (the round station): off = tap to walk, only BACK (Esc).
## New scenes should declare func touch_controls() -> Dictionary instead.
## The owner is the scene asking: a scene rebuilt before the old one leaves cannot be undone by the old one.
var dpad_on := true
var dpad_owner: Object = null
func set_dpad(on: bool, owner: Object = null) -> void:
	if on and owner != null and dpad_owner != null and is_instance_valid(dpad_owner) and owner != dpad_owner:
		return
	dpad_on = on
	dpad_owner = null if on else owner
	_rebuild()

func _find_layout() -> Array:
	# a guide card waiting for Next pauses the game: no pad, or BACK covers Next (22 Dec audit)
	if Guide.next_b != null and Guide.next_b.is_visible_in_tree():
		return ["guide", {}]
	for p in get_tree().get_nodes_in_group("whole_screen"):        # the bridge, a find, the station list: only their own buttons
		if p.is_visible_in_tree():
			return ["whole", {}]
	if not dpad_on:
		return ["no-dpad", {"context": [["BACK", KEY_ESCAPE]]}]
	for p in get_tree().get_nodes_in_group("puzzle"):              # a door puzzle has the whole screen (PuzzlePanel)
		if p.is_visible_in_tree():
			return ["puzzle", {}]
	# the comms panel covers the scene and anything open in it
	var main := get_tree().root.get_node_or_null("Main")
	if main and main.get("comms") and main.comms.visible:
		return ["comms", {}]
	# a visible overlay inside the scene wins: boarding, the hangar, a shop, a talk panel
	if scene and is_instance_valid(scene):
		var o := _overlay_in(scene, 0)
		if not o.is_empty():
			return o
		if scene.has_method("touch_controls"):
			return [scene_name + "*", scene.touch_controls()]
	return [scene_name, LAYOUTS.get(scene_name, {})]

func _overlay_in(n: Node, depth: int) -> Array:
	for c in n.get_children():
		if not (c is CanvasItem) or not c.visible:
			continue
		if c.has_method("touch_controls") and c != scene:
			return [str(c.get_path()) + "*", c.touch_controls()]
		var s: Script = c.get_script()
		if s:
			var base := s.resource_path.get_file().get_basename()
			if base in OVERLAYS:
				return [base, LAYOUTS.get(base, {})]
		if depth < 2:
			var r := _overlay_in(c, depth + 1)
			if not r.is_empty():
				return r
	return []

func _rebuild() -> void:
	var found := _find_layout() if active else ["off", {}]
	var lay: Dictionary = found[1]
	var vr0 := get_viewport().get_visible_rect()
	var sig := "%s|%s|%.2f|%s" % [found[0], str(lay), px(PRIMARY_DP), str(vr0.size)]
	if sig == last_sig:
		return
	last_sig = sig
	layout_key = found[0]
	_release_all()
	layout = lay
	buttons.clear()
	stick_mode = str(layout.get("stick", ""))
	var vr := get_viewport().get_visible_rect()
	var W := vr.size.x
	var H := vr.size.y
	var m := px(EDGE_DP)
	var gap := px(GAP_DP)
	var P := px(PRIMARY_DP) * 0.5
	var S := px(SECONDARY_DP) * 0.5
	var C := px(CONTEXT_DP) * 0.5
	H -= float(layout.get("lift", 0.0))
	var pc := Vector2(W - m - P, H - m - P)
	if layout.has("primary"):
		_add(layout["primary"], pc, P)
	var sc := Vector2(pc.x - P - gap - S, H - m - S)
	if layout.has("secondary"):
		_add(layout["secondary"], sc, S)
	# context buttons in an arc above the thumb buttons
	var spots := [Vector2(pc.x, pc.y - P - gap - C),
		Vector2(sc.x - S * 0.3, sc.y - S - gap - C - P * 0.35),
		Vector2(sc.x - S - gap - C, H - m - C)]
	if not layout.has("primary"):
		spots = [Vector2(W - m - C, H - m - C), Vector2(W - m - 3 * C - gap, H - m - C), Vector2(W - m - C, H - m - 3 * C - gap)]
	var ctx: Array = layout.get("context", [])
	for i in mini(ctx.size(), 3):
		if ctx[i] != null:                         # null: that place stays empty, so the fight behind it can be seen
			_add(ctx[i], spots[i], C)
	# two more outside the arc, each just clear of the two it sits between
	var more: Array = layout.get("more", [])
	for i in mini(more.size(), 2):
		var a: Vector2 = [spots[0], spots[1]][i]
		var b: Vector2 = [spots[1], spots[2]][i]
		var far := 2.0 * C + gap * 0.75
		var out := (b - a).orthogonal().normalized()
		if out.dot(pc - (a + b) * 0.5) > 0.0: out = -out
		_add(more[i], (a + b) * 0.5 + out * sqrt(maxf(far * far - a.distance_squared_to(b) * 0.25, C * C)), C)
	H = vr.size.y
	# the top column runs down the right edge, under the COMMS button
	var top: Array = layout.get("top", [])
	var tx := m * 0.5 + C if str(layout.get("top_side", "right")) == "left" else W - m * 0.5 - C
	var n_top := mini(top.size(), 4)
	var pitch := 2 * C + gap
	if n_top > 1:
		pitch = minf(pitch, (H - m - 40.0 - 2 * C) / float(n_top - 1))   # big buttons on a small screen: close up
	for i in n_top:
		_add(top[i], Vector2(tx, 40.0 + C + i * pitch), C)
	draw_node.queue_redraw()

func _add(spec: Array, centre: Vector2, r: float) -> void:
	buttons.append({"label": String(spec[0]), "key": spec[1], "hold": float(spec[2]) if spec.size() > 2 else 0.0,
		"centre": centre, "r": r, "down_by": -1, "t": 0.0})

## Where the pad sits, for scenes that want to keep their own buttons clear of it.
func pad_rects() -> Array:
	var out := []
	for b in buttons:
		out.append(Rect2(b["centre"] - Vector2.ONE * b["r"], Vector2.ONE * b["r"] * 2.0))
	return out

# ---------------------------------------------------------------- input

func _process(delta: float) -> void:
	scan_t -= delta
	if scan_t <= 0.0:
		scan_t = 0.25
		_rebuild()
		_update_portrait()
		_update_fs_card()
	var held := false
	for b in buttons:
		if b["down_by"] != -1:
			b["t"] += delta
			held = true
	if held or not stick.is_empty():
		draw_node.queue_redraw()
	if not pending.is_empty() and not pending["fired"]:
		pending["t"] += delta
		draw_node.queue_redraw()
		if pending["t"] >= LONG_S:
			pending["fired"] = true            # held still: a right-click where the finger is
			_mouse_click(pending["pos"], MOUSE_BUTTON_RIGHT)
	if demo_steer:
		_demo_thumb(delta)
	# a finger resting in the stick zone with no movement becomes a stick after a moment
	if not stick.is_empty() and not stick["engaged"]:
		stick["t"] += delta

## --touchsteer: a pretend left thumb sweeps the analog stick round, and the right thumb
## holds THRUST now and then and taps FIRE, so a recording shows the modern controls at work.
func _demo_thumb(delta: float) -> void:
	if not stick_mode in ["analog", "point"]:
		return
	demo_t += delta
	if demo_t < 1.0:
		return
	var R := px(STICK_DP)
	var home := Vector2(px(EDGE_DP) + R, get_viewport().get_visible_rect().size.y - px(EDGE_DP) - R)
	var a := -0.6 + (demo_t - 1.0) * 0.55
	var reach := 0.55 + 0.5 * (0.5 + 0.5 * sin(demo_t * 0.9))     # now and then right out to the rim
	stick = {"idx": 90, "origin": home, "pos": home + Vector2.from_angle(a) * R * reach, "engaged": true, "t": 1.0, "keys": []}
	for i in buttons.size():
		var b: Dictionary = buttons[i]
		var want := false
		if b["key"] is String and b["key"] == "thrust":
			want = fmod(demo_t, 5.0) > 3.2
		elif b["key"] is String and b["key"] == "drive":
			want = fmod(demo_t, 9.0) < 6.0
		elif b["key"] is String and b["key"] == "reverse":
			want = fmod(demo_t, 9.0) > 6.8
		elif b["label"] == "FIRE" and stick_mode == "analog":
			want = fmod(demo_t, 2.0) < 0.5
		if want and b["down_by"] == -1:
			_press(i, 91 + i)
		elif not want and b["down_by"] == 91 + i:
			_unpress(91 + i)

func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != SYNTH_DEVICE:
		# a desktop mouse (or --touch testing) can press the pad buttons too
		var hit := _button_at(event.position)
		if event.pressed and hit >= 0:
			_press(hit, -10)
			get_viewport().set_input_as_handled()
		elif not event.pressed and pad_touches.has(-10):
			_unpress(-10)
			get_viewport().set_input_as_handled()

func _touch(idx: int, pos: Vector2, down: bool) -> void:
	if down:
		var hit := _button_at(pos)
		if hit >= 0:
			_press(hit, idx)
			return
		if stick_mode != "" and stick.is_empty() and _in_stick_zone(pos) and not _scene_button_at(pos):
			stick = {"idx": idx, "origin": pos, "pos": pos, "engaged": false, "t": 0.0, "keys": []}
			return
		free[idx] = pos
		if free.size() == 2 and gesture.is_empty():
			# a second finger on the scene: the pair pinch and pan, and the first stops being the mouse
			if not pending.is_empty():
				pending = {}                       # its tap was held back: nothing happens
			elif mouse_idx != -1:
				_mouse_button(mouse_at, false)
			mouse_idx = -1
			var ids: Array = free.keys()
			gesture = {"a": ids[0], "b": ids[1], "d": _gap(), "c": _mid()}
			return
		if free.size() > 2 or not gesture.is_empty():
			return
		if mouse_idx == -1:
			mouse_idx = idx
			if layout.get("long_press", false) and not _scene_button_at(pos):
				pending = {"idx": idx, "pos": pos, "t": 0.0, "fired": false}
				mouse_at = pos
			else:
				_mouse_button(pos, true)
		return
	free.erase(idx)
	if not gesture.is_empty() and (gesture["a"] == idx or gesture["b"] == idx):
		gesture = {}                               # the other finger stays down but does nothing
		return
	if pad_touches.has(idx):
		_unpress(idx)
	elif not stick.is_empty() and stick["idx"] == idx:
		var tap: bool = not stick["engaged"] and stick["t"] < TAP_S
		var at: Vector2 = stick["origin"]
		_stick_keys([])
		stick = {}
		draw_node.queue_redraw()
		if tap and mouse_idx == -1:
			# a quick tap: the scene gets it as a click (a door, a star, a tile)
			_mouse_button(at, true)
			_mouse_button(at, false)
	elif idx == mouse_idx:
		if not pending.is_empty() and pending["idx"] == idx:
			if not pending["fired"]:
				_mouse_button(pending["pos"], true)        # a quick tap after all: a click
				_mouse_button(pending["pos"], false)
			pending = {}
			draw_node.queue_redraw()
		else:
			_mouse_button(pos, false)
		mouse_idx = -1

func _drag(idx: int, pos: Vector2) -> void:
	if free.has(idx):
		free[idx] = pos
	if not gesture.is_empty() and (gesture["a"] == idx or gesture["b"] == idx):
		var d := _gap()
		var c := _mid()
		if gesture["d"] > 1.0 and d > 1.0 and absf(d / gesture["d"] - 1.0) > 0.002:
			var mg := InputEventMagnifyGesture.new()
			mg.factor = d / gesture["d"]
			mg.position = _to_window(c)
			_gesture(mg)
		if c != gesture["c"]:
			var pg := InputEventPanGesture.new()
			pg.delta = c - gesture["c"]
			pg.position = _to_window(c)
			_gesture(pg)
		gesture["d"] = d
		gesture["c"] = c
		return
	if idx == mouse_idx and not pending.is_empty() and pending["idx"] == idx:
		if pending["fired"]:
			return                                 # the long-press is done: the rest of this touch is ignored
		if pos.distance_to(pending["pos"]) <= px(TAP_MOVE_DP):
			return
		_mouse_button(pending["pos"], true)        # it moved: a drag after all, from where it began
		pending = {}
		draw_node.queue_redraw()
	if not stick.is_empty() and stick["idx"] == idx:
		stick["pos"] = pos
		if not stick["engaged"] and pos.distance_to(stick["origin"]) > px(TAP_MOVE_DP):
			stick["engaged"] = true
		if stick["engaged"]:
			if stick_mode in ["analog", "point"]:
				_stick_dirs()          # only keeps the base under the finger
			else:
				_stick_keys(_stick_dirs())
	elif pad_touches.has(idx):
		if buttons[pad_touches[idx]]["key"] is String and buttons[pad_touches[idx]]["key"] == "shoot":
			buttons[pad_touches[idx]]["at"] = pos           # aiming: it stays pressed wherever the thumb goes
			draw_node.queue_redraw()
			return
		# sliding off a button lets it go; sliding onto another presses that one
		var hit := _button_at(pos)
		if hit != pad_touches[idx]:
			_unpress(idx)
			if hit >= 0:
				_press(hit, idx)
	elif idx == mouse_idx:
		var ev := InputEventMouseMotion.new()
		ev.position = _to_window(pos)
		ev.global_position = ev.position
		ev.relative = _to_window(pos) - _to_window(mouse_at)
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		mouse_at = pos
		_parse(ev)

## The analog stick: x and y from -1 to 1, zero inside the dead zone, rescaled so the push
## grows smoothly from the dead zone to the rim. Zero when no finger is on it.
func stick_vector() -> Vector2:
	if not active or stick.is_empty() or not stick["engaged"]:
		return Vector2.ZERO
	var v: Vector2 = (stick["pos"] - stick["origin"]) / px(STICK_DP)
	var l := minf(v.length(), 1.0)
	if l < DEAD * 0.6:
		return Vector2.ZERO
	return v.normalized() * clampf((l - DEAD * 0.6) / (1.0 - DEAD * 0.6), 0.0, 1.0)

## The analog stick pushed right out to its rim: a full burn along the nose (owner, 22 Dec).
func at_rim() -> bool:
	return stick_mode == "analog" and stick_vector().length() >= RIM

## Is a named pad button (such as "thrust") held down? The stick at its rim counts as THRUST.
func held(id: String) -> bool:
	if id == "thrust" and at_rim():
		return true
	for b in buttons:
		if b["key"] is String and b["key"] == id and b["down_by"] != -1:
			return true
	return false

## which way the thumb on a button has slid off it (length 1), zero while it is still on the button
func aim_vector(id: String) -> Vector2:
	for b in buttons:
		if b["key"] is String and b["key"] == id and b["down_by"] != -1:
			var v: Vector2 = Vector2(b.get("at", b["centre"])) - b["centre"]
			return v.normalized() if v.length() > float(b["r"]) * 0.9 else Vector2.ZERO
	return Vector2.ZERO

func _stick_dirs() -> Array:
	var r := px(STICK_DP)
	var v: Vector2 = (stick["pos"] - stick["origin"]) / r
	if v.length() > 1.0:
		# the base follows a finger that runs past the edge
		stick["origin"] = stick["pos"] - v.normalized() * r
		v = v.normalized()
	var out := []
	if v.x < -DEAD: out.append(KEY_LEFT)
	if v.x > DEAD: out.append(KEY_RIGHT)
	if stick_mode != "h":
		if v.y < -DEAD: out.append(KEY_UP)
		if v.y > DEAD: out.append(KEY_DOWN)
	return out

func _stick_keys(now: Array) -> void:
	if stick.is_empty():
		return
	for k in stick["keys"]:
		if not k in now:
			_send(k, false)
	for k in now:
		if not k in stick["keys"]:
			_send(k, true)
	stick["keys"] = now

func _press(i: int, idx: int) -> void:
	var b: Dictionary = buttons[i]
	pad_touches[idx] = i
	b["at"] = b["centre"]
	if b["down_by"] == -1:
		b["t"] = 0.0
		if b["key"] is int:
			_send(b["key"], true)
	b["down_by"] = idx
	draw_node.queue_redraw()

func _unpress(idx: int) -> void:
	var i: int = pad_touches.get(idx, -1)
	pad_touches.erase(idx)
	if i < 0 or i >= buttons.size():
		return
	var b: Dictionary = buttons[i]
	if b["down_by"] == idx and not i in pad_touches.values():
		b["down_by"] = -1
		if b["key"] is int:
			_send(b["key"], false)
	draw_node.queue_redraw()

func _release_all() -> void:
	for idx in pad_touches.keys():
		_unpress(idx)
	_stick_keys([])
	stick = {}
	free = {}
	gesture = {}
	if not pending.is_empty():
		pending = {}
		mouse_idx = -1
	if mouse_idx != -1:
		_mouse_button(mouse_at, false)
		mouse_idx = -1

func _button_at(pos: Vector2) -> int:
	for i in buttons.size():
		var b: Dictionary = buttons[i]
		# a little slack round each button, as fingers are wider than they look
		if pos.distance_to(b["centre"]) <= b["r"] * 1.1:
			return i
	return -1

func _in_stick_zone(pos: Vector2) -> bool:
	var vr := get_viewport().get_visible_rect()
	return pos.x < vr.size.x * 0.45 and pos.y > vr.size.y * 0.3

## A scene button under the finger keeps the touch, so the stick never steals a button.
func _scene_button_at(pos: Vector2) -> bool:
	return _button_under(get_tree().root, pos)

func _button_under(n: Node, pos: Vector2) -> bool:
	if n is CanvasItem and not n.visible:
		return false
	if n is BaseButton and not n.disabled:
		if n.has_method("_has_point"):             # a slim key answers a little above itself too
			if n._has_point(pos - n.global_position):
				return true
		elif n.get_global_rect().has_point(pos):
			return true
	for c in n.get_children():
		if c != self and _button_under(c, pos):
			return true
	return false

func _to_window(pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * pos

func _mouse_button(pos: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	mouse_at = pos
	_parse(ev)

func _mouse_click(pos: Vector2, button: MouseButton) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = down
		ev.position = _to_window(pos)
		ev.global_position = ev.position
		ev.button_mask = (MOUSE_BUTTON_MASK_RIGHT if button == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT) if down else 0
		_parse(ev)

func _gap() -> float:
	var g: Array = free.values()
	return (g[0] as Vector2).distance_to(g[1]) if g.size() >= 2 else 0.0

func _mid() -> Vector2:
	var g: Array = free.values()
	return ((g[0] as Vector2) + (g[1] as Vector2)) * 0.5 if g.size() >= 2 else Vector2.ZERO

## Gestures go straight to the viewport, after this event: through Input.parse_input_event
## Godot 4.3 delivers a gesture twice (a pinch to twice the gap read as four times)
func _gesture(ev: InputEvent) -> void:
	ev.device = SYNTH_DEVICE
	get_viewport().push_input.call_deferred(ev)

func _parse(ev: InputEvent) -> void:
	ev.device = SYNTH_DEVICE
	Input.parse_input_event(ev)

func _send(key: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = down
	sent.append([key, down])
	if sent.size() > 40:
		sent.pop_front()
	Input.parse_input_event(ev)

# ---------------------------------------------------------------- drawing

func _draw_pad() -> void:
	if not active:
		return
	var font := ThemeDB.fallback_font
	for b in buttons:
		var c: Vector2 = b["centre"]
		var r: float = b["r"]
		var down: bool = b["down_by"] != -1
		draw_node.draw_circle(c, r, FILL_DOWN if down else FILL)
		draw_node.draw_arc(c, r - 1.0, 0, TAU, 40, GOLD, 1.5, true)
		if b["hold"] > 0.0 and down:
			var k := clampf(b["t"] / b["hold"], 0.0, 1.0)
			draw_node.draw_arc(c, r - 3.0, -PI / 2, -PI / 2 + TAU * k, 40, CREAM, 3.0, true)
		if down and b["key"] is String and aim_vector(b["key"]) != Vector2.ZERO:      # aiming by hand: an arrow off the button
			var av := aim_vector(b["key"])
			draw_node.draw_line(c + av * r, c + av * (r + 16.0), CREAM, 3.0, true)
			draw_node.draw_circle(c + av * (r + 16.0), 4.0, CREAM)
		var fs := int(clampf(r * 0.42, 8.0, 14.0))
		var label: String = b["label"]
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > r * 1.8:
			fs = maxi(7, int(fs * r * 1.8 / w))
			w = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_node.draw_string(font, c + Vector2(-w * 0.5, fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CREAM)
		if b["hold"] > 0.0 and not down:
			var hs := "hold"
			var hw := font.get_string_size(hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
			draw_node.draw_string(font, c + Vector2(-hw * 0.5, r * 0.62), hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(CREAM, 0.7))
	if not pending.is_empty() and pending["t"] > 0.12 and not pending["fired"]:
		# a ring fills under a finger held still: full means right-click
		var k: float = clampf((pending["t"] - 0.12) / (LONG_S - 0.12), 0.0, 1.0)
		draw_node.draw_arc(pending["pos"], px(22.0), -PI / 2, -PI / 2 + TAU * k, 32, CREAM, 2.5, true)
	if stick_mode == "":
		return
	var R := px(STICK_DP)
	if stick.is_empty() or not stick["engaged"]:
		# a faint ring shows where the stick lives
		var vr := get_viewport().get_visible_rect()
		var home := Vector2(px(EDGE_DP) + R, vr.size.y - px(EDGE_DP) - R)
		draw_node.draw_arc(home, R, 0, TAU, 48, Color(GOLD, 0.35), 1.0, true)
		var t: String = {"all": "MOVE", "analog": str(layout.get("word", "STEER")), "point": "STEER"}.get(stick_mode, "◀ TILT ▶" if scene_name == "OrbitalScan" else "◀ WALK ▶")
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		draw_node.draw_string(font, home + Vector2(-tw * 0.5, 3), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(CREAM, 0.45))
		return
	var o: Vector2 = stick["origin"]
	var p: Vector2 = stick["pos"]
	draw_node.draw_circle(o, R, Color(FILL, 0.3))
	var rim := at_rim()
	draw_node.draw_arc(o, R, 0, TAU, 48, CREAM if rim else GOLD, 3.0 if rim else 1.5, true)
	if rim:
		# at the rim: a full burn, and the ring says so
		var word := "RUN" if layout.has("word") else "FULL BURN"
		var fw := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		draw_node.draw_string(font, o + Vector2(-fw * 0.5, -R - 4.0), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CREAM)
	var k2: Vector2 = o + (p - o).limit_length(R)
	draw_node.draw_circle(k2, R * 0.4, FILL_DOWN)

# ---------------------------------------------------------------- portrait

func _build_portrait() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 128
	add_child(cl)
	portrait = Control.new()
	portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait.mouse_filter = Control.MOUSE_FILTER_STOP
	portrait.visible = false
	portrait.draw.connect(_draw_portrait)
	cl.add_child(portrait)

func _portrait_wanted() -> bool:
	if "--portrait" in OS.get_cmdline_user_args():
		return true
	if not (OS.has_feature("web_android") or OS.has_feature("web_ios") or (OS.has_feature("web") and active)):
		return false
	var ws := DisplayServer.window_get_size()
	return ws.y > ws.x

func _update_portrait() -> void:
	var want := _portrait_wanted()
	if want != portrait.visible:
		portrait.visible = want
		portrait.queue_redraw()

func _draw_portrait() -> void:
	var vr := get_viewport().get_visible_rect()
	portrait.draw_rect(Rect2(Vector2.ZERO, vr.size), Color(0.02, 0.03, 0.05, 0.96))
	var c := vr.size * 0.5 + Vector2(0, -30)
	# a phone turning on its side
	var tall := Rect2(c + Vector2(-70, -40), Vector2(44, 80))
	var wide := Rect2(c + Vector2(10, -22), Vector2(80, 44))
	portrait.draw_rect(tall, Color(CREAM, 0.5), false, 3.0)
	portrait.draw_rect(wide, GOLD, false, 3.0)
	portrait.draw_arc(c + Vector2(-10, -10), 34, -PI * 0.9, -PI * 0.35, 16, GOLD, 3.0, true)
	var font := ThemeDB.fallback_font
	for row in [["Turn your phone sideways", 26, GOLD, 70], ["Starward plays in landscape.", 16, CREAM, 100]]:
		var w := font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1]).x
		portrait.draw_string(font, Vector2(vr.size.x * 0.5 - w * 0.5, c.y + row[3]), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1], row[2])

# ---------------------------------------------------------------- full screen (web on Android)

## On a phone browser the address bar eats a sixth of the screen. The Title offers full screen
## once per session; the browser only allows it straight after a tap, which this card is.
func _fs_wanted() -> bool:
	if fs_asked or scene_name != "Title" or portrait.visible:
		return false
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		return false
	return OS.has_feature("web_android") or fs_force

func _build_fs_card() -> void:
	var UIK = load("res://src/scenes/ui_kit.gd")
	var cl := CanvasLayer.new()
	cl.layer = 110
	add_child(cl)
	fs_card = PanelContainer.new()
	fs_card.theme = UIK.make_theme()            # the game's buttons, as on the Title under it
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.05, 0.95)
	sb.border_color = GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	fs_card.add_theme_stylebox_override("panel", sb)
	fs_card.process_mode = Node.PROCESS_MODE_ALWAYS
	var v := VBoxContainer.new()
	v.add_child(UIK.label("Play full screen?", GOLD, 11))
	v.add_child(UIK.label("The browser bar takes part of the screen.", CREAM, 8))
	var row := HBoxContainer.new()
	var yes: Button = UIK.button("FULL SCREEN", func():
		fs_asked = true
		fs_card.visible = false
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN), 110)
	var no: Button = UIK.button("NOT NOW", func():
		fs_asked = true
		fs_card.visible = false, 90)
	for b in [yes, no]:
		b.custom_minimum_size.y = 30
		row.add_child(b)
	v.add_child(row)
	fs_card.add_child(v)
	fs_card.visible = false
	cl.add_child(fs_card)

func _update_fs_card() -> void:
	var want := _fs_wanted()
	if want != fs_card.visible:
		fs_card.visible = want
		if want:
			fs_card.reset_size()
			var vr := get_viewport().get_visible_rect()
			fs_card.position = Vector2(vr.size.x - fs_card.size.x - 12.0, 24.0)
