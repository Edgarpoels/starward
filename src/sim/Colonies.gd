extends RefCounted
## Colonies: Sol's settlements on other worlds (owner, 20 Dec, plan §6). Pure rules, no SceneTree,
## so tests can run them. The state lives in StoryState.colonies (saved); this file says what a
## colony needs, how it grows, what it supplies and how far Sol's influence reaches.
##
## A colony is founded with a colony kit (built at the Spaceport workshop) on a world the crew has
## landed on and surveyed. It grows each day by the logistic rule, makes fuel from water (or ore when
## there is no water), and widens Sol's sphere of influence on the star map.

const PE = preload("res://src/sim/PhysicsEconomy.gd")

const SETTLERS := 100.0                 # people in a new colony
const KIND := {
	# open air: people breathe outside; dome: everyone lives under glass, so fewer and slower
	"open": {"name": "Open-air colony", "k": 20000.0, "r": 0.04},
	"dome": {"name": "Domed colony", "k": 2000.0, "r": 0.02},
}
const FUEL_PER_PERSON := 0.002          # t of propellant a day per person when there is water (electrolysis)
const FUEL_USE_PER_PERSON := 0.0005     # t a day the colony burns itself (demand)
const ORE_PER_PERSON := 0.001           # t of ore a day per person on a dry world
const STORE_DAYS := 30.0                # the colony's tanks hold 30 days of surplus
const SOL_INFLUENCE_LY := 4.0           # Sol's own sphere before any colonies

## can a colony be founded on this world? {"ok", "kind", "why": [lines], "water": bool}
static func suitability(b: Dictionary, surveyed_land: bool) -> Dictionary:
	var why := []
	if b.is_empty():
		return {"ok": false, "kind": "", "why": ["No world here."], "water": false}
	var id := String(b.get("id", ""))
	if id == "earth":
		return {"ok": false, "kind": "", "why": ["Earth is home: colonies are for new worlds."], "water": false}
	if String(b.get("type", "")) in ["gas_giant", "ice_giant", "star"] or not bool(b.get("landable", true)):
		return {"ok": false, "kind": "", "why": ["No solid ground to build on."], "water": false}
	var mid := (float(b.get("temp_min_c", 0.0)) + float(b.get("temp_max_c", 0.0))) * 0.5
	if mid > 150.0 or mid < -200.0:
		return {"ok": false, "kind": "", "why": ["Average %d °C: too %s even for domes." % [int(mid), "hot" if mid > 150.0 else "cold"]], "water": false}
	if not surveyed_land:
		why.append("Land and survey this world first: the Colony Office needs ground data.")
	var water := has_water(b)
	var kind := "open" if PE.is_habitable(b) else "dome"
	why.append(("%s: the air, warmth and gravity suit people." if kind == "open" else "%s: people must live under domes here.") % KIND[kind]["name"])
	why.append("Water: %s" % ("yes, so it can make fuel (2H₂O → 2H₂ + O₂)." if water else "none, so it will dig ore instead of making fuel."))
	return {"ok": surveyed_land, "kind": kind, "why": why, "water": water}

## liquid water on the surface (the same rule as Terrain.liquid: garden worlds, and super-Earths at 0–100 °C)
static func liquid_water(b: Dictionary) -> bool:
	var w := String(b.get("world", ""))
	if w == "garden":
		return true
	if w == "super_earth":
		var mid := (float(b.get("temp_min_c", 0)) + float(b.get("temp_max_c", 0))) * 0.5
		return mid >= 0.0 and mid <= 100.0 and float(b.get("pressure_bar", 0.0)) >= 0.01
	return false

static func has_water(b: Dictionary) -> bool:
	return liquid_water(b) or (b.get("minerals", {}) as Dictionary).has("water_ice")

## plants already grow there (Terrain.has_biomes): water plus a garden world, a wet super-Earth or life
static func has_plants(b: Dictionary) -> bool:
	return liquid_water(b) and (String(b.get("world", "")) in ["garden", "super_earth"] or bool(b.get("life", false)))

## a new colony record for StoryState.colonies
static func found(b: Dictionary, kind: String, day: float, star: String) -> Dictionary:
	var k := float(KIND[kind]["k"])
	if has_plants(b):
		k *= 1.5      # plants and soil already: room for more people
	return {"id": String(b.get("id", "")), "name": String(b.get("name", "")), "star": star, "kind": kind,
		"day0": day, "k": k, "r": float(KIND[kind]["r"]), "water": has_water(b),
		"ore": top_mineral(b), "last": day}

static func top_mineral(b: Dictionary) -> String:
	var best := ""
	var most := -1.0
	var mins: Dictionary = b.get("minerals", {})
	for m in mins:
		if m != "water_ice" and float(mins[m]) > most:
			most = float(mins[m])
			best = m
	return best

## logistic growth: P(t) = K ÷ (1 + (K − P₀)/P₀ · e^(−r t))
static func population(c: Dictionary, day: float) -> float:
	var t := maxf(0.0, day - float(c["day0"]))
	var k := float(c["k"])
	return k / (1.0 + (k - SETTLERS) / SETTLERS * exp(-float(c["r"]) * t))

## people added per day right now: ΔP = r · P · (1 − P/K)
static func growth_per_day(c: Dictionary, day: float) -> float:
	var p := population(c, day)
	return float(c["r"]) * p * (1.0 - p / float(c["k"]))

## the doubling time while the colony is small (rule of 70): 70 ÷ (r as a %)
static func doubling_days(c: Dictionary) -> float:
	return 70.0 / (float(c["r"]) * 100.0)

## supply and demand per day: {"made", "used", "net", "what"} in tonnes
static func daily(c: Dictionary, day: float) -> Dictionary:
	var p := population(c, day)
	if bool(c.get("water", false)):
		var made := p * FUEL_PER_PERSON
		var used := p * FUEL_USE_PER_PERSON
		return {"made": made, "used": used, "net": made - used, "what": "FUEL"}
	return {"made": p * ORE_PER_PERSON, "used": 0.0, "net": p * ORE_PER_PERSON, "what": String(c.get("ore", ""))}

## what is waiting to be collected: the net supply since the last visit (Σ over the days), up to the store
static func stock(c: Dictionary, day: float) -> float:
	var d0 := float(c.get("last", c["day0"]))
	var carry := float(c.get("carry", 0.0))
	var days := maxf(0.0, day - d0)
	if days <= 0.0:
		return carry
	# add up day by day (growth changes the rate), at most STORE_DAYS of the current rate
	var total := 0.0
	var step := maxf(1.0, days / 60.0)
	var x := d0
	while x < day:
		var dt := minf(step, day - x)
		total += float(daily(c, x + dt * 0.5)["net"]) * dt
		x += dt
	var cap := float(daily(c, day)["net"]) * STORE_DAYS
	return maxf(0.0, minf(total + carry, cap))

## take up to `room` tonnes; what is left stays in the colony's store
static func collect(c: Dictionary, day: float, room: float) -> float:
	var have := stock(c, day)
	var got := clampf(room, 0.0, have)
	c["last"] = day
	c["carry"] = have - got
	return got

## how far a colony's influence reaches: 2 ly plus 1.5 ly for every ×10 people
static func influence_ly(c: Dictionary, day: float) -> float:
	return 2.0 + 1.5 * log(maxf(population(c, day), 1.0)) / log(10.0)

## Sol's total influence (for race stances): one point per 1,000 colonists plus Sol itself
static func influence_value(colonies: Array, day: float) -> float:
	var v := 10.0
	for c in colonies:
		v += population(c, day) / 1000.0
	return snappedf(v, 0.1)

## travel time for a freighter: t = d ÷ v (v in light years a day)
static func freighter_days(dist_ly: float, ly_per_day: float = 2.0) -> float:
	return dist_ly / ly_per_day

## Sol's own sphere on the star map: the base plus a quarter of what its home-system colonies add
static func sol_radius_ly(colonies: Array, day: float) -> float:
	var r := SOL_INFLUENCE_LY
	for c in colonies:
		if String(c.get("star", "sol")) == "sol":
			r += 0.25 * influence_ly(c, day)
	return r
