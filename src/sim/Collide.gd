extends RefCounted
## Ship-to-ship collisions (owner, 20 Dec; plan §1): a 2-D elastic collision.
## Momentum and kinetic energy are conserved; only the part of the velocity along the line
## between the centres (n) changes:
##   v1' = v1 − ((1 + e) m2 ÷ (m1 + m2)) × ((v1 − v2)·n) n   (e = 1: elastic)
##   v2' = v2 + ((1 + e) m1 ÷ (m1 + m2)) × ((v1 − v2)·n) n
## The damage on BOTH ships comes from the energy of the closing speed along n:
##   E = ½ μ v², with μ = m1 m2 ÷ (m1 + m2)  (the "reduced mass")
## Masses in tonnes and speeds in m/s give E in kJ; ÷ 1000 for MJ.

## n points from ship 1 to ship 2. Returns {v1, v2, vn (closing speed), mu (t), e_mj}; vn <= 0 means
## they are already moving apart, and nothing changes.
## e is the restitution: 1 = perfectly elastic, 0.6-0.8 = hulls that crumple a little and bounce
## apart (the game uses 0.7, so ships bounce away and slide past each other).
static func elastic(m1: float, v1: Vector2, m2: float, v2: Vector2, n: Vector2, e: float = 1.0) -> Dictionary:
	n = n.normalized()
	var vn := (v1 - v2).dot(n)
	var mu := m1 * m2 / maxf(0.001, m1 + m2)
	if vn <= 0.0:
		return {"v1": v1, "v2": v2, "vn": vn, "mu": mu, "e_mj": 0.0}
	var v1n := v1 - ((1.0 + e) * m2 / (m1 + m2)) * vn * n
	var v2n := v2 + ((1.0 + e) * m1 / (m1 + m2)) * vn * n
	return {"v1": v1n, "v2": v2n, "vn": vn, "mu": mu, "e_mj": 0.5 * mu * vn * vn / 1000.0}

## shields soak a crash first, but a crash is not a beam: it wipes out at least 70% of the shield
## either way. Returns {shield_left, soak, hull_mj}.
static func soak(shield: float, e_mj: float) -> Dictionary:
	var take := minf(shield, e_mj)
	var left := maxf(0.0, shield - maxf(e_mj, 0.7 * shield))
	return {"shield_left": left, "soak": take, "hull_mj": e_mj - take}

## how much of a shot lands at point-blank: a target this close crosses your sights faster than you
## can track it, so the hit chance falls below about 80 m (Support and Core tests read this)
static func point_blank_k(r: float) -> float:
	return clampf((r - 20.0) / 60.0, 0.3, 1.0)
