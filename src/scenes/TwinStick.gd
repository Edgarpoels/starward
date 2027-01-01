extends RefCounted
## Fighting by hand, two sticks (owner, 30 Dec: "make it a two stick shooter ... with cover", "slow down the game and show
## what everyone is doing"). One of these belongs to whoever walks people by hand (RuinDrive; BoardDrive for boardings):
##   - the left stick (WASD, arrows) walks; the right stick aims, RB shoots; so does the left mouse button or a finger held down
##   - X rolls out of the way, LB strikes with the hand weapon, B uses a medkit
##   - low walls stop shots from the far side; whoever stands right behind one shoots over it
##   - everybody has a word over their head for what they are doing, and a line shows where an enemy is aiming
## The dice still count: a shot that reaches somebody is one roll of the d20; a poor roll is a graze instead of nothing.
## `d` is the drive; every name below that starts with d. is answered by it for the place the fight is in.

const D20 = preload("res://src/sim/D20.gd")
const Gear = preload("res://src/sim/Gear.gd")
const Tactics = preload("res://src/sim/Tactics.gd")
const Strikes = preload("res://src/sim/Strikes.gd")
const Downed = preload("res://src/sim/Downed.gd")
const GearModel = preload("res://src/render/GearModel.gd")
const ShotFx = preload("res://src/render/ShotFx.gd")
const UI = preload("res://src/scenes/ui_kit.gd")

const SPEED := 15.0                 # our shots, tiles a second
const FOE_SPEED := 7.5              # theirs: slow enough to step out of the way of
const BURST := 3.0                  # shots by hand come this many times as often, each worth as much less
const GRAZE := 0.4                  # a shot that reaches them on a poor roll
const HIT_R := 0.42                 # tiles: how near a shot must pass
const TELL_S := 0.75                # a line shows the aim of an enemy this long before the shot
const ROLL_S := 0.3
const ROLL_TILES := 1.35
const MEND := 40.0                  # a medkit: this much health
const MEND_S := 3.0                 # ... over this long
const AUTO_MEND := 25.0             # under this they use one by themselves
const HELP_DEG := {"support": 20.0, "core": 13.0, "stretch": 7.0}       # the aim bends this far towards somebody
const SOFT := {"support": 0.55, "core": 0.75, "stretch": 1.0}           # what gets through to the one in your hands

var d
var aim := Vector2.RIGHT            # on the floor
var hands := 99.0                   # seconds since the last shot or blow by hand
var cd := 0.0
var swing_cd := 0.0
var swing := {}                     # {left, dir}
var roll_left := 0.0
var roll_dir := Vector2.ZERO
var roll_cd := 0.0
var ask_roll := 0.0                 # pressed a moment too early: it still counts
var ask_swing := 0.0
var mouse := false                  # the button went down on an enemy or the floor in a fight
var mouse_t := 0.0
var bolts: Array = []
var sparks: Array = []              # {p, col, life, n}
var slow := 0.0                     # the last of them falls: the world holds its breath
var had_foes := 0
var t := 0.0
var rng := RandomNumberGenerator.new()

func _init(drive) -> void:
	d = drive
	rng.randomize()

func busy() -> bool:
	return hands < 0.9

## how fast the world runs (you keep most of your own speed: see quick)
func pace(delta: float, threat: bool) -> float:
	slow = maxf(0.0, slow - delta)
	k_now = GameState.fight_pace if threat and d.leading and not GameState.testing else 1.0
	return 0.35 if slow > 0.0 else k_now

var k_now := 1.0
func quick() -> float:
	return 1.0 / maxf(0.75, k_now)

## what gets through to the one in your hands
func soft(v: Dictionary) -> float:
	return float(SOFT.get(Downed.tier(), 0.75)) if d.leading and is_same(v, d.me()) else 1.0

# --- one frame ----------------------------------------------------------------------------------------------------
## returns true when a roll carried them onto another tile
func step(delta: float) -> bool:
	t += delta
	hands += delta
	mouse_t += delta
	for k in ["cd", "swing_cd", "roll_cd", "ask_roll", "ask_swing"]:
		set(k, maxf(0.0, float(get(k)) - delta * (1.0 if k.begins_with("ask") else quick())))
	_mend(delta)
	_fly(delta)
	for s in sparks:
		s["life"] = float(s["life"]) - delta * 4.0
	sparks = sparks.filter(func(s): return float(s["life"]) > 0.0)
	_last_one()
	var u: Dictionary = d.me()
	if u.is_empty() or not d.able(u):
		swing = {}
		roll_left = 0.0
		return false
	var m: Dictionary = d.mm(u)
	if ask_roll > 0.0 and roll_cd <= 0.0:
		_roll(m)
	var moved := false
	if roll_left > 0.0:
		var dt := minf(delta * quick(), roll_left)
		roll_left -= dt
		moved = d.carry(u, roll_dir * ROLL_TILES * dt / ROLL_S)
		return moved
	if ask_swing > 0.0 and swing_cd <= 0.0:
		_swing(u, m)
	if not swing.is_empty():
		swing["left"] = float(swing["left"]) - delta * quick()
		if float(swing["left"]) <= 0.0:
			_strike(u, m, swing["dir"])
			swing = {}
	var want := _reading(u, m)
	if want != Vector2.ZERO:
		aim = want
		hands = 0.0
		d.leading = true
		if cd <= 0.0 and (mouse or trigger()):      # the stick only aims
			_fire(u, m)
	if busy():
		pose(m)
	return moved

## the figure stands to its gun and faces where you aim, walking or not
func pose(m: Dictionary) -> void:
	m["face"] = aim
	m["act"] = "fight"
	m["gun_on"] = String(m["st"]["gun"]) != "" and swing_cd <= 0.0
	m["foe_i"] = -1
	m["foe_at"] = Vector2(d.at(d.me())) + aim * 4.0
	m["strike"] = null
	var f = d.figure(d.me())
	if f != null and "gun_t" in f:
		f.gun_t = 9.0                               # (its own once-a-second shots are not these)

## RB (R1) or SHOOT is held
func trigger() -> bool:
	return bool(d.swallowed.get(JOY_BUTTON_RIGHT_SHOULDER, false)) or TouchPad.held("shoot")

## who the gun picks by itself when nobody aims it (SHOOT on a phone, RB with the right stick let go): the nearest in
## sight, those with a clear line first, and it stays on one until somebody else is a good deal nearer
var locked: Dictionary = {}
func target(u: Dictionary) -> Dictionary:
	var best := {}
	var bs := INF
	for f in d.enemies():
		if not d.in_view(f):
			continue
		var s := Vector2(d.at(f)).distance_to(d.at(u)) + (0.0 if d.clear_to(u, f) else 6.0) - (1.5 if is_same(f, locked) else 0.0)
		if s < bs:
			bs = s
			best = f
	locked = best
	return best

## where the player is aiming now, or zero
func _reading(u: Dictionary, m: Dictionary) -> Vector2:
	if d.stick_free():
		var v := Vector2(Pad.axis(JOY_AXIS_RIGHT_X), Pad.axis(JOY_AXIS_RIGHT_Y))
		if v.length() > 0.45:
			return v.rotated(-deg_to_rad(d._yaw())).normalized()
	var slid: Vector2 = TouchPad.aim_vector("shoot")       # a thumb slid off SHOOT aims by hand
	if slid != Vector2.ZERO:
		locked = {}
		return slid.rotated(-deg_to_rad(d._yaw())).normalized()
	if trigger():
		var n: Dictionary = target(u)
		if not n.is_empty():
			return (Vector2(d.at(n)) - Vector2(d.at(u))).normalized()
		return Vector2(m.get("face", Vector2.RIGHT)).normalized()
	if mouse:
		if mouse_t > 0.2 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not d.rx.has_meta("test_hold"):
			mouse = false
			return Vector2.ZERO
		var to: Vector2 = d._pointer_floor() - Vector2(d.at(u))
		return to.normalized() if to.length() > 0.15 else Vector2.ZERO
	return Vector2.ZERO

## the button or a finger went down in a fight: that is a shot, not a walk
func press() -> void:
	mouse = true
	mouse_t = 0.0

# --- shooting ----------------------------------------------------------------------------------------------------
func _fire(u: Dictionary, m: Dictionary) -> void:
	var gun := String(m["st"]["gun"])
	if gun == "" or d.no_gun(m):
		ask_swing = 0.1
		return
	var lob: bool = ShotFx.lobbed(gun)
	var every := D20.gun_s(m) / (1.0 if lob else BURST)
	cd = every
	var dir := _helped(u, float(m["st"]["range"]) + 2.0)
	aim = dir
	m["face"] = dir
	bolts.append({"p": Vector2(d.at(u)) + dir * 0.35, "from": Vector2(d.at(u)), "v": dir * (SPEED * (0.6 if lob else 1.0)), "left": float(m["st"]["range"]) + 2.0,
		"u": u, "team": 0, "every": every, "col": GearModel.glow_colour(gun), "big": lob, "tl": Vector2i(Vector2(d.at(u)).round())})
	Sound.play("gun", -13.0 if not lob else -6.0)
	_kick(u)

func _kick(u: Dictionary) -> void:
	var f = d.figure(u)
	if f != null and "fig" in f:
		f.gun_t = 9.0
		f.fig.fire()

## the aim bends a little towards an enemy near the line (less on Stretch)
func _helped(u: Dictionary, reach: float) -> Vector2:
	var most := deg_to_rad(float(HELP_DEG.get(Downed.tier(), 13.0)))
	var best := aim
	for f in d.enemies():
		var to: Vector2 = Vector2(d.at(f)) - Vector2(d.at(u))
		if to.length() > reach or to.length() < 0.05 or not d.in_view(f):
			continue
		var a := absf(aim.angle_to(to))
		if a < most:
			most = a
			best = to.normalized()
	return best

## an enemy shoots at the one in your hands: a real shot that crosses the room. False: somebody else, the dice settle it.
func foe_shot(u: Dictionary, target: Dictionary) -> bool:
	if not d.leading or not is_same(target, d.me()):
		return false
	var m: Dictionary = d.mm(u)
	var from := Vector2(d.at(u))
	var to: Vector2 = Vector2(d.at(target)) - from
	if to.length() < 0.05:
		return false
	var gun := String(m["st"]["gun"])
	bolts.append({"p": from + to.normalized() * 0.35, "from": from, "v": to.normalized() * FOE_SPEED, "left": to.length() * 1.25 + 0.5, "u": u, "team": 1,
		"every": D20.gun_s(m), "col": Color(1.0, 0.4, 0.25), "big": ShotFx.lobbed(gun), "tl": Vector2i(from.round()), "over": rng.randf() < 0.3})      # (now and then one comes over the wall)
	_kick(u)
	return true

func _fly(delta: float) -> void:
	for b in bolts:
		var go := Vector2(b["v"]) * delta * (quick() if int(b["team"]) == 0 else 1.0)
		var n := maxi(1, ceili(go.length() / 0.2))
		for k in n:
			b["p"] = Vector2(b["p"]) + go / n
			b["left"] = float(b["left"]) - go.length() / n
			if float(b["left"]) <= 0.0:
				break
			var tl := Vector2i(Vector2(b["p"]).round())
			if tl != Vector2i(b["tl"]):
				if d.low(tl):                                  # a low wall: over it from right behind, stopped from anywhere else
					if Vector2(tl).distance_to(b["from"]) > 1.6 and not bool(b.get("over", false)):
						_stop(b, "cover")
						break
				elif not d.flies(b["tl"], tl):
					_stop(b, "wall")
					break
				if not d.low(tl):
					b["tl"] = tl
			var hit := false
			for v in (d.enemies() if int(b["team"]) == 0 else d.friends()):
				if Vector2(d.at(v)).distance_to(b["p"]) < HIT_R:
					_land(b, v)
					hit = true
					break
			if hit:
				break
	bolts = bolts.filter(func(b): return float(b["left"]) > 0.0)

func _stop(b: Dictionary, what: String) -> void:
	b["left"] = 0.0
	spark(b["p"], Color(1.0, 0.85, 0.5) if what == "wall" else Color(0.6, 0.85, 1.0), 5)
	if what == "wall" and int(b["team"]) == 0:
		d.wall_hit(d.mm(b["u"]), float(b["every"]))
	elif what == "cover" and int(b["team"]) == 1:
		d.pop(d.me(), "cover", Color(0.6, 0.85, 1.0))

func spark(p: Vector2, col: Color, n: int) -> void:
	sparks.append({"p": p, "col": col, "life": 1.0, "n": n, "a": rng.randf() * TAU})

## a shot reaches somebody
func _land(b: Dictionary, v: Dictionary) -> void:
	b["left"] = 0.0
	var m: Dictionary = d.mm(b["u"])
	var f: Dictionary = d.mm(v)
	if float(f.get("dodge_t", 0.0)) > 0.0:
		d.pop(v, "dodged", Color(0.7, 0.95, 1.0))
		return
	hurt(b["u"], v, true, float(b["every"]))
	spark(b["p"], b["col"], 8)

## one roll of the d20 and what it does. gun or hand weapon; every = the time this blow stands for
func hurt(u: Dictionary, v: Dictionary, gun: bool, every: float) -> void:
	var m: Dictionary = d.mm(u)
	var f: Dictionary = d.mm(v)
	if float(f["hp"]) <= 0.0:
		return
	var tier := Downed.tier()
	var a := D20.attack(m, f, gun, every, d.rx._dmg_k(m, gun), D20.situation(m, f, gun, d.mods(m, f, gun), 1.0, tier), rng)
	D20.note_attack(m, f, a)
	var dmg := float(a["dmg"])
	if not bool(a["hit"]):
		if int(m["team"]) == 1:
			d.pop(v, "missed", Color(0.75, 0.8, 0.8))
			return
		dmg = maxf(1.0, D20.avg(a["dice"]) * GRAZE)
	if float(f["hp"]) < 30.0:
		dmg *= 1.0 + Gear.ab(m["st"], gun, "finish")
	dmg *= soft(v)
	var before := float(f["hp"])
	f["hp"] = before - dmg
	Gear.on_hit(m, f, dmg, gun)
	d.after_hit(m, f, dmg, gun)
	if gun:
		for sp in Gear.splash(m, f, d.rx.fighters if "fighters" in d.rx else d.rx.crew):
			(sp[0] as Dictionary)["hp"] = float((sp[0] as Dictionary)["hp"]) - dmg * float(sp[1])
	d.pop(v, "-%d%s" % [roundi(dmg), "!" if bool(a["crit"]) else ""], Color(1, 0.6, 0.4) if int(f["team"]) == 0 else (UI.GOLD if bool(a["crit"]) else Color(1, 0.95, 0.75)))
	var fv = d.figure(v)
	var fu = d.figure(u)
	if fv != null and fu != null and fv.has_method("hit_later"):
		fv.hit_later(0.02, fv.global_position - fu.global_position, 0.35 if gun else 0.8)
	d.shake(0.05 if gun and int(f["team"]) == 1 else 0.14)
	if before > 0.0 and float(f["hp"]) <= 0.0:
		d.fell(v)

# --- close up ----------------------------------------------------------------------------------------------------
func strike() -> void:
	ask_swing = 0.3

func _swing(u: Dictionary, m: Dictionary) -> void:
	ask_swing = 0.0
	swing_cd = 0.6
	hands = 0.0
	d.leading = true
	var n: Dictionary = d.nearest_foe()
	var dir := aim if hands < 0.5 and (mouse or Pad.on() and Vector2(Pad.axis(JOY_AXIS_RIGHT_X), Pad.axis(JOY_AXIS_RIGHT_Y)).length() > 0.45) else Vector2(m.get("face", Vector2.RIGHT))
	if not n.is_empty() and Vector2(d.at(n)).distance_to(d.at(u)) < 2.2:
		dir = Vector2(d.at(n)) - Vector2(d.at(u))
	aim = dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	swing = {"left": 0.16, "dir": aim}
	var f = d.figure(u)
	if f != null and "fig" in f:
		f.fig.attack(preload("res://src/sim/StrikeClock.gd").move(Strikes.move_id(m), Downed.tier()), -1.0)
	Sound.play("punch", -10.0)

func _strike(u: Dictionary, m: Dictionary, dir: Vector2) -> void:
	var reach := 1.35 + float(m["st"].get("reach", 0.0))
	arc = {"p": Vector2(d.at(u)), "dir": dir, "r": reach, "life": 1.0}
	for f in d.enemies():
		var to: Vector2 = Vector2(d.at(f)) - Vector2(d.at(u))
		if to.length() > reach or to.length() > 0.3 and absf(dir.angle_to(to)) > deg_to_rad(65.0) or not d.clear_to(u, f):
			continue
		var fm: Dictionary = d.mm(f)
		if fm.get("strike", null) != null and String(fm["strike"].get("state", "")) == "windup":
			fm["strike"] = null                       # caught in the wind-up: their blow is lost
			d.pop(f, "stopped!", UI.GOLD)
		fm["gun_t"] = maxf(float(fm.get("gun_t", 0.0)), 0.9)
		hurt(u, f, false, 0.75)
		spark(Vector2(d.at(f)), Color(1.0, 0.95, 0.7), 9)
var arc := {}

# --- rolling out of the way ---------------------------------------------------------------------------------------
func roll() -> void:
	ask_roll = 0.3

func _roll(m: Dictionary) -> void:
	ask_roll = 0.0
	roll_cd = 0.75
	roll_left = ROLL_S
	var w: Vector2 = d.want()
	roll_dir = w.normalized() if w.length() > 0.2 else -Vector2(m.get("face", Vector2.RIGHT)).normalized()
	m["dodge_t"] = Strikes.DODGE_S
	m["strike"] = null
	d.leading = true
	Tactics.push_ev(m, {"ev": "roll"})

# --- medkits ------------------------------------------------------------------------------------------------------
static func kits() -> int:
	return int(GameState.ship.kit.get("medkit", 0))

static func top(m: Dictionary) -> float:
	return float(m.get("hp_max", 100.0))

## B: the one in your hands; when they are well, whoever beside them needs it most. Somebody down beside them comes first.
func heal() -> void:
	var u: Dictionary = d.me()
	if u.is_empty() or not d.able(u):
		return
	var who := u
	var worst: float = float(d.mm(u)["hp"]) / top(d.mm(u))
	if worst > 0.45:
		for f in d.everyone_of_ours():
			if is_same(f, u) or Vector2(d.at(f)).distance_to(d.at(u)) > 2.6:
				continue
			var fm: Dictionary = d.mm(f)
			if bool(fm.get("dead", false)):
				continue
			var k := float(fm["hp"]) / top(fm)
			if k < worst:
				worst = k
				who = f
	var m: Dictionary = d.mm(who)
	if worst > 0.95 or float(m.get("mend", 0.0)) > 0.0:
		d.rx._say("%s is well enough." % m["name"] if worst > 0.95 else "%s is already being treated." % m["name"])
		return
	if not GameState.ship.use_kit("medkit"):
		d.rx._say("No medkits left. Enemies and caches sometimes carry one; the Outfitter sells them.")
		return
	_give(who)

func _give(who: Dictionary) -> void:
	var m: Dictionary = d.mm(who)
	if bool(m.get("downed", false)):
		m["downed"] = false
		m["stable"] = false
		m["stab_t"] = 0.0
		m["hp"] = 12.0
		d.rx._say("%s is back on their feet. %d medkits left." % [m["name"], kits()])
	else:
		d.rx._say("%s: medkit, +%d health. %d left." % [m["name"], int(MEND), kits()])
	m["mend"] = MEND
	d.pop(who, "+%d" % int(MEND), Color(0.5, 1.0, 0.6))
	Sound.play("zz_reward", -12.0)

func _mend(delta: float) -> void:
	for f in d.friends():
		var m: Dictionary = d.mm(f)
		if float(m.get("mend", 0.0)) > 0.0:
			var g := minf(float(m["mend"]), MEND / MEND_S * delta)
			m["mend"] = float(m["mend"]) - g
			m["hp"] = minf(top(m), float(m["hp"]) + g)
		elif float(m["hp"]) < AUTO_MEND and d.mends_itself() and GameState.ship.use_kit("medkit"):
			_give(f)

# --- the end of it ------------------------------------------------------------------------------------------------
func _last_one() -> void:
	var n: int = d.enemies().size()
	if n == 0 and had_foes > 0 and busy():
		slow = 0.7
	had_foes = n

# --- what everybody is doing ---------------------------------------------------------------------------------------
## [words, colour] for over their heads ("" when there is nothing to say)
func doing(u: Dictionary) -> Array:
	var m: Dictionary = d.mm(u)
	var ours := int(m["team"]) == 0
	var calm := Color(0.75, 0.95, 0.8) if ours else Color(1.0, 0.8, 0.7)
	if float(m["hp"]) <= 0.0:
		return ["", calm]
	if bool(m.get("yield", false)):
		return ["GIVES UP", Color(0.8, 0.85, 0.9)]
	if bool(m.get("fleeing", false)) or bool(u.get("running", false)) or m.get("mood", "") == "broken":
		return ["RUNNING AWAY", UI.GOLD]
	if d.tags and (float(m.get("stun", 0.0)) > 0.0 or float(m.get("glue", 0.0)) > 0.0):
		return ["", calm]                              # (the boarding has its own tag for that)
	if float(m.get("stun", 0.0)) > 0.0:
		return ["STUNNED", UI.GOLD]
	if float(m.get("glue", 0.0)) > 0.0:
		return ["STUCK", UI.GOLD]
	if float(m.get("mend", 0.0)) > 0.0:
		return ["HEALING", Color(0.5, 1.0, 0.6)]
	if ours and is_same(u, d.me()) and d.leading:
		return ["IN COVER" if covered(u) else "", Color(0.6, 0.85, 1.0)]
	var foe: Dictionary = d.foe_of(m)
	var at := "" if foe.is_empty() else (" YOU" if is_same(foe, d.me()) and not ours else " " + String(d.mm(foe)["name"]).to_upper().split(",")[0])
	var act := String(m.get("act", ""))
	if m.get("strike", null) != null and String(m["strike"].get("state", "")) in ["windup", "swing"]:
		return ["SWINGING AT" + at if at != "" else "SWINGING", calm if ours else UI.DANGER.lightened(0.3)]
	if act == "fight" and bool(m.get("gun_on", false)) and not foe.is_empty():
		if aiming(m):
			return ["AIMING AT" + at, calm if ours else UI.DANGER.lightened(0.3)]
		return ["SHOOTING AT" + at if ours else "READY TO FIRE", calm]
	if u.has("plan_to") or m.has("plan_to") or act == "step_to":
		return ["TO COVER", calm]
	if act == "fight":
		return ["FIGHTING" + at, calm]
	if act == "close_in":
		return ["COMING FOR" + at if at != "" else "COMING CLOSER", calm if ours else Color(1.0, 0.7, 0.5)]
	if act in ["fire", "fix", "heal", "sabotage", "held_ground"]:
		return [{"fire": "FIGHTING THE FIRE", "fix": "MENDING", "heal": "RESTING", "sabotage": "BREAKING THINGS", "held_ground": "HOLDING"}[act], calm]
	if not ours:
		return ["LOOKING FOR YOU" if float(u.get("search_t", 0.0)) > 0.0 or bool(m.get("alert", false)) else "HAS NOT SEEN YOU", Color(0.8, 0.85, 0.8)]
	return ["FOLLOWING" if not (u.get("path", []) as Array).is_empty() else "", calm]

## a gun about to go off
static func aiming(m: Dictionary) -> bool:
	return String(m.get("act", "")) == "fight" and bool(m.get("gun_on", false)) and float(m.get("gun_t", 9.0)) < TELL_S

## a low wall right beside them, or the frame of a door
func covered(u: Dictionary) -> bool:
	var tl := Vector2i(Vector2(d.at(u)).round())
	for dv in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if d.low(tl + dv):
			return true
	return d.cover_tile(tl)

# --- drawn over the picture ------------------------------------------------------------------------------------------
func draw(cv, font: Font) -> void:
	var u: Dictionary = d.me()
	var foes: Array = d.enemies().filter(func(f): return d.in_view(f))
	# where the enemies aim: the line gets stronger until they fire
	for f in foes:
		var fm: Dictionary = d.mm(f)
		var at: Dictionary = d.foe_of(fm)
		if at.is_empty() or not aiming(fm):
			continue
		var k := 1.0 - clampf(float(fm.get("gun_t", 0.0)) / TELL_S, 0.0, 1.0)
		var mine: bool = is_same(at, u)
		cv.draw_line(d.px(d.at(f), 1.1), d.px(d.at(at), 0.9), Color(1.0, 0.25, 0.2, (0.25 + 0.55 * k) * (1.0 if mine else 0.45)), 1.0 + k if mine else 1.0, true)
	if not u.is_empty() and busy() and String(d.mm(u)["st"]["gun"]) != "" and roll_left <= 0.0:
		var a := Vector2(d.at(u))
		var far := float(d.mm(u)["st"]["range"]) + 1.0
		for k in range(1, 9):
			var q := a + aim * (0.5 + (far - 0.5) * k / 8.0)
			cv.draw_circle(d.px(q, 0.9), 1.1, Color(0.6, 1.0, 0.75, 0.75 - 0.06 * k))
	if not locked.is_empty() and trigger() and d.in_view(locked) and float(d.mm(locked)["hp"]) > 0.0:      # who it is aimed at: a ring at their feet
		var ring := PackedVector2Array()
		for k in 25:
			ring.append(d.px(Vector2(d.at(locked)) + Vector2.from_angle(TAU * k / 24.0) * 0.5, 0.05))
		cv.draw_polyline(ring, Color(1.0, 0.85, 0.3, 0.9), 2.0, true)
	for b in bolts:
		var v := Vector2(b["v"]).normalized()
		var tail: Vector2 = d.px(Vector2(b["p"]) - v * (0.55 if int(b["team"]) == 0 else 0.4), 1.0)
		var head: Vector2 = d.px(b["p"], 1.0)
		var w := 5.0 if bool(b["big"]) else 3.0
		cv.draw_line(tail, head, Color(b["col"], 0.35), w + 2.5, true)
		cv.draw_line(tail, head, b["col"], w, true)
		cv.draw_circle(head, w * 0.6, Color(1, 1, 0.92))
	for s in sparks:
		var c: Vector2 = d.px(s["p"], 1.0)
		var k := 1.0 - float(s["life"])
		for i in int(s["n"]):
			var a2 := float(s["a"]) + TAU * i / int(s["n"])
			var dv := Vector2.from_angle(a2) * (3.0 + 9.0 * k)
			cv.draw_line(c + dv * 0.5, c + dv, Color(s["col"], float(s["life"])), 1.3, true)
	if not arc.is_empty():
		arc["life"] = float(arc["life"]) - 0.09
		if float(arc["life"]) <= 0.0:
			arc = {}
		else:
			var pts := PackedVector2Array()
			for k in 11:
				pts.append(d.px(Vector2(arc["p"]) + Vector2(arc["dir"]).rotated(deg_to_rad(-65.0 + 13.0 * k)) * float(arc["r"]), 1.0))
			cv.draw_polyline(pts, Color(1, 0.97, 0.8, float(arc["life"])), 1.0 + 3.0 * float(arc["life"]), true)
	# what they are doing
	var used: Array = []
	if not foes.is_empty():
		for v in d.friends() + foes:
			var w := doing(v)
			if String(w[0]) == "" or not d.in_view(v) or float(d.mm(v).get("said_t", 0.0)) > 0.0:      # (one thing over a head at a time)
				continue
			var tx := String(w[0])
			var fs := 7
			var tw := font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p: Vector2 = d.px(d.at(v), 2.3) + Vector2(-tw * 0.5, -4 if not is_same(v, u) else -18)      # (yours over your name)
			var r := Rect2(p + Vector2(-2, -7), Vector2(tw + 4, 9))
			for o in used:
				if r.intersects(o):
					r.position.y = (o as Rect2).position.y - 9.5
			used.append(r)
			cv.draw_rect(r, Color(0.02, 0.03, 0.05, 0.72))
			cv.draw_string(font, r.position + Vector2(2, 7), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, w[1])
	_hud(cv, font, u, not foes.is_empty())

## the one in your hands, large, at the bottom of the picture: health and medkits
func _hud(cv, font: Font, u: Dictionary, fight: bool) -> void:
	if u.is_empty() or not d.leading:
		return
	var m: Dictionary = d.mm(u)
	if not fight and float(m["hp"]) > top(m) * 0.85:
		return
	var at: Vector2 = d.hud_at()
	var k := clampf(float(m["hp"]) / top(m), 0.0, 1.0)
	cv.draw_rect(Rect2(at, Vector2(196, 17)), Color(0.02, 0.05, 0.05, 0.85))
	cv.draw_string(font, at + Vector2(5, 11), String(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, 44, 8, UI.GOLD)
	cv.draw_rect(Rect2(at + Vector2(50, 5), Vector2(74, 7)), Color(0, 0, 0, 0.8))
	cv.draw_rect(Rect2(at + Vector2(50, 5), Vector2(74 * k, 7)), UI.LOGO if k > 0.35 else UI.DANGER.lerp(UI.GOLD, 0.5 + 0.5 * sin(t * 9.0)))
	var key := "B" if Pad.on() else "" if TouchPad.active else "H"
	cv.draw_string(font, at + Vector2(130, 11), "medkit ×%d%s" % [kits(), "  (%s)" % key if key != "" else ""], HORIZONTAL_ALIGNMENT_LEFT, 64, 7, Color(0.5, 1.0, 0.6) if kits() > 0 else UI.PALE)
