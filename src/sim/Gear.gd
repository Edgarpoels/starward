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
	var it: Dictionary = data()["items"].get(id, {})
	if not it.is_empty() or id == "":
		return it
	var ft := family_of(id)
	if ft.is_empty():
		return {}
	return _tier_item(String(ft[0]), int(ft[1]))

# --- weapon tiers (Buck Rogers idea: the same weapon, better and better) -------------

const TIER_NAMES := ["chemical", "magnetic", "light", "microwave", "plasma", "particle", "fusion", "gravity"]

static var _fam_cache := {}

## [family, tier] for an item id, or [] if it belongs to no family
static func family_of(id: String) -> Array:
	if _fam_cache.has(id):
		return _fam_cache[id]
	var out := []
	var fams: Dictionary = data().get("families", {})
	for f in fams:
		if f.begins_with("_"):
			continue
		var fd: Dictionary = fams[f]
		if String(fd["t1"]) == id:
			out = [f, 1]
		elif id.begins_with(f + "_t") and id.substr(f.length() + 2).is_valid_int():
			out = [f, int(id.substr(f.length() + 2))]
		elif f == "armour" and id in ["armour_2", "armour_3"]:
			out = [f, int(id.substr(7))]
	_fam_cache[id] = out
	return out

static func tier_id(fam: String, t: int) -> String:
	if t <= 1:
		return String(data()["families"][fam]["t1"])
	if fam == "armour" and t <= 3:
		return "armour_%d" % t
	return "%s_t%d" % [fam, t]

## the best tier the outfitters will sell you: more becomes known as you learn more
static func max_tier() -> int:
	var ml := Engine.get_main_loop()
	var gs: Node = (ml as SceneTree).root.get_node_or_null("GameState") if ml is SceneTree else null
	var clues := 0
	if gs and gs.get("story"):
		clues = (gs.story.clues as Array).size()
	return clampi(2 + clues / 2, 2, 8)

static func _tier_item(fam: String, t: int) -> Dictionary:
	var fd: Dictionary = data()["families"][fam]
	var base: Dictionary = data()["items"][String(fd["t1"])].duplicate()
	t = clampi(t, 1, 8)
	base["name"] = String(fd["names"][t - 1])
	base["tier"] = t
	base["family"] = fam
	base["text"] = "Tier %d (%s). %s" % [t, TIER_NAMES[t - 1], String(fd["sci"][t - 1])]
	if fam == "armour":
		base["armour"] = float(fd["armour"][t - 1])
		base["slow"] = float(fd["slow"][t - 1])
		base["price"] = float(fd["price"][t - 1])
		return base
	var k := 1.0 + 0.32 * (t - 1)
	base["dmg"] = float(base.get("dmg", 0.0)) * k
	base["price"] = roundf(maxf(150.0, float(base.get("price", 300.0))) * pow(1.75, t - 1) / 50.0) * 50.0
	if base.has("shield"):
		base["shield"] = minf(0.9, float(base["shield"]) + 0.04 * (t - 1))
		base["slow"] = minf(1.0, float(base.get("slow", 1.0)) + 0.03 * (t - 1))
	if base["slot"] == "gun":
		if t >= 3:
			base["recoil"] = float(base.get("recoil", 0.0)) * 0.3      # light and beams barely kick
			base["range"] = int(base.get("range", 1)) + 1
		base["hull"] = float(base.get("hull", 0.0)) * maxf(0.3, 1.0 - 0.12 * (t - 1))
		if t >= 6:
			base["stun"] = 0.5 + 0.25 * (t - 6)                   # particle beams and up jar the nerves
	if t == 5 and fam in ["rifle", "heavy", "pistol"]:
		base["fire"] = true                                         # plasma can start fires
	return base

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
	var it := item(id)
	if not it.is_empty():
		return roundf(float(it.get("price", 0.0)) * price_k())
	return 0.0

## everything the fight rules need about one person
static func stats(g: Dictionary, race: String) -> Dictionary:
	var hand := item(String(g.get("hand", "stun_baton")))
	var hf := family_of(String(g.get("hand", "stun_baton")))
	var hand_fam: String = String(hf[0]) if not hf.is_empty() else ""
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
		# a sword or baton reaches further than a fist (m): sword fighters engage from further out
		"reach": 0.35 if hand_fam in ["blade", "baton"] else 0.0,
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
## how many tiers a ship's era adds to its crew's gear: early 0, middle +2, late +4
static func era_tiers(contact_id: String) -> int:
	if contact_id.ends_with("_late"):
		return 4
	if contact_id.ends_with("_middle"):
		return 2
	return 0

## move an item up n tiers within its family (items with no family stay as they are)
static func bump(id: String, n: int) -> String:
	if n <= 0 or id == "":
		return id
	var ft := family_of(id)
	if ft.is_empty():
		return id
	return tier_id(String(ft[0]), mini(8, int(ft[1]) + n))

static func foe_gear(race: String, better: bool, era: int = 0) -> Dictionary:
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
	for k in ["gun", "hand", "armour"]:
		g[k] = bump(String(g[k]), era)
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
