extends RefCounted
## The cargo pod (owner, 28 Dec): buy one at the yard, send your ore to Earth in it from anywhere, get paid when it
## arrives, and it flies back to you. A short wait, in seconds of play; a jump's days count towards it as well.
## State is ship.pod: {} (none), or {state: "home" | "out" | "back", left, leg (s), lots, day}. It is in the save.

const PRICE := 2500.0
const CAP_T := 20.0
const LEG_S := 40.0             # seconds each way inside the Sol system
const LY_S := 2.0               # ... and this much more for each light year
const LEG_MAX_S := 90.0
const DAY_S := 20.0             # a day of the calendar counts as this many seconds

static func owned(s) -> bool:
	return not (s.pod as Dictionary).is_empty()

static func state(s) -> String:
	return String(s.pod.get("state", ""))

static func buy(s) -> bool:
	if owned(s) or s.credits < PRICE:
		return false
	s.credits -= PRICE
	s.pod = {"state": "home", "left": 0.0, "leg": LEG_S, "lots": []}
	return true

## what it would carry: the dearest ore first, up to CAP_T
static func load_plan(s) -> Dictionary:
	var order := range(s.cargo.size())
	order.sort_custom(func(a, b): return s.lot_value(s.cargo[a]) / maxf(0.01, float(s.cargo[a]["tonnes"])) > s.lot_value(s.cargo[b]) / maxf(0.01, float(s.cargo[b]["tonnes"])))
	var take: Array = []
	var t := 0.0
	var mu := 0.0
	for i in order:
		var lot: Dictionary = s.cargo[i]
		var n := minf(float(lot["tonnes"]), CAP_T - t)
		if n < 0.05:
			continue
		var part: Dictionary = lot.duplicate()
		part["tonnes"] = snappedf(n, 0.1)
		take.append([i, part])
		t += n
		mu += s.lot_value(part)
	return {"take": take, "t": t, "mu": mu}

static func can_send(s) -> bool:
	return state(s) == "home" and not s.cargo.is_empty()

static func leg_s(ly: float) -> float:
	return clampf(LEG_S + LY_S * ly, LEG_S, LEG_MAX_S)

static func send(s, story, ly: float) -> Dictionary:
	if not can_send(s):
		return {}
	var p := load_plan(s)
	var gone: Array = []
	for x in p["take"]:
		var lot: Dictionary = s.cargo[x[0]]
		var rest := float(lot["tonnes"]) - float(x[1]["tonnes"])
		if rest < 0.05:
			gone.append(x[0])
		else:
			lot["tonnes"] = snappedf(rest, 0.1)
	gone.sort()
	gone.reverse()
	for i in gone:
		s.cargo.remove_at(i)
	var leg := leg_s(ly)
	s.pod = {"state": "out", "left": leg, "leg": leg, "day": float(story.day), "lots": p["take"].map(func(x): return x[1])}
	return p

## one frame. Returns what to tell the captain, or "".
static func tick(s, story, delta: float) -> String:
	if not state(s) in ["out", "back"]:
		return ""
	var day := float(story.day)
	var d := delta + maxf(0.0, day - float(s.pod.get("day", day))) * DAY_S
	s.pod["day"] = day
	s.pod["left"] = float(s.pod["left"]) - d
	if float(s.pod["left"]) > 0.0:
		return ""
	if state(s) == "out":
		var t := 0.0
		var mu := 0.0
		for lot in s.pod["lots"]:
			t += float(lot["tonnes"])
			mu += s.lot_value(lot)
		s.credits += mu
		s.pod["lots"] = []
		s.pod["state"] = "back"
		s.pod["left"] = float(s.pod["leg"]) + float(s.pod["left"])        # (a long jump can cover both legs)
		return "Your cargo pod has reached Earth: %.1f t sold for %d MU. It is on its way back to you." % [t, roundi(mu)]
	s.pod["state"] = "home"
	s.pod["left"] = 0.0
	return "Your cargo pod is back aboard, empty and ready to send again."

static func label(s) -> String:
	match state(s):
		"out": return "POD: at Earth in %d s" % ceili(float(s.pod["left"]))
		"back": return "POD: back in %d s" % ceili(float(s.pod["left"]))
	var p := load_plan(s)
	return "SEND ORE TO EARTH: %.1f t, %d MU" % [float(p["t"]), roundi(float(p["mu"]))]

static func card(s, tier: String, ly: float) -> Array:
	var out := ["The pod carries up to %d t of ore to Earth by itself and sells it at Earth's price. Then it flies back to you." % int(CAP_T),
		"You are paid when it arrives. It takes the ore worth most per tonne first."]
	if tier != "support":
		out.append("Each way: %d s + %d s × %.1f light years, never more than %d s = %d s." % [int(LEG_S), int(LY_S), ly, int(LEG_MAX_S), int(leg_s(ly))])
		var p := load_plan(s)
		if float(p["t"]) > 0.0:
			out.append("This load is worth %d MU ÷ %.1f t = %d MU a tonne." % [roundi(float(p["mu"])), float(p["t"]), roundi(float(p["mu"]) / float(p["t"]))])
	return out
