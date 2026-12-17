extends RefCounted
## Crew gear for boarding fights: what each person carries, what it does, what it costs.
## Data: src/data/gear.json. Plan: docs/boarding-combat-plan.md (sections 3-6).

const MASS := {"terran": 75.0, "human": 75.0, "sol": 75.0, "krellid": 110.0, "sylvari": 70.0, "vaurak": 140.0,
	"aethel": 45.0, "oort": 50.0, "pyre": 160.0}
const STRENGTH := {"terran": 1.0, "human": 1.0, "sol": 1.0, "krellid": 1.1, "sylvari": 0.8, "vaurak": 1.5,
	"aethel": 0.7, "oort": 0.8, "pyre": 1.4}

static var _d := {}

static func data() -> Dictionary:
	if _d.is_empty():
		var f := FileAccess.open("res://src/data/gear.json", FileAccess.READ)
		_d = JSON.parse_string(f.get_as_text())
	return _d

static func item(id: String) -> Dictionary:
	return data()["items"].get(id, {})

static func default_gear() -> Dictionary:
	return {"suit": "", "armour": "", "gun": "", "hand": "stun_baton", "helmet": false}

static func ensure(c: Dictionary) -> void:
	if not c.has("gear") or not (c["gear"] is Dictionary):
		c["gear"] = default_gear()
	for k in default_gear():
		if not c["gear"].has(k):
			c["gear"][k] = default_gear()[k]

static func price_k() -> float:
	var ml := Engine.get_main_loop()
	var gs: Node = (ml as SceneTree).root.get_node_or_null("GameState") if ml is SceneTree else null
	if gs and gs.get("story"):
		return float(gs.story.d("gear_price"))
	return 1.0

static func price(id: String) -> float:
	var d := data()
	for group in ["items", "kit", "ship"]:
		if d[group].has(id):
			return roundf(float(d[group][id]["price"]) * price_k())
	return 0.0

## everything the fight rules need about one person
static func stats(g: Dictionary, race: String) -> Dictionary:
	var hand := item(String(g.get("hand", "stun_baton")))
	var gun := item(String(g.get("gun", "")))
	var suit := item(String(g.get("suit", "")))
	var arm := item(String(g.get("armour", "")))
	var st := {
		"mass": float(MASS.get(race, 75.0)),
		"strength": float(STRENGTH.get(race, 1.0)),
		"armour": float(arm.get("armour", 0.0)),
		"melee": float(hand.get("dmg", 5.0)),
		"stun": float(hand.get("stun", 0.0)),
		"shield": float(hand.get("shield", 0.0)),
		"gun": String(g.get("gun", "")),
		"gun_dmg": float(gun.get("dmg", 0.0)),
		"range": int(gun.get("range", 1)),
		"hull": float(gun.get("hull", 0.0)),
		"arc": bool(gun.get("arc", false)),
		"glue": float(gun.get("glue", 0.0)),
		"foam": bool(gun.get("foam", false)),
		"recoil": float(gun.get("recoil", 0.0)),
		"air": float(suit.get("air", 0.0)),
		"mag": bool(suit.get("mag", false)),
		"helmet": bool(g.get("helmet", false)),
		"slow": float(hand.get("slow", 1.0)) * float(arm.get("slow", 1.0)),
		"cuts": bool(hand.get("cuts", false)),
	}
	return st

## damage per second one fighter deals another: weapon × strength ÷ (1 + armour)
static func dps(a: Dictionary, b: Dictionary, use_gun: bool, vacuum: bool) -> float:
	var base: float = a["gun_dmg"] if use_gun else a["melee"] * a["strength"]
	if use_gun and a["arc"] and vacuum:
		base = 0.0                                     # no air to carry the arc
	return base / (1.0 + float(b["armour"]))

## one fighter's worth in a boarding fight: their best blow (gun, or hand weapon ×
## strength) times how hard they are to put down (1 + armour). Used for the boarding plan.
static func power(st: Dictionary) -> float:
	var blow: float = maxf(float(st["gun_dmg"]), float(st["melee"]) * float(st["strength"]))
	return blow * (1.0 + float(st["armour"])) * (1.0 + float(st["shield"]) * 0.5)

## the gear an enemy boarder of this race carries (Stretch: one step better)
static func foe_gear(race: String, better: bool) -> Dictionary:
	var f: Dictionary = data()["foes"].get(race, data()["foes"]["terran"])
	var g := default_gear()
	g["gun"] = String(f.get("gun", ""))
	g["hand"] = String(f.get("hand", "stun_baton"))
	g["armour"] = String(f.get("armour", ""))
	g["suit"] = String(f.get("suit", ""))
	if better:
		g["gun"] = String(data()["foes"]["gun_up"].get(g["gun"], g["gun"]))
		if g["armour"] == "":
			g["armour"] = "armour_1"
	return g

static func foe_extra(race: String, key: String) -> float:
	return float(data()["foes"].get(race, {}).get(key, 0.0))

## the push two fighters get from one blow in zero g: equal and opposite momentum
## returns [speed of a, speed of b] in m/s for a blow that carries p kg·m/s
static func push(p: float, ma: float, mb: float) -> Array:
	return [p / ma, p / mb]

## force of air rushing out of a hole: F = Δp × A
static func vent_force_kn(dp_kpa: float, area_m2: float) -> float:
	return dp_kpa * area_m2
