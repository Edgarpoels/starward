extends Control
## The loot card on its own (a demo: record with --write-movie --quit-after 90).
func _ready() -> void:
	size = Vector2(640, 360)
	GameState.ship.arm_crew()
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.12, 0.12)
	bg.size = size
	add_child(bg)
	for id in ["greatblade_t5~4.leech.burn", "head_t3~2.vital", "smg_t2~1.safe"]:
		GameState.ship.add_loot(id)
	load("res://src/scenes/LootCard.gd").show_on(self, ["greatblade_t5~4.leech.burn", "head_t3~2.vital", "smg_t2~1.safe"])
