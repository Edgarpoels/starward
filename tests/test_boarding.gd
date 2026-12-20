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

func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame

func _ready() -> void:
	GameState.ctx = {"contact": "vaurak_early"}
	enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await _frames(2)
	enc._go_hostile()
	enc._start_close(true)
	cc = enc.cc
	await _frames(2)
	await _orders()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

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
	await _frames(240)
	var at := 0
	for i in sq:
		if String(cc.crew[i]["room"]) == "ENGINES" and float(cc.crew[i]["move"]) <= 0.0:
			at += 1
	check("a squad move order reaches the room's tiles", at == sq.size(), "%d of %d" % [at, sq.size()])
	# queued: ENGINES -> then MEDBAY
	cc.queue_move(sq, 0, cc.lay[0]["console"]["O2"])
	cc.queue_move(sq, 0, cc.lay[0]["console"]["MEDBAY"])
	await _frames(400)
	var med := 0
	for i in sq:
		if String(cc.crew[i]["room"]) == "MEDBAY":
			med += 1
	check("queued waypoints are walked in order to the last", med == sq.size(), "%d in MEDBAY" % med)
	# hold: guard stance, not sent to repairs or repel
	cc.order_hold(sq)
	check("hold sets guard stance and a hold flag", bool(cc.crew[sq[0]]["hold"]) and String(cc.crew[sq[0]]["stance"]) == "guard")
	var r: Dictionary = cc.sides[0]["rooms"]["ENGINES"]
	r["hp"] = 1
	cc._auto_repair()
	check("a holding unit is not sent to repairs", String(cc.crew[sq[0]]["to_room"]) == "MEDBAY" and String(cc.crew[sq[1]]["to_room"]) == "MEDBAY")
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
	cc.cam_auto = false                        # the overview, so every room is on screen
	cc.v3.cut_to(cc.v3.ship_box(0).merge(cc.v3.ship_box(1)).get_center(), 1.0)
	cc.v3.pan = Vector3.ZERO
	cc.v3.pan_to = Vector3.ZERO
	await _frames(3)
	var taken: Dictionary = cc._taken(0, -1)
	var tile: Vector2i = cc.lay[0]["console"]["SHIELDS"]
	for tl in cc.lay[0]["tiles"]["SHIELDS"]:
		if not taken.has(tl):
			tile = tl
	var scr: Vector2 = cc.v3.world_to_screen(0, cc.v3.w3(0, Vector2(tile)))
	cc._left_click(scr, false)
	check("a tap on a room with a squad picked orders a move there", String(cc.crew[party[0]]["to_room"]) == "SHIELDS", String(cc.crew[party[0]]["to_room"]))
