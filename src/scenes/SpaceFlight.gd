extends Control
## Top-down Sol System flight. WASD / arrows fire the reactor drive in that
## direction (Newtonian: you keep drifting). X or Shift burns against your
## motion to brake. Slow down near a world and press E to enter orbit.
## 1 second of play = 2.5 hours of ship time.
## Fuel (owner, 23 Dec): the nuclear reactor drives the ship inside a star system, so flying here uses
## none. Fuel is for jumps to other stars, landings, take-offs and warping out of a fight.
## Gravity: every world pulls with a = GM ÷ r² (patched conics: inside a world's
## sphere of influence, the faint ring, only that world pulls; outside them all,
## the Sun). Worlds are drawn bigger than true scale (rocky worlds 9.5×, giants 17×),
## so r is measured from the drawing in true kilometres for that world.

const ShipParts = preload("res://src/render/ShipParts.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const ART = preload("res://src/render/PixelArtGen.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")
const GalaxyGen = preload("res://src/sim/GalaxyGenerator.gd")
const MiniMap = preload("res://src/scenes/MiniMap.gd")
const OrbitInsertion = preload("res://src/scenes/OrbitInsertion.gd")

const TIME_SCALE := 9000.0     # ship seconds per real second (2.5 h a second: travel stays brisk)
const PX_PER_KMS := 11.0       # map pixels per second for each km/s
const ORBIT_SPEED_MAX := 8.0   # km/s
## drawn widths, in the true order of size (Saturn's includes its rings)
const BODY_PX := {"sun": 120, "earth": 42, "venus": 38, "mars": 30, "mercury": 23, "jupiter": 84, "saturn": 96, "uranus": 62, "neptune": 60,
	"ganymede": 24, "titan": 24, "callisto": 22, "io": 19, "moon": 17, "europa": 16, "triton": 15, "pluto": 14, "titania": 13, "rhea": 13, "oberon": 13,
	"iapetus": 13, "charon": 12, "umbriel": 12, "ariel": 12, "dione": 12, "tethys": 12, "ceres": 12, "enceladus": 10, "miranda": 10, "mimas": 9, "phobos": 7, "deimos": 6}
const SHIP_PX := 30.0          # ship sprite height on the map
## How many times too big the worlds are drawn for their wells. It sets how hard they pull on the map:
## with 9.5 even low over Earth (0.11 m/s²) the pull is under half the engine's push (0.2 to 0.36), so you can
## always fly away. (With 3 it was 1.1 m/s²: more than the engine, and flying was a fight. Owner, 23 Dec.)
const GRAV_ZOOM := 9.5
const GIANT_ZOOM := 17.0
const EDGE := 9200.0           # px: the map ends past Pluto, wherever it is on its orbit
const SUN_NEAR_AU := 0.3       # closer in, the Sun pulls no harder than this (0.07 m/s²): at 0.14 it matched the engine and held you there
const SIDE := 1.0              # the side thrusters' push against sideways drift, as a share of the main engine
const BRAKE_X := 1.5           # braking uses the main engine turned round and the nose thrusters: half as hard again
const HELP := 0.42             # rad: push within 24° of your destination and the flight computer points the nose straight at it
const GO := Color(0.35, 1.0, 0.5)      # everything that leads to the destination is this green
const WhereTo = preload("res://src/scenes/WhereTo.gd")
const AU_M := 1.496e11
const G := 6.674e-11
const PREDICT_STEPS := 140
const PREDICT_DT := 0.07       # real seconds per step of the predicted path (≈ 10 s ahead)

var pos := Vector2.ZERO
var vel := Vector2.ZERO        # km/s
var zoom := 1.0                # the view draws back as you speed up, so you see what is coming
var fly_to := ""
var said_brake := false
var aim := {}                  # the world you are drifting towards: {id, s: seconds away, brake: seconds until you must brake}
var dust: Array = []           # specks that slide past, so speed can be seen where there is nothing else
var heading := -PI / 2.0
const TURN_RATE := 3.2         # radians a second
var mode_btn: Button
var prompt_label: Label
## rocks of the asteroid belt, 2.1 to 3.3 AU: [place, size, colour] (drawn only, far apart as they really are)
static func belt_rocks(n: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = 1801                      # the year Ceres was found
	var out := []
	for i in n:
		var au := clampf(r.randfn(2.7, 0.27), 2.1, 3.3)
		var g := r.randf_range(0.35, 0.62)
		out.append([Vector2.from_angle(r.randf() * TAU) * GalaxyGen.orbit_px(au), r.randf_range(0.5, 1.5), Color(g * 1.1, g, g * 0.88, 0.8)])
	return out

var belt := belt_rocks(2000)
var back: Control                # backdrop, orbits and the Sun's halo (drawn behind the worlds)
var sprites := {}                # body id -> Sprite2D with its shader
const SUN_SHADER := preload("res://src/render/sun.gdshader")

var thrusting := false
var backdrop: Texture2D
var ship_tex: Texture2D
var glow_tex: Texture2D
var flame_tex: Texture2D
var t := 0.0
var tex := {}
var near_id := ""
var minimap: Control           # the tilted system map in the corner
var hud: Label
var grav_label: Label
var pull := {}                 # the strongest pull right now: {id, a, r_m, gm, dir}
var predict := PackedVector2Array()
var inserting := false         # the orbit-insertion cut-in is playing
var contacts: Array = []     # [{key, id, p, hostile}] blips on the scanner
const CONTACT_PLAN := [["drone", "moon", Vector2(70, -40)], ["raiders", "mars", Vector2(-80, 60)], ["surveyor", "ceres", Vector2(50, 50)]]

var calm_until := 0          # ms: no star map before this
func _ready() -> void:
	add_to_group("pad_scene")
	var g = GameState.galaxy
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	backdrop = _tex("res://assets/map/backdrop.jpg")
	ship_tex = _tex(GameState.ship.sprite_path())
	for id in g.order:
		tex[id] = _tex("res://assets/map/%s.png" % id) if ResourceLoader.exists("res://assets/map/%s.png" % id) else PlanetArt.globe(g.body(id))
	glow_tex = _radial(Color(1.0, 0.85, 0.45, 0.32))
	_make_bodies()
	flame_tex = _radial(Color(0.65, 0.85, 1.0, 0.95))
	if GameState.ctx.has("after_fight"):          # a thumb still busy from the fight must not open the star map
		GameState.ctx.erase("after_fight")
		calm_until = Time.get_ticks_msec() + 1500
	var on_the_way := false
	var from: String = GameState.ship.location
	if not g.bodies.has(from):
		from = "earth"                     # (deep space or another star: start beside Earth, never crash)
	pos = g.map_pos(from) + Vector2(0, -(BODY_PX.get(from, 10) * 0.5 + 16.0))
	if BODY_PX.has(from) and from != "sun":
		vel = circular_velocity(pos)      # leave in a parking orbit, circling the world
	if GameState.ctx.has("flight_pos"):
		pos = GameState.ctx["flight_pos"]
		vel = GameState.ctx.get("flight_vel", Vector2.ZERO) * 0.3
		GameState.ctx.erase("flight_pos")
		on_the_way = true
	if "--flyby" in OS.get_cmdline_user_args():
		pos = g.map_pos("mars") + Vector2(-230, -52)
		vel = Vector2(2.5, 0.0)
		heading = 0.0
	for a in OS.get_cmdline_user_args():       # recordings: start beside any world (--near=ceres), --bigmap for the large map
		if a.begins_with("--flyto=") and g.bodies.has(a.substr(8)):
			fly_to = a.substr(8)
		if a.begins_with("--near=") and g.bodies.has(a.substr(7)):
			pos = g.map_pos(a.substr(7)) + Vector2(-70, 26)
			vel = Vector2.ZERO
	var met: Array = GameState.ctx.get("met", [])
	if not "--mapdemo" in OS.get_cmdline_user_args():
		for cp in CONTACT_PLAN:
			var key := "%s@%d" % [cp[0], GameState.ship.trips]
			var hostile: bool = cp[0] != "surveyor"
			# first trip out: no hostile ships, so you can look round the solar system first
			if hostile and (GameState.ship.trips < 2 or Guide.active()):
				continue
			if not key in met:
				contacts.append({"key": key, "id": cp[0], "p": g.map_pos(cp[1]) + cp[2], "hostile": hostile, "chase": 0.0})
		# the guide sends a friendly survey ship to meet you just above Earth
		if Guide.wants("meet") and not "surveyor@tut" in met:
			contacts.append({"key": "surveyor@tut", "id": "surveyor", "p": g.map_pos("earth") + Vector2(110, -60), "hostile": false, "chase": 0.0})
	grav_label = UI.label("", UI.CREAM, 8)
	grav_label.position = Vector2(8, 4)
	add_child(grav_label)
	hud = UI.label("", UI.CREAM, 9)
	hud.position = Vector2(126 if TouchPad.active else 8, 314)      # on touch, clear of the STEER stick
	add_child(hud)
	# what E would do here floats just above the slim bar
	prompt_label = UI.label("", UI.GOLD, 9)
	prompt_label.position = Vector2(hud.position.x, 294)
	prompt_label.add_theme_color_override("font_outline_color", UI.INK)
	prompt_label.add_theme_constant_override("outline_size", 4)
	add_child(prompt_label)
	# the slim bar (owner, 22 Dec): readout, controls, star map, fuel, [?] in one 25 px row
	var ky := UI.BAR.position.y + (UI.BAR.size.y - UI.SLIM_H) * 0.5
	var reach := maxf(0.0, TouchPad.px(48.0) - UI.SLIM_H - 4.0) if TouchPad.active else 0.0
	var hb := UI.slim("?", _drive_card, 22, false, reach)
	hb.tooltip_text = "How this works"
	hb.position = Vector2(474 if TouchPad.active else 612, ky)
	add_child(hb)
	mode_btn = UI.slim("", _toggle_mode, 112)
	mode_btn.position = Vector2(262, ky)
	mode_btn.visible = not TouchPad.active          # the touch stick always flies the modern way
	add_child(mode_btn)
	_mode_text()
	var sm := UI.slim("STAR MAP (M)", func(): GameState.ship.star = "sol"; GameState.goto("StarMap"), 88)
	sm.position = Vector2(380, ky)
	sm.visible = not TouchPad.active                # the pad has MAP
	add_child(sm)
	dest_btn = UI.slim("", ask_where, 150, false, reach)
	dest_btn.position = Vector2(8, 18)
	add_child(dest_btn)
	_dest_text()
	_mend_button()
	_pod_button()
	minimap = MiniMap.new()
	minimap.flight = self
	minimap.big = "--bigmap" in OS.get_cmdline_user_args()
	add_child(minimap)
	# leaving an orbit or the Spaceport: ask where to (not after a fight on the way, nor in the tutorial and demos)
	var demo := false
	for a in OS.get_cmdline_user_args():
		demo = demo or a.begins_with("--mapdemo") or a.begins_with("--fly") or a.begins_with("--orbitdemo") or a.begins_with("--near=") or a.begins_with("--bigmap")
	if not Guide.active() and not demo and not on_the_way and not GameState.testing:
		ask_where()

# --- the destination -------------------------------------------------------------------------------

var dest_btn: Button
## for a controller (autoload/Pad.gd): the stick flies, the D-pad steps through the buttons on screen
func pad_state() -> String:
	return "" if inserting else "dpad"

func pad_keys() -> Dictionary:
	return {} if inserting or asking != null else {JOY_BUTTON_A: KEY_SPACE}

var asking: Control            # the "Where to?" page, while it is open

func ask_where() -> void:
	if asking != null or inserting:
		return
	_near()
	asking = WhereTo.new()
	asking.flight = self
	asking.done.connect(func():
		asking = null
		_dest_text())
	add_child(asking)

func _dest_text() -> void:
	var id: String = GameState.ship.dest
	dest_btn.text = ("DESTINATION: %s" if TouchPad.active else "DESTINATION: %s (T)") % (String(GameState.galaxy.body(id)["name"]).trim_prefix("The ").to_upper() if id != "" else "NONE")
	dest_btn.visible = not Guide.active()

## seconds to fly to a world from here: push half the way, brake the rest
func fly_time(id: String) -> float:
	var d := maxf(0.0, pos.distance_to(GameState.galaxy.map_pos(id)) - BODY_PX.get(id, 10) * 0.5 - 14.0)
	var a := push_ms2() * TIME_SCALE / 1000.0 * PX_PER_KMS
	return sqrt(2.0 * d * (1.0 / a + 1.0 / (a * BRAKE_X)))

## how far away a world is: in AU, or in km when it is next door
func gap_text(id: String) -> String:
	var g = GameState.galaxy
	var here := pos.normalized() * GalaxyGen.au_at(pos.length())
	var p: Vector2 = g.map_pos(id)
	var au := here.distance_to(p.normalized() * GalaxyGen.au_at(p.length()))
	return "%.1f AU" % au if au >= 0.095 else "next door"

func push_ms2() -> float:
	var s = GameState.ship
	return PE.acceleration(s.cruise_kn() * 1000.0, s.total_mass_t() * 1000.0)

## where to point for the destination: the world itself, or the spot beside a planet that stands in the way
func turning_point() -> Vector2:
	var g = GameState.galaxy
	var id: String = GameState.ship.dest
	var goal: Vector2 = g.map_pos(id)
	var way := goal - pos
	var far := way.length()
	var hit := ""
	var first := INF
	for w in g.order:
		if w == "sun" or w == id or not BODY_PX.has(w) or g.body(w)["parent"] != "sun":
			continue
		var c: Vector2 = g.map_pos(w) - pos
		var room: float = BODY_PX[w] * 0.5 + 12.0
		var along := c.dot(way) / maxf(far, 1.0)
		if along > 0.0 and along < far and absf(c.cross(way)) / maxf(far, 1.0) < room and along < first \
				and goal.distance_to(g.map_pos(w)) > room:         # (a moon low over its own planet is not behind it)
			first = along
			hit = w
	if hit == "":
		return goal
	var c2: Vector2 = g.map_pos(hit)
	var side := way.orthogonal().normalized()
	if (pos + way * (first / far) - c2).dot(side) < 0.0:
		side = -side
	return c2 + side * (BODY_PX[hit] * 0.5 + 24.0)

## the flight computer's help: a push roughly towards the destination becomes a push straight at it
func _help(want: Vector2) -> Vector2:
	var id: String = GameState.ship.dest
	if id == "" or want == Vector2.ZERO or near_id == id:
		return want
	var to: Vector2 = turning_point() - pos
	var straight: Vector2 = GameState.galaxy.map_pos(id) - pos
	return Vector2.from_angle(to.angle()) * want.length() if absf(want.angle_to(to)) < HELP or absf(want.angle_to(straight)) < HELP else want

func _drive_card() -> void:
	var s = GameState.ship
	var m: float = s.total_mass_t()
	var f: float = s.cruise_kn()
	var well: Dictionary = pull if not pull.is_empty() else gravity_at(pos)
	TelemetryExplain.show_custom("The reactor drive", "a = F ÷ m      P = ½ × F × ve", [
		"Push: %d kN ÷ %.1f t = %.2f m/s². With 20 t more cargo: %.2f m/s²." % [int(f), m, f / m, f / (m + 20.0)],
		"The nuclear reactor powers it: ½ × %d 000 N × %d 000 m/s = %d million watts." % [int(f), int(s.CRUISE_VE / 1000.0), int(0.5 * f * 1000.0 * s.CRUISE_VE / 1.0e6)],
		"So flying inside a star system uses no fuel. (A real one still throws out a little gas to push against. The game leaves that out.)",
		"While you push, small side thrusters take out sideways drift, so the ship goes where the nose points. Let go and she coasts for ever.",
		"To stop you push backwards: stopping distance = v² ÷ 2a. Twice the speed needs four times the room. The brakes add the nose thrusters, so they push %.1f times as hard as the engine." % BRAKE_X,
		"With a destination set, the computer points the nose along the green line when you push roughly that way.",
		"Fuel is for the hard work: jumps to other stars, landings, take-offs and warping out of a fight.",
		"Pull here: %.3f m/s². Your push is %s." % [float(well["a"]), "%d times stronger" % int(f / m / float(well["a"])) if f / m > 2.0 * float(well["a"]) else "a little stronger"],
		"The worlds are drawn far too big, or you could not see them. At the edge of a rocky world on this map you are really 9.5 of its radii out, so the pull is 9.5² ≈ 90 times weaker than on its ground."])

## the hull mended on the way with metal you mined (owner, 23 Dec; src/sim/FieldRepair.gd)
const FieldRepair = preload("res://src/sim/FieldRepair.gd")
var mend_row: Control
func _mend_button() -> void:
	if mend_row:
		mend_row.queue_free()
		mend_row = null
	var s = GameState.ship
	if not FieldRepair.can(s):
		return
	var tier := String(GameState.story.difficulty)
	var reach := maxf(0.0, TouchPad.px(48.0) - UI.SLIM_H - 4.0) if TouchPad.active else 0.0
	mend_row = UI.row([UI.slim(FieldRepair.label(s), func():
		var p: Dictionary = FieldRepair.mend(s)
		Sound.play("zz_reward", -6.0)
		GameState.say(FieldRepair.said(s, p, tier))
		GameState.notify()
		_mend_button(), 190, false, reach),
		UI.slim("?", func(): TelemetryExplain.show_custom("Mending with mined metal", "hull % = tonnes × % a tonne", FieldRepair.card(s, tier)), 22, false, reach)])
	mend_row.position = Vector2(8, 56)
	add_child(mend_row)

## the cargo pod (owner, 28 Dec; src/sim/CargoPod.gd): your ore to Earth from out here
const CargoPod = preload("res://src/sim/CargoPod.gd")
var pod_row: Control
var pod_was := ""
func _pod_button() -> void:
	if pod_row:
		pod_row.queue_free()
		pod_row = null
	var s = GameState.ship
	pod_was = CargoPod.state(s)
	if not CargoPod.owned(s) or (pod_was == "home" and s.cargo.is_empty()):
		return
	var reach := maxf(0.0, TouchPad.px(48.0) - UI.SLIM_H - 4.0) if TouchPad.active else 0.0
	var pb := UI.slim(CargoPod.label(s), func():
		var p: Dictionary = CargoPod.send(s, GameState.story, 0.0)
		if not p.is_empty():
			Sound.play("zz_pod_launch", -4.0)
			GameState.say("Pod away: %.1f t of ore for Earth. You are paid when it arrives." % float(p["t"]))
			GameState.notify()
		_pod_button()
		_mend_button(), 190, false, reach)
	pb.disabled = pod_was != "home"
	pod_row = UI.row([pb, UI.slim("?", func(): TelemetryExplain.show_custom("The cargo pod", "MU = tonnes × price a tonne", CargoPod.card(s, String(GameState.story.difficulty), 0.0)), 22, false, reach)])
	pod_row.position = Vector2(8, 75 if not TouchPad.active else 92)
	add_child(pod_row)

func _tex(path: String) -> Texture2D:
	var img: Image = load(path).get_image()
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _radial(col: Color) -> Texture2D:
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128; gt.height = 128
	var gr := Gradient.new()
	gr.set_color(0, col)
	gr.set_color(1, Color(col, 0.0))
	gt.gradient = gr
	return gt

func _process(delta: float) -> void:
	t += delta
	if CargoPod.state(GameState.ship) != pod_was:
		_pod_button()
	elif pod_row != null and pod_was != "home":
		(pod_row.get_child(0) as Button).text = CargoPod.label(GameState.ship)
	if pod_row != null:
		pod_row.visible = asking == null       # (not over the "Where to?" card)
	if inserting or asking != null:
		return
	if Guide.active() and GameState.ship.dest != Guide.flight_dest():
		GameState.ship.dest = Guide.flight_dest()
	if "--orbitdemo" in OS.get_cmdline_user_args() and t > 1.2:
		near_id = GameState.ship.location
		vel = Vector2(2.5, 0.0)
		_enter()
		return
	var s = GameState.ship
	var dir := Vector2.ZERO
	var power := 1.0
	var keys := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): keys.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): keys.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): keys.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): keys.y += 1.0
	var stick: Vector2 = Pad.stick()
	if stick != Vector2.ZERO:
		keys = Vector2.ZERO                # (the controller also sends arrow keys: the stick itself is finer)
	var burn := Input.is_key_pressed(KEY_SPACE)       # A on a controller: full thrust the way the nose points
	# modern touch controls: the stick points the way to go and pushes as hard as it is pushed;
	# THRUST burns full along the nose
	var touch: Vector2 = _help(TouchPad.stick_vector())
	if TouchPad.active and (touch != Vector2.ZERO or TouchPad.held("thrust")):
		if touch != Vector2.ZERO:
			heading = _turn_to(heading, touch.angle(), TURN_RATE * 1.4 * delta)
			var along := cos(wrapf(touch.angle() - heading, -PI, PI))
			if along > 0.0:
				dir = Vector2.from_angle(heading)
				power = along * touch.length()
		if TouchPad.held("thrust"):
			dir = Vector2.from_angle(heading)
			power = 1.0
	elif GameState.flight_mode == "rotate":
		# steer and thrust: left/right turn the ship, up pushes forwards, down pushes backwards
		var turn := keys.x if keys.x != 0.0 else stick.x
		heading += turn * TURN_RATE * delta
		if turn == 0.0 and (keys.y < 0.0 or stick.y < 0.0):
			heading = _turn_to(heading, _help(Vector2.from_angle(heading)).angle(), TURN_RATE * 0.5 * delta)
		var fwd := -keys.y if keys.y != 0.0 else -stick.y
		if fwd > 0.1:
			dir = Vector2.from_angle(heading)
			power = minf(fwd, 1.0)
		elif fwd < -0.1:
			dir = -Vector2.from_angle(heading)
			power = minf(-fwd, 1.0) * 0.5      # the small nose thrusters are weaker
	else:
		# free flight: push any way (8 directions on keys, all round on a stick); the ship turns
		# smoothly to face it and the push grows as the nose comes round
		var want := _help(keys.normalized() if keys != Vector2.ZERO else stick)
		if want != Vector2.ZERO:
			heading = _turn_to(heading, want.angle(), TURN_RATE * 1.4 * delta)
			var line := cos(wrapf(want.angle() - heading, -PI, PI))
			if line > 0.0:
				dir = Vector2.from_angle(heading)
				power = line * minf(want.length(), 1.0)
	if burn and not TouchPad.held("thrust"):
		if dir == Vector2.ZERO and stick == Vector2.ZERO and keys == Vector2.ZERO:
			heading = _turn_to(heading, _help(Vector2.from_angle(heading)).angle(), TURN_RATE * 0.5 * delta)
		dir = Vector2.from_angle(heading)
		power = 1.0
	var brakes: bool = Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_SHIFT)
	# time to brake for the destination: the engine eases off by itself, and at Support the computer brakes too
	if not brakes and s.dest != "" and aim.get("id", "") == s.dest and float(aim["brake"]) <= 0.0 and vel.length() > ORBIT_SPEED_MAX * 0.6:
		if dir != Vector2.ZERO and dir.dot(vel) > 0.0:
			dir = Vector2.ZERO
		brakes = String(GameState.story.difficulty) == "support" and dir == Vector2.ZERO
	if brakes and vel.length() > 0.05:
		dir = -vel.normalized()
		power = BRAKE_X
	if "--flyby" in OS.get_cmdline_user_args():
		dir = Vector2.ZERO          # coast past Mars with the engine off: only gravity acts
		if t > 13.0: get_tree().quit()
	elif fly_to != "":                  # --flyto=jupiter: flown by the BRAKE cue, for recordings
		var to: Vector2 = GameState.galaxy.map_pos(fly_to) - pos
		var left: float = float(aim["brake"]) if aim.get("id", "") == fly_to else 9.0
		dir = Vector2.ZERO
		if t > 1.0 and left <= 0.45 and vel.length() > 2.0:
			dir = -vel.normalized()
			said_brake = true
		elif t > 1.0 and (not said_brake or vel.length() < 4.0) and near_id != fly_to:
			heading = _turn_to(heading, to.angle(), TURN_RATE * 1.4 * delta)
			if absf(wrapf(to.angle() - heading, -PI, PI)) < 0.5:
				dir = Vector2.from_angle(heading)
		power = 1.0
	elif "--mapdemo" in OS.get_cmdline_user_args():
		var to_mars: Vector2 = GameState.galaxy.map_pos("mars") - pos
		if t < 2.5:
			heading = _turn_to(heading, to_mars.angle(), TURN_RATE * 1.4 * delta)
			dir = Vector2.from_angle(heading)
			power = 1.0
		elif t > 9.0 and vel.length() > 0.3: dir = -vel.normalized()
		if t > 12.0: get_tree().quit()
	thrusting = dir != Vector2.ZERO
	if thrusting:
		dir = dir.normalized() * power
		var m_kg: float = s.total_mass_t() * 1000.0
		var a: float = PE.acceleration(s.cruise_kn() * 1000.0, m_kg)   # m/s^2
		if vel.dot(dir) < 0.0 and dir.length() > 1.0:                    # never brake past a standstill
			dir = dir.limit_length(maxf(0.01, vel.length() / (a * delta * TIME_SCALE / 1000.0)))
		vel += dir * a * delta * TIME_SCALE / 1000.0
		# pushing forwards, the flight computer uses the side thrusters to take out sideways drift, so you go
		# where the nose points (without it a tiny drift at 60 km/s misses the planet altogether)
		var off := vel - dir.normalized() * vel.dot(dir.normalized())
		if vel.dot(dir) > 0.0:
			vel -= off.limit_length(a * SIDE * power * delta * TIME_SCALE / 1000.0)
	# gravity: a = GM ÷ r² towards the world whose well you are in
	pull = gravity_at(pos)
	vel += pull["dir"] * float(pull["a"]) * delta * TIME_SCALE / 1000.0
	pos += vel * PX_PER_KMS * delta
	_collide()
	if absf(pos.x) > EDGE or absf(pos.y) > EDGE:      # the end of the map: the drift stops there
		if absf(pos.x) > EDGE: vel.x = 0.0
		if absf(pos.y) > EDGE: vel.y = 0.0
		pos = pos.clamp(Vector2(-EDGE, -EDGE), Vector2(EDGE, EDGE))
	zoom = lerpf(zoom, lerpf(1.0, 0.5, smoothstep(6.0, 45.0, vel.length())), 1.0 - exp(-delta * 1.6))
	aim = aim_at()
	predict = predict_path(pos, vel)
	for ct in contacts:
		var d: float = pos.distance_to(ct["p"])
		if ct["hostile"] and d < 160.0 and float(ct["chase"]) < 12.0:
			ct["chase"] = float(ct["chase"]) + delta                 # it gives up after 12 s
			ct["p"] += (pos - ct["p"]).normalized() * 24.0 * delta   # it has seen you and closes in
		if d < 26.0:
			GameState.ctx["contact"] = ct["id"]
			GameState.ctx["contact_key"] = ct["key"]
			GameState.ctx["flight_pos"] = pos + (pos - ct["p"]).normalized() * 30.0
			GameState.ctx["flight_vel"] = vel
			GameState.goto("Encounter")
			return
	_near()
	grav_label.text = _grav_text()
	hud.text = "Speed %.1f km/s   Push %.2f m/s²   Fuel use: 0 t" % [vel.length(), push_ms2()]
	var pr := _prompt()
	prompt_label.text = "ORBIT: " + pr.substr(3) if TouchPad.active and pr.begins_with("E: ") else pr
	if back != null:
		_place_bodies()
	queue_redraw()

## the world close enough to orbit
func _near() -> void:
	near_id = ""
	var g = GameState.galaxy
	var closest := 18.0                     # px from its edge: the closest one, where two are in reach
	for id in g.order:
		if id == "sun":
			continue
		var gap: float = pos.distance_to(g.map_pos(id)) - BODY_PX[id] * 0.5
		if id == GameState.ship.dest and gap < 18.0:
			near_id = id                       # your destination first, whatever else is near
			return
		if gap < closest:
			closest = gap
			near_id = id

## the world you will reach if you keep drifting, and how long you can wait before braking.
## Stopping distance = v² ÷ 2a
func aim_at() -> Dictionary:
	if vel.length() < 3.0:
		return {}
	var g = GameState.galaxy
	var v := vel * PX_PER_KMS
	var sp := v.length()
	var best := {}
	for id in g.order:
		if id == "sun" or not BODY_PX.has(id):
			continue
		var rel: Vector2 = g.map_pos(id) - pos
		var along := rel.dot(v) / sp
		var miss := absf(rel.cross(v)) / sp
		var room: float = along - BODY_PX[id] * 0.5 - 14.0
		var going: bool = id == GameState.ship.dest
		if along > 400.0 and g.body(id)["parent"] != "sun" and not going:
			continue                       # from far off you head for a planet, not for one of its moons
		if along <= 0.0 or miss > BODY_PX[id] * 0.5 + 24.0 + along * (0.12 if going else 0.05):
			continue
		var score := -1.0 if going else miss / along          # your destination, else the one you point at best
		if best.is_empty() or score < float(best["score"]):
			best = {"id": id, "score": score, "along": along, "s": maxf(room, 0.0) / sp, "brake": (room - stop_px()) / sp}
	return best

## map pixels it takes to stop from here: v² ÷ 2a, with the brakes' a
func stop_px() -> float:
	var v := vel.length() * PX_PER_KMS
	return v * v / (2.0 * push_ms2() * BRAKE_X * TIME_SCALE / 1000.0 * PX_PER_KMS)

## a place on the map -> the screen
func scr(p: Vector2) -> Vector2:
	return size * 0.5 + (p - pos) * zoom

# --- Gravity ---------------------------------------------------------------------

func _zoom(id: String) -> float:
	return GIANT_ZOOM if GameState.galaxy.body(id)["type"] == "gas_giant" else GRAV_ZOOM

func soi_px(id: String) -> float:
	# the sphere of influence drawn as a faint ring: inside it, this world's pull wins
	var b: Dictionary = GameState.galaxy.body(id)
	if b["type"] == "gas_giant":
		return BODY_PX[id] * 2.2
	return BODY_PX[id] * (1.4 if b["parent"] != "sun" else 2.4)     # (1.7 let the Moon bend your parking orbit round Earth)

func metres_per_px(id: String) -> float:
	return float(GameState.galaxy.body(id)["radius_m"]) / (BODY_PX[id] * 0.5) * _zoom(id)

var wells: Array = []          # [size of the well in px, place, id], worked out once
func gravity_at(p: Vector2) -> Dictionary:
	var g = GameState.galaxy
	if wells.is_empty():
		for id in g.order:
			# a tiny moon (Phobos, Deimos) has no well of its own: its sphere of influence,
			# r = a (m ÷ M)^(2/5), lies inside its own surface, so its planet pulls right up to it
			if id != "sun" and BODY_PX.has(id) and not g.body(id).get("no_well", false):
				wells.append([soi_px(id), g.map_pos(id), id])
		wells.sort_custom(func(a, b): return a[0] < b[0])
	var best := "sun"
	for w in wells:                       # smallest first: a moon's well lies inside its planet's
		if p.distance_squared_to(w[1]) < w[0] * w[0]:
			best = w[2]
			break
	var d: Vector2 = g.map_pos(best) - p
	var r_px := d.length()
	var r_m: float
	if best == "sun":
		# the map squeezes distance as AU^(2/3), so undo that for the Sun's true distance
		r_m = maxf(GalaxyGen.au_at(r_px), SUN_NEAR_AU) * AU_M
	else:
		r_m = maxf(r_px, BODY_PX[best] * 0.5) * metres_per_px(best)
	var gm := G * float(g.body(best)["mass_kg"])
	return {"id": best, "a": gm / (r_m * r_m), "r_m": r_m, "gm": gm, "dir": d / r_px if r_px > 0.01 else Vector2.ZERO}

func circular_velocity(p: Vector2) -> Vector2:
	# speed for a circle round the world whose well p is in: v²/r = a (on the map)
	var pl := gravity_at(p)
	if pl["id"] == "sun":
		return Vector2.ZERO
	var r_px: float = p.distance_to(GameState.galaxy.map_pos(pl["id"]))
	var a_px: float = float(pl["a"]) * TIME_SCALE / 1000.0 * PX_PER_KMS
	return Vector2(pl["dir"]).orthogonal() * sqrt(a_px * r_px) / PX_PER_KMS

func predict_path(p: Vector2, v: Vector2) -> PackedVector2Array:
	# where you will drift if you stop pushing: the same gravity, stepped ahead
	var out := PackedVector2Array([p])
	var g = GameState.galaxy
	for i in PREDICT_STEPS:
		var pl := gravity_at(p)
		v += pl["dir"] * float(pl["a"]) * PREDICT_DT * TIME_SCALE / 1000.0
		p += v * PX_PER_KMS * PREDICT_DT
		out.append(p)
		if pl["id"] != "sun" and p.distance_to(g.map_pos(pl["id"])) < BODY_PX[pl["id"]] * 0.5:
			break
	return out

func _collide() -> void:
	# you cannot fly through a world: slide round its edge, losing the inward speed
	var g = GameState.galaxy
	var going: String = GameState.ship.dest
	for id in g.order:
		if id == "sun" or not BODY_PX.has(id):
			continue
		if going != "" and id != going and g.body(id)["parent"] != "sun":
			continue                       # on the way somewhere else you pass above the little moons
		var c: Vector2 = g.map_pos(id)
		var rr: float = BODY_PX[id] * 0.5 + 2.0
		if pos.distance_to(c) < rr:
			var n := (pos - c).normalized()
			pos = c + n * rr
			var vin := vel.dot(n)
			if vin < 0.0:
				vel -= n * vin

static func _sci(x: float) -> String:
	var e := floori(log(x) / log(10.0))
	return "%.2f×10%s" % [x / pow(10.0, e), _sup(e)]

static func _sup(n: int) -> String:
	var d := "⁰¹²³⁴⁵⁶⁷⁸⁹"
	var out := ""
	for ch in str(n):
		out += "⁻" if ch == "-" else d[int(ch)]
	return out

static func _km(m: float) -> String:
	if m >= 1.0e10:
		return "%.1f million km" % (m / 1.0e9)
	var k := int(round(m / 1000.0))
	var s := str(k)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += " "
		out += s[i]
	return out

func _grav_text() -> String:
	if pull.is_empty():
		return ""
	var nm: String = GameState.galaxy.body(pull["id"])["name"]
	return "PULL  %s   a = GM ÷ r² = %s ÷ (%s)² = %s m/s²" % [nm, _sci(float(pull["gm"])), _km(float(pull["r_m"])) + ("" if float(pull["r_m"]) >= 1.0e10 else " km"),
		_sci(float(pull["a"])) if float(pull["a"]) < 0.001 else ("%.3f" % float(pull["a"])) if float(pull["a"]) < 0.1 else "%.2f" % float(pull["a"])]

func _prompt() -> String:
	var p := _prompt_keys()
	return p.replace("E: ", "ORBIT: ") if TouchPad.active else p      # the pad's ORBIT button is the E key

func _prompt_keys() -> String:
	for ct in contacts:
		if pos.distance_to(ct["p"]) < 160.0 and not ct["hostile"]:
			return "A friendly ship nearby — fly into it to meet them."
		if pos.distance_to(ct["p"]) < 160.0 and float(ct.get("chase", 0.0)) < 12.0:
			return "Contact closing! Outrun it (it gives up after %d s) or meet it." % int(12.0 - float(ct.get("chase", 0.0)))
	if near_id == "" and not aim.is_empty():
		var nm: String = GameState.galaxy.body(aim["id"])["name"]
		var slowing: bool = Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_SHIFT) or said_brake
		if slowing and float(aim["brake"]) < 2.0:
			return "Braking for %s: stopping distance = v² ÷ 2a" % nm
		if float(aim["brake"]) <= 0.35:
			return "BRAKE for %s!  Stopping distance = v² ÷ 2a" % nm
		if float(aim["brake"]) < 60.0:
			return "Heading for %s: %d s away. Start braking in %d s." % [nm, int(ceil(float(aim["s"]))), int(ceil(float(aim["brake"])))]
	if near_id == "" and GameState.ship.dest != "":
		var to: String = GameState.ship.dest
		return "To %s: %s, about %d s. Push along the green line." % [GameState.galaxy.body(to)["name"], gap_text(to), roundi(fly_time(to))]
	if near_id == "":
		return "Stick: fly · BRAKE · ORBIT near a world" if TouchPad.active else "WASD thrust · X brake · E near a world"
	var b: Dictionary = GameState.galaxy.body(near_id)
	if vel.length() > ORBIT_SPEED_MAX:
		return "Too fast for orbit of %s — brake below %d km/s" % [b["name"], int(ORBIT_SPEED_MAX)]
	if near_id == "earth":
		return UI.words("E: dock at Earth Orbital Spaceport")
	if b["type"] == "gas_giant":
		return UI.words("E: orbit %s (%.1f g at the cloud tops, no surface: scoop fuel from its clouds)") % [b["name"], float(b["g"])]
	if b.has("station"):
		return UI.words("E: enter orbit of %s — %s is there (fuel, repairs, buys cargo)") % [b["name"], b["station"]["name"]]
	return UI.words("E: enter orbit of %s") % b["name"]

static func _turn_to(a: float, b: float, step: float) -> float:
	return a + clampf(wrapf(b - a, -PI, PI), -step, step)

func _toggle_mode() -> void:
	GameState.set_flight_mode("rotate" if GameState.flight_mode == "free" else "free")
	_mode_text()
	GameState.say("Controls: " + ("steer and thrust — left/right turn, up forwards, down backwards." if GameState.flight_mode == "rotate" else "free flight — push the way you want to go."))

func _mode_text() -> void:
	mode_btn.text = "CONTROLS: " + ("STEER (V)" if GameState.flight_mode == "rotate" else "FREE (V)")

func _unhandled_input(event: InputEvent) -> void:
	if inserting:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		_toggle_mode()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T and not Guide.active():
		ask_where()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N:
		minimap.toggle()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_E, KEY_ENTER]:
		_enter()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M and Time.get_ticks_msec() >= calm_until:
		GameState.ship.star = "sol"
		GameState.goto("StarMap")

func _enter() -> void:
	if near_id == "" or vel.length() > ORBIT_SPEED_MAX:
		return
	var b: Dictionary = GameState.galaxy.body(near_id)
	if inserting:
		return
	inserting = true
	GameState.ship.location = near_id
	if GameState.ship.dest == near_id:
		GameState.ship.dest = ""                 # you are there
	dest_btn.visible = false
	# a short cut-in: fall in, braking burn, the orbit closes, then the ship circles
	var ins = OrbitInsertion.new()
	minimap.visible = false
	ins.setup(b, vel.length(), ship_tex, _arrived.bind(near_id))
	add_child(ins)
	if "--orbitdemo" in OS.get_cmdline_user_args():
		print("ORBIT %s v_inf %.2f km/s v_p %.2f v_c %.2f e %.2f" % [near_id, ins.v_inf / 1000.0, ins.v_p / 1000.0, ins.v_c / 1000.0, ins.e_in])

func _arrived(id: String) -> void:
	if id == "earth":
		GameState.say("Docked at Earth Orbital Spaceport. Game saved.")
		GameState.goto("StarportDeck")
	else:
		GameState.save_game(1)
		GameState.goto("OrbitalScan")

# the worlds are sprites with shaders, drawn behind this node's own drawing (labels, ship)
func _make_bodies() -> void:
	back = Control.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.show_behind_parent = true
	back.size = Vector2(640, 360)
	back.draw.connect(_draw_back)
	add_child(back)
	move_child(back, 0)
	var g = GameState.galaxy
	var k := 1
	for id in g.order:
		var sp := Sprite2D.new()
		sp.texture = tex[id]
		sp.show_behind_parent = true
		var m: ShaderMaterial
		if id == "sun":
			m = ShaderMaterial.new()
			m.shader = SUN_SHADER
		else:
			m = PlanetShade.material(id, Vector2.LEFT, g.body(id))
		sp.material = m
		add_child(sp)
		move_child(sp, k)
		k += 1
		sprites[id] = sp
	_place_bodies()

func _place_bodies() -> void:
	var g = GameState.galaxy
	var sun_p: Vector2 = g.map_pos("sun")
	for id in sprites:
		var sp: Sprite2D = sprites[id]
		var wp: Vector2 = g.map_pos(id)
		sp.position = scr(wp)
		sp.visible = Rect2(Vector2.ZERO, size).grow(BODY_PX[id]).has_point(sp.position)
		var sz: float = BODY_PX[id]
		sp.scale = Vector2.ONE * (sz * zoom / sp.texture.get_width())
		if id != "sun":
			var to_sun := (sun_p - wp)
			(sp.material as ShaderMaterial).set_shader_parameter("sun_dir", to_sun.normalized() if to_sun.length() > 0.1 else Vector2.LEFT)
	back.queue_redraw()

func _draw_back() -> void:
	var g = GameState.galaxy
	var bw := 940.0
	var bh := bw * 9.0 / 16.0
	var off := Vector2(-(bw - size.x) * 0.5, -(bh - size.y) * 0.5) - (pos / EDGE * 88.0).clamp(Vector2(-140, -80), Vector2(140, 80))
	back.draw_texture_rect(backdrop, Rect2(off, Vector2(bw, bh)), false)
	_draw_dust()
	# from here on in map pixels: the view does the rest
	back.draw_set_transform(size * 0.5 - pos * zoom, 0.0, Vector2(zoom, zoom))
	var view := Rect2(pos - size * 0.5 / zoom, size / zoom)
	var half := view.size.length() * 0.5
	for id in g.order:
		var b: Dictionary = g.body(id)
		if b["type"] != "star" and b["parent"] == "sun":
			var r: float = g.map_pos(id).length()
			if absf(pos.length() - r) > half:
				continue
			if r < half * 2.0:
				back.draw_arc(Vector2.ZERO, r, 0, TAU, 256, Color(UI.GOLD, 0.16), 1.0 / zoom, true)
			else:                                 # only the piece in view
				var a := pos.angle()
				var w := asin(minf(half / r, 1.0)) * 1.3
				back.draw_arc(Vector2.ZERO, r, a - w, a + w, 96, Color(UI.GOLD, 0.2), 1.0 / zoom, true)
	if absf(pos.length() - GalaxyGen.orbit_px(2.7)) < 700.0 + half:
		var wide := view.grow(4.0)
		for r in belt:                        # the asteroid belt: Ceres's own neighbourhood
			if wide.has_point(r[0]):
				back.draw_circle(r[0], r[1] / sqrt(zoom), r[2])
	var halo := BODY_PX["sun"] * (2.6 + 0.06 * sin(t * 1.3))
	if view.grow(halo).has_point(Vector2.ZERO):
		back.draw_texture_rect(glow_tex, Rect2(Vector2(halo, halo) * -0.5, Vector2(halo, halo)), false)
	# gravity wells: a faint ring at the edge of each world's pull, brighter when you are in it,
	# and fainter rings inside where the pull is 4× and 16× stronger (half and quarter the distance)
	for id in g.order:
		if id == "sun" or not BODY_PX.has(id) or g.body(id).get("no_well", false):
			continue
		var c: Vector2 = g.map_pos(id)
		var soi := soi_px(id)
		if not view.grow(soi).has_point(c):
			continue
		var inside: bool = pull.get("id", "") == id
		var col := Color(0.55, 0.8, 1.0, 0.30 if inside else 0.13)
		back.draw_arc(c, soi, 0, TAU, 96, col, 1.0 / zoom, true)
		for k in [0.5, 0.25]:
			var rr: float = soi * k
			if rr > BODY_PX[id] * 0.5 + 3.0:
				back.draw_arc(c, rr, 0, TAU, 64, Color(col, col.a * 0.6), 1.0 / zoom, true)
	back.draw_set_transform(Vector2.ZERO)

## specks of dust: they slide past and stretch into streaks with speed
func _draw_dust() -> void:
	if dust.is_empty():
		var r := RandomNumberGenerator.new()
		r.seed = 77
		for i in 54:
			dust.append([Vector2(r.randf(), r.randf()), r.randf_range(0.35, 1.0)])
	var sp := vel.length()
	var tail := -vel * PX_PER_KMS * zoom * 0.035
	for d in dust:
		var k: float = d[1]
		var box := size + Vector2(80, 80)
		var q := Vector2(d[0]) * box - pos * zoom_dust() * k
		q = Vector2(fposmod(q.x, box.x), fposmod(q.y, box.y)) - Vector2(40, 40)
		var col := Color(0.8, 0.88, 1.0, (0.12 + 0.3 * smoothstep(1.0, 25.0, sp)) * k)
		if sp > 3.0:
			back.draw_line(q, q + tail * k, col, 0.9, true)
		else:
			back.draw_circle(q, 0.6, col)

func zoom_dust() -> float:
	return 0.7             # (not the view's own zoom: that would make every speck jump as it changes)

func _draw() -> void:
	_draw_labels(GameState.galaxy)

func _draw_labels(g) -> void:
	var font := get_theme_default_font()
	for id in g.order:
		var p: Vector2 = scr(g.map_pos(id))
		if not Rect2(Vector2.ZERO, size).grow(80.0).has_point(p):
			continue
		var sz: float = BODY_PX[id] * zoom
		var col := UI.GOLD if id == near_id else Color(UI.CREAM, 0.75)
		if id == near_id:
			draw_arc(p, sz * 0.5 + 6.0 + sin(t * 4.0), 0, TAU, 64, Color(UI.GOLD, 0.8), 1.0, true)
		draw_string(font, p + Vector2(-30, sz * 0.5 + 10), g.body(id)["name"], HORIZONTAL_ALIGNMENT_CENTER, 60, 8, col)
		if kind_of(id) != "" and pos.distance_to(g.map_pos(id)) < 190.0 and (id == near_id or g.body(id)["parent"] == "sun"):
			draw_string(font, p + Vector2(-50, sz * 0.5 + 18), kind_of(id), HORIZONTAL_ALIGNMENT_CENTER, 100, 6, Color(col, 0.7))
	_draw_signposts(g, font)
	_draw_ship()

const SIGN_R := 98.0            # px from the ship to the signposts
## the space between worlds is wide now: small arrows round the ship point to the nearest ones out of view,
## with the true distance in AU, and the one you are heading for in gold
func _draw_signposts(g, font: Font) -> void:
	var home := GalaxyGen.true_au(pos)
	var list := []
	for id in g.order:
		if id != "sun" and g.body(id)["parent"] != "sun":
			continue
		var wp: Vector2 = g.map_pos(id)
		if Rect2(Vector2.ZERO, size).grow(-14.0).has_point(scr(wp)):
			continue
		var d := pos.distance_to(wp)
		list.append([-1.0 if aim.get("id", "") == id else d, id, wp])
	list.sort_custom(func(a, b): return a[0] < b[0])
	var used := []
	for it in list:
		var a: float = (Vector2(it[2]) - pos).angle()
		if used.any(func(u): return absf(wrapf(u - a, -PI, PI)) < 0.34):
			continue
		used.append(a)
		var dir := Vector2.from_angle(a)
		var e := size * 0.5 + dir * SIGN_R
		var gold: bool = it[0] < 0.0
		var col := Color(UI.GOLD, 0.95) if gold else Color(UI.CREAM, 0.62 - 0.1 * used.size())
		draw_colored_polygon(PackedVector2Array([e + dir * 6.0, e + dir.orthogonal() * 3.2, e - dir.orthogonal() * 3.2]), col)
		var au: float = home.distance_to(GalaxyGen.true_au(it[2]))
		var words := "%s %.1f AU" % [g.body(it[1])["name"], au]
		draw_string(font, e + dir * 16.0 + Vector2(-40 + dir.x * 22.0, 3), words, HORIZONTAL_ALIGNMENT_CENTER, 80, 7, col)
		if used.size() >= 4:
			break

## what sort of world it is, when that is not plain to see: "dwarf planet", "moon of Saturn"
static func kind_of(id: String) -> String:
	var b: Dictionary = GameState.galaxy.body(id)
	if b["type"] == "dwarf":
		return "dwarf planet"
	return "moon of %s" % GameState.galaxy.body(b["parent"])["name"] if b["type"] == "moon" else ""

func _draw_ship() -> void:
	# ship: engine flame behind it, sprite nose along the heading
	var ship_px := SHIP_PX * lerpf(1.0, zoom, 0.5)
	var font := get_theme_default_font()
	var c := size * 0.5
	# predicted path: dots that fade with time, curving as gravity bends it
	for i in range(2, predict.size(), 2):
		var f := 1.0 - float(i) / predict.size()
		draw_circle(scr(predict[i]), 1.1, Color(0.6, 0.95, 1.0, 0.75 * f))
	_draw_way(font, c)
	# pull arrow: points at the world pulling you; its length grows with a
	if not pull.is_empty() and float(pull["a"]) > 0.002:
		var a: float = float(pull["a"])
		var ln := clampf(14.0 + 40.0 * sqrt(a / 0.3), 14.0, 64.0)
		var dir: Vector2 = pull["dir"]
		var tip := c + dir * ln
		var pc := Color(0.55, 0.85, 1.0, 0.9)
		draw_line(c + dir * 10.0, tip, pc, 1.5, true)
		draw_colored_polygon(PackedVector2Array([tip + dir * 5.0, tip + dir.orthogonal() * 3.5, tip - dir.orthogonal() * 3.5]), pc)
		var lp := tip + dir * 8.0 + Vector2(-24, 3)
		draw_string(font, lp, "%.2f m/s²" % a if a >= 0.01 else "%.3f m/s²" % a, HORIZONTAL_ALIGNMENT_CENTER, 48, 7, pc)
	var sc := ship_px / ship_tex.get_height()
	draw_set_transform(c, heading + PI / 2.0, Vector2.ONE)
	if thrusting:
		var fl := 10.0 + randf() * 3.0
		for k in [-0.36, 0.36]:
			draw_texture_rect(flame_tex, Rect2(Vector2(k * ship_px - 3.0, ship_px * 0.42), Vector2(6.0, fl)), false)
	var sw := ship_tex.get_width() * sc
	draw_texture_rect(ship_tex, Rect2(Vector2(-sw * 0.5, -ship_px * 0.5), Vector2(sw, ship_px)), false)
	ShipParts.draw(self, GameState.ship.modules, GameState.ship.module_table, sw, ship_px, t)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if vel.length() > 0.1:
		draw_line(c + vel.normalized() * 18.0, c + vel.normalized() * 34.0, Color(UI.GOLD, 0.7), 1.0, true)
	# where you would stop if you braked now: v² ÷ 2a ahead
	if not aim.is_empty():
		var stop := scr(pos + vel.normalized() * stop_px())
		if Rect2(Vector2.ZERO, size).grow(-20.0).has_point(stop) and stop.distance_to(c) > 40.0:
			var side := vel.normalized().orthogonal() * 6.0
			draw_line(stop - side, stop + side, Color(UI.GOLD, 0.85), 1.5, true)
			draw_string(font, stop + Vector2(-20, -9), "STOP", HORIZONTAL_ALIGNMENT_CENTER, 40, 6, Color(UI.GOLD, 0.85))
	# scanner contacts: blinking blips, unidentified until you meet them
	for ct in contacts:
		var q: Vector2 = scr(ct["p"])
		var d: float = pos.distance_to(ct["p"])
		var blink := 0.55 + 0.45 * sin(t * 5.0 + q.x)
		var chasing: bool = ct["hostile"] and d < 160.0 and float(ct.get("chase", 0.0)) < 12.0
		var col := Color(1.0, 0.45, 0.35, blink) if chasing else Color(0.6, 0.9, 1.0, blink)
		if d * zoom > 330.0:
			# long-range sensors: an arrow at the screen edge pointing to it, with the distance
			var dir: Vector2 = (ct["p"] - pos).normalized()
			var e: Vector2 = c + dir * 150.0
			draw_colored_polygon(PackedVector2Array([e + dir * 7.0, e + dir.orthogonal() * 4.0, e - dir.orthogonal() * 4.0]), Color(col, 0.8))
			draw_string(font, e + Vector2(-30, -8), "contact %d" % int(d), HORIZONTAL_ALIGNMENT_CENTER, 60, 6, Color(col, 0.8))
			continue
		draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), col)
		draw_arc(q, 7.0, 0, TAU, 16, Color(col, 0.5), 1.0, true)
		if ct["hostile"]:
			draw_arc(q, 160.0 * zoom, 0, TAU, 64, Color(col, 0.18), 1.0, true)     # how close before it notices you
		draw_string(font, q + Vector2(-20, -10), "CONTACT", HORIZONTAL_ALIGNMENT_CENTER, 40, 7, col)
	_draw_console()

## the green way to the destination: a dashed line that runs towards it, a ring round it, and an arrow at the
## edge of the screen with the distance and time while it is out of sight
func _draw_way(font: Font, c: Vector2) -> void:
	var id: String = GameState.ship.dest
	if id == "" or not BODY_PX.has(id):
		return
	var q := scr(GameState.galaxy.map_pos(id))
	var way := q - c
	if way.length() < 1.0:
		return
	var u := way.normalized()
	var area := Rect2(Vector2(46, 46), size - Vector2(92, 104 if not TouchPad.active else 168))       # above the thumb controls
	var seen := area.has_point(q)
	var end: float = way.length() - BODY_PX[id] * 0.5 * zoom - 9.0
	if not seen:                                       # as far as the edge of the clear part of the screen
		end = 1e9
		if absf(u.x) > 0.001: end = minf(end, ((area.end.x if u.x > 0.0 else area.position.x) - c.x) / u.x)
		if absf(u.y) > 0.001: end = minf(end, ((area.end.y if u.y > 0.0 else area.position.y) - c.y) / u.y)
	var bend := turning_point()
	if bend != GameState.galaxy.map_pos(id):             # round the planet in between, then on
		var b := scr(bend)
		draw_dashed_line(c + (b - c).normalized() * 34.0, b, Color(GO, 0.8), 1.5, 8.0, true)
		draw_dashed_line(b, c + u * end if seen else b + (q - b).normalized() * 90.0, Color(GO, 0.45), 1.5, 8.0, true)
		draw_circle(b, 3.0, GO)
	var at := 34.0 + fmod(t * 26.0, 16.0) if bend == GameState.galaxy.map_pos(id) else INF
	while at < end - 8.0:
		draw_line(c + u * at, c + u * minf(at + 8.0, end - 8.0), Color(GO, 0.7), 1.5, true)
		at += 16.0
	if seen:
		var r: float = BODY_PX[id] * 0.5 * zoom + 8.0 + sin(t * 3.0) * 1.5
		draw_arc(q, r, 0, TAU, 64, GO, 1.5, true)
		draw_string(font, q + Vector2(-60, -r - 5.0), "DESTINATION", HORIZONTAL_ALIGNMENT_CENTER, 120, 7, GO)
		return
	var e := c + u * end
	var side := u.orthogonal()
	draw_colored_polygon(PackedVector2Array([e + u * 11.0, e - u * 5.0 + side * 8.0, e - u * 1.5, e - u * 5.0 - side * 8.0]), GO)
	var words := "%s  %s · %d s" % [String(GameState.galaxy.body(id)["name"]).trim_prefix("The ").to_upper(), gap_text(id), roundi(fly_time(id))]
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var lp := e - u * 16.0 + Vector2(-w * 0.5, 3.0 + (12.0 if u.y < 0.3 else -10.0))
	lp.x = clampf(lp.x, 10.0, size.x - w - 10.0)
	draw_rect(Rect2(lp + Vector2(-3, -9), Vector2(w + 6, 12)), Color(0.0, 0.08, 0.03, 0.7))
	draw_string(font, lp, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, GO)

func _draw_console() -> void:
	# one slim strip: the readout and keys sit on it; the fuel gauge fills the right end
	var font := get_theme_default_font()
	UI.strip().draw(get_canvas_item(), UI.BAR)
	if TouchPad.active:
		return                                       # the thumb buttons are there; fuel is in the top bar
	var s = GameState.ship
	var fr: float = clampf(s.fuel_t / maxf(s.fuel_cap_t(), 0.001), 0.0, 1.0)
	draw_string(font, Vector2(478, 325), "FUEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(UI.CREAM, 0.7))
	draw_rect(Rect2(504, 318, 100, 7), Color(UI.CREAM, 0.15))
	draw_rect(Rect2(504, 318, 100 * fr, 7), UI.GOLD)

func smoke_test() -> void:
	vel = Vector2(1, 0)
	_process(0.1)
	var ins = OrbitInsertion.new()
	ins.setup(GameState.galaxy.body("mars"), 3.0, ship_tex, func(): pass)
	add_child(ins)
	for k in 70:
		ins._process(0.1)
	ins.queue_free()
