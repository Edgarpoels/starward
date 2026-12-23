extends Node
## Builds the optional [?] "How this works" cards from the live numbers on
## screen. Never graded, never a quiz: it only explains what just happened.

const PE = preload("res://src/sim/PhysicsEconomy.gd")
const Data = preload("res://src/sim/Data.gd")

signal card_requested(card: Dictionary)

var gases: Dictionary = {}

func _init() -> void:
	var el: Dictionary = Data.load_json("res://src/data/elements.json")
	gases = el["gases"]

static func sci(x: float) -> String:
	if x == 0.0:
		return "0"
	var e := int(floor(log(absf(x)) / log(10.0)))
	return "%.3f×10^%d" % [x / pow(10.0, e), e]

static func f1(x: float) -> String: return "%.1f" % x
static func f2(x: float) -> String: return "%.2f" % x
static func mu(x: float) -> String:
	var s := str(int(roundf(absf(x))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if x < 0.0 else "") + s + out + " MU"

func show_card(kind: String, n: Dictionary = {}) -> void:
	card_requested.emit(build(kind, n))

func show_custom(title: String, equation: String, lines: Array) -> void:
	card_requested.emit({"title": title, "equation": equation, "lines": lines})

func build(kind: String, n: Dictionary) -> Dictionary:
	match kind:
		"rocketry": return _rocketry(n)
		"gravity": return _gravity(n)
		"descent": return _descent(n)
		"flux": return _flux(n)
		"spectrum": return _spectrum(n)
		"electrolysis": return _electrolysis(n)
		"trade": return _trade(n)
		"interest": return _interest(n)
		"xp": return _xp(n)
		"scanner": return _scanner(n)
		"ascent": return _ascent(n)
		"orbit": return _orbit(n)
		"entry": return _entry(n)
		"heat": return _heat(n)
		"chute": return _chute(n)
		"chance": return _chance(n)
		"radar": return _radar(n)
		"twr": return _twr(n)
		"upgrade": return _upgrade(n)
		"laser": return _laser(n)
		"shields": return _shields(n)
		"missile": return _missile(n)
		"newton": return _newton(n)
		"posture": return _posture(n)
		"orbit_minerals": return _orbit_minerals(n)
		"handling": return _handling(n)
		"bolt": return _bolt(n)
		"power": return _power(n)
		"fire": return _fire(n)
		"boarding": return _boarding(n)
		"orbit_lock": return _orbit_lock(n)
		"language": return _language(n)
		"ftl": return _ftl(n)
		"wave": return _wave(n)
		"quake": return _quake(n)
		"weather": return _weather(n)
		"tidal": return _tidal(n)
		"habitable": return _habitable(n)
		"world_type": return _world_type(n)
	return {"title": kind, "equation": "", "lines": []}

func _rocketry(n: Dictionary) -> Dictionary:
	var m: float = n["mass_t"]
	var fuel: float = n["fuel_t"]
	var f: float = n["thrust_kn"]
	var ve: float = n["ve"]
	var a := f / m
	var dv := PE.delta_v(ve, m, m - fuel) / 1000.0
	var dv_heavy := PE.delta_v(ve, m + 20.0, m + 20.0 - fuel) / 1000.0
	return {"title": "Landing engines: thrust, mass and fuel", "equation": "a = F / m      Δv = ve × ln(m full ÷ m empty)",
		"lines": [
			"Acceleration: %s kN ÷ %s t = %s m/s²" % [f1(f), f1(m), f2(a)],
			"Speed change in the tank: %s km/s × ln(%s ÷ %s) = %s km/s" % [f1(ve / 1000.0), f1(m), f1(m - fuel), f1(dv)],
			"With 20 t more cargo the same fuel gives only %s km/s." % f1(dv_heavy),
			"Heavier ship → less push per tonne → more fuel for every landing. (In space the reactor drives the ship, without fuel.)"]}

func _gravity(n: Dictionary) -> Dictionary:
	var b: Dictionary = n["body"]
	var gms := float(b["g_ms2"])
	return {"title": "Surface gravity of %s" % b["name"], "equation": "g = G × M ÷ r²",
		"lines": [
			"M = %s kg, r = %s km" % [sci(float(b["mass_kg"])), str(int(float(b["radius_m"]) / 1000.0))],
			"g = 6.674×10^-11 × %s ÷ (%s)² = %s m/s²" % [sci(float(b["mass_kg"])), sci(float(b["radius_m"])), f2(gms)],
			"That is %s g (Earth = 1.00 g)." % f2(float(b["g"])),
			"Your 70 kg pilot would weigh like %s kg here." % str(int(70.0 * float(b["g"])))]}

func _descent(n: Dictionary) -> Dictionary:
	var rho: float = n["rho"]
	var v: float = n["v"]
	var m: float = n["mass_kg"]
	var drag := PE.drag_force(rho, v, 1.2, 40.0)
	return {"title": "Landing: gravity, drag and energy", "equation": "Drag = ½ρv²CdA      KE = ½mv²",
		"lines": [
			"Air density ρ = %s kg/m³ (Earth 1.22, Mars 0.020, Moon 0)" % ("%.3f" % rho),
			"At %s m/s, drag = ½ × %s × %s² × 1.2 × 40 m² = %s N" % [f1(absf(v)), "%.3f" % rho, f1(absf(v)), str(int(drag))],
			"Gravity pulls with %s N, so drag does %s." % [str(int(m * float(n["g_ms2"]))), ("almost nothing" if drag < m * float(n["g_ms2"]) * 0.05 else "real work")],
			"Kinetic energy to remove: ½ × %s kg × %s² = %s MJ" % [str(int(m)), f1(absf(v)), f1(PE.kinetic_energy(m, v) / 1.0e6)],
			"Touch down slower than 4 m/s to land safely."]}

func _flux(n: Dictionary) -> Dictionary:
	var d: float = n["au"]
	var flux := PE.stellar_flux(1.0, d)
	var hz := PE.habitable_zone(1.0)
	var inside := d >= hz.x and d <= hz.y
	return {"title": "Sunlight and the habitable zone", "equation": "Flux = L ÷ d²",
		"lines": [
			"Distance from the Sun: %s AU" % f2(d),
			"Sunlight: 1 ÷ %s² = %s × Earth's" % [f2(d), f2(flux)],
			"Habitable zone for our Sun: %s to %s AU" % [f2(hz.x), f2(hz.y)],
			"This world is %s the zone where liquid water can last on the surface." % ("inside" if inside else "outside")]}

func _spectrum(n: Dictionary) -> Dictionary:
	var atm: Dictionary = n["atmosphere"]
	var lines: Array = []
	if atm.is_empty():
		lines.append("No atmosphere, so no glowing gas lines.")
		lines.append("The rock and ice show up as dips in reflected near-infrared light instead.")
	for gid in atm:
		var g: Dictionary = gases[gid]
		var peaks := []
		for p in g["lines_nm"]:
			peaks.append(str(p))
		lines.append("%s %s%%: bright lines at %s nm" % [g["name"], str(atm[gid]), ", ".join(peaks)])
	lines.append("Each element glows only at its own wavelengths, like a barcode.")
	return {"title": "Spectroscopy", "equation": "Each gas → its own set of wavelengths (nm)", "lines": lines}

func _electrolysis(n: Dictionary) -> Dictionary:
	var w: float = n["water_t"]
	var r := PE.electrolysis(w)
	return {"title": "Turning ice into rocket fuel", "equation": "2 H2O → 2 H2 + O2",
		"lines": [
			"Pure water in your ice: %s t (tonnes × purity)" % f2(w),
			"Hydrogen: %s × 4.03 ÷ 36.03 = %s t" % [f2(w), f2(r["h2_t"])],
			"Oxygen: %s × 32.00 ÷ 36.03 = %s t" % [f2(w), f2(r["o2_t"])],
			"Both are burned together as propellant, so no mass is lost: %s t of fuel." % f2(r["h2_t"] + r["o2_t"])]}

func _trade(n: Dictionary) -> Dictionary:
	var t: float = n["tonnes"]
	var p: float = n["purity"]
	var price: float = n["price"]
	var v := PE.assay_value(t, p, price)
	return {"title": "What a cargo lot is worth", "equation": "Value = mass × purity × price",
		"lines": [
			"%s: %s t × %s%% × %s per t = %s" % [n["name"], f1(t), str(int(p * 100.0)), mu(price), mu(v)],
			"Value density: %s per tonne carried" % mu(v / maxf(t, 0.01)),
			"Every tonne also costs fuel to lift and fly, so dense, pure cargo pays best."]}

func _interest(n: Dictionary) -> Dictionary:
	var loan: float = n["loan"]
	return {"title": "Spaceport loan", "equation": "Owed = P × (1 + r)ⁿ",
		"lines": [
			"Rate: 2% added every time you launch",
			"Owed now: %s" % mu(loan),
			"After 5 more trips: %s × 1.02⁵ = %s" % [mu(loan), mu(PE.compound(loan, 0.02, 5))],
			"Interest is charged on interest too, so the debt grows faster each trip."]}

func _xp(n: Dictionary) -> Dictionary:
	var rows := []
	for l in range(1, 6):
		rows.append("Level %d → %d: %s XP" % [l, l + 1, str(int(PE.xp_next(l)))])
	rows.append("XP needed = 100 × level^1.5, so each level takes longer than the last.")
	return {"title": "Crew training", "equation": "XP next = 100 × Lvl^1.5", "lines": rows}

func _scanner(n: Dictionary) -> Dictionary:
	var r: float = n.get("r", 40.0)
	return {"title": "The rover's mineral scanner", "equation": "Signal ∝ 1 ÷ r²",
		"lines": [
			"Class 1 thermal: finds warm or cold spots, but cannot tell what they are.",
			"Class 2 wide-band: also reads each mineral's infrared fingerprint, so it names it.",
			"Class 3 ground radar: radio waves go into the rock and find buried deposits too.",
			"No contact? You can still dig blind (E), like the old prospectors.",
			"Buried deposits hold heat differently from the rock around them.",
			"Twice as far away → a quarter of the signal (1 ÷ 2² = 0.25).",
			"Nearest deposit: %s m away, reading %s%% of what it gives at 20 m." % [str(int(r)), str(int(minf(100.0, 100.0 * PE.signal_strength(400.0, r) / PE.signal_strength(400.0, 20.0))))],
			"Brighter blue = closer or bigger deposit."]}

func _ascent(n: Dictionary) -> Dictionary:
	var gms: float = n["g_ms2"]
	var r: float = n["radius_m"]
	var m: float = n["mass_t"]
	var v := PE.orbital_speed(gms, r)
	var fuel := PE.fuel_for_delta_v(v, 9000.0, m * 1000.0) / 1000.0
	return {"title": "Getting back to orbit", "equation": "v orbit = √(g r)      fuel = m (1 − e^(−Δv ÷ ve))",
		"lines": [
			"Orbit speed: √(%s × %s) = %s m/s" % [f2(gms), str(int(r)), str(int(v))],
			"Ship mass now: %s t, engine exhaust speed 9,000 m/s" % f1(m),
			"Fuel needed: %s × (1 − e^(−%s ÷ 9000)) = %s t" % [f1(m), str(int(v)), f1(fuel)],
			"Leave heavy, low-value rock behind to save fuel."]}

func _orbit(n: Dictionary) -> Dictionary:
	var gms: float = n["g_ms2"]
	var r: float = n["radius_m"]
	var v := PE.orbital_speed(gms, r)
	var period := TAU * r / v / 60.0
	return {"title": "Why the ship stays up in orbit", "equation": "v orbit = √(g r)",
		"lines": [
			"The ship is always falling towards %s, but it moves sideways so fast" % n.get("name", "the world"),
			"that the ground curves away beneath it just as fast as it falls.",
			"Low orbit speed: √(%s × %s) = %s m/s (%s km/h)" % [f2(gms), str(int(r)), str(int(v)), str(int(v * 3.6))],
			"One lap takes about %s minutes." % str(int(period)),
			"To land, the lander must get rid of almost all of that speed."]}

func _entry(n: Dictionary) -> Dictionary:
	var ang: float = n["angle"]
	var v0: float = n["v0"]
	var down := v0 * sin(deg_to_rad(ang))
	return {"title": "The entry angle", "equation": "down speed = v × sin(angle)    across = v × cos(angle)",
		"lines": [
			"The lander leaves the ship at orbital speed: %s m/s." % str(int(v0)),
			"At %s° it starts falling at %s × sin %s° = %s m/s, and keeps %s m/s sideways." % [f1(ang), str(int(v0)), f1(ang), str(int(down)), str(int(v0 * cos(deg_to_rad(ang))))],
			"Shallow angle: a long, gentle path, more time for the air and engine to slow you.",
			"Too shallow and you skip off the top of the air, like a stone on water.",
			"Steep angle: quick, but you hit thick air fast, get hotter, feel more g, and arrive faster.",
			"Real capsules aim for a narrow 'entry corridor' between those two."]}

func _heat(n: Dictionary) -> Dictionary:
	var q: float = n["q"]
	var g: float = n["gload"]
	var lim: float = n["limit"]
	return {"title": "Entry heating and g-load", "equation": "heating ≈ 1.74×10⁻⁴ × √ρ × v³     g-load = deceleration ÷ 9.81",
		"lines": [
			"Air in front of the shield is squeezed and gets very hot. Heating grows with v³:",
			"twice as fast → 8 times the heating. Thicker air (bigger ρ) also heats more.",
			"Peak heating on this path: %s kW per m². Your heat shield is rated to %s." % [str(int(q)), str(int(lim))],
			"Peak g-load: %s g. Crew are fine below about 5 g; above 8 g people get hurt." % f1(g),
			"A steeper angle drives you into thick air while still fast: more heat, more g."]}

func _chute(n: Dictionary) -> Dictionary:
	return {"title": "Parachutes need air", "equation": "Drag = ½ρv²CdA",
		"lines": [
			"A parachute adds a huge area A, so the same air gives much more drag.",
			"It opens below about 500 m/s (twice the speed of sound) or it would tear.",
			"On Mars the air is 60 times thinner than Earth's, so a chute only slows you to",
			"about 60–100 m/s; the engine must do the rest (Perseverance used both).",
			"With no air at all (Moon, Ceres, Europa) a parachute does nothing."]}

func _chance(n: Dictionary) -> Dictionary:
	return {"title": "Chance of a safe entry", "equation": "chance = safe runs ÷ all runs",
		"lines": [
			"The computer flies this plan %s times, each with small changes:" % str(int(n["runs"])),
			"the angle is a little off, the air a little thicker or thinner, the engine a bit weaker.",
			"%s of %s runs arrived safely (slow enough, not too hot, enough fuel)." % [str(int(n["ok"])), str(int(n["runs"]))],
			"Real mission planners do the same thing: it is called a Monte Carlo analysis.",
			"A plan that only works if everything is perfect is a bad plan."]}

func _radar(n: Dictionary) -> Dictionary:
	return {"title": "Landing radar: where is it safe?", "equation": "slope = tan⁻¹(height difference ÷ distance)",
		"lines": [
			"The legs are %s m apart. If one foot is %s m higher than the other," % [str(int(n["foot"])), "21"],
			"the slope is tan⁻¹(21 ÷ %s) = 8°. Green means 8° or less and no big boulders." % str(int(n["foot"])),
			"Up to 12° the legs cope (gold). Steeper than 20° and the lander tips over.",
			"Real landers scan the ground with lasers or cameras in the last minute",
			"and steer to the flattest, smoothest spot."]}

func _twr(n: Dictionary) -> Dictionary:
	var f: float = n["thrust_kn"]
	var m: float = n["mass_t"]
	var g: float = n["g_ms2"]
	var w := m * g
	return {"title": "Engine power against weight", "equation": "weight = m g      spare push = F ÷ m − g",
		"lines": [
			"Weight here: %s t × %s m/s² = %s kN. Engine: %s kN." % [f1(m), f2(g), str(int(w)), str(int(f))],
			"Engine ÷ weight = %s. Below 1 you cannot even hover." % f1(f / w),
			"Spare push for braking: %s ÷ %s − %s = %s m/s²." % [str(int(f)), f1(m), f2(g), f2(f / m - g)],
			"Strong gravity or a heavy lander → less spare push → start braking earlier.",
			"Burning fuel makes the lander lighter, so the push gets stronger as you go."]}

func _upgrade(n: Dictionary) -> Dictionary:
	var m: Dictionary = n["module"]
	var add := float(m.get("dry_t", 0.0))
	var ship := float(n["ship_t"])
	var lines := [String(m["text"]), String(m.get("why", ""))]
	if add > 0.0:
		lines.append("It adds %s t. Your ship goes from %s t to %s t (+%s%%)." % [f1(add), f1(ship), f1(ship + add), str(int(100.0 * add / ship))])
		lines.append("On Mars that is %s kN more weight for the engine to hold up." % f1(add * 3.72))
	lines.append("Old part traded in for half price. Is it worth it for where you plan to go?")
	return {"title": String(m["name"]), "equation": "class %d" % int(m["class"]), "lines": lines}

func _laser(n: Dictionary) -> Dictionary:
	var p: float = n["mw"]
	var r: float = maxf(float(n["r"]), 1.0)
	var frac := minf(1.0, pow(120.0 / r, 2.0))
	return {"title": "Lasers and the inverse-square law", "equation": "energy = power × time × (120 ÷ r)²",
		"lines": [
			"A laser beam spreads out. Past 120 m the spot is bigger than the target ship,",
			"so only part of the power lands: the fraction is (120 ÷ distance)².",
			"Twice as far → ¼ of the energy. Three times as far → ⅑.",
			"Now: %s MW × 0.5 s × (120 ÷ %s)² = %s MJ a pulse." % [str(int(p)), str(int(r)), f1(p * 0.5 * frac)],
			"So close in before firing a laser. Beyond 480 m it does nothing.",
			"Real space is silent: sound needs air. Your ship's computer makes these gun sounds for you."]}

func _shields(n: Dictionary) -> Dictionary:
	var mj: float = n["mj"]
	var mw: float = n["mw"]
	var their: float = n["their_mw"]
	var lines := [
		"Shields store energy and spend it stopping hits. 1 MW = 1 MJ every second.",
		"Yours store %s MJ and recharge %s MW (empty to full in %s s)." % [str(int(mj)), f1(mw), str(int(mj / maxf(mw, 0.01))) if mw > 0.0 else "—"],
		"Armour then stops %s%% of whatever gets through (more armour = more mass)." % str(int(float(n["armour"]) * 100.0)),
	]
	if their > 0.0:
		lines.append("Their laser at close range: %s MW × 0.5 s = %s MJ a pulse, about %s MW on average." % [str(int(their)), f1(their * 0.5), f1(their * 0.5 / 1.3)])
		lines.append("If your recharge beats their average power, their beam never gets through.")
	lines.append("Raising shields before they shoot tells them you expect a fight.")
	return {"title": "Shields: storing energy", "equation": "energy (MJ) = power (MW) × time (s)", "lines": lines}

func _missile(n: Dictionary) -> Dictionary:
	var dv: float = n["dv"]
	return {"title": "Missiles and Δv", "equation": "time of thrust = Δv ÷ a",
		"lines": [
			"A missile carries a little fuel. Its total speed change (Δv) is %s m/s." % str(int(dv)),
			"It pushes at 70 m/s², so it can steer for %s ÷ 70 = %s s." % [str(int(dv)), f1(dv / 70.0)],
			"Then it coasts in a straight line (Newton's first law). A dodging ship can make it miss.",
			"Fire from far away and it uses Δv just crossing the gap; fire at medium range and it has fuel left to steer.",
			"Warhead %s MJ: about 3 times a laser pulse." % str(int(n["mj"]))]}

func _newton(n: Dictionary) -> Dictionary:
	var a: float = n["acc"]
	return {"title": "Flying with no friction", "equation": "a = F ÷ m      v = u + a t",
		"lines": [
			"In space nothing slows you down. Thrust changes your speed, and you keep it.",
			"To stop, you must thrust the other way just as long.",
			"Your thrusters give %s m/s². 10 s of thrust → %s m/s faster." % [f1(a), str(int(a * 10.0))],
			"Heavy armour or a full hold means more mass, so less push: harder to dodge."]}

func _posture(n: Dictionary) -> Dictionary:
	return {"title": "Talk first", "equation": "",
		"lines": [
			"Most ships in Sol are not pirates. Hail them before you do anything else.",
			"Friendly words raise their trust. A firm reply works if your weapons match theirs.",
			"Shields up or weapons armed before they fire look like a threat: trust drops.",
			"Below trust 25 they attack. Above 70 they leave you alone.",
			"You can always run: get more than 560 m away and they give up."]}

func _orbit_minerals(n: Dictionary) -> Dictionary:
	return {"title": "Finding minerals from orbit", "equation": "count rate ∝ how much of the element is in the top metre",
		"lines": [
			"Cosmic rays hit the surface and make the rock give off gamma rays and neutrons.",
			"Each element gives gamma rays of its own energy, so counting them maps what the ground is made of.",
			"Hydrogen slows neutrons down: fewer fast neutrons means water ice (how Lunar Prospector found ice at the Moon's poles in 1998).",
			"Broken, high ground (mountains, crater rims) exposes more fresh rock, so it often reads richer.",
			"This reading here: %s%%. Richer sites hold more deposits for your rover." % str(int(float(n["rich"]) * 100.0)),
			"From orbit you only see the top metre. The rover's scanner has to find the actual ore."]}

func _handling(n: Dictionary) -> Dictionary:
	var m: float = n.get("mass_t", 50.0)
	var a: float = n.get("acc", 4.0)
	var turn: float = n.get("turn", 90.0)
	var lines := [
		"Every ship has three numbers that decide how it flies:",
		"• push (m/s²): engine force ÷ mass. Twice the mass, half the push.",
		"• turn rate (°/s): a long, heavy hull is hard to spin. Turning depends on",
		"  mass AND how far it is spread out (moment of inertia, I ≈ m × L² ÷ 12).",
		"• cruise limit: there is no top speed in space, but a ship's computer will",
		"  not go faster than it can stop or steer in time.",
		"The main engine only pushes along the nose: turn first, then burn.",
		"Side thrusters can nudge you any way, but only at about a quarter of the push.",
		"This ship: %s t, push %s m/s², turns %s°/s." % [f1(m), f1(a), str(int(turn))]]
	if n.has("their_turn"):
		lines.append("Them: turns %s°/s, cruise limit %s m/s. Fixed forward guns must point at you." % [str(int(n["their_turn"])), str(int(n.get("their_top", 0.0)))])
	return {"title": "Speed, push and handling", "equation": "a = F ÷ m      angular acceleration = torque ÷ I", "lines": lines}

func _bolt(n: Dictionary) -> Dictionary:
	var mj: float = n.get("mj", 10.0)
	var v: float = n.get("speed", 150.0)
	var r: float = n.get("r", 200.0)
	return {"title": "Bolts and travel time", "equation": "time = distance ÷ speed",
		"lines": [
			"A laser arrives at once but spreads out (1/r²).",
			"A bolt (plasma, spore or slug) keeps all its energy, but it is slow.",
			"At %s m a %s m/s bolt takes %s s to arrive." % [str(int(r)), str(int(v)), f1(r / maxf(v, 1.0))],
			"In that time you can move sideways and let it miss.",
			"If it hits, it delivers all %s MJ — shields soak it first." % f1(mj)]}

func _power(n: Dictionary) -> Dictionary:
	var bars: int = n.get("bars", 8)
	var mw: float = n.get("mw_per_bar", 5.0)
	return {"title": "Sharing the reactor", "equation": "total power = shields + weapons + engines + oxygen",
		"lines": [
			"Your reactor makes %s MW: %d bars of %s MW. Energy cannot be made from nothing," % [str(int(bars * mw)), bars, str(int(mw))],
			"so every bar you give the shields is a bar the guns do not get.",
			"• Shields: more bars → bigger store and faster recharge.",
			"• Weapons: more bars → they charge faster.",
			"• Engines: more bars → a better chance to dodge (needs someone on the bridge).",
			"• Oxygen: keeps the air topped up. Off, the air slowly runs out.",
			"A damaged room can only take as many bars as it has working parts."]}

func _fire(n: Dictionary) -> Dictionary:
	return {"title": "Fire, oxygen and venting", "equation": "fire needs fuel + heat + oxygen",
		"lines": [
			"Take away any side of the fire triangle and the fire goes out.",
			"Crew can fight a fire, but it hurts them and wrecks the room's machines.",
			"VENT opens the room to space: the air rushes out, so there is no oxygen,",
			"and the fire dies. Anyone in that room has to get out fast!",
			"Close the vent and the oxygen system refills the room (if it has power).",
			"A hull breach is a hole that vents a room by itself until it is fixed."]}

func _boarding(n: Dictionary) -> Dictionary:
	return {"title": "Boarding: dead in space, pods and grapples", "equation": "t = d ÷ v    Δv = a × t",
		"lines": [
			"Knock a ship's hull to zero and it goes DEAD IN SPACE: reactor down, crew dazed,",
			"drifting in a straight line (nothing pushes it, so it keeps its speed: Newton's 1st law).",
			"Board her (B) before her engineer restarts the reactor, or fire again to scuttle her.",
			"Boarding pods take t = d ÷ v to cross: 450 m at 90 m/s is 5 s.",
			"The plan weighs your boarding strength against their resistance (crew fit to fight).",
			"Inside, their morale falls as their crew go down and you hold their rooms.",
			"A captured ship pays double, and you choose a prize.",
			"Boarders make grapple runs at you. To break one, open the gap faster than 12 m/s:",
			"with a push of a = 45 m/s² that takes Δv ÷ a = 12 ÷ 45 ≈ 0.3 s of full thrust.",
			"Missiles are solid objects, so energy shields cannot stop them."]}

func _orbit_lock(n: Dictionary) -> Dictionary:
	var m1: float = n.get("m1", 66.0)
	var m2: float = n.get("m2", 200.0)
	var d: float = n.get("d", 50.0)
	var r1 := d * m2 / (m1 + m2)
	var r2 := d - r1
	var gm := 6.674e-11 * (m1 + m2) * 1000.0
	var lap_h := TAU * sqrt(d * d * d / gm) / 3600.0
	return {"title": "Locked in orbit round each other", "equation": "r₁ = d × m₂ ÷ (m₁ + m₂)",
		"lines": [
			"Two ships circling each other both turn round one point: their centre of mass.",
			"The heavier ship sits closer to it. You: %s t, them: %s t, %s m apart." % [f1(m1), f1(m2), f1(d)],
			"Your circle: %s × %s ÷ %s = %s m.   Theirs: %s m." % [f1(d), f1(m2), f1(m1 + m2), f1(r1), f1(r2)],
			"Their gravity alone is far too weak to hold you: one lap would take %s hours." % f1(lap_h),
			"So both ships fire thrusters to keep the circle and keep each other in gun range.",
			"Neither can flee: to run you must turn your engines away and show them your back."]}

func _language(n: Dictionary) -> Dictionary:
	var k: float = n.get("known", 0.2)
	var race: String = n.get("race", "the aliens")
	var s = GameState.ship
	var lv: int = s.skill("Communications") if s else 1
	var per := 0.022 * (0.6 + 0.2 * lv)
	var talks := 0
	var x := k
	while x < 0.8 and talks < 500:
		x = minf(1.0, x + per * (1.0 - x * 0.5))
		talks += 1
	return {"title": "Learning %s words" % race, "equation": "new words = 2.2% × (0.6 + 0.2 × Comms level) × (1 − known ÷ 2)",
		"lines": [
			"You understand %s%% of their words. Words you don't know come through as their own sounds." % f1(k * 100.0),
			"Each line they say teaches your Comms officer: at level %d that is %s%% of the list, a little less as the list fills up." % [lv, f1(per * 100.0)],
			"About %d more lines to reach 80%%, when you can follow almost everything." % talks,
			"One conversation teaches at most %s%% of the list: you learn a language over many meetings." % f1(9.0 * (0.6 + 0.2 * lv)),
			"Numbers are the same in every language, so number codes are the fastest way in.",
			"An officer of their own race understands them perfectly."]}

func _wave(n: Dictionary) -> Dictionary:
	var ly: float = n.get("ly", 450.0)
	var speed: float = n.get("speed", 0.5)
	var left: float = n.get("days_left", 450.0)
	return {"title": "When does the flare wave reach Sol?", "equation": "time = distance ÷ speed",
		"lines": [
			"The wave front is about %s light years from Sol." % f1(ly),
			"It moves %s light years a day (measured from flares at known distances and dates)." % f1(speed),
			"%s ÷ %s = %s days left." % [f1(ly), f1(speed), f1(left)],
			"A light year is the distance light travels in a year: 9.46 million million km.",
			"So the wave is hundreds of times faster than light — no natural flare could do that."]}

func _ftl(n: Dictionary) -> Dictionary:
	var ly: float = n.get("ly", 6.0)
	var fuel: float = n.get("fuel", 1.8)
	var days: float = n.get("days", 2.0)
	var rng: float = n.get("range", 8.6)
	return {"title": "An FTL jump", "equation": "distance = √(Δx² + Δy²)",
		"lines": [
			"On the chart the jump is the long side of a right-angled triangle: Pythagoras gives %s light years." % f1(ly),
			"The drive burns about 0.3 t of fuel a light year (a better navigator plots leaner jumps): %s t." % f1(fuel),
			"Half a day to charge the drive, then a quarter of a day a light year: %s days." % f1(days),
			"Your drive reaches %s ly in one jump. Farther stars need hops, or a wormhole." % f1(rng),
			"Light itself would take %s years to make this trip." % f1(ly),
			"Every day you spend, the flare wave comes 29 light years closer to Sol."]}

func _quake(n: Dictionary) -> Dictionary:
	var vp: float = n.get("vp", 6.0)
	var vs: float = n.get("vs", 3.5)
	var km: float = n.get("km", 30.0)
	var gap: float = n.get("gap", km / vs - km / vp)
	var mag: float = n.get("mag", 4.0)
	return {"title": "Quakes: finding the epicentre", "equation": "d = Δt × vP × vS ÷ (vP − vS)",
		"lines": [
			"A quake sends out two waves. The P-wave pushes and pulls the rock (fast, %s km/s)." % f1(vp),
			"The S-wave shakes it side to side (slower, %s km/s), so it always arrives second." % f1(vs),
			"The gap between them grows with distance. This one: Δt = %s s." % f1(gap),
			"d = %s × %s × %s ÷ (%s − %s) = %s km." % [f1(gap), f1(vp), f1(vs), f1(vp), f1(vs), str(int(round(gap * vp * vs / (vp - vs))))],
			"Three seismometers in different places pin down the exact spot (triangulation).",
			"Magnitude %s. Each step of 1 on the scale is about 32 times more energy." % f1(mag),
			"So a magnitude 6 quake releases about 1,000 times the energy of a magnitude 4 (32 × 32).",
			"Active worlds (Io, Earth) shake often; dead ones (the Moon, Callisto) almost never.",
			"Shaking loosens rock, so a quake can uncover buried ore."]}

func _weather(n: Dictionary) -> Dictionary:
	var b: Dictionary = n.get("body", {})
	var bar: float = float(b.get("pressure_bar", 0.0))
	var rho: float = float(b.get("rho", 0.0))
	var v: float = PE.surface_wind_ms(bar)
	var lines := [
		"Weather needs an atmosphere. No air, no wind, no rain: the Moon is always calm.",
		"Here: %s bar, air density %s kg/m³, typical gust %s m/s." % [str(bar), f2(rho), f1(v)],
		"Wind force ∝ air density × speed². Thin Mars air gusts fast but pushes weakly.",
		"Thick air (Titan, Venus) moves slowly but shoves hard.",
		"Drops fall at their terminal speed, where drag balances weight.",
		"On Titan (low gravity, thick air) methane raindrops fall about 6 times slower than rain on Earth, and can grow twice as large.",
	]
	match String(b.get("weather", "")):
		"dust": lines.append("Dust storms: on Mars they can cover the whole planet for weeks.")
		"plumes": lines.append("Io's volcano plumes throw sulfur 400 km high; it falls back as yellow frost.")
		"geysers": lines.append("Geysers vent an ocean under the ice: the water boils and freezes at once in the vacuum.")
		"acid": lines.append("Venus's clouds are sulfuric acid, H₂SO₄, made from volcanic SO₂ and water.")
	return {"title": "Weather on %s" % String(b.get("name", "this world")), "equation": "F ∝ ρ v²", "lines": lines}

func _tidal(n: Dictionary) -> Dictionary:
	return {"title": "Tidal heating", "equation": "tide ∝ M ÷ d³",
		"lines": [
			"A big planet's gravity pulls harder on a moon's near side than its far side.",
			"If the moon's orbit is not a perfect circle, that stretch changes every orbit.",
			"Squeezing and relaxing rock heats it, like bending a paper clip back and forth.",
			"Io is squeezed every 42 hours: its surface rises and falls by up to 100 m, and it erupts constantly.",
			"Europa and Enceladus get less heat, just enough to keep oceans liquid under the ice.",
			"Tides fall off with distance cubed: twice as far → 1 ÷ 8 of the stretch."]}

func _habitable(n: Dictionary) -> Dictionary:
	var b: Dictionary = n.get("body", {})
	var checks: Array = n.get("checks", [])
	var lines := ["Could people live here without a sealed dome? Check four things:"]
	for c in checks:
		lines.append(("✓ " if c["ok"] else "✗ ") + String(c["text"]))
	lines.append("Life needs liquid water: between 0 °C and 100 °C at Earth's pressure.")
	lines.append("Too little pressure and water boils away; too much crushes and cooks.")
	return {"title": "Is %s habitable?" % String(b.get("name", "it")), "equation": "0 °C < T < 50 °C, 0.5–3 bar, 0.4–1.6 g, O₂",
		"lines": lines}

func _world_type(n: Dictionary) -> Dictionary:
	var w: Dictionary = n.get("world", {})
	var b: Dictionary = n.get("body", {})
	var g: float = float(b.get("g", 1.0))
	var r_km: float = float(b.get("radius_m", 6.4e6)) / 1000.0
	var rho: float = float(b.get("mass_kg", 6e24)) / (4.0 / 3.0 * PI * pow(float(b.get("radius_m", 6.4e6)), 3))
	return {"title": String(w.get("name", "World type")), "equation": "g = G M ÷ r²,  M = ρ × (4/3) π r³",
		"lines": [
			"Type: %s, %s." % [String(w.get("name", "")), String(w.get("real", ""))],
			"Radius %d km, average density %d kg/m³ (water 1,000, rock 3,000, iron 7,900)." % [int(r_km), int(rho)],
			"Surface gravity %s g. Gravity grows with radius when density stays the same:" % f2(g),
			"g = (4/3) π G ρ r, so twice the size → twice the gravity.",
			"Low density means ice and gas; high density means a big iron core.",
			"Its temperature comes from its star: T = 278 K × L^¼ ÷ √d (d in AU), plus any greenhouse warming."]}
