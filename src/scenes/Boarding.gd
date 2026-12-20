extends RefCounted
## The boarding hand-off agreed with the fight session (docs/boarding-ruins-plan.md §4).
##
##   var scene = Boarding.start(encounter, {"side": "attack" | "defend", ...})
##   ...the RTS boarding runs inside the encounter; when it ends it calls
##   encounter.boarding_done(result) if the encounter has it, else encounter.close_done(how).
##
## result = {outcome: captured | disabled | repelled | lost | retreated, how, prize, crew_hurt, salvage_t, time_s}
## The scene is CloseCombat.gd (kept under that name while Encounter still loads it): squads, doors,
## the fight rules and the HD-2D view. Ship guns are not part of it: space fights are decided in space.

const CloseCombat = preload("res://src/scenes/CloseCombat.gd")

static func start(enc: Node, p: Dictionary = {}) -> Node:
	var cc = CloseCombat.new()
	cc.setup(enc)
	cc.boarding = String(p.get("side", "attack")) == "attack"
	cc.set_meta("params", p)
	enc.add_child(cc)
	return cc

## end a boarding from outside (the space side ends it): the scene reports as if it had finished
static func finish(cc: Node, how: String) -> void:
	if is_instance_valid(cc) and String(cc.done) == "":
		cc._finish(how)
