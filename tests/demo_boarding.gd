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
		cc._begin()
	var due := 3.5 + 7.0 * (leg + 1)
	if t > due and leg + 1 < route.size() and cc.one_ship == 1:
		leg += 1
		for i in cc._my_crew():
			if int(cc.crew[i]["ship"]) == 1 and float(cc.crew[i]["hp"]) > 0.0:
				cc._move(i, 1, route[leg])
		cc._say("Squad: on to their %s." % route[leg])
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
