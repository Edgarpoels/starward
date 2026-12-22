extends RefCounted
## Two main engines either side of the tail (owner, 22 Dec): they push the ship along and,
## by firing unevenly, turn it. The right engine pushing harder swings the tail left and so
## the nose left (and the mirror). Torque τ = (F_L − F_R) × r, angular acceleration α = τ ÷ I.
## Spin, once built up, keeps going until the other engine (or the RCS combat thrusters)
## stops it. A flight computer turns the pilot's wish ("turn left", "face there") into an
## engine split, so the ship stays flyable; the Support tier's computer is the most helpful.
##
## State lives in a small Dictionary per ship: {w (rad/s), L, R (0..1), alpha (rad/s²), push}.
## Angles follow the fight: +heading is clockwise on screen (turn right).

const RAMP_S := {"support": 0.08, "core": 0.12, "stretch": 0.18}    # engines alone: 0 → full turn rate (s)
const GAIN := {"support": 24.0, "core": 18.0, "stretch": 12.0}       # how hard the flight computer corrects (1/s)
const BRAKE := 0.75          # share of the engines' turning the computer keeps back for stopping
const OVER := 1.15           # a spin can run this far past the rated turn rate
const DRIFT_K := 0.3         # how much of a steering burn pushes the ship forward
const RCS_DAMP := 1.6        # spin damping per RCS (combat thruster) class (1/s)
const BASE_DAMP := 0.4       # a little damping from the ship's gyros, always (1/s)

static func new_state() -> Dictionary:
	return {"w": 0.0, "L": 0.0, "R": 0.0, "alpha": 0.0, "push": 0.0, "u": 0.0}

static func alpha_max(w_max: float, tier: String) -> float:
	# the turning the two engines give at full split (rad/s²), from the ship's rated turn rate
	return w_max / float(RAMP_S.get(tier, 0.22))

static func damping(rcs: int, tier: String) -> float:
	return BASE_DAMP + RCS_DAMP * rcs * (1.5 if tier == "support" else 1.0)

static func want_rate(err: float, w_max: float, tier: String) -> float:
	# to face a direction err radians away: the fastest turn that can still stop on it
	# (v² = 2 a s with the braking share of the engines), never faster than the rated rate
	var a := alpha_max(w_max, tier) * BRAKE
	return signf(err) * minf(w_max, sqrt(2.0 * a * absf(err)))

static func split(throttle: float, u: float) -> Vector2:
	# engine throttles (L, R) for a forward throttle and a turn demand u (−1 left .. +1 right):
	# the engine on the outside of the turn runs at least |u|, the inside one is cut back
	var hi := maxf(throttle, absf(u))
	var lo := throttle * (1.0 - absf(u))
	return Vector2(hi, lo) if u > 0.0 else Vector2(lo, hi)

static func step(st: Dictionary, want_w: float, throttle: float, w_max: float, rcs: int, tier: String, delta: float) -> void:
	# one tick: the computer picks the split to bring the spin to want_w, the engines' uneven
	# push turns the ship, damping slows the spin; st gets w, L, R, alpha and push (0..1 forward)
	var am := alpha_max(w_max, tier)
	var w := float(st.get("w", 0.0))
	var u := clampf((want_w - w) * float(GAIN.get(tier, 9.0)) / am, -1.0, 1.0)
	var lr := split(clampf(throttle, 0.0, 1.0), u)
	var alpha := (lr.x - lr.y) * am - w * damping(rcs, tier)
	w = clampf(w + alpha * delta, -w_max * OVER, w_max * OVER)
	st["w"] = w
	st["L"] = lr.x
	st["R"] = lr.y
	st["u"] = u
	st["alpha"] = alpha
	# forward push: the throttle, plus a little from a steering burn on top of it (hard turns drift)
	st["push"] = throttle + DRIFT_K * maxf(0.0, (lr.x + lr.y) * 0.5 - throttle)

static func numbers(st: Dictionary, force_kn: float, r_m: float, w_max: float, tier: String) -> Dictionary:
	# the live numbers for the card: each engine's force (kN), torque (kN·m), I (t·m²), α (rad/s²)
	var f_each := force_kn * 0.5
	var fl := f_each * float(st.get("L", 0.0))
	var fr := f_each * float(st.get("R", 0.0))
	var tau := (fl - fr) * r_m
	var inertia := f_each * r_m / maxf(0.001, alpha_max(w_max, tier))     # kN·m ÷ (1/s²) = t·m²
	return {"fl": fl, "fr": fr, "r": r_m, "tau": tau, "I": inertia, "alpha": tau / inertia, "w": float(st.get("w", 0.0))}
