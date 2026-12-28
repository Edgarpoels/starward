extends RefCounted
## Fuel made in space (owner, 28 Dec: "a way to replenish fuel significantly in space, so we can continue to explore").
## The ship dips through the top of a gas giant, or skims the thin outer air of a star, and scoops up hydrogen until
## the tank is full. It costs no MU, only days, so against the flare wave it is a real choice.

const GIANT_T_DAY := 10.0       # tonnes a day out of a gas giant's cloud tops
const STAR_T_DAY := 6.0         # ... and off a star, where the gas is far thinner

static func giant(b: Dictionary) -> bool:
	return String(b.get("type", "")) == "gas_giant"

## a star you can skim: not a black hole, and not while it is flaring
static func star_ok(star: Dictionary, flaring: bool) -> bool:
	return not star.is_empty() and String(star.get("type", "BH")) != "BH" and not star.get("kindling", false) and not flaring

static func room(s) -> float:
	return maxf(0.0, s.fuel_cap_t() - s.fuel_t)

static func days(t: float, rate: float) -> float:
	return snappedf(t / rate, 0.1)

## fill the tank; returns {t, days}
static func fill(s, story, rate: float) -> Dictionary:
	var t := room(s)
	var d := days(t, rate)
	s.fuel_t = maxf(s.fuel_t, s.fuel_cap_t())
	story.pass_days(d)
	return {"t": t, "days": d}

static func card(s, rate: float, tier: String, what: String) -> Array:
	var t := room(s)
	var out := ["%s is mostly hydrogen, the lightest gas there is, and hydrogen is what your engines burn." % what,
		"The ship dips in, opens its scoop, and pumps the gas into the tank."]
	if tier == "support":
		out.append("Your tank has room for %.1f t. That takes about %.1f days. The fuel is free; you only pay your crew as usual." % [t, days(t, rate)])
	else:
		out.append("Time = tonnes ÷ rate = %.1f t ÷ %.0f t a day = %.1f days. The fuel is free, but the crew are still paid and the flare wave keeps coming." % [t, rate, days(t, rate)])
	if tier == "stretch":
		out.append("A star gives %.0f t a day and a gas giant %.0f, so a giant is %.1f times as quick." % [STAR_T_DAY, GIANT_T_DAY, GIANT_T_DAY / STAR_T_DAY])
	return out
