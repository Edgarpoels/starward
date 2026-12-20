extends RefCounted
## One telegraphed melee or thrown attack, resolved on a fixed 60 Hz clock, in the manner of
## Rain Hollow's Keywarden. Used by the boarding and ruin fights.
##
## Ported to GDScript from the game-bosses skill (encounter.mjs) in MengTo/Skills,
## MIT License, Copyright (c) 2026 Meng To. See THIRD_PARTY_NOTICES.md.
##
## The attacker winds up, tracks its target for the first part of the wind-up, then LOCKS its
## direction. Step off the line after the lock and it misses. It strikes once in an active
## window; a raised guard blocks, a dodge (i-frames) evades, a door closing in the way stops
## it short (cover). Then it recovers: that is the punish window.
##
## Distances in metres, in the attacker's frame: +z straight ahead at heading 0, +x to its side.
## step() is called once per tick; the renderer only reads `events` (each consumed once):
## commit, release, strike, hit / block / dodge / miss / cover, recover, ready, cancel.

const HZ := 60

## A few attacks as data rows. windup, swing, recovery in s; tracking = share of the wind-up
## spent aiming; hit_at / active: when the blow lands after release and for how long;
## reach in m; half_angle in radians; height in m above the floor; damage in HP.
const MOVES := {
	"blade":   {"windup": 0.70, "tracking": 0.40, "swing": 0.40, "hit_at": 0.10, "active": 0.12, "recovery": 0.70, "reach": 1.8, "half_angle": 0.45, "height": 1.2, "damage": 14},
	"maul":    {"windup": 1.00, "tracking": 0.40, "swing": 0.55, "hit_at": 0.18, "active": 0.14, "recovery": 0.90, "reach": 2.2, "half_angle": 0.35, "height": 1.0, "damage": 26},
	"hook":    {"windup": 0.98, "tracking": 0.39, "swing": 0.78, "hit_at": 0.23, "active": 0.14, "recovery": 1.22, "reach": 6.5, "half_angle": 0.074, "height": 1.05, "damage": 18},
	"lunge":   {"windup": 0.80, "tracking": 0.45, "swing": 0.50, "hit_at": 0.20, "active": 0.16, "recovery": 0.80, "reach": 3.5, "half_angle": 0.12, "height": 1.1, "damage": 20},
}

## Tiers change how long the tell lasts (Support reads easier, Stretch is quicker).
const TIER_WINDUP := {"support": 1.3, "core": 1.0, "stretch": 0.8}

static func tick_at(seconds: float) -> int:
	return int(ceil(seconds * HZ - 1e-8))

## the key ticks of a move, counted from the start of the wind-up
static func clock(m: Dictionary) -> Dictionary:
	return {
		"lock": tick_at(m["windup"] * m["tracking"]),
		"release": tick_at(m["windup"]),
		"impact": tick_at(m["windup"] + m["hit_at"]),
		"last": int(floor((m["windup"] + minf(m["swing"], m["hit_at"] + m["active"])) * HZ + 1e-8)),
		"recover": tick_at(m["windup"] + m["swing"]),
		"ready": tick_at(m["windup"] + m["swing"] + m["recovery"]),
	}

## a move scaled for the tier (only the wind-up changes)
static func move(id: String, tier: String = "core") -> Dictionary:
	var m: Dictionary = MOVES.get(id, MOVES["blade"]).duplicate()
	m["id"] = id
	m["windup"] = float(m["windup"]) * float(TIER_WINDUP.get(tier, 1.0))
	return m

static func start(target_id, m: Dictionary, facing: float = 0.0) -> Dictionary:
	return {"tick": 0, "state": "windup", "target_id": target_id, "heading": facing,
		"reach": float(m["reach"]), "move": m, "clock": clock(m), "outcome": "", "events": []}

static func _record(f: Dictionary, kind: String, fields: Dictionary = {}) -> void:
	var e := {"tick": f["tick"], "kind": kind}
	e.merge(fields)
	f["events"].append(e)

## One tick. input: {target: {id, x, z, y, radius, height, alive, invulnerable, blocking},
## cover: distance along the locked line to anything blocking it (INF = clear),
## staggered: bool, hp_fraction: the attacker's health 0..1}
static func step(f: Dictionary, input: Dictionary) -> void:
	if f["state"] in ["ready", "cancelled"]:
		return
	var m: Dictionary = f["move"]
	var c: Dictionary = f["clock"]
	var cover: float = input.get("cover", INF)
	var t: int = f["tick"]
	if input.get("staggered", false) or float(input.get("hp_fraction", 1.0)) <= 0.0:
		f["state"] = "cancelled"
		f["reach"] = 0.0
		_record(f, "cancel", {"reason": "stagger" if input.get("staggered", false) else "death"})
		return
	var target: Dictionary = input.get("target", {})
	var live: bool = target.get("id") == f["target_id"] and target.get("alive", true)
	if t < c["lock"] and live:
		f["heading"] = atan2(float(target.get("x", 0.0)), float(target.get("z", 0.0)))
	if t == c["lock"]:
		_record(f, "commit", {"heading": f["heading"]})
	if t == c["release"]:
		f["state"] = "swing"
		f["reach"] = minf(m["reach"], cover)
		_record(f, "release", {"reach": f["reach"]})
	if t >= c["release"] and t <= c["last"] and f["outcome"] == "":
		f["reach"] = minf(f["reach"], cover)          # a closing door shortens it; opening it cannot extend it
	if t == c["impact"]:
		_record(f, "strike", {"reach": f["reach"]})
	if t >= c["impact"] and t <= c["last"] and f["outcome"] == "" and live:
		var hd: float = f["heading"]
		var x: float = target.get("x", 0.0)
		var z: float = target.get("z", 0.0)
		var y: float = target.get("y", 0.0)
		var radius: float = target.get("radius", 0.4)
		var tall: float = target.get("height", 1.8)
		var forward := x * sin(hd) + z * cos(hd)
		var side := x * cos(hd) - z * sin(hd)
		var overlap := absf(side) <= radius + forward * tan(m["half_angle"])
		var in_reach: bool = forward >= 0.0 and forward <= f["reach"] and forward <= cover
		if in_reach and overlap and m["height"] >= y and m["height"] <= y + tall:
			f["reach"] = minf(forward, f["reach"])
			f["outcome"] = "dodge" if target.get("invulnerable", false) else ("block" if target.get("blocking", false) else "hit")
			_record(f, f["outcome"], {"target_id": f["target_id"], "reach": f["reach"],
				"damage": m["damage"] if f["outcome"] == "hit" else 0})
	if t == c["last"] and f["outcome"] == "":
		f["outcome"] = "cover" if f["reach"] < m["reach"] else "miss"
		_record(f, f["outcome"], {"reach": f["reach"]})
	if t == c["recover"]:
		f["state"] = "recovery"
		_record(f, "recover")
	if t == c["ready"]:
		f["state"] = "ready"
		_record(f, "ready")
	f["tick"] = t + 1

## The maths the scene shows at the lock: can this crew member get off the line in time?
## off_line = how far they must move sideways (m), speed in m/s.
static func dodge_hint(f: Dictionary, off_line: float, speed: float) -> Dictionary:
	var c: Dictionary = f["clock"]
	var left := maxf(0.0, (c["impact"] - f["tick"]) / float(HZ))
	var need := off_line / maxf(speed, 0.01)
	return {"contact_s": left, "off_line_m": off_line, "speed": speed, "need_s": need, "can": need < left,
		"text": "contact in %.2f s · %.1f m ÷ %.1f m/s = %.2f s%s" % [left, off_line, speed, need, "" if need < left else "  too slow!"]}

# --- the owner's rules for crowds and captains ---------------------------------------------------

const MAX_ATTACKERS := 3        # no fair-fight token: up to three foes may go for one crew member

static func may_attack(attackers_on_target: int) -> bool:
	return attackers_on_target < MAX_ATTACKERS

## the enemy captain decides to run for the escape pod
static func captain_flees(hp_fraction: float, crew_left_fraction: float, bridge_falling: bool) -> bool:
	return hp_fraction < 0.35 or crew_left_fraction < 0.34 or bridge_falling

## can the chaser cut him off before the pod?
static func catch_check(captain_m: float, captain_v: float, chaser_m: float, chaser_v: float) -> Dictionary:
	var t1 := captain_m / maxf(captain_v, 0.01)
	var t2 := chaser_m / maxf(chaser_v, 0.01)
	return {"captain_s": t1, "chaser_s": t2, "catch": t2 < t1,
		"text": "he: %.0f m ÷ %.1f m/s = %.1f s · you: %.0f m ÷ %.1f m/s = %.1f s" % [captain_m, captain_v, t1, chaser_m, chaser_v, t2]}

## damage after the position multipliers (behind ×2, staggered ×1.6)
static func damage(base: float, from_behind: bool, staggered: bool) -> Dictionary:
	var k := 2.0 if from_behind else (1.6 if staggered else 1.0)
	return {"damage": roundf(base * k), "mult": k}

## the same attack three times, for tests and demos: "hold", "dodge", "block", "sidestep", "door"
static func replay(choice: String = "hold", id: String = "hook") -> Dictionary:
	var m := move(id)
	var f := start("crew", m)
	var c: Dictionary = f["clock"]
	var moved_at := tick_at(m["windup"] * 0.67)
	for t in c["ready"] + 1:
		var moved: bool = t >= moved_at
		step(f, {
			"target": {"id": "crew", "z": minf(5.0, m["reach"] - 0.3), "x": 1.5 if moved and choice == "sidestep" else 0.0,
				"invulnerable": choice == "dodge" and t >= c["impact"] - 2 and t <= c["impact"] + 2,
				"blocking": choice == "block" and moved},
			"cover": 1.0 if choice == "door" and moved else INF,
		})
	return f
