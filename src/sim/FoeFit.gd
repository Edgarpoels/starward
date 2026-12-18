## Enemy ships fit upgrades as the game goes on (owner, 18 Dec), and every ship obeys a = F ÷ m.
##
## Each contact's push and turn in contacts.json are taken as its stock handling. From them we get its
## thruster force (F = a × m) and turning effect. Upgrades then change force, mass, hull, shields and
## guns, and push and turn are worked out again from F ÷ m, so armour really makes a ship sluggish.
##
## Threat level 0–5: one level per 60 days and one per 3 clues; Support −1, Stretch +1.
extends RefCounted

const DAYS_PER_LEVEL := 60.0
const CLUES_PER_LEVEL := 3
const MAX_LEVEL := 5
const DIFF_SHIFT := {"support": -1, "core": 0, "stretch": 1}
## Ships that were already the hardest of their era grow their hull, shields and guns more slowly (owner, 18 Dec:
## at threat 5 the Vaurak toll cruiser beat a well-fitted ship; it should stay a hard fight, not a wall).
const SOFT := {"vaurak_middle": 0.7, "vaurak_late": 0.75}

static func level(story) -> int:
	if story == null:
		return 0
	var lv := int(float(story.day) / DAYS_PER_LEVEL) + int((story.clues as Array).size() / CLUES_PER_LEVEL)
	lv += int(DIFF_SHIFT.get(String(story.difficulty), 0))
	return clampi(lv, 0, MAX_LEVEL)

## A fitted copy of contact c at threat level lv. Adds c["fit"] (what was fitted) and c["thrust_kn"].
static func fit(c0: Dictionary, lv: int) -> Dictionary:
	var c := c0.duplicate(true)
	var m0 := float(c["mass_t"])
	var f0 := float(c["accel"]) * m0                 # stock thruster force, t·m/s² = kN
	var thr := 1.0 + 0.12 * lv                       # thruster force
	var arm := 1.0 + 0.06 * lv                       # armour mass
	var m := m0 * arm
	c["mass_t"] = m
	c["thrust_kn"] = f0 * thr
	c["accel"] = f0 * thr / m                        # a = F ÷ m
	c["turn_dps"] = float(c["turn_dps"]) * thr / arm # torque up with the thrusters, inertia up with the mass
	c["top_speed"] = float(c["top_speed"]) * (1.0 + 0.05 * lv)
	var soft := float(SOFT.get(String(c.get("id", "")), 1.0))
	c["hull_mj"] = float(c["hull_mj"]) * (1.0 + 0.12 * lv * soft)
	var sh := float(c["shield_mj"])
	if sh <= 0.0 and lv >= 3:
		sh = 10.0 * lv                               # an unshielded hull buys a small shield late on
		c["shield_mw"] = maxf(float(c.get("shield_mw", 0.0)), 2.0)
	c["shield_mj"] = sh * (1.0 + 0.12 * lv * soft)
	c["shield_mw"] = float(c.get("shield_mw", 0.0)) * (1.0 + 0.12 * lv * soft)
	var gun := 1.0 + 0.10 * lv * soft
	var w: Dictionary = c.get("weapon", {})
	if w.has("mw"):
		w["mw"] = float(w["mw"]) * gun
	if w.has("mj"):
		w["mj"] = float(w["mj"]) * gun
	c["weapon"] = w
	if c.has("laser_mw"):
		c["laser_mw"] = float(c["laser_mw"]) * gun
	if c.has("missile_mj"):
		c["missile_mj"] = float(c["missile_mj"]) * gun
	var extra := (1 if lv >= 2 else 0) + (1 if lv >= 4 else 0)
	if int(c.get("missiles", 0)) > 0 or lv >= 4:
		c["missiles"] = int(c.get("missiles", 0)) + extra
	c["fit"] = {"level": lv, "thrusters": thr, "armour_t": m - m0, "shields": 1.0 + 0.12 * lv, "guns": gun, "extra_missiles": extra}
	return c

## One line for the Science scan: what they have fitted.
static func describe(c: Dictionary) -> String:
	var f: Dictionary = c.get("fit", {})
	if f.is_empty() or int(f["level"]) == 0:
		return "Stock fit: no upgrades."
	return "Upgraded (threat %d): thrusters +%d%%, +%d t armour, shields +%d%%, guns +%d%%%s." % [int(f["level"]),
		int(round((float(f["thrusters"]) - 1.0) * 100.0)), int(round(float(f["armour_t"]))), int(round((float(f["shields"]) - 1.0) * 100.0)),
		int(round((float(f["guns"]) - 1.0) * 100.0)), (", +%d missiles" % int(f["extra_missiles"])) if int(f["extra_missiles"]) > 0 else ""]
