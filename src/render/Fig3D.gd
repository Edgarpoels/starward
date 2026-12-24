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
const RigSprite3D = preload("res://src/render/RigSprite3D.gd")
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
var work_t := 0.0
var key := ""

## the model for this body: assets/models/crew/<key>.glb named after the art folders, as RigSprite3D.key_for
## works it out (human_<caste>_<sex> by their post, <race>_<sex> for the other species); "" → the mannequin
const ENEMY_DIR := "res://assets/models/enemy/%s.glb"

## their side's own outfit, when the owner's painted one exists: assets/models/enemy/<race>.glb, the
## captain captain_<race>.glb (else <race>.glb); "" → the crew model of the species, faction-tinted
static func enemy_path(m: Dictionary) -> String:
	var r := String(m.get("race", "human"))
	if r in ["terran", "sol"]:
		r = "human"
	if String(m.get("kind", "")) == "scavenger":
		r = "scavenger"                              # ruin scavengers wear their own outfits, whatever their race
	if bool(m.get("captain", false)) and ResourceLoader.exists(ENEMY_DIR % ("captain_" + r)):
		return ENEMY_DIR % ("captain_" + r)
	var role := String(m.get("kit_role", kit_role(m)))
	if role != "" and ResourceLoader.exists(ENEMY_DIR % (r + "_" + role)):
		return ENEMY_DIR % (r + "_" + role)
	return ENEMY_DIR % r if ResourceLoader.exists(ENEMY_DIR % r) else ""

## an enemy's job from their kit: well armoured = heavy, a long gun and light armour = scout,
## anyone else (warrior, trooper, raider) wears the race's base outfit
static func kit_role(m: Dictionary) -> String:
	var st: Dictionary = m.get("st", {})
	if st.is_empty():
		return ""
	if float(st.get("armour", 0.0)) >= 0.4:
		return "heavy"
	if String(st.get("gun", "")) != "" and float(st.get("range", 0.0)) >= 4.0 and float(st.get("armour", 0.0)) < 0.2:
		return "scout"
	return ""

static func model_key(m: Dictionary) -> String:
	var k := String(m.get("model", ""))
	if k == "":
		k = RigSprite3D.key_for(m)
	if k == "" and String(m.get("role", "")) == "captain":
		k = "captain"
	return k if k != "" and ResourceLoader.exists(CREW_DIR % k) else ""

## their side's look until the owner paints enemy outfits: the right species, but our uniform painted over
## in their faction's colour (near-black with a strong hue), so nobody mistakes a boarder for crew
const FACTION := {"vaurak": Color(0.55, 0.12, 0.08), "krellid": Color(0.5, 0.35, 0.05), "sylvari": Color(0.12, 0.35, 0.1),
	"aethel": Color(0.3, 0.15, 0.5), "oort": Color(0.1, 0.3, 0.45), "pyre": Color(0.45, 0.12, 0.02), "human": Color(0.35, 0.08, 0.1)}
func _faction_look() -> void:
	var col: Color = FACTION.get(race if race != "terran" else "human", FACTION["human"])
	for n in fig.model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is StandardMaterial3D:
				var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = Color(col.r * 2.2, col.g * 2.2, col.b * 2.2)   # bright enough to read on a dark deck
				mi.set_surface_override_material(i, mat)

static func available() -> bool:
	return ResourceLoader.exists(MANNEQUIN)

func setup(m: Dictionary, colours: Dictionary) -> void:
	team = int(m.get("team", 0))
	race = String(m.get("race", "human"))
	key = model_key(m)
	fig = F3.new()
	fig.manual = true                                  # stepped with the scene's own (fixed) time
	fig.model_path = CREW_DIR % key if key != "" else MANNEQUIN
	var own_outfit := ""
	if team != 0:
		own_outfit = enemy_path(m)
		if own_outfit != "":
			fig.model_path = own_outfit                  # the owner's painted enemy outfit: no faction paint over it
	var col: Color = colours.get("uniform", m.get("col", Color(0.6, 0.6, 0.6))) if team == 0 else colours.get("skin", Color(0.75, 0.3, 0.25))
	fig.tint = col
	add_child(fig)
	if team != 0 and fig.model != null and own_outfit == "":
		_faction_look()
	if fig.model != null:
		# theirs in their own painted outfits: a stronger glow of the faction colour, so a brown Vaurak
		# never sinks into a bronze Vaurak deck
		var fc: Color = FACTION.get(race if race != "terran" else "human", FACTION["human"])
		_rim(Color(1.0, 0.85, 0.6) if team == 0 else (fc.lightened(0.55) if own_outfit != "" else fc.lightened(0.3)), 0.18 if (team != 0 and own_outfit != "") else 0.07)
	_contact_shadow()
	_wear(m)
	atk_t = 0.4 + float(absi(String(m["name"]).hash()) % 10) * 0.12

var worn := ""
## the weapons in their hands and (ours) the armour on them, whenever it changes. Foes already wear their
## people's painted armour, so they only take the weapons.
func _wear(m: Dictionary) -> void:
	var g: Dictionary = m.get("gear", {})
	var now := str(g)
	if now == worn or fig == null or fig.model == null:
		return
	worn = now
	fig.weapon_scale = 1.25
	fig.wear(g if team == 0 else {"gun": g.get("gun", ""), "hand": g.get("hand", "")})

## fighters above the local noise (Rain Hollow): a restrained rim of light on every edge, warm for
## ours and in the faction colour for theirs, so faces and silhouettes read on a dark deck
func _rim(col: Color, glow: float = 0.07) -> void:
	for n in fig.model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is StandardMaterial3D:
				var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.rim_enabled = true
				mat.rim = 0.55
				mat.rim_tint = 0.6
				mat.emission_enabled = true               # and a whisper of the colour, so the silhouette never sinks
				mat.emission = col
				mat.emission_energy_multiplier = glow
				mi.set_surface_override_material(i, mat)

## a small soft shadow right under the feet, so they stand on the deck rather than float over it
func _contact_shadow() -> void:
	contact_shadow(self, 0.65)

static func contact_shadow(on: Node3D, dark: float) -> void:
	var sh := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.6)
	qm.orientation = PlaneMesh.FACE_Y
	sh.mesh = qm
	sh.position.y = 0.035
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = load("res://src/render/PixelSprite3D.gd")._blob()
	sm.albedo_color = Color(0, 0, 0, dark)
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sh.material_override = sm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(sh)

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
		return fig.muzzle_position()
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
		# stunned = knocked flat and up again; out of the fight = one of three falls, always the same one for each person
		fig.knock_down("knockdown" if float(m["hp"]) > 0.0 else ["knockdown", "fall_b", "fall_c"][absi(String(m["name"]).hash()) % 3])
		felled = true
	elif was_down and not down:
		fig.get_up()
	was_down = down
	fig.set_ground_speed(0.0 if down else spd)
	_wear(m)
	# the gun is out whenever they have one, unless they are fighting hand to hand
	var fighting := String(m.get("act", "")) in ["fight", "close_in", "held_ground"]
	var gun_up := fighting and bool(m.get("gun_on", false)) and not down
	# hands on a job (mending, a trap, a weld): down on one knee, weapon put away; badly hurt: a limp
	work_t = maxf(0.0, work_t - delta)
	var busy := String(fig.act.get("role", "")) in ["push", "throw", "cheer"]
	if busy and spd > 0.3:
		fig.stop_action()
	var working := not down and not fighting and spd < 0.1 and (work_t > 0.0 or String(m.get("act", "")) == "fix")
	fig.stand_as("kneel" if working else "")
	fig.hurt = not down and float(m["hp"]) < 0.3 * float(m.get("hp_max", 100.0))
	var want := "" if working or busy else "gun" if String(m.get("st", {}).get("gun", "")) != "" and not (fighting and not gun_up) else "hand"
	if fig.using != want:
		fig.use(want)
	fig.aiming = gun_up
	_events(m)
	# guns: a shot every second or so while fighting at range (the view draws the bolt)
	if String(m.get("act", "")) == "fight" and bool(m.get("gun_on", false)) and not down:
		gun_t -= delta
		if gun_t <= 0.0:
			gun_t = 0.8 + float(absi(String(m["name"]).hash()) % 5) * 0.1
			shots += 1
			fig.fire()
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
			"work":
				work_t = float(ev.get("s", 1.5))
			"throw", "push", "cheer":
				if fig.act.is_empty() or String(ev["ev"]) == "throw":
					fig.play(String(ev["ev"]), float(ev.get("from", 0.0)), false, 0.12)
			"block":
				fig.on_strike_event({"kind": "block"}, "target")
			"dodge", "roll":
				fig.on_strike_event({"kind": "dodge"}, "target")
				knock += -face3 * 0.35
