extends Node
## A recorded demo of the owner's boarding: inside their ship only, under fog of war.
##   godot --path . res://tests/demo_boarding.tscn -- --boardone [--defend]
## The squad clears the rooms nearest their airlock, then takes the bridge.

var enc: Node
var cc: Node
var t := 0.0
var route: Array = []
var leg := -1

func _ready() -> void:
	GameState.ctx = {"contact": "vaurak_early"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--contact="):
			GameState.ctx = {"contact": a.substr(10)}      # another race's ship (its own deck plan)
	enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await get_tree().process_frame
	await get_tree().process_frame
	enc._go_hostile()
	var defend := "--defend" in OS.get_cmdline_user_args()
	cc = load("res://src/scenes/Boarding.gd").start(enc, {"side": "defend" if defend else "attack", "objective": "defend" if defend else "capture"})
	enc.cc = cc
	cc.offered = true
	if "--casualty" in OS.get_cmdline_user_args():
		for i in cc.crew.size():
			if int(cc.crew[i]["team"]) == 1:
				cc.crew[i]["hp"] = 35.0               # a winnable fight: only the scripted casualty goes down
	if "--duel" in OS.get_cmdline_user_args():
		_duel_setup()
		return
	if "--firefight" in OS.get_cmdline_user_args():
		_firefight_setup()
		return
	if "--siege" in OS.get_cmdline_user_args():
		_siege_setup()
		return
	if "--perf" in OS.get_cmdline_user_args():
		_perf_setup()
		return
	if "--locks" in OS.get_cmdline_user_args():
		_locks_setup()
		return
	if "--forgeshot" in OS.get_cmdline_user_args():
		_forge_setup()
		return
	if "--bridgeshot" in OS.get_cmdline_user_args():
		_bridge_setup()
		return
	# their rooms by walking distance from the airlock, then the bridge last
	var side: int = cc.one_ship
	var al: Vector2i = cc._airlock(side)
	var rooms: Array = []
	for rn in cc.lay[side]["rooms"]:
		if rn == "BRIDGE":
			continue
		var r: Rect2i = cc.lay[side]["rooms"][rn]
		rooms.append([Vector2(r.get_center()).distance_to(Vector2(al)), rn])
	rooms.sort()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--via=") and cc.lay[side]["rooms"].has(a.substr(6)):
			route.append(a.substr(6))                # a room to pass on the way (e.g. the Pyre forge)
	if not "--corebreach" in OS.get_cmdline_user_args() and route.is_empty():
		for k in mini(2, rooms.size()):
			route.append(rooms[k][1])
	route.append("BRIDGE")

var seen_lines := 0
func _process(delta: float) -> void:
	t += delta
	if is_instance_valid(cc) and cc.log_lines.size() > 0 and String(cc.log_lines[-1]) != str(get_meta("last", "")):
		set_meta("last", String(cc.log_lines[-1]))
		print("SAY %.1f %s" % [t, cc.log_lines[-1]])
	if not is_instance_valid(cc):
		return
	if cc.briefing != null and t > 2.5:
		if "--corebreach" in OS.get_cmdline_user_args():
			cc._breach_core()                        # the loud way in: cut through the hull at their reactor
		elif "--hangar" in OS.get_cmdline_user_args():
			cc._land_hangar()                        # our lander sets down in their hangar
		else:
			cc._begin()
	var via := false
	for a in OS.get_cmdline_user_args():
		via = via or String(a).begins_with("--via=")
	var due := 3.5 + (20.0 if via else 7.0) * (leg + 1)          # a full-size deck: give a stop on the way time to be reached
	if t > due and leg + 1 < route.size() and cc.one_ship == 1:
		leg += 1
		for i in cc._my_crew():
			if int(cc.crew[i]["ship"]) == 1 and float(cc.crew[i]["hp"]) > 0.0:
				cc._move(i, 1, route[leg])
		cc._say("Squad: on to their %s." % String(cc.NAMES.get(route[leg], route[leg])))
	if "--siege" in OS.get_cmdline_user_args():
		_siege(delta)
		return
	if "--perf" in OS.get_cmdline_user_args():
		_perf(delta)
		return
	if "--locks" in OS.get_cmdline_user_args():
		_locks(delta)
		return
	# --casualty: in the first real fight one of ours goes down, and the nearest squadmate runs to them
	if "--casualty" in OS.get_cmdline_user_args() and cc.one_ship == 1:
		_casualty()
	if cc.one_ship == 0 and t > 4.0 and leg < 0:
		leg = 0
		cc._order_repel()

func _physics_process(_d: float) -> void:
	if "--dbg" in OS.get_cmdline_user_args() and is_instance_valid(cc) and int(t * 15) % 45 == 0:
		var out := []
		for i in cc._my_crew():
			var m: Dictionary = cc.crew[i]
			out.append("%s s%d %s f%.1f mv%.1f" % [m["name"], m["ship"], str(m["tile"]), float(m["fly"]), float(m["move"])])
		print("t=%.1f fog_now=%d pan=%s c=%s %s" % [t, cc.v3.fog.now.size(), str(cc.v3.pan), str(cc.v3._centre()), " | ".join(out)])


var victim := -1
var medic := -1
func _casualty() -> void:
	if victim < 0:
		for i in cc._my_crew():
			var m: Dictionary = cc.crew[i]
			if int(m["ship"]) == 1 and String(m.get("act", "")) == "fight" and float(m["hp"]) > 0.0:
				victim = i
				m["hp"] = minf(float(m["hp"]), 3.0)       # the next blow puts them down
				break
		return
	var v: Dictionary = cc.crew[victim]
	if not bool(v.get("downed", false)) or bool(v.get("stable", false)) or bool(v.get("dead", false)):
		return
	if medic < 0:
		var bd := INF
		for i in cc._my_crew():
			var o: Dictionary = cc.crew[i]
			if i != victim and int(o["ship"]) == 1 and float(o["hp"]) > 0.0:
				var d := Vector2(o["pos"]).distance_to(Vector2(v["pos"]))
				if d < bd:
					bd = d
					medic = i
		if medic >= 0:
			cc._say("%s is down: %s, get to them!" % [v["name"], cc.crew[medic]["name"]])
	if medic >= 0:
		var o2: Dictionary = cc.crew[medic]
		if Vector2(o2["pos"]).distance_to(Vector2(v["pos"])) > 1.2 and (o2["path"] as Array).is_empty():
			o2["path"] = cc._path(1, o2["tile"], v["tile"])
			o2["move"] = 1.0
			o2["hold"] = true

func _exit_tree() -> void:
	if is_instance_valid(cc):
		print("LOG ", " | ".join(cc.log_lines))
		for i in cc._my_crew():
			var m: Dictionary = cc.crew[i]
			print("CREW %s hp %.0f downed %s stable %s dead %s" % [m["name"], m["hp"], m.get("downed", false), m.get("stable", false), m.get("dead", false)])


## --duel: two of ours walk through a door into a room where two of theirs wait; fists and blades only
var duel_room := ""
func _duel_setup() -> void:
	var side := 1
	var ours: Array = []
	for i in cc._my_crew():
		if int(cc.crew[i]["ship"]) == side:
			ours.append(i)
	var theirs: Array = []
	for i in cc.crew.size():
		if int(cc.crew[i]["team"]) == 1:
			theirs.append(i)
	# everyone else waits on the other ship, out of the picture
	var park: Vector2i = cc.lay[0]["walk"].keys()[0]
	for k in range(2, ours.size()):
		_park(ours[k], 0, park)
	for k in range(2, theirs.size()):
		_park(theirs[k], 0, park)
	# the room next to the airlock's room, through a door
	# the nearest real room to the airlock that is not the one they stand in: they go through its door
	var al: Vector2i = cc._airlock(side)
	var here := String(cc.crew[ours[0]]["room"])
	var bd := INF
	for rn in cc.lay[side]["rooms"]:
		if rn == here or not cc.sides[side]["rooms"].has(rn):
			continue
		var r: Rect2i = cc.lay[side]["rooms"][rn]
		var d := Vector2(r.get_center()).distance_to(Vector2(al))
		if d < bd:
			bd = d
			duel_room = rn
	var tl: Array = cc.lay[side]["tiles"][duel_room]
	for k in 2:
		var j: int = theirs[k]
		var m: Dictionary = cc.crew[j]
		m["ship"] = side
		m["to_ship"] = side
		m["room"] = duel_room
		m["to_room"] = duel_room
		m["tile"] = tl[(k * 2) % tl.size()]
		m["pos"] = Vector2(m["tile"])
		m["path"] = []
		m["move"] = 0.0
		m["fly"] = 0.0
	for j in ours.slice(0, 2) + theirs.slice(0, 2):
		var m: Dictionary = cc.crew[j]
		m["hp"] = 100.0
		if m.has("st"):
			m["st"]["gun"] = ""                     # hand to hand only, to show the melee
		if m.has("gear"):
			m["gear"]["gun"] = ""
	cc.ai_t = 1e9
	route = [duel_room]

## --firefight: five of ours and five of theirs in one room, each with a different weapon in their hands
func _firefight_setup() -> void:
	var side := 1
	var ours: Array = []
	var theirs: Array = []
	for i in cc.crew.size():
		if int(cc.crew[i]["team"]) == 1:
			theirs.append(i)
		else:
			ours.append(i)
	var off := 1 << 20
	for rn in cc.lay[side]["rooms"]:                 # an ordinary room, about 20 tiles
		if cc.sides[side]["rooms"].has(rn) and absi((cc.lay[side]["tiles"][rn] as Array).size() - 20) < off:
			off = absi((cc.lay[side]["tiles"][rn] as Array).size() - 20)
			duel_room = rn
	var tl: Array = (cc.lay[side]["tiles"][duel_room] as Array).duplicate()
	tl.sort_custom(func(a, b): return a.x * 100 + a.y < b.x * 100 + b.y)
	var kits := [{"gun": "rifle_t4~3.burn", "armour": "armour_t5", "head": "head_t5", "legs": "legs_t5"}, {"gun": "", "hand": "greatblade_t3~3.leech", "armour": "armour_t7~4.hard", "head": "head_t7", "legs": "legs_t7"},
		{"gun": "grenadier_t3", "armour": "armour_3", "head": "head_t3"}, {"gun": "marksman_t6", "head": "head", "legs": "legs_t3"}, {"gun": "", "hand": "polearm_t5", "armour": "armour_2", "legs": "legs_t2"}]
	var park: Vector2i = cc.lay[0]["walk"].keys()[0]
	for k in ours.size():
		if k < 5:
			_put(ours[k], side, duel_room, tl[k * 2 % tl.size()])
			var g: Dictionary = (cc.crew[ours[k]]["gear"] as Dictionary).duplicate()
			g.merge(kits[k], true)
			cc._set_gear(cc.crew[ours[k]], g)
			cc.crew[ours[k]]["hp"] = 160.0
			cc.crew[ours[k]]["hp_max"] = 160.0
		else:
			_park(ours[k], 0, park)
	for k in theirs.size():
		if k < 5:
			_put(theirs[k], side, duel_room, tl[tl.size() - 1 - k * 2])
			cc.crew[theirs[k]]["hp"] = 160.0
		else:
			_park(theirs[k], 0, park)
	cc.ai_t = 1e9
	route = [duel_room]

func _park(i: int, side: int, tl: Vector2i) -> void:
	var m: Dictionary = cc.crew[i]
	m["ship"] = side
	m["to_ship"] = side
	m["tile"] = tl
	m["pos"] = Vector2(tl)
	m["path"] = []
	m["move"] = 0.0
	m["stun"] = 9999.0
	m["room"] = cc._room_near(side, tl) if cc.has_method("_room_near") else m["room"]
	m["to_room"] = m["room"]


## --siege: one of ours meets three of theirs at once (three tells to read), rolls out of one,
## help arrives, and when his crew are down their captain runs for the pod and is cut off
var sv := -1
var helpers: Array = []
var grunts: Array = []
var interceptor := -1
var rolled := false
var helped := false
var chased := false
func _siege_setup() -> void:
	var side := 1
	var ours: Array = []
	for i in cc._my_crew():
		if int(cc.crew[i]["ship"]) == side:
			ours.append(i)
	var theirs: Array = []
	for i in cc.crew.size():
		if int(cc.crew[i]["team"]) == 1 and i != cc.captain_i:
			theirs.append(i)
	var park: Vector2i = cc.lay[0]["walk"].keys()[0]
	var al: Vector2i = cc._airlock(side)
	var bd := INF
	for rn in cc.lay[side]["rooms"]:
		if rn == "BRIDGE" or not cc.sides[side]["rooms"].has(rn):
			continue
		var r: Rect2i = cc.lay[side]["rooms"][rn]
		var d := Vector2(r.get_center()).distance_to(Vector2(al))
		if d < bd:
			bd = d
			duel_room = rn
	var tl: Array = cc.lay[side]["tiles"][duel_room]
	sv = ours[0]
	helpers = ours.slice(1, 3)
	interceptor = ours[3] if ours.size() > 3 else -1
	for k in range(4, ours.size()):
		_park(ours[k], 0, park)
	grunts = theirs.slice(0, 3)
	for k in range(3, theirs.size()):
		_park(theirs[k], 0, park)
	_put(sv, side, duel_room, tl[tl.size() / 2])
	cc.crew[sv]["hp"] = 220.0
	cc.crew[sv]["hp_max"] = 220.0
	for k in grunts.size():
		_put(grunts[k], side, duel_room, tl[(k * 3 + 1) % tl.size()])
		cc.crew[grunts[k]]["hp"] = 50.0
		if cc.crew[grunts[k]].has("st"):
			cc.crew[grunts[k]]["st"]["melee"] = float(cc.crew[grunts[k]]["st"]["melee"]) * 0.35   # a demo: she should live to roll
	for h in helpers:
		cc.crew[h]["stun"] = 4.0                     # help is a few seconds away
	if interceptor >= 0:
		var pod: Vector2i = cc._pod()
		_put(interceptor, side, cc._room_near(side, pod), pod)
		cc.crew[interceptor]["stun"] = 9999.0          # waits by the pod until their captain runs
	for j in [sv] + helpers + grunts + ([interceptor] if interceptor >= 0 else []) + [cc.captain_i]:
		var m: Dictionary = cc.crew[j]
		if m.has("st"):
			m["st"]["gun"] = ""
		if m.has("gear"):
			m["gear"]["gun"] = ""
	cc.crew[cc.captain_i]["stun"] = 9999.0           # their captain holds his bridge until his crew are down
	cc.ai_t = 1e9

func _put(i: int, side: int, rn: String, tl: Vector2i) -> void:
	var m: Dictionary = cc.crew[i]
	m["ship"] = side
	m["to_ship"] = side
	m["room"] = rn
	m["to_room"] = rn
	m["tile"] = tl
	m["pos"] = Vector2(tl)
	m["dest"] = Vector2(tl)
	m["path"] = []
	m["move"] = 0.0
	m["fly"] = 0.0

func _siege(_delta: float) -> void:
	# a roll out of the first blow that locks on, once she has read a couple of tells
	if not rolled and t > 5.0:
		for g in grunts:
			var sf = cc.crew[g].get("strike", null)
			if sf != null and is_same(cc.crew[g].get("strike_on", null), cc.crew[sv]) and String(sf["state"]) == "windup" and int(sf["tick"]) >= int(sf["clock"]["lock"]):
				cc.dodge(sv)
				cc._say("%s rolls out of the line!" % cc.crew[sv]["name"])
				rolled = true
				break
	if cc.captain_state == "" and float(cc.crew[cc.captain_i]["stun"]) > 100.0:
		var up := 0
		for g in grunts:
			if float(cc.crew[g]["hp"]) > 0.0:
				up += 1
		if up == 0:
			cc.crew[cc.captain_i]["stun"] = 0.0
	if not helped and t > 6.0:
		helped = true
		for h in helpers:
			cc.crew[h]["stun"] = 0.0
			cc._move(h, 1, duel_room)
		cc._say("Help is on the way!")
	if cc.captain_state == "fleeing" and not chased and interceptor >= 0:
		chased = true
		var cpt: Dictionary = cc.crew[cc.captain_i]
		var o: Dictionary = cc.crew[interceptor]
		o["stun"] = 0.0
		var path: Array = cpt["path"]
		var cut: Vector2i = path[maxi(0, path.size() - 3)] if not path.is_empty() else cc._pod()
		o["path"] = cc._path(1, o["tile"], cut)
		o["move"] = 1.0
		o["run"] = true
		o["hold"] = true
		cc._say("%s moves to cut him off." % o["name"])


## --perf: the worst case on screen: all 8 of ours and all of theirs in one room and the next,
## fighting; prints triangles drawn, draw calls and frame time once things are moving
var perf_n := 0
var perf_tris := 0.0
var perf_calls := 0.0
var perf_ms := 0.0
func _perf_setup() -> void:
	var side := 1
	var al: Vector2i = cc._airlock(side)
	var rn: String = cc._room_near(side, al)
	var tl: Array = cc.lay[side]["tiles"][rn]
	var k := 0
	for i in cc.crew.size():
		_put(i, side, rn, tl[k % tl.size()])
		k += 1
	cc.ai_t = 1e9
func _perf(delta: float) -> void:
	if t < 4.0:
		return
	perf_n += 1
	perf_tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	perf_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	perf_ms += delta * 1000.0 if false else Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	if perf_n == 60:
		var figs := 0
		for i in cc.crew.size():
			if cc.v3.crew_spr.has(i) and (cc.v3.crew_spr[i] as Node3D).visible:
				figs += 1
		print("PERF figures %d · triangles/frame %d · draw calls %d · process %.1f ms/frame · fps %d · nodes %d · their deck %d × %d m" % [figs, int(perf_tris / perf_n), int(perf_calls / perf_n), perf_ms / perf_n, int(Performance.get_monitor(Performance.TIME_FPS)),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(cc.lay[1]["W"]) * 2, int(cc.lay[1]["H"]) * 2])

## --locks: the squad waits in a room near a RED-locked door with the RED card's carrier; he is beaten,
## drops the card, one of ours picks it up, the squad swipes into the RED room, then goes for the
## bridge, whose GOLD door they have no card for: they cut it
var lk_room := ""
var lk_step := 0
func _locks_setup() -> void:
	var side := 1
	var L: Dictionary = cc.lay[side]
	var red_dk := ""
	for dk in L["locks"]:
		if String(L["locks"][dk].get("colour", "")) == "RED":
			red_dk = dk
	lk_room = L["locks"][red_dk]["room"]
	var rr: Rect2i = L["rooms"][lk_room]
	var stage := ""
	var bd := INF
	for rn in L["rooms"]:
		if rn in ["BRIDGE", lk_room, "ENGINES", "HANGAR"] or cc.lay[side]["locks"].values().any(func(v): return String(v["room"]) == rn):
			continue
		var d := Vector2(Rect2i(L["rooms"][rn]).get_center()).distance_to(Vector2(rr.get_center()))
		if d < bd:
			bd = d
			stage = rn
	var tl: Array = L["tiles"][stage]
	var k := 0
	for i in cc._my_crew():
		if int(cc.crew[i]["ship"]) == side:
			_put(i, side, stage, tl[k % tl.size()])
			k += 1
	var park: Vector2i = L["console"]["ENGINES"]
	for i in cc.crew.size():
		var m: Dictionary = cc.crew[i]
		if int(m["team"]) != 1 or i == cc.captain_i:
			continue
		if String(m.get("card", "")) == "RED":
			_put(i, side, stage, tl[(k + 2) % tl.size()])
			m["hp"] = 25.0
		else:
			_put(i, side, "ENGINES", park)
			m["stun"] = 1e9
	cc.ai_t = 1e9
	cc._say("Squad: in %s. Their RED card is on that man." % cc._where(side, stage, stage))
func _locks(_delta: float) -> void:
	var side := 1
	if lk_step == 0 and not cc.card_drops.is_empty():
		var cd: Dictionary = cc.card_drops[0]
		var i: int = cc._my_crew()[0]
		cc._move_tile(i, side, String(cc.lay[side]["walk"].get(cd["tile"], cc.crew[i]["room"])), Vector2i(cd["tile"]))
		lk_step = 1
	elif lk_step == 1 and cc.cards.has("RED"):
		cc._formation_move(cc._my_crew(), side, cc.lay[side]["console"][lk_room])
		cc._say("Squad: into %s with the RED card." % cc._where(side, lk_room, lk_room))
		lk_step = 2
	elif lk_step == 2 and t > 24.0:
		cc._formation_move(cc._my_crew(), side, cc.lay[side]["console"]["BRIDGE"])
		cc._say("Squad: on to %s." % cc._where(side, "BRIDGE", "the bridge"))
		lk_step = 3

## --forgeshot: the squad stands in the Pyre forge (start with --contact=pyre_early --focus=FORGE),
## their crew held at the stern, so the forge and the vents round it can be seen and scored
func _forge_setup() -> void:
	var side := 1
	var L: Dictionary = cc.lay[side]
	if not L["rooms"].has("FORGE"):
		return
	var tl: Array = L["tiles"]["FORGE"]
	var k := 0
	for i in cc._my_crew():
		if int(cc.crew[i]["ship"]) == side:
			_put(i, side, "FORGE", tl[(k * 3) % tl.size()])
			k += 1
	for i in cc.crew.size():
		if int(cc.crew[i]["team"]) == 1:
			_put(i, side, "ENGINES", L["console"]["ENGINES"])
			cc.crew[i]["stun"] = 1e9
	cc.ai_t = 1e9

## --bridgeshot (with --focus=BRIDGE): the fixed bridge view, four of ours against their captain and
## two of his crew in their bridge; everyone else held at the stern
func _bridge_setup() -> void:
	var side := 1
	var L: Dictionary = cc.lay[side]
	var r: Rect2i = L["rooms"]["BRIDGE"]
	var k := 0
	for i in cc._my_crew():
		if int(cc.crew[i]["ship"]) != side:
			continue
		if k < 4:
			_put(i, side, "BRIDGE", Vector2i(r.end.x - 2, r.position.y + 1 + k))
		else:
			_put(i, side, "ENGINES", L["console"]["ENGINES"])
			cc.crew[i]["stun"] = 1e9
		k += 1
	var n := 0
	for i in cc.crew.size():
		var m: Dictionary = cc.crew[i]
		if int(m["team"]) != 1:
			continue
		if i == cc.captain_i or n < 2:
			_put(i, side, "BRIDGE", Vector2i(r.position.x + 1 + (n % 2), r.position.y + 2 + n))
			if i != cc.captain_i:
				n += 1
		else:
			_put(i, side, "ENGINES", L["console"]["ENGINES"])
			m["stun"] = 1e9
	cc.ai_t = 1e9
	cc.offered = true
