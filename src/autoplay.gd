extends Node
## Test pilot (run with  -- --autoplay): plays a whole career through the real
## screens and prints what happens, so bugs and balance problems show up.
## Landing mini-games are skipped (it drives the rover straight to ruins and
## life); fights use the same autopilot as the recorded demos.

const SL = preload("res://src/scenes/SurfaceLife.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")

var ROUTE := [
	# Sol neighbourhood, then through the Flux to the Spur, out to Perseus,
	# back and down the Rootway to Sagittarius, the Clan Gate, Scutum, the Core.
	"wolf359", "tau_ceti", "sol",
	"vessa", "krell_prime", "old_lantern", "kessi", "shardgate",
	"prism", "lumen", "archive", "lumen", "prism",
	"shardgate", "greenway",
	"sylvan", "verdant", "ashroot", "carina_eta", "tollmark",
	"clanhold", "ironmaw", "embersea", "scorch", "lastgate",
	"coreward", "swarmnest", "kindling"]

var main
var leg := 0
var wait := 0.0
var steps := 0
var last_scene := ""
var visited: Dictionary = {}
var did: Dictionary = {}
var explore := "--explore" in OS.get_cmdline_user_args()   # also survey, land, catalogue, craft
var scan_q: Array = []          # bodies still to survey at this star
var lands := 0                  # rover visits to ordinary worlds
var detours := 0
var rv := {}                    # rover visit state
var stats_rover: Array = []     # one row per rover visit, for the balance report

func _ready() -> void:
	main = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.toast.connect(func(tx): print("  say: ", tx))

func _process(delta: float) -> void:
	wait -= delta
	var cur = main.current
	if cur == null:
		return
	var nm := String(cur.name)
	if nm != last_scene:
		last_scene = nm
		wait = 0.4
		_status("→ " + nm)
	if wait > 0.0:
		return
	if main.history and main.history.visible:   # a history scene is showing: read it, then close
		print("  history: ", main.history.title)
		main.history.close()
		wait = 0.25
		return
	steps += 1
	if steps > 40000:
		_status("STOP: too many steps")
		get_tree().quit()
		return
	wait = 0.25
	match nm:
		"Title":
			var lvl := "core"
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--diff="):
					lvl = a.substr(7)
			print("difficulty: ", lvl)
			cur._start(lvl)
		"Intro": cur._done()
		"CrewCreate":
			cur._random_all()
			cur._launch()
		"StarportDeck": _deck(cur)
		"SpaceFlight": GameState.goto("StarMap")
		"StarMap": _map(cur)
		"Encounter": _encounter(cur)
		"OrbitalScan": _orbit(cur)
		"RoverSurface": _rover(cur)
		"Ending":
			_status("ENDING " + String(cur.kind))
			get_tree().quit()

func _summary() -> void:
	if not stats_rover.is_empty():
		var by := {}
		for r in stats_rover:
			var k := String(r["cls"])
			if not by.has(k):
				by[k] = [0, 0.0, 0.0, 0]
			by[k][0] += 1
			by[k][1] += float(r["t"])
			by[k][2] += float(r["dist"])
			by[k][3] += int(r["mined"])
		for k in by:
			print("SUMMARY rover %s: %d visits, avg %.0f s, avg %.0f m driven, %d deposits mined" % [k, by[k][0], by[k][1] / by[k][0], by[k][2] / by[k][0], by[k][3]])
	var st = GameState.story
	var s = GameState.ship
	if st == null:
		return
	var done := []
	var open := []
	for id in st.quests:
		(done if st.quests[id]["state"] == "done" else open).append(id)
	print("SUMMARY quests done %d %s" % [done.size(), str(done)])
	print("SUMMARY quests open %d %s" % [open.size(), str(open)])
	print("SUMMARY bestiary %d, artefacts %s, history seen %s" % [st.bestiary.size(), str(st.artefacts), str(st.history_seen)])
	print("SUMMARY surveyed %d worlds, mail %d, counts %s" % [s.survey.size(), st.mail.size(), str(st.counts)])
	print("SUMMARY modules %s, materials %s" % [str(s.modules), str(s.materials)])

func _status(tag: String) -> void:
	if tag.begins_with("STOP") or tag.begins_with("ENDING"):
		_summary()
	var s = GameState.ship
	var st = GameState.story
	if st == null:
		print("AUTO ", tag)
		return
	print("AUTO %-14s day %5.1f  star %-12s fuel %5.1f  MU %7d  hull %3d  clues %d  flares %d  samples %d  langs %s" % [
		tag, st.day, s.star, s.fuel_t, int(s.credits), int(s.hull), st.clues.size(), st.flares_scanned.size(), st.samples.size(),
		_langs()])

func _langs() -> String:
	var st = GameState.story
	var out := ""
	for r in ["krellid", "sylvari", "vaurak", "aethel", "oort"]:
		out += "%s%d " % [r.substr(0, 2), int(st.understands(r) * 100.0)]
	return out

func _deck(cur) -> void:
	var s = GameState.ship
	if s.hull < 70.0:
		did.erase("deck%d" % leg)                # towed home on the same leg again: mend her again
	if not did.has("deck%d" % leg):
		did["deck%d" % leg] = true
		if explore:
			var got: float = cur.sell_survey()
			if got != 0.0:
				_status("sold survey data %d MU" % int(got))
			var i := 0
			while i < s.cargo.size():
				var r: Dictionary = s.refine_lot(i)
				if r.is_empty():
					i += 1
				else:
					print("  refined → %.2f t %s" % [float(r["t"]), r["to"]])
			for r in s.craft_data()["build"]:
				if s.build(r, GameState.story.artefacts):
					GameState.story.note("crafted")
					_status("built " + String(r["id"]))
			print("  materials ", s.materials)
		cur._open("ops")
		cur._open("crew")
		if s.hull < 100.0:
			s.repair()
		# weapons and shields come before training: the Core is guarded (found 16 Dec, the pilot used to
		# reach the Pyre flagship with a starter laser)
		for m in [["laser_2", 3600.0], ["deflector_1", 3000.0], ["laser_3", 7000.0], ["deflector_2", 6000.0], ["laser_4", 13000.0], ["deflector_3", 12000.0], ["deflector_4", 23000.0], ["laser_5", 25000.0], ["deflector_5", 41000.0]]:
			if s.credits > float(m[1]) and _better(s, m[0]) and s.install(m[0]):
				_status("bought " + m[0])
		# train the comms officer and the navigator while money allows
		for k in 3:
			for role in ["Communications", "Navigation", "Science"]:
				var i: int = s.officer(role)
				if s.credits > (5000.0 if role == "Communications" else 22000.0) + s.train_cost(i):      # languages open the Clan road, so the linguist trains first      # keep a fuel reserve
					s.train(i)
		if s.hull < 100.0:
			s.repair()
		# boarding gear, like a careful captain: guns and armour once the money allows
		for i in s.crew.size():
			for g in [["sidearm", 22000.0], ["armour_1", 24000.0], ["suit_1", 26000.0]]:      # keep a fuel reserve for the trip back to the Core
				if s.credits > float(g[1]) and s.buy_gear(i, g[0]):
					_status("outfitted %s: %s" % [String(s.crew[i]["name"]).split(" ")[0], g[0]])
		if int(s.kit.get("medkit", 0)) < 3 and s.credits > 5000.0:
			s.buy_kit("medkit")
		if s.laser_mw() <= 0.0 and s.credits > 2500.0:
			for m in ["laser_1"]:
				if s.install(m):
					_status("bought " + m)
		s.buy_fuel(s.fuel_cap_t() - s.fuel_t)
		_status("deck: trained, repaired, fuelled")
		return
	s.start_trip()
	GameState.goto("StarMap")

func _map(cur) -> void:
	var s = GameState.ship
	var st = GameState.story
	var here: String = s.star
	var ch = cur.chart
	if not cur.pending.is_empty():      # a contact on long-range sensors: go and meet it
		GameState.ctx = cur.pending
		cur.pending = {}
		_status("meets a contact on arrival")
		GameState.goto("Encounter")
		return
	if leg >= ROUTE.size():
		_status("STOP: route done without an ending")
		get_tree().quit()
		return
	# things to do here first
	if not visited.has(here):
		visited[here] = true
		if explore:
			scan_q = []
			for b in GameState.galaxy.star_bodies(here):
				scan_q.append(b["id"])
		if here != "sol" and ch.flaring(here, st.day) and not here in st.flares_scanned:
			cur._scan_star()
			return
		for b in GameState.galaxy.star_bodies(here):
			if (b.has("ruin") or b.get("life", false)) and not did.has(b["id"]):
				did[b["id"]] = true
				s.location = b["id"]
				GameState.ctx = {"site": Vector2(0.5, 0.5)}
				GameState.goto("RoverSurface")
				return
	if explore and not scan_q.is_empty():
		s.location = scan_q.pop_front()
		GameState.goto("OrbitalScan")
		return
	# explorer: now and then hop out to a faint star nearby and back
	if explore and detours < 12 and s.fuel_t > s.fuel_cap_t() * 0.7 and not did.has("det_" + here):
		did["det_" + here] = true
		var best := ""
		var bd := 99.0
		for sid in ch.stars:
			var sd: Dictionary = ch.star(sid)
			if sd.get("minor", false) and not visited.has(sid) and sd.get("region", "") == ch.star(here).get("region", ""):
				var c0: Dictionary = ch.jump_cost(here, sid, s.skill("Navigation"))
				if float(c0["fuel"]) * 2.2 < s.fuel_t and float(c0["ly"]) < bd and float(c0["ly"]) <= ch.jump_range(s.skill("Navigation")):
					bd = float(c0["ly"])
					best = sid
		if best != "":
			detours += 1
			ROUTE.insert(leg, here)
			ROUTE.insert(leg, best)
			_status("detour to faint star " + best)
			return
	if ch.star(here).get("kindling", false):
		_status("at the Kindling")
		for c in cur.side.get_children():
			if c is Button and not c.disabled:
				_status("pressing: " + c.text)
				c.pressed.emit()
				return
		_status("STOP: at the Kindling with no way to stop it")
		get_tree().quit()
		return
	if s.hull < 60.0 and here != "sol" and ch.star(here).get("owner", "terran") != "pyre" and cur.alien_repair_cost(ch.star(here).get("owner", "terran")) <= s.credits - 800.0:
		cur._alien_repair(ch.star(here).get("owner", "terran"))
		return
	if s.fuel_t < s.fuel_cap_t() * 0.5 and here != "sol" and ch.star(here).get("owner", "") != "pyre":
		var price: float = cur.fuel_price(ch.star(here)["owner"])
		var want: float = minf(s.fuel_cap_t() - s.fuel_t, floorf(s.credits / price))
		if want >= 1.0:
			cur._buy_fuel(want, price)
			return
	var goal: String = ROUTE[leg]
	# (audit P12) money in the hold but a starter fit: before the last legs into the Core, fly the route
	# back to Earth, re-arm at the Yard and come out again, rather than meet the flagship with laser_1
	if goal == "coreward" and not did.has("rearm") and s.credits > 30000.0 and (s.fitted_class("laser") < 2 or s.fitted_class("deflector") < 2):
		did["rearm"] = true
		did["rearm_dock"] = true
		var sol_i: int = ROUTE.rfind("sol", leg - 1)
		if sol_i >= 0:
			var back: Array = ROUTE.slice(sol_i, leg)
			back.reverse()
			var out: Array = ROUTE.slice(sol_i + 1, leg)
			var nr: Array = ROUTE.slice(0, leg) + back.slice(1) + out + ROUTE.slice(leg)
			ROUTE = nr
			_status("re-arming: %d MU but a class %d laser and class %d shields; back to Earth first" % [int(s.credits), s.fitted_class("laser"), s.fitted_class("deflector")])
			return
	if here == goal:
		if here == "sol" and (s.hull < 70.0 or did.get("rearm_dock", false) or (explore and not did.has("dock%d" % leg))):
			did["dock%d" % leg] = true                # home: sell data, refine, build
			did["rearm_dock"] = false
			s.location = "earth"
			GameState.goto("StarportDeck")
			return
		leg += 1
		return
	# wormhole if the goal is through it
	var w: Dictionary = ch.wormhole_at(here)
	if not w.is_empty() and ch.wormhole_other(w, here) == goal:
		if w.has("needs_clue") and not st.has_clue(w["needs_clue"]):
			# keep meeting the Clans until they trust us with the road
			var tries: int = did.get("clan_tries", 0)
			did["clan_tries"] = tries + 1
			if tries > 30:
				_status("STOP: Core Gate needs clue " + w["needs_clue"])
				get_tree().quit()
				return
			var others := ["clanhold", "ironmaw", "embersea", "lastgate"]
			var nx: String = others[tries % 3]
			ROUTE.insert(leg, "lastgate")
			ROUTE.insert(leg, nx)
			_status("looking for the Clan road (try %d)" % tries)
			return
		_status("wormhole " + w["name"])
		cur._wormhole(w)
		return
	# hop towards the goal inside the region
	var nxt := _next_hop(ch, here, goal, s.skill("Navigation"))
	if nxt == "":
		# towed home or blown off course: pick the route up again from where we are
		var back: int = leg - 1
		while back >= 0 and String(ROUTE[back]) != here:
			back -= 1
		var rk := "rewind%d_%d" % [leg, back]
		if back >= 0 and int(did.get(rk, 0)) < 3:        # towed home more than once: try again (up to 3 times)
			did[rk] = int(did.get(rk, 0)) + 1
			_status("rerouting: picking the plan up again at %s (leg %d → %d)" % [here, leg, back])
			leg = back
			return
		_status("STOP: no hop from %s to %s (range %.1f, fuel %.1f)" % [here, goal, ch.jump_range(s.skill("Navigation")), s.fuel_t])
		get_tree().quit()
		return
	var c: Dictionary = ch.jump_cost(here, nxt, s.skill("Navigation"))
	if c["fuel"] > s.fuel_t:
		_status("STOP: out of fuel at " + here)
		get_tree().quit()
		return
	cur.sel = nxt
	cur._jump(nxt)

func _next_hop(ch, from: String, goal: String, nav: int) -> String:
	if ch.star(from)["region"] != ch.star(goal)["region"]:
		return ""
	var rng_ly: float = ch.jump_range(nav)
	# breadth-first over stars in jump range
	var prev := {from: ""}
	var q := [from]
	while not q.is_empty():
		var a: String = q.pop_front()
		if a == goal:
			break
		for b in ch.in_region(ch.star(from)["region"]):
			if not prev.has(b) and ch.dist_ly(a, b) <= rng_ly:
				prev[b] = a
				q.append(b)
	if not prev.has(goal):
		return ""
	var cur_id := goal
	while prev[cur_id] != from:
		cur_id = prev[cur_id]
	return cur_id

func _encounter(cur) -> void:
	cur.autopilot = true
	var tk = cur.talk
	if tk == null and cur.c.get("race", "") == "pyre" and cur.outcome == "" and not cur.has_meta("hailed"):
		cur.set_meta("hailed", true)
		cur._hail_menu()
		return
	if tk:
		if not tk.cipher.is_empty() and not tk.cipher_done:
			print("  cipher: ", tk.cipher["q"], "  -> ", tk.cipher["a"])
			tk._answer(int(tk.cipher["a"]))
			return
		var tried: Array = tk.get_meta("tried", [])
		for tp in tk.d.get("topics", []):
			if not tp["id"] in tried and not tp.has("pay"):
				tried.append(tp["id"])
				tk.set_meta("tried", tried)
				tk._ask(tp)
				for ln in tk.lines.slice(-2):
					print("  talk: %s: %s" % [ln["who"], ln["text"]])
				return
		if tk.race == "vaurak" and GameState.ship.credits > 4000.0 and not "toll" in tk.asked:
			for tp in tk.d["topics"]:
				if tp["id"] == "toll":
					tk._ask(tp)
					return
		tk._bye()
		return

func _orbit(cur) -> void:
	if not explore:
		GameState.goto("StarMap")
		return
	var s = GameState.ship
	var b: Dictionary = cur.b
	s.survey_tag(b["id"], "habitable" if PE.is_habitable(b) else "hostile")
	cur._analyse_mode()
	print("  surveyed %-14s %-28s %s" % [b["name"], String(b.get("world", "")), "HABITABLE" if PE.is_habitable(b) else ""])
	if b.get("landable", false) and lands < 40 and not b.has("ruin") and float(b["g"]) < 1.6 and randf() < 0.5:
		lands += 1
		GameState.ctx = {"site": Vector2(randf_range(0.2, 0.8), randf_range(0.3, 0.7))}
		GameState.goto("RoverSurface")
		return
	GameState.goto("StarMap")

func _rover(cur) -> void:
	# the test pilot drives the TV for real: it sets a goal and the TV's own autopilot
	# steers with the physics (grip, slopes, liquids, boulders), hopping when stuck
	if rv.get("id", "") != cur.b["id"]:
		rv = {"id": cur.b["id"], "t": 0.0, "mined": 0, "start": cur.rp, "dist": 0.0, "last": cur.rp}
		print("  rover on %s (%s, %s, g %.2f, geo %.1f, weather %s)" % [cur.b["name"], cur.b.get("world", ""), cur.grid["info"]["cls"], float(cur.b["g"]), float(cur.b.get("geo", 0.0)), cur.b.get("weather", "")])
	rv["t"] = float(rv["t"]) + 0.25
	rv["dist"] = float(rv["dist"]) + Vector2(rv["last"]).distance_to(cur.rp)
	rv["last"] = cur.rp
	if cur.find_kind != "" and not cur.find_done:
		if float(rv["t"]) > 40.0:                 # could not get there: report it and carry on
			print("  rover could NOT reach the %s in 40 s (at %s, goal %s)" % [cur.find_kind, str(cur.rp), str(cur.find_pos)])
			cur.tv = cur.find_pos
		cur.auto_goal = cur.find_pos
		if cur.rp.distance_to(cur.find_pos) < 12.0:
			cur._interact()
			print("  rover reached the %s in %.0f s" % [cur.find_kind, float(rv["t"])])
		return
	if not explore:
		_rover_leave(cur)
		return
	if float(rv["t"]) > 120.0:
		var why := []
		for c in cur.life.critters:
			if not c["done"]:
				why.append("%s at %s" % [c["sp"], str(c["p"])])
		if not rv.has("gave_up"):
			rv["gave_up"] = true
			print("  rover GIVES UP after 120 s: mining %d, mined %d, unscanned %s" % [cur.mining, int(rv["mined"]), ", ".join(why)])
		_rover_leave(cur)
		return
	if cur.mining >= 0:
		return
	if cur.pulse_cd <= 0.0:
		cur.pulse_r = 0.0
		cur.pulse_cd = 1.2
	# stun anything dangerous that comes close; net new species if we carry a net
	for c in cur.life.critters:
		var f: Dictionary = SL.species(c["sp"])
		if cur.rp.distance_to(c["p"]) < 30.0 and float(c.get("stun", 0.0)) <= 0.0 and cur.fire_cd <= 0.0:
			if "net" in cur.weapons and not GameState.story.flag("specimen_" + String(c["sp"])):
				cur.weapon_i = cur.weapons.find("net")
				cur.heading = (c["p"] - cur.rp).angle()
				cur.charge = 0.5
				cur._fire()
				rv["nets"] = int(rv.get("nets", 0)) + 1
			elif int(f["danger"]) > 0:
				cur.weapon_i = 0
				cur.heading = (c["p"] - cur.rp).angle()
				cur._fire()
				rv["stuns"] = int(rv.get("stuns", 0)) + 1
	if cur.life.artefact_near(cur.rp):
		cur._interact()
		return
	if not cur.life.artefact.is_empty() and cur.life.artefact["revealed"] and not cur.life.artefact["taken"]:
		cur.auto_goal = cur.life.artefact["p"]
		return
	for c in cur.life.critters:
		if not c["done"]:
			# the scanner reaches 30 m: stand off at 25 m rather than get bitten
			cur.auto_goal = c["p"] if cur.rp.distance_to(c["p"]) > 25.0 else cur.rp
			return
	if int(rv["mined"]) < 2:
		var best = null
		for d in cur.deposits:
			if d["revealed"] and (best == null or cur.rp.distance_to(d["pos"]) < cur.rp.distance_to(best["pos"])):
				best = d
		if best != null:
			if cur.rp.distance_to(best["pos"]) > 5.0:
				cur.auto_goal = best["pos"]
			else:
				rv["mined"] = int(rv["mined"]) + 1
				cur.auto_goal = cur.rp
				cur._interact()
			return
	if "mortar" in cur.weapons and not rv.has("shot") and cur.fire_cd <= 0.0:
		rv["shot"] = true
		cur.weapon_i = cur.weapons.find("mortar")
		cur.charge = 0.4
		cur._fire()
	if float(rv["t"]) < 30.0:                     # roam and keep pulsing before going home
		if not rv.has("goal") or cur.rp.distance_to(rv["goal"]) < 10.0:
			rv["goal"] = cur.lander_pos + Vector2(randf_range(-120, 120), randf_range(-120, 120))
		cur.auto_goal = rv["goal"]
		return
	_rover_leave(cur)

func _rover_leave(cur) -> void:
	# drive home to the lander, unload and launch
	if cur.rp.distance_to(cur.lander_pos) > 12.0 and float(rv["t"]) < 150.0 and GameState.ship.hull > 45.0:      # a pilot with a failing hull calls the pick-up at once
		cur.auto_goal = cur.lander_pos
		return
	stats_rover.append({"world": String(cur.b.get("world", "")), "cls": String(cur.grid["info"]["cls"]), "t": float(rv["t"]), "dist": float(rv["dist"]),
		"mined": int(rv["mined"]), "hull": GameState.ship.hull})
	print("  rover leaves after %.0f s, drove %.0f m: hull %d, bestiary %d, artefacts %d, cargo %.1f t, stuns %d, nets %d" % [float(rv["t"]), float(rv["dist"]), int(GameState.ship.hull), GameState.story.bestiary.size(), GameState.story.artefacts.size(), GameState.ship.cargo_mass_t(), int(rv.get("stuns", 0)), int(rv.get("nets", 0))])
	GameState.goto("StarMap")


func _better(s, id: String) -> bool:
	var t: Dictionary = s.module_table[id]
	for old in s.modules:
		var o: Dictionary = s.module_table[old]
		if o.get("group", "") == t.get("group", "") and int(o.get("class", 0)) >= int(t.get("class", 0)):
			return false
	return true
