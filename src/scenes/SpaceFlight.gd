extends Control
## Top-down Sol System flight. WASD / arrows fire the cruise drive in that
## direction (Newtonian: you keep drifting). X or Shift burns against your
## motion to brake. Slow down near a world and press E to enter orbit.
## 1 second of play = 1 hour of ship time.

const ShipParts = preload("res://src/render/ShipParts.gd")
const PlanetArt = preload("res://src/render/PlanetArt.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const ART = preload("res://src/render/PixelArtGen.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")

const TIME_SCALE := 9000.0     # ship seconds per real second (2.5 h a second: travel stays brisk)
const PX_PER_KMS := 11.0       # map pixels per second for each km/s
const ORBIT_SPEED_MAX := 8.0   # km/s
const BODY_PX := {"sun": 120, "earth": 42, "moon": 17, "mars": 30, "ceres": 16, "jupiter": 84, "europa": 18,
	"mercury": 20, "venus": 38, "io": 18, "ganymede": 24, "callisto": 22, "saturn": 96, "titan": 24, "enceladus": 12, "neptune": 60, "triton": 16}
const SHIP_PX := 30.0          # ship sprite height on the map
const CREW := ["SCIENCE", "NAVIGATION", "ENGINEERING", "COMMS", "MEDICAL"]

var pos := Vector2.ZERO
var vel := Vector2.ZERO        # km/s
var heading := -PI / 2.0
const TURN_RATE := 3.2         # radians a second
var mode_btn: Button
var back: Control                # backdrop, orbits and the Sun's halo (drawn behind the worlds)
var sprites := {}                # body id -> Sprite2D with its shader
const SUN_SHADER := preload("res://src/render/sun.gdshader")
const PLANET_SHADER := preload("res://src/render/planet.gdshader")
const ATMO := {"earth": Color(0.35, 0.6, 1.0, 0.55), "venus": Color(1.0, 0.85, 0.55, 0.5), "mars": Color(1.0, 0.6, 0.45, 0.25),
	"titan": Color(1.0, 0.65, 0.3, 0.5), "jupiter": Color(0.9, 0.8, 0.65, 0.3), "saturn": Color(0.95, 0.85, 0.6, 0.3), "neptune": Color(0.45, 0.65, 1.0, 0.5)}
const BANDS := {"jupiter": 1.0, "neptune": 0.7}
var thrusting := false
var backdrop: Texture2D
var ship_tex: Texture2D
var glow_tex: Texture2D
var flame_tex: Texture2D
var t := 0.0
var tex := {}
var near_id := ""
var out_of_fuel_btn: Button
var hud: Label
var contacts: Array = []     # [{key, id, p, hostile}] blips on the scanner
const CONTACT_PLAN := [["drone", "moon", Vector2(70, -40)], ["raiders", "mars", Vector2(-80, 60)], ["surveyor", "ceres", Vector2(50, 50)]]

func _ready() -> void:
	var g = GameState.galaxy
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	backdrop = _tex("res://assets/map/backdrop.jpg")
	ship_tex = _tex("res://assets/map/ship.png")
	for id in g.order:
		tex[id] = _tex("res://assets/map/%s.png" % id) if ResourceLoader.exists("res://assets/map/%s.png" % id) else PlanetArt.globe(g.body(id))
	glow_tex = _radial(Color(1.0, 0.85, 0.45, 0.32))
	_make_bodies()
	flame_tex = _radial(Color(0.65, 0.85, 1.0, 0.95))
	var from: String = GameState.ship.location
	pos = g.map_pos(from) + Vector2(0, -(BODY_PX.get(from, 10) * 0.5 + 16.0))
	if GameState.ctx.has("flight_pos"):
		pos = GameState.ctx["flight_pos"]
		vel = GameState.ctx.get("flight_vel", Vector2.ZERO) * 0.3
		GameState.ctx.erase("flight_pos")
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
	hud = UI.label("", UI.CREAM, 9)
	hud.position = Vector2(8, 312)
	add_child(hud)
	var bar := UI.row([
		UI.help(func(): var s = GameState.ship; TelemetryExplain.show_card("rocketry", {"mass_t": s.total_mass_t(), "fuel_t": s.fuel_t, "thrust_kn": s.CRUISE_THRUST_KN, "ve": s.CRUISE_VE})),
	])
	bar.position = Vector2(614, 309)
	add_child(bar)
	mode_btn = UI.button("", _toggle_mode, 120)
	mode_btn.position = Vector2(396, 262)
	add_child(mode_btn)
	_mode_text()
	var sm := UI.button("STAR MAP (M)", func(): GameState.ship.star = "sol"; GameState.goto("StarMap"), 90)
	sm.position = Vector2(520, 262)
	add_child(sm)
	out_of_fuel_btn = UI.button("Out of fuel — call a rescue tow (900 MU)", func():
		GameState.ship.rescue_tow()
		GameState.say("Towed back to Earth. The bill has been charged.")
		GameState.goto("StarportDeck"), 260)
	out_of_fuel_btn.position = Vector2(190, 150)
	out_of_fuel_btn.visible = false
	add_child(out_of_fuel_btn)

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
	var s = GameState.ship
	var dir := Vector2.ZERO
	var power := 1.0
	var keys := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): keys.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): keys.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): keys.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): keys.y += 1.0
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if stick.length() < 0.3:
		stick = Vector2.ZERO
	if GameState.flight_mode == "rotate":
		# steer and thrust: left/right turn the ship, up pushes forwards, down pushes backwards
		var turn := keys.x if keys.x != 0.0 else stick.x
		heading += turn * TURN_RATE * delta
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
		var want := keys.normalized() if keys != Vector2.ZERO else stick
		if want != Vector2.ZERO:
			heading = _turn_to(heading, want.angle(), TURN_RATE * 1.4 * delta)
			var line := cos(wrapf(want.angle() - heading, -PI, PI))
			if line > 0.0:
				dir = Vector2.from_angle(heading)
				power = line * minf(want.length(), 1.0)
	if (Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_SHIFT)) and vel.length() > 0.05:
		dir = -vel.normalized()
		power = 1.0
	if "--mapdemo" in OS.get_cmdline_user_args():
		var to_mars: Vector2 = GameState.galaxy.map_pos("mars") - pos
		if t < 2.5:
			heading = _turn_to(heading, to_mars.angle(), TURN_RATE * 1.4 * delta)
			dir = Vector2.from_angle(heading)
			power = 1.0
		elif t > 9.0 and vel.length() > 0.3: dir = -vel.normalized()
		if t > 12.0: get_tree().quit()
	thrusting = dir != Vector2.ZERO and s.fuel_t > 0.0
	if thrusting:
		dir = dir.normalized() * power
		var m_kg: float = s.total_mass_t() * 1000.0
		var a: float = PE.acceleration(s.CRUISE_THRUST_KN * 1000.0, m_kg)   # m/s^2
		vel += dir * a * delta * TIME_SCALE / 1000.0
		s.burn_cruise(delta * TIME_SCALE * power)
		GameState.notify()
	pos += vel * PX_PER_KMS * delta
	pos = pos.clamp(Vector2(-1400, -1400), Vector2(1400, 1400))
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
	near_id = ""
	var g = GameState.galaxy
	for id in g.order:
		if id == "sun":
			continue
		if pos.distance_to(g.map_pos(id)) < BODY_PX[id] * 0.5 + 18.0:
			near_id = id
	out_of_fuel_btn.visible = s.fuel_t <= 0.001 and near_id == ""
	hud.text = "Speed %.1f km/s   Push %.2f m/s²   Δv left %.1f km/s   %s" % [
		vel.length(), PE.acceleration(s.CRUISE_THRUST_KN * 1000.0, s.total_mass_t() * 1000.0),
		s.cruise_delta_v_ms() / 1000.0, _prompt()]
	if back != null:
		_place_bodies()
	queue_redraw()

func _prompt() -> String:
	for ct in contacts:
		if pos.distance_to(ct["p"]) < 160.0 and not ct["hostile"]:
			return "A friendly ship nearby — fly into it to meet them."
		if pos.distance_to(ct["p"]) < 160.0 and float(ct.get("chase", 0.0)) < 12.0:
			return "Contact closing! Outrun it (it gives up after %d s) or meet it." % int(12.0 - float(ct.get("chase", 0.0)))
	if near_id == "":
		return "WASD thrust · X brake · E near a world"
	var b: Dictionary = GameState.galaxy.body(near_id)
	if vel.length() > ORBIT_SPEED_MAX:
		return "Too fast for orbit of %s — brake below %d km/s" % [b["name"], int(ORBIT_SPEED_MAX)]
	if near_id == "earth":
		return "E: dock at Earth Orbital Spaceport"
	if b["type"] == "gas_giant":
		return "%s: %.1f g at the cloud tops — no surface. Try its moon Europa." % [b["name"], float(b["g"])]
	return "E: enter orbit of %s" % b["name"]

static func _turn_to(a: float, b: float, step: float) -> float:
	return a + clampf(wrapf(b - a, -PI, PI), -step, step)

func _toggle_mode() -> void:
	GameState.set_flight_mode("rotate" if GameState.flight_mode == "free" else "free")
	_mode_text()
	GameState.say("Controls: " + ("steer and thrust — left/right turn, up forwards, down backwards." if GameState.flight_mode == "rotate" else "free flight — push the way you want to go."))

func _mode_text() -> void:
	mode_btn.text = "CONTROLS: " + ("STEER (V)" if GameState.flight_mode == "rotate" else "FREE (V)")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		_toggle_mode()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_E, KEY_ENTER]:
		_enter()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		GameState.ship.star = "sol"
		GameState.goto("StarMap")

func _enter() -> void:
	if near_id == "" or vel.length() > ORBIT_SPEED_MAX:
		return
	var b: Dictionary = GameState.galaxy.body(near_id)
	if b["type"] == "gas_giant":
		return
	GameState.ship.location = near_id
	if near_id == "earth":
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
		var m := ShaderMaterial.new()
		if id == "sun":
			m.shader = SUN_SHADER
		else:
			m.shader = PLANET_SHADER
			m.set_shader_parameter("atmo", ATMO.get(id, Color(0, 0, 0, 0)))
			m.set_shader_parameter("bands", BANDS.get(id, 0.0))
			m.set_shader_parameter("spin", 1.0 if id != "neptune" else -0.7)
			m.set_shader_parameter("lit", id != "saturn")      # its rings would break the sphere
		sp.material = m
		add_child(sp)
		move_child(sp, k)
		k += 1
		sprites[id] = sp
	_place_bodies()

func _place_bodies() -> void:
	var g = GameState.galaxy
	var cam := pos - size * 0.5
	var sun_p: Vector2 = g.map_pos("sun")
	for id in sprites:
		var sp: Sprite2D = sprites[id]
		var wp: Vector2 = g.map_pos(id)
		sp.position = wp - cam
		var sz: float = BODY_PX[id]
		sp.scale = Vector2.ONE * (sz / sp.texture.get_width())
		if id != "sun":
			var to_sun := (sun_p - wp)
			(sp.material as ShaderMaterial).set_shader_parameter("sun_dir", to_sun.normalized() if to_sun.length() > 0.1 else Vector2.LEFT)
	back.queue_redraw()

func _draw_back() -> void:
	var g = GameState.galaxy
	var cam := pos - size * 0.5
	var bw := 940.0
	var bh := bw * 9.0 / 16.0
	var off := Vector2(-(bw - size.x) * 0.5, -(bh - size.y) * 0.5) - cam * 0.05
	back.draw_texture_rect(backdrop, Rect2(off, Vector2(bw, bh)), false)
	for id in g.order:
		var b: Dictionary = g.body(id)
		if b["type"] != "star" and b["parent"] == "sun":
			back.draw_arc(-cam, g.map_pos(id).length(), 0, TAU, 256, Color(UI.GOLD, 0.16), 1.0, true)
	var sp: Vector2 = g.map_pos("sun") - cam
	var halo := BODY_PX["sun"] * (2.6 + 0.06 * sin(t * 1.3))
	back.draw_texture_rect(glow_tex, Rect2(sp - Vector2(halo, halo) * 0.5, Vector2(halo, halo)), false)

func _draw() -> void:
	var g = GameState.galaxy
	var cam := pos - size * 0.5
	if back != null:
		_draw_labels(g, cam)
		return
	# deep-space backdrop with a slow parallax
	var bw := 940.0
	var bh := bw * 9.0 / 16.0
	var off := Vector2(-(bw - size.x) * 0.5, -(bh - size.y) * 0.5) - cam * 0.05
	draw_texture_rect(backdrop, Rect2(off, Vector2(bw, bh)), false)
	var font := get_theme_default_font()
	for id in g.order:
		var b: Dictionary = g.body(id)
		if b["type"] != "star" and b["parent"] == "sun":
			draw_arc(-cam, g.map_pos(id).length(), 0, TAU, 256, Color(UI.GOLD, 0.16), 1.0, true)
	# sun halo
	var sp: Vector2 = g.map_pos("sun") - cam
	var halo := BODY_PX["sun"] * (2.6 + 0.06 * sin(t * 1.3))
	draw_texture_rect(glow_tex, Rect2(sp - Vector2(halo, halo) * 0.5, Vector2(halo, halo)), false)
	for id in g.order:
		var p: Vector2 = g.map_pos(id) - cam
		var tx: Texture2D = tex[id]
		var sz: float = BODY_PX[id]
		var dims := Vector2(sz, sz * tx.get_height() / tx.get_width())
		draw_texture_rect(tx, Rect2(p - dims * 0.5, dims), false)
		var col := UI.GOLD if id == near_id else Color(UI.CREAM, 0.75)
		if id == near_id:
			draw_arc(p, sz * 0.5 + 6.0 + sin(t * 4.0), 0, TAU, 64, Color(UI.GOLD, 0.8), 1.0, true)
		draw_string(font, p + Vector2(-30, sz * 0.5 + 10), g.body(id)["name"], HORIZONTAL_ALIGNMENT_CENTER, 60, 8, col)
	_draw_ship()

func _draw_labels(g, cam: Vector2) -> void:
	var font := get_theme_default_font()
	for id in g.order:
		var p: Vector2 = g.map_pos(id) - cam
		var sz: float = BODY_PX[id]
		var col := UI.GOLD if id == near_id else Color(UI.CREAM, 0.75)
		if id == near_id:
			draw_arc(p, sz * 0.5 + 6.0 + sin(t * 4.0), 0, TAU, 64, Color(UI.GOLD, 0.8), 1.0, true)
		draw_string(font, p + Vector2(-30, sz * 0.5 + 10), g.body(id)["name"], HORIZONTAL_ALIGNMENT_CENTER, 60, 8, col)
	_draw_ship()

func _draw_ship() -> void:
	# ship: engine flame behind it, sprite nose along the heading
	var cam := pos - size * 0.5
	var font := get_theme_default_font()
	var c := size * 0.5
	var sc := SHIP_PX / ship_tex.get_height()
	draw_set_transform(c, heading + PI / 2.0, Vector2.ONE)
	if thrusting:
		var fl := 10.0 + randf() * 3.0
		for k in [-0.36, 0.36]:
			draw_texture_rect(flame_tex, Rect2(Vector2(k * SHIP_PX - 3.0, SHIP_PX * 0.42), Vector2(6.0, fl)), false)
	var sw := ship_tex.get_width() * sc
	draw_texture_rect(ship_tex, Rect2(Vector2(-sw * 0.5, -SHIP_PX * 0.5), Vector2(sw, SHIP_PX)), false)
	ShipParts.draw(self, GameState.ship.modules, GameState.ship.module_table, sw, SHIP_PX, t)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if vel.length() > 0.1:
		draw_line(c + vel.normalized() * 18.0, c + vel.normalized() * 34.0, Color(UI.GOLD, 0.7), 1.0, true)
	# scanner contacts: blinking blips, unidentified until you meet them
	for ct in contacts:
		var q: Vector2 = ct["p"] - cam
		var d: float = pos.distance_to(ct["p"])
		var blink := 0.55 + 0.45 * sin(t * 5.0 + q.x)
		var chasing: bool = ct["hostile"] and d < 160.0 and float(ct.get("chase", 0.0)) < 12.0
		var col := Color(1.0, 0.45, 0.35, blink) if chasing else Color(0.6, 0.9, 1.0, blink)
		if d > 330.0:
			# long-range sensors: an arrow at the screen edge pointing to it, with the distance
			var dir: Vector2 = (ct["p"] - pos).normalized()
			var e: Vector2 = (pos - cam) + dir * 150.0
			draw_colored_polygon(PackedVector2Array([e + dir * 7.0, e + dir.orthogonal() * 4.0, e - dir.orthogonal() * 4.0]), Color(col, 0.8))
			draw_string(font, e + Vector2(-30, -8), "contact %d" % int(d), HORIZONTAL_ALIGNMENT_CENTER, 60, 6, Color(col, 0.8))
			continue
		draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), col)
		draw_arc(q, 7.0, 0, TAU, 16, Color(col, 0.5), 1.0, true)
		if ct["hostile"]:
			draw_arc(q, 160.0, 0, TAU, 64, Color(col, 0.18), 1.0, true)     # how close before it notices you
		draw_string(font, q + Vector2(-20, -10), "CONTACT", HORIZONTAL_ALIGNMENT_CENTER, 40, 7, col)
	_draw_console()

func _draw_console() -> void:
	# Starflight-style bridge console: crew stations + readout strip
	var font := get_theme_default_font()
	UI.strip().draw(get_canvas_item(), Rect2(0, 284, 640, 50))
	var x := 8.0
	for i in CREW.size():
		var on := i == 1     # navigation has the helm on this screen
		var r := Rect2(x, 290, 98, 19)
		UI.key(on).draw(get_canvas_item(), r)
		draw_string(font, Vector2(x, 303), CREW[i], HORIZONTAL_ALIGNMENT_CENTER, 98, 8, UI.INK if on else Color(UI.CREAM, 0.75))
		x += 100.0
	var s = GameState.ship
	var fr: float = clampf(s.fuel_t / maxf(s.fuel_cap_t(), 0.001), 0.0, 1.0)
	draw_string(font, Vector2(512, 303), "FUEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(UI.CREAM, 0.7))
	draw_rect(Rect2(538, 295, 94, 7), Color(UI.CREAM, 0.15))
	draw_rect(Rect2(538, 295, 94 * fr, 7), UI.GOLD)

func smoke_test() -> void:
	vel = Vector2(1, 0)
	_process(0.1)
