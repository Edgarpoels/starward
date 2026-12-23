extends RefCounted
## Pluto's warp station: the rules, the ring maths and what is kept between visits.
## The Lattice Brood is an ancient warden. When the Federation fell, it woke in Sol's great gate and grew the rift
## crystal through the warp ring to choke it shut, so that Sol could not go back to the stars in strength. Ships
## still creep out on short, slow jumps of their own; the great gate is what it closed. Beating it is optional
## (the owner, 22 December): it reopens the gate, and jumps from Sol cost half the fuel. Nothing gets worse.
## (docs/pluto-boss-design.md; the owner's story, 22 December.)
##
## The ring maths (v = f × λ): the warp ring is RING_L metres round, and a wave runs through the crystal
## at V m/s. A coil rings only when a whole number n of waves fits round the ring: λ = RING_L ÷ n, f = V ÷ λ.

const WORLD := "pluto"
const SITE := "warp_station"
const RING_L := 12.0                  # m round the warp ring
const V := 5700.0                     # m/s, about the speed of sound in quartz
const COILS := [2, 3, 4]              # whole waves round the ring for each coil: f = 950, 1425, 1900 Hz
const HP_MAX := 1500.0
const PHASE3_AT := 0.35               # the boss tears free of the core below this share of its health
const CORE_COUNTDOWN_S := 90.0        # phase 3: the failing core vents after this
const TOL := 0.02                     # a setting within 2 % makes the wave stand still
const CRYSTAL_T := 6.0                # rift crystal carried out when the warden falls
const CRYSTAL_PURITY := 0.95
const FLAG_OPEN := "pluto_gate_open"
## the warden's blows by tier: the same warnings and the same maths, softer on Support
const TIER_DMG := {"support": 0.6, "core": 0.8, "stretch": 1.0}
const STATE := "pluto_core"           # story.flags[STATE] = {hp, coils: [bool ×3], tries}

static func is_station(world_id: String) -> bool:
	return world_id == WORLD

static func wavelength(n: int) -> float:
	return RING_L / float(n)

static func freq(n: int) -> float:
	return V / wavelength(n)

## does a setting make coil k's wave stand still? Support: the number of waves; Core: f in Hz;
## Stretch: f in kHz (they found λ and changed the units themselves)
static func tuned(tier: String, k: int, value: float) -> bool:
	var n: int = COILS[k]
	match tier:
		"support":
			return int(round(value)) == n
		"stretch":
			return absf(value * 1000.0 - freq(n)) <= freq(n) * TOL
		_:
			return absf(value - freq(n)) <= freq(n) * TOL

## how many waves a setting would fit round the ring (the drawing shows this, wobbling when it is not whole)
static func waves_for(tier: String, value: float) -> float:
	match tier:
		"support":
			return value
		"stretch":
			return RING_L / (V / maxf(1.0, value * 1000.0))
		_:
			return RING_L / (V / maxf(1.0, value))

## the [?] card for coil k
static func working(tier: String, k: int) -> String:
	var n: int = COILS[k]
	var lam := wavelength(n)
	match tier:
		"support":
			return "Count the peaks on the pylon's picture: %d waves fit round the ring." % n
		"stretch":
			return "λ = ring ÷ waves = %.0f m ÷ %d = %.0f m.  f = v ÷ λ = 5.7 km/s = 5,700 m/s ÷ %.0f m = %.0f Hz = %.3f kHz." % [RING_L, n, lam, lam, freq(n), freq(n) / 1000.0]
		_:
			return "f = v ÷ λ = %.0f m/s ÷ %.0f m = %.0f Hz." % [V, lam, freq(n)]

static func blow(tier: String, dmg: float) -> float:
	return dmg * float(TIER_DMG.get(tier, 0.8))

## save now, keeping the trip's place (the save at the ruin's door), so closing the game after the fight
## keeps the warden's wounds, or its fall
static func save_keeping_place() -> void:
	var gs: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameState")
	if gs == null:
		return
	var at := {}
	if gs.has_save(1):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(gs.save_path(1)))
		if d is Dictionary:
			at = (d as Dictionary).get("at", {})
	gs.save_game(1, at)

# --- kept between visits (in the story's flags, saved with the game) ---------------------------------

static func load_state(story) -> Dictionary:
	var d: Dictionary = {"hp": HP_MAX, "coils": [false, false, false], "tries": 0}
	if story != null and story.flags.get(STATE) is Dictionary:
		var s: Dictionary = story.flags[STATE]
		d["hp"] = float(s.get("hp", HP_MAX))
		var c: Array = s.get("coils", [false, false, false])
		d["coils"] = [bool(c[0]), bool(c[1]), bool(c[2])] if c.size() == 3 else [false, false, false]
		d["tries"] = int(s.get("tries", 0))
	return d

static func save_state(story, d: Dictionary) -> void:
	if story != null:
		story.flags[STATE] = {"hp": float(d["hp"]), "coils": d["coils"], "tries": int(d.get("tries", 0))}

static func beaten(story) -> bool:
	return story != null and bool(story.flags.get(FLAG_OPEN, false))

## 1: the shell holds (tune the coils); 2: cracked (strike its back); 3: unbound (it moves; the core fails)
static func phase(d: Dictionary) -> int:
	var all_tuned: bool = d["coils"][0] and d["coils"][1] and d["coils"][2]
	if not all_tuned:
		return 1
	return 3 if float(d["hp"]) <= HP_MAX * PHASE3_AT else 2

## damage that gets through: almost none through the shell; from behind ×2 once it is cracked, the front ×0.25
static func damage_through(d: Dictionary, dmg: float, from_behind: bool) -> float:
	match phase(d):
		1:
			return dmg * 0.04
		_:
			return dmg * (2.0 if from_behind else 0.25)

## the warden falls: Sol's road to the stars is open again
static func reward(story, ship) -> Dictionary:
	var out := {"crystal_t": 0.0}
	if story == null:
		return out
	story.flags[FLAG_OPEN] = true
	story.flags.erase(STATE)
	if ship != null:
		out["crystal_t"] = ship.add_cargo("rift_crystal", CRYSTAL_T, CRYSTAL_PURITY)
		ship.credits += 3000.0
	return out

## jumps that start from Sol cost half the fuel once the gate is open (StarChart.jump_cost reads this)
static func jump_fuel_factor(from_star: String, story) -> float:
	return 0.5 if from_star == "sol" and beaten(story) else 1.0

const ARCHIVE := "SOL GATE — LAST LOG.  The coils were singing when the lattice woke. It did not attack the crew first; it went for " + \
	"the ring. Crystal grew along every coil in the same order, as if it had been told how. By the end the great gate could not " + \
	"open. Our ships can still crawl out on their own drives, a few light years at a time, but the road that made us a people " + \
	"of the stars is shut. Whatever set this warden here wanted us small and close to home. Who were they, and what were they " + \
	"keeping us from?"

const BRIEF := ["POSTED WARNING: a dead Federation warp station. Meant for crews with class 2 parts and a few Sol trips behind them.",
	"The great gate's core is two lifts down. Something grew through it and holds it shut. You can leave Sol without it, on your own short jumps; open it, and every jump from Sol costs half the fuel."]
