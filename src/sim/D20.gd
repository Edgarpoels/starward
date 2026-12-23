extends RefCounted
## The fight dice for boarding and ruins (owner, 23 Dec: "use a d20, the old 3.5 open source system, adapt it to
## our needs ... as a real-time game, like Baldur's Gate"). How it works and why: docs/d20-fights.md.
##
## OPEN GAME CONTENT: the rule numbers in this file (d20 + bonus against a defence of 10 + bonuses, ability modifiers,
## base attack bonus, natural 1 and 20, critical threats, cover, flanking, fighting defensively, touch attacks,
## saving throws and grappling) are adapted from the v3.5 System Reference Document under the Open Game License 1.0a.
## See docs/licences/OGL-1.0a.md. Names, characters, story and art are not Open Game Content.
##
## Fights run in real time and can be paused. A ROUND is 6 seconds; a gun fires SHOTS times a round, a blow lands when its
## swing does (Strikes.gd), and every one of them is one roll. Health stays on the game's own scale of about 100.

const Gear = preload("res://src/sim/Gear.gd")
const Tactics = preload("res://src/sim/Tactics.gd")

const ROUND_S := 6.0
const SHOTS := {"smg": 10, "pistol": 7, "arc": 7, "heavy": 8, "launcher": 4, "grenadier": 4}     # shots in a round, by weapon family; anything else 6
const HOLD_TRY_S := 2.0             # a grapple is tried again this often
const USUAL := 0.65                 # equal fighters in the open hit on 8 or more: 13 faces in 20
const COVER := 4                    # behind a console or a door frame
const FLANK := 2                    # from the side or behind, and the target loses their Dexterity
const SHIELD_K := 6.5               # a riot shield (0.6) → +4
const HELP := {"support": 1}        # our crew only: a steadier hand on Support
const RUNNING := 2                  # shooting at someone on the run
const HIGH := 1                     # from higher ground
const STANCE := {"attack": [2, -2], "guard": [-5, 5], "grapple": [0, 0]}     # [to hit, defence]: a charge; all-out defence
const DEX := {"human": 10, "terran": 10, "sol": 10, "krellid": 12, "sylvari": 14, "vaurak": 8, "aethel": 16, "oort": 10, "pyre": 8, "construct": 8}
const CON := {"human": 10, "terran": 10, "sol": 10, "krellid": 12, "sylvari": 8, "vaurak": 14, "aethel": 6, "oort": 12, "pyre": 16, "construct": 18}
const SAVE_GLUE := 17               # Reflex, against foam
const SAVE_STUN := 15               # Fortitude, against a stun weapon

static func mod(score: int) -> int:
	return floori((score - 10) / 2.0)

## who they are in numbers. Worked out from race, name, training and missions, so old saves need nothing new.
static func sheet(m: Dictionary) -> Dictionary:
	if m.has("d20"):
		return m["d20"]
	var race := String(m.get("race", "human"))
	var h := absi(hash("d20|%s|%s" % [m.get("name", ""), race]))
	var own := [h % 3 - 1, (h / 7) % 3 - 1, (h / 49) % 3 - 1]            # each person: a point or so either way, twice over
	var str_score := 10 + roundi((float(Gear.STRENGTH.get(race, 1.0)) - 1.0) * 14.0) + int(own[0]) * 2
	var src: Dictionary = m.get("src", {})
	var level := int(m.get("lv", 2))
	var fighter := true
	if not src.is_empty():
		level = int(((src.get("skills", {}) as Dictionary).get("Combat", {}) as Dictionary).get("level", 1)) + 1
		fighter = String(src.get("role", "")) in ["Fighter", "captain"]
	level += Tactics.rank_of(int(src.get("missions", 0)))                  # each rank earned in the field is a level
	if bool(m.get("captain", false)):
		level += 1
	var sh := {"str": str_score, "dex": int(DEX.get(race, 10)) + int(own[1]) * 2, "con": int(CON.get(race, 10)) + int(own[2]) * 2,
		"level": level, "bab": level if fighter else ceili(level * 0.75)}
	sh["fort"] = 2 + level / 2 + mod(sh["con"])
	sh["ref"] = level / 3 + mod(sh["dex"])
	m["d20"] = sh
	return sh

## armour worn, as a defence bonus: 11 × A ÷ (1 + A), so each plate more adds less. A = 0.3 → +3, 1 → +6, 3 → +8
static func armour_bonus(a: float) -> int:
	return roundi(11.0 * a / (1.0 + a))

## what the target needs beating by. c = {flank, cover, running, touch, pierce (share of armour ignored), claws}
static func defence(f: Dictionary, c: Dictionary) -> Array:
	var sh := sheet(f)
	var fst: Dictionary = f["st"]
	var parts := [["", 10]]
	var dx := mod(sh["dex"])
	var held := float(f.get("stun", 0.0)) > 0.0 or float(f.get("glue", 0.0)) > 0.0 or float(f.get("stagger_t", 0.0)) > 0.0
	if dx != 0 and not (dx > 0 and (bool(c.get("flank", false)) or held)):
		parts.append(["quick" if dx > 0 else "slow", dx])
	if not bool(c.get("touch", false)):
		var ar := armour_bonus(float(fst["armour"]) * (1.0 - float(c.get("pierce", 0.0))) * (1.5 if bool(c.get("claws", false)) else 1.0))
		if ar > 0:
			parts.append(["armour", ar])
	if float(fst["shield"]) > 0.0 and not bool(c.get("flank", false)) and String(f.get("stance", "")) != "grapple":
		parts.append(["shield", roundi(float(fst["shield"]) * SHIELD_K)])
	if bool(c.get("cover", false)):
		parts.append(["cover", COVER])
	if bool(c.get("running", false)):
		parts.append(["running", RUNNING])
	var sd: int = STANCE.get(String(f.get("stance", "attack")), [0, 0])[1]
	if sd != 0:
		parts.append(["guard" if sd > 0 else "attacking", sd])
	return parts

static func to_hit(m: Dictionary, gun: bool, c: Dictionary) -> Array:
	var sh := sheet(m)
	var parts := [["training", int(sh["bab"])]]
	var am := mod(sh["dex"] if gun else sh["str"])
	if am != 0:
		parts.append(["aim" if gun else "strength", am])
	if bool(c.get("flank", false)):
		parts.append(["flank", FLANK])
	if bool(c.get("high", false)):
		parts.append(["height", HIGH])
	if gun and String(m.get("race", "")) in ["human", "terran", "sol"]:
		parts.append(["drill", 1])                             # humans are drilled with guns
	if int(c.get("help", 0)) > 0:
		parts.append(["steady hand", int(c["help"])])
	var un := int(c.get("unsteady", 0))
	if un > 0:
		parts.append(["unsteady", -un])
	var sa: int = STANCE.get(String(m.get("stance", "attack")), [0, 0])[0]
	if sa != 0:
		parts.append(["attacking" if sa > 0 else "guard", sa])
	return parts

static func total(parts: Array) -> int:
	var n := 0
	for p in parts:
		n += int(p[1])
	return n

## the lowest roll that hits, 2 to 20: a 1 always misses and a 20 always hits
static func need(bonus: int, def: int) -> int:
	return clampi(def - bonus, 2, 20)

static func chance(bonus: int, def: int) -> float:
	return (21 - need(bonus, def)) / 20.0

## the dice whose average is nearest to a: [how many, sides, plus]. About a quarter of the blow is the flat part.
static func dice_for(a: float) -> Array:
	if a < 0.5:
		return [0, 4, 0]                                   # foam: it sticks, it does not hurt
	var best := [1, 4, 0]
	var bd := INF
	for s in [6, 8, 10, 12, 4]:
		for n in range(1, 7):
			var plus := maxi(0, roundi(a - n * (s + 1) / 2.0))
			var d := absf(n * (s + 1) / 2.0 + plus - a) * 3.0 + absf(plus - a * 0.25) + n * 0.3
			if d < bd:
				bd = d
				best = [n, s, plus]
	return best

static func avg(d: Array) -> float:
	return int(d[0]) * (int(d[1]) + 1) / 2.0 + int(d[2])

static func dice_text(d: Array) -> String:
	return "%dd%d%s" % [d[0], d[1], "+%d" % d[2] if int(d[2]) > 0 else ""]

## the dice for one blow or shot. every_s = the time one takes; k = anything that scales it (tier, claws, rank...)
static func damage_dice(m: Dictionary, gun: bool, every_s: float, k: float) -> Array:
	var st: Dictionary = m["st"]
	var base: float = float(st["gun_dmg"]) if gun else float(st["melee"]) * (1.0 + 0.1 * mod(sheet(m)["str"]))
	return dice_for(base * k * every_s / USUAL)

static func roll_dice(d: Array, rng: RandomNumberGenerator) -> int:
	var n := int(d[2])
	for i in int(d[0]):
		n += rng.randi_range(1, int(d[1]))
	return n

## one attack, start to finish: {roll, bonus, def, need, hit, crit, dmg, dice, ...}
## c as in defence(), plus unsteady, high, no_crit (Support: nobody lands a critical on our crew)
static func attack(m: Dictionary, f: Dictionary, gun: bool, every_s: float, k: float, c: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var tp := to_hit(m, gun, c)
	var dp := defence(f, c)
	var bonus := total(tp)
	var df := total(dp)
	var r := rng.randi_range(1, 20)
	var hit := r == 20 or (r != 1 and r + bonus >= df)
	var crit := false
	if hit and not bool(c.get("no_crit", false)):
		var threat := 20 - roundi(Gear.ab(m["st"], gun, "crit") * 20.0)       # Keen: a wider threat
		if r >= threat:
			crit = r == 20 and bonus + 20 < df or rng.randi_range(1, 20) + bonus >= df      # the second roll confirms it
	var dice := damage_dice(m, gun, every_s, k)
	var dmg := 0
	if hit:
		dmg = roll_dice(dice, rng) + (roll_dice(dice, rng) if crit else 0)
	return {"roll": r, "bonus": bonus, "def": df, "need": need(bonus, df), "hit": hit, "crit": crit, "dmg": dmg, "dice": dice,
		"hit_parts": tp, "def_parts": dp, "gun": gun}

static func save(f: Dictionary, which: String, dc: int, rng: RandomNumberGenerator) -> Dictionary:
	var b := int(sheet(f)[which])
	var r := rng.randi_range(1, 20)
	return {"roll": r, "bonus": b, "dc": dc, "ok": r == 20 or (r != 1 and r + b >= dc)}

## a grapple: both roll d20 + training + strength; the attacker must win. Heavy races are hard to hold (+4 a size).
static func grapple(m: Dictionary, f: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var a := rng.randi_range(1, 20) + grapple_bonus(m)
	var b := rng.randi_range(1, 20) + grapple_bonus(f)
	return {"a": a, "b": b, "ok": a > b}

static func grapple_bonus(m: Dictionary) -> int:
	return int(sheet(m)["bab"]) + mod(sheet(m)["str"]) + (4 if float(m["st"]["mass"]) >= 130.0 else 0)

static func _sum(parts: Array) -> String:
	var out := ""
	for p in parts:
		var n := int(p[1])
		if out == "":
			out = str(n) + ("" if String(p[0]) == "" else " " + String(p[0]))
		else:
			out += " %s %d %s" % ["+" if n >= 0 else "−", absi(n), p[0]]
	return out

static func _signed(n: int) -> String:
	return ("+ %d" % n) if n >= 0 else ("− %d" % -n)

## the line in the log
static func line(m: Dictionary, f: Dictionary, a: Dictionary, tier: String) -> String:
	var res := "miss"
	if a["hit"] and int(a["dice"][0]) == 0:
		return "%s → %s: %d %s = %d, needs %d: hit" % [m["name"], f["name"], a["roll"], _signed(a["bonus"]), int(a["roll"]) + int(a["bonus"]), a["def"]]
	if a["hit"]:
		res = "%s −%d" % ["CRITICAL!" if a["crit"] else "hit", a["dmg"]]
	elif int(a["roll"]) == 1:
		res = "a 1 always misses"
	var s := "%s → %s: %d %s = %d, needs %d: %s" % [m["name"], f["name"], a["roll"], _signed(a["bonus"]), int(a["roll"]) + int(a["bonus"]), a["def"], res]
	if a["hit"] and tier != "support":
		s += " (%s%s)" % [dice_text(a["dice"]), " twice" if a["crit"] else ""]
	return s

## the [?] card: the odds of the fight on screen, both ways
static func card(m: Dictionary, f: Dictionary, a: Dictionary, back: Dictionary, a_s: float, b_s: float, tier: String) -> Array:
	var need_a := int(a["need"])
	var p := chance(a["bonus"], a["def"])
	var q := chance(back["bonus"], back["def"])
	var e := p * avg(a["dice"])
	var e2 := q * avg(back["dice"])
	if int(a["dice"][0]) == 0:                             # a foam gun: what matters is whether it sticks
		var stick := 1.0 - (21 - need(int(sheet(f)["ref"]), SAVE_GLUE)) / 20.0
		return ["Your bonus: %s = %d." % [_sum(a["hit_parts"]), a["bonus"]], "Their defence: %s = %d. Foam only has to touch, so armour does not count." % [_sum(a["def_parts"]), a["def"]],
			"You need %d or more: %d faces in 20 = %d%%." % [need_a, 21 - need_a, roundi(p * 100)],
			"Foam does no damage. They roll 20-sided + %d and need %d to pull free, so it sticks %d%% of the time." % [sheet(f)["ref"], SAVE_GLUE, roundi(stick * 100)],
			"Hit and stick: %.2f × %.2f = %.2f of your shots." % [p, stick, p * stick]]
	var hits := ceili(maxf(1.0, float(f["hp"])) / maxf(0.1, avg(a["dice"])))
	match tier:
		"support":
			return ["%s rolls a 20-sided dice and adds %d." % [m["name"], a["bonus"]],
				"To hit %s the total must reach %d, so a %d or more hits." % [f["name"], a["def"], need_a],
				"That is %d of the 20 faces: %d%%." % [21 - need_a, roundi(p * 100)],
				"A hit does about %d. %s has %d health: about %d hits." % [roundi(avg(a["dice"])), f["name"], ceili(float(f["hp"])), hits],
				"To hit more often: get behind them, or wait for them to leave cover."]
		"stretch":
			return ["Your bonus: %s = %d." % [_sum(a["hit_parts"]), a["bonus"]], "Their defence: %s = %d." % [_sum(a["def_parts"]), a["def"]],
				"P(hit) = (21 − %d) ÷ 20 = %.2f.  Mean damage of %s = %d × %.1f + %d = %.1f." % [need_a, p, dice_text(a["dice"]), a["dice"][0], (int(a["dice"][1]) + 1) / 2.0, a["dice"][2], avg(a["dice"])],
				"Expected damage = %.2f × %.1f = %.1f every %.1f s. Theirs: %.2f × %.1f = %.1f every %.1f s." % [p, avg(a["dice"]), e, a_s, q, avg(back["dice"]), e2, b_s],
				"P(at least one hit in a round) = 1 − (1 − %.2f)^%d = %.2f. Which helps you more: +2 to hit, or +2 damage?" % [p, roundi(ROUND_S / a_s), 1.0 - pow(1.0 - p, roundi(ROUND_S / a_s))]]
	return ["Your bonus: %s = %d." % [_sum(a["hit_parts"]), a["bonus"]], "Their defence: %s = %d." % [_sum(a["def_parts"]), a["def"]],
		"You need %d − %d = %d or more: %d faces in 20 = %d%%." % [a["def"], a["bonus"], need_a, 21 - need_a, roundi(p * 100)],
		"Average damage %.1f × %.2f = %.1f an attack. They do %.1f × %.2f = %.1f to you." % [avg(a["dice"]), p, e, avg(back["dice"]), q, e2],
		"%s has %d health: about %d ÷ %.1f = %d attacks to put them down." % [f["name"], ceili(float(f["hp"])), ceili(float(f["hp"])), e, ceili(maxf(1.0, float(f["hp"])) / maxf(0.1, e))]]

static func gun_s(m: Dictionary) -> float:
	var fam := Gear.family_of(String(m["st"]["gun"]))
	return ROUND_S / float(SHOTS.get(String(fam[0]) if not fam.is_empty() else "", 6))

## gun_step runs a gun's rhythm: true on the frame it fires.
static func gun_step(m: Dictionary, delta: float, fi: int) -> bool:
	if int(m.get("gun_foe", -1)) != fi:
		m["gun_foe"] = fi
		m["gun_t"] = maxf(float(m.get("gun_t", 0.0)), 0.4 + 0.1 * (absi(hash(m.get("name", ""))) % 9))     # taking aim; nobody in step
	m["gun_t"] = float(m.get("gun_t", 0.0)) - delta
	if float(m["gun_t"]) > 0.0:
		return false
	m["gun_t"] = gun_s(m)
	return true

## the circumstances, from the scene's own cover and flank flags
static func situation(m: Dictionary, f: Dictionary, gun: bool, mods: Dictionary, aim: float, tier: String) -> Dictionary:
	return {"flank": bool(mods.get("flank", false)), "cover": bool(mods.get("cover", false)),
		"running": gun and float(f.get("spd", 0.0)) > 1.0,
		"touch": gun and float(m["st"]["glue"]) > 0.0 and float(m["st"]["gun_dmg"]) <= 0.0,          # foam only has to touch
		"pierce": Gear.ab(m["st"], gun, "pierce"), "claws": not gun and String(m.get("race", "")) == "krellid",
		"unsteady": roundi((1.0 - aim) * 8.0) if gun else 0,
		"help": int(HELP.get(tier, 0)) if int(m.get("team", 0)) == 0 else 0,
		"no_crit": tier == "support" and int(f.get("team", 0)) == 0}

## seconds one blow takes, from wind-up to ready
static func blow_s(m: Dictionary, tier: String) -> float:
	var f = m.get("strike", null)
	var mv: Dictionary = f["move"] if f != null else preload("res://src/sim/StrikeClock.gd").move(preload("res://src/sim/Strikes.gd").move_id(m), tier)
	return float(mv["windup"]) + float(mv["swing"]) + float(mv["recovery"])

# --- what happened: added up as the fight goes, shown only by the DICE button once it is over -----------------------
static var sides: Array = [{}, {}]      # 0 us, 1 them: {n, hits, odds (the hits to expect), best (damage), text}
static var last_other := ""             # the last roll that was not a shot: a grapple, a decoy, damage control

static func forget() -> void:
	sides = [{}, {}]
	last_other = ""

static func rolled() -> bool:
	return not (sides[0] as Dictionary).is_empty() or not (sides[1] as Dictionary).is_empty() or last_other != ""

static func note(side: int, a: Dictionary, dmg: float, texts: Dictionary) -> void:
	var s: Dictionary = sides[side]
	s["n"] = int(s.get("n", 0)) + 1
	s["hits"] = int(s.get("hits", 0)) + (1 if bool(a["hit"]) else 0)
	s["odds"] = float(s.get("odds", 0.0)) + chance(int(a["bonus"]), int(a["def"]))
	if bool(a["hit"]) and dmg > float(s.get("best", 0.0)):
		s["best"] = dmg
		s["text"] = texts

static func note_line(text: String) -> void:
	last_other = text

## the fight in a few lines, for the player's level
static func review(tier: String) -> Array:
	if not rolled():
		return ["No dice were rolled in this fight."]
	var out := []
	for k in 2:
		var s: Dictionary = sides[k]
		var who: String = ["You", "They"][k]
		if s.is_empty():
			out.append("%s did not attack." % who)
			continue
		var n := int(s["n"])
		var t := "%s hit %d times in %d." % [who, int(s["hits"]), n]
		if tier != "support":
			t = "%s hit %d in %d = %d%%. The odds said about %d." % [who, int(s["hits"]), n, roundi(100.0 * float(s["hits"]) / n), roundi(float(s["odds"]))]
		if tier == "stretch":
			t += " (Add up every chance: ΣP = %.1f.)" % float(s["odds"])
		out.append(t)
	for k in 2:
		if (sides[k] as Dictionary).has("text"):
			out.append(["Your best. ", "Their best. "][k] + String(sides[k]["text"][tier]))
	if last_other != "" and tier != "support":
		out.append(last_other)
	return out

## one roll of a fight on foot, with its working
static func explain(m: Dictionary, f: Dictionary, a: Dictionary, tier: String) -> String:
	var s := line(m, f, a, tier) + "."
	if tier != "support":
		s += " Bonus: %s. Defence: %s." % [_sum(a["hit_parts"]), _sum(a["def_parts"])]
	if tier == "stretch":
		s += " P = (21 − %d) ÷ 20 = %.2f." % [a["need"], chance(a["bonus"], a["def"])]
	return s

static func note_attack(m: Dictionary, f: Dictionary, a: Dictionary) -> void:
	var t := {}
	for tier in ["support", "core", "stretch"]:
		t[tier] = explain(m, f, a, tier)
	note(0 if int(m["team"]) == 0 else 1, a, float(a.get("dmg", 0.0)), t)
