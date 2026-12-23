extends Node
## Boarding checks, run as a scene so the game's autoloads are there:
##   godot --headless --path . --fixed-fps 30 res://tests/test_boarding.tscn -- --boardtest
## (the -- flag keeps saves in the test slot). Prints RESULT passes=N fails=M and quits.

var passes := 0
var fails := 0
var enc: Node
var cc: Node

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
	for nd in [cc]:
		if is_instance_valid(nd) and nd.is_inside_tree():
			nd.set_process(false)
			nd._process(DT)
	await get_tree().process_frame

func _frames(n: int) -> void:
	for k in n:
		await _step()

## step until cond() holds (or max_n frames): tests wait on what happens, not on a fixed time
func _until(cond: Callable, max_n: int) -> void:
	for k in max_n:
		if cond.call():
			return
		await _step()

func _ready() -> void:
	GameState.testing = true                   # however this suite is launched (with or without its -- flag)
	GameState.ctx = {"contact": "vaurak_early"}
	enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await _frames(2)
	enc._go_hostile()
	# the order tests walk our own deck, so they use the two-ship view ({diorama: true})
	cc = load("res://src/scenes/Boarding.gd").start(enc, {"side": "attack", "objective": "capture", "diorama": true})
	enc.cc = cc
	cc.rng.seed = rng_seed                     # the same rolls every run
	if cc.captain_i >= 0:
		cc.crew[cc.captain_i]["stun"] = 1e9        # the order tests walk a full-size deck: their captain must not run off and end it
	await _frames(2)
	_ship_decks()
	await _orders()
	_tactics()
	await _objectives()
	await _briefing()
	await _veterans()
	await _figures()
	await _one_ship()
	await _casualties()
	await _captain()
	await _autopilot_defend()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

## full-size decks (owner, 20 Dec): one per ship from its seed, entered at the airlock, a pod to flee by
func _ship_decks() -> void:
	var SL = load("res://src/sim/ShipLayout.gd")
	for side in 2:
		var L: Dictionary = cc.lay[side]
		check("deck %d is a full-size ship deck" % side, L.get("kind", "") == "ship" and float(L["W"]) * 2.0 >= 80.0, "%s m long" % (float(L["W"]) * 2.0))
		check("deck %d: every room reachable" % side, bool(SL.check(L)["connected"]))
		check("deck %d: the lander fits its hangar" % side, bool(SL.check(L)["lander_fits"]))
		check("deck %d: boarders come in at the airlock" % side, String(L["walk"].get(cc._airlock(side), "")) == "R1")
		for rn in ["BRIDGE", "REACTOR", "ENGINES", "SHIELDS", "WEAPONS", "O2", "MEDBAY"]:
			check("deck %d has %s" % [side, rn], L["rooms"].has(rn))
	# compartment codes: deck-frame-side, frames from the bow, 0 centreline, odd starboard, even port
	var re := RegEx.new()
	re.compile("^1-\\d+-[012]$")
	for side in 2:
		var L2: Dictionary = cc.lay[side]
		var all_ok := true
		for rn in L2["rooms"]:
			if re.search(SL.code(L2, rn)) == null:
				all_ok = false
		check("deck %d: every room has a deck-frame-side code" % side, all_ok)
		var bf := int(SL.code(L2, "BRIDGE").split("-")[1])
		var ef := int(SL.code(L2, "ENGINES").split("-")[1])
		check("deck %d: the bridge is on the centreline, frames rise towards the engines" % side, SL.code(L2, "BRIDGE").ends_with("-0") and bf < ef, "%s, %s" % [SL.code(L2, "BRIDGE"), SL.code(L2, "ENGINES")])
	var up_side := -1
	for rn in cc.lay[1]["rooms"]:
		if Rect2i(cc.lay[1]["rooms"][rn]).end.y <= int(cc.lay[1]["mid"]):
			up_side = SL.side_of(cc.lay[1], rn)
	var up0 := -1
	for rn in cc.lay[0]["rooms"]:
		if Rect2i(cc.lay[0]["rooms"][rn]).end.y <= int(cc.lay[0]["mid"]):
			up0 = SL.side_of(cc.lay[0], rn)
	check("starboard flips when the ship is turned end for end", up_side == 1 and up0 == 2)
	check("the objective names the bridge by its code", String(cc.objective_text()[0]).contains(SL.code(cc.lay[1], "BRIDGE")) and not String(cc.objective_text()[0]).contains("BRIDGE"), String(cc.objective_text()[0]))
	var cl: String = SL.clue(cc.lay[1], "BRIDGE", "stretch")
	check("Stretch: a relative clue (frames from the reactor, which side)", cl.contains("frames") and cl.contains("reactor") and cl.contains(SL.code(cc.lay[1], "REACTOR")), cl)
	check("Support: the code and which way frames run", SL.clue(cc.lay[1], "BRIDGE", "support").contains("bow"))
	# the armoured core amidships behind heavy doors; the airlock and the pods aft, far from the bridge
	var L1: Dictionary = cc.lay[1]
	var W1 := float(L1["W"])
	var mid_ok := true
	for rn in ["REACTOR", "SHIELDS", "ARMOURY"]:
		var cx := Rect2(Rect2i(L1["rooms"][rn])).get_center().x
		if cx < W1 * 0.25 or cx > W1 * 0.75:
			mid_ok = false
	check("the core rooms sit amidships", mid_ok)
	check("the core's doors are heavy", (L1["heavy"] as Dictionary).size() >= 3 and float(cc.sides[1]["rooms"]["REACTOR"].get("heavy", 0.0)) == cc.HEAVY_DOOR)
	check("the airlock and the pods are aft, far from the bridge", int(SL.code(L1, "R1").split("-")[1]) > int(W1 / 2) and int(SL.code(L1, "POD").split("-")[1]) > int(W1 / 2))
	check("a hull breach point at the core", L1.has("breach_core") and String(L1["walk"].get(L1["breach_core"], "")) == "REACTOR")
	cc._alarm(1, "REACTOR")
	var came := 0
	for o in cc.crew:
		if int(o["team"]) == 1 and String(o.get("to_room", "")) == "REACTOR":
			came += 1
	check("noise in the core brings defenders running", came >= 1, "%d" % came)
	# bulkheads: the spine cut into bow, core and stern sections; their crew seal the hatches between us and the bridge
	var hs: Array = L1.get("hatches", [])
	check("bulkheads across the spine, bow one first, and the engines behind their own", hs.size() >= 3 and int(hs[0]["frame"]) < int(hs[1]["frame"]) and (hs[0]["edges"] as Array).size() == 3 and bool(hs[-1].get("engines", false)))
	check("our deck has its bulkheads too", (cc.lay[0].get("hatches", []) as Array).size() >= 3 and int(cc.lay[0]["hatches"][0]["frame"]) < int(cc.lay[0]["hatches"][1]["frame"]))
	var me_i: int = cc._my_crew()[0]
	var keep: Dictionary = cc.crew[me_i].duplicate()
	cc.crew[me_i]["ship"] = 1
	cc.crew[me_i]["tile"] = cc._airlock(1)
	var sealed_n: int = cc.seal_hatches(1)
	check("with a boarder at the stern they seal the bulkheads between them and the bridge", sealed_n >= 2 and float(cc.sides[1]["hatch"][0]) >= cc.HATCH, "%d" % sealed_n)
	for k in keep:
		cc.crew[me_i][k] = keep[k]
	for k in hs.size():
		cc.sides[1]["hatch"][k] = 0.0
	# keycards: their captain has GOLD, two crewmen RED and BLUE; a beaten carrier drops it; walking over picks it up
	var held := {}
	var red_i := -1
	for i in cc.crew.size():
		if cc.crew[i].has("card"):
			held[cc.crew[i]["card"]] = true
			if String(cc.crew[i]["card"]) == "RED":
				red_i = i
	check("their captain carries GOLD, two of his crew RED and BLUE", held.has("GOLD") and held.has("RED") and held.has("BLUE") and String(cc.crew[cc.captain_i].get("card", "")) == "GOLD")
	var red_door := ""
	for dk in L1["locks"]:
		if String(L1["locks"][dk].get("colour", "")) == "RED":
			red_door = dk
	var rd_room: String = L1["locks"][red_door]["room"]
	var outside := Vector2i.ZERO
	var inside := Vector2i.ZERO
	for d in L1["doors"]:
		if SL.dkey(d[0], d[1]) == red_door:
			inside = d[0] if String(L1["walk"].get(d[0], "")) == rd_room else d[1]
			outside = d[1] if inside == d[0] else d[0]
	var me2: int = cc._my_crew()[0]
	var keep2: Dictionary = cc.crew[me2].duplicate()
	cc.crew[me2]["ship"] = 1
	check("a locked door stops a boarder with no card (they start cutting)", cc._locked_for(cc.crew[me2], outside, inside, 0.1))
	check("...but not going out of the room", not cc._locked_for(cc.crew[me2], inside, outside, 0.1))
	var hp_keep: float = cc.crew[red_i]["hp"]
	cc.crew[red_i]["hp"] = 0.0
	cc._cards_step()
	check("a beaten carrier drops the card where they fall", cc.card_drops.size() >= 1 and String(cc.card_drops[-1]["colour"]) == "RED")
	cc.crew[me2]["pos"] = Vector2(cc.card_drops[-1]["tile"])
	cc._cards_step()
	check("walking over it picks it up for the party", cc.cards.has("RED"))
	check("the card swipes the door open", not cc._locked_for(cc.crew[me2], outside, inside, 0.1) and bool(cc.sides[1]["locks"][red_door]["open"]))
	var ck: String = ""
	for k2 in L1.get("crawl", {}):
		if String(L1["crawl"][k2]) == rd_room:
			ck = k2
	check("the RED room has a crawlway too", ck != "")
	check("our ship carries a lander: the hangar is a way in", cc.have_lander() and L1["rooms"].has("HANGAR"))
	cc.crew[red_i]["hp"] = hp_keep
	for k in keep2:
		cc.crew[me2][k] = keep2[k]
	cc.cards.clear()
	cc.sides[1]["locks"][red_door]["open"] = false
	cc.sides[1]["locks"][red_door]["cut"] = cc.LOCK_CUT
	# the puzzle lock: the fight waits while it is worked; solved it opens, left it is cut
	var pzk = null
	for dk in L1["locks"]:
		if String(L1["locks"][dk]["kind"]) == "puzzle":
			pzk = dk
	check("one door has a puzzle lock", pzk != null)
	if pzk != null:
		var was: bool = cc.paused
		cc.open_puzzle(1, pzk, L1["locks"][pzk])
		check("the fight waits while the puzzle is up", cc.paused and cc.puzzle != null)
		cc.puzzle.closed.emit()
		check("leaving it: still locked, the fight goes on", cc.puzzle == null and cc.paused == was and not bool(cc.sides[1]["locks"][pzk]["open"]))
		cc.open_puzzle(1, pzk, L1["locks"][pzk])
		cc.puzzle.solved.emit(true)
		check("solving it opens the door", cc.puzzle == null and bool(cc.sides[1]["locks"][pzk]["open"]))
		cc.sides[1]["locks"][pzk]["open"] = false
	check("their captain's pod is in the POD room", String(cc.lay[1]["walk"].get(cc._pod(), "")) == "POD")
	var again: Dictionary = cc._ship_deck(1)
	check("the same ship gives the same deck", again["rooms"] == cc.lay[1]["rooms"] and again["doors"] == cc.lay[1]["doors"])
	check("our deck faces theirs (bow to the right)", Rect2i(cc.lay[0]["rooms"]["BRIDGE"]).position.x > int(cc.lay[0]["W"]) / 2
		and Rect2i(cc.lay[1]["rooms"]["BRIDGE"]).position.x < int(cc.lay[1]["W"]) / 2)

func _mine_on(side: int) -> Array:
	var out: Array = []
	for i in cc._my_crew():
		if int(cc.crew[i]["ship"]) == side and float(cc.crew[i]["hp"]) > 0.0 and float(cc.crew[i]["fly"]) <= 0.0:
			out.append(i)
	return out

## step 2: orders reach their tiles, hold stands fast, retreat goes home, queued moves follow on
func _orders() -> void:
	check("boarding scene has no ship guns", not cc.has_method("_shoot") or cc.v3 != null)
	# take the whole crew home and hold the bridge seat out of it: a clean start on our own ship
	var home := _mine_on(0)
	check("our crew start aboard our ship", home.size() >= 3, str(home.size()))
	var sq: Array = home.slice(0, 2)
	cc._set_squad(sq)
	var tgt: Vector2i = cc.lay[0]["console"]["ENGINES"]
	cc._formation_move(sq, 0, tgt)
	await _until(func(): return sq.all(func(i): return String(cc.crew[i]["room"]) == "ENGINES" and float(cc.crew[i]["move"]) <= 0.0), 4000)
	var at := 0
	for i in sq:
		if String(cc.crew[i]["room"]) == "ENGINES" and float(cc.crew[i]["move"]) <= 0.0:
			at += 1
	check("a squad move order reaches the room's tiles", at == sq.size(), "%d of %d" % [at, sq.size()])
	# queued: ENGINES -> then the two rooms nearest it (on a full-size deck the far rooms are a long walk,
	# and the ship fight outside ends before anyone gets there)
	var near: Array = []
	for rn in cc.lay[0]["rooms"]:
		if rn != "ENGINES" and cc.sides[0]["rooms"].has(rn):
			near.append([Vector2(cc.lay[0]["console"][rn]).distance_to(Vector2(tgt)), rn])
	near.sort()
	var wp1: String = near[0][1]
	var wp2: String = near[1][1]
	cc.queue_move(sq, 0, cc.lay[0]["console"][wp1])
	cc.queue_move(sq, 0, cc.lay[0]["console"][wp2])
	await _until(func(): return sq.all(func(i): return String(cc.crew[i]["room"]) == wp2 and float(cc.crew[i]["move"]) <= 0.0), 4000)
	var med := 0
	for i in sq:
		if String(cc.crew[i]["room"]) == wp2:
			med += 1
	check("queued waypoints are walked in order to the last", med == sq.size(), "%d in %s" % [med, wp2])
	# hold: guard stance, not sent to repairs or repel
	cc.order_hold(sq)
	check("hold sets guard stance and a hold flag", bool(cc.crew[sq[0]]["hold"]) and String(cc.crew[sq[0]]["stance"]) == "guard")
	var r: Dictionary = cc.sides[0]["rooms"]["ENGINES"]
	r["hp"] = 1
	cc._auto_repair()
	check("a holding unit is not sent to repairs", String(cc.crew[sq[0]]["to_room"]) == wp2 and String(cc.crew[sq[1]]["to_room"]) == wp2)
	r["hp"] = cc.ROOM_HP
	# a new move ends the hold
	cc._move(sq[0], 0, "O2")
	check("a new order ends the hold", not bool(cc.crew[sq[0]]["hold"]))
	# saved squads
	cc._set_squad(sq)
	cc.save_squad(0)
	cc._set_squad([])
	cc.recall_squad(0)
	check("Ctrl+1 saves a squad and 1 picks it again", cc._squad().size() == sq.size())
	# retreat from their ship: board two across, then retreat brings them home
	var party: Array = _mine_on(0).slice(0, 2)
	cc._formation_move(party, 1, cc.lay[1]["console"]["ENGINES"])
	check("a right-click on their ship starts the crossing", bool(cc.crew[party[0]].get("xfer", false)) or float(cc.crew[party[0]]["fly"]) > 0.0)
	await _frames(60)
	cc.order_retreat(party)
	await _frames(600)
	var back := 0
	for i in party:
		if int(cc.crew[i]["ship"]) == 0:
			back += 1
	check("retreat brings the party back to our ship", back == party.size(), "%d of %d" % [back, party.size()])
	# touch: a tap on the floor with a squad picked gives a move (taps arrive as left clicks)
	cc._set_squad([party[0]])
	cc.cam_auto = false                        # look at their SHIELDS room (a full-size pair of decks is wider than the view)
	var taken: Dictionary = cc._taken(0, -1)
	var tile: Vector2i = cc.lay[0]["console"]["SHIELDS"]
	cc.paused = false
	cc.v3.cut_to(cc.v3.w3(0, Rect2(Rect2i(cc.lay[0]["rooms"]["SHIELDS"])).get_center()), 0.8)
	cc.v3.pan = Vector3.ZERO
	cc.v3.pan_to = Vector3.ZERO
	await _frames(90)                          # the camera eases over: on a full-size deck it has far to come
	var scr: Vector2 = cc.v3.world_to_screen(0, cc.v3.w3(0, Vector2(tile)))
	for tl in cc.lay[0]["tiles"]["SHIELDS"]:           # a free spot with no figure over it on screen (a tap on a figure picks them)
		var sp: Vector2 = cc.v3.world_to_screen(0, cc.v3.w3(0, Vector2(tl)))
		if not taken.has(tl) and cc._unit_at(sp, 0) < 0 and cc._unit_at(sp, 1) < 0:
			tile = tl
			scr = sp
			break
	var why := "u0 %d u1 %d at %s rect %s sq %s fly %s downed %s done %s" % [cc._unit_at(scr, 0), cc._unit_at(scr, 1), cc._to_world(scr), cc.sides[0]["rooms"]["SHIELDS"]["rect"], cc._squad(),
		cc.crew[party[0]]["fly"], cc.crew[party[0]].get("downed", false), cc.done]
	cc._left_click(scr, false)
	check("a tap on a room with a squad picked orders a move there", String(cc.crew[party[0]]["to_room"]) == "SHIELDS", String(cc.crew[party[0]]["to_room"]) + " " + why)

## step 3: cover halves gunfire, a flank adds 25% and ignores cover, a Vaurak blow shoves a holder
## out of a doorway, a Krellid flurry is weaker against armour, a doorway lets only one attacker in
func _tactics() -> void:
	var me: Dictionary = cc.crew[cc._my_crew()[0]].duplicate(true)
	var foe_i := -1
	for i in cc.crew.size():
		if int(cc.crew[i]["team"]) == 1:
			foe_i = i
			break
	var f: Dictionary = cc.crew[foe_i]
	var keep := f.duplicate(true)
	var L: Dictionary = cc.lay[0]
	var con: Vector2i = L["console"]["SHIELDS"]
	f["ship"] = 0
	f["room"] = "SHIELDS"
	f["move"] = 0.0
	f["stance"] = "attack"
	f["hold"] = false
	# a tile in the same room that is neither the console nor a door
	var open_t: Vector2i = con
	for tl in L["tiles"]["SHIELDS"]:
		if tl != con and not cc.door_tile(0, tl):
			open_t = tl
	me["ship"] = 0
	me["pos"] = Vector2(open_t)
	f["tile"] = open_t
	f["pos"] = Vector2(open_t) + Vector2(1, 0)
	f["face"] = Vector2(-1, 0)                  # facing me
	me["pos"] = Vector2(open_t)
	f["tile"] = Vector2i(f["pos"])
	var open_hit: float = cc.hit_mods(me, f, true)["mult"]
	f["tile"] = con
	f["pos"] = Vector2(con)
	me["pos"] = Vector2(con) + Vector2(-1, 0) if L["walk"].get(con + Vector2i(-1, 0), "") == "SHIELDS" else Vector2(con) + Vector2(1, 0)
	f["face"] = (Vector2(me["pos"]) - Vector2(f["pos"])).normalized()
	var cover_hit: float = cc.hit_mods(me, f, true)["mult"]
	check("cover halves gunfire", absf(cover_hit / open_hit - 0.5) < 0.01, "%.2f vs %.2f" % [cover_hit, open_hit])
	f["face"] = -f["face"]                       # looking the other way: I am behind them
	var flank_hit: float = cc.hit_mods(me, f, true)["mult"]
	check("a hit from behind adds 25% and ignores cover", absf(flank_hit / open_hit - 1.25) < 0.01, "%.2f vs %.2f" % [flank_hit, open_hit])
	# Krellid: armour hurts a flurry more
	me["race"] = "krellid"
	f["face"] = (Vector2(me["pos"]) - Vector2(f["pos"])).normalized()
	f["tile"] = open_t
	f["pos"] = Vector2(open_t) + Vector2(1, 0)
	me["pos"] = Vector2(open_t)
	f["st"]["armour"] = 0.0
	var bare: float = cc.hit_mods(me, f, false)["mult"]
	f["st"]["armour"] = 0.6
	var armd: float = cc.hit_mods(me, f, false)["mult"]
	check("a Krellid flurry loses more to armour", armd < bare * 0.8, "%.2f vs %.2f" % [armd, bare])
	# Vaurak shove: a holder on a doorway is thrown back into the room and loses the hold
	var dr: Array = L["doors"][0]
	var room_a: String = L["walk"].get(dr[0], "")
	var holder: Dictionary = me.duplicate(true)
	holder["race"] = "human"
	holder["ship"] = 0
	holder["room"] = room_a
	holder["tile"] = dr[0]
	holder["pos"] = Vector2(dr[0])
	holder["hold"] = true
	holder["stun"] = 0.0
	var brute: Dictionary = f.duplicate(true)
	brute["race"] = "vaurak"
	brute["pos"] = Vector2(dr[1])
	cc.vaurak_shove(brute, holder)
	check("a Vaurak heavy blow pushes the holder off the doorway", Vector2i(holder["tile"]) != dr[0] and not bool(holder["hold"]) and float(holder["stun"]) > 0.0, str(holder["tile"]))
	# restore the foe we borrowed
	for k in keep:
		f[k] = keep[k]

## a fresh boarding through the agreed hand-off, with one objective
func _new_boarding(obj: String) -> void:
	if is_instance_valid(enc):
		enc.queue_free()
		await _frames(2)
	GameState.ctx = {"contact": "vaurak_early"}
	enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await _frames(2)
	enc._go_hostile()
	var B = load("res://src/scenes/Boarding.gd")
	cc = B.start(enc, {"side": "attack", "objective": obj})
	enc.cc = cc
	cc.rng.seed = rng_seed
	cc.offered = true                          # no surrender offer: it would pause the clock we are testing
	cc.ai_t = 1e9                              # and no enemy orders: each test places everyone itself
	await _frames(2)

func _place(i: int, side: int, rn: String, k: int = 0) -> void:
	var m: Dictionary = cc.crew[i]
	var tl: Array = cc.lay[side]["tiles"][rn]
	m["ship"] = side
	m["to_ship"] = side
	m["room"] = rn
	m["to_room"] = rn
	m["tile"] = tl[k % tl.size()]
	m["dest"] = m["tile"]
	m["pos"] = Vector2(m["tile"])
	m["path"] = []
	m["move"] = 0.0
	m["fly"] = 0.0
	m["xfer"] = false

func _foes() -> Array:
	var out: Array = []
	for i in cc.crew.size():
		if int(cc.crew[i]["team"]) == 1:
			out.append(i)
	return out

## step 4: each objective wins (and defend can be lost), and the result reaches the encounter
func _objectives() -> void:
	# capture: two of ours alone on their bridge for 10 s; one foe left, stunned elsewhere
	await _new_boarding("capture")
	check("Boarding.start makes a boarding with an objective", cc != null and cc.objective == "capture")
	var mine: Array = cc._my_crew()
	_place(mine[0], 1, "BRIDGE", 0)
	_place(mine[1], 1, "BRIDGE", 1)
	var fo := _foes()
	for k in fo.size():
		if k == 0:
			_place(fo[k], 1, "ENGINES")
			cc.crew[fo[k]]["stun"] = 999.0
		else:
			cc.crew[fo[k]]["hp"] = 0.0
	var mid_ok := false
	for k in 360:
		await _step()
		if k == 150 and is_instance_valid(cc) and cc.done == "":
			mid_ok = cc.obj_t > 3.0 and cc.obj_t < 9.0
	check("holding their bridge counts up the 10 s", mid_ok)
	check("10 s on their bridge captures the ship, and the encounter gets the result", enc.cc == null, "cc still there" if enc.cc != null else "")
	# bonus: their reactor held 6 s shuts it down
	await _new_boarding("capture")
	mine = cc._my_crew()
	_place(mine[0], 1, "REACTOR")
	for i in _foes():
		_place(i, 1, "ENGINES", i)
		cc.crew[i]["stun"] = 999.0
	await _frames(300)
	check("6 s on their reactor: she is dead in space", bool(enc.dead) and cc.bonus_done)
	# defend: a boarder alone on our bridge for 10 s takes the ship
	await _new_boarding("defend")
	fo = _foes()
	_place(fo[0], 0, "BRIDGE")
	cc.crew[fo[0]]["stun"] = 0.0
	for k in range(1, fo.size()):
		cc.crew[fo[k]]["hp"] = 0.0
	for i in cc._my_crew():
		_place(i, 0, "MEDBAY", i)
		cc.crew[i]["stun"] = 999.0
	var lost := false
	for k in 480:
		await _step()
		if is_instance_valid(cc) and cc.done == "lost":
			lost = true
	check("defend: a boarder holding our bridge 10 s wins it for them", lost)
	# salvage: pick up a crate on their ship, bring it home
	await _new_boarding("salvage")
	check("salvage puts crates on their ship", cc.crates.size() >= 2)
	mine = cc._my_crew()
	var cr: Dictionary = cc.crates[0]
	var m: Dictionary = cc.crew[mine[0]]
	_place(mine[0], 1, cc.lay[1]["walk"][cr["tile"]])
	m["tile"] = cr["tile"]
	m["pos"] = Vector2(cr["tile"])
	for i in _foes():
		cc.crew[i]["stun"] = 999.0
	await _frames(3)
	var picked: bool = int(cr["carried"]) == mine[0]
	_place(mine[0], 0, cc._cargo_room())
	await _frames(3)
	check("a crate is picked up and counts when it reaches our ship", picked and bool(cr["delivered"]) and is_equal_approx(float(cc.get_meta("salvage_t", 0.0)), cc.CRATE_T))
	# rescue: reaching the prisoners frees them and they run for our airlock
	await _new_boarding("rescue")
	check("rescue puts two prisoners on their ship", cc.prisoners.size() == 2 and int(cc.crew[cc.prisoners[0]]["ship"]) == 1)
	mine = cc._my_crew()
	_place(mine[0], 1, "ENGINES", 3)
	for i in _foes():
		cc.crew[i]["stun"] = 999.0
	await _frames(4)
	var freed: bool = float(cc.crew[cc.prisoners[0]]["stun"]) < 100.0 and int(cc.crew[cc.prisoners[0]]["to_ship"]) == 0
	check("reaching the prisoners frees them and sends them home", freed)
	# the result handed back
	var res: Dictionary = cc.result_for("captured")
	check("the result carries outcome, prize, crew hurt and salvage", res.has("outcome") and res.has("prize") and res.has("crew_hurt") and res.has("salvage_t"))


## step 10: the briefing holds the fight until BEGIN
func _briefing() -> void:
	await _new_boarding("capture")
	cc._brief(true)
	check("the briefing pauses the boarding", cc.paused and cc.briefing != null)
	cc._begin()
	check("BEGIN starts it", not cc.paused and cc.briefing == null)


## step 12: veterancy carries from fight to fight on each crew member's own record
func _veterans() -> void:
	var s = GameState.ship
	if s.crew.is_empty():
		check("there is crew to test veterancy on", false)
		return
	s.crew[0]["missions"] = 4                 # one short of Veteran
	s.crew[0]["state"] = "ok"                 # fit (earlier fights in this suite can leave people wounded)
	await _new_boarding("capture")
	var i0 := -1
	for i in cc.crew.size():
		if cc.crew[i].has("src") and cc.crew[i]["src"] == s.crew[0]:
			i0 = i
	check("crew in a boarding carry their own record", i0 >= 0)
	if i0 < 0:
		return
	check("a Trained crew member hits 5% harder and has 105 health", is_equal_approx(float(cc.crew[i0]["rank_dmg"]), 1.05) and is_equal_approx(float(cc.crew[i0]["hp_max"]), 105.0))
	var res: Dictionary = cc.result_for("captured")
	var up: Array = cc._veterancy()
	check("winning adds a mission to each survivor", int(s.crew[0]["missions"]) == 5)
	check("…and names whoever went up a rank", up.has(String(cc.crew[i0]["name"])))
	check("a captured ship counts as a win", String(res["outcome"]) == "captured")


## the painted rigs in the boarding view: every body with a rig uses it, same height as the ruins, on the deck
func _figures() -> void:
	await _new_boarding("capture")
	if cc.v3 == null:
		check("the 3D view is up", false)
		return
	var FS = load("res://src/render/FighterSprites.gd")
	var RS = load("res://src/render/RigSprite3D.gd")
	var RF = load("res://src/render/RigFighter3D.gd")
	await _frames(4)
	var ok := true
	for i in cc.crew.size():
		if not FS.is_3d(cc.v3.crew_spr[i]):
			ok = false
	check("every fighter is a real 3D figure (their own model, else the mannequin)", ok)
	var own := 0
	var ours := 0
	for i in cc.crew.size():
		if int(cc.crew[i]["team"]) == 0:
			ours += 1
			if String(cc.v3.crew_spr[i].key) != "":
				own += 1
	check("every one of our crew wears their own Blender model", own == ours, "%d of %d" % [own, ours])
	# a figure whose spot is off the deck is drawn on the nearest floor tile
	var L: Dictionary = cc.lay[0]
	var off := Vector2(cc._airlock(0)) + Vector2(0, 1.4)    # just outside the hull by our airlock
	var p: Vector3 = cc.v3._on_floor(0, off, cc.v3.w3(0, off))
	var on_deck := false
	for tl in L["walk"]:
		if cc.v3.w3(0, Vector2(tl)).distance_to(p) < 0.01:
			on_deck = true
	check("a figure off the deck is drawn on the floor", on_deck)


## the owner's boarding: inside one ship only, under fog of war
func _one_ship() -> void:
	await _new_boarding("capture")
	check("attack: the fight is inside their ship", cc.one_ship == 1)
	var aboard := 0
	for i in cc._my_crew():
		if int(cc.crew[i]["ship"]) == 1 and Vector2(cc.crew[i]["tile"]).distance_to(Vector2(cc._airlock(1))) <= 3.0:
			aboard += 1
	check("our boarders start at their airlock", aboard >= 2, "%d" % aboard)
	check("only their ship is drawn", not (cc.v3.ships[0] as Node3D).visible and (cc.v3.ships[1] as Node3D).visible)
	var hidden_ok := true
	var any_hidden := false
	for i in cc.crew.size():
		var m: Dictionary = cc.crew[i]
		if int(m["team"]) == 1 and int(m["ship"]) == 1 and float(m["hp"]) > 0.0:
			var sees: bool = cc.v3.fog.now.has(Vector2i(m["tile"]))
			if cc.v3.crew_shown(i) != sees:
				hidden_ok = false
			if not sees:
				any_hidden = true
	check("their crew show only where we can see them", hidden_ok)
	check("…and some are out of sight at the start", any_hidden)
	var unseen := ""
	for rn in cc.lay[1]["rooms"]:
		if not cc.v3.room_seen(rn):
			unseen = rn
	check("rooms nobody has seen yet stay unknown", unseen != "")
	# defend: their boarders come in at our airlock
	await _new_boarding_defend()
	check("defend: the fight is inside our ship", cc.one_ship == 0 and (cc.v3.ships[0] as Node3D).visible and not (cc.v3.ships[1] as Node3D).visible)
	var in_ours := 0
	for i in _foes():
		if int(cc.crew[i]["ship"]) == 0:
			in_ours += 1
	check("defend: their boarders are aboard ours", in_ours >= 2, "%d" % in_ours)

func _new_boarding_defend() -> void:
	if is_instance_valid(enc):
		enc.queue_free()
		await _frames(2)
	GameState.ctx = {"contact": "vaurak_early"}
	enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await _frames(2)
	enc._go_hostile()
	var B = load("res://src/scenes/Boarding.gd")
	cc = B.start(enc, {"side": "defend", "objective": "defend"})
	enc.cc = cc
	cc.rng.seed = rng_seed
	cc.offered = true
	cc.ai_t = 1e9
	await _frames(2)


## X-COM casualties in a boarding: up to 8 board, the wounded stay home, downed / stabilised / killed, the report
func _casualties() -> void:
	var s = GameState.ship
	var st = GameState.story
	var tier0 := String(st.difficulty)
	st.difficulty = "core"
	var crew0: Array = s.crew.duplicate()
	while s.crew.size() < 9:
		var extra: Dictionary = (s.crew[0] as Dictionary).duplicate(true)
		extra["name"] = "Marine %d" % s.crew.size()
		extra["role"] = "Fighter"
		s.crew.append(extra)
	for m in s.crew:
		(m as Dictionary)["state"] = "ok"
	(s.crew[2] as Dictionary)["state"] = "wounded"
	var hurt_name: String = String(s.crew[2]["name"]).split(" ")[0]
	await _new_boarding("capture")
	var aboard: Array = _mine_on(1)
	check("up to 8 of ours board", aboard.size() == 8, str(aboard.size()))
	var hurt_in := false
	for i in cc._my_crew():
		if String(cc.crew[i]["name"]) == hurt_name:
			hurt_in = true
	check("the wounded stay home", not hurt_in)
	for i in _foes():
		cc.crew[i]["stun"] = 999.0
	var a: int = aboard[0]
	var b: int = aboard[1]
	var c: int = aboard[2]
	# everyone else far away from a; c next to b
	var tiles: Array = cc.lay[1]["walk"].keys()
	var far_t: Vector2i = tiles[0]
	var bt: Vector2i = tiles[tiles.size() - 1]
	for i in aboard:
		_place(i, 1, cc._room_near(1, bt))
		cc.crew[i]["tile"] = bt
		cc.crew[i]["pos"] = Vector2(bt)
		cc.crew[i]["stun"] = 999.0
	cc.crew[a]["tile"] = far_t
	cc.crew[a]["pos"] = Vector2(far_t)
	cc.crew[a]["hp"] = 0.0
	cc.crew[b]["hp"] = 0.0
	await _frames(2)
	check("at 0 health ours are downed, not dead", bool(cc.crew[a]["downed"]) and not bool(cc.crew[a]["dead"]))
	cc._move(a, 1, "BRIDGE")
	check("the downed can't be ordered to walk", (cc.crew[a]["path"] as Array).is_empty())
	cc.crew[a]["bleed"] = 1.0
	await _frames(int(30 * (cc.Downed.STAB_S + 0.4)))
	check("alone, they bleed out", bool(cc.crew[a]["dead"]))
	check("with a squadmate beside them for 3 s they are stabilised", bool(cc.crew[b]["stable"]) and not bool(cc.crew[b]["dead"]))
	var a_src: Dictionary = cc.crew[a]["src"]
	var b_src: Dictionary = cc.crew[b]["src"]
	var rows: Array = cc.squad_report()
	var res := {}
	for r in rows:
		res[String(r["name"])] = String(r["result"])
	check("the report: killed, wounded and fit", res.get(String(cc.crew[a]["name"]), "") == "killed" and res.get(String(cc.crew[b]["name"]), "") == "wounded" and res.values().has("ok"), str(res))
	check("the killed leave the roster", not s.crew.has(a_src))
	check("the stabilised come home wounded", String(b_src.get("state", "")) == "wounded")
	s.crew = crew0
	for m in s.crew:
		(m as Dictionary)["state"] = "ok"
	st.difficulty = tier0


## their captain: tougher, flees for the pod when it goes badly, can be cut off
func _captain() -> void:
	await _new_boarding("capture")
	check("their bridge has a captain", cc.captain_i >= 0 and bool(cc.crew[cc.captain_i].get("captain", false)) and float(cc.crew[cc.captain_i]["hp"]) > 100.0)
	var ci: int = cc.captain_i
	for i in _foes():
		if i != ci:
			cc.crew[i]["hp"] = 0.0
	for i in cc._my_crew():
		cc.crew[i]["stun"] = 999.0
		_place(i, 1, cc._room_near(1, cc._airlock(1)))
	cc.crew[ci]["stun"] = 0.0
	await _until(func(): return cc.captain_state != "", 90)
	check("with his crew down he runs for the escape pod", cc.captain_state == "fleeing" and not (cc.crew[ci]["path"] as Array).is_empty(), "%s, path %d" % [cc.captain_state, (cc.crew[ci]["path"] as Array).size()])
	check("…and the chase sum shows his time and ours", cc.chase_text().begins_with("he: "))
	# cut him off: one of ours steps beside him
	var me: int = cc._my_crew()[0]
	cc.crew[me]["pos"] = Vector2(cc.crew[ci]["pos"]) + Vector2(0.5, 0)
	await _frames(2)
	check("one of ours beside him catches him", cc.captain_state == "caught" and bool(cc.crew[ci]["yield"]))
	check("a caught captain is worth more", float(cc.result_for("captured")["reward_k"]) > 1.0)
	# let him go: he reaches the pod and his crew give up, for less
	await _new_boarding("capture")
	ci = cc.captain_i
	for i in _foes():
		if i != ci:
			cc.crew[i]["hp"] = 0.0
	for i in cc._my_crew():
		cc.crew[i]["stun"] = 999.0
		_place(i, 0, "MEDBAY", i)                  # nobody of ours anywhere near him
	cc.crew[ci]["stun"] = 0.0
	var res := {}
	enc.set_meta("res", null)
	await _until(func(): return not is_instance_valid(cc) or String(cc.done) != "", 30 * 60)
	check("if he reaches the pod the fight ends: they give up", is_instance_valid(cc) == false or String(cc.done) == "surrendered",
		"" if not is_instance_valid(cc) else "%s / %s at %s, pod %s, path %d, move %.1f, stun %.0f" % [cc.done, cc.captain_state, str(cc.crew[ci]["pos"]), str(cc._pod()), (cc.crew[ci]["path"] as Array).size(), float(cc.crew[ci]["move"]), float(cc.crew[ci]["stun"])])


## the autopilot on defence keeps sending idle defenders at the boarders (it used to send one, once, and stall)
func _autopilot_defend() -> void:
	await _new_boarding_defend()
	enc.autopilot = true
	cc.ai_t = 0.0
	var most := [0]                          # (a lambda can't assign to an outer variable: keep it in an array)
	await _until(func():
		var n := 0
		for j in cc._my_crew():
			if String(cc.crew[j].get("act", "")) in ["fight", "close_in"] or int(cc.crew[j].get("focus", -1)) >= 0:
				n += 1
		most[0] = maxi(int(most[0]), n)
		var up := 0
		for i in _foes():
			if int(cc.crew[i]["ship"]) == 0 and float(cc.crew[i]["hp"]) > 0.0:
				up += 1
		return up == 0 or String(cc.done) != "", 30 * 120)
	check("autopilot: more than one defender goes for the boarders", int(most[0]) >= 2, str(most[0]))
	var left := 0
	if is_instance_valid(cc):
		for i in _foes():
			if int(cc.crew[i]["ship"]) == 0 and float(cc.crew[i]["hp"]) > 0.0:
				left += 1
	check("autopilot: the boarders are dealt with instead of the fight stalling", not is_instance_valid(cc) or left == 0 or String(cc.done) != "", "%d left" % left)
	if is_instance_valid(enc):
		enc.autopilot = false
