extends RefCounted
## Who is about in the Sol system on this trip out (owner, 30 Dec: "always the same ones in the same places").
## As many as before, two to four, but the ships, the worlds they keep to and the spot are drawn afresh for every trip
## and every career. The same trip always gives the same answer, so a save and a fight on the way change nothing.

const PLACES := ["venus", "mercury", "mars", "ceres", "jupiter", "saturn", "io", "europa", "ganymede", "titan", "moon", "phobos", "vesta"]
## [contact id, weight, from this day on, hostile]
const POOL := [
	["drone", 3.0, 0.0, true], ["raiders", 3.0, 0.0, true], ["pyre_cinder", 1.0, 90.0, true], ["vaurak_early", 1.2, 50.0, true],
	["surveyor", 2.5, 0.0, false], ["terran_trader", 2.5, 0.0, false], ["terran_early", 2.0, 0.0, false],
	["oort_trader", 1.0, 15.0, false], ["krellid_trader", 1.0, 25.0, false], ["sylvari_trader", 0.8, 40.0, false], ["aethel_trader", 0.6, 60.0, false],
]
const CLEAR_OF_EARTH := 240.0      # px: nothing hostile waits at the door

static func plan(g, luck: int, trip: int, day: float, calm: bool) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%d|traffic" % [luck, trip])
	var places: Array = PLACES.filter(func(p): return g.bodies.has(p))
	var out: Array = []
	var used := {}
	var n := 2 + rng.randi() % 3
	var foes := 0
	for k in n:
		var pool: Array = POOL.filter(func(e): return day >= float(e[2]) and not used.has(e[0]) and not (bool(e[3]) and (calm or foes >= 2)))
		if k == 0 and not calm:
			pool = pool.filter(func(e): return bool(e[3]))       # at least one that means trouble
		elif k == 1:
			pool = pool.filter(func(e): return not bool(e[3]))   # and at least one that does not
		if pool.is_empty():
			continue
		var sum := 0.0
		for e in pool: sum += float(e[1])
		var roll := rng.randf() * sum
		var who: Array = pool[-1]
		for e in pool:
			roll -= float(e[1])
			if roll <= 0.0:
				who = e
				break
		used[who[0]] = true
		foes += 1 if bool(who[3]) else 0
		var at := Vector2.ZERO
		for attempt in 12:
			var place: String = places[rng.randi() % places.size()]
			at = g.map_pos(place) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(85.0, 150.0)
			if not bool(who[3]) or at.distance_to(g.map_pos("earth")) > CLEAR_OF_EARTH:
				break
		out.append({"key": "%s@%d" % [who[0], trip], "id": who[0], "p": at, "home": at, "hostile": bool(who[3]), "chase": 0.0,
			"beat": rng.randf_range(18.0, 46.0), "pace": rng.randf_range(0.05, 0.12) * (1.0 if rng.randf() < 0.5 else -1.0), "turn": rng.randf() * TAU})
	return out

## a ship on her beat: a slow round about the place she keeps to, until she has seen you
static func drift(ct: Dictionary, delta: float) -> void:
	if not ct.has("home") or float(ct["chase"]) > 0.0:
		return
	ct["turn"] = float(ct["turn"]) + float(ct["pace"]) * delta
	ct["p"] = ct["home"] + Vector2.from_angle(float(ct["turn"])) * float(ct["beat"])
