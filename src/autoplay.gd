extends Node
## Test pilot (run with  -- --autoplay): plays a whole career through the real
## screens and prints what happens, so bugs and balance problems show up.
## Landing mini-games are skipped (it drives the rover straight to ruins and
## life); fights use the same autopilot as the recorded demos.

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

func _ready() -> void:
	main = get_parent()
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
	steps += 1
	if steps > 40000:
		_status("STOP: too many steps")
		get_tree().quit()
		return
	wait = 0.25
	match nm:
		"Title": cur._new()
		"Intro": cur._done()
		"CrewCreate":
			cur._random_all()
			cur._launch()
		"StarportDeck": _deck(cur)
		"SpaceFlight": GameState.goto("StarMap")
		"StarMap": _map(cur)
		"Encounter": _encounter(cur)
		"OrbitalScan": GameState.goto("StarMap")
		"RoverSurface": _rover(cur)
		"Ending":
			_status("ENDING " + String(cur.kind))
			get_tree().quit()

func _status(tag: String) -> void:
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
	if not did.has("deck%d" % leg):
		did["deck%d" % leg] = true
		cur._open("ops")
		cur._open("crew")
		# train the comms officer and the navigator while money allows
		for k in 3:
			for role in ["Communications", "Navigation", "Science"]:
				var i: int = s.officer(role)
				if s.credits > 4000.0 + s.train_cost(i):
					s.train(i)
		if s.hull < 100.0:
			s.repair()
		if s.laser_mw() <= 0.0 and s.credits > 2500.0:
			for m in ["laser_1"]:
				if s.install(m):
					_status("bought " + m)
		# upgrade before the end game, like a sensible captain
		for m in [["laser_2", 7000.0], ["deflector_1", 6000.0], ["laser_3", 12000.0]]:
			if s.credits > float(m[1]) and _better(s, m[0]) and s.install(m[0]):
				_status("bought " + m[0])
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
	if leg >= ROUTE.size():
		_status("STOP: route done without an ending")
		get_tree().quit()
		return
	# things to do here first
	if not visited.has(here):
		visited[here] = true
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
	if s.fuel_t < s.fuel_cap_t() * 0.5 and here != "sol" and ch.star(here).get("owner", "") != "pyre":
		var price: float = cur.fuel_price(ch.star(here)["owner"])
		var want: float = minf(s.fuel_cap_t() - s.fuel_t, floorf(s.credits / price))
		if want >= 1.0:
			cur._buy_fuel(want, price)
			return
	var goal: String = ROUTE[leg]
	if here == goal:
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

func _rover(cur) -> void:
	if cur.find_kind != "" and not cur.find_done:
		cur.tv = cur.find_pos
		cur._interact()
		return
	GameState.goto("StarMap")


func _better(s, id: String) -> bool:
	var t: Dictionary = s.module_table[id]
	for old in s.modules:
		var o: Dictionary = s.module_table[old]
		if o.get("group", "") == t.get("group", "") and int(o.get("class", 0)) >= int(t.get("class", 0)):
			return false
	return true
