extends RefCounted
## The squad fight rules shared by boarding (CloseCombat) and ruins (RuinExplore):
## cover, flanking, the doorway chokepoint, race traits, and damage per second
## (docs/boarding-ruins-plan.md §3). L = a deck or ruin layout; crew = everyone in the fight.

const Gear = preload("res://src/sim/Gear.gd")
const COVER := 0.5          # gunfire at someone in cover does half damage
const FLANK := 1.25         # a blow or shot from the side or behind: +25%, and cover does not help
const CLASH := 1.8          # close-quarters fights resolve in seconds: damage per second × 1.8
const DEAL := {"attack": 1.3, "guard": 0.6, "grapple": 0.0}
const TAKE := {"attack": 1.15, "guard": 0.5, "grapple": 0.4}

static func door_tile(L: Dictionary, tile: Vector2i) -> bool:
	for dr in L["doors"]:
		if dr[0] == tile or dr[1] == tile:
			return true
	return false

## cover tiles: the room's console (they crouch behind it) and the tiles at its doors (the frame)
static func in_cover(L: Dictionary, tile: Vector2i) -> bool:
	var rn: String = L["walk"].get(tile, "")
	if rn == "" or rn == "HALL":
		return false
	if L["console"].get(rn, Vector2i(-99, -99)) == tile:
		return true
	return door_tile(L, tile) or beside_low(L, tile)

## a waist-high wall (L["low"]) right next to this tile
static func beside_low(L: Dictionary, tile: Vector2i) -> bool:
	var low: Dictionary = L.get("low", {})
	if not low.is_empty():
		for dv in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if low.has(tile + dv):
				return true
	return false

## ... and between them and whoever is at from
static func low_between(L: Dictionary, tile: Vector2i, from: Vector2) -> bool:
	var to := from - Vector2(tile)
	if to.length() < 1.6:
		return false
	for dv in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if (L["low"] as Dictionary).has(tile + dv) and to.normalized().dot(Vector2(dv)) > 0.6:
			return true
	return false

## from the side or behind: the attacker is outside the 110° cone the target faces
static func flanked(m: Dictionary, f: Dictionary) -> bool:
	var fw: Vector2 = Vector2(f.get("face", Vector2.RIGHT))
	var d := Vector2(m["pos"]) - Vector2(f["pos"])
	if fw.length() < 0.01 or d.length() < 0.01:
		return false
	return fw.normalized().dot(d.normalized()) < cos(deg_to_rad(55.0))

## damage multiplier for one attacker on one target: cover, flanking, the doorway chokepoint and race
static func hit_mods(L: Dictionary, crew: Array, m: Dictionary, f: Dictionary, use_gun: bool) -> Dictionary:
	var mult := 1.0
	var fl := flanked(m, f)
	var cov := use_gun and in_cover(L, Vector2i(f["tile"])) and float(f.get("move", 0.0)) <= 0.0
	if cov and beside_low(L, Vector2i(f["tile"])) and not door_tile(L, Vector2i(f["tile"])) and L["console"].get(String(L["walk"].get(Vector2i(f["tile"]), "")), Vector2i(-99, -99)) != Vector2i(f["tile"]):
		cov = low_between(L, Vector2i(f["tile"]), Vector2(m["pos"]))      # a low wall covers from the far side only
	if fl:
		mult *= FLANK
	elif cov:
		mult *= COVER
	# a doorway is a chokepoint: only the nearest attacker can reach a defender standing in it
	if not use_gun and door_tile(L, Vector2i(f["tile"])) and (String(f.get("stance", "")) == "guard" or bool(f.get("hold", false))):
		var fi := crew.find(f)
		var mi := crew.find(m)
		var best := mi
		var bd := Vector2(m["pos"]).distance_to(Vector2(f["pos"]))
		for j in crew.size():
			var o: Dictionary = crew[j]
			if j != mi and int(o["team"]) == int(m["team"]) and float(o["hp"]) > 0.0 and int(o.get("foe_i", -1)) == fi and String(o.get("act", "")) in ["fight", "close_in"]:
				var dj := Vector2(o["pos"]).distance_to(Vector2(f["pos"]))
				if dj < bd - 0.01:
					bd = dj
					best = j
		if best != mi:
			mult = 0.0
	# race: a Krellid flurry is many light blows (armour counts double: ÷ (1 + 2 × armour));
	# humans are drilled with guns (+10%)
	var race := String(m["race"])
	if race == "krellid" and not use_gun:
		var arm := float(f["st"]["armour"])
		mult *= (1.0 + arm) / (1.0 + 2.0 * arm) * 1.15
	elif race in ["human", "terran", "sol"] and use_gun:
		mult *= 1.1
	return {"mult": mult, "flank": fl, "cover": cov and not fl}

## damage per second one fighter does to another (the [?] clash card shows this working)
static func dps(m: Dictionary, f: Dictionary, use_gun: bool, vacuum: bool, mods: Dictionary) -> float:
	return Gear.dps(m["st"], f["st"], use_gun, vacuum) * float(DEAL.get(String(m.get("stance", "attack")), 1.0)) * float(TAKE.get(String(f.get("stance", "attack")), 1.0)) * float(mods.get("mult", 1.0)) * CLASH

# --- step 10: the motion tracker and welded doors --------------------------------------------------
const TRACKER_M := 30.0     # the tracker's range (metres)
const WELD_STRENGTH := 60.0 # a welded door's strength (cutting units)
const CUT_RATE := {"guardian": 4.0, "scavenger": 6.0, "boarder": 3.0}   # units per second

## seconds until a contact d metres away, closing at v m/s, reaches you (time = distance ÷ speed); -1 if not closing
static func time_to_contact(d: float, v: float) -> float:
	if v <= 0.05:
		return -1.0
	return d / v

## a tracker ping gets faster as the contact closes: one ping every 0.2 s at 0 m, every 1.2 s at full range
static func ping_period(d: float) -> float:
	return 0.2 + clampf(d / TRACKER_M, 0.0, 1.0)

## seconds to cut through a welded door (time = strength ÷ cutting rate)
static func cut_time(strength: float, rate: float) -> float:
	return strength / maxf(0.01, rate)

# --- step 11: sentries and grenades -------------------------------------------------------------------
const SENTRY_ROUNDS := 60
const SENTRY_RATE := 4.0        # rounds a second
const SENTRY_DMG := 3.0         # per round
const SENTRY_RANGE := 6.0       # tiles
const THROW_V := 12.0           # m/s: how hard the party throws a grenade
const BLAST_R := 1.6            # tiles
const BLAST_DMG := 40.0

## seconds of cover a sentry gives (rounds ÷ fire rate)
static func sentry_seconds(rounds: float, rate: float) -> float:
	return rounds / maxf(0.01, rate)

## range of a throw on flat ground: R = v² sin 2θ ÷ g
static func throw_range(v: float, theta_deg: float, g: float) -> float:
	return v * v * sin(deg_to_rad(2.0 * theta_deg)) / maxf(0.01, g)

## the (low) angle that lands a throw at range R: sin 2θ = R g ÷ v²; -1 if it is out of reach
static func throw_angle(R: float, v: float, g: float) -> float:
	var s2 := R * g / (v * v)
	if s2 > 1.0:
		return -1.0
	return rad_to_deg(asin(s2)) * 0.5

## the furthest throw (at 45°): v² ÷ g
static func max_range(v: float, g: float) -> float:
	return v * v / maxf(0.01, g)

## blast damage falls off with distance from the centre (none beyond the radius)
static func blast(dist_tiles: float) -> float:
	if dist_tiles >= BLAST_R:
		return 0.0
	return BLAST_DMG * (1.0 - dist_tiles / BLAST_R)

# --- step 12: high ground and veterancy ---------------------------------------------------------------
const HIGH_DMG := 1.15          # shooting down from a dais
const RANKS := [["Recruit", 0], ["Trained", 2], ["Veteran", 5], ["Elite", 9]]   # missions survived

## a shooter higher up reaches further: +1 square per metre of height above the target
static func high_range(range_tiles: float, h_from: float, h_to: float) -> float:
	return range_tiles + maxf(0.0, h_from - h_to)

static func rank_of(missions: int) -> int:
	var r := 0
	for k in RANKS.size():
		if missions >= int(RANKS[k][1]):
			r = k
	return r

static func rank_name(missions: int) -> String:
	return String(RANKS[rank_of(missions)][0])

## missions still needed for the next rank (0 at the top)
static func to_next_rank(missions: int) -> int:
	var r := rank_of(missions)
	if r >= RANKS.size() - 1:
		return 0
	return int(RANKS[r + 1][1]) - missions

## each rank: +5% damage and +5 health
static func rank_bonus(missions: int) -> Dictionary:
	var r := rank_of(missions)
	return {"dmg": 1.0 + 0.05 * r, "hp": 5.0 * r}

# --- readable melee (owner, 20 Dec): one blow at a time instead of a steady drain --------------------
## Each fighter swings every SWING_S: a WINDUP_S telegraph, then the blow lands (a hit, or a miss the foe
## dodges or blocks), then a pause. Pairs are staggered so they don't all swing on the same frame. The
## damage per hit is the steady rate × SWING_S ÷ HIT_P, so the average damage per second is unchanged.
const SWING_S := 1.6
const WINDUP_S := 0.3
const HIT_P := 0.75

## step one fighter's swing against foe index fi; rate = damage per second; roll = a 0..1 random number.
## Returns {} most frames, {"ev": "windup"} as the telegraph starts, or {"ev": "hit", "dmg": n} / {"ev": "miss"}.
static func melee_step(m: Dictionary, delta: float, rate: float, fi: int, salt: int, roll: float) -> Dictionary:
	if int(m.get("swing_foe", -1)) != fi or not m.has("swing"):
		m["swing_foe"] = fi
		m["swing"] = 0.5 + float(absi(salt) % 5) * 0.25          # first contact: staggered start
		m["windup"] = false
	m["swing"] = float(m["swing"]) - delta
	if not bool(m["windup"]) and float(m["swing"]) <= WINDUP_S:
		m["windup"] = true
		return {"ev": "windup"}
	if float(m["swing"]) <= 0.0:
		m["swing"] = SWING_S
		m["windup"] = false
		if roll < HIT_P:
			return {"ev": "hit", "dmg": rate * SWING_S / HIT_P}
		return {"ev": "miss"}
	return {}

## out of melee: the next contact starts fresh
static func melee_reset(m: Dictionary) -> void:
	m.erase("swing")
	m["swing_foe"] = -1
	m["windup"] = false

## events for the view (newest last, at most 6 kept so a scene without a view never piles them up)
static func push_ev(m: Dictionary, ev: Dictionary) -> void:
	if not m.has("evts"):
		m["evts"] = []
	var a: Array = m["evts"]
	a.append(ev)
	while a.size() > 6:
		a.pop_front()
