extends RefCounted
## What makes a ruin dangerous and clever (docs/boarding-ruins-plan.md §5, step 6):
## traps on the floor, hazards in rooms, and doors that open to a puzzle or a key.
## All placed from the ruin's seed, so they are the same every visit. Pure rules: the scene shows them.

const RuinGen = preload("res://src/sim/RuinGen.gd")

## traps: plate (darts that sting), field (an energy field: on for ON_S of every PERIOD_S), floor (gives way)
const FIELD_PERIOD_S := 4.0
const FIELD_ON_S := 2.0
const TRAP_DMG := {"plate": 15.0, "field": 20.0, "floor": 10.0}
const SPOT_TILES := 2              # a trap within this many tiles of anyone is spotted
## hazards: thin air (suit air drains), radiation (dose builds), flood (wading, half speed)
const SUIT_AIR_S := 60.0           # seconds of suit air
const AIR_RATE := {"thin_air": 2.0}   # suit seconds used per second in the room (×2: working hard)
const DOSE_RATE := 4.0             # mSv per second in a radiation room
const DOSE_LIMIT := 100.0          # above this the party is hurt
const FLOOD_SLOW := 0.5

## dress a generated ruin: traps, hazards, locked doors (puzzle or key), the key, and where they are
static func dress(L: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(L.get("seed", "x")) + "dress")
	var kind := String(L.get("kind", "forebear"))
	var ids: Array = L["rooms"].keys()
	L["traps"] = {}
	L["hazards"] = {}
	L["locks"] = []
	L["keys"] = {}
	# traps: in corridors and rooms (never in the entrance), about one per room
	var cand: Array = []
	for tl in L["walk"]:
		if String(L["walk"][tl]) != "R1" and not _is_door_tile(L, tl):
			cand.append(tl)
	cand.sort()
	for k in ids.size():
		if cand.is_empty():
			break
		var tl: Vector2i = cand[rng.randi() % cand.size()]
		var kinds := ["plate", "field", "floor"]
		L["traps"][tl] = {"kind": kinds[rng.randi() % kinds.size()], "spotted": false, "done": false}
		cand.erase(tl)
	# hazards: a third of the rooms (not the entrance)
	var hz := ["thin_air", "radiation", "flood"] if kind == "federation" else ["thin_air", "radiation"]
	for id in ids:
		if id != "R1" and rng.randf() < 0.33:
			L["hazards"][id] = hz[rng.randi() % hz.size()]
	# locked doors: walk out from the entrance; a door into a new room may be locked (puzzle or key),
	# but only if the near side can still be reached, so every lock can be met and solved
	var order := _rooms_by_depth(L)
	var n_locks := clampi(ids.size() / 4, 1, 4)
	for id in order:
		if L["locks"].size() >= n_locks or id == "R1":
			continue
		var dr := _door_into(L, id, order)
		if dr.is_empty():
			continue
		var use_key: bool = L["locks"].size() == 1          # the second lock wants a key found elsewhere
		var lock := {"door": dr, "room": id, "open": false}
		L["locks"].append(lock)
		apply_locks(L)
		var got: Dictionary = RuinGen.reachable(L, L["console"]["R1"])
		if use_key:
			# the key lies in a room the party can reach with every lock still shut
			var opts: Array = []
			for r2 in order:
				if r2 != "R1" and got.has(L["console"][r2]):
					opts.append(r2)
			var kr: String = opts[rng.randi() % opts.size()] if not opts.is_empty() else "R1"
			lock["key"] = "key_%s" % id
			L["keys"][lock["key"]] = {"tile": L["console"][kr], "room": kr, "taken": false}
		else:
			lock["puzzle"] = make_puzzle(kind, rng)
		# keep it only if every lock and every key can still be reached with the locks shut
		var fine := true
		for lk in L["locks"]:
			if not got.has(lk["door"][0]):
				fine = false
		for kk in L["keys"]:
			if not got.has(L["keys"][kk]["tile"]):
				fine = false
		if not fine:
			lock["open"] = true                 # put the step back first, then forget the lock
			apply_locks(L)
			L["locks"].erase(lock)
			if lock.has("key"):
				L["keys"].erase(lock["key"])
	apply_locks(L)
	place_finds(L)
	place_foes(L)
	place_extras(L)

## the finds: one artefact in the deepest room (the one you reach last), and in Federation ruins
## an archive terminal in each archive, command and relay room
const FOREBEAR_FINDS := ["star_disc", "forebear_core", "first_probe"]
const FEDERATION_FINDS := ["krell_chime", "sylvari_seed", "vaurak_blade", "aethel_lens", "oort_beacon", "pyre_shard"]
static func place_finds(L: Dictionary) -> void:
	# depth with every door open: the deepest room is the furthest walk from the entrance
	var was: Array = []
	for lk in L["locks"]:
		was.append(lk["open"])
		lk["open"] = true
	apply_locks(L)
	var order := _rooms_by_depth(L)
	for k in L["locks"].size():
		L["locks"][k]["open"] = was[k]
	apply_locks(L)
	var deep: String = order[order.size() - 1]
	var pool: Array = FOREBEAR_FINDS if String(L.get("kind", "forebear")) == "forebear" else FEDERATION_FINDS
	var start := absi(hash(String(L.get("seed", "x")) + "find")) % pool.size()
	var picks: Array = []
	for k in pool.size():
		picks.append(pool[(start + k) % pool.size()])
	L["find"] = {"room": deep, "tile": L["console"][deep], "choices": picks, "taken": false}
	L["terminals"] = {}
	if String(L.get("kind", "")) == "federation":
		var n := 0
		for id in order:
			if String(L["names"][id]).begins_with("ARCHIVE") or String(L["names"][id]).begins_with("COMMAND") or String(L["names"][id]).begins_with("RELAY"):
				L["terminals"][id] = {"tile": L["console"][id], "read": false, "n": n}
				n += 1

## Hostiles (owner: "only some" ruins): about a third, seeded per world, never in the entrance. A pack
## guards the find (beat it to take the find); in half of those ruins a smaller pack roams a middle room.
## Forebear ruins: guardian constructs; Federation ruins: scavengers of the local race. Each pack has a named trait.
const PACK_TRAITS := {
	"guardian": [["Shielded", "armour +0.5"], ["Swift", "half again as fast"], ["Hard-hitting", "blows ×1.4"]],
	"scavenger": [["Sharpshooters", "gun range +2 tiles"], ["Desperate", "never fall back"], ["Well armed", "one tier better guns"]],
}
const SCAV_RACES := ["krellid", "vaurak", "sylvari", "oort", "aethel"]
## 0 near Sol (under 5 ly), 1 further out (5–10 ly), 2 the far frontier (over 10 ly)
static func danger_band(dist_ly: float) -> int:
	if dist_ly < 5.0:
		return 0
	return 1 if dist_ly < 10.0 else 2

static func has_foes(seed_text: String) -> bool:
	var r := RandomNumberGenerator.new()
	r.seed = hash(seed_text + "|hostile")
	return r.randf() < 0.34

static func place_foes(L: Dictionary, local_race: String = "") -> void:
	L["foes"] = []
	var seed_text := String(L.get("seed", "x"))
	if not has_foes(seed_text):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_text + "|foes")
	var kind := "guardian" if String(L.get("kind", "forebear")) == "forebear" else "scavenger"
	var race: String = local_race if local_race != "" else SCAV_RACES[rng.randi() % SCAV_RACES.size()]
	# difficulty rises with distance from Sol (the owner's zones): near Sol small packs, no elite, no heavy hitters
	var band := danger_band(float(L.get("dist_ly", 8.0)))
	var traits: Array = []
	for t2 in PACK_TRAITS[kind]:
		if band > 0 or String(t2[0]) != "Hard-hitting":
			traits.append(t2)
	var tr: Array = traits[rng.randi() % traits.size()]
	var size_lo: int = [1, 2, 2][band]
	var size_hi: int = [2, 3, 4][band]
	var packs: Array = [[String(L["find"]["room"]), rng.randi_range(size_lo, size_hi)]]
	var order := _rooms_by_depth(L)
	if band > 0 and rng.randf() < 0.5 and order.size() > 3:
		var mid: String = order[order.size() / 2]
		if mid != "R1" and mid != String(L["find"]["room"]):
			packs.append([mid, 2])
	# vents (Aliens): further out, a vent or two in a room next to the find lets small swarmers through
	L["vents"] = []
	if band > 0:
		var nb: Array = L["nb"].get(String(L["find"]["room"]), [])
		var vr: String = nb[rng.randi() % nb.size()] if not nb.is_empty() else String(L["find"]["room"])
		if vr != "R1":
			var vt: Array = L["tiles"][vr]
			L["vents"].append(vt[rng.randi() % vt.size()])
	for pk in packs:
		var rn: String = pk[0]
		var tl: Array = L["tiles"][rn]
		for k in int(pk[1]):
			L["foes"].append({"kind": kind, "race": race, "room": rn, "tile": tl[(k * 3 + 1) % tl.size()],
				"trait": tr[0], "trait_text": tr[1], "elite": band > 0 and k == 0 and rn == String(L["find"]["room"])})

## step 12: daises (high ground), loot caches (rarity colours) and the lift down (deeper levels)
const RARITY := [["common", 1.0, Color(0.9, 0.9, 0.9)], ["rare", 3.0, Color(0.4, 0.6, 1.0)]]
const CACHE_MU := 200.0
const MAX_LEVEL := 3
static func place_extras(L: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(L.get("seed", "x")) + "|extras")
	L["high"] = {}
	L["caches"] = []
	var ids: Array = L["rooms"].keys()
	for id in ids:
		if id == "R1":
			continue
		var r: Rect2i = L["rooms"][id]
		# a dais (1.2 m) in a corner of some bigger rooms, two squares wide
		if r.size.x >= 4 and r.size.y >= 3 and rng.randf() < 0.35:
			var c := r.position
			for dy in 2:
				for dx in 2:
					var tl := c + Vector2i(dx, dy)
					if not _is_door_tile(L, tl):
						L["high"][tl] = 1.2
		# loot caches: one in about half the rooms; a third of them rare
		if rng.randf() < 0.5:
			var tl2: Vector2i = L["tiles"][id][rng.randi() % L["tiles"][id].size()]
			if tl2 != Vector2i(L["find"]["tile"]):
				var rar: int = 1 if rng.randf() < 0.33 else 0
				L["caches"].append({"tile": tl2, "rarity": rar, "taken": false})
	var lvl := int(L.get("level", 1))
	L["lift"] = {} if lvl >= MAX_LEVEL else {"tile": _lift_tile(L), "to": lvl + 1}

static func _lift_tile(L: Dictionary) -> Vector2i:
	var room: String = L["find"]["room"]
	var tl: Array = L["tiles"][room]
	for t2 in tl:
		if t2 != Vector2i(L["find"]["tile"]) and not _is_door_tile(L, t2):
			return t2
	return tl[0]

## a cache's worth: value × rarity (200 MU common, 3 × 200 = 600 MU rare)
static func cache_value(rarity: int) -> float:
	return CACHE_MU * float(RARITY[rarity][1])

## the artefact this ruin holds for a player who has already found `found`: the first of its choices
## not yet found, or "" (then the vault holds salvage instead)
static func artefact_for(L: Dictionary, found: Array) -> String:
	for a in L["find"]["choices"]:
		if not found.has(a):
			return a
	return ""

## which archive entry a terminal holds: entries in order, skipping the ones already read in full
static func archive_for(entries: Array, read: Dictionary, n: int) -> Dictionary:
	var left: Array = []
	for e in entries:
		if String(read.get(e["id"], "")) != "full":
			left.append(e)
	if left.is_empty():
		return {}
	return left[n % left.size()]

## can the party read an entry in full? a crew member of that race, or half their words learned
static func can_read(entry: Dictionary, crew_races: Array, lexicon: Dictionary) -> bool:
	var r := String(entry.get("race", "terran"))
	return r == "terran" or crew_races.has(r) or float(lexicon.get(r, 0.0)) >= 0.5

static func _is_door_tile(L: Dictionary, tl: Vector2i) -> bool:
	for dr in L["doors"]:
		if dr[0] == tl or dr[1] == tl:
			return true
	return false

## rooms in the order you reach them walking out from the entrance
static func _rooms_by_depth(L: Dictionary) -> Array:
	var start: Vector2i = L["console"]["R1"]
	var dist := {start: 0}
	var q: Array = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for n in L["adj"].get(c, []):
			if not dist.has(n):
				dist[n] = int(dist[c]) + 1
				q.append(n)
	var ids: Array = L["rooms"].keys()
	ids.sort_custom(func(a, b): return int(dist.get(L["console"][a], 9999)) < int(dist.get(L["console"][b], 9999)))
	return ids

## a door leading into this room from a space nearer the entrance
static func _door_into(L: Dictionary, id: String, order: Array) -> Array:
	for dr in L["doors"]:
		var a: String = L["walk"][dr[0]]
		var b: String = L["walk"][dr[1]]
		if b == id and a != id:
			return [dr[0], dr[1]]
		if a == id and b != id:
			return [dr[1], dr[0]]
	return []

## a locked door is a missing step: take it out of the walking graph until it opens
static func apply_locks(L: Dictionary) -> void:
	for lk in L["locks"]:
		var a: Vector2i = lk["door"][0]
		var b: Vector2i = lk["door"][1]
		if bool(lk["open"]):
			if not (L["adj"][a] as Array).has(b):
				L["adj"][a].append(b)
			if not (L["adj"][b] as Array).has(a):
				L["adj"][b].append(a)
		else:
			(L["adj"][a] as Array).erase(b)
			(L["adj"][b] as Array).erase(a)

static func open_lock(L: Dictionary, lk: Dictionary) -> void:
	lk["open"] = true
	apply_locks(L)

## every room can be reached once all locks are open (and the near side of each lock without it)
static func all_reachable_when_open(L: Dictionary) -> bool:
	var saved: Array = []
	for lk in L["locks"]:
		saved.append(lk["open"])
		lk["open"] = true
	apply_locks(L)
	var got: Dictionary = RuinGen.reachable(L, L["console"]["R1"])
	var ok := true
	for id in L["rooms"]:
		if not got.has(L["console"][id]):
			ok = false
	for k in L["locks"].size():
		L["locks"][k]["open"] = saved[k]
	apply_locks(L)
	return ok

# --- puzzles: maths in the scene, by tier ------------------------------------------------------
## {kind, q (the question), options (Array of strings), answer (index), hint, working}
static func make_puzzle(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	# (audit P3) every lock is an instrument in the scene (LockPanel.gd): `data` holds what it draws and
	# the setting that opens it. `options`/`answer` stay for older paths and tests.
	var pool := ["beam", "sequence", "lever"] if kind == "forebear" else ["power", "binary", "lever"]
	var p: String = pool[rng.randi() % pool.size()]
	match p:
		"beam":
			var inc: int = [20, 30, 35, 40, 50, 55, 65][rng.randi() % 7]
			var pz := _pz("beam", "Light strikes the crystal mirror at %d° to its face. Turn the mirror's exit vane until the beam reaches the far crystal." % inc,
				inc, [inc, 90 - inc, inc * 2, 180 - inc], "°", "Angle out = angle in (the law of reflection).", "%d° in, so %d° out." % [inc, inc])
			pz["data"] = {"inc": inc, "target": inc, "min": 5, "max": 85, "step": 5, "start": 85 if inc < 45 else 10}
			return pz
		"sequence":
			var a0 := rng.randi_range(2, 5)
			var r := rng.randi_range(2, 3)
			var seq := [a0, a0 * r, a0 * r * r, a0 * r * r * r]
			var pz2 := _pz("sequence", "The Krellid lock shows glyph bars %d, %d, %d, %d. Raise the fifth bar so it carries the pattern on." % seq, seq[3] * r,
				[seq[3] * r, seq[3] + (seq[3] - seq[2]), seq[3] * r + r, seq[3] * 2 if r == 3 else seq[3] * 3], "", "Each number is %d times the one before." % r, "%d × %d = %d." % [seq[3], r, seq[3] * r])
			pz2["data"] = {"seq": seq, "r": r, "target": seq[3] * r, "min": 0, "max": seq[3] * r * 2, "step": 1, "start": seq[3]}
			return pz2
		"binary":
			var v := rng.randi_range(5, 30)
			var bits := ""
			var x := v
			while x > 0:
				bits = str(x % 2) + bits
				x /= 2
			var pz3 := _pz("binary", "The Aethel panel wants the number %d on its five light lines. Light the right lines." % v, v, [v, v + 1, v - 2, v * 2], "",
				"Each line is worth double the one to its right: 1, 2, 4, 8, 16. Add the lit ones.", "%d = %s in binary." % [v, bits])
			pz3["data"] = {"target": v}
			return pz3
		"power":
			var mw: int = [10, 15, 20, 25, 30][rng.randi() % 5]
			var pz4 := _pz("power", "The bulkhead motor needs %d MW. Route reactor bars to it: each gives 5 MW." % mw, mw / 5,
				[mw / 5, mw / 5 + 1, mw / 5 - 1, mw], " bars", "bars = power needed ÷ power per bar.", "%d ÷ 5 = %d bars." % [mw, mw / 5])
			pz4["data"] = {"target": mw, "per": 5, "bars": 8}
			return pz4
	# lever: balance the beam, F × d on both sides (moments)
	var m1: int = [20, 30, 40, 60][rng.randi() % 4]
	var d1: int = [2, 3, 4][rng.randi() % 3]
	var m2: int = [m1 * 2, m1 / 2 if m1 >= 40 else m1 * 3, int(m1 * 1.5)][rng.randi() % 3]
	if m2 == 0:
		m2 = m1 * 2
	var ans := float(m1 * d1) / float(m2)
	var shown := snappedf(ans, 0.5)
	var pz5 := _pz("lever", "A %d kg block sits %d m left of the pivot. Slide the %d kg block along the right arm until the door beam balances." % [m1, d1, m2],
		shown, [shown, float(d1), snappedf(ans * 2.0, 0.5), snappedf(ans + 1.0, 0.5)], " m", "Balanced when mass × distance is the same both sides.", "%d × %d = %d × d, so d = %s m." % [m1, d1, m2, str(shown)])
	pz5["data"] = {"m1": m1, "d1": d1, "m2": m2, "target": shown, "min": 0.5, "max": 8.0, "step": 0.5, "start": 8.0 if shown < 4.0 else 0.5}
	return pz5

static func _pz(kind: String, q: String, ans, opts: Array, unit: String, hint: String, working: String) -> Dictionary:
	# options without repeats, the answer among them; shuffled by the value so the order is stable
	var uniq: Array = []
	for o in opts:
		if not uniq.has(o):
			uniq.append(o)
	var k := 0
	while uniq.size() < 4:
		k += 1
		var extra = ans + k if typeof(ans) == TYPE_INT else ans + 0.5 * k
		if not uniq.has(extra):
			uniq.append(extra)
	uniq.sort()
	var labels: Array = []
	for o in uniq:
		labels.append(("%s" % str(o)) + unit)
	return {"kind": kind, "q": q, "values": uniq, "options": labels, "answer": uniq.find(ans), "hint": hint, "working": working}

## the options shown for a tier: Support 2 (with the hint), Core 3, Stretch all 4
static func options_for(pz: Dictionary, tier: String) -> Array:
	var n: int = {"support": 2, "core": 3}.get(tier, 4)
	var keep: Array = [int(pz["answer"])]
	for i in pz["options"].size():
		if keep.size() >= n:
			break
		if i != int(pz["answer"]):
			keep.append(i)
	keep.sort()
	return keep

static func check(pz: Dictionary, choice: int) -> bool:
	return choice == int(pz["answer"])

# --- traps and hazards ---------------------------------------------------------------------------
## is the energy field on at time t? (on for the first FIELD_ON_S of every FIELD_PERIOD_S)
static func field_on(t: float) -> bool:
	return fposmod(t, FIELD_PERIOD_S) < FIELD_ON_S

## suit air left after t seconds in thin air (air left = start − rate × t)
static func air_left(start: float, t: float) -> float:
	return maxf(0.0, start - float(AIR_RATE["thin_air"]) * t)

## radiation dose after t seconds (dose = rate × time)
static func dose(t: float) -> float:
	return DOSE_RATE * t

## a trap steps in: what it does to whoever trod there {dmg, stun, msg}
static func trigger(trap: Dictionary, t: float) -> Dictionary:
	match String(trap["kind"]):
		"field":
			if not field_on(t):
				return {}
			return {"dmg": TRAP_DMG["field"], "stun": 0.5, "msg": "The energy field is on! Wait for it to drop (it is on %d s of every %d s)." % [int(FIELD_ON_S), int(FIELD_PERIOD_S)]}
		"floor":
			trap["done"] = true
			return {"dmg": TRAP_DMG["floor"], "stun": 1.0, "msg": "The floor gives way! A fall of about 2 m."}
	trap["done"] = true
	return {"dmg": TRAP_DMG["plate"], "stun": 0.3, "msg": "A pressure plate: darts sting from the wall."}
