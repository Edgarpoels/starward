extends Node
## How a boarding goes when one person is walked by hand and the rest come along, against the old way (everyone
## picked and sent). No picture, so quick: godot --headless --path . --fixed-fps 60 res://tests/probe_board_drive.tscn -- --boardtest
##   --contact=vaurak_early  --mode=walk | orders  --seeds=4  --tier=core
func _ready() -> void:
	var o := {"contact": "vaurak_early", "mode": "walk", "seeds": "4", "tier": "core"}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv.size() == 2:
			o[kv[0]] = kv[1]
	var won := 0
	for sd in int(o["seeds"]):
		GameState.new_game()
		GameState.testing = true
		GameState.auto_pause = false
		GameState.story.difficulty = o["tier"]
		Pad.fake = true
		GameState.ship.arm_crew()                   # (--boardtest leaves them as they are; the game itself arms them)
		GameState.ctx = {"contact": o["contact"]}
		var enc = load("res://src/scenes/Encounter.tscn").instantiate()
		add_child(enc)
		await get_tree().process_frame
		enc._go_hostile()
		var cc = load("res://src/scenes/Boarding.gd").start(enc, {"side": "attack", "objective": "capture"})
		enc.cc = cc
		enc.set_process(false)
		cc.set_process(false)
		cc.offered = true
		cc.rng.seed = 100 + sd
		if o["mode"] == "walk":
			cc._begin()
		var all: Array = range(cc.crew.size()).filter(func(i): return cc.drive.can(i))
		var n0 := all.size()
		var sent := -99.0
		while cc.done == "" and cc.t < 240.0 and cc.drive.lead() >= 0:
			if int(cc.t * 60.0) % 6 == 0:
				cc.v3._look()
			if o["mode"] == "walk":
				_walk(cc)
			elif cc.t - sent > 6.0:
				sent = cc.t
				var up: Array = all.filter(func(i): return cc.drive.can(i))
				cc._formation_move(up, 1, cc.lay[1]["console"]["BRIDGE"])
			cc._sim(1.0 / 30.0)
			if "--say" in OS.get_cmdline_user_args() and int(cc.t * 30.0) % 300 == 0 and cc.drive.who() >= 0:
				var u: Dictionary = cc.drive.me()
				print("  %.0f s %s pos %s way %s goal %s threat %s act %s cutting %s | %s" % [cc.t, u["name"], u["pos"], cc.drive.way.size(), cc.drive.way.slice(-1), cc.drive.threat(), u["act"], u["cutting"], cc.log_lines[-1]])
			if int(cc.t * 30.0) % 40 == 0:
				await get_tree().process_frame
		Pad.fake_axes.clear()
		var ours: int = all.filter(func(i): return cc.drive.can(i)).size()
		won += int(cc.done == "captured")
		print("PROBE %s %s seed %d: %s at %.0f s, ours %d of %d, theirs %d" % [o["contact"], o["mode"], sd, cc.done if cc.done != "" else "-", cc.t, ours, n0, cc._alive(1)])
		enc.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	print("RESULT %s %s won %d of %s" % [o["contact"], o["mode"], won, o["seeds"]])
	get_tree().quit()

func _walk(cc) -> void:
	var d = cc.drive
	var v := Vector2.ZERO
	if d.who() >= 0:
		var u: Dictionary = d.me()
		if d.threat():
			if (u.get("contact", []) as Array).is_empty() and int(u.get("focus", -1)) < 0 and d.foe_near() >= 0:
				d.attack_near()
		elif not d.way.is_empty() and float(u["move"]) <= 0.0:
			var to: Vector2 = Vector2(d.way[0]) - Vector2(u["pos"])
			if to.length() < 0.25 and d.way.size() > 1:
				to = Vector2(d.way[1]) - Vector2(u["pos"])
			v = to.normalized().rotated(deg_to_rad(cc.v3.yaw)) * 0.95
	Pad.fake_axes[JOY_AXIS_LEFT_X] = v.x
	Pad.fake_axes[JOY_AXIS_LEFT_Y] = v.y
