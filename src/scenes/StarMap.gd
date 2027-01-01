extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## The star map: the region you are in, its stars, your jump range, wormholes,
## and the flare wave creeping out from the Galactic Core. Click a star to see
## the jump: distance (Pythagoras on the chart), fuel and days. Arriving can
## bring a contact. In a system you can scan the star and orbit its planets.

const FieldRepair = preload("res://src/sim/FieldRepair.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const CK = preload("res://src/scenes/crew_kit.gd")

const MAP := Rect2(8, 22, 440, 226)
const SPEC_COL := {"O": Color(0.6, 0.7, 1.0), "B": Color(0.7, 0.8, 1.0), "A": Color(0.9, 0.93, 1.0), "F": Color(1.0, 0.98, 0.9),
	"G": Color(1.0, 0.92, 0.65), "K": Color(1.0, 0.75, 0.45), "M": Color(1.0, 0.55, 0.4), "B9": Color(0.7, 0.8, 1.0)}
const SPEC_TEMP := {"O": 35000, "B": 20000, "A": 9000, "F": 7000, "G": 5800, "K": 4500, "M": 3200}

var chart
var region := "sol"
var sel := ""
var t := 0.0
var side: VBoxContainer
var keys: HBoxContainer
var rng := RandomNumberGenerator.new()
var backdrop: Texture2D
var glow_tex: Texture2D
var galaxy_tex: Texture2D
var demo_t := 0.0
var after_fight := false      # we came here straight from a fight: say so

# a star as a telescope sees it: a soft halo in the star's colour, a white-hot core,
# and four faint diffraction spikes on the brighter ones
func _star(p: Vector2, col: Color, k: float, spikes: bool) -> void:
	var tw := 0.92 + 0.08 * sin(t * 2.3 + p.x * 0.37 + p.y)
	var h := 13.0 * k
	draw_texture_rect(glow_tex, Rect2(p - Vector2(h, h), Vector2(h, h) * 2.0), false, Color(col, 0.55 * tw))
	var c := 4.0 * k
	draw_texture_rect(glow_tex, Rect2(p - Vector2(c, c), Vector2(c, c) * 2.0), false, Color(col.lerp(Color.WHITE, 0.6), 1.0))
	draw_circle(p, 1.1 * k, Color(1, 1, 1, 0.95))
	if spikes:
		var L := 11.0 * k * tw
		for d in [Vector2(1, 0), Vector2(0, 1)]:
			for st in 4:
				var a := 0.45 * (1.0 - st / 4.0)
				var r0 := L * st / 4.0
				var r1 := L * (st + 1) / 4.0
				var cc := Color(col.lerp(Color.WHITE, 0.5), a)
				draw_line(p + d * r0, p + d * r1, cc, 1.0, true)
				draw_line(p - d * r0, p - d * r1, cc, 1.0, true)

func _ready() -> void:
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.15, 0.45, 1.0])
	gr.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
	gt.gradient = gr
	glow_tex = gt
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	chart = GameState.galaxy.chart
	var si: Image = load(GameState.ship.sprite_path()).get_image()
	si.generate_mipmaps()                                      # drawn very small here: no shimmer
	ship_tex = ImageTexture.create_from_image(si)
	rng.seed = Time.get_ticks_usec()
	backdrop = load("res://assets/map/starfield.jpg") if ResourceLoader.exists("res://assets/map/starfield.jpg") else load("res://assets/map/backdrop.jpg")
	galaxy_tex = load("res://assets/map/galaxy.jpg") if ResourceLoader.exists("res://assets/map/galaxy.jpg") else null
	var s = GameState.ship
	if "--pricedemo" in OS.get_cmdline_user_args() and s.hull > 80.0:   # with --tradedemo: allied with the Krellid, low fuel, dented hull
		s.fuel_t = 12.0
		s.hull = 70.0
		GameState.story.stand("krellid", 70.0)
	if "--colonymap" in OS.get_cmdline_user_args() and GameState.story.colonies.is_empty():
		_seed_colony_map()
	region = chart.star(s.star).get("region", "sol")
	after_fight = bool(GameState.ctx.get("after_fight", false))
	GameState.ctx.erase("after_fight")
	s.location = ""
	GameState.story.set_crew(s.crew)
	sel = s.star
	var want := String(GameState.ctx.get("map_sel", ""))       # the bridge set a course
	GameState.ctx.erase("map_sel")
	if want != "" and not chart.star(want).is_empty():
		sel = want
		region = chart.star(want).get("region", region)
	_build()
	_check_clock()

func _here() -> String:
	return GameState.ship.star

var side_sc: ScrollContainer
## a finger may start its drag on a button and still scroll the list
func _side_pass() -> void:
	if side == null or not is_instance_valid(side):
		return
	for n in side.find_children("*", "Control", true, false):
		if (n as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			(n as Control).mouse_filter = Control.MOUSE_FILTER_PASS

func _build() -> void:
	if side_sc:
		side_sc.queue_free()
	if keys:
		keys.queue_free()
		keys = null
	var s = GameState.ship
	var st = GameState.story
	side = VBoxContainer.new()
	side.add_theme_constant_override("separation", 3)
	side.custom_minimum_size = Vector2(172, 0)
	# a busy star has more to do than fits: the list scrolls (wheel, bar, or a finger)
	side_sc = ScrollContainer.new()
	side_sc.position = Vector2(453, 24)
	side_sc.size = Vector2(186, 324)
	side_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	side_sc.add_child(side)
	add_child(side_sc)
	_side_pass.call_deferred()
	if not trip.is_empty():
		_trip_panel()
		return
	if not pending.is_empty():
		_contact_choice()
		return
	if not event.is_empty():
		_event_choice()
		return
	var here := _here()
	_lead_row(here)
	var target: Dictionary = chart.star(sel)
	_line(target.get("name", "?"), UI.GOLD, 11)
	var reg: Dictionary = chart.region_of(sel)
	_line("%s star, about %s K.  %s" % [target.get("type", "?"), _temp(String(target.get("type", "G"))), "Owners: " + CK.race(target.get("owner", "terran")).get("name", "?")], UI.PALE, 7)
	if target.has("real"):
		# (audit P8) two distances for one star: say which is which. The real one is in 3D space; the
		# chart is a flat picture spread out so the stars don't overlap, and jumps follow the chart.
		var real: String = String(target["real"])
		var m := RegEx.create_from_string("^([0-9.]+) ly( away)?[ .:]*").search(real)
		if m and chart.star("sol").size() > 0:
			var rest := real.substr(m.get_end()).strip_edges()
			if rest != "":
				rest = rest.left(1).to_upper() + rest.substr(1)
			_line("From the Sun: %s ly (real, in 3D space). %s" % [m.get_string(1), rest], UI.CREAM, 7)
			_line("The chart is flat, so it shows %.1f ly from Sol (a flat map can't keep every 3D distance). Jumps go from where you are now, by chart distance." % chart.dist_ly("sol", sel), UI.PALE, 7)
		else:
			_line(real, UI.CREAM, 7)
	if target.get("type", "") != "BH":
		var fd: float = chart.flare_day(sel)
		if chart.flaring(sel, st.day):
			_line("FLARING since day %d." % int(maxf(fd, -999)) if fd >= 0.0 else "FLARING — it flared before you set out.", UI.DANGER, 8)
		else:
			_line("The wave reaches it on day %d." % int(fd), UI.PALE, 7)
	if sel == here:
		_at_star()
	else:
		var c: Dictionary = chart.jump_cost(here, sel, s.skill("Navigation"))
		var rng_ly: float = chart.jump_range(s.skill("Navigation"))
		var dx: float = chart.pos(sel).x - chart.pos(here).x
		var dy: float = chart.pos(sel).y - chart.pos(here).y
		_line("From %s: √(%.1f² + %.1f²) = %.1f ly" % [String(chart.star(here).get("name", here)), absf(dx), absf(dy), c["ly"]], UI.CREAM, 8)
		_line("Jump: %.1f t fuel, %.1f days.  Your range: %.1f ly." % [c["fuel"], c["days"], rng_ly], UI.CREAM, 8)
		var ok: bool = c["ly"] <= rng_ly and c["fuel"] <= s.fuel_t
		var b := UI.button("JUMP" if ok else ("Out of range" if c["ly"] > rng_ly else "Not enough fuel"), func(): _set_off(sel), 160)
		b.disabled = not ok
		side.add_child(b)
		side.add_child(UI.row([UI.help(func(): TelemetryExplain.show_card("ftl", {"ly": c["ly"], "fuel": c["fuel"], "days": c["days"], "range": rng_ly}))]))
	keys = UI.row([
		UI.button("Captain's Log", _log, 110),
		UI.button("Races", _races, 60),
		UI.button("BACK", _back, 50),
		UI.help(func(): TelemetryExplain.show_card("wave", {"ly": maxf(0.0, 26000.0 - chart.wave_radius(st.day)), "speed": float(chart.wave["speed_ly_day"]), "days_left": st.days_left()})),
	])
	keys.position = Vector2(232, 306)
	add_child(keys)
	queue_redraw()

const MQ = preload("res://src/sim/MainQuest.gd")
var lead_to := ""              # where the Director's order leads
var lead_way: Array = []       # the stars on the way there, the next one first

## the standing order, first thing on the panel: where it leads and the very next jump
func _lead_row(here: String) -> void:
	var st = GameState.story
	var ld: Array = MQ.lead(st, chart, here, GameState.ship.skill("Navigation"))
	lead_to = String(ld[0])
	lead_way = ld[1]
	if lead_to == "" or here == "sol" and lead_to == "sol":
		return
	var q: Dictionary = MQ.now(st)
	if lead_way.is_empty():
		_line("★ ORDER: %s. %s" % [q["title"], "It is here, at %s." % chart.star(here)["name"] if lead_to == here else "No known way to %s yet." % chart.star(lead_to)["name"]], UI.GOLD, 7)
		return
	var nx := String(lead_way[0])
	var hole := String(chart.star(nx)["region"]) != String(chart.star(here)["region"])
	var b := UI.button("★ ORDER: %s%s" % ["wormhole to " if hole else "next jump, ", chart.star(nx)["name"]], func():
		sel = here if hole else nx                     # (a wormhole is entered from the list of the star you are at)
		region = chart.star(here)["region"]
		_build(), 172)
	b.name = "Lead"
	b.add_theme_font_size_override("font_size", 7)
	side.add_child(b)
	if lead_way.size() > 1:
		_line("%s: %d jumps from here." % [chart.star(lead_to)["name"], lead_way.size()], UI.PALE, 7)

## people live here: ask, and a ship comes out to talk (owner, 30 Dec: an order must never wait for luck)
func _call_row(here: String, owner: String) -> void:
	if owner in ["terran", "sol", "pyre", ""]:
		return
	var who := String(CK.race(owner)["short"])
	var cb := UI.button("CALL THE %s (1 day)" % who.to_upper(), func():
		GameState.story.pass_days(1.0)
		if _check_clock():
			return
		GameState.say("The %s answer. A ship comes out to meet you: press HAIL to talk." % who)
		GameState.ctx = {"contact": "%s_trader" % owner, "contact_key": "call_%s@%d" % [here, int(GameState.story.day * 10.0)]}
		GameState.goto("Encounter"), 172)
	cb.name = "CallThem"
	cb.add_theme_font_size_override("font_size", 8)
	side.add_child(cb)

func _at_star() -> void:
	var s = GameState.ship
	var st = GameState.story
	var here := _here()
	var star: Dictionary = chart.star(here)
	if after_fight:
		_line("The fight is over. You are still at %s: land on a world, trade, or pick a star to go on." % star.get("name", here), UI.GOLD, 8)
	else:
		_line("You are here.", UI.LOGO, 8)
	if here == "sol":
		side.add_child(UI.button("Fly in the Sol system", func(): s.location = "earth"; GameState.goto("SpaceFlight"), 160))
	if star.get("kindling", false):
		_kindling()
		return
	if star.get("type", "") != "BH" and here != "sol":
		var flaring: bool = chart.flaring(here, st.day)
		var done: bool = here in st.flares_scanned
		var b := UI.button("Scan the star" + (" ✓" if done else ""), _scan_star, 160)
		b.disabled = done
		side.add_child(b)
	if s.hull < 99.5:
		_mend_row()
	var owner: String = star.get("owner", "terran")
	if here != "sol":
		_call_row(here, owner)
	if here != "sol" and owner != "pyre" and s.fuel_t < s.fuel_cap_t() - 0.5:
		var price := fuel_price(owner)
		var want: float = fuel_to_buy(owner)
		var fb := UI.button("Buy %.0f t of fuel from the %s (%d MU/t)" % [want, CK.race(owner)["short"], int(price)] if want >= 1.0
			else "Not enough MU for fuel (%d MU a tonne)" % int(price), func(): _buy_fuel(want, price), 172)
		fb.add_theme_font_size_override("font_size", 7)
		fb.disabled = want < 1.0
		side.add_child(fb)
		_line("Fuel: " + Prices.note(st, owner, Prices.FUEL_BASE, "MU a tonne"), UI.PALE, 6)
	if not star.get("kindling", false) and s.fuel_t < s.fuel_cap_t() - 0.5 and here != "sol" and star.get("type", "") != "BH":
		var hot: bool = chart.flaring(here, st.day)
		var kb := UI.button("Flaring: too hot to skim" if hot else "Skim star for fuel: %.0f t, %.1f days" % [Scoop.room(s), Scoop.days(Scoop.room(s), Scoop.STAR_T_DAY)], _skim, 134)
		kb.add_theme_font_size_override("font_size", 7)
		kb.disabled = hot
		side.add_child(UI.row([kb, UI.help(func(): TelemetryExplain.show_custom("Skimming a star", "time = tonnes ÷ rate", Scoop.card(s, Scoop.STAR_T_DAY, String(st.difficulty), "A star")))]))
	if CargoPod.owned(s) and (CargoPod.state(s) != "home" or not s.cargo.is_empty()):
		var ly: float = chart.dist_ly("sol", here) if star.get("region", "sol") == "sol" else 100.0
		var cb := UI.button(CargoPod.label(s), func():
			CargoPod.send(s, st, ly)
			Sound.play("zz_pod_launch", -4.0)
			GameState.say("Pod away. You are paid when it reaches Earth.")
			GameState.notify()
			_build(), 134)
		cb.add_theme_font_size_override("font_size", 7)
		cb.disabled = CargoPod.state(s) != "home"
		pod_btn = cb
		side.add_child(UI.row([cb, UI.help(func(): TelemetryExplain.show_custom("The cargo pod", "MU = tonnes × price a tonne", CargoPod.card(s, String(st.difficulty), ly)))]))
	if stranded():
		_line("You cannot reach any star with the fuel you have or can buy. A rescue ship can tow you home to Earth.", UI.GOLD, 7)
		var tb := UI.button("Call a rescue tow (%d MU%s)" % [int(s.TOW_COST), "" if s.credits >= s.TOW_COST else ", added to your loan"], func():
			s.rescue_tow()
			GameState.say("Towed home to Earth. The bill has been charged.")
			GameState.goto("StarportDeck"), 172)
		tb.add_theme_font_size_override("font_size", 7)
		side.add_child(tb)
	if here != "sol" and owner != "pyre" and s.hull < 99.5:
		# an alien yard can weld plate too, at a mark-up (their plate, their rules); friends pay less
		var rc := alien_repair_cost(owner)
		var rb := UI.button("Repair the hull at the %s yard: %s" % [CK.race(owner)["short"], TelemetryExplain.mu(rc)], func(): _alien_repair(owner), 172)
		rb.add_theme_font_size_override("font_size", 7)
		rb.disabled = rc > s.credits
		side.add_child(rb)
		_line("Repairs: " + Prices.note(st, owner, s.repair_cost() * Prices.REPAIR_MARKUP, "MU"), UI.PALE, 6)
	if here != "sol" and owner != "pyre" and not s.cargo.is_empty():
		var total := 0.0
		for lot in s.cargo:
			total += s.lot_value(lot) * trade_mult(owner, String(lot["id"]))
		var wants: Array = WANTS.get(owner, [])
		var names: Array = []
		for wid in wants:
			if s.mineral_table.has(wid):
				names.append(String(s.mineral_table[wid]["name"]).to_lower())
		if not names.is_empty():
			_line("The %s pay well for:\n%s." % [CK.race(owner)["short"], ", ".join(names)], UI.PALE, 7)
		var sb := UI.button("Sell all cargo to the %s: %s" % [CK.race(owner)["short"], TelemetryExplain.mu(total)], func(): _sell_all(owner), 172)
		sb.add_theme_font_size_override("font_size", 7)
		side.add_child(sb)
		var base := 0.0
		for lot in s.cargo:
			base += s.lot_value(lot) * (Prices.WANTED if String(lot["id"]) in wants else Prices.OTHER)
		_line("Selling: " + Prices.note(st, owner, base, "MU", true), UI.PALE, 6)
	if here != "sol":
		for b in GameState.galaxy.star_bodies(here):
			var body: Dictionary = b
			var tag := ""
			if body.get("life", false):
				tag += " · life?"
			if body.has("ruin"):
				tag += " · structures?"
			var wname: String = String(GameState.galaxy.chart.WORLDS.get(body.get("world", ""), {}).get("name", "")).split(" (")[0]
			var pb := UI.button("Orbit %s  %s %.2f g%s" % [body["name"], wname.to_lower(), float(body["g"]), tag], func(): _orbit(body["id"]), 172)
			pb.add_theme_font_size_override("font_size", 7)
			pb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			side.add_child(pb)
	var w: Dictionary = chart.wormhole_at(here)
	if not w.is_empty():                                   # last: leaving is the one thing nobody should press by accident
		_line("Leave this region:", UI.PALE, 7)
		var other: String = chart.wormhole_other(w, here)
		var label := "Enter the %s → %s (%d days)" % [w["name"], chart.star(other)["name"], int(w["days"])]
		var wb := UI.button(label, func(): _set_off_hole(w), 172)
		wb.add_theme_font_size_override("font_size", 7)
		if w.has("needs_clue") and not st.has_clue(w["needs_clue"]):
			wb.disabled = true
			_line("The gate is there, but you do not know a safe path through it.", UI.PALE, 7)
		if float(w["fuel"]) > s.fuel_t:
			wb.disabled = true
		side.add_child(wb)

## What each race is short of, so pays more for. Carrying the right cargo to the right
## people is worth the fuel: supply and demand.
const WANTS := {
	"terran": ["platinum", "rare_earths"],
	"krellid": ["nickel_iron", "ilmenite", "iron_oxide"],
	"sylvari": ["water_ice", "ammonia_ice", "sulfate_salts"],
	"vaurak": ["platinum", "nickel_iron", "sulfur"],
	"aethel": ["rare_earths", "olivine", "basalt"],
	"oort": ["hydrocarbons", "sulfur", "nitrogen_ice"],
}

const Scoop = preload("res://src/sim/Scoop.gd")
const CargoPod = preload("res://src/sim/CargoPod.gd")
var pod_btn: Button
func _skim() -> void:
	var s = GameState.ship
	var got: Dictionary = Scoop.fill(s, GameState.story, Scoop.STAR_T_DAY)
	Sound.play("zz_reward", -6.0)
	GameState.say("The ship skims the star: %.1f t of hydrogen in %.1f days. Tank full." % [float(got["t"]), float(got["days"])])
	s.xp_for("Science", 5.0)
	GameState.notify()
	GameState.save_game(1)
	if not _check_clock():
		_build()

const Prices = preload("res://src/sim/StationPrices.gd")

func trade_mult(owner: String, item: String) -> float:
	# wanted goods fetch 70% more, the rest 15% less than at Earth; divided by the stance factor
	# (src/sim/StationPrices.gd): allies pay more, hostile races less
	return Prices.sell_mult(GameState.story, owner, item in WANTS.get(owner, []))

func _sell_all(owner: String) -> void:
	var s = GameState.ship
	var total := 0.0
	for lot in s.cargo:
		total += s.lot_value(lot) * trade_mult(owner, String(lot["id"]))
	s.credits += total
	s.cargo.clear()
	GameState.say("Sold the hold to the %s for %s." % [CK.race(owner)["short"], TelemetryExplain.mu(total)])
	GameState.notify()
	GameState.save_game(1)
	_build()

func fuel_price(owner: String) -> float:
	# dearer far from home; × the stance factor (allies 0.85 … aggressive 1.2)
	return Prices.fuel(GameState.story, owner)

func alien_repair_cost(owner: String) -> float:
	return Prices.repair(GameState.story, owner, GameState.ship.repair_cost())

func _alien_repair(owner: String) -> void:
	var s = GameState.ship
	var rc := alien_repair_cost(owner)
	if rc > s.credits:
		return
	s.credits -= rc
	s.hull = 100.0
	GameState.say("The %s yard welds new plate: hull 100%%. Cost %s." % [CK.race(owner)["short"], TelemetryExplain.mu(rc)])
	GameState.notify()
	_build()

## the hull mended with metal you mined, wherever you are (src/sim/FieldRepair.gd)
func _mend_row() -> void:
	var s = GameState.ship
	var tier := String(GameState.story.difficulty)
	if FieldRepair.can(s):
		var mb := UI.button(FieldRepair.label(s), func():
			var p: Dictionary = FieldRepair.mend(s)
			Sound.play("zz_reward", -6.0)
			GameState.say(FieldRepair.said(s, p, tier))
			GameState.notify()
			GameState.save_game(1)
			_build(), 132)
		mb.add_theme_font_size_override("font_size", 7)
		side.add_child(UI.row([mb, UI.help(func(): TelemetryExplain.show_custom("Mending with mined metal", "hull % = tonnes × % a tonne", FieldRepair.card(s, tier)))]))
	else:
		_line("Hull %d%%. Mine iron oxide, nickel-iron or ilmenite and you can mend it yourself." % roundi(s.hull), UI.PALE, 7)

## how many tonnes the captain can pay for here (never below none: wages can put the purse in debt)
func fuel_to_buy(owner: String) -> float:
	var s = GameState.ship
	if owner == "pyre":
		return 0.0
	return maxf(0.0, minf(s.fuel_cap_t() - s.fuel_t, floorf(s.credits / fuel_price(owner))))

## away from Sol with no jump and no wormhole in reach, even after buying all the fuel they can pay for
func stranded() -> bool:
	var s = GameState.ship
	var here := _here()
	if here == "sol" or Scoop.star_ok(chart.star(here), chart.flaring(here, GameState.story.day)):
		return false                                       # (a star to skim fills the tank)
	var have: float = s.fuel_t + fuel_to_buy(chart.star(here).get("owner", "terran"))
	var nav: int = s.skill("Navigation")
	for id in chart.stars:
		if id == here:
			continue
		var c: Dictionary = chart.jump_cost(here, id, nav)
		if float(c["ly"]) <= chart.jump_range(nav) and float(c["fuel"]) <= have:
			return false
	var w: Dictionary = chart.wormhole_at(here)
	return w.is_empty() or float(w["fuel"]) > have or (w.has("needs_clue") and not GameState.story.has_clue(w["needs_clue"]))

func _buy_fuel(t_: float, price: float) -> void:
	var s = GameState.ship
	s.fuel_t += t_
	s.credits -= t_ * price
	GameState.say("Bought %.0f t of fuel for %s." % [t_, TelemetryExplain.mu(t_ * price)])
	_build()

func _kindling() -> void:
	var st = GameState.story
	var s = GameState.ship
	var p: Dictionary = st.path_progress()
	_line("The Kindling: a ring of Forebear machines round the black hole, pulsing.", UI.CREAM, 7)
	if st.flag("payload"):
		side.add_child(UI.button("Deploy the damping payload", func(): _end("cure"), 172))
	var co: Dictionary = p["coalition"]
	if co["languages"] >= co["languages_need"] and co["allies"] >= co["allies_need"] and co["clues"] >= co["clues_need"]:
		side.add_child(UI.button("Call the Coalition fleets", func(): _end("coalition"), 172))
	if st.has_clue("resonance") and p["breakthrough"]["clues"] >= 3:
		var lc: int = s.fitted_class("laser")
		var dc: int = s.fitted_class("deflector")
		_line("Your ship: class %d laser, class %d shields. Tune the counter-pulse when the comms open: it stalls the flagship while you fire or board." % [lc, dc], UI.CREAM, 7)
		if mini(lc, dc) < 3:
			_line("Science: a very hard fight in this ship. Class 3 of each gives you a fair chance with the counter-pulse; class 4 can win without it." if mini(lc, dc) == 2 else "Science: you would almost certainly lose. Fit class 2 or better of each first.", UI.DANGER, 7)
		side.add_child(UI.button("Attack the Pyre flagship", func():
			GameState.ctx = {"contact": "pyre_late", "contact_key": "flagship", "ending": "breakthrough"}
			GameState.goto("Encounter"), 172))
	if side.get_child_count() < 4:
		_line("You cannot stop it yet. Read the Captain's Log for what each way needs.", UI.PALE, 7)

var pending: Dictionary = {}

func _contact_choice() -> void:
	var cname := String(pending["contact"]).split("_")[0]
	_line("SENSORS: CONTACT", UI.GOLD, 11)
	_line("A %s ship is on the far side of the system, about 2 light-minutes out. They have not closed on you yet." % CK.race(cname).get("name", "unknown"), UI.CREAM, 8)
	_line("You can go and meet them, or keep your distance and slip past.", UI.PALE, 7)
	side.add_child(UI.button("Meet them", func():
		GameState.ctx = pending
		pending = {}
		GameState.goto("Encounter"), 172))
	side.add_child(UI.button("Steer clear", func():
		GameState.say("You keep your distance. They do not follow.")
		pending = {}
		if _here() == "sol":
			GameState.ship.location = "earth"
			GameState.goto("SpaceFlight")
			return
		_build(), 172))

func _line(text: String, col: Color, size: int) -> void:
	var l := UI.label(text, col, size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(176, 0)
	side.add_child(l)

func _temp(ty: String) -> String:
	if ty == "BH":
		return "—"
	return str(SPEC_TEMP.get(ty.substr(0, 1), 5000))

# --- actions ---------------------------------------------------------------------

func _jump(to: String, flown := false) -> void:
	var s = GameState.ship
	var c: Dictionary = chart.jump_cost(_here(), to, s.skill("Navigation"))
	s.fuel_t -= c["fuel"]
	if not flown:
		Sound.play("jump")
	_arrive(to, float(c["days"]), "FTL jump: %.1f ly in %.1f days." % [c["ly"], c["days"]])
	s.xp_for("Navigation", 10.0 + c["ly"])

# --- the flight across the map (owner, 23 Dec: see the ship enter the map and fly to where it is going) ---------
## trip = {from, to, t, s (seconds on screen), ly, days, fuel, hole (a wormhole, or {}), msg}. Nothing is spent until
## it arrives (_jump and _wormhole do that), so leaving the game half way changes nothing. Tests and the autopilot
## call those two directly and never wait for it.
const ENTER_S := 1.3             # coming out of a system: the ship shrinks onto the map
const FLASH_S := 0.7             # the burst at each end
var trip: Dictionary = {}
var enter_t := 0.0
var ship_tex: Texture2D
var ship_at := Vector2.ZERO      # where the ship was drawn last
var ship_head := -PI / 2.0
var trip_labels: Array = []
var burst: Array = []            # {p, t}

func _set_off(to: String) -> void:
	if not trip.is_empty():
		return
	var c: Dictionary = chart.jump_cost(_here(), to, GameState.ship.skill("Navigation"))
	_go_trip({"from": _here(), "to": to, "ly": float(c["ly"]), "days": float(c["days"]), "fuel": float(c["fuel"]), "hole": {}, "s": clampf(2.6 + 0.35 * float(c["ly"]), 3.4, 6.0)})

func _set_off_hole(w: Dictionary) -> void:
	if not trip.is_empty():
		return
	if w.get("toll", false) and float(GameState.story.standing.get("vaurak", 0.0)) < 20.0:
		_wormhole(w)                                       # the Clan stops us at the gate
		return
	_go_trip({"from": _here(), "to": chart.wormhole_other(w, _here()), "ly": 0.0, "days": float(w["days"]), "fuel": float(w["fuel"]), "hole": w, "s": 4.4})

func _go_trip(tr: Dictionary) -> void:
	trip = tr
	trip["t"] = 0.0
	enter_t = 0.0
	Sound.play("jump")
	burst.append({"at": trip["from"], "t": 0.0})
	_build()

## how far along, 0 to 1: it gathers way, cruises and slows down again
func _trip_k() -> float:
	return smoothstep(0.06, 0.94, float(trip["t"]) / float(trip["s"]))

func _trip_panel() -> void:
	var a: Dictionary = chart.star(trip["from"])
	var b: Dictionary = chart.star(trip["to"])
	_line("FTL: %s → %s" % [a.get("name", "?"), b.get("name", "?")] if trip["hole"].is_empty() else "Through the %s" % trip["hole"]["name"], UI.GOLD, 11)
	trip_labels = []
	for k in 4:
		var l := UI.label("", UI.CREAM if k < 2 else UI.PALE, 8)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(176, 0)
		side.add_child(l)
		trip_labels.append(l)
	side.add_child(UI.button("Skip the flight (Space)", _trip_done, 160))
	_trip_text()

func _trip_text() -> void:
	if trip_labels.size() < 4 or not is_instance_valid(trip_labels[0]):
		return
	var k := _trip_k()
	var tier := String(GameState.story.difficulty)
	var out: Array
	var ly := float(trip["ly"])
	var days := float(trip["days"])
	if trip["hole"].is_empty():
		out = ["%.1f ly flown, %.1f ly to go" % [ly * k, ly - ly * k] if tier == "support" else "To go: %.1f − %.1f = %.1f ly" % [ly, ly * k, ly - snappedf(ly * k, 0.1)]]
		if tier == "support":
			out.append("Day %.1f of %.1f" % [days * k, days])
			out.append("Light would need %.1f years. Your FTL drive needs %.1f days." % [ly, days])
		else:
			out.append("Speed: %.1f ly ÷ %.1f days = %.2f ly a day" % [ly, days, ly / maxf(0.01, days)])
			out.append("Light covers 1 ly in 365 days, so that is %.2f × 365 = %d times the speed of light." % [ly / maxf(0.01, days), int(ly / maxf(0.01, days) * 365.25)])
	else:
		out = ["Day %.1f of %.1f" % [days * k, days], "The wormhole joins two far places: you never cross the space between.", ""]
	out.append("Fuel: %.1f t → %.1f t" % [GameState.ship.fuel_t, maxf(0.0, GameState.ship.fuel_t - float(trip["fuel"]) * k)])
	for i in 4:
		trip_labels[i].text = String(out[i]) if i < out.size() else ""

func _trip_step(delta: float) -> void:
	if enter_t < ENTER_S:
		enter_t += delta
	for b in burst:
		b["t"] = float(b["t"]) + delta
	burst = burst.filter(func(b): return float(b["t"]) < FLASH_S)
	if trip.is_empty():
		return
	var was := _trip_k()
	trip["t"] = float(trip["t"]) + delta
	Sound.loop("sp_warp_loop", 0.35 + 0.5 * sin(PI * _trip_k()), 0.8 + 0.6 * sin(PI * _trip_k()), -8.0)
	if not trip["hole"].is_empty() and was < 0.5 and _trip_k() >= 0.5:
		region = chart.star(trip["to"]).get("region", "sol")      # out of the far mouth
		burst = [{"at": trip["to"], "t": 0.0}]
	_trip_text()
	if float(trip["t"]) >= float(trip["s"]):
		_trip_done()

func _trip_done() -> void:
	if trip.is_empty():
		return
	var tr := trip
	trip = {}
	enter_t = ENTER_S
	Sound.play("sp_warp_go", -4.0)
	region = chart.star(tr["to"]).get("region", "sol")
	burst = [{"at": tr["to"], "t": 0.0}]
	if tr["hole"].is_empty():
		_jump(tr["to"], true)
	else:
		_wormhole(tr["hole"])

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_SPACE, KEY_ENTER] and not trip.is_empty():
		get_viewport().set_input_as_handled()
		_trip_done()
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_back()

## the ship on the map: parked by its star, coming in from the system, or on its way
func _draw_ship() -> void:
	if ship_tex == null:
		return
	var here := _here()
	var px := 17.0
	var glow := 0.25
	var p := Vector2.ZERO
	if trip.is_empty():
		if chart.star(here).get("region", "") != region:
			return
		var star := _to_px(chart.pos(here))
		var park := star + Vector2(-11, -9)
		ship_head = lerp_angle(ship_head, -PI / 2.0 + 0.5, 0.08)
		p = park
		if enter_t < ENTER_S:                              # out of the system: big and close, then a speck on the map
			var k := ease(enter_t / ENTER_S, 0.35)
			px = lerpf(150.0, 17.0, k)
			p = (MAP.get_center() + Vector2(0, 40)).lerp(park, k)
			ship_head = (park - MAP.get_center() - Vector2(0, 40)).angle()
			glow = 1.0 - 0.7 * k
	else:
		var k := _trip_k()
		var a := _to_px(chart.pos(trip["from"]))
		var b := _to_px(chart.pos(trip["to"]))
		if trip["hole"].is_empty():
			p = a.lerp(b, k)
			var start := a + Vector2(-11, -9)
			p = start.lerp(p, smoothstep(0.0, 0.18, float(trip["t"]) / float(trip["s"])))
			ship_head = lerp_angle(ship_head, (b - a).angle(), 0.2)
			var d := (b - a).normalized()
			# the road behind, bright near the ship; dust rushing past
			var n := 14
			for i in n:
				var q0: Vector2 = a.lerp(p, float(i) / n)
				draw_line(q0, a.lerp(p, float(i + 1) / n), Color(0.55, 0.8, 1.0, 0.08 + 0.75 * pow(float(i + 1) / n, 2.0)), 2.0, true)
			var rush := sin(PI * k)
			for i in 9:
				var f := fposmod(t * (1.4 + 0.13 * i) + i * 0.37, 1.0)
				var off: Vector2 = d.orthogonal() * (float((i * 37) % 19) - 9.0) * 2.6 + d * (34.0 - 74.0 * f)
				draw_line(p + off, p + off - d * 15.0 * rush, Color(0.8, 0.9, 1.0, 0.5 * rush * sin(PI * f)), 1.0, true)
			px = lerpf(17.0, 34.0, rush)
			glow = 0.4 + 0.6 * rush
		else:                                              # round and down into one mouth, out of the other
			var going_in := k < 0.5
			var m := a if going_in else b
			var h := 1.0 - k * 2.0 if going_in else (k - 0.5) * 2.0
			var ang := t * 5.0
			p = m + Vector2.from_angle(ang) * 34.0 * h
			px = 3.0 + 27.0 * h
			ship_head = ang + PI / 2.0 + (0.6 if going_in else -0.2)
			glow = 0.9
	ship_at = p
	var fwd := Vector2.from_angle(ship_head)
	var g := px * (0.7 + 0.5 * glow)
	draw_texture_rect(glow_tex, Rect2(p - fwd * px * 0.45 - Vector2(g, g) * 0.5, Vector2(g, g)), false, Color(0.45, 0.75, 1.0, glow))
	var ts := ship_tex.get_size() * px / ship_tex.get_height()
	draw_set_transform(p, ship_head + PI / 2.0, Vector2.ONE)
	draw_texture_rect(ship_tex, Rect2(-ts * 0.5, ts), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_bursts() -> void:
	for b in burst:
		var k := float(b["t"]) / FLASH_S
		var g := lerpf(16.0, 46.0, k)
		var bp := _to_px(chart.pos(b["at"]))
		draw_texture_rect(glow_tex, Rect2(bp - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(0.75, 0.9, 1.0, 1.0 - k))
		draw_arc(bp, 6.0 + 30.0 * k, 0, TAU, 40, Color(0.7, 0.9, 1.0, 0.8 * (1.0 - k)), 1.5, true)

func _wormhole(w: Dictionary) -> void:
	var s = GameState.ship
	var st = GameState.story
	if w.get("toll", false) and float(st.standing.get("vaurak", 0.0)) < 20.0:
		GameState.say("Clan warships guard the gate: pay their toll or fight through.")
		GameState.ctx = {"contact": "vaurak_middle", "contact_key": "gate"}
		GameState.goto("Encounter")
		return
	s.fuel_t -= float(w["fuel"])
	var other: String = chart.wormhole_other(w, _here())
	_arrive(other, float(w["days"]), "Through the %s." % w["name"])

## allies ask for their lost relics, and pay when you bring one home (src/sim/AllyQuests.gd)
const AllyQuests = preload("res://src/sim/AllyQuests.gd")
func _ally_quests() -> void:
	var st = GameState.story
	for race in AllyQuests.complete(st, GameState.ship):
		Sound.play("zz_reward")
		GameState.say("The %s thank you for bringing their relic home: %d MU, and their standing rises (+%d)." % [race.capitalize(), int(AllyQuests.REWARD_MU), int(AllyQuests.REWARD_STANDING)])
	for race in Diplomacy.RACES:
		var q: Dictionary = AllyQuests.offer(st, GameState.galaxy, race)
		if not q.is_empty():
			GameState.say(AllyQuests.text(GameState.galaxy, race, q))

## an ally's cartographers send their charts the first time you travel as their ally
func _share_ally_charts() -> void:
	for race in Diplomacy.RACES:
		var got: Array = Diplomacy.share_charts(GameState.story, chart, race)
		if not got.is_empty():
			var names := []
			for id in got:
				names.append(String(chart.star(id)["name"]))
			GameState.say("The %s send their charts as allies: %d frontier gate%s marked (%s)." % [race.capitalize(), got.size(), "" if got.size() == 1 else "s", ", ".join(names)])

func _arrive(to: String, days: float, msg: String) -> void:
	var s = GameState.ship
	var st = GameState.story
	st.pass_days(days)
	s.star = to
	sel = to
	region = chart.star(to).get("region", "sol")
	GameState.say(msg + " Arrived at %s." % chart.star(to)["name"])
	# plan §5: charting a race's frontier (its wormhole mouths) is a goal of its own
	if chart.is_frontier(to) and not st.flag("charted_" + to):
		st.set_flag("charted_" + to)
		s.credits += 600.0
		var owner := String(chart.star(to).get("owner", ""))
		var ch: Array = Diplomacy.charted(st, chart, owner)
		GameState.say("Frontier charted: %s, on the %s border (%d of %d). The Union's cartographers pay 600 MU." % [chart.star(to)["name"], owner.capitalize(), int(ch[0]), int(ch[1])])
	_share_ally_charts()
	_ally_quests()
	if not st.flag("first_jump"):
		st.set_flag("first_jump")
	GameState.save_game(1)
	if _check_clock():
		return
	var who: String = chart.encounter_for(to, rng, st.day)
	if not st.flag("first_jump_done"):
		st.set_flag("first_jump_done")
		who = ""                             # the first jump is always quiet
	if Guide.active():
		who = ""                             # nothing hostile while the guide is on
	if who != "" and not "--starmapdemo" in OS.get_cmdline_user_args():
		# long-range sensors see them across the system: meet them, or steer clear
		pending = {"contact": who, "contact_key": "%s@%d" % [to, int(st.day)]}
		_build()
		return
	if to == "sol":
		s.location = "earth"
		GameState.goto("SpaceFlight")
		return
	# a quiet arrival sometimes brings a find and a decision (never during the guided start)
	if who == "" and not Guide.active() and OS.get_cmdline_user_args().is_empty() and rng.randf() < 0.4:      # never in tests or recordings
		event = EVENTS[rng.randi() % EVENTS.size()]
	_build()

## Arrival events: something found on the way in, and two ways to deal with it.
## Each choice: [button, result text, {fuel, mu, hull, days, xp:[role, amount]}]
var event: Dictionary = {}
const EVENTS := [
	{"title": "DRIFTING FUEL POD", "text": "Radar finds a fuel pod tumbling end over end, about 4 t of fuel inside. Matching its spin to dock will burn fuel of your own.",
		"a": ["Match spin and dock", "It takes 0.6 t to match the spin. You pump 4 t aboard: 3.4 t gained.", {"fuel": 3.4, "xp": ["Navigation", 10.0]}],
		"b": ["Leave it", "You leave it tumbling. Nothing gained, nothing risked.", {}]},
	{"title": "DISTRESS BEACON", "text": "A small freighter has lost its coolant. They ask for a tow to a safe orbit. It will cost you a day and 1 t of fuel.",
		"a": ["Give the tow", "A day's work. The grateful crew transfer 1,200 MU.", {"fuel": -1.0, "days": 1.0, "mu": 1200.0, "xp": ["Engineering", 10.0]}],
		"b": ["Fly on", "You log the beacon for the next ship and fly on. The wave will not wait.", {}]},
	{"title": "MICROMETEOROID STREAM", "text": "Science reports a stream of dust grains crossing your path at 20 km/s. Even a grain of sand hits like a bullet at that speed (kinetic energy = half m v squared).",
		"a": ["Go round (1.5 t fuel)", "You burn 1.5 t to go round. Not a scratch.", {"fuel": -1.5, "xp": ["Navigation", 8.0]}],
		"b": ["Go straight through", "The hull rings like a bell. Pitted plating: hull damage.", {"hull": -8.0}]},
	{"title": "ODD SIGNAL", "text": "A faint radio pulse repeats every 1.337 seconds from the outer system. A pulsar would be that regular. So would a machine.",
		"a": ["Spend a day listening", "It is a pulsar, 400 light years behind this star. The timing data sells for 900 MU.", {"days": 1.0, "mu": 900.0, "xp": ["Science", 15.0]}],
		"b": ["Log it and move on", "Logged for later. Science is disappointed.", {}]},
	{"title": "SOLAR STORM", "text": "The star throws out a burst of charged particles. It will reach you in 20 minutes. Your crew can shelter behind the fuel tanks, or you can outrun it.",
		"a": ["Shelter and wait (half a day)", "The tanks soak up the radiation. Everyone is fine. Half a day lost.", {"days": 0.5, "xp": ["Medicine", 10.0]}],
		"b": ["Outrun it (2 t fuel)", "Full thrust for an hour. You stay ahead of the storm front.", {"fuel": -2.0}]},
	{"title": "WRECKAGE", "text": "An old hull, cold for years, drifts ahead. There may be salvage, but boarding a wreck takes time and the plating is jagged.",
		"a": ["Send a salvage party", "They cut out a working pump and some plate: 1,500 MU of salvage. A scraped hull on the way out.", {"mu": 1500.0, "hull": -3.0, "days": 0.5, "xp": ["Engineering", 12.0]}],
		"b": ["Leave the dead in peace", "You dip your lights and pass by.", {}]},
	{"title": "COMET CLOSE BY", "text": "A comet is boiling off water vapour as it nears the star. Water splits into hydrogen and oxygen: both are fuel. Skimming the tail means flying through grit.",
		"a": ["Skim the tail", "The scoops fill with ice dust. 2.5 t of fuel made, and a sand-blasted hull.", {"fuel": 2.5, "hull": -4.0, "xp": ["Engineering", 10.0]}],
		"b": ["Photograph it and fly on", "Fine pictures of two tails: a dust tail curving back, and a gas tail pointing straight away from the star.", {"xp": ["Science", 6.0]}]},
	{"title": "GRAVITY ASSIST", "text": "Navigation spots a giant planet nearly on your path. Swinging close behind it would steal a little of its orbital speed. The detour takes a day.",
		"a": ["Take the swing-by", "The planet slows by a hair; you gain 3 km/s for nothing. 2 t of fuel saved.", {"fuel": 2.0, "days": 1.0, "xp": ["Navigation", 15.0]}],
		"b": ["Stay on the direct path", "The direct path costs the usual fuel. No time lost.", {}]},
	{"title": "COOLANT LEAK", "text": "A pipe joint has cracked: reactor coolant is boiling off into space. In a vacuum a liquid boils at any temperature, so it goes fast.",
		"a": ["Shut the reactor down and weld (a day)", "A clean weld in the cold and dark. A day lost, nothing else.", {"days": 1.0, "xp": ["Engineering", 15.0]}],
		"b": ["Patch it running", "The patch holds, but the reactor ran hot for an hour. Some scorched plating.", {"hull": -6.0, "xp": ["Engineering", 6.0]}]},
	{"title": "SURVEY BUOY", "text": "An automatic buoy asks every passing ship for a star reading. The Colony Office pays for each one. It needs your big dish for half a day.",
		"a": ["Take the reading", "Brightness, colour, wobble: the data goes home. 700 MU credited.", {"days": 0.5, "mu": 700.0, "xp": ["Science", 10.0]}],
		"b": ["Ignore the buoy", "The buoy blinks at you and waits for the next ship.", {}]},
	{"title": "CREW FEVER", "text": "Two of the crew have a fever. Medical thinks it is the water recycler: bacteria grow fast in warm pipes. Flushing the system means dumping a tonne of water made from fuel.",
		"a": ["Flush the system (1 t fuel)", "Fresh water, clean pipes. The fever is gone in a day.", {"fuel": -1.0, "xp": ["Medicine", 15.0]}],
		"b": ["Boil the water and wait (2 days)", "Boiling kills the bacteria. It takes two days before everyone is on their feet.", {"days": 2.0, "xp": ["Medicine", 8.0]}]},
	{"title": "TRADER ALONGSIDE", "text": "A lone trader matches your speed and offers a swap: 800 MU for 2 t of your fuel. Fuel is worth more out here than at home, because it had to be carried here.",
		"a": ["Sell 2 t of fuel", "Hoses across, fuel over, credits back. 800 MU.", {"fuel": -2.0, "mu": 800.0}],
		"b": ["Keep your fuel", "You wave them off. Fuel is the one thing you cannot buy in empty space.", {}]},
]

func _event_choice() -> void:
	_line(String(event["title"]), UI.GOLD, 11)
	_line(String(event["text"]), UI.CREAM, 8)
	for k in ["a", "b"]:
		var ch: Array = event[k]
		side.add_child(UI.button(String(ch[0]), func(): _event_do(ch), 172))

func _event_do(ch: Array) -> void:
	var s = GameState.ship
	var fx: Dictionary = ch[2]
	s.fuel_t = clampf(s.fuel_t + float(fx.get("fuel", 0.0)), 0.0, s.fuel_cap_t())
	s.credits += float(fx.get("mu", 0.0))
	s.hull = clampf(s.hull + float(fx.get("hull", 0.0)), 5.0, 100.0)      # an event never destroys the ship
	if fx.has("days"):
		GameState.story.pass_days(float(fx["days"]))
	if fx.has("xp"):
		s.xp_for(String(fx["xp"][0]), float(fx["xp"][1]))
	GameState.say(String(ch[1]))
	event = {}
	GameState.notify()
	GameState.save_game(1)
	if _check_clock():
		return
	_build()

func _check_clock() -> bool:
	var st = GameState.story
	if st.days_left() <= 0.0 and not st.flag("long_night"):
		st.set_flag("long_night")
		GameState.ctx = {"ending": "long_night"}
		GameState.goto("Ending")
		return true
	return false

func _scan_star() -> void:
	var st = GameState.story
	var s = GameState.ship
	var here := _here()
	st.pass_days(0.5)
	s.xp_for("Science", 15.0)
	if not chart.flaring(here, st.day):
		GameState.say("Science: a steady %s star. Light curve normal. No flare yet — the wave arrives on day %d." % [chart.star(here)["type"], int(chart.flare_day(here))])
		_build()
		return
	st.flares_scanned.append(here)
	var n: int = st.flares_scanned.size()
	# each new flare is worth more than the last: more points on the curve pin the wave down better
	var grant := 1500.0 * n
	s.credits += grant
	GameState.say("Science: flare recorded (%d so far). Earth's Science Council wires a %s grant." % [n, TelemetryExplain.mu(grant)])
	var regs := {}
	for id in st.flares_scanned:
		regs[chart.star(id)["region"]] = true
	if n >= 3 and st.add_clue("flare_curves"):
		GameState.say("★ New clue: the flares are identical — something is making them.")
	if regs.size() >= 2 and st.add_clue("wave_speed"):
		GameState.say("★ New clue: the speed of the flare wave.")
	if n >= 5 and st.add_clue("wave_origin"):
		GameState.say("★ New clue: the wave starts at the Galactic Core.")
	_build()

func _orbit(id: String) -> void:
	var s = GameState.ship
	s.location = id
	GameState.save_game(1)
	GameState.goto("OrbitalScan")

func _end(kind: String) -> void:
	GameState.ctx = {"ending": kind}
	GameState.goto("Ending")

## plan §5: each race's stance, history, aims and charted frontier, with the working by tier
const Diplomacy = preload("res://src/sim/Diplomacy.gd")
func _races() -> void:
	var st = GameState.story
	var tier := String(st.difficulty)
	var lines: Array = ["Sol's influence %.1f (10 = Sol alone; colonies add 1 per 1,000 settlers). Allies: standing 60+." % Diplomacy.influence(st)]
	for r in Diplomacy.RACES:
		var h: Dictionary = Diplomacy.HISTORY[r]
		var ch: Array = Diplomacy.charted(st, chart, r)
		lines.append("%s — %s.  %s" % [r.capitalize(), Diplomacy.stance(st, r).to_upper(), ("Frontier charted %d of %d wormhole mouths." % [int(ch[0]), int(ch[1])]) if int(ch[1]) > 0 else "No frontier wormholes of their own."])
		lines.append("  " + Diplomacy.explain(st, r, tier))
		lines.append("  Past: " + String(h["past"]))
		lines.append("  Aim: " + String(h["agenda"]))
		if Diplomacy.stance(st, r) == "allied":
			lines.append("  As allies: " + String(h["ally"]))
	TelemetryExplain.show_custom("The races — old Federation, new frontiers", "stances towards Sol", lines)

func _log() -> void:
	var st = GameState.story
	var p: Dictionary = st.path_progress()
	var lines: Array = []
	for c in st.data.get("clues", []):
		lines.append(("★ " + c["title"]) if st.has_clue(c["id"]) else "·  (not found yet)")
	var cu: Dictionary = p["cure"]
	var co: Dictionary = p["coalition"]
	lines.append("")
	lines.append("Cure: flares %d/%d, samples %d/%d, core clues %d/%d, then build the payload at Operations." % [cu["flares"], cu["flares_need"], cu["samples"], cu["samples_need"], cu["clues"], cu["clues_need"]])
	lines.append("Coalition: languages %d/%d, allies %d/%d, core clues %d/%d." % [co["languages"], co["languages_need"], co["allies"], co["allies_need"], co["clues"], co["clues_need"]])
	lines.append("Ark: net worth %s of 250,000 MU." % TelemetryExplain.mu(GameState.ship.credits))
	lines.append("Breakthrough: Pyre resonance %s, core clues %d/3, then defeat the flagship." % ["✓" if st.has_clue("resonance") else "✗", p["breakthrough"]["clues"]])
	TelemetryExplain.show_custom("Captain's Log — day %d" % int(st.day), "%d of 9 clues" % st.clues.size(), lines)

# --- drawing ----------------------------------------------------------------------

var _fit_region := ""
var _fit_o := Vector2.ZERO
var _fit_s := 8.6

func _visited(id: String) -> bool:
	return GameState.ship.survey.has("%s_0" % id)

func _fit() -> void:
	# zoom the chart so the region's stars fill the map
	if _fit_region == region:
		return
	_fit_region = region
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for id in chart.in_region(region):
		var q: Vector2 = chart.pos(id)
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var span := (hi - lo).max(Vector2(4, 4))
	_fit_s = minf(minf((MAP.size.x - 120.0) / span.x, (MAP.size.y - 70.0) / span.y), 16.0)
	_fit_o = MAP.position + Vector2(30, 44) + ((MAP.size - Vector2(120, 70)) - span * _fit_s) * 0.5 - lo * _fit_s

## the chart on screen: view_c (a spot on the unzoomed chart) sits in the middle, view_z times as big
var view_z := 1.0
var view_c := MAP.get_center() + Vector2(0, 12)

## during a flight the chart closes in on the road between the two stars, and draws back at the end
func _view_step() -> void:
	var home := MAP.get_center() + Vector2(0, 12)
	view_z = 1.0
	view_c = home
	if trip.is_empty():
		return
	_fit()
	var f := float(trip["t"]) / float(trip["s"])
	var z := smoothstep(0.0, 0.2, f) * (1.0 - smoothstep(0.88, 1.0, f))
	var a: Vector2 = _fit_o + chart.pos(trip["from"]) * _fit_s
	var b: Vector2 = _fit_o + chart.pos(trip["to"]) * _fit_s
	if not trip["hole"].is_empty():
		var mouth := a if _trip_k() < 0.5 else b
		view_c = home.lerp(mouth, z)
		view_z = lerpf(1.0, 2.2, z)
		return
	view_z = lerpf(1.0, clampf(minf(250.0 / maxf(1.0, absf(b.x - a.x)), 105.0 / maxf(1.0, absf(b.y - a.y))), 1.0, 3.4), z)
	view_c = home.lerp((a + b) * 0.5, z)

func _to_px(p: Vector2) -> Vector2:
	_fit()
	return MAP.get_center() + Vector2(0, 12) + (_fit_o + p * _fit_s - view_c) * view_z

## Back (the button, Esc, or B on a controller): first to your own star's choices, then out of the map.
func _back() -> void:
	if not trip.is_empty():
		return
	var here := _here()
	if sel != here:
		sel = here
		_build()
	elif here == "sol":
		GameState.ship.location = "earth"
		GameState.goto("SpaceFlight")
	else:
		GameState.say("You are between flights here. Pick a star to jump to, or a world to orbit.")

## the stars a controller's stick can step to, as well as the buttons
func pad_points() -> Array:
	var out := []
	if trip.is_empty():
		for id in chart.in_region(region):
			out.append(global_position + _to_px(chart.pos(id)))
	return out

func _gui_input(event: InputEvent) -> void:
	if not trip.is_empty():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var best := ""
		var bd := 14.0
		for id in chart.in_region(region):
			var d: float = _to_px(chart.pos(id)).distance_to(event.position)
			if d < bd:
				bd = d
				best = id
		if best != "":
			sel = best
			_build()

func _process(delta: float) -> void:
	t += delta
	_trip_step(delta)
	_view_step()
	if pod_btn != null and is_instance_valid(pod_btn) and not pod_btn.is_queued_for_deletion():
		if pod_btn.disabled and CargoPod.state(GameState.ship) == "home" and trip.is_empty():
			pod_btn = null
			_build()
		elif pod_btn.disabled:
			pod_btn.text = CargoPod.label(GameState.ship)
	if "--holedemo" in OS.get_cmdline_user_args():          # recorded with --starmapdemo --mapat=<star>: straight through its wormhole
		demo_t += delta
		if demo_t > 3.0 and not has_meta("hole"):
			set_meta("hole", true)
			_set_off_hole(chart.wormhole_at(_here()))
	elif "--starmapdemo" in OS.get_cmdline_user_args() and not "--mapdent" in " ".join(OS.get_cmdline_user_args()):
		_demo(delta)
	queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	var st = GameState.story
	var s = GameState.ship
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.05))
	if backdrop:
		var bs: Vector2 = backdrop.get_size()
		var src_h: float = bs.x * MAP.size.y / MAP.size.x
		draw_texture_rect_region(backdrop, MAP, Rect2(0, (bs.y - src_h) * 0.5, bs.x, src_h), Color(1, 1, 1, 0.9))
	draw_rect(MAP, Color(0.4, 0.6, 0.5, 0.5), false, 1.0)
	var reg: Dictionary = chart.regions[region]
	draw_string(font, MAP.position + Vector2(6, 12), reg["name"].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.GOLD)
	# danger by distance from Sol (plan §4): 1 home waters … 5 the Core
	var dl: int = chart.region_danger(region)
	var dcol: Color = [UI.LOGO, UI.LOGO, UI.GOLD, Color(1.0, 0.6, 0.3), UI.DANGER, UI.DANGER][dl]
	var dtx := "DANGER %d/5 · %s" % [dl, ["", "scouts and traders", "scouts, traders, some frigates", "frigates, a few battleships", "frigates and battleships", "battleships"][dl]]
	draw_string(font, MAP.position + Vector2(6, 12), dtx, HORIZONTAL_ALIGNMENT_RIGHT, MAP.size.x - 12.0, 7, dcol)
	draw_string(font, MAP.position + Vector2(6, 23), reg["about"], HORIZONTAL_ALIGNMENT_LEFT, 420, 7, UI.PALE)
	# grid: 5 ly squares
	for k in range(-20, 80, 5):
		var x := _to_px(Vector2(k, 0)).x
		if x > MAP.position.x and x < MAP.end.x:
			draw_line(Vector2(x, MAP.position.y + 28), Vector2(x, MAP.end.y), Color(0.4, 0.6, 0.5, 0.06))
		var y := _to_px(Vector2(0, k)).y
		if y > MAP.position.y + 28 and y < MAP.end.y:
			draw_line(Vector2(MAP.position.x, y), Vector2(MAP.end.x, y), Color(0.4, 0.6, 0.5, 0.06))
	draw_string(font, MAP.end - Vector2(80, 4), "grid: 5 light years", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	var here := _here()
	var hp := _to_px(chart.pos(here))
	if chart.star(here).get("region", "") == region:
		var rr: float = chart.jump_range(s.skill("Navigation")) * _fit_s * view_z
		# clipped to the chart frame, so it never spills over the galaxy inset (audit P11)
		_sphere(hp, rr, Color(0.25, 0.65, 0.4, 0.08), Color(UI.LOGO, 0.6))
		var fr: float = minf(chart.jump_range(s.skill("Navigation")), s.fuel_t / chart.FUEL_PER_LY) * _fit_s * view_z
		if fr < rr:
			_sphere(hp, fr, Color(0, 0, 0, 0), Color(UI.GOLD, 0.6))
	# wormhole links leaving the region
	for w in chart.wormholes:
		for end in [w["a"], w["b"]]:
			if chart.star(end).get("region", "") == region:
				var p := _to_px(chart.pos(end))
				for k in 3:
					draw_arc(p, 9.0 + k * 3.0 + fmod(t * 6.0, 3.0), t * 2.0 + k, t * 2.0 + k + 4.0, 12, Color(0.6, 0.5, 1.0, 0.6 - k * 0.15), 1.0)
				var other: String = chart.wormhole_other(w, end)
				# above the star, centred, clear of its own name on the right and of neighbours below (audit P11)
				draw_string(font, p + Vector2(-40, -17), "wormhole → " + chart.regions[chart.star(other)["region"]]["name"].split(" ")[0], HORIZONTAL_ALIGNMENT_CENTER, 80, 6, Color(0.75, 0.65, 1.0))
	_draw_colonies(font)
	# stars
	for id in chart.in_region(region):
		var stt: Dictionary = chart.star(id)
		var p := _to_px(chart.pos(id))
		var ty: String = stt["type"]
		var col: Color = SPEC_COL.get(ty.substr(0, 1), Color.WHITE)
		if ty == "BH":
			draw_circle(p, 9.0, Color(0.9, 0.5, 0.2, 0.4))
			draw_circle(p, 6.0, Color.BLACK)
			draw_arc(p, 9.0, 0, TAU, 24, Color(1.0, 0.7, 0.3), 1.5)
		else:
			var flaring: bool = chart.flaring(id, st.day)
			if flaring:
				var pulse := 0.5 + 0.5 * sin(t * 4.0 + p.x)
				draw_circle(p, 8.0 + pulse * 4.0, Color(1.0, 0.3, 0.1, 0.25))
			var sm := 0.6 if stt.get("minor", false) else 1.0
			var hot: bool = ty[0] in ["O", "B", "A", "F"]
			_star(p, col, sm * (1.25 if hot else 1.0), not stt.get("minor", false))
		if not stt.get("minor", false):
			draw_arc(p, 7.5, 0, TAU, 24, Color(CK.colour(stt.get("owner", "terran")), 0.45), 1.0, true)
		var minor: bool = stt.get("minor", false)
		if not minor or id == sel or id == here or _visited(id):
			draw_string(font, p + Vector2(7, -3), stt["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 7 if not minor else 6, (UI.CREAM if not minor else UI.PALE) if id != sel else UI.GOLD)
		if id in st.flares_scanned:
			draw_string(font, p + Vector2(7, 6), "scanned", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.LOGO)
		if id == sel:
			draw_arc(p, 9.0, 0, TAU, 20, UI.GOLD, 1.5)
		if id == lead_to or not lead_way.is_empty() and id == lead_way[0]:      # the order: a gold star over it
			draw_string_outline(font, p + Vector2(-5, -10), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.9))
			draw_string(font, p + Vector2(-5, -10), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(UI.GOLD, 0.75 + 0.25 * sin(t * 4.0)))
	if trip.is_empty() and sel != here and chart.star(sel).get("region", "") == region and chart.star(here).get("region", "") == region:
		var a := _to_px(chart.pos(here))
		var b := _to_px(chart.pos(sel))
		draw_dashed_line(a, b, UI.GOLD, 1.0, 4.0)
		draw_line(a, Vector2(b.x, a.y), Color(UI.GOLD, 0.35), 1.0)
		draw_line(Vector2(b.x, a.y), b, Color(UI.GOLD, 0.35), 1.0)
	_draw_bursts()
	_draw_ship()
	if view_z > 1.0 or enter_t < ENTER_S:                  # whatever ran over the chart's edge
		var ink := Color(0.02, 0.03, 0.05)
		draw_rect(Rect2(0, 0, size.x, MAP.position.y), ink)
		draw_rect(Rect2(0, 0, MAP.position.x, size.y), ink)
		draw_rect(Rect2(MAP.end.x, 0, size.x - MAP.end.x, size.y), ink)
		draw_rect(Rect2(0, MAP.end.y, size.x, size.y - MAP.end.y), ink)
		draw_rect(MAP, Color(0.4, 0.6, 0.5, 0.5), false, 1.0)
	_draw_galaxy(font)

func _draw_galaxy(font: Font) -> void:
	# the whole galaxy, face on: the Core, the regions, and the flare wave as a circle
	var st = GameState.story
	var c := Vector2(70, 296)
	var sc := 46.0 / 34000.0
	draw_rect(Rect2(8, 250, 216, 84), Color(0, 0, 0, 0.75))
	if galaxy_tex:
		draw_texture_rect(galaxy_tex, Rect2(c - Vector2(50, 50), Vector2(100, 100)), false)
	else:
		for k in 5:
			draw_arc(c, (8 + k * 9) * 1.0, k * 1.3, k * 1.3 + 2.6, 20, Color(0.6, 0.6, 0.8, 0.18), 3.0)
	var wr: float = chart.wave_radius(st.day) * sc
	draw_circle(c, wr, Color(1.0, 0.35, 0.1, 0.12))
	draw_arc(c, wr, 0, TAU, 48, Color(1.0, 0.4, 0.1, 0.8), 1.0)
	draw_circle(c, 3.0, Color(1.0, 0.85, 0.5))
	for rid in chart.regions:
		var r: Dictionary = chart.regions[rid]
		var a := deg_to_rad(float(r["angle"]) - 90.0)
		var p := c + Vector2(cos(a), sin(a)) * float(r["core_ly"]) * sc
		draw_circle(p, 3.0 if rid == region else 2.0, UI.GOLD if rid == region else Color(CK.colour(r["owner"]), 0.9))
		draw_string(font, p + Vector2(4, 3), str(chart.region_danger(rid)), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, [UI.LOGO, UI.LOGO, UI.GOLD, Color(1.0, 0.6, 0.3), UI.DANGER, UI.DANGER][chart.region_danger(rid)])
	draw_string(font, Vector2(130, 266), "THE GALAXY", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	draw_string(font, Vector2(130, 278), "Wave: %d ly from Core" % int(chart.wave_radius(st.day)), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1.0, 0.6, 0.4))
	draw_string(font, Vector2(130, 288), "Sol: 26,000 ly", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	draw_string(font, Vector2(130, 298), "Day %d of %d" % [int(st.day), int(st.wave_days())], HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)

func _demo(delta: float) -> void:
	demo_t += delta
	var plan := [[1.5, "alpha_cen"], [3.0, "J"], [10.0, "barnard"], [11.5, "J"], [18.5, "sol"]]
	var step := int(get_meta("ds", 0))
	if step < plan.size() and demo_t > plan[step][0]:
		set_meta("ds", step + 1)
		if plan[step][1] == "J":
			_set_off(sel)
		else:
			sel = plan[step][1]
			_build()
	if demo_t > 19.5:
		get_tree().quit()

func smoke_test() -> void:
	sel = "alpha_cen"
	_build()
	_jump("alpha_cen")
	_scan_star()
	_log()
	queue_redraw()

## Sol's sphere of influence and its colonies (src/sim/Colonies.gd, plan §6)
func _draw_colonies(font: Font) -> void:
	var Col = load("res://src/sim/Colonies.gd")
	var st = GameState.story
	var cols: Array = st.colonies
	var by_star := {}
	for c in cols:
		by_star[String(c["star"])] = by_star.get(String(c["star"]), []) + [c]
	if chart.star("sol").get("region", "") == region:
		var sp := _to_px(chart.pos("sol"))
		var sr: float = Col.sol_radius_ly(cols, st.day) * _fit_s * view_z
		_sphere(sp, sr)
		var lp := sp + Vector2(-40, -sr - 3)
		if MAP.has_point(lp + Vector2(40, -4)):
			draw_string(font, lp, "Sol's sphere of influence", HORIZONTAL_ALIGNMENT_CENTER, 80, 6, Color(0.6, 0.8, 1.0, 0.8))
	for sid in by_star:
		if chart.star(sid).get("region", "") != region:
			continue
		var p := _to_px(chart.pos(sid))
		if sid != "sol":
			var rr := 0.0
			for c in by_star[sid]:
				rr = maxf(rr, Col.influence_ly(c, st.day))
			_sphere(p, rr * _fit_s * view_z)
		# a little dome for each colony
		var n: int = by_star[sid].size()
		for k in n:
			var dp := p + Vector2(-8 - k * 7, 8)
			draw_arc(dp, 3.0, PI, TAU, 8, Color(0.6, 0.85, 1.0), 1.5)
			draw_line(dp + Vector2(-3.5, 0), dp + Vector2(3.5, 0), Color(0.6, 0.85, 1.0), 1.0)
		draw_string(font, p + Vector2(-60, 18), "%d %s" % [n, "colony" if n == 1 else "colonies"], HORIZONTAL_ALIGNMENT_RIGHT, 52, 6, Color(0.6, 0.85, 1.0))

## recordings (-- --tradedemo --colonymap): Sol colonies plus one round Alpha Centauri, 200 days on
func _seed_colony_map() -> void:
	var Col = load("res://src/sim/Colonies.gd")
	var st = GameState.story
	st.day = 200.0
	for d in [["moon", 5.0], ["mars", 40.0]]:
		var b: Dictionary = GameState.galaxy.body(d[0])
		st.colonies.append(Col.found(b, String(Col.suitability(b, true)["kind"]), d[1], "sol"))
	for b in GameState.galaxy.star_bodies("alpha_cen"):
		if Col.suitability(b, true)["ok"]:
			st.colonies.append(Col.found(b, String(Col.suitability(b, true)["kind"]), 60.0, "alpha_cen"))
			break
	GameState.ship.star = "sol"

## a sphere of influence, clipped to the map frame
func _sphere(c: Vector2, r: float, fill: Color = Color(0.35, 0.6, 1.0, 0.07), line: Color = Color(0.45, 0.7, 1.0, 0.45)) -> void:
	if r <= 0.5:
		return
	var ring := PackedVector2Array()
	for i in 64:
		ring.append(c + Vector2(cos(TAU * i / 64.0), sin(TAU * i / 64.0)) * r)
	var frame := PackedVector2Array([MAP.position + Vector2(0, 28), Vector2(MAP.end.x, MAP.position.y + 28), MAP.end, Vector2(MAP.position.x, MAP.end.y)])
	if fill.a > 0.0:
		for poly in Geometry2D.intersect_polygons(ring, frame):
			draw_colored_polygon(poly, fill)
	for i in 64:
		var a := ring[i]
		var b := ring[(i + 1) % 64]
		if MAP.has_point(a) and MAP.has_point(b) and a.y > MAP.position.y + 28 and b.y > MAP.position.y + 28:
			draw_line(a, b, line, 1.0, true)
