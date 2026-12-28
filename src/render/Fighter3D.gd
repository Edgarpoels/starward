extends Node3D
## A rigged 3D crew member or foe, played from a GLB. Our crew are built for free in Blender on
## the Quaternius CC0 skeleton (the "DEF-" bones of the Universal Animation Library), so the UAL
## clips drive them as they are. Other skeletons work too once RIGS has a row for them (Mixamo
## is there as an optional second entry).
##
##   var f := Fighter3D.new(); f.model_path = "res://assets/models/base/mannequin.glb"
##   add_child(f)                       # loads, measures the clips once, builds its AnimationTree
##   f.set_ground_speed(1.2)            # idle / walk / run blend, feet locked to the floor
##   f.attack(StrikeClock.move("hook")) # retimed so the contact frame lands on the impact tick
##   f.on_strike_event(e, "target")     # hit / block / dodge from StrikeClock's events
##
## Facing: +Z of this node is "ahead", as in StrikeClock (heading 0 = +z); `heading` turns it.
## Time: step(delta) is called from _process unless manual = true (tests, recordings). The pose
## depends only on this node's own clock, so the same inputs give the same frames.

const SC = preload("res://src/sim/StrikeClock.gd")

const WALK_SPEED := 1.4             # m/s, from src/sim/Locomotion.gd (boarding branch)
const RUN_SPEED := 3.5
const SPRINT_SPEED := 6.0           # m/s, ours: where the sprint band is fully in
## Locomotion bands: idle, then walk -> run -> sprint by ground speed. Each band plays the loop
## whose planted-foot speed is closest to the band's speed (measured at load, see `band`).
const BANDS := [["walk", WALK_SPEED], ["run", RUN_SPEED], ["sprint", SPRINT_SPEED]]
## Foot lock: a foot whose ball is this close to the floor (m) is pinned where it touched down;
## it lets go above UNLOCK_H, or if holding it would pull the leg further than MAX_PULL.
const LOCK_H := 0.04
const UNLOCK_H := 0.055
const MAX_PULL := 0.35
## Real steps at every speed (owner, 23 Dec: strollers at 0.8 m/s hovered on stiff legs, half standing
## still and half walking). The walk is fully in from a slow shuffle upwards; what changes with speed is
## how long the steps are and how often they come, as in real walking and in stride warping in games.
const WALK_FULL := 0.35             # m/s: at and above this the legs really walk
const RUN_FROM := 1.95              # people break from a walk into a run at about 2 m/s
const RUN_FULL := 2.9
## Real people put their feet 10 to 13 cm apart, nearly on one line, with the toes a few degrees out. The
## clips are drawn for wide game figures: 26 to 33 cm, like a cowboy (owner, 23 Dec: "close them").
const TRACK := 0.063                # m from the middle line to each ankle, walking and running
const TRACK_STAND := 0.085          # standing at ease
const TRACK_BROAD := {"vaurak": 0.045, "krellid": 0.02}      # m more for the thick-legged species, or their boots cross
const TOE_OUT := 0.1                # rad, about 6 degrees
const CREW_HEIGHT := 1.8            # m, feet to the top of the head

## Each skeleton we know, the first that fits wins.
## bones: our role -> bone name. Godot turns ":" into "_" on import ("mixamorig:Hips" ->
## "mixamorig_Hips"); both spellings and the bare name after the prefix are tried.
## clips: our role -> alternatives, the first one present wins. An alternative is one clip name or
## a list of clips played end to end. Names are matched without case, "_Loop" or "Armature|".
## "Name@a-b" plays only seconds a to b of a clip (the first swing of a combo).
const RIGS := {
	"quaternius": {
		"bones": {"hips": "DEF-hips", "spine": "DEF-spine.002", "head": "DEF-head",
			"hand_l": "DEF-hand.L", "hand_r": "DEF-hand.R", "foot_l": "DEF-foot.L", "foot_r": "DEF-foot.R",
			"toe_l": "DEF-toe.L", "toe_r": "DEF-toe.R", "thigh_l": "DEF-thigh.L", "thigh_r": "DEF-thigh.R",
			"shin_l": "DEF-shin.L", "shin_r": "DEF-shin.R"},
		"clips": {"idle": ["Idle"], "walk": ["M2M_walk", "Walk"], "run": ["M2M_jog", "Jog_Fwd"], "sprint": ["M2M_sprint", "Sprint"],
			"hook": [["Melee_Hook", "Melee_Hook_Rec"]], "blade": ["Sword_Attack"], "jab": ["Punch_Jab"],
			"maul": ["Sword_Heavy_Combo@0-0.95"], "lunge": ["Sword_Dash"],
			"guard": ["Punch_Enter"], "flinch": ["Hit_Chest"], "block": ["Sword_Block"], "dodge": ["Roll"],
			"knockdown": ["Hit_Knockback"], "get_up": ["LayToIdle"],
			"throw": ["M2M_grenade_throw"], "push": ["M2M_push@0.4-1.5"], "cheer": ["M2M_victory_fist_pump"],
			"fall_b": ["M2M_death_b"], "fall_c": ["M2M_death_c"], "limp": ["M2M_walk_injured"],
			"hurt": ["M2M_idle_hurt"], "talk": ["M2M_idle_talking"], "listen": ["M2M_idle_listening"],
			"foldarms": ["M2M_idle_foldarms"], "kneel": ["M2M_fixing_kneeling"]},
	},
	"mixamo": {
		"bones": {"hips": "mixamorig:Hips", "spine": "mixamorig:Spine1", "head": "mixamorig:Head",
			"hand_l": "mixamorig:LeftHand", "hand_r": "mixamorig:RightHand",
			"foot_l": "mixamorig:LeftFoot", "foot_r": "mixamorig:RightFoot",
			"toe_l": "mixamorig:LeftToeBase", "toe_r": "mixamorig:RightToeBase",
			"thigh_l": "mixamorig:LeftUpLeg", "thigh_r": "mixamorig:RightUpLeg",
			"shin_l": "mixamorig:LeftLeg", "shin_r": "mixamorig:RightLeg"},
		"clips": {"idle": ["idle"], "walk": ["walk"], "run": ["run"], "sprint": ["sprint"],
			"maul": ["maul", "heavy"], "lunge": ["lunge", "thrust"],
			"hook": ["hook"], "blade": ["blade", "slash"], "jab": ["jab", "punch"], "guard": ["guard"],
			"flinch": ["hit", "flinch"], "block": ["block"], "dodge": ["dodge", "roll"],
			"knockdown": ["knockdown"], "get_up": ["get_up", "getup"]},
	},
}

## Which clip role a StrikeClock move plays (a missing one falls back to jab, then blade).
## Quaternius: hook = Melee_Hook (the arm reaching furthest of all the UAL swings, 1.4 m),
## blade = Sword_Attack, maul = the first swing of Sword_Heavy_Combo, lunge = Sword_Dash.
const MOVE_CLIP := {"hook": "hook", "blade": "blade", "maul": "maul", "lunge": "lunge", "jab": "jab"}

## Contact time (s into the clip, segments end to end) when "the striking hand furthest ahead" is
## not the blow, e.g. a kick or a two-handed swing. rig -> clip role -> seconds.
const CONTACT_OVERRIDE := {"quaternius": {}, "mixamo": {}}

## The hand that lands the blow, per clip role (hand_r unless said here). rig -> role -> bone role.
const STRIKE_HAND := {"quaternius": {"jab": "hand_l"}, "mixamo": {}}

@export var model_path := "res://assets/models/base/mannequin.glb"
## Where clips the model lacks come from: the UAL pack, on the same skeleton. A crew model built
## in Blender can be exported with no animations at all and still play every clip.
@export var clip_path := "res://assets/models/base/mannequin.glb"
## More moves on the same bones: the walk, the run and everyday things people do (Mesh2Motion, CC0; made by
## tools/anim/make_moves.gd).
@export var moves_path := "res://assets/models/base/moves.res"
@export var tint := Color(0.25, 0.75, 0.8)
@export var toon := true
@export var manual := false
@export var foot_lock := true

var heading := 0.0                  # radians, StrikeClock convention
var clock := 0.0                    # this fighter's own time, s

var rig := ""                       # key into RIGS
var model: Node3D
var pivot: Node3D                   # turns and scales the model so +Z is ahead and it is 1.8 m tall
var skeleton: Skeleton3D
var player: AnimationPlayer
var tree: AnimationTree
var weapon_socket: BoneAttachment3D
var bone := {}                      # role -> bone index
var clips := {}                     # role -> Array of [animation name, from s, to s], end to end
var info := {}                      # measured once: stride speeds, lengths, contact times

var speed := 0.0                    # ground speed now, m/s
var loco_phase := 0.0               # 0..1 through the walk/run cycle (both loops share it)
var band_w := {"walk": 0.0, "run": 0.0, "sprint": 0.0}
var feet := {"l": {"locked": false, "point": Vector3.ZERO, "off": Vector3.ZERO, "last": Vector3.INF},
	"r": {"locked": false, "point": Vector3.ZERO, "off": Vector3.ZERO, "last": Vector3.INF}}
var _dt := 0.0
var _act_w := 0.0
var act := {}                       # the action playing now, {} = none
var _seg_name := ""
var _nodes := {}
var _track_prefix := ""             # path from the player's root to the skeleton, for measuring
var _sk_to_local := Transform3D()

static var _measured := {}          # model_path -> info, shared between instances (read-only)

func _ready() -> void:
	if model == null:
		load_model(model_path)

func load_model(path: String) -> bool:
	model_path = path
	var scene := _instance(path)
	if scene == null:
		push_error("Fighter3D: cannot load " + path)
		return false
	pivot = Node3D.new()
	pivot.name = "Pivot"
	add_child(pivot)
	model = scene
	pivot.add_child(model)
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		push_error("Fighter3D: no skeleton in " + path)
		return false
	skeleton = sks[0]
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty():
		player = AnimationPlayer.new()        # a model exported without clips: borrow them all
		player.name = "AnimationPlayer"
		model.add_child(player)
	else:
		player = aps[0]
	player.stop()
	_track_prefix = str(player.get_node(player.root_node).get_path_to(skeleton))
	if clip_path != "" and clip_path != path:
		_borrow_clips(clip_path)
	if moves_path != "" and ResourceLoader.exists(moves_path):
		_borrow_clips(moves_path)
	if not _find_rig():
		push_error("Fighter3D: unknown skeleton in " + path + " (add a row to RIGS)")
		return false
	_fit()
	var known := path + "|" + moves_path            # the same model with other clips measures differently
	info = _measured.get(known, {})
	if info.is_empty():
		info = _measure()
		_measured[known] = info
	_build_tree()
	weapon_socket = BoneAttachment3D.new()
	weapon_socket.name = "WeaponSocket"
	weapon_socket.bone_name = skeleton.get_bone_name(bone["hand_r"])
	skeleton.add_child(weapon_socket)
	set_tint(tint, toon)
	_apply()
	return true

## An imported GLB (res://, the normal case) or one read at run time (user:// or a file path).
static func _instance(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		return ps.instantiate() as Node3D if ps else null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	return doc.generate_scene(state) as Node3D

static var _clip_cache := {}         # clip_path -> [Array of Animation, track prefix, rest origins]

## Copy in the clips this model lacks from another GLB on the same skeleton, with the track
## paths moved over to this model's skeleton. Bone turns carry over as they are (same rest turns);
## bone moves (the hips' bob and drop) are carried over as moves away from the rest position: this
## skeleton's rest plus the source's offset from its own rest. The Blender-fitted crew and enemy
## skeletons each have their own hip height and root offset, so the source's absolute positions
## would float a figure or shift it sideways; the offsets are exactly what Blender exports into a
## fitted model's own clips (tools/blender/crew3d), so a model built --no-clips plays the same.
func _borrow_clips(src_path: String) -> void:
	if not _clip_cache.has(src_path) and src_path.ends_with(".res"):
		var pack := load(src_path) as AnimationLibrary
		var all := []
		for n in pack.get_animation_list():
			all.append([n, pack.get_animation(n)])
		_clip_cache[src_path] = [all, "S", pack.get_meta("rests")]
	if not _clip_cache.has(src_path):
		var src := _instance(src_path)
		if src == null:
			push_error("Fighter3D: cannot load clips from " + src_path)
			return
		var sp := src.find_children("*", "AnimationPlayer", true, false)
		var ss := src.find_children("*", "Skeleton3D", true, false)
		if sp.is_empty() or ss.is_empty():
			src.free()
			return
		var ap: AnimationPlayer = sp[0]
		var anims := []
		for n in ap.get_animation_list():
			anims.append([n, ap.get_animation(n)])
		var ssk: Skeleton3D = ss[0]
		var rests := {}
		for b in ssk.get_bone_count():
			rests[_norm(ssk.get_bone_name(b))] = ssk.get_bone_rest(b).origin
		_clip_cache[src_path] = [anims, str(ap.get_node(ap.root_node).get_path_to(ssk)), rests]
		src.free()
	var have := player.get_animation_list()
	var lib: AnimationLibrary
	if player.has_animation_library(""):
		lib = player.get_animation_library("")
	else:
		lib = AnimationLibrary.new()
		player.add_animation_library("", lib)
	var prefix: String = _clip_cache[src_path][1]
	var src_rest: Dictionary = _clip_cache[src_path][2]
	var ours := {}                   # bone names as spelt in this model ("DEF-spine.001" may be "DEF-spine_001")
	for b in skeleton.get_bone_count():
		ours[_norm(skeleton.get_bone_name(b))] = skeleton.get_bone_name(b)
	for pair in _clip_cache[src_path][0]:
		if pair[0] in have:
			continue
		var a: Animation = (pair[1] as Animation).duplicate(true)
		for i in range(a.get_track_count() - 1, -1, -1):
			var tp := str(a.track_get_path(i))
			if not tp.begins_with(prefix + ":"):
				continue
			var bn := tp.substr(prefix.length() + 1)
			if ours.has(_norm(bn)):
				a.track_set_path(i, NodePath(_track_prefix + ":" + ours[_norm(bn)]))
				if a.track_get_type(i) == Animation.TYPE_POSITION_3D and src_rest.has(_norm(bn)):
					var own_rest := skeleton.get_bone_rest(skeleton.find_bone(ours[_norm(bn)])).origin
					var sr: Vector3 = src_rest[_norm(bn)]
					for kk in a.track_get_key_count(i):
						var v: Vector3 = a.track_get_key_value(i, kk)
						a.track_set_key_value(i, kk, own_rest + (v - sr))
			else:
				a.remove_track(i)            # a bone this model does not have
		lib.add_animation(pair[0], a)

# --- skeleton and clip tables ---------------------------------------------------------------------

static func _norm(s: String) -> String:
	return s.to_lower().replace(":", "_").replace("|", "_").replace(".", "_")

func _bone_index(want: String) -> int:
	var i := skeleton.find_bone(want)
	if i >= 0:
		return i
	var w := _norm(want)
	var bare := want.get_slice(":", 1).to_lower() if want.contains(":") else w
	for b in skeleton.get_bone_count():
		var n := _norm(skeleton.get_bone_name(b))
		if n == w or n == bare or n.ends_with("_" + bare):
			return b
	return -1

func _find_rig() -> bool:
	for key in RIGS:
		var found := {}
		for role in RIGS[key]["bones"]:
			var i := _bone_index(RIGS[key]["bones"][role])
			if i < 0:
				break
			found[role] = i
		if found.size() == RIGS[key]["bones"].size():
			rig = key
			bone = found
			break
	if rig == "":
		return false
	var names := player.get_animation_list()
	for role in RIGS[rig]["clips"]:
		for alt in RIGS[rig]["clips"][role]:
			var segs: Array = []
			for want in (alt if alt is Array else [alt]):
				var nm: String = want.get_slice("@", 0)
				if moves_path == "" and nm.begins_with("M2M_"):   # figures of one model share their clips, so they may be there
					segs = []
					break
				var n := _clip_name(names, nm)
				if n == "":
					segs = []
					break
				var L := player.get_animation(n).length
				var a := 0.0
				var b := L
				if want.contains("@"):
					var r: String = want.get_slice("@", 1)
					a = clampf(float(r.get_slice("-", 0)), 0.0, L)
					b = clampf(float(r.get_slice("-", 1)), a, L)
				segs.append([n, a, b])
			if not segs.is_empty():
				clips[role] = segs
				break
	return true

static func _clip_name(names: PackedStringArray, want: String) -> String:
	var w := _norm(want).trim_suffix("_loop")
	for n in names:
		var k := _norm(n).trim_suffix("_loop")
		if k == w:
			return n
	for n in names:
		var k := _norm(n).trim_suffix("_loop")
		if k.ends_with("_" + w) and not k.begins_with("m2m_"):      # "Walk" is not "M2M_walk"
			return n
	return ""

## the role actually played for a move or reaction, with fallbacks
func clip_for(role: String) -> String:
	for r in ([role, "blade", "jab"] if role in MOVE_CLIP.values() else [role]):
		if clips.has(r):
			return r
	return ""

# --- the model's size and facing -----------------------------------------------------------------

func _rel(n: Node3D, to: Node3D) -> Transform3D:
	var xf := Transform3D()
	while n != null and n != to:
		xf = n.transform * xf
		n = n.get_parent() as Node3D
	return xf

func _rest_point(b: int) -> Vector3:
	return _rel(skeleton, pivot) * skeleton.get_bone_global_rest(b).origin

func _fit() -> void:
	# ahead = square to the line across the hips (left thigh minus right), on the side the toes point
	var toes := (_rest_point(bone["toe_l"]) - _rest_point(bone["foot_l"])) + (_rest_point(bone["toe_r"]) - _rest_point(bone["foot_r"]))
	var across := _rest_point(bone["thigh_l"]) - _rest_point(bone["thigh_r"])
	across.y = 0.0
	var ahead := across.cross(Vector3.UP)
	if ahead.dot(toes) < 0.0:
		ahead = -ahead
	ahead.y = 0.0
	var turn := atan2(ahead.x, ahead.z) if ahead.length() > 1e-4 else 0.0
	model.rotate_y(-turn)
	var box := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = _rel(mi, pivot) * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var tall := box.size.y
	var crown := _bone_index("Mark.crown")            # horns stand above the crown: they must not make the body smaller
	if crown >= 0:
		tall = (_rel(skeleton, pivot) * skeleton.get_bone_global_rest(crown).origin).y - box.position.y
	var s := CREW_HEIGHT / maxf(tall, 0.01)
	pivot.scale = Vector3.ONE * s
	pivot.position.y = -box.position.y * s
	_sk_to_local = pivot.transform * _rel(skeleton, pivot)

# --- measuring the clips once ---------------------------------------------------------------------

## where a bone is at time t of a clip, in this node's space (metres, +Z ahead), from the tracks
func bone_point(anim_name: String, t: float, b: int) -> Vector3:
	var a := player.get_animation(anim_name)
	var chain: Array = []
	var i := b
	while i >= 0:
		chain.push_front(i)
		i = skeleton.get_bone_parent(i)
	var xf := Transform3D()
	for k in chain:
		var rest := skeleton.get_bone_rest(k)
		var pos := rest.origin
		var rot := rest.basis.get_rotation_quaternion()
		var sc := rest.basis.get_scale()
		var path := NodePath(_track_prefix + ":" + skeleton.get_bone_name(k))
		var ti := a.find_track(path, Animation.TYPE_POSITION_3D)
		if ti >= 0:
			pos = a.position_track_interpolate(ti, t)
		ti = a.find_track(path, Animation.TYPE_ROTATION_3D)
		if ti >= 0:
			rot = a.rotation_track_interpolate(ti, t)
		ti = a.find_track(path, Animation.TYPE_SCALE_3D)
		if ti >= 0:
			sc = a.scale_track_interpolate(ti, t)
		xf = xf * Transform3D(Basis(rot).scaled(sc), pos)
	return _sk_to_local * xf.origin

func seq_length(segs: Array) -> float:
	var L := 0.0
	for sg in segs:
		L += float(sg[2]) - float(sg[1])
	return L

## [clip name, time in that clip] for time t along segments played end to end
func seq_at(segs: Array, t: float) -> Array:
	for sg in segs:
		var L: float = float(sg[2]) - float(sg[1])
		if t <= L or sg == segs[-1]:
			return [sg[0], float(sg[1]) + clampf(t, 0.0, L)]
		t -= L
	return [segs[-1][0], float(segs[-1][1])]

func seq_point(segs: Array, t: float, b: int) -> Vector3:
	var at := seq_at(segs, t)
	return bone_point(at[0], at[1], b)

## Ground speed an in-place loop is drawn for: the speed the planted foot (the ball of the
## foot, the toe bone's root) travels backwards while it is down, fitted over the whole contact.
func _stride_speed(anim_name: String) -> float:
	var a := player.get_animation(anim_name)
	var n := 120
	var dt := a.length / n
	var v: Array = []
	for foot in ["toe_l", "toe_r"]:
		var pts: Array = []
		var low := INF
		for i in n:
			var p := bone_point(anim_name, i * dt, bone[foot])
			pts.append(p)
			low = minf(low, p.y)
		# the longest run of samples with the foot down, the loop read twice to catch a wrap
		var best := [0, -1]
		var start := -1
		for i in 2 * n:
			var down: bool = pts[i % n].y < low + 0.01
			if down and start < 0:
				start = i
			if (not down or i == 2 * n - 1) and start >= 0:
				var end := i - 1 if not down else i
				if end - start > best[1] - best[0] and end - start < n:
					best = [start, end]
				start = -1
		if best[1] > best[0]:
			# least-squares slope of z over the contact: the speed the foot is closest to all along
			var k := float(best[1] - best[0] + 1)
			var st := 0.0
			var sz := 0.0
			var stt := 0.0
			var stz := 0.0
			for i in range(best[0], best[1] + 1):
				var t := i * dt
				var z: float = pts[i % n].z
				st += t
				sz += z
				stt += t * t
				stz += t * z
			v.append(-(k * stz - st * sz) / maxf(k * stt - st * st, 1e-9))
	if v.is_empty():
		return 0.0
	return maxf(0.0, (v[0] + v[-1]) * 0.5)

## The contact frame: the striking hand furthest ahead, unless the table says otherwise.
func _contact(role: String) -> float:
	var over: Dictionary = CONTACT_OVERRIDE.get(rig, {})
	if over.has(role):
		return float(over[role])
	var segs: Array = clips[role]
	var hand: String = STRIKE_HAND.get(rig, {}).get(role, "hand_r")
	var L := seq_length(segs)
	var best := -INF
	var at := 0.0
	var n := int(ceil(L * 120.0))
	for i in n + 1:
		var t := L * i / n
		var z := seq_point(segs, t, bone[hand]).z
		if z > best + 1e-5:
			best = z
			at = t
	return at

## The guard's held moment: the higher hand at its highest.
func _guard_hold(role: String) -> float:
	var segs: Array = clips[role]
	var L := seq_length(segs)
	var best := -INF
	var at := 0.0
	for i in 61:
		var t := L * i / 60.0
		var y := maxf(seq_point(segs, t, bone["hand_r"]).y, seq_point(segs, t, bone["hand_l"]).y)
		if y > best + 1e-4:
			best = y
			at = t
	return at

func _measure() -> Dictionary:
	var m := {"stride": {}, "contact": {}, "length": {}, "band": {}}
	for role in clips:
		m["length"][role] = seq_length(clips[role])
	# every loop's planted-foot speed, then the closest loop for each band
	var loops: Array = []
	for role in ["walk", "run", "sprint"]:
		if clips.has(role):
			var n: String = clips[role][0][0]
			var s := _stride_speed(n)
			m["stride"][n] = s if s > 0.05 else WALK_SPEED
			loops.append(n)
	if clips.has("limp"):
		m["stride"][clips["limp"][0][0]] = maxf(0.3, _stride_speed(clips["limp"][0][0]))
	for bd in BANDS:
		var best := ""
		for n in loops:
			if best == "" or absf(m["stride"][n] - bd[1]) < absf(m["stride"][best] - bd[1]):
				best = n
		if bd[0] in ["walk", "run"] and clips.has(bd[0]):
			best = clips[bd[0]][0][0]                     # walking always walks and running always runs (the captain ran on a sped-up walk)
		if best != "":
			m["band"][bd[0]] = best
			m["length"]["band_" + bd[0]] = player.get_animation(best).length
	# when in each loop the left foot is highest above the right, and furthest ahead of it: the hips, shoulders
	# and arms keep time with these, as smooth waves
	m["beat"] = {}
	for bd in ["walk", "run"]:
		if not m["band"].has(bd):
			continue
		var n: String = m["band"][bd]
		var L: float = m["length"]["band_" + bd]
		var up := Vector2.ZERO
		var fwd := Vector2.ZERO
		for i in 48:
			var d := bone_point(n, L * i / 48.0, bone["foot_l"]) - bone_point(n, L * i / 48.0, bone["foot_r"])
			up += Vector2.from_angle(TAU * i / 48.0) * d.y
			fwd += Vector2.from_angle(TAU * i / 48.0) * d.z
		m["beat"][bd] = [up.angle(), fwd.angle()]
	for role in ["hook", "blade", "jab", "maul", "lunge"]:
		if clips.has(role):
			m["contact"][role] = _contact(role)
	if clips.has("block"):
		m["guard_hold"] = _guard_hold("block")
	return m

# --- the AnimationTree: idle/walk/run by speed, and one action slot over it ----------------------

func _build_tree() -> void:
	var bt := AnimationNodeBlendTree.new()
	var idle: String = clips["idle"][0][0] if clips.has("idle") else player.get_animation_list()[0]
	var parts := [["idle", idle], ["pose", idle], ["act", idle]]
	for bd in BANDS:
		parts.append([bd[0], info["band"].get(bd[0], idle)])
	for k in parts:
		var an := AnimationNodeAnimation.new()
		an.animation = k[1]
		_nodes[k[0]] = an
		bt.add_node(k[0], an)
		bt.add_node(k[0] + "_t", AnimationNodeTimeSeek.new())
		bt.connect_node(k[0] + "_t", 0, k[0])
	# idle -> walk -> run -> sprint, each a Blend2 over the one before
	bt.add_node("to_pose", AnimationNodeBlend2.new())
	bt.connect_node("to_pose", 0, "idle_t")
	bt.connect_node("to_pose", 1, "pose_t")
	var prev := "to_pose"
	for bd in BANDS:
		bt.add_node("to_" + bd[0], AnimationNodeBlend2.new())
		bt.connect_node("to_" + bd[0], 0, prev)
		bt.connect_node("to_" + bd[0], 1, bd[0] + "_t")
		prev = "to_" + bd[0]
	bt.add_node("mix", AnimationNodeBlend2.new())
	bt.connect_node("mix", 0, prev)
	bt.connect_node("mix", 1, "act_t")
	bt.connect_node("output", 0, "mix")
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	model.add_child(tree)
	tree.root_node = tree.get_path_to(player.get_node(player.root_node))
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = bt
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true

# --- driving it ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not manual:
		step(delta)

func set_ground_speed(v: float) -> void:
	speed = maxf(0.0, v)

## the loop a band plays, and its playback rate now: ground speed / the speed it was drawn for
func band_clip(band: String) -> String:
	if band == "walk" and _limping:
		return clips["limp"][0][0]
	return info["band"].get(band, "")

func band_rate(band: String) -> float:
	return speed / float(info["stride"].get(band_clip(band), WALK_SPEED)) / stride_scale()

## how long the steps are against the ones the clip was drawn with: walking faster is shared between
## longer steps and quicker ones; a slow run takes shorter steps, never slow-motion bounds
func stride_scale() -> float:
	if speed < 0.01:
		return 1.0
	var nat := float(info["stride"].get(band_clip("walk"), WALK_SPEED))
	nat = lerpf(nat, float(info["stride"].get(band_clip("run"), RUN_SPEED)), band_w["run"])
	nat = lerpf(nat, float(info["stride"].get(band_clip("sprint"), SPRINT_SPEED)), band_w["sprint"])
	# the walk clip strides out (0.71 m at a slow 1.07 m/s): a little shorter and quicker is how people walk
	if _fluid():                                            # drawn as people really walk and run: mostly just quicker or slower
		return clampf(pow(speed / nat, lerpf(0.2, 0.6, band_w["run"])), 0.6, 1.2)
	return clampf(pow(speed / nat, lerpf(0.35, 0.85, band_w["run"])) * lerpf(0.92, 1.0, band_w["run"]), 0.55, 1.2)

## the Mesh2Motion walk and run already swing the hips, shoulders and arms (owner, 24 Dec: "their walk is
## better … their running as well"); what we add to the older, stiffer clips would only flatten them
func _fluid() -> bool:
	return band_clip("walk").begins_with("M2M_")

func walk_playback_rate() -> float:
	return speed / (gait_stride() / float(info["length"].get("band_walk", 1.0))) if gait_on() else band_rate("walk")

func run_playback_rate() -> float:
	return band_rate("run")

## badly hurt: they limp, and hold their side when they stand. It takes hold while standing or being hit, not mid-step
var hurt := false
var _limping := false
func _limp() -> void:
	if hurt == _limping or not clips.has("limp") or not (speed < 0.05 or _act_w > 0.8):
		return
	_limping = hurt
	(_nodes["walk"] as AnimationNodeAnimation).animation = band_clip("walk")

## what someone does while they stand: "talk", "listen", "foldarms", "kneel" (working on something), "hurt";
## "" = just stand. It loops until changed and fades in and out; walking off always takes over.
var _pose := ""
var _pose_want := ""
var _pose_w := 0.0
const POSE_FEET_IN := ["talk", "listen", "foldarms", "hurt"]     # drawn with legs wide apart: feet brought in as when at ease
func stand_as(role: String) -> void:
	_pose_want = role if clips.has(role) else ""

func _step_pose(delta: float) -> void:
	var want := _pose_want if _pose_want != "" else ("hurt" if hurt and clips.has("hurt") and _hold_kind == "" else "")
	if want != _pose and _pose_w <= 0.0:
		_pose = want
		if _pose != "":
			(_nodes["pose"] as AnimationNodeAnimation).animation = clips[_pose][0][0]
	_pose_w = move_toward(_pose_w, 1.0 if _pose != "" and _pose == want else 0.0, delta / 0.3)

func _band_len(band: String) -> float:
	return float(info["length"].get("limp" if band == "walk" and _limping else "band_" + band, 1.0))

func _band_cycle(band: String) -> float:
	var n := band_clip(band)
	return float(info["stride"].get(n, WALK_SPEED)) * _band_len(band)

func step(delta: float) -> void:
	if tree == null:
		return
	clock += delta
	_dt = delta
	_limp()
	_step_pose(delta)
	# idle -> walk by 0.35 m/s, walk -> run over 1.95..2.9, run -> sprint over 3.5..6
	band_w["walk"] = smoothstep(0.0, WALK_FULL, speed)
	band_w["run"] = smoothstep(RUN_FROM, RUN_FULL, speed)
	band_w["sprint"] = clampf((speed - RUN_SPEED) / (SPRINT_SPEED - RUN_SPEED), 0.0, 1.0)
	# One phase for all loops, moved on by the distance covered over the blended cycle length:
	# on its own each loop then plays at speed / its stride speed and the planted foot stays put.
	var cycle := _band_cycle("walk")
	cycle = lerpf(cycle, _band_cycle("run"), band_w["run"])
	cycle = lerpf(cycle, _band_cycle("sprint"), band_w["sprint"])
	cycle *= stride_scale()
	if gait_on():
		cycle = lerpf(gait_stride(), cycle, band_w["run"])
	if speed > 0.0:
		loco_phase = fposmod(loco_phase + speed * delta / maxf(cycle, 0.01), 1.0)
	_apply()

func _apply() -> void:
	rotation.y = heading
	tree.set("parameters/idle_t/seek_request", fposmod(clock, float(info["length"].get("idle", 1.0))))
	if _pose != "":
		tree.set("parameters/pose_t/seek_request", fposmod(clock, float(info["length"].get(_pose, 1.0))))
	tree.set("parameters/to_pose/blend_amount", smoothstep(0.0, 1.0, _pose_w))
	for bd in BANDS:
		tree.set("parameters/%s_t/seek_request" % bd[0], loco_phase * _band_len(bd[0]))
		tree.set("parameters/to_%s/blend_amount" % bd[0], band_w[bd[0]])
	var w := 0.0
	if not act.is_empty():
		var s := clock - float(act["start"])
		var at := seq_at(act["segs"], action_clip_time(s))
		if at[0] != _seg_name:
			_seg_name = at[0]
			(_nodes["act"] as AnimationNodeAnimation).animation = at[0]
		tree.set("parameters/act_t/seek_request", at[1])
		var fin: float = act["end"]
		var hold: bool = act.get("hold_end", false)
		w = clampf(s / float(act["fade_in"]), 0.0, 1.0) if act["fade_in"] > 0.0 else 1.0
		if not hold:
			w = minf(w, clampf((fin - s) / float(act.get("fade_out", 0.15)), 0.0, 1.0))
			if s >= fin:
				act = {}
				_seg_name = ""
				w = 0.0
	_act_w = w
	tree.set("parameters/mix/blend_amount", w)
	tree.advance(0.0)
	_untwist()
	_build()
	_life()
	_stride()
	_hold_weapon()
	_fingers()
	for b in _touched:
		_touched[b][1] = skeleton.get_bone_pose_rotation(b)
	_lock_feet()
	_swing()
	if weapon_socket:
		weapon_socket.on_skeleton_update()           # follow the hand now, not at the end of the frame

# --- the living layer: what the plain clips lack (owner, 22 Dec: the walk is stiff) -----------------

## Real walking twists: the hips swing round with the leading leg and dip to the free side, the
## shoulders turn against them, the arms swing from the shoulder and the head stays level. The clips
## barely do this, so it is added on top, driven by where the feet are in the clip (so it always keeps
## step). People also lean into a start, back into a stop, into a turn, and breathe standing still.
@export var living := true
var _lean := 0.0                    # forward lean from speeding up (rad)
var _bank := 0.0                    # sideways lean from turning
var _last_speed := 0.0
var _last_heading := INF
var _extra := {}                    # bone name -> index, looked up once (-1 = this skeleton lacks it)

func _x(role: String) -> int:
	if not _extra.has(role):
		_extra[role] = _bone_index("DEF-" + role) if rig == "quaternius" else -1
	return _extra[role]

## turn bone b by `ang` about an axis given in this node's space (+z ahead, +y up, +x to its left)
func _twist(b: int, axis: Vector3, ang: float) -> void:
	if b < 0 or absf(ang) < 1e-4:
		return
	if not _touched.has(b):
		_touched[b] = [skeleton.get_bone_pose_rotation(b), Quaternion.IDENTITY]
	var ax := (_sk_to_local.basis.inverse() * axis).normalized()
	var par := skeleton.get_bone_parent(b)
	var pq := skeleton.get_bone_global_pose(par).basis.get_rotation_quaternion() if par >= 0 else Quaternion.IDENTITY
	skeleton.set_bone_pose_rotation(b, (pq.inverse() * Quaternion(ax, ang) * pq) * skeleton.get_bone_pose_rotation(b))

## Bones the current clips have no track for keep last frame's pose: put back what was there before
## our twists, or they would add up frame after frame.
var _touched := {}                  # bone -> [pose before our twists, pose we left]
func _untwist() -> void:
	for b in _touched:
		if skeleton.get_bone_pose_rotation(b).is_equal_approx(_touched[b][1]):
			skeleton.set_bone_pose_rotation(b, _touched[b][0])
	_touched.clear()

## bone b's pose this frame before we touched it (and remember it, see _untwist)
func _base(b: int) -> Quaternion:
	if not _touched.has(b):
		_touched[b] = [skeleton.get_bone_pose_rotation(b), Quaternion.IDENTITY]
	return _touched[b][0]

## The figures' build (owner, 23 Dec: "the shoulders a bit higher, the arms a tiny bit shorter"): the
## collarbones lift a few degrees and the arm bones and hands are a little shorter than modelled.
const SHOULDER_UP := 0.09           # rad, about 5 degrees = 1.5 cm at the shoulder joint
const ARM_LEN := 0.95
const HAND_LEN := 0.95
func _build() -> void:
	if not living or rig != "quaternius":
		return
	for sd in ["L", "R"]:
		var lift := SHOULDER_UP if sd == "L" else -SHOULDER_UP
		_twist(_x("shoulder." + sd), Vector3.BACK, lift)
		_twist(_x("upper_arm." + sd), Vector3.BACK, -lift)     # the arm still hangs straight down
		for b in [_x("forearm." + sd), bone["hand_" + sd.to_lower()]]:
			if b >= 0:
				skeleton.set_bone_pose_position(b, skeleton.get_bone_rest(b).origin * ARM_LEN)
		skeleton.set_bone_pose_scale(bone["hand_" + sd.to_lower()], Vector3.ONE * HAND_LEN)

var _easy := 0.0
var _hips_was := Vector3.ZERO
var _hips_set := Vector3.INF
var _stand: Array = []
func _stand_bones() -> Array:
	if _stand.is_empty():
		_stand = [bone["hips"], bone["thigh_l"], bone["thigh_r"], bone["shin_l"], bone["shin_r"], bone["foot_l"], bone["foot_r"], bone["toe_l"], bone["toe_r"]]
		for n in ["spine.001", "spine.002"]:
			if _x(n) >= 0:
				_stand.append(_x(n))
	return _stand

func _local_point(b: int) -> Vector3:
	return _sk_to_local * skeleton.get_bone_global_pose(b).origin

func _life() -> void:
	if not living or rig != "quaternius":
		return
	var k := 1.0 - _act_w
	if _dt > 0.0:
		var acc := clampf((speed - _last_speed) / _dt, -8.0, 8.0)
		_lean = lerpf(_lean, acc * 0.03, 1.0 - exp(-_dt * 7.0))
		var turn := 0.0 if _last_heading == INF else wrapf(heading - _last_heading, -PI, PI) / _dt
		_bank = lerpf(_bank, clampf(turn, -4.0, 4.0) * 0.035 * clampf(speed / 1.4, 0.0, 2.0), 1.0 - exp(-_dt * 6.0))
	_last_speed = speed
	_last_heading = heading
	if k < 0.01:
		return
	var go: float = band_w["walk"]
	_easy = (1.0 - go) * k * (1.0 - _pose_w) if _hold_kind == "" else 0.0       # standing at ease (no weapon out)
	if _easy > 0.01:
		# the clip's idle is a fighter's stance, side on and crouched. At ease people stand up
		# straight and square: the legs and hips go back to how the figure was built, standing
		for b in _stand_bones():
			skeleton.set_bone_pose_rotation(b, _base(b).slerp(skeleton.get_bone_rest(b).basis.get_rotation_quaternion(), _easy * 0.92))
		var hb: int = bone["hips"]
		var hp := skeleton.get_bone_pose_position(hb)
		if hp.is_equal_approx(_hips_set):
			hp = _hips_was
		_hips_was = hp
		_hips_set = hp.lerp(skeleton.get_bone_rest(hb).origin, _easy * 0.92)
		skeleton.set_bone_pose_position(hb, _hips_set)
	var fast := clampf((speed - WALK_SPEED) / (RUN_SPEED - WALK_SPEED), 0.0, 1.0)
	# where in the step: +1 = left foot right ahead, −1 = right foot ahead
	var s := _beat(1) * go * k
	# hips: they turn a little with the leading leg. The side-to-side shift is in _stride; the dip is the clip's own
	var add := 0.0 if _fluid() else 1.0
	_twist(bone["hips"], Vector3.UP, -s * (0.13 if gait_on() else 0.085) * (1.0 - fast) * add)
	if gait_on():      # and drop about 3° on the side whose foot is in the air
		var lp := loco_phase - float(info.get("beat", {}).get("walk", [0.0, 0.0])[1]) / TAU + GAIT_LEAD
		_twist(bone["hips"], Vector3.BACK, 0.05 * cos(TAU * (lp - 0.2)) * go * k * (1.0 - float(band_w["run"])))
	# spine: undoes the hips and turns the shoulders the other way; stands taller than the clip's stoop
	var up := ((0.15 * go * (1.0 - fast * 0.6) - 0.05 * fast) * add + 0.05 * go * (1.0 - fast) * (1.0 - add) - _lean) * k
	_twist(_x("spine.001"), Vector3.UP, s * (TURN_BACK + (0.045 if gait_on() else 0.0)) * (1.0 - fast) * add)
	# the clip tips the whole body from side to side; people keep their heads steady over their hips
	var top := _local_point(bone["head"]) - _local_point(bone["hips"])
	_twist(_x("spine.001"), Vector3.BACK, (atan2(top.x, top.y) * 0.75 * go + _bank) * k)
	_twist(_x("spine.002"), Vector3.RIGHT, -up * 0.6)
	_twist(_x("spine.003"), Vector3.RIGHT, -up * 0.4 - 0.012 * sin(clock * 1.9) * (1.0 - go) * k)
	# the head looks where they are going: the turn and most of the lean are taken out again
	# (and up from the floor: the walk clip hangs its chin on its chest)
	_twist(bone["head"], Vector3.RIGHT, up * 0.8 - (0.24 * go * (1.0 - fast) * k if _hold_kind == "" else 0.0))
	# standing: the eyes wander, slowly, each figure in its own time
	var own := float(get_instance_id() % 97)
	_twist(bone["head"], Vector3.UP, (0.22 * sin(clock * 0.43 + own) * sin(clock * 0.19 + own * 0.7)) * (1.0 - go) * k)
	# arms swing against the legs from the shoulder, the elbows give a little at the front of the swing
	var sw := s * lerpf(-0.14, 0.2, clampf((speed - 0.9) / 2.2, 0.0, 1.0))      # a stroll barely moves the arms; hurrying swings them
	if _hold_kind == "" and add > 0.0:
		# loose arms: the clip holds them out and bent like a boxer's. They hang closer to the body, a little
		# further back, and the elbow opens as the arm swings behind and closes as it comes forward
		var loose := k * (1.0 - fast)
		_twist(_x("upper_arm.L"), Vector3.RIGHT, sw + 0.11 * loose * go)
		_twist(_x("upper_arm.R"), Vector3.RIGHT, -sw + 0.11 * loose * go)
		var tuck := ARM_IN * loose + 0.32 * fast * k         # running: elbows in at the sides, not flapping
		_twist(_x("upper_arm.L"), Vector3.BACK, -tuck)
		_twist(_x("upper_arm.R"), Vector3.BACK, tuck)
		_open_elbow("L", "l", loose * clampf(0.5 + 0.2 * s, 0.0, 0.8))
		_open_elbow("R", "r", loose * clampf(0.5 - 0.2 * s, 0.0, 0.8))
		_twist(_x("forearm.L"), Vector3.RIGHT, -maxf(0.0, -s) * 0.22 * fast)
		_twist(_x("forearm.R"), Vector3.RIGHT, -maxf(0.0, s) * 0.22 * fast)

const ARM_IN := 0.12
const TURN_BACK := 0.03             # rad: the shoulders end up about 6° each way against the hips
## the hips shift over the foot that carries the weight: 4 cm from side to side in real walking (Michaud,
## Gard and Childress: 40.8 mm). The clip moved them 7 cm, which on close feet swung like a catwalk.
const HIP_SHIFT := 0.014              # a little under life: seen from above it reads bigger

## a smooth wave through the step: 0 = +1 when the left foot is highest, 1 = +1 when it is furthest ahead
func _beat(which: int) -> float:
	var bt: Dictionary = info.get("beat", {})
	var out := 0.0
	var w: float = band_w["run"]
	for bd in [["walk", 1.0 - w], ["run", w]]:
		if bt.has(bd[0]):
			out += cos(TAU * loco_phase - float(bt[bd[0]][which])) * float(bd[1])
	return out

## straighten an elbow by part of its bend
func _open_elbow(up_side: String, side: String, part: float) -> void:
	var a := _x("upper_arm." + up_side)
	var b := _x("forearm." + up_side)
	if a < 0 or b < 0 or part < 0.01:
		return
	var e := _local_point(b)
	var upper := e - _local_point(a)
	var fore := _local_point(bone["hand_" + side]) - e
	var ax := fore.cross(upper)
	if ax.length() > 1e-5:
		_twist(b, ax.normalized(), fore.angle_to(upper) * part)

# --- weapons in the hands and armour on the body (GearModel builds the pieces) ----------------------

const GearModel = preload("res://src/render/GearModel.gd")
var _hold_kind := ""                # how the weapon in use is carried ("" = nothing in hand)
var using := "hand"                 # which weapon is out: "gun" or "hand"
var aiming := false                 # gun up at the shoulder (else carried low)
var gear := {}
var weapon_scale := 1.0             # drawn bigger in the fights, where people are small on the screen
var _gun: MeshInstance3D            # placed by us each frame; both hands are brought to it
var _gun_hold := {}
var _gun_rel := Transform3D()       # the gun seen from the right hand, kept through falls and rolls
var _aim_w := 0.0
var _kick := 0.0
var _hand_ms: Array = []            # hand weapon pieces, hung on the hand bones
var _hand_kind := ""
var _weapon_meshes: Array = []
var _worn: Array = []               # bone attachments of the armour
var _stowed: MeshInstance3D         # the weapon not in use, on the back
static var _bodies := {}            # model path -> measurements

## put on this gear ({gun, hand, head, armour, legs}: item ids); call again after a change
func wear(g: Dictionary) -> void:
	if skeleton == null or rig != "quaternius":
		return
	gear = g.duplicate()
	for n in _worn + _hand_ms:
		(n as Node).get_parent().remove_child(n)
		(n as Node).queue_free()
	_worn.clear()
	_hand_ms.clear()
	if _gun:
		_gun.queue_free()
		_gun = null
	if _stowed:
		_stowed.queue_free()
		_stowed = null
	var body := measure_body()
	for slot in ["head", "armour", "legs"]:
		var id := String(g.get(slot, ""))
		if slot == "head" and id == "" and bool(g.get("helmet", false)):
			id = "head_t2"
		if id == "":
			continue
		var pieces: Dictionary = GearModel.armour(slot, id, body)
		for part in pieces:
			_worn.append(_hang({"head": bone["head"], "chest": _x("spine.003"), "upper_arm_l": _x("upper_arm.L"), "upper_arm_r": _x("upper_arm.R"),
				"shin_l": bone["shin_l"], "shin_r": bone["shin_r"], "thigh_l": bone["thigh_l"], "thigh_r": bone["thigh_r"]}[part], pieces[part], Transform3D()))
	var hand := String(g.get("hand", ""))
	_hand_kind = String(GearModel.hold(hand).get("kind", ""))
	var hm: ArrayMesh = GearModel.weapon(hand)
	_weapon_meshes = [hm, GearModel.weapon(String(g.get("gun", "")))]
	if hm:
		match _hand_kind:
			"fist":
				for sd in ["l", "r"]:
					_hand_ms.append(_hang(bone["hand_" + sd], hm, _palm(sd, 0.075, true)))
			"shield":
				_hand_ms.append(_hang(bone["hand_l"], hm, _palm("l", 0.02, false, Vector3(0, 0, 0.1))))
			_:
				_hand_ms.append(_hang(bone["hand_r"], hm, _palm("r", 0.075, false)))
	var gun := String(g.get("gun", ""))
	_gun_hold = GearModel.hold(gun)
	var gm: ArrayMesh = GearModel.weapon(gun)
	if gm:
		if String(_gun_hold["kind"]) == "thrown":
			_gun = _hang(bone["hand_r"], gm, _palm("r", 0.075, false)).get_child(0)
		else:
			_gun = MeshInstance3D.new()
			_gun.mesh = gm
			add_child(_gun)
		if String(_gun_hold["kind"]) == "long":
			_stowed = _hang(_x("spine.003"), gm, _on_back(body)).get_child(0)
	use(using)

## which weapon is in the hands: "gun" or "hand" (someone with only one keeps that one out), "" = none
func use(which: String) -> void:
	using = which
	var gun_out := which == "gun" and _gun != null
	if _gun:
		_gun.visible = gun_out
	if _stowed:
		_stowed.visible = _gun != null and not gun_out
	for n in _hand_ms:
		n.visible = which == "hand" or (which == "gun" and (not gun_out or _hand_kind == "fist"))
	_hold_kind = ""
	if gun_out:
		_hold_kind = String(_gun_hold["kind"])
	elif which != "" and not _hand_ms.is_empty():
		_hold_kind = _hand_kind

## one shot: the gun kicks back; someone with throwing weapons swings their arm
func fire() -> void:
	_kick = 1.0
	if _hold_kind == "thrown" and act.is_empty():
		play("hook", maxf(0.0, float(info["contact"].get("hook", 0.4)) - 0.18), false, 0.05)

## where shots leave from, in the world
func muzzle_position() -> Vector3:
	if _gun and _gun.visible:
		return _gun.global_transform * Vector3(0, 0.04, float(_gun_hold.get("muzzle", 0.3)))
	return hand_world_position()

## a piece modelled in this node's space at rest, carried by a bone
func _hang(b: int, mesh: ArrayMesh, at: Transform3D) -> BoneAttachment3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = skeleton.get_bone_name(b)
	skeleton.add_child(ba)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = (_sk_to_local * skeleton.get_bone_global_rest(b)).affine_inverse() * at
	if mesh in _weapon_meshes:
		mi.transform = mi.transform * Transform3D(Basis.from_scale(Vector3.ONE * weapon_scale), Vector3.ZERO)
	ba.add_child(mi)
	return ba

func _rest_local(b: int) -> Vector3:
	return _sk_to_local * skeleton.get_bone_global_rest(b).origin

## which way the arm points at rest (elbow to wrist)
func _arm_dir(sd: String) -> Vector3:
	return (_rest_local(bone["hand_" + sd]) - _rest_local(_x("forearm." + sd.to_upper()))).normalized()

## the middle of the palm at rest: a grip lies across it, thumb side ahead (+Z); `along` turns the piece to
## point down the arm instead (power gloves)
func _palm(sd: String, out: float, along: bool, off := Vector3.ZERO) -> Transform3D:
	var d := _arm_dir(sd)
	var at := _rest_local(bone["hand_" + sd]) + d * out + off
	if along:
		return Transform3D(Basis.looking_at(-d, Vector3.UP if absf(d.y) < 0.9 else Vector3.BACK), at)
	if off != Vector3.ZERO:                                     # a shield: its height runs up the forearm
		var up := -d
		var z := Vector3(0, 0, 1)
		return Transform3D(Basis(up.cross(z).normalized(), up, z), at)
	return Transform3D(Basis(), at)

func _on_back(body: Dictionary) -> Transform3D:
	var ch: AABB = body.get("chest", AABB(Vector3(-0.2, 1.0, -0.12), Vector3(0.4, 0.45, 0.24)))
	var at := Vector3(0.08, ch.position.y + ch.size.y * 0.62, ch.position.z - 0.07)
	return Transform3D(Basis(Vector3(0, 0, 1), 0.6) * Basis(Vector3.RIGHT, PI * 0.5), at) * Transform3D(Basis(), Vector3(0, 0, -0.2))

## the body's boxes at rest, from the skin's own vertices sorted by the bone that moves them most:
## armour is cut to fit each people, big or small
func measure_body() -> Dictionary:
	if _bodies.has(model_path):
		return _bodies[model_path]
	var part := {}
	var names := {"head": ["head"], "chest": ["spine_001", "spine_002", "spine_003"], "shin_l": ["shin_l"], "shin_r": ["shin_r"], "thigh_l": ["thigh_l"], "thigh_r": ["thigh_r"]}
	for key in names:
		for nm in names[key]:
			part["def-" + String(nm)] = key
	var pts := {}
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		var xf := _rel(mi, pivot)
		xf = pivot.transform * xf
		var bind := []
		for i in mi.skin.get_bind_count():
			var bn := mi.skin.get_bind_name(i)
			if bn == "":
				bn = skeleton.get_bone_name(mi.skin.get_bind_bone(i))
			bind.append(part.get(_norm(bn), ""))
		for sf in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(sf)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if a[Mesh.ARRAY_BONES] == null or vs.is_empty():
				continue
			var bs: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := bs.size() / vs.size()
			for i in vs.size():
				var top := 0
				for j in range(1, per):
					if ws[i * per + j] > ws[i * per + top]:
						top = j
				var bi := bs[i * per + top]
				if bi < bind.size() and bind[bi] != "":
					if not pts.has(bind[bi]):
						pts[bind[bi]] = []
					pts[bind[bi]].append(xf * vs[i])
	var out := {"key": model_path}
	for key in names:
		if not pts.has(key) or (pts[key] as Array).size() < 8:
			_bodies[model_path] = {}
			return {}
		# leave out the outermost few points each way: a stray horn, tail or leaf must not blow up a helmet
		var lo := Vector3.ZERO
		var hi := Vector3.ZERO
		for ax in 3:
			var xs: Array = (pts[key] as Array).map(func(q): return q[ax])
			xs.sort()
			var cut := 0.012 if key == "head" else 0.03
			lo[ax] = xs[int(xs.size() * cut)]
			hi[ax] = xs[int(xs.size() * (1.0 - cut))]
		out[key] = AABB(lo, hi - lo)
	out["shoulder_l"] = _rest_local(_x("upper_arm.L"))
	out["shoulder_r"] = _rest_local(_x("upper_arm.R"))
	_bodies[model_path] = out
	return out

## Guns are carried in both hands. The gun is placed in front of the chest (low when walking about, up
## at the shoulder when aiming) and the arms are bent to reach its grip and fore-end.
func _hold_weapon() -> void:
	_kick = maxf(0.0, _kick - _dt * 6.0)
	_aim_w = move_toward(_aim_w, 1.0 if aiming else 0.0, _dt * 6.0)
	if not (_hold_kind in ["long", "pistol"]) or _gun == null:
		return
	var hr: int = bone["hand_r"]
	if _act_w > 0.35:                                # falling, rolling, flinching: it stays in the right hand
		_gun.transform = _sk_to_local * skeleton.get_bone_global_pose(hr) * _gun_rel
		return
	var a := smoothstep(0.0, 1.0, _aim_w)
	var long := _hold_kind == "long"
	var chest := _local_point(_x("spine.003")) - _rest_local(_x("spine.003"))
	var sh := _local_point(_x("upper_arm.R"))
	var low := Vector3(sh.x + 0.07, sh.y - 0.3, sh.z + (0.24 if long else 0.32))
	var high := Vector3(sh.x + (0.03 if long else 0.1), sh.y + 0.03, sh.z + (0.24 if long else 0.46))
	var at := low.lerp(high, a) - Vector3(0, 0, 0.05 * _kick)
	var pitch := lerpf(0.5, -0.02, a) - 0.12 * _kick
	var yaw := lerpf(0.55, 0.0, a) if long else lerpf(0.25, 0.0, a)
	var gb := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var ws := weapon_scale
	var gx := Transform3D(gb.scaled(Vector3.ONE * ws), at)
	var F := gb.z
	var U := gb.y
	var left := gb.x
	var w := 1.0 - _act_w / 0.35
	# right hand on the grip: fingers ahead and down, palm to the left
	_reach("r", gx * Vector3(-0.012, -0.05, -0.085), (F - U * 0.25).normalized(), left, w)
	# left hand: under the fore-end, palm up; or wrapped round the pistol's grip
	if long:
		_reach("l", gx * Vector3(0.05, -0.035, float(_gun_hold.get("fore", 0.3)) - 0.07), (F - left * 0.45).normalized(), (U - left * 0.35).normalized(), w)
	else:
		_reach("l", gx * Vector3(0.05, -0.075, -0.07), (F - left * 0.5 - U * 0.2).normalized(), -left, w)
	_gun.transform = gx
	_gun_rel = (_sk_to_local * skeleton.get_bone_global_pose(hr)).affine_inverse() * gx

## bring a wrist to `at` with the fingers along `dir` and the palm facing `palm` (all in this node's space)
func _reach(sd: String, at: Vector3, dir: Vector3, palm: Vector3, w: float) -> void:
	var S := sd.to_upper()
	var ua := _x("upper_arm." + S)
	var fa := _x("forearm." + S)
	var ha: int = bone["hand_" + sd]
	for b in [ua, fa, ha]:
		_base(b)
	var cur := _local_point(ha)
	_two_bone(ua, fa, ha, global_transform * cur.lerp(at, w), false)
	# elbows hang down and out
	var h := _local_point(ua)
	var ax := (_local_point(ha) - h).normalized()
	var e := _local_point(fa) - h
	var out := e - ax * e.dot(ax)
	var want := Vector3(0.55 if sd == "l" else -0.55, -1.0, -0.1)
	want -= ax * want.dot(ax)
	if out.length() > 0.004 and want.length() > 0.01:
		_twist(ua, ax, out.signed_angle_to(want, ax) * w)
	# turn the hand from how it lies at rest (arm out, palm down, thumb ahead) to how it grips
	var d0 := _arm_dir(sd)
	var p0 := (Vector3.DOWN - d0 * Vector3.DOWN.dot(d0)).normalized()
	var from := Basis(d0, p0, d0.cross(p0))
	palm = (palm - dir * palm.dot(dir)).normalized()
	var to := Basis(dir, palm, dir.cross(palm))
	var turn := (to * from.inverse()).get_rotation_quaternion()
	var lq := _sk_to_local.basis.get_rotation_quaternion()
	var goal := lq.inverse() * turn * lq * skeleton.get_bone_global_rest(ha).basis.get_rotation_quaternion()
	var par := skeleton.get_bone_global_pose(skeleton.get_bone_parent(ha)).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(ha, skeleton.get_bone_pose_rotation(ha).slerp(par.inverse() * goal, w))

# --- fingers: open at ease, fists in a fight, closed round whatever is held (owner, 28 December) ------

const FIST := ["hook", "jab", "blade", "maul", "lunge", "block", "flinch"]      # what a fighter does with closed hands
const OPEN := ["push", "knockdown", "fall_b", "fall_c", "get_up", "talk"]       # and with open ones, if they hold nothing
const FIST_FOR := 2.5               # s: the hands stay closed this long after the last blow
## how far each joint is bent (rad), knuckle to tip: open, at ease, round a grip, a fist. The first two are measured from
## straight, the tip and the thumb from how the figure was built. The thumb first swings under the palm.
const CURLS := [[0.0, 0.16, -0.15], [0.15, 0.56, 0.05], [0.85, 1.46, 0.35], [1.25, 1.61, 0.6]]
const THUMBS := [[-0.1, -0.25, -0.2], [0.05, -0.1, 0.0], [0.15, 0.25, 0.3], [0.2, 0.4, 0.5]]
const THUMB_UNDER := [0.0, 0.1, 0.6, 0.75]
var _fist_till := -1.0
var _curl := {"l": 1.0, "r": 1.0}   # 0 open, 1 at ease, 2 gripping, 3 fist
var _trigger := 0.0

## what each hand is doing now, on the scale above
func hand_wants(sd: String) -> float:
	var role := String(act.get("role", ""))
	var fighting := role in FIST or clock < _fist_till
	match _hold_kind:
		"long", "pistol":
			return 2.0 if sd == "r" or _act_w < 0.35 else 1.0
		"fist":
			return 3.0
		"shield":
			if sd == "l":
				return 2.0
		"thrown":
			if sd == "r":                              # it leaves the hand as the arm comes over
				return 0.0 if role == "hook" and clock - float(act["start"]) > 0.18 and clock - float(act["start"]) < 0.45 else 2.0
		"":
			pass
		_:
			if sd == "r":
				return 2.0
	if role in OPEN:
		return 0.0
	return 3.0 if fighting else 1.0

var _built := {}                    # finger bone -> how far it was bent when the figure was built
func _built_bend(sd: String, f: String, j: int) -> float:
	var b := _x("%s.0%d.%s" % [f, j + 1, sd.to_upper()])
	if not _built.has(b):
		var at := func(k: int) -> Vector3: return _rest_local(_x("%s.0%d.%s" % [f, k, sd.to_upper()]))
		var hinge := (_sk_to_local * skeleton.get_bone_global_rest(b)).basis.x.normalized()
		var from: Vector3 = _arm_dir(sd) if j == 0 else at.call(2) - at.call(1)
		var to: Vector3 = at.call(j + 2) - at.call(j + 1)
		_built[b] = from.slide(hinge).signed_angle_to(to.slide(hinge), hinge)      # the bend only, not how far the fingers spread
	return _built[b]

func _fingers() -> void:
	if not living or rig != "quaternius" or _x("f_index.01.L") < 0:
		return
	if String(act.get("role", "")) in FIST:
		_fist_till = clock + FIST_FOR
	_trigger = move_toward(_trigger, 1.0 if _hold_kind in ["long", "pistol"] and _kick < 0.5 else 0.0, _dt * 12.0)
	for sd in ["l", "r"]:
		_curl[sd] = move_toward(_curl[sd], hand_wants(sd), _dt * 11.0)
		var c: float = _curl[sd]
		var i := mini(int(c), 2)
		for f in ["thumb", "f_index", "f_middle", "f_ring", "f_pinky"]:
			var thumb: bool = f == "thumb"
			var set_: Array = THUMBS if thumb else CURLS
			for j in 3:
				var b := _x("%s.0%d.%s" % [f, j + 1, sd.to_upper()])
				if b < 0:
					continue
				var ang := lerpf(set_[i][j], set_[i + 1][j], c - i)
				if not thumb and j < 2:
					ang -= _built_bend(sd, f, j)
				if f == "f_index" and sd == "r":
					ang -= (0.45 if j == 0 else 0.25) * _trigger       # on the trigger, not round the grip
				_base(b)
				var q := skeleton.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, ang)
				if thumb and j == 0:
					var par := (_sk_to_local * skeleton.get_bone_global_rest(skeleton.get_bone_parent(b))).basis.get_rotation_quaternion()
					q = Quaternion(par.inverse() * Vector3.RIGHT, lerpf(THUMB_UNDER[i], THUMB_UNDER[i + 1], c - i)) * q
				skeleton.set_bone_pose_rotation(b, q)

# --- things that hang: tails, hip plates and belt straps ------------------------------------------

## Bones called "Swing.…" (hip plates, straps) and "Tail.…" lag behind the body and swing back, in every
## clip, also the borrowed ones that know nothing of them. Each bone's end is a weight on a stick: it keeps
## its speed, is drawn back to where the clip puts it, and a leg that comes up pushes it out of the way.
const SWING := {"hip": {"pull": 90.0, "damp": 9.0, "max": 0.7}, "strap": {"pull": 45.0, "damp": 5.0, "max": 1.2}, "tail": {"pull": 55.0, "damp": 5.5, "max": 0.45}}
const SWAY := 0.09                  # rad: a tail is never quite still
var _swings: Array = []             # {b, kind, dir (bone space), len, tip, vel, leg, depth}
var _swing_looked := false
func _find_swings() -> void:
	_swing_looked = true
	for b in skeleton.get_bone_count():
		var n := _norm(skeleton.get_bone_name(b))
		if not (n.begins_with("swing_") or n.begins_with("tail_")):
			continue
		var kind := "tail" if n.begins_with("tail_") else ("strap" if n.contains("strap") else "hip")
		var kids := skeleton.get_bone_children(b)
		var dir := skeleton.get_bone_rest(kids[0]).origin if not kids.is_empty() else Vector3(0, 0.2, 0)     # Blender's bones run along +y
		var depth := 0
		var p := skeleton.get_bone_parent(b)
		while p >= 0 and _norm(skeleton.get_bone_name(p)).begins_with(n.get_slice("_", 0) + "_"):
			depth += 1
			p = skeleton.get_bone_parent(p)
		_swings.append({"b": b, "kind": kind, "dir": dir.normalized(), "len": maxf(dir.length(), 0.05), "tip": Vector3.INF, "want": Vector3.ZERO, "vel": Vector3.ZERO,
			"leg": "" if kind == "tail" else ("l" if n.ends_with("_l") else "r"), "depth": depth})

func _swing() -> void:
	if not _swing_looked:
		_find_swings()
	for s in _swings:
		var b: int = s["b"]
		var k: Dictionary = SWING[s["kind"]]
		_base(b)
		var gp := skeleton.global_transform * skeleton.get_bone_global_pose(b)
		var at := gp.origin
		var d := (gp.basis * (s["dir"] as Vector3)).normalized()
		var len: float = s["len"]
		if s["kind"] == "tail":
			d = d.rotated(Vector3.UP, SWAY * sin(clock * 2.2 - 0.7 * float(s["depth"])))
		var want := at + d * len
		var tip: Vector3 = s["tip"]
		if tip == Vector3.INF or clock < 0.1 or tip.distance_to(want) > 1.2:          # just appeared, or moved to another room
			tip = want
			s["vel"] = Vector3.ZERO
			s["want"] = want
		var going: Vector3 = (want - (s["want"] as Vector3)) / _dt * 0.85 if _dt > 0.0 else Vector3.ZERO      # carried along, less a little for the air
		s["want"] = want
		var left := minf(_dt, 0.1)
		while left > 1e-5:                                           # small steps, so a slow phone swings the same
			var h := minf(left, 1.0 / 60.0)
			left -= h
			s["vel"] = ((s["vel"] as Vector3) + ((want - tip) * float(k["pull"]) + going * float(k["damp"])) * h) / (1.0 + float(k["damp"]) * h)
			tip += (s["vel"] as Vector3) * h
		var to := (tip - at).normalized()
		if s["leg"] != "":
			to = _clear_of_leg(at, to, len, String(s["leg"]), 0.13 if s["kind"] == "strap" else 0.0)
		var ang := d.angle_to(to)
		if ang > float(k["max"]):
			to = d.slerp(to, float(k["max"]) / ang)
		s["tip"] = at + to * len
		if ang > 1e-3:
			var ax := d.cross(to)
			if ax.length() > 1e-5:
				var was := (gp.basis * (s["dir"] as Vector3)).normalized()
				ax = was.cross(to)
				if ax.length() > 1e-5:
					_twist(b, (global_transform.basis.inverse() * ax).normalized(), was.angle_to(to))
		if _touched.has(b):
			_touched[b][1] = skeleton.get_bone_pose_rotation(b)

## the strap hangs in front of the thigh, the plate beside it: a lifted thigh takes them along
func _clear_of_leg(at: Vector3, to: Vector3, len: float, sd: String, off: float) -> Vector3:
	var hip := skeleton.global_transform * skeleton.get_bone_global_pose(bone["thigh_" + sd]).origin
	var knee := skeleton.global_transform * skeleton.get_bone_global_pose(bone["shin_" + sd]).origin
	var fwd := global_transform.basis.z.normalized()
	var leg := knee - hip
	var up := clampf(atan2(leg.dot(fwd), -leg.y), -0.5, 1.5)          # how far the thigh is lifted ahead
	if off == 0.0:                                                   # hip plate: turns with the thigh, half as far
		var side := global_transform.basis.x.normalized()
		return to.rotated(side, -up * 0.5)
	var tip := at + to * len
	var t := clampf((tip - hip).dot(leg) / leg.length_squared(), 0.0, 1.0)
	var gap := (tip - (hip + leg * t)).dot(fwd)
	return (tip + fwd * maxf(0.0, off - gap) - at).normalized()

# --- foot lock: pin a planted foot and bend the leg to keep it there ------------------------------

## While a foot is down (its ball near the floor and, when it lands, not moving fast) it is held
## at the point where it touched down: the whole foot is shifted by (touch-down point - where the
## clip puts it) and the leg is re-solved with two-bone IK. When it lifts, what is left of the
## shift fades out in the air. Off while an action plays (blows and falls move the feet on purpose).
func _lock_feet() -> void:
	var fade := exp(-_dt / 0.06) if _dt > 0.0 else 1.0
	for side in ["l", "r"]:
		var st: Dictionary = feet[side]
		var toe := bone_world_position("toe_" + side)
		var h := toe.y - global_position.y
		var moving := 0.0
		if _dt > 0.0 and st["last"] != Vector3.INF:
			moving = Vector2(toe.x - st["last"].x, toe.z - st["last"].z).length() / _dt
		st["last"] = toe
		var down := foot_lock and _act_w < 0.01 and not _gait_holds and _easy < 0.6 and (_pose_w < 0.01 or speed > 0.05) and h < (UNLOCK_H if st["locked"] else LOCK_H)
		if down and not st["locked"] and moving > maxf(2.0, speed):
			down = false                                    # skimming the floor mid-swing
		if down:
			if not st["locked"]:
				st["locked"] = true
				st["point"] = toe + st["off"]                # carry any shift still fading
			var off: Vector3 = st["point"] - toe
			off.y = 0.0
			if off.length() > MAX_PULL:
				st["locked"] = false
			else:
				st["off"] = off
		else:
			st["locked"] = false
		if not st["locked"]:
			st["off"] = st["off"] * fade
		if st["off"].length() > 1e-4:
			var ankle := bone_world_position("foot_" + side)
			_two_bone(bone["thigh_" + side], bone["shin_" + side], bone["foot_" + side], ankle + st["off"])

## Longer or shorter steps than the clip's (stride_scale), then the body raised or lowered so the lower
## foot stands exactly on the floor. Walking always has a foot down; running may leave the floor but
## never sinks into it.
var _base_y := INF                  # the pivot's own height
var _broad := 0.0
var _toe_rest := {}                 # side -> how far the toes point out as the figure was built (rad)
var _soles := {}                    # side -> [[bone role, point in that bone's space], …] heel, ball, toe tip
func _stride() -> void:
	if rig != "quaternius" or not is_inside_tree():
		return
	if _base_y == INF:
		_base_y = pivot.position.y
		for k in TRACK_BROAD:
			if model_path.get_file().contains(k):
				_broad = TRACK_BROAD[k]
		var inv := _sk_to_local.affine_inverse()
		for side in ["l", "r"]:
			var ank := _sk_to_local * skeleton.get_bone_global_rest(bone["foot_" + side]).origin
			var toe := _sk_to_local * skeleton.get_bone_global_rest(bone["toe_" + side]).origin
			var out := []
			for p in [["foot_" + side, Vector3(ank.x, 0, ank.z - 0.05)], ["toe_" + side, Vector3(toe.x, 0, toe.z)], ["toe_" + side, Vector3(toe.x, 0, toe.z + 0.05)]]:
				out.append([p[0], skeleton.get_bone_global_rest(bone[p[0]]).affine_inverse() * (inv * p[1])])
			_soles[side] = out
			_toe_rest[side] = absf(atan2(toe.x - ank.x, toe.z - ank.z))
		_measure_leg()
	pivot.position.y = _base_y
	pivot.position.x = 0.0
	_gait_holds = false
	var k := 1.0 - _act_w
	if k < 0.01:
		return
	var go: float = float(band_w["walk"])
	var sc := lerpf(1.0, stride_scale(), go * k)
	# how much the feet are brought in: fully when walking, standing only at ease (a fighter's stance stays wide)
	var near := k * maxf(go, maxf(_easy, _pose_w if _pose in POSE_FEET_IN else 0.0))
	# the left foot in the air = the weight on the right one (−x)
	var hip_x := (global_transform.affine_inverse() * bone_world_position("hips")).x
	pivot.position.x = (-_beat(0) * HIP_SHIFT * go - hip_x) * near
	var hip := bone_world_position("hips")
	var ahead := global_transform.basis.z.normalized()
	var out := global_transform.basis.x.normalized()
	var floor_y := global_position.y
	# walking: the legs follow a real walk (see gait), the hips riding as high as the standing leg lets them
	var gw := go * k * (1.0 - float(band_w["run"])) if gait_on() else 0.0
	var gs := global_transform.basis.get_scale().y
	var bt: float = float(info.get("beat", {}).get("walk", [0.0, 0.0])[1]) / TAU
	_gait_holds = gw > 0.6          # the walk itself keeps the foot still on the floor
	if gw > 0.0:
		var hy := gait_hip(loco_phase - bt + GAIT_LEAD) * gs + floor_y
		var hj := (bone_world_position("thigh_l").y + bone_world_position("thigh_r").y) * 0.5
		pivot.position.y += (hy - hj) * gw / gs
	var joint := (bone_world_position("thigh_l") + bone_world_position("thigh_r")) * 0.5
	if gw > 0.0:
		# the clip rocks the hips fore and aft; the feet stand on the floor, so they are measured from the middle of that
		var fore := (joint - global_position).dot(ahead)
		_joint_fore = fore if _joint_fore == INF else lerpf(_joint_fore, fore, 1.0 - exp(-_dt / 0.5))
		joint += ahead * (_joint_fore - fore)
	for side in ["l", "r"]:
		var sg := 1.0 if side == "l" else -1.0
		_twist(bone["foot_" + side], Vector3.UP, -sg * (float(_toe_rest[side]) - TOE_OUT) * near)
		var ank := bone_world_position("foot_" + side)
		var wide := (ank - global_position).dot(out) * sg
		# the foot in the air swings past a little wider than the one it passes
		var air := clampf((ank.y - floor_y - 0.12) / 0.15, 0.0, 1.0)
		var track := lerpf(TRACK_STAND, TRACK + 0.02 * air, go) + _broad
		var to := ank + ahead * (ank - hip).dot(ahead) * (sc - 1.0) + out * sg * (track - wide) * near * (1.0 - 0.85 * air * float(band_w["run"]))
		var ph := fposmod(loco_phase - bt + GAIT_LEAD + (0.0 if side == "l" else 0.5), 1.0)
		if gw > 0.0:
			var gp := gait_ankle(ph)
			var want := to + ahead * (gp.x * gs - (to - joint).dot(ahead))
			want.y = floor_y + gp.y * gs
			# side to side: still while it stands, 2 cm wider as it swings past the other
			var over := sin(PI * clampf((ph - GAIT_OFF) / (1.0 - GAIT_OFF), 0.0, 1.0))
			want += out * (sg * (TRACK + 0.02 * over + _broad) * gs - (want - global_position).dot(out))
			to = to.lerp(want, gw)
		if to.distance_to(ank) > 0.002:
			_two_bone(bone["thigh_" + side], bone["shin_" + side], bone["foot_" + side], to)
		if gw > 0.0:
			# the foot: lands on the heel with the toes up, lies flat, then peels off the floor over the toes
			var av := _local_point(bone["toe_" + side]) - _local_point(bone["foot_" + side])
			if Vector2(av.x, av.z).length() > 0.03 and av.z > 0.0:      # points the same way all through the step: a planted foot does not swivel
				_twist(bone["foot_" + side], Vector3.UP, wrapf(sg * TOE_OUT - atan2(av.x, av.z), -0.5, 0.5) * gw)
				av = _local_point(bone["toe_" + side]) - _local_point(bone["foot_" + side])
			var tilt := _curve(GAIT_FOOT, ph)
			_twist(bone["foot_" + side], Vector3.RIGHT, -wrapf(float(_leg["pitch"]) + deg_to_rad(tilt) - atan2(av.y, av.z), -PI, PI) * gw)
	var low := minf(sole_height("l"), sole_height("r"))
	if low > 0.0:
		low *= 1.0 - 0.55 * float(band_w["run"])             # the clip's run bounds 23 cm high: about half that reads as a run
	pivot.position.y -= low * k * global_transform.basis.get_scale().y

# --- a real walk, in numbers ------------------------------------------------------------------------
# The clip's walk kept the back leg locked straight on tiptoe, then snapped the knee up in a tenth of a second
# (owner, 23 Dec: "the walking is still a little bit off"). These are the angles measured on people walking
# (Winter; Perry): x = how far through the step (0 = this heel lands, 1 = it lands again), y = degrees.
const GAIT_FOOT := [[-0.07, 16], [0.0, 17], [0.08, 1], [0.12, 0], [0.33, 0], [0.42, -9], [0.5, -26], [0.57, -52], [0.62, -60], [0.7, -48], [0.82, -12], [0.92, 13], [1.0, 17], [1.08, 1]]
const GAIT_KNEE := [[-0.1, 16], [0.0, 7], [0.12, 20], [0.28, 10], [0.38, 8], [0.5, 20], [0.62, 42]]
const GAIT_LEAD := 0.02            # sets the heel landing against the clip, so the arms keep time with the legs
const GAIT_OFF := 0.57              # the toes leave the floor
const GAIT_MID := 0.232             # the hips pass over the ankle
const GAIT_STRIDE := 1.42           # m for two steps at 1.7 m/s, on a leg of GAIT_LEG
const GAIT_LEG := 0.765
@export var real_gait := true
var _gait_holds := false
var _joint_fore := INF
var _leg := {"thigh": 0.385, "shin": 0.38, "ankle": 0.1, "ball": 0.11, "toe_h": 0.0, "heel": 0.05, "pitch": -1.0}

## only for the older walk clip (a figure with no moves.res): the Mesh2Motion walk, which the owner chose on 24 Dec, already
## bends and lands like a real one
func gait_on() -> bool:
	return real_gait and rig == "quaternius" and not _fluid()

## m covered in two steps: longer when walking faster, and on longer legs
func gait_stride() -> float:
	return GAIT_STRIDE * sqrt(maxf(speed, 0.15) / 1.7) * (float(_leg["thigh"]) + float(_leg["shin"])) / GAIT_LEG

func _measure_leg() -> void:
	var o := {}
	for b in ["thigh_l", "shin_l", "foot_l", "toe_l"]:
		o[b] = _sk_to_local * skeleton.get_bone_global_rest(bone[b]).origin
	var av: Vector3 = o["toe_l"] - o["foot_l"]
	_leg = {"thigh": (o["shin_l"] - o["thigh_l"]).length(), "shin": (o["foot_l"] - o["shin_l"]).length(), "ankle": o["foot_l"].y,
		"ball": Vector2(av.x, av.z).length() + 0.05, "toe_h": 0.0, "heel": 0.05, "pitch": atan2(av.y, Vector2(av.x, av.z).length())}

## a smooth curve through [x, y] points
static func _curve(c: Array, x: float) -> float:
	var i := 1
	while i < c.size() - 1 and float(c[i][0]) <= x:
		i += 1
	var h := float(c[i][0]) - float(c[i - 1][0])
	var u := clampf((x - float(c[i - 1][0])) / h, 0.0, 1.0)
	var m := []
	for j in [i - 1, i]:
		var a := maxi(j - 1, 0)
		var b := mini(j + 1, c.size() - 1)
		m.append((float(c[b][1]) - float(c[a][1])) / (float(c[b][0]) - float(c[a][0])))
	return _ease_to(float(c[i - 1][1]), float(c[i][1]), m[0] * h, m[1] * h, u)

static func _ease_to(a: float, b: float, va: float, vb: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * a + (u3 - 2.0 * u2 + u) * va + (3.0 * u2 - 2.0 * u3) * b + (u3 - u2) * vb

## the ankle of a foot on the floor: m ahead of the hips, m above the floor. It turns over the heel, then the ball
func _gait_down(ph: float) -> Vector2:
	var f := deg_to_rad(_curve(GAIT_FOOT, ph))
	var x := gait_stride() * (GAIT_MID - ph)
	var a: float = _leg["ankle"]
	if f >= 0.0:
		var hl: float = _leg["heel"]
		return Vector2(x - hl + hl * cos(f) - a * sin(f), hl * sin(f) + a * cos(f))
	var bl: float = _leg["ball"]
	var up: float = a - float(_leg["toe_h"])
	return Vector2(x + bl - bl * cos(f) - up * sin(f), float(_leg["toe_h"]) - bl * sin(f) + up * cos(f))

func gait_ankle(ph: float) -> Vector2:
	if ph < GAIT_OFF:
		return _gait_down(ph)
	# the swing: from where the toes left the floor to where the heel lands, lifting clear on the way
	var e := 0.004
	var p0 := _gait_down(GAIT_OFF)
	var v0 := (p0 - _gait_down(GAIT_OFF - e)) / e
	var p1 := _gait_down(0.0)
	var w := 1.0 - GAIT_OFF
	var u := (ph - GAIT_OFF) / w
	return Vector2(_ease_to(p0.x, p1.x, v0.x * 0.35 * w, -gait_stride() * 0.12 * w, u),
		_ease_to(p0.y, p1.y, (v0.y + 0.1) * w, -0.15 * w, u) + 0.035 * pow(sin(PI * u), 2.0))

## how high the hips ride (m): as high as the leg that carries them allows with its knee bent as people bend it
func gait_hip(ph: float) -> float:
	ph = fposmod(ph, 0.5)
	var hs := []
	var most := INF
	for p in [ph, ph + 0.5]:
		if p > GAIT_OFF + 0.05:        # (a little past push-off, so the weight passes over smoothly)
			continue
		var an := _gait_down(p)
		var t: float = _leg["thigh"]
		var sh: float = _leg["shin"]
		var d2 := t * t + sh * sh + 2.0 * t * sh * cos(deg_to_rad(_curve(GAIT_KNEE, p)))
		hs.append(an.y + sqrt(maxf(d2 - an.x * an.x, 0.01)))
		most = minf(most, an.y + sqrt(maxf(pow((t + sh) * 0.998, 2.0) - an.x * an.x, 0.01)))
	if ph > 0.35:                       # the other foot is about to land: come down to meet the floor in good time
		var an := _gait_down(0.0)
		most = minf(most, an.y + sqrt(maxf(pow((float(_leg["thigh"]) + float(_leg["shin"])) * 0.998, 2.0) - an.x * an.x, 0.01)) + (0.5 - ph) * 0.3)
	var out: float = hs[0]
	if hs.size() > 1:
		out = lerpf(hs[1], hs[0], smoothstep(0.0, 0.11, ph))
	return minf(out, most)

## how far the lowest point of a foot is above the floor this figure stands on (m)
func sole_height(side: String) -> float:
	var h := INF
	for p in _soles.get(side, []):
		h = minf(h, (skeleton.global_transform * (skeleton.get_bone_global_pose(bone[p[0]]) * (p[1] as Vector3))).y)
	return h - global_position.y

## Analytic two-bone IK on the skeleton's pose: thigh a, shin b, foot c; the ankle goes to `target`
## (world). The knee bends on its own hinge (the thigh's side axis) and the foot keeps its world orientation.
## Two things made legs shake (owner, 24 Dec: "our legs are shaking"): the hinge was read off the leg's bend,
## which points anywhere when the leg is straight, so knees flipped 20 to 50 degrees in one frame; and a leg pulled
## out to its full length snapped straight. The hinge is now the bone's own, and the last few cm come in gently.
const SOFT := 0.06                   # the last part of the leg's reach that is eased, as a share of its length
static func soft_reach(d: float, full: float) -> float:
	var s := full * SOFT
	var from := full - s
	return d if d <= from else from + s * (1.0 - exp(-(d - from) / s))

static func _about(axis: Vector3, u: Vector3, v: Vector3) -> float:
	return atan2(u.cross(v).dot(axis), u.dot(v))

func _two_bone(ia: int, ib: int, ic: int, target: Vector3, knee := true) -> void:
	var sk_inv := skeleton.global_transform.affine_inverse()
	var t := sk_inv * target
	var ga := skeleton.get_bone_global_pose(ia)
	var gb := skeleton.get_bone_global_pose(ib)
	var gc := skeleton.get_bone_global_pose(ic)
	var a := ga.origin
	var b := gb.origin
	var c := gc.origin
	var foot_rot := gc.basis.get_rotation_quaternion()
	var lab := (b - a).length()
	var lcb := (c - b).length()
	var lat := clampf(soft_reach((t - a).length(), lab + lcb) if knee and not _gait_holds else (t - a).length(), absf(lab - lcb) + 1e-3, lab + lcb - 1e-3)
	t = a + (t - a).normalized() * lat
	# 1. bend the knee so the hip-to-ankle distance is right
	var axis0 := ga.basis.x.normalized()
	if not knee:                                                     # an elbow: arms are never quite straight, and bend any way
		axis0 = (c - a).cross(b - a)
		axis0 = axis0.normalized() if axis0.length() > 1e-6 else ga.basis.x.normalized()
	elif axis0.dot(sk_inv.basis * global_transform.basis.x) > 0.0:      # knees bend forwards, whichever way the bone's axis points
		axis0 = -axis0
	var ac_ab_0 := _about(axis0, c - a, b - a)
	var ba_bc_0 := fposmod(_about(axis0, a - b, c - b), TAU)
	var ac_ab_1 := acos(clampf((lcb * lcb - lab * lab - lat * lat) / (-2.0 * lab * lat), -1.0, 1.0))
	var ba_bc_1 := acos(clampf((lat * lat - lab * lab - lcb * lcb) / (-2.0 * lab * lcb), -1.0, 1.0))
	var qa := ga.basis.get_rotation_quaternion()
	var qb := gb.basis.get_rotation_quaternion()
	var r0 := Quaternion((qa.inverse() * axis0).normalized(), ac_ab_1 - ac_ab_0)
	var r1 := Quaternion((qb.inverse() * axis0).normalized(), ba_bc_1 - ba_bc_0)
	skeleton.set_bone_pose_rotation(ia, skeleton.get_bone_pose_rotation(ia) * r0)
	skeleton.set_bone_pose_rotation(ib, skeleton.get_bone_pose_rotation(ib) * r1)
	# 2. swing the whole leg about the hip so the ankle points at the target
	ga = skeleton.get_bone_global_pose(ia)
	c = skeleton.get_bone_global_pose(ic).origin
	var axis1 := (c - a).cross(t - a)
	if axis1.length() > 1e-9:
		var ang := acos(clampf((c - a).normalized().dot((t - a).normalized()), -1.0, 1.0))
		qa = ga.basis.get_rotation_quaternion()
		var r2 := Quaternion((qa.inverse() * axis1.normalized()).normalized(), ang)
		skeleton.set_bone_pose_rotation(ia, skeleton.get_bone_pose_rotation(ia) * r2)
	# 3. the foot keeps the orientation the clip gave it
	var nb := skeleton.get_bone_global_pose(ib).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(ic, nb.inverse() * foot_rot)

# --- actions ---------------------------------------------------------------------------------------

## A StrikeClock move, retimed. Two clocks: StrikeClock says when the blow lands (impact tick)
## and when the fighter is ready again; the clip says where its contact frame is. Lock the
## contact frame on the impact tick first, then spend the time before it on anticipation (the
## clip's last `hit_at` seconds before contact keep their real speed, the rest is stretched over
## the wind-up) and the time after it on recovery.
func attack(m: Dictionary, start_at: float = -1.0) -> void:
	var role := clip_for(MOVE_CLIP.get(m.get("id", "blade"), "blade"))
	if role == "":
		return
	var c: Dictionary = SC.clock(m)
	var L := seq_length(clips[role])
	var contact: float = info["contact"].get(role, L * 0.4)
	var rel_s: float = c["release"] / float(SC.HZ)
	var imp_s: float = c["impact"] / float(SC.HZ)
	var ready_s: float = c["ready"] / float(SC.HZ)
	var swing := minf(contact, imp_s - rel_s)          # clip seconds played at 1x into the contact
	act = {"kind": "attack", "role": role, "segs": clips[role], "start": clock if start_at < 0.0 else start_at,
		"map": [[0.0, 0.0], [rel_s, contact - swing], [imp_s, contact], [ready_s, L]],
		"end": ready_s, "fade_in": 0.12, "contact": contact, "impact_tick": c["impact"],
		"fade_out": 0.3 if float(clips[role][-1][2]) < player.get_animation(clips[role][-1][0]).length - 0.01 else 0.15}

## clip time (s, segments end to end) for s seconds into the current action
func action_clip_time(s: float) -> float:
	if act.is_empty():
		return 0.0
	var map: Array = act["map"]
	if s <= map[0][0]:
		return map[0][1]
	for i in range(1, map.size()):
		if s <= map[i][0]:
			var a: Array = map[i - 1]
			var b: Array = map[i]
			var u: float = (s - a[0]) / maxf(b[0] - a[0], 1e-6)
			if i == 1 and act["kind"] == "attack":
				u = u * u * (3.0 - 2.0 * u)            # the anticipation eases into and out of its hold
			return lerpf(a[1], b[1], u)
	return map[-1][1]

## a clip at its own speed from now (reactions)
func play(role: String, from: float = 0.0, hold_end := false, fade := 0.06) -> void:
	if not clips.has(role):
		return
	var L := seq_length(clips[role])
	act = {"kind": role, "role": role, "segs": clips[role], "start": clock,
		"map": [[0.0, from], [L - from, L]], "end": L - from, "fade_in": fade, "hold_end": hold_end}

## raise the guard and hold it (a StrikeClock target with blocking = true)
func raise_guard() -> void:
	if not clips.has("block"):
		return
	var hold: float = info.get("guard_hold", 0.3)
	act = {"kind": "guard", "role": "block", "segs": clips["block"], "start": clock,
		"map": [[0.0, 0.0], [hold, hold]], "end": INF, "fade_in": 0.1, "hold_end": true}

func lower_guard() -> void:
	if act.get("kind", "") == "guard":
		play("block", info.get("guard_hold", 0.3), false, 0.0)

## `how` picks another fall for someone who will not get up again soon: "fall_b" or "fall_c"
func knock_down(how := "knockdown") -> void:
	play(how if clips.has(how) else "knockdown", 0.0, true)

func get_up() -> void:
	play("get_up", 0.0, false, 0.15)

## leave off what they are doing now, softly (they walk away)
func stop_action() -> void:
	if not act.is_empty():
		act["hold_end"] = false
		act["end"] = minf(float(act["end"]), clock - float(act["start"]) + 0.2)

func is_busy() -> bool:
	return not act.is_empty()

## StrikeClock events. role: "attacker" (this fighter swings) or "target" (it is swung at).
func on_strike_event(e: Dictionary, role: String) -> void:
	var k: String = e.get("kind", "")
	if role == "target":
		match k:
			"hit": play("flinch")
			"block": play("block", info.get("guard_hold", 0.3), false, 0.0)   # the guard takes it, then lowers
			"dodge": play("dodge", 0.0, false, 0.05)
	elif k == "cancel":
		act = {}
		_seg_name = ""

func face_towards(p: Vector3) -> void:
	var d := p - global_position
	heading = atan2(d.x, d.z)

## where the weapon hand is now, for hit sparks
func hand_world_position() -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone["hand_r"]).origin

func bone_world_position(role: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone[role]).origin

# --- look ----------------------------------------------------------------------------------------------

## Crew colour. Plain-colour models (the mannequin) take the tint outright, darker parts darker;
## textured ones are multiplied by a light wash of it. toon = banded light, for the HD-2D look.
func set_tint(c: Color, use_toon: bool = true) -> void:
	tint = c
	toon = use_toon
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		var main_lum := 0.0
		for i in m3.mesh.get_surface_count():
			var src := m3.mesh.surface_get_material(i) as StandardMaterial3D
			if src and src.albedo_texture == null:
				main_lum = maxf(main_lum, src.albedo_color.get_luminance())
		for i in m3.mesh.get_surface_count():
			var src := m3.mesh.surface_get_material(i)
			var mat: StandardMaterial3D = src.duplicate() if src is StandardMaterial3D else StandardMaterial3D.new()
			if mat.albedo_texture == null:
				var k := mat.albedo_color.get_luminance() / maxf(main_lum, 0.01)
				mat.albedo_color = c if k > 0.8 else c.darkened(0.55)
			else:
				mat.albedo_color = Color.WHITE.lerp(c, 0.35)
			if toon:
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
				mat.roughness = 0.7
				mat.rim_enabled = true
				mat.rim = 0.35
				mat.rim_tint = 0.6
			m3.set_surface_override_material(i, mat)
