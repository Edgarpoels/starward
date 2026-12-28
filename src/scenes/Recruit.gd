extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## The Recruitment office at the Earth Spaceport (owner's X-COM squad request, 20 Dec).
## 3-6 people wait for a berth; the list changes every 30 days and depends on which races are
## friendly. Shows the bunks, the wage bill and the sums (wage × days ≤ money), the medbay and the
## memorial. Opened from Personnel; emits `closed`. The rules live in ShipState (squad section).

signal closed

const UI = preload("res://src/scenes/ui_kit.gd")
const CK = preload("res://src/scenes/crew_kit.gd")
const CrewRoom3D = preload("res://src/scenes/CrewRoom3D.gd")
const OFFICE = preload("res://assets/depot/recruit_office.jpg")
const ROOM_RECT := Rect2(8, 66, 624, 92)       # the office in 3D: each applicant stands over their card
const CARD_Y := 160.0

const W := 640.0
const H := 334.0
const OLIVE := Color("#34402a")
const OLIVE_D := Color("#20291b")
const BRASS := Color("#c9a24a")
const BRASS_D := Color("#7a5f24")
const SCREEN := Color("#0b1820")
const GLOW := Color("#7fd0ff")
const OK := Color("#7ddc8a")
const CARD_W := 100.0

var sel := 0
var t := 0.0
var ui: Control
var _demo_step := -1
var room: Control                # CrewRoom3D, recruit mode
var _resync := false             # a hire is walking out: rebuild the line-up once they are gone

func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if "--recruitdemo" in OS.get_cmdline_user_args():
		_seed_demo()
	_refresh_pool()
	room = CrewRoom3D.new()
	add_child(room)
	room.setup(ROOM_RECT, "recruit")
	_sync_room()
	_build()

func _pool_size() -> int:
	return GameState.ship.pool.size()

## the applicants in 3D, each over the middle of their card
func _sync_room() -> void:
	if room == null:
		return
	var s = GameState.ship
	var xs: Array = []
	for k in s.pool.size():
		xs.append(room.x_at_canvas(10.0 + k * (CARD_W + 4.0) + CARD_W * 0.5))
	room.xs = xs
	room.set_people(s.pool)
	room.pick(sel)

func _process(delta: float) -> void:
	t += delta
	if _resync and room and not room.walking_out():
		_resync = false
		_sync_room()
	if "--recruitdemo" in OS.get_cmdline_user_args():
		_demo()
	queue_redraw()

func _allied() -> Array:
	var st = GameState.story
	var out := []
	for r in ["krellid", "sylvari", "vaurak", "aethel", "oort"]:
		if st.allied(r):
			out.append(r)
	return out

func _refresh_pool() -> void:
	var st = GameState.story
	GameState.ship.refresh_pool(float(st.day), st.standing, _allied())

func _build() -> void:
	if ui:
		ui.queue_free()
	ui = Control.new()
	ui.size = Vector2(W, H)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	var s = GameState.ship
	var back := UI.button("Back to Personnel", func(): closed.emit(), 110)
	back.add_theme_font_size_override("font_size", 8)
	back.position = Vector2(430, 3)
	ui.add_child(back)
	sel = clampi(sel, 0, maxi(0, s.pool.size() - 1))
	if room and not _resync:
		room.pick(sel)                        # the warm spot follows the card you are looking at
	for k in s.pool.size():
		var x: float = 10.0 + k * (CARD_W + 4.0)
		var card := Control.new()
		card.position = Vector2(x, ROOM_RECT.position.y)
		card.size = Vector2(CARD_W, CARD_Y + 88.0 - ROOM_RECT.position.y)     # the figure above and the card
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.add_to_group("pad_click")            # a controller can step onto it
		card.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				sel = k
				if room:
					room.pick(k)
				_build())
		ui.add_child(card)
		var why: String = s.hire_block(k)
		var swap: bool = why != "" and s.crew.size() >= s.bunks() and s.swap_block(k) == ""
		var w: int = s.weakest_fighter()
		var label: String = "Hire" if why == "" else ("Swap for %s" % String(s.crew[w]["name"]).get_slice(" ", 0) if swap else "Can't hire")
		var hb := UI.button(label, func(): _swap(k) if swap else _hire(k), CARD_W - 8)
		hb.add_theme_font_size_override("font_size", 8)
		hb.position = Vector2(x + 4, CARD_Y + 90.0)
		hb.disabled = why != "" and not swap
		hb.tooltip_text = ("Bunks full: %s (your weakest fighter) leaves with a week's pay, %d MU, and the recruit takes the bunk." % [s.crew[w]["name"], int(s.payoff(w))]) if swap else why
		ui.add_child(hb)

func _hire(k: int) -> void:
	var s = GameState.ship
	var st = GameState.story
	var m: Dictionary = s.hire(k, float(st.day))
	if m.is_empty():
		GameState.say(s.hire_block(k))
		return
	var post := String(m["role"])
	GameState.say("%s joins the crew as %s." % [m["name"], "a fighter" if post == "Fighter" else "the new " + String(CK.POST.get(post, post))])
	GameState.notify()
	if room:
		room.hire_walk(k)                      # they walk out through the door to their bunk
		_resync = true
	sel = 0
	_build()

## the bunks are full: the weakest fighter leaves with a week's pay and the recruit takes the bunk
func _swap(k: int) -> void:
	var s = GameState.ship
	var m: Dictionary = s.hire_swap(k, float(GameState.story.day))
	if m.is_empty():
		GameState.say(s.swap_block(k))
		return
	GameState.say("%s leaves with a week's pay; %s takes the bunk." % [m.get("replaced", "A fighter"), m["name"]])
	GameState.notify()
	if room:
		room.hire_walk(k)
		_resync = true
	sel = 0
	_build()

# --- drawing -----------------------------------------------------------------------

func _panel(r: Rect2, bg: Color) -> void:
	draw_rect(r.grow(1.5), Color(0, 0, 0, 0.4))
	draw_rect(r, bg)
	draw_rect(r, BRASS_D, false, 1.0)
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		draw_rect(Rect2(c - Vector2(2, 2), Vector2(4, 4)), BRASS)

func _draw() -> void:
	var font := get_theme_default_font()
	var s = GameState.ship
	var st = GameState.story
	draw_rect(Rect2(0, 0, W, H), OLIVE_D)
	draw_texture_rect_region(OFFICE, Rect2(0, 24, W, H - 24), Rect2(0, 40, OFFICE.get_width(), OFFICE.get_width() * (H - 24) / W), Color(0.75, 0.75, 0.75))
	draw_rect(Rect2(0, 0, W, 24), Color("#1a2216"))
	draw_line(Vector2(0, 24), Vector2(W, 24), BRASS, 1.5)
	draw_string(font, Vector2(10, 16), "RECRUITMENT OFFICE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.GOLD)
	draw_string(font, Vector2(150, 16), "· a berth, a wage and a place in the squad", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(UI.GOLD, 0.6))
	_draw_bunks(font)
	for k in s.pool.size():
		_draw_card(font, k, Rect2(10.0 + k * (CARD_W + 4.0), CARD_Y, CARD_W, 88))
	if s.pool.is_empty():
		draw_string(font, Vector2(10, 180), "Nobody is waiting today. New faces arrive every 30 days.", HORIZONTAL_ALIGNMENT_CENTER, W - 20, 9, UI.PALE)
	_draw_sums(font)
	_draw_medbay(font)

## the bunks: one bed per berth, coloured by who sleeps there
func _draw_bunks(font: Font) -> void:
	var s = GameState.ship
	var r := Rect2(8, 28, 624, 36)
	_panel(r, Color("#152019"))
	var n: int = s.bunks()
	draw_string(font, Vector2(14, 40), "BUNKS", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	for b in n:
		var p := Vector2(56 + b * 17, 31)
		draw_rect(Rect2(p, Vector2(14, 9)), Color("#0a1010"))
		draw_rect(Rect2(p, Vector2(14, 9)), BRASS_D, false, 1.0)
		if b < s.crew.size():
			var c: Dictionary = s.crew[b]
			var col: Color = UI.DANGER if String(c.get("state", "ok")) == "wounded" else (UI.GOLD if String(c["role"]) in CK.ROLES else OK)
			draw_rect(Rect2(p + Vector2(2, 2), Vector2(10, 5)), col)
	var hull: String = String(s.HULLS.get(s.hull_id, {}).get("name", s.hull_id))
	draw_string(font, Vector2(14, 58), "%d of %d taken on the %s  ·  gold officers, green fighters, red in the medbay" % [s.crew.size(), n, hull], HORIZONTAL_ALIGNMENT_LEFT, 400, 6, UI.PALE)
	var days_left: float = s.POOL_DAYS - (float(GameState.story.day) - float(s.pool_day))
	draw_string(font, Vector2(420, 40), "Wages: %d people = %d MU a day" % [s.crew.size(), int(s.wages_per_day())], HORIZONTAL_ALIGNMENT_RIGHT, 206, 7, UI.CREAM)
	draw_string(font, Vector2(420, 52), "New faces in %d days" % maxi(0, ceili(days_left)), HORIZONTAL_ALIGNMENT_RIGHT, 206, 6, UI.PALE)

func _draw_card(font: Font, k: int, r: Rect2) -> void:
	var s = GameState.ship
	var m: Dictionary = s.pool[k]
	var race := String(m.get("race", "terran"))
	var on := k == sel
	draw_rect(r, SCREEN if not on else Color("#12303d"))
	draw_rect(r, BRASS if on else BRASS_D, false, 1.5 if on else 1.0)
	draw_string(font, r.position + Vector2(0, 8), String(m["name"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 8, UI.GOLD if on else UI.CREAM)
	draw_string(font, r.position + Vector2(0, 18), String(CK.race(race).get("short", race)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 6, CK.colour(race))
	var post := String(m.get("offer", ""))
	var kind := "Fighter" if post == "" else "Officer: " + post
	draw_string(font, r.position + Vector2(0, 28), kind, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 6, OK if post == "" else UI.GOLD)
	if post != "" and post in s.empty_posts():
		draw_string(font, r.position + Vector2(0, 36), "fills the empty post!", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 5, UI.DANGER)
	# how far each skill can grow for this race (level 1 now, the bar is the race's ceiling)
	var y := r.position.y + 40.0
	for sk in ["Combat"] + (["%s" % post] if post != "" else []):
		var top: int = s.max_level(race, sk)
		draw_string(font, Vector2(r.position.x + 4, y + 5), sk.substr(0, 7), HORIZONTAL_ALIGNMENT_LEFT, -1, 5, UI.PALE)
		var bar := Rect2(r.position.x + 38, y, 56, 4)
		draw_rect(bar, Color("#061010"))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(top) / 8.0, 4)), Color(GLOW, 0.35))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x / 8.0, 4)), OK)
		draw_string(font, Vector2(bar.end.x - 20, y + 11), "L1 → L%d" % top, HORIZONTAL_ALIGNMENT_RIGHT, 20, 5, UI.PALE)
		y += 14.0
	draw_string(font, r.position + Vector2(4, 76), "fee", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	draw_string(font, r.position + Vector2(0, 76), "%d MU" % int(m["fee"]), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4, 7, UI.GOLD)
	draw_string(font, r.position + Vector2(4, 85), "wage", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	draw_string(font, r.position + Vector2(0, 85), "%d MU a day" % int(m["wage"]), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4, 7, UI.CREAM)

## the sums for the chosen recruit, by tier (shown, never tested)
func _draw_sums(font: Font) -> void:
	var s = GameState.ship
	var st = GameState.story
	var r := Rect2(8, 272, 392, 60)
	_panel(r, SCREEN)
	draw_string(font, r.position + Vector2(6, 11), "THE SUMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, GLOW)
	var now: float = s.wages_per_day()
	var money: float = s.credits
	var lines := []
	if s.pool.is_empty():
		lines.append("Crew wages: %d MU a day. Your %d MU pays them for %.1f days (money ÷ wages)." % [int(now), int(money), money / maxf(now, 1.0)])
	else:
		var m: Dictionary = s.pool[sel]
		var w := float(m["wage"])
		var fee := float(m["fee"])
		var after := now + w
		var left := money - fee
		var tier := String(st.difficulty)
		if tier == "support":
			lines.append("Hiring %s costs %d MU today, then %d MU a day." % [String(m["name"]).split(" ")[0], int(fee), int(w)])
			lines.append("The whole crew would cost %d MU a day instead of %d." % [int(after), int(now)])
			lines.append("Bunks: %d taken, %d free." % [s.crew.size(), s.bunks() - s.crew.size()])
		else:
			if s.crew.size() >= s.bunks():
				var wf: int = s.weakest_fighter()
				if wf >= 0:
					lines.append("Bunks full: %d of %d. Swap: %s leaves with a week's pay (7 × %d = %d MU) to make room." % [s.crew.size(), s.bunks(), String(s.crew[wf]["name"]), int(s.crew[wf].get("wage", 0)), int(s.payoff(wf))])
				else:
					lines.append("Bunks full: %d of %d. Buy a bigger ship before hiring." % [s.crew.size(), s.bunks()])
			else:
				lines.append("Bigger crew: %d + %d = %d MU a day   ·   bunks %d + 1 = %d of %d" % [int(now), int(w), int(after), s.crew.size(), s.crew.size() + 1, s.bunks()])
			lines.append("wage × days ≤ money:  %d × d ≤ %d − %d (fee)  →  d ≤ %.1f days" % [int(after), int(money), int(fee), maxf(left, 0.0) / after])
			if tier == "stretch":
				lines.append("Over 30 days: %d × 30 = %d MU for the crew; %s alone: %d × 30 + %d = %d MU" % [int(after), int(after * 30.0), String(m["name"]).split(" ")[0], int(w), int(fee), int(w * 30.0 + fee)])
			else:
				lines.append("Fighters cost %d MU a day, officers %d: officers know a post, fighters only fight." % [int(s.WAGE_FIGHTER), int(s.WAGE_OFFICER)])
	var y := r.position.y + 22.0
	for l in lines:
		draw_string(font, Vector2(r.position.x + 6, y), String(l), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 7, UI.CREAM)
		y += 10.0

## who is in the medbay, and who will not come home
func _draw_medbay(font: Font) -> void:
	var s = GameState.ship
	var st = GameState.story
	var r := Rect2(406, 272, 226, 60)
	_panel(r, Color("#152019"))
	draw_string(font, r.position + Vector2(6, 11), "MEDBAY", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.DANGER)
	var y := r.position.y + 19.0
	var any := false
	for c in s.crew:
		if String(c.get("state", "ok")) == "wounded":
			any = true
			draw_string(font, Vector2(r.position.x + 6, y), "%s  %d/%d HP · %.1f days (%d ÷ %.0f a day)" % [String(c["name"]).split(" ")[0], int(c["hp"]), int(c["hp_max"]), float(c["recover_days"]), int(float(c["hp_max"]) - float(c["hp"])), s.heal_rate(String(st.difficulty))], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 6, UI.CREAM)
			y += 9.0
	if not any:
		draw_string(font, Vector2(r.position.x + 6, y), "Empty: everyone is fit for duty.", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
		y += 9.0
	draw_string(font, Vector2(r.position.x + 6, y + 4), "MEMORIAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	y += 13.0
	if s.memorial.is_empty():
		draw_string(font, Vector2(r.position.x + 6, y), "No one lost.", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	for k in range(s.memorial.size() - 1, maxi(-1, s.memorial.size() - 4), -1):
		var d: Dictionary = s.memorial[k]
		draw_string(font, Vector2(r.position.x + 6, y), "† %s (%s), day %d: %s" % [d["name"], d["role"], int(float(d["day"])), d.get("cause", "")], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 6, UI.CREAM)
		y += 9.0

# --- recorded clip: -- --door=recruit --recruitdemo -------------------------------------------

func _seed_demo() -> void:
	var s = GameState.ship
	var st = GameState.story
	st.day = 40.0
	s.crew_day = 40.0
	s.credits = 3200.0
	st.stand("krellid", 70.0)
	if s.crew.size() >= 8:
		s.kill(7, "lost in a boarding at Wolf 359", 31.0)
		s.wound(6, 45.0, String(st.difficulty))

func _demo() -> void:
	var steps := [2.5, 4.5, 6.5, 9.0]
	var n := 0
	for x in steps:
		if t >= x:
			n += 1
	if n - 1 <= _demo_step:
		return
	_demo_step = n - 1
	match _demo_step:
		0: sel = 1; _build()
		1: sel = 2; _build()
		2: _hire(2)
		3: sel = 0; _build()
