extends Node
## Pictures of the workshop: several at once, and the question before the last of a metal goes. Saves OUT_DIR/workshop_1..3.png
func _ready() -> void:
	GameState.new_game()
	GameState.testing = true
	var s = GameState.ship
	s.materials = {"steel": 10.4, "glass": 2.3, "titanium": 1.4, "iron": 3.2, "sulfuric_acid": 2.5}
	s.hull = 70.0
	var d = preload("res://src/scenes/Depot.gd").new()
	d.tab = "workshop"
	d.bench_list = "goods"
	add_child(d)
	await get_tree().create_timer(0.6).timeout
	await _snap(1)
	d.bench_n = 5
	d._build()
	await get_tree().create_timer(0.4).timeout
	await _snap(2)
	d._make(d._recipes()[0], 5)
	await get_tree().create_timer(0.4).timeout
	await _snap(3)
	d._make_now(d.ask["r"], int(d.ask["safe"]))
	await get_tree().create_timer(2.6).timeout
	await _snap(4)
	get_tree().quit()

func _snap(n: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT_DIR") + "/workshop_%d.png" % n)
