extends RefCounted
## Seeded space dungeons in the manner of Rain Hollow's floors, re-skinned for Starward.
##
## Ported to GDScript from the procedural-dungeons skill (floor.mjs and verify.mjs) in
## MengTo/Skills, MIT License, Copyright (c) 2026 Meng To. See THIRD_PARTY_NOTICES.md.
##
## One cell = 1 m. Cell values: 0 rock/bulkhead, 1 deck, 2 gantry (a walkway over a drop),
## 3 drop (hull breach, open hold, reactor shaft, coolant channel). Crew stand on 1 and 2.
## Coordinates are integer cell indices; a cell's centre in metres is (x + 0.5, z + 0.5).
##
## Five layouts, each with a shape the player can remember:
##   mine      – asteroid mine: tunnels follow a coolant channel with two gantry crossings
##   brig      – Vaurak slaver brig: square galleries round a central drop shaft
##   derelict  – Federation derelict: clipped corridors over a long hull breach
##   temple    – Forebear temple: a straight nave to the apse, side chapels, no drops
##   station   – station ring: modules round a reactor shaft, two causeways across it
##
## Every floor has an entry airlock, an exit lift, a cache (the reward, always a dead end),
## the enemy captain's room (7 x 7 clear deck, well away from both exits) and an escape
## pod the captain can run for. verify() proves it: one loop at least, every deck cell
## connected, and every room and corridor wide enough for a crew member (3 x 3 clearance).

const THEMES := ["mine", "brig", "derelict", "temple", "station"]
const ROCK := 0
const DECK := 1
const GANTRY := 2
const DROP := 3
const VERSION := "starward-v1"

# --- deterministic random streams (32-bit, the same on every platform) ----------------------

class Stream:
	var s: int
	func _init(text: String) -> void:
		s = 5381
		for i in text.length():
			s = ((s * 33) & 0xFFFFFFFF) ^ text.unicode_at(i)
	## an integer in 0 .. n-1
	func next(n: int) -> int:
		s = (1664525 * s + 1013904223) & 0xFFFFFFFF
		return (s * n) >> 32

static func _jsround(v: float) -> int:          # Math.round: halves go up, also for negatives
	return int(floor(v + 0.5))

# --- the room graph ---------------------------------------------------------------------------

class Plan:
	var rooms: Array = []        # {id, x, z, role}
	var edges: Array = []        # {a, b, radius}
	var entry := 0
	var exit := 0
	var shaft := 0
	func add(x: int, z: int, role: String = "bay") -> int:
		var id := rooms.size()
		rooms.append({"id": id, "x": x, "z": z, "role": role})
		return id
	func link(a: int, b: int, radius: int = 2) -> void:
		edges.append({"a": a, "b": b, "radius": radius})
	func neighbours(id: int) -> Array:
		var out := []
		for e in edges:
			if e["a"] == id:
				out.append(e["b"])
			elif e["b"] == id:
				out.append(e["a"])
		return out
	func hops_from(start: int) -> Dictionary:
		var d := {start: 0}
		var queue := [start]
		var head := 0
		while head < queue.size():
			var id: int = queue[head]
			head += 1
			for o in neighbours(id):
				if not d.has(o):
					d[o] = d[id] + 1
					queue.append(o)
		return d

## mine, brig and derelict: a loop of four rooms astride the drop, the cache off one shore,
## then a tree grown into free neighbouring slots; entry and exit on opposite shores
static func _banks(g: Plan, n: int, rand: Stream) -> void:
	var used := {}
	var pitch := 22
	var add := func(x: int, z: int, role: String) -> int:
		var id := g.add(_jsround((x - 0.5) * pitch), z * pitch, role)
		used[Vector2i(x, z)] = id
		return id
	var a: int = add.call(0, 0, "bay")
	var b: int = add.call(1, 0, "bay")
	var c: int = add.call(1, 1, "bay")
	var d: int = add.call(0, 1, "bay")
	g.link(a, b); g.link(b, c); g.link(c, d); g.link(d, a)
	var prize: int = add.call(-1, 0, "cache")
	g.link(a, prize, 1)
	var limit := int(ceil(sqrt(n) / 2.0))
	var near := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while g.rooms.size() < n:
		var candidates := []
		for key in used:
			var id: int = used[key]
			if id == prize:
				continue
			for dv in near:
				var u: int = key.x + dv.x
				var v: int = key.y + dv.y
				if absf(u - 0.5) > limit or absf(v - 0.5) > limit or used.has(Vector2i(u, v)):
					continue
				candidates.append([id, u, v])
		if candidates.is_empty():
			push_error("SpaceDungeon: no space for the requested layout")
			return
		var pick: Array = candidates[rand.next(candidates.size())]
		g.link(pick[0], add.call(pick[1], pick[2], "bay"), 2 if rand.next(3) != 0 else 1)
	# the longest west-to-east route in hops: entry in the west, exit in the east
	var best := -1
	for start in g.rooms:
		if start["x"] >= 0 or start["id"] == prize:
			continue
		var dist := g.hops_from(start["id"])
		for end in g.rooms:
			if end["x"] > 0 and dist.has(end["id"]) and dist[end["id"]] > best:
				best = dist[end["id"]]
				g.entry = start["id"]
				g.exit = end["id"]

## temple: a nave of halls in a line, chapels on both sides, the cache in a chapel
static func _nave(g: Plan, n: int, rand: Stream) -> void:
	var length := int(ceil(n / 2.0))
	for i in length:
		g.add(i * 20, 0, "nave")
		if i > 0:
			g.link(i - 1, i, 3)
	g.entry = 0
	g.exit = length - 1
	var side := -1 if rand.next(2) != 0 else 1
	var chapel := func(i: int, s: int, role: String) -> int:
		var id := g.add(20 * i, 21 * s, role)
		g.link(i, id, 1)
		return id
	g.link(chapel.call(1, side, "chapel"), chapel.call(2, side, "chapel"), 1)
	chapel.call(1, -side, "cache")
	var choices := []
	for i in range(2, length - 1):
		choices.append([i, -side])
		if i > 2:
			choices.append([i, side])
	while g.rooms.size() < n and not choices.is_empty():
		var c: Array = choices.pop_at(rand.next(choices.size()))
		chapel.call(c[0], c[1], "chapel")

## station: an even ring of modules round the reactor shaft, one causeway across,
## lockers on the outside (the first is the cache)
static func _ring(g: Plan, n: int, rand: Stream) -> void:
	var count: int = maxi(6, 2 * (n / 3))
	var radius := int(ceil(3.65 * count))
	var phase := rand.next(count)
	var point := func(i: int, r: int) -> Vector2i:
		return Vector2i(_jsround(r * cos(TAU * i / count)), _jsround(r * sin(TAU * i / count)))
	for i in count:
		var p: Vector2i = point.call(i, radius)
		g.add(p.x, p.y, "module")
	for i in count:
		g.link(i, (i + 1) % count)
	g.link(0, count / 2, 1)
	var j := 0
	while g.rooms.size() < n:
		var i := (phase + j) % count
		var p: Vector2i = point.call(i, radius + 21)
		g.link(i, g.add(p.x, p.y, "cache" if j == 0 else "locker"), 1)
		j += 1
	g.entry = 1
	g.exit = 1 + count / 2
	g.shaft = radius - 8

## a corridor's centreline from room a to room b, one orthogonal step at a time
static func _route(a: Dictionary, b: Dictionary, theme: String, rand: Stream) -> Array:
	var path := [Vector2i(a["x"], a["z"])]
	var dx: float = b["x"] - a["x"]
	var dz: float = b["z"] - a["z"]
	var d := sqrt(dx * dx + dz * dz)
	var bend := rand.next(9) - 4 if theme == "mine" else 0
	var steps := int(ceil(d * 2.0))
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var k := sin(PI * t) * bend / d
		var x := _jsround(a["x"] + dx * t - dz * k)
		var z := _jsround(a["z"] + dz * t + dx * k)
		var last: Vector2i = path[-1]
		if last.x != x:
			path.append(Vector2i(x, last.y))
		last = path[-1]
		if last.y != z:
			path.append(Vector2i(x, z))
	return path

# --- the floor ----------------------------------------------------------------------------------

## theme: one of THEMES; seed and depth: integers (depth >= 1); entrance: a name;
## rooms: 8 to 42. Returns {key, theme, width, height, cells, rooms, edges} or {error}.
static func build(theme: String = "mine", seed: int = 7, entrance: String = "west", depth: int = 3, n_rooms: int = 16) -> Dictionary:
	if not theme in THEMES:
		return {"error": "Unknown theme " + theme}
	if depth < 1 or entrance.strip_edges() == "":
		return {"error": "Invalid floor identity"}
	if n_rooms < 8 or n_rooms > 42:
		return {"error": "Choose 8 to 42 rooms"}
	var key := JSON.stringify([VERSION, theme, seed, entrance, depth, n_rooms])
	var plan := Stream.new(JSON.stringify([key, "plan"]))
	var rock := Stream.new(JSON.stringify([key, "rock"]))
	var g := Plan.new()
	match theme:
		"temple": _nave(g, n_rooms, plan)
		"station": _ring(g, n_rooms, plan)
		_: _banks(g, n_rooms, plan)
	var entry: Dictionary = g.rooms[g.entry]
	var exit: Dictionary = g.rooms[g.exit]
	entry["role"] = "airlock"
	exit["role"] = "lift"
	var dist := func(a: Dictionary, b: Dictionary) -> float:
		return Vector2(a["x"] - b["x"], a["z"] - b["z"]).length()
	# the captain's room: as far from the airlock as can be, at least 17 m from both exits
	var cands := []
	for r in g.rooms:
		if r["role"] != "cache" and minf(dist.call(entry, r), dist.call(exit, r)) > 17.0:
			cands.append(r)
	if cands.is_empty():
		return {"error": "No safe site for the captain"}
	cands.sort_custom(func(p, q):
		var dp: float = dist.call(p, entry)
		var dq: float = dist.call(q, entry)
		return dp > dq if dp != dq else p["id"] < q["id"])
	var captain: Dictionary = cands[0]
	captain["role"] = "captain"
	# the escape pod: an ordinary room two hops from the captain if there is one, else one hop,
	# preferring the one furthest from our airlock, so a chase has somewhere to go
	var hops := g.hops_from(captain["id"])
	var pod := {}
	for want in [2, 1, 3]:
		var best := -1.0
		for r in g.rooms:
			if hops.get(r["id"], -1) == want and r["role"] in ["bay", "nave", "chapel", "module", "locker"]:
				var dd: float = dist.call(r, entry)
				if dd > best:
					best = dd
					pod = r
		if not pod.is_empty():
			break
	if pod.is_empty():
		return {"error": "No room for an escape pod"}
	pod["role"] = "pod"
	# translate once, then share this integer grid with the simulation and the renderer
	var minx := 1 << 30
	var minz := 1 << 30
	for r in g.rooms:
		minx = mini(minx, r["x"])
		minz = mini(minz, r["z"])
	var ox := 10 - minx
	var oz := 10 - minz
	var maxx := -(1 << 30)
	var maxz := -(1 << 30)
	for r in g.rooms:
		r["x"] += ox
		r["z"] += oz
		r["rx"] = 7 if r["role"] == "captain" else 4 + rock.next(3)
		r["rz"] = 6 if r["role"] == "captain" else 4 + rock.next(3)
		maxx = maxi(maxx, r["x"])
		maxz = maxi(maxz, r["z"])
	var width := 11 + maxx
	var height := 11 + maxz
	var cells := PackedByteArray()
	cells.resize(width * height)
	var phase := rock.next(100) / 10.0
	for z in range(2, height - 2):
		for x in range(2, width - 2):
			var dx := x - ox
			var dz := z - oz
			var gap := false
			match theme:
				"temple": gap = false
				"station": gap = sqrt(dx * dx + dz * dz) <= g.shaft
				"brig": gap = absi(dx) <= 5 and dz >= -7 and dz <= 29
				"derelict": gap = absi(dx) <= 3
				_: gap = absf(dx - 2.0 * sin(z / 8.0 + phase)) <= 4 + rock.next(2)
			if gap:
				cells[x + z * width] = DROP
	for e in g.edges:
		e["path"] = _route(g.rooms[e["a"]], g.rooms[e["b"]], theme, rock)
		var rad: int = e["radius"]
		for p in e["path"]:
			for j in range(-rad, rad + 1):
				for i in range(-rad, rad + 1):
					var k: int = p.x + i + (p.y + j) * width
					cells[k] = GANTRY if cells[k] >= GANTRY else DECK
	for r in g.rooms:
		var rx: int = r["rx"]
		var rz: int = r["rz"]
		for j in range(-rz, rz + 1):
			var left := rx
			var right := rx
			if theme == "mine":       # ragged cave rooms, always a solid run through the middle
				var span := _jsround(rx * sqrt(maxf(0.0, 1.0 - pow(j / (rz + 0.35), 2.0))))
				var lo := 3 if absi(j) <= 3 else 1
				left = mini(rx, maxi(lo, span + rock.next(3) - 1))
				right = mini(rx, maxi(lo, span + rock.next(3) - 1))
			elif theme == "derelict" or theme == "station":     # clipped corners
				left = rx - maxi(0, absi(j) - rz + 2)
				right = left
			for i in range(-left, right + 1):
				cells[r["x"] + i + (r["z"] + j) * width] = DECK
	return {"key": key, "theme": theme, "width": width, "height": height, "cells": cells,
		"rooms": g.rooms, "edges": g.edges}

## the dressing stream: separate, so new props never move a room or an exit
static func accents(fl: Dictionary, edition: int = 1) -> Array:
	var rand := Stream.new(JSON.stringify([fl["key"], ["accents", edition]]))
	var out := []
	for r in fl["rooms"]:
		out.append({"id": r["id"], "variation": rand.next(8), "tint": rand.next(100)})
	return out

## a cell's centre in metres
static func world(cell: Vector2i) -> Vector2:
	return Vector2(cell.x + 0.5, cell.y + 0.5)

# --- proof -----------------------------------------------------------------------------------------

static func _flood(w: int, h: int, allowed: PackedByteArray, start: int) -> Dictionary:
	var count := w * h
	var parent := PackedInt32Array()
	parent.resize(count)
	parent.fill(-1)
	var queue := PackedInt32Array()
	queue.resize(count)
	var head := 0
	var tail := 0
	if allowed[start] != 0:
		parent[start] = start
		queue[tail] = start
		tail += 1
	while head < tail:
		var i := queue[head]
		head += 1
		var x := i % w
		for n in [i - 1 if x > 0 else -1, i + 1 if x + 1 < w else -1, i - w, i + w]:
			if n >= 0 and n < count and allowed[n] != 0 and parent[n] < 0:
				parent[n] = i
				queue[tail] = n
				tail += 1
	return {"parent": parent, "count": tail}

## {ok: true, route, travel, gantries, drops, loops} or {ok: false, error}
static func verify(fl: Dictionary) -> Dictionary:
	var w: int = fl["width"]
	var h: int = fl["height"]
	var cells: PackedByteArray = fl["cells"]
	var rooms: Array = fl["rooms"]
	var edges: Array = fl["edges"]
	if w <= 0 or h <= 0 or cells.size() != w * h:
		return {"ok": false, "error": "Invalid grid dimensions"}
	var idx := func(x: int, z: int) -> int:
		return x + z * w if x >= 0 and z >= 0 and x < w and z < h else -1
	var one := {}
	for role in ["airlock", "lift", "cache", "captain", "pod"]:
		var list := rooms.filter(func(r): return r["role"] == role)
		if list.size() != 1:
			return {"ok": false, "error": "Expected one " + role}
		one[role] = list[0]
	var links := []
	for r in rooms:
		links.append({})
	for i in rooms.size():
		var r: Dictionary = rooms[i]
		var k: int = idx.call(r["x"], r["z"])
		if r["id"] != i or k < 0 or cells[k] != DECK:
			return {"ok": false, "error": "Invalid room %d" % i}
		for o in rooms.slice(0, i):
			if absi(o["x"] - r["x"]) <= o["rx"] + r["rx"] and absi(o["z"] - r["z"]) <= o["rz"] + r["rz"]:
				return {"ok": false, "error": "Overlapping rooms %d and %d" % [r["id"], o["id"]]}
	for e in edges:
		var a: int = e["a"]
		var b: int = e["b"]
		if a == b or a < 0 or b < 0 or a >= rooms.size() or b >= rooms.size() or links[a].has(b):
			return {"ok": false, "error": "Invalid or duplicate edge"}
		links[a][b] = true
		links[b][a] = true
		var path: Array = e["path"]
		if path.size() < 2 or path[0] != Vector2i(rooms[a]["x"], rooms[a]["z"]) or path[-1] != Vector2i(rooms[b]["x"], rooms[b]["z"]):
			return {"ok": false, "error": "Mismatched route endpoints"}
	var seen := {one["airlock"]["id"]: true}
	var stack := [one["airlock"]["id"]]
	while not stack.is_empty():
		var id: int = stack.pop_back()
		for o in links[id]:
			if not seen.has(o):
				seen[o] = true
				stack.append(o)
	if seen.size() != rooms.size():
		return {"ok": false, "error": "Disconnected graph"}
	if edges.size() < rooms.size():
		return {"ok": false, "error": "No alternate loop"}
	if links[one["cache"]["id"]].size() != 1:
		return {"ok": false, "error": "Cache lost its dead end"}
	var walk := PackedByteArray()
	walk.resize(w * h)
	var padded := PackedByteArray()
	padded.resize(w * h)
	var travel := 0
	var gantries := 0
	var drops := 0
	for i in cells.size():
		var c := cells[i]
		if c > DROP:
			return {"ok": false, "error": "Unknown cell"}
		if c == GANTRY:
			gantries += 1
		if c == DROP:
			drops += 1
		if c == DECK or c == GANTRY:
			walk[i] = 1
			travel += 1
	if fl["theme"] != "temple" and (drops == 0 or gantries == 0):
		return {"ok": false, "error": "No drop or gantry"}
	var start: int = idx.call(one["airlock"]["x"], one["airlock"]["z"])
	var raw := _flood(w, h, walk, start)
	if raw["count"] != travel:
		return {"ok": false, "error": "Disconnected walkable cells"}
	# erode by one cell: a crew member needs the whole 3 x 3 round their centre
	for z in range(1, h - 1):
		for x in range(1, w - 1):
			var i := x + w * z
			padded[i] = walk[i - w - 1] & walk[i - w] & walk[i - w + 1] & walk[i - 1] & walk[i] & walk[i + 1] & walk[i + w - 1] & walk[i + w] & walk[i + w + 1]
	var clear := _flood(w, h, padded, start)
	var cpar: PackedInt32Array = clear["parent"]
	for r in rooms:
		if cpar[idx.call(r["x"], r["z"])] < 0:
			return {"ok": false, "error": "No clearance to room %d" % r["id"]}
	for e in edges:
		var path: Array = e["path"]
		for i in path.size():
			var p: Vector2i = path[i]
			if i > 0 and absi(path[i - 1].x - p.x) + absi(path[i - 1].y - p.y) != 1:
				return {"ok": false, "error": "Broken route sample"}
			if cpar[idx.call(p.x, p.y)] < 0:
				return {"ok": false, "error": "Narrow route %d to %d at %d,%d" % [e["a"], e["b"], p.x, p.y]}
	var cap: Dictionary = one["captain"]
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			if cells[idx.call(cap["x"] + dx, cap["z"] + dz)] != DECK:
				return {"ok": false, "error": "The captain's room is not clear deck"}
	for ex in [one["airlock"], one["lift"]]:
		if Vector2(ex["x"] - cap["x"], ex["z"] - cap["z"]).length() <= 17.0:
			return {"ok": false, "error": "Captain too close to an exit"}
	var route := []
	var i: int = idx.call(one["lift"]["x"], one["lift"]["z"])
	while true:
		route.append(Vector2i(i % w, i / w))
		if i == start:
			break
		i = cpar[i]
	route.reverse()
	return {"ok": true, "route": route, "travel": travel, "gantries": gantries, "drops": drops,
		"loops": edges.size() - rooms.size() + 1}

## Does a piece of scenery at `point` (metres, y up) hide the crew? Cast it back along
## `to_camera` to head height `eye`; true if it lands on deck, so fade or lower it.
static func obscures(fl: Dictionary, point: Vector3, to_camera: Vector3, eye: float) -> bool:
	if to_camera.y <= 0.0 or point.y <= eye:
		return false
	var t := (point.y - eye) / to_camera.y
	var x := int(floor(point.x - to_camera.x * t))
	var z := int(floor(point.z - to_camera.z * t))
	if x < 0 or z < 0 or x >= fl["width"] or z >= fl["height"]:
		return false
	var c: int = fl["cells"][x + z * fl["width"]]
	return c == DECK or c == GANTRY
