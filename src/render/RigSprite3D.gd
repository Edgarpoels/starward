class_name RigSprite3D
extends Node3D
## One fighter in the 3D close fight, drawn the HD-2D way (Octopath-style): the painted
## bone rig (CutoutRig + FightAnim) is drawn into its own small 2D viewport every frame,
## and that picture stands upright in the 3D room on a Sprite3D that always faces the
## camera. The fight rules (CloseCombat) say what the person is doing; this turns that
## into moves: walking or running between rooms, shooting, combos, flinching when hit,
## falling when down, getting up, working a console, fighting fires.

const VP_W := 200
const VP_H := 230
const FIG_H := 150.0            # figure height in viewport pixels
const BODY_M := 2.2             # how tall the figure stands in the room (a little over life size, so fights read)
const FEET_Y := 18.0            # viewport pixels from the bottom edge to the feet
const Gear = preload("res://src/sim/Gear.gd")
const CASTE_OF := {"captain": "aurel", "Navigation": "cerul", "Engineering": "ochre", "Science": "verd",
	"Medicine": "alba", "Communications": "viola"}

var vp: SubViewport
var canvas: Node2D
var spr: Sprite3D
var rig: CutoutRig
var anim: FightAnim
var face := 1.0
var weapon := ""
var tier := 1
var tint := Color.WHITE
var last_hp := 100.0
var incoming := ""               # the move an attacker is throwing at this fighter (set by the view)
var beam := 1.0                  # teleport: 1 whole, 0 gone; the figure shows from the feet up to this share
var beam_k := 1.0                # the viewport scale (0.7 on phones), for the mask
var beam_mat: ShaderMaterial     # hides the figure above the build line while it beams
const BEAM_CUT := preload("res://src/render/beam_cut.gdshader")
var edge: Node2D                 # the glowing build line and sparks over the figure
var struck := false              # started a blow this frame (the view makes the foe wait their turn)
var foe_hurt := false            # the foe is under 40 health: finishers allowed (set by the view)
var slide := 0.0                 # px: where a knock-back or lunge left the body, easing back to the spot
var last_x := 0.0
var last_clip := ""
var last_pos := Vector3.ZERO
var atk_t := 0.0
var was_down := false
var race := "human"
var team := 0
var flash := 0.0                # hit flash: white for two frames, then a warm tint
var shots := 0                  # shots fired since the view last looked (it draws the bolts)
var felled := false             # set the frame this fighter is knocked down; the view clears it
var fx: Array = []              # muzzle flashes and sparks in this fighter's picture: {kind, life}
var trail: Array = []           # swing smear: [root, tip] of the striking point over the last frames
var pts: Dictionary = {}        # where the hand, muzzle and feet were last drawn
var turn: Array = []            # painted turnaround stills (dir0 front .. dir4 back), if any
var view := ""                  # "" side view (the rig), "front" or "back" while walking up or down the screen
var body_m := BODY_M             # how tall this figure stands (m); set before setup() to change it

## the painted rig for a crew member, or "" when that body has none yet
static func key_for(m: Dictionary) -> String:
	var r: String = m["race"]
	var sx: String = String(m.get("sex", "x"))
	if not sx in ["f", "m", "x"]:
		sx = "x"
	var key := ""
	match r:
		"human", "terran", "sol":
			# the uniform colour of their post, as on the station deck (enemies: by name)
			var castes := ["alba", "cerul", "ochre", "verd", "viola"]
			var caste: String = CASTE_OF.get(String(m.get("role", "")), castes[absi(String(m["name"]).hash()) % castes.size()])
			key = "human_%s_%s" % [caste, sx]
		"aethel", "krellid", "oort", "sylvari", "vaurak": key = r + "_" + sx
	if key != "" and FileAccess.file_exists("res://assets/deckcrew/%s/rig/rig.json" % key):
		return key
	return ""

func setup(m: Dictionary, key: String) -> void:
	race = "human" if String(m["race"]) in ["terran", "sol"] else String(m["race"])
	team = int(m["team"])
	rig = CutoutRig.load_for(key, FIG_H)
	for d in 8:
		var tp := "res://assets/deckcrew/%s/dir%d.png" % [key, d]
		turn.append(load(tp) if ResourceLoader.exists(tp) else null)
	anim = FightAnim.new(race, float(m["name"].hash() % 100) * 0.1)
	anim.play("guard")
	face = 1.0 if team == 0 else -1.0
	# own colours: our crew warm and clean, theirs a little cold and red
	tint = Color(1, 1, 1).lerp(Color(m["col"]), 0.12) if team == 0 else Color(1.0, 0.86, 0.84)
	# phones and the web draw each fighter's picture at 70 %: many small viewports add up
	var k := 0.7 if (OS.has_feature("web") or OS.has_feature("mobile")) else 1.0
	vp = SubViewport.new()
	vp.size = Vector2i(int(VP_W * k), int(VP_H * k))
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	canvas = Node2D.new()
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	canvas.draw.connect(_paint)
	canvas.scale = Vector2(k, k)
	# teleport: a small shader hides the part of the figure not yet built (feet up)
	beam_k = k
	beam_mat = ShaderMaterial.new()
	beam_mat.shader = BEAM_CUT
	canvas.material = beam_mat
	vp.add_child(canvas)
	edge = Node2D.new()
	edge.draw.connect(_paint_edge)
	vp.add_child(edge)
	spr = Sprite3D.new()
	spr.texture = vp.get_texture()
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spr.pixel_size = body_m / (FIG_H * k)
	spr.offset = Vector2(0, (VP_H * 0.5 - FEET_Y) * k)
	spr.shaded = false
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(spr)
	last_hp = float(m["hp"])

func _weapon_for(m: Dictionary, gun: bool) -> String:
	var g: Dictionary = m.get("gear", {})
	var id := String(g.get("gun", "")) if gun else String(g.get("hand", ""))
	var ft := Gear.family_of(id)
	tier = int(ft[1]) if not ft.is_empty() else 1
	var fam: String = ft[0] if not ft.is_empty() else ""
	match fam:
		"pistol", "arc": return "pistol"
		"rifle": return "rifle"
		"heavy": return "heavy"
		"blade": return "blade"
		"baton": return "baton"
	return ""

## called every frame by the 3D view. pos = feet in the room; cam = the ship's camera
func step(m: Dictionary, delta: float, pos: Vector3, cam: Camera3D) -> void:
	var moved_m := Vector2(pos.x - last_pos.x, pos.z - last_pos.z).length()
	if moved_m > 3.0:
		moved_m = 0.0                       # a jump (boarding pod): no steps for that
	last_pos = pos
	position = pos
	# face left or right on screen, from the way they face in the room
	var fw: Vector2 = m.get("face", Vector2(1, 0))
	var f3 := Vector3(fw.x, 0, fw.y)
	var sx := f3.dot(cam.global_transform.basis.x)
	if absf(sx) > 0.2:
		face = signf(sx)
	# walking mostly towards or away from the camera: show the painted front or back
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	var sz := f3.dot(fwd.normalized())
	var walking_now := not (m.get("path", []) as Array).is_empty()
	view = ""
	if walking_now and absf(sz) > 0.75 and turn.size() > 4 and turn[0] != null and turn[4] != null:
		view = "back" if sz > 0.0 else "front"
	var hp: float = m["hp"]
	var act: String = m.get("act", "")
	var walking := not (m.get("path", []) as Array).is_empty() or float(m.get("fly", 0.0)) > 0.0 or String(m.get("act", "")) == "close_in"
	# down: fall, lie still, get up when back on their feet
	var down := hp <= 0.0 or float(m.get("down", 0.0)) > 0.0
	# given up: kneel with hands up and do nothing else
	if bool(m.get("yield", false)) and not down:
		view = ""
		if anim.clip != "surrender":
			weapon = ""
			anim.play("surrender")
		anim.move_to = 0.0
		for ev in anim.step(delta, 0.0, rig.cycle, rig.run_cycle()):
			pass
		last_hp = hp
		canvas.queue_redraw()
		return
	if down:
		if not anim.clip in ["knockdown", "out", "die"]:
			anim.play("knockdown")
			felled = true                     # the view may cut to a short finisher cam
		was_down = true
		anim.move_to = 0.0
	elif was_down:
		was_down = false
		anim.play("getup", "guard")
	elif walking:
		anim.move_to = 1.0 if String(m.get("act", "")) == "close_in" else 2.0    # crew cross rooms at a run; close in at a walk
		if m.has("spd"):
			# scenes with ramped movement (Locomotion): the cycle follows the real speed, walk below 2 m/s
			anim.move_to = 2.0 if float(m["spd"]) > 2.0 else (1.0 if float(m["spd"]) > 0.05 else 0.0)
		if String(m.get("act", "")) != "close_in":
			weapon = ""
		if anim.busy():
			anim.play("guard")
	else:
		anim.move_to = 0.0
		atk_t -= delta
		_act(m, act)
	# hit reactions: a sharp drop in health flinches or staggers them
	if hp < last_hp - 1.0:
		flash = 0.1
	if not down and hp < last_hp - 4.0 and not anim.clip in ["knockdown", "getup"]:
		var big := last_hp - hp > 12.0
		anim.freeze(0.09 if big else 0.05)          # hit-stop
		if String(m.get("stance", "")) == "guard" and not big and not anim.busy():
			anim.play("parry", "block")           # guarding: the forearms take it
		elif not anim.busy() or big:
			# react to the move that landed (a jab snaps the head, a knee folds the body); guns and
			# unknown blows: vary it, stagger or fold for a heavy one
			var cd2: Dictionary = FightAnim._clips().get(incoming, {})
			var re := ""
			if cd2.has("pow"):
				re = FightAnim.react_for(incoming, mini(int(cd2["pow"]) + (1 if big else 0), 2), false)
			else:
				var small := "hit_head" if (int(Time.get_ticks_msec() / 97) % 2) == 0 else "hit_body"
				re = ("stagger" if randf() < 0.5 else "hit_fold") if big else small
			if re == "knockdown":
				re = "stagger"                       # they only fall when the fight rules put them down
			anim.play(re, "guard")
	last_hp = hp
	var px_per_m := FIG_H / body_m
	# a move that shifted the body (stagger, lunge) ends: keep it there and ease back, no snap
	if anim.clip != last_clip:
		slide += last_x * rig.stand * rig.scale * face
		anim.pose["x"] = 0.0
		last_clip = anim.clip
	slide *= exp(-delta * 3.0)
	last_x = float(anim.pose.get("x", 0.0))
	for ev in anim.step(delta, moved_m * px_per_m, rig.cycle, rig.run_cycle()):
		if ev == "fire":
			fx.append({"kind": "flash", "life": 0.07})
			shots += 1
			Sound.play("gun_t%d" % clampi(tier, 1, 8), -14.0)
		elif ev == "hit":
			fx.append({"kind": "spark", "life": 0.22, "p": _strike_point()})
			if weapon in ["blade", "baton"]:
				Sound.play("swish", -16.0)
		elif ev == "parry" and pts.has("hand"):
			Sound.play("clang", -14.0)
			fx.append({"kind": "spark", "life": 0.22, "p": (pts["hand"] + pts.get("hand_f", pts["hand"])) * 0.5 + Vector2(face * 8.0, 0)})
	for e in fx:
		e["life"] = float(e["life"]) - delta
	fx = fx.filter(func(e): return float(e["life"]) > 0.0)
	canvas.queue_redraw()
	var feet_v := (VP_H - FEET_Y) / float(VP_H)
	beam_mat.set_shader_parameter("cut_v", -1.0 if beam >= 0.999 else feet_v - (FIG_H * 1.2 / float(VP_H)) * clampf(beam, 0.0, 1.0))
	edge.queue_redraw()

func _act(m: Dictionary, act: String) -> void:
	var st: Dictionary = m.get("st", {})
	match act:
		"fight", "sabotage":
			var gun: bool = bool(m["gun_on"]) if m.has("gun_on") and act == "fight" else (String(st.get("gun", "")) != "" and act == "fight" and randf() < 0.6)
			if atk_t <= 0.0 and not anim.busy():
				if gun:
					weapon = _weapon_for(m, true)
					if weapon == "":
						weapon = "pistol"
					var long_gun: bool = weapon in ["rifle", "heavy"]
					var kn := "_kneel" if String(m.get("stance", "")) == "guard" else ""
					anim.play(("burst" if long_gun else "shoot") + kn, ("aim_rifle" if long_gun else "aim") + kn)
					atk_t = randf_range(1.2, 2.0) / float(anim.prof["tempo"])
				else:
					# a readable exchange, not a flurry (FTL): one or two blows, then the other side answers.
					# The full string (with its finisher) only when the foe is already hurt.
					weapon = _weapon_for(m, false)
					var chn: Array = FightAnim.COMBOS[_string_for(weapon)]
					if not foe_hurt:
						chn = chn.slice(0, 1 if randf() < 0.6 else mini(2, chn.size()))
					anim.play_chain(chn)
					struck = true
					atk_t = randf_range(2.2, 3.4) / float(anim.prof["tempo"])
		"grapple":
			if atk_t <= 0.0 and not anim.busy():
				weapon = ""
				anim.play_chain(FightAnim.COMBOS["clinch"])
				atk_t = 2.0
		"held":
			if not anim.busy() and anim.clip != "block":
				anim.play("block")
		"fire":
			weapon = ""
			if anim.clip != "spray":
				anim.play("spray")               # sweeping the extinguisher over the flames
			if randf() < 0.5:
				fx.append({"kind": "mist", "life": 0.35})
		"fix":
			weapon = ""
			if anim.clip != "weld":
				anim.play("weld")                # kneeling at the panel with a welder
			if randf() < 0.25:
				fx.append({"kind": "weld", "life": 0.12})
		"station", "heal":
			weapon = ""
			if act == "station" and anim.clip != "console" and not anim.busy():
				anim.play("console")
		_:
			if not anim.busy() and not anim.clip in ["idle", "guard", "fists"]:
				anim.play("idle")

## which combo strings each race likes (research: never repeat the same string twice)
func _string_for(w: String) -> String:
	if w in ["blade", "baton"]:
		return ["sword", "sword", "sword_rise", "sword_spin", "sword_heavy"][randi() % 5]
	match race:
		"krellid": return ["krellid", "clinch", "krellid"][randi() % 3]
		"vaurak": return ["vaurak", "kicker", "clinch"][randi() % 3]
		"sylvari": return ["sylvari", "spinner"][randi() % 2]
		"aethel": return ["aethel", "boxer"][randi() % 2]
		"oort": return ["oort", "boxer"][randi() % 2]
	return ["boxer", "kicker", "spinner"][randi() % 3]

## where a blow lands: the blade tip, the kicking foot or the striking fist
func _strike_point() -> Vector2:
	if pts.is_empty():
		return Vector2(VP_W * 0.5, VP_H * 0.5)
	if weapon in ["blade", "baton"]:
		return pts["muzzle"]
	if anim.clip in ["roundhouse", "teep", "spin_kick", "sweep", "knee"]:
		return pts["foot_f"]
	return pts["hand_f"] if anim.clip in ["cross", "uppercut"] else pts["hand"]

## the build line: a bright scan line where the figure is being made, with sparks around it
func _paint_edge() -> void:
	if beam >= 0.999 or beam <= 0.001:
		return
	var feet := (VP_H - FEET_Y) * beam_k
	var y := feet - FIG_H * 1.2 * beam_k * beam
	var cx := VP_W * 0.5 * beam_k
	var w := 34.0 * beam_k
	var col := Color(0.55, 0.95, 1.0)
	edge.draw_rect(Rect2(cx - w, y - 1.5, w * 2.0, 3.0), Color(col, 0.9))
	edge.draw_rect(Rect2(cx - w * 1.2, y - 5.0, w * 2.4, 10.0), Color(col, 0.25))
	for j in 3:                                            # faint lines below: the figure still settling
		edge.draw_line(Vector2(cx - w * 0.8, y + 6.0 + j * 7.0), Vector2(cx + w * 0.8, y + 6.0 + j * 7.0), Color(col, 0.25 - j * 0.07), 1.0)
	for j in 10:
		var a := randf() * TAU
		var r := randf_range(4.0, w * 1.1)
		edge.draw_circle(Vector2(cx + cos(a) * r, y + sin(a) * 6.0 - randf() * 10.0), randf_range(0.8, 1.8), Color(0.85, 1.0, 1.0, randf_range(0.4, 0.9)))

## Swing smears (as in the test bench): the striking point's last few positions as a fading fan
## while it moves fast. Blades draw a full fan from the hand; fists and feet a tapering streak.
func _smear(glow: Color) -> void:
	var cd: Dictionary = FightAnim._clips().get(anim.clip, {})
	if not cd.has("pow") or not pts.has("hand"):
		trail.clear()
		return
	var blade := weapon in ["blade", "baton"]
	var tip: Vector2 = _strike_point()
	var root: Vector2 = pts["hand"] if blade else tip
	trail.push_front([root, tip])
	while trail.size() > 6:
		trail.pop_back()
	if trail.size() < 2 or (anim.hold > 0.0 and not blade):
		return
	if (trail[0][1] - trail[1][1]).length() < 4.0:
		return
	var col := Color(0.75, 0.95, 1.0) if blade else Color(1.0, 0.95, 0.8)
	if tier >= 4:
		col = glow
	for i in trail.size() - 1:
		var a: Array = trail[i]
		var b: Array = trail[i + 1]
		var al := 0.55 * (1.0 - float(i) / trail.size())
		if blade:
			canvas.draw_primitive(PackedVector2Array([a[0], a[1], b[1], b[0]]), PackedColorArray([Color(col, al * 0.6), Color(col, al * 0.6), Color(col, al * 0.6), Color(col, al * 0.6)]), PackedVector2Array())
			canvas.draw_line(a[1], b[1], Color(1, 1, 1, al), 2.0)
		else:
			canvas.draw_line(a[1], b[1], Color(col, al), 6.0 * (1.0 - float(i) / trail.size()) + 1.0)

func _paint() -> void:
	if rig == null:
		return
	var at := Vector2(VP_W * 0.5 + clampf(slide, -VP_W * 0.3, VP_W * 0.3), VP_H - FEET_Y)
	canvas.draw_set_transform(at + Vector2(0, 1), 0.0, Vector2(1.0, 0.25))
	canvas.draw_circle(Vector2.ZERO, FIG_H * 0.2, Color(0, 0, 0, 0.35))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if view != "":
		# front or back: the painted turnaround, bobbing with the step and swaying a little
		var tex: Texture2D = turn[0] if view == "front" else turn[4]
		var h := FIG_H * (1.0 - 0.02 * absf(sin(TAU * anim.phase * 2.0)))
		var w := h * tex.get_width() / float(tex.get_height())
		var sway := 2.0 * sin(TAU * anim.phase)
		canvas.draw_set_transform(at + Vector2(sway, 0), deg_to_rad(1.5) * sin(TAU * anim.phase), Vector2.ONE)
		canvas.draw_texture_rect(tex, Rect2(-w * 0.5, -h, w, h), false, tint)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var tn := tint
	if flash > 0.0:
		flash -= get_process_delta_time()
		tn = Color(2.4, 2.4, 2.4) if flash > 0.067 else Color(1.5, 1.15, 1.0)
	var glow: Color = FightAnim.TIER_COL[tier - 1]
	var steel := Color(0.72, 0.76, 0.8).lerp(Color(0.92, 0.95, 1.0), clampf((tier - 1) / 3.0, 0.0, 1.0))
	if tier >= 5:
		steel = steel.lerp(glow, 0.45)
	rig.tier = tier
	pts = rig.draw_pose(canvas, at, face, anim.pose, tn, weapon, steel, glow)
	_smear(glow)
	# telegraph (research: readable auto-fights): a heavy blow shows a red "!" while it winds up
	var cd: Dictionary = FightAnim._clips().get(anim.clip, {})
	if int(cd.get("pow", 0)) >= 3 and not anim.evs.is_empty() and anim.t < float(anim.evs[0][0]) and pts.has("head"):
		var hp2: Vector2 = pts["head"] + Vector2(0, -18)
		var pulse := 0.75 + 0.25 * sin(anim.clock * 20.0)
		canvas.draw_circle(hp2, 9.0 * pulse, Color(0.85, 0.12, 0.1, 0.9))
		canvas.draw_rect(Rect2(hp2 + Vector2(-1.5, -6), Vector2(3, 7)), Color.WHITE)
		canvas.draw_rect(Rect2(hp2 + Vector2(-1.5, 3), Vector2(3, 3)), Color.WHITE)
	for e in fx:
		var k: float = float(e["life"])
		if e["kind"] == "flash" and pts.has("muzzle"):
			var mz: Vector2 = pts["muzzle"]
			canvas.draw_circle(mz, 10.0 * k / 0.07 + 3.0, Color(glow.lerp(Color(1.0, 0.9, 0.5), 0.5), 0.85))
			canvas.draw_circle(mz, 4.0, Color.WHITE)
		elif e["kind"] == "weld" and pts.has("hand"):
			var wp: Vector2 = pts["hand"] + Vector2(face * 6.0, 4.0)
			canvas.draw_circle(wp, 3.0, Color(1.0, 1.0, 0.85))
			for j in 5:
				var a2 := randf() * TAU
				canvas.draw_line(wp, wp + Vector2(cos(a2), sin(a2) + 0.6) * randf_range(5.0, 12.0), Color(1.0, 0.8, 0.3, 0.9), 1.2)
		elif e["kind"] == "mist" and pts.has("hand"):
			var mp: Vector2 = pts["hand"]
			var k2: float = float(e["life"]) / 0.35
			for j in 4:
				var off := Vector2(face * (14.0 + (1.0 - k2) * 40.0 + j * 6.0), (j - 1.5) * 5.0 * (1.2 - k2))
				canvas.draw_circle(mp + off, 4.0 + (1.0 - k2) * 8.0, Color(0.92, 0.95, 1.0, 0.35 * k2))
		elif e["kind"] == "spark":
			var sp: Vector2 = e["p"]
			for j in 8:
				var a := j * 0.8 + 0.3
				var r := (1.0 - k / 0.22) * 22.0 + 4.0
				canvas.draw_line(sp + Vector2(cos(a), sin(a)) * r * 0.5, sp + Vector2(cos(a), sin(a)) * r, Color(1.0, 0.85, 0.4, k / 0.22), 2.0)
