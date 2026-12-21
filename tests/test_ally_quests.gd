extends Node
## Ally artefact quests (src/sim/AllyQuests.gd), run with the game's autoloads:
##   godot --headless --path . res://tests/test_ally_quests.tscn
## Prints RESULT passes=N fails=M and quits.

const AllyQuests = preload("res://src/sim/AllyQuests.gd")
const SurfaceLife = preload("res://src/scenes/SurfaceLife.gd")

var passes := 0
var fails := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _ready() -> void:
	GameState.testing = true
	GameState.new_game()
	var st = GameState.story
	var gal = GameState.galaxy
	var s = GameState.ship
	check("each race has a lost relic", AllyQuests.relic_of("krellid") == "krell_chime" and AllyQuests.relic_of("oort") == "oort_beacon")
	check("no quest from a race that is not allied", AllyQuests.offer(st, gal, "krellid").is_empty())
	st.stand("krellid", 65.0)
	var q: Dictionary = AllyQuests.offer(st, gal, "krellid")
	check("an ally offers a quest for its relic", not q.is_empty() and q["artefact"] == "krell_chime", str(q))
	if q.is_empty():
		_end()
		return
	var b: Dictionary = gal.body(String(q["body"]))
	check("the quest world can be landed on", bool(b.get("landable", false)), String(b.get("world", "")))
	check("the relic is planted there", SurfaceLife.forced_artefact(String(q["body"])) == "krell_chime" and SurfaceLife.artefact_for(b, []) == "krell_chime")
	check("the same world every time", AllyQuests.pick_world(gal, "krellid") == String(q["body"]) or SurfaceLife.forced_artefact(AllyQuests.pick_world(gal, "krellid")) == "")
	check("the words say land anywhere and pulse-scan", AllyQuests.text(gal, "krellid", q).contains("Land anywhere") and AllyQuests.text(gal, "krellid", q).contains("pulse-scan"))
	check("one quest at a time", AllyQuests.offer(st, gal, "krellid").is_empty())
	check("not paid before the relic is found", AllyQuests.complete(st, s).is_empty())
	var mu: float = s.credits
	var sd: float = float(st.standing.get("krellid", 0.0))
	st.artefacts.append("krell_chime")              # the rover picks it up
	var paid: Array = AllyQuests.complete(st, s)
	check("found: the quest pays MU and standing", paid == ["krellid"] and s.credits - mu == AllyQuests.REWARD_MU and float(st.standing["krellid"]) - sd == AllyQuests.REWARD_STANDING, "%s %f" % [str(paid), s.credits - mu])
	check("the planted relic is cleared", SurfaceLife.forced_artefact(String(q["body"])) == "" and AllyQuests.active(st, "krellid").is_empty())
	check("paid once, never offered again", AllyQuests.complete(st, s).is_empty() and AllyQuests.offer(st, gal, "krellid").is_empty())
	_end()

func _end() -> void:
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
