extends RefCounted
## How people move, for the boarding RTS and the ruins (owner's feedback, 20 Dec): no jump from
## standing to full speed, no instant about-turns, a walk and a run.
##   - speed ramps up over ACCEL_S and eases down over DECEL_S before the end of the path
##   - turning is limited to TURN_DEG_S; they turn first and then go (speed × how well they face the way)
##   - walk 1.4 m/s, run 3.5 m/s (a person 1.9 m tall); they run only when ordered or under fire
## Distances here are metres; the scenes' tiles are 2 m (Ship3D.TILE).

const WALK_MS := 1.4
const RUN_MS := 3.5
const ACCEL_S := 0.45            # 0 → full speed
const DECEL_S := 0.3             # full speed → stop
const TURN_DEG_S := 540.0        # an about-turn takes a third of a second
const TILE_M := 2.0

## the top speed for this person now (m/s), before the scene's own factors (air, loads, floods)
static func top_ms(m: Dictionary) -> float:
	return RUN_MS if running(m) else WALK_MS

static func running(m: Dictionary) -> bool:
	return bool(m.get("run", false)) or float(m.get("under_fire", 0.0)) > 0.0

## metres left along a path of tiles from pos
static func path_left_m(pos: Vector2, path: Array) -> float:
	var d := 0.0
	var p := pos
	for q in path:
		d += Vector2(q).distance_to(p)
		p = Vector2(q)
	return d * TILE_M

## one step: turn towards dir, then speed up or slow down. Returns the metres to move this frame.
## m keeps "spd" (m/s) and "face" (unit vector on the floor).
static func advance(m: Dictionary, delta: float, top: float, dir: Vector2, left_m: float) -> float:
	var spd := float(m.get("spd", 0.0))
	if dir.length() > 0.001:
		dir = dir.normalized()
		var fw: Vector2 = m.get("face", dir)
		if fw.length() < 0.001:
			fw = dir
		var ang := fw.angle_to(dir)
		var turn := deg_to_rad(TURN_DEG_S) * delta
		fw = fw.rotated(clampf(ang, -turn, turn)).normalized()
		m["face"] = fw
		var align := clampf(fw.dot(dir), 0.0, 1.0)
		# braking: slow early enough to stop on the spot (v² = 2·a·d)
		var decel := top / DECEL_S
		var want := minf(top, sqrt(2.0 * decel * maxf(0.0, left_m)) + (0.15 if left_m > 0.01 else 0.0))
		if left_m <= 0.01:
			want = 0.0
		if want > spd:
			spd = minf(want, spd + top / ACCEL_S * delta)
		else:
			spd = maxf(want, spd - decel * delta)
		m["spd"] = spd
		return minf(spd * align * align * delta, maxf(0.0, left_m))
	m["spd"] = maxf(0.0, spd - top / DECEL_S * delta)
	return 0.0

## standing still: speed bleeds off
static func stop(m: Dictionary) -> void:
	m["spd"] = 0.0

## doorways take one at a time: the door crossed going from tile a to tile b ("" if it is not a door)
static func door_between(L: Dictionary, a: Vector2i, b: Vector2i) -> String:
	if String(L["walk"].get(a, "")) == String(L["walk"].get(b, "")):
		return ""
	for dr in L["doors"]:
		if (Vector2i(dr[0]) == a and Vector2i(dr[1]) == b) or (Vector2i(dr[0]) == b and Vector2i(dr[1]) == a):
			return "%s|%s" % [str(mini(a.x, b.x) * 1000 + mini(a.y, b.y)), str(maxi(a.x, b.x) * 1000 + maxi(a.y, b.y))]
	return ""

const DOOR_WAIT_MAX := 1.5        # nobody waits longer than this (two meeting head-on must not lock up)

## the doors being crossed right now: door -> the unit dict crossing it (already past the first tile's middle)
static func doors_busy(L: Dictionary, units: Array) -> Dictionary:
	var busy := {}
	for u in units:
		var path: Array = u["path"]
		if path.is_empty():
			continue
		var tl := Vector2i(u["tile"])
		if Vector2(u["pos"]).distance_to(Vector2(tl)) < 0.001:
			continue
		var key := door_between(L, tl, Vector2i(path[0]))
		if key != "":
			busy[key] = u
	return busy

## should this unit wait at the door in front of it? (counts the wait in m["door_wait"])
static func wait_at_door(L: Dictionary, u: Dictionary, m: Dictionary, busy: Dictionary, delta: float) -> bool:
	var path: Array = u["path"]
	if path.is_empty() or Vector2(u["pos"]).distance_to(Vector2(Vector2i(u["tile"]))) > 0.001:
		m["door_wait"] = 0.0
		return false
	var key := door_between(L, Vector2i(u["tile"]), Vector2i(path[0]))
	if key == "" or not busy.has(key) or is_same(busy[key], u):
		m["door_wait"] = 0.0
		return false
	m["door_wait"] = float(m.get("door_wait", 0.0)) + delta
	return float(m["door_wait"]) < DOOR_WAIT_MAX

## Places within one 2 m floor tile for everyone standing on it (metres from the tile's middle),
## so no two figures overlap: 2 side by side, 3 in a triangle, 4 in a square (0.9 m apart),
## more on a ring. The order is stable, so nobody swaps places.
static func slots(n: int) -> Array:
	match n:
		0, 1:
			return [Vector2.ZERO]
		2:
			return [Vector2(-0.45, 0.1), Vector2(0.45, -0.1)]
		3:
			return [Vector2(0, -0.5), Vector2(-0.45, 0.35), Vector2(0.45, 0.35)]
		4:
			return [Vector2(-0.45, -0.45), Vector2(0.45, -0.45), Vector2(-0.45, 0.45), Vector2(0.45, 0.45)]
	var out: Array = []
	for k in n:
		var a := TAU * float(k) / float(n)
		out.append(Vector2(cos(a), sin(a)) * maxf(0.72, 0.72 / (2.0 * sin(PI / float(n)))))   # neighbours ≥ 0.72 m apart, inside the tile
	return out

## each figure's slot offset (metres, on the floor) from where they stand: keys are any ids,
## spots[id] = their position in tiles. Figures are grouped by the tile they are nearest.
static func slot_offsets(spots: Dictionary) -> Dictionary:
	var groups := {}
	var ids: Array = spots.keys()
	ids.sort()
	for id in ids:
		var p: Vector2 = spots[id]
		var tl := Vector2i(roundi(p.x), roundi(p.y))
		if not groups.has(tl):
			groups[tl] = []
		(groups[tl] as Array).append(id)
	var out := {}
	for tl in groups:
		var g: Array = groups[tl]
		var sl: Array = slots(g.size())
		for k in g.size():
			out[g[k]] = Vector3(Vector2(sl[k]).x, 0.0, Vector2(sl[k]).y)
	return out

## turn on the spot towards dir at the turn rate (fighters squaring up)
static func turn_to(m: Dictionary, dir: Vector2, delta: float) -> void:
	if dir.length() < 0.001:
		return
	var fw: Vector2 = m.get("face", dir)
	if fw.length() < 0.001:
		fw = dir
	var turn := deg_to_rad(TURN_DEG_S) * delta
	m["face"] = fw.rotated(clampf(fw.angle_to(dir.normalized()), -turn, turn)).normalized()

const ARM_M := 1.1                # a pair in hand-to-hand stands this far apart, face to face

## a melee pair squares up: where a fighter at a (tiles) should stand against a foe at b (metres offset
## from a, on the floor), or null when they are too far apart to be squaring up
static func square_up(a: Vector2, b: Vector2, salt: int) -> Variant:
	var am := a * TILE_M
	var bm := b * TILE_M
	if am.distance_to(bm) > 3.4:
		return null
	var axis := (am - bm)
	axis = axis.normalized() if axis.length() > 0.05 else Vector2(1, 0).rotated(float(salt) * 1.3)
	var target := (am + bm) * 0.5 + axis * ARM_M * 0.5
	return Vector3(target.x - am.x, 0.0, target.y - am.y)
