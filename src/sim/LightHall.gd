extends RefCounted
## A puzzle as big as the room (owner, 23 Dec: "Both"). A beam of light crosses a hall of the ruin; statues carry
## mirrors. The squad turns and pushes the statues until the beam wakes every crystal and reaches the eye in the wall.
## Pure rules on the ruin's own tiles; RuinHall.gd shows it and moves the crew.
## A hall: {cells (open tiles), no (tiles no statue may stand on), from, dir, eye, eye_dir, crystals, st: [{at, m}],
## sol: [{at, m}]}; m is 0 for "/" and 1 for "\" seen from above (x right, z down).

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const BOUNCE := [[3, 2, 1, 0], [1, 0, 3, 2]]
const STATUES := [2, 3, 4]        # by level (Support, Core, Stretch)
const CRYSTALS := [0, 1, 2]

## `cells`: the room's open tiles; `walk`: every tile of the floor (the beam must enter and leave through a wall)
static func make(cells: Array, walk: Dictionary, no: Dictionary, level: int, seed_n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("hall|%d|%d" % [seed_n, level])
	var open := {}
	for c in cells:
		open[c] = true
	var doors_in: Array = []                      # [tile, way in] through each stretch of wall
	for c in cells:
		for d in 4:
			if not walk.has(c - DIRS[d]):
				doors_in.append([c, d])
	if doors_in.is_empty():
		return {}
	for tries in 9000:
		# a roomy hall gets the full set; after a while settle for one statue fewer
		var want: int = maxi(1, int(STATUES[level]) - (1 if tries > 4500 else 0))
		var e: Array = doors_in[rng.randi() % doors_in.size()]
		var h := {"cells": open, "no": no, "from": e[0], "dir": e[1], "crystals": [], "st": [], "sol": []}
		var c: Vector2i = e[0]
		var d: int = e[1]
		var used := {}
		var straight: Array = []
		var ok := true
		while open.has(c):
			if h["sol"].any(func(s): return s["at"] == c):
				ok = false
				break
			if h["sol"].size() < want and not used.has(c) and not no.has(c) and rng.randf() < 0.35:
				var m := rng.randi() % 2
				h["sol"].append({"at": c, "m": m})
				d = BOUNCE[m][d]
			elif used.has(c):
				straight.erase(c)
			elif not no.has(c):
				straight.append(c)
			used[c] = true
			c += DIRS[d]
		if not ok or walk.has(c) or h["sol"].size() < want or straight.size() < int(CRYSTALS[level]) + 1:
			continue
		h["eye"] = c - DIRS[d]
		h["eye_dir"] = d
		if h["eye"] == h["from"]:
			continue
		for k in int(CRYSTALS[level]):
			h["crystals"].append(straight.pop_at(rng.randi() % straight.size()))
		# stand the statues somewhere else, facing any way
		var spots: Array = _free_floor(h)
		if spots.size() < want + 2:
			continue
		for k in want:
			h["st"].append({"at": spots.pop_at(rng.randi() % spots.size()), "m": rng.randi() % 2})
		if solved(h):
			continue
		var t: Dictionary = h.duplicate(true)          # proof: play it through by the hints alone
		var n := 0
		while n < 70 and not solved(t):
			var mv := next_move(t)
			if mv.is_empty() or not apply(t, mv):
				break
			n += 1
		if solved(t) and n >= 3:
			return h
	return {}

## the floor statues can use with every mirror in its right place: one joined-up piece that touches each of those
## places, so the last statue can always get to its own. Empty if this hall fails that
static func _free_floor(h: Dictionary) -> Array:
	var ok := {}
	for c in h["cells"]:
		if not h["no"].has(c) and not h["crystals"].has(c):
			ok[c] = true
	for s in h["sol"]:
		ok.erase(s["at"])
	if ok.is_empty():
		return []
	var q: Array = [ok.keys()[0]]
	var seen := {q[0]: true}
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d in DIRS:
			if ok.has(c + d) and not seen.has(c + d):
				seen[c + d] = true
				q.append(c + d)
	if seen.size() != ok.size() or not h["sol"].all(func(s): return DIRS.any(func(d): return seen.has(s["at"] + d))):
		return []
	return seen.keys()

static func at(h: Dictionary, c: Vector2i) -> int:
	for i in h["st"].size():
		if h["st"][i]["at"] == c:
			return i
	return -1

## the beam: {path: tiles in order, end: last tile, dir: the way it leaves (−1: stopped), hit: statues it touched}
## `skip`: a statue being moved, out of the beam for now
static func trace(h: Dictionary, skip := -1) -> Dictionary:
	var c: Vector2i = h["from"]
	var d: int = h["dir"]
	var path: Array = []
	var hit: Array = []
	for k in 200:
		if not h["cells"].has(c):
			return {"path": path, "end": c - DIRS[d], "dir": d, "hit": hit}
		path.append(c)
		var i := at(h, c)
		if i >= 0 and i != skip:
			hit.append(i)
			d = BOUNCE[int(h["st"][i]["m"])][d]
		c += DIRS[d]
	return {"path": path, "end": c, "dir": -1, "hit": hit}

static func solved(h: Dictionary) -> bool:
	var tr := trace(h)
	return tr["end"] == h["eye"] and int(tr["dir"]) == int(h["eye_dir"]) and (h["crystals"] as Array).all(func(c): return (tr["path"] as Array).has(c))

static func can_stand(h: Dictionary, c: Vector2i) -> bool:
	return h["cells"].has(c) and not h["no"].has(c) and not (h["crystals"] as Array).has(c) and at(h, c) < 0

## moves: ["turn", statue] · ["push", statue, 0–3 (east, south, west, north)]
static func apply(h: Dictionary, mv: Array) -> bool:
	var s: Dictionary = h["st"][mv[1]]
	if mv[0] == "turn":
		s["m"] = 1 - int(s["m"])
		return true
	var to: Vector2i = s["at"] + DIRS[int(mv[2])]
	if not can_stand(h, to):
		return false
	s["at"] = to
	return true

## a move towards the known answer: finish one place at a time with the nearest free statue
static func next_move(h: Dictionary) -> Array:
	if solved(h):
		return []
	var busy := {}                                    # statues already doing their job
	for s in h["sol"]:
		var i := at(h, s["at"])
		if i >= 0 and int(h["st"][i]["m"]) == int(s["m"]):
			busy[i] = true
	for s in h["sol"]:
		var i := at(h, s["at"])
		if i >= 0:
			if not busy.has(i):
				return ["turn", i]
			continue
		var best: Array = []
		var bd := 999
		for k in h["st"].size():
			if busy.has(k):
				continue
			var w := _way(h, h["st"][k]["at"], s["at"])
			if w.size() == 2 and int(w[1]) < bd:
				bd = w[1]
				best = ["push", k, w[0]]
		if not best.is_empty():
			return best
	for k in h["st"].size():                          # boxed in: shuffle any free statue out of the way
		if not busy.has(k):
			for d in 4:
				if can_stand(h, h["st"][k]["at"] + DIRS[d]):
					return ["push", k, d]
	return []

## [first direction, steps] for a statue from a to b round everything in its way; [] if there is none
static func _way(h: Dictionary, a: Vector2i, b: Vector2i) -> Array:
	var first := {a: -1}
	var dist := {a: 0}
	var q: Array = [a]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c == b:
			return [first[c], dist[c]]
		for d in 4:
			var n: Vector2i = c + DIRS[d]
			if not dist.has(n) and can_stand(h, n):
				dist[n] = int(dist[c]) + 1
				first[n] = d if c == a else first[c]
				q.append(n)
	return []
