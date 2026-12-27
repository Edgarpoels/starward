extends Node
## Pictures of screens as somebody with a controller sees them, one file each in the folder given by --to=
##   xvfb-run -a godot --path . --resolution 1280x720 --fixed-fps 30 res://tests/demo_pad_shots.tscn -- --to=/tmp/starward --boardtest
var main: Node

func shot(nm: String, waitf := 25) -> void:
	for i in waitf:
		await get_tree().process_frame
	if Pad._stepper() != null and Pad.aim == null:
		Pad._snap(Vector2.ZERO)
		for i in 3:
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var to := "/tmp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--to="):
			to = a.substr(5)
	get_viewport().get_texture().get_image().save_png("%s/pad_%s.png" % [to, nm])
	print("SHOT ", nm)

func open(s: String) -> Node:
	GameState.goto(s)
	await get_tree().process_frame
	await get_tree().process_frame
	return main.current

func _ready() -> void:
	GameState.testing = true
	main = load("res://src/scenes/Main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(1991)
	GameState.story_start()
	Pad.fake = true
	GameState.ctx["after_fight"] = true
	await open("StarMap")
	await shot("starmap")
	GameState.ship.location = "mars"
	var o = await open("OrbitalScan")
	await shot("orbit")
	o._map_mode()
	await shot("landing")
	var f = await open("SpaceFlight")
	await shot("flight")
	f.ask_where()
	await shot("where")
	await open("Encounter")
	await shot("fight", 60)
	get_tree().quit()
