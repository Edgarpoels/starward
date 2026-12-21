extends RefCounted
## Hand-to-hand for the boarding RTS and the ruins, through StrikeClock (the Rain Hollow port):
## every blow is a data row with a readable wind-up, an aim lock, one resolved strike and a recovery
## (the punish window). This adapter keeps the scenes simple: they pass the attacker, the target and
## the steady damage rate the fight rules give; it runs the 60 Hz clock and hands back game events.
##
## Positions are in tiles (2 m). Melee pairs square up at arm's length (Locomotion.ARM_M), so the
## clock sees the target at arm's length along the line between them, plus however far the target
## has really moved since the aim locked: stand still and it lands, step off the line and it misses.

const SC = preload("res://src/sim/StrikeClock.gd")
const Locomotion = preload("res://src/sim/Locomotion.gd")
const TILE := 2.0
const DT := 1.0 / 60.0
const POISE := 100.0
const POISE_HIT := {"blade": 25.0, "maul": 45.0, "lunge": 30.0, "hook": 35.0}
const STAGGER_S := 1.2
const STAMINA := 100.0
const BLOCK_COST := 25.0
const DODGE_S := 0.35             # i-frames in the middle of a dodge roll
const DODGE_M := 1.2              # how far the roll carries them sideways
const GLINT := 0.6                # the tell flashes at 60 % of the wind-up

## the move this fighter throws: the captain has a signature move (a chain hook, long and narrow,
## easy to read and to sidestep); heavy races swing a maul, quick ones lunge, the rest use a blade
static func move_id(m: Dictionary) -> String:
	if bool(m.get("captain", false)):
		return "hook" if int(m.get("blows", 0)) % 3 == 2 else "maul"
	match String(m.get("race", "")):
		"vaurak", "oort":
			return "maul"
		"krellid", "sylvari":
			return "lunge"
	return "blade"

## how many are already attacking this target (winding up, striking or recovering)
static func attackers_on(target: Dictionary, everyone: Array) -> int:
	var n := 0
	for o in everyone:
		var f = o.get("strike", null)
		if f != null and is_same(o.get("strike_on", null), target) and String(f["state"]) in ["windup", "swing", "recovery"]:
			n += 1
	return n

static func busy(m: Dictionary) -> bool:
	var f = m.get("strike", null)
	return f != null and String(f["state"]) in ["windup", "swing"]

## is the attacker behind the target? (the target faces away from them)
static func behind(m: Dictionary, t: Dictionary) -> bool:
	var to_att: Vector2 = Vector2(m["pos"]) - Vector2(t["pos"])
	var fw: Vector2 = t.get("face", Vector2(1, 0))
	return to_att.length() > 0.01 and fw.dot(to_att.normalized()) < -0.35

## the guard: a fighter in guard stance with stamina left raises it
static func blocking(t: Dictionary) -> bool:
	return String(t.get("stance", "")) == "guard" and float(t.get("stamina", STAMINA)) >= BLOCK_COST

## one frame of melee: start a blow when free (and fewer than 3 are on the target), run the clock,
## return what happened. rate = damage per second the fight rules give; tier = support/core/stretch;
## everyone = all fighters (for the three-attacker limit); roll = 0..1 random for the pause between blows.
static func engage(m: Dictionary, t: Dictionary, rate: float, delta: float, tier: String, everyone: Array, roll: float) -> Array:
	var out: Array = []
	var f = m.get("strike", null)
	if f == null or String(f["state"]) in ["ready", "cancelled"] or not is_same(m.get("strike_on", null), t):
		if f != null and not is_same(m.get("strike_on", null), t) and String(f["state"]) in ["windup", "swing"]:
			out.append({"ev": "cancel"})
		m["strike_cd"] = float(m.get("strike_cd", 0.0)) - delta
		if float(m["strike_cd"]) > 0.0 or float(m.get("stagger_t", 0.0)) > 0.0:
			return out
		if not SC.may_attack(attackers_on(t, everyone)):
			m["strike"] = null
			return out
		var mv: Dictionary = SC.move(move_id(m), tier)
		# the same damage per second as the steady rule, now in one blow per cycle
		mv["damage"] = rate * (float(mv["windup"]) + float(mv["swing"]) + float(mv["recovery"]))
		var d: Vector2 = Vector2(t["pos"]) - Vector2(m["pos"])
		f = SC.start(1, mv, atan2(d.x, d.y))
		m["strike"] = f
		m["strike_on"] = t
		m["strike_acc"] = 0.0
		m["blows"] = int(m.get("blows", 0)) + 1
		m.erase("lock_tpos")
		out.append({"ev": "windup", "move": String(mv["id"]), "windup_s": float(mv["windup"]),
			"impact_s": float(mv["windup"]) + float(mv["hit_at"]), "glint_s": float(mv["windup"]) * GLINT})
	var mv2: Dictionary = f["move"]
	m["strike_acc"] = float(m.get("strike_acc", 0.0)) + delta
	while float(m["strike_acc"]) >= DT - 1e-6 and not String(f["state"]) in ["ready", "cancelled"]:
		m["strike_acc"] = float(m["strike_acc"]) - DT
		var d2: Vector2 = Vector2(t["pos"]) - Vector2(m["pos"])
		var dir: Vector2 = d2.normalized() if d2.length() > 0.01 else Vector2(0, 1)
		# squared up at arm's length; after the lock, how far the target has really moved counts
		var rel: Vector2 = dir * Locomotion.ARM_M
		if m.has("lock_tpos"):
			var at_lock: Vector2 = m["lock_tpos"]
			var lock_dir: Vector2 = Vector2(sin(float(f["heading"])), cos(float(f["heading"])))
			rel = lock_dir * Locomotion.ARM_M + (Vector2(t["pos"]) - at_lock) * TILE
		SC.step(f, {"target": {"id": 1, "x": rel.x, "z": rel.y, "alive": float(t["hp"]) > 0.0,
			"invulnerable": float(t.get("dodge_t", 0.0)) > 0.0, "blocking": blocking(t)},
			"staggered": float(m.get("stagger_t", 0.0)) > 0.0, "hp_fraction": 1.0 if float(m["hp"]) > 0.0 else 0.0,
			"cover": float(m.get("cover_m", INF))})
		for e in f["events"]:
			var k := String(e["kind"])
			match k:
				"commit":
					m["lock_tpos"] = Vector2(t["pos"])    # the aim is locked: from here, the target moving away counts
					out.append({"ev": "lock", "heading": float(e["heading"]), "contact_s": float(f["clock"]["impact"] - f["tick"]) / SC.HZ})
				"release", "strike", "recover":
					out.append({"ev": k})
				"hit":
					var dm: Dictionary = SC.damage(float(e["damage"]), behind(m, t), float(t.get("stagger_t", 0.0)) > 0.0)
					t["poise"] = float(t.get("poise", POISE)) - float(POISE_HIT.get(String(mv2["id"]), 25.0))
					var staggered := false
					if float(t["poise"]) <= 0.0:
						t["poise"] = POISE
						t["stagger_t"] = STAGGER_S
						staggered = true
					out.append({"ev": "hit", "dmg": float(dm["damage"]), "mult": float(dm["mult"]), "stagger": staggered, "behind": float(dm["mult"]) >= 2.0})
				"block":
					t["stamina"] = maxf(0.0, float(t.get("stamina", STAMINA)) - BLOCK_COST)
					out.append({"ev": "block"})
				"dodge", "miss", "cover":
					out.append({"ev": k})
				"ready":
					m["strike_cd"] = 0.25 + roll * 0.5                 # a pause between blows, never in step
					out.append({"ev": "ready"})
				"cancel":
					out.append({"ev": "cancel"})
		f["events"].clear()
	# planted while winding up and swinging: facing the locked line
	if String(f["state"]) in ["windup", "swing"]:
		var hd := float(f["heading"])
		m["face"] = Vector2(sin(hd), cos(hd))
	return out

## per frame for everyone: stagger, stamina and dodge timers run down
static func tick_timers(m: Dictionary, delta: float) -> void:
	m["stagger_t"] = maxf(0.0, float(m.get("stagger_t", 0.0)) - delta)
	m["dodge_t"] = maxf(0.0, float(m.get("dodge_t", 0.0)) - delta)
	m["stamina"] = minf(STAMINA, float(m.get("stamina", STAMINA)) + 12.0 * delta)

## the dodge maths shown on a crew member who is being aimed at (none on Stretch)
static func dodge_text(m_att: Dictionary, tier: String) -> String:
	if tier == "stretch":
		return ""
	var f = m_att.get("strike", null)
	if f == null or String(f["state"]) != "windup":
		return ""
	var mv: Dictionary = f["move"]
	var off := 0.4 + Locomotion.ARM_M * tan(float(mv["half_angle"]))     # out of the blow's cone
	var h: Dictionary = SC.dodge_hint(f, off, Locomotion.RUN_MS)
	# short, so it fits over one head: "0.8 m ÷ 3.5 = 0.23 s < 0.58 s" (the time to step out against the time to contact)
	var ok: bool = h["can"]
	return "%.1f m ÷ %.1f = %.2f s %s %.2f s%s" % [off, Locomotion.RUN_MS, float(h["need_s"]), "<" if ok else ">", float(h["contact_s"]),
		("  dodge!" if tier == "support" and ok else "") if ok else "  too slow"]
