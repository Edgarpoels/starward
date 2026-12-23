## Station cost: build time and script time a frame.  godot --headless --path . --script tools/dev/perf_station.gd
extends SceneTree
func _init(): go.call_deferred()
func go():
	create_timer(90).timeout.connect(func(): quit())
	root.get_node("GameState").testing = true
	var t0 := Time.get_ticks_msec()
	var sd = load("res://src/scenes/StarportDeck.tscn").instantiate()
	sd.size = Vector2(640, 360); root.add_child(sd)
	print("PERF build ms ", Time.get_ticks_msec() - t0)
	for k in 5: await process_frame
	var r = sd.ring
	r.step(4.0); r.intro_t = 9.0
	var t1 := Time.get_ticks_usec()
	for k in 200: r.step(1.0/60)
	print("PERF step ms ", (Time.get_ticks_usec() - t1) / 200000.0)
	quit()
