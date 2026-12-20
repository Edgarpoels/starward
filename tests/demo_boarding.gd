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

func _process(delta: float) -> void:
	t += delta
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
