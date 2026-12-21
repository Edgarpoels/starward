extends RefCounted
## Ship interiors for boarding, made like the ruin dungeons but laid out as a ship (owner, 20 Dec):
## big enough to be real (the lander fits in the hangar), generated once per ship from its seed, so a
## ship always has the same deck. Same layout shape as the ruins (rooms / walk / doors / HALL), so the
## ruin renderer and the fight rules work on it as they are.
##
## One tile = 2 m. A broad spine corridor (3 tiles = 6 m) runs bow to stern: the bridge at the bow,
## engineering at the stern, rooms on both sides opening onto the spine. The hangar takes the lander
## (14 m across its legs) with room to spare: at least 9 × 9 tiles (18 × 18 m).

const TILE_M := 2.0
const SPINE := 3                     # corridor width in tiles
const HANGAR := Vector2i(10, 9)      # 20 × 18 m
const LANDER_M := 14.0

## the rooms each race fits besides the common ones (upper band, lower band)
const COMMON_UP := ["HANGAR", "WEAPONS", "SHIELDS", "POD"]
const COMMON_DOWN := ["AIRLOCK", "MEDBAY", "O2", "REACTOR", "ARMOURY"]
## the armoured core amidships: these sit in the middle of their bands, behind heavy doors
const CORE := ["REACTOR", "SHIELDS", "ARMOURY"]
const RACE_ROOMS := {
	"terran": [["LAB", "QUARTERS"], ["CARGO"]],
	"vaurak": [["BRIG", "MESS"], ["CARGO"]],
	"krellid": [["HATCHERY"], ["RESIN STORE", "QUARTERS"]],
	"sylvari": [["GARDEN"], ["QUARTERS", "SEED VAULT"]],
	"aethel": [["SANCTUM"], ["CRYSTAL VAULT"]],
	"oort": [["ICE HOLD"], ["QUARTERS", "CARGO"]],
	"pyre": [["FORGE"], ["CARGO"]],
}
const DEPTH := {"HANGAR": 9, "AIRLOCK": 3, "POD": 3}

## Each race builds to its own plan (general principles only, no particular ship copied):
##   terran   a naval spine cut into numbered sections by extra bulkheads
##   vaurak   a battleship citadel: the brig joins the armoury and reactor in the armoured core, and
##            the citadel's bulkheads are twice as strong
##   oort     long and narrow, submarine-like: a shallow lower band and a row of sealed sections
##   krellid  hive cells (small rooms) round a central brood chamber
##   sylvari  a ring corridor round the garden
##   aethel   symmetrical, the sanctum at the centre
##   pyre     the forge at the heart, with heat vents in the corridor round it
## Common to all: one deck, the bridge at the bow, engines aft behind a bulkhead, the hangar a hub
## (it opens onto the spine twice and onto the room beside it), the core amidships.
const PLAN := {
	"terran": {"spine": 3, "extra_hatches": 2},
	"vaurak": {"spine": 3, "core_extra": ["BRIG"], "citadel": true},
	"oort": {"spine": 3, "low_band": 3, "extra_hatches": 4},
	"krellid": {"spine": 7, "centre": "HATCHERY", "cells": 3},
	"sylvari": {"spine": 7, "centre": "GARDEN"},
	"aethel": {"spine": 7, "centre": "SANCTUM", "symmetric": true},
	"pyre": {"spine": 7, "centre": "FORGE", "vents": true},
}

static func generate(seed_text: String, race: String = "terran") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("ship|" + seed_text)
	if not RACE_ROOMS.has(race):
		race = "terran"
	var plan: Dictionary = PLAN.get(race, PLAN["terran"])
	var S: int = int(plan.get("spine", SPINE))
	var hs := S / 2                                   # spine rows: mid - hs .. mid + hs
	var centre: String = String(plan.get("centre", ""))
	var core_list: Array = CORE + (plan.get("core_extra", []) as Array)
	var up: Array = COMMON_UP.duplicate()
	var down: Array = COMMON_DOWN.duplicate()
	up.append_array(RACE_ROOMS[race][0])
	down.append_array(RACE_ROOMS[race][1])
	up.erase(centre)
	down.erase(centre)
	for k in int(plan.get("cells", 0)):              # hive cells: small rooms, both bands
		(up if k % 2 == 0 else down).append("CELL %s" % "ABCDEF"[k])
	# each band: the light-built bow end, the armoured core in the middle, the light stern end. The
	# hangar leads the upper band (forward); the pods and the airlock are aft, far from the bridge, so
	# the easy way in is the long way round and the short way is to cut into the core.
	if bool(plan.get("symmetric", false)):
		# as many rooms on each side, so the two bands can mirror each other
		while up.size() < down.size():
			var mv: String = down.filter(func(r): return not r in core_list and r != "AIRLOCK")[0]
			down.erase(mv)
			up.append(mv)
		while down.size() < up.size():
			var mv2: String = up.filter(func(r): return not r in core_list and not r in ["HANGAR", "POD"])[0]
			up.erase(mv2)
			down.append(mv2)
	up = _band(up, ["HANGAR"], ["POD"], rng, core_list)
	down = _band(down, [], ["AIRLOCK"], rng, core_list)
	var band_h := HANGAR.y                            # rows in each side band
	var low_h: int = int(plan.get("low_band", band_h))
	var widths := {}
	var depths := {}
	for r in up + down:
		var cell: bool = String(r).begins_with("CELL") or (race == "krellid" and not r in ["HANGAR", "AIRLOCK", "POD"])
		widths[r] = HANGAR.x if r == "HANGAR" else (3 if r in ["AIRLOCK", "POD"] else (rng.randi_range(3, 4) if cell else rng.randi_range(4, 6)))
		var deep: int = band_h if r in up else low_h
		depths[r] = mini(int(DEPTH.get(r, rng.randi_range(4, 5) if cell else rng.randi_range(5, band_h))), deep)
	if bool(plan.get("symmetric", false)):
		# the lower band mirrors the upper, room for room (the hangar's twin is as big as the hangar)
		for k in mini(up.size(), down.size()):
			widths[down[k]] = widths[up[k]]
			depths[down[k]] = mini(int(depths[up[k]]), low_h)
	var len_up := 0
	for r in up:
		len_up += int(widths[r])
	var len_down := 0
	for r in down:
		len_down += int(widths[r])
	var cw := 9 if centre != "" else 0                # the central chamber's length
	var band := maxi(maxi(len_up, len_down), cw + 12)
	var H := 1 + band_h + S + low_h + 1
	var bow := 7                                      # bridge length
	var stern := 8                                    # engineering length
	var W := 1 + bow + band + stern + 1
	var mid := 1 + band_h + hs                        # the spine's middle row
	var L := {"W": W, "H": H, "T": 16.0, "o": Vector2.ZERO, "rooms": {}, "halls": [], "walk": {}, "adj": {}, "doors": [],
		"nb": {}, "console": {}, "cdir": {}, "tiles": {}, "kind": "ship", "names": {}, "seed": seed_text,
		"theme": "ship", "race": race, "roles": {}, "gantry": {}, "drops": {}, "mid": mid, "spine": S, "plan": plan, "core_list": core_list}
	var put_room := func(name: String, r: Rect2i) -> void:
		var id := "R1" if name == "AIRLOCK" else name    # the airlock is the entrance (R1), as in the ruins
		L["rooms"][id] = r
		L["names"][id] = name
		var tl: Array = []
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				L["walk"][Vector2i(x, y)] = id
				tl.append(Vector2i(x, y))
		L["tiles"][id] = tl
		L["console"][id] = Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2)
	# the spine
	var x0 := 1 + bow
	var x1 := x0 + band
	for y in range(mid - hs, mid + hs + 1):
		for x in range(x0, x1):
			L["walk"][Vector2i(x, y)] = "HALL"
	# the central chamber sits on the spine amidships; the spine's outer rows run round it as a ring
	if centre != "":
		var c0 := x0 + (band - cw) / 2
		put_room.call(centre, Rect2i(c0, mid - hs + 1, cw, S - 2))
		L["doors"].append([Vector2i(c0 - 1, mid), Vector2i(c0, mid)])
		L["doors"].append([Vector2i(c0 + cw, mid), Vector2i(c0 + cw - 1, mid)])
		L["doors"].append([Vector2i(c0 + cw / 2, mid - hs), Vector2i(c0 + cw / 2, mid - hs + 1)])
		L["doors"].append([Vector2i(c0 + cw / 2, mid + hs), Vector2i(c0 + cw / 2, mid + hs - 1)])
		if bool(plan.get("vents", false)):
			L["vents"] = []
			for x in range(c0 - 1, c0 + cw + 1, 2):  # heat vents along the ring, every other frame
				L["vents"].append(Vector2i(x, mid - hs))
				L["vents"].append(Vector2i(x, mid + hs))
	# bow: the bridge; stern: engineering
	put_room.call("BRIDGE", Rect2i(1, mid - 3, bow, 7))
	L["doors"].append([Vector2i(x0 - 1, mid), Vector2i(x0, mid)])
	put_room.call("ENGINES", Rect2i(x1, mid - 4, stern, 9))
	L["engines_door"] = [Vector2i(x1 - 1, mid), Vector2i(x1, mid)]
	L["doors"].append(L["engines_door"])
	# the side bands: rooms along the spine, each door in the middle of its spine side
	for side in [-1, 1]:
		var list: Array = up if side < 0 else down
		var x := x0
		var used := 0
		for r in list:
			used += int(widths[r])
		var spare := band - used                     # spread any spare length between the rooms
		for k in list.size():
			var id: String = list[k]
			var w: int = widths[id]
			var d: int = depths[id]
			var rect: Rect2i
			if side < 0:
				rect = Rect2i(x, mid - hs - d, w, d)
			else:
				rect = Rect2i(x, mid + hs + 1, w, d)
			put_room.call(id, rect)
			var dx := x + w / 2
			if side < 0:
				L["doors"].append([Vector2i(dx, mid - hs - 1), Vector2i(dx, mid - hs)])
				if id == "HANGAR":
					L["doors"].append([Vector2i(dx - 3, mid - hs - 1), Vector2i(dx - 3, mid - hs)])   # a second, wide way in
			else:
				L["doors"].append([Vector2i(dx, mid + hs + 1), Vector2i(dx, mid + hs)])
			x += w
			if id == "HANGAR" and k + 1 < list.size():
				# the hangar is a hub: the next room is built against it, with a door between
				L["doors"].append([Vector2i(x - 1, mid - hs - 1), Vector2i(x, mid - hs - 1)])
				continue
			if spare > 0 and k < list.size() - 1:
				var gap := spare / (list.size() - 1 - k)
				x += gap
				spare -= gap
	L["roles"] = {"R1": "airlock", "BRIDGE": "captain", "POD": "pod", "HANGAR": "hangar"}
	L["core"] = core_list.filter(func(r): return L["rooms"].has(r))
	L["heavy"] = {}                                   # door key -> true: the core's heavy doors
	for d in L["doors"]:
		for e in d:
			if String(L["walk"].get(e, "")) in L["core"]:
				L["heavy"][dkey(d[0], d[1])] = true
	# where a party can cut in through the hull: the outer row of the reactor, at its middle
	var rr: Rect2i = L["rooms"]["REACTOR"]
	L["breach_core"] = Vector2i(rr.position.x + rr.size.x / 2, rr.end.y - 1)
	locks(L, rng)
	crawlways(L)
	_finish(L)
	codes(L)
	hatches(L)
	return L

## Every locked room also has a maintenance crawlway: a low hatch from the corridor at the room's far
## corner, open to anyone but slow to squeeze through (Close combat: CRAWL_S). The slow way round a
## lock when there is no card, no code and no cutter.
static func crawlways(L: Dictionary) -> void:
	L["crawl"] = {}
	var mid: int = int(L.get("mid", int(L["H"]) / 2))
	var hs: int = int(L.get("spine", SPINE)) / 2
	for dk in L.get("locks", {}):
		var rn: String = L["locks"][dk]["room"]
		if rn == "BRIDGE":
			continue                                 # the bridge has no crawlway: its card, or cut
		var r: Rect2i = L["rooms"][rn]
		var x := r.position.x                        # the corner away from the main door (middle of the room)
		var a: Vector2i
		var b: Vector2i
		if r.end.y <= mid:
			a = Vector2i(x, r.end.y - 1)
			b = Vector2i(x, r.end.y)
		else:
			a = Vector2i(x, r.position.y)
			b = Vector2i(x, r.position.y - 1)
		if L["walk"].get(b, "") != "HALL":
			continue
		L["doors"].append([b, a])
		L["crawl"][dkey(a, b)] = rn

static func dkey(a: Vector2i, b: Vector2i) -> String:
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		var t := a
		a = b
		b = t
	return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y]

## a band in order: first rooms, then half the rest (shuffled), the core rooms, the other half, last rooms
static func _band(rooms: Array, first: Array, last: Array, rng: RandomNumberGenerator, core_list: Array = CORE) -> Array:
	var core := rooms.filter(func(r): return r in core_list)
	var rest := rooms.filter(func(r): return not r in core_list and not r in first and not r in last)
	_shuffle(rest, rng)
	_shuffle(core, rng)
	var h := rest.size() / 2
	return first + rest.slice(0, h) + core + rest.slice(h) + last

static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp

## adjacency as in RuinGen: within one space, or through a door
static func _finish(L: Dictionary) -> void:
	var RG = load("res://src/sim/RuinGen.gd")
	RG._finish(L)

## a quick check: every room reachable from the airlock, the hangar takes the lander
static func check(L: Dictionary) -> Dictionary:
	var RG = load("res://src/sim/RuinGen.gd")
	var reach: Dictionary = RG.reachable(L, L["console"]["R1"])
	var all := true
	for rn in L["rooms"]:
		if not reach.has(L["console"][rn]):
			all = false
	var hg: Rect2i = L["rooms"]["HANGAR"]
	return {"connected": all, "hangar_m": Vector2(hg.size) * TILE_M, "lander_fits": minf(hg.size.x, hg.size.y) * TILE_M >= LANDER_M + 2.0,
		"length_m": float(L["W"]) * TILE_M, "beam_m": float(L["H"]) * TILE_M}

## the same deck turned end for end (bow to the right): our ship in the boarding view faces theirs
static func mirrored(L: Dictionary) -> Dictionary:
	var W: int = L["W"]
	var fx := func(t: Vector2i) -> Vector2i: return Vector2i(W - 1 - t.x, t.y)
	var M := L.duplicate()
	M["rooms"] = {}
	M["walk"] = {}
	M["tiles"] = {}
	M["console"] = {}
	M["doors"] = []
	M["adj"] = {}
	M["nb"] = {}
	M["cdir"] = {}
	for rn in L["rooms"]:
		var r: Rect2i = L["rooms"][rn]
		M["rooms"][rn] = Rect2i(W - r.end.x, r.position.y, r.size.x, r.size.y)
		M["tiles"][rn] = (L["tiles"][rn] as Array).map(fx)
		M["console"][rn] = fx.call(L["console"][rn])
	for tl in L["walk"]:
		M["walk"][fx.call(tl)] = L["walk"][tl]
	for d in L["doors"]:
		M["doors"].append([fx.call(d[0]), fx.call(d[1])])
	M["heavy"] = {}
	for d in M["doors"]:
		if L.get("heavy", {}).has(dkey(fx.call(d[0]), fx.call(d[1]))):
			M["heavy"][dkey(d[0], d[1])] = true
	if L.has("breach_core"):
		M["breach_core"] = fx.call(L["breach_core"])
	if L.has("engines_door"):
		M["engines_door"] = [fx.call(L["engines_door"][0]), fx.call(L["engines_door"][1])]
	if L.has("vents"):
		M["vents"] = (L["vents"] as Array).map(fx)
	M["crawl"] = {}
	for d in M["doors"]:
		if L.get("crawl", {}).has(dkey(fx.call(d[0]), fx.call(d[1]))):
			M["crawl"][dkey(d[0], d[1])] = L["crawl"][dkey(fx.call(d[0]), fx.call(d[1]))]
	M["locks"] = {}
	for d in M["doors"]:
		var lk: Dictionary = L.get("locks", {}).get(dkey(fx.call(d[0]), fx.call(d[1])), {})
		if not lk.is_empty():
			M["locks"][dkey(d[0], d[1])] = lk
	M["mirrored"] = not bool(L.get("mirrored", false))
	_finish(M)
	codes(M)
	hatches(M)
	return M

# --- compartment codes ------------------------------------------------------------------------------
## Every room gets a code deck-frame-side, as on a real warship: deck 1 (one deck), the frame of its
## forward bulkhead (frames count up from the bow, one per 2 m tile), and its side: 0 on the centreline,
## odd to starboard, even to port. A ship heading for -x (bow on the left) has starboard at -z (the
## upper band on the plan); turned end for end, starboard is the lower band.
static func frame_at(L: Dictionary, x: int) -> int:
	return (int(L["W"]) - 1 - x if bool(L.get("mirrored", false)) else x)

static func side_of(L: Dictionary, rn: String) -> int:
	var r: Rect2i = L["rooms"][rn]
	var mid: int = int(L.get("mid", int(L["H"]) / 2))
	if r.position.y <= mid and r.end.y > mid:
		return 0                                       # across the centreline
	var upper := r.end.y <= mid
	var starboard := upper != bool(L.get("mirrored", false))
	return 1 if starboard else 2

static func codes(L: Dictionary) -> void:
	L["codes"] = {}
	for rn in L["rooms"]:
		var r: Rect2i = L["rooms"][rn]
		var f := mini(frame_at(L, r.position.x), frame_at(L, r.end.x - 1))
		L["codes"][rn] = "1-%d-%d" % [f, side_of(L, rn)]

static func code(L: Dictionary, rn: String) -> String:
	return String(L.get("codes", {}).get(rn, rn))

const SIDE_WORD := {0: "on the centreline", 1: "to starboard", 2: "to port"}

## how an order names a room at each tier: Support the code and which way frames run, Core the code,
## Stretch only where it lies from a room you can find (frames fore or aft, and which side)
static func clue(L: Dictionary, rn: String, tier: String) -> String:
	var c := code(L, rn)
	match tier:
		"support":
			return "%s (frames count up from the bow)" % c
		"stretch":
			var ref := "REACTOR" if rn != "REACTOR" and L["rooms"].has("REACTOR") else "ENGINES"
			if not L["rooms"].has(ref) or ref == rn:
				return c
			var d := int(String(c).split("-")[1]) - int(code(L, ref).split("-")[1])
			var name := String(L.get("names", {}).get(ref, ref)).to_lower()
			var way := "level with" if d == 0 else ("%d frames %s of" % [absi(d), "aft" if d > 0 else "forward"])
			return "the room %s the %s (%s), %s" % [way, name, code(L, ref), SIDE_WORD[side_of(L, rn)]]
	return c

# --- bulkheads ---------------------------------------------------------------------------------------
## Watertight-style bulkheads cut the spine into sections: one at each end of the armoured core, so the
## bow, the core and the stern are each a section. Each hatch is the three spine edges at one frame;
## its crew can seal it (Close combat). Listed bow to stern; hatch_of maps a door key to its hatch.
static func hatches(L: Dictionary) -> void:
	L["hatches"] = []
	L["hatch_of"] = {}
	if not L.has("core") or (L["core"] as Array).is_empty():
		return
	var plan: Dictionary = L.get("plan", {})
	var x0 := 1 << 20
	var x1 := -1
	for rn in L["core"]:
		var r: Rect2i = L["rooms"][rn]
		x0 = mini(x0, r.position.x)
		x1 = maxi(x1, r.end.x)
	var mid: int = int(L.get("mid", int(L["H"]) / 2))
	var hs: int = int(L.get("spine", SPINE)) / 2
	# the spine's ends (between the bridge door and the engines door)
	var sx0 := 1 << 20
	var sx1 := -1
	for tl in L["walk"]:
		if L["walk"][tl] == "HALL" and tl.y == mid:
			sx0 = mini(sx0, tl.x)
			sx1 = maxi(sx1, tl.x + 1)
	var xs: Array = [[x0, bool(plan.get("citadel", false))], [x1, bool(plan.get("citadel", false))]]
	var extra: int = int(plan.get("extra_hatches", 0))
	for k in extra:                                  # numbered sections: more bulkheads, half fore and half aft of the core
		var fore := k % 2 == 0
		var n := (extra + 1) / 2 if fore else extra / 2
		var j := k / 2 + 1
		var x := (sx0 + (x0 - sx0) * j / (n + 1)) if fore else (x1 + (sx1 - x1) * j / (n + 1))
		xs.append([x, false])
	xs.sort_custom(func(a, b): return a[0] < b[0])
	if bool(L.get("mirrored", false)):
		xs.reverse()                                 # bow first
	for xe in xs:
		var x: int = xe[0]
		var edges: Array = []
		for y in range(mid - hs, mid + hs + 1):
			var a := Vector2i(x - 1, y)
			var b := Vector2i(x, y)
			if L["walk"].get(a, "") == "HALL" and L["walk"].get(b, "") == "HALL":
				edges.append([a, b])
		if edges.is_empty():
			continue
		for e in edges:
			L["hatch_of"][dkey(e[0], e[1])] = (L["hatches"] as Array).size()
		L["hatches"].append({"x": x, "frame": mini(frame_at(L, x - 1), frame_at(L, x)) + 1, "edges": edges, "strength": 2.0 if xe[1] else 1.0})
	# the engines sit behind their own bulkhead door
	if L.has("engines_door"):
		var ed: Array = L["engines_door"]
		L["hatch_of"][dkey(ed[0], ed[1])] = (L["hatches"] as Array).size()
		L["hatches"].append({"x": maxi(ed[0].x, ed[1].x), "frame": maxi(frame_at(L, ed[0].x), frame_at(L, ed[1].x)), "edges": [ed], "strength": 1.0, "engines": true})

# --- locks -------------------------------------------------------------------------------------------
## Locked doors, three card colours (clearance) and a code lock. The bridge door takes the GOLD card,
## which their captain carries (if he runs for the pod he drops it at the pod bay). RED and BLUE each
## lock one more room; a crewman posted in another room (chosen by the seed) carries each of those
## cards and drops it when beaten. One door has a code lock: its code is another room's compartment
## code, read off that room's door sign. Every lock can also be cut through (slow), so nothing ever
## softlocks; verify() checks that without cutting, every key is reachable before its door.
const CARDS := ["RED", "BLUE", "GOLD"]
const CARD_COL := {"RED": Color(1.0, 0.3, 0.25), "BLUE": Color(0.35, 0.6, 1.0), "GOLD": Color(1.0, 0.8, 0.25)}
const NO_LOCK := ["R1", "POD", "BRIDGE"]

static func locks(L: Dictionary, rng: RandomNumberGenerator) -> void:
	L["locks"] = {}                 # door key -> {kind: card|code, colour | ref, room}
	L["card_room"] = {}             # colour -> room whose crewman carries it ("POD" for the captain's drop)
	var door_of := {}               # room -> its one door (rooms with two ways in are not locked)
	var n_doors := {}
	for d in L["doors"]:
		for e in [0, 1]:
			var rn: String = L["walk"].get(d[e], "")
			if L["rooms"].has(rn):
				n_doors[rn] = int(n_doors.get(rn, 0)) + 1
				if not door_of.has(rn):
					door_of[rn] = dkey(d[0], d[1])
	for rn in n_doors:
		if int(n_doors[rn]) > 1:
			door_of.erase(rn)
	if door_of.has("BRIDGE"):
		L["locks"][door_of["BRIDGE"]] = {"kind": "card", "colour": "GOLD", "room": "BRIDGE"}
		L["card_room"]["GOLD"] = "POD"
	var pool: Array = []
	for rn in L["rooms"]:
		# the core is armoured already (heavy doors): locks go on the light-built rooms
		if not rn in NO_LOCK and door_of.has(rn) and not rn in ["HANGAR", "ENGINES"] and not rn in L.get("core_list", CORE):
			pool.append(rn)
	pool.sort()
	_shuffle(pool, rng)
	var picks: Array = []
	while picks.size() < 3 and not pool.is_empty():
		picks.append(pool.pop_back())
	# RED and BLUE on the first two, the code lock on the third
	for k in picks.size():
		var rn: String = picks[k]
		if k < 2:
			L["locks"][door_of[rn]] = {"kind": "card", "colour": CARDS[k], "room": rn}
		else:
			var ref := "REACTOR" if rn != "REACTOR" else "SHIELDS"
			L["locks"][door_of[rn]] = {"kind": "code", "ref": ref, "room": rn}
	# who carries RED and BLUE: posted in a room that is not locked, not the bridge, not the airlock
	var posts: Array = []
	for rn in L["rooms"]:
		if not rn in picks and not rn in NO_LOCK:
			posts.append(rn)
	posts.sort()
	for k in mini(2, picks.size()):
		if posts.is_empty():
			break
		L["card_room"][CARDS[k]] = posts.pop_at(rng.randi() % posts.size())

## the code a code lock wants: the reference room's compartment code (on its door sign)
static func lock_code(L: Dictionary, lk: Dictionary) -> String:
	return code(L, String(lk.get("ref", "")))

## Walk the deck from an entry without cutting anything: doors with a card lock open once that card's
## room has been reached, a code lock once its reference room's door has been reached. Returns
## {ok: every room and the bridge reached, rooms: reached, order: keys in the order they were got}.
static func verify(L: Dictionary, from: Vector2i) -> Dictionary:
	var cards := {}
	var codes_seen := {}
	var seen := {from: true}
	var order: Array = []
	var changed := true
	while changed:
		changed = false
		var q: Array = seen.keys()
		while not q.is_empty():
			var c: Vector2i = q.pop_back()
			for n in L["adj"].get(c, []):
				if seen.has(n):
					continue
				if L.get("crawl", {}).has(dkey(c, n)):
					continue                         # verify walks without crawling: the keys must do
				var lk: Dictionary = L.get("locks", {}).get(dkey(c, n), {})
				if not lk.is_empty() and String(L["walk"].get(n, "")) == String(lk["room"]):     # a lock only stops you going in
					if String(lk["kind"]) == "card" and not cards.has(String(lk["colour"])):
						continue
					if String(lk["kind"]) == "code" and not codes_seen.has(String(lk["ref"])):
						continue
				seen[n] = true
				q.append(n)
				changed = true
		# what the reached floor gives: cards in reached rooms, codes on reached doors
		for col in L.get("card_room", {}):
			var cr: String = L["card_room"][col]
			if not cards.has(col) and _room_reached(L, cr, seen):
				cards[col] = true
				order.append(col)
				changed = true
		for rn in L["rooms"]:
			if codes_seen.has(rn):
				continue
			for d in L["doors"]:
				if (L["walk"].get(d[0], "") == rn and seen.has(d[1])) or (L["walk"].get(d[1], "") == rn and seen.has(d[0])):
					codes_seen[rn] = true
					changed = true
					break
	var rooms := {}
	for rn in L["rooms"]:
		if _room_reached(L, rn, seen):
			rooms[rn] = true
	var keys_before := true
	for dk in L.get("locks", {}):
		var lk: Dictionary = L["locks"][dk]
		if String(lk["kind"]) == "card" and String(L.get("card_room", {}).get(lk["colour"], "")) == String(lk["room"]):
			keys_before = false                     # a card locked behind its own door
	return {"ok": rooms.size() == (L["rooms"] as Dictionary).size() and rooms.has("BRIDGE") and keys_before, "rooms": rooms, "order": order}

static func _room_reached(L: Dictionary, rn: String, seen: Dictionary) -> bool:
	for tl in L["tiles"].get(rn, []):
		if seen.has(tl):
			return true
	return false
