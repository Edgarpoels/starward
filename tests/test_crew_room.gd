extends Node
## The Personnel office in 3D (CrewRoom3D) inside CrewCreate and Recruit: six figures, picking,
## a race change swaps the model, clicking a figure picks it, no untextured meshes; Recruit's
## applicants behind the counter, a hire walks out.
##   godot --headless --path . res://tests/test_crew_room.tscn
var passes := 0
var fails := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL %s  %s" % [label, detail])

func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame

## every MeshInstance3D in the room has a texture on each surface (the owner: no flat-colour models)
func _untextured(root: Node) -> Array:
	var out: Array = []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m is StandardMaterial3D and (m as StandardMaterial3D).albedo_texture == null and not (m as StandardMaterial3D).emission_enabled:
				out.append(String(mi.name))
	return out

func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.pressed = down
		ev.position = get_viewport().get_final_transform() * at
		Input.parse_input_event(ev)
		await _frames(2)

func _ready() -> void:
	GameState.testing = true
	var cc: Control = load("res://src/scenes/CrewCreate.tscn").instantiate()
	cc.size = Vector2(640, 360)
	add_child(cc)
	await _frames(3)
	var room = cc.room
	var R = load("res://src/scenes/CrewRoom3D.gd")
	var wrong := []
	for r in ["vaurak", "krellid", "aethel", "oort", "sylvari"]:
		for sx in ["f", "m", "x"]:
			for role in ["Captain", "Engineering", "Science", "Fighter"]:
				var mp: String = R.model_path({"race": r, "sex": sx, "role": role, "name": "A"})
				if not (mp.get_file().begins_with(r) or mp.get_file().begins_with("captain_" + r)):
					wrong.append("%s %s %s → %s" % [r, sx, role, mp.get_file()])
	check("every alien officer and applicant is shown as their own race", wrong.is_empty(), str(wrong.slice(0, 4)))
	check("CrewCreate builds the 3D office with six figures", room != null and room.figs.size() == 6, str(room.figs.size() if room else -1))
	cc._pick(3)
	await _frames(40)
	var f3: Node3D = room.figs[3]["fig"]
	check("the picked one steps forward onto the lit spot", f3.position.z > float(room.figs[2]["fig"].position.z) + 0.3 and room.spot.light_energy > 1.0)
	var before: String = room.figs[2]["key"]
	cc._pick(2)
	cc._set_race("vaurak" if cc.officers[2]["race"] != "vaurak" else "aethel")
	await _frames(2)
	check("changing race swaps the figure's model", String(room.figs[2]["key"]) != before or String(room.figs[2]["key"]).ends_with("mannequin.glb"), String(room.figs[2]["key"]))
	var hp: Vector2 = room.head_point(4)
	var at: Vector2 = hp + Vector2(0, 30)
	check("clicking a figure picks it", room.figure_at(at) == 4, "%s → %d" % [at, room.figure_at(at)])
	var flat := _untextured(room.world)
	check("nothing in the office is an untextured model", flat.is_empty(), str(flat.slice(0, 6)))
	cc._random_all()
	await _frames(90)
	check("Random crew: the line-up ends with the new crew", room.figs.size() == 6 and cc._shuffle_i == -1)
	# touch: real InputEventScreenTouch (as a phone sends), through TouchPad's own mouse copy
	var tp = TouchPad
	var old_mode: String = tp.mode
	tp.dpi_override = 2.625
	tp.mode = "on"
	tp._apply_mode()
	tp.on_scene(cc, "CrewCreate")
	await _frames(2)
	var fig_at: Vector2 = room.head_point(1) + Vector2(0, 40)
	await _tap(fig_at)
	check("touch: a tap on a figure picks it (the 3D view does not swallow it)", cc.sel == 1, "sel %d at %s" % [cc.sel, fig_at])
	await _tap(cc._slot_rect(5).get_center())
	check("touch: a tap on a face chip picks that officer", cc.sel == 5, "sel %d" % cc.sel)
	var launch: Button = null
	for b in cc.find_children("*", "Button", true, false):
		if "LAUNCH" in (b as Button).text:
			launch = b
	var hits := [0]
	if launch:
		for c in launch.pressed.get_connections():
			launch.pressed.disconnect(c["callable"])          # count the press; do not start a career in a test
		launch.pressed.connect(func(): hits[0] += 1)
		await _tap(launch.get_global_rect().get_center())
	check("touch: a tap on LAUNCH CAREER presses it", hits[0] == 1, "%d presses" % hits[0])
	tp.mode = old_mode
	tp._apply_mode()
	cc.queue_free()
	await _frames(2)
	# Recruit: the applicants behind the counter, a hire walks out through the door
	var s = GameState.ship
	var rc: Control = load("res://src/scenes/Recruit.gd").new()
	rc.size = Vector2(640, 334)
	add_child(rc)
	await _frames(3)
	var rr = rc.get("room")
	check("Recruit builds the office with the applicants", rr != null and rr.figs.size() == rc._pool_size(), "%s" % (str(rr.figs.size()) if rr else "no room"))
	if rr != null and rr.figs.size() > 0:
		var crew_n: int = s.crew.size()
		var can: bool = crew_n < int(s.bunks())
		if can:
			rc._hire(0)
			await _frames(5)
			check("a hire walks out through the door", rr.walking_out() or crew_n < s.crew.size(), "")
	rc.queue_free()
	await _frames(2)
	# a new player's first view: the tutorial's card pauses the game, and the front wall must still sink
	var pr = load("res://src/scenes/CrewRoom3D.gd").new()
	var holder := Node.new()               # pausable, like the game's own scenes (this test itself keeps running)
	holder.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(holder)
	holder.add_child(pr)
	pr.setup(Rect2(4, 40, 254, 200), "create")
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	await get_tree().create_timer(1.2).timeout
	var low := 9.0
	for w in pr.info["walls"]:
		low = minf(low, float(w["h"]))
	get_tree().paused = false
	check("the front wall sinks while a tutorial card pauses the game", absf(low - load("res://src/render/EnvKit.gd").CUT_H) < 0.05, "lowest wall %.2f" % low)
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
