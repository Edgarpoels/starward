extends RefCounted
## The fight dice for ships (owner, 23 Dec: "use the modified d20 for space fights, but not show the maths").
## The same idea as src/sim/D20.gd: d20 + the gunner's bonus against the target ship's defence. How and why: docs/d20-fights.md.
##
## OPEN GAME CONTENT, as D20.gd: the rule numbers in this file, under the Open Game License 1.0a (docs/licences/OGL-1.0a.md).
##
## In space the player has already aimed, so a shot that is on target always lands. The roll decides HOW WELL:
## a poor roll glances off for a quarter, a good one bites in full, a critical finds a weak spot for double.
## Average damage is the same as before the dice; training, dodging, scanning and range now move it.

const D20 = preload("res://src/sim/D20.gd")
const GLANCE := 0.25
const FULL := 1.28                  # so that the usual shot (65% good) averages 1.0 with glances and criticals counted
const RANGE_STEP := 200.0           # m: −2 for each full step beyond the first
const DODGE_STEP := 25.0            # m/s across the line of fire for each +1 defence
const MISSILE_SEEKER := 4           # a missile steers itself
const POINT_DEFENCE := 13           # what a missile must roll to slip past guns or decoys

static func size_mod(mass_t: float) -> int:
	return 0 if mass_t <= 80.0 else (-1 if mass_t <= 300.0 else (-2 if mass_t <= 1200.0 else -4))

## c = {crew: gunner's bonus, scanned, r (m), flank, missile, name, foe, pilot: target pilot's bonus, across (m/s), mass_t, stunned}
static func shot(mj: float, c: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var hp := [["gunner", int(c.get("crew", 2))]]
	if bool(c.get("scanned", false)):
		hp.append(["scanned", 2])
	if bool(c.get("flank", false)):
		hp.append(["from behind", D20.FLANK])
	if bool(c.get("missile", false)):
		hp.append(["seeker", MISSILE_SEEKER])
	else:
		var steps := int(float(c.get("r", 0.0)) / RANGE_STEP)
		if steps > 0:
			hp.append(["range", -2 * mini(steps, 4)])
	var dp := [["", 10]]
	var sz := size_mod(float(c.get("mass_t", 60.0)))
	if sz != 0:
		dp.append(["big target", sz])
	if not bool(c.get("stunned", false)):
		dp.append(["pilot", int(c.get("pilot", 1))])
		var dodge := mini(int(float(c.get("across", 0.0)) / DODGE_STEP), 4)
		if dodge > 0:
			dp.append(["dodging", dodge])
	var bonus := D20.total(hp)
	var df := D20.total(dp)
	var r := rng.randi_range(1, 20)
	var hit := r == 20 or (r != 1 and r + bonus >= df)
	var crit := hit and r == 20 and rng.randi_range(1, 20) + bonus >= df
	var k := (FULL * (2.0 if crit else 1.0)) if hit else GLANCE
	return {"roll": r, "bonus": bonus, "def": df, "need": D20.need(bonus, df), "hit": hit, "crit": crit, "mj": mj * k, "full": mj, "k": k,
		"hit_parts": hp, "def_parts": dp, "who": c.get("name", "Gunner"), "foe": c.get("foe", "target")}

## what the player reads in the log: words, never numbers from the dice
static func words(a: Dictionary) -> String:
	return " (a perfect hit!)" if a["crit"] else ("" if a["hit"] else " (glances off)")

## something breaks if the engineer fails: d20 + Engineering against 5 + a third of the MJ that got through
static func save(bonus: int, dc: int, rng: RandomNumberGenerator) -> Dictionary:
	var r := rng.randi_range(1, 20)
	return {"roll": r, "bonus": bonus, "dc": dc, "ok": r == 20 or (r != 1 and r + bonus >= dc)}

## one line of the DICE card
static func line(a: Dictionary, tier: String) -> String:
	var res := "glances off, ¼ damage" if not a["hit"] else ("CRITICAL, double damage" if a["crit"] else "full hit")
	var s := "%s → %s: rolled %d %s = %d, needed %d: %s, %.1f MJ." % [a["who"], a["foe"], a["roll"], D20._signed(a["bonus"]), int(a["roll"]) + int(a["bonus"]), a["def"], res, a["mj"]]
	if tier != "support":
		s += " Bonus: %s. Defence: %s." % [D20._sum(a["hit_parts"]), D20._sum(a["def_parts"])]
	if tier == "stretch":
		s += " P = (21 − %d) ÷ 20 = %.2f; MJ = %.1f × %.2f." % [a["need"], D20.chance(a["bonus"], a["def"]), a["full"], a["k"]]
	return s
