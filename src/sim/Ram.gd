extends RefCounted
## The Vaurak breacher's ram charge (owner, 20 Dec): "One of the enemy ships might have what
## constitutes a ramming tool and its strategy is to defeat you by ramming so it can board you.
## It might have to charge the ramming technique to make it feasible to avoid."
##
## Spool (telegraphed, >= 2 s) → dash in a straight line (it cannot turn) → hit (clamps on and boards)
## or miss (overshoots, and needs RECOVER_S to turn and spool again: your window on its flank).
## The maths in the scene: time to impact t = distance ÷ closing speed; to clear the prow you must move
## sideways s = half the two ships' widths; with push a that takes a = 2s ÷ t² (from s = ½ a t²).

const SPOOL_S := 2.5            # the telegraph: engine glow builds, the path is drawn, an alarm sounds
const DASH_SPEED := 260.0       # m/s along the locked line
const DASH_MAX_S := 4.0         # the dash ends after this, hit or miss
const RECOVER_S := 5.0          # after a miss: turning round and cooling the engine
const CANCEL_MJ := 25.0         # this much damage during the spool knocks the charge out
const PROW_TAKES := 0.4         # the reinforced prow takes 40% of the crash energy…
const TARGET_TAKES := 1.5       # …and drives 150% into the target
const CLAMP_CAP := 0.6          # but the clamp's shock absorbers stop the prow at the inner hull: at most
								# 60% of the target's hull energy (they want your ship, not a wreck)

## how far sideways you must be from the locked path to be missed: half the two ships' widths
static func clear_distance(my_width_m: float, ram_width_m: float) -> float:
	return 0.5 * (my_width_m + ram_width_m)

## time to impact: distance ÷ closing speed (inf when not closing)
static func time_to_impact(dist_m: float, closing_ms: float) -> float:
	return INF if closing_ms <= 0.0 else dist_m / closing_ms

## the push needed to move s metres sideways in t seconds from rest: a = 2s ÷ t²
static func accel_needed(s_m: float, t_s: float) -> float:
	return 2.0 * s_m / maxf(0.01, t_s * t_s)

## how far a point is from the ram's locked path (a ray from origin along dir); behind the ram = no threat
static func miss_distance(origin: Vector2, dir: Vector2, target: Vector2) -> float:
	var d := dir.normalized()
	var rel := target - origin
	if rel.dot(d) < 0.0:
		return INF
	return absf(rel.cross(d))

## will a target at this offset from the path be struck?
static func will_hit(origin: Vector2, dir: Vector2, target: Vector2, clear_m: float) -> bool:
	return miss_distance(origin, dir, target) < clear_m

## crash energy split by the ram prow; the target's share is capped by the clamp (hull_mj = the target's full hull)
static func split(e_mj: float, hull_mj: float = INF) -> Dictionary:
	return {"target_mj": minf(e_mj * TARGET_TAKES, CLAMP_CAP * hull_mj), "raw_mj": e_mj * TARGET_TAKES, "ram_mj": e_mj * PROW_TAKES}
