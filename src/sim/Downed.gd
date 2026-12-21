extends RefCounted
## X-COM-style casualties for the boarding RTS and the ruins (owner, 20 Dec).
## At 0 health a crew member is DOWNED, not dead: they fall and start to bleed out. A squadmate
## standing next to them for STAB_S seconds stabilises them (they stay down but live, and come
## home wounded). If the time runs out first, they die. On Support nobody dies: the downed are
## always evacuated wounded.
## The time limits are ShipState.BLEED_OUT_S (the roster's own table) when it has one.
## Maths in the scene: the bar over a downed crew member shows the time left and how far the
## nearest squadmate is, with the reach sum distance ÷ speed against the time left.

const STAB_S := 3.0                  # seconds a squadmate must stay beside them
const NEXT_TO := 1.5                 # tiles: "next to" (diagonals count)
const FALLBACK := {"support": INF, "core": 20.0, "stretch": 12.0}

static func tier() -> String:
	var gs = Engine.get_main_loop().root.get_node_or_null("/root/GameState") if Engine.get_main_loop() else null
	if gs and gs.story:
		return String(gs.story.difficulty)
	return "core"

## seconds a downed member can wait at this tier
static func limit(tr: String) -> float:
	var gs = Engine.get_main_loop().root.get_node_or_null("/root/GameState") if Engine.get_main_loop() else null
	if gs and gs.ship:
		var tab = gs.ship.get_script().get_script_constant_map().get("BLEED_OUT_S", null)
		if tab is Dictionary and (tab as Dictionary).has(tr):
			return float(tab[tr])
	return float(FALLBACK.get(tr, 20.0))

## they fall: the clock starts
static func fall(m: Dictionary, tr: String) -> void:
	if bool(m.get("downed", false)):
		return
	m["hp"] = 0.0
	m["downed"] = true
	m["bleed"] = limit(tr)
	m["bleed0"] = m["bleed"]
	m["stab_t"] = 0.0
	m["stable"] = false
	m["dead"] = false

## one step of the clock. ally_tiles: how far the nearest standing squadmate is (tiles).
## Returns "stable" or "dead" on the frame that happens, else "".
static func step(m: Dictionary, delta: float, ally_tiles: float) -> String:
	if not bool(m.get("downed", false)) or bool(m.get("stable", false)) or bool(m.get("dead", false)):
		return ""
	if ally_tiles <= NEXT_TO:
		m["stab_t"] = float(m["stab_t"]) + delta
		if float(m["stab_t"]) >= STAB_S:
			m["stable"] = true
			return "stable"
	else:
		m["stab_t"] = maxf(0.0, float(m["stab_t"]) - delta * 2.0)     # stepping away loses the work
	m["bleed"] = float(m["bleed"]) - delta
	if float(m["bleed"]) <= 0.0:
		m["bleed"] = 0.0
		m["dead"] = true
		return "dead"
	return ""

## the sum on the bar: can the nearest squadmate get there in time?
## dist_m ÷ speed = seconds to reach, against the seconds left
static func reach_text(dist_m: float, speed_ms: float, left_s: float) -> String:
	if is_inf(left_s):
		return "%.0f m away · Support: they will be carried out" % dist_m
	var need := dist_m / maxf(0.1, speed_ms)
	return "%.0f m ÷ %.1f m/s = %.1f s to reach · %.0f s left%s" % [dist_m, speed_ms, need, left_s, "" if need + STAB_S <= left_s else "  — too far!"]

## what happened to one of ours, for the squad report: ok, wounded or killed
static func outcome(m: Dictionary, hp_max: float) -> String:
	if bool(m.get("dead", false)):
		return "killed"
	if bool(m.get("downed", false)) or float(m["hp"]) < hp_max - 0.5:
		return "wounded"
	return "ok"

## write the fight back to the roster. entries: [{src, m, hp_max}]. Uses the roster's helpers
## (ShipState.downed / wound / kill) when it has them; returns the squad report rows
## {name, result, days}.
static func write_back(entries: Array, tr: String) -> Array:
	var gs = Engine.get_main_loop().root.get_node_or_null("/root/GameState") if Engine.get_main_loop() else null
	var ship = gs.ship if gs else null
	var rows: Array = []
	# kill last, from the highest index down, so earlier indices stay right
	var kills: Array = []
	for e in entries:
		var m: Dictionary = e["m"]
		var src: Dictionary = e.get("src", {})
		var hp_max := float(e.get("hp_max", 100.0))
		var res := outcome(m, hp_max)
		var captain := String(e.get("role", "")) == "captain"
		if captain and res == "killed":
			res = "wounded"                             # the captain is always got out
		var row := {"name": String(m["name"]), "result": res, "days": 0.0}
		var i: int = ship.crew.find(src) if ship and not src.is_empty() else -1
		if res == "killed" and i >= 0:
			kills.append([i, row])
		elif res == "wounded" and not src.is_empty():
			var left := 1.0 if bool(m.get("downed", false)) else maxf(1.0, float(m["hp"]))
			if i >= 0 and ship.has_method("downed") and bool(m.get("downed", false)):
				ship.downed(i, false, tr)
			elif i >= 0 and ship.has_method("wound"):
				ship.wound(i, left, tr)
			else:
				src["state"] = "wounded"
				src["hp"] = left
			row["days"] = float(src.get("recover_days", 0.0))
		elif not src.is_empty():
			src["hp"] = float(src.get("hp_max", hp_max))
		rows.append(row)
	kills.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
	for k in kills:
		if ship.has_method("downed"):
			ship.downed(int(k[0]), true, tr)
		elif ship.has_method("kill"):
			ship.kill(int(k[0]), "fell in the field")
		else:
			ship.crew.remove_at(int(k[0]))
	return rows

## who can be picked for a squad: the roster's own list when it has one, else everyone not hurt
static func deployable() -> Array:
	var gs = Engine.get_main_loop().root.get_node_or_null("/root/GameState") if Engine.get_main_loop() else null
	if gs == null or gs.ship == null:
		return []
	if gs.ship.has_method("deployable"):
		return gs.ship.deployable()
	var out: Array = []
	for i in gs.ship.crew.size():
		if String((gs.ship.crew[i] as Dictionary).get("state", "ok")) == "ok":
			out.append(i)
	return out
