extends RefCounted
## Fog of war for a ruin map (docs/boarding-ruins-plan.md §5).
## Every tile is UNKNOWN until someone has seen it; then it is SEEN for good (the map keeps it),
## and VISIBLE while someone can see it now. Sight runs in straight lines and stops at walls:
## a line may pass from one space to another only through a door.

enum { UNKNOWN, SEEN, VISIBLE }
const SIGHT := 6                     # tiles anyone can see in a lit ruin

var seen := {}                       # tile -> true (kept, saved with the game)
var now := {}                        # tile -> true (this moment)

func state(tl: Vector2i) -> int:
	if now.has(tl):
		return VISIBLE
	if seen.has(tl):
		return SEEN
	return UNKNOWN

## look from every viewer's tile; returns how many tiles were seen for the first time
func reveal(L: Dictionary, eyes: Array, sight: int = SIGHT) -> int:
	now.clear()
	var fresh := 0
	for e in eyes:
		var o: Vector2i = e
		for dy in range(-sight, sight + 1):
			for dx in range(-sight, sight + 1):
				var t := o + Vector2i(dx, dy)
				if dx * dx + dy * dy > sight * sight or not L["walk"].has(t):
					continue
				if _line_clear(L, o, t):
					now[t] = true
					if not seen.has(t):
						seen[t] = true
						fresh += 1
				# the wall just past a seen floor tile is part of what you see (the map draws walls round seen floor)
	return fresh

## a line of sight: each step must be to a walkable tile in the same space, or through a door
func _line_clear(L: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	var prev := a
	for k in range(1, n + 1):
		var f := float(k) / float(n)
		var p := Vector2i(roundi(lerpf(a.x, b.x, f)), roundi(lerpf(a.y, b.y, f)))
		if p == prev:
			continue
		if not L["walk"].has(p):
			if (L.get("low", {}) as Dictionary).has(p):
				continue                          # a waist-high wall: they see over it
			return false
		if not _step_ok(L, prev, p):
			return false
		prev = p
	return true

func _step_ok(L: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	if String(L["walk"][a]) == String(L["walk"][b]):
		# diagonal steps inside one space are fine; across spaces only straight through a door
		return true
	for dr in L["doors"]:
		if (dr[0] == a and dr[1] == b) or (dr[0] == b and dr[1] == a):
			return true
	return false

func explored_share(L: Dictionary) -> float:
	return float(seen.size()) / maxf(1.0, float(L["walk"].size()))

func to_dict() -> Dictionary:
	var out: Array = []
	for t in seen:
		out.append([t.x, t.y])
	return {"seen": out}

func from_dict(d: Dictionary) -> void:
	seen.clear()
	for p in d.get("seen", []):
		seen[Vector2i(int(p[0]), int(p[1]))] = true
