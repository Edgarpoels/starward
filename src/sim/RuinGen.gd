extends RefCounted
## Ruin dungeons (docs/boarding-ruins-plan.md §5). One ruin per world, built from the world's seed,
## so it is the same on every visit. The result is a deck layout in the same shape the close-combat
## decks use ({W, H, rooms, halls, walk, adj, doors, tiles, console, nb}), so the 3D kit (Ship3D)
## and the squad code can walk it unchanged.
##
## Rooms come from a binary space partition of the grid; corridors join them as a spanning tree
## (every room reachable) plus about 15% extra links so there are loops to explore.

const TILE_M := 2.0                      # one tile is 2 m (the map's scale bar)
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const KINDS := {
	"forebear": ["HALL OF RINGS", "SHRINE", "MACHINE ROOM", "VAULT", "CRYSTAL GALLERY", "COLLAPSE"],
	"federation": ["ARCHIVE", "COMMAND", "QUARTERS", "LAB", "RELAY ROOM", "STORES"],
}

## n_rooms 8..20; kind "forebear" or "federation"
static func generate(seed_text: String, n_rooms: int = 12, kind: String = "forebear") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_text)
	n_rooms = clampi(n_rooms, 8, 20)
	var W := 14 + n_rooms * 3
	var H := 10 + n_rooms * 2
	# BSP: split the grid until there are enough leaves, then put one room in each leaf
	var leaves: Array = [Rect2i(1, 1, W - 2, H - 2)]
	var guard := 0
	while leaves.size() < n_rooms and guard < 400:
		guard += 1
		leaves.sort_custom(func(a, b): return a.get_area() > b.get_area())
		var r: Rect2i = leaves[0]
		var vertical := r.size.x > r.size.y if absi(r.size.x - r.size.y) > 2 else rng.randf() < 0.5
		if vertical and r.size.x >= 11:
			var cut := rng.randi_range(5, r.size.x - 5)
			leaves.remove_at(0)
			leaves.append(Rect2i(r.position, Vector2i(cut, r.size.y)))
			leaves.append(Rect2i(r.position + Vector2i(cut, 0), Vector2i(r.size.x - cut, r.size.y)))
		elif not vertical and r.size.y >= 11:
			var cut2 := rng.randi_range(5, r.size.y - 5)
			leaves.remove_at(0)
			leaves.append(Rect2i(r.position, Vector2i(r.size.x, cut2)))
			leaves.append(Rect2i(r.position + Vector2i(0, cut2), Vector2i(r.size.x, r.size.y - cut2)))
		elif r.size.x >= 11:
			var cut3 := rng.randi_range(5, r.size.x - 5)
			leaves.remove_at(0)
			leaves.append(Rect2i(r.position, Vector2i(cut3, r.size.y)))
			leaves.append(Rect2i(r.position + Vector2i(cut3, 0), Vector2i(r.size.x - cut3, r.size.y)))
		elif r.size.y >= 11:
			var cut4 := rng.randi_range(5, r.size.y - 5)
			leaves.remove_at(0)
			leaves.append(Rect2i(r.position, Vector2i(r.size.x, cut4)))
			leaves.append(Rect2i(r.position + Vector2i(0, cut4), Vector2i(r.size.x, r.size.y - cut4)))
		else:
			break
	leaves.sort_custom(func(a, b): return a.position.y * 1000 + a.position.x < b.position.y * 1000 + b.position.x)
	var L := {"W": W, "H": H, "T": 16.0, "o": Vector2.ZERO, "rooms": {}, "halls": [], "walk": {}, "adj": {}, "doors": [],
		"nb": {}, "console": {}, "cdir": {}, "tiles": {}, "kind": kind, "names": {}, "seed": seed_text}
	var names: Array = KINDS.get(kind, KINDS["forebear"])
	var centres: Array = []
	var ids: Array = []
	for k in leaves.size():
		var lf: Rect2i = leaves[k]
		var w := rng.randi_range(3, mini(6, lf.size.x - 2))
		var h := rng.randi_range(3, mini(5, lf.size.y - 2))
		var x := lf.position.x + rng.randi_range(1, maxi(1, lf.size.x - w - 1))
		var y := lf.position.y + rng.randi_range(1, maxi(1, lf.size.y - h - 1))
		var id := "R%d" % (k + 1)
		var rr := Rect2i(x, y, w, h)
		L["rooms"][id] = rr
		var nm: String = names[(k - 1) % names.size()]
		if k > names.size():
			nm += " %d" % ((k - 1) / names.size() + 1)
		L["names"][id] = nm if k > 0 else "ENTRANCE"
		var tl: Array = []
		for yy in range(rr.position.y, rr.end.y):
			for xx in range(rr.position.x, rr.end.x):
				L["walk"][Vector2i(xx, yy)] = id
				tl.append(Vector2i(xx, yy))
		L["tiles"][id] = tl
		L["console"][id] = Vector2i(rr.position.x + rr.size.x / 2, rr.position.y + rr.size.y / 2)
		centres.append(Vector2(rr.get_center()))
		ids.append(id)
	# corridors: a spanning tree (Prim, by distance) plus ~15% extra links for loops
	var links: Array = []
	var in_tree := {0: true}
	while in_tree.size() < ids.size():
		var best := [-1, -1, INF]
		for a in in_tree:
			for b in ids.size():
				if in_tree.has(b):
					continue
				var d := (centres[a] as Vector2).distance_to(centres[b])
				if d < float(best[2]):
					best = [a, b, d]
		in_tree[best[1]] = true
		links.append([best[0], best[1]])
	var extra := maxi(1, int(round(ids.size() * 0.15)))
	for e in extra:
		var a2 := rng.randi_range(0, ids.size() - 1)
		var near := -1
		var nd := INF
		for b2 in ids.size():
			if b2 == a2 or links.has([a2, b2]) or links.has([b2, a2]):
				continue
			var d2 := (centres[a2] as Vector2).distance_to(centres[b2])
			if d2 < nd:
				nd = d2
				near = b2
		if near >= 0:
			links.append([a2, near])
	for lk in links:
		_corridor(L, ids[lk[0]], ids[lk[1]], rng)
	_finish(L)
	return L

## an L-shaped corridor from one room's edge to the other's, with a door where it meets each room
static func _corridor(L: Dictionary, a: String, b: String, rng: RandomNumberGenerator) -> void:
	var ra: Rect2i = L["rooms"][a]
	var rb: Rect2i = L["rooms"][b]
	var pa := Vector2i(rng.randi_range(ra.position.x, ra.end.x - 1), rng.randi_range(ra.position.y, ra.end.y - 1))
	var pb := Vector2i(rng.randi_range(rb.position.x, rb.end.x - 1), rng.randi_range(rb.position.y, rb.end.y - 1))
	var path: Array = []
	var p := pa
	var horiz_first := rng.randf() < 0.5
	var guard := 0
	while p != pb and guard < 500:
		guard += 1
		if (horiz_first and p.x != pb.x) or p.y == pb.y:
			p.x += signi(pb.x - p.x)
		else:
			p.y += signi(pb.y - p.y)
		path.append(p)
	# lay hall tiles on empty ground, and a door wherever the path steps from a space into a room or out of one
	var prev := pa
	for q in path:
		if not L["walk"].has(q):
			L["walk"][q] = "HALL"
		var a_sp: String = L["walk"][prev]
		var b_sp: String = L["walk"][q]
		if a_sp != b_sp and not _has_door(L, prev, q):
			L["doors"].append([prev, q])
		prev = q

static func _has_door(L: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	for dr in L["doors"]:
		if (dr[0] == a and dr[1] == b) or (dr[0] == b and dr[1] == a):
			return true
	return false

## who can step where: within the same space, or through a door (as the ship decks do)
static func _finish(L: Dictionary) -> void:
	for tl in L["walk"]:
		var nbrs := []
		for dv in DIRS:
			var n: Vector2i = tl + dv
			if L["walk"].has(n) and L["walk"][n] == L["walk"][tl]:
				nbrs.append(n)
		L["adj"][tl] = nbrs
	for dr in L["doors"]:
		if not (L["adj"][dr[0]] as Array).has(dr[1]):
			L["adj"][dr[0]].append(dr[1])
		if not (L["adj"][dr[1]] as Array).has(dr[0]):
			L["adj"][dr[1]].append(dr[0])
	for rn in L["rooms"]:
		var nb := []
		for tl in L["tiles"][rn]:
			for dv in DIRS:
				var o2: String = L["walk"].get(tl + dv, "")
				if o2 != "" and o2 != "HALL" and o2 != rn and not o2 in nb:
					nb.append(o2)
		L["nb"][rn] = nb
		L["cdir"][rn] = Vector2i(0, -1)

## every tile reachable from a tile (breadth first through steps and doors)
static func reachable(L: Dictionary, from: Vector2i) -> Dictionary:
	var seen := {from: true}
	var q: Array = [from]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for n in L["adj"].get(c, []):
			if not seen.has(n):
				seen[n] = true
				q.append(n)
	return seen

## shortest walk between two tiles, as a list of tiles (empty if none)
static func path(L: Dictionary, a: Vector2i, b: Vector2i) -> Array:
	if a == b:
		return []
	var prev := {a: a}
	var q: Array = [a]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c == b:
			break
		for n in L["adj"].get(c, []):
			if not prev.has(n):
				prev[n] = c
				q.append(n)
	if not prev.has(b):
		return []
	var out: Array = []
	var c2 := b
	while c2 != a:
		out.push_front(c2)
		c2 = prev[c2]
	return out

## grid distance: steps along the grid (no diagonals), the Core-tier sum
static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

## straight-line distance in metres (Pythagoras), the Stretch-tier comparison
static func straight_m(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a - b).length() * TILE_M
