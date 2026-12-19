extends Control
## The field guide on the rover (G): this site's food web as an energy pyramid.
## Plants catch the energy; about 10% passes up each level (Lindeman's 10% rule),
## and Kleiber's law (need ∝ mass^¾) turns each level's energy into how many animals
## it can feed. Creatures you scan go on their level:
##   Support: placed for you, with the reason;
##   Core: click the level they belong on (the guide explains if it is not right);
##   Stretch: as Core, and the predator numbers stay hidden until you work them out.

const UI = preload("res://src/scenes/ui_kit.gd")
const Ecology = preload("res://src/sim/Ecology.gd")
const SurfaceLife = preload("res://src/scenes/SurfaceLife.gd")
const NAMES := ["PLANTS", "PLANT-EATERS", "PREDATORS", "TOP PREDATORS"]
const BASE := Vector2(196, 262)       # middle of the bottom bar
const BAR_H := 46.0

var life: SurfaceLife
var site_lines: Array = []
var note := ""
var note_ok := true
var worked := false
var picked := ""

func setup(l: SurfaceLife, shape_lines: Array) -> void:
	life = l
	site_lines = shape_lines

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(640, 334)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var close := UI.button("CLOSE (G)", func(): queue_free(), 80)
	close.position = Vector2(548, 304)
	add_child(close)
	if _tier() == "stretch":
		var wk := UI.button("WORK IT OUT", func(): worked = true; queue_redraw(), 100)
		wk.position = Vector2(440, 304)
		add_child(wk)
	_auto_place()

func _tier() -> String:
	return String(GameState.story.difficulty)

func _placed() -> Dictionary:
	if not GameState.story.flags.has("placed"):
		GameState.story.flags["placed"] = {}
	return GameState.story.flags["placed"]

func _seen() -> Array:
	# species scanned that live on this site's web
	var out := []
	for L in life.web.get("levels", []):
		for id in L["species"]:
			if id in GameState.story.bestiary:
				out.append(id)
	return out

func _auto_place() -> void:
	if _tier() != "support":
		return
	for id in _seen():
		_placed()[id] = int(SurfaceLife.species(id)["trophic"])

func _bar_rect(lv: int) -> Rect2:
	# each level holds a tenth of the energy below it; bars shrink on a log scale so all show
	var w := 330.0 - (lv - 1) * 78.0
	return Rect2(BASE.x - w * 0.5, BASE.y - lv * BAR_H, w, BAR_H - 4.0)

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var unplaced := _unplaced()
	for i in unplaced.size():
		if Rect2(408, 203 + i * 14 - 10, 220, 13).has_point(event.position):
			picked = unplaced[i]
			note = "Now click the level where %s belongs." % SurfaceLife.species(picked)["name"]
			note_ok = true
			queue_redraw()
			return
	for lv in range(1, 5):
		if _bar_rect(lv).has_point(event.position) and picked != "":
			var f := SurfaceLife.species(picked)
			var right := int(f["trophic"])
			if lv == right:
				_placed()[picked] = lv
				note = "Yes: it is a %s, so it lives on the %s level's share of the energy." % [f["diet"], NAMES[lv - 1].to_lower()]
				note_ok = true
				picked = ""
			else:
				note = "Not quite: it is a %s. %s" % [f["diet"], "Only plants make their own food from light." if lv == 1 else "What does it eat? That decides the level: one step above its food."]
				note_ok = false
			queue_redraw()
			return

func _unplaced() -> Array:
	var out := []
	for id in _seen():
		if not _placed().has(id):
			out.append(id)
	return out

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_G, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		queue_free()

static func _sci(x: float) -> String:
	if x < 1000.0:
		return "%d" % int(round(x))
	var e := floori(log(x) / log(10.0))
	var d := "⁰¹²³⁴⁵⁶⁷⁸⁹"
	var sup := ""
	for ch in str(e):
		sup += d[int(ch)]
	return "%.1f×10%s" % [x / pow(10.0, e), sup]

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.05, 0.93))
	var web: Dictionary = life.web
	var bio := String(web.get("biome", ""))
	draw_string(font, Vector2(14, 18), "FIELD GUIDE — this site's food web", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.GOLD)
	if web.is_empty():
		draw_string(font, Vector2(14, 40), "No plants grow here, so there is no food web to draw. Life here would need another source of energy (chemicals, heat).", HORIZONTAL_ALIGNMENT_LEFT, 600, 8, UI.CREAM)
		return
	var area := float(web["area_m2"])
	draw_string(font, Vector2(14, 32), "%s: plants grow %d g of new matter per m² a year. Site %s m² × 18 kJ per gram." % [
		String(life.env.get("biome_name", bio)), int(Ecology.npp(bio)), _sci(area)], HORIZONTAL_ALIGNMENT_LEFT, 620, 8, UI.CREAM)
	var hide := _tier() == "stretch" and not worked
	for L in web["levels"]:
		var lv := int(L["level"])
		var r := _bar_rect(lv)
		var col: Color = [Color(0.25, 0.55, 0.25), Color(0.55, 0.6, 0.25), Color(0.7, 0.45, 0.2), Color(0.7, 0.25, 0.2)][lv - 1]
		draw_rect(r, Color(col, 0.85))
		draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
		draw_string(font, r.position + Vector2(6, 11), NAMES[lv - 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)
		var kj := float(L["kj"])
		var line1 := "%s kJ a year" % _sci(kj) if lv == 1 else "× 10%% = %s kJ a year" % _sci(kj)
		if hide and lv >= 3:
			line1 = "× 10% = ? (press WORK IT OUT)"
		draw_string(font, r.position + Vector2(6, 22), line1, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10, 7, Color(1, 1, 1, 0.9))
		if lv >= 2 and not (L["species"] as Array).is_empty():
			var m := float(L["mass"])
			var est := float(L["est"])
			var txt := "food for ≈ %s animal%s of %d kg (each needs 3.4 W × %d^¾ = %s kJ a year)" % [_sci(est), "" if est < 1.5 else "s", int(m), int(m), _sci(Ecology.need_kj(m))]
			if r.size.x < 260.0:
				txt = "food for ≈ %s animal%s of %d kg" % [_sci(est), "" if est < 1.5 else "s", int(m)]
			if hide and lv >= 3:
				txt = "food for ≈ ? animals"
			draw_string(font, r.position + Vector2(6, 32), txt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10, 6, Color(1, 1, 1, 0.8))
		# creatures placed on this level
		var x := r.position.x + 6.0
		for id in _placed():
			if int(_placed()[id]) == lv and id in L["species"]:
				var nm := String(SurfaceLife.species(id)["name"])
				draw_string(font, Vector2(x, r.end.y - 2), "● " + nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
				x += font.get_string_size("● " + nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x + 6.0
	# working (Stretch, once asked for)
	if _tier() == "stretch" and worked:
		var l2: Dictionary = web["levels"][1]
		var l3: Dictionary = web["levels"][2]
		draw_string(font, Vector2(408, 60), "Working:", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
		draw_string(font, Vector2(408, 72), "predators' food = plant-eaters' %s × 10%%" % _sci(float(l2["kj"])), HORIZONTAL_ALIGNMENT_LEFT, 224, 7, UI.CREAM)
		draw_string(font, Vector2(408, 84), "= %s kJ a year" % _sci(float(l3["kj"])), HORIZONTAL_ALIGNMENT_LEFT, 224, 7, UI.CREAM)
		if not (l3["species"] as Array).is_empty():
			draw_string(font, Vector2(408, 96), "÷ %s kJ each = about %s predators" % [_sci(Ecology.need_kj(float(l3["mass"]))), _sci(float(l3["est"]))], HORIZONTAL_ALIGNMENT_LEFT, 224, 7, UI.CREAM)
	# shapes on this world
	var y := 118.0
	draw_string(font, Vector2(408, y), "Body shapes here:", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	for ln in site_lines:
		y += 11.0
		draw_multiline_string(font, Vector2(408, y), ln, HORIZONTAL_ALIGNMENT_LEFT, 224, 7, 4, UI.CREAM)
		y += font.get_multiline_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, 224, 7, 4).y - 4.0
	# scanned but not yet placed (Core and Stretch)
	var un := _unplaced()
	if not un.is_empty():
		draw_string(font, Vector2(408, 190), "Scanned: where does it sit? Click it, then its level.", HORIZONTAL_ALIGNMENT_LEFT, 224, 7, UI.GOLD)
		for i in un.size():
			var f := SurfaceLife.species(un[i])
			draw_string(font, Vector2(412, 203 + i * 14), ("▶ " if un[i] == picked else "  ") + "%s (%s)" % [f["name"], f["diet"]], HORIZONTAL_ALIGNMENT_LEFT, 220, 7, Color.WHITE if un[i] == picked else UI.CREAM)
	elif _seen().is_empty():
		draw_string(font, Vector2(408, 184), "Scan creatures (drive close) to add them here.", HORIZONTAL_ALIGNMENT_LEFT, 224, 7, UI.PALE)
	if note != "":
		draw_multiline_string(font, Vector2(14, 300), note, HORIZONTAL_ALIGNMENT_LEFT, 420, 8, 2, UI.LOGO if note_ok else UI.DANGER)
