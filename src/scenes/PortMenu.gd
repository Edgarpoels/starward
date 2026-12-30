extends Control
## "Where to?" on the Spaceport (owner, 30 Dec): press pause, Start or Select and go straight to any station, with a
## picture of each. Walking the ring still works: this is the short way.

const UI = preload("res://src/scenes/ui_kit.gd")
signal picked(id: String)
signal left

const PLACES := [
	["ops", "OPERATIONS", "Briefing, contracts, sell survey data", "port_ops"],
	["yard", "HANGAR", "Weapons, ship, lander and rover", "port_yard"],
	["hold", "TRADE DEPOT", "Fuel, your hold and what it is worth", "port_trade"],
	["foundry", "REFINERY", "Turn ore into metal", "port_foundry"],
	["workshop", "WORKSHOP", "Build parts, guns and goods", "port_workshop"],
	["lab", "CHEMISTRY LAB", "Take ores apart, join atoms", "port_lab"],
	["market", "MARKET", "Sell ore, metal and goods", "port_market"],
	["crew", "PERSONNEL", "Crew, training and gear", "port_crew"],
	["armoury", "ARMOURY", "Weapons and armour for the crew", "port_armoury"],
	["recruit", "RECRUITMENT", "Hire new crew", "port_recruit"],
	["quarters", "MEMORIAL", "The wall of names", "port_quarters"],
	["airlock", "AIRLOCK", "Leave the Spaceport", "port_airlock"],
]
const STAND_IN := {"port_workshop": "res://assets/depot/workshop_wall.png", "port_foundry": "res://assets/depot/refinery_strip.png", "port_recruit": "res://assets/depot/recruit_office.jpg",
	"port_quarters": "res://assets/colonies/memorial.jpg"}
const TONE := {"ops": Color("#3f7fa8"), "yard": Color("#a8703a"), "hold": Color("#a08a3a"), "foundry": Color("#a84a2a"), "workshop": Color("#6a7a4a"), "lab": Color("#4a8a8a"),
	"market": Color("#8a7a3a"), "crew": Color("#5a8a5a"), "armoury": Color("#7a5a5a"), "recruit": Color("#4a6a8a"), "quarters": Color("#6a5a8a"), "airlock": Color("#3a8a7a")}
const CARD := Vector2(148, 86)
var pics := {}                 # kept while the menu is open

func _init() -> void:
	add_to_group("pad_menu")
	add_to_group("whole_screen")          # (TouchPad.gd: no stick over it)

func touch_controls() -> Dictionary:
	return {}

func _ready() -> void:
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for i in PLACES.size():
		var e: Array = PLACES[i]
		var b := Button.new()
		b.name = "Go_" + String(e[0])
		for p in ["res://assets/bridge/%s.jpg" % e[3], String(STAND_IN.get(e[3], ""))]:
			if not pics.has(e[0]) and p != "" and ResourceLoader.exists(p):
				pics[e[0]] = load(p)
		b.position = Vector2(12 + (i % 4) * 156, 30 + (i / 4) * 93)
		b.size = CARD
		b.custom_minimum_size = CARD
		b.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.clip_contents = true
		b.draw.connect(_draw_card.bind(b, e))
		b.mouse_entered.connect(b.queue_redraw)
		b.mouse_exited.connect(b.queue_redraw)
		b.pressed.connect(func(): Sound.play("click", -6.0); picked.emit(String(e[0])))
		add_child(b)
	var walk := UI.button("WALK THE RING", func(): left.emit(), 120)
	walk.add_theme_font_size_override("font_size", 8)
	walk.position = Vector2(508, 4)
	add_child(walk)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.04, 0.9))
	draw_string(get_theme_default_font(), Vector2(12, 20), "THE SPACEPORT  ·  where to, Captain?", HORIZONTAL_ALIGNMENT_LEFT, 480, 13, UI.GOLD)

func _draw_card(b: Button, e: Array) -> void:
	var font := get_theme_default_font()
	var r := Rect2(Vector2.ZERO, CARD)
	var over := b.is_hovered()
	var tone: Color = TONE[e[0]]
	b.draw_rect(r, tone.darkened(0.6))
	var tex: Texture2D = pics.get(e[0])
	if tex:
		var ts := tex.get_size()
		var k := maxf(CARD.x / ts.x, CARD.y / ts.y)            # fill the card, cut what hangs over
		var src := CARD / k
		b.draw_texture_rect_region(tex, r, Rect2((ts - src) * 0.5, src), Color.WHITE if over else Color(0.86, 0.86, 0.86))
	else:
		b.draw_circle(Vector2(CARD.x * 0.5, 34), 40, Color(tone, 0.5))
		b.draw_circle(Vector2(CARD.x * 0.5, 34), 22, Color(tone.lightened(0.3), 0.6))
	b.draw_rect(Rect2(0, CARD.y - 29, CARD.x, 29), Color(0.02, 0.05, 0.04, 0.84))
	b.draw_string(font, Vector2(6, CARD.y - 16), String(e[1]), HORIZONTAL_ALIGNMENT_LEFT, CARD.x - 12, 10, UI.GOLD)
	b.draw_string(font, Vector2(6, CARD.y - 5), String(e[2]), HORIZONTAL_ALIGNMENT_LEFT, CARD.x - 12, 7, UI.CREAM)
	b.draw_rect(r, UI.GOLD if over else Color("#7a5f24"), false, 2.0 if over else 1.0)
