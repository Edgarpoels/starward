extends RefCounted
## Mending the hull between fights with the metal you mined (owner, 23 Dec). Rough plates, welded on in space:
## no yard and no MU, but only about half as good per tonne as the Workshop's proper hull patch.
## Ore in the hold is smelted on the spot by the Workshop's own rule (pure mass × yield); refined metal is used as it is.
## Metal promised to a contract you have accepted is never touched.

const PCT_PER_T := {"iron": 15.0, "steel": 20.0, "titanium": 30.0}      # hull % one tonne of metal mends
const ORDER := ["iron", "steel", "titanium"]                            # the cheapest metal goes on first

## the engineer wastes less: 5 % more from each tonne for every level above 1
static func skill_x(s) -> float:
	return 1.0 + 0.05 * float(maxi(0, int(s.skill("Engineering")) - 1))

static func _promised(s) -> Dictionary:
	var out := {}
	for id in s.active:
		var c: Dictionary = s.contract_table.get(id, {})
		if c.has("item"):
			out[String(c["item"])] = true
	return out

## what there is aboard: [{lot (index in the hold) or -1, metal, ore, ore_t, t (tonnes of metal)}], cheapest first
static func stock(s) -> Array:
	var out := []
	var keep := _promised(s)
	for metal in ORDER:
		for i in s.cargo.size():
			var lot: Dictionary = s.cargo[i]
			if keep.has(String(lot["id"])):
				continue
			var p: Dictionary = s.refine_preview(lot)
			if String(p.get("to", "")) == metal and float(p["t"]) > 0.0:
				out.append({"lot": i, "metal": metal, "ore": String(lot["id"]), "ore_t": float(lot["tonnes"]), "t": float(p["t"])})
		if float(s.materials.get(metal, 0.0)) > 0.0:
			out.append({"lot": -1, "metal": metal, "ore": "", "ore_t": 0.0, "t": float(s.materials[metal])})
	return out

## {pct (hull mended), need (hull missing), uses: [{…stock row, use_t, pct}]}
static func plan(s) -> Dictionary:
	var need := maxf(0.0, 100.0 - float(s.hull))
	var left := need
	var uses := []
	for r in stock(s):
		if left < 0.05:
			break
		var per: float = float(PCT_PER_T[r["metal"]]) * skill_x(s)
		var t := minf(float(r["t"]), left / per)
		var u: Dictionary = r.duplicate()
		u["use_t"] = t
		u["pct"] = t * per
		left -= t * per
		uses.append(u)
	return {"pct": need - left, "need": need, "uses": uses}

static func can(s) -> bool:
	return float(s.hull) < 99.5 and float(plan(s)["pct"]) >= 0.5

## do it: the metal goes, the hull comes back. Returns the plan carried out.
static func mend(s) -> Dictionary:
	var p := plan(s)
	var gone := []
	for u in p["uses"]:
		if int(u["lot"]) < 0:
			s.materials[u["metal"]] = maxf(0.0, snappedf(float(s.materials[u["metal"]]) - float(u["use_t"]), 0.01))
			continue
		var lot: Dictionary = s.cargo[int(u["lot"])]
		lot["tonnes"] = snappedf(float(lot["tonnes"]) * (1.0 - float(u["use_t"]) / float(u["t"])), 0.1)
		if float(lot["tonnes"]) < 0.05:
			gone.append(int(u["lot"]))
	gone.sort()
	gone.reverse()
	for i in gone:
		s.cargo.remove_at(i)
	s.hull = minf(100.0, float(s.hull) + float(p["pct"]))
	if float(p["pct"]) > 0.0:
		s.xp_for("Engineering", 4.0 + 0.2 * float(p["pct"]))
	return p

## the button: what it gives
static func label(s) -> String:
	return "Mend hull with mined metal: +%d%%" % roundi(float(plan(s)["pct"]))

## said afterwards, with the sum
static func said(s, p: Dictionary, tier: String) -> String:
	var bits := []
	for u in p["uses"]:
		var name := String(u["metal"])
		if tier == "support":
			bits.append("%.1f t of %s" % [u["use_t"], name])
		else:
			bits.append("%.2f t of %s × %.0f%% a tonne = %.0f%%" % [u["use_t"], name, float(PCT_PER_T[u["metal"]]) * skill_x(s), u["pct"]])
	return "Engineering welds on plates of mined metal: %s. Hull %d%%." % [", ".join(bits), roundi(float(s.hull))]

## the [?] card: where the numbers come from
static func card(s, tier: String) -> Array:
	var p := plan(s)
	var out := ["Hull %d%%: %d%% to mend." % [roundi(float(s.hull)), roundi(float(p["need"]))],
		"One tonne mends: iron %d%%, steel %d%%, titanium %d%% (your engineer: × %.2f)." % [PCT_PER_T["iron"], PCT_PER_T["steel"], PCT_PER_T["titanium"], skill_x(s)]]
	for u in p["uses"]:
		if int(u["lot"]) >= 0 and tier != "support":
			out.append("%.1f t of %s ore smelts to %.2f t of %s; %.2f t is used." % [u["ore_t"], String(u["ore"]).replace("_", " "), u["t"], u["metal"], u["use_t"]])
		else:
			out.append("%s: %.2f t used, +%d%%." % [String(u["metal"]).capitalize(), u["use_t"], roundi(float(u["pct"]))])
	if tier == "stretch" and not (p["uses"] as Array).is_empty():
		var u0: Dictionary = p["uses"][0]
		out.append("Tonnes needed = damage ÷ (%% a tonne × skill): e.g. %.1f ÷ (%.0f × %.2f) = %.2f t." % [u0["pct"], PCT_PER_T[u0["metal"]], skill_x(s), u0["use_t"]])
	if (p["uses"] as Array).is_empty():
		out.append("No metal aboard. Mine iron oxide, nickel-iron or ilmenite.")
	out.append("The Workshop's hull patch gets more from each tonne, and metal for an accepted contract is left alone.")
	return out
