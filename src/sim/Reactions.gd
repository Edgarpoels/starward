extends RefCounted
## What is happening to the atoms (src/data/reactions.json): in the refinery, on the workshop bench and in the LAB.

const Data = preload("res://src/sim/Data.gd")
static var _d := {}

static func data() -> Dictionary:
	if _d.is_empty():
		_d = Data.load_json("res://src/data/reactions.json")
	return _d

## key: "refine:iron_oxide" or "split:water_ice"
static func of(key: String) -> Dictionary:
	return data().get(key.get_slice(":", 0), {}).get(key.get_slice(":", 1), {})

static func keys() -> Array:
	var out: Array = []
	for g in ["refine", "split"]:
		for id in data()[g]:
			if String(data()[g][id]["eq"]) != "" and not (g == "split" and data()["refine"].get(id, {}).get("eq", "") == data()[g][id]["eq"]):
				out.append("%s:%s" % [g, id])
	return out

## the atoms on one side, counted: symbol -> number
static func atoms(side: Array) -> Dictionary:
	var out := {}
	for sp in side:
		for sym in sp[1]:
			out[sym] = int(out.get(sym, 0)) + int(sp[0]) * int(sp[1][sym])
	return out

static func balanced(r: Dictionary) -> bool:
	return String(r.get("eq", "")) == "" or atoms(r["left"]) == atoms(r["right"])

## the reaction that made a refined material: "" if none did
static func maker(material: String, refine: Dictionary) -> String:
	for ore in refine:
		if String(refine[ore]["to"]) == material:
			return "refine:" + String(ore)
	return ""

## what the bench does with the atoms, for a recipe's needs: a build joins parts, it does not make new substances
static func bench(needs: Dictionary) -> String:
	var keys := needs.keys()
	if keys.any(func(k): return String(k).begins_with("chem:")):
		return "Mixing: each substance keeps its own molecules. Mixing is a physical change."
	if needs.has("sulfuric_acid"):
		return "The acid is the chemical part: it gives up hydrogen ions (H⁺), which is why it reacts with metals."
	if needs.has("glass") and keys.size() > 1:
		return "Metal and glass held together. No new substance: a physical change. Metal atoms share their electrons, so it bends; glass cannot, so it cracks."
	if keys.size() > 1:
		return "Welding: the metals melt at the join and their atoms mix. No new substance: a physical change."
	return "Cut and shaped: the same atoms in a new shape. A physical change."
