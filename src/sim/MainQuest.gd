extends RefCounted
## The main quest: one person, one order at a time (src/data/main_quest.json; owner, 30 Dec). An order is done when the
## story says so, in whatever order you play: finding something early simply skips the order that would have led to it.

const Data = preload("res://src/sim/Data.gd")
static var _d := {}

static func data() -> Dictionary:
	if _d.is_empty():
		_d = Data.load_json("res://src/data/main_quest.json")
	return _d

static func giver() -> Dictionary:
	return data()["giver"]

static func done(st, id: String) -> bool:
	match id:
		"mars_computer": return st.flag("mars_computer") or st.clues.size() >= 3      # (a career well under way)
		"neighbours": return st.clues.size() >= 3 or st.met.keys().any(func(r): return not r in ["terran", "sol", "pyre"])
		"finish": return st.ending != ""
	return st.has_clue(id)

## the order that stands now
static func now(st) -> Dictionary:
	for q in data()["steps"]:
		if not done(st, String(q["id"])):
			return q
	return {}

static func number(st) -> int:
	var n := 0
	for q in data()["steps"]:
		if done(st, String(q["id"])): n += 1
	return n

## each order finished since last time: the Director's answer goes in the mail and the journal. Returns lines to show.
static func tick(st) -> Array:
	var said: Array = []
	for q in data()["steps"]:
		var fl := "mq_" + String(q["id"])
		if st.flag(fl) or not done(st, String(q["id"])):
			continue
		st.set_flag(fl)
		if String(q["found"]) == "":
			continue
		st.send_mail(fl, String(giver()["name"]), String(q["title"]) + ": done", String(q["found"]))
		st.write_log("%s. %s" % [q["title"], q["found"]])
		said.append("%s: %s" % [giver()["name"], q["found"]])
	return said.slice(-1)          # (an old career can catch up on several at once: say only the newest)

# --- the way there, one jump at a time ------------------------------------------------------------------------------

## the stars to pass through from a to the nearest star that will do, a left out: hops within a region and the wormholes
## between them. [] when a itself will do, or when there is no way yet (a gate nobody has shown us)
static func way(st, chart, a: String, nav: int, will_do: Callable) -> Array:
	var reach: float = chart.jump_range(nav)
	var prev := {a: ""}
	var q: Array = [a]
	var i := 0
	while i < q.size():
		var c: String = q[i]
		i += 1
		if will_do.call(c):
			var out: Array = []
			while c != a:
				out.push_front(c)
				c = prev[c]
			return out
		var next: Array = chart.in_region(String(chart.star(c)["region"])).filter(func(o): return not prev.has(o) and chart.dist_ly(c, o) <= reach)
		for w in chart.wormholes:
			if c in [w["a"], w["b"]] and not (w.has("needs_clue") and not st.has_clue(w["needs_clue"])):
				next.append(chart.wormhole_other(w, c))
		for o in next:
			if not prev.has(o):
				prev[o] = c
				q.append(o)
	return []

static func route(st, chart, a: String, b: String, nav: int) -> Array:
	return way(st, chart, a, nav, func(o): return o == b)

## the people who can answer instead of a flaring star
const TELLS := {"flare_curves": "sylvari", "wave_speed": "krellid", "wave_origin": "krellid"}

## the star the standing order leads to from here ("" when all is done), and the way: [star id, route]
static func lead(st, chart, here: String, nav: int) -> Array:
	var q := now(st)
	if q.is_empty():
		return ["", []]
	var id := String(q["id"])
	if not TELLS.has(id):
		var w := String(q["where"])
		w = w if not chart.star(w).is_empty() else "sol"             # (a world of the Sun's)
		return [w, route(st, chart, here, w, nav)]
	var r := way(st, chart, here, nav, func(o): return chart.star(o).get("owner", "") == TELLS[id] or chart.flaring(o, st.day) and not o in st.flares_scanned)
	return [r[-1] if not r.is_empty() else here, r]
