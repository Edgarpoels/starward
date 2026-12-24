extends Node3D
## SAMPLE, not in the game: Mesh2Motion's free (CC0) moves on our own crew, beside what we have.
## Needs their repository on disk (nothing of theirs is kept here):
##   git clone --depth 1 https://github.com/Mesh2Motion/mesh2motion-app DIR
##   godot --path . res://tests/sample_m2m.tscn -- --m2m=DIR/static/assets --part=same|new|people|beasts [--only=2]
## same: the same move side by side, ours left, theirs right · new: moves we lack · people, beasts: their own models

const F3 = preload("res://src/render/Fighter3D.gd")
const StrikeClock = preload("res://src/sim/StrikeClock.gd")
const GearModel = preload("res://src/render/GearModel.gd")
const GUNS := {"rifle-walk": "rifle_t4", "rifle-fire": "rifle_t4", "rifle-reload": "rifle_t4", "pistol-shoot": "pistol_t3"}
const CREW := ["captain", "human_alba_f", "vaurak_m"]
const SAME := [["Walking", "walk", 1.4], ["Running", "jog", 3.4], ["Standing", "idle-subtle", 0.0], ["Sword blow", "sword-attack", "blade"],
	["Punch", "punch-jab", "jab"], ["Taking a hit", "hit-chest", "flinch"]]
const NEW := [["Rifle: walk", "rifle-walk"], ["Rifle: fire", "rifle-fire"], ["Rifle: reload", "rifle-reload"], ["Pistol: shoot", "pistol-shoot"], ["Throw a grenade", "grenade-throw"],
	["Creep, crouched", "crouch-walk"], ["Round kick", "kick-roundhouse"], ["Dodge left", "dodge-left"], ["Push a statue", "push"], ["Kneel and repair", "fixing-kneeling"],
	["Limp, wounded", "walk-injured"], ["Help someone up", "help-one-arm"], ["Climb a ladder", "climb-ladder"], ["Sit and talk", "sitting-talking"], ["Chat, standing", "idle-talking"],
	["Victory", "victory-fist-pump"], ["Fall", "death-b"]]
## their bone -> ours
const BONES := {"pelvis": "DEF-hips", "spine_01": "DEF-spine.001", "spine_02": "DEF-spine.002", "spine_03": "DEF-spine.003", "neck_01": "DEF-neck", "head": "DEF-head"}
const SIDE := {"clavicle": "shoulder", "upperarm": "upper_arm", "lowerarm": "forearm", "hand": "hand", "thigh": "thigh", "calf": "shin", "foot": "foot", "ball": "toe",
	"index_01": "f_index.01", "index_02": "f_index.02", "index_03": "f_index.03", "middle_01": "f_middle.01", "middle_02": "f_middle.02", "middle_03": "f_middle.03",
	"ring_01": "f_ring.01", "ring_02": "f_ring.02", "ring_03": "f_ring.03", "pinky_01": "f_pinky.01", "pinky_02": "f_pinky.02", "pinky_03": "f_pinky.03",
	"thumb_01": "thumb.01", "thumb_02": "thumb.02", "thumb_03": "thumb.03"}

var dir := ""
var part := "same"
var steps: Array = []
var k := -1
var t := 0.0
var swing := 0.0
var go := 0.0                     # both figures really cross the floor at this speed, and the camera goes with them
var walker: Node3D
var hold := 3.0
var actors: Array = []
var ours                          # Fighter3D
var title: Label
var tags: Array = []
var cam := Camera3D.new()

func _arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.substr(n.length() + 3)
	return d

func _ready() -> void:
	dir = _arg("m2m", "")
	part = _arg("part", "same")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.24, 0.3)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 40)
	fl.mesh = pm
	for i in 40:                                     # stripes, to see whether feet slide
		for z in 40:
			if (i + z) % 2 == 0:
				var q := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(1, 0.004, 1)
				q.mesh = bm
				var qm := StandardMaterial3D.new()
				qm.albedo_color = Color(0.28, 0.31, 0.34)
				q.material_override = qm
				q.position = Vector3(i - 10, 0, z - 10)
				add_child(q)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.23, 0.26)
	fl.material_override = m
	add_child(fl)
	add_child(cam)
	cam.fov = 30.0
	var ui := CanvasLayer.new()
	add_child(ui)
	for i in 5:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 20 if i == 0 else 13)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ui.add_child(l)
		if i == 0:
			title = l
			l.position = Vector2(0, 12)
			l.size = Vector2(640, 30)
		else:
			tags.append(l)
			l.size = Vector2(200, 24)
	if part == "check":
		_check()
		return
	steps = {"same": SAME, "new": NEW, "people": [["Their characters"]], "beasts": [["Fox", "fox", "walk"], ["Dog", "fox", "run", "dog"], ["Horse", "horse", "walk"], ["Eagle", "bird", "flap", "eagle"], ["Spider", "spider", "walk"], ["Snake", "snake", "sidewinding"], ["Shark", "shark", "swim-horizontal"], ["Dragon", "dragon", "walk"], ["Giant", "kaiju", "walk"]]}[part]
	var only := int(_arg("only", "-1"))
	if only >= 0:
		steps = [steps[only]]
	if part == "beasts":
		_beasts()
	else:
		_next()

func _glb(path: String) -> Node3D:
	var d := GLTFDocument.new()
	var st := GLTFState.new()
	if d.append_from_file(path, st) != OK:
		push_error("cannot read " + path)
		return null
	return d.generate_scene(st)

static func find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := find(c, cls)
		if r:
			return r
	return null

static func ours_name(b: String) -> String:
	if BONES.has(b):
		return BONES[b]
	var s := b.right(2)
	var base := b.left(-2)
	return "DEF-%s%s" % [SIDE[base], ".L" if s == "_l" else ".R"] if s in ["_l", "_r"] and SIDE.has(base) else ""

## only arms, fingers and legs are lined up: spines and heads stand the same way in both rests, and lining up their
## joints tipped every head down
static func _limb(b: String) -> bool:
	return ["upper_arm", "forearm", "f_", "thumb", "thigh", "shin"].any(func(x): return x in b)

# --- their move on our skeleton -----------------------------------------------------------------------------------

## Each bone gets the same turn, seen from outside, that theirs makes away from its rest; the two rests are first
## lined up bone by bone (their arms hang differently), and the hips' travel is scaled to our leg length.
func borrow(clip: String, sk: Skeleton3D, prefix: String) -> Animation:
	var src := _glb("%s/human/animations/%s.glb" % [dir, clip])
	var ss: Skeleton3D = find(src, "Skeleton3D")
	var ap: AnimationPlayer = find(src, "AnimationPlayer")
	var names := Array(ap.get_animation_list()).filter(func(n): return n != "RESET")
	var a: Animation = ap.get_animation(names[0])
	var srest := {}
	var trest := {}
	for i in ss.get_bone_count():
		srest[i] = ss.get_bone_global_rest(i)
	for i in sk.get_bone_count():
		trest[i] = sk.get_bone_global_rest(i)
	var rows: Array = []                            # [their bone, ours, turn that lines their rest up with ours]
	var of := {}
	for i in ss.get_bone_count():
		var o := sk.find_bone(ours_name(ss.get_bone_name(i))) if ours_name(ss.get_bone_name(i)) != "" else -1
		if o >= 0:
			of[o] = i
	for o in sk.get_bone_count():
		if not of.has(o):
			continue
		var i: int = of[o]
		var fix := Quaternion.IDENTITY
		for c in sk.get_bone_children(o):
			if of.has(c) and _limb(sk.get_bone_name(o)):
				var dt: Vector3 = (trest[c].origin - trest[o].origin).normalized()
				var ds: Vector3 = (srest[of[c]].origin - srest[i].origin).normalized()
				fix = Quaternion(dt, ds)
				break
		if sk.get_bone_name(o) in ["DEF-hand.L", "DEF-hand.R"]:
			fix = rows.filter(func(r): return r[1] == sk.get_bone_parent(o))[0][2] if rows.any(func(r): return r[1] == sk.get_bone_parent(o)) else fix
		rows.append([i, o, fix])
	var tracks := {}
	for tr in a.get_track_count():
		tracks["%s|%d" % [a.track_get_path(tr).get_concatenated_subnames(), a.track_get_type(tr)]] = tr
	var out := Animation.new()
	out.length = a.length
	out.loop_mode = Animation.LOOP_LINEAR
	var ot := {}
	for r in rows:
		var tk := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tk, NodePath("%s:%s" % [prefix, sk.get_bone_name(r[1])]))
		ot[r[1]] = tk
	var hips := sk.find_bone("DEF-hips")
	var hp := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(hp, NodePath("%s:DEF-hips" % prefix))
	var pel := ss.find_bone("pelvis")
	var ratio: float = trest[hips].origin.y / srest[pel].origin.y
	var n := maxi(2, int(ceil(a.length * 30.0)) + 1)
	for f in n:
		var tm := minf(a.length, f / 30.0)
		var g := {}
		for i in ss.get_bone_count():
			var nm := ss.get_bone_name(i)
			var rk := "%s|%d" % [nm, Animation.TYPE_ROTATION_3D]
			var pk := "%s|%d" % [nm, Animation.TYPE_POSITION_3D]
			var rest := ss.get_bone_rest(i)
			var q: Quaternion = a.rotation_track_interpolate(tracks[rk], tm) if tracks.has(rk) else rest.basis.get_rotation_quaternion()
			var p: Vector3 = a.position_track_interpolate(tracks[pk], tm) if tracks.has(pk) else rest.origin
			var x := Transform3D(Basis(q), p)
			var par := ss.get_bone_parent(i)
			g[i] = g[par] * x if par >= 0 else x
		var tg := {}
		for o in sk.get_bone_count():
			var par := sk.get_bone_parent(o)
			var pq: Quaternion = tg[par] if par >= 0 else Quaternion.IDENTITY
			tg[o] = pq * sk.get_bone_rest(o).basis.get_rotation_quaternion()
			if ot.has(o):
				var r: Array = rows.filter(func(z): return z[1] == o)[0]
				var turn: Quaternion = g[r[0]].basis.get_rotation_quaternion() * srest[r[0]].basis.get_rotation_quaternion().inverse()
				tg[o] = (turn * r[2] * trest[o].basis.get_rotation_quaternion()).normalized()
				out.rotation_track_insert_key(ot[o], tm, (pq.inverse() * tg[o]).normalized())
			if o == hips:
				var want: Vector3 = trest[o].origin + (g[pel].origin - srest[pel].origin) * ratio
				var pt: Transform3D = trest[par] if par >= 0 else Transform3D.IDENTITY
				out.position_track_insert_key(hp, tm, pt.affine_inverse() * want)
	src.free()
	return out

func _their(crew: String, clip: String, at: Vector3, yaw: float) -> Node3D:
	var n: Node3D = (load("res://assets/models/crew/%s.glb" % crew) as PackedScene).instantiate()
	add_child(n)
	n.position = at
	n.rotation.y = yaw
	var old: AnimationPlayer = find(n, "AnimationPlayer")
	if old:
		old.free()
	var sk: Skeleton3D = find(n, "Skeleton3D")
	var ap := AnimationPlayer.new()
	n.add_child(ap)
	var lib := AnimationLibrary.new()
	lib.add_animation("m", borrow(clip, sk, str(n.get_path_to(sk))))
	ap.add_animation_library("", lib)
	ap.play("m")
	if GUNS.has(clip):                              # the gun points ahead at the start of the move, then goes with the hand
		var aim: Animation = lib.get_animation("m")
		if clip == "rifle-reload":
			aim = borrow("rifle-idle", sk, str(n.get_path_to(sk)))
			lib.add_animation("aim", aim)
			ap.play("aim")
		ap.seek(0.0, true)
		var b := sk.find_bone("DEF-hand.R")
		var hold_at := BoneAttachment3D.new()
		hold_at.bone_name = "DEF-hand.R"
		sk.add_child(hold_at)
		var g := MeshInstance3D.new()
		g.mesh = GearModel.weapon(GUNS[clip])
		hold_at.add_child(g)
		var hand := sk.get_bone_global_pose(b)
		var ahead := Vector3(0, 0, 1)
		if clip.begins_with("rifle"):                # along the line from one hand to the other
			ahead = (sk.get_bone_global_pose(sk.find_bone("DEF-hand.L")).origin - hand.origin).normalized()
		var side := Vector3.UP.cross(ahead).normalized()
		g.transform = hand.affine_inverse() * Transform3D(Basis(side, ahead.cross(side), ahead), hand.origin + hand.basis.y.normalized() * 0.08)
		ap.play("m")
	ap.seek(0.0, true)                               # no flash of the rest pose
	return n

func _ours(crew: String, at: Vector3, yaw: float) -> Node3D:
	var f = F3.new()
	f.manual = true
	f.model_path = "res://assets/models/crew/%s.glb" % crew
	f.tint = Color.WHITE
	f.toon = false
	if _arg("old", "") != "":                        # as we were before 24 Dec: the older clips
		f.moves_path = ""
	add_child(f)
	f.position = at
	f.heading = yaw
	return f

# --- the show ----------------------------------------------------------------------------------------------------------

func _tag(i: int, at: Vector3, s: String) -> void:
	tags[i].text = s
	tags[i].position = cam.unproject_position(at) - Vector2(100, 0)

func _clear() -> void:
	for a in actors:
		a.queue_free()
	actors.clear()
	ours = null
	for l in tags:
		l.text = ""

func _next() -> void:
	k += 1
	t = 0.0
	if k >= steps.size():
		get_tree().quit()
		return
	_clear()
	var s: Array = steps[k]
	title.text = s[0]
	var yaw := 0.65
	match part:
		"same":
			var who: String = CREW[k % 3]
			cam.position = Vector3(0, 1.5, 6.0)
			cam.look_at(Vector3(0, 0.95, 0))
			ours = _ours(who, Vector3(-1.05, 0, 0), yaw)
			actors = [ours]
			var theirs: Array = [s[1]] if s.size() < 4 else [s[1], s[3]]
			for i in theirs.size():
				var x := 1.05 if theirs.size() == 1 else 0.0 + 1.75 * i
				actors.append(_their(who, theirs[i], Vector3(x, 0, 0), yaw))
				_tag(i + 1, Vector3(x, -0.12, 0), "MESH2MOTION: " + theirs[i])
			if theirs.size() == 2:
				ours.position.x = -1.75
			_tag(0, ours.position + Vector3(0, -0.12, 0), "OURS NOW")
			swing = 0.3
			go = s[2] if s[2] is float else 0.0
			walker = actors[1]
			if go > 0.0:
				var ap: AnimationPlayer = walker.get_children().filter(func(c): return c is AnimationPlayer)[-1]
				ap.speed_scale = go / _pace(ap.get_animation("m"), find(walker, "Skeleton3D"))
				print("PACE ", s[1], " played at x", ap.speed_scale)
			hold = 3.6
		"new":
			cam.position = Vector3(0, 1.5, 6.0)
			cam.look_at(Vector3(0, 0.95, 0))
			for i in 2:
				actors.append(_their(CREW[(k + i) % 3], s[1], Vector3(-1.0 + 2.0 * i, 0, 0), 0.8 - 1.6 * i))
			hold = 2.4
		"people":
			cam.position = Vector3(0, 1.7, 10.4)
			cam.look_at(Vector3(0, 1.0, 0))
			var mods := ["mannequin-female", "sophia", "jay", "psx-18-police", "psx-26-doctor", "psx-monster", "zombie"]
			for i in mods.size():
				var n := _glb("%s/human/variations/%s.glb" % [dir, mods[i]])
				add_child(n)
				n.position = Vector3(-3.6 + i * 1.2, 0, 0)
				var ap := AnimationPlayer.new()
				n.add_child(ap)
				var src := _glb("%s/human/animations/idle-a.glb" % dir)
				var sp: AnimationPlayer = find(src, "AnimationPlayer")
				var an: Animation = sp.get_animation(sp.get_animation_list()[0]).duplicate()
				an.loop_mode = Animation.LOOP_LINEAR
				var pre := str(n.get_path_to(find(n, "Skeleton3D")))
				for tr in an.get_track_count():
					an.track_set_path(tr, NodePath(pre + ":" + an.track_get_path(tr).get_concatenated_subnames()))
				var lib := AnimationLibrary.new()
				lib.add_animation("m", an)
				ap.add_animation_library("", lib)
				ap.play("m")
				ap.seek(0.0, true)
				src.free()
				actors.append(n)
			hold = 4.0

func _beasts() -> void:
	title.text = "Their creatures"
	cam.position = Vector3(0, 7.5, 14.0)
	cam.look_at(Vector3(0, 0.6, 0.2))
	for i in steps.size():
		var s: Array = steps[i]
		var f := "%s/%s/%s.glb" % [dir, s[1], "model" if s.size() < 4 else "variations/" + s[3]]
		var n := _glb(f)
		var clip := "%s/%s/animations/%s.glb" % [dir, s[1], s[2]]
		if n == null or not FileAccess.file_exists(clip):
			print("missing ", clip)
			continue
		var box := AABB()
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			box = box.merge((mi as MeshInstance3D).get_aabb()) if box.size != Vector3.ZERO else (mi as MeshInstance3D).get_aabb()
		var big := maxf(box.size.x, maxf(box.size.y, box.size.z))
		var h := Node3D.new()
		add_child(h)
		h.add_child(n)
		n.scale *= 2.4 / maxf(0.01, big)
		h.position = Vector3(-5.6 + (i % 5) * 2.8 + (1.4 if i > 4 else 0.0), 0.7 if s[1] in ["bird", "shark"] else 0.0, -2.6 if i < 5 else 2.4)
		h.rotation.y = 0.7
		var src := _glb(clip)
		var sp: AnimationPlayer = find(src, "AnimationPlayer")
		var an: Animation = sp.get_animation(sp.get_animation_list()[0]).duplicate()
		an.loop_mode = Animation.LOOP_LINEAR
		var pre := str(n.get_path_to(find(n, "Skeleton3D")))
		for tr in an.get_track_count():
			an.track_set_path(tr, NodePath(pre + ":" + an.track_get_path(tr).get_concatenated_subnames()))
		src.free()
		var ap := AnimationPlayer.new()
		n.add_child(ap)
		var lib := AnimationLibrary.new()
		lib.add_animation("m", an)
		ap.add_animation_library("", lib)
		ap.play("m")
		var l := Label3D.new()
		l.text = s[0]
		l.font_size = 48
		l.pixel_size = 0.006
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = h.position * Vector3(1, 0, 1) + Vector3(0, 0.35, 1.7)
		add_child(l)

## how fast the clip's planted foot goes back (m/s): the ground speed it was drawn for
func _pace(a: Animation, sk: Skeleton3D) -> float:
	var ap := AnimationPlayer.new()
	sk.get_parent().add_child(ap)
	var lib := AnimationLibrary.new()
	var c := a.duplicate()
	for i in c.get_track_count():
		c.track_set_path(i, NodePath("%s:%s" % [sk.name, c.track_get_path(i).get_concatenated_subnames()]))
	lib.add_animation("p", c)
	ap.add_animation_library("", lib)
	ap.play("p")
	var v: Array = []
	var b := sk.find_bone("DEF-toe.L")
	var last := Vector3.INF
	var low := INF
	var pts: Array = []
	for i in 61:
		ap.seek(a.length * i / 60.0, true)
		var q := sk.get_bone_global_pose(b).origin
		low = minf(low, q.y)
		pts.append(q)
	for i in 60:
		if pts[i].y < low + 0.025 and pts[i + 1].y < low + 0.025:
			v.append((pts[i].z - pts[i + 1].z) / (a.length / 60.0))
	v.sort()
	ap.free()
	return absf(v[v.size() / 2])

func _process(delta: float) -> void:
	t += delta
	if ours and go > 0.0:
		var d := Vector3(sin(0.65), 0, cos(0.65)) * go * delta
		ours.position += d
		walker.position += d
		cam.position += d
	if ours:
		var s: Array = steps[k]
		if s[2] is float:
			ours.set_ground_speed(s[2])
		elif swing > 0.0:
			swing -= delta
		elif not ours.is_busy():
			swing = 0.8
			if s[2] == "flinch":
				ours.play("flinch")
			else:
				ours.attack(StrikeClock.move(s[2], "core"))
		ours.step(delta)
	if part == "beasts" and t > 6.0:
		get_tree().quit()
	if k >= 0 and t > hold:
		_next()

# --- numbers --------------------------------------------------------------------------------------------------------------

func _check() -> void:
	var n: Node3D = (load("res://assets/models/crew/captain.glb") as PackedScene).instantiate()
	add_child(n)
	var sk: Skeleton3D = find(n, "Skeleton3D")
	print("CHECK bones matched ", range(sk.get_bone_count()).filter(func(o): return true).size())
	var bad := 0
	var fs := Array(DirAccess.get_files_at(dir + "/human/animations"))
	for f in fs:
		var a := borrow(String(f).get_basename(), sk, "s")
		if a.get_track_count() < 45 or a.length <= 0.0:
			bad += 1
			print("CHECK odd ", f, " ", a.get_track_count())
	print("CHECK converted ", fs.size(), " moves, ", bad, " odd")
	get_tree().quit()
