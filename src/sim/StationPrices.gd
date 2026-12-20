extends RefCounted
## What a race's station charges you, and pays you (star map: fuel, hull repairs, buying your cargo).
## One rule for all three: the station's base price × Diplomacy.price_factor (allied 0.85 … aggressive 1.2).
## Selling goes the other way: they pay the base ÷ the factor, so allies pay more and hostile races less.
## Pure rules, no SceneTree, so tests can check them.

const Diplomacy = preload("res://src/sim/Diplomacy.gd")

const FUEL_BASE := 84.0            # MU a tonne at an alien station (Earth's depot charges 25)
const REPAIR_MARKUP := 1.5         # their plate, their rules: 1.5 × what the Spaceport charges
const WANTED := 1.7                # they pay 70% more for what they are short of …
const OTHER := 0.85                # … and 15% less than Earth for the rest

static func factor(st, race: String) -> float:
	return Diplomacy.price_factor(st, race) if Diplomacy.HISTORY.has(race) else 1.0

static func fuel(st, race: String) -> float:
	return roundf(FUEL_BASE * factor(st, race))

static func repair(st, race: String, spaceport_cost: float) -> float:
	return roundf(spaceport_cost * REPAIR_MARKUP * factor(st, race))

static func sell_mult(st, race: String, wanted: bool) -> float:
	return (WANTED if wanted else OTHER) / factor(st, race)

## the price line under a station's offer, worked at the player's tier (shown, never tested)
##   Support: the stance and what it does · Core: the sum · Stretch: the sum and where the stance comes from
static func note(st, race: String, base: float, unit: String, selling := false) -> String:
	var f := factor(st, race)
	var stance: String = Diplomacy.stance(st, race) if Diplomacy.HISTORY.has(race) else "neutral"
	var head := "%s: %s%.2f" % [stance.capitalize(), "÷" if selling else "×", f]
	var tier := String(st.difficulty)
	if tier == "support":
		var what := "a better price" if f < 1.0 else ("the normal price" if f == 1.0 else "a worse price")
		return "%s. %s gives you %s." % [head, stance.capitalize(), what]
	var sum := "%s %s %.2f = %s %s" % [_n(base), "÷" if selling else "×", f, _n(base / f if selling else base * f), unit]
	if tier == "stretch" and Diplomacy.HISTORY.has(race):
		return "%s. %s. %s" % [head, sum, Diplomacy.explain(st, race, "stretch")]
	return "%s. %s" % [head, sum]

static func _n(x: float) -> String:
	return str(int(roundf(x))) if absf(x - roundf(x)) < 0.05 or absf(x) >= 10.0 else "%.2f" % x
