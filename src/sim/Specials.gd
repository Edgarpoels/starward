extends RefCounted
## Race special moves for the space fight (owner, 20 Dec: "All races to have different ships";
## fights like Rain Hollow: every special is telegraphed, locks its aim, commits, then leaves an
## opening). Each special runs  TELL → (LOCK for the last part of the tell) → ACTIVE → RECOVER.
##   TELL     a glow and a drawn aim line or ring: you see it coming
##   LOCK     the aim freezes: from here, moving off the line dodges it
##   ACTIVE   the committed move: salvo away, pods out, the blink, the drones
##   RECOVER  the punish window: the ship is busy and takes ×RECOVER_TAKES damage
## The maths shown in the scene: the threat arrives in t = d ÷ v; to get clear you must move
## s = half your width plus the threat's; with push a, from rest that takes t = √(2s ÷ a).

const RECOVER_TAKES := 1.5
const HITSTOP_S := 0.06          # each resolved hit freezes the fight this long (with a shake and a number)

## tell, lock (last part of the tell), active and recover times in seconds; cd = rest between uses;
## the range band it is used in; style = the doctrine the ship flies between uses
const SPEC := {
	"salvo":    {"name": "missile salvo", "tell": 1.6, "lock": 0.8, "active": 0.6, "recover": 3.0, "cd": 7.0, "min_r": 250.0, "max_r": 650.0, "style": "kite",
		"n": 4, "speed": 170.0, "mj": 9.0, "spread_deg": 5.0},
	"pods":     {"name": "boarding pods", "tell": 2.0, "lock": 1.0, "active": 0.5, "recover": 4.0, "cd": 11.0, "min_r": 200.0, "max_r": 700.0, "style": "turret",
		"n": 2, "speed": 90.0, "turn_dps": 40.0, "life": 9.0},
	"spores":   {"name": "spore mines", "tell": 1.5, "lock": 0.8, "active": 1.0, "recover": 3.0, "cd": 9.0, "min_r": 150.0, "max_r": 600.0, "style": "fade",
		"n": 3, "mj": 12.0, "trigger_m": 45.0, "life": 20.0, "slow": 0.6, "heal_k": 0.03, "heal_s": 4.0},
	"blink":    {"name": "blink jump", "tell": 0.9, "lock": 0.9, "active": 0.4, "recover": 1.6, "cd": 6.0, "min_r": 120.0, "max_r": 600.0, "style": "duel",
		"jump_m": 160.0},
	"lanterns": {"name": "decoy lanterns", "tell": 1.0, "lock": 0.5, "active": 0.5, "recover": 3.0, "cd": 10.0, "min_r": 150.0, "max_r": 800.0, "style": "shy",
		"n": 3, "life": 12.0},
	"embers":   {"name": "ember drones", "tell": 1.5, "lock": 0.8, "active": 0.6, "recover": 3.5, "cd": 9.0, "min_r": 200.0, "max_r": 700.0, "style": "turret",
		"n": 3, "speed": 160.0, "turn_dps": 120.0, "mj": 6.0, "life": 8.0},
}

## the race special each race's special-role ship carries (contacts.json "special")
const SHIP_SPECIAL := {"terran_lancer": "salvo", "krellid_brood": "pods", "sylvari_grove": "spores",
	"aethel_blink": "blink", "oort_lantern": "lanterns", "pyre_mother": "embers", "pyre_cinder": "cinder", "vaurak_breacher": "ram"}

static func has(kind: String) -> bool:
	return SPEC.has(kind)

## which phase a move is in, `t_in` seconds after the tell began
static func phase(kind: String, t_in: float) -> String:
	var s: Dictionary = SPEC[kind]
	if t_in < 0.0:
		return ""
	if t_in < float(s["tell"]):
		return "tell"
	if t_in < float(s["tell"]) + float(s["active"]):
		return "active"
	if t_in < float(s["tell"]) + float(s["active"]) + float(s["recover"]):
		return "recover"
	return ""

## the aim is locked from this moment of the tell on
static func locked(kind: String, t_in: float) -> bool:
	var s: Dictionary = SPEC[kind]
	return t_in >= float(s["tell"]) - float(s["lock"])

## arrival time of a threat: t = d ÷ v
static func eta(d_m: float, v_ms: float) -> float:
	return INF if v_ms <= 0.0 else d_m / v_ms

## time to slide s metres sideways from rest with push a: s = ½at², so t = √(2s ÷ a)
static func clear_time(s_m: float, a_ms2: float) -> float:
	return sqrt(2.0 * s_m / maxf(0.01, a_ms2))

## you dodge if you can get clear before it arrives
static func can_dodge(d_m: float, v_ms: float, s_m: float, a_ms2: float) -> bool:
	return clear_time(s_m, a_ms2) < eta(d_m, v_ms)

## a salvo's fan: the width it covers at distance d is about 2 d tan(spread × (n − 1) ÷ 2)
static func salvo_width(kind: String, d_m: float) -> float:
	var s: Dictionary = SPEC[kind]
	return 2.0 * d_m * tan(deg_to_rad(float(s["spread_deg"]) * (int(s["n"]) - 1) * 0.5))

## the HUD line for a move in its tell, at the player's tier
static func dodge_line(kind: String, d_m: float, v_ms: float, s_m: float, a_ms2: float) -> String:
	var t_hit := eta(d_m, v_ms)
	var t_clear := clear_time(s_m, a_ms2)
	return "%s: arrives in %d ÷ %d = %.1f s; slide %d m clear: √(2×%d ÷ %d) = %.1f s → %s" % [
		String(SPEC[kind]["name"]).to_upper(), int(d_m), int(v_ms), t_hit, int(s_m), int(s_m), int(a_ms2), t_clear,
		"MOVE NOW" if t_clear < t_hit else "too late: brace"]
