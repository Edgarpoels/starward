extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## "Where to, Captain?" (owner, 24 Dec): asked each time you leave an orbit or the Spaceport, and from the
## DESTINATION button in flight. Pick a world and a green line, a green ring and a green arrow lead you there.
## A planet with moons opens a second row: the planet itself or one of its moons. The flight waits meanwhile.

const UI = preload("res://src/scenes/ui_kit.gd")
const MiniMap = preload("res://src/scenes/MiniMap.gd")
signal done

var flight: Control
var row: Control
var picked := ""

func _ready() -> void:
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

## no pad while choosing: nothing may cover the buttons
func touch_controls() -> Dictionary:
	return {}

func planets() -> Array:
	var g = GameState.galaxy
	var out: Array = g.order.filter(func(id): return g.body(id)["type"] != "star" and g.body(id)["parent"] == "sun")
	out.sort_custom(func(a, b): return float(g.body(a)["orbit_au"]) < float(g.body(b)["orbit_au"]))
	return out

func moons(of: String) -> Array:
	var g = GameState.galaxy
	return g.order.filter(func(id): return g.body(id)["type"] != "star" and g.body(id)["parent"] == of)

## worlds an accepted job speaks of, and Earth when there is something in the hold to sell
func jobs() -> Array:
	var s = GameState.ship
	var g = GameState.galaxy
	var out := []
	for id in s.active:
		var c: Dictionary = s.contract_table.get(id, {})
		for b in g.order:
			var nm := String(g.body(b)["name"]).trim_prefix("The ")
			if b != "sun" and (c.get("body", "") == b or (c.get("type", "") == "deliver" and nm != "Earth" and nm in String(c.get("text", "")))):
				out.append(b)
	if not s.cargo.is_empty():
		out.append("earth")
	return out

func _build() -> void:
	for c in get_children():
		c.queue_free()
	var js := jobs()
	var ps := planets()
	for i in ps.size():
		var b := _world(ps[i], js, Vector2(92, 40))
		b.position = Vector2(76 + (i % 5) * 98, 56 + (i / 5) * 44)
		add_child(b)
	row = Control.new()
	row.position = Vector2(76, 174)
	add_child(row)
	var free := UI.button("JUST FLY", func(): _choose(""), 120)
	free.position = Vector2(446, 281)
	add_child(free)
	var s = GameState.ship
	if s.dest != "" and s.dest != flight.near_id:
		var keep := UI.button("STILL TO %s" % String(GameState.galaxy.body(s.dest)["name"]).to_upper(), func(): _choose(s.dest), 170)
		keep.position = Vector2(76, 281)
		add_child(keep)
	queue_redraw()

func _world(id: String, js: Array, sz: Vector2) -> Button:
	var g = GameState.galaxy
	var here: bool = id == flight.near_id
	var nm := String(g.body(id)["name"]).trim_prefix("The ")
	var b := UI.button(("★ " if id in js else "") + nm + "\n" + ("you are here" if here else "%s · %d s" % [flight.gap_text(id), roundi(flight.fly_time(id))]), func(): _tap(id), sz.x)
	b.custom_minimum_size = sz
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 8)
	b.size = sz
	b.disabled = here and moons(id).is_empty()
	b.name = "To_" + id
	return b

func _tap(id: String) -> void:
	var ms := moons(id)
	if ms.is_empty() or picked == id and id != flight.near_id:
		_choose(id)
		return
	picked = id
	for c in row.get_children():
		c.queue_free()
	var js := jobs()
	var list := ([] if id == flight.near_id else [id]) + ms
	var w := 116.0                                 # four to a row
	for i in list.size():
		var b := _world(list[i], js, Vector2(w, 40))
		if list[i] == id:                          # the planet itself: chosen at once this time
			b.pressed.connect(func(): _choose(id))
		b.name = "Go_" + String(list[i])
		b.position = Vector2((i % 4) * (w + 6.0), (i / 4) * 44)
		row.add_child(b)
	queue_redraw()

func _choose(id: String) -> void:
	if is_queued_for_deletion():
		return
	GameState.ship.dest = id
	if id != "":
		GameState.say("Destination %s. Follow the green line." % GameState.galaxy.body(id)["name"])
	queue_free()
	done.emit()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_T]:
		get_viewport().set_input_as_handled()
		_choose(GameState.ship.dest if event.keycode == KEY_T else "")

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	UI.screen().draw(get_canvas_item(), Rect2(62, 12, 516, 306))
	var font := get_theme_default_font()
	draw_string(font, Vector2(76, 34), "WHERE TO, CAPTAIN?", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.GOLD)
	draw_string(font, Vector2(76, 49), "Pick a world: a green line will lead you there.   ★ = something to do there", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.CREAM)
	if picked != "":
		draw_string(font, Vector2(76, 167), "%s and its moons:" % GameState.galaxy.body(picked)["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	draw_string(font, Vector2(76, 275), "1 AU = the distance from the Earth to the Sun = 150 million km.   Time = pushing half the way, then braking.", HORIZONTAL_ALIGNMENT_LEFT, 490, 7, UI.PALE)
