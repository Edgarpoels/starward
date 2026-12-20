extends Node3D
## A real rigged 3D crew member or foe (Fighter3D: a GLB on the Quaternius CC0 skeleton with the UAL
## clips) behind the small figure interface the boarding and ruin scenes use, the same one the
## painted rig had: step(m, delta, pos, cam), react, hit_later, chest, muzzle, and the counters the
## views read (shots, strikes, blows, felled, struck).
## The fight rules drive it through m["evts"] (see RigFighter3D for the contract):
##   windup → attack() with the live StrikeClock move, so the contact frame lands on the impact tick
##   hurt / block / dodge / roll → Fighter3D's reactions; down → knock_down, back up → get_up
## Crew with their own model in assets/models/crew/<key>.glb wear it; everyone else humanoid wears
## the mannequin, tinted with their uniform (ours) or their race's colour (theirs).

const F3 = preload("res://src/render/Fighter3D.gd")
const MANNEQUIN := "res://assets/models/base/mannequin.glb"
const CREW_DIR := "res://assets/models/crew/%s.glb"

var fig: Node3D
var face3 := Vector3(1, 0, 0)
var y_stretch := 1.0
var selected := false
var strikes: Array = []
var blows: Array = []
var shots := 0
var struck := false
var felled := false
var beam := 1.0
var tier := 1
var tint := Color.WHITE
var atk_t := 0.0
var foe_hurt := false
var incoming := ""
var knock := Vector3.ZERO
var pending_hit := -1.0
var pending_dir := Vector3.ZERO
var pending_pow := 0.3
var team := 0
var race := "human"
var was_down := false
var last_pos := Vector3.INF
var gun_t := 0.0
var key := ""

## the crew model for this person, or "" (then the mannequin)
static func model_key(m: Dictionary) -> String:
	if int(m.get("team", 0)) != 0:
		return ""
	var k := String(m.get("model", ""))
	if k == "" and String(m.get("role", "")) == "captain":
		k = "captain"
	return k if k != "" and ResourceLoader.exists(CREW_DIR % k) else ""

static func available() -> bool:
	return ResourceLoader.exists(MANNEQUIN)

func setup(m: Dictionary, colours: Dictionary) -> void:
	team = int(m.get("team", 0))
	race = String(m.get("race", "human"))
	key = model_key(m)
	fig = F3.new()
	fig.manual = true                                  # stepped with the scene's own (fixed) time
	fig.model_path = CREW_DIR % key if key != "" else MANNEQUIN
	var col: Color = colours.get("uniform", m.get("col", Color(0.6, 0.6, 0.6))) if team == 0 else colours.get("skin", Color(0.75, 0.3, 0.25))
	fig.tint = col
	add_child(fig)
	atk_t = 0.4 + float(absi(String(m["name"]).hash()) % 10) * 0.12

static func strike_len() -> float:
	return 0.55

func react(push: Vector3, k: float) -> void:
	push.y = 0.0
	knock += push.normalized() * clampf(k, 0.1, 0.6) * 0.6 if push.length() > 0.01 else -face3 * k * 0.6
	blows.append(chest() + face3 * 0.15)
	if fig and fig.model:
		fig.on_strike_event({"kind": "hit"}, "target")

func hit_later(after: float, push: Vector3, power: float = 0.3) -> void:
	pending_hit = after
	pending_dir = push
	pending_pow = power

func chest() -> Vector3:
	return global_position + Vector3.UP * 1.1

func muzzle() -> Vector3:
	if fig and fig.model and fig.bone.has("hand_r"):
		return fig.hand_world_position()
	return chest() + face3 * 0.45

func step(m: Dictionary, delta: float, pos: Vector3, _cam: Camera3D) -> void:
	if fig == null or fig.model == null:
		position = pos
		return
	if pending_hit >= 0.0:
		pending_hit -= delta
		if pending_hit < 0.0:
			react(pending_dir, pending_pow)
	var fw: Vector2 = m.get("face", Vector2(1, 0))
	if fw.length() > 0.01:
		face3 = face3.lerp(Vector3(fw.x, 0, fw.y).normalized(), 1.0 - exp(-delta * 14.0))
		fig.heading = atan2(face3.x, face3.z)
	# speed: the movement's own (Locomotion), else measured from the spot
	var spd := 0.0
	if m.has("spd"):
		spd = float(m["spd"])
	elif last_pos != Vector3.INF and delta > 0.0:
		var d := Vector2(pos.x - last_pos.x, pos.z - last_pos.z).length()
		spd = d / delta if d < 3.0 else 0.0
	last_pos = pos
	var down: bool = float(m["hp"]) <= 0.0 or float(m.get("down", 0.0)) > 0.0
	if down and not was_down:
		fig.knock_down()
		felled = true
	elif was_down and not down:
		fig.get_up()
	was_down = down
	fig.set_ground_speed(0.0 if down else spd)
	_events(m)
	# guns: a shot every second or so while fighting at range (the view draws the bolt)
	if String(m.get("act", "")) == "fight" and bool(m.get("gun_on", false)) and not down:
		gun_t -= delta
		if gun_t <= 0.0:
			gun_t = 0.8 + float(absi(String(m["name"]).hash()) % 5) * 0.1
			shots += 1
	knock *= exp(-delta * 7.0)
	position = pos + knock
	visible = beam > 0.05
	fig.step(delta)

func _events(m: Dictionary) -> void:
	var evs: Array = m.get("evts", [])
	if evs.is_empty():
		return
	m["evts"] = []
	for ev in evs:
		match String(ev.get("ev", "")):
			"windup":
				var f = m.get("strike", null)
				if f != null:
					fig.attack(f["move"])
				struck = true
			"hurt":
				react(Vector3.ZERO, clampf(float(ev.get("dmg", 10.0)) / 25.0, 0.2, 0.6))
			"block":
				fig.on_strike_event({"kind": "block"}, "target")
			"dodge", "roll":
				fig.on_strike_event({"kind": "dodge"}, "target")
				knock += -face3 * 0.35
