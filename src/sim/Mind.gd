extends RefCounted
## How fighters make up their minds: one brain for our crew, enemies and escorts (docs/fighter-minds.md).
## Everyone has a character (bold, careful, loyal, quick, nerve) from their race, post and name. They notice
## before they act, weigh a few choices, stick to one for a while, lose their nerve and find it again.
## Characters and lines are data (src/data/minds.json), written by Claude at build time; nothing here goes online.
## Pure rules: the scenes pass plain values and do the walking. Distances are in tiles (2 m).

const Tactics = preload("res://src/sim/Tactics.gd")

const STICK := 1.25                 # the plan they are on scores this much more: no dithering
const COMMIT_S := 1.4               # and is kept at least this long
const THINK_S := [0.45, 0.85]       # time between decisions; never everyone on the same frame
const REACT := {"support": [0.5, 0.8], "core": [0.3, 0.5], "stretch": [0.2, 0.35]}   # an enemy noticing one of ours (s)
const REACT_ALLY := [0.3, 0.5]
const CALM_S := 6.0                 # this long without a foe and they have to notice all over again
const BREAK := 15.0                 # nerve under this: they run
const RALLY := 40.0                 # and come back over this
const SHAKEN := 35.0
const SAY_S := 9.0                  # one person speaks at most this often...
const TEAM_SAY_S := 3.5             # ...and a side at most this often
const SAY_LIFE := 2.2
const AIM_S := 1.5                  # a gun settles from AIM_0 to full effect over this time
const AIM_0 := 0.55
const NERVE := {"leader_down": -30.0, "mate_down": -14.0, "big_hit": -9.0, "foe_down": 7.0, "mate_up": 15.0, "order": 12.0}

static var _d := {}

static func data() -> Dictionary:
	if _d.is_empty():
		_d = JSON.parse_string(FileAccess.get_file_as_string("res://src/data/minds.json"))
	return _d

## who they are: the same name and race always give the same character
static func character(name: String, race: String, role: String) -> Dictionary:
	var base: Dictionary = data()["race"].get(race, data()["race"]["human"])
	var add: Dictionary = data()["role"].get(role, {})
	var out := {}
	var h := absi(hash(name + "|" + race))
	for k in base:
		var own := float((h >> (3 * out.size())) % 101) / 100.0 - 0.5        # -0.5 .. 0.5, this person's own
		var spread := 0.3 if k != "nerve" else 16.0
		out[k] = float(base[k]) + float(add.get(k, 0.0)) + own * (spread if k != "talk" else 0.2)
	for k in ["bold", "care", "loyal"]:
		out[k] = clampf(float(out[k]), 0.05, 1.0)
	out["quick"] = clampf(float(out["quick"]), 0.75, 1.35)
	return out

static func of(m: Dictionary) -> Dictionary:
	if not m.has("mind"):
		var role := "captain" if bool(m.get("captain", false)) else String(m.get("role", ""))
		if not data()["role"].has(role):
			role = String(m.get("kit_role", ""))
		m["mind"] = character(String(m.get("name", "")), String(m.get("race", "human")), role)
		m["nerve"] = float(m["mind"]["nerve"])
		m["think_t"] = float(absi(hash(String(m.get("name", "")))) % 100) / 100.0 * float(THINK_S[1])
	return m["mind"]

## their own walking pace, 0.94 to 1.06: a squad never marches in step
static func pace(m: Dictionary) -> float:
	return 0.94 + 0.12 * float(absi(hash("pace|" + String(m.get("name", "")))) % 100) / 99.0

## timers and nerve, every frame. safe = nobody hostile near
static func step(m: Dictionary, delta: float, safe: bool) -> void:
	var c := of(m)
	for k in ["think_t", "commit_t", "say_t", "said_t", "back_cd"]:
		m[k] = maxf(0.0, float(m.get(k, 0.0)) - delta)
	var hp := float(m["hp"])
	if hp < float(m.get("mind_hp", hp)) - 18.0:
		feel(m, "big_hit")
	m["mind_hp"] = maxf(hp, lerpf(float(m.get("mind_hp", hp)), hp, minf(1.0, delta * 1.5)))
	m["safe_t"] = float(m.get("safe_t", 0.0)) + delta if safe else 0.0
	m["nerve"] = minf(float(c["nerve"]), float(m["nerve"]) + (4.0 if float(m["safe_t"]) > 3.0 else 0.6) * delta)
	if safe and float(m["safe_t"]) > CALM_S:
		m["alert"] = false

static func feel(m: Dictionary, what: String) -> void:
	of(m)
	m["nerve"] = clampf(float(m["nerve"]) + float(NERVE[what]), 0.0, float(m["mind"]["nerve"]))

## have they lost their nerve? Two marks (15 down, 40 up) so nobody flickers. Ours never bolt: they are only shaken.
static func broken(m: Dictionary) -> bool:
	var c := of(m)
	if int(m.get("team", 0)) == 0 or float(c["nerve"]) > 500.0 or bool(m.get("captain", false)):
		return false
	if bool(m.get("broken", false)):
		m["broken"] = float(m["nerve"]) < minf(RALLY, float(c["nerve"]) - 5.0)
	else:
		m["broken"] = float(m["nerve"]) < BREAK
	return m["broken"]

## seeing someone new takes a moment. False while they are still taking it in.
## A person already in the fight, or just hit, needs no second look.
static func noticed(m: Dictionary, delta: float, tier: String, roll: float) -> bool:
	if bool(m.get("alert", false)):
		return true
	var c := of(m)
	if not m.has("react_t") or float(m["react_t"]) <= 0.0:
		var r: Array = REACT_ALLY if int(m.get("team", 0)) == 0 else REACT.get(tier, REACT["core"])
		m["react_t"] = clampf(lerpf(r[0], r[1], roll) * float(c["quick"]), float(r[0]), float(r[1]) * 1.2)
	m["react_t"] = float(m["react_t"]) - delta * (2.0 if float(m.get("under_fire", 0.0)) > 0.0 else 1.0)
	if float(m["react_t"]) > 0.0:
		return false
	m["alert"] = true
	m["aim_t"] = 0.0
	return true

## how settled a gun is, 0.55 to 1: it takes a moment to get on target, and again after a move
static func aim(m: Dictionary, delta: float) -> float:
	m["aim_t"] = minf(AIM_S, float(m.get("aim_t", 0.0)) + delta)
	return lerpf(AIM_0, 1.0, float(m["aim_t"]) / AIM_S)

## which foe: near ones, hurt ones, whoever is on a friend; spread out, and stay on the one they have
static func foe_score(m: Dictionary, f: Dictionary, on_them: int, current: bool) -> float:
	var c := of(m)
	var d := Vector2(m["pos"]).distance_to(Vector2(f["pos"]))
	var s := 1.0 / (1.0 + d * 0.45)
	s *= [1.0, 0.72, 0.5, 0.3][mini(on_them, 3)]
	s *= 1.0 + 0.25 * (1.0 - clampf(float(f["hp"]) / 100.0, 0.0, 1.0))
	if Tactics.flanked(m, f):
		s *= 1.0 + 0.2 * float(c["bold"])
	return s * (1.3 if current else 1.0)

## the places worth going to in this room: {cover, flank, back}, each a tile or missing
static func spots(L: Dictionary, rn: String, m: Dictionary, f: Dictionary, taken: Dictionary, gun_range: float) -> Dictionary:
	var out := {}
	var best := {"cover": -INF, "flank": -INF, "back": -INF}
	var me := Vector2(m["pos"])
	var fp := Vector2(f["pos"])
	var fw: Vector2 = Vector2(f.get("face", Vector2.RIGHT))
	fw = fw.normalized() if fw.length() > 0.01 else Vector2.RIGHT
	for tl in L["tiles"].get(rn, []):
		var p := Vector2(tl)
		var walk := p.distance_to(me)
		if taken.has(Vector2i(tl)) or walk < 0.6 or walk > 4.5:
			continue
		var fd := p.distance_to(fp)
		var sc := {}
		if fd > 1.3 and fd <= gun_range and Tactics.in_cover(L, tl):
			sc["cover"] = -walk
		if fd > 0.6 and fd < 2.3 and fw.dot((p - fp).normalized()) < 0.35:
			sc["flank"] = -walk - fw.dot((p - fp).normalized())
		if fd > me.distance_to(fp) + 0.8 and fd <= gun_range:
			sc["back"] = fd - walk * 0.6
		for k in sc:
			if float(sc[k]) > float(best[k]):
				best[k] = sc[k]
				out[k] = Vector2i(tl)
	return out

## what to do next in a fight. v = {gun (they shoot at this distance), has_gun, foe_gun, dist, hp_k, mates, foes,
## in_cover, flanking, foe_busy (someone else has the foe's attention), spots, help (tile beside a fallen friend)}
## Returns {do, at, new}. "attack" is always there.
static func decide(m: Dictionary, v: Dictionary, roll: float) -> Dictionary:
	var c := of(m)
	var cur := String(m.get("plan", "attack"))
	var bold: float = c["bold"]
	var care: float = c["care"]
	var hurt := 1.0 - clampf(float(v["hp_k"]), 0.0, 1.0)
	var fear := 1.0 - clampf(float(m["nerve"]) / 70.0, 0.0, 1.0)
	var sp: Dictionary = v["spots"]
	var s := {"attack": 0.55 + 0.3 * bold}
	if v.has("help"):
		s["help"] = 0.55 + 0.5 * float(c["loyal"]) - 0.25 * fear
	if sp.has("cover") and bool(v["has_gun"]) and bool(v["foe_gun"]) and not bool(v["in_cover"]):
		s["cover"] = 0.35 + 0.4 * care + 0.3 * hurt + 0.3 * fear - 0.15 * bold
	if sp.has("flank") and bool(v["foe_busy"]) and not bool(v["flanking"]) and hurt < 0.6:
		s["flank"] = 0.4 + 0.5 * bold - 0.4 * fear - 0.2 * hurt
	if sp.has("back") and bool(v["has_gun"]) and float(v["dist"]) < 1.7 and not bool(v["foe_gun"]) and float(m.get("back_cd", 0.0)) <= 0.0:
		s["back"] = 0.35 + 0.35 * care + 0.35 * hurt + 0.3 * fear
	var best := "attack"
	var bs := -1.0
	var k := 0
	for a in s:
		var x: float = float(s[a]) * (STICK if a == cur else 1.0) * (0.95 + 0.1 * fposmod(roll * 7.3 + 0.37 * k, 1.0))
		k += 1
		if x > bs:
			bs = x
			best = a
	m["think_t"] = lerpf(THINK_S[0], THINK_S[1], roll) * float(c["quick"])
	var fresh := best != cur
	m["plan"] = best
	if best != "attack":
		m["commit_t"] = COMMIT_S
	if best == "back":
		m["back_cd"] = 5.0
	return {"do": best, "at": v["help"] if best == "help" else sp.get(best, null), "new": fresh}

## should they leave what they are doing to help? n_mates against n_foes in the fight, d = tiles to walk
static func will_join(m: Dictionary, n_mates: int, n_foes: int, d: float) -> bool:
	var c := of(m)
	if broken(m) or float(m["hp"]) < 30.0:
		return false
	var need := clampf(float(n_foes + 1 - n_mates) / 2.0, 0.0, 1.0)
	return need > 0.0 and float(c["loyal"]) * 0.7 + float(c["bold"]) * 0.3 + need * 0.4 > 0.25 + d * 0.05

## a line for what just happened, or "" (they spoke a moment ago, someone else is speaking, or they are quiet types).
## say = the side's own memory: {t, last}
static func speak(m: Dictionary, what: String, say: Dictionary, now: float, roll: float) -> String:
	var c := of(m)
	if float(m.get("say_t", 0.0)) > 0.0 or now - float(say.get("t", -99.0)) < TEAM_SAY_S or roll > float(c["talk"]):
		return ""
	var side := "ally" if int(m.get("team", 0)) == 0 else "enemy"
	var own: Array = data()["lines"].get(String(m.get("race", "")), {}).get(what, [])
	var pool: Array = own if not own.is_empty() and fposmod(roll * 13.0, 1.0) < 0.75 else data()["lines"][side].get(what, own)
	pool = pool.filter(func(x): return x != say.get("last", ""))
	if pool.is_empty():
		return ""
	var txt: String = pool[int(roll * 997.0) % pool.size()]
	say["t"] = now
	say["last"] = txt
	m["say_t"] = SAY_S
	m["said"] = txt
	m["said_t"] = SAY_LIFE
	return txt

## a quiet moment: now and then they look about (doors, a friend, straight ahead). Returns a direction or ZERO.
static func glance(m: Dictionary, delta: float, points: Array, roll: float) -> Vector2:
	m["look_t"] = float(m.get("look_t", 1.0 + roll * 4.0)) - delta
	if float(m["look_t"]) > 0.0:
		return Vector2(m.get("look", Vector2.ZERO))
	m["look_t"] = 2.5 + roll * 3.5
	m["look"] = Vector2.ZERO
	if not points.is_empty() and roll > 0.35:
		var d := Vector2(points[int(roll * 991.0) % points.size()]) - Vector2(m["pos"])
		if d.length() > 0.4:
			m["look"] = d.normalized()
	return m["look"]
