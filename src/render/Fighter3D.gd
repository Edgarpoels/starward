extends Node3D
## A rigged 3D crew member or foe, played from a GLB. Our crew are built for free in Blender on
## the Quaternius CC0 skeleton (the "DEF-" bones of the Universal Animation Library), so the UAL
## clips drive them as they are. Other skeletons work too once RIGS has a row for them (Mixamo
## is there as an optional second entry).
##
##   var f := Fighter3D.new(); f.model_path = "res://assets/models/standin/mannequin.glb"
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
const CREW_HEIGHT := 1.8            # m, feet to the top of the head

## Each skeleton we know, the first that fits wins.
## bones: our role -> bone name. Godot turns ":" into "_" on import ("mixamorig:Hips" ->
## "mixamorig_Hips"); both spellings and the bare name after the prefix are tried.
## clips: our role -> alternatives, the first one present wins. An alternative is one clip name or
## a list of clips played end to end. Names are matched without case, "_Loop" or "Armature|".
const RIGS := {
	"quaternius": {
		"bones": {"hips": "DEF-hips", "spine": "DEF-spine.002", "head": "DEF-head",
			"hand_l": "DEF-hand.L", "hand_r": "DEF-hand.R", "foot_l": "DEF-foot.L", "foot_r": "DEF-foot.R",
			"toe_l": "DEF-toe.L", "toe_r": "DEF-toe.R"},
		"clips": {"idle": ["Idle"], "walk": ["Walk"], "run": ["Jog_Fwd"],
			"hook": [["Melee_Hook", "Melee_Hook_Rec"]], "blade": ["Sword_Attack"], "jab": ["Punch_Jab"],
			"guard": ["Punch_Enter"], "flinch": ["Hit_Chest"], "block": ["Sword_Block"], "dodge": ["Roll"],
			"knockdown": ["Hit_Knockback"], "get_up": ["LayToIdle"]},
	},
	"mixamo": {
		"bones": {"hips": "mixamorig:Hips", "spine": "mixamorig:Spine1", "head": "mixamorig:Head",
			"hand_l": "mixamorig:LeftHand", "hand_r": "mixamorig:RightHand",
			"foot_l": "mixamorig:LeftFoot", "foot_r": "mixamorig:RightFoot",
			"toe_l": "mixamorig:LeftToeBase", "toe_r": "mixamorig:RightToeBase"},
		"clips": {"idle": ["idle"], "walk": ["walk"], "run": ["run"],
			"hook": ["hook"], "blade": ["blade", "slash"], "jab": ["jab", "punch"], "guard": ["guard"],
			"flinch": ["hit", "flinch"], "block": ["block"], "dodge": ["dodge", "roll"],
			"knockdown": ["knockdown"], "get_up": ["get_up", "getup"]},
	},
}

## Which clip role a StrikeClock move plays (a missing one falls back to jab, then blade).
const MOVE_CLIP := {"hook": "hook", "blade": "blade", "maul": "blade", "lunge": "blade", "jab": "jab"}

## Contact time (s into the clip, segments end to end) when "the striking hand furthest ahead" is
## not the blow, e.g. a kick or a two-handed swing. rig -> clip role -> seconds.
const CONTACT_OVERRIDE := {"quaternius": {}, "mixamo": {}}

## The hand that lands the blow, per clip role (hand_r unless said here). rig -> role -> bone role.
const STRIKE_HAND := {"quaternius": {"jab": "hand_l"}, "mixamo": {}}

@export var model_path := "res://assets/models/standin/mannequin.glb"
## Where clips the model lacks come from: the UAL pack, on the same skeleton. A crew model built
## in Blender can be exported with no animations at all and still play every clip.
@export var clip_path := "res://assets/models/standin/mannequin.glb"
@export var tint := Color(0.25, 0.75, 0.8)
@export var toon := true
@export var manual := false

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
var clips := {}                     # role -> Array of animation names (resolved, end to end)
var info := {}                      # measured once: stride speeds, lengths, contact times

var speed := 0.0                    # ground speed now, m/s
var loco_phase := 0.0               # 0..1 through the walk/run cycle (both loops share it)
var walk_w := 0.0
var run_w := 0.0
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
	if not _find_rig():
		push_error("Fighter3D: unknown skeleton in " + path + " (add a row to RIGS)")
		return false
	_fit()
	info = _measured.get(path, {})
	if info.is_empty():
		info = _measure()
		_measured[path] = info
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

static var _clip_cache := {}         # clip_path -> [Array of Animation, track prefix]

## Copy in the clips this model lacks from another GLB on the same skeleton, with the track
## paths moved over to this model's skeleton.
func _borrow_clips(src_path: String) -> void:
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
		_clip_cache[src_path] = [anims, str(ap.get_node(ap.root_node).get_path_to(ss[0]))]
		src.free()
	var have := player.get_animation_list()
	var lib: AnimationLibrary
	if player.has_animation_library(""):
		lib = player.get_animation_library("")
	else:
		lib = AnimationLibrary.new()
		player.add_animation_library("", lib)
	var prefix: String = _clip_cache[src_path][1]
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
				var n := _clip_name(names, want)
				if n == "":
					segs = []
					break
				segs.append(n)
			if not segs.is_empty():
				clips[role] = segs
				break
	return true

static func _clip_name(names: PackedStringArray, want: String) -> String:
	var w := _norm(want).trim_suffix("_loop")
	for n in names:
		var k := _norm(n).trim_suffix("_loop")
		if k == w or k.ends_with("_" + w):
			return n
	return ""

## the role actually played for a move or reaction, with fallbacks
func clip_for(role: String) -> String:
	for r in ([role, "jab", "blade"] if role in MOVE_CLIP.values() else [role]):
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
	# ahead = from the ankles to the toes in the rest pose
	var ahead := (_rest_point(bone["toe_l"]) - _rest_point(bone["foot_l"])) + (_rest_point(bone["toe_r"]) - _rest_point(bone["foot_r"]))
	ahead.y = 0.0
	var turn := atan2(ahead.x, ahead.z) if ahead.length() > 1e-4 else 0.0
	model.rotate_y(-turn)
	var box := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = _rel(mi, pivot) * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var s := CREW_HEIGHT / maxf(box.size.y, 0.01)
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
	for n in segs:
		L += player.get_animation(n).length
	return L

## [clip name, time in it] for time t along clips played end to end
func seq_at(segs: Array, t: float) -> Array:
	for n in segs:
		var L := player.get_animation(n).length
		if t <= L or n == segs[-1]:
			return [n, clampf(t, 0.0, L)]
		t -= L
	return [segs[-1], 0.0]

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
	var m := {"stride": {}, "contact": {}, "length": {}}
	for role in clips:
		m["length"][role] = seq_length(clips[role])
	for role in ["walk", "run"]:
		if clips.has(role):
			var s := _stride_speed(clips[role][0])
			m["stride"][role] = s if s > 0.05 else (WALK_SPEED if role == "walk" else RUN_SPEED)
	for role in ["hook", "blade", "jab"]:
		if clips.has(role):
			m["contact"][role] = _contact(role)
	if clips.has("block"):
		m["guard_hold"] = _guard_hold("block")
	return m

# --- the AnimationTree: idle/walk/run by speed, and one action slot over it ----------------------

func _build_tree() -> void:
	var bt := AnimationNodeBlendTree.new()
	var idle: String = clips.get("idle", [player.get_animation_list()[0]])[0]
	var walk: String = clips.get("walk", [idle])[0]
	var run: String = clips.get("run", [walk])[0]
	for k in [["idle", idle], ["walk", walk], ["run", run], ["act", idle]]:
		var an := AnimationNodeAnimation.new()
		an.animation = k[1]
		_nodes[k[0]] = an
		bt.add_node(k[0], an)
		bt.add_node(k[0] + "_t", AnimationNodeTimeSeek.new())
		bt.connect_node(k[0] + "_t", 0, k[0])
	for k in ["iw", "wr", "mix"]:
		bt.add_node(k, AnimationNodeBlend2.new())
	bt.connect_node("iw", 0, "idle_t")
	bt.connect_node("iw", 1, "walk_t")
	bt.connect_node("wr", 0, "iw")
	bt.connect_node("wr", 1, "run_t")
	bt.connect_node("mix", 0, "wr")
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

## playback rate of the walk loop now: ground speed / the speed the clip was drawn for
func walk_playback_rate() -> float:
	return speed / float(info["stride"].get("walk", WALK_SPEED))

func run_playback_rate() -> float:
	return speed / float(info["stride"].get("run", RUN_SPEED))

func step(delta: float) -> void:
	if tree == null:
		return
	clock += delta
	# idle -> walk over 0..1.4 m/s, walk -> run over 1.4..3.5 m/s
	walk_w = clampf(speed / WALK_SPEED, 0.0, 1.0)
	run_w = clampf((speed - WALK_SPEED) / (RUN_SPEED - WALK_SPEED), 0.0, 1.0)
	# One phase for both loops, moved on by the distance covered over the blended cycle length:
	# on its own each loop then plays at speed / its stride speed and the planted foot stays put.
	var dw: float = float(info["stride"].get("walk", WALK_SPEED)) * float(info["length"].get("walk", 1.0))
	var dr: float = float(info["stride"].get("run", RUN_SPEED)) * float(info["length"].get("run", 1.0))
	var cycle := lerpf(dw, dr, run_w)
	if speed > 0.0:
		loco_phase = fposmod(loco_phase + speed * delta / maxf(cycle, 0.01), 1.0)
	_apply()

func _apply() -> void:
	rotation.y = heading
	tree.set("parameters/idle_t/seek_request", fposmod(clock, float(info["length"].get("idle", 1.0))))
	tree.set("parameters/walk_t/seek_request", loco_phase * float(info["length"].get("walk", 1.0)))
	tree.set("parameters/run_t/seek_request", loco_phase * float(info["length"].get("run", 1.0)))
	tree.set("parameters/iw/blend_amount", walk_w)
	tree.set("parameters/wr/blend_amount", run_w)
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
			w = minf(w, clampf((fin - s) / 0.15, 0.0, 1.0))
			if s >= fin:
				act = {}
				_seg_name = ""
				w = 0.0
	tree.set("parameters/mix/blend_amount", w)
	tree.advance(0.0)
	if weapon_socket:
		weapon_socket.on_skeleton_update()           # follow the hand now, not at the end of the frame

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
		"end": ready_s, "fade_in": 0.12, "contact": contact, "impact_tick": c["impact"]}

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

func knock_down() -> void:
	play("knockdown", 0.0, true)

func get_up() -> void:
	play("get_up", 0.0, false, 0.15)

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
