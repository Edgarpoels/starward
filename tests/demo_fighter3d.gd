extends Node3D
## Two rigged fighters on a lit deck, at the boarding game's diorama angle:
##   godot --path . res://tests/demo_fighter3d.tscn [-- --quit-after-show]
## Ours (the captain built in Blender, assets/models/crew/captain.glb) walks in, breaks into a
## short run, slows to a stop and squares up. Exchange one: our hook, the foe (the Quaternius
## mannequin) reads the tell and blocks. Exchange two: the foe's maul lands, ours goes down and gets
## up. Every blow is a StrikeClock move; feet are held by the foot lock.
## Recording (30 fps, as in docs/fighter3d-base.mp4):
##   godot --path . --write-movie /tmp/f3d/out.png --fixed-fps 30 res://tests/demo_fighter3d.tscn -- --quit-after-show

const F = preload("res://src/render/Fighter3D.gd")
const SC = preload("res://src/sim/StrikeClock.gd")

const PITCH := 52.0                 # degrees down, as CombatView3D
const YAW := 35.0
const ACCEL := 2.6                  # m/s², speeding up and slowing down

var a: Node3D                       # our crew member (teal)
var b: Node3D                       # the foe (red)
var t := 0.0
var phase := "idle"
var phase_t := 0.0
var strike := {}                    # StrikeClock state of the swing in flight
var strike_t0 := 0.0
var swings := 0
var spark: MeshInstance3D
var spark_light: OmniLight3D
var spark_t := 9.0
var label: Label
var quit_after := false
var stop_at := Vector3(-0.35, 0, 0)
var travelled := 0.0
var swinger: Node3D
var victim: Node3D
var cam: Camera3D
var cam_c := Vector3.ZERO

func _ready() -> void:
	quit_after = "--quit-after-show" in OS.get_cmdline_user_args()
	_stage()
	a = F.new()
	a.manual = true
	a.model_path = "res://assets/models/crew/captain.glb"   # built in Blender from the paintings
	a.tint = Color(0.8, 0.92, 1.0)                           # a light wash over the painted texture
	a.position = Vector3(-9.6, 0, 3.0)
	add_child(a)
	a.face_towards(stop_at)
	b = F.new()
	b.manual = true
	b.tint = Color(0.85, 0.25, 0.2)
	b.position = Vector3(1.05, 0, 0)
	add_child(b)
	b.face_towards(Vector3(-1, 0, 0.3))
	_prop(a)
	_spark()
	var cl := CanvasLayer.new()
	add_child(cl)
	label = Label.new()
	label.position = Vector2(24, 18)
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	cl.add_child(label)

func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.06, 0.09)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.5, 0.62)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.6
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-2, 3.0, -2.5)
	fill.light_color = Color(0.3, 0.8, 0.9)
	fill.light_energy = 1.2
	fill.omni_range = 9.0
	add_child(fill)
	# deck: plates with dark seams
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 16)
	floor_mi.mesh = pm
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(wp.xz / 1.2) - 0.5);
	float seam = smoothstep(0.47, 0.49, max(g.x, g.y));
	vec2 c = floor(wp.xz / 1.2);
	float n = fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
	ALBEDO = mix(vec3(0.24, 0.25, 0.28) * (0.9 + 0.15 * n), vec3(0.07, 0.07, 0.08), seam);
	ROUGHNESS = 0.8;
}"""
	sm.shader = sh
	floor_mi.material_override = sm
	add_child(floor_mi)
	# a back wall and a few crates, for scale (crates 0.9 m)
	var wall := _box(Vector3(26, 3.0, 0.3), Vector3(0, 1.5, -3.2), Color(0.18, 0.2, 0.25))
	add_child(wall)
	for p in [Vector3(4.2, 0.45, -2.2), Vector3(5.2, 0.45, -2.0), Vector3(4.6, 1.35, -2.1), Vector3(-4.5, 0.45, -2.3)]:
		add_child(_box(Vector3(0.9, 0.9, 0.9), p, Color(0.42, 0.33, 0.2)))
	var strip := _box(Vector3(26, 0.08, 0.05), Vector3(0, 2.4, -3.03), Color(0.3, 0.9, 1.0))
	(strip.material_override as StandardMaterial3D).emission_enabled = true
	(strip.material_override as StandardMaterial3D).emission = Color(0.3, 0.9, 1.0)
	add_child(strip)
	cam = Camera3D.new()
	cam.fov = 30.0
	add_child(cam)

## the diorama camera, easing after the action
func _place_cam(delta: float) -> void:
	var want := a.position.lerp(b.position, 0.45) if phase in ["idle", "walk"] else a.position.lerp(b.position, 0.5)
	want.y = 0.8
	if cam_c == Vector3.ZERO:
		cam_c = want
	cam_c = cam_c.lerp(want, 1.0 - exp(-delta * 2.5))
	var yr := deg_to_rad(YAW)
	var pr := deg_to_rad(PITCH)
	cam.position = cam_c + Vector3(cos(pr) * sin(yr), sin(pr), cos(pr) * cos(yr)) * 10.5
	cam.look_at(cam_c, Vector3.UP)

func _box(size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.75
	mi.material_override = m
	mi.position = pos
	return mi

## a glowing knuckle guard on the weapon socket, so the socket can be seen to follow the hand
func _prop(f: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.8, 0.3)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.2)
	m.emission_energy_multiplier = 1.5
	mi.material_override = m
	f.weapon_socket.add_child(mi)

func _spark() -> void:
	spark = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	spark.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.9, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark.material_override = m
	spark.visible = false
	add_child(spark)
	spark_light = OmniLight3D.new()
	spark_light.light_color = Color(1.0, 0.75, 0.4)
	spark_light.omni_range = 3.0
	spark_light.light_energy = 0.0
	add_child(spark_light)

func _flash(p: Vector3, col: Color) -> void:
	spark.global_position = p
	spark_light.global_position = p + Vector3(0, 0.2, 0)
	(spark.material_override as StandardMaterial3D).albedo_color = col
	spark_light.light_color = col
	spark_t = 0.0

func _goto(p: String) -> void:
	phase = p
	phase_t = 0.0

func _process(delta: float) -> void:
	t += delta
	phase_t += delta
	var txt := ""
	match phase:
		"idle":
			txt = "our captain (Blender, from paintings) and a Quaternius mannequin (red)"
			if phase_t > 0.6:
				_goto("walk")
		"walk":
			var d := Vector2(stop_at.x - a.position.x, stop_at.z - a.position.z)
			var dist := d.length()
			var cruise := F.WALK_SPEED if travelled < 2.0 else F.RUN_SPEED     # walk, then a short run
			var v := minf(minf(a.speed + ACCEL * delta, cruise), sqrt(2.0 * ACCEL * maxf(dist - 0.02, 0.0)))
			if dist < 0.03 or v < 0.02 and phase_t > 1.0:
				v = 0.0
				_goto("square")
			a.set_ground_speed(v)
			if dist > 0.0:
				var step := minf(v * delta, dist)
				a.position += Vector3(d.x, 0, d.y) / dist * step
				travelled += step
			var wr: float = a.band_w["run"]
			var bd := "walk" if wr < 0.5 else "run"
			txt = "%s %.2f m/s: %s at %.2fx" % [bd, v, a.band_clip(bd), a.band_rate(bd)]
			if wr > 0.0 and wr < 1.0:
				txt += " (%d%% %s)" % [roundi(100 * wr), a.band_clip("run")]
			txt += ", feet locked"
		"square":
			a.set_ground_speed(0.0)
			var want := atan2(b.position.x - a.position.x, b.position.z - a.position.z)
			a.heading = lerp_angle(a.heading, want, 1.0 - exp(-delta * 8.0))
			txt = "square up"
			if phase_t > 0.6:
				_swing(a, b, "hook")
		"swing":
			txt = _strike_step()
		"pause":
			txt = "ready"
			if phase_t > 0.6:
				_swing(b, a, "maul")
		"down":
			txt = "knocked down"
			if phase_t > 0.4:
				a.get_up()
				_goto("getup")
		"getup":
			txt = "getting up"
			if not a.is_busy() and phase_t > 0.5:
				_goto("end")
		"end":
			txt = "ready"
			if phase_t > 1.0 and quit_after:
				get_tree().quit()
	a.step(delta)
	b.step(delta)
	_place_cam(delta)
	spark_t += delta
	var k := clampf(1.0 - spark_t / 0.18, 0.0, 1.0)
	spark.visible = k > 0.0
	spark.scale = Vector3.ONE * (0.5 + 1.5 * (1.0 - k))
	(spark.material_override as StandardMaterial3D).albedo_color.a = k
	spark_light.light_energy = 4.0 * k
	label.text = txt

func _swing(who: Node3D, at: Node3D, id: String) -> void:
	var m := SC.move(id)
	swinger = who
	victim = at
	who.face_towards(at.position)
	strike = SC.start("target", m, who.heading)
	strike_t0 = who.clock + get_process_delta_time()   # tick 0 is the pose of this frame's step
	who.attack(m, strike_t0)
	swings += 1
	_goto("swing")

func _strike_step() -> String:
	var want_tick := int(floor((swinger.clock + get_process_delta_time() - strike_t0) * SC.HZ + 1e-6))
	var c: Dictionary = strike["clock"]
	var blocking: bool = victim.act.get("kind", "") == "guard"
	while strike["tick"] <= want_tick and strike["state"] not in ["ready", "cancelled"]:
		var rel := victim.position - swinger.position
		SC.step(strike, {"target": {"id": "target", "x": rel.x, "z": rel.z, "radius": 0.4, "height": 1.8, "blocking": blocking}})
		for e in strike["events"]:
			match e["kind"]:
				"commit":
					if swings == 1:
						victim.raise_guard()            # the foe reads the tell and covers up
						blocking = true
				"block":
					victim.on_strike_event(e, "target")
					_flash(swinger.hand_world_position(), Color(0.5, 0.85, 1.0))
				"hit":
					if strike["move"]["id"] == "maul":
						victim.knock_down()             # a heavy blow puts them on the floor
					else:
						victim.on_strike_event(e, "target")
					_flash(swinger.hand_world_position(), Color(1.0, 0.8, 0.4))
				"miss":
					victim.lower_guard()
		strike["events"].clear()
	if strike["tick"] <= c["lock"]:
		swinger.heading = strike["heading"]
	var tk: int = strike["tick"]
	if strike["state"] == "ready":
		victim.lower_guard()
		_goto("pause" if swings == 1 else "down")
	var stage := "wind-up (aiming)" if tk < c["lock"] else ("wind-up, LOCKED" if tk < c["impact"] else ("strike: " + str(strike["outcome"]) if tk < c["recover"] else "recovery"))
	return "%s  tick %d / impact %d / ready %d   %s" % [strike["move"]["id"], tk, c["impact"], c["ready"], stage]
