extends Node
## Presses the hangar's own buttons the way a player does: every bay, every part, every class, then FIT.
## A button that deletes itself while it is still being pressed is refused by the test engine ("Object is locked")
## and crashes the published game, so no old button may be left behind after a press (owner, 28 Dec: crash upgrading the lander).
var passes := 0
var fails := 0
func check(label: String, ok: bool, detail: String = "") -> void:
	if ok: passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _ready() -> void:
	GameState.testing = true
	GameState.new_game()
	GameState.story_start()
	var s = GameState.ship
	s.credits = 9.0e6
	for tr in s.xp if "xp" in s else []:
		s.xp[tr] = 1.0e6
	var hg = load("res://src/scenes/Hangar.gd").new()
	add_child(hg)
	hg.size = Vector2(640, 360)
	await get_tree().process_frame
	var fitted := 0
	for b in ["lander", "ship", "rover"]:
		hg._set_bay(b, true)
		await get_tree().process_frame
		for g in hg.BAYS[b]["groups"]:
			if not await _press(hg, hg.list, String(hg.NAMES.get(g, g)), "%s part %s" % [b, g]):
				continue
			for n in 6:
				if not await _press(hg, hg.detail, "C%d" % n, "%s %s class %d" % [b, g, n], true):
					continue
				var before: int = s.modules.size()
				var mods := str(s.modules)
				if await _press(hg, hg.detail, "Fit it", "%s %s fit %d" % [b, g, n], true):
					fitted += 1 if str(s.modules) != mods else 0
				check("modules sane", s.modules.size() >= before - 1)
	check("parts really were fitted", fitted >= 5, str(fitted))
	check("a lander engine was fitted", s.fitted_class("engine") >= 2, str(s.fitted_class("engine")))
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

func _find(root: Node, text: String) -> Button:
	for c in root.find_children("*", "Button", true, false):
		if not c.is_queued_for_deletion() and not (c as Button).disabled and (c as Button).text.trim_prefix("▶").strip_edges().begins_with(text):
			return c
	return null

func _press(hg, root: Node, text: String, what: String, may_miss := false) -> bool:
	var b := _find(root, text)
	if b == null:
		if not may_miss: check("found " + what, false, text)
		return false
	var id := b.get_instance_id()
	b.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	check("the pressed button is cleared away: " + what, not is_instance_id_valid(id))
	return true
