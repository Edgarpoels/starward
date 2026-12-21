class_name CutoutRig
extends RefCounted
## A painted figure cut into parts (head, torso, upper arm, forearm, thigh, shin, boot) and
## moved on bones, so the walk is smooth at any frame rate (no fixed frames).
## Parts live in assets/deckcrew/<key>/rig/<part>.png, drawn side-on facing LEFT.
## Pivots come from the pictures: a limb turns about the middle of its rounded top end.
## The walk is driven by distance walked: phase = distance / stride_cycle, so the standing
## foot stays put on the floor and never slides.

const PARTS := ["head", "torso", "uarm", "farm", "thigh", "shin", "boot"]
var tex := {}        # part -> Texture2D
var top := {}        # part -> pivot at the top joint (texture px)
var bot := {}        # part -> child joint at the bottom end (texture px)
var scale := 1.0     # texture px -> screen px for the wanted height
var cycle := 80.0    # screen px walked per full cycle (two steps)
var ok := false
var girth := 1.0          # this figure's width against the base figure
var tail_at := Vector2.ZERO   # where a tail joins, from the hip (part px)
var neck := Vector2.ZERO   # torso px where the head sits
var stand := 1.0           # standing height in texture px (sole to the top of the head)
var tier := 1              # weapon tier 1-8: the weapon is drawn cruder or more advanced (Buck Rogers style)

static func load_for(key: String, height: float) -> CutoutRig:
	var r := CutoutRig.new()
	r._load("res://assets/deckcrew/%s/rig" % key, height)
	return r if r.ok else null

func _load(dir: String, height: float) -> void:
	var jp := dir + "/rig.json"
	if not FileAccess.file_exists(jp):
		return
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(jp))
	for p in PARTS:
		var path := "%s/%s.png" % [dir, p]
		if not ResourceLoader.exists(path) or not j.has(p):
			return
		tex[p] = load(path)
		top[p] = Vector2(j[p]["top"][0], j[p]["top"][1])
		bot[p] = Vector2(j[p]["bot"][0], j[p]["bot"][1])
	neck = Vector2(j["torso"]["neck"][0], j["torso"]["neck"][1])
	girth = float(j.get("girth", 1.0))
	if j.has("tail") and ResourceLoader.exists(dir + "/tail.png"):
		tex["tail"] = load(dir + "/tail.png")
		top["tail"] = Vector2(j["tail"]["top"][0], j["tail"]["top"][1])
		tail_at = Vector2(j["tail"]["at"][0], j["tail"]["at"][1])
	# standing height in texture px: sole to hip, hip to neck, neck to the top of the head
	var leg := _len("thigh") + _len("shin") + _len("boot")
	stand = leg + (top["torso"].y - neck.y) + top["head"].y
	scale = height / stand
	# a full cycle covers twice the stance sweep of one foot
	var lo := INF
	var hi := -INF
	for i in 41:
		var p := 0.25 + 0.5 * i / 40.0
		var f: Vector2 = _leg(p)[2]
		lo = minf(lo, f.x)
		hi = maxf(hi, f.x)
	cycle = 2.0 * (hi - lo) * scale
	ok = true

func _len(p: String) -> float:
	return (bot[p] - top[p]).length()

static func _row_centre(img: Image, y0: int, y1: int) -> float:
	var sx := 0.0
	var n := 0
	for y in range(y0, maxi(y1, y0 + 1)):
		for x in img.get_width():
			if img.get_pixel(x, mini(y, img.get_height() - 1)).a > 0.5:
				sx += x
				n += 1
	return sx / n if n > 0 else img.get_width() * 0.5

static func _row_width(img: Image, y: int) -> float:
	var a := -1
	var b := -1
	for x in img.get_width():
		if img.get_pixel(x, y).a > 0.5:
			if a < 0:
				a = x
			b = x
	return float(b - a) if a >= 0 else img.get_width() * 0.5

# --- the walk, in degrees; p is the phase of this leg (0..1) -----------------------------
# thigh forward-most at p=0.25 (heel strike), back-most at 0.75 (toe off); swing 0.75 -> 1.25
static func thigh_deg(p: float) -> float:
	return 6.0 + 22.0 * sin(TAU * p)      # swing centred a little forward, so the legs do not trail

static func knee_deg(p: float) -> float:
	var swing := maxf(0.0, cos(TAU * (p - 0.98)))     # big bend while the leg swings through
	var load := maxf(0.0, cos(TAU * (p - 0.36) * 2.0)) if absf(p - 0.36) < 0.25 else 0.0   # small give after heel strike
	return 4.0 + 48.0 * pow(swing, 2.2) + 8.0 * load

static func boot_world_deg(p: float) -> float:
	var q := fposmod(p, 1.0)
	if q >= 0.25 and q < 0.62:
		return 0.0                                      # flat on the floor
	if q >= 0.62 and q < 0.8:
		return -26.0 * sin(PI * (q - 0.62) / 0.18)      # heel lifts, toe pushes off
	return 8.0 * sin(PI * fposmod(q - 0.8, 1.0) / 0.45)   # toe up through the swing to heel strike

## hip-relative points of one leg in texture px: [hip, knee, ankle, sole]
func _leg(p: float, amp: float = 1.0) -> Array:
	var a1 := deg_to_rad(thigh_deg(p)) * amp
	var a2 := a1 - deg_to_rad(knee_deg(p)) * amp
	var hip := Vector2.ZERO
	var knee := hip + Vector2(0, _len("thigh")).rotated(a1)
	var ankle := knee + Vector2(0, _len("shin")).rotated(a2)
	var aw := lerpf(a2, deg_to_rad(boot_world_deg(p)) * amp, 0.6)
	var sole: Vector2 = ankle + (bot["boot"] - top["boot"]).rotated(aw)
	return [hip, knee, ankle, sole, a1, a2, aw]

## draw the figure; `at` is the floor point under the hips, face -1 left / +1 right,
## phase 0..1 (pass -1 to stand)
## amp 0..1 eases the walk in and out (0 = standing pose), so starts and stops do not snap
func draw(ci: CanvasItem, at: Vector2, face: float, phase: float, amp: float = 1.0) -> void:
	var walking := phase >= 0.0
	var pn := phase if walking else 0.5      # standing: both legs straight
	var near := _leg(pn, amp) if walking else _stand_leg()
	var far := _leg(pn + 0.5, amp) if walking else _stand_leg()
	# lower the hips so the lower foot touches the floor (this is the bob)
	var low := maxf(_lowest(near), _lowest(far))
	var base := Transform2D(0.0, Vector2(-face, 1.0) * scale, 0.0, at)   # facing left = no mirror
	var hip := Vector2(0, -low)
	var lean := deg_to_rad(4.0 * amp if walking else 0.0)
	var sw := sin(TAU * pn) * amp if walking else 0.0
	# arms hang a touch forward and swing against the legs; elbows bend FORWARD, more as the
	# arm comes forward (as in the antiques-trader puppet)
	var rest := ARM_REST if walking else 3.0      # standing: arms lie along the torso
	var arm_far := deg_to_rad(rest + 19.0 * sw)
	var arm_near := deg_to_rad(rest - 19.0 * sw)
	var elb := func(a: float, fwd: float) -> float: return a + deg_to_rad((ELBOW if walking else 2.0) + 12.0 * maxf(0.0, fwd))
	var torso_rot := -lean
	var shoulder: Vector2 = hip + (bot["torso"] - top["torso"]).rotated(torso_rot)
	var neck_at: Vector2 = hip + (neck - top["torso"]).rotated(torso_rot)
	var dark := Color(0.62, 0.62, 0.66)
	# far arm, far leg, torso, head, near leg, near arm
	if tex.has("tail"):
		_part(ci, base, "tail", hip + tail_at.rotated(torso_rot), deg_to_rad(3.0 * sin(TAU * pn * 2.0 + 0.6)) if walking else 0.0, Color.WHITE)
	_limb(ci, base, shoulder, arm_far, elb.call(arm_far, sw), dark, true)
	_draw_leg(ci, base, hip, far, dark)
	_part(ci, base, "head", neck_at, torso_rot * 0.3 + (deg_to_rad(1.5) * sw if walking else 0.0), Color.WHITE)
	_part(ci, base, "torso", hip, torso_rot, Color.WHITE)
	_draw_leg(ci, base, hip, near, Color.WHITE)
	_limb(ci, base, shoulder, arm_near, elb.call(arm_near, -sw), Color.WHITE, true)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

func _stand_leg() -> Array:
	var hip := Vector2.ZERO
	var knee := Vector2(0, _len("thigh"))
	var ankle := knee + Vector2(0, _len("shin"))
	var sole: Vector2 = ankle + (bot["boot"] - top["boot"])
	return [hip, knee, ankle, sole, 0.0, 0.0, 0.0]

func _lowest(leg: Array) -> float:
	# the sole point and the toe/heel corners of the boot
	var aw: float = leg[6]
	var a: Vector2 = leg[2]
	var bs: Vector2 = tex["boot"].get_size()
	var y := 0.0
	for c in [Vector2(0, bs.y), Vector2(bs.x, bs.y)]:
		y = maxf(y, (a + (c - top["boot"]).rotated(aw)).y)
	return y

func _draw_leg(ci: CanvasItem, base: Transform2D, hip: Vector2, leg: Array, col: Color) -> void:
	_part(ci, base, "thigh", hip + leg[0], leg[4], col)
	_part(ci, base, "shin", hip + leg[1], leg[5], col)
	_part(ci, base, "boot", hip + leg[2], leg[6], col)

func _limb(ci: CanvasItem, base: Transform2D, at: Vector2, a1: float, a2: float, col: Color, _arm: bool) -> void:
	_part(ci, base, "uarm", at, a1, col)
	var elbow: Vector2 = at + (bot["uarm"] - top["uarm"]).rotated(a1)
	_part(ci, base, "farm", elbow, a2, col)

static var ARM_REST := 2.0     # degrees the upper arm hangs forward while walking
static var ELBOW := 6.0        # degrees the forearm tilts forward from the upper arm
const GIRTH := {"torso": 1.3, "uarm": 1.25, "farm": 1.2, "thigh": 1.25, "shin": 1.2, "boot": 1.1, "head": 1.05}

func _part(ci: CanvasItem, base: Transform2D, p: String, at: Vector2, rot: float, col: Color) -> void:
	# widen across the limb only (scale before the turn), so joints stay where they are
	ci.draw_set_transform_matrix(base * Transform2D(rot, Vector2(GIRTH.get(p, 1.0) * (girth if p != "head" and p != "tail" else 1.0), 1.0), 0.0, at))
	var t: Texture2D = tex[p]
	ci.draw_texture(t, -top[p], col)

# --- fight poses (FightAnim) ---------------------------------------------------------
## Draw a full pose: every joint is given in degrees (keys as in FightAnim.NEUTRAL).
## Limbs: positive = swung forward. Knees: positive = bent. Feet: angle to the floor.
## rot turns the whole body about the hips (+90 = lying on the back, -90 = face down);
## the lowest point of the body is then put on the floor, so falls land where they should.
## x, y move the body (fractions of its standing height; x > 0 forward, y < 0 = off the floor).
## weapon: "", "pistol", "rifle", "heavy", "blade", "baton", "grenade" in the near hand.
## Returns screen points: hand (near), hand_f, muzzle, head, hip, chest.
func draw_pose(ci: CanvasItem, at: Vector2, face: float, P: Dictionary, tint: Color = Color.WHITE, weapon: String = "", wcol: Color = Color(0.72, 0.76, 0.8), glow: Color = Color(0.4, 0.9, 1.0)) -> Dictionary:
	var lean := deg_to_rad(float(P.get("lean", 0.0)))
	var torso_rot := -lean
	var rot := deg_to_rad(float(P.get("rot", 0.0)))
	var hip := Vector2.ZERO
	var ln := _pose_leg(P, "n")
	var lf := _pose_leg(P, "f")
	var shoulder: Vector2 = hip + (bot["torso"] - top["torso"]).rotated(torso_rot)
	var neck_at: Vector2 = hip + (neck - top["torso"]).rotated(torso_rot)
	var head_a := torso_rot * 0.5 + deg_to_rad(float(P.get("head", 0.0)))
	var an1 := deg_to_rad(float(P.get("sh_n", 3.0))) + torso_rot
	var an2 := an1 + deg_to_rad(float(P.get("el_n", 4.0)))
	var af1 := deg_to_rad(float(P.get("sh_f", 3.0))) + torso_rot
	var af2 := af1 + deg_to_rad(float(P.get("el_f", 4.0)))
	var elb_n: Vector2 = shoulder + (bot["uarm"] - top["uarm"]).rotated(an1)
	var hand_n: Vector2 = elb_n + (bot["farm"] - top["farm"]).rotated(an2)
	var elb_f: Vector2 = shoulder + (bot["uarm"] - top["uarm"]).rotated(af1)
	var hand_f: Vector2 = elb_f + (bot["farm"] - top["farm"]).rotated(af2)
	var head_top: Vector2 = neck_at + Vector2(0, -top["head"].y).rotated(head_a)
	# which point of the turned body is lowest: that one rests on the floor
	var R := Transform2D(rot, Vector2.ZERO)
	var pts: Array = [head_top, neck_at, shoulder, hand_n, hand_f, elb_n, elb_f, hip]
	for leg in [ln, lf]:
		pts.append(leg[1])
		pts.append(leg[2])
		pts.append_array(_boot_corners(leg))
	var low := -INF
	for q in pts:
		low = maxf(low, (R * q).y)
	var hip_y := -low
	var run_w := float(P.get("run_w", 0.0))
	if run_w > 0.001 and absf(rot) < 0.2:
		# running: feet on the floor in stance, a real flight phase in between (hips highest)
		hip_y = lerpf(-low, -_run_hip(float(P.get("run_ph", 0.0)), float(P.get("bob", 1.0))), run_w)
	# x > 0 moves the body forward (rig space faces −x), x < 0 back: lunges and knock-backs
	var off := Vector2(-float(P.get("x", 0.0)) * stand, hip_y + float(P.get("y", 0.0)) * stand)
	if float(P.get("flip", 0.0)) > 0.5:
		face = -face                          # a spin: for a moment the back faces the target
	var base := Transform2D(0.0, Vector2(-face, 1.0) * scale, 0.0, at) * Transform2D(rot, off)
	var fade := clampf(float(P.get("fade", 0.0)), 0.0, 1.0)     # an Aethel blink: the body turns to light
	if fade > 0.0:
		tint = Color(tint.r + fade * 0.6, tint.g + fade * 0.5, tint.b + fade * 0.9, tint.a * (1.0 - fade * 0.85))
	var dark := Color(tint.r * 0.62, tint.g * 0.62, tint.b * 0.66, tint.a)
	if tex.has("tail"):
		_part(ci, base, "tail", hip + tail_at.rotated(torso_rot), deg_to_rad(float(P.get("tail", 0.0))), tint)
	# a far limb that swings across the body is drawn in front of it (kicks, crosses)
	var arm_front := float(P.get("arm_f_front", 0.0)) > 0.5
	var leg_front := float(P.get("leg_f_front", 0.0)) > 0.5
	# Krellid: a second, lower pair of arms (arms2 > 0.5), following the main pair a little behind
	var four := float(P.get("arms2", 0.0)) > 0.5
	var low_sh: Vector2 = hip + (shoulder - hip) * 0.7
	if four:
		var b1 := deg_to_rad(float(P.get("sh2_f", 10.0))) + torso_rot
		_limb(ci, base, low_sh, b1, b1 + deg_to_rad(float(P.get("el2_f", 40.0))), dark.darkened(0.15), true)
	if not arm_front:
		_limb(ci, base, shoulder, af1, af2, dark, true)
	if not leg_front:
		_draw_leg(ci, base, hip, lf, dark)
	_part(ci, base, "head", neck_at, head_a, tint)
	_part(ci, base, "torso", hip, torso_rot, tint)
	if leg_front:
		_draw_leg(ci, base, hip, lf, tint.darkened(0.12))
	if arm_front:
		_limb(ci, base, shoulder, af1, af2, tint.darkened(0.12), true)
	_draw_leg(ci, base, hip, ln, tint)
	if four:
		var c1 := deg_to_rad(float(P.get("sh2_n", 10.0))) + torso_rot
		_limb(ci, base, low_sh, c1, c1 + deg_to_rad(float(P.get("el2_n", 40.0))), tint.darkened(0.1), true)
	var wa := an2 + deg_to_rad(float(P.get("wr", 0.0)))
	var muzzle := hand_n
	if weapon != "":
		muzzle = _weapon(ci, base, hand_n, wa, weapon, wcol, glow)
	_limb(ci, base, shoulder, an1, an2, tint, true)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return {"hand": base * hand_n, "hand_f": base * hand_f, "muzzle": base * muzzle, "head": base * head_top,
		"hip": base * hip, "chest": base * shoulder.lerp(hip, 0.35), "dir": (base.basis_xform(Vector2(0, 1).rotated(wa))).normalized(),
		"foot_n": base * ln[3], "foot_f": base * lf[3], "face": face}

## hip height above the floor (texture px) while running at phase ph: in stance the
## planted foot decides it; in flight it follows an arc from push-off to the next landing
func _run_hip(ph: float, bob: float) -> float:
	var pn := fposmod(ph, 1.0)
	var pf := fposmod(ph + 0.5, 1.0)
	var st: float = FightAnim.RUN_STANCE
	if pn < st:
		return _leg_depth(FightAnim.run_leg(pn))
	if pf < st:
		return _leg_depth(FightAnim.run_leg(pf))
	var f := (pn - st) / (0.5 - st) if pn < 0.5 else (pf - st) / (0.5 - st)
	var h0 := _leg_depth(FightAnim.run_leg(st))
	var h1 := _leg_depth(FightAnim.run_leg(0.0))
	return lerpf(h0, h1, f) + 0.035 * stand * bob * 4.0 * f * (1.0 - f)

func _leg_depth(lp: Array) -> float:
	var leg := _pose_leg({"hip_n": lp[0], "kn_n": lp[1], "ank_n": lp[2]}, "n")
	var y: float = leg[3].y
	for q in _boot_corners(leg):
		y = maxf(y, q.y)
	return y

## screen px moved in one full running cycle, so the planted foot never slides:
## during stance the foot sweeps back exactly as far as the body moves forward
func run_cycle() -> float:
	var st: float = FightAnim.RUN_STANCE
	var a := _pose_leg({"hip_n": FightAnim.run_leg(0.0)[0], "kn_n": FightAnim.run_leg(0.0)[1], "ank_n": FightAnim.run_leg(0.0)[2]}, "n")
	var b := _pose_leg({"hip_n": FightAnim.run_leg(st)[0], "kn_n": FightAnim.run_leg(st)[1], "ank_n": FightAnim.run_leg(st)[2]}, "n")
	var sweep: float = absf(a[3].x - b[3].x)
	return sweep / st * scale

func _pose_leg(P: Dictionary, s: String) -> Array:
	var a1 := deg_to_rad(float(P.get("hip_" + s, 0.0)))
	var a2 := a1 - deg_to_rad(float(P.get("kn_" + s, 4.0)))
	var aw := deg_to_rad(float(P.get("ank_" + s, 0.0)))
	var knee := Vector2(0, _len("thigh")).rotated(a1)
	var ankle := knee + Vector2(0, _len("shin")).rotated(a2)
	var sole: Vector2 = ankle + (bot["boot"] - top["boot"]).rotated(aw)
	return [Vector2.ZERO, knee, ankle, sole, a1, a2, aw]

func _boot_corners(leg: Array) -> Array:
	var bs: Vector2 = tex["boot"].get_size()
	var a: Vector2 = leg[2]
	var aw: float = leg[6]
	return [a + (Vector2(0, bs.y) - top["boot"]).rotated(aw), a + (Vector2(bs.x, bs.y) - top["boot"]).rotated(aw)]

## A hand weapon, drawn in the hand's frame: +y runs along the weapon. Returns the tip.
func _weapon(ci: CanvasItem, base: Transform2D, hand: Vector2, a: float, kind: String, col: Color, glow: Color) -> Vector2:
	ci.draw_set_transform_matrix(base * Transform2D(a, hand))
	var u := stand / 100.0           # 1 unit = 1 % of standing height
	var dk := col.darkened(0.45)
	var tip := Vector2.ZERO
	var tr := clampi(tier, 1, 8)
	var now := Time.get_ticks_msec() / 1000.0
	match kind:
		"pistol":
			# 1 chemical revolver · 2 coil gun · 3 laser lens · 4 maser horn · 5+ energy pistol with a power cell
			var L := 10.0 + 0.5 * tr
			ci.draw_rect(Rect2(-1.6 * u, -1.0 * u, 3.2 * u, L * u), dk)              # body along the forearm
			ci.draw_rect(Rect2(1.2 * u, 1.0 * u, 3.5 * u, 2.4 * u), dk)               # grip
			if tr == 1:
				ci.draw_circle(Vector2(0, 2.5 * u), 2.2 * u, col.darkened(0.2))         # the cylinder
				ci.draw_rect(Rect2(-0.8 * u, (L - 1.0) * u, 1.6 * u, 3.0 * u), col)
			else:
				ci.draw_rect(Rect2(-1.0 * u, (L - 1.0) * u, 2.0 * u, 3.0 * u), col)
			if tr == 2:
				for i in 3:                                                                # magnetic coils
					ci.draw_rect(Rect2(-2.0 * u, (4.0 + 2.2 * i) * u, 4.0 * u, 0.9 * u), glow)
			if tr == 4:
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.0 * u, (L + 1.0) * u), Vector2(1.0 * u, (L + 1.0) * u), Vector2(2.6 * u, (L + 3.2) * u), Vector2(-2.6 * u, (L + 3.2) * u)]), col)
			if tr >= 5:
				ci.draw_rect(Rect2(-2.2 * u, 3.0 * u, 4.4 * u, 3.4 * u), Color(glow, 0.9))  # power cell
				ci.draw_rect(Rect2(-1.2 * u, 3.6 * u, 2.4 * u, 2.2 * u), Color(1, 1, 1, 0.8))
			if tr >= 3:
				ci.draw_circle(Vector2(0, (L + 2.0) * u), (0.9 + 0.12 * tr) * u, glow)
			if tr >= 7:
				ci.draw_circle(Vector2(0, (L + 2.0) * u), (1.6 + 0.4 * sin(now * 9.0)) * u, Color(glow, 0.35))
			tip = Vector2(0, (L + 2.5) * u)
		"rifle", "heavy":
			var L := (30.0 if kind == "rifle" else 34.0) + 0.6 * (tr - 1)
			var w := 1.8 if kind == "rifle" else 3.0
			ci.draw_rect(Rect2(-w * u, -9.0 * u, 2.0 * w * u, (L + 9.0) * u), dk)     # stock to muzzle
			ci.draw_rect(Rect2(-w * 0.6 * u, (L - 2.0) * u, w * 1.2 * u, 4.0 * u), col)
			ci.draw_rect(Rect2(w * u, 2.0 * u, 3.0 * u, 2.6 * u), dk)                 # grip
			ci.draw_rect(Rect2(-w * u - 2.0 * u, 8.0 * u, 2.0 * u, 7.0 * u), col)     # sight rail
			if tr == 1:
				ci.draw_rect(Rect2(w * u, 6.0 * u, 2.4 * u, 5.0 * u), dk.darkened(0.2))   # box magazine
			if tr == 2:
				for i in 5:
					ci.draw_rect(Rect2(-(w + 0.6) * u, (12.0 + 3.0 * i) * u, (2.0 * w + 1.2) * u, 1.0 * u), glow)
			if tr >= 3:
				ci.draw_line(Vector2(0, 10.0 * u), Vector2(0, (L - 3.0) * u), glow, (0.5 + 0.12 * tr) * u)
			if tr >= 5:
				ci.draw_rect(Rect2(w * u, 5.0 * u, 3.0 * u, 6.0 * u), Color(glow, 0.9))       # power cell
				ci.draw_line(Vector2(0, 10.0 * u), Vector2(0, (L - 3.0) * u), Color(glow, 0.3), (2.0 + 0.3 * tr) * u)
			if tr >= 7:
				ci.draw_circle(Vector2(0, (L + 1.0) * u), (1.8 + 0.5 * sin(now * 8.0)) * u, Color(glow, 0.5))
			tip = Vector2(0, (L + 2.0) * u)
		"blade":
			# 1 steel knife · 2 vibro (buzzing ghost) · 3 mono-edge · 4 hot edge · 5 plasma sheath
			# 6 ion arcs · 7 fusion core · 8 gravity: dark core, ring and motes
			var L := 26.0 + 1.3 * (tr - 1)
			var gw := 3.2 + 0.25 * tr
			ci.draw_rect(Rect2(-1.2 * u, -5.0 * u, 2.4 * u, 7.0 * u), dk)             # hilt
			ci.draw_rect(Rect2(-gw * u, 1.6 * u, 2.0 * gw * u, 1.4 * u), col)           # guard
			if tr >= 5:
				ci.draw_circle(Vector2(0, 2.4 * u), 1.6 * u, glow)                        # emitter
			var bl := PackedVector2Array([Vector2(-1.4 * u, 3.0 * u), Vector2(1.4 * u, 3.0 * u), Vector2(0.9 * u, (L - 4.0) * u), Vector2(0, L * u), Vector2(-0.9 * u, (L - 4.0) * u)])
			if tr >= 5:
				var sh := PackedVector2Array([Vector2(-2.6 * u, 3.0 * u), Vector2(2.6 * u, 3.0 * u), Vector2(2.0 * u, (L - 3.0) * u), Vector2(0, (L + 2.0) * u), Vector2(-2.0 * u, (L - 3.0) * u)])
				ci.draw_colored_polygon(sh, Color(glow, 0.28 + 0.05 * sin(now * 12.0)))    # energy sheath
			if tr == 2:
				var j := 0.5 * u * sin(now * 90.0)
				ci.draw_set_transform_matrix(base * Transform2D(a, hand + Vector2(j, 0).rotated(a)))
				ci.draw_colored_polygon(bl, Color(col, 0.35))                              # buzzing ghost
				ci.draw_set_transform_matrix(base * Transform2D(a, hand))
			var bcol := col.lightened(0.25)
			if tr == 1:
				bcol = col.darkened(0.1)
			elif tr == 8:
				bcol = Color(0.12, 0.08, 0.2)
			elif tr >= 7:
				bcol = col.lerp(Color.WHITE, 0.6)
			ci.draw_colored_polygon(bl, bcol)
			if tr >= 2:
				ci.draw_line(Vector2(0.6 * u, 4.0 * u), Vector2(0.4 * u, (L - 3.0) * u), glow, (0.4 + 0.1 * tr) * u)
			if tr == 4:
				ci.draw_line(Vector2(1.0 * u, 4.0 * u), Vector2(0.6 * u, (L - 3.0) * u), Color(1.0, 0.55, 0.2, 0.8), 0.6 * u)
			if tr == 6:
				for i in 3:                                                                 # ion arcs crawl along it
					var y0 := (6.0 + fposmod(now * 40.0 + i * 8.0, L - 8.0)) * u
					ci.draw_line(Vector2(-2.2 * u, y0), Vector2(2.2 * u, y0 + 1.5 * u), Color(glow.lightened(0.4), 0.9), 0.5 * u)
			if tr == 8:
				ci.draw_line(Vector2(0, 4.0 * u), Vector2(0, (L - 2.0) * u), glow, 0.8 * u)
				ci.draw_arc(Vector2(0, L * 0.55 * u), (4.0 + 0.6 * sin(now * 5.0)) * u, 0.0, TAU, 20, Color(glow, 0.6), 0.6 * u)
				for i in 3:
					var an := now * 4.0 + i * TAU / 3.0
					ci.draw_circle(Vector2(cos(an) * 3.5 * u, L * 0.55 * u + sin(an) * 6.0 * u), 0.6 * u, glow)
			tip = Vector2(0, L * u)
		"baton":
			ci.draw_rect(Rect2(-1.3 * u, -4.0 * u, 2.6 * u, 26.0 * u), dk)
			if tr == 1:
				ci.draw_rect(Rect2(-1.5 * u, 19.0 * u, 3.0 * u, 4.0 * u), col)          # plain steel cap
			else:
				ci.draw_rect(Rect2(-1.5 * u, 19.0 * u, 3.0 * u, 4.0 * u), glow)
			if tr >= 5:
				ci.draw_circle(Vector2(0, 22.0 * u), (2.4 + 0.2 * tr) * u, Color(glow, 0.35))
			if tr >= 6:
				for i in 2:
					var an := now * 30.0 + i * PI
					ci.draw_line(Vector2(0, 22.0 * u), Vector2(cos(an) * 4.0 * u, 22.0 * u + sin(an) * 4.0 * u), glow.lightened(0.4), 0.5 * u)
			tip = Vector2(0, 23.0 * u)
		"grenade":
			ci.draw_circle(Vector2(0, 2.0 * u), 2.6 * u, dk)
			ci.draw_circle(Vector2(0, 2.0 * u), 1.0 * u, glow)
			tip = Vector2(0, 2.0 * u)
	return hand + tip.rotated(a)
