extends Node
## Ruin scene checks (traps, locks, puzzles, keys, hazards), run with the game's autoloads:
##   godot --headless --path . --fixed-fps 30 res://tests/test_ruins.tscn -- --ruintest

var passes := 0
var fails := 0
var rx: Node

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

const DT := 1.0 / 30.0
var rng_seed := 7

## a fixed 1/30 s step, whatever the machine's speed: the tests drive the scene's _process
## themselves (its own processing is switched off), so every run sees the same deltas
func _step() -> void:
	for nd in [rx]:
		if is_instance_valid(nd) and nd.is_inside_tree():
			nd.set_process(false)
			nd._process(DT)
	await get_tree().process_frame

func _frames(n: int) -> void:
	for k in n:
		await _step()

func _ready() -> void:
	GameState.testing = true                   # however this suite is launched (with or without its -- flag)
	# pick a world whose ruin has both a puzzle lock and a key lock
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	var world := "tau_ceti_2"
	for w in ["tau_ceti_2", "garden_1", "mars", "europa", "krell_prime_2", "old_lantern_0", "archive_0", "verdant_1", "a", "b", "c", "d"]:
		var Lw: Dictionary = RG.generate(w, 14, "forebear")
		RR.dress(Lw)
		var kinds := {}
		for lk in Lw["locks"]:
			kinds["key" if lk.has("key") else "puzzle"] = true
		if kinds.size() == 2:
			world = w
			break
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	rx.setup({"world": world, "kind": "forebear", "rooms": 14, "gen": "bsp"})
	add_child(rx)
	await _frames(3)
	# phone: the TURN pair runs up the left edge (clear of the crew bars and the tracker), and the pad
	# goes while the briefing, a history picture or the map is up; touch names buttons, not keys
	var tc: Dictionary = rx.touch_controls()
	check("touch: TURN and HEAL up the left edge, SHOOT clear of the strip along the bottom", tc.get("top_side", "") == "left" and (tc.get("top", []) as Array).size() == 3 and tc["primary"][0] == "SHOOT" and float(tc.get("lift", 0.0)) >= 360.0 - rx.VIEW.end.y, str(tc))
	rx.map_open = true
	check("touch: no pad while the map is open", rx.touch_controls().is_empty())
	rx.map_open = false
	var fake := Control.new()
	rx.briefing = fake
	check("touch: no pad while the briefing is up", rx.touch_controls().is_empty())
	rx.briefing = null
	fake.free()
	var W = load("res://src/scenes/touch_words.gd")
	var keys_said := "W A S D or the arrow keys walk. Hold the mouse button on an enemy to shoot. Shift: roll. R: strike. H: medkit. I: gear. Tab: change person."
	check("the ruin really says those words", FileAccess.get_file_as_string("res://src/scenes/RuinExplore.gd").contains(keys_said))
	var said: String = W.of(keys_said)
	check("touch: the ruin hints name the phone's buttons (the shared word list)", said.contains("ROLL") and said.contains("HEAL") and not said.contains("W A S D") and not said.contains("Shift"), said)
	var L: Dictionary = rx.L
	var p0: Dictionary = rx.party[0]
	# a trap nobody has spotted goes off when walked on
	var plate_t := Vector2i(-1, -1)
	for tl in L["traps"]:
		if String(L["traps"][tl]["kind"]) == "plate":
			plate_t = tl
	if plate_t.x < 0:
		plate_t = L["traps"].keys()[0]
		L["traps"][plate_t]["kind"] = "plate"
	var hp0: float = p0["m"]["hp"]
	p0["tile"] = plate_t
	p0["pos"] = Vector2(plate_t)
	p0["path"] = []
	await _frames(3)
	check("a pressure plate goes off when someone steps on it", float(p0["m"]["hp"]) < hp0 and bool(L["traps"][plate_t]["done"]))
	# a spotted trap can be disarmed (D)
	var other := Vector2i(-1, -1)
	for tl in L["traps"]:
		if not bool(L["traps"][tl]["done"]):
			other = tl
	L["traps"][other]["spotted"] = true
	p0["tile"] = other + Vector2i(0, 0)
	for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if L["walk"].has(other + dv):
			p0["tile"] = other + dv
	p0["pos"] = Vector2(p0["tile"])
	rx.disarm_nearest()
	await _frames(90)
	check("a spotted trap is disarmed with D", bool(L["traps"][other]["done"]))
	# a puzzle lock: standing at it brings up the puzzle; a wrong answer leaves it shut, the right one opens it
	var lk: Dictionary = {}
	for l2 in L["locks"]:
		if l2.has("puzzle"):
			lk = l2
	check("the ruin has a puzzle lock", not lk.is_empty())
	if not lk.is_empty():
		for p in rx.party:
			p["path"] = []
		p0["tile"] = lk["door"][0]
		p0["pos"] = Vector2(lk["door"][0])
		await _frames(3)
		check("standing at a puzzle lock brings up the puzzle", rx.puzzle_box != null and rx.puzzle_lock == lk)
		var air0 = str(rx.party[0]["m"]["hp"])
		rx.puzzle_box.closed.emit()
		await _frames(2)
		check("leaving the puzzle leaves the door shut", not bool(lk["open"]) and rx.puzzle_box == null)
		await _frames(100)
		check("standing there still, the puzzle comes back", rx.puzzle_box != null and str(rx.party[0]["m"]["hp"]) == air0)
		var pp = rx.puzzle_box
		var mu: float = GameState.ship.credits
		for k in 60:
			if pp.done:
				break
			pp.play(pp.DP.next_move(pp.s))
		await _frames(100)
		check("solving it opens the door and puts the ruin back in motion", bool(lk["open"]) and (L["adj"][lk["door"][0]] as Array).has(lk["door"][1]) and rx.puzzle_box == null)
		check("no hints used: a small bonus", is_equal_approx(GameState.ship.credits - mu, rx.CLEAN_MU))
	await _hall_and_slabs(rx)
	await _panel()
	# a key lock: no key, it stays shut; with the key it opens
	var kl: Dictionary = {}
	for l3 in L["locks"]:
		if l3.has("key"):
			kl = l3
	check("the ruin has a key lock", not kl.is_empty())
	if not kl.is_empty():
		p0["tile"] = kl["door"][0]
		p0["pos"] = Vector2(kl["door"][0])
		await _frames(3)
		check("a key door stays shut without its key", not bool(kl["open"]))
		var key: Dictionary = L["keys"][kl["key"]]
		p0["tile"] = key["tile"]
		p0["pos"] = Vector2(key["tile"])
		await _frames(3)
		check("walking onto the key picks it up", rx.keys_held.has(kl["key"]))
		p0["tile"] = kl["door"][0]
		p0["pos"] = Vector2(kl["door"][0])
		await _frames(3)
		check("with the key the door opens", bool(kl["open"]))
	# thin air: suit air goes down at 2 s per second
	var air_room := ""
	for rn in L["rooms"]:
		if rn != "R1":
			air_room = rn
	L["hazards"][air_room] = "thin_air"
	for p in rx.party:
		p["path"] = []
		p["tile"] = L["console"][air_room]
		p["pos"] = Vector2(p["tile"])
	var a0: float = p0["m"]["air"]
	await _frames(150)
	var used: float = a0 - float(p0["m"]["air"])
	check("in thin air the suits lose about 2 s of air every second", used > 8.0 and used < 12.0, "%.1f s used in 5 s" % used)
	await _finds()
	await _exit_and_foes()
	await _dark_and_welds()
	await _kit()
	await _step12()
	await _figures()
	await _casualties()
	await _leader()
	await _space_floors()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)


## step 7: the artefact, the clue, the archives, and the map kept between visits
func _finds() -> void:
	_heal_all()
	var st = GameState.story
	st.artefacts = []
	rx.queue_free()
	await _frames(2)
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	rx.setup({"world": "archive_0", "kind": "federation", "rooms": 12, "clue": "forebears"})
	add_child(rx)
	await _frames(3)
	var L: Dictionary = rx.L
	var p0: Dictionary = rx.party[0]
	for lk in L["locks"]:
		lk["open"] = true
	p0["path"] = []
	p0["tile"] = L["find"]["tile"]
	p0["pos"] = Vector2(L["find"]["tile"])
	await _frames(3)
	check("walking onto the find takes the artefact", st.artefacts.size() == 1 and bool(L["find"]["taken"]))
	check("the clue ruins give their clue at the heart of the ruin", st.has_clue("forebears"))
	# an archive terminal: a mail in COMMS, in part without the language
	var tid: String = L["terminals"].keys()[0]
	var mails0: int = st.mail.size()
	p0["tile"] = L["terminals"][tid]["tile"]
	p0["pos"] = Vector2(p0["tile"])
	await _frames(3)
	check("reading an archive terminal adds a Federation entry to COMMS", st.mail.size() == mails0 + 1 and String(st.mail[0]["from"]) == "Federation archive")
	# the map is kept: leave and come back
	var seen_before: int = rx.fog.seen.size()
	var opened: int = 0
	for lk in L["locks"]:
		if bool(lk["open"]):
			opened += 1
	rx._save_state()
	rx.queue_free()
	await _frames(2)
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	rx.setup({"world": "archive_0", "kind": "federation", "rooms": 12})
	add_child(rx)
	await _frames(3)
	check("coming back, the map shows what was seen before", rx.fog.seen.size() >= seen_before)
	var opened2 := 0
	for lk in rx.L["locks"]:
		if bool(lk["open"]):
			opened2 += 1
	check("…the doors opened stay open and the artefact stays taken", opened2 == opened and bool(rx.L["find"]["taken"]))
	var d: Dictionary = st.to_dict()
	check("the ruin's state goes into the save game", d.has("ruins") and (d["ruins"] as Dictionary).has("archive_0") and d.has("archives"))


## step 9: the way out (the flight session's contract) and hostiles guarding the find
func _exit_and_foes() -> void:
	_heal_all()
	var st = GameState.story
	# a world with hostiles
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	var w := ""
	for k in 40:
		var Lw: Dictionary = RG.generate("w%d" % k, 8, "forebear")
		RR.dress(Lw)
		if Lw["foes"].size() >= 2:
			w = "w%d" % k
			break
	check("a seeded world with hostiles exists", w != "")
	rx.queue_free()
	await _frames(2)
	GameState.ctx = {"ruin": {"world": w, "kind": "forebear", "rooms": 8, "gen": "bsp"},
		"ruin_return": {"scene": "RoverSurface", "site": Vector2(12, 34), "world": "old_lantern_0"}}
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(rx)
	await _frames(3)
	var L: Dictionary = rx.L
	check("the rover's hand-off opens that world's ruin", rx.world == w and rx.foes.size() >= 2)
	# the find is guarded while any of the pack stands
	var p0: Dictionary = rx.party[0]
	for lk in L["locks"]:
		lk["open"] = true
	for f in rx.foes:
		(f["m"] as Dictionary)["stun"] = 999.0             # held still for the test
	p0["path"] = []
	p0["tile"] = L["find"]["tile"]
	p0["pos"] = Vector2(L["find"]["tile"])
	await _frames(3)
	check("the find cannot be taken while its guardians stand", not bool(L["find"]["taken"]))
	for f in rx.foes:
		(f["m"] as Dictionary)["hp"] = 0.0
	await _frames(3)
	check("with the guardians down the find is taken", bool(L["find"]["taken"]))
	rx._save_state()
	check("fallen hostiles are remembered", (st.ruins[w]["foes_down"] as Array).size() == rx.foes.size())
	# EXIT away from the entrance: a recall (they walk back), then out by the agreed return
	var went := []
	var cb := func(n): went.append(n)
	GameState.goto_requested.connect(cb)
	for p in rx.party:
		(p["m"] as Dictionary)["stun"] = 0.0
	rx.exit_ruin()
	check("EXIT away from the entrance walks the party back first", rx.recalling and not rx.leaving)
	for p in rx.party:
		p["path"] = []
		p["tile"] = L["tiles"]["R1"][0]
		p["pos"] = Vector2(p["tile"])
	await _frames(3)
	check("at the entrance they leave for the rover", went.has("RoverSurface"))
	check("the return carries the site and from_ruin", GameState.ctx.get("from_ruin", false) and GameState.ctx.get("site", Vector2.ZERO) == Vector2(12, 34))
	check("the ship is put back over the world it came from", String(GameState.ship.location) == "old_lantern_0")
	GameState.goto_requested.disconnect(cb)


## step 10: torches, the tracker, welded doors and cutting through them
func _dark_and_welds() -> void:
	_heal_all()
	rx.queue_free()
	await _frames(2)
	GameState.ctx = {}
	var w := ""
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	for k in 40:
		var Lw: Dictionary = RG.generate("w%d" % k, 8, "forebear")
		Lw["dist_ly"] = 12.0
		RR.dress(Lw)
		if Lw["foes"].size() >= 2:
			w = "w%d" % k
			break
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	rx.setup({"world": w, "kind": "forebear", "rooms": 8, "dist_ly": 12.0})
	add_child(rx)
	await _frames(3)
	var L: Dictionary = rx.L
	check("every one of the party carries a torch and a helmet light", rx.torches.size() == rx.party.size() and rx.torches[0][0] is SpotLight3D)
	# weld the door next to the leader: the way through it is gone until it is cut or opened
	var p0: Dictionary = rx.party[0]
	var dr: Array = L["doors"][0]
	for lk in L["locks"]:
		lk["open"] = true
	RR.apply_locks(L)
	for p in rx.party:
		p["path"] = []
		p["tile"] = dr[0]
		p["pos"] = Vector2(dr[0])
	rx.weld_nearest()
	var key: String = rx.welds.keys()[0] if not rx.welds.is_empty() else ""
	check("W welds the nearest door", key != "")
	if key != "":
		var wd: Array = rx.welds[key]["door"]
		check("a welded door is no longer a way through", not (L["adj"][wd[0]] as Array).has(wd[1]))
		# a guardian at the far side cuts through in about strength ÷ rate = 60 ÷ 4 = 15 s
		var f: Dictionary = rx.foes[0]
		for g in rx.foes:
			(g["m"] as Dictionary)["stun"] = 0.0
		f["aggro"] = true
		(f["m"] as Dictionary)["hp"] = 120.0             # (an earlier check may have left this world's guardians down)
		f["path"] = []
		f["tile"] = wd[1]
		f["pos"] = Vector2(wd[1])
		for g in range(1, rx.foes.size()):
			(rx.foes[g]["m"] as Dictionary)["hp"] = 0.0
		# keep the party still and out of the fight so only the cutting is timed
		for p in rx.party:
			(p["m"] as Dictionary)["stun"] = 999.0
		var t0: float = rx.t
		var through := -1.0
		for k in 30 * 22:
			await _step()
			if not rx.welds.has(key):
				through = rx.t - t0
				break
		check("a guardian cuts through a weld in about 60 ÷ 4 = 15 s", through > 13.0 and through < 17.5, "%.1f s" % through)
	# the tracker: a moving hostile within 30 m shows, and the callout gives the time to contact
	rx.track.clear()
	var g2: Dictionary = rx.foes[0]
	(g2["m"] as Dictionary)["hp"] = 100.0
	g2["aggro"] = true
	g2["path"] = [g2["tile"]]
	await _frames(10)
	check("the motion tracker picks up a moving contact", rx.track.has(0))


## step 11: grenades (arcs, blast, friendly fire), the sentry's rounds, swarmers from vents
func _kit() -> void:
	_heal_all()
	var L: Dictionary = rx.L
	for p in rx.party:
		(p["m"] as Dictionary)["stun"] = 0.0
		(p["m"] as Dictionary)["hp"] = 100.0
		p["path"] = []
	var f: Dictionary = rx.foes[0]
	(f["m"] as Dictionary)["hp"] = 120.0
	(f["m"] as Dictionary)["stun"] = 999.0
	# put the foe 4 squares from the leader, one of ours next to the foe (to be caught by the blast)
	var p0: Dictionary = rx.party[0]
	var tiles: Array = L["walk"].keys()
	var ft: Vector2i = f["tile"]
	var near_t := ft
	var far_t := ft
	for tl in tiles:
		var d := Vector2(tl).distance_to(Vector2(ft))
		if d > 0.5 and d < 1.2:
			near_t = tl
		if d > 3.5 and d < 5.0:
			far_t = tl
	p0["tile"] = far_t
	p0["pos"] = Vector2(far_t)
	var p1: Dictionary = rx.party[1]
	p1["tile"] = near_t
	p1["pos"] = Vector2(near_t)
	var fh: float = f["m"]["hp"]
	var ph: float = p1["m"]["hp"]
	rx.throw_at(ft)
	check("a throw uses up a grenade", rx.grenades_left == 2)
	await _frames(60)
	check("the blast hurts the foe it lands on", float(f["m"]["hp"]) < fh)
	check("…and one of ours standing next to it (friendly fire)", float(p1["m"]["hp"]) < ph)
	var before: int = rx.grenades_left
	var far_away := Vector2i(-1, -1)
	for tl in tiles:
		if Vector2(tl).distance_to(Vector2(p0["tile"])) * 2.0 > 1.1 * rx.Tactics.max_range(rx.Tactics.THROW_V, rx.g_ms2):
			far_away = tl
	if far_away.x >= 0:
		rx.throw_at(far_away)
		check("a target beyond v² ÷ g is out of reach (no grenade used)", rx.grenades_left == before)
	# the sentry: rounds ÷ fire rate seconds of shooting, then dry
	(f["m"] as Dictionary)["hp"] = 5000.0
	p0["tile"] = far_t
	p0["pos"] = Vector2(far_t)
	rx.deploy_sentry()
	check("S sets a sentry down with 60 rounds", not rx.sentry.is_empty() and int(rx.sentry["rounds"]) == 60)
	if rx._sees(rx.sentry["tile"], f["tile"], 6.0):
		await _frames(30 * 17)
		check("the sentry fires for about 15 s and runs dry", int(rx.sentry["rounds"]) == 0)
	# vents: once the pack is roused, swarmers come
	if not (L.get("vents", []) as Array).is_empty():
		f["aggro"] = true
		(f["m"] as Dictionary)["hp"] = 5000.0
		rx.swarm_t = 0.1
		var n0: int = rx.foes.size()
		await _frames(10)
		check("a roused pack brings swarmers through the vents", rx.foes.size() > n0)


## step 12: caches (value × rarity, kept in the save), high ground, the lift down, veterancy
func _step12() -> void:
	_heal_all()
	var st = GameState.story
	rx.queue_free()
	await _frames(2)
	GameState.ctx = {"ruin": {"world": "w0", "kind": "forebear", "rooms": 8, "dist_ly": 12.0, "gen": "bsp"},
		"ruin_return": {"scene": "RoverSurface", "site": Vector2(5, 6), "world": "old_lantern_0"}}
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(rx)
	await _frames(3)
	var L: Dictionary = rx.L
	var p0: Dictionary = rx.party[0]
	for f in rx.foes:
		(f["m"] as Dictionary)["stun"] = 999.0
	# a cache: walk onto it, the money is CACHE_MU × the rarity multiplier
	check("caches are placed in the ruin", (L["caches"] as Array).size() > 0)
	var c: Dictionary = L["caches"][0]
	var mu0: float = GameState.ship.credits
	p0["path"] = []
	p0["tile"] = c["tile"]
	p0["pos"] = Vector2(c["tile"])
	await _frames(3)
	var want: float = rx.RuinRules.cache_value(int(c["rarity"]))
	check("a cache pays 200 × its rarity", bool(c["taken"]) and is_equal_approx(GameState.ship.credits - mu0, want), "%.0f vs %.0f" % [GameState.ship.credits - mu0, want])
	check("taken caches are kept in the save", (st.ruins["w0"].get("caches", []) as Array).has(0))
	# high ground: a dais tile lifts whoever stands on it
	var hk: Array = (L["high"] as Dictionary).keys()
	if not hk.is_empty():
		check("a dais lifts a sprite 1.2 m", is_equal_approx(rx._h(hk[0]), 1.2))
	check("level 1 is kept under the world's own key", rx.save_key == "w0" and rx.level == 1)
	# veterancy: a fight won adds a mission to each survivor's record
	var src: Dictionary = p0["src"]
	var m0 := int(src.get("missions", 0))
	rx.foes_beaten = 2
	# the lift: from beside it, down to level 2, which counts as 3 ly further out
	check("level 1 has a lift down", not (L["lift"] as Dictionary).is_empty())
	for f in rx.foes:
		(f["m"] as Dictionary)["hp"] = 0.0
	var went := []
	var cb := func(n): went.append(n)
	GameState.goto_requested.connect(cb)
	for p in rx.party:
		p["path"] = []
		p["tile"] = L["lift"]["tile"]
		p["pos"] = Vector2(p["tile"])
	rx.take_lift()
	GameState.goto_requested.disconnect(cb)
	check("survivors of a won fight gain a mission", int(src.get("missions", 0)) == m0 + 1, "%d → %d (hp %.0f, src %s, downed %s)" % [m0, int(src.get("missions", 0)), float(p0["m"]["hp"]), str(not src.is_empty()), str(p0["m"].get("downed", false))])
	var r: Dictionary = GameState.ctx.get("ruin", {})
	check("the lift reloads the ruin scene at level 2", went.has("RuinExplore") and int(r.get("level", 0)) == 2)
	check("the way home is kept on the way down", (GameState.ctx.get("ruin_return", {}) as Dictionary).get("world", "") == "old_lantern_0")
	rx.queue_free()
	await _frames(2)
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(rx)
	await _frames(3)
	check("level 2 has its own save key", rx.save_key == "w0|L2" and rx.level == 2)
	check("level 2 is as hard as 3 ly further out", is_equal_approx(float(rx.L["dist_ly"]), 15.0), str(rx.L["dist_ly"]))
	check("level 2 is bigger", (rx.L["rooms"] as Dictionary).size() >= (L["rooms"] as Dictionary).size())
	check("coming down, the party starts in level 2's entrance (the lift foot)", String(rx.L["walk"].get(rx.party[0]["tile"], "")) == "R1")
	# EXIT from level 2 takes the lift back up, arriving at level 1's lift
	went.clear()
	GameState.goto_requested.connect(cb)
	rx._leave()
	GameState.goto_requested.disconnect(cb)
	var r2: Dictionary = GameState.ctx.get("ruin", {})
	check("leaving level 2 goes back up to level 1, at its lift", went.has("RuinExplore") and int(r2.get("level", 0)) == 1 and String(r2.get("arrive", "")) == "lift")


## the painted rigs: one height in both modes, kept apart, the fallen stay down
func _figures() -> void:
	_heal_all()
	var FS = load("res://src/render/FighterSprites.gd")
	var RF = load("res://src/render/RigFighter3D.gd")
	var rigs := 0
	for p in rx.party:
		if FS.is_3d(p["spr"]):
			rigs += 1
	check("the party are real 3D figures", rigs == rx.party.size(), "%d of %d" % [rigs, rx.party.size()])
	if rigs == 0:
		return
	var a: Dictionary = rx.party[0]
	var b: Dictionary = rx.party[1]
	for u in [a, b]:
		u["path"] = []
		u["tile"] = rx.L["tiles"]["R1"][0]
		u["pos"] = Vector2(u["tile"])
		(u["m"] as Dictionary)["stun"] = 999.0
	await _frames(30)
	var gap: float = Vector2(a["spr"].position.x, a["spr"].position.z).distance_to(Vector2(b["spr"].position.x, b["spr"].position.z))
	check("two figures on one tile are eased apart", gap > 0.5, "%.2f m" % gap)
	var spot: Vector3 = a["spot"]
	check("…but never off their tile", Vector2(a["spr"].position.x - spot.x, a["spr"].position.z - spot.z).length() <= FS.MAX_OFF + 0.35)
	(b["m"] as Dictionary)["hp"] = 0.0
	await _frames(60)
	check("a fallen figure falls and stays down", bool(b["spr"].was_down) and b["spr"].visible and String(b["spr"].fig.act.get("role", "")) == "knockdown")


## X-COM casualties: downed, bleeding out, stabilised, killed; the squad of up to 8; the report
func _casualties() -> void:
	var D = load("res://src/sim/Downed.gd")
	var s = GameState.ship
	var st = GameState.story
	var tier0 := String(st.difficulty)
	st.difficulty = "core"
	# a roster with a wounded member and enough fit crew for a full squad
	var crew0: Array = s.crew.duplicate()
	while s.crew.size() < 9:
		var extra: Dictionary = (s.crew[0] as Dictionary).duplicate(true)
		extra["name"] = "Marine %d" % s.crew.size()
		extra["role"] = "Fighter"
		extra["missions"] = 0
		s.crew.append(extra)
	for m in s.crew:
		(m as Dictionary)["state"] = "ok"
	(s.crew[1] as Dictionary)["state"] = "wounded"
	rx.queue_free()
	await _frames(2)
	GameState.ctx = {"ruin": {"world": "w3", "kind": "forebear", "rooms": 8, "dist_ly": 12.0, "gen": "bsp"}}
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(rx)
	await _frames(3)
	check("the squad is up to 4", rx.party.size() == 4, str(rx.party.size()))
	var wounded_in := false
	for p in rx.party:
		if is_same(p["src"], s.crew[1]):
			wounded_in = true
	check("the wounded stay in the medbay", not wounded_in)
	for f in rx.foes:
		(f["m"] as Dictionary)["hp"] = 0.0
	for p in rx.party:
		p["path"] = []
		(p["m"] as Dictionary)["stun"] = 999.0
	var tl: Array = rx.L["tiles"]["R1"]
	# one alone: bleeds out
	var a: Dictionary = rx.party[1]
	var b: Dictionary = rx.party[2]
	var far_t: Vector2i = tl[0]
	for p in rx.party:
		p["tile"] = tl[tl.size() - 1]
		p["pos"] = Vector2(p["tile"])
	a["tile"] = far_t
	a["pos"] = Vector2(far_t)
	# move everyone else well away so nobody is next to a
	for p in rx.party:
		if not is_same(p, a):
			var t2: Vector2i = rx.L["tiles"][rx.L["rooms"].keys()[1]][0]
			p["tile"] = t2
			p["pos"] = Vector2(t2)
	(a["m"] as Dictionary)["hp"] = 0.0
	await _frames(2)
	check("at 0 health they are downed, not dead", bool(a["m"]["downed"]) and not bool(a["m"]["dead"]))
	check("the bleed-out clock is the tier's (core %.0f s)" % D.limit("core"), is_equal_approx(float(a["m"]["bleed0"]), D.limit("core")))
	a["m"]["bleed"] = 1.0
	await _frames(45)
	check("alone, they bleed out", bool(a["m"]["dead"]))
	check("…and stay lying where they fell", bool(a["spr"].get("was_down")) if a["spr"].get("was_down") != null else true)
	# one with a squadmate beside them for 3 s: stabilised
	var c: Dictionary = rx.party[3]
	c["tile"] = b["tile"]
	c["pos"] = Vector2(b["tile"])
	(b["m"] as Dictionary)["hp"] = 0.0
	await _frames(2)
	check("downed with a squadmate beside them", bool(b["m"]["downed"]))
	await _frames(int(30 * (D.STAB_S + 0.4)))
	check("3 s beside them stabilises them", bool(b["m"]["stable"]) and not bool(b["m"]["dead"]))
	check("the downed can't be walked", (b["path"] as Array).is_empty())
	# the reach sum on the bar
	check("the bar's sum: distance ÷ speed against time left", D.reach_text(8.0, 4.0, 10.0).begins_with("8 m ÷ 4.0 m/s = 2.0 s"))
	check("too far shows as too far", D.reach_text(40.0, 4.0, 10.0).ends_with("too far!"))
	# Support: nobody dies
	st.difficulty = "support"
	var e: Dictionary = rx.party[0]
	e["tile"] = far_t
	e["pos"] = Vector2(far_t)
	(e["m"] as Dictionary)["hp"] = 0.0
	await _frames(60)
	check("on Support the downed are never lost", bool(e["m"]["downed"]) and not bool(e["m"]["dead"]))
	st.difficulty = "core"
	# leaving: the report and the roster
	var dead_src: Dictionary = a["src"]
	var stab_src: Dictionary = b["src"]
	rx._squad_report()
	var rows: Array = GameState.ctx.get("squad_report", [])
	var res := {}
	for r in rows:
		res[String(r["name"])] = String(r["result"])
	check("the report: killed, wounded and fit", res.get(String(a["m"]["name"]), "") == "killed" and res.get(String(b["m"]["name"]), "") == "wounded" and res.values().has("ok"), str(res))
	check("the killed leave the roster", not s.crew.has(dead_src))
	check("the stabilised come home wounded", String(stab_src.get("state", "")) == "wounded")
	# the briefing picker leaves people behind
	rx.queue_free()
	await _frames(2)
	for m in s.crew:
		(m as Dictionary)["state"] = "ok"
	GameState.ctx = {"ruin": {"world": "w3", "kind": "forebear", "rooms": 8, "dist_ly": 12.0, "gen": "bsp"}}
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(rx)
	await _frames(3)
	var n0: int = rx.party.size()
	rx.left_behind[1] = true
	rx.left_behind[2] = true
	rx.begin()
	check("names left out in the briefing stay behind", rx.party.size() == n0 - 2 and rx.torches.size() == n0 - 2)
	s.crew = crew0
	st.difficulty = tier0


## each part starts with everyone fit (leaving a ruin writes the wounded back to the roster)
func _heal_all() -> void:
	var s = GameState.ship
	for m in s.crew:
		(m as Dictionary)["state"] = "ok"
		(m as Dictionary)["hp"] = float((m as Dictionary).get("hp_max", 100.0))
		(m as Dictionary)["recover_days"] = 0.0
	if not s.cap.is_empty():
		s.cap["state"] = "ok"


## a scavenger band's leader runs when it goes badly, and can be cut off
func _leader() -> void:
	_heal_all()
	var RG = load("res://src/sim/RuinGen.gd")
	var RR = load("res://src/sim/RuinRules.gd")
	var w := ""
	for k in 200:
		var Lw: Dictionary = RG.generate("lead%d" % k, 10, "federation")
		Lw["dist_ly"] = 40.0
		RR.dress(Lw)
		for fd in Lw["foes"]:
			if bool(fd["elite"]) and String(fd["kind"]) != "guardian":
				w = "lead%d" % k
		if w != "":
			break
	check("a ruin with a scavenger band and a leader exists", w != "")
	if w == "":
		return
	rx.queue_free()
	await _frames(2)
	GameState.ctx = {"ruin": {"world": w, "kind": "federation", "rooms": 10, "dist_ly": 40.0, "gen": "bsp"}}
	rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
	add_child(rx)
	await _frames(3)
	var lf: Dictionary = rx._leader()
	check("the band's leader is their captain", not lf.is_empty())
	if lf.is_empty():
		return
	for f in rx.foes:
		if not is_same(f, lf):
			(f["m"] as Dictionary)["hp"] = 0.0
	lf["aggro"] = true
	for p in rx.party:
		(p["m"] as Dictionary)["stun"] = 999.0
	await _until(func(): return rx.leader_state != "", 60)
	check("with his band down he runs for it", rx.leader_state == "fleeing" and not (lf["path"] as Array).is_empty(), rx.leader_state)
	check("…and the chase sum shows his time and ours", rx.chase_text().begins_with("he: "))
	var mu0: float = GameState.ship.credits
	var p0: Dictionary = rx.party[0]
	p0["pos"] = Vector2(lf["pos"]) + Vector2(0.5, 0)
	await _frames(2)
	check("one of ours beside him catches him, for a ransom", rx.leader_state == "caught" and GameState.ship.credits > mu0)

func _until(cond: Callable, max_n: int) -> void:
	for k in max_n:
		if cond.call():
			return
		await _step()


## SpaceDungeon floors (the Rain Hollow port) as ruins: each theme loads, is whole, and plays
func _space_floors() -> void:
	_heal_all()
	for th in ["temple", "derelict", "mine", "brig", "station"]:
		rx.queue_free()
		await _frames(2)
		GameState.ctx = {"ruin": {"world": "sd_" + th, "kind": "forebear" if th == "temple" else "federation", "rooms": 10, "dist_ly": 6.0, "theme": th}}
		rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
		add_child(rx)
		await _frames(3)
		var L: Dictionary = rx.L
		check("%s: a SpaceDungeon floor, entered at its airlock" % th, String(L.get("theme", "")) == th and String(L["roles"].get("R1", "")) == "airlock")
		for lk in L["locks"]:
			rx.RuinRules.open_lock(L, lk)            # with the puzzles solved
		var reach: Dictionary = rx.RuinGen.reachable(L, L["console"]["R1"])
		check("%s: the find and the lift can be reached from the entrance" % th, reach.has(Vector2i(L["find"]["tile"])) and (L["lift"].is_empty() or reach.has(Vector2i(L["lift"]["tile"]))))
		if th != "temple":
			check("%s: gantries cross the drops" % th, not (L["gantry"] as Dictionary).is_empty() and not (L["drops"] as Dictionary).is_empty())
	# the party can walk it: across a gantry if there is one
	var L2: Dictionary = rx.L
	var p0: Dictionary = rx.party[0]
	var far: Vector2i = L2["console"][L2["rooms"].keys()[-1]]
	rx.go_to(far)
	check("a path across the floor", not (p0["path"] as Array).is_empty())

## the puzzle panel itself (src/scenes/PuzzlePanel.gd)
func _panel() -> void:
	# the panel: hints go nudge, point, play a move; then OPEN IT; none of it shuts anyone out
	var pp = load("res://src/scenes/PuzzlePanel.gd").new()
	pp.setup("glide", 1, 5, "forebear", "core")
	pp._hint()
	check("hint 1 is only a nudge", pp.mark == null and pp.past.is_empty() and pp.say.text != "")
	pp._hint()
	check("hint 2 points at the move", pp.mark != null and pp.past.is_empty())
	pp._hint()
	check("hint 3 plays one", pp.past.size() == 1 and not pp.open_b.visible)
	pp._undo()
	check("undo takes it back", pp.past.is_empty() and str(pp.s["pos"]) == str(pp.first["pos"]))
	pp._hint()
	check("OPEN IT is offered after two played moves", pp.open_b.visible)
	pp._open_it()
	check("OPEN IT solves the door", pp.done and pp.DP.solved(pp.s))
	pp.free()
	# real taps, through the window: a mirror turns, a crate is dragged, a ring spins
	for kd in ["light", "crates", "wheels", "grid", "glyphs", "glide"]:
		var tp = load("res://src/scenes/PuzzlePanel.gd").new()
		tp.setup(kd, 1, 5, "forebear", "core")
		add_child(tp)
		await _frames(2)
		var mv = tp.DP.next_move(tp.s)
		var from := Vector2.ZERO
		var to := Vector2.ZERO
		match kd:
			"light", "grid":
				from = tp._cell_mid(Vector2(mv))
				to = from
			"crates":
				from = tp._crate_rect(mv[0], tp.s["at"][mv[0]]).get_center()
				var d: float = (int(mv[1]) - int(tp.s["at"][mv[0]])) * tp._cs()
				to = from + (Vector2(d, 0) if int(tp.s["pieces"][mv[0]][3]) == 1 else Vector2(0, d))
			"wheels":
				var rr: Array = tp._rings()
				from = tp._mid() + Vector2((rr[mv[0]] + rr[int(mv[0]) + 1]) * 0.5 * mv[1], 0)
				to = from
			"glyphs":
				for g in tp._bank_rects():
					if g[0] == mv:
						from = (g[1] as Rect2).get_center()
						to = from
			"glide":
				from = tp._cell_mid(Vector2(tp.s["pos"]))
				to = from + Vector2(tp.DP.DIRS[mv]) * 40.0
		var want: Dictionary = tp.s.duplicate(true)
		tp.DP.apply(want, mv)
		for step in [[from, true], [to, null], [to, false]]:
			var ev: InputEventMouse = InputEventMouseMotion.new() if step[1] == null else InputEventMouseButton.new()
			if step[1] != null:
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = step[1]
			else:
				ev.button_mask = MOUSE_BUTTON_MASK_LEFT
			ev.position = get_viewport().get_final_transform() * (step[0] + tp.board.global_position)
			ev.global_position = ev.position
			Input.parse_input_event(ev)
			await _frames(2)
		check("%s: a finger plays the move" % kd, str(tp.s) == str(want), "%s wanted %s" % [str(tp.past.size()), str(mv)])
		tp.free()

func _set_down(p: Dictionary, c: Vector2i) -> void:
	p["tile"] = c
	p["pos"] = Vector2(c)
	p["path"] = []

## orders in the hall that used to go wrong: long walks, people in the way, clicks in a fight, the camera
func _hall_manners(rx, hall, LH) -> void:
	hall.done = false
	hall.moving.clear()
	hall.job = {}
	hall.mark = []
	var far := Vector2i(-1, -1)
	var L: Dictionary = rx.L
	var gen = load("res://src/sim/RuinGen.gd")
	var free: Array = (L["tiles"][hall.room] as Array).filter(func(c): return L["walk"].has(c) and LH.at(hall.h, c) < 0)
	# a push with free floor before and behind
	var mv: Array = []
	for i in hall.h["st"].size():
		for d in 4:
			var a: Vector2i = hall.h["st"][i]["at"]
			if mv.is_empty() and LH.can_stand(hall.h, a + LH.DIRS[d]) and free.has(a - LH.DIRS[d]) and not (gen.path(L, a + LH.DIRS[d], a - LH.DIRS[d]) as Array).is_empty():
				mv = ["push", i, d]
	check("a statue here can be pushed", not mv.is_empty())
	if not mv.is_empty():
		var at: Vector2i = hall.h["st"][mv[1]]["at"]
		var to: Vector2i = at + LH.DIRS[mv[2]]
		_set_down(rx.party[0], to)                        # right where it has to go
		rx.sel = 0
		hall.order(mv)
		check("nobody pushes a statue from the side it is going to", not hall.job.is_empty() and Vector2i(hall.job["spot"]) != to)
		await _until(func(): return hall.job.is_empty() and hall.moving.is_empty(), 900)
		check("...they walk round it and push", Vector2i(hall.h["st"][mv[1]]["at"]) == to and Vector2i(rx.party[0]["tile"]) != to)
		var back: Array = ["push", mv[1], (int(mv[2]) + 2) % 4]
		_set_down(rx.party[0], at)                        # the driven one stands where it goes back to; another pushes
		rx.sel = 1
		hall.order(back)
		await _until(func(): return hall.job.is_empty() and hall.moving.is_empty(), 1200)
		check("one of us in the way steps aside", Vector2i(hall.h["st"][mv[1]]["at"]) == at and Vector2i(rx.party[0]["tile"]) != at, str([hall.h["st"][mv[1]]["at"], rx.party[0]["tile"]]))
		hall.done = false                                 # (putting it back solved the hall again)
		# a walk of more than nine seconds is still finished
		var long := 0
		for c in L["walk"]:
			var n: int = (gen.path(L, c, at - LH.DIRS[mv[2]]) as Array).size()
			if n > long and n < 16:
				long = n
				far = c
		for p in rx.party:
			_set_down(p, far)
		var m0: int = hall.h["st"][mv[1]]["m"]
		hall.order(["turn", mv[1]])
		await _until(func(): return hall.job.is_empty() and hall.moving.is_empty(), 2400)
		check("a long walk to a statue is not given up", long > 8 and int(hall.h["st"][mv[1]]["m"]) != m0, "%d tiles" % long)
		# the camera goes with the one you drive
		_set_down(rx.party[0], free[0])
		rx.sel = 0
		check("the camera takes in the hall for one you drive in it", not hall.view().is_empty())
		for c in L["walk"]:
			if String(L["walk"][c]) != hall.room:
				_set_down(rx.party[0], c)
				break
		_set_down(rx.party[1], free[0])
		check("...and not for one you drive elsewhere", hall.view().is_empty())
		rx.sel = -1
		# the whole squad sent beside a statue, or on to it: nobody is given a statue's tile
		rx._put_squad(free[0])
		for goal in [at - LH.DIRS[mv[2]], at]:
			rx.go_to(goal)
			var bad: Array = rx.party.filter(func(p): return LH.at(hall.h, p["path"][-1] if not (p["path"] as Array).is_empty() else p["tile"]) >= 0)
			var left: Array = rx.party.filter(func(p): return (p["path"] as Array).is_empty() and Vector2(p["tile"]).distance_to(Vector2(at)) > 4.5)
			check("a squad sent to %s goes round the statue" % goal, bad.is_empty() and left.is_empty(), str([bad.size(), left.size()]))
		await _frames(60)
		# in a fight a click by a statue is for the floor or the enemy
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = hall._to_screen(hall._at3(at, 1.1))
		hall.sel = -1
		if rx.VIEW.has_point(click.position):
			rx._gui_input(click)
			check("a click on a statue picks it", hall.sel == mv[1])
			hall.sel = -1
			var foe: Dictionary = {"tile": free[-1], "m": {"hp": 5.0}}
			rx.foes = [foe]
			rx.fog.now[free[-1]] = true
			rx._gui_input(click)
			check("...but not while an enemy is in sight", hall.sel == -1)
			rx.foes = []
	for p in rx.party:
		p["path"] = []
	hall.job = {}
	hall.done = true

## the hall of light and the carved slabs, played with taps in a real ruin
func _hall_and_slabs(rx) -> void:
	var L: Dictionary = rx.L
	var LH = load("res://src/sim/LightHall.gd")
	var hall = rx.hall
	check("this ruin has a hall of light", hall != null)
	var was: Array = rx.party.map(func(p): return [p["tile"], p["pos"]])
	var keep_foes: Array = rx.foes
	rx.foes = []                                      # nobody interrupts
	if hall != null:
		var room: String = L["hall"]["room"]
		for d in L["doors"]:
			for e in d:
				if String(L["walk"][e]) == room:
					rx._put_squad(e)
		await _frames(40)
		check("in the hall, its instructions and HINT show", hall.box.visible)
		var from: Vector2i = hall.h["st"][0]["at"]
		var m0: int = hall.h["st"][0]["m"]
		check("tapping a statue shows its marks", hall.tap(hall._to_screen(hall._at3(from, 1.1))) and hall.sel == 0 and hall.marks().size() >= 2)
		check("tapping TURN sends someone", hall.tap(hall.marks()[0][0]) and not hall.job.is_empty())
		for k in 400:
			if hall.job.is_empty() and hall.moving.is_empty():
				break
			await _frames(1)
		check("...who walks over and turns it", int(hall.h["st"][0]["m"]) != m0)
		check("statues are solid, but no door is cut off", _doors_joined(L, room))
		var caches: Array = L["caches"].map(func(c): return c["taken"])
		for c in L["caches"]:
			c["taken"] = true                         # walking over a cache pays too: not what is counted here
		var mu: float = GameState.ship.credits
		for n in 60:
			if hall.done:
				break
			var mv: Array = LH.next_move(hall.h)
			if mv.is_empty():
				break
			hall.order(mv)
			for k in 500:
				await _frames(1)
				if hall.job.is_empty() and hall.moving.is_empty():
					break
		check("the squad solves the hall on foot", hall.done)
		check("the eye pays out once", is_equal_approx(GameState.ship.credits - mu, hall.PRIZE_MU), str(GameState.ship.credits - mu))
		for k in caches.size():
			L["caches"][k]["taken"] = caches[k]
		check("a solved hall is kept in the save", bool(GameState.story.ruins[rx.save_key]["hall"]))
		await _hall_manners(rx, hall, LH)
	if String(L.get("kind", "")) == "forebear":
		check("a carved wall and a tablet stand in this ruin", rx.slabs.slabs.size() == 2)
		GameState.story.signs = load("res://src/sim/SignBook.gd").fresh()
		for s in rx.slabs.slabs:
			rx._put_squad(s["tile"])
			await _frames(4)
			check("walking up to the %s opens the notebook" % s["what"], rx.puzzle_box != null and rx.puzzle_box.page == ("signs" if s["what"] == "wall" else "tablets"))
			if rx.puzzle_box:
				rx.puzzle_box.closed.emit()
			await _frames(4)
			check("closing it goes back to the ruin", rx.puzzle_box == null)
		check("the wall's pictures and the tablet are in the notebook", GameState.story.signs["seen"].size() == 3 and GameState.story.signs["tablets"].size() == 1)
		check("this ruin will always hold the same two", GameState.story.ruins[rx.save_key]["slabs"].size() == 2)
	rx.foes = keep_foes
	for k in was.size():
		rx.party[k]["tile"] = was[k][0]
		rx.party[k]["pos"] = was[k][1]
		rx.party[k]["path"] = []
	await _frames(3)

func _doors_joined(L: Dictionary, room: String) -> bool:
	var ds: Array = []
	for d in L["doors"]:
		for e in d:
			if String(L["walk"][e]) == room:
				ds.append(e)
	var seen: Dictionary = load("res://src/sim/RuinGen.gd").reachable(L, ds[0])
	return ds.all(func(e): return seen.has(e))
