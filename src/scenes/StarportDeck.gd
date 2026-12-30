extends Control
## Earth Orbital Spaceport (LEO): one dark drum station (StationRing3D): a walk ring round a glass atrium
## with Earth below, six wedges off it. Walk with A/D or the arrow keys (round the ring), press E at a door,
## or tap/click the floor to walk there and a glowing door to go in. The room panels are as before.

const PE = preload("res://src/sim/PhysicsEconomy.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const CK = preload("res://src/scenes/crew_kit.gd")
const ART = preload("res://src/render/PixelArtGen.gd")
const Gear = preload("res://src/sim/Gear.gd")
const StationRing3D = preload("res://src/scenes/StationRing3D.gd")

# Painted deck (Gemini art: art/gemini/port/deck.jpg) shown 304 px tall; doors sit at fixed fractions of it.
const DECK_H := 304.0
const DECK_W := 820.0
const FLOOR_Y := 245.0          # feet line on the walkway
const DOOR_TOP := 140.0
const SIGN_Y := 121.0
const ASTRO_H := 72.0
const WALK_FRAMES := 6
const DOORS := [
	# ang: where the door opens off the ring (degrees); x: kept for old readers (the tutorial).
	# Each door opens a scene that already exists: no furnished rooms behind them.
	{"id": "ops", "name": "OPERATIONS", "x": 0.098 * DECK_W, "ang": 30.0, "col": Color(0.55, 0.8, 1.0)},
	{"id": "crew", "name": "PERSONNEL", "x": 0.300 * DECK_W, "ang": 81.4, "col": Color(0.75, 0.9, 0.7)},
	{"id": "yard", "name": "SHIP & TV YARD", "x": 0.500 * DECK_W, "ang": 132.9, "col": Color(1.0, 0.75, 0.4)},
	{"id": "trade", "name": "TRADE DEPOT", "x": 0.700 * DECK_W, "ang": 184.3, "col": Color(1.0, 0.85, 0.5)},
	{"id": "foundry", "name": "FOUNDRY", "x": 0.800 * DECK_W, "ang": 235.7, "col": Color(1.0, 0.5, 0.3)},
	{"id": "airlock", "name": "AIRLOCK", "x": 0.900 * DECK_W, "ang": 287.1, "col": Color(0.5, 1.0, 0.85)},
	{"id": "quarters", "name": "CREW QUARTERS", "x": 1.0 * DECK_W, "ang": 338.6, "col": Color(0.85, 0.75, 1.0)},
]

var px := 200.0
var hangar: Control = null       # the 3D hangar (src/scenes/Hangar.gd), opened from the yard
var hangar_demo_done := false
var yard_panel_only := false     # open the yard's counter without going on into the hangar
var face := 1.0
var cam := 0.0
var walk_t := 0.0
var open_door := ""
var panel: PanelContainer
var panel_box: VBoxContainer
var deck: Texture2D
var walk_sheet: Texture2D
var t := 0.0
var demo_walking := false
var depot: Control = null        # the Trade Depot room (src/scenes/Depot.gd)
var depot_demo_seeded := false
var ring: StationRing3D = null      # the station: draws the 3D ring and walks the captain round it
var pending_door := ""             # a door tapped from afar: opened when the captain reaches it
var last_step_d := 0.0
var demo_i := 0
var demo_t := 0.0
var demo_open := false
var stations: Control = null      # the short way: every station with its picture (src/scenes/PortMenu.gd)

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ring = StationRing3D.new()
	add_child(ring)
	ring.setup(DOORS, Rect2(0, 0, 640, 304))
	px = ring.px
	panel = PanelContainer.new()
	panel.add_to_group("pad_menu")
	panel.position = Vector2(70, 12)
	panel.custom_minimum_size = Vector2(500, 0)
	panel.visible = false
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	panel.add_child(stack)
	stack.add_child(UI.button("Back to the deck  (Esc)", _close, 160))     # above the list, so it never scrolls away
	(stack.get_child(0) as Control).size_flags_horizontal = Control.SIZE_SHRINK_END
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(480, 262)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	panel_box = VBoxContainer.new()
	panel_box.add_theme_constant_override("separation", 4)
	panel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(panel_box)
	room = TextureRect.new()                       # the room itself, painted, behind its panel
	room.size = Vector2(640, 334)
	room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.visible = false
	add_child(room)
	add_child(panel)
	panel.visibility_changed.connect(_show_room)
	var sb := UI.slim("STATIONS (P)", open_stations, 104, true, 8.0)
	sb.name = "Stations"
	sb.position = Vector2(268, 312)
	add_child(sb)
	GameState.ship.location = "earth"
	var new_guns: Array = GameState.ship.study_guns()
	GameState.save_game(1)
	GameState.notify()
	if not new_guns.is_empty():
		_new_blueprints(new_guns)

## captured guns, studied: what they are, how hard they hit, and where to build them
func _new_blueprints(ids: Array) -> void:
	var s = GameState.ship
	var names: Array = ids.map(func(id): return String(s.module_table[id]["name"]))
	GameState.say("New blueprint: %s. Build it in the Trade Depot's WORKSHOP." % ", ".join(names))
	if "--autoplay" in OS.get_cmdline_user_args():
		return
	var lines := ["Earth's engineers took the captured guns apart. Now you can build them yourself."]
	for id in ids:
		var m: Dictionary = s.module_table[id]
		lines.append("%s. %s" % [m["name"], m["text"]])
		if m.has("bolt"):
			var b: Dictionary = m["bolt"]
			lines.append("Power = energy ÷ time = %s%d MJ ÷ %.1f s = %.1f MW, if every shot hits." % ["%d × " % int(b["n"]) if int(b["n"]) > 1 else "", int(b["mj"]), float(b["cd"]), float(b["mj"]) * int(b["n"]) / float(b["cd"])])
		lines.append(String(m["why"]))
	lines.append("Trade Depot → WORKSHOP → SHIP GUNS: build it from refined metal, then fit it as FIRE 1 or FIRE 2.")
	TelemetryExplain.show_custom("New blueprint" + ("s" if ids.size() > 1 else ""), ", ".join(names), lines)

## touch: tap the floor or a door to walk (taps reach _unhandled_input as mouse clicks);
## the pad shows only one BACK button
func touch_controls() -> Dictionary:
	return {"context": [["BACK", KEY_ESCAPE]]} if stations == null else {}

var room: TextureRect
func _show_room() -> void:
	get_node("Stations").visible = open_door == ""
	var p := "res://assets/bridge/port_%s.jpg" % open_door
	room.visible = panel.visible and open_door != "" and ResourceLoader.exists(p)
	if room.visible:
		room.texture = load(p)

## pause, Start or Select: go straight to any station
func open_stations() -> void:
	if stations != null or open_door != "" or hangar != null:
		return
	stations = preload("res://src/scenes/PortMenu.gd").new()
	stations.left.connect(_shut_stations)
	stations.picked.connect(func(id: String):
		_shut_stations()
		go_to(id))
	add_child(stations)

func _shut_stations() -> void:
	if stations != null:
		stations.queue_free()
		stations = null

const DEPOT_TABS := ["hold", "workshop", "lab", "market"]
const BY_DOOR := {"hold": "trade", "workshop": "trade", "lab": "trade", "market": "trade", "armoury": "crew", "recruit": "crew"}
func go_to(id: String) -> void:
	ring.stand_at(String(BY_DOOR.get(id, id)))
	px = ring.px
	if id in DEPOT_TABS:
		_open("trade")
		depot.tab = id
		depot._build()
	else:
		_open(id)

var door_push_t := 0.0
func _process(delta: float) -> void:
	t += delta
	if open_door == "" and hangar == null and stations == null:
		var dir := 0.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			dir -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			dir += 1.0
		running = Input.is_key_pressed(KEY_SHIFT) and dir != 0.0
		var st: Vector2 = Pad.stick()
		if st != Vector2.ZERO:
			# a controller's stick walks any way across the ring floor; pressed out into a lit doorway, it goes in
			pending_door = ""
			running = st.length() > 0.8
			ring.walk_free(st, delta)
			door_push_t = door_push_t + delta if (ring.pushing_out and ring.door_near() != "") else 0.0
			if door_push_t > 0.3:
				door_push_t = 0.0
				_open(ring.door_near())
		else:
			door_push_t = 0.0
			if dir != 0.0:
				pending_door = ""
				face = dir
			ring.walk(dir, running, delta)
		if pending_door != "" and ring.door_near() == pending_door and not ring.walking():
			var go := pending_door
			pending_door = ""
			_open(go)
	else:
		ring.walk(0.0, false, delta)
		if Input.is_key_pressed(KEY_ESCAPE) and open_door != "":
			_close()
	px = ring.px
	ring.step(delta)
	# a soft footfall every 0.75 m, left and right boots slightly different
	if ring.walk_dist - last_step_d > 0.75:
		last_step_d = ring.walk_dist
		step_i += 1
		Sound.play("step" if step_i % 2 == 0 else "step2", -4.0)
	if "--portdemo" in OS.get_cmdline_user_args():
		_demo(delta)
	if "--yarddemo" in OS.get_cmdline_user_args() and open_door == "":
		GameState.ship.credits = 9000.0
		GameState.ship.install("heavy_thrusters")
		GameState.ship.install("chute_1")
		if "--rich" in OS.get_cmdline_user_args():     # show the cruiser offer and affordable upgrades
			GameState.ship.unlock_all()
			GameState.ship.credits = 90000.0
			GameState.story.add_clue("toll_way")
		if "--skiff" in OS.get_cmdline_user_args():     # after being taken prisoner: the skiff, ransom and a new scout
			GameState.ship.install("laser_2")
			GameState.ship.take_prisoner()
			GameState.ship.credits = 4000.0
		yard_panel_only = true
		_open("yard")
	if not hangar_demo_done:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--hangardemo"):          # --hangardemo=ship|lander|rover  (add --hangarpreview=<module id>)
				hangar_demo_done = true
				if not "--hangarlocked" in OS.get_cmdline_user_args():   # --hangarlocked: a new captain's tiers
					GameState.ship.unlock_all()
				GameState.ship.credits = 90000.0
				for id in ["thruster_2", "laser_2", "missile_1", "deflector_1", "fuel_tank", "chute_1", "wheels_2", "drill_2"]:
					GameState.ship.install(id)
				if "--skiff" in OS.get_cmdline_user_args():      # see the Federation skiff in the hangar
					GameState.ship.take_prisoner()
				if "--vanguard" in OS.get_cmdline_user_args():   # see the Vanguard in the hangar
					GameState.ship.hull_id = "vanguard"
				yard_panel_only = true
				_open("yard")
				_open_hangar(a.get_slice("=", 1) if "=" in a else "ship")
				return
	if "--crewdemo" in OS.get_cmdline_user_args() and open_door == "":   # Personnel and the Outfitter (weapon tiers)
		GameState.ship.unlock_all()
		GameState.ship.credits = 90000.0
		for cl in ["toll_way", "flare_speed", "forebears", "spectrum"]:
			GameState.story.add_clue(cl)
		_open("crew")
	if "--yarddemo" in OS.get_cmdline_user_args() or "--crewdemo" in OS.get_cmdline_user_args():
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--scroll="):
				for sc in find_children("*", "ScrollContainer", true, false):
					(sc as ScrollContainer).scroll_vertical = int(a.substr(9))
	if "--stationdemo" in OS.get_cmdline_user_args():
		_station_demo(delta)
	queue_redraw()

## clicks and taps land on this full-screen Control, which stops them: they never reach
## _unhandled_input on their own (22 Dec audit: no tap on the floor or a door did anything)
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventScreenDrag:
		_unhandled_input(event)

func _unhandled_input(event: InputEvent) -> void:
	if stations != null:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_P, KEY_M, KEY_V, KEY_TAB]:
			_shut_stations()
		return
	if open_door != "" or hangar != null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_P, KEY_M, KEY_V, KEY_TAB]:      # M is Start, V is Select
		open_stations()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_UP and Pad.stick() != Vector2.ZERO:
			return      # the stick pushed up is walking, not asking for the door
		if event.keycode in [KEY_E, KEY_ENTER, KEY_UP, KEY_W, KEY_SPACE]:
			var d := _near_door()
			if d != "":
				_open(d)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.position.y < 304.0:
		# tap or click: a glowing door (or its wedge) walks there and goes in; the ring floor walks there
		var hit: Dictionary = ring.pick(event.position)
		if hit.has("door"):
			if ring.door_near() == String(hit["door"]):
				_open(String(hit["door"]))
			else:
				pending_door = String(hit["door"])
				ring.walk_to(ring.door_angle(pending_door))
		elif hit.has("ang"):
			pending_door = ""
			ring.walk_to(float(hit["ang"]))
	elif (event is InputEventScreenDrag) or (event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0):
		# drag (touch) or right-drag (mouse): turn the view a little either way
		ring.drag_yaw = clampf(ring.drag_yaw + float(event.relative.x) * 0.004, -0.45, 0.45)

func _near_door() -> String:
	return ring.door_near() if ring else ""

## where a door is on screen, for the tutorial's pointer (Guide._door)
func door_rect(id: String) -> Rect2:
	if ring == null or ring.cam == null:
		return Rect2()
	var a: float = ring.door_angle(id)
	var scale := Vector2(640, 304) / Vector2(ring.vp.size)
	var p0: Vector2 = ring.cam.unproject_position(StationRing3D.ring_xf(a - 0.12, StationRing3D.R_OUT, 0.0)) * scale
	var p1: Vector2 = ring.cam.unproject_position(StationRing3D.ring_xf(a + 0.12, StationRing3D.R_OUT, StationRing3D.WALL_H)) * scale
	return Rect2(p0 + global_position, Vector2.ZERO).expand(p1 + global_position).grow(6.0)

# --- crew on the deck ----------------------------------------------------------
const CK2 = preload("res://src/scenes/crew_kit.gd")
const BODY_H := 92.0             # painted figure height on the deck, feet on FLOOR_Y
const WINDOW_X := [0.19, 0.41, 0.6, 0.8, 0.965]
## human castes (docs/human-castes.md): the job decides the caste and its uniform colour
const CASTE_OF := {"captain": "aurel", "Navigation": "cerul", "Engineering": "ochre", "Science": "verd",
	"Medicine": "alba", "Communications": "viola"}
var deck_crew: Array = []
var captain_body: Dictionary = {}
var frame_cache := {}
var walk_cache := {}
var rig_cache := {}               # key -> CutoutRig (bone-rigged walk) or null
var cap_anim: FightAnim = null    # the captain's walk and run, from the fight animator
var running := false
const RUN_MULT := 2.1             # Shift: run (the run cycle has a flight phase)
const WALK_SPEED := 115.0         # px a second on the deck (a brisk walk for a 92 px figure)
var walk_dist := 0.0              # px walked: drives the rig's step so the feet never slide
var last_px := -1.0
var walk_amp := 0.0               # 0 standing .. 1 full stride: eases the walk in and out
var step_i := -1                  # which footfall was last heard

## Gemini-painted turnaround frames: assets/deckcrew/<key>/dir0..7.png
## (0 front, 1 front-left, 2 left, 3 back-left, 4 back, 5 back-right, 6 right, 7 front-right)
static func figure_key(race: String, sex: String, role: String) -> String:
	if sex == "": sex = "x"
	if race in ["human", "terran", "sol"]:
		return "human_%s_%s" % [CASTE_OF.get(role, "russet"), sex]
	return "%s_%s" % [race, sex]

func _frames(key: String) -> Array:
	if not frame_cache.has(key):
		var fr := []
		for i in 8:
			var path := "res://assets/deckcrew/%s/dir%d.png" % [key, i]
			if not ResourceLoader.exists(path):
				fr = []
				break
			fr.append(load(path))
		frame_cache[key] = fr
		var wk := []
		for i in 8:
			var wp := "res://assets/deckcrew/%s/walk%d.png" % [key, i]
			if not ResourceLoader.exists(wp):
				break
			wk.append(load(wp))
		walk_cache[key] = wk
	return frame_cache[key]

func _body(race: String, sex: String, portrait: int, role: String) -> Dictionary:
	if sex == "":
		sex = CK2.face_sex(portrait) if portrait >= 100 else "x"
	var key := figure_key(race, sex, role)
	var fr := _frames(key)
	if not rig_cache.has(key):
		rig_cache[key] = CutoutRig.load_for(key, BODY_H)
	return {"fr": fr, "walk": walk_cache.get(key, []), "rig": rig_cache[key]}

func _build_deck_crew() -> void:
	var s = GameState.ship
	if not s.cap.is_empty():
		captain_body = _body(String(s.cap.get("race", "terran")), String(s.cap.get("sex", "")), int(s.cap.get("portrait", 0)), "captain")
		if (captain_body["fr"] as Array).is_empty():
			captain_body = {}
	for i in s.crew.size():
		var o: Dictionary = s.crew[i]
		if not String(o.get("role", "")) in CK.ROLES or String(o.get("state", "ok")) != "ok":
			continue      # officers on duty stand at the windows; fighters are in the barracks
		var b := _body(String(o.get("race", "terran")), String(o.get("sex", "")), int(o.get("portrait", 0)), String(o.get("role", "")))
		if (b["fr"] as Array).is_empty():
			continue
		b["x"] = WINDOW_X[i % WINDOW_X.size()] * DECK_W
		b["name"] = String(o["name"]).split(" ")[0]
		b["role"] = CK.POST.get(o["role"], o["role"])
		deck_crew.append(b)

## dir: 0..7 as above; walk: 0..1 phase of the step (bob and sway), -1 standing
func _draw_body(b: Dictionary, x: float, dir: int, walk: float) -> void:
	var fr: Array = b["fr"]
	var tex: Texture2D = fr[dir]
	var wk: Array = b.get("walk", [])
	var rig: CutoutRig = b.get("rig", null)
	if rig != null and b == captain_body and walk < 0.0 and walk_amp > 0.02:
		# easing to a stop: keep the side view until the stride has settled
		dir = 6 if face > 0 else 2
		walk = 0.0
	if walk >= 0.0 and rig != null and (dir == 2 or dir == 6):
		# bone-rigged walk: smooth every frame, the step follows the distance walked
		draw_set_transform(Vector2(x, FLOOR_Y + 1), 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, BODY_H * 0.2, Color(0, 0, 0, 0.22))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if b == captain_body and cap_anim != null:
			rig.draw_pose(self, Vector2(x, FLOOR_Y), -1.0 if dir == 2 else 1.0, cap_anim.pose)
		else:
			rig.draw(self, Vector2(x, FLOOR_Y), -1.0 if dir == 2 else 1.0, fposmod(walk_dist / rig.cycle, 1.0), walk_amp if b == captain_body else 1.0)
		return
	if walk >= 0.0 and wk.size() > 0 and (dir == 2 or dir == 6):
		# painted walk cycle (drawn walking left; mirrored for right)
		var wt: Texture2D = wk[int(walk * wk.size()) % wk.size()]
		# frames share one canvas (art/pipeline/align_walk.py): same scale, feet on the edge,
		# chest on the centre line, figure 90% of the canvas height
		var wh := BODY_H / 0.9
		var ww := wh * wt.get_width() / float(wt.get_height())
		draw_set_transform(Vector2(x, FLOOR_Y + 1), 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, BODY_H * 0.2, Color(0, 0, 0, 0.22))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_texture_rect(wt, Rect2(x - ww * 0.5 * (1 if dir == 2 else -1), FLOOR_Y - wh, ww * (1 if dir == 2 else -1), wh), false)
		return
	var h := BODY_H
	var w := h * tex.get_width() / float(tex.get_height())
	var bob := 0.0
	var lean := 0.0
	var breathe := 1.0
	if walk >= 0.0:
		bob = absf(sin(walk * TAU)) * 2.5
		lean = sin(walk * TAU) * 0.035
	else:
		# standing: slow breathing and a gentle weight shift, each person on their own phase
		var ph := float(String(b.get("name", "")).hash() % 997) * 0.01
		breathe = 1.0 + 0.007 * sin(t * 1.6 + ph)
		lean = 0.006 * sin(t * 0.45 + ph * 1.7) + 0.003 * sin(t * 1.1 + ph)
	var base := Vector2(x, FLOOR_Y)
	draw_set_transform(base, lean, Vector2(1.0, (1.0 - bob * 0.004) * breathe))
	draw_texture_rect(tex, Rect2(-w * 0.5, -h - bob, w, h), false)
	draw_set_transform(Vector2.ZERO)
	draw_circle(base + Vector2(0, 1), w * 0.28, Color(0, 0, 0, 0.18))

func _draw() -> void:
	# the station draws itself (StationRing3D); here only the strip and the name of an officer nearby
	_finish_draw(get_theme_default_font())

func _finish_draw(font: Font) -> void:
	UI.strip().draw(get_canvas_item(), Rect2(0, 304, 640, 30))
	var touch: bool = TouchPad.active
	var help := "Tap the floor to walk  ·  tap a door to go in" if touch else "A/D: walk (Shift: run)  ·  E: go in at a door"
	draw_string(font, Vector2(14, 323), help, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.PALE)
	if ring and open_door == "":
		for o in ring.officers:
			if (o["fig"] as Node3D).position.distance_to(ring.captain.position) < 4.0:
				draw_string(font, Vector2(14, 296), "%s · %s" % [o["name"], o["role"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.GOLD)
	if _near_door() != "" and open_door == "":
		if touch:     # the BACK button sits bottom right: keep clear of it
			draw_string(font, Vector2(300, 323), "Tap the door to enter", HORIZONTAL_ALIGNMENT_RIGHT, 260 - TouchPad.px(56), 10, UI.GOLD)
		else:
			draw_string(font, Vector2(420, 323), "Press E to enter", HORIZONTAL_ALIGNMENT_RIGHT, 206, 10, UI.GOLD)

# --- Door panels -------------------------------------------------------------

func _close() -> void:
	open_door = ""
	panel.visible = false
	_free_depot()
	_show_room()

func _free_depot() -> void:
	if depot != null:
		depot.queue_free()
		depot = null

func _open(id: String) -> void:
	open_door = id
	pending_door = ""                              # a second tap on the door must not open it again later
	_free_depot()
	for c in panel_box.get_children():
		c.queue_free()
	match id:
		"ops": _ops()
		"crew": _crew()
		"yard":
			_yard()                                    # the yard's panel: parts, repairs, ransom, new hulls
			if not yard_panel_only and hangar == null:
				_open_hangar("ship")                   # the door itself goes straight into the 3D hangar
			yard_panel_only = false
		"trade": _trade()
		"foundry": _trade("refinery")
		"recruit": _recruit()
		"armoury": _armoury()
		"airlock": _airlock()
		"quarters": _quarters()
	panel.visible = not id in ["trade", "foundry", "recruit", "armoury"]
	_show_room()
	GameState.notify()

func _refresh() -> void:
	_open(open_door)

## the 3D hangar sits over the deck; the deck stops walking and listening until you leave it
func _open_hangar(b: String) -> void:
	if hangar != null:
		return
	hangar = preload("res://src/scenes/Hangar.gd").new()
	hangar.bay = b if b in ["ship", "lander", "rover"] else "ship"
	panel.visible = false
	set_process(false)
	set_process_unhandled_input(false)
	hangar.closed.connect(func():
		hangar = null
		set_process(true)
		set_process_unhandled_input(true)
		yard_panel_only = true                     # leaving the hangar: the yard's counter (Esc again: the ring)
		_open("yard"))
	add_child(hangar)

func _title(text: String) -> void:
	panel_box.add_child(UI.label(text, UI.GOLD, 13))

func _text(text: String, colour: Color = UI.CREAM) -> Label:
	var l := UI.label(text, colour, 10)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(460, 0)
	panel_box.add_child(l)
	return l

## Where to mine: what each world's ore is worth, so the player weighs a richer load against a longer trip.
func _prospects() -> void:
	var g = GameState.galaxy
	var s = GameState.ship
	var cap: float = s.cargo_cap_t()
	var home: Vector2 = g.map_pos("earth")
	var rows := []
	for id in g.order:
		var p: Dictionary = g.prospect(id)
		if float(p["per_t"]) > 0.0 and bool(g.body(id).get("landable", false)):
			rows.append([home.distance_to(g.map_pos(id)), id, p])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	_title("Operations — where to mine")
	_text("Nearest first. Full hold = %d t × the average ore price × its purity. Rich, far worlds pay more, but take longer to reach." % int(cap), UI.PALE)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	for h in ["World", "Best ores", "MU per t", "Stops to fill", "Full hold"]:
		grid.add_child(UI.label(h, UI.GOLD, 8))
	for r in rows:
		var b: Dictionary = g.body(r[1])
		var p: Dictionary = r[2]
		var per := roundf(float(p["per_t"]))
		var ores: Array = (p["best"] as Array).map(func(m): return String(g.minerals[m]["name"]).to_lower())
		for c in [String(b["name"]) + ("  ◆" if b.has("ruin") else ""), ", ".join(ores), "%d" % int(per), "%d" % int(ceil(cap / float(p["each_t"]))), "%s" % TelemetryExplain.mu(per * cap)]:
			grid.add_child(UI.label(c, UI.CREAM, 8))
	panel_box.add_child(grid)
	_text("◆ = old structures seen from orbit.  Fuel here costs %d MU a tonne." % int(s.FUEL_PRICE), UI.PALE)

func _ops() -> void:
	var s = GameState.ship
	var st = GameState.story
	_title("Operations — the flares")
	var main := get_tree().current_scene
	if main and main.has_method("_toggle_comms"):     # the ship's comms console: messages, jobs, the history archive
		panel_box.add_child(UI.button("Comms console: messages, jobs and the archive  (C)", func():
			_close()
			main._toggle_comms(), 300))
	if not st.flag("briefed"):
		st.set_flag("briefed")
	_text("Briefing: stars are flaring one after another, in a wave spreading from the Galactic Core. Science says it reaches Sol on day %d — %d days from now. Find out why, and stop it. Every scan, contact and ruin goes in the Captain's Log." % [int(st.wave_days()), int(st.days_left())], UI.CREAM)
	st.set_crew(s.crew)
	var p: Dictionary = st.path_progress()
	var cu: Dictionary = p["cure"]
	var row: Array = [UI.button("Captain's Log", func():
		var lines: Array = []
		for c in st.data.get("clues", []):
			lines.append(("★ %s — %s" % [c["title"], c["text"]]) if st.has_clue(c["id"]) else "·  (not found yet)")
		TelemetryExplain.show_custom("Captain's Log — day %d" % int(st.day), "%d of 9 clues" % st.clues.size(), lines), 110)]
	if cu["flares"] >= cu["flares_need"] and cu["samples"] >= cu["samples_need"] and cu["clues"] >= cu["clues_need"] and not st.flag("payload"):
		var pb := UI.button("Build the damping payload (50,000 MU)", func():
			if s.credits >= 50000.0:
				s.credits -= 50000.0
				st.set_flag("payload")
				GameState.say("The damping payload is loaded. Take it to the Kindling at the Core.")
			else:
				GameState.say("Not enough MU yet.")
			_refresh(), 230)
		row.append(pb)
	if st.has_clue("ark_rumour"):
		var ab := UI.button("Fund Project Ark (250,000 MU)", func():
			if s.credits >= 250000.0:
				s.credits -= 250000.0
				GameState.ctx = {"ending": "monopoly"}
				GameState.goto("Ending")
			else:
				GameState.say("Project Ark needs 250,000 MU. You have %s." % TelemetryExplain.mu(s.credits)), 200)
		row.append(ab)
	panel_box.add_child(UI.row(row))
	_prospects()
	_title("Operations — contracts")
	for id in s.contract_table:
		var c: Dictionary = s.contract_table[id]
		var status := "Done" if id in s.done else ("Active" if id in s.active else "Open")
		var lbl := UI.label("%s  (%s, %s)" % [c["title"], TelemetryExplain.mu(float(c["reward"])), status], UI.CREAM)
		lbl.custom_minimum_size = Vector2(330, 0)
		var btn: Button
		if status == "Open":
			btn = UI.button("Accept", func(): s.accept(id); GameState.say("Contract accepted: " + c["title"]); _refresh())
		elif status == "Active":
			btn = UI.button("Report", func():
				if s.complete(id):
					GameState.say("Contract paid: " + TelemetryExplain.mu(float(c["reward"])))
				_refresh())
			btn.disabled = not s.can_complete(id)
		else:
			btn = UI.button("✓", func(): pass)
			btn.disabled = true
		panel_box.add_child(UI.row([lbl, btn]))
		_text("    " + c["text"], UI.PALE)
	_title("Colony Office — survey data")
	var unsold: Array = s.survey_unsold()
	if unsold.is_empty():
		_text("No new survey data. Scan, analyse, land on and tag worlds, then sell the data here.", UI.PALE)
	else:
		var total := 0.0
		for id in unsold:
			var bd: Dictionary = GameState.galaxy.body(id)
			var v: Dictionary = s.survey_value(id, bd)
			total += float(v["mu"])
			_text("    %s: %s %s → %s" % [bd.get("name", id), ", ".join(v["parts"]), v["verdict"], TelemetryExplain.mu(float(v["mu"]))], UI.PALE)
		panel_box.add_child(UI.row([UI.button("Sell %d worlds' data (%s)" % [unsold.size(), TelemetryExplain.mu(total)], func():
			sell_survey()
			_refresh(), 220), UI.help(func(): TelemetryExplain.show_card("habitable", {"body": GameState.galaxy.body("earth"), "checks": PE.habitable_checks(GameState.galaxy.body("earth"))}))]))
	_title("Spaceport bank")
	_text("Loan owed: %s  (2%% added each launch)" % TelemetryExplain.mu(s.loan))
	var take := UI.button("Borrow 5,000 MU", func(): s.take_loan(5000.0); _refresh())
	var pay := UI.button("Repay loan", func():
		if not s.repay():
			GameState.say("Not enough MU to repay yet.")
		_refresh())
	pay.disabled = s.loan <= 0.0
	panel_box.add_child(UI.row([take, pay, UI.help(func(): TelemetryExplain.show_card("interest", {"loan": maxf(s.loan, 5000.0)}))]))

var crew_sel := 0

func _crew() -> void:
	var s = GameState.ship
	_title("Personnel — the captain, five officers and the fighters")
	panel_box.add_child(UI.row([UI.button("Armoury: weapons, armour, finds (%d)" % s.locker.size(), func(): _open("armoury"), 220),
		UI.button("Recruitment office: hire crew", func(): _open("recruit"), 190)]))
	# faces along the top: click one to see their skills
	var faces := GridContainer.new()
	faces.columns = 5
	faces.add_theme_constant_override("h_separation", 4)
	faces.add_theme_constant_override("v_separation", 2)
	if not s.cap.is_empty():                       # the captain (you) first
		var cf := Control.new()
		cf.custom_minimum_size = Vector2(88, 64)
		cf.draw.connect(func():
			CK.draw_portrait(cf, Rect2(2, 2, 44, 44), String(s.cap.get("race", "terran")), int(s.cap.get("portrait", 0)), false)
			var font := cf.get_theme_default_font()
			cf.draw_string(font, Vector2(50, 12), "CAPTAIN", HORIZONTAL_ALIGNMENT_LEFT, 40, 6, UI.GOLD)
			var parts: PackedStringArray = String(s.captain).split(" ")
			cf.draw_string(font, Vector2(50, 22), parts[parts.size() - 1], HORIZONTAL_ALIGNMENT_LEFT, 40, 7, UI.CREAM)
			cf.draw_string(font, Vector2(2, 58), CK.race(String(s.cap.get("race", "terran")))["short"] + " · you", HORIZONTAL_ALIGNMENT_LEFT, 80, 6, CK.colour(String(s.cap.get("race", "terran")))))
		faces.add_child(cf)
	for i in s.crew.size():
		var o: Dictionary = s.crew[i]
		var idx: int = i
		var f := Control.new()
		f.custom_minimum_size = Vector2(88, 64)
		f.mouse_filter = Control.MOUSE_FILTER_STOP
		f.draw.connect(func():
			CK.draw_member(f, Rect2(2, 2, 44, 44), o, idx == crew_sel)
			var font := f.get_theme_default_font()
			f.draw_string(font, Vector2(50, 12), CK.POST.get(o["role"], o["role"]).split(" ")[0], HORIZONTAL_ALIGNMENT_LEFT, 40, 6, UI.GOLD)
			f.draw_string(font, Vector2(50, 22), String(o["name"]).split(" ")[0], HORIZONTAL_ALIGNMENT_LEFT, 40, 7, UI.CREAM)
			f.draw_string(font, Vector2(50, 32), "L%d" % int(o.get("level", 1)), HORIZONTAL_ALIGNMENT_LEFT, 40, 7, UI.CREAM)
			if String(o.get("state", "ok")) == "wounded":
				f.draw_string(font, Vector2(50, 42), "medbay %.0f d" % float(o.get("recover_days", 0.0)), HORIZONTAL_ALIGNMENT_LEFT, 40, 6, UI.DANGER)
			f.draw_string(font, Vector2(2, 58), CK.race(o.get("race", "terran"))["short"], HORIZONTAL_ALIGNMENT_LEFT, 80, 6, CK.colour(o.get("race", "terran"))))
		f.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed:
				crew_sel = idx
				_refresh())
		faces.add_child(f)
	panel_box.add_child(faces)
	crew_sel = clampi(crew_sel, 0, s.crew.size() - 1)
	var c: Dictionary = s.crew[crew_sel]
	var race: String = c.get("race", "terran")
	_text("%s — %s, %s.  %s" % [c["name"], CK.POST.get(c["role"], c["role"]), CK.race(race)["name"], CK.POST_JOB.get(c["role"], "")], UI.CREAM)
	for sk in s.SKILLS:
		var skn: String = sk
		var lvl: int = int(c["skills"][skn]["level"])
		var top: int = s.max_level(race, skn)
		var xp: float = float(c["skills"][skn]["xp"])
		var need: float = s.PE.xp_next(lvl)
		var lbl := UI.label("%s%s  L%d of %d   %d / %d XP   learns ×%.1f" % ["▶ " if skn == s.role_skill(c["role"]) else "   ", skn, lvl, top, int(xp), int(need), s.learn_rate(race, skn)],
			UI.GOLD if skn == s.role_skill(c["role"]) else UI.CREAM, 8)
		lbl.custom_minimum_size = Vector2(290, 0)
		var b := UI.button("Train %s" % TelemetryExplain.mu(s.train_cost(crew_sel, skn)) if lvl < top else "Race limit", func():
			if not s.train(crew_sel, skn):
				GameState.say("Not enough MU for training.")
			_refresh(), 110)
		b.disabled = lvl >= top
		b.add_theme_font_size_override("font_size", 8)
		panel_box.add_child(UI.row([lbl, b]))
	_text("Each session gives 60 XP, times the race's learning speed. Officers also learn on the job: scans, repairs, talks and jumps. Only the skill of their post (▶) counts on duty.", UI.PALE)
	panel_box.add_child(UI.row([UI.label("Training curve"), UI.help(func(): TelemetryExplain.show_card("xp"))]))
	_outfitter(crew_sel)

## The Outfitter: gear for boarding fights, worn by the officer picked above.
func _outfitter(i: int) -> void:
	var s = GameState.ship
	var c: Dictionary = s.crew[i]
	Gear.ensure(c)
	var g: Dictionary = c["gear"]
	_title("Outfitter — %s's gear" % String(c["name"]).split(" ")[0])
	var st: Dictionary = Gear.stats(g, String(c.get("race", "terran")))
	_text("Wearing: %s, %s, %s, %s%s.   Armour %.1f (damage ÷ %.1f), air %d s, %s." % [
		Gear.item(g["hand"]).get("name", "bare hands"), Gear.item(g["gun"]).get("name", "no gun"),
		Gear.item(g["suit"]).get("name", "no suit"), Gear.item(g["armour"]).get("name", "no armour"),
		", helmet" if g["helmet"] else "", st["armour"], 1.0 + st["armour"], int(st["air"]),
		"hull risk %d%% a second" % int(st["hull"] * 100.0) if st["gun"] != "" else "no gun"], UI.PALE)
	var items: Dictionary = Gear.data()["items"]
	panel_box.add_child(UI.button("Choose weapons and armour in the Armoury", func(): _open("armoury"), 260))
	var top := Gear.max_tier()
	_text("Weapon tiers: each family has 8, from chemical to gravity. Outfitters here sell up to tier %d; learn more (clues) to unlock better. Tiers 4-5 need Combat tier 2 (%s), tiers 6-8 need Combat tier 3 and the %s. You are %s." % [top, s.TRACKS["combat"]["tiers"][1], s.LICENCES["combat"]["name"], s.tier_name("combat")], UI.PALE)
	for slot in ["suit"]:                       # weapons and armour have their own room now: the Armoury
		var row := []
		var offer := []
		var seen_fam := {}
		for id in items:
			var ft0 := Gear.family_of(id)
			if ft0.is_empty():
				offer.append(id)
				continue
			var fam: String = ft0[0]
			if seen_fam.has(fam):
				continue
			seen_fam[fam] = true
			# the family's next step up from what this officer wears, else its first tier
			var cur := Gear.family_of(String(g.get(slot, "")))
			var t := 1
			if not cur.is_empty() and cur[0] == fam:
				t = mini(int(cur[1]) + 1, top) if int(cur[1]) < top else int(cur[1])
			offer.append(Gear.tier_id(fam, t))
		for id in offer:
			var it: Dictionary = Gear.item(id)
			if it.is_empty() or it["slot"] != slot:
				continue
			var gid: String = id
			var have: bool = (bool(g["helmet"]) if slot == "armour_extra" else String(g.get(slot, "")) == gid)
			var fam_t := Gear.family_of(gid)
			var tier_s := "" if fam_t.is_empty() else " T%d" % int(fam_t[1])
			var glock: String = s.gear_lock_reason(gid)
			var label: String = ("✓ " if have else "") + "%s%s %s" % [String(it["name"]).replace("Body armour", "Armour").replace("(gel rounds)", ""), tier_s, TelemetryExplain.mu(Gear.price(gid)) if glock == "" else "locked"]
			var b := UI.button(label, func():
				if not s.buy_gear(i, gid):
					GameState.say(s.gear_lock_reason(gid) if s.gear_lock_reason(gid) != "" else "Already wearing it, or not enough MU.")
				else:
					GameState.say("%s: %s" % [it["name"], it["text"]])
				_refresh(), 150)
			b.add_theme_font_size_override("font_size", 7)
			b.tooltip_text = String(it["text"]) + (("\nLocked: " + glock) if glock != "" else "")
			b.disabled = have or glock != ""
			row.append(b)
		for k in range(0, row.size(), 3):
			panel_box.add_child(UI.row(row.slice(k, k + 3)))
	_text("Inside a ship you must not hole the hull: a gun's hull risk is the chance each second that a miss punches through an outer wall.", UI.PALE)
	_title("Ship's locker (shared by the crew)")
	var kit: Dictionary = Gear.data()["kit"]
	var krow := []
	for id in kit:
		var kid: String = id
		var b := UI.button("%s %s  (have %d)" % [kit[id]["name"], TelemetryExplain.mu(Gear.price(kid)), int(s.kit.get(kid, 0))], func():
			if not s.buy_kit(kid):
				GameState.say("Not enough MU.")
			_refresh(), 150)
		b.add_theme_font_size_override("font_size", 7)
		b.tooltip_text = String(kit[id]["text"])
		krow.append(b)
	var ship: Dictionary = Gear.data()["ship"]
	for id in ship:
		var sid: String = id
		var b := UI.button(("✓ " if s.outfit.has(sid) else "") + "%s %s" % [ship[id]["name"], TelemetryExplain.mu(Gear.price(sid))], func():
			if not s.buy_outfit(sid):
				GameState.say("Already fitted, or not enough MU.")
			_refresh(), 150)
		b.add_theme_font_size_override("font_size", 7)
		b.tooltip_text = String(ship[id]["text"])
		b.disabled = s.outfit.has(sid)
		krow.append(b)
	for k in range(0, krow.size(), 3):
		panel_box.add_child(UI.row(krow.slice(k, k + 3)))

const YARD_GROUPS := [
	["deflector", "Deflector shields", "none"], ["laser", "Laser", "none"], ["missile", "Missile rack", "none"],
	["thruster", "Combat thrusters", "standard"], ["lens", "Laser focusing mirror", "none"], ["capacitor", "Laser capacitor bank", "none"],
	["engine", "Landing engine", "450 kN"], ["tank", "Fuel tank", "30 t"], ["shield", "Heat shield", "600 kW/m²"],
	["chute", "Parachute", "none"], ["radar", "Landing radar", "sees 900 m"], ["armour", "Hull armour", "standard"],
	["cargo", "Cargo hold", "20 t"], ["medbay", "Medbay", "bunks only"], ["scanner", "Rover scanner", "standard"], ["drill", "Rover drill", "steel bit"],
	["wheels", "TV wheels", "grip 0.65"], ["rv_motor", "TV motor", "30 kN"], ["rv_susp", "TV suspension", "lands from 14 m/s"],
	["rv_jets", "TV jump jets", "14 kN"], ["rv_float", "TV pontoons", "none"], ["rv_mortar", "TV seismic mortar", "none"],
	["rv_net", "TV specimen net", "none"], ["rv_laser", "TV cutting laser", "none"], ["rv_sonic", "TV sonic pulse", "none"]]

const CargoPod = preload("res://src/sim/CargoPod.gd")
func _pod_offer() -> void:
	var s = GameState.ship
	if CargoPod.owned(s):
		_text("Cargo pod: fitted. Out in space, press SEND ORE TO EARTH. It holds %d t." % int(CargoPod.CAP_T), UI.LOGO)
	else:
		var pb := UI.button("Buy a cargo pod: %s" % TelemetryExplain.mu(CargoPod.PRICE), func():
			if CargoPod.buy(s):
				Sound.play("zz_reward", -6.0)
				GameState.say("Cargo pod fitted. Out in space, press SEND ORE TO EARTH.")
				GameState.notify()
				GameState.save_game(1)
			_refresh(), 190)
		pb.disabled = s.credits < CargoPod.PRICE
		panel_box.add_child(UI.row([pb, UI.help(func(): TelemetryExplain.show_custom("The cargo pod", "MU = tonnes × price a tonne", CargoPod.card(s, String(GameState.story.difficulty), 0.0)))]))
		_text("It takes up to %d t of ore to Earth while you carry on exploring, sells it, and flies back to you." % int(CargoPod.CAP_T), UI.PALE)

func _yard() -> void:
	var s = GameState.ship
	_title("Ship & TV Yard — upgrades")
	panel_box.add_child(UI.row([
		UI.button("Into the hangar: your ship in 3D", func(): _open_hangar("ship"), 190),
		UI.button("Lander bay", func(): _open_hangar("lander"), 90),
		UI.button("Rover bay", func(): _open_hangar("rover"), 90)]))
	_text("Dry mass %.1f t  ·  Fuel %d t  ·  Cargo %d t  ·  Landing thrust %d kN  ·  Heat shield %d kW/m²  ·  Radar %d m" % [s.dry_mass_t(), int(s.fuel_cap_t()), int(s.cargo_cap_t()), int(s.retro_thrust_kn()), int(s.heat_limit_kw()), int(s.radar_m())])
	_pod_offer()
	_text("Every part has a class. Better classes cost more and most weigh more: a heavier ship needs more fuel and a stronger engine. Your old part is traded in for half its price.", UI.PALE)
	var pv := Control.new()                     # the ship as it looks now, parts and all
	pv.custom_minimum_size = Vector2(0, 150)
	var tex: Texture2D = load(s.sprite_path())
	pv.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pv.draw.connect(func():
		var h := 140.0
		var w := h * tex.get_width() / tex.get_height()
		pv.draw_set_transform(Vector2(pv.size.x * 0.5, 75), 0.0, Vector2.ONE)
		pv.draw_texture_rect(tex, Rect2(-w * 0.5, -h * 0.5, w, h), false)
		load("res://src/render/ShipParts.gd").draw(pv, s.modules, s.module_table, w, h, 0.0)
		pv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE))
	panel_box.add_child(pv)
	panel_box.add_child(UI.row([UI.label("Mass, thrust and fuel"), UI.help(func(): TelemetryExplain.show_card("rocketry", {"mass_t": s.total_mass_t(), "fuel_t": s.fuel_t, "thrust_kn": s.retro_thrust_kn(), "ve": s.RETRO_VE}))]))
	# taken prisoner: you fly the Federation skiff until you buy your ship back or buy a new one
	if s.hull_id == "skiff":
		var sk: Dictionary = s.HULLS["skiff"]
		_text("You are flying the %s: hull %d MJ, fuel %d t, hold %d t, no missiles. It cannot go far: land and work near home." % [sk["name"], int(sk["hull_mj"]), int(s.fuel_cap_t()), int(s.cargo_cap_t())], UI.DANGER)
		if not s.impound.is_empty():
			var ransom := float(s.impound["ransom"])
			var old_name := String(s.HULLS.get(String(s.impound["hull_id"]), s.HULLS["scout"])["name"])
			var bb := UI.button("Pay the ransom: %s" % TelemetryExplain.mu(ransom), func():
				if s.buy_back():
					GameState.say("Your %s is back, with every fitting." % old_name)
				else:
					GameState.say("Not enough MU.")
				GameState.notify()
				_refresh())
			bb.disabled = ransom > s.credits
			var bl := UI.label("Get your %s back with its %d fittings. Ransom = ⅓ of the hull's price + ½ of what the fittings cost." % [old_name, (s.impound["modules"] as Array).size()], UI.CREAM, 10)
			bl.custom_minimum_size = Vector2(250, 0)
			bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			panel_box.add_child(UI.row([bl, bb]))
		var nb := UI.button("Buy a bare survey scout: %s" % TelemetryExplain.mu(s.NEW_SCOUT_PRICE), func():
			if s.buy_hull("scout"):
				GameState.say("A new survey scout. No fittings yet: the Yard can fit them.")
			else:
				GameState.say("Not enough MU.")
			GameState.notify()
			_refresh())
		nb.disabled = s.NEW_SCOUT_PRICE > s.credits
		panel_box.add_child(nb)
	# the endgame ship: offered once the road to the Core is known
	var vg: Dictionary = s.HULLS["vanguard"]
	if s.hull_id == "vanguard":
		_text("Your ship: %s. Hull %d MJ, twin laser mounts, %d missiles." % [vg["name"], int(vg["hull_mj"]), int(vg["missiles"])], UI.GOLD)
	elif GameState.story.has_clue("toll_way"):
		var vb := UI.button("Buy the %s: %s" % [vg["name"], TelemetryExplain.mu(float(vg["price"]))], func():
			if s.buy_hull("vanguard"):
				GameState.say("The Vanguard cruiser is yours. All your fittings have been moved across.")
			else:
				GameState.say("Not enough MU.")
			GameState.notify()
			_refresh())
		vb.disabled = float(vg["price"]) > s.credits
		var vl := UI.label("A fighting ship for the Core: hull 480 MJ (yours has 200), twin laser mounts (+50% beam power), 8 missiles, quicker and more agile, +30 t fuel, +20 t cargo.", UI.CREAM, 10)
		vl.custom_minimum_size = Vector2(250, 0)
		vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		panel_box.add_child(UI.row([vl, vb]))
	else:
		_text("The yard is laying down a new cruiser hull. It will be offered when you have found the road to the Core.", UI.PALE)
	_experience_section(s)
	_hardpoints_section(s)
	for gr in YARD_GROUPS:
		if String(gr[0]) in s.WEAPON_GROUPS:
			continue                                 # weapons have their own hardpoint section above
		var cls: int = s.fitted_class(gr[0])
		var now := String(gr[2])
		var nxt: Dictionary = {}
		for id in s.module_table:
			var m: Dictionary = s.module_table[id]
			if m.get("group", "") != gr[0]:
				continue
			if int(m["class"]) == cls:
				now = String(m["text"]).get_slice(".", 0)
			if int(m["class"]) > cls and (nxt.is_empty() or int(m["class"]) < int(nxt["class"])):
				nxt = m
		var lbl := UI.label("%s  ·  %s  ·  %s" % [gr[1], ("class %d" % cls) if cls > 0 else "not fitted", now], UI.CREAM, 10)
		lbl.custom_minimum_size = Vector2(250, 0)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var parts: Array = [lbl]
		if nxt.is_empty():
			var top := UI.button("Best fitted", func(): pass)
			top.disabled = true
			parts.append(top)
		else:
			var cost: float = float(nxt["price"]) - s.trade_in(nxt["id"])
			var nid: String = nxt["id"]
			var why_locked: String = s.lock_reason(nid)
			var bt := UI.button(("Class %d: %s" % [int(nxt["class"]), TelemetryExplain.mu(cost)]) if why_locked == "" else "Class %d: locked" % int(nxt["class"]), func():
				if not s.install(nid):
					GameState.say(s.lock_reason(nid) if s.lock_reason(nid) != "" else "Not enough MU.")
				else:
					GameState.say("Fitted: %s." % s.module_table[nid]["name"])
				GameState.notify()
				_refresh())
			bt.disabled = cost > s.credits or why_locked != ""
			bt.tooltip_text = why_locked
			parts.append(bt)
			if why_locked != "":
				lbl.text += "\nLocked: " + why_locked
			if String(gr[0]) == "medbay":
				parts.append(UI.help(func(): _medbay_card(s)))
			else:
				parts.append(UI.help(func(): TelemetryExplain.show_card("upgrade", {"module": nxt, "ship_t": s.total_mass_t()})))
		panel_box.add_child(UI.row(parts))
	var rc: float = s.repair_cost()
	var rb := UI.button("Repair hull (%s)" % TelemetryExplain.mu(rc), func():
		if not s.repair():
			GameState.say("Not enough MU for repairs.")
		_refresh())
	rb.disabled = rc <= 0.0
	panel_box.add_child(rb)

## The medbay's maths card, worked out for your own crew: recovery days = HP missing ÷ heal rate.
func _medbay_card(s) -> void:
	var tier: String = String(GameState.story.difficulty)
	var now: float = s.heal_rate(tier)
	var base: float = now / (1.5 if ("medbay" in s.outfit or "medbay" in s.modules) else 1.0)
	var fitted: float = base * 1.5
	var missing := 50.0
	var who := "a crew member 50 HP down"
	for c in s.crew:
		var m: float = float(c.get("hp_max", 100.0)) - float(c.get("hp", 100.0))
		if m > 0.5:
			missing = m
			who = "%s (%d HP down)" % [String(c.get("name", "crew")), int(m)]
			break
	TelemetryExplain.show_custom("Medbay", "recovery days = HP missing ÷ heal rate", [
		"Heal rate now: %.1f HP a day (5 + 2 × your Medicine officer's level%s)." % [base, ", ×0.6 on Stretch" if tier == "stretch" else ""],
		"With the medbay: %.1f × 1.5 = %.1f HP a day." % [base, fitted],
		"For %s: %d ÷ %.1f = %.1f days now, %d ÷ %.1f = %.1f days with the medbay." % [who, int(missing), base, missing / base, int(missing), fitted, missing / fitted],
		"Crew in the medbay can't be sent into a fight, so faster healing means a stronger squad sooner.",
	])

## Experience (owner, 19 Dec): three tracks, three tiers, a licence quest each. MU buys a part;
## the tier and the licence say whether the yard may fit it.
func _experience_section(s) -> void:
	_text("Experience  ·  class 1-2 for anyone, class 3 needs tier 2, class 4-5 need tier 3 and the track's licence. Fight, craft or survey for it, or find artefacts on far-off worlds: each carries old designs (+%d XP), and %d of a track's artefacts earn its licence." % [int(s.ARTEFACT_XP), s.ARTEFACTS_FOR_LICENCE], UI.GOLD)
	for tr in s.TRACKS:
		var to_next: float = s.xp_to_next(tr)
		var lic: Dictionary = s.LICENCES[tr]
		var arts: int = s.design_count(tr)
		var line := "%s: %s (tier %d), %d XP%s%s  ·  %s %s" % [s.TRACKS[tr]["name"], s.tier_name(tr), s.track_tier(tr), int(s.tier_xp(tr)),
			(" (%d from artefacts)" % int(s.ARTEFACT_XP * arts)) if arts > 0 else "",
			("  (%d to the next tier)" % int(ceilf(to_next))) if to_next > 0.0 else "  (top tier)",
			lic["name"], "✓ earned" if s.has_licence(tr) else "— quest: %s (%s), or artefacts %d/%d (%s)" % [lic["text"], s.licence_progress(tr), mini(arts, s.ARTEFACTS_FOR_LICENCE), s.ARTEFACTS_FOR_LICENCE, s.artefact_names(tr)]]
		_text(line, UI.CREAM if s.has_licence(tr) else UI.PALE)

## Two weapon hardpoints: what each holds, a swap, and every weapon class with a button per hardpoint
func _hardpoints_section(s) -> void:
	var hp: Array = s.hardpoints()
	var names := []
	for k in s.HARDPOINTS:
		names.append("%d: %s" % [k + 1, String(s.module_table[hp[k]]["name"]) if hp[k] != "" else "empty"])
	var sw := UI.button("Swap", func():
		s.swap_hardpoints()
		GameState.notify()
		_refresh(), 50)
	sw.disabled = hp.has("")
	var head := UI.label("Weapon hardpoints  ·  " + "   ·   ".join(names), UI.GOLD, 10)
	head.custom_minimum_size = Vector2(300, 0)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_box.add_child(UI.row([head, sw]))
	panel_box.add_child(UI.button("Captured guns: build and fit (WORKSHOP)", func():
		_close()
		_open("trade")
		depot.bench_list = "guns"
		depot.tab = "workshop"
		depot._build(), 260))
	var ids: Array = []
	for id in s.module_table:
		if s.is_weapon(id) and not s.module_table[id].has("plan"):       # captured kinds are built, not bought
			ids.append(id)
	ids.sort_custom(func(a, b): return [String(s.module_table[a]["group"]), int(s.module_table[a]["class"])] < [String(s.module_table[b]["group"]), int(s.module_table[b]["class"])])
	for id in ids:
		var m: Dictionary = s.module_table[id]
		var lk: String = s.lock_reason(id)
		var lbl := UI.label("%s  ·  %s%s" % [m["name"], String(m["text"]).get_slice(".", 0), ("\nLocked: " + lk) if lk != "" else ""], UI.CREAM if lk == "" else UI.PALE, 9)
		lbl.custom_minimum_size = Vector2(230, 0)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var parts: Array = [lbl]
		for k in s.HARDPOINTS:
			var old: String = hp[k]
			var cost: float = float(m["price"]) - (roundf(float(s.module_table[old]["price"]) * 0.5) if old != "" else 0.0)
			var slot: int = k
			var b := UI.button("→ %d: %s" % [k + 1, TelemetryExplain.mu(cost)], func():
				if not s.install_weapon(id, slot):
					GameState.say("Not enough MU.")
				else:
					GameState.say("Fitted on hardpoint %d: %s." % [slot + 1, m["name"]])
				GameState.notify()
				_refresh(), 86)
			b.disabled = old == id or cost > s.credits or s.lock_reason(id) != ""
			b.tooltip_text = s.lock_reason(id)
			parts.append(b)
		parts.append(UI.help(func(): TelemetryExplain.show_card("upgrade", {"module": m, "ship_t": s.total_mass_t()})))
		panel_box.add_child(UI.row(parts))

## the Recruitment office is a graphical room too (src/scenes/Recruit.gd)
## Crew quarters (new with the round station, for the mood): the bunks, and the memorial wall
## CREW QUARTERS: the memorial wall. The fallen crew, each with their post and where and when they fell.
const MEMORIAL_ART := "res://assets/colonies/memorial.jpg"
func _quarters() -> void:
	var s = GameState.ship
	_title("MEMORIAL WALL — in memory")
	if ResourceLoader.exists(MEMORIAL_ART):
		var tr := TextureRect.new()
		tr.texture = load(MEMORIAL_ART)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(460, 120)
		panel_box.add_child(tr)
	if s.memorial.is_empty():
		_text("No names on the wall yet. Keep it that way.", UI.PALE)
	for r in s.memorial:
		_text("%s  ·  %s  ·  day %d  ·  %s" % [r["name"], r["role"], int(float(r.get("day", 0.0))), r.get("cause", "")], UI.CREAM)
	_text("Bunks: %d of %d taken." % [s.crew.size(), s.bunks()], UI.PALE)

func _recruit() -> void:
	depot = preload("res://src/scenes/Recruit.gd").new()
	depot.closed.connect(func(): _open("crew"))
	add_child(depot)

## weapons, armour and the locker of finds (src/scenes/Armoury.gd)
func _armoury() -> void:
	depot = preload("res://src/scenes/Armoury.gd").new()
	depot.closed.connect(func(): _open("crew"))
	add_child(depot)

## the Trade Depot is its own graphical room (src/scenes/Depot.gd): hold and sales, refinery, workshop
func _trade(tab: String = "") -> void:
	if "--depotdemo" in OS.get_cmdline_user_args() and not depot_demo_seeded:
		_seed_depot_demo()
	depot = preload("res://src/scenes/Depot.gd").new()
	if tab != "":
		depot.tab = tab                          # the FOUNDRY door: the depot's refinery
	depot.closed.connect(_close)
	add_child(depot)

func _seed_depot_demo() -> void:
	depot_demo_seeded = true
	var s = GameState.ship
	s.track_xp["craft"] = 140.0      # one refine away from Artisan, so the clip shows a tier-up and class 3 opening
	s.credits = maxf(s.credits, 6000.0)
	s.fuel_t = maxf(0.0, s.fuel_t - 12.0)
	for d in [["mars", "iron_oxide", 4.0, 0.72, Vector2(0.62, 0.41)], ["moon", "ilmenite", 3.0, 0.8, Vector2(0.44, 0.31)],
			["ceres", "platinum", 0.3, 0.9, Vector2(0.71, 0.55)], ["io", "sulfur", 3.0, 0.85, Vector2(0.3, 0.6)],
			["europa", "water_ice", 3.0, 0.9, Vector2(0.52, 0.2)]]:
		s.location = d[0]
		GameState.ctx = {"site": d[4]}
		s.add_cargo(d[1], d[2], d[3])
	s.location = "earth"
	GameState.ctx = {}
	var seed_mats := {"titanium": 0.5, "steel": 3.2, "glass": 0.4, "iron": 1.1, "sulfuric_acid": 0.6, "magnesium": 0.7}
	for m in seed_mats:
		s.materials[m] = seed_mats[m]

func sell_survey() -> float:
	var s = GameState.ship
	var total := 0.0
	for id in s.survey_unsold():
		var v2: Dictionary = s.survey_value(id, GameState.galaxy.body(id))
		s.credits += float(v2["mu"])
		total += float(v2["mu"])
		s.survey[id]["sold"] = true
		GameState.story.note("worlds_sold")
		if String(v2["verdict"]) == "habitable ✓":
			GameState.story.note("habitable_found")
		s.xp_for("Science", 15.0)
	if total != 0.0:
		GameState.say("The Colony Office pays %s for your survey data." % TelemetryExplain.mu(total))
	return total

func _airlock() -> void:
	var s = GameState.ship
	_title("Airlock — launch")
	_text("Ship mass %.1f t with %.1f t of fuel. The reactor flies you round the Sol system without using any. Fuel is for landings, take-offs and jumps to other stars." % [s.total_mass_t(), s.fuel_t])
	if s.fuel_t < 10.0:
		_text("Your tank is low. Fill it at the Trade Depot before you try to land.", UI.GOLD)
	if s.loan > 0.0:
		_text("Launching adds 2%% to your loan (%s owed)." % TelemetryExplain.mu(s.loan), UI.GOLD)
	var b := UI.button("Launch into the Sol System", func():
		s.start_trip()
		GameState.ctx = {"from": "earth"}
		GameState.goto("SpaceFlight"), 220)
	panel_box.add_child(b)
	var j := UI.button("Open the star map (FTL jumps)", func():
		s.start_trip()
		GameState.goto("StarMap"), 220)
	j.disabled = s.fuel_t < 1.0
	panel_box.add_child(j)
	_pod_offer()
	if GameState.has_save(1):
		panel_box.add_child(UI.button("Load last autosave", func(): GameState.load_game(1); GameState.goto(GameState.resume_scene())))

func _demo(_delta: float) -> void:
	# scripted tour for the recorded clip: walk to the Trade Depot, look in, come out, walk back
	demo_walking = ring.walking()
	if t < 7.0 and open_door == "":
		if t < 0.2:
			pending_door = "trade"
			ring.walk_to(ring.door_angle("trade"))
	elif t > 10.5 and open_door != "":
		_close()
		ring.walk_to(ring.door_angle("airlock"))
	if t > 16.0:
		get_tree().quit()

## --stationdemo: the whole ring, every wedge opened in turn for a moment (recordings)
func _station_demo(delta: float) -> void:
	demo_t += delta
	if demo_i >= DOORS.size():
		if demo_t > 3.0:
			get_tree().quit()
		return
	var id: String = DOORS[demo_i]["id"]
	if open_door == "" and ring.walking():
		demo_t = 0.0                                # count the pause from when the captain stops
	if open_door == "" and ring.door_near() != id:
		if not ring.walking():
			ring.walk_to(ring.door_angle(id))      # walk there, stop, let the view lean in, then open
		demo_t = 0.0
	elif open_door == id and not demo_open:
		demo_open = true                            # just went in: look round the room for a moment
		demo_t = 0.0
		print("DEMO room %s frame %d" % [id, Engine.get_frames_drawn()])
	elif open_door == id and demo_t > 2.5:
		_close()
		demo_open = false
		demo_i += 1
		demo_t = 0.0
	elif open_door == "" and ring.door_near() == id and not ring.walking() and demo_t > 2.2:
		print("DEMO door %s frame %d" % [id, Engine.get_frames_drawn()])   # standing at the door, looking in
		_open(id)
		if hangar != null:                         # the yard's door went into the hangar: look, then come out
			var h := hangar
			get_tree().create_timer(3.0).timeout.connect(func(): if is_instance_valid(h): h._leave())
		demo_t = 0.0

func smoke_test() -> void:
	for d in DOORS:
		_open(d["id"])
	_open("recruit")
	_close()
