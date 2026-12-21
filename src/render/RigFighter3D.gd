extends "res://src/render/RigSprite3D.gd"
## A painted, rigged fighter (RigSprite3D: CutoutRig + FightAnim drawn HD-2D) for the boarding
## RTS and the ruins, with the same small interface the scenes used for the pixel sprites:
## react / hit_later / chest / muzzle, shots, strikes, blows, felled, y_stretch, tint.
##
## FighterSprites.make() picks this for every body that has a painted rig in assets/deckcrew
## and falls back to the pixel sprite for bodies without one (ruin guardians, swarmers).
## The art in assets/deckcrew is only read, never changed.

const FIG_M := 1.9               # one figure height for both modes: just under the 2 m tile
const TURN_S := 0.14             # turning round: the figure narrows to its edge and opens the other way

var face3 := Vector3(1, 0, 0)    # the way they face in the room (eased, for muzzles and arcs)
var y_stretch := 1.0             # the views stretch upright figures a little against the steep camera
var selected := false
var strikes: Array = []          # blows that landed since the view last looked: {power, side, big}
var blows: Array = []            # world points where something hit this figure: sparks
var knock := Vector3.ZERO        # knock-back in the room, easing back to the spot
var pending_hit := -1.0
var pending_dir := Vector3.ZERO
var pending_pow := 0.3
var base_tint := Color.WHITE     # the team colouring from setup; the view's room light multiplies it
var _room := Color.WHITE
var _tint_out := Color.WHITE
var shown_face := 0.0            # the side being drawn (0 until the first frame)
var turn_t := 0.0                # time left in a turn
var turn_to := 1.0
var cam_ref: Camera3D

func setup_fighter(m: Dictionary, key: String) -> void:
	body_m = FIG_M
	setup(m, key)
	base_tint = tint
	_tint_out = tint
	face3 = Vector3(Vector2(m.get("face", Vector2(1, 0))).x, 0, Vector2(m.get("face", Vector2(1, 0))).y)
	atk_t = 0.4 + float(absi(String(m["name"]).hash()) % 10) * 0.12     # crews never strike in lockstep

## Hand to hand is decided by the fight rules (Strikes.gd → StrikeClock): they push events onto
## m["evts"] and the figure plays exactly those. This is the whole contract a figure needs (a 3D
## Fighter3D can take the same events):
##   windup {impact_s, glint_s, move}  start the strike so its contact lands impact_s from now; a glint at glint_s
##   lock                              the aim is fixed (nothing to play)
##   hurt {dmg, mult, stagger}         hitstop 0.08 s (0.12 for ×2 / stagger), flash, flinch or stagger, knock-back
##   block / dodge / roll              guard up with sparks / step back / roll aside
##   miss                              the attacker over-reaches
##   open                              recovering: the punish window (the scene draws the marker)
const HITSTOP := 0.08
const HITSTOP_BIG := 0.12
var blow_n := 0
var glint_t := -1.0
func _sim_blows(m: Dictionary) -> void:
	if m.has("strike") or m.has("swing"):
		if not bool(m.get("gun_on", false)):
			atk_t = maxf(atk_t, 0.5)                    # the rig's own attack timer stays off
	if glint_t >= 0.0:
		glint_t -= get_process_delta_time() if get_process_delta_time() > 0.0 else 1.0 / 30.0
		if glint_t < 0.0:
			fx.append({"kind": "flash", "life": 0.12})  # the tell: a glint on the weapon at 60 % of the wind-up
			glint_t = -1.0
	var evs: Array = m.get("evts", [])
	if evs.is_empty():
		return
	m["evts"] = []
	for ev in evs:
		match String(ev.get("ev", "")):
			"windup":
				weapon = _weapon_for(m, false)
				var chn: Array = []
				for c in FightAnim.COMBOS[_string_for(weapon)]:
					if not String(c).begins_with("mc_"):
						chn.append(c)
				if chn.is_empty():
					chn = ["slash_down", "chop", "thrust"] if weapon in ["blade", "baton"] else ["jab", "cross", "hook"]
				var mv := String(ev.get("move", ""))
				var clip: String = "slam" if mv == "maul" else ("lash" if mv == "hook" else String(chn[blow_n % chn.size()]))
				anim.play(clip, "guard")
				blow_n += 1
				var impact := float(ev.get("impact_s", 0.3))
				if not anim.evs.is_empty():
					var hit_at := float(anim.evs[0][0])
					anim.t = maxf(0.0, hit_at - impact)
					if hit_at < impact:
						anim.freeze(impact - hit_at)            # hold the wind-up pose so contact lands on the tick
				glint_t = float(ev.get("glint_s", impact * 0.6))
				struck = true
			"hurt":
				var k := clampf(float(ev.get("dmg", 10.0)) / 25.0, 0.2, 0.6)
				var big: bool = float(ev.get("mult", 1.0)) > 1.0 or bool(ev.get("stagger", false))
				react(Vector3.ZERO, k)
				anim.freeze(HITSTOP_BIG if big else HITSTOP)
				anim.play("stagger" if big or k > 0.45 else ("hit_head" if blow_n % 2 == 0 else "hit_body"), "guard")
			"block":
				anim.freeze(HITSTOP_BIG)
				anim.play("block", "guard")
				if pts.has("hand"):
					fx.append({"kind": "spark", "life": 0.22, "p": pts["hand"] + Vector2(face * 10.0, 0), "told": true})
				Sound.play("clang", -14.0)
			"dodge", "roll":
				knock += -face3 * 0.35
				anim.play("block", "guard")
			"miss":
				knock += face3 * 0.2                    # over-reached into the empty space

static func strike_len() -> float:
	return 0.55

## a shot or blow lands: a white flash, a flinch from the rig, and a short push back in the room
func react(push: Vector3, k: float) -> void:
	flash = 0.1
	push.y = 0.0
	knock += push.normalized() * clampf(k, 0.1, 0.6) * 0.6 if push.length() > 0.01 else -face3 * k * 0.6
	blows.append(chest() + face3 * 0.15)
	if not anim.busy() and not anim.clip in ["knockdown", "out", "getup", "surrender"]:
		anim.freeze(0.05)
		anim.play("hit_body" if k < 0.4 else "stagger", "guard")

func hit_later(after: float, push: Vector3, power: float = 0.3) -> void:
	pending_hit = after
	pending_dir = push
	pending_pow = power

## a point drawn in this fighter's picture (viewport pixels) as a place in the room
func _world_of(px: Vector2) -> Vector3:
	var right := Vector3(1, 0, 0) if cam_ref == null else cam_ref.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var m_per_px := body_m / FIG_H
	var off: float = clampf(slide, -VP_W * 0.3, VP_W * 0.3)
	return global_position + right * (px.x - VP_W * 0.5 - off) * m_per_px * absf(spr.scale.x) \
		+ Vector3.UP * ((VP_H - FEET_Y) - px.y) * m_per_px * y_stretch + right * off * m_per_px

func chest() -> Vector3:
	return global_position + Vector3.UP * body_m * 0.58 * y_stretch

func muzzle() -> Vector3:
	if pts.has("muzzle"):
		return _world_of(pts["muzzle"])
	return chest() + face3 * 0.45

func step(m: Dictionary, delta: float, pos: Vector3, cam: Camera3D) -> void:
	cam_ref = cam
	# the room light from the view (it sets tint each frame) on top of the team colouring
	if tint != _tint_out:
		_room = tint
	tint = base_tint * _room
	_tint_out = tint
	if pending_hit >= 0.0:
		pending_hit -= delta
		if pending_hit < 0.0:
			react(pending_dir, pending_pow)
	var fw: Vector2 = m.get("face", Vector2(1, 0))
	if fw.length() > 0.01:
		face3 = face3.lerp(Vector3(fw.x, 0, fw.y).normalized(), 1.0 - exp(-delta * 14.0))
	_sim_blows(m)
	super.step(m, delta, pos, cam)
	# a blow that lands this frame (the rig's strike event made a spark): the view pushes the foe
	for e in fx:
		if e["kind"] == "spark" and not e.has("told"):
			e["told"] = true
			if m.has("swing"):
				continue                                # the fight rules already made the foe react
			var cd: Dictionary = FightAnim._clips().get(anim.clip, {})
			var pw := int(cd.get("pow", 1))
			strikes.append({"power": 0.18 + 0.12 * pw, "side": 1 if int(anim.t * 10.0) % 2 == 0 else -1, "big": pw >= 3})
	# knock-back: pushed along the hit, easing home (the sim keeps the tile; only the picture moves)
	knock *= exp(-delta * 7.0)
	position = pos + knock
	# turning round: narrow to the edge, then open facing the other way (no 180° snap)
	if shown_face == 0.0:
		shown_face = face
	if face != shown_face and turn_t <= 0.0:
		turn_t = TURN_S
		turn_to = face
	var sx := 1.0
	if turn_t > 0.0:
		turn_t -= delta
		var k := clampf(1.0 - turn_t / TURN_S, 0.0, 1.0)
		if k >= 0.5:
			shown_face = turn_to
		sx = maxf(0.12, absf(cos(k * PI)))
	face = shown_face
	spr.scale = Vector3(sx, y_stretch, 1.0)
