extends RefCounted
## The supply pod (owner, 30 Dec): call the nearest port from the bridge and a pod brings missiles and fuel out to you.
## Handy, and dear: SUPPLY_X times the Spaceport's price and a call-out fee. State is ship.supply:
## {} (none on its way) or {left (s), day, fuel (t), missiles}. It is in the save.

const FUEL_MU := 25.0           # MU a tonne at the Spaceport (ShipState.FUEL_PRICE)
const MISSILE_MU := 60.0        # MU a missile there (ShipState.start_trip)
const SUPPLY_X := 3.0
const CALL_MU := 250.0
const WAIT_S := 45.0            # seconds inside the Sol system
const LY_S := 2.0
const WAIT_MAX_S := 90.0
const DAY_S := 20.0             # a day of the calendar counts as this many seconds

static func fuel_mu(s) -> float:
	return float(s.FUEL_PRICE) * SUPPLY_X

static func missile_mu() -> float:
	return MISSILE_MU * SUPPLY_X

static func room(s) -> Dictionary:
	return {"fuel": floorf(maxf(0.0, s.fuel_cap_t() - s.fuel_t)), "missiles": maxi(0, s.missile_load() - s.missiles) if s.fitted_class("missile") > 0 else 0}

static func cost(s, fuel: float, missiles: int) -> float:
	return 0.0 if fuel <= 0.0 and missiles <= 0 else CALL_MU + fuel * fuel_mu(s) + missiles * missile_mu()

static func waiting(s) -> bool:
	return not (s.supply as Dictionary).is_empty()

static func order(s, story, fuel: float, missiles: int, ly: float) -> bool:
	var mu := cost(s, fuel, missiles)
	if waiting(s) or mu <= 0.0 or s.credits < mu:
		return false
	s.credits -= mu
	s.supply = {"left": clampf(WAIT_S + LY_S * ly, WAIT_S, WAIT_MAX_S), "day": float(story.day), "fuel": fuel, "missiles": missiles}
	return true

## one frame. Returns what to tell the captain, or "".
static func tick(s, story, delta: float) -> String:
	if not waiting(s):
		return ""
	var day := float(story.day)
	s.supply["left"] = float(s.supply["left"]) - delta - maxf(0.0, day - float(s.supply["day"])) * DAY_S
	s.supply["day"] = day
	if float(s.supply["left"]) > 0.0:
		return ""
	var f := minf(float(s.supply["fuel"]), maxf(0.0, s.fuel_cap_t() - s.fuel_t))
	var m := mini(int(s.supply["missiles"]), maxi(0, s.missile_load() - s.missiles))
	s.fuel_t += f
	s.missiles += m
	# what no longer fits goes back, and its price with it
	var back: float = (float(s.supply["fuel"]) - f) * fuel_mu(s) + (int(s.supply["missiles"]) - m) * missile_mu()
	s.credits += back
	s.supply = {}
	var got: Array = []
	if f > 0.0: got.append("%.0f t of fuel" % f)
	if m > 0: got.append("%d missiles" % m)
	return "Supply pod alongside: %s aboard.%s" % [" and ".join(got) if not got.is_empty() else "nothing fitted", "" if back < 1.0 else " %d MU returned for what did not fit." % roundi(back)]
