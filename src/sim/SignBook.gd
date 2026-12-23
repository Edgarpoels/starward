extends RefCounted
## The Forebear signs (owner, 23 Dec). Fourteen signs that mean the same in every ruin. Carved walls and the Speaking
## Wall doors show them beside pictures; the player writes down what they think each means. When three guesses are right
## they lock in together (so nobody gets there by trying every word). Known signs show their word everywhere, and the
## eight stone tablets turn into a story. Kept in StoryState.signs:
##   {seen: [carving keys], walls: [wall numbers found], guess: {sign: meaning}, known: [signs], tablets: {number: "part"|"full"}}
## A carving: {a: [thing 0–3, how many 1–3 (0: not said), colour 0–2 (−1: not said)], dark, home, ring, feeds: [thing, n, colour]}

const WORDS := ["SUN", "WORLD", "SHIP", "LIFE", "ONE", "TWO", "THREE", "GOLD", "BLUE", "RED", "FEEDS", "DARK", "RING", "HOME"]
enum { SUN, WORLD, SHIP, LIFE, ONE, TWO, THREE, GOLD, BLUE, RED, FEEDS, DARK, RING, HOME }
## which drawn sign stands for which word (SignArt.SIGNS): mixed, so shapes give nothing away
const SHAPE := [9, 3, 12, 6, 0, 10, 5, 2, 7, 13, 4, 11, 1, 8]

## the carved walls, met in this order whichever ruins you visit
const WALLS := [
	[{"a": [1, 1, 1]}, {"a": [1, 2, 1]}, {"a": [0, 1, 0]}],
	[{"a": [2, 2, 0]}, {"a": [1, 1, 2]}, {"a": [3, 3, 1]}],
	[{"ring": true, "a": [0, 0, 0]}, {"ring": true}, {"a": [1, 0, -1], "dark": true}],
	[{"ring": true, "feeds": [0, 0, 2]}, {"a": [0, 0, 0], "feeds": [3, 3, -1]}, {"a": [0, 0, -1], "dark": true}],
	[{"a": [1, 0, 1], "home": true}, {"a": [2, 0, 2], "home": true}, {"a": [0, 3, 2]}],
	[{"a": [2, 1, -1], "dark": true}, {"a": [3, 2, 0]}, {"a": [1, 3, 0]}],
]
const TABLETS := [
	{"title": "The first tablet", "lines": [[ONE, BLUE, WORLD], [HOME]], "text": "We began on one blue world. It was home."},
	{"title": "The tablet of seeds", "lines": [[LIFE], [TWO, WORLD], [THREE, WORLD]], "text": "Life took root on a second world, and then on a third."},
	{"title": "The tablet of ships", "lines": [[THREE, SHIP], [RED, SUN]], "text": "Three ships went to look at the red suns, the oldest of all."},
	{"title": "The tablet of endings", "lines": [[RED, SUN], [DARK], [DARK, WORLD]], "text": "Red suns go dark in the end, and their worlds go dark with them."},
	{"title": "The tablet of the ring", "lines": [[RING], [FEEDS], [RED, SUN]], "text": "So we built the ring. It feeds a red sun."},
	{"title": "The tablet of joy", "lines": [[RED, SUN], [GOLD, SUN], [LIFE]], "text": "The red sun shone gold again, and life went on under it."},
	{"title": "The tablet of the mistake", "lines": [[RING], [FEEDS], [GOLD, SUN], [DARK, WORLD]], "text": "But when the ring feeds a young gold sun, the sun flares, and its worlds go dark. This was our mistake."},
	{"title": "The last tablet", "lines": [[THREE, SHIP], [DARK], [ONE, WORLD], [HOME]], "text": "Three ships left in the dark, for one far world. It is home now. Come and find us."},
]
const TABLET_MU := 200.0

static func fresh() -> Dictionary:
	return {"seen": [], "walls": [], "guess": {}, "known": [], "tablets": {}}

## a save brings numbers back as floats and keys as text: put them right
static func fix(b) -> Dictionary:
	var out := fresh()
	if not b is Dictionary:
		return out
	for k in b.get("seen", []):
		out["seen"].append(String(k))
	for k in ["walls", "known"]:
		for x in b.get(k, []):
			out[k].append(int(x))
	for g in b.get("guess", {}):
		out["guess"][int(g)] = int(b["guess"][g])
	for g in b.get("tablets", {}):
		out["tablets"][int(g)] = String(b["tablets"][g])
	return out

## the signs under a carving
static func signs_of(c: Dictionary) -> Array:
	var out: Array = []
	if bool(c.get("ring", false)):
		out.append(RING)
	if c.has("a"):
		_say_thing(out, c["a"], bool(c.get("dark", false)))
	if c.has("feeds"):
		out.append(FEEDS)
		_say_thing(out, c["feeds"], false)
	if bool(c.get("home", false)):
		out.append(HOME)
	return out

static func _say_thing(out: Array, a: Array, dark: bool) -> void:
	if int(a[1]) > 0:
		out.append(ONE + int(a[1]) - 1)
	if int(a[2]) >= 0:
		out.append(GOLD + int(a[2]))
	if dark:
		out.append(DARK)
	out.append(int(a[0]))

## carvings by key: "w<wall>,<n>" from a wall, "d<thing>,<count>,<colour>" from a Speaking Wall door
static func carving(key: String) -> Dictionary:
	var p := key.substr(1).split(",")
	if key.begins_with("w"):
		return WALLS[int(p[0])][int(p[1])]
	return {"a": [int(p[0]), int(p[1]), int(p[2])]}

static func see(b: Dictionary, keys: Array) -> int:
	var n := 0
	for k in keys:
		if not b["seen"].has(k):
			b["seen"].append(k)
			n += 1
	return n

## the wall this ruin holds: the one it had before, or the first the player has not met
static func next_wall(b: Dictionary) -> int:
	for k in WALLS.size():
		if not b["walls"].has(k):
			return k
	return -1

static func find_wall(b: Dictionary, k: int) -> void:
	if not b["walls"].has(k):
		b["walls"].append(k)
	see(b, range(WALLS[k].size()).map(func(i): return "w%d,%d" % [k, i]))

static func next_tablet(b: Dictionary) -> int:
	for k in TABLETS.size():
		if not b["tablets"].has(k):
			return k
	return -1

## the carvings met so far that carry a sign
static func with_sign(b: Dictionary, g: int) -> Array:
	return b["seen"].filter(func(k): return signs_of(carving(k)).has(g))

static func met(b: Dictionary, g: int) -> bool:
	return not with_sign(b, g).is_empty() or b["tablets"].keys().any(func(t): return TABLETS[t]["lines"].any(func(l): return l.has(g)))

## can this sign be pinned down from what has been seen? only if no other unknown one turns up in just the same carvings
static func sure(b: Dictionary, g: int) -> bool:
	var mine := str(with_sign(b, g))
	if mine == "[]":
		return false
	for o in WORDS.size():
		if o != g and not b["known"].has(o) and str(with_sign(b, o)) == mine:
			return false
	return true

## write down a guess; returns the signs that lock in because of it
static func guess(b: Dictionary, g: int, meaning: int, tier := "core") -> Array:
	if b["known"].has(g):
		return []
	for o in b["guess"].keys():
		if int(b["guess"][o]) == meaning and not b["known"].has(o):
			b["guess"].erase(o)                        # one word, one sign
	b["guess"][g] = meaning
	var right: Array = []
	for o in b["guess"]:
		if int(b["guess"][o]) == int(o) and not b["known"].has(o):
			right.append(int(o))
	var need := mini(2 if tier == "support" else 3, WORDS.size() - b["known"].size())
	if right.size() < need:
		return []
	b["known"].append_array(right)
	return right

static func tell(b: Dictionary, g: int) -> void:         # the last hint
	if not b["known"].has(g):
		for o in b["guess"].keys():
			if int(b["guess"][o]) == g:
				b["guess"].erase(o)
		b["guess"][g] = g
		b["known"].append(g)

static func readable(b: Dictionary, t: int) -> bool:
	return TABLETS[t]["lines"].all(func(l): return l.all(func(g): return b["known"].has(g)))

## tablets that have just become readable: marks them read and returns their numbers
static func newly_read(b: Dictionary) -> Array:
	var out: Array = []
	for t in b["tablets"]:
		if String(b["tablets"][t]) != "full" and readable(b, t):
			b["tablets"][t] = "full"
			out.append(t)
	return out

static func all_read(b: Dictionary) -> bool:
	return range(TABLETS.size()).all(func(t): return String(b["tablets"].get(t, "")) == "full")
