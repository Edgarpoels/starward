extends SceneTree
## The rigged 3D fighter (src/render/Fighter3D.gd) on the Quaternius mannequin:
##   godot --headless --path . --script tests/test_fighter3d.gd
## Loads, finds its bones, walks without sliding, lands each retimed blow on StrikeClock's
## impact tick, carries a hand socket, and keeps each fighter's animation to itself.

const F = preload("res://src/render/Fighter3D.gd")
const SC = preload("res://src/sim/StrikeClock.gd")
const GLB := "res://assets/models/base/mannequin.glb"

var passes := 0
var fails := 0

func _init() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, detail: String = "") -> void:
	if OS.get_environment("VERBOSE") != "" and detail != "":
		print("  ", label, ": ", detail)
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _fighter(pos := Vector3.ZERO) -> Node3D:
	var f: Node3D = F.new()
	f.manual = true
	f.model_path = GLB
	f.position = pos
	root.add_child(f)
	return f

func _run() -> void:
	check("glb loads", load(GLB) is PackedScene)
	var f := _fighter()
	check("skeleton found", f.skeleton != null and f.skeleton.get_bone_count() > 40, str(f.skeleton))
	check("rig recognised", f.rig == "quaternius", f.rig)
	for role in ["hips", "hand_l", "hand_r", "foot_l", "foot_r", "toe_l", "toe_r", "head"]:
		check("bone " + role, f.bone.get(role, -1) >= 0)
	for role in ["idle", "walk", "run", "hook", "blade", "flinch", "block", "dodge", "knockdown"]:
		check("clip " + role, f.clips.has(role))
	# the UAL2 clips came over from Unreal-style bone names: they must really move the bones
	for role in ["hook", "maul", "lunge", "block", "knockdown", "get_up"]:
		var segs: Array = f.clips[role]
		var L: float = f.seq_length(segs)
		var moved := 0.0
		for i in 9:
			moved = maxf(moved, f.seq_point(segs, L * i / 8.0, f.bone["hand_r"]).distance_to(f.seq_point(segs, 0.0, f.bone["hand_r"])))
		check("clip %s (%s) moves the hand" % [role, segs[0][0]], moved > 0.1, "%.2f m" % moved)
	# size and facing: about 1.8 m, feet on the floor, toes ahead (+Z)
	f.step(0.0)
	var head: Vector3 = f.to_local(f.bone_world_position("head"))
	var toe: Vector3 = f.to_local(f.bone_world_position("toe_l"))
	var ankle: Vector3 = f.to_local(f.bone_world_position("foot_l"))
	check("height about 1.8 m", head.y > 1.45 and head.y < 1.75, "head bone at %.2f" % head.y)
	check("feet on the floor", toe.y > -0.03 and toe.y < 0.06, "toe at %.3f" % toe.y)
	check("faces +Z", toe.z > ankle.z, "toe %.2f ankle %.2f" % [toe.z, ankle.z])
	check("not in T-pose when idle", f.to_local(f.hand_world_position()).y < 1.2, str(f.to_local(f.hand_world_position())))
	_hands()
	_walk(f)
	_strikes(f)
	_socket(f)
	_two(f)
	_events(f)
	_bare(f)
	_captain()
	_moves()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	quit(1 if fails > 0 else 0)

## the loops play at ground speed / stride speed, and the foot lock keeps planted feet planted
## open at ease, fists in a fight, closed round a weapon (owner, 28 December)
func _hands() -> void:
	var f := _fighter()
	var reach := func(sd: String) -> float:      # wrist to the last joint of the middle finger, m
		for i in 30:
			f.step(1.0 / 30.0)
		return f._local_point(f._x("f_middle.03." + sd)).distance_to(f._local_point(f._x("hand." + sd)))
	var ease_l: float = reach.call("L")
	f.raise_guard()
	var fist: float = reach.call("L")
	check("hands: a fist when fighting", fist < ease_l - 0.015, "%.3f, at ease %.3f" % [fist, ease_l])
	f.act = {}
	for i in 90:
		f.step(1.0 / 30.0)
	check("hands: they open again after the fight", absf(reach.call("L") - ease_l) < 0.003)
	f.play("push", 0.2, true)
	var flat: float = reach.call("L")
	check("hands: flat to push", flat > ease_l + 0.002, "%.3f, at ease %.3f" % [flat, ease_l])
	f.act = {}
	f.wear({"gun": "carbine", "hand": "cutter_knife"})
	f.use("hand")
	var grip: float = reach.call("R")
	check("hands: closed round a blade, the other at ease", grip < ease_l - 0.01 and f.hand_wants("l") == 1.0, "%.3f, at ease %.3f, left %s" % [grip, ease_l, f.hand_wants("l")])
	f.use("gun")
	reach.call("L")
	check("hands: both on a long gun", f.hand_wants("l") == 2.0 and f.hand_wants("r") == 2.0)
	f.use("")
	check("hands: open when it is put away", absf(reach.call("R") - ease_l) < 0.004)
	f.free()

func _walk(f: Node3D) -> void:
	var walk: String = f.band_clip("walk")
	var stride: float = f.info["stride"][walk]
	check("walk stride measured", stride > 0.6 and stride < 1.6, "%.3f m/s" % stride)
	# rate × step length × the clip's own speed = the ground speed, or the feet would slide
	for v in [0.7, 1.05, 1.2, 1.4, 1.7]:
		f.set_ground_speed(v)
		f.step(0.0)
		var made: float = f.walk_playback_rate() * f.stride_scale() * stride
		check("steps cover the ground at %.2f m/s" % v, absf(made - v) < 1e-6, "%.3f" % made)
	# each band plays the loop whose planted-foot speed is closest to the band's speed
	for bd in F.BANDS:
		if bd[0] == "walk":
			continue
		var best := ""
		for n in f.info["stride"]:
			if best == "" or absf(f.info["stride"][n] - bd[1]) < absf(f.info["stride"][best] - bd[1]):
				best = n
		check("%s band plays the closest loop" % bd[0], f.band_clip(bd[0]) == best, "%s, strides %s" % [f.band_clip(bd[0]), f.info["stride"]])
	for v in [1.4, 3.5]:
		var free := _slide(f, v, false)
		var held := _slide(f, v, true)
		check("foot lock: slide < 1 cm at %.1f m/s" % v, held[0] < 0.01 and held[1] >= 4,
			"%.4f m over %d contacts (without the lock %.3f m)" % [held[0], held[1], free[0]])
	f.foot_lock = true
	# the measured-legs walk, for a figure without the Mesh2Motion clips
	var g: Node3D = F.new()
	g.manual = true
	g.model_path = GLB
	g.moves_path = ""
	root.add_child(g)
	check("no new clips: the measured-legs walk", g.gait_on() and not f.gait_on())
	_gait(g)
	g.free()

## the walk against people measured walking: the knee gives as it takes the weight, starts to bend again before
## the foot leaves the floor, folds as it swings, and never snaps; the hips ride up and down 3 to 6 cm
func _gait(f: Node3D) -> void:
	for v in [1.1, 1.4, 1.7]:
		f.position = Vector3.ZERO
		f.heading = 0.0
		f.set_ground_speed(v)
		var dt := 1.0 / 60.0
		var load_k := 0.0
		var off_k := 0.0
		var swing_k := 0.0
		var snap := 0.0
		var last := -1.0
		var hi := -INF
		var lo := INF
		var sink := 0.0
		var bt := float(f.info["beat"]["walk"][1]) / TAU
		for i in 240:
			f.position.z += v * dt
			f.step(dt)
			if i < 80:
				continue
			var h: Vector3 = f.bone_world_position("thigh_l")
			var n: Vector3 = f.bone_world_position("shin_l")
			var a: Vector3 = f.bone_world_position("foot_l")
			var knee := rad_to_deg((n - h).angle_to(a - n))
			var ph: float = fposmod(f.loco_phase - bt + F.GAIT_LEAD, 1.0)
			if ph > 0.06 and ph < 0.2: load_k = maxf(load_k, knee)
			if ph > 0.45 and ph < 0.57: off_k = maxf(off_k, knee)
			if ph > 0.6: swing_k = maxf(swing_k, knee)
			if last >= 0.0: snap = maxf(snap, absf(knee - last) / dt)
			last = knee
			var hip: float = (h.y + f.bone_world_position("thigh_r").y) * 0.5
			hi = maxf(hi, hip)
			lo = minf(lo, hip)
			sink = minf(sink, minf(f.sole_height("l"), f.sole_height("r")))
		var say := "gives %.0f, push-off %.0f, swing %.0f deg, fastest %.0f deg/s, hips %.1f cm, sinks %.1f cm" % [load_k, off_k, swing_k, snap, (hi - lo) * 100.0, sink * 100.0]
		check("%.1f m/s: the knee gives as it lands" % v, load_k > 10.0 and load_k < 32.0, say)
		check("%.1f m/s: it bends before the foot leaves" % v, off_k > 14.0, say)
		check("%.1f m/s: it folds as it swings" % v, swing_k > 42.0 and swing_k < 70.0, say)
		check("%.1f m/s: it never snaps" % v, snap < 680.0, say)
		check("%.1f m/s: the hips ride 2 to 6.5 cm" % v, hi - lo > 0.02 and hi - lo < 0.065, say)
		check("%.1f m/s: no foot sinks into the floor" % v, sink > -0.015, say)
	f.set_ground_speed(0.0)
	f.position = Vector3.ZERO
	for i in 30:
		f.step(1.0 / 60.0)

## walk forward at v for 4 s; the most any planted foot moves on the floor, and how many contacts
func _slide(f: Node3D, v: float, lock: bool) -> Array:
	f.foot_lock = lock
	f.position = Vector3.ZERO
	f.heading = 0.0
	f.set_ground_speed(v)
	var dt := 1.0 / 60.0
	var worst := 0.0
	var down := {}
	var contacts := 0
	for i in 240:
		f.position.z += v * dt
		f.step(dt)
		if i < 100:
			continue                              # past the start
		for side in ["toe_l", "toe_r"]:
			var p: Vector3 = f.bone_world_position(side)
			# walking, the foot rolls over heel and toes: what must not move is a foot lying flat
			var ph := fposmod(f.loco_phase - float(f.info["beat"]["walk"][1]) / TAU + F.GAIT_LEAD + (0.0 if side == "toe_l" else 0.5), 1.0)
			if p.y < 0.025 and (v > 1.9 or (ph > 0.09 and ph < 0.4)):
				if down.has(side):
					worst = maxf(worst, Vector2(p.x - down[side].x, p.z - down[side].z).length())
				else:
					down[side] = p
					contacts += 1
			else:
				down.erase(side)
	f.set_ground_speed(0.0)
	f.position = Vector3.ZERO
	for i in 30:
		f.step(dt)
	return [worst, contacts]

## the blow's contact frame lands on StrikeClock's impact tick
func _strikes(f: Node3D) -> void:
	for id in ["hook", "blade", "maul", "lunge"]:
		var m := SC.move(id)
		var c := SC.clock(m)
		f.attack(m)
		var contact: float = f.act["contact"]
		check(id + ": plays its own clip", f.act["role"] == id, f.act["role"])
		check(id + ": contact at impact (map)", absf(f.action_clip_time(c["impact"] / 60.0) - contact) < 1e-5)
		# and on the posed skeleton: the striking hand is furthest ahead on the impact tick
		var hand: String = f.STRIKE_HAND[f.rig].get(f.act["role"], "hand_r")
		var best := -INF
		var at := -1
		for t in c["ready"] + 1:
			f.step(0.0 if t == 0 else 1.0 / 60.0)
			var z: float = f.to_local(f.bone_world_position(hand)).z
			if z > best:
				best = z
				at = t
		check(id + ": furthest reach within 1 tick of impact", absf(at - c["impact"]) <= 1, "reach at tick %d, impact %d" % [at, c["impact"]])
		for t in 20:
			f.step(1.0 / 60.0)
		check(id + ": back to idle after ready", not f.is_busy())
	# a quicker tier only shortens the wind-up; the contact still lands on its tick
	var m2 := SC.move("hook", "stretch")
	f.attack(m2)
	check("stretch hook: contact on impact", absf(f.action_clip_time(SC.clock(m2)["impact"] / 60.0) - float(f.act["contact"])) < 1e-5)
	f.act = {}

## the weapon socket follows the hand through the swing
func _socket(f: Node3D) -> void:
	var m := SC.move("hook")
	var c := SC.clock(m)
	f.attack(m)
	f.step(0.0)
	var a: Vector3 = f.hand_world_position()
	var s0: Vector3 = f.weapon_socket.global_position
	for t in c["impact"]:
		f.step(1.0 / 60.0)
	var b: Vector3 = f.hand_world_position()
	var s1: Vector3 = f.weapon_socket.global_position
	check("hand moves during the swing", a.distance_to(b) > 0.3, "%.2f m" % a.distance_to(b))
	check("socket moves during the swing", s0.distance_to(s1) > 0.3, "%.2f m" % s0.distance_to(s1))
	check("socket sits on the hand", s1.distance_to(b) < 0.05, "%.3f m" % s1.distance_to(b))
	f.act = {}
	f.step(0.0)

## two fighters, one swinging: the other must not move with it
func _two(f: Node3D) -> void:
	var g := _fighter(Vector3(3, 0, 0))
	var h := _fighter(Vector3(-3, 0, 0))
	check("own AnimationTree each", g.tree != h.tree and g.tree.tree_root != h.tree.tree_root)
	check("own action node each", g._nodes["act"] != h._nodes["act"])
	var h0: Vector3 = h.to_local(h.hand_world_position())
	g.attack(SC.move("blade"))
	for t in 40:
		g.step(1.0 / 60.0)
	check("swinger busy, other idle", g.is_busy() and not h.is_busy())
	h.step(0.0)
	check("idle one's hand did not move", h.to_local(h.hand_world_position()).distance_to(h0) < 0.02)
	check("swinger's hand did", g.to_local(g.hand_world_position()).distance_to(h0) > 0.2)
	# the same inputs give the same pose (deterministic)
	h.clock = g.clock - 40.0 / 60.0
	h.attack(SC.move("blade"))
	for t in 40:
		h.step(1.0 / 60.0)
	check("same inputs, same pose", g.to_local(g.hand_world_position()).distance_to(h.to_local(h.hand_world_position())) < 1e-3)
	g.queue_free()
	h.queue_free()

## StrikeClock's events start the matching reactions
func _events(f: Node3D) -> void:
	for pair in [["hit", "flinch"], ["block", "block"], ["dodge", "dodge"]]:
		f.act = {}
		f.on_strike_event({"kind": pair[0]}, "target")
		check("event %s plays %s" % pair, f.act.get("role", "") == pair[1], str(f.act.get("role")))
	f.raise_guard()
	for t in 30:
		f.step(1.0 / 60.0)
	check("guard holds", f.is_busy() and f.act["kind"] == "guard")
	f.on_strike_event({"kind": "block"}, "target")
	for t in 90:
		f.step(1.0 / 60.0)
	check("guard lowers after the block", not f.is_busy())
	f.knock_down()
	for t in 120:
		f.step(1.0 / 60.0)
	check("knockdown ends lying down", f.is_busy() and f.to_local(f.bone_world_position("head")).y < 0.5,
		"head at %.2f" % f.to_local(f.bone_world_position("head")).y)
	f.get_up()
	for t in 120:
		f.step(1.0 / 60.0)
	check("gets up", not f.is_busy() and f.to_local(f.bone_world_position("head")).y > 1.4)
	f.attack(SC.move("hook"))
	f.on_strike_event({"kind": "cancel"}, "attacker")
	check("cancel stops the swing", not f.is_busy())

## A crew model exported from Blender with no clips at all borrows the UAL clips, read at run time.
func _bare(f: Node3D) -> void:
	var src: Node3D = (load(GLB) as PackedScene).instantiate()
	for ap in src.find_children("*", "AnimationPlayer", true, false):
		ap.free()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_scene(src, state)
	var out := ProjectSettings.globalize_path("user://bare_crew.glb")
	var err := doc.write_to_filesystem(state, out)
	src.free()
	check("bare model written", err == OK, str(err))
	var g: Node3D = F.new()
	g.manual = true
	g.model_path = out
	root.add_child(g)
	check("bare model: rig recognised", g.rig == "quaternius", g.rig)
	check("bare model: clips borrowed", g.clips.has("walk") and g.clips.has("hook") and g.clips.has("block"), str(g.clips.keys()))
	check("bare model: same contact frame", absf(float(g.info["contact"].get("hook", -1.0)) - float(f.info["contact"]["hook"])) < 0.01,
		"%s vs %s" % [g.info["contact"].get("hook"), f.info["contact"]["hook"]])
	g.attack(SC.move("blade"))
	var h0: Vector3 = g.hand_world_position()
	for t in 30:
		g.step(1.0 / 60.0)
	check("bare model: swings", g.hand_world_position().distance_to(h0) > 0.2)
	g.queue_free()

## The captain built in Blender (tools/blender/crew3d) on the same skeleton plays the same way.
func _captain() -> void:
	var path := "res://assets/models/crew/captain.glb"
	if not ResourceLoader.exists(path):
		check("captain model present", false, path)
		return
	var g: Node3D = F.new()
	g.manual = true
	g.model_path = path
	root.add_child(g)
	check("captain: rig recognised", g.rig == "quaternius", g.rig)
	g.step(0.0)
	var toe: Vector3 = g.to_local(g.bone_world_position("toe_l")) + g.to_local(g.bone_world_position("toe_r"))
	var ankle: Vector3 = g.to_local(g.bone_world_position("foot_l")) + g.to_local(g.bone_world_position("foot_r"))
	var hl: Vector3 = g.to_local(g.bone_world_position("hand_l"))
	var hr: Vector3 = g.to_local(g.bone_world_position("hand_r"))
	check("captain: faces +Z (left hand on +X)", toe.z > ankle.z and hl.x > hr.x, "toes %.2f ankles %.2f" % [toe.z, ankle.z])
	var head: Vector3 = g.to_local(g.bone_world_position("head"))
	check("captain: about 1.8 m", head.y > 1.4 and head.y < 1.75, "head bone at %.2f" % head.y)
	var held := _slide(g, 1.4, true)
	check("captain: foot lock slide < 1 cm at 1.4 m/s", held[0] < 0.01 and held[1] >= 4, "%.4f m over %d" % [held[0], held[1]])
	var m := SC.move("hook")
	var c := SC.clock(m)
	g.attack(m)
	var best := -INF
	var at := -1
	for t in c["ready"] + 1:
		g.step(0.0 if t == 0 else 1.0 / 60.0)
		var z: float = g.to_local(g.hand_world_position()).z
		if z > best:
			best = z
			at = t
	check("captain: hook lands within 1 tick of impact", absf(at - c["impact"]) <= 1, "tick %d, impact %d" % [at, c["impact"]])
	g.queue_free()

## the Mesh2Motion moves (24 Dec): they are there, the legs move smoothly, a pose fades in and out, a limp covers the ground
func _moves() -> void:
	var f: Node3D = F.new()
	f.manual = true
	f.model_path = "res://assets/models/crew/captain.glb"
	root.add_child(f)
	for role in ["throw", "push", "cheer", "fall_b", "fall_c", "limp", "hurt", "talk", "listen", "foldarms", "kneel"]:
		check("move " + role, f.clips.has(role))
	check("walks and runs with the new clips", f.band_clip("walk") == "M2M_walk" and f.band_clip("run") == "M2M_jog")
	for v in [0.8, 1.4, 2.4, 3.5]:
		f.set_ground_speed(v)
		var turns: Array = []
		var last := Quaternion.IDENTITY
		for i in 180:
			f.position.z += v / 60.0
			f.step(1.0 / 60.0)
			var q: Quaternion = f.skeleton.get_bone_global_pose(f.bone["thigh_l"]).basis.get_rotation_quaternion()
			var d := (q * last.inverse()).normalized()
			d = -d if d.w < 0.0 else d
			turns.append(Vector3(d.x, d.y, d.z) * 2.0)
			last = q
		var worst := 0.0
		for i in range(60, 180):
			worst = maxf(worst, rad_to_deg((turns[i] - turns[i - 1]).length()))
		check("legs do not shake at %.1f m/s" % v, worst < 12.0, "%.1f degrees in one frame (it was 19 to 51)" % worst)
	f.set_ground_speed(0.0)
	for i in 40:
		f.step(1.0 / 60.0)
	var tall: float = f.to_local(f.bone_world_position("head")).y
	f.stand_as("kneel")
	for i in 60:
		f.step(1.0 / 60.0)
	var low: float = f.to_local(f.bone_world_position("head")).y
	check("kneels to work", low < tall - 0.3, "head %.2f, standing %.2f" % [low, tall])
	f.stand_as("")
	for i in 60:
		f.step(1.0 / 60.0)
	check("stands up again", absf(f.to_local(f.bone_world_position("head")).y - tall) < 0.05)
	f.hurt = true
	f.step(1.0 / 60.0)
	check("badly hurt people limp", f.band_clip("walk") == "M2M_walk_injured")
	var held := _slide(f, 1.0, true)
	check("limping feet do not slide", held[0] < 0.015 and held[1] >= 3, str(held))
	f.hurt = false
	f.step(1.0 / 60.0)
	check("healed people walk", f.band_clip("walk") == "M2M_walk")
	for how in ["fall_b", "fall_c"]:
		f.knock_down(how)
		for i in 180:
			f.step(1.0 / 60.0)
		check(how + " ends lying down", f.to_local(f.bone_world_position("head")).y < 0.5)
		f.get_up()
		for i in 150:
			f.step(1.0 / 60.0)
	f.play("push")
	f.step(1.0 / 60.0)
	f.stop_action()
	for i in 20:
		f.step(1.0 / 60.0)
	check("a push can be left off", not f.is_busy())
	f.free()
