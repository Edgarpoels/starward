extends Node3D
## One crew member in the close fight, HD-2D style: a pixel-art sprite standing upright in the
## lit 3D room, turned towards the camera round the vertical axis only, with a soft shadow on the floor.
## The sheet row comes from which way they face *as seen from the camera*, so turning the camera
## turns the figures too. Animations: idle, walk, shoot/use, hit, down (see PixelCrew).
## The fight rules live in CloseCombat; this only shows them.

const PC = preload("res://src/render/PixelCrew.gd")
const SHADER := preload("res://src/render/pixel_sprite.gdshader")
const Gear = preload("res://src/sim/Gear.gd")

var info: Dictionary
var quad: MeshInstance3D
var mat: ShaderMaterial
var shadow: MeshInstance3D
var team := 0
var race := "human"
var face3 := Vector3(1, 0, 0)
var row := 0
var col := 0
var state := "idle"
var t := 0.0
var walk_acc := 0.0
var last_pos := Vector3.ZERO
var last_hp := 100.0
var knock := Vector3.ZERO          # knock-back: where a hit pushed them, easing back
var lunge := 0.0                   # metres forward during a blow
var hit_t := 0.0
var flash := 0.0
var atk_t := 0.0                   # time until their next shot or blow
var atk_clock := -1.0              # time into the current attack (-1: none)
var atk_gun := false
var was_down := false
var y_stretch := 1.0
# read and cleared by the view
var shots := 0                     # shots fired since the view last looked (it draws the tracers)
var struck := false                # a blow started this frame (the view makes the foe wait their turn)
var cur_plan: Dictionary = {}
var strikes: Array = []            # blows landed since the view last looked: {power, side, big} (arcs and the foe's flinch)
var felled := false                # knocked down this frame
var blows: Array = []              # world points where a blow or bullet landed on *this* figure: sparks
var foe_hurt := false
var incoming := ""
var beam := 1.0                    # teleport: 1 whole, 0 gone
var tier := 1
var selected := false
var tint := Color(1, 1, 1)         # set by the view from the room they stand in
var dmg_acc := 0.0
var pending_hit := -1.0            # a blow on its way: react when it lands
var pending_dir := Vector3.ZERO
var pending_pow := 0.3

## a shot or blow lands: flash white, flinch and get knocked back along push (no blood: a school game)
func react(push: Vector3, k: float) -> void:
	flash = 1.0
	hit_t = 0.3 + k * 0.3
	dmg_acc = 0.0
	push.y = 0.0
	knock += push.normalized() * clampf(k, 0.1, 0.6) if push.length() > 0.01 else -face3 * k
	blows.append(chest() + face3 * 0.15)

func hit_later(after: float, push: Vector3, power: float = 0.3) -> void:
	pending_hit = after
	pending_dir = push
	pending_pow = power

## sounds through the Sound autoload when it is there (the test runner has none)
func _sfx(sound: String, db: float) -> void:
	var snd := get_node_or_null("/root/Sound")
	if snd:
		snd.play(sound, db)

static func strike_len() -> float:
	return 0.55

## how a race throws a melee attack: wind-up, number of strikes, time between, push on the foe
func melee_plan() -> Dictionary:
	match race:
		"krellid": return {"wind": 0.15, "n": 3, "gap": 0.14, "lunge": 0.22, "power": 0.18}
		"vaurak": return {"wind": 0.5, "n": 1, "gap": 0.4, "lunge": 0.6, "power": 0.75}
		"sylvari": return {"wind": 0.18, "n": 2, "gap": 0.2, "lunge": 0.45, "power": 0.25}
	return {"wind": 0.22, "n": 1 if randf() < 0.5 else 2, "gap": 0.25, "lunge": 0.38, "power": 0.3}

func setup(m: Dictionary, colours: Dictionary) -> void:
	team = int(m.get("team", 0))
	race = PC.race_of(m)
	info = PC.sheet_for(m)
	var cell: Vector2i = info["cell"]
	var px: float = info["px"]
	var feet_px: float = float(info["feet_v"]) * cell.y
	quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(cell.x, cell.y) * px
	qm.center_offset = Vector3(0, (2.0 * feet_px - cell.y) * px * 0.5, 0)
	quad.mesh = qm
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	if bool(info["indexed"]):
		mat.set_shader_parameter("sheet_idx", info["tex"])
		mat.set_shader_parameter("indexed", true)
		mat.set_shader_parameter("pal", PC.palette(m, colours["skin"], colours["hair"], colours["uniform"], colours["trim"], colours["feature"]))
	else:
		mat.set_shader_parameter("sheet_col", info["tex"])
		mat.set_shader_parameter("indexed", false)
	mat.set_shader_parameter("cell", cell)
	mat.set_shader_parameter("feet_v", info["feet_v"])
	mat.set_shader_parameter("fig_v", info["fig_v"])
	mat.set_shader_parameter("outline", Color(0.02, 0.1, 0.12) if team == 0 else Color(0.32, 0.03, 0.04))
	quad.material_override = mat
	add_child(quad)
	shadow = MeshInstance3D.new()
	var sm := QuadMesh.new()
	sm.size = Vector2(1.15, 0.75)
	sm.orientation = PlaneMesh.FACE_Y
	shadow.mesh = sm
	shadow.position.y = 0.04
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_texture = _blob()
	smat.albedo_color = Color(0, 0, 0, 0.55)
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	shadow.material_override = smat
	add_child(shadow)
	last_hp = float(m["hp"])
	face3 = Vector3(Vector2(m.get("face", Vector2(1, 0))).x, 0, Vector2(m.get("face", Vector2(1, 0))).y)
	atk_t = 0.4 + float(absi(String(m["name"]).hash()) % 10) * 0.12     # crews never strike in lockstep

static var _blob_tex: Texture2D
static func _blob() -> Texture2D:
	if _blob_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.75))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 32
		gt.height = 32
		_blob_tex = gt
	return _blob_tex

func _gun_tier(m: Dictionary, gun: bool) -> void:
	var g: Dictionary = m.get("gear", {})
	var id := String(g.get("gun", "")) if gun else String(g.get("hand", ""))
	var ft := Gear.family_of(id)
	tier = int(ft[1]) if not ft.is_empty() else 1

## chest height in front of them, where shots leave from
func muzzle() -> Vector3:
	return global_position + Vector3(0, 1.05 * y_stretch, 0) + face3 * 0.5

func chest() -> Vector3:
	return global_position + Vector3(0, 1.0 * y_stretch, 0)

## called every frame by the 3D view. pos = feet in the room; cam = the camera
func step(m: Dictionary, delta: float, pos: Vector3, cam: Camera3D) -> void:
	t += delta
	var moved := Vector2(pos.x - last_pos.x, pos.z - last_pos.z).length()
	if moved > 3.0:
		moved = 0.0                                   # a jump (teleport): no steps for that
	last_pos = pos
	var fw: Vector2 = m.get("face", Vector2(1, 0))
	if fw.length() > 0.01:
		face3 = face3.lerp(Vector3(fw.x, 0, fw.y).normalized(), 1.0 - exp(-delta * 14.0))
	row = PC.dir_row(face3, cam.global_transform.basis)
	var hp: float = m["hp"]
	var down := hp <= 0.0 or float(m.get("down", 0.0)) > 0.0
	var walking := not (m.get("path", []) as Array).is_empty() or String(m.get("act", "")) == "close_in" or float(m.get("fly", 0.0)) > 0.0
	var act := String(m.get("act", ""))
	var hide_gear := true
	# damage from anything the view doesn't show landing (fire, vacuum, arcs): flinch now and then
	if not down:
		dmg_acc += maxf(0.0, last_hp - hp)
		if dmg_acc > 18.0 and hit_t <= 0.0:
			react(-face3, 0.25)
	if pending_hit >= 0.0:
		pending_hit -= delta
		if pending_hit < 0.0 and not down:
			react(pending_dir, pending_pow)
	last_hp = hp
	hit_t -= delta
	flash = maxf(0.0, flash - delta * 6.0)
	knock = knock * exp(-delta * 4.0)
	lunge = move_toward(lunge, 0.0, delta * 2.5)
	if down:
		state = "down"
		col = 0
		if not was_down:
			felled = true
			knock += -face3 * 0.45
		was_down = true
		atk_clock = -1.0
	else:
		was_down = false
		if bool(m.get("yield", false)):
			state = "idle"
			col = 0
		elif hit_t > 0.0:
			state = "hit"
			col = 0
		elif walking:
			state = "walk"
			walk_acc += moved
			col = int(walk_acc / 0.3) % 6
			atk_clock = -1.0
		else:
			atk_t -= delta
			var r := _act(m, act, delta)
			state = r[0]
			col = r[1]
			hide_gear = r[2]
	var a0: Array = PC.ANIM[state]
	mat.set_shader_parameter("frame", Vector2i(int(a0[0]) + mini(col, int(a0[1]) - 1), row))
	mat.set_shader_parameter("flash", flash)
	mat.set_shader_parameter("beam", beam)
	mat.set_shader_parameter("hide_gear", hide_gear)
	mat.set_shader_parameter("y_stretch", y_stretch)
	mat.set_shader_parameter("lift", 0.15 if selected else 0.0)
	mat.set_shader_parameter("tint", tint)
	shadow.visible = beam > 0.4
	shadow.scale = Vector3(1.3, 1, 1.3) if state == "down" else Vector3.ONE
	position = pos + knock + face3 * lunge

## what they do standing still: [state, frame in that animation, hide the gun]
func _act(m: Dictionary, act: String, delta: float) -> Array:
	match act:
		"fight", "sabotage", "grapple":
			if atk_clock < 0.0 and atk_t <= 0.0:
				atk_clock = 0.0
				atk_gun = act == "fight" and bool(m.get("gun_on", false))
				_gun_tier(m, atk_gun)
				if atk_gun:
					atk_t = randf_range(0.9, 1.5)
				else:
					atk_t = randf_range(1.4, 2.2) if act != "grapple" else 1.6
					cur_plan = melee_plan()
					struck = true
			if atk_clock >= 0.0:
				atk_clock += delta
				if atk_gun:
					# raise and aim (0.35 s), fire: recoil and muzzle flash (0.12 s), hold the aim
					if atk_clock < 0.35:
						return ["shoot", 0, false]
					if not has_meta("fired"):
						set_meta("fired", true)
						shots += 1
						_sfx("gun_t%d" % clampi(tier, 1, 8), -14.0)
					if atk_clock < 0.47:
						return ["shoot", 1, false]
					if atk_clock > 0.9:
						atk_clock = -1.0
						remove_meta("fired")
					return ["shoot", 0, false]
				# a blow by race (research: each race fights its own way):
				# Krellid: a four-arm flurry, three quick strikes; Vaurak: a long wind-up and one heavy blow
				var plan: Dictionary = cur_plan
				var wind: float = plan["wind"]
				var gap: float = plan["gap"]
				var n: int = plan["n"]
				if atk_clock < wind:
					knock -= face3 * delta * (0.6 if race == "vaurak" else 0.0)     # the Vaurak rears back
					return ["shoot", 0, true]
				var k := int((atk_clock - wind) / gap)
				if k < n:
					if int(get_meta("blow_n", -1)) != k:
						set_meta("blow_n", k)
						lunge = float(plan["lunge"])
						strikes.append({"power": float(plan["power"]), "side": 1 if k % 2 == 0 else -1, "big": race == "vaurak"})
						_sfx("swish" if tier > 1 else "punch", -14.0 if race == "vaurak" else -16.0)
					return ["shoot", 1 if fmod(atk_clock - wind, gap) < gap * 0.6 else 0, true]
				if atk_clock < wind + gap * n + 0.2:
					return ["shoot", 0, true]
				atk_clock = -1.0
				remove_meta("blow_n")
			if bool(m.get("gun_on", false)) and act == "fight":
				return ["shoot", 0, false]          # covering the foe between shots
			return ["idle", int(t * 1.6) % 2, true]
		"held":
			return ["hit", 0, true]
		"held_ground":
			return ["shoot", 0, true]           # HOLD: guard up, waiting for them to come into reach
		"fix", "fire":
			return ["shoot", int(t * 3.0) % 2, true]   # hands busy at the panel or the extinguisher
		"station", "heal":
			return ["shoot", 0, true]
	return ["idle", int(t * 1.6) % 2, true]
