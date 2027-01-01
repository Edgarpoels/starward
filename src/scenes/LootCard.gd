extends PanelContainer

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## "You found…": a card for each piece of gear found, in its rarity's colour, with its ability and who it
## would help most. EQUIP hands it over there and then; anything else waits in the locker (the Armoury).
## It never stops the game: it closes itself after a few seconds.

const UI = preload("res://src/scenes/ui_kit.gd")
const Gear = preload("res://src/sim/Gear.gd")
const Armoury = preload("res://src/scenes/Armoury.gd")
const SHOW_S := 9.0
var ids: Array = []
var t := 0.0
var given := {}
var scene                          # RuinExplore or CloseCombat, when it was found there

static func show_on(on: Node, found: Array) -> void:
	if found.is_empty() or not is_instance_valid(on):
		return
	for n in on.get_children():
		if n is PanelContainer and n.has_meta("lootcard"):      # one is already up: add to it
			n.ids.append_array(found)
			n.t = 0.0
			n._build()
			return
	var c = load("res://src/scenes/LootCard.gd").new()
	c.ids = found.duplicate()
	c.set_meta("lootcard", true)
	if "drive" in on:                                 # a ruin or a boarding: the controller keeps walking, Y hands it over
		c.remove_from_group("pad_menu")
		c.scene = on
	c.z_index = 50
	on.add_child(c)

func _ready() -> void:
	theme = UI.make_theme()
	_build()

func _build() -> void:
	for n in get_children():
		n.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	add_child(v)
	v.add_child(UI.label("FOUND", UI.GOLD, 9))
	for id in ids.slice(maxi(0, ids.size() - 4)):
		v.add_child(_row(String(id)))
	var close := UI.button("Keep in the locker", queue_free, 100)
	close.add_theme_font_size_override("font_size", 7)
	v.add_child(close)
	reset_size()
	position = Vector2(8, 46) if scene == null else Vector2(4, scene.VIEW.end.y - 4.0 - get_combined_minimum_size().y)      # (low on the left: clear of whoever you walk)

func _row(id: String) -> Control:
	var it: Dictionary = Gear.item(id)
	var r := Gear.rarity_of(id)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.add_child(Armoury.icon(id, Vector2(52, 33)))
	var tx := VBoxContainer.new()
	tx.add_theme_constant_override("separation", 0)
	var nm := UI.label(String(it["name"]), Gear.rarity_colour(r), 8)
	nm.custom_minimum_size = Vector2(150, 0)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tx.add_child(nm)
	tx.add_child(UI.label("%s · %s" % [String(Gear.rarity(r)["name"]), Armoury.short(id)], UI.PALE, 7))
	for a in Gear.abilities_of(id):
		var al := UI.label(String(Gear.data()["abilities"][a]["text"]), UI.CREAM, 7)
		al.custom_minimum_size = Vector2(150, 0)
		al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tx.add_child(al)
	h.add_child(tx)
	var s = GameState.ship
	if given.has(id):
		h.add_child(UI.label("%s has it" % given[id], UI.CREAM, 7))
	else:
		var who: Array = s.best_for(id)
		if not who.is_empty():
			var first := String((who[0] as Dictionary).get("name", s.captain)).split(" ")[0]
			var b := UI.button(("Y: give to %s" if scene and Pad.on() else "Give to %s") % first, func(): _give(id, who[0], first), 78)
			b.add_theme_font_size_override("font_size", 7)
			h.add_child(b)
	return h

func _give(id: String, who: Dictionary, first: String) -> void:
	var k: int = GameState.ship.locker.find(id)
	if k >= 0 and GameState.ship.equip_loot(who, k):
		given[id] = first
		Sound.play("click")
		if scene:
			scene.gear_changed()                          # worn from this moment, not from the next trip
	_build()

## Y on the controller, R on the keyboard: the newest find to whoever it suits. False: nothing to hand over.
func give_first() -> bool:
	for k in range(ids.size() - 1, -1, -1):
		var id := String(ids[k])
		var who: Array = GameState.ship.best_for(id) if not given.has(id) else []
		if not who.is_empty():
			_give(id, who[0], String((who[0] as Dictionary).get("name", GameState.ship.captain)).split(" ")[0])
			t = maxf(t, SHOW_S - 2.0)
			return true
	return false

func _process(delta: float) -> void:
	if scene:
		visible = not scene.drive.fight()                 # never over a fight: it waits until it is quiet
		if not visible:
			return
	t += delta
	if t > SHOW_S:
		modulate.a = maxf(0.0, 1.0 - (t - SHOW_S) * 2.0)
		if modulate.a <= 0.0:
			queue_free()
