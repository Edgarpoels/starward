extends RefCounted
## Everything that is saved: money, fuel, ship, cargo, crew, contracts.
## Pure rules, no SceneTree, so tests can run the whole loop headless.

const PE = preload("res://src/sim/PhysicsEconomy.gd")
const Data = preload("res://src/sim/Data.gd")
const Gear = preload("res://src/sim/Gear.gd")

const BASE_DRY_T := 30.0
const BASE_FUEL_CAP_T := 30.0
const BASE_CARGO_CAP_T := 20.0
const CRUISE_THRUST_KN := 18.0     # the nuclear reactor drive: flight inside a star system, no fuel used
const CRUISE_VE := 120000.0        # m/s exhaust speed of the cruise drive
const RETRO_THRUST_KN := 450.0     # nuclear-thermal landing / ascent engine
const RETRO_VE := 9000.0           # m/s
const LOAN_RATE := 0.02            # per trip
const FUEL_PRICE := 25.0           # MU per tonne at Earth
const TOW_COST := 900.0
const ROLES := ["Science", "Navigation", "Engineering", "Communications", "Medicine"]
const SKILLS := ["Science", "Navigation", "Engineering", "Communications", "Medicine", "Combat"]   # posts + fighting

var credits: float = 3000.0
var diff_damage := 1.0     # set from the difficulty (Support / Core / Stretch)
var diff_sell := 1.0
var diff_grip := 0.0
var diff_jet := 0.0
var fuel_t: float = 30.0
var hull: float = 100.0
var modules: Array = []
var hull_id: String = "scout"   # which ship: "scout" (the first one) or "vanguard" (the endgame cruiser)
var cargo: Array = []        # [{id, tonnes, purity}]
var crew: Array = []
var location: String = "earth"
var logged: Array = []
var materials: Dictionary = {}  # refined materials kept at the Spaceport workshop (tonnes)
var dest := ""                  # where the captain said to go in this system ("" = just flying)
var goods: Dictionary = {}      # things made in the workshop and the LAB: "id@quality" -> how many (0 Rough … 4 Masterwork)
var supply: Dictionary = {}    # a supply pod on its way out to us (src/sim/SupplyPod.gd)
var reacts: Array = []         # reactions seen at work: "refine:iron_oxide" ... (src/sim/Reactions.gd)
var elements: Dictionary = {}  # the LAB's tanks: symbol -> tonnes (metals stay in `materials`)
var known: Array = []          # substances worked out in the LAB
var glut: Dictionary = {}      # what the market has had enough of: id -> [how many, day]
var last_made := {}            # the newest thing made: {id, q, score, cap, maker, level, skill, xp}
var survey: Dictionary = {}   # body id -> {scan, analyse, land, tag, sold}
var active: Array = []
var done: Array = []
var loan: float = 0.0
var trips: int = 0
var missiles: int = 0
var cap: Dictionary = {}       # the captain: {race, portrait, sex, gear}; name is `captain`
var kit: Dictionary = {"medkit": 3}          # boarding consumables: medkit, patch_kit, breach_charge, ...
var outfit: Array = []            # ship fittings for boarding: blast_doors, armoury

var captain: String = "Ada Rowe"      # a real name: the game writes "Captain %s"
var star: String = "sol"           # which star system the ship is in
var race_table: Dictionary = {}
var module_table: Dictionary = {}
var contract_table: Dictionary = {}
var mineral_table: Dictionary = {}

func _init() -> void:
	for m in Data.load_json("res://src/data/modules.json"):
		module_table[m["id"]] = m
	for c in Data.load_json("res://src/data/contracts.json"):
		contract_table[c["id"]] = c
	var el: Dictionary = Data.load_json("res://src/data/elements.json")
	mineral_table = el["minerals"]
	for r in Data.load_json("res://src/data/races.json"):
		race_table[r["id"]] = r
	crew = [
		make_officer("Rin Calder", "terran", 3, "Science", "f"),
		make_officer("Tomas Vey", "terran", 4, "Navigation", "m"),
		make_officer("Priya Holm", "terran", 2, "Engineering", "f"),
		make_officer("Juno Adeyemi", "terran", 0, "Communications", "f"),
		make_officer("Ezra Lind", "terran", 5, "Medicine", "m"),
	]
	add_starting_fighters()

# --- Officers ------------------------------------------------------------------
# Every officer has all five skills as levels with XP; only the one for their
# post (role) matters on duty. Each race has a ceiling per skill (cap ÷ 25) and
# learns some skills faster than others.

## Faces carry the sex shown on the card (audit P4): humans 100 + sex×10 + skin tone (6 tones),
## other races 200 + sex×10 + k (2 faces per sex). `k` picks within the set.
## Human fighters wear the painted security-crew faces: 300 + sex×10 + k (2 per sex), which
## crew_kit.portrait() maps to assets/portraits/fighter_human_(sex + 3k).png.
const SEXES := ["f", "m", "x"]
static func face_for(race: String, sex: String, k: int, role: String = "") -> int:
	var si := maxi(0, SEXES.find(sex))
	if race == "terran" and role == "Fighter":
		return 300 + si * 10 + posmod(k, 2)
	if race == "terran":
		return 100 + si * 10 + posmod(k, 6)
	return 200 + si * 10 + posmod(k, 2)

## the sex the four old shared Terran portraits show (female, male, female, male)
const OLD_TERRAN_SEX := ["f", "m", "f", "m"]

## a face and a sex that agree: old saves and old portraits are moved onto the per-sex sets
static func fix_face(c: Dictionary) -> void:
	var race := String(c.get("race", "terran"))
	var p := int(c.get("portrait", 0))
	if race == "terran" and String(c.get("role", "")) == "Fighter" and p < 300:
		# a human fighter: onto the security-crew faces, keeping the sex shown
		if not c.has("sex"):
			c["sex"] = SEXES[(p / 10) % 10 % 3] if p >= 100 else OLD_TERRAN_SEX[posmod(p, 4)]
		c["portrait"] = face_for(race, String(c["sex"]), p % 10, "Fighter")
		return
	if p >= 300:
		if not c.has("sex"):
			c["sex"] = SEXES[(p / 10) % 10 % 3]
		elif SEXES[(p / 10) % 10 % 3] != String(c["sex"]):
			c["portrait"] = 300 + maxi(0, SEXES.find(String(c["sex"]))) * 10 + posmod(p % 10, 2)
		return
	if p >= 100:
		if not c.has("sex"):
			c["sex"] = SEXES[(p / 10) % 10 % 3]
		elif SEXES[(p / 10) % 10 % 3] != String(c["sex"]):
			c["portrait"] = face_for(race, String(c["sex"]), p % 10)
		return
	if not c.has("sex"):
		c["sex"] = OLD_TERRAN_SEX[posmod(p, 4)] if race == "terran" else "x"
	c["portrait"] = face_for(race, String(c["sex"]), p)

func make_officer(nm: String, race: String, portrait: int, role: String, sex: String = "") -> Dictionary:
	var sk := {}
	for r in SKILLS:
		sk[r] = {"level": 1, "xp": 0.0}
	var o := {"name": nm, "race": race, "portrait": portrait, "role": role, "skills": sk, "level": 1, "xp": 0.0,
		"state": "ok", "hp_max": HP_BASE, "hp": HP_BASE, "recover_days": 0.0, "wage": WAGE_OFFICER, "hired_day": 0.0, "missions": 0}
	if sex != "":
		o["sex"] = sex
		o["portrait"] = face_for(race, sex, portrait, role)
	return o

func max_level(race: String, skill_name: String) -> int:
	var r: Dictionary = race_table.get(race, race_table.get("terran", {}))
	return maxi(1, int(float(r.get("caps", {}).get(skill_name, 180)) / 25.0))

func learn_rate(race: String, skill_name: String) -> float:
	var r: Dictionary = race_table.get(race, {})
	return float(r.get("learn", {}).get(skill_name, 1.0))

func officer(role: String) -> int:
	for i in crew.size():
		if crew[i]["role"] == role:
			return i
	return -1

## the skill a member's role uses: their post, or Combat for fighters
static func role_skill(role: String) -> String:
	return "Combat" if role == "Fighter" else role

func _sync(i: int) -> void:
	# "level" and "xp" on an officer always mirror the skill of their post
	var c: Dictionary = crew[i]
	_ensure_skills(c)
	c["level"] = int(c["skills"][role_skill(c["role"])]["level"])
	c["xp"] = float(c["skills"][role_skill(c["role"])]["xp"])

func _ensure_skills(c: Dictionary) -> void:
	Gear.ensure(c)
	if not c.has("skills"):
		var sk := {}
		for r in ROLES:
			sk[r] = {"level": int(c.get("level", 1)) if r == c.get("role", "") else 1, "xp": float(c.get("xp", 0.0)) if r == c.get("role", "") else 0.0}
		c["skills"] = sk
	if not c.has("race"):
		c["race"] = "terran"
	if not c.has("portrait"):
		c["portrait"] = 0
	fix_face(c)
	# the squad fields (20 Dec): older saves get them here
	if not (c["skills"] as Dictionary).has("Combat"):
		c["skills"]["Combat"] = {"level": 1, "xp": 0.0}
	for k in [["state", "ok"], ["hp_max", HP_BASE], ["recover_days", 0.0], ["hired_day", 0.0], ["missions", 0]]:
		if not c.has(k[0]):
			c[k[0]] = k[1]
	if not c.has("hp"):
		c["hp"] = float(c["hp_max"])
	if not c.has("wage"):
		c["wage"] = WAGE_FIGHTER if String(c.get("role", "")) == "Fighter" else WAGE_OFFICER

func skill_xp(i: int, skill_name: String, xp: float) -> void:
	var c: Dictionary = crew[i]
	_ensure_skills(c)
	var sk: Dictionary = c["skills"][skill_name]
	var top := max_level(c["race"], skill_name)
	sk["xp"] = float(sk["xp"]) + xp * learn_rate(c["race"], skill_name)
	while int(sk["level"]) < top and float(sk["xp"]) >= PE.xp_next(int(sk["level"])):
		sk["xp"] = float(sk["xp"]) - PE.xp_next(int(sk["level"]))
		sk["level"] = int(sk["level"]) + 1
	if int(sk["level"]) >= top:
		sk["xp"] = minf(float(sk["xp"]), PE.xp_next(top))
	_sync(i)

# --- Ship numbers -----------------------------------------------------------

func _mod_sum(key: String) -> float:
	var t := 0.0
	for id in modules:
		t += float(module_table[id].get(key, 0.0))
	return t

## The ships a captain can own. Fittings move across when you change ship.
const HULLS := {
	"scout": {"name": "Survey scout", "price": 0.0, "hull_mj": 200.0, "dry_t": 0.0, "fuel_t": 0.0, "cargo_t": 0.0,
		"acc": 0.0, "turn": 0.0, "top": 0.0, "laser_x": 1.0, "missiles": 4, "size": 1.0, "sprite": "res://assets/map/ship.png"},
	"vanguard": {"name": "Vanguard cruiser", "price": 60000.0, "hull_mj": 480.0, "dry_t": 18.0, "reactor": 1.85, "fuel_t": 30.0, "cargo_t": 20.0,
		"acc": 74.0, "turn": 160.0, "top": 45.0, "laser_x": 1.5, "missiles": 8, "size": 1.3, "sprite": "res://assets/map/vanguard.png"},
	# given by the Federation after you are taken prisoner: light and nimble, but a small tank and hold,
	# so it cannot go far. Land, mine and trade near home until you can buy your ship back.
	"skiff": {"name": "Federation skiff", "price": 0.0, "hull_mj": 90.0, "dry_t": -14.0, "fuel_t": -20.0, "cargo_t": -12.0,
		"acc": -22.0, "turn": -182.0, "top": 0.0, "laser_x": 0.6, "missiles": 0, "size": 0.7, "sprite": "res://assets/map/ship.png"},
}
const NEW_SCOUT_PRICE := 9000.0   # a bare survey scout, for a captain in a skiff who will not pay the ransom
var impound: Dictionary = {}      # the ship the captors took: {"hull_id", "modules", "ransom"}

## Taken prisoner: the captors keep your ship and its fittings. The Federation gives you a skiff.
func take_prisoner() -> void:
	if hull_id != "skiff":
		impound = {"hull_id": hull_id, "modules": modules.duplicate(), "ransom": ransom_for(hull_id, modules)}
	hull_id = "skiff"
	modules = []
	cargo.clear()
	missiles = 0
	hull = 100.0
	fuel_t = minf(fuel_t, fuel_cap_t())
## what it costs to get a ship back: a third of the hull's price and half of what its fittings cost
func ransom_for(hid: String, mods: Array) -> float:
	var v := float(HULLS.get(hid, HULLS["scout"])["price"]) / 3.0
	for id in mods:
		v += float(module_table.get(id, {}).get("price", 0.0)) * 0.5
	return maxf(2500.0, roundf(v / 100.0) * 100.0)
## pay the ransom: your old ship and every fitting come back
func buy_back() -> bool:
	if impound.is_empty() or credits < float(impound["ransom"]):
		return false
	credits -= float(impound["ransom"])
	hull_id = String(impound["hull_id"])
	modules = (impound["modules"] as Array).duplicate()
	impound = {}
	hull = 100.0
	missiles = missile_load() if fitted_class("missile") > 0 else 0
	fuel_t = minf(fuel_t, fuel_cap_t())
	return true
## the reactor's push inside a star system: a big hull carries a bigger reactor, so it is not a slug on the wide map
func cruise_kn() -> float: return CRUISE_THRUST_KN * float(hull_spec().get("reactor", 1.0))
func hull_spec() -> Dictionary: return HULLS.get(hull_id, HULLS["scout"])
func sprite_path() -> String: return String(hull_spec()["sprite"])
func hull_mj() -> float: return float(hull_spec()["hull_mj"])
const MAGAZINE_X := 16           # each launcher's magazine, times this: the scout starts with 64 (owner, 26 Dec)
func missile_load() -> int: return int(hull_spec()["missiles"]) * MAGAZINE_X * maxi(1, launchers())   # each launcher brings its own magazine
# in a fight: extra push, turn rate and top speed from the hull and the combat thrusters
func combat_acc_bonus() -> float: return float(hull_spec()["acc"]) + _mod_sum("combat_acc")
func combat_turn_bonus() -> float: return float(hull_spec()["turn"]) + _mod_sum("turn_dps")
func combat_top_bonus() -> float: return float(hull_spec()["top"]) + _mod_sum("top_ms")

# --- handling in a fight: real a = F ÷ m (owner, 18 Dec) --------------------------------------
# Every push upgrade is a thruster FORCE. Its "combat_acc" number is the push it gives a ship of the
# reference mass (the stock scout, 60 t), so F = combat_acc × 60 t. Extra tonnes of armour, fuel or
# cargo then cost acceleration, as they should. Turning works the same way with torque ÷ moment of
# inertia; inertia grows with mass × size², so a bigger hull turns slower at the same mass.
const REF_T := 60.0            # t: the stock scout, fully fuelled
const BASE_PUSH := 70.0        # m/s² the stock scout's combat thrusters give it at REF_T
const BASE_TURN := 267.0       # °/s the stock scout turns at REF_T
const MIN_ACC := 15.0          # m/s²: even a badly overloaded ship can still move
const MIN_TURN := 150.0        # °/s (before TURN_X): a gentle floor so a heavy ship stays playable
const TURN_X := 0.5            # ships swing round at half the rate they did (owner, 28 Dec: "turns too quick")
const COMBAT_TOP := 190.0      # m/s; only a slingshot round the planet beats it
func combat_force_kn() -> float: return (BASE_PUSH + combat_acc_bonus()) * REF_T      # t·m/s² = kN
func combat_torque() -> float: return (BASE_TURN + combat_turn_bonus()) * REF_T
## mass_t, acc (m/s²), turn (°/s), top (m/s) and force_kn; eng = the engine power setting (1 = normal)
func combat_handling(eng: float = 1.0) -> Dictionary:
	var m := maxf(1.0, total_mass_t())
	var size := float(hull_spec()["size"])
	var acc := maxf(MIN_ACC, combat_force_kn() / m * eng)
	var turn := (maxf(MIN_TURN, combat_torque() / (m * size * size)) + 6.0 * (skill("Navigation") - 1)) * TURN_X
	var top := (COMBAT_TOP + combat_top_bonus()) * (1.0 + (eng - 1.0) * 0.5)
	return {"mass_t": m, "acc": acc, "turn": turn, "top": top, "force_kn": combat_force_kn()}
## antigravity hold: a charge store; while it runs the cargo in the hold weighs nothing
func grav_store_mj() -> float: return _mod_sum("grav_mj")
func grav_drain_mw() -> float: return _mod_sum("grav_mw")
func grav_recharge_mw() -> float: return _mod_sum("grav_recharge_mw")
func grav_seconds() -> float: return grav_store_mj() / maxf(0.1, grav_drain_mw())
## how much quicker the ship is with the hold's mass taken out: total mass ÷ (total − cargo)
func grav_boost_x() -> float:
	if grav_store_mj() <= 0.0:
		return 1.0
	var m := total_mass_t()
	return m / maxf(1.0, m - cargo_mass_t())
func laser_full_bonus_m() -> float: return _mod_sum("laser_full_m")
func laser_cd_x() -> float: return maxf(0.35, 1.0 - _mod_sum("laser_cd_cut"))
## buy the other ship: fittings, crew and cargo move across, the hull is new
func buy_hull(id: String) -> bool:
	var price := float(HULLS.get(id, {}).get("price", 0.0))
	if id == "scout" and hull_id == "skiff":
		price = NEW_SCOUT_PRICE              # from a skiff a scout is bought, not given
	if not HULLS.has(id) or id == hull_id or id == "skiff" or price > credits:
		return false
	credits -= price
	hull_id = id
	hull = 100.0
	if fitted_class("missile") > 0:
		missiles = missile_load()
	return true

func dry_mass_t() -> float: return BASE_DRY_T + _mod_sum("dry_t") + float(hull_spec()["dry_t"])
func fuel_cap_t() -> float: return BASE_FUEL_CAP_T + _mod_sum("fuel_cap_t") + float(hull_spec()["fuel_t"])
func cargo_cap_t() -> float: return BASE_CARGO_CAP_T + _mod_sum("cargo_cap_t") + float(hull_spec()["cargo_t"])
func retro_thrust_kn() -> float: return RETRO_THRUST_KN + _mod_sum("thrust_kn")
func scan_bonus_px() -> float: return _mod_sum("scan_px")
func scanner_class() -> int: return fitted_class("scanner")
func deep_scan() -> bool: return _mod_sum("deep") > 0.0
func assay_scan() -> bool: return _mod_sum("assay") > 0.0      # class 4+: reads each deposit's purity before you drill
func rare_scan() -> bool: return _mod_sum("rare") > 0.0        # class 5: marks rare deposits across the site
func heat_limit_kw() -> float: return 600.0 + _mod_sum("heat_kw")
const LANDER_CHUTE := 150.0      # m²: every lander carries a small parachute (owner, 22 Dec); the shop sells bigger ones
func has_chute() -> bool: return chute_cda() > 0.0
func chute_cda() -> float: return maxf(LANDER_CHUTE, _mod_sum("chute"))
func radar_m() -> float: return 900.0 + _mod_sum("radar_m")
func armour() -> float: return _mod_sum("armour")
func drill_speed() -> float: return 1.0 + _mod_sum("drill_x")
# --- the Terrain Vehicle (TV) -------------------------------------------------
const TV_BASE_T := 2.4
func rover_mass_t() -> float: return TV_BASE_T + _mod_sum("rv_t")
func rover_grip() -> float: return 0.65 + _mod_sum("rv_mu") + diff_grip
# owner, 22 Dec: "quick, agile, fun ... a little bit out of reality". The motor is strong, and downthrusters
# press the TV onto the ground so its tyres grip even where gravity is weak: grip = μ × (m g + D)
func rover_motor_kn() -> float: return 30.0 + _mod_sum("rv_kn") * 1.5
func rover_down_kn() -> float: return 40.0 + _mod_sum("rv_kn")
func rover_jet_kn() -> float: return 14.0 + _mod_sum("rv_jet") + diff_jet
func rover_tol() -> float: return 14.0 + _mod_sum("rv_tol")
func rover_vmax() -> float: return 30.0 + _mod_sum("rv_vmax")   # m/s (108 km/h); the boost adds half as much again
func rover_floats() -> bool: return _mod_sum("rv_float") > 0.0
func rover_weapons() -> Array:
	var out := ["stun"]
	for id in modules:
		var w := String(module_table[id].get("rv_weapon", ""))
		if w != "":
			out.append(w)
	return out
func damage(pc: float) -> void:
	hull = maxf(0.0, hull - pc * (1.0 - armour()) * diff_damage)

const HULL_MJ := 200.0   # energy that takes the hull from 100% to 0% with no armour
const MISSILE_LOAD := 4
func shield_mj() -> float: return _mod_sum("shield_mj")
func shield_mw() -> float: return _mod_sum("shield_mw")
func laser_mw() -> float: return _mod_sum("laser_mw") * float(hull_spec()["laser_x"])    # the cruiser has twin mounts
# two weapon hardpoints (owner, 18 Dec): any ship weapon family in either; the best launcher sets the missiles
func missile_mj() -> float: return _best_launcher("missile_mj")
func missile_dv() -> float: return _best_launcher("missile_dv")

# --- Weapon hardpoints ------------------------------------------------------------------------
# The ship has two hardpoints. Any weapon family can go in either (two lasers, two launchers, or
# one of each). The hardpoints are simply the first two weapon modules in `modules`, in order, so
# old saves and anything that edits `modules` keep working.
const WEAPON_GROUPS := ["laser", "missile", "cannon"]
const HARDPOINTS := 2
func is_weapon(id: String) -> bool:
	return module_table.has(id) and String(module_table[id].get("group", "")) in WEAPON_GROUPS
## [slot 1 id, slot 2 id]; "" for an empty hardpoint
func hardpoints() -> Array:
	var out := []
	for id in modules:
		if is_weapon(id) and out.size() < HARDPOINTS:
			out.append(id)
	while out.size() < HARDPOINTS:
		out.append("")
	return out
func slot_group(i: int) -> String:
	var id: String = hardpoints()[i]
	return "" if id == "" else String(module_table[id]["group"])
func slot_laser_mw(i: int) -> float:
	var id: String = hardpoints()[i]
	if id == "" or slot_group(i) != "laser":
		return 0.0
	return float(module_table[id].get("laser_mw", 0.0)) * float(hull_spec()["laser_x"])
func slot_missile(i: int, key: String) -> float:
	var id: String = hardpoints()[i]
	return 0.0 if id == "" or slot_group(i) != "missile" else float(module_table[id].get(key, 0.0))
## a gun that throws bolts: {mj, speed, cd, range_m, n}, {} for anything else
func slot_bolt(i: int) -> Dictionary:
	var id: String = hardpoints()[i]
	return {} if id == "" or slot_group(i) != "cannon" else module_table[id]["bolt"]
## anything aboard that can hurt another ship
func armed() -> bool:
	return laser_mw() > 0.0 or missiles > 0 or slot_group(0) == "cannon" or slot_group(1) == "cannon"

# --- Captured guns (owner, 24 Dec): board a ship and her guns come home with you. Earth's engineers take them
# apart, and that gives you the blueprint: then you can build that gun from refined metal and fit it as FIRE 1 or FIRE 2.
var gun_finds: Array = []      # captured, still on the way to Earth: module ids
var gun_plans: Array = []      # blueprints: guns the workshop can build
var gun_rack: Array = []       # built (or taken off the ship), waiting to be fitted

const GUN_OF := {"vaurak": "driver", "krellid": "swarm", "sylvari": "spore", "pyre": "plasma", "aethel": "prism", "oort": "comet"}
## the gun a ship carries, as something we could build ("" = she has none)
func gun_of(contact: Dictionary) -> String:
	var w: Dictionary = contact.get("weapon", {})
	if String(w.get("kind", "none")) == "none":
		return ""
	var id := String(contact.get("id", ""))
	if GUN_OF.has(contact.get("race", "")):
		return "%s_%d" % [GUN_OF[contact["race"]], 1 if id.ends_with("_early") else (3 if id.ends_with("_late") else 2)]
	var best := "laser_1"                  # our own kind fly ordinary lasers
	for k in range(1, 6):
		if float(module_table["laser_%d" % k]["laser_mw"]) <= float(w.get("mw", 0.0)):
			best = "laser_%d" % k
	return best

## take her gun aboard; returns its id, or "" when there is none or its blueprint is already on file
func capture_gun(contact: Dictionary) -> String:
	var id := gun_of(contact)
	if id == "" or id in gun_plans or id in gun_finds:
		return ""
	gun_finds.append(id)
	return id

## at Earth: the captured guns are studied; returns the new blueprints
func study_guns() -> Array:
	var out := gun_finds.duplicate()
	gun_plans.append_array(out)
	gun_finds.clear()
	return out

func gun_recipes() -> Array:
	var out := []
	for id in gun_plans:
		for r in craft_data()["guns"]:
			if r["id"] == id:
				out.append({"id": id, "name": module_table[id]["name"], "needs": r["needs"], "gives": id, "gun": true, "text": module_table[id]["text"]})
	return out

## a new gun: into an empty mount, or in place of a weaker one of the same kind, else onto the rack
func add_gun(id: String) -> int:
	var hp := hardpoints()
	var slot := hp.find("")
	for k in HARDPOINTS:
		if slot < 0 and hp[k].get_slice("_", 0) == id.get_slice("_", 0) and int(module_table[hp[k]]["class"]) < int(module_table[id]["class"]):
			slot = k
	gun_rack.append(id)
	if slot >= 0:
		fit_gun(id, slot)
	return slot

## fit a gun from the rack as FIRE 1 (0) or FIRE 2 (1); what was there goes on the rack
func fit_gun(id: String, slot: int) -> bool:
	if not id in gun_rack:
		return false
	var old: String = hardpoints()[slot]
	gun_rack.erase(id)
	var at := _weapon_insert_at(slot)
	if old != "":
		at = _weapon_index(slot)
		modules.remove_at(at)
		gun_rack.append(old)
	modules.insert(at, id)
	if launchers() > 0:
		missiles = maxi(missiles, missile_load())
	return true

func launchers() -> int:
	var n := 0
	for i in HARDPOINTS:
		if slot_group(i) == "missile":
			n += 1
	return n
func _best_launcher(key: String) -> float:
	var b := 0.0
	for i in HARDPOINTS:
		b = maxf(b, slot_missile(i, key))
	return b
## Fit a weapon on hardpoint `slot` (0 or 1); slot -1 = an empty hardpoint, else the one holding the
## same family (an upgrade), else the second. Pays the price less half the value of what it replaces.
func install_weapon(id: String, slot: int = -1) -> bool:
	if not is_weapon(id):
		return false
	var hp := hardpoints()
	if slot < 0:
		slot = target_slot(id)
	var old: String = hp[slot]
	if old == id or lock_reason(id) != "":
		return false
	var price := float(module_table[id]["price"]) - (roundf(float(module_table[old]["price"]) * 0.5) if old != "" else 0.0)
	if price > credits:
		return false
	credits -= price
	if old != "":
		if module_table[old].has("plan"):          # a captured design cannot be bought again: it goes on the rack
			gun_rack.append(old)
		var at := _weapon_index(slot)
		modules.remove_at(at)
		modules.insert(at, id)
	else:
		modules.insert(_weapon_insert_at(slot), id)
	if launchers() > 0:
		missiles = missile_load()
	return true
## the hardpoint a new weapon goes on by default: an empty one, else the one with the same family, else the second
func target_slot(id: String) -> int:
	var hp := hardpoints()
	var k := hp.find("")
	if k >= 0:
		return k
	var g: String = module_table[id]["group"]
	for j in HARDPOINTS:
		if String(module_table[hp[j]]["group"]) == g:
			return j
	return HARDPOINTS - 1
## where hardpoint `slot`'s module sits in `modules`
func _weapon_index(slot: int) -> int:
	var n := -1
	for k in modules.size():
		if is_weapon(modules[k]):
			n += 1
			if n == slot:
				return k
	return -1
func _weapon_insert_at(slot: int) -> int:
	var k := _weapon_index(slot)
	if k >= 0:
		return k
	return modules.size() if slot > 0 or _weapon_index(0) < 0 else _weapon_index(0)
## swap what the two hardpoints hold
func swap_hardpoints() -> void:
	var a := _weapon_index(0)
	var b := _weapon_index(1)
	if a >= 0 and b >= 0:
		var t: String = modules[a]
		modules[a] = modules[b]
		modules[b] = t
func damage_mj(mj: float) -> void:
	# hits are energy (MJ); armour turns some of it aside
	damage(mj / hull_mj() * 100.0)

func fitted_class(group: String) -> int:
	# class 1 is the standard kit every ship starts with (no parachute at all: class 0)
	var c := 0 if group in ["gravdrive", "chute", "deflector", "laser", "missile", "lens", "capacitor", "rv_float", "rv_mortar", "rv_net", "rv_laser", "rv_sonic"] else 1
	for id in modules:
		if module_table[id].get("group", "") == group:
			c = maxi(c, int(module_table[id]["class"]))
	return c

func trade_in(id: String) -> float:
	# half the price of whatever this replaces in the same group (weapons: on the hardpoint it goes to)
	if is_weapon(id):
		var old: String = hardpoints()[target_slot(id)]
		return roundf(float(module_table[old]["price"]) * 0.5) if old != "" else 0.0
	var g: String = module_table[id].get("group", "")
	for old in modules:
		if module_table[old].get("group", "") == g:
			return roundf(float(module_table[old]["price"]) * 0.5)
	return 0.0

func cargo_mass_t() -> float:
	var t := 0.0
	for lot in cargo:
		t += float(lot["tonnes"])
	return t

func total_mass_t() -> float:
	return dry_mass_t() + fuel_t + cargo_mass_t()

func skill(role: String) -> int:
	var i := officer(role)
	if i < 0:
		return 1
	_ensure_skills(crew[i])
	return int(crew[i]["skills"][role_skill(role)]["level"])

func ascent_fuel_t(g_ms2: float, radius_m: float) -> float:
	var dv := PE.orbital_speed(g_ms2, radius_m)
	return PE.fuel_for_delta_v(dv, RETRO_VE, total_mass_t() * 1000.0) / 1000.0

## Taking off (owner, 23 Dec: coming up from a planet takes fuel): the booster stage gives the first three
## quarters of the speed, the lander's own engines the last quarter. With too little in the tank the booster
## burns on and covers the rest, so nobody is ever stranded on the ground.
const OWN_CLIMB := 0.25
func takeoff_fuel_t(g_ms2: float, radius_m: float) -> float:
	return PE.fuel_for_delta_v(PE.orbital_speed(g_ms2, radius_m) * OWN_CLIMB, RETRO_VE, total_mass_t() * 1000.0) / 1000.0

# --- Trade ------------------------------------------------------------------

func buy_fuel(t: float) -> float:
	t = minf(t, fuel_cap_t() - fuel_t)
	t = minf(t, floorf(credits / FUEL_PRICE * 10.0) / 10.0)
	if t <= 0.0:
		return 0.0
	credits -= t * FUEL_PRICE
	fuel_t += t
	return t

func add_cargo(id: String, tonnes: float, purity: float) -> float:
	var added := minf(tonnes, cargo_cap_t() - cargo_mass_t())
	if added <= 0.0:
		return 0.0
	var lot := {"id": id, "tonnes": snappedf(added, 0.1), "purity": purity}
	# where it came from, for the Trade Depot's mineral cards: the body, and the landing site if on the rover
	if location != "":
		lot["from"] = location
		var ml := Engine.get_main_loop()
		var gs: Node = (ml as SceneTree).root.get_node_or_null("GameState") if ml is SceneTree else null
		if gs != null and gs.get("ctx") is Dictionary and gs.ctx.get("site") is Vector2:
			lot["site"] = [snappedf(gs.ctx["site"].x, 0.001), snappedf(gs.ctx["site"].y, 0.001)]
	cargo.append(lot)
	return added

func lot_value(lot: Dictionary) -> float:
	return PE.assay_value(float(lot["tonnes"]), float(lot["purity"]), float(mineral_table[lot["id"]]["price"])) * diff_sell

func sell_lot(i: int) -> float:
	if i < 0 or i >= cargo.size():
		return 0.0
	var v := lot_value(cargo[i])
	credits += v
	cargo.remove_at(i)
	return v

func held(item: String) -> float:
	var t := 0.0
	for lot in cargo:
		if lot["id"] == item:
			t += float(lot["tonnes"])
	return t

func refine_ice() -> float:
	# water ice -> electrolysis -> H2 + O2 propellant (mass is conserved)
	var made := 0.0
	var i := 0
	while i < cargo.size():
		var lot: Dictionary = cargo[i]
		var space := fuel_cap_t() - fuel_t
		if lot["id"] != "water_ice" or space <= 0.0:
			i += 1
			continue
		var water := PE.pure_mass(float(lot["tonnes"]), float(lot["purity"]))
		var use := minf(water, space)
		fuel_t += use
		made += use
		if use >= water - 0.0001:
			cargo.remove_at(i)
		else:
			lot["tonnes"] = snappedf(float(lot["tonnes"]) * (1.0 - use / water), 0.1)
			i += 1
	if made > 0.0:
		gain("craft", 3.0)
	return made

# --- Workshop: refine ore, then build parts --------------------------------------

static var _craft := {}

static func craft_data() -> Dictionary:
	if _craft.is_empty():
		_craft = Data.load_json("res://src/data/crafting.json")
	return _craft

func refine_preview(lot: Dictionary) -> Dictionary:
	var r: Dictionary = craft_data()["refine"].get(lot["id"], {})
	if r.is_empty():
		return {}
	var pure := PE.pure_mass(float(lot["tonnes"]), float(lot["purity"]))
	return {"to": r["to"], "t": snappedf(pure * float(r["yield"]), 0.01), "pure": pure, "yield": float(r["yield"]), "why": r["why"],
		"also": _parts(r.get("also", {}), pure)}

func refine_lot(i: int) -> Dictionary:
	if i < 0 or i >= cargo.size():
		return {}
	var p := refine_preview(cargo[i])
	if p.is_empty():
		return {}
	var ore_id := String(cargo[i]["id"])
	if p["to"] == "FUEL":
		var room := fuel_cap_t() - fuel_t
		if room <= 0.01:
			return {}
		var made := minf(float(p["t"]), room)
		fuel_t += made
		p["t"] = made
	else:
		materials[p["to"]] = snappedf(float(materials.get(p["to"], 0.0)) + float(p["t"]), 0.01)
		for sym in p["also"]:                       # nothing is lost: the rest goes to the LAB's tanks
			el_add(sym, float(p["also"][sym]))
	saw_reaction("refine:" + ore_id)
	var ore_t := float(cargo[i]["tonnes"])
	cargo.remove_at(i)
	gain("craft", 8.0 + 2.0 * ore_t)
	deed("refined_t", ore_t)
	return p

# --- Selling what you refine and make (owner, 24 Dec) ---------------------------------------------
## Raw ore < refined metal < finished goods: each step of work adds value. Same difficulty factor as ore.

func material_price(id: String) -> float:
	return float(craft_data()["prices"].get(id, 0.0)) * diff_sell

## sells up to t tonnes of a refined material from the workshop shelves; returns the MU earned
func sell_material(id: String, t: float) -> float:
	var have := float(materials.get(id, 0.0))
	t = clampf(t, 0.0, have)
	if t <= 0.0:
		return 0.0
	var mu := t * material_price(id)
	credits += mu
	materials[id] = snappedf(have - t, 0.01)
	if float(materials[id]) < 0.005:
		materials.erase(id)
	return mu

## a thing that can be made, from the workshop or the LAB
static func good(id: String) -> Dictionary:
	for g in craft_data()["goods"] + craft_data()["chem"]:
		if g["id"] == id:
			return g
	return {}

# --- Quality (owner, 24 Dec: "with experience the characters can make better items that sell higher").
# As in the crafting games he named: good ingredients carry over, a steady hand counts, and only a skilled
# maker reaches the top.
const BENCH_HAND := 0.6        # the workshop's machines are steady enough, never perfect
const QUALITY := ["Rough", "Good", "Fine", "Superb", "Masterwork"]
const QUALITY_AT := [0.0, 35.0, 60.0, 78.0, 93.0]      # score needed for each
const QUALITY_X := [0.7, 1.0, 1.3, 1.7, 2.3]           # what it does to the price

static func gid(key: String) -> String:
	return key.get_slice("@", 0)
static func gq(key: String) -> int:                     # (older saves have no quality: call it Good)
	return int(key.get_slice("@", 1)) if key.contains("@") else 1

## the crew member best at a skill: {i, name, level}
func best_maker(skill_name: String) -> Dictionary:
	var out := {"i": -1, "name": "The ship", "level": 1}
	for i in crew.size():
		_ensure_skills(crew[i])
		if String(crew[i].get("state", "ok")) != "ok":
			continue
		var l := int(crew[i]["skills"][skill_name]["level"])
		if int(out["i"]) < 0 or l > int(out["level"]):
			out = {"i": i, "name": String(crew[i]["name"]), "level": l}
	return out

## the best score a maker can reach: grows with their level and with the ship's Crafting tier
func score_cap(level: int) -> float:
	return minf(100.0, 45.0 + 6.0 * level + 4.0 * (track_tier("craft") - 1))

## hand: 0 to 1, how steadily it was made; tiers: the quality of what went in
func make_score(level: int, hand: float, tiers: Array) -> float:
	var inp := 0.0
	for q in tiers:
		inp += 6.0 * (int(q) - 1) / tiers.size()
	return clampf(20.0 + 45.0 * clampf(hand, 0.0, 1.0) + 5.0 * level + inp, 5.0, score_cap(level))

static func quality_of(score: float) -> int:
	var q := 0
	for k in QUALITY_AT.size():
		if score >= QUALITY_AT[k]:
			q = k
	return q

## the thing is made: its quality from the maker, the hand and the ingredients; the maker learns from it
func finish(r: Dictionary, hand: float, tiers: Array) -> Dictionary:
	var sk := String(r.get("skill", "Engineering"))
	var m := best_maker(sk)
	var score := make_score(int(m["level"]), hand, tiers)
	var q := quality_of(score)
	if r.has("material"):
		materials[r["material"]] = snappedf(float(materials.get(r["material"], 0.0)) + float(r["mass"]), 0.01)
	else:
		var key := "%s@%d" % [r["id"], q]
		goods[key] = int(goods.get(key, 0)) + 1
	var xp: float = 8.0 + 4.0 * r.get("needs", {}).size() + (6.0 if r.has("formula") else 0.0) + 4.0 * q
	if int(m["i"]) >= 0:
		skill_xp(int(m["i"]), sk, xp)
	gain("craft", 4.0 + 2.0 * q)
	last_made = {"id": r["id"], "q": q, "score": score, "cap": score_cap(int(m["level"])), "maker": m["name"], "level": m["level"], "skill": sk, "xp": xp,
		"better": int(m["i"]) >= 0 and int(crew[int(m["i"])]["skills"][sk]["level"]) > int(m["level"])}
	return last_made

## how much of a need is in store: metals in tonnes, "el:C" in tonnes, "chem:water" and "good:solar" in pieces
func have_need(k: String) -> float:
	if k.begins_with("el:"):
		return el_have(k.substr(3))
	if k.contains(":"):
		var n := 0
		for key in goods:
			if gid(key) == k.get_slice(":", 1):
				n += int(goods[key])
		return float(n)
	return float(materials.get(k, 0.0))

## take a recipe's needs out of store, the best pieces first; returns the quality of the pieces
func use_up(r: Dictionary) -> Array:
	var tiers := []
	for k in r["needs"]:
		var key := String(k)
		var amt := float(r["needs"][k])
		if key.begins_with("artefact:"):
			continue
		if key.begins_with("el:"):
			el_add(key.substr(3), -amt)
		elif key.contains(":"):
			for i in int(amt):
				for q in range(QUALITY.size() - 1, -1, -1):
					var gk := "%s@%d" % [key.get_slice(":", 1), q]
					if not goods.has(gk) and q == 1:
						gk = key.get_slice(":", 1)                 # (from an older save)
					if int(goods.get(gk, 0)) > 0:
						_take_good(gk, 1)
						tiers.append(q)
						break
		else:
			materials[key] = snappedf(float(materials[key]) - amt, 0.01)
	return tiers

func _take_good(key: String, n: int) -> void:
	goods[key] = int(goods[key]) - n
	if int(goods[key]) <= 0:
		goods.erase(key)

# --- the LAB: elements, splitting and joining ------------------------------------------------------

static func element(sym: String) -> Dictionary:
	for e in craft_data()["elements"]:
		if e["sym"] == sym:
			return e
	return {}

func el_have(sym: String) -> float:
	var e := element(sym)
	return float(materials.get(e["material"], 0.0)) if e.has("material") else float(elements.get(sym, 0.0))

func el_add(sym: String, t: float) -> void:
	var e := element(sym)
	var v := maxf(0.0, snappedf(el_have(sym) + t, 0.0001))
	if e.has("material"):
		materials[e["material"]] = v
		if v < 0.005:
			materials.erase(e["material"])
	else:
		elements[sym] = v

static func _parts(p: Dictionary, pure: float) -> Dictionary:
	var out := {}
	for sym in p:
		out[sym] = snappedf(pure * float(p[sym]), 0.001)
	return out

## elements that come up with the ore (owner, 30 Dec: "always find a few when mining"): three with every load, more often
## the ones this ore really holds and the ones the LAB is short of. Returns symbol -> tonnes, already in the tanks.
const TRACE_SHARE := 0.05
func trace_elements(ore: String, tonnes: float, rng: RandomNumberGenerator) -> Dictionary:
	var table: Dictionary = load("res://src/sim/Reactions.gd").data()["trace"]
	var w: Dictionary = (table.get(ore, table["_"]) as Dictionary).duplicate()
	for sym in ["H", "C", "N", "O", "S", "Si"]:                 # and now and then something from the rock around it
		if not w.has(sym): w[sym] = 0.5
	for sym in w:
		if el_have(sym) < 0.05: w[sym] = float(w[sym]) * 2.0
	var got := {}
	for k in 3:
		var sum := 0.0
		for sym in w: sum += float(w[sym])
		var roll := rng.randf() * sum
		for sym in w.keys():
			roll -= float(w[sym])
			if roll <= 0.0 or sym == w.keys()[-1]:
				var t := maxf(0.03, tonnes * TRACE_SHARE * rng.randf_range(0.6, 1.4)) * (0.15 if sym in ["Pt", "Nd"] else 1.0)
				got[sym] = snappedf(t, 0.001)
				el_add(sym, float(got[sym]))
				w.erase(sym)
				break
	return got

func saw_reaction(key: String) -> void:
	if not key in reacts:
		reacts.append(key)

func split_preview(lot: Dictionary) -> Dictionary:
	var r: Dictionary = craft_data()["split"].get(lot["id"], {})
	if r.is_empty():
		return {}
	var pure := PE.pure_mass(float(lot["tonnes"]), float(lot["purity"]))
	return {"pure": pure, "parts": _parts(r["parts"], pure), "why": r["why"]}

func split_lot(i: int) -> Dictionary:
	if i < 0 or i >= cargo.size():
		return {}
	var p := split_preview(cargo[i])
	if p.is_empty():
		return {}
	for sym in p["parts"]:
		el_add(sym, float(p["parts"][sym]))
	saw_reaction("split:" + String(cargo[i]["id"]))
	var ore_t := float(cargo[i]["tonnes"])
	cargo.remove_at(i)
	gain("craft", 8.0 + 2.0 * ore_t)
	deed("refined_t", ore_t)
	return p

## relative formula mass: the atomic masses added up
static func formula_mass(f: Dictionary) -> int:
	var m := 0
	for sym in f:
		m += int(element(sym)["ar"]) * int(f[sym])
	return m

## tonnes of each element that one batch takes: its share of the formula mass
static func chem_needs(c: Dictionary) -> Dictionary:
	var m := formula_mass(c["formula"])
	var out := {}
	for sym in c["formula"]:
		out[sym] = float(element(sym)["ar"]) * float(c["formula"][sym]) / m * float(c["mass"])
	return out

func chem_short(c: Dictionary) -> String:
	var needs := chem_needs(c)
	for sym in needs:
		if el_have(sym) < float(needs[sym]) - 0.00005:
			return sym
	return ""

const DISCOVERY_MU := 150.0
## join the elements into one batch; the first time it is a discovery
func make_chem(c: Dictionary, hand: float) -> Dictionary:
	if chem_short(c) != "":
		return {}
	var needs := chem_needs(c)
	for sym in needs:
		el_add(sym, -float(needs[sym]))
	var first: bool = not c["id"] in known
	var out := finish(c, hand, [])
	if first:
		known.append(c["id"])
		credits += DISCOVERY_MU
		gain("craft", 10.0)
	out["first"] = first
	return out

# --- the market: quality, and supply and demand -----------------------------------------------------

## 1 when nobody has sold any lately; each one sold takes the price down, and 20 days bring half of it back
func demand(id: String) -> float:
	return 1.0 / (1.0 + 0.1 * _glut(id))

func _glut(id: String) -> float:
	if not glut.has(id):
		return 0.0
	return float(glut[id][0]) * pow(0.5, maxf(0.0, crew_day - float(glut[id][1])) / 20.0)

func good_price(id: String, q: int = 1) -> float:
	return float(good(id).get("price", 0.0)) * QUALITY_X[q] * diff_sell * demand(id)

## what n of them fetch, sold one after another
func goods_value(key: String, n: int) -> float:
	var id := gid(key)
	var g := _glut(id)
	var mu := 0.0
	for i in n:
		mu += float(good(id).get("price", 0.0)) * QUALITY_X[gq(key)] * diff_sell / (1.0 + 0.1 * (g + i))
	return mu

func sell_good(key: String, n: int = 1) -> float:
	n = clampi(n, 0, int(goods.get(key, 0)))
	if n <= 0:
		return 0.0
	var mu := goods_value(key, n)
	glut[gid(key)] = [_glut(gid(key)) + n, crew_day]
	credits += mu
	_take_good(key, n)
	return mu

func element_price(sym: String) -> float:
	return float(element(sym).get("price", 0.0)) * diff_sell

func sell_element(sym: String, t: float) -> float:
	t = clampf(t, 0.0, el_have(sym))
	if t <= 0.0:
		return 0.0
	el_add(sym, -t)
	credits += t * element_price(sym)
	return t * element_price(sym)

## what the metals in a recipe would sell for as they are
func needs_value(r: Dictionary) -> float:
	var v := 0.0
	for k in r["needs"]:
		var key := String(k)
		if key.begins_with("artefact:"):
			continue
		if key.begins_with("el:"):
			v += float(r["needs"][k]) * element_price(key.substr(3))
		elif key.contains(":"):
			v += float(r["needs"][k]) * float(good(key.get_slice(":", 1))["price"]) * diff_sell
		else:
			v += float(r["needs"][k]) * material_price(key)
	return v

## what a lot would fetch once refined (0 = it cannot be refined, or it turns into fuel)
func refined_value(lot: Dictionary) -> float:
	var p := refine_preview(lot)
	if p.is_empty() or p["to"] == "FUEL":
		return 0.0
	var v := float(p["t"]) * material_price(String(p["to"]))
	for sym in p["also"]:
		v += float(p["also"][sym]) * element_price(sym)
	return v

func can_build(r: Dictionary, artefacts: Array) -> bool:
	for k in r["needs"]:
		if String(k).begins_with("artefact:"):
			if not String(k).substr(9) in artefacts:
				return false
		elif have_need(String(k)) < float(r["needs"][k]) - 0.0001:
			return false
	if r["gives"] in modules or r["gives"] in gun_rack:
		return false
	return true

# --- making several at once (owner, 29 Dec: "make more than 1 at a time ... use all the refined material, give a warning if it can be used
# in other things") -------------------------------------------------------------------------------------------------------

## how many could be made one after another from what is in store. Ship parts and guns: one. {n, k: the need that runs out first}
func how_many(r: Dictionary, artefacts: Array) -> Dictionary:
	if not can_build(r, artefacts):
		return {"n": 0, "k": ""}
	var gives := String(r["gives"])
	if not gives in ["goods", "missiles", "colony_kit", "repair"]:
		return {"n": 1, "k": ""}
	var out := {"n": 99, "k": ""}
	for k in r["needs"]:
		if String(k).begins_with("artefact:"):
			return {"n": 1, "k": ""}
		var n := int(floorf(have_need(String(k)) / float(r["needs"][k]) + 0.0001))
		if n < int(out["n"]):
			out = {"n": n, "k": String(k)}
	if gives == "repair":                              # no more patches than there is damage
		var patches := maxi(1, ceili((100.0 - hull) / 40.0 - 0.001))
		if patches < int(out["n"]):
			out = {"n": patches, "k": ""}
	return out

## makes up to n of them; returns how many, and what quality they came out: {n, q: {quality: how many}}
func build_many(r: Dictionary, artefacts: Array, n: int) -> Dictionary:
	var out := {"n": 0, "q": {}}
	for i in mini(n, int(how_many(r, artefacts)["n"])):
		if not build(r, artefacts):
			break
		out["n"] += 1
		if String(r["gives"]) == "goods":
			var q := int(last_made["q"])
			out["q"][q] = int(out["q"].get(q, 0)) + 1
	return out

## everything the workshop can make: ship parts, guns, goods
func all_recipes() -> Array:
	return craft_data()["build"] + gun_recipes() + craft_data()["goods"]

## the other things a recipe's materials are good for
func other_uses(r: Dictionary) -> Array:
	var out := []
	for o in all_recipes():
		if o["id"] == r["id"] or o["gives"] in modules or o["gives"] in gun_rack:
			continue
		for k in r["needs"]:
			if o["needs"].has(k):
				out.append(o)
				break
	return out

## what could be made now, and no longer could after making n of r
func used_up_for(r: Dictionary, n: int, artefacts: Array) -> Array:
	var out := []
	for o in other_uses(r):
		var g := String(o["gives"])
		if not can_build(o, artefacts) or (module_table.has(g) and lock_reason(g) != ""):
			continue
		for k in r["needs"]:
			if o["needs"].has(k) and have_need(String(k)) - n * float(r["needs"][k]) < float(o["needs"][k]) - 0.0001:
				out.append(o)
				break
	return out

func build(r: Dictionary, artefacts: Array) -> bool:
	if not can_build(r, artefacts):
		return false
	if module_table.has(String(r["gives"])) and lock_reason(String(r["gives"])) != "":
		return false
	var tiers := use_up(r)
	match String(r["gives"]):
		"repair":
			hull = minf(100.0, hull + 40.0)
		"missiles":
			missiles += 4
		"goods":
			finish(r, BENCH_HAND, tiers)
			return true
		"colony_kit":
			colony_kits += 1
			deed("built")
		_:
			var id: String = r["gives"]
			if is_weapon(id):                          # two mounts and a rack: never throw a gun away
				add_gun(id)
				gain("craft", 30.0)
				deed("built")
				return true
			var g: String = module_table[id].get("group", "")
			for old in modules.duplicate():
				if g != "" and module_table[old].get("group", "") == g:
					modules.erase(old)
			modules.append(id)
			gain("craft", 20.0)
			deed("built")
	gain("craft", 10.0)
	return true

# --- Yard and crew ----------------------------------------------------------

func install(id: String) -> bool:
	if is_weapon(id):
		return install_weapon(id)                   # weapons go on a hardpoint (two of them)
	if id in modules or not module_table.has(id) or lock_reason(id) != "":
		return false
	var price := float(module_table[id]["price"]) - trade_in(id)
	if price > credits:
		return false
	credits -= price
	var g: String = module_table[id].get("group", "")
	for old in modules.duplicate():
		if g != "" and module_table[old].get("group", "") == g:
			modules.erase(old)
	modules.append(id)
	if g == "missile":
		missiles = missile_load()
	return true

func repair_cost() -> float:
	return roundf((100.0 - hull) * 15.0 * maxf(0.5, 1.0 - 0.05 * (skill("Engineering") - 1)))

func repair() -> bool:
	var c := repair_cost()
	if c <= 0.0 or c > credits:
		return false
	credits -= c
	hull = 100.0
	return true

func train_cost(i: int, skill_name: String = "") -> float:
	var c: Dictionary = crew[i]
	_ensure_skills(c)
	var sn: String = skill_name if skill_name != "" else role_skill(c["role"])
	return 200.0 * int(c["skills"][sn]["level"])

func can_train(i: int, skill_name: String = "") -> bool:
	var c: Dictionary = crew[i]
	_ensure_skills(c)
	var sn: String = skill_name if skill_name != "" else role_skill(c["role"])
	return int(c["skills"][sn]["level"]) < max_level(c["race"], sn)

func train(i: int, skill_name: String = "") -> bool:
	# a training session at the Spaceport: 60 XP (times the race's learning rate)
	var sn: String = skill_name if skill_name != "" else role_skill(crew[i]["role"])
	var c := train_cost(i, sn)
	if c > credits or not can_train(i, sn):
		return false
	credits -= c
	skill_xp(i, sn, 60.0)
	return true

func add_xp(i: int, xp: float) -> void:
	# on-the-job experience goes to the skill of the officer's post
	if i < 0 or i >= crew.size():
		return
	skill_xp(i, role_skill(crew[i]["role"]), xp)

func xp_for(role: String, xp: float) -> void:
	add_xp(officer(role), xp)

# --- Contracts and loans ----------------------------------------------------

func accept(id: String) -> bool:
	if id in active or id in done or not contract_table.has(id):
		return false
	active.append(id)
	return true

func can_complete(id: String) -> bool:
	if not id in active:
		return false
	var c: Dictionary = contract_table[id]
	if c["type"] == "survey":
		return c["body"] in logged
	return held(c["item"]) >= float(c["tonnes"]) - 0.0001

func complete(id: String) -> bool:
	if not can_complete(id):
		return false
	var c: Dictionary = contract_table[id]
	if c["type"] == "deliver":
		var need := float(c["tonnes"])
		var i := 0
		while i < cargo.size() and need > 0.0001:
			if cargo[i]["id"] == c["item"]:
				var t := float(cargo[i]["tonnes"])
				if t <= need + 0.0001:
					need -= t
					cargo.remove_at(i)
					continue
				cargo[i]["tonnes"] = snappedf(t - need, 0.1)
				need = 0.0
			i += 1
	credits += float(c["reward"])
	active.erase(id)
	done.append(id)
	gain("science" if c["type"] == "survey" else "craft", 20.0)
	return true

func take_loan(amount: float = 5000.0) -> void:
	loan += amount
	credits += amount

func repay() -> bool:
	var due := ceilf(loan)
	if due <= 0.0 or due > credits:
		return false
	credits -= due
	loan = 0.0
	return true

func start_trip() -> void:
	trips += 1
	# restock the missile rack at the Spaceport, 60 MU a missile
	if missile_mj() > 0.0:
		var need := missile_load() - missiles
		var afford := mini(need, int(credits / 60.0))
		missiles += afford
		credits -= afford * 60.0
	if loan > 0.0:
		loan = PE.compound(loan, LOAN_RATE, 1)

func rescue_tow() -> void:
	if credits >= TOW_COST:
		credits -= TOW_COST
	else:
		loan += TOW_COST - maxf(credits, 0.0)
		credits = 0.0
	fuel_t = maxf(fuel_t, 5.0)
	star = "sol"
	location = "earth"

# --- Survey data (sold at Operations, like the old planet-survey trade) ---------

func survey_mark(id: String, step: String) -> bool:
	# true the first time this step is done for this world
	if not survey.has(id):
		survey[id] = {}
	if survey[id].has("done_" + step):
		return false
	survey[id]["done_" + step] = true
	if not survey[id].get("sold", false):
		survey[id][step] = true
	gain("science", {"scan": 15.0, "analyse": 25.0, "land": 40.0}.get(step, 10.0))
	if not survey[id].get("full", false) and survey[id].has("done_scan") and survey[id].has("done_analyse") and survey[id].has("done_land"):
		survey[id]["full"] = true
		deed("full_surveys")
	return true

func survey_tag(id: String, tag: String) -> void:
	survey_mark(id, "scan")
	survey[id]["tag"] = tag

func survey_unsold() -> Array:
	var out := []
	for id in survey:
		if not survey[id].get("sold", false):
			out.append(id)
	return out

func survey_value(id: String, b: Dictionary) -> Dictionary:
	# what Earth's Colony Office pays for this world's data
	var r: Dictionary = survey.get(id, {})
	var mu := 0.0
	var parts := []
	if r.get("scan", false): mu += 50.0; parts.append("orbit scan")
	if r.get("analyse", false): mu += 80.0; parts.append("analysis")
	if r.get("land", false): mu += 200.0; parts.append("ground survey")
	var verdict := ""
	if r.has("tag"):
		var truth := PE.is_habitable(b)
		var said: bool = r["tag"] == "habitable"
		if said == truth:
			mu += 1200.0 if truth else 50.0
			verdict = "habitable ✓" if truth else "hostile ✓"
		else:
			mu -= 300.0
			verdict = "tag wrong ✗"
	# better instruments, better data: +15% per mineral-scanner class above 1
	mu *= 1.0 + 0.15 * maxi(0, scanner_class() - 1)
	return {"mu": maxf(mu, 0.0), "parts": parts, "verdict": verdict}

# --- Outfitter: crew gear for boarding fights ----------------------------------

## buy an item for one officer; whatever it replaces is sold back at half price
func buy_gear(i: int, id: String) -> bool:
	return buy_gear_for(crew[i], id)

func buy_gear_for(c: Dictionary, id: String) -> bool:
	var it: Dictionary = Gear.item(id)
	if it.is_empty() or gear_lock_reason(id) != "":
		return false
	Gear.ensure(c)
	var slot: String = it["slot"]
	var cost: float = Gear.price(id)
	if slot == "armour_extra":
		if c["gear"]["helmet"] or credits < cost:
			return false
		credits -= cost
		c["gear"]["helmet"] = true
		return true
	if String(c["gear"][slot]) == id or credits < cost:
		return false
	var old: String = c["gear"][slot]
	credits -= cost
	if old != "":
		credits += Gear.price(old) * 0.5
	c["gear"][slot] = id
	return true

# --- found gear: the locker (owner, 22 Dec: loot, like the looter games) ------------------------------
var locker: Array = []               # item ids nobody is wearing (Gear.roll makes them)
const LOCKER_MAX := 60

## put a find in the locker; when it is full the poorest thing in it is sold to make room
func add_loot(id: String) -> void:
	if Gear.item(id).is_empty():
		return
	locker.append(id)
	if locker.size() > LOCKER_MAX:
		var worst := 0
		for k in locker.size():
			if Gear.price(String(locker[k])) < Gear.price(String(locker[worst])):
				worst = k
		sell_loot(worst)

## what a find sells for: a little of what the plain item costs new, more for rarer ones
static func loot_value(id: String) -> float:
	return maxf(20.0, roundf(Gear.price(Gear.base_id(id)) * 0.06 * (1.0 + 0.5 * Gear.rarity_of(id)) / 10.0) * 10.0)

func sell_loot(k: int) -> float:
	if k < 0 or k >= locker.size():
		return 0.0
	var mu := loot_value(String(locker[k]))
	credits += mu
	locker.remove_at(k)
	return mu

## hand the k-th thing in the locker to someone; what they had goes back in the locker
func equip_loot(c: Dictionary, k: int) -> bool:
	if k < 0 or k >= locker.size():
		return false
	var id := String(locker[k])
	Gear.ensure(c)
	var slot := String(Gear.item(id)["slot"])
	var old := String(c["gear"].get(slot, ""))
	locker.remove_at(k)
	c["gear"][slot] = id
	if old != "" and old != "stun_baton":           # everyone has a plain baton: no need to keep them
		locker.append(old)
	return true

func take_off(c: Dictionary, slot: String) -> void:
	Gear.ensure(c)
	var old := String(c["gear"].get(slot, ""))
	if old == "" or (slot == "hand" and old == "stun_baton"):
		return
	locker.append(old)
	c["gear"][slot] = "stun_baton" if slot == "hand" else ""

## who gains most from an item: [person, score now, score with it], or [] if it helps nobody
func best_for(id: String) -> Array:
	var slot := String(Gear.item(id).get("slot", ""))
	var best: Array = []
	var gain := 0.01
	for c in ([cap] if not cap.is_empty() else []) + crew:
		Gear.ensure(c)
		var now := Gear.score(String(c["gear"].get(slot, "")))
		var with := Gear.score(id)
		if with - now > gain:
			gain = with - now
			best = [c, now, with]
	return best

## how advanced the finds are: 1 at the start, up with Combat tiers and with what the place itself is worth
func loot_level(extra: int = 0) -> int:
	return clampi(track_tier("combat") + extra, 1, 8)

func buy_kit(id: String) -> bool:
	var k: Dictionary = Gear.data()["kit"].get(id, {})
	var cost: float = Gear.price(id)
	if k.is_empty() or credits < cost:
		return false
	credits -= cost
	kit[id] = int(kit.get(id, 0)) + int(k["count"])
	return true

func use_kit(id: String) -> bool:
	if int(kit.get(id, 0)) <= 0:
		return false
	kit[id] = int(kit[id]) - 1
	return true

func buy_outfit(id: String) -> bool:
	var cost: float = Gear.price(id)
	if outfit.has(id) or credits < cost or not Gear.data()["ship"].has(id):
		return false
	credits -= cost
	outfit.append(id)
	return true

# --- Experience: three tracks, three tiers (owner, 19 Dec) --------------------------------
# Crafting grows by refining and building, Combat by winning fights, Analysis by scanning and
# surveying. MU buys an upgrade; the tier says whether the yard will fit it:
#   class 1-2 anyone · class 3 needs tier 2 in its track · class 4-5 need tier 3 AND the track's licence quest.
const TRACKS := {
	"craft": {"name": "Crafting", "tiers": ["Apprentice", "Artisan", "Master"], "how": "refine ore and build parts at the workshop"},
	"combat": {"name": "Combat", "tiers": ["Recruit", "Veteran", "Ace"], "how": "win fights in space and on board"},
	"science": {"name": "Analysis", "tiers": ["Surveyor", "Analyst", "Expert"], "how": "scan contacts, scan, analyse and land on worlds"},
}
const TIER_XP := [0.0, 150.0, 450.0]
## which track each upgrade group belongs to
const GROUP_TRACK := {
	"laser": "combat", "missile": "combat", "deflector": "combat", "armour": "combat", "thruster": "combat",
	"lens": "combat", "capacitor": "combat",
	"scanner": "science", "radar": "science", "medbay": "science",
	"engine": "craft", "tank": "craft", "shield": "craft", "chute": "craft", "cargo": "craft", "gravdrive": "craft",
	"drill": "craft", "wheels": "craft", "rv_motor": "craft", "rv_susp": "craft", "rv_jets": "craft",
	"rv_float": "craft", "rv_mortar": "craft", "rv_net": "craft", "rv_laser": "craft", "rv_sonic": "craft",
}
## the licence quest that opens class 4-5 in each track
const LICENCES := {
	"combat": {"name": "Fleet combat licence", "text": "Win 3 real fights (not practice), and capture one ship by boarding it.",
		"need": {"wins": 3, "captures": 1}},
	"craft": {"name": "Shipwright's licence", "text": "Refine 20 t of ore and build 3 parts at the Spaceport workshop.",
		"need": {"refined_t": 20, "built": 3}},
	"science": {"name": "Survey Corps licence", "text": "Fully survey 5 worlds: scan from orbit, analyse, and land.",
		"need": {"full_surveys": 5}},
}
## The peaceful road (owner, 19 Dec): artefacts on far-off worlds carry the old designs. Each one
## found adds ARTEFACT_XP to its track, and two of a track's artefacts earn its licence without a fight.
const ARTEFACT_DESIGNS := {
	"vaurak_blade": "combat", "pyre_shard": "combat", "forebear_core": "combat",
	"krell_chime": "craft", "sylvari_seed": "craft", "oort_beacon": "craft",
	"aethel_lens": "science", "star_disc": "science", "first_probe": "science",
}
const ARTEFACT_XP := 100.0
const ARTEFACTS_FOR_LICENCE := 2
var test_artefacts: Array = []    # tests only: artefacts found when there is no GameState
var landed: Array = []          # worlds you have set the lander down on: from then on the computer lands it (owner, 28 Dec)
var pod: Dictionary = {}        # the cargo pod (src/sim/CargoPod.gd)
var track_xp: Dictionary = {"craft": 0.0, "combat": 0.0, "science": 0.0}
var deeds: Dictionary = {}        # counters for the licence quests
var licences: Array = []          # tracks whose licence is earned
var colony_kits: int = 0          # built at the workshop, used to found a colony (src/sim/Colonies.gd)

func found_artefacts() -> Array:
	var gs := _gs()
	if gs and gs.get("story"):
		return gs.story.artefacts
	return test_artefacts

## artefacts found that carry this track's designs
func design_count(tr: String) -> int:
	var n := 0
	for a in found_artefacts():
		if ARTEFACT_DESIGNS.get(String(a), "") == tr:
			n += 1
	return n

## experience that counts towards the tier: earned XP plus the designs from artefacts
func tier_xp(tr: String) -> float:
	return float(track_xp.get(tr, 0.0)) + ARTEFACT_XP * design_count(tr)

## a licence is earned by its quest or by finding two of the track's artefacts
func has_licence(tr: String) -> bool:
	return tr in licences or design_count(tr) >= ARTEFACTS_FOR_LICENCE

func artefact_names(tr: String) -> String:
	var names := []
	for a in ARTEFACT_DESIGNS:
		if ARTEFACT_DESIGNS[a] == tr:
			names.append(String(a).replace("_", " "))
	return ", ".join(names)

func track_tier(tr: String) -> int:
	var v := tier_xp(tr)
	var t := 1
	for k in TIER_XP.size():
		if v >= TIER_XP[k]:
			t = k + 1
	return t

func tier_name(tr: String) -> String:
	return String(TRACKS[tr]["tiers"][track_tier(tr) - 1])

## XP to the next tier, or -1 at the top
func xp_to_next(tr: String) -> float:
	var t := track_tier(tr)
	return -1.0 if t >= TIER_XP.size() else TIER_XP[t] - tier_xp(tr)

func _gs() -> Node:
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("GameState") if ml is SceneTree else null

func _tell(text: String) -> void:
	var gs := _gs()
	if gs and gs.has_method("say"):
		gs.say(text)

## add experience; Support learns quicker, Stretch slower; a better mineral scanner speeds up Analysis
func gain(tr: String, amount: float) -> void:
	if not track_xp.has(tr) or amount <= 0.0:
		return
	var k := 1.0
	var gs := _gs()
	if gs and gs.get("story"):
		k = {"support": 1.5, "core": 1.0, "stretch": 0.8}.get(String(gs.story.difficulty), 1.0)
	if tr == "science":
		k *= 1.0 + 0.15 * maxi(0, scanner_class() - 1)
	var before := track_tier(tr)
	track_xp[tr] = snappedf(float(track_xp[tr]) + amount * k, 0.1)
	if track_tier(tr) > before:
		_tell("%s experience: you are now %s (tier %d). %s" % [TRACKS[tr]["name"], tier_name(tr), track_tier(tr),
			"Class 3 upgrades are open in this track." if track_tier(tr) == 2 else ("Class 4-5 upgrades are open." if has_licence(tr) else "Class 4-5 open once you hold the %s." % LICENCES[tr]["name"])])

## count something towards the licence quests
func deed(key: String, n: float = 1.0) -> void:
	deeds[key] = float(deeds.get(key, 0.0)) + n
	for tr in LICENCES:
		if tr in licences:
			continue
		var ok := true
		for need in LICENCES[tr]["need"]:
			if float(deeds.get(need, 0.0)) < float(LICENCES[tr]["need"][need]):
				ok = false
		if ok:
			licences.append(tr)
			_tell("Quest done: %s! %s upgrades of class 4-5 %s." % [LICENCES[tr]["name"], TRACKS[tr]["name"], "are open now" if track_tier(tr) >= 3 else "open once you reach tier 3"])

## how far along a licence quest is, e.g. "wins 2/3 · captures 0/1"
func licence_progress(tr: String) -> String:
	var parts := []
	for need in LICENCES[tr]["need"]:
		var nice: String = {"refined_t": "tonnes refined", "built": "parts built", "full_surveys": "full surveys"}.get(need, need)
		parts.append("%s %d/%d" % [nice, int(minf(float(deeds.get(need, 0.0)), float(LICENCES[tr]["need"][need]))), int(LICENCES[tr]["need"][need])])
	return " · ".join(parts)

## demos, tests and the recorded clips: every tier and licence open
func unlock_all() -> void:
	for tr in TRACKS:
		track_xp[tr] = TIER_XP[TIER_XP.size() - 1]
		if not tr in licences:
			licences.append(tr)

## the tier a class of upgrade needs: 1-2 → 1, 3 → 2, 4+ → 3
static func tier_for_class(cls: int) -> int:
	return 1 if cls <= 2 else (2 if cls == 3 else 3)

## "" if this module may be fitted, else why not (shown on the Yard and hangar buttons)
func lock_reason(id: String) -> String:
	if not module_table.has(id):
		return ""
	var m: Dictionary = module_table[id]
	if id in gun_plans or id in gun_rack:
		return ""                                  # we took one apart: we know how it works
	if m.has("plan"):
		return "Needs its blueprint: board a %s ship, take her guns and bring them to Earth." % String(m["plan"]).capitalize()
	var tr: String = GROUP_TRACK.get(String(m.get("group", "")), "")
	if tr == "":
		return ""
	var cls := int(m.get("class", 1))
	var need := tier_for_class(cls)
	if track_tier(tr) < need:
		return "Needs %s tier %d (%s): %d XP more. Gain it as you %s, or from artefacts on far-off worlds." % [TRACKS[tr]["name"], need, TRACKS[tr]["tiers"][need - 1], int(ceilf(TIER_XP[need - 1] - tier_xp(tr))), TRACKS[tr]["how"]]
	if cls >= 4 and not has_licence(tr):
		return "Needs the %s: %s (%s) Or find %d artefacts with its designs (%d/%d: %s)." % [LICENCES[tr]["name"], LICENCES[tr]["text"], licence_progress(tr), ARTEFACTS_FOR_LICENCE, mini(design_count(tr), ARTEFACTS_FOR_LICENCE), ARTEFACTS_FOR_LICENCE, artefact_names(tr)]
	return ""

## personal weapons and armour (Outfitter tiers 1-8): 1-3 anyone, 4-5 Combat tier 2, 6-8 Combat tier 3 + licence
func gear_lock_reason(id: String) -> String:
	var ft := Gear.family_of(id)
	if ft.is_empty():
		return ""
	var t := int(ft[1])
	var need := 1 if t <= 3 else (2 if t <= 5 else 3)
	if track_tier("combat") < need:
		return "Needs Combat tier %d (%s)." % [need, TRACKS["combat"]["tiers"][need - 1]]
	if t >= 6 and not has_licence("combat"):
		return "Needs the %s." % LICENCES["combat"]["name"]
	return ""

# --- Squad: officers and fighters, wounds, deaths, wages (owner, 20 Dec) ------------------------
# X-COM style: everyone on board has hp, a state (ok / wounded) and a wage. The dead leave the crew
# for the memorial. The boarding fights read these; the Spaceport RECRUIT room hires more.

const HP_BASE := 100.0
const WAGE_OFFICER := 6.0           # MU a day (a crew of 8 costs about 40 MU a day)
const WAGE_FIGHTER := 4.0
const BUNKS := {"scout": 8, "skiff": 10, "vanguard": 14}   # officers + fighters; the captain has a cabin
const BLEED_OUT_S := {"support": INF, "core": 30.0, "stretch": 15.0}   # seconds a downed member can wait
const HEAL_BASE := 5.0              # HP a day in the medbay, before the Medicine officer helps
var memorial: Array = []            # {name, race, role, day, cause}
var crew_day := 0.0                 # the day wages and healing were last worked out

func bunks() -> int:
	return int(BUNKS.get(hull_id, 8))

## a new career: three marines join the five officers
func add_starting_fighters() -> void:
	# the security crew, with painted faces fighter_human_0..2 (face_for picks them for human fighters)
	for f in [["Ama Okafor", "f", 3], ["Jonas Brandt", "m", 2], ["Kai Tanaka", "x", 2]]:
		crew.append(make_fighter(f[0], "terran", 0, f[2], f[1]))

## everyone without a weapon of their own gets a basic one, once (new careers, new hires and older saves)
func arm_crew() -> void:
	if not cap.is_empty():
		cap["role"] = String(cap.get("role", "captain"))
		Gear.arm_starter(cap, 0)
	var k := 0
	for c in crew:
		Gear.arm_starter(c, k)
		if String(c.get("role", "")) == "Fighter":
			k += 1

func make_fighter(nm: String, race: String, portrait: int, combat_lv: int, sex: String = "") -> Dictionary:
	var o := make_officer(nm, race, portrait, "Fighter", sex)
	o["skills"]["Combat"]["level"] = combat_lv
	o["level"] = combat_lv
	o["wage"] = WAGE_FIGHTER
	return o

## who can be sent into a fight: everyone not in the medbay
func deployable() -> Array:
	var out := []
	for i in crew.size():
		_ensure_skills(crew[i])
		if String(crew[i]["state"]) == "ok":
			out.append(i)
	return out

func wages_per_day() -> float:
	var w := 0.0
	for c in crew:
		w += float(c.get("wage", 0.0))
	return w

## HP healed a day: 5 + 2 × the Medicine officer's level, ×1.5 with a medbay fitted, ×0.6 on Stretch
func heal_rate(tier: String = "core") -> float:
	var r := HEAL_BASE + 2.0 * float(skill("Medicine"))
	if "medbay" in outfit or "medbay" in modules:
		r *= 1.5
	if tier == "stretch":
		r *= 0.6
	return r

## hurt in a fight: to the medbay until healed (recover_days = HP missing ÷ heal rate)
func wound(i: int, hp_left: float, tier: String = "core") -> void:
	if i < 0 or i >= crew.size():
		return
	var c: Dictionary = crew[i]
	_ensure_skills(c)
	c["hp"] = clampf(hp_left, 1.0, float(c["hp_max"]))
	c["state"] = "wounded"
	c["recover_days"] = snappedf((float(c["hp_max"]) - float(c["hp"])) / heal_rate(tier), 0.1)

## killed: off the crew and onto the memorial; a post they held passes to the best of the rest
func kill(i: int, cause: String = "", day: float = -1.0) -> void:
	if i < 0 or i >= crew.size():
		return
	var c: Dictionary = crew[i]
	memorial.append({"name": c["name"], "race": c.get("race", "terran"), "role": c["role"], "day": day if day >= 0.0 else crew_day, "cause": cause})
	var post := String(c["role"])
	crew.remove_at(i)
	if post in ROLES:
		fill_post(post)

## the best ok member who is not already an officer takes the post, with their own skill
func fill_post(post: String) -> int:
	var best := -1
	var top := -1.0
	for j in crew.size():
		_ensure_skills(crew[j])
		if String(crew[j]["role"]) in ROLES:
			continue
		# the highest skill for the post wins; someone fit for duty beats someone in the medbay
		var score := float(crew[j]["skills"][post]["level"]) * 10.0 + (1.0 if String(crew[j]["state"]) == "ok" else 0.0)
		if score > top:
			top = score
			best = j
	if best >= 0:
		crew[best]["role"] = post
		_sync(best)
	return best

## a crew member went down in a fight: Support evacuates everyone wounded; Core and Stretch lose
## those who bled out before anyone reached them (BLEED_OUT_S)
func downed(i: int, bled_out: bool, tier: String = "core", cause: String = "", day: float = -1.0) -> String:
	if tier == "support" or not bled_out:
		wound(i, 1.0, tier)
		return "wounded"
	kill(i, cause, day)
	return "dead"

## days pass (worked out lazily, from the last time): the medbay heals, wages are paid
func crew_tick(day: float, tier: String = "core") -> Dictionary:
	if crew_day < 0.0:
		crew_day = day
	var dt := day - crew_day
	if dt <= 0.0:
		crew_day = maxf(crew_day, day)
		return {"days": 0.0, "paid": 0.0, "healed": []}
	var healed := []
	for c in crew:
		_ensure_skills(c)
		if String(c["state"]) == "wounded":
			c["recover_days"] = maxf(0.0, float(c["recover_days"]) - dt)
			c["hp"] = minf(float(c["hp_max"]), float(c["hp"]) + heal_rate(tier) * dt)
			if float(c["recover_days"]) <= 0.0:
				c["state"] = "ok"
				c["hp"] = float(c["hp_max"])
				healed.append(String(c["name"]))
	# the captain is not in crew (no bunk, no wage) but can be hurt in a boarding: the medbay heals them too
	if not cap.is_empty() and String(cap.get("state", "ok")) == "wounded":
		var hpm := float(cap.get("hp_max", HP_BASE))
		var hp := float(cap.get("hp", 1.0))
		if not cap.has("recover_days"):
			cap["recover_days"] = (hpm - hp) / heal_rate(tier)
		cap["recover_days"] = maxf(0.0, float(cap["recover_days"]) - dt)
		cap["hp"] = minf(hpm, hp + heal_rate(tier) * dt)
		if float(cap["recover_days"]) <= 0.0:
			cap["state"] = "ok"
			cap["hp"] = hpm
			healed.append(captain)
	var paid := wages_per_day() * dt
	credits -= paid
	crew_day = day
	return {"days": dt, "paid": paid, "healed": healed}

# --- Recruit pool (Spaceport RECRUIT room) ----------------------------------------------------
# 3-6 people wait at the Spaceport. The list is new every 30 days. Who turns up depends on which
# races are friendly and how far Sol's frontier reaches; each has a hire fee and a daily wage.

var pool: Array = []
var pool_day := -999.0
const POOL_DAYS := 30.0
const FIRST := ["Ari", "Bex", "Cato", "Dara", "Eli", "Fen", "Gus", "Hana", "Ivo", "Jai", "Kai", "Lior", "Mae", "Noor", "Oren", "Pia", "Quin", "Rhea", "Sol", "Tam", "Uma", "Vik", "Wren", "Yara", "Zed"]
const LAST := ["Ash", "Brook", "Crane", "Dale", "Eck", "Frost", "Gale", "Hale", "Imre", "Jory", "Kade", "Lune", "Marsh", "North", "Orr", "Pike", "Quay", "Reyes", "Stone", "Thorne", "Vale", "Wynn"]

## races that send recruits: always humans; a race once you are on good terms (standing 20+), more if allied
func recruit_races(standing: Dictionary, allied: Array) -> Array:
	var out := ["terran", "terran"]
	for r in ["krellid", "sylvari", "vaurak", "aethel", "oort"]:
		var sd := float(standing.get(r, 0.0))
		if r in allied:
			out += [r, r]
		elif sd >= 20.0:
			out.append(r)
	return out

func refresh_pool(day: float, standing: Dictionary, allied: Array, seed_k: int = 0) -> bool:
	if not pool.is_empty() and day - pool_day < POOL_DAYS:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pool%d_%d" % [int(day / POOL_DAYS), seed_k])
	var races := recruit_races(standing, allied)
	pool.clear()
	var n := rng.randi_range(3, 6)
	for k in n:
		var race: String = races[rng.randi() % races.size()]
		var nm: String = "%s %s" % [FIRST[rng.randi() % FIRST.size()], LAST[rng.randi() % LAST.size()]]
		var officer_kind := k == 0 or rng.randf() < 0.3
		var sx: String = SEXES[rng.randi() % 3]
		var m: Dictionary
		if officer_kind:
			var post: String = ROLES[rng.randi() % ROLES.size()]
			m = make_officer(nm, race, rng.randi() % 6, "Fighter", sx)
			m["skills"][post]["level"] = 1
			m["offer"] = post            # an officer recruit: can fill an empty post
			m["wage"] = WAGE_OFFICER
		else:
			m = make_fighter(nm, race, rng.randi() % 6, 1, sx)
		m["fee"] = 400.0 if officer_kind else 250.0
		pool.append(m)
	pool_day = day
	return true

## why someone cannot be hired now ("" if they can)
func hire_block(k: int) -> String:
	if k < 0 or k >= pool.size():
		return "Nobody there."
	if crew.size() >= bunks():
		return "No free bunk: %d of %d are taken." % [crew.size(), bunks()]
	if float(pool[k]["fee"]) > credits:
		return "The hire fee is %d MU; you have %d MU." % [int(pool[k]["fee"]), int(credits)]
	return ""

## Making room (audit P6: on day 0 all 8 bunks are full): your weakest fit fighter can be let go,
## paid off with a week's wages, so a recruit can take their bunk. Officers are never let go this way.
const PAYOFF_DAYS := 7.0
func weakest_fighter() -> int:
	var best := -1
	for i in crew.size():
		var c: Dictionary = crew[i]
		if String(c.get("role", "")) != "Fighter" or String(c.get("state", "ok")) != "ok":
			continue
		if best < 0 or int(c.get("level", 1)) < int(crew[best].get("level", 1)):
			best = i
	return best

func payoff(i: int) -> float:
	return PAYOFF_DAYS * float(crew[i].get("wage", WAGE_FIGHTER))

## why a swap (let the weakest fighter go, hire recruit k) cannot happen now ("" if it can)
func swap_block(k: int) -> String:
	if k < 0 or k >= pool.size():
		return "Nobody there."
	if crew.size() < bunks():
		return "There is a free bunk: just hire."
	var w := weakest_fighter()
	if w < 0:
		return "Every bunk holds an officer or someone in the medbay: no fighter to let go."
	var cost: float = float(pool[k]["fee"]) + payoff(w)
	if cost > credits:
		return "Hire fee %d + pay-off %d = %d MU; you have %d MU." % [int(pool[k]["fee"]), int(payoff(w)), int(cost), int(credits)]
	return ""

## let the weakest fighter go (a week's pay) and hire recruit k into their bunk
func hire_swap(k: int, day: float) -> Dictionary:
	if swap_block(k) != "":
		return {}
	var w := weakest_fighter()
	var gone: Dictionary = crew[w]
	credits -= payoff(w)
	crew.remove_at(w)
	var m := hire(k, day)
	m["replaced"] = String(gone["name"])
	return m

## hire from the pool: pays the fee; an officer recruit takes their post if it is empty
func hire(k: int, day: float) -> Dictionary:
	if hire_block(k) != "":
		return {}
	var m: Dictionary = pool[k]
	pool.remove_at(k)
	credits -= float(m["fee"])
	var post := String(m.get("offer", ""))
	m.erase("fee")
	m.erase("offer")
	m["hired_day"] = day
	m["role"] = post if post != "" and officer(post) < 0 else "Fighter"
	crew.append(m)
	_sync(crew.size() - 1)
	Gear.arm_starter(m, crew.size())
	return m

## posts with nobody in them (after a death with no one to step up)
func empty_posts() -> Array:
	var out := []
	for r in ROLES:
		if officer(r) < 0:
			out.append(r)
	return out

# --- Save -------------------------------------------------------------------

const SAVE_KEYS := ["credits", "fuel_t", "hull", "modules", "cargo", "crew", "location",
		"logged", "active", "done", "loan", "trips", "missiles", "captain", "cap", "star", "survey", "materials", "goods", "elements", "known", "glut", "dest", "gun_finds", "gun_plans", "gun_rack", "kit", "locker", "outfit", "hull_id", "impound", "track_xp", "deeds", "licences", "colony_kits", "memorial", "crew_day", "pool", "pool_day", "landed", "pod", "supply", "reacts"]

func to_dict() -> Dictionary:
	var d := {}
	for k in SAVE_KEYS:
		d[k] = get(k)
	return JSON.parse_string(JSON.stringify(d))

func from_dict(d: Dictionary) -> void:
	for k in SAVE_KEYS:
		if d.has(k):
			set(k, d[k])
	if captain.strip_edges().to_lower() in ["captain", ""]:
		captain = "Ada Rowe"                          # old saves kept the title as the name ("Captain Captain")
	if not d.has("track_xp") and d.has("credits"):
		# a save from before experience: start every track at tier 2 so nothing already open is taken away
		track_xp = {"craft": TIER_XP[1], "combat": TIER_XP[1], "science": TIER_XP[1]}
	for tr in TRACKS:
		track_xp[tr] = float(track_xp.get(tr, 0.0))
	if not d.has("landed"):
		for id in survey:                              # an older save: the worlds its rover has been out on
			if bool((survey[id] as Dictionary).get("done_land", survey[id].get("land", false))):
				landed.append(id)
	trips = int(trips)
	crew_day = float(crew_day) if d.has("crew_day") else -1.0     # an older save: start the wage clock on load
	colony_kits = int(colony_kits)
	for i in crew.size():
		_ensure_skills(crew[i])
		for r in ROLES:
			crew[i]["skills"][r]["level"] = int(crew[i]["skills"][r]["level"])
		_sync(i)
	arm_crew()
