extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## The Armoury (owner, 22 Dec: weapons, armour and loot "like Diablo and all the looters"). On the left the
## crew, in the middle the one you picked in 3D wearing what they have, with a slot each for head, body,
## legs, gun, hand weapon and suit; on the right the ship's locker of finds and the shop for that slot.
## Picking an item shows whether it is better, with the working for it at the player's tier.
## Opened from Personnel; emits `closed`. Rules: Gear.gd and ShipState (locker).

signal closed

const D20 = preload("res://src/sim/D20.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const CK = preload("res://src/scenes/crew_kit.gd")
const Gear = preload("res://src/sim/Gear.gd")
const GearModel = preload("res://src/render/GearModel.gd")
const F3 = preload("res://src/render/Fighter3D.gd")
const Fig3D = preload("res://src/render/Fig3D.gd")
const CrewRoom3D = preload("res://src/scenes/CrewRoom3D.gd")
const W := 640.0
const H := 334.0
const SLOTS := [["head", "HEAD"], ["armour", "BODY"], ["legs", "LEGS"], ["gun", "GUN"], ["hand", "HAND"], ["suit", "SUIT"]]
const OLIVE := Color("#34402a")
const OLIVE_D := Color("#20291b")
const BRASS := Color("#c9a24a")
const SCREEN := Color("#0b1820")
const STAND := Rect2(170, 34, 140, 206)      # the figure's stand

var field = null                 # RuinExplore or CloseCombat: opened there (no shop, their health shown)
var who := 0
var slot := "gun"
var tab := "locker"
var pick := {}                    # {"id", "k" (locker place, −1 = shop)}
var ui: Control
var vp: SubViewport
var fig: Node3D
var shown := ""
var spin := 0.35
var t := 0.0
var drag := false

# --- shared with the loot card ------------------------------------------------------------------------

static func icon_tex(id: String) -> Texture2D:
	var fam := GearModel.family(id)
	var ft := Gear.family_of(id)
	var look := 1 if ft.is_empty() else clampi((int(ft[1]) - 1) / 2, 0, 3) + 1
	var p := "res://assets/gear/%s_%d.png" % [fam, look]
	return load(p) if fam != "" and ResourceLoader.exists(p) else null

## the item's picture on a plate edged in its rarity's colour
static func icon(id: String, sz: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = sz
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var tx := icon_tex(id)
	var col := Gear.rarity_colour(Gear.rarity_of(id))
	c.draw.connect(func():
		var r := Rect2(Vector2.ZERO, sz)
		c.draw_rect(r, Color("#0b1820"))
		c.draw_rect(r, Color(col, 0.16 if Gear.rarity_of(id) > 0 else 0.04))
		if tx:
			var k := minf((sz.x - 4.0) / tx.get_width(), (sz.y - 4.0) / tx.get_height())
			var ts := tx.get_size() * k
			c.draw_texture_rect(tx, Rect2((sz - ts) * 0.5, ts), false)
		c.draw_rect(r, Color(col, 0.9 if Gear.rarity_of(id) > 0 else 0.35), false, 1.0))
	return c

## "18.6 damage a second · reaches 6 tiles", "armour 0.6"
static func short(id: String) -> String:
	var it := Gear.item(id)
	if it.is_empty():
		return "nothing"
	if Gear.wearable(String(it["slot"])):
		return "armour %.2f%s" % [float(it.get("armour", 0.0)), _speed(it)]
	if String(it["slot"]) == "suit":
		return "%d s of air" % int(it.get("air", 0))
	var out := "%.1f damage/s" % float(it.get("dmg", 0.0))
	if float(it.get("shield", 0.0)) > 0.0:
		out += " · blocks %d%%" % roundi(float(it["shield"]) * 100.0)
	if String(it["slot"]) == "gun":
		out += " · %d tiles" % int(it.get("range", 1))
	if float(it.get("aoe", 0.0)) > 0.0:
		out += " · bursts"
	return out + _speed(it)

static func _speed(it: Dictionary) -> String:
	var k := float(it.get("slow", 1.0))
	return "" if absf(k - 1.0) < 0.005 else " · speed ×%.2f" % k

# --- the room -------------------------------------------------------------------------------------------

func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if "--armourydemo" in OS.get_cmdline_user_args():
		_seed_demo()
	GameState.ship.arm_crew()
	if field and not GameState.ship.locker.is_empty():        # what was found last is looked at first
		slot = String(Gear.item(String(GameState.ship.locker[-1]))["slot"])
	vp = SubViewport.new()
	vp.size = Vector2i(STAND.size * 3.0)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_CLEAR_COLOR
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.85, 0.92, 1.0)
	we.environment.ambient_light_energy = 0.55
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.5, 0)
	key.light_energy = 1.1
	key.shadow_enabled = true
	vp.add_child(key)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75
	cm.bottom_radius = 0.82
	cm.height = 0.08
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.5, 0.42, 0.26)
	dm.metallic = 0.4
	disc.material_override = dm
	disc.position.y = -0.04
	vp.add_child(disc)
	var cam := Camera3D.new()
	cam.fov = 26.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.35, 5.0), Vector3(0, 0.95, 0))
	_build()

func people() -> Array:
	if field:
		return field.drive.wearers()
	var s = GameState.ship
	return ([s.cap] if not s.cap.is_empty() else []) + s.crew

func person() -> Dictionary:
	var ps := people()
	who = clampi(who, 0, maxi(0, ps.size() - 1))
	return ps[who] if not ps.is_empty() else {}

func _name(p: Dictionary) -> String:
	var s = GameState.ship
	return String(p.get("name", s.captain)) if p != s.cap else String(s.captain)

func _dress() -> void:
	var p := person()
	if p.is_empty():
		return
	Gear.ensure(p)
	var look: Dictionary = p.duplicate()
	if p == GameState.ship.cap:
		look["role"] = "captain"
		look["name"] = String(GameState.ship.captain)
	var path: String = CrewRoom3D.model_path(look)
	if path != shown or fig == null:
		if fig:
			fig.queue_free()
		fig = F3.new()
		fig.manual = true
		fig.model_path = path
		vp.add_child(fig)
		shown = path
	var g: Dictionary = (p["gear"] as Dictionary).duplicate()
	if not pick.is_empty():                      # try it on: the figure wears what you are looking at
		g[String(Gear.item(pick["id"])["slot"])] = pick["id"]
	fig.wear(g)
	fig.use("hand" if slot == "hand" or String(g["gun"]) == "" else "gun")

func _build() -> void:
	if ui:
		ui.queue_free()
	ui = Control.new()
	ui.size = Vector2(W, H)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	var s = GameState.ship
	_put(UI.button("Back to the fight" if field and field.drive.fight() else ("Back" if field else "Back to Personnel"), func(): closed.emit(), 110), Vector2(522, 3), 8)
	# the crew
	var sc := ScrollContainer.new()
	sc.position = Vector2(6, 34)
	sc.size = Vector2(98, 294)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ui.add_child(sc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	sc.add_child(col)
	var ps := people()
	for i in ps.size():
		col.add_child(_face(ps[i], i))
	var p := person()
	if p.is_empty():
		return
	Gear.ensure(p)
	# the slots, three each side of the stand
	for k in SLOTS.size():
		var sl: String = SLOTS[k][0]
		var at := Vector2(112 if k < 3 else 314, 38 + (k % 3) * 66)
		ui.add_child(_slot(sl, String(SLOTS[k][1]), String(p["gear"].get(sl, "")), at))
	# the list
	for tb in [["locker", "LOCKER (%d)" % s.locker.size()], ["shop", "SHOP"]].slice(0, 1 if field else 2):
		var id: String = tb[0]
		var b := UI.button(tb[1], func():
			tab = id
			pick = {}
			_build(), 92)
		b.disabled = tab == id
		_put(b, Vector2(376 + (0 if id == "locker" else 96), 34), 8)
	var ls := ScrollContainer.new()
	ls.position = Vector2(376, 58)
	ls.size = Vector2(258, 150)
	ls.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ui.add_child(ls)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 2)
	lv.custom_minimum_size = Vector2(246, 0)
	ls.add_child(lv)
	var rows := _list()
	for r in rows:
		lv.add_child(_row(r))
	if rows.is_empty():
		var e := UI.label("Nothing for this slot in the locker yet. Finds come from boarding, ruins and their guards; or look in the SHOP." if tab == "locker" and not field else "Nothing for this slot in the locker yet. Caches and enemies carry gear." if tab == "locker" else "The shop has nothing for this slot.", UI.PALE, 8)
		e.custom_minimum_size = Vector2(240, 0)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lv.add_child(e)
	_detail()
	_dress()
	queue_redraw()

func _put(c: Control, at: Vector2, fs: int) -> void:
	c.position = at
	c.add_theme_font_size_override("font_size", fs)
	ui.add_child(c)

func _face(p: Dictionary, i: int) -> Control:
	var f := Control.new()
	f.custom_minimum_size = Vector2(94, 34)
	f.mouse_filter = Control.MOUSE_FILTER_STOP
	Gear.ensure(p)
	var pw := Gear.power(Gear.stats(p["gear"], String(p.get("race", "terran"))))
	var nm := _name(p)
	f.draw.connect(func():
		var font := f.get_theme_default_font()
		f.draw_rect(Rect2(0, 0, 94, 34), OLIVE if i == who else OLIVE_D)
		f.draw_rect(Rect2(0, 0, 94, 34), UI.GOLD if i == who else Color(BRASS, 0.4), false, 1.0)
		CK.draw_member(f, Rect2(2, 2, 30, 30), p, i == who)
		f.draw_string(font, Vector2(35, 14), nm.split(" ")[0], HORIZONTAL_ALIGNMENT_LEFT, 58, 8, UI.CREAM)
		f.draw_string(font, Vector2(35, 26), "power %d" % roundi(pw), HORIZONTAL_ALIGNMENT_LEFT, 58, 7, UI.GOLD))
	f.add_to_group("pad_click")            # a controller can step onto it
	f.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			who = i
			pick = {}
			_build())
	return f

func _slot(sl: String, title: String, id: String, at: Vector2) -> Control:
	var c := Control.new()
	c.position = at
	c.size = Vector2(56, 60)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.tooltip_text = String(Gear.item(id).get("name", "empty"))
	if id != "":
		var ic := icon(id, Vector2(54, 40))
		ic.position = Vector2(1, 1)
		c.add_child(ic)
	c.draw.connect(func():
		var font := c.get_theme_default_font()
		c.draw_rect(Rect2(0, 0, 56, 52), SCREEN)
		c.draw_rect(Rect2(0, 0, 56, 52), UI.GOLD if sl == slot else Color(BRASS, 0.5), false, 2.0 if sl == slot else 1.0)
		if id == "":
			c.draw_string(font, Vector2(0, 26), "empty", HORIZONTAL_ALIGNMENT_CENTER, 56, 7, Color(UI.PALE, 0.5))
		c.draw_string(font, Vector2(0, 50), title, HORIZONTAL_ALIGNMENT_CENTER, 56, 7, UI.GOLD if sl == slot else UI.PALE))
	c.add_to_group("pad_click")            # a controller can step onto it
	c.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			slot = sl
			pick = {}
			_build())
	return c

## what the list shows: the locker's finds for this slot, best first; or the shop's range plus this
## fortnight's special finds
func _list() -> Array:
	var s = GameState.ship
	var out: Array = []
	if tab == "locker":
		for k in s.locker.size():
			var id := String(s.locker[k])
			if String(Gear.item(id).get("slot", "")) == slot:
				out.append({"id": id, "k": k})
		out.sort_custom(func(a, b): return Gear.score(a["id"]) > Gear.score(b["id"]))
		return out
	var worn := Gear.family_of(String(person()["gear"].get(slot, "")))
	var top := Gear.max_tier()
	for id in specials():
		if String(Gear.item(id)["slot"]) == slot:
			out.append({"id": id, "k": -1})
	var seen := {}
	for id in Gear.data()["items"]:
		if String(Gear.data()["items"][id]["slot"]) != slot:
			continue
		var ft := Gear.family_of(id)
		if ft.is_empty():
			out.append({"id": id, "k": -1})
			continue
		if seen.has(ft[0]):
			continue
		seen[ft[0]] = true
		var have := int(worn[1]) if not worn.is_empty() and worn[0] == ft[0] else 0
		for tr in range(1, top + 1):
			if tr == have + 1 or tr == 1 or tr == top:
				out.append({"id": Gear.tier_id(String(ft[0]), tr), "k": -1})
	return out

## eight one-off pieces the shop has this fortnight (the same for everyone on the same days)
static func specials() -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash("armoury|%d" % int(float(GameState.story.day) / 14.0))
	var out := []
	for k in 8:
		out.append(Gear.roll(r, GameState.ship.loot_level(1), 0.3, 1))
	return out

func _row(r: Dictionary) -> Control:
	var id: String = r["id"]
	var s = GameState.ship
	var it := Gear.item(id)
	var c := Control.new()
	c.custom_minimum_size = Vector2(246, 30)
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var on: bool = not pick.is_empty() and pick["id"] == id and int(pick["k"]) == int(r["k"])
	var ic := icon(id, Vector2(44, 28))
	ic.position = Vector2(1, 1)
	c.add_child(ic)
	var now := Gear.score(String(person()["gear"].get(slot, "")))
	var d := Gear.score(id) - now
	var lock: String = s.gear_lock_reason(id) if int(r["k"]) < 0 else ""
	c.draw.connect(func():
		var font := c.get_theme_default_font()
		c.draw_rect(Rect2(0, 0, 246, 30), OLIVE if on else OLIVE_D)
		if on:
			c.draw_rect(Rect2(0, 0, 246, 30), UI.GOLD, false, 1.0)
		c.draw_string(font, Vector2(49, 12), String(it["name"]), HORIZONTAL_ALIGNMENT_LEFT, 160, 8, Gear.rarity_colour(Gear.rarity_of(id)))
		c.draw_string(font, Vector2(49, 24), short(id), HORIZONTAL_ALIGNMENT_LEFT, 160, 7, UI.PALE)
		if slot != "suit":
			c.draw_string(font, Vector2(210, 12), "▲" if d > 0.01 else ("▼" if d < -0.01 else "="), HORIZONTAL_ALIGNMENT_RIGHT, 32, 9, Color("#7ddc8a") if d > 0.01 else (UI.DANGER if d < -0.01 else UI.PALE))
		c.draw_string(font, Vector2(196, 24), "locked" if lock != "" else TelemetryExplain.mu(Gear.price(id)) if int(r["k"]) < 0 else "", HORIZONTAL_ALIGNMENT_RIGHT, 46, 7, UI.DANGER if lock != "" or (int(r["k"]) < 0 and Gear.price(id) > s.credits) else UI.GOLD))
	c.add_to_group("pad_click")            # a controller can step onto it
	c.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			pick = r
			_build())
	return c

## the working behind "is it better?", at the player's tier
func working(id: String, p: Dictionary) -> Array:
	var tier := String(GameState.story.difficulty)
	var it := Gear.item(id)
	var sl := String(it["slot"])
	var old := String(p["gear"].get(sl, ""))
	var race := String(p.get("race", "terran"))
	var out: Array = []
	var r := Gear.rarity_of(id)
	var rk := float(Gear.rarity(r)["k"])
	if Gear.wearable(sl):
		var g1: Dictionary = (p["gear"] as Dictionary).duplicate()
		g1[sl] = id
		var a0 := float(Gear.stats(p["gear"], race)["armour"])
		var a1 := float(Gear.stats(g1, race)["armour"])
		var b0 := D20.armour_bonus(a0)
		var b1 := D20.armour_bonus(a1)
		out.append("All your armour together: %.2f now, %.2f with this." % [a0, a1])
		if tier == "support":
			out.append("Defence +%d, not +%d: they need to roll %d instead of %d." % [b1, b0, 8 + b1, 8 + b0])
		else:
			out.append("Defence = 10 + %d (now 10 + %d). Bonus +2: chance (21 − %d) ÷ 20 = %d%% (now %d%%)." % [b1, b0, 8 + b1, (13 - b1) * 5, (13 - b0) * 5])
		if tier == "stretch":
			out.append("Bonus = 11 × %.2f ÷ (1 + %.2f) = %.1f. You last %d ÷ %d = ×%.2f as long." % [a1, a1, 11.0 * a1 / (1.0 + a1), 13 - b0, 13 - b1, (13.0 - b0) / (13.0 - b1)])
	elif sl in ["gun", "hand"]:
		var d := float(it.get("dmg", 0.0))
		var od := float(Gear.item(old).get("dmg", 0.0))
		if r > 0:
			out.append("%s: %.1f × %.2f = %.1f damage a second." % [String(Gear.rarity(r)["name"]), d / rk, rk, d])
		if tier == "support":
			out.append("Yours does %.1f, this does %.1f: %s." % [od, d, "%.1f more" % (d - od) if d > od else ("%.1f less" % (od - d) if d < od else "the same")])
		else:
			out.append("Against armour 0.6: %.1f ÷ 1.6 = %.1f a second (yours: %.1f)." % [d, d / 1.6, od / 1.6])
		if tier == "stretch" and d > 0.0:
			var ex: float = 1.0 + float(Gear._ability_stats(id).get("crit", 0.0))
			out.append("Time to win = 100 ÷ %s = %.1f s." % ["%.1f" % (d / 1.6) if ex <= 1.0 else "(%.1f × %.1f)" % [d / 1.6, ex], 100.0 / (d / 1.6 * ex)])
	for a in Gear.abilities_of(id):
		out.append("%s: %s" % [Gear.data()["abilities"][a]["name"], Gear.data()["abilities"][a]["text"]])
	if out.size() < 4 and it.has("text"):
		out.append(String(it["text"]))
	return out

func _detail() -> void:
	var s = GameState.ship
	var p := person()
	var y := 214.0
	if pick.is_empty():
		var id0 := String(p["gear"].get(slot, ""))
		var it0 := Gear.item(id0)
		_line(String(it0.get("name", "Nothing worn here")), y + 4, Gear.rarity_colour(Gear.rarity_of(id0)) if id0 != "" else UI.PALE, 9)
		var ls: Array = [short(id0) if id0 != "" else "Pick something from the list."]
		for a in Gear.abilities_of(id0):
			ls.append("%s: %s" % [Gear.data()["abilities"][a]["name"], Gear.data()["abilities"][a]["text"]])
		if it0.has("text"):
			ls.append(String(it0["text"]))
		_lines(ls, y + 18)
		if id0 != "" and not (slot == "hand" and id0 == "stun_baton"):
			_put(UI.button("Take off", func():
				s.take_off(p, slot)
				_build(), 80), Vector2(376, 306), 8)
		return
	var id: String = pick["id"]
	var k: int = pick["k"]
	_line(String(Gear.item(id)["name"]), y + 4, Gear.rarity_colour(Gear.rarity_of(id)), 9)
	_lines(working(id, p), y + 18)
	if k >= 0:
		_put(UI.button("Give to %s" % _name(p).split(" ")[0], func():
			s.equip_loot(p, k)
			pick = {}
			_build(), 110), Vector2(376, 306), 8)
		if not field:
			_put(UI.button("Sell %s" % TelemetryExplain.mu(s.loot_value(id)), func():
				s.sell_loot(k)
				pick = {}
				_build(), 100), Vector2(490, 306), 8)
	else:
		var lock: String = s.gear_lock_reason(id)
		var b := UI.button("Buy %s" % TelemetryExplain.mu(Gear.price(id)) if lock == "" else lock, func():
			var had := String(p["gear"].get(slot, ""))
			if had.contains("~"):
				s.take_off(p, slot)             # a find is never traded in by surprise: it goes in the locker
			if not s.buy_gear_for(p, id):
				GameState.say("Not enough MU, or already worn.")
			pick = {}
			_build(), 120)
		b.disabled = lock != "" or s.credits < Gear.price(id) or String(p["gear"].get(slot, "")) == id
		_put(b, Vector2(376, 306), 8)

func _line(tx: String, y: float, col: Color, fs: int) -> void:
	var l := UI.label(tx, col, fs)
	l.position = Vector2(380, y - 4)
	ui.add_child(l)

func _lines(ls: Array, y: float) -> void:
	var l := UI.label("\n".join(ls), UI.CREAM, 7)
	l.position = Vector2(380, y - 2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(246, 0)
	ui.add_child(l)
	l.size = Vector2(246, 74)

func _process(delta: float) -> void:
	t += delta
	if fig:
		if not drag:
			spin = 0.35 + sin(t * 0.5) * 0.5
		fig.heading = spin
		fig.step(delta)
	if "--armourydemo" in OS.get_cmdline_user_args():
		_demo()
	queue_redraw()

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		drag = ev.pressed and STAND.has_point(ev.position)
	elif ev is InputEventMouseMotion and drag:
		spin += ev.relative.x * 0.02

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(0, 0, W, H), Color("#1a2116"))
	draw_rect(Rect2(0, 0, W, 28), OLIVE)
	draw_rect(Rect2(0, 27, W, 1), BRASS)
	draw_string(font, Vector2(10, 18), "GEAR AND STATS" if field else "ARMOURY", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.GOLD)
	if field:
		draw_string(font, Vector2(150, 18), "%d in the locker · medkits: %d" % [GameState.ship.locker.size(), int(GameState.ship.kit.get("medkit", 0))], HORIZONTAL_ALIGNMENT_LEFT, 300, 9, UI.CREAM)
	else:
		draw_string(font, Vector2(100, 18), "%s · %d in the locker" % [TelemetryExplain.mu(GameState.ship.credits), GameState.ship.locker.size()], HORIZONTAL_ALIGNMENT_LEFT, 300, 9, UI.CREAM)
	draw_rect(Rect2(106, 32, 266, 298), OLIVE_D)
	draw_rect(Rect2(106, 32, 266, 298), Color(BRASS, 0.5), false, 1.0)
	draw_rect(STAND, SCREEN.lightened(0.08))
	if vp:
		draw_texture_rect(vp.get_texture(), STAND, false)
	draw_rect(Rect2(374, 210, 262, 120), SCREEN)
	draw_rect(Rect2(374, 210, 262, 120), Color(BRASS, 0.5), false, 1.0)
	var p := person()
	if p.is_empty():
		return
	var g: Dictionary = (p["gear"] as Dictionary).duplicate()
	var st0: Dictionary = Gear.stats(g, String(p.get("race", "terran")))
	if not pick.is_empty():
		g[String(Gear.item(pick["id"])["slot"])] = pick["id"]
	var st: Dictionary = Gear.stats(g, String(p.get("race", "terran")))
	draw_string(font, Vector2(112, 256), _name(p), HORIZONTAL_ALIGNMENT_LEFT, 254, 9, UI.GOLD)
	var rows := [["Shots", float(st0["gun_dmg"]), float(st["gun_dmg"]), 60.0, "damage/s"],
		["Blows", float(st0["melee"]) * float(st0["strength"]), float(st["melee"]) * float(st["strength"]), 60.0, "damage/s"],
		["Armour", float(st0["armour"]), float(st["armour"]), 5.0, "÷ %.2f" % (1.0 + float(st["armour"]))],
		["Speed", float(st0["slow"]), float(st["slow"]), 1.4, "×"]]
	if field:
		var h: Array = field.drive.health_of(p)
		draw_string(font, Vector2(216, 256), "health %d of %d" % [roundi(h[0]), roundi(h[1])], HORIZONTAL_ALIGNMENT_RIGHT, 150, 8, UI.CREAM if float(h[0]) > 0.35 * float(h[1]) else UI.DANGER)
	for i in rows.size():
		var y := 268.0 + i * 15.0
		var r: Array = rows[i]
		var up: bool = float(r[2]) > float(r[1]) + 0.004
		var dn: bool = float(r[2]) < float(r[1]) - 0.004
		draw_string(font, Vector2(112, y + 7), String(r[0]), HORIZONTAL_ALIGNMENT_LEFT, 40, 8, UI.PALE)
		draw_rect(Rect2(152, y, 120, 8), Color(1, 1, 1, 0.08))
		draw_rect(Rect2(152, y, 120 * clampf(float(r[1]) / float(r[3]), 0, 1), 8), UI.GOLD)
		if up:
			draw_rect(Rect2(152 + 120 * clampf(float(r[1]) / float(r[3]), 0, 1), y, 120 * clampf((float(r[2]) - float(r[1])) / float(r[3]), 0, 1), 8), Color("#7ddc8a"))
		elif dn:
			draw_rect(Rect2(152 + 120 * clampf(float(r[2]) / float(r[3]), 0, 1), y, 120 * clampf((float(r[1]) - float(r[2])) / float(r[3]), 0, 1), 8), UI.DANGER)
		draw_string(font, Vector2(278, y + 7), "%.2f %s" % [float(r[2]), r[4]] if i >= 2 else "%.1f %s" % [float(r[2]), r[4]], HORIZONTAL_ALIGNMENT_LEFT, 92, 8, Color("#7ddc8a") if up else (UI.DANGER if dn else UI.CREAM))

# --- recorded clip: -- --armourydemo --------------------------------------------------------------------
var _step := -1
func _seed_demo() -> void:
	var s = GameState.ship
	s.credits = maxf(s.credits, 20000.0)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	s.locker.clear()
	for id in ["rifle_t5~4.burn.crit", "greatblade_t3~3.leech.frost", "head_t5~2.vital", "armour_t7~4.hard.mend", "legs_t3~2.swift", "marksman_t2~1.long", "grenadier_t2~2.chain", "polearm_t4~3.pierce.hunter"]:
		s.locker.append(id)
	for k in 10:
		s.locker.append(Gear.roll(r, 2, 0.4))

func _demo() -> void:
	var k := int(t / 1.1)
	if k == _step:
		return
	_step = k
	var play := [["gun", ""], ["gun", "pick"], ["gun", "give"], ["armour", "pick"], ["armour", "give"], ["head", "pick"], ["head", "give"], ["legs", "pick"], ["legs", "give"], ["hand", "pick"], ["hand", "give"], ["gun", "shop"], ["", "next"]]
	if k >= play.size():
		return
	if play[k][0] != "":
		slot = play[k][0]
	match play[k][1]:
		"pick":
			tab = "locker"
			var ls := _list()
			pick = ls[0] if not ls.is_empty() else {}
		"give":
			if not pick.is_empty():
				GameState.ship.equip_loot(person(), int(pick["k"]))
			pick = {}
		"shop":
			tab = "shop"
			pick = _list()[1]
		"next":
			who += 1
			pick = {}
	_build()
