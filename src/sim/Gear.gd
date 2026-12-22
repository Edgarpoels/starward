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
	if id.contains("~"):
		return _found_item(id)
	var it: Dictionary = data()["items"].get(id, {})
	if not it.is_empty() and it["slot"] in ["head", "legs"]:
		return _tier_item(id, 1)
	if not it.is_empty() or id == "":
		return it
	var ft := family_of(id)
	if ft.is_empty():
		return {}
	return _tier_item(String(ft[0]), int(ft[1]))

# --- found gear: rarity and special abilities (owner, 22 Dec: "like Diablo and all the looters") ---------
# A found item is its plain id with its rarity and abilities on the end, so it is still one string in the
# save and everything that reads gear ids works:  rifle_t4~3.burn.long = an epic laser rifle that burns
# and reaches further. Rarity 0-4: common, fine, rare, epic, legendary.

const LEGEND_NAMES := {"hand": ["Dawnbreaker", "Oathkeeper", "The Last Word", "Comet's Tail", "Widow of Mars", "Old Faithful"],
	"gun": ["Long Goodnight", "Hush", "Sunday Best", "The Negotiator", "Perihelion", "Second Opinion"],
	"wear": ["Orion's Promise", "The Unbroken", "Quiet Harbour", "Federation's Pride", "Starward"]}

static func base_id(id: String) -> String:
	return id.get_slice("~", 0)

static func rarity_of(id: String) -> int:
	return clampi(int(id.get_slice("~", 1).get_slice(".", 0)), 0, 4) if id.contains("~") else 0

static func abilities_of(id: String) -> Array:
	if not id.contains("~"):
		return []
	return Array(id.get_slice("~", 1).split(".")).slice(1).filter(func(a): return data()["abilities"].has(a))

static func rarity(r: int) -> Dictionary:
	return data()["rarity"][clampi(r, 0, 4)]

static func rarity_colour(r: int) -> Color:
	return Color.html(String(rarity(r)["col"]))

static func make_id(base: String, r: int, abil: Array) -> String:
	return base if r <= 0 and abil.is_empty() else "%s~%d%s" % [base, r, "".join(abil.map(func(a): return "." + String(a)))]

static func wearable(slot: String) -> bool:
	return slot in ["head", "armour", "legs"]

static func _found_item(id: String) -> Dictionary:
	var it := item(base_id(id)).duplicate()
	if it.is_empty():
		return {}
	var r := rarity_of(id)
	var rd := rarity(r)
	var ab := abilities_of(id)
	it["rarity"] = r
	it["abilities"] = ab
	it["plain_name"] = String(it["name"])
	if it.has("dmg"):
		it["dmg"] = float(it["dmg"]) * float(rd["k"])
	if it.has("armour"):
		it["armour"] = float(it["armour"]) * float(rd["k"])
	it["price"] = roundf(float(it.get("price", 0.0)) * float(rd["mu"]) / 10.0) * 10.0 + 100.0 * r
	if r >= 4:
		var nm: Array = LEGEND_NAMES["wear" if wearable(String(it["slot"])) else String(it["slot"])]
		it["name"] = "%s (%s)" % [nm[absi(id.hash()) % nm.size()], it["plain_name"]]
	elif not ab.is_empty():
		it["name"] = "%s %s" % [" ".join(ab.map(func(a): return String(data()["abilities"][a]["name"]))), String(it["plain_name"]).to_lower()]
	return it

## one random find. level 1-8 = how advanced the place is; luck shifts the odds towards better rarities.
## The odds with luck 0: common 50%, fine 28%, rare 14%, epic 6%, legendary 2%.
const ODDS := [50.0, 28.0, 14.0, 6.0, 2.0]
static func rarity_odds(luck: float) -> Array:
	var w := []
	var sum := 0.0
	for i in 5:
		w.append(float(ODDS[i]) * pow(1.0 + luck, i))
		sum += w[i]
	return w.map(func(x): return x / sum)

static func roll(rng: RandomNumberGenerator, level: int, luck: float = 0.0, least := 0) -> String:
	var fams := {"hand": [], "gun": [], "wear": []}
	for f in data()["families"]:
		if String(f).begins_with("_"):
			continue
		var sl := String(data()["families"][f]["slot"])
		(fams["wear" if wearable(sl) else sl] as Array).append(f)
	var x := rng.randf()
	var kind: String = "hand" if x < 0.28 else ("gun" if x < 0.6 else "wear")
	var fam: String = fams[kind][rng.randi() % (fams[kind] as Array).size()]
	var t := clampi(level + rng.randi_range(-1, 1), 1, 8)
	var roll_r := rng.randf()
	var r := 0
	for o in rarity_odds(luck):
		roll_r -= float(o)
		if roll_r <= 0.0:
			break
		r += 1
	r = clampi(maxi(r, least), 0, 4)
	var pool: Array = []
	for a in data()["abilities"]:
		if not String(a).begins_with("_") and kind in (data()["abilities"][a]["on"] as Array):
			pool.append(a)
	var ab: Array = []
	for i in int(rarity(r)["n"]):
		var a: String = pool[rng.randi() % pool.size()]
		pool.erase(a)
		ab.append(a)
	return make_id(tier_id(fam, t), r, ab)

## how good an item is, for "is this better?": damage a second for a weapon, armour for armour,
## with a little for each ability
static func score(id: String) -> float:
	var it := item(id)
	if it.is_empty():
		return 0.0
	var k := 1.0 + 0.12 * abilities_of(id).size()
	return (float(it.get("dmg", 0.0)) + 12.0 * float(it.get("shield", 0.0)) if not wearable(String(it["slot"])) else float(it.get("armour", 0.0))) * k

# --- weapon tiers (Buck Rogers idea: the same weapon, better and better) -------------

const TIER_NAMES := ["chemical", "magnetic", "light", "microwave", "plasma", "particle", "fusion", "gravity"]

static var _fam_cache := {}

## [family, tier] for an item id, or [] if it belongs to no family
static func family_of(id: String) -> Array:
	id = base_id(id)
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
	if fd.has("armour"):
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
	return {"suit": "", "head": "", "armour": "", "legs": "", "gun": "", "hand": "stun_baton", "helmet": false}

## what each person signs on with: basic weapons, a different kind each, so the squad has swords, guns
## and throwers from the first day (owner, 22 Dec: "start with very basic weapons and slowly buy new ones")
const STARTERS := {
	"captain": {"gun": "sidearm", "hand": "cutter_knife"}, "Navigation": {"gun": "sidearm"}, "Engineering": {"gun": "foam_gun", "hand": "gauntlet"},
	"Medicine": {"gun": "arc_pistol"}, "Science": {"gun": "arc_pistol"}, "Communications": {"gun": "sidearm"}}
const FIGHTER_KITS := [{"gun": "carbine"}, {"gun": "thrown", "hand": "cutter_knife"}, {"hand": "greatblade"},
	{"gun": "grenadier"}, {"hand": "polearm"}, {"gun": "smg"}, {"gun": "sidearm", "hand": "riot_shield"}, {"gun": "marksman"}]

static func arm_starter(c: Dictionary, k: int) -> void:
	ensure(c)
	if bool(c.get("armed", false)):
		return
	c["armed"] = true
	var g: Dictionary = c["gear"]
	if String(g["gun"]) != "" or String(g["hand"]) != "stun_baton":
		return                                    # they already have something of their own
	var kit: Dictionary = STARTERS.get(String(c.get("role", "")), FIGHTER_KITS[posmod(k, FIGHTER_KITS.size())])
	for s in kit:
		g[s] = kit[s]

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
	var hd := item(String(g.get("head", "")))
	var lg := item(String(g.get("legs", "")))
	var st := {
		"mass": float(MASS.get(race, 75.0)),
		"strength": float(STRENGTH.get(race, 1.0)),
		"armour": float(arm.get("armour", 0.0)) + float(hd.get("armour", 0.0)) + float(lg.get("armour", 0.0)),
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
		"helmet": bool(g.get("helmet", false)) or not hd.is_empty(),
		"slow": float(hand.get("slow", 1.0)) * float(arm.get("slow", 1.0)) * float(hd.get("slow", 1.0)) * float(lg.get("slow", 1.0)),
		"aoe": float(gun.get("aoe", 0.0)),
		"cuts": bool(hand.get("cuts", false)),
		# a sword or baton reaches further than a fist (m): sword fighters engage from further out
		"reach": {"blade": 0.35, "baton": 0.35, "greatblade": 0.5, "polearm": 0.7}.get(hand_fam, 0.0),
		"leech": 0.0, "burn": 0.0, "frost": 0.0, "crit": 0.0, "pierce": 0.0, "finish": 0.0, "chain": 0.0,
		"mend": 0.0, "thorns": 0.0, "hp": 0.0, "stun_k": 1.0,
	}
	# special abilities: the hand weapon's count for blows, the gun's for shots, the armour's always
	st["hand_ab"] = _ability_stats(String(g.get("hand", "")))
	st["gun_ab"] = _ability_stats(String(g.get("gun", "")))
	for k in ["head", "armour", "legs"]:
		var w := _ability_stats(String(g.get(k, "")))
		for a in w:
			match a:
				"slow_k": st["slow"] = float(st["slow"]) * float(w[a])
				"stun_k": st["stun_k"] = float(st["stun_k"]) * float(w[a])
				_: st[a] = float(st.get(a, 0.0)) + float(w[a])
	st["stun"] = float(st["stun"]) + float(st["hand_ab"].get("stun", 0.0))
	st["range"] = int(st["range"]) + int(st["gun_ab"].get("range", 0))
	st["hull"] = float(st["hull"]) * float(st["gun_ab"].get("hull_k", 1.0))
	return st

## a big two-handed weapon in a foe's hands does 65%: one swing should hurt, never end someone fresh
static func tame(st: Dictionary, g: Dictionary) -> void:
	if bool(item(String(g.get("hand", ""))).get("two", false)):
		st["melee"] = float(st["melee"]) * 0.65

static func _ability_stats(id: String) -> Dictionary:
	var out := {}
	for a in abilities_of(id):
		var s: Dictionary = data()["abilities"][a]["st"]
		for k in s:
			out[k] = float(out.get(k, 0.0)) + float(s[k])
	return out

static func ab(st: Dictionary, gun: bool, key: String) -> float:
	return float((st.get("gun_ab" if gun else "hand_ab", {}) as Dictionary).get(key, 0.0))

## the extra factor on one blow (roll = 0..1) or on steady gunfire (roll < 0: the average):
## Keen doubles 1 in 5, Finishing adds half against a foe nearly down
static func hit_k(st: Dictionary, f: Dictionary, gun: bool, roll: float = -1.0) -> float:
	var k := 1.0
	var cr := ab(st, gun, "crit")
	if cr > 0.0:
		k *= (1.0 + cr) if roll < 0.0 else (2.0 if roll < cr else 1.0)
	if float(f["hp"]) < 30.0:
		k *= 1.0 + ab(st, gun, "finish")
	return k

## what a hit does besides damage: leech, burn, freeze, and the thorns of whoever was hit
static func on_hit(m: Dictionary, f: Dictionary, dmg: float, gun: bool) -> void:
	var st: Dictionary = m["st"]
	var le := ab(st, gun, "leech")
	if le > 0.0:
		m["hp"] = minf(float(m.get("hp_max", 100.0)), float(m["hp"]) + dmg * le)
	if ab(st, gun, "burn") > 0.0:
		f["burn"] = ab(st, gun, "burn")
		f["burn_t"] = 4.0
	if ab(st, gun, "frost") > 0.0:
		f["frost"] = ab(st, gun, "frost")
		f["frost_t"] = 3.0
	var th := float((f.get("st", {}) as Dictionary).get("thorns", 0.0))
	if not gun and th > 0.0:
		m["hp"] = maxf(1.0, float(m["hp"]) - dmg * th)

## who else a shot catches: [[foe, share of the damage]]: a burst (aoe) and a chain
static func splash(m: Dictionary, f: Dictionary, everyone: Array) -> Array:
	var st: Dictionary = m["st"]
	var out: Array = []
	var aoe := float(st.get("aoe", 0.0))
	var chain := ab(st, true, "chain")
	if aoe <= 0.0 and chain <= 0.0:
		return out
	var near: Dictionary = {}
	var nd := 3.0
	for o in everyone:
		if is_same(o, f) or int(o["team"]) == int(m["team"]) or float(o["hp"]) <= 0.0 or int(o.get("ship", 0)) != int(f.get("ship", 0)) or String(o.get("room", "")) != String(f.get("room", "")):
			continue
		var d := Vector2(o["pos"]).distance_to(Vector2(f["pos"]))
		if aoe > 0.0 and d <= aoe:
			out.append([o, 0.6])
		elif d < nd:
			nd = d
			near = o
	if chain > 0.0 and not near.is_empty():
		out.append([near, chain])
	return out

## every frame: burning, freezing and mending run on (burning never lands the last blow)
static func tick(m: Dictionary, delta: float) -> void:
	if float(m.get("hp", 0.0)) <= 0.0:
		return
	if float(m.get("burn_t", 0.0)) > 0.0:
		m["burn_t"] = float(m["burn_t"]) - delta
		m["hp"] = maxf(minf(1.0, float(m["hp"])), float(m["hp"]) - float(m.get("burn", 0.0)) * delta)
	if float(m.get("frost_t", 0.0)) > 0.0:
		m["frost_t"] = float(m["frost_t"]) - delta
	var mend := float((m.get("st", {}) as Dictionary).get("mend", 0.0))
	if mend > 0.0 and String(m.get("act", "")) in ["fight", "close_in"]:
		m["hp"] = minf(maxf(float(m["hp"]), float(m.get("hp_max", 100.0))), float(m["hp"]) + mend * delta)

## how fast someone moves with what they wear, and with the cold on them
static func speed_k(m: Dictionary) -> float:
	var k := float((m.get("st", {}) as Dictionary).get("slow", 1.0))
	if float(m.get("frost_t", 0.0)) > 0.0:
		k *= 1.0 - float(m.get("frost", 0.0))
	return k

## damage per second one fighter deals another: weapon × strength ÷ (1 + armour)
static func dps(a: Dictionary, b: Dictionary, use_gun: bool, vacuum: bool) -> float:
	var base: float = a["gun_dmg"] if use_gun else a["melee"] * a["strength"]
	if use_gun and a["arc"] and vacuum:
		base = 0.0                                     # no air to carry the arc
	return base / (1.0 + float(b["armour"]) * (1.0 - ab(a, use_gun, "pierce")))      # Piercing ignores half of it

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

## i: which of the crew this is. Every people has three kits (gear.json foes.mix), so a crew mixes swords,
## guns and throwers; 0 is always the race's own kit
static func foe_gear(race: String, better: bool, era: int = 0, i: int = 0) -> Dictionary:
	var f: Dictionary = data()["foes"].get(race, data()["foes"]["terran"])
	var g := default_gear()
	g["gun"] = String(f.get("gun", ""))
	g["hand"] = String(f.get("hand", "stun_baton"))
	g["armour"] = String(f.get("armour", ""))
	g["suit"] = String(f.get("suit", ""))
	var mix: Array = (data()["foes"].get("mix", {}) as Dictionary).get(race, [{}])
	var kit: Dictionary = mix[posmod(i, mix.size())]
	for k in kit:
		g[k] = String(kit[k])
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
