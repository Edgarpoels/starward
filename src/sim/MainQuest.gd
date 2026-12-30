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
