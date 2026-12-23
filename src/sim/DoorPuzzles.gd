extends RefCounted
## The puzzles on locked doors (owner, 23 Dec: "the door code is not that interesting. This is first a game, then
## a learning tool"). Seven toys, not seven sums: nothing asks for a number, and each works by something real.
##   light    turn mirrors until the beam wakes every crystal      (reflection)
##   wheels   turn stone rings; some drag their neighbours         (gears)
##   glyphs   work out what the carvings mean, then write one      (deduction)
##   glide    a block on a frictionless floor stops only at walls  (inertia)
##   pour     fill the marked vessel to its line                   (volume)
##   crates   slide the crates to let the power cell out           (space)
##   grid     turn the conduits until every lamp is lit            (circuits)
## Pure rules, no drawing (PuzzlePanel.gd draws): make() builds one from a seed that is always solvable,
## apply() plays a move, solved() tells, next_move() finds a best move from wherever the player is (for hints).

const FOREBEAR := ["light", "wheels", "glyphs", "glide", "pour"]
const FEDERATION := ["grid", "crates", "glide", "light", "pour"]
const SHIP := ["grid", "crates", "glide", "light"]
const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

const INFO := {
	"light": {"name": "THE LIGHT LOCK", "goal": "Send the beam through every crystal and out to the door's eye. Tap a mirror to turn it.",
		"nudge": "Work backwards: start at the door's eye and ask which mirror could send light there.",
		"look": "This mirror is facing the wrong way.",
		"why": "Mirrors send light off at the same angle it came in. Lighthouses and telescopes steer light just like this."},
	"wheels": {"name": "THE STAR WHEELS", "goal": "Turn the rings until the carving is whole. Tap a ring's left or right side, or drag it round.",
		"nudge": "Some rings drag another one with them. Find out which ring moves alone, and leave that one until last.",
		"look": "This is the ring to turn now.",
		"why": "Linked rings are gears. The oldest known geared machine, over 2000 years old, tracked the Sun and Moon this way."},
	"glyphs": {"name": "THE SPEAKING WALL", "goal": "Work out what the signs under each carving mean. Then pick the three for the door's picture.",
		"nudge": "Find two carvings that share just one thing. The sign they share must be the word for it.",
		"look": "This sign belongs in the answer.",
		"why": "This is how lost writing gets read: people compare the same signs in different places until only one meaning fits."},
	"glide": {"name": "THE GLIDING STONE", "goal": "No friction here: a push sends the stone gliding until it hits something. Reach the glowing socket.",
		"nudge": "Look at the socket first. Which walls could stop the stone in line with it?",
		"look": "Push it this way.",
		"why": "With no friction, a moving thing keeps moving until something stops it. That is why a ship coasts in space with its engine off."},
	"pour": {"name": "THE THREE VESSELS", "goal": "Fill the marked vessel exactly to its glowing line. Tap one vessel, then another, to pour.",
		"nudge": "A pour stops when one vessel is full or the other is empty. What is left behind is the useful part.",
		"look": "Pour from the first glowing vessel into the second.",
		"why": "With no scales or markings, what is left over after a pour can still measure an exact amount."},
	"crates": {"name": "THE JAMMED STORE", "goal": "The door's power cell is stuck. Drag the crates until the glowing cell can slide out on the right.",
		"nudge": "Find the crate right in front of the cell, then ask what is stopping that one from moving.",
		"look": "Move this one.",
		"why": "Loading crews plan backwards like this: what must come out first goes in last."},
	"grid": {"name": "THE DEAD CIRCUIT", "goal": "Turn the conduits until power from the reactor reaches every lamp. Tap a piece to turn it.",
		"nudge": "Start at the edges and corners: a piece there has fewer ways it can point.",
		"look": "This piece needs turning.",
		"why": "Current only flows round a joined-up path. One gap, and everything after it goes dark."},
}

## the kinds for a run of doors, no two alike until they run out
static func pick_kinds(pool: Array, n: int, rng: RandomNumberGenerator) -> Array:
	var bag := pool.duplicate()
	for i in range(bag.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var x = bag[i]
		bag[i] = bag[j]
		bag[j] = x
	var out: Array = []
	for k in n:
		out.append(bag[k % bag.size()])
	return out

## Support easiest, Stretch hardest; the first door of a place is a step easier than the rest
static func level_for(tier: String, nth: int) -> int:
	return clampi(int({"support": 0, "core": 1, "stretch": 2}.get(tier, 1)) - (1 if nth == 0 else 0), 0, 2)

static func make(kind: String, level: int, seed_n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d|%d" % [kind, level, seed_n])
	var s: Dictionary
	match kind:
		"light": s = _make_light(level, rng)
		"wheels": s = _make_wheels(level, rng)
		"glyphs": s = _make_glyphs(level, rng)
		"glide": s = _make_glide(level, rng)
		"pour": s = _make_pour(level, rng)
		"crates": s = _make_crates(level, rng)
		_: s = _make_grid(level, rng)
	s["kind"] = kind
	s["level"] = level
	return s

static func solved(s: Dictionary) -> bool:
	match String(s["kind"]):
		"light": return _light_ok(s, s["mir"])
		"wheels": return (s["at"] as Array).all(func(x): return int(x) == 0)
		"glyphs": return _same(s["picked"], s["answer"])
		"glide": return s["pos"] == s["goal"]
		"pour": return int(s["now"][s["mark"]]) == int(s["line"])
		"crates": return int(s["at"][0]) + int(s["pieces"][0][2]) == 6
		"grid":
			var on := powered(s)
			return (s["lamps"] as Array).all(func(c): return on.has(c))
	return false

## plays a move; false when it changes nothing. The moves: light cell · wheels [ring, ±1] · glyphs sign ·
## glide 0–3 (east, south, west, north) · pour [from, to] · crates [piece, new place] · grid cell
static func apply(s: Dictionary, mv) -> bool:
	match String(s["kind"]):
		"light":
			if not (s["mir"] as Dictionary).has(mv):
				return false
			s["mir"][mv] = 1 - int(s["mir"][mv])
		"wheels":
			s["at"] = _turn(s, s["at"], int(mv[0]), int(mv[1]))
		"glyphs":
			if (s["picked"] as Array).has(mv):
				s["picked"].erase(mv)
			elif (s["picked"] as Array).size() < 3:
				s["picked"].append(mv)
			else:
				return false
		"glide":
			var p := _glide(s, s["pos"], int(mv))
			if p == s["pos"]:
				return false
			s["pos"] = p
		"pour":
			var n := _pour(s, s["now"], int(mv[0]), int(mv[1]))
			if n == s["now"]:
				return false
			s["now"] = n
		"crates":
			var r := crate_range(s, s["at"], int(mv[0]))
			if int(mv[1]) == int(s["at"][mv[0]]) or int(mv[1]) < r.x or int(mv[1]) > r.y:
				return false
			s["at"][mv[0]] = int(mv[1])
		"grid":
			if not (s["mask"] as Dictionary).has(mv):
				return false
			s["mask"][mv] = turned(int(s["mask"][mv]))
	return true

## a best move from here, or null when it is solved already
static func next_move(s: Dictionary):
	if solved(s):
		return null
	match String(s["kind"]):
		"light": return _light_next(s)
		"glyphs":
			for g in s["picked"]:
				if not (s["answer"] as Array).has(g):
					return g                       # take the wrong one out first
			for g in s["answer"]:
				if not (s["picked"] as Array).has(g):
					return g
		"grid":
			for c in s["order"]:
				if int(s["mask"][c]) != int(s["sol"][c]):
					return c
		"wheels":
			var mv: Array = []
			for r in (s["at"] as Array).size():
				mv.append_array([[r, 1], [r, -1]])
			return _search(s["at"], func(_a): return mv, func(a, m): return _turn(s, a, m[0], m[1]), func(a): return a.all(func(x): return x == 0))
		"glide":
			return _search(s["pos"], func(_a): return [0, 1, 2, 3], func(a, m): return _glide(s, a, m), func(a): return a == s["goal"])
		"pour":
			return _search(s["now"], func(_a): return POURS, func(a, m): return _pour(s, a, m[0], m[1]), func(a): return a[s["mark"]] == s["line"])
		"crates":
			return _search(s["at"], func(a): return _crate_moves(s, a), func(a, m):
				var n: Array = a.duplicate()
				n[m[0]] = m[1]
				return n, func(a): return a[0] + int(s["pieces"][0][2]) == 6)
	return null

## breadth-first: the first move of a shortest way to the goal; `count` gives its length instead (−1: none)
static func _search(from, moves: Callable, step: Callable, goal: Callable, count := false):
	var first := {from: null}
	var dist := {from: 0}
	var q: Array = [from]
	var i := 0
	while i < q.size():
		var a = q[i]
		i += 1
		if goal.call(a):
			return dist[a] if count else first[a]
		for m in moves.call(a):
			var n = step.call(a, m)
			if not dist.has(n):
				dist[n] = int(dist[a]) + 1
				first[n] = m if a == from else first[a]
				q.append(n)
	return -1 if count else null

static func _same(a: Array, b: Array) -> bool:
	return a.size() == b.size() and a.all(func(x): return b.has(x))

# --- light: a beam comes in from the left; mirrors are 0 "/" or 1 "\" ----------------------------------------

const BOUNCE := [[3, 2, 1, 0], [1, 0, 3, 2]]          # way in (0 E, 1 S, 2 W, 3 N) -> way out, for "/" and "\"

## the beam's cells in order: {path: [[cell, way in, way out]], out: the cell it leaves by, dir}
static func trace(s: Dictionary, mir: Dictionary) -> Dictionary:
	var c := Vector2i(0, int(s["row"]))
	var d := 0
	var path: Array = []
	var sz: Vector2i = s["size"]
	for k in 200:
		if c.x < 0 or c.y < 0 or c.x >= sz.x or c.y >= sz.y:
			return {"path": path, "out": c - DIRS[d], "dir": d}
		if (s["walls"] as Array).has(c):
			return {"path": path, "out": c, "dir": -1}
		var o: int = BOUNCE[int(mir[c])][d] if mir.has(c) else d
		path.append([c, d, o])
		d = o
		c += DIRS[d]
	return {"path": path, "out": c, "dir": -1}

static func _light_ok(s: Dictionary, mir: Dictionary) -> bool:
	var tr := trace(s, mir)
	if tr["out"] != s["eye"] or int(tr["dir"]) != int(s["eye_dir"]):
		return false
	var on := {}
	for p in tr["path"]:
		on[p[0]] = true
	return (s["crystals"] as Array).all(func(c): return on.has(c))

## every setting of the mirrors, nearest to the player's first: which mirror to turn, and how many turns off
static func _light_next(s: Dictionary, count := false):
	var cells: Array = (s["mir"] as Dictionary).keys()
	var best := 99
	var mv = null
	for m in 1 << cells.size():
		var bits := 0
		var x: int = m
		while x > 0:
			bits += x & 1
			x >>= 1
		if bits >= best:
			continue
		var t: Dictionary = s["mir"].duplicate()
		var f = null
		for i in cells.size():
			if m >> i & 1:
				t[cells[i]] = 1 - int(t[cells[i]])
				f = cells[i]
		if _light_ok(s, t):
			best = bits
			mv = f
	return best if count else mv

static func _make_light(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var sz: Vector2i = [Vector2i(5, 4), Vector2i(6, 4), Vector2i(7, 5)][level]
	var turns: int = [3, 5, 6][level]
	for tries in 3000:
		var s := {"size": sz, "row": rng.randi() % sz.y, "walls": [], "crystals": [], "mir": {}}
		var c := Vector2i(0, s["row"])
		var d := 0
		var used := {}
		var straight: Array = []
		var ok := true
		while ok:
			if c.x < 0 or c.y < 0 or c.x >= sz.x or c.y >= sz.y:
				break
			if (s["mir"] as Dictionary).has(c):
				ok = false
			elif s["mir"].size() < turns and not used.has(c) and rng.randf() < 0.45:
				var m := rng.randi() % 2
				s["mir"][c] = m
				d = BOUNCE[m][d]
			else:
				if used.has(c):
					straight.erase(c)
				else:
					straight.append(c)
			used[c] = true
			c += DIRS[d]
		if not ok or s["mir"].size() < turns or straight.size() < level + 1:
			continue
		s["eye"] = c - DIRS[d]
		s["eye_dir"] = d
		if d == 2 and s["eye"].y == s["row"]:
			continue                                 # it may not come back out where it went in
		for k in level + 1:
			s["crystals"].append(straight.pop_at(rng.randi() % straight.size()))
		var free: Array = []
		for y in sz.y:
			for x in sz.x:
				if not used.has(Vector2i(x, y)):
					free.append(Vector2i(x, y))
		for k in [1, 2, 3][level]:                       # mirrors that only mislead, and a pillar or two
			if not free.is_empty():
				s["mir"][free.pop_at(rng.randi() % free.size())] = rng.randi() % 2
		for k in level:
			if not free.is_empty():
				s["walls"].append(free.pop_at(rng.randi() % free.size()))
		for m in s["mir"]:
			s["mir"][m] = rng.randi() % 2
		if int(_light_next(s, true)) >= [2, 3, 4][level] and not _light_ok(s, s["mir"]):
			return s
	return {}

# --- wheels: rings from the outside in; `links` = [ring turned, ring dragged, same way 1 / other way −1] ------

static func _turn(s: Dictionary, a: Array, ring: int, dir: int) -> Array:
	var n := a.duplicate()
	var k := int(s["steps"])
	n[ring] = posmod(int(n[ring]) + dir, k)
	for l in s["links"]:
		if int(l[0]) == ring:
			n[l[1]] = posmod(int(n[l[1]]) + dir * int(l[2]), k)
	return n

static func _make_wheels(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var s := {"steps": [6, 8, 8][level], "picture": rng.randi() % 3}
	s["links"] = [[[0, 1, 1]], [[0, 1, 1], [1, 2, -1]], [[0, 1, 1], [1, 2, -1], [3, 0, 1]]][level]
	var n: int = [3, 3, 4][level]
	# from the finished carving outwards, every state with how many turns it is from home; pick one the right way off
	var home: Array = []
	home.resize(n)
	home.fill(0)
	var dist := {home: 0}
	var q: Array = [home]
	var good: Array = []
	var i := 0
	while i < q.size():
		var a: Array = q[i]
		i += 1
		if int(dist[a]) >= [3, 5, 7][level] and int(dist[a]) <= [4, 6, 8][level] and not a.has(0):
			good.append(a)
		for r in n:
			for d in [1, -1]:
				var b := _turn(s, a, r, d)
				if not dist.has(b):
					dist[b] = int(dist[a]) + 1
					q.append(b)
	s["at"] = good[rng.randi() % good.size()]
	return s

# --- glyphs: a carving is [thing, how many, colour]; every value has its own sign ------------------------------

## what a sign's set of carvings looks like: two values seen in just the same carvings cannot be told apart
static func _seen_in(shown: Array, slot: int, v: int) -> int:
	var m := 0
	for i in shown.size():
		if int(shown[i][slot]) == v:
			m |= 1 << i
	return m

static func _make_glyphs(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var sizes: Array = [[3, 2, 2], [3, 3, 3], [4, 3, 3]][level]
	var n: int = [3, 4, 5][level]
	for tries in 4000:
		var shown: Array = []
		while shown.size() < n:
			var c := [rng.randi() % int(sizes[0]), rng.randi() % int(sizes[1]), rng.randi() % int(sizes[2])]
			if not shown.has(c):
				shown.append(c)
		var want := [rng.randi() % int(sizes[0]), rng.randi() % int(sizes[1]), rng.randi() % int(sizes[2])]
		if shown.has(want):
			continue
		# fair only if each sign the answer needs is pinned down by where it does and does not appear
		var marks := {}
		for slot in 3:
			for v in int(sizes[slot]):
				var m := _seen_in(shown, slot, v)
				marks[m] = int(marks.get(m, 0)) + 1
		var ok := true
		var most := 0
		for slot in 3:
			var m := _seen_in(shown, slot, want[slot])
			if m == 0 or int(marks[m]) > 1:
				ok = false
			for c in shown:
				var same := 0
				for z in 3:
					same += 1 if c[z] == want[z] else 0
				most = maxi(most, same)
		if not ok or (level > 0 and most > 1 and tries < 2000):
			continue
		var word := {}                                  # [slot, value] -> sign: the same signs in every ruin (SignBook)
		for slot in 3:
			for v in int(sizes[slot]):
				word[[slot, v]] = [0, 4, 7][slot] + v
		var s := {"shown": shown, "want": want, "picked": [], "texts": [], "answer": [], "bank": []}
		for c in shown:
			var tx := [word[[0, c[0]]], word[[1, c[1]]], word[[2, c[2]]]]
			if level == 2:                              # their word order is not fixed at the hardest level
				var r := rng.randi() % 3
				tx = [tx[r], tx[(r + 1) % 3], tx[(r + 2) % 3]]
			s["texts"].append(tx)
			for g in tx:
				if not s["bank"].has(g):
					s["bank"].append(g)
		for i in range(s["bank"].size() - 1, 0, -1):       # shuffled: their order must not give them away
			var j := rng.randi() % (i + 1)
			var x = s["bank"][i]
			s["bank"][i] = s["bank"][j]
			s["bank"][j] = x
		for z in 3:
			s["answer"].append(word[[z, want[z]]])
		return s
	return {}

# --- glide: the stone goes on until a wall, or the socket catches it --------------------------------------------

static func _glide(s: Dictionary, from: Vector2i, d: int) -> Vector2i:
	var c := from
	var sz: Vector2i = s["size"]
	while c != s["goal"]:
		var n: Vector2i = c + DIRS[d]
		if n.x < 0 or n.y < 0 or n.x >= sz.x or n.y >= sz.y or (s["walls"] as Dictionary).has(n):
			break
		c = n
	return c

## wherever the player can slide it, there is still a way home: no dead ends
static func _no_traps(s: Dictionary) -> bool:
	var q: Array = [s["pos"]]
	var next := {}                                       # where each reachable spot leads
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		if next.has(c):
			continue
		next[c] = [0, 1, 2, 3].map(func(d): return _glide(s, c, d))
		q.append_array(next[c])
	var home := {s["goal"]: true}
	var grew := true
	while grew:
		grew = false
		for c in next:
			if not home.has(c) and (next[c] as Array).any(func(x): return home.has(x)):
				home[c] = true
				grew = true
	return next.keys().all(func(c): return home.has(c))

static func _make_glide(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var sz: Vector2i = [Vector2i(7, 5), Vector2i(8, 5), Vector2i(9, 6)][level]
	var best := {}
	var best_n := 0
	for tries in 1500:
		var s := {"size": sz, "walls": {}, "pos": Vector2i(rng.randi() % sz.x, rng.randi() % sz.y), "goal": Vector2i(rng.randi() % sz.x, rng.randi() % sz.y)}
		for k in int(sz.x * sz.y * 0.18):
			var w := Vector2i(rng.randi() % sz.x, rng.randi() % sz.y)
			if w != s["pos"] and w != s["goal"]:
				s["walls"][w] = true
		var n: int = _search(s["pos"], func(_a): return [0, 1, 2, 3], func(a, m): return _glide(s, a, m), func(a): return a == s["goal"], true)
		if n > best_n and n <= [4, 6, 10][level] and _no_traps(s):
			best = s
			best_n = n
			if n >= [3, 5, 7][level]:
				break
	return best

# --- pour: three vessels, no marks but the glowing line --------------------------------------------------------

const POURS := [[0, 1], [0, 2], [1, 0], [1, 2], [2, 0], [2, 1]]

static func _pour(s: Dictionary, a: Array, i: int, j: int) -> Array:
	var n := a.duplicate()
	var v := mini(int(a[i]), int(s["caps"][j]) - int(a[j])) if i != j else 0
	n[i] = int(n[i]) - v
	n[j] = int(n[j]) + v
	return n

static func _make_pour(level: int, rng: RandomNumberGenerator) -> Dictionary:
	for tries in 3000:
		var big := rng.randi_range(7, 10)
		var mid := rng.randi_range(4, big - 1)
		var sm := rng.randi_range(2, mid - 1)
		var s := {"caps": [big, mid, sm], "now": [big, 0, 0], "mark": rng.randi() % 2}
		s["line"] = rng.randi_range(1, int(s["caps"][s["mark"]]) - 1)
		var n: int = _search(s["now"], func(_a): return POURS, func(a, m): return _pour(s, a, m[0], m[1]), func(a): return a[s["mark"]] == s["line"], true)
		if n >= [2, 4, 6][level] and n <= [3, 5, 8][level]:
			return s
	return {}

# --- crates: baked yards (tools/dungeon/bake_crates.py), turned upside down half the time -----------------------

static var _yards: Array = []

static func _make_crates(level: int, rng: RandomNumberGenerator) -> Dictionary:
	if _yards.is_empty():
		_yards = JSON.parse_string(FileAccess.get_file_as_string("res://src/data/crate_puzzles.json"))
	var y: Dictionary = _yards[level][rng.randi() % (_yards[level] as Array).size()]
	var flip := rng.randf() < 0.5
	var s := {"pieces": [], "at": []}
	for p in y["pieces"]:
		var q := [int(p[0]), int(p[1]), int(p[2]), int(p[3])]
		if flip:
			q[1] = 6 - q[1] - (1 if q[3] == 1 else q[2])
		s["pieces"].append(q)
		s["at"].append(q[0] if q[3] == 1 else q[1])
	return s

## how far piece i can slide from where it is: its lowest and highest place
static func crate_range(s: Dictionary, a: Array, i: int) -> Vector2i:
	var occ := {}
	for k in a.size():
		if k != i:
			var p: Array = s["pieces"][k]
			for z in int(p[2]):
				occ[Vector2i(a[k] + z, p[1]) if p[3] == 1 else Vector2i(p[0], a[k] + z)] = true
	var me: Array = s["pieces"][i]
	var lo: int = a[i]
	var hi: int = a[i]
	while lo > 0 and not occ.has(Vector2i(lo - 1, me[1]) if me[3] == 1 else Vector2i(me[0], lo - 1)):
		lo -= 1
	while hi + int(me[2]) < 6 and not occ.has(Vector2i(hi + me[2], me[1]) if me[3] == 1 else Vector2i(me[0], hi + me[2])):
		hi += 1
	return Vector2i(lo, hi)

static func _crate_moves(s: Dictionary, a: Array) -> Array:
	var out: Array = []
	for i in a.size():
		var r := crate_range(s, a, i)
		for p in range(r.x, r.y + 1):
			if p != a[i]:
				out.append([i, p])
	return out

# --- grid: conduit pieces, each a set of open sides (1 E, 2 S, 4 W, 8 N) ----------------------------------------

static func turned(m: int) -> int:
	return ((m << 1) | (m >> 3)) & 15

## every cell the reactor's power reaches
static func powered(s: Dictionary) -> Dictionary:
	var on := {s["source"]: true}
	var q: Array = [s["source"]]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d in 4:
			var n: Vector2i = c + DIRS[d]
			if int(s["mask"][c]) >> d & 1 and s["mask"].has(n) and int(s["mask"][n]) >> ((d + 2) % 4) & 1 and not on.has(n):
				on[n] = true
				q.append(n)
	return on

static func _make_grid(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var sz: Vector2i = [Vector2i(4, 3), Vector2i(5, 4), Vector2i(7, 4)][level]
	var src := Vector2i(0, rng.randi() % sz.y)
	var s := {"size": sz, "source": src, "sol": {src: 0}, "order": [src], "lamps": [], "mask": {}}
	var edge: Array = [src]
	while not edge.is_empty():                            # grow a tree over the whole board
		var i := edge.size() - 1 if rng.randf() < 0.6 else rng.randi() % edge.size()
		var c: Vector2i = edge[i]
		var ways: Array = []
		for d in 4:
			var n: Vector2i = c + DIRS[d]
			if n.x >= 0 and n.y >= 0 and n.x < sz.x and n.y < sz.y and not s["sol"].has(n):
				ways.append(d)
		if ways.is_empty() or (c == src and int(s["sol"][c]) != 0 and level < 2):
			edge.remove_at(i)
			continue
		var d2: int = ways[rng.randi() % ways.size()]
		var n2: Vector2i = c + DIRS[d2]
		s["sol"][c] = int(s["sol"][c]) | 1 << d2
		s["sol"][n2] = 1 << ((d2 + 2) % 4)
		s["order"].append(n2)
		edge.append(n2)
	for c in s["sol"]:
		var m := int(s["sol"][c])
		if m in [1, 2, 4, 8] and c != src:
			s["lamps"].append(c)
		for k in rng.randi() % 4:
			m = turned(m)
		s["mask"][c] = m
	while solved(s.merged({"kind": "grid"})):
		s["mask"][s["lamps"][0]] = turned(int(s["mask"][s["lamps"][0]]))
	return s
