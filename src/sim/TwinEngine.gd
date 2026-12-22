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

const RAMP_S := {"support": 0.03, "core": 0.03, "stretch": 0.08}    # engines alone: 0 → full turn rate (s)
const GAIN := {"support": 25.0, "core": 25.0, "stretch": 16.0}       # how hard the flight computer corrects (1/s)
const BRAKE := 1.0          # share of the engines' turning the computer keeps back for stopping
const OVER := 1.15           # a spin can run this far past the rated turn rate
const DRIFT_K := 0.08        # how much of a steering burn pushes the ship forward
const RCS_DAMP := 1.6        # spin damping per RCS (combat thruster) class (1/s)
const BASE_DAMP := 0.4       # a little damping from the ship's gyros, always (1/s)

static func new_state() -> Dictionary:
	return {"w": 0.0, "L": 0.0, "R": 0.0, "alpha": 0.0, "push": 0.0, "u": 0.0, "am": 1.0, "SL": 0.0, "SR": 0.0}

static func alpha_max(w_max: float, tier: String) -> float:
	# the turning the two engines give at full split (rad/s²), from the ship's rated turn rate
	return w_max / float(RAMP_S.get(tier, 0.22))

static func damping(rcs: int, tier: String) -> float:
	return BASE_DAMP + RCS_DAMP * rcs * (1.5 if tier == "support" else 1.0)

static func want_rate(err: float, w_max: float, tier: String, delta := 1.0 / 30.0) -> float:
	# to face a direction err radians away: the fastest turn that can still stop on it
	# (v² = 2 a s with the braking share of the engines), never faster than the rated rate,
	# and never so fast that one tick (delta) carries the nose past it
	var a := alpha_max(w_max, tier) * BRAKE
	return signf(err) * minf(minf(w_max, sqrt(2.0 * a * absf(err))), absf(err) / maxf(delta, 0.001))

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
	st["am"] = am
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

# --- side thrusters: the round pods at mid-height that pop out of each side ------------------
# They sit on the centre line, so they push the ship sideways (a = F ÷ m) rather than spin it.
# They are the RCS: they ease off a sideways slide, and puff as the ship turns and stops a spin.
# The pod on the far side from the move fires: the right pod, blowing outwards to the right,
# pushes the ship left.

const SIDE_SHARE := 0.12     # each side pod's force as a share of the main engines' (so a = 0.12 × the main a)
const SIDE_K := {"support": 0.08, "core": 0.03, "stretch": 0.02}   # share of a sideways slide they take off each second

static func side_acc(main_acc: float) -> float:
	return main_acc * SIDE_SHARE

static func side_pods(st: Dictionary, v_lat: float, main_acc: float, tier: String, delta: float) -> float:
	# v_lat: speed across the nose (m/s, + = sliding to the ship's right). Returns the change in
	# it this tick. Sets SL, SR (0..1): each side pod's puff, from the slide it is easing and
	# from the turn (the pod on the far side from where the nose is heading)
	var am := maxf(0.001, side_acc(main_acc))
	var a := minf(float(SIDE_K.get(tier, 0.25)) * absf(v_lat), am)
	var dv := -signf(v_lat) * minf(a * delta, absf(v_lat))
	var slide := a / am
	var sl := slide if v_lat < 0.0 else 0.0           # sliding left: the left pod blows left, pushes right
	var sr := slide if v_lat > 0.0 else 0.0
	var turn := clampf(absf(float(st.get("alpha", 0.0))) / maxf(0.001, float(st.get("am", 1.0))), 0.0, 1.0) * 0.7
	if float(st.get("alpha", 0.0)) > 0.0:
		sl = maxf(sl, turn)                           # nose swinging right: the left pod puffs
	elif float(st.get("alpha", 0.0)) < 0.0:
		sr = maxf(sr, turn)
	st["SL"] = sl
	st["SR"] = sr
	return dv

static func kick(st: Dictionary, push_right: float) -> void:
	# a sideways push from elsewhere (station keeping, a dodge): + = to the ship's right, 0..1;
	# pushing right is the left pod blowing out to the left
	if push_right > 0.0:
		st["SL"] = maxf(float(st.get("SL", 0.0)), clampf(push_right, 0.0, 1.0))
	elif push_right < 0.0:
		st["SR"] = maxf(float(st.get("SR", 0.0)), clampf(-push_right, 0.0, 1.0))
