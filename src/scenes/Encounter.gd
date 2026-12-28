extends Control
## Ship encounter, Starflight-style: a contact closes in, you choose what to do from
## the console (scan, hail, shields, arm, fire, flee). Raising shields or arming
## weapons before the other ship has fired looks hostile, and they react to it.
## Space has no friction: WASD fires thrusters and the ship keeps drifting.
## Hits are energy (MJ). Shields soak energy and recharge (MW = MJ per second);
## armour turns part of what gets through aside. Lasers fade with 1/r².

const ShipParts = preload("res://src/render/ShipParts.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const PE = preload("res://src/sim/PhysicsEconomy.gd")
const Data = preload("res://src/sim/Data.gd")

const PX_PER_M := 0.45
const LASER_FULL_M := 120.0     # inside this the whole beam lands on the target
const LASER_MAX_M := 480.0
const PULSE_S := 0.5
const LASER_CD := 1.0
const FLEE_M := 2900.0          # a peaceful meeting ends when you fly this far off (ships start about 2300 m apart)
const MISSILE_ACC := 70.0       # m/s² steering push
const PACE := 1.0
const GRAPPLE_M := 70.0         # close enough to grapple and board
const GRAPPLE_V := 20.0         # ... and moving together slower than this
# Boarding, the Black Flag / X4 way: wear a ship down until it is DEAD IN SPACE (or nearly),
# then launch boarding pods; your boarding strength is weighed against their resistance.
# Ships that like to board try to grapple you: a warning, then you can burn away.
const DEAD_S := 45.0            # their engineer restarts the reactor after this long
const READY_HULL := 0.35        # below this share of hull, with shields down, they can be boarded
const POD_RANGE := 800.0        # boarding pods reach this far
const POD_SPEED := 90.0         # m/s: pods take t = d ÷ v to cross
const GRAB_M := 200.0           # boarders start a grapple run inside this
const ESCAPE_V := 12.0          # opening speed (m/s) that breaks a grapple run
var dead := false               # their ship: reactor scrammed, drifting
var died_once := false          # a ship only goes dead once; the next time it breaks up
var pods: Array = []            # boarding pods in flight: {t, total}
var plan_box: Control           # the boarding plan panel
var grab_t := -1.0              # enemy grapple countdown in seconds (−1 = none)
var grab_cd := 0.0
var ready_was := false
var reward_box: Control
# Star Control-style arena (docs/star-control-research.md): it wraps round at the edges,
# a world sits in the middle pulling you in, rocks drift through, the camera zooms to fit.
const ARENA := 4800.0           # metres across; fly off one edge, come back on the other
var has_planet := true          # deep-space fights have no world: no gravity, nothing to hide behind
const PLANET_R := 120.0         # metres
const PLANET_G := 20.0          # m/s² at the surface of a world with Earth's gravity; falls off as 1/r²
var planet_g := PLANET_G         # this fight's world: PLANET_G times its real surface gravity in g (owner, 28 Dec: follow the world)
var planet_name := ""
const SHIELD_REST_S := 5.0       # their shields wait this long after a hit before they recharge
var their_hit_t := -100.0
const GRIP := 0.0                # 1/s: how fast a burn turns a sideways slide into forward speed
const CRASH_CAP := 0.1          # a ship-to-ship crash costs each hull at most this share of its full strength
const TOP_SPEED := 190.0        # m/s; only a slingshot round the planet beats it
const ENEMY_TURN_K := 1.2      # enemy turn rate scaled so they feel as nimble as the player (halved with ours, 28 Dec)
const TURN_UP_S := 0.14         # s: a turn takes this long to reach its full rate, and stops at once
const CRUISE_K := 0.3            # a fighting enemy never drops below this share of its top speed
const PILOT_CRUISE_K := 0.18     # the test pilot jinks sideways if it drops below this share
const ENEMY_K := 2.2            # enemy push and top speed scaled to the same feel
const AIM_CONE := 0.5          # radians either side of the nose the laser can reach
const WARP_S := 3.0             # hold G this long to warp out
const CLASSIC := true              # the fight screen after Star Control on the Mega Drive (owner, 28 Dec): no rings round the ships and
                                  # no bars under them; a small card for each ship (theirs left, ours right) and the radar bottom right
const PLAIN_SPACE := false        # black space with a few stars in place of the star picture (the owner kept the picture)
const CARD := Vector2(82, 94)
const VIEW := Rect2(0, 0, 640, 307)     # down to the slim command bar (UI.BAR; owner, 22 Dec); the battle has the whole width (owner, 20 Dec); a slim overlay on top
const HUD_H := 25.0                     # the overlay band along the top edge
const CloseCombat = preload("res://src/scenes/CloseCombat.gd")
const FoeFit = preload("res://src/sim/FoeFit.gd")
const Gear = preload("res://src/sim/Gear.gd")
const TalkPanel = preload("res://src/scenes/TalkPanel.gd")

## What each race says when hailed: speaker, three talk lines, leave, angry.
## Power sharing: the reactor makes a fixed number of megawatts; R chooses where they go.
## [engines push and top speed, shield recharge, laser recharge time]
const POWER := {
	"balanced": {"name": "BALANCED", "eng": 1.0, "shd": 1.0, "cd": 1.0, "text": "Power shared evenly."},
	"engines": {"name": "ENGINES", "eng": 1.35, "shd": 0.5, "cd": 1.3, "text": "Engines +35%. Shields recharge at half rate, laser recharges 30% slower."},
	"shields": {"name": "SHIELDS", "eng": 0.75, "shd": 2.0, "cd": 1.3, "text": "Shields recharge twice as fast. Engines -25%, laser recharges 30% slower."},
	"weapons": {"name": "WEAPONS", "eng": 0.75, "shd": 0.5, "cd": 0.65, "text": "Laser recharges 35% sooner. Engines -25%, shields recharge at half rate."},
}
const POWER_ORDER := ["balanced", "engines", "shields", "weapons"]
var power := "balanced"

func _cycle_power() -> void:
	if outcome != "":
		return
	power = POWER_ORDER[(POWER_ORDER.find(power) + 1) % POWER_ORDER.size()]
	_say("Reactor power to %s. %s" % [POWER[power]["name"], POWER[power]["text"]])
	Sound.play("click")
	_keys()

## what each race's special trick is, told on the scan so the player can plan for it
const TRICKS := {
	"point_defence": "point defence. Small guns shoot down about half your missiles. Use the laser.",
	"swarm": "a stinger swarm. Three slow bolts at once: turn across them, do not fly straight in.",
	"regrow": "a living hull that regrows. Keep hitting it; damage you stop doing heals back.",
	"afterburner": "afterburners. Three times the push for 2 seconds (a = F ÷ m), then a long cool-down.",
	"blink": "a blink drive. It jumps aside when hit hard. Short, quick shots work best.",
	"decoy": "decoys. About half your missiles chase a false target. Use the laser.",
	"flare": "a plasma flare inside 120 m. Stay further out than that.",
	"pods": "boarding pods. Slow homing pods (90 m/s): burn them with the laser or outrun them.",
	"embers": "ember drones. Fast homing drones that burn on contact: shoot them as they come.",
	"cinder": "a suicide ram. It glows, locks its line, then dashes and bursts. Sidestep the dash.",
}
const TRICK_CARDS := {
	"point_defence": ["Small fast guns track anything coming in and shoot it down.", "A missile flies for several seconds, so there is time to hit it. About half get through.", "A laser arrives at the speed of light: nothing can shoot it down. Use the laser."],
	"swarm": ["Three bolts leave in a fan, each on a slightly different path.", "Flying straight at them means one path will cross yours.", "Turn across the fan: relative speed sideways is what makes a slow bolt miss."],
	"regrow": ["The hull is living tissue and heals a little every second.", "Damage per second must beat healing per second, or you make no progress.", "Send reactor power to WEAPONS (R) and stay close, where the whole beam lands."],
	"afterburner": ["Extra fuel is thrown into the exhaust: three times the force for 2 seconds.", "a = F ÷ m, so three times the force is three times the acceleration.", "The engine then needs 10 seconds to cool. That is your moment."],
	"blink": ["When hit hard it jumps about 120 m sideways, without crossing the space between.", "It can only do this every 8 seconds.", "Hit, wait for the jump, turn, and hit again before it can jump twice."],
	"decoy": ["A decoy is a small heater and mirror that looks like a ship to a missile's sensor.", "About half your missiles will chase the decoy.", "Your own eyes are not fooled: aim the laser yourself."],
	"ram": ["A ram prow and a boarding clamp. It stops, its prow glows for 2.5 s, then it dashes in a straight line and cannot turn.",
		"Time to impact t = distance ÷ closing speed. To be missed you must be sideways by half the two ships' widths: s = ½ a t², so a = 2s ÷ t².",
		"Move sideways during the glow, or put 25 MJ into it to knock the charge out. When it misses it overshoots: hit its flank and stern."],
	"pods": ["Its bay doors open for 2 s (the tell), then two pods leave along the locked line.", "A pod flies at 90 m/s and turns only 40°/s: you are faster (a = F ÷ m), and it can't turn as tightly as you.", "Burn each pod with the laser before it reaches you. A pod that clamps on starts a boarding."],
	"embers": ["The hatches glow for 1.5 s, then three ember drones fly at 160 m/s and turn 120°/s.", "They arrive in t = distance ÷ speed: at 400 m that is 2.5 s.", "Each burns 6 MJ on contact. Your laser burns any drone within 14 m of the beam."],
	"cinder": ["It spools for 2.5 s with its core glowing, then dashes in a straight line and cannot turn.", "Time to impact t = d ÷ v. To be missed, move sideways half the two ships' widths: s = ½at², so t = √(2s ÷ a).", "If it misses, it overshoots and is open for 5 s: hit its flank. If it hits, it bursts and is gone."],
	"flare": ["Inside 120 m it vents a shell of hot plasma in every direction.", "The energy spreads over a sphere, so it weakens quickly with distance (inverse square).", "Fight from beyond 120 m. A focusing mirror lets your laser hit hard from out there."],
}
## How each race fights (owner, 19 Dec: "model the AI on their race and ethos; they fly to their
## strength and avoid their weakness; think WWII dogfight"). The same table tells the player how to beat them.
const DOCTRINE := {
	"sol": {"style": "boom", "name": "pirate dash",
		"strong": "fast hit-and-run passes", "weak": "thin shields and a light hull",
		"beat": "Don't chase. Turn to meet each pass nose-on, fire as they cross, and keep shields up."},
	"terran": {"style": "kite", "name": "Union line",
		"strong": "long-range lasers; point defence shoots missiles down", "weak": "heavy: slow to turn and slow to speed up",
		"beat": "Close in fast and get inside their turn: circle tight behind them under 200 m. Use the laser, not missiles."},
	"krellid": {"style": "turret", "name": "hive wall",
		"strong": "stinger swarms in a fan ahead, a tough hull", "weak": "slow to turn: the fan only covers the front",
		"beat": "Swing round to their tail and stay 200-300 m behind. Never fly straight into the fan."},
	"sylvari": {"style": "fade", "name": "fade and regrow",
		"strong": "a living hull that regrows; they keep their distance", "weak": "slow spore pods (90 m/s); they flee to heal",
		"beat": "Sidestep each pod. When they turn to flee and heal, chase: the tail is open and the beam beats the regrowth."},
	"vaurak": {"style": "joust", "name": "clan joust",
		"strong": "afterburner charges (×3 push) and a heavy mass driver", "weak": "a narrow 30° gun arc; after a burn the engine cools for 10 s",
		"beat": "Sidestep the charge, then turn onto their tail while the engine cools."},
	"aethel": {"style": "duel", "name": "measured duel",
		"strong": "precise lasers, strong shields, blink jumps", "weak": "a blink only every 8 s",
		"beat": "Hit, let them blink, turn and hit again before the next jump. Keep your shields up."},
	"oort": {"style": "shy", "name": "keep away",
		"strong": "decoys fool missiles", "weak": "weak lasers and slow ships",
		"beat": "Use the laser, close in and stay on them."},
	"pyre": {"style": "swarm", "name": "swarm rush",
		"strong": "fast and agile; a plasma flare inside 120 m", "weak": "short guns (200-280 m)",
		"beat": "Keep 300-450 m away: your laser reaches 480 m and theirs does not. Back off as they rush in."},
}

const RACE_LINES := {
	"sol": ["Cutter", "This is our patch. What are you hauling?", "Hand over some cargo and we'll let you pass.", "We're watching you, miner.", "...Fine. Not worth the trouble. Safe flying.", "Wrong answer."],
	"terran": ["Union patrol", "Union patrol here. Transmit your licence.", "Your licence checks out... mostly.", "Keep your weapons cold in Union space.", "Carry on, captain. Fly safe.", "You are under arrest. Power down!"],
	"krellid": ["Hive", "Six sides. Six sides. Why is your ship round?", "The Hive counts your crew. Interesting crew.", "Your hull is soft. The Hive would improve it.", "The Hive is satisfied. Go.", "The Hive will take your ship apart. Neatly."],
	"sylvari": ["Chorus", "We sing to the sunlight. Do you hear it?", "Your engines are loud. Our seedlings are sleeping.", "Take nothing living from the worlds you visit.", "Grow well, small metal ship.", "Then we will prune you."],
	"vaurak": ["Clan captain", "This gate belongs to the Clan. Toll is due.", "Toll, or cargo. The Clan is not patient.", "Last chance, soft-skin.", "Ha! You have a spine. Pass.", "Then we take it from your wreck!"],
	"aethel": ["Collective", "We have computed your ship. It is... adequate.", "Your shields leak 14 per cent. We could fix that.", "Your arrival was predicted. Your choices were not.", "Calculation complete. You are not a threat.", "Threat level revised. Removing threat."],
	"oort": ["Nomad", "Warm greetings from the cold dark, traveller!", "We have ice and stories. Do you have news?", "The comets are drifting early this year.", "May your orbit be long.", "You leave us no choice. Lanterns out!"],
	"pyre": ["Swarm", "", "", "", "", ""],
}

var c: Dictionary               # the contact we met
var t := 0.0
var me := {"p": Vector2(-1100, 520), "v": Vector2(14, 0), "head": 0.0, "shield": 0.0, "up": false, "armed": false, "cd": 0.0}
var them := {"p": Vector2(1100, 140), "v": Vector2(-10, 4), "head": PI, "hull": 0.0, "shield": 0.0, "up": false, "cd": 1.5, "missiles": 0, "mcd": 4.0}
var trust := 50.0
var hostile := false            # they are attacking
var fired_first := ""           # "" / "me" / "them"
var scanned := false
var hails := 0
var outcome := ""               # "", "won", "lost", "fled", "left", "parted"
var missiles: Array = []        # {p, v, dv, from_me, mj}
var beams: Array = []           # {a, b, life, mine}
var booms: Array = []           # {p, life, size}
var log_lines: Array = []
var thrusting := false
var backdrop: Texture2D
var ship_tex: Texture2D
var them_tex: Texture2D
var them_h := 26.0              # how big they are drawn (bigger mass → bigger ship)
var bolts: Array = []           # slow energy shots: {p, v, mj, mine, life}
var stun_t := 0.0               # Pyre flagship stunned by the counter-pulse (seconds left)
var close_t := 0.0              # how long both ships have been close and matched
var cc: Control                 # close-combat cutaway, when grappled
var spec_cd := 0.0              # special-ability cooldown
var burn_t := 0.0               # afterburner time left
var glow_tex: Texture2D
var keys_box: HBoxContainer
var helps_box: Control
var rng := RandomNumberGenerator.new()
var paused := false
var hail_box: HBoxContainer
var info: Label
var demo_step := 0
var pulse_offered := false      # the last battle: the comms have opened by themselves once
var talk: Control               # the comms panel, while talking
var autopilot := false          # the autoplay bot is flying (testing)
var auto_t := 0.0
var silent := false             # a ship that will not answer: it closes in, then attacks
var hail_in := -1.0             # seconds until their hail comes in
var warned := false
var zoom := 0.15                 # screen pixels per metre, eased to fit both ships
var planet_tex: Texture2D
var planet_sp: Sprite2D
var back: Control
var back_off := Vector2.ZERO
var rocks: Array = []           # {p, v, r, spin, a, pts}
var warp_t := 0.0
var bump_cd := 0.0
var thrust_k := 0.0             # 0..1 how hard the engines push the ship along
# twin engines either side of the tail (TwinEngine.gd): each flares by its own throttle, and an
# uneven push turns the ship. eng_me / eng_them: {w (rad/s), L, R (0..1), alpha, push}
const TwinEngine = preload("res://src/sim/TwinEngine.gd")
var eng_me: Dictionary = TwinEngine.new_state()
var eng_them: Dictionary = TwinEngine.new_state()
var retro_on := false
var pods_me := Vector2(0.42, 0.42)        # right-hand main engine pod, fractions of the sprite from its centre
var pods_them := Vector2(0.25, 0.45)
var side_me := Vector2(0.44, 0.0)         # right-hand side thruster (the round pod at mid-height)
var side_them := Vector2(0.3, 0.0)

func _ready() -> void:
	add_to_group("pad_scene")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	D20.forget()
	backdrop = load("res://assets/map/backdrop.jpg")
	ship_tex = load(GameState.ship.sprite_path())
	var pods_tab: Dictionary = Data.load_json("res://src/data/engine_pods.json")   # tools/combat/engine_pods.py
	var pm: Dictionary = pods_tab.get(GameState.ship.sprite_path(), {"main": [0.42, 0.42], "side": [0.44, 0.0]})
	pods_me = Vector2(float(pm["main"][0]), float(pm["main"][1]))
	side_me = Vector2(float(pm["side"][0]), float(pm["side"][1]))
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 0.85, 0.5, 1)); gr.set_color(1, Color(1, 0.4, 0.1, 0))
	gt.gradient = gr
	glow_tex = gt
	var id: String = GameState.ctx.get("contact", "raiders")
	for d in Data.load_json("res://src/data/contacts.json"):
		if d["id"] == id:
			c = d
	# enemies fit upgrades as the game goes on (FoeFit): not in Battle Practice (fixed fair fights)
	# and not for the Pyre flagship (its fight is tuned by hand)
	var foe_lv := 0 if (GameState.ctx.get("practice", false) or GameState.ctx.get("ending", "") != "") else FoeFit.level(GameState.story)
	if GameState.ctx.get("ending", "") == "breakthrough":
		foe_lv = flagship_level(GameState.ship)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--foelevel="):
			foe_lv = int(a.substr(11))
	c = FoeFit.fit(c, foe_lv)
	foe_level = foe_lv
	them_tex = load(StarChartS.contact_sprite(c))
	var pods_tab2: Dictionary = Data.load_json("res://src/data/engine_pods.json")
	var pt: Dictionary = pods_tab2.get(StarChartS.contact_sprite(c), {"main": [0.25, 0.45], "side": [0.3, 0.0]})
	pods_them = Vector2(float(pt["main"][0]), float(pt["main"][1]))
	side_them = Vector2(float(pt["side"][0]), float(pt["side"][1]))
	spm = SpecialMovesS.new()
	spm.setup(self)
	_openfx_setup()
	them_h = clampf(8.0 * pow(float(c["mass_t"]), 0.3), 18.0, 70.0)
	them["hull"] = float(c["hull_mj"])
	them["shield"] = float(c["shield_mj"])
	them["missiles"] = int(c["missiles"])
	if GameState.ctx.get("ending", "") == "breakthrough":     # the Pyre flagship: heavier shields
		them["shield"] = float(c["shield_mj"]) * 1.5
		c = c.duplicate(true)
		c["name"] = "Pyre-Swarm flagship"
	trust = float(c["trust"])
	# stances (plan §5): history, your deeds and Sol's colonies decide how they greet you
	var race_s := String(c.get("race", ""))
	if race_s in Diplomacy.RACES and not GameState.ctx.get("practice", false):
		var stn: String = Diplomacy.stance(GameState.story, race_s)
		trust = clampf(trust + Diplomacy.trust_shift(stn), 0.0, 100.0)
		if stn != "neutral":
			_say.call_deferred("Comms: the %s are %s towards Sol. %s" % [race_s.capitalize(), stn,
				"They greet an ally." if stn == "allied" else ("Expect a cold welcome." if stn == "defensive" else "Expect trouble.")])
	hostile = false
	silent = not bool(c["talks"])
	_ally_setup(id)
	if GameState.ctx.get("practice", false):
		_practice_start.call_deferred()
	var s = GameState.ship
	me["shield"] = s.shield_mj()
	info = UI.label("", UI.CREAM, 7)
	info.position = SHEET.position + Vector2(10, 16)
	info.visible = false                  # the full sheet is a pop-over: Tab or [i]
	info.add_theme_constant_override("line_spacing", -3)
	add_child(info)
	sheet_btn = Button.new()
	sheet_btn.text = "i"
	sheet_btn.tooltip_text = "Contact and weapons sheet (Tab)"
	sheet_btn.add_theme_font_size_override("font_size", 8)
	sheet_btn.custom_minimum_size = Vector2(14, 12)
	sheet_btn.size = Vector2(14, 12)
	sheet_btn.position = Vector2(VIEW.end.x - 17, 13)
	sheet_btn.focus_mode = Control.FOCUS_NONE
	sheet_btn.pressed.connect(_toggle_sheet)
	add_child(sheet_btn)
	if "--sheet" in OS.get_cmdline_user_args():
		_toggle_sheet.call_deferred()             # (screenshots: open the sheet at the start)
	_say("Sensors: contact at %d m, closing at %d m/s." % [int(_rel(me["p"], them["p"]).length()), int((them["v"] - me["v"]).length())])
	if silent:
		_say("No transponder. It does not answer our hail.")
	else:
		hail_in = 1.6
	_chase_setup()
	var loc: String = String(GameState.ship.location)
	var pp := "res://assets/map/%s.png" % loc
	var world_id := loc
	if not ResourceLoader.exists(pp):
		# away from a charted world: half of these meetings are in open space, half near some nameless rock
		var pick := ["mars", "moon", "ceres", "europa", "mercury"]
		var hsh: int = abs(hash(String(GameState.ship.star) + loc + String(GameState.ctx.get("contact_key", ""))))
		world_id = pick[hsh % pick.size()]
		pp = "res://assets/map/%s.png" % world_id
		has_planet = (hsh / 7) % 2 == 0
	if GameState.ctx.has("planet"):
		has_planet = bool(GameState.ctx["planet"])
	if has_planet:
		# the world pulls as hard as it really does: the Moon a sixth of Earth, a gas giant two and a half times
		var wb: Dictionary = GameState.galaxy.body(world_id) if GameState.galaxy.has_method("body") else {}
		planet_g = clampf(PLANET_G * float(wb.get("g", 1.0)), 1.0, 50.0)
		planet_name = String(wb.get("name", world_id.capitalize()))
	if has_planet and ResourceLoader.exists(pp):
		planet_tex = load(pp)
		back = PlanetShade.make_back(self, _draw_back)
		planet_sp = PlanetShade.sprite(self, planet_tex, pp.get_file().get_basename(), Vector2(-0.8, -0.55), GameState.galaxy.body(loc) if GameState.galaxy.has_method("body") and loc != "" else {})
	rng.seed = hash(GameState.ctx.get("contact_key", "x"))
	for i in (8 if has_planet else 14):
		var rp := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * ARENA * 0.5
		if rp.length() < PLANET_R * 2.0:
			rp += Vector2(PLANET_R * 3.0, 0)
		var rr := rng.randf_range(10.0, 26.0)
		var pts := PackedVector2Array()
		for k in 9:
			pts.append(Vector2.from_angle(k * TAU / 9.0) * rr * rng.randf_range(0.7, 1.15))
		rocks.append({"p": rp, "v": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(8.0, 30.0), "r": rr, "spin": rng.randf_range(-1.0, 1.0), "a": 0.0, "pts": pts})
	rng.randomize()
	_keys()

func _open_talk() -> void:
	if talk or outcome != "":
		return
	talk = TalkPanel.new()
	talk.setup(self, String(c.get("race", "sol")))
	add_child(talk)
	_keys()

func _parted() -> void:
	outcome = "parted"
	_say("They go on their way.")
	_peace_standing()

## a meeting that ends in peace builds a little trust with their race (plan §5)
func _peace_standing() -> void:
	var race := String(c.get("race", ""))
	if race in Diplomacy.RACES and race != "pyre" and not GameState.ctx.get("practice", false) and not get_meta("peace_given", false):
		set_meta("peace_given", true)
		GameState.story.stand(race, 3.0)

## give a race its own relic back (plan §5): +30 standing, once per artefact
func gift_relic() -> String:
	var race := String(c.get("race", ""))
	var a: String = Diplomacy.give_gift(GameState.story, race)
	if a != "":
		trust = minf(100.0, trust + 40.0)
		_say("You return the %s to the %s. Standing +30: old Federation manners remembered." % [a.replace("_", " "), race.capitalize()])
	return a
	_keys()

## The flagship's fit: stock against class 1 and 2, then better the better armed you come, so the last battle is never a
## walkover (measured 28 Dec: with class 3 guns and shields the stock flagship could not scratch you).
static func flagship_level(s) -> int:
	return clampi((mini(s.fitted_class("laser"), s.fitted_class("deflector")) - 1) * 2, 0, 5)

## how long the counter-pulse holds the flagship: long enough to hurt her badly or board her, not to finish her at leisure
const PULSE_STUN_S := {"support": 55.0, "core": 45.0, "stretch": 38.0}
func pyre_stunned() -> void:
	if GameState.ctx.get("ending", "") == "breakthrough":
		# the flagship cannot run: its shields fall and its guns jam for a while
		them["shield"] = 0.0
		them["up"] = false
		stun_t = float(PULSE_STUN_S.get(String(GameState.story.difficulty), 35.0))
		dead = true                      # dead in space: board her (Black Flag / X4 style)
		c["crew"] = 4                    # the pulse knocks out most of her crew
		them["cd"] = stun_t
		them["mcd"] = stun_t
		hostile = true
		_say("The flagship's shields collapse; its engines and guns stall for %d s, and most of her crew lie stunned! She is DEAD IN SPACE: close to %d m and board her (B), or fire all you have." % [int(stun_t), int(POD_RANGE)])
		_keys()
		return
	outcome = "left"
	hostile = false
	them["up"] = false
	_say("The Swarm ship drifts away, stunned by your counter-pulse.")
	_keys()

# --- console ---------------------------------------------------------------

func _key(text: String, lit: bool, cb: Callable, w: float, enabled: bool = true) -> Button:
	var k := UI.button(text, cb, w)
	if lit:
		k.add_theme_stylebox_override("normal", UI.key(true))
		k.add_theme_color_override("font_color", UI.INK)
	k.disabled = not enabled
	return k

## a key on the slim command bar
func _bar_key(text: String, lit: bool, cb: Callable, w: float, enabled: bool = true, reach: float = 0.0) -> Button:
	var k := UI.slim(text, cb, w, lit, reach)
	k.disabled = not enabled
	return k

func _keys() -> void:
	if keys_box:
		keys_box.queue_free()
	if hail_box:
		hail_box.queue_free()
		hail_box = null
	var s = GameState.ship
	var done := outcome != ""
	if TouchPad.active:
		_touch_keys(done)
	else:
		keys_box = UI.row([
		_bar_key("DICE", false, _dice_card, 50) if done and D20.rolled() else _bar_key("SCAN", scanned, _scan, 50, not done),
		_bar_key("BOARD (B)", true, _board_plan, 62, true) if (not done and board_ready()) else _bar_key("HAIL", false, _hail_menu, 46, not done and talk == null and (not hostile or c.get("race", "") == "pyre")),
		_bar_key("SHIELDS (F) " + ("UP" if me["up"] else "DOWN"), me["up"], _toggle_shields, 100, not done and s.shield_mj() > 0.0),
		_bar_key("FIRE 1 (Space)%s" % ((" ×%d" % s.missiles) if s.slot_group(0) == "missile" else ""), false, func(): _fire_slot(0), 76, not done and s.slot_group(0) != ""),
		_bar_key("FIRE 2 (E)%s" % ((" ×%d" % s.missiles) if s.slot_group(1) == "missile" else ""), false, func(): _fire_slot(1), 76, not done and s.slot_group(1) != ""),
		_bar_key("MEND HULL +%d%%" % roundi(float(FieldRepair.plan(s)["pct"])), true, _mend, 84) if done and _can_mend() else _bar_key("WARP OUT (G)", warp_t > 0.0, _flee_tip, 84, not done),
		_bar_key("CONTINUE", done, _set_off, 104, done and outcome != "prize") if done else _bar_key("POWER (R) " + String(POWER[power]["name"]), power != "balanced", _cycle_power, 104, true),
	])
		keys_box.position = Vector2(6, UI.BAR.position.y + (UI.BAR.size.y - UI.SLIM_H) * 0.5)
	add_child(keys_box)
	if helps_box:
		helps_box.queue_free()
		helps_box = null
	if cc:
		return
	var helps := UI.row([
		UI.help(func(): TelemetryExplain.show_card("laser", {"mw": maxf(s.laser_mw(), 6.0), "r": _rel(me["p"], them["p"]).length()})),
		UI.help(func(): TelemetryExplain.show_card("shields", {"mj": s.shield_mj(), "mw": s.shield_mw(), "their_mw": float(c["laser_mw"]), "armour": s.armour()})),
		UI.help(func(): TelemetryExplain.show_card("missile", {"dv": maxf(s.missile_dv(), 400.0), "mj": maxf(s.missile_mj(), 15.0)})),
		UI.help(func(): TelemetryExplain.show_card("newton", {"acc": _my_acc()})),
		UI.help(func(): TelemetryExplain.show_card("posture", {})),
		UI.help(func(): TelemetryExplain.show_card("handling", {"mass_t": s.total_mass_t(), "acc": _my_acc(), "turn": _my_turn(), "their_turn": float(c["turn_dps"]), "their_top": float(c["top_speed"])})),
		UI.help(func(): TelemetryExplain.show_card("bolt", {"mj": float(c["weapon"].get("mj", 10.0)), "speed": float(c["weapon"].get("speed", 150.0)), "r": _rel(me["p"], them["p"]).length()})),
		UI.help(func(): TelemetryExplain.show_card("boarding", {})),
		UI.help(func(): TelemetryExplain.show_custom("Reactor power (R)", "power = energy ÷ time", [
			"Your reactor makes a fixed number of megawatts. Every system takes a share.",
			"Send more to one system and the others get less: nothing is free.",
			"ENGINES: more force, so more acceleration (a = F ÷ m). Use it to close in or get away.",
			"SHIELDS: the shield store refills twice as fast. Use it while you are being hit.",
			"WEAPONS: the laser's capacitors refill sooner, so more MJ a second lands on the target.",
			"Now: %s — shields refill at %.1f MW, laser fires every %.2f s." % [String(POWER[power]["name"]).to_lower(), s.shield_mw() * float(POWER[power]["shd"]), LASER_CD * s.laser_cd_x() * float(POWER[power]["cd"])],
		])),
		UI.help(func(): _engines_card()),
	])
	# nine cards do not fit in one row: two rows of small named keys, so none is hidden
	if String(c.get("special", "")) in TRICKS:
		helps.add_child(UI.help(func():
			if not scanned:
				TelemetryExplain.show_custom("Their special trick", "scan first", ["You do not know this ship yet.", "Press SCAN: Science will tell you what to watch for."])
			else:
				TelemetryExplain.show_custom("Their special trick", String(c["special"]).replace("_", " "), TRICK_CARDS[String(c["special"])])))
	var names := ["LASER", "SHIELD", "MISSILE", "F = ma", "TALK", "TURN", "BOLT", "BOARD", "POWER", "ENGINES", "TRICK"]
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	var hi := 0
	for hb in helps.get_children():
		helps.remove_child(hb)
		(hb as Button).text = names[hi] + " ?"
		(hb as Button).add_theme_font_size_override("font_size", 8)
		(hb as Button).custom_minimum_size = Vector2(33, 17)
		grid.add_child(hb)
		hi += 1
	helps.queue_free()
	grid.scale = Vector2(0.66, 0.66)
	var gw: float = grid.get_combined_minimum_size().x * grid.scale.x
	grid.position = Vector2(VIEW.end.x - 4.0 - gw, VIEW.end.y - 29.0)      # bottom right, over the battle
	if TouchPad.active:
		# the thumb buttons live bottom right on a phone: the cards sit at the top, in the middle
		grid.position = Vector2((VIEW.size.x - gw) * 0.5, 24.0)
	add_child(grid)
	helps_box = grid
	grid.visible = paused and plan_box == null       # the [?] cards wait on the pause screen (owner, 26 Dec)

## for a controller (autoload/Pad.gd): in the fight the stick steers and the D-pad steps along the bar; paused, being
## talked to by the buttons (hail), or once it is over, everything on screen is a menu
func pad_state() -> String:
	if cc != null or talk != null:
		return ""
	return "menu" if outcome != "" or paused or (hail_box != null and hail_box.visible) else "dpad"

## boarding: the right stick turns the view there, and the foot of the screen says what the buttons do
func pad_view() -> bool:
	return cc != null and is_instance_valid(cc) and cc.drive != null and cc.done == ""

func pad_hint() -> String:
	return cc.drive.pad_hint() if pad_view() else ""

## while you fly: A is the engine and B fires, as on the Mega Drive / Genesis Star Control (owner, 28 Dec)
func pad_keys() -> Dictionary:
	return {JOY_BUTTON_A: KEY_W, JOY_BUTTON_B: KEY_SPACE} if cc == null and talk == null and outcome == "" else {}

var turn_now := 0.0             # -1 .. 1: how hard you are turning, eased in
## once it is over there is nothing to fly or fire: no pad, so FIRE 2 cannot lie over CONTINUE
func touch_controls() -> Dictionary:
	return {} if outcome != "" else TouchPad.LAYOUTS["Encounter"]

## On a phone the touch pad has FIRE, FIRE 2, SHIELDS, WARP and POWER, so the bar keeps only
## SCAN and HAIL (or BOARD), in the middle between the thumbs. They look slim; a finger can
## also land above them, 48 dp in all.
func _touch_keys(done: bool) -> void:
	var reach := maxf(0.0, TouchPad.px(48.0) - UI.SLIM_H - 4.0)
	var ks: Array = [_bar_key("DICE", false, _dice_card, 76, true, reach) if done and D20.rolled() else _bar_key("SCAN", scanned, _scan, 76, not done, reach),
		_bar_key("BOARD", true, _board_plan, 76, true, reach) if (not done and board_ready()) else _bar_key("HAIL", false, _hail_menu, 76, not done and talk == null and (not hostile or c.get("race", "") == "pyre"), reach)]
	if done:
		if _can_mend():
			ks[1] = _bar_key("MEND +%d%%" % roundi(float(FieldRepair.plan(GameState.ship)["pct"])), true, _mend, 76, true, reach)
		ks.append(_bar_key("CONTINUE", true, _set_off, 100, outcome != "prize", reach))
	keys_box = UI.row(ks)
	keys_box.position = Vector2(LOG_TOUCH.position.x, UI.BAR.position.y + (UI.BAR.size.y - UI.SLIM_H) * 0.5)

## SCAN and HAIL stop the fight clock while they happen (owner, 16 Dec): you watch the scan
## finish, or wait to see whether they answer.
var wait_t := 0.0
var wait_kind := ""
const WAIT_S := 1.8

func _quick() -> bool:
	return autopilot or "--fightdemo" in OS.get_cmdline_user_args() or "--smoke" in OS.get_cmdline_user_args()

func _hail_menu(now: bool = false) -> void:
	if outcome != "" or talk:
		return
	if not now and not _quick():
		wait_kind = "hail"
		wait_t = WAIT_S
		_say("Comms: hailing on all channels... waiting for a reply.")
		return
	_hail_answer()

func _hail_answer() -> void:
	if silent and c.get("race", "") != "pyre":
		_say("Comms: no reply. Sensors: their shields are going up.")
		if float(c["shield_mj"]) > 0.0:
			them["up"] = true
		return
	_open_talk()

func _hail(tone: String) -> void:
	if outcome != "":
		return
	hails += 1
	var s = GameState.ship
	var mine_power: float = s.laser_mw() + s.missiles * s.missile_mj() / 5.0
	for k in s.HARDPOINTS:
		var cb: Dictionary = s.slot_bolt(k)
		if not cb.is_empty():
			mine_power += 2.0 * float(cb["mj"]) * int(cb["n"]) / float(cb["cd"])
	var their_power: float = _their_power()
	match tone:
		"friendly":
			trust += 12.0
			_say("You: \"Greetings. We are miners from Earth, passing through.\"")
		"firm":
			trust += 6.0 + (22.0 if mine_power >= their_power and mine_power > 0.0 else -6.0)
			_say("You: \"State your business and keep your distance.\"")
		"hostile":
			trust -= 45.0
			_say("You: \"Leave now or be fired on.\"")
	if c["id"] == "surveyor":
		_say("Halley: \"Hello, Earth ship! Have our survey of the belt — rich ilmenite on Ceres.\"")
		s.xp_for("Communications", 30.0)
		outcome = "parted"
	elif trust >= 70.0:
		_say("%s: \"%s\" They peel away." % [_lines()[0], _lines()[4]])
		outcome = "left"
	elif trust < 25.0:
		_say("%s: \"%s\" Weapons hot!" % [_lines()[0], _lines()[5]])
		_go_hostile()
	else:
		_say("%s: \"%s\"" % [_lines()[0], _lines()[mini(hails, 3)]])
		if hails >= 3:
			_say("%s: \"Talk's over.\"" % _lines()[0])
			_go_hostile()
	_keys()

func _lines() -> Array:
	return RACE_LINES.get(c.get("race", "sol"), RACE_LINES["sol"])

func _their_power() -> float:
	var w: Dictionary = c["weapon"]
	var p := 0.0
	match String(w["kind"]):
		"laser": p = float(w["mw"])
		"bolt": p = float(w["mj"]) * int(w.get("n", 1)) / float(w["cd"])
	return p + int(them["missiles"]) * float(c["missile_mj"]) / 5.0

func _go_hostile() -> void:
	if hostile:
		return
	hostile = true
	them["up"] = float(c["shield_mj"]) > 0.0
	dstate = "in"
	tactic_side = -1.0 if rng.randf() < 0.5 else 1.0
	if bool(c.get("civilian", false)) and not tactics_said:
		tactics_said = true
		_say("That is a civilian %s: unarmed, it can only run. Attacking traders will not be forgotten." % String(c["name"]))
	if not tactics_said and String(c.get("id", "")) != "drone":
		tactics_said = true
		var d := _doctrine()
		_say("Tactics: the %s fly a %s. Strong: %s. Weak: %s." % [String(c.get("race", "")).capitalize(), d["name"], d["strong"], d["weak"]])
		_say("How to beat them: %s" % d["beat"])

func _scan(now: bool = false) -> void:
	if not now and not _quick() and outcome == "":
		if wait_kind == "":
			wait_kind = "scan"
			wait_t = WAIT_S
			_say("Science: scanning the contact...")
		return
	_scan_result()

func _scan_result() -> void:
	if not scanned and not GameState.ctx.get("practice", false):
		GameState.ship.gain("science", 8.0)        # Analysis experience: reading a ship's spectrum
	scanned = true
	_say("Science: %s, %d t. %s" % [c["name"], int(c["mass_t"]), c["note"]])
	var w: Dictionary = c["weapon"]
	var wt := "unarmed"
	match String(w["kind"]):
		"laser": wt = "laser %d MW" % int(w["mw"])
		"bolt": wt = "%s%s %d MJ at %d m/s" % [w["name"], (" ×%d" % int(w["n"])) if int(w.get("n", 1)) > 1 else "", int(w["mj"]), int(w["speed"])]
	_say("Science: %s; shields %d MJ; cruise %d m/s; turns %d°/s; crew %d." % [wt, int(c["shield_mj"]), int(c["top_speed"]), int(c["turn_dps"]), int(c["crew"])])
	_say("Science: %s Push %.1f m/s² = %d kN ÷ %d t." % [FoeFit.describe(c), float(c["accel"]), int(c["thrust_kn"]), int(c["mass_t"])])
	var trick: String = TRICKS.get(String(c.get("special", "")), "")
	if trick != "":
		_say("Science: watch for this — " + trick)
	GameState.ship.xp_for("Science", 5.0)
	_keys()

func _toggle_shields() -> void:
	if int(me.get("breaks", 0)) >= SHIELD_BREAKS and not me["up"]:
		if autopilot:
			return
		_say("Our shield generator is burnt out for this fight: it came back once already.")
		return
	me["up"] = not me["up"]
	Sound.play("sp_shield_up" if me["up"] else "sp_shield_down", -3.0)
	if me["up"] and fired_first == "" and bool(c["talks"]) and not hostile:
		trust -= 15.0
		_say("They see your shields go up. Trust falls.")
		if trust < 25.0:
			_go_hostile()
	_keys()

func _toggle_arm() -> void:
	me["armed"] = not me["armed"]
	if me["armed"]:
		Sound.play("sp_guns_hot", -6.0)
	if me["armed"] and fired_first == "" and bool(c["talks"]) and not hostile:
		trust -= 20.0
		_say("They detect your weapons powering up. Trust falls.")
		if trust < 25.0:
			_go_hostile()
	_keys()

func _flee_tip() -> void:
	if hostile:
		_say("Hold G for %d s to warp out (costs 0.5 t of fuel)." % int(WARP_S))
	else:
		_say("Fly away to part company, or hold G to warp out.")

# --- weapons ---------------------------------------------------------------

func _laser_hit_mj(mw: float, r: float) -> float:
	# energy that lands in one pulse: power × time × fraction of the beam that hits
	return PE.laser_hit_mj(mw, r, PULSE_S)

## Two hardpoints (owner, 18 Dec): Space fires hardpoint 1, E hardpoint 2; each has its own cooldown.
## With no slot given (buttons, test pilots) every laser fires / the first ready launcher fires.
const SLOT_CD := ["cd", "cd2"]
const MISSILE_CD_S := 0.6
func _fire_slot(i: int) -> void:
	match GameState.ship.slot_group(i):
		"laser": _fire_laser(i)
		"missile": _fire_missile(i)
		"cannon": _fire_cannon(i)
		_: _say("Hardpoint %d is empty — fit a weapon at the Ship & TV Yard." % (i + 1))

func _fire_laser(slot: int = -1) -> void:
	var s = GameState.ship
	if slot < 0:
		var any := false
		for k in s.HARDPOINTS:
			if s.slot_group(k) == "laser":
				any = true
				_fire_one_laser(k)
			elif s.slot_group(k) == "cannon":
				any = true
				_fire_cannon(k)
		if not any:
			if my_dead_t <= 0.0 and outcome == "":
				_say("No laser fitted — buy one at the Ship & TV Yard. For now: warp out (G) or HAIL.")
		return
	_fire_one_laser(slot)

## a captured kind of gun: bolts that keep their energy but take time to arrive, so they are aimed ahead of the target
func _fire_cannon(slot: int) -> void:
	var s = GameState.ship
	var w: Dictionary = s.slot_bolt(slot)
	var cdk: String = SLOT_CD[slot]
	if w.is_empty() or my_dead_t > 0.0 or outcome != "" or float(me.get(cdk, 0.0)) > 0.0:
		return
	coach_fired = true
	st_shots += 1
	me[cdk] = float(w["cd"]) * float(POWER[power]["cd"]) * (1.0 if _sys_ok("weapons") else 1.8)
	if not me["armed"]:
		_toggle_arm()
	var md: Dictionary = s.module_table[s.hardpoints()[slot]]
	var race := String(md.get("plan", "terran"))
	_foe_gun_sound(race, 0.0)
	_first_shot("me")
	var rel := _rel(me["p"], them["p"])
	var ahead := float(me["head"])
	if bool(w.get("mine", false)):
		# a mine is left behind the stern and stays where it is dropped
		var back := Vector2.from_angle(ahead + PI)
		bolts.append({"p": me["p"] + back * (_my_radius_m() + 20.0), "v": Vector2.ZERO, "mj": float(w["mj"]), "mine": true, "col": Color(1.0, 0.75, 0.3),
			"name": String(md["name"]), "life": float(w.get("life_s", 18.0)), "fuse": float(w.get("fuse", 35.0)), "arm": 1.0})
		return
	var free: bool = autopilot or "--fightdemo" in OS.get_cmdline_user_args() or bool(w.get("turret", false))
	if absf(wrapf(rel.angle() - ahead, -PI, PI)) <= AIM_CONE or free:
		# the gunner leads the target: where it will be when the bolt gets there (time = distance ÷ speed)
		var tt := rel.length() / float(w["speed"])
		for i in 3:
			tt = (rel + (Vector2(them["v"]) - Vector2(me["v"])) * tt).length() / float(w["speed"])
		ahead = (rel + (Vector2(them["v"]) - Vector2(me["v"])) * tt).angle()
		if rel.length() > float(w["range_m"]) * 1.4:
			_say("%s: they are %d m off and it reaches %d m. Get closer." % [s.module_table[s.hardpoints()[slot]]["name"], int(rel.length()), int(float(w["range_m"]) * 1.4)])
	else:
		_say("Turn your nose towards them: the gun fires straight ahead.")
	var side := Vector2.from_angle(float(me["head"]) + PI * 0.5) * (6.0 if slot == 1 else 0.0)
	var col: Color = CloseCombat.RACE_COL.get(race, Color(0.6, 1.0, 0.7))
	_fx_muzzle(me["p"] + side, ahead, col)
	var n := int(w["n"])
	for i in n:
		var d := Vector2.from_angle(ahead + (i - (n - 1) / 2.0) * 0.1)
		bolts.append({"p": me["p"] + side + d * 12.0, "v": Vector2(me["v"]) + d * float(w["speed"]), "mj": float(w["mj"]), "mine": true, "col": col,
			"name": String(s.module_table[s.hardpoints()[slot]]["name"]), "life": float(w["range_m"]) / float(w["speed"]) * 1.4,
			"home": float(w.get("home", 0.0)), "fuse": float(w.get("fuse", 0.0)), "drain": float(w.get("drain", 0.0))})

func _fire_one_laser(slot: int) -> void:
	if my_dead_t > 0.0:
		return
	var s = GameState.ship
	var cdk: String = SLOT_CD[slot]
	if float(me.get(cdk, 0.0)) > 0.0 or outcome != "":
		return
	var mw: float = s.slot_laser_mw(slot)
	if mw <= 0.0:
		return
	coach_fired = true
	st_shots += 1
	me[cdk] = LASER_CD * s.laser_cd_x() * float(POWER[power]["cd"]) * (1.0 if _sys_ok("weapons") else 1.8)
	if not me["armed"]:
		_toggle_arm()
	Sound.play_var("sp_laser", 3, 3.0)
	var rel := _rel(me["p"], them["p"])
	var r: float = rel.length()
	var off := absf(wrapf(rel.angle() - float(me["head"]), -PI, PI))
	_first_shot("me")
	if off > AIM_CONE and not autopilot and not "--fightdemo" in OS.get_cmdline_user_args():
		beams.append({"a": me["p"], "b": me["p"] + Vector2.from_angle(float(me["head"])) * LASER_MAX_M, "life": PULSE_S, "mine": true})
		_say("Missed — turn your nose towards them (the laser fires straight ahead).")
		return
	var mj := PE.laser_hit_mj(mw, r, PULSE_S, _my_full_m()) * Collide.point_blank_k(r)
	if r < 80.0 and t - float(get_meta("pb_said", -10.0)) > 8.0:
		set_meta("pb_said", t)
		_say("Point-blank (%d m): they cross your sights faster than you can track, so much of the beam misses. Stand off 100-300 m." % int(r))
	var side := Vector2.from_angle(float(me["head"]) + PI * 0.5) * (6.0 if slot == 1 else 0.0)   # the second mount sits a little aft
	_fx_muzzle(me["p"] + side, float(me["head"]), Color(0.6, 1.0, 0.7))
	beams.append({"a": me["p"] + side, "b": me["p"] + rel, "life": PULSE_S, "mine": true})
	if spm:
		spm.laser_shot(Vector2(me["p"]), Vector2.from_angle(float(me["head"])), LASER_MAX_M)
	if mj <= 0.0:
		_say("Laser: out of range (%d m). Get closer." % int(r))
		return
	st_hits += 1
	st_out += mj
	_hit_them(mj, "Laser %d hit at %d m: %.1f MJ" % [slot + 1, int(r), mj])

## a shot from further away is quieter: 0 dB beside you, about -12 dB at 600 m
func _far_db(r: float) -> float:
	return -clampf(r / 50.0, 0.0, 14.0)

## every race's gun has its own voice, so you can tell who is shooting without looking
const GUN_VOICES := ["sol", "terran", "krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]
func _foe_gun_sound(race: String, r: float) -> void:
	Sound.play_var("sp_gun_" + (race if race in GUN_VOICES else "sol"), 1, 2.0 + _far_db(r), 0.05)

func _fire_missile(slot: int = -1) -> void:
	var s = GameState.ship
	if s.missiles <= 0 or outcome != "":
		return
	if slot < 0:
		for k in s.HARDPOINTS:
			if s.slot_group(k) == "missile" and float(me.get("m" + SLOT_CD[k], 0.0)) <= 0.0:
				slot = k
				break
		if slot < 0:
			return
	if s.slot_group(slot) != "missile" or float(me.get("m" + SLOT_CD[slot], 0.0)) > 0.0:
		return
	me["m" + SLOT_CD[slot]] = MISSILE_CD_S
	s.missiles -= 1
	if not me["armed"]:
		_toggle_arm()
	var dir: Vector2 = Vector2.from_angle(float(me["head"]))
	Sound.play_var("sp_missile_go", 1, 2.0)
	missiles.append({"p": me["p"], "v": me["v"] + dir * 60.0, "dv": s.slot_missile(slot, "missile_dv"), "mine": true, "mj": s.slot_missile(slot, "missile_mj")})
	_first_shot("me")
	_keys()

var first_shot_t := -1.0
const Diplomacy = preload("res://src/sim/Diplomacy.gd")
func _first_shot(who: String) -> void:
	if who == "me" and not hostile and not GameState.ctx.get("practice", false):
		var race := String(c.get("race", ""))
		if race in Diplomacy.RACES:
			var hit := 30.0 if bool(c.get("civilian", false)) else 20.0
			GameState.story.stand(race, -hit)
			_say("You fired first on a %s ship that had not attacked. Standing with the %s −%d." % [race.capitalize(), race.capitalize(), int(hit)])
	if first_shot_t < 0.0:
		first_shot_t = t
	if fired_first == "":
		fired_first = who
	if who == "me":
		trust = 0.0
		_go_hostile()

## DICE, on the bar once it is over and there was a boarding fight. Ships never roll (owner, 23 Dec: "only boarding and ruins")
const D20 = preload("res://src/sim/D20.gd")
func _dice_card() -> void:
	TelemetryExplain.show_custom("What the dice did", "d20 + bonus ≥ defence → a hit", D20.review(_tier()))

func _hit_them(mj: float, text: String) -> void:
	if spm and spm.take_mult() > 1.0:
		mj *= spm.take_mult()
		text += " — they are recovering, ×%.1f" % spm.take_mult()
	if mj >= 1.0:
		hitstop_t = Specials.HITSTOP_S
		shake = maxf(shake, 0.2)
	if ram_state == "recover":
		mj *= 1.5
		text += " — weak flank, ×1.5"
	elif ram_state == "spool":
		ram_spool_dmg += mj
		if ram_spool_dmg >= Ram.CANCEL_MJ:
			ram_state = "recover"
			ram_t = Ram.RECOVER_S * 0.6
			_say("Your fire knocks out the ram charge (%.0f MJ during the spool)!" % ram_spool_dmg)
	var soak := 0.0
	if them["up"]:
		soak = minf(float(them["shield"]), mj)
		them["shield"] = float(them["shield"]) - soak
	their_hit_t = t                                     # a hit stops their shields recharging for SHIELD_REST_S
	them["hull"] = float(them["hull"]) - (mj - soak)
	_say("%s%s" % [text, (" (shields took %.1f)" % soak) if soak > 0.0 else ""])
	_fx_impact(them, me["p"], soak, mj - soak, them_h / PX_PER_M * 0.5)
	_fx_number(them, mj, soak)
	if float(them["hull"]) <= 0.0 and outcome == "":
		_hull_zero()
	elif c["special"] == "blink" and spec_cd <= 0.0:
		spec_cd = 8.0
		var side: Vector2 = _rel(them["p"], me["p"]).normalized().orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
		rune_gate(them["p"])
		them["p"] += side * 120.0
		rune_gate(them["p"])
		Sound.play("zz_blink")
		booms.append({"p": them["p"], "life": 0.5, "size": 30.0})
		_say("It flickers and jumps 120 m sideways!")

func _hit_me(mj: float, text: String) -> void:
	var s = GameState.ship
	st_in += mj
	if mj >= 1.0:
		hitstop_t = Specials.HITSTOP_S
	var soak := 0.0
	if me["up"]:
		soak = minf(float(me["shield"]), mj)
		me["shield"] = float(me["shield"]) - soak
	s.damage_mj(mj - soak)
	_system_hit(mj - soak)
	_fx_impact(me, them["p"], soak, mj - soak, 30.0 / PX_PER_M * 0.5)
	_fx_number(me, mj, soak)
	shake = maxf(shake, clampf((mj - soak) / 12.0, 0.15, 1.0))
	_say("%s%s" % [text, (" — shields took %.1f MJ" % soak) if soak > 0.0 else " — no shields!"])
	GameState.notify()
	if s.hull <= 0.0 and outcome == "":
		if last_stand and cc == null and my_dead_t > 0.0:
			s.hull = 1.0                       # they mean to take her, not wreck her
		elif not _my_hull_zero():
			_lose()

# --- Space-fight action (owner, 19 Dec: "nothing happened") ----------------------------------
# Enemies fly tactics (orbit, strafing runs, flanking) and lead their shots, so you have to dodge.
# Every shot, hit and kill is seen: muzzle flashes, tracers, shield flares, hull sparks, debris,
# missile smoke, camera shake, and a slow-motion moment with a banner for a kill or a disable.
var fx: Array = []               # {kind, p (world), v, life, max, col, size, a}
var shake := 0.0                 # camera shake, 0..1, decays
var dstate := "in"              # doctrine phase: in / out (boom, joust), heal (fade)
var hostile_t := 0.0             # seconds since the shooting started
var sling_said := false          # a slingshot round the planet has been called out
var their_sling := false
var tactics_said := false
var dodge_said_t := -10.0
var demo_throttle := 1.0         # the test pilot can aim without full thrust
var pilot_evade_t := -9.0         # when the test pilot last dodged or sidestepped a crash
var sim_dt := 1.0 / 60.0          # this frame's fight time step (after PACE)
var jink_t := 0.0                 # the test pilot slides sideways this long when it gets too slow
var jink_side := 1.0
var pilot_extend := false        # the test pilot is extending after a pass
var pilot_extend_r := 0.0
# passes, not hugging (owner, 20 Dec): after a clash both ships break off, extend and come round again
const RESTITUTION := 0.7
var disengage_t := 0.0           # no new collision while the two ships separate
var their_extend_r := 0.0        # the enemy extends past this range before turning back (0 = not extending)
var near_t := 0.0                # how long the two ships have stayed within 1.5 hull lengths
var max_close_s := 0.0
var passes := 0
# standstill watch: either ship below STILL_K of its top speed, in range, for over STILL_S seconds
const STILL_K := 0.15
const STILL_S := 1.0
const STILL_RANGE_M := 600.0
var still_t := {"me": 0.0, "them": 0.0}      # length of the current slow spell
var still_total := 0.0                        # seconds of standstill beyond the first STILL_S of each spell
var still_spells: Array = []                  # {who, at, len, why} for --stilltrace
var still_i := {"me": -1, "them": -1}         # index of each ship's open spell in still_spells
var my_top_now := TOP_SPEED
var tactic := "orbit"
var tactic_t := 0.0
var tactic_side := 1.0
var kill_t := 0.0                # the kill or disable moment (real seconds left)
var kill_text := ""
var kill_slow_until := 0          # ms (real time) when the slow motion ends

## What the enemy wants to do now: orbit at its range, a strafing run across your bow, or a flank.
func _doctrine() -> Dictionary:
	var d: Dictionary = DOCTRINE.get(String(c.get("race", "sol")), DOCTRINE["sol"])
	var mv := String(c.get("special_move", ""))
	if Specials.has(mv):
		d = d.duplicate()
		d["style"] = String(Specials.SPEC[mv]["style"])   # a special ship flies the way its move needs
	elif String(c.get("special", "")) == "cinder":
		d = d.duplicate()
		d["style"] = "swarm"
	return d

## a point beside the planet to dive past, so its pull flings you out faster (a slingshot)
func _sling_point(p: Vector2, side: float) -> Vector2:
	var pr := p.normalized() if p.length() > 1.0 else Vector2.RIGHT
	return pr.orthogonal() * side * PLANET_R * 2.2

func _doctrine_want(to: Vector2, r: float, top: float, far: float, delta: float) -> Vector2:
	if String(c["weapon"].get("kind", "none")) == "none":
		return -to.normalized() * top                 # unarmed (traders, surveyors): run for it
	var d := _doctrine()
	var rng_m := float(c["range_m"])
	var mv: Vector2 = me["v"]
	match String(d["style"]):
		"boom", "joust":
			# boom and zoom: dive in at full speed, fire on the pass, extend, come round again
			if dstate == "in":
				if r < 90.0 or (r < 260.0 and Vector2(them["v"]).dot(to) < 0.0):
					dstate = "out"
					tactic_side = -tactic_side
				var off: float = 0.0 if d["style"] == "joust" else 70.0
				var aimp: Vector2 = to + to.normalized().orthogonal() * tactic_side * off + mv * 0.6
				return aimp.normalized() * top
			if r > (520.0 if d["style"] == "joust" else 700.0):
				dstate = "in"
				if d["style"] == "joust":
					_say("They turn for another charge!")
			# extending: dive past the planet if one is near, for the speed
			var tp: Vector2 = them["p"]
			if has_planet and tp.length() < PLANET_R * 9.0 and (_sling_point(tp, tactic_side) - tp).length() > 150.0:
				if not their_sling:
					their_sling = true
					_say("They dive past the planet to pick up speed: a slingshot!")
				return (_sling_point(tp, tactic_side) - tp).normalized() * top
			return -to.normalized() * top
		"turret":
			# keep the front (and the fan) towards you; creep to their range
			return to.normalized() * clampf((r - rng_m * 0.9) * 0.3, -15.0, 25.0) + mv * 0.3
		"kite":
			# hold off at their laser reach and slide sideways; back away if you close
			# (mostly sideways: a kiting ship circles at its range rather than backing off and stalling)
			var side := to.normalized().orthogonal() * top * 0.6 * tactic_side
			return to.normalized() * clampf((r - rng_m * 0.85) * 0.5, -top * 0.6, top * 0.6) + side
		"fade":
			var hull_k := float(them["hull"]) / maxf(1.0, float(c["hull_mj"]))
			if dstate != "heal" and hull_k < 0.55:
				dstate = "heal"
				_say("They break off to regrow their hull!")
			if dstate == "heal":
				if hull_k > 0.85 or r > 1100.0:
					dstate = "in"
				return -to.normalized() * top
			return to.normalized() * clampf((r - rng_m * 0.95) * 0.4, -30.0, 60.0) + to.normalized().orthogonal() * 30.0 * tactic_side + mv * 0.3
		"duel":
			tactic_t -= delta
			if tactic_t <= 0.0:
				tactic_t = rng.randf_range(4.0, 6.0)
				tactic_side = -tactic_side
			return to.normalized() * clampf((r - 380.0) * 0.4, -30.0, 60.0 + 170.0 * far) + to.normalized().orthogonal() * 55.0 * tactic_side + mv * 0.5
		"shy":
			return to.normalized() * clampf((r - 650.0) * 0.3, -top, 30.0) + to.normalized().orthogonal() * 30.0 * tactic_side
		"swarm":
			# rush straight in, weaving, then circle tight inside flare range
			if r > 140.0:
				return to.normalized() * top + to.normalized().orthogonal() * sin(t * 2.2) * 45.0
			return to.normalized().orthogonal() * 60.0 * tactic_side + mv
	return _tactic_want(to, r, top, far, delta)

func _tactic_want(to: Vector2, r: float, top: float, far: float, delta: float) -> Vector2:
	tactic_t -= delta
	var rng_m := float(c["range_m"])
	if tactic_t <= 0.0 and far < 0.5:
		var pick := ["orbit", "strafe", "flank"]
		pick.erase(tactic)
		tactic = pick[rng.randi() % pick.size()]
		tactic_t = rng.randf_range(4.0, 7.0)
		tactic_side = -1.0 if rng.randf() < 0.5 else 1.0
		if tactic == "strafe":
			_say("They break into a strafing run!")
		elif tactic == "flank":
			_say("They are swinging round behind you!")
	match tactic:
		"strafe":
			# a fast pass that crosses your bow: aim at a point beside you and keep going
			var aimp: Vector2 = to + to.normalized().orthogonal() * tactic_side * 140.0
			return aimp.normalized() * top + Vector2(me["v"]) * 0.3
		"flank":
			# get behind your nose, at its favourite range
			var behind: Vector2 = _rel(them["p"], me["p"] - Vector2.from_angle(float(me["head"])) * rng_m * 0.8)
			return behind.normalized() * clampf(behind.length() * 0.6, 20.0, top) + Vector2(me["v"]) * 0.6
	# orbit: hold range and circle, quicker than before
	var side := to.normalized().orthogonal() * 45.0 * tactic_side
	return to.normalized() * clampf((r - rng_m) * 0.4, -12.0, 50.0 + 170.0 * far) + side + Vector2(me["v"]) * 0.5

func _fx_muzzle(p: Vector2, ang: float, col: Color) -> void:
	fx.append({"kind": "muzzle", "p": p, "a": ang, "life": 0.09, "max": 0.09, "col": col, "size": 1.0, "v": Vector2.ZERO})

## a hit on ship `who` from the direction of `from`: a shield flare for what the shields took,
## sparks for hull damage, flying debris for a heavy blow
func _fx_impact(who: Dictionary, from: Vector2, soak: float, hull_mj: float, rad: float) -> void:
	var dir: Vector2 = _rel(who["p"], from).normalized()
	var loud: float = clampf((soak + hull_mj) * 0.4, 0.0, 6.0) - (3.0 if who == me else 5.0)     # a bigger hit is louder; ours is closer
	if soak > 0.3:
		Sound.play_var("sp_shield", 2, loud - 1.0, 0.07)
	if hull_mj > 0.3:
		Sound.play_var("sp_hull", 3, loud, 0.07)
	if soak > 0.0:
		fx.append({"kind": "shield", "p": who["p"], "a": dir.angle(), "life": 0.35, "max": 0.35, "col": Color(0.5, 0.85, 1.0), "size": rad * 1.15, "v": who["v"]})
	if hull_mj > 0.0:
		var hitp: Vector2 = who["p"] + dir * rad * 0.7
		for k in mini(12, 4 + int(hull_mj)):
			var sv := dir.rotated(rng.randf_range(-1.2, 1.2)) * rng.randf_range(20.0, 90.0)
			fx.append({"kind": "spark", "p": hitp, "v": Vector2(who["v"]) + sv, "life": rng.randf_range(0.25, 0.6), "max": 0.6, "col": Color(1.0, 0.85, 0.4), "size": 1.0, "a": 0.0})
		if hull_mj > 6.0:
			_fx_debris(hitp, Vector2(who["v"]), mini(8, int(hull_mj / 3.0)), 40.0)
			shake = maxf(shake, 0.3)

## a number that floats up from the ship: blue when the shield took it, red-gold when the hull did
func _fx_number(who: Dictionary, mj: float, soak: float) -> void:
	var hull := mj - soak
	var txt := ("-%.0f MJ" % hull) if hull >= 0.5 else ("shield -%.0f" % soak)
	fx.append({"kind": "num", "p": who["p"], "v": Vector2(who["v"]) + Vector2(rng.randf_range(-8.0, 8.0), -30.0 / maxf(zoom, 0.1)),
		"life": 1.1, "max": 1.1, "col": Color(1.0, 0.55, 0.35) if hull >= 0.5 else Color(0.55, 0.85, 1.0), "size": 1.0, "a": 0.0, "text": txt})

func _fx_debris(p: Vector2, v: Vector2, n: int, speed: float) -> void:
	for k in n:
		var dv := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(speed * 0.3, speed)
		fx.append({"kind": "debris", "p": p, "v": v + dv, "life": rng.randf_range(1.2, 2.4), "max": 2.4, "col": Color(0.6, 0.6, 0.62),
			"size": rng.randf_range(1.5, 3.5), "a": rng.randf() * TAU, "spin": rng.randf_range(-6.0, 6.0)})

## the moment a ship is destroyed or disabled: a chain of explosions, debris, shake and a beat of slow motion
func _fx_kill(destroyed: bool) -> void:
	Sound.play("sp_kill" if destroyed else "sp_powerdown", 4.0)
	var p: Vector2 = them["p"]
	for k in 5:
		booms.append({"p": p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(5.0, 30.0), "life": 0.6 + k * 0.25, "size": 30.0 + k * 12.0})
	_fx_debris(p, Vector2(them["v"]), 26 if destroyed else 12, 90.0 if destroyed else 45.0)
	for k in 24:
		fx.append({"kind": "spark", "p": p, "v": Vector2(them["v"]) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(40.0, 160.0), "life": rng.randf_range(0.4, 1.0), "max": 1.0, "col": Color(1.0, 0.7, 0.3), "size": 1.4, "a": 0.0})
	shake = 1.0
	kill_t = 2.6
	kill_text = ("%s DESTROYED" if destroyed else "%s DISABLED — DEAD IN SPACE") % String(c.get("name", "TARGET")).to_upper()
	if not autopilot and not "--smoke" in OS.get_cmdline_user_args():
		Engine.time_scale = 0.35
		kill_slow_until = Time.get_ticks_msec() + 900

func _fx_step(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 2.2)
	if kill_slow_until > 0 and Time.get_ticks_msec() >= kill_slow_until:
		Engine.time_scale = 1.0
		kill_slow_until = 0
	kill_t = maxf(0.0, kill_t - delta / maxf(Engine.time_scale, 0.05))
	for f in fx:
		f["life"] = float(f["life"]) - delta
		f["p"] = Vector2(f["p"]) + Vector2(f["v"]) * delta
		if f["kind"] == "debris":
			f["a"] = float(f["a"]) + float(f.get("spin", 0.0)) * delta
	fx = fx.filter(func(x): return float(x["life"]) > 0.0)

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _fx_draw(cam: Vector2, font: Font) -> void:
	for f in fx:
		var q := _w2s(f["p"], cam)
		var k := clampf(float(f["life"]) / float(f["max"]), 0.0, 1.0)
		var col: Color = f["col"]
		match String(f["kind"]):
			"muzzle":
				var d := Vector2.from_angle(float(f["a"]))
				var sz := 10.0 * k + 4.0
				draw_texture_rect(glow_tex, Rect2(q + d * 6.0 - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, col)
				draw_line(q, q + d * (10.0 + 8.0 * k), Color(1, 1, 0.9, k), 2.0, true)
			"shield":
				var rr := float(f["size"]) * zoom
				draw_arc(q, maxf(rr, 10.0), float(f["a"]) - 0.9, float(f["a"]) + 0.9, 16, Color(col, 0.9 * k), 3.0 * k + 1.0, true)
				draw_arc(q, maxf(rr, 10.0) + 3.0, float(f["a"]) - 0.6, float(f["a"]) + 0.6, 12, Color(col, 0.4 * k), 2.0, true)
			"spark":
				draw_line(q, q - Vector2(f["v"]).normalized() * 4.0 * k, Color(col, k), 1.5, true)
			"num":
				draw_string_outline(font, q + Vector2(-14, -18), String(f["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(0, 0, 0, 0.7 * k))
				draw_string(font, q + Vector2(-14, -18), String(f["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(col, k))
			"debris":
				var dsz := float(f["size"]) * maxf(zoom * 6.0, 1.0)
				var rot := float(f["a"])
				var pts := PackedVector2Array([q + Vector2(dsz, 0).rotated(rot), q + Vector2(-dsz * 0.6, dsz * 0.7).rotated(rot), q + Vector2(-dsz * 0.4, -dsz * 0.8).rotated(rot)])
				draw_colored_polygon(pts, Color(col, minf(1.0, k * 1.5)))
	if kill_t > 0.0 and kill_text != "":
		var a := clampf(kill_t / 0.6, 0.0, 1.0) * clampf((2.6 - kill_t) / 0.2, 0.0, 1.0)
		var br := Rect2(VIEW.get_center() - Vector2(170, 16), Vector2(340, 30))
		draw_rect(br, Color(UI.INK, 0.8 * a))
		draw_rect(br, Color(UI.GOLD, a), false, 1.5)
		draw_string(font, br.position + Vector2(0, 20), kill_text, HORIZONTAL_ALIGNMENT_CENTER, 340, 12, Color(UI.GOLD, a))

## Ally escort: a race you have made firm friends with (standing 60+) sends a small ship
## that fights beside you. It follows you until shooting starts, then harries the enemy.
var ally: Dictionary = {}
var ally_tex: Texture2D
const ALLY_MW := 8.0
const ALLY_CD := 2.2

func _ally_setup(contact_id: String) -> void:
	var race := String(GameState.ctx.get("ally", ""))
	if race == "" and GameState.story != null:
		var best := 59.9
		for r in GameState.story.standing:
			var v := float(GameState.story.standing[r])
			if v > best and r != String(c.get("race", "")) and r != "pyre":
				best = v
				race = String(r)
	if race == "" or contact_id.begins_with(race):
		return
	for d in Data.load_json("res://src/data/contacts.json"):
		if d["id"] == race + "_early":
			ally_tex = load(StarChartS.contact_sprite(d))
			ally = {"p": Vector2(me["p"]) + Vector2(-70, 60), "v": Vector2(me["v"]), "head": 0.0, "cd": 1.5, "name": String(d["name"]), "race": race}

const Mind = preload("res://src/sim/Mind.gd")
const WING_STOP_M := 16.0        # a bolt passing this close to an escort that is covering you hits them instead

func _wing_say(what: String) -> void:
	var pool: Array = Mind.data()["wing"][what]
	if t - float(ally.get("say_at", -99.0)) < 6.0:
		return
	ally["say_at"] = t
	ally["said"] = pool[rng.randi() % pool.size()]
	ally["said_t"] = 2.2

## the escort's own plan (docs/fighter-minds.md): a run at them, a turn out, round behind them, or between you and them
## when you are in trouble. Each is kept for a few seconds; how bold or loyal they are decides which comes next.
func _wing_want(delta: float, foe: Vector2, r: float) -> Vector2:
	var who := {"name": String(ally["name"]), "race": String(ally["race"]), "role": "Tactical"}
	var ch: Dictionary = ally.get("mind", {})
	if ch.is_empty():
		ch = Mind.character(who["name"], who["race"], who["role"])
		ally["mind"] = ch
	var s = GameState.ship
	var weak: bool = my_dead_t > 0.0 or s.hull < 35.0 or (s.hull < 70.0 and float(me["shield"]) < 0.25 * maxf(1.0, s.shield_mj()))
	ally["plan_t"] = float(ally.get("plan_t", 0.0)) - delta
	var plan := String(ally.get("plan", ""))
	if plan == "attack" and r < 110.0:
		plan = "break"
		ally["plan_t"] = 1.8
		ally["side"] = 1.0 if rng.randf() < 0.5 else -1.0
		_wing_say("break")
	elif float(ally["plan_t"]) <= 0.0:
		var was := plan
		if weak and float(ch["loyal"]) > 0.35 and was != "cover":
			plan = "cover"
		else:
			plan = "attack" if was == "break" or rng.randf() < 0.35 + 0.5 * float(ch["bold"]) else "behind"
		ally["plan_t"] = rng.randf_range(4.0, 6.5)
		if plan != was:
			_wing_say(plan)
	ally["plan"] = plan
	if r > 450.0:                                          # far from the fight: main engines, whatever comes next
		return foe.normalized() * minf(420.0, 150.0 + (r - 450.0) * 0.8) + Vector2(them["v"]) * 0.8
	match plan:
		"break":
			return -foe.normalized() * 90.0 + foe.normalized().orthogonal() * 110.0 * float(ally.get("side", 1.0))
		"cover":
			var line: Vector2 = _rel(me["p"], them["p"])
			var post: Vector2 = _rel(ally["p"], _wrap(Vector2(me["p"]) + line.normalized() * minf(70.0, line.length() * 0.5)))
			return post * 1.6 + Vector2(me["v"])
		"behind":
			var tail: Vector2 = _rel(ally["p"], _wrap(Vector2(them["p"]) - Vector2.from_angle(float(them["head"])) * 170.0))
			return tail.limit_length(150.0) + Vector2(them["v"]) * 0.8
	return foe.normalized() * 150.0 + foe.normalized().orthogonal() * 20.0 + Vector2(them["v"]) * 0.6

## the pilot over there is a person too: they see your turn a moment late and their aim wanders, less as it settles
const PILOT_LAG := {"support": 0.6, "core": 0.4, "stretch": 0.25}      # s behind your real course
const PILOT_WANDER := {"support": 4.5, "core": 2.8, "stretch": 1.6}    # degrees
var pilot_v := Vector2.INF        # your course as they see it
var dart_t := 0.0
var dart_cd := 2.0
var dart_side := 1.0
var dart_hull := -1.0

func _pilot_step(delta: float) -> void:
	if pilot_v == Vector2.INF:
		pilot_v = me["v"]
	pilot_v = pilot_v.lerp(me["v"], 1.0 - exp(-delta / float(PILOT_LAG[_tier()])))
	dart_t -= delta
	dart_cd -= delta
	var h := float(them["hull"]) + float(them["shield"])
	if dart_hull >= 0.0 and h < dart_hull - 3.0 and dart_cd <= 0.0:      # hit: a sharp sidestep, not every time
		var ch := Mind.character(String(c["name"]), String(c.get("race", "")), "Tactical")
		dart_cd = 4.0
		if rng.randf() < 0.3 + 0.5 * float(ch["care"]):
			dart_t = 0.7
			dart_side = 1.0 if rng.randf() < 0.5 else -1.0
	dart_hull = h

func _pilot_wander() -> float:
	return deg_to_rad(float(PILOT_WANDER[_tier()])) * (0.65 * sin(t * 1.7 + 1.3) + 0.35 * sin(t * 3.9))

func _ally_step(delta: float) -> void:
	if ally.is_empty():
		return
	var fighting := hostile and outcome == ""
	var foe: Vector2 = _rel(ally["p"], them["p"])
	var r := foe.length()
	ally["said_t"] = maxf(0.0, float(ally.get("said_t", 0.0)) - delta)
	var want: Vector2
	var nose := foe.angle()
	if fighting:
		want = _wing_want(delta, foe, r)
		if String(ally["plan"]) == "break":
			nose = Vector2(ally["v"]).angle()                 # turning out: the nose follows the course
	else:
		ally.erase("plan")
		var to: Vector2 = _rel(ally["p"], me["p"])
		want = to.normalized() * clampf((to.length() - 90.0) * 0.6, -40.0, 150.0) + Vector2(me["v"]) * 0.6
		nose = float(me["head"]) if to.length() < 140.0 else to.angle()      # flying in company: the same way as we do
	var dv: Vector2 = want - ally["v"]
	ally["v"] += dv.limit_length(110.0 * delta) + _gravity(ally["p"]) * delta
	if has_planet and (ally["p"] as Vector2).length() < PLANET_R * 2.6:
		ally["v"] += (ally["p"] as Vector2).normalized() * 260.0 * delta      # keep clear of the world
	ally["p"] = _wrap(ally["p"] + ally["v"] * delta)
	ally["head"] = _turn_to(float(ally["head"]), nose, deg_to_rad(150.0) * delta)
	ally["cd"] = float(ally["cd"]) - delta
	var on := absf(wrapf(foe.angle() - float(ally["head"]), -PI, PI)) < deg_to_rad(20.0)
	if fighting and on and float(ally["cd"]) <= 0.0 and r < 420.0:
		ally["cd"] = ALLY_CD
		_foe_gun_sound(String(ally["race"]), _rel(me["p"], ally["p"]).length())
		beams.append({"a": ally["p"], "b": them["p"], "life": PULSE_S, "mine": true})
		var mj := _laser_hit_mj(ALLY_MW, r)
		if mj > 0.05:
			_hit_them(mj, "Your %s escort hits: %.1f MJ" % [String(ally["race"]).capitalize(), mj])

## System damage: a hit that gets through the shields can knock out one system for a while.
## The engineer repairs it; a better engineer is quicker. (seconds left out of action)
var sys_out := {"engines": 0.0, "shields": 0.0, "weapons": 0.0}
const SYS_NAME := {"engines": "Engines", "shields": "Shield generator", "weapons": "Laser"}
const SYS_EFFECT := {"engines": "half push", "shields": "no recharge", "weapons": "slow to fire"}

func _system_hit(through_mj: float) -> void:
	if through_mj < 4.0 or outcome != "":
		return
	# the harder the hit, the likelier something breaks (a 20 MJ hit: about one in two)
	if rng.randf() > clampf(through_mj / 40.0, 0.1, 0.6):
		return
	var k: String = ["engines", "shields", "weapons"][rng.randi() % 3]
	if not _sys_ok(k):
		return                      # already being repaired
	var secs := maxf(5.0, 15.0 - 1.5 * float(GameState.ship.skill("Engineering")))
	sys_out[k] = maxf(float(sys_out[k]), secs)
	_say("%s damaged (%s)! Engineering is on it: about %d s." % [SYS_NAME[k], SYS_EFFECT[k], int(secs)])
	Sound.play("alarm", -8.0)

func _sys_step(delta: float) -> void:
	for k in sys_out:
		if float(sys_out[k]) > 0.0:
			sys_out[k] = float(sys_out[k]) - delta
			if float(sys_out[k]) <= 0.0:
				sys_out[k] = 0.0
				_say("%s repaired." % SYS_NAME[k])

func _sys_ok(k: String) -> bool:
	return float(sys_out[k]) <= 0.0

func _win(mult: float = 1.0, how: String = "destroyed") -> void:
	outcome = "won"
	if how in ["destroyed", "scuttled"]:
		booms.append({"p": them["p"], "life": 1.6, "size": 70.0})
		_fx_kill(true)
	var s = GameState.ship
	var money := float(c["salvage_mu"]) * mult
	s.credits += money
	var got := 0.0
	if not (c["salvage"] as Dictionary).is_empty():
		got = s.add_cargo(c["salvage"]["id"], float(c["salvage"]["t"]) * mult, 0.7)
	s.xp_for("Engineering", 25.0 * mult)
	_combat_xp(true)
	s.xp_for("Navigation", 15.0 * mult)
	s.xp_for("Science", 15.0 * mult)
	# after the fight the engineer patches the worst of the damage with salvaged plate
	var patch := minf(100.0 - s.hull, 8.0 + 2.0 * s.skill("Engineering"))
	if patch > 0.5:
		s.hull += patch
		_say("Engineering patches the hull: +%d%%. The crew rest and recover." % int(patch))
	_say("%s %s. Salvage: %s%s." % [c["name"], how, TelemetryExplain.mu(money), (" and %.1f t of cargo" % got) if got > 0.0 else ""])
	GameState.notify()
	_keys()

## Practice score card: what the player did, so they can try to beat it.
var st_shots := 0
var st_hits := 0
var st_out := 0.0
var st_in := 0.0
var st_t0 := 0.0
var st_end := -1.0

func _score_lines() -> Array:
	if st_end < 0.0:
		st_end = t
	var acc := 100.0 * st_hits / maxf(1.0, float(st_shots))
	var tip := "Tip: closer shots carry more energy. Get inside the full-power range."
	if acc < 50.0:
		tip = "Tip: turn until your nose points at them before you fire."
	elif st_in > st_out:
		tip = "Tip: raise shields (F) before they fire, and keep moving sideways."
	elif outcome == "won" and acc >= 75.0:
		tip = "Sharp shooting. Try a harder opponent, or fly the other ship."
	return [
		"PRACTICE %s  in %d s" % ["WON" if outcome == "won" else ("LOST" if outcome == "lost" else "OVER"), int(st_end - st_t0)],
		"Laser shots %d   hits %d   accuracy %d%%" % [st_shots, st_hits, int(acc)],
		"Energy landed %d MJ   energy taken %d MJ" % [int(st_out), int(st_in)],
		tip,
	]

## Combat experience (owner, 19 Dec): a real win teaches most, a harder foe more; practice only
## takes you as far as tier 2, and a lost fight still teaches a little.
func _combat_xp(won: bool) -> void:
	if xp_given:
		return
	xp_given = true
	var s = GameState.ship
	if GameState.ctx.get("practice", false):
		if won and float(s.track_xp["combat"]) < s.TIER_XP[1]:
			s.gain("combat", 10.0)
		return
	if won:
		s.gain("combat", 40.0 + 10.0 * foe_level)
		s.deed("wins")
	else:
		s.gain("combat", 10.0)

func _lose() -> void:
	outcome = "lost"
	Sound.play("sp_kill", 4.0)
	_combat_xp(false)
	booms.append({"p": me["p"], "life": 1.6, "size": 70.0})
	for k in 5:                                         # the ship is seen to blow apart
		booms.append({"p": Vector2(me["p"]) + Vector2.from_angle(k * 1.3) * (10.0 + 6.0 * k), "life": 0.8 + 0.25 * k, "size": 30.0 + 12.0 * k})
	shake = 1.0
	Sound.play_var("sp_boom", 2, 4.0)
	_say("Hull breached! Emergency beacon on...")
	_keys()

## Flying lesson: in Battle Practice against the target drone a coach line walks a new
## player through each control, one at a time, moving on when they have tried it.
const COACH := [
	"1. Turn the ship: hold ← or → (A or D).",
	"2. Push along the nose: hold ↑ (W). In space you keep drifting after you let go.",
	"3. Slow down: hold X to brake against your drift.",
	"4. Point your nose at the drone and press Space to fire the laser.",
	"5. Press F to raise shields. They soak up hits, then need to recharge.",
	"6. Press R to send reactor power to engines, shields or weapons.",
	"7. Now finish the drone. A closer shot hits harder.",
]
var coach := -1
var coach_t := 0.0
var coach_fired := false
var coach_head := 0.0

func _coach_step(delta: float) -> void:
	if coach < 0 or coach >= COACH.size():
		return
	var ok := false
	match coach:
		0:
			coach_t += absf(wrapf(float(me["head"]) - coach_head, -PI, PI))      # any way of turning counts
			coach_head = float(me["head"])
			ok = coach_t > 1.2
		1:
			if thrust_k > 0.9:
				coach_t += delta
			ok = coach_t > 0.7
		2:
			if Input.is_key_pressed(KEY_X):
				coach_t += delta
			ok = coach_t > 0.4
		3:
			ok = coach_fired
		4:
			ok = bool(me["up"]) or GameState.ship.shield_mj() <= 0.0
		5:
			ok = power != "balanced"
		6:
			ok = outcome != ""
	if outcome != "":
		coach = COACH.size()
	elif ok:
		coach += 1
		coach_t = 0.0
		Sound.play("click")

## Battle practice from the title screen: the other ship attacks at once, nothing is saved.
func _practice_start() -> void:
	if String(c.get("id", "")) == "drone" and not autopilot:
		coach = 0
		coach_head = float(me["head"])
	st_t0 = t
	_go_hostile()
	if not ally.is_empty():
		_say("An allied %s is flying with you." % String(ally["name"]))
	_say("BATTLE PRACTICE: %s is attacking. Nothing here is saved, so try every key." % c["name"])
	_keys()

# --- after a fight: mend, then away (owner, 23 Dec) ---------------------------------------------------
const FieldRepair = preload("res://src/sim/FieldRepair.gd")
const AWAY_S := 1.7              # the ship gathers speed and is gone
var away_t := -1.0               # -1: not leaving
var gone := false                # she has jumped: nothing of ours left to draw
var away_leave := false          # the scene ends when she is gone

func _can_mend() -> bool:
	return outcome != "" and outcome != "lost" and outcome != "prize" and not GameState.ctx.get("practice", false) and FieldRepair.can(GameState.ship)

func _mend() -> void:
	if not _can_mend():
		return
	var p: Dictionary = FieldRepair.mend(GameState.ship)
	Sound.play("zz_reward", -6.0)
	_say(FieldRepair.said(GameState.ship, p, _tier()))
	GameState.notify()
	_keys()

## CONTINUE: she speeds away and vanishes first, then the meeting is over. A second press does not wait.
func _set_off() -> void:
	if outcome == "lost" or gone or away_t >= 0.0:
		_leave()
		return
	if cc:                                                 # the boarding is over: back outside to see her go
		cc.queue_free()
		cc = null
	_depart(true)
	_keys()

func _depart(then_leave: bool) -> void:
	away_t = 0.0
	away_leave = then_leave
	kill_t = 0.0                                           # the last hit's slow motion ends as she goes
	Engine.time_scale = 1.0
	me["up"] = false

func _away_step(delta: float) -> void:
	if away_t < 0.0 or gone:
		return
	away_t += delta
	var k := clampf(away_t / AWAY_S, 0.0, 1.0)
	Sound.loop("sp_warp_loop", 0.4 + 0.6 * k, 0.8 + 1.2 * k, -4.0)
	if away_t >= AWAY_S:
		gone = true
		Sound.play("sp_warp_go", 2.0)
	if gone and away_leave:
		get_tree().create_timer(0.45).timeout.connect(func():
			if is_inside_tree() and not has_meta("off"):
				_leave())

## how far along the nose she has shot (pixels), from her place at mp
func _away_px(mp: Vector2) -> float:
	var k := clampf((away_t / AWAY_S - 0.3) / 0.7, 0.0, 1.0)
	return _away_end(mp) * k * k * k

## she vanishes before the edge of the view, wherever she is pointing
func _away_end(mp: Vector2) -> float:
	var d := Vector2.from_angle(float(me["head"]))
	var far := 330.0
	if absf(d.x) > 0.01:
		far = minf(far, ((VIEW.end.x - 24.0 if d.x > 0.0 else VIEW.position.x + 24.0) - mp.x) / d.x)
	if absf(d.y) > 0.01:
		far = minf(far, ((VIEW.end.y - 24.0 if d.y > 0.0 else VIEW.position.y + 24.0) - mp.y) / d.y)
	return maxf(50.0, far)

func _away_draw(mp: Vector2, my_px: float) -> void:
	var d := Vector2.from_angle(float(me["head"]))
	var end := mp + d * _away_end(mp)
	if gone:
		var f := clampf(1.0 - (away_t - AWAY_S) / 0.45, 0.0, 1.0)
		if f > 0.0:
			var g := lerpf(90.0, 20.0, f)
			draw_texture_rect(glow_tex, Rect2(end - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(0.8, 0.92, 1.0, f))
			draw_line(mp, end, Color(0.6, 0.85, 1.0, 0.6 * f), 2.0, true)
			draw_arc(end, 8.0 + 60.0 * (1.0 - f), 0, TAU, 48, Color(0.7, 0.9, 1.0, 0.8 * f), 1.5, true)
		return
	var k := away_t / AWAY_S
	var at := mp + d * _away_px(mp)
	var tail := at - d * my_px * 0.45
	for i in 10:                                           # the wake: long and bright once she is moving
		var a := mp.lerp(tail, float(i) / 10.0)
		draw_line(a, mp.lerp(tail, float(i + 1) / 10.0), Color(0.5, 0.8, 1.0, 0.7 * pow(float(i + 1) / 10.0, 2.0) * k), 3.0, true)
	var g := my_px * (0.5 + 1.1 * k)
	draw_texture_rect(glow_tex, Rect2(tail - Vector2(g, g) * 0.5, Vector2(g, g)), false, Color(0.55, 0.82, 1.0, 0.5 + 0.5 * k))
	if k < 0.4:                                            # the drive winding up: rings closing on her
		for i in 3:
			var q := fposmod(k * 5.0 + i / 3.0, 1.0)
			draw_arc(at, my_px * (1.7 - q), 0, TAU, 40, Color(0.7, 0.9, 1.0, 0.7 * q), 1.5, true)
	for i in range(1, 5):                                  # she smears along her own path
		var back_px := _away_px(mp) * 0.05 * i
		if back_px > 1.0:
			_draw_ship(ship_tex, at - d * back_px, float(me["head"]), Color(0.7, 0.85, 1.0, 0.28 / i), false, my_px)
	_draw_ship(ship_tex, at, float(me["head"]), Color.WHITE, false, my_px)

func _leave() -> void:
	set_meta("off", true)
	var s = GameState.ship
	if GameState.ctx.get("practice", false):
		GameState.ctx = {}
		GameState.goto("Title")
		return
	if outcome == "lost" and prisoner:
		s.location = "earth"
		s.star = "sol"
		GameState.say("The Federation has given you a skiff: small tank, small hold, no guns. Land, mine and trade close to home. Ransom for your %s: %s (at the Ship Yard)." % [String(s.HULLS[String(s.impound.get("hull_id", "scout"))]["name"]), TelemetryExplain.mu(float(s.impound.get("ransom", 0.0)))])
		GameState.goto("StarportDeck")
		return
	if outcome == "lost":
		s.rescue_tow()
		s.hull = 20.0
		GameState.say("Towed back to Earth for repairs. The tow has been charged.")
		GameState.goto("StarportDeck")
		return
	if outcome == "won" and GameState.ctx.get("ending", "") == "breakthrough":
		GameState.ctx = {"ending": "breakthrough"}
		GameState.goto("Ending")
		return
	if outcome == "won" and c.get("race", "") == "vaurak" and GameState.ctx.get("contact_key", "") == "gate":
		GameState.story.stand("vaurak", 25.0)      # the Clan respects strength
		GameState.say("The Clan respects a winner. The gate is open to you.")
	elif outcome in ["parted", "left"] and GameState.ctx.get("contact_key", "") == "gate":
		GameState.story.stand("vaurak", 20.0)
	GameState.ctx["after_fight"] = true                # the next screen says where you are
	if GameState.ship.star != "sol":
		GameState.goto("StarMap")
		return
	var met: Array = GameState.ctx.get("met", [])
	met.append(GameState.ctx.get("contact_key", ""))
	GameState.ctx["met"] = met
	GameState.goto("SpaceFlight")

# --- simulation ------------------------------------------------------------

# --- antigravity hold (hold Shift): the cargo weighs nothing while the charge lasts ---
var grav_mj := -1.0          # stored charge, MJ (starts full)
var grav_on := false
var grav_said := false
var grav_lock := false      # after running dry: let go of Shift before it starts again

## how much more push and turn it gives right now: total mass ÷ (total − cargo), or 1 when off
func _grav_x() -> float:
	return GameState.ship.grav_boost_x() if grav_on else 1.0

func _grav_step(delta: float) -> void:
	var s = GameState.ship
	var cap: float = s.grav_store_mj()
	if cap <= 0.0:
		grav_on = false
		if " ".join(OS.get_cmdline_user_args()).contains("--handlingdemo=") and t >= 2.9 and t - delta < 2.9:
			print("AT 2.9 s: speed %.0f m/s, no drive" % Vector2(me["v"]).length())
		return
	if grav_mj < 0.0:
		grav_mj = cap
	var held: bool = Input.is_key_pressed(KEY_SHIFT) or chase_mode == "full" or ("--handlingdemo=grav" in " ".join(OS.get_cmdline_user_args()) and t > 0.5 and t < 3.5)
	if " ".join(OS.get_cmdline_user_args()).contains("--handlingdemo=") and t >= 2.9 and t - delta < 2.9:
		print("AT 2.9 s: speed %.0f m/s, drive charge %.0f MJ" % [Vector2(me["v"]).length(), grav_mj])
	var want: bool = outcome == "" and my_dead_t <= 0.0 and _sys_ok("engines") and held
	if not want:
		grav_lock = false
	if want and grav_mj > 0.0 and not grav_lock:
		if not grav_said:
			grav_said = true
			var m: float = s.total_mass_t()
			var c: float = s.cargo_mass_t()
			if c < 0.05:
				_say("Antigravity hold on, but the hold is empty: no mass to take away, so no boost. It pays when you carry cargo.")
			else:
				_say("Antigravity hold: the %.1f t of cargo weighs nothing. Mass %d t → %d t, so %.2f× push and turn. %d MJ ÷ %d MW = %d s." % [c, int(m), int(m - c), s.grav_boost_x(), int(cap), int(s.grav_drain_mw()), int(s.grav_seconds())])
		grav_on = true
		grav_mj = maxf(0.0, grav_mj - s.grav_drain_mw() * delta)
		if grav_mj <= 0.0:
			grav_on = false
			grav_lock = true
			_say("Antigravity hold empty: recharging at %.1f MW." % s.grav_recharge_mw())
	else:
		grav_on = false
		grav_mj = minf(cap, grav_mj + s.grav_recharge_mw() * delta)

func _my_acc() -> float:
	# tactical thrusters: the landing engine's push spread over the whole ship
	# a = F ÷ m: the thrusters' force over everything on board (hull, armour, fuel, cargo)
	return float(GameState.ship.combat_handling(float(POWER[power]["eng"]))["acc"]) * (1.0 if _sys_ok("engines") else 0.5) * _grav_x()

func _my_turn() -> float:
	# a heavier ship has more moment of inertia, so the same thrusters spin it slower
	# a skilled Navigator times the thruster pulses better: 3°/s per level above 1
	return maxf(75.0, float(GameState.ship.combat_handling()["turn"])) * _grav_x()

func _tier() -> String:
	var d := String(GameState.story.difficulty)
	return d if d in ["support", "core", "stretch"] else "core"

func _my_rcs() -> int:
	# combat thrusters are the RCS: small side jets that damp a spin
	return GameState.ship.fitted_class("thruster")

func _my_steer(want_w: float, throttle: float, delta: float, along := Vector2.ZERO) -> void:
	# the two engines: the flight computer splits them to reach the wanted spin rate.
	# along: push only as much as the nose (once turned) points that way, times throttle
	# Direct steering (owner, 26 Dec, after Star Control): the nose turns at the wanted rate at once and
	# stops when you let go: no spin to build up or cancel. The engine split is still worked out, for the flames.
	var wmax := deg_to_rad(_my_turn())
	TwinEngine.step(eng_me, want_w, throttle, wmax, _my_rcs(), _tier(), delta)
	var w := clampf(want_w, -wmax, wmax)
	eng_me["w"] = w
	# A turn is only a turn (owner, 28 Dec, after Star Control): the ship swings smoothly about its middle,
	# any angle, at full rate at once, and stops the moment you let go. Turning moves her nowhere.
	me["head"] = float(me["head"]) + w * delta
	var fwd := Vector2.from_angle(float(me["head"]))
	var push := clampf(throttle, 0.0, 1.0)
	if along != Vector2.ZERO:
		push = maxf(0.0, fwd.dot(along.normalized())) * throttle
	eng_me["push"] = push
	thrust_k = push
	me["v"] += fwd * _my_acc() * thrust_k * delta
	var right := fwd.rotated(PI / 2.0)
	TwinEngine.side_pods(eng_me, Vector2(me["v"]).dot(right), _my_acc(), _tier(), delta)     # the side pods still puff
	# Grip: while the engines burn, the sideways slide bleeds into the way the nose points, so the
	# ship goes where you steer it instead of skating on (the speed itself is kept).
	if thrust_k > 0.0:
		var v: Vector2 = me["v"]
		var sp := v.length()
		var vf := v.dot(fwd)
		var vs := v.dot(right) * exp(-GRIP * thrust_k * delta)
		var nv := fwd * vf + right * vs
		if vf > 0.0 and nv.length() > 0.01:
			nv = nv.normalized() * sp
		me["v"] = nv

func _my_face(dir_angle: float) -> float:
	# the spin rate that turns the nose to dir_angle and stops there
	return TwinEngine.want_rate(wrapf(dir_angle - float(me["head"]), -PI, PI), deg_to_rad(_my_turn()), _tier())

func _their_steer(face: float, rate_dps: float, throttle: float, delta: float) -> void:
	# the enemy flies by the same rule: two engines, a flight computer, its crew's RCS
	var wm := deg_to_rad(rate_dps)
	# their crews fly by the AI's tuned turn rate: the heading follows the wanted face exactly
	# at that rate, and the same twin-engine rule decides which engine and side pod burn for it
	var before := float(them["head"])
	them["head"] = _turn_to(before, face, wm * delta)
	TwinEngine.step(eng_them, wrapf(float(them["head"]) - before, -PI, PI) / maxf(delta, 0.001), throttle, wm, 1, "core", delta)
	TwinEngine.side_pods(eng_them, 0.0, 1.0, "core", delta)        # their side pods puff as they turn

func _engine_r_m() -> float:
	# how far each engine sits from the centre line (m): the pod's place on the sprite times the ship's width
	var h_m := 48.0 * float(GameState.ship.hull_spec()["size"])        # Sizes.SHIP_M
	return pods_me.x * h_m * ship_tex.get_width() / ship_tex.get_height()

func _engines_card() -> void:
	# the twin engines, worked by tier with this moment's numbers
	var s = GameState.ship
	var tier := _tier()
	var wm := deg_to_rad(_my_turn())
	var n := TwinEngine.numbers(eng_me, float(s.combat_handling()["force_kn"]), _engine_r_m(), wm, tier)
	var lines := [
		"Your two main engines sit either side of the tail, %d m from the middle." % int(round(n["r"])),
		"Both at full: the pushes match and the ship goes straight ahead.",
		"Turn left: the right engine pushes harder. It pushes the tail left, so the nose swings left.",
		"Turn right: the left engine pushes harder, and the nose swings right.",
		"Let go: the other engine fires for a moment to stop the spin.",
		"The round side thrusters stop the spin and stop you sliding sideways: the right thruster pushes us left.",
	]
	var eq := "the stronger engine swings the nose away from it"
	if tier != "support":
		eq = "τ = (F_L − F_R) × r      α = τ ÷ I"
		lines = [
			"Two engines, each %d m from the centre line (r). Torque τ = (F_L − F_R) × r." % int(round(n["r"])),
			"Now: F_L = %d kN, F_R = %d kN → τ = (%d − %d) × %.1f = %d kN·m." % [int(n["fl"]), int(n["fr"]), int(n["fl"]), int(n["fr"]), n["r"], int(n["tau"])],
			"Moment of inertia I ≈ %d t·m²: grows with mass × size², so a heavy, long ship turns slowly." % int(n["I"]),
			"α = τ ÷ I = %d ÷ %d = %.2f rad/s² (%d °/s²). Spinning at %d °/s now." % [int(n["tau"]), int(n["I"]), n["alpha"], int(rad_to_deg(n["alpha"])), int(rad_to_deg(n["w"]))],
			"(+ is a turn to the right: the left engine pushing harder.)",
			"Side thrusters: a = F ÷ m = %d kN ÷ %d t = %.1f m/s² sideways. They supply the damping: they ease off a slide and stop a spin." % [int(TwinEngine.side_acc(_my_acc()) * s.total_mass_t()), int(s.total_mass_t()), TwinEngine.side_acc(_my_acc())],
		]
	if tier == "stretch":
		var d := TwinEngine.damping(_my_rcs(), tier)
		lines.append("Spin-down: with no uneven push the spin decays as dω/dt = −%.1f × ω (RCS class %d). Without RCS the other engine must stop it." % [d, _my_rcs()])
		lines.append("Momentum: sideways speed stays until a side thruster cancels it; they take %d%% of it off each second, at most %.1f m/s²." % [int(float(TwinEngine.SIDE_K[tier]) * 100.0), TwinEngine.side_acc(_my_acc())])
		lines.append("Drift: a hard turn from rest also pushes along the nose at %d%% of a full burn, so hard turns carry you forward." % int(TwinEngine.DRIFT_K * 50.0))
	TelemetryExplain.show_custom("Twin engines", eq, lines)

func _my_full_m() -> float:
	# a skilled Science officer keeps the beam on one spot: 12 m more full-power range per level above 1
	return LASER_FULL_M + 80.0 + GameState.ship.laser_full_bonus_m() + 12.0 * (GameState.ship.skill("Science") - 1)

## shortest way from a to b across the wrap-round arena
func _rel(a: Vector2, b: Vector2) -> Vector2:
	var d := b - a
	return Vector2(wrapf(d.x, -ARENA * 0.5, ARENA * 0.5), wrapf(d.y, -ARENA * 0.5, ARENA * 0.5))

func _wrap(p: Vector2) -> Vector2:
	return Vector2(wrapf(p.x, -ARENA * 0.5, ARENA * 0.5), wrapf(p.y, -ARENA * 0.5, ARENA * 0.5))

func _gravity(p: Vector2) -> Vector2:
	if not has_planet:
		return Vector2.ZERO
	var r := maxf(p.length(), PLANET_R)
	# the pull is only felt near the world (owner, 26 Dec): it fades out between 4 and 6 planet radii
	var near := clampf((PLANET_R * 6.0 - r) / (PLANET_R * 2.0), 0.0, 1.0)
	return -p.normalized() * planet_g * PLANET_R * PLANET_R / (r * r) * near

## ships bounce off the world and off rocks, and take damage
func _bumps(delta: float) -> void:
	bump_cd -= delta
	for rk in rocks:
		rk["p"] = _wrap(rk["p"] + rk["v"] * delta)
		rk["a"] = float(rk["a"]) + float(rk["spin"]) * delta
	for who in [me, them]:
		var p: Vector2 = who["p"]
		var hit := ""
		var n := Vector2.ZERO
		var dmg := 0.0
		if has_planet and p.length() < PLANET_R + 18.0:
			n = p.normalized()
			who["p"] = n * (PLANET_R + 18.0)
			hit = "the planet"
			dmg = minf(8.0, 3.0 + (who["v"] as Vector2).length() * 0.04)
		else:
			for rk in rocks:
				var d := _rel(rk["p"], p)
				if d.length() < float(rk["r"]) + 14.0:
					n = d.normalized()
					who["p"] = _wrap(rk["p"] + n * (float(rk["r"]) + 14.0))
					hit = "a rock"
					dmg = 1.0 + float(rk["r"]) * 0.05
					rk["v"] = (rk["v"] as Vector2) - n * 20.0
					break
		if hit == "":
			continue
		var v: Vector2 = who["v"]
		if v.dot(n) < 0.0:
			# the bounce takes the speed into the surface; the sideways part mostly survives, so a ship
			# pressed on the planet can still slide round it and build up orbit speed (v² / r ≥ g)
			var vn: Vector2 = v.dot(n) * n
			# (resting on the surface is not an impact: only a real knock, over 15 m/s, scrubs speed)
			who["v"] = (v - vn) * (0.9 if vn.length() > 15.0 else 1.0) + n * maxf(vn.length() * 0.6, 25.0 if hit == "the planet" else 0.0)
			# (off the planet you always bounce clear at 25 m/s or more: nobody rests on the surface)
		if outcome != "" or bump_cd > 0.0:
			continue
		bump_cd = 0.6
		booms.append({"p": who["p"] - n * 10.0, "life": 0.4, "size": 18.0})
		if who == me:
			_hit_me(dmg, "You hit %s" % hit)
		else:
			_hit_them(dmg, "They hit %s" % hit)

## ships that touch collide (plan §1): a 2-D elastic collision; both take ½ μ v² of damage
const Collide = preload("res://src/sim/Collide.gd")
const SpecialMovesS = preload("res://src/scenes/SpecialMoves.gd")
const Specials = preload("res://src/sim/Specials.gd")
var spm                          # the race special (tell → lock → active → recover), SpecialMoves.gd
var hitstop_t := 0.0             # Rain Hollow hit feel: each resolved hit freezes the fight Specials.HITSTOP_S
const StarChartS = preload("res://src/sim/StarChart.gd")
var crash_cd := 0.0
var crash_card_shown := false

func _my_radius_m() -> float:
	return 30.0 / PX_PER_M * 0.35 * float(GameState.ship.hull_spec()["size"])

func _their_radius_m() -> float:
	return them_h / PX_PER_M * 0.35

## Shields come back once a fight (owner, 26 Dec), ours and theirs alike: knocked flat the first time they
## recharge; knocked flat a second time the generator is burnt out until the fight is over.
const SHIELD_BREAKS := 2
func _shield_breaks() -> void:
	if outcome != "":
		return
	for who in [me, them]:
		var cap: float = GameState.ship.shield_mj() if who == me else float(c["shield_mj"])
		if cap <= 0.0:
			continue
		var n := int(who.get("breaks", 0))
		if n >= SHIELD_BREAKS:
			who["up"] = false
			who["shield"] = 0.0
			continue
		var flat: bool = bool(who["up"]) and float(who["shield"]) <= 0.01
		if flat and not bool(who.get("flat", false)):
			n += 1
			who["breaks"] = n
			if n >= SHIELD_BREAKS:
				who["up"] = false
				who["shield"] = 0.0
				Sound.play("sp_shield_down", -3.0)
				_say("Our shields are burnt out for the rest of this fight!" if who == me else "Their shields are burnt out: they will not come back this fight. Hit the hull!")
				_keys()
			else:
				_say("Our shields are down! They can recharge once more this fight." if who == me else "Their shields are down! They can recharge once: keep hitting to stop them.")
		who["flat"] = flat

## both ships break off after a clash (or a stand-off at close range) and extend before the next pass
func _break_off(why: String) -> void:
	disengage_t = 1.8
	pilot_extend = true
	var big: bool = StarChartS.class_of(String(c.get("id", ""))) == "battleship" or float(c.get("mass_t", 0.0)) > 500.0
	pilot_extend_r = (900.0 if big else 650.0) + rng.randf_range(0.0, 150.0)
	their_extend_r = (900.0 if big else 600.0) + rng.randf_range(0.0, 150.0)
	near_t = 0.0
	passes += 1
	if why == "stalemate" and t - float(get_meta("brk_said", -10.0)) > 10.0:
		set_meta("brk_said", t)
		_say("Too close to fight well: both ships break off to come round for another pass.")

func _ship_collide(delta: float) -> void:
	crash_cd = maxf(0.0, crash_cd - delta)
	disengage_t = maxf(0.0, disengage_t - delta)
	# anti-stalemate: staying inside 1.5 hull lengths for 3 s forces a break-off
	if outcome == "" and cc == null and hostile:
		var len_m := 2.0 * maxf(_my_radius_m(), _their_radius_m())
		if _rel(me["p"], them["p"]).length() < 1.5 * len_m and not dead and grab_t < 0.0:
			near_t += delta
			max_close_s = maxf(max_close_s, near_t)
			if near_t > 3.0:
				_break_off("stalemate")
		else:
			near_t = 0.0
	if outcome != "" or cc != null:
		return
	var rel: Vector2 = _rel(me["p"], them["p"])
	var touch := _my_radius_m() + _their_radius_m()
	if rel.length() >= touch or rel.length() < 0.01:
		return
	var n := rel.normalized()
	var m1: float = GameState.ship.total_mass_t()
	var m2: float = float(c["mass_t"])
	var res: Dictionary = Collide.elastic(m1, me["v"], m2, them["v"], n)
	# push them apart to just touching, so one crash is one crash
	var gap := touch - rel.length()
	me["p"] = _wrap(Vector2(me["p"]) - n * gap * m2 / (m1 + m2))
	them["p"] = _wrap(Vector2(them["p"]) + n * gap * m1 / (m1 + m2))
	if ram_state == "dash" and float(res["vn"]) > 0.0:
		_ram_hit(float(res["e_mj"]))
		return
	if float(res["vn"]) <= 0.0 or crash_cd > 0.0 or disengage_t > 0.0:
		return
	if "--crashlog" in OS.get_cmdline_user_args():
		print("CRASH t %.1f vn %.0f my_v %s their_v %s pd %.0f/%.0f evade %.1f jink %.1f ext %s dstate %s ex_r %.0f slow? %s" % [t, float(res["vn"]), str(Vector2(me["v"]).round()), str(Vector2(them["v"]).round()), Vector2(me["p"]).length(), Vector2(them["p"]).length(), t - pilot_evade_t, jink_t, pilot_extend, dstate, their_extend_r, Vector2(them["v"]).length() < 50.0])
	res = Collide.elastic(m1, me["v"], m2, them["v"], n, RESTITUTION)
	crash_cd = 0.5
	_break_off("clash")
	me["v"] = res["v1"]
	them["v"] = res["v2"]
	var e: float = res["e_mj"]
	booms.append({"p": Vector2(me["p"]) + n * _my_radius_m(), "life": 0.7, "size": 30.0 + e * 0.5})
	shake = maxf(shake, clampf(e / 40.0, 0.3, 1.0))
	Sound.play_var("sp_boom", 2, 1.0)
	Sound.play_var("sp_hull", 3, 3.0)
	_first_shot("me" if Vector2(me["v"]).length() > Vector2(them["v"]).length() else "them")
	# both ships take the same energy; shields soak first and are mostly wiped out
	var mine: Dictionary = Collide.soak(float(me["shield"]) if me["up"] else 0.0, e)
	var theirs: Dictionary = Collide.soak(float(them["shield"]) if them["up"] else 0.0, e)
	if me["up"]:
		me["shield"] = mine["shield_left"]
	if them["up"]:
		them["shield"] = theirs["shield_left"]
	# a crash is a knock, not a kill (owner, 26 Dec): the frames crumple and take the rest
	mine["hull_mj"] = minf(float(mine["hull_mj"]), CRASH_CAP * GameState.ship.hull_mj())
	theirs["hull_mj"] = minf(float(theirs["hull_mj"]), CRASH_CAP * float(c["hull_mj"]))
	GameState.ship.damage_mj(float(mine["hull_mj"]))
	them["hull"] = float(them["hull"]) - float(theirs["hull_mj"])
	_fx_impact(me, them["p"], float(mine["soak"]), float(mine["hull_mj"]), _my_radius_m())
	_fx_impact(them, me["p"], float(theirs["soak"]), float(theirs["hull_mj"]), _their_radius_m())
	_fx_number(me, e, float(mine["soak"]))
	_fx_number(them, e, float(theirs["soak"]))
	_say(_crash_line(m1, m2, float(res["vn"]), float(res["mu"]), e, res) + (" The crumple frames soak most of it: no crash costs more than a tenth of a hull." if e > CRASH_CAP * GameState.ship.hull_mj() else ""))
	if not crash_card_shown and not autopilot and not "--smoke" in OS.get_cmdline_user_args():
		crash_card_shown = true
		TelemetryExplain.show_custom("Collision", "momentum and energy", [
			"Two ships touched. In space nothing slows a crash: both bounce off, and the lighter one is thrown further.",
			"Momentum is conserved: m1 v1 + m2 v2 is the same before and after (%d t and %d t here)." % [int(m1), int(m2)],
			"Both ships take E = ½ μ v², with μ = m1 m2 ÷ (m1 + m2) = %.0f t and v = %.0f m/s: %.1f MJ each. Ramming hurts you as much as them." % [float(res["mu"]), float(res["vn"]), e]])
	GameState.notify()
	if GameState.ship.hull <= 0.0 and outcome == "":
		if not _my_hull_zero():
			_lose()
	elif float(them["hull"]) <= 0.0 and outcome == "":
		_hull_zero()

## the crash explained at the player's tier: Support in words, Core with momentum, Stretch with energy
func _crash_line(m1: float, m2: float, vn: float, mu: float, e: float, res: Dictionary) -> String:
	match String(GameState.story.difficulty):
		"support":
			return "CRASH at %d m/s! Both ships took %.0f MJ. The lighter ship bounced further. Ramming hurts you too." % [int(vn), e]
		"stretch":
			return "CRASH: v = %.0f m/s along the line of centres, μ = %.0f × %.0f ÷ %.0f = %.0f t, E = ½ μ v² = %.1f MJ each. New speeds %.0f and %.0f m/s." % [vn, m1, m2, m1 + m2, mu, e, Vector2(res["v1"]).length(), Vector2(res["v2"]).length()]
	return "CRASH at %.0f m/s: momentum m1v1 + m2v2 is conserved (%d t and %d t), and both ships take E = ½ μ v² = %.1f MJ." % [vn, int(m1), int(m2), e]

static func _turn_to(a: float, b: float, step: float) -> float:
	return a + clampf(wrapf(b - a, -PI, PI), -step, step)

func _input(event: InputEvent) -> void:
	if cc != null or talk != null or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_TAB, KEY_I:
			_toggle_sheet()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			if sheet_open:
				_toggle_sheet()
				get_viewport().set_input_as_handled()
		KEY_P, KEY_M:                                       # (M is Start on a controller)
			if outcome == "" and plan_box == null:
				paused = not paused
				if helps_box and is_instance_valid(helps_box):
					helps_box.visible = paused
				_say("Paused — P to carry on. The [?] cards explain each system." if paused else "Carry on.")
				get_viewport().set_input_as_handled()
		KEY_V:                                              # (Select on a controller)
			_board_plan()
		KEY_Q:
			_fire_missile()
		KEY_SPACE:
			if GameState.ship.slot_group(0) == "missile":
				_fire_missile(0)
		KEY_E:
			if GameState.ship.slot_group(1) == "missile":
				_fire_missile(1)
		KEY_B:
			_board_plan()
		KEY_R:
			_cycle_power()
		KEY_F:
			if GameState.ship.shield_mj() > 0.0 and outcome == "":
				_toggle_shields()

## the outcome the buttons were last drawn for
var keys_outcome := ""

## a recording (-- --awaydemo): a fight just won with a torn hull, mended from the hold, then away
func _away_demo() -> void:
	var step := int(get_meta("ad", 0))
	if step == 0 and t > 1.0:
		set_meta("ad", 1)
		GameState.ship.hull = 45.0
		GameState.ship.add_cargo("nickel_iron", 6.0, 0.8)
		_go_hostile()
		_win()
	elif step == 1 and t > 2.6:
		set_meta("ad", 2)
		_mend()
	elif step == 2 and t > 4.4:
		set_meta("ad", 3)
		_set_off()

func _process(delta: float) -> void:
	_away_step(delta)
	if "--awaydemo" in OS.get_cmdline_user_args():
		_away_demo()
	if outcome != keys_outcome and cc == null:
		keys_outcome = outcome
		_keys()                              # however the meeting ended, CONTINUE must appear (22 Dec audit)
	if cc:
		info.text = ""
		cc_t += delta
		if "--fightdemo" in OS.get_cmdline_user_args() and (outcome != "" or cc_t > 150.0):
			end_t += delta
			if end_t > 4.0:
				print("FIGHT ", outcome, " hull ", int(GameState.ship.hull), " their hull ", int(them["hull"]), " log ", log_lines, " cc ", cc.log_lines)
				get_tree().quit()
		if autopilot:
			if outcome != "":
				_auto(delta)
			elif cc_t > 400.0:
				print("AUTO close combat stalled: their crew %d, hull %d" % [cc._alive(1), int(them["hull"])])
				outcome = "fled"
		queue_redraw()
		return
	if wait_t > 0.0:
		wait_t -= delta
		if wait_t <= 0.0:
			var k := wait_kind
			wait_kind = ""
			if k == "scan": _scan_result()
			elif k == "hail": _hail_answer()
		queue_redraw()
		return
	if talk and "--fightdemo" in OS.get_cmdline_user_args():
		demo_talk_t += delta                 # the recorded demo answers the hail by itself
		if demo_talk_t > 2.5:
			demo_talk_t = 0.0
			talk._close()
			_hail("friendly")
	if paused or talk:
		queue_redraw()
		return
	if hitstop_t > 0.0:
		hitstop_t -= delta                 # the hit lands: a heartbeat of stillness, then on
		queue_redraw()
		return
	delta *= PACE
	sim_dt = delta
	# the last battle turns on the counter-pulse, so the signal is put in front of you rather than behind HAIL
	if not pulse_offered and t > 1.5 and GameState.ctx.get("ending", "") == "breakthrough" and outcome == "" and not hostile:
		pulse_offered = true
		if not "--flagshiptest=" in " ".join(OS.get_cmdline_user_args()):
			_say("Comms: we know the Swarm's rhythm. TUNE THE SIGNAL and the counter-pulse will stall her.")
			_open_talk()
			return
	if hail_in > 0.0:
		hail_in -= delta
		if hail_in <= 0.0 and outcome == "" and not hostile:
			_say("Comms: INCOMING HAIL!")
			_open_talk()
	if silent and not hostile and outcome == "" and (t > 7.0 or _rel(me["p"], them["p"]).length() < 330.0):
		_say("Sensors: their shields are up and weapons charging — they are attacking!")
		_go_hostile()
	t += delta
	if hostile and outcome == "":
		hostile_t += delta
	var s = GameState.ship
	if "--closedemo" in OS.get_cmdline_user_args() and cc == null and t > 0.5 and outcome == "":
		_go_hostile()
		_start_close()
	if chase_mode != "":
		_chase_demo(delta)
	elif " ".join(OS.get_cmdline_user_args()).contains("--handlingdemo="):
		_handling_demo()
	elif "--fightdemo" in OS.get_cmdline_user_args():
		_demo()
	elif autopilot:
		_auto(delta)
	thrust_k = 0.0
	eng_me["L"] = 0.0                       # the engines show nothing unless steering lights them
	eng_me["R"] = 0.0
	eng_me["SL"] = 0.0
	eng_me["SR"] = 0.0
	var fwd := Vector2.from_angle(float(me["head"]))
	if my_dead_t > 0.0 and outcome == "":
		my_dead_t -= delta                     # reactor down: no engines, no guns
	elif outcome == "" and demo_dir != Vector2.ZERO:
		# the test pilots steer by a wanted direction: turn to it, push along the nose
		var dir := demo_dir.normalized()
		# (a dodge, a crash sidestep or a close fight wins over the planet: up close it is the other ship that matters)
		if autopilot and has_planet and t - pilot_evade_t > 0.2 and _rel(me["p"], them["p"]).length() > 400.0:
			dir = _round_planet(Vector2(me["p"]), dir, _rel(me["p"], them["p"]))
		_my_steer(_my_face(dir.angle()), demo_throttle, delta, dir)
		fwd = Vector2.from_angle(float(me["head"]))
	elif outcome == "":
		# Star Control controls: left/right turn the ship, up pushes along the nose
		# left/right ask the flight computer for a spin; it splits the two engines to get it
		var turn := 0.0
		var js: Vector2 = Pad.stick()                    # a controller's stick turns as hard as it is pushed
		var stick_on := js != Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or (Input.is_key_pressed(KEY_LEFT) and not stick_on): turn -= 1.0
		if Input.is_key_pressed(KEY_D) or (Input.is_key_pressed(KEY_RIGHT) and not stick_on): turn += 1.0
		if stick_on and turn == 0.0:
			turn = signf(js.x) * js.x * js.x if absf(js.x) > 0.12 else 0.0       # (gentle near the middle, for aiming)
		turn_now = turn                                  # no easing: full rate at once, and it stops at once
		turn = turn_now
		var want_w := turn * deg_to_rad(_my_turn())
		var throttle := 0.0
		var along := Vector2.ZERO
		# modern touch controls: push the stick the way you want to go; the engines split to
		# turn the nose there and burn harder the further you push, once the nose is round
		var ts: Vector2 = TouchPad.stick_vector()
		if ts != Vector2.ZERO:
			want_w = _my_face(ts.angle())
			if not TouchPad.held("thrust"):
				throttle = ts.length()
				along = ts
		if Input.is_key_pressed(KEY_W) or (Input.is_key_pressed(KEY_UP) and (not stick_on or js.y < -absf(js.x))) or TouchPad.held("thrust"):
			throttle = 1.0
			along = Vector2.ZERO
		_my_steer(want_w, throttle, delta, along)
		fwd = Vector2.from_angle(float(me["head"]))
		retro_on = false
		if throttle <= 0.0 and (Input.is_key_pressed(KEY_S) or (Input.is_key_pressed(KEY_DOWN) and (not stick_on or js.y > absf(js.x)))):
			retro_on = true                                  # reverse thrusters in the nose: weaker
			thrust_k = maxf(thrust_k, 0.4)
			me["v"] -= fwd * _my_acc() * 0.4 * delta
		if Input.is_key_pressed(KEY_X) and me["v"].length() > 1.0:
			me["v"] -= me["v"].normalized() * minf(me["v"].length(), _my_acc() * 0.6 * delta)
		_player_drift(delta)
		if Input.is_key_pressed(KEY_SPACE) and s.slot_group(0) in ["laser", "cannon"]:
			_fire_slot(0)                                   # hold Space: hardpoint 1
		if Input.is_key_pressed(KEY_E) and s.slot_group(1) in ["laser", "cannon"]:
			_fire_slot(1)                                   # hold E: hardpoint 2
		# hold G to warp out
		if Input.is_key_pressed(KEY_G):
			if warp_t <= 0.0:
				_say("Warp drive charging — hold G for %d s." % int(WARP_S))
			warp_t += delta
			Sound.loop("sp_warp_loop", 0.3 + 0.7 * warp_t / WARP_S, 0.7 + 0.9 * warp_t / WARP_S, -4.0)
			if warp_t >= WARP_S:
				s.fuel_t = maxf(0.0, s.fuel_t - 0.5)
				outcome = "fled" if hostile else "parted"
				_depart(false)
				_say("Warp jump! You are clear of them.")
				warp_t = 0.0
				_keys()
		elif warp_t > 0.0:
			warp_t = 0.0
			_say("Warp cancelled.")
	_grav_step(delta)
	if "--rangelog" in OS.get_cmdline_user_args() and hostile and outcome == "":
		var rl: Vector2 = _rel(me["p"], them["p"])
		print("RL %.0f %.3f %.0f %.2f" % [rl.length(), absf(angle_difference(float(me["head"]), rl.angle())), Vector2(me["v"]).length(), thrust_k])
	# your engines: a low idle, a roar with the throttle, and a softer push when they only turn you
	if my_dead_t <= 0.0 and outcome != "lost":
		var eng_k := clampf(maxf(thrust_k, 0.5 * maxf(float(eng_me["L"]), float(eng_me["R"]))), 0.0, 1.0)
		Sound.loop("sp_engine_loop", 0.16 + 0.84 * eng_k, 0.8 + 0.35 * eng_k, -2.0)
	thrusting = thrust_k > 0.0           # pushing along the nose (a steering burn alone does not count)
	# the world in the middle pulls on everything; above top speed only after a slingshot
	me["v"] += _gravity(me["p"]) * delta
	var sp: float = me["v"].length()
	var top: float = (TOP_SPEED + float(GameState.ship.combat_top_bonus())) * (1.0 + (float(POWER[power]["eng"]) - 1.0) * 0.5)
	top *= 1.0 + 0.5 * (_grav_x() - 1.0)                      # lighter, she can outrun her usual limit too
	top += 170.0 * clampf((_rel(me["p"], them["p"]).length() - 700.0) / 600.0, 0.0, 1.0)      # the run-in: main engines until the ships are close
	# slingshot: close to the planet its pull may carry you past top speed; afterwards you slow gently
	var pd: float = (me["p"] as Vector2).length()
	if has_planet and pd < PLANET_R * 4.0:
		sling_said = sling_said and sp > top
	elif sp > top:
		if has_planet and not sling_said and sp > top + 15.0 and pd < PLANET_R * 7.0:
			sling_said = true
			_say("Slingshot! The planet's pull flung you out at %d m/s, %d over top speed. Its gravity, %.0f m/s² at the surface, falls off as 1/r²." % [int(sp), int(sp - top), planet_g])
		me["v"] = (me["v"] as Vector2).limit_length(maxf(top, sp - (40.0 if thrusting else 12.0) * delta))
	me["p"] = _wrap(me["p"] + me["v"] * delta)
	_bumps(delta)
	_ship_collide(delta)
	my_top_now = top
	for ck in ["cd", "cd2", "mcd", "mcd2"]:
		me[ck] = maxf(0.0, float(me.get(ck, 0.0)) - delta)
	_shield_breaks()
	if me["up"]:
		me["shield"] = minf(s.shield_mj(), float(me["shield"]) + s.shield_mw() * float(POWER[power]["shd"]) * (1.0 if _sys_ok("shields") else 0.0) * delta)
	if them["up"]:
		if t - their_hit_t > SHIELD_REST_S:              # shields only recharge once the hits stop, and at half the old rate
			them["shield"] = minf(float(c["shield_mj"]), float(them["shield"]) + float(c["shield_mw"]) * 0.5 * delta)
	_their_ai(delta)
	if spm:
		spm.step(delta)
	_missiles_step(delta)
	_bolts_step(delta)
	_sys_step(delta)
	_coach_step(delta)
	_ally_step(delta)
	if helps_box and is_instance_valid(helps_box):
		helps_box.visible = false                               # the cards show only while paused
	for bm in beams:
		bm["life"] = float(bm["life"]) - delta
	beams = beams.filter(func(x): return float(x["life"]) > 0.0)
	for bo in booms:
		bo["life"] = float(bo["life"]) - delta
	booms = booms.filter(func(x): return float(x["life"]) > 0.0)
	_fx_step(delta)
	_runes_step(delta)
	var r: float = _rel(me["p"], them["p"]).length()
	if outcome == "" and not hostile and r > FLEE_M:
		outcome = "parted"
		_say("Contact broken at %d m. %s" % [int(r), "You got away." if hostile else "You go your separate ways."])
		_keys()
	_boarding_step(delta, r)
	_still_step(delta, r)
	info.text = _readout(r)
	queue_redraw()

## Will the two hulls touch soon enough that this ship must sidestep now? `to` points at the
## other ship, `rv` is its velocity relative to us. The closest approach of a straight-line pass
## (t = −to·rv ÷ |rv|², miss = |to + rv t|) must clear the hulls; the warning is the time this ship
## needs to swing its nose 90° and push sideways by one hull width (s = ½at², so t = √(2s ÷ a)).
func _crash_coming(to: Vector2, rv: Vector2, touch: float, turn_dps: float, acc: float) -> bool:
	var rv2 := rv.length_squared()
	if rv2 < 25.0:
		return false
	var tca := -to.dot(rv) / rv2
	if tca <= 0.0:
		return false                                   # already opening
	var miss := (to + rv * tca).length()
	if miss > touch * 1.6:
		return false                                   # a clear pass: no swerve needed
	var need := 90.0 / maxf(30.0, turn_dps) + sqrt(2.0 * touch / maxf(1.0, acc)) + 0.3
	return tca < clampf(need, 1.0, 3.0)

## A still ship is an easy target (owner, 20 Dec). If you sit nearly still within their reach,
## a hint comes after DRIFT_HINT_S; after DRIFT_S the station-keeping thrusters ease you sideways,
## across their line of fire, until you are moving again. Holding X (brake) keeps you still on purpose.
const DRIFT_HINT_S := 1.5
const DRIFT_S := 2.5
const DRIFT_ACC := 15.0           # m/s²: a gentle nudge, about a quarter of your main push
var player_still_t := 0.0
var drift_hint_t := -99.0
var drifting := false
func _player_drift(delta: float) -> void:
	var to: Vector2 = _rel(me["p"], them["p"])
	var v: Vector2 = me["v"]
	var slow_v := STILL_K * my_top_now
	if not hostile or outcome != "" or to.length() > STILL_RANGE_M or my_dead_t > 0.0 or v.length() > slow_v * (1.6 if drifting else 1.0):
		player_still_t = 0.0
		drifting = false
		return
	player_still_t += delta
	if player_still_t > DRIFT_HINT_S and t - drift_hint_t > 20.0:
		drift_hint_t = t
		_say("A still ship is an easy target: keep moving (W), or slide across their line of fire.")
	if false:                                           # the automatic sideways nudge is gone (owner, 26 Dec): the ship moves only when you fly it
		if not drifting:
			drifting = true
			_say("Station-keeping thrusters ease you sideways (%d m/s²): a moving ship is harder to hit." % int(DRIFT_ACC))
		var side := to.normalized().orthogonal()
		if v.dot(side) < 0.0:
			side = -side                               # carry on the way you already drift
		me["v"] = v + side * DRIFT_ACC * delta
		TwinEngine.kick(eng_me, side.dot(Vector2.from_angle(float(me["head"])).rotated(PI / 2.0)) * 0.8)

## Near the world, drop the part of a course that points into it and go round instead
## (the side that heads towards `to`).
func _round_planet(p: Vector2, dir: Vector2, to: Vector2) -> Vector2:
	if p.length() > PLANET_R * 3.0:
		return dir
	var inward := -p.normalized()
	var k := dir.dot(inward)
	if k <= 0.0:
		return dir
	var tang := inward.orthogonal() * (1.0 if inward.orthogonal().dot(to) >= 0.0 else -1.0)
	return (dir - inward * k + tang * k).normalized()

## Turning back the way you came: swing round on an arc (the wanted course bent towards
## the side it lies on) instead of braking to a stop and reversing. Speed is kept through the turn.
## `to_other` points at the other ship: close in, the arc always bends away from it, never across its bow.
func _curve_turn(v: Vector2, want: Vector2, top: float, to_other: Vector2 = Vector2.ZERO) -> Vector2:
	if v.length() < top * 0.2 or want.length() < 1.0:
		return want
	if want.normalized().dot(v.normalized()) > -0.2:
		return want
	var perp := v.normalized().orthogonal()
	if to_other != Vector2.ZERO and to_other.length() < 600.0:
		if perp.dot(to_other) > 0.0:
			perp = -perp
	elif perp.dot(want) < 0.0:
		perp = -perp
	return (perp + want.normalized() * 0.5).normalized() * maxf(want.length(), top * CRUISE_K)

## What a ship was doing, for the standstill log.
func _still_why(who: String) -> String:
	if who == "them":
		if ram_state != "": return "ram " + ram_state
		if spm and spm.phase() != "": return "%s %s" % [spm.kind, spm.phase()]
		if their_extend_r > 0.0: return "extend"
		if grab_t >= 0.0: return "grapple"
		return "doctrine " + String(_doctrine()["style"]) + "/" + dstate
	if pilot_extend: return "extend"
	if disengage_t > 0.0: return "after bounce"
	return "pilot" if autopilot else "player"

## Counts the time either ship sits nearly still within reach of the other (the owner's
## "standstill"). A spell under STILL_S is a turn-round, not parking, so it is free.
func _still_step(delta: float, r: float) -> void:
	if not hostile or outcome != "" or cc != null or dead or my_dead_t > 0.0 or stun_t > 0.0:
		for k in still_t:
			still_t[k] = 0.0
			still_i[k] = -1
		return
	var their_top := float(c["top_speed"]) * ENEMY_K
	var tops := {"me": my_top_now, "them": their_top}
	for who in ["me", "them"]:
		var v: Vector2 = (me if who == "me" else them)["v"]
		if r < STILL_RANGE_M and v.length() < STILL_K * float(tops[who]):
			still_t[who] = float(still_t[who]) + delta
			if float(still_t[who]) > STILL_S:
				still_total += delta
				if int(still_i[who]) < 0:
					still_i[who] = still_spells.size()
					still_spells.append({"who": who, "at": t, "len": 0.0, "why": _still_why(who)})
				still_spells[int(still_i[who])]["len"] = float(still_t[who])
		else:
			still_t[who] = 0.0
			still_i[who] = -1

# --- boarding, the Black Flag / X4 way -------------------------------------------------

var last_stand := false         # our ship went dead in space and they are boarding us
var foe_level := 0               # FoeFit threat level of this contact (bigger wins teach more)
var xp_given := false            # Combat experience is given once per encounter
var prisoner := false            # taken prisoner: the captors keep the ship (ShipState.take_prisoner)
var my_dead_t := 0.0            # our reactor is down this long

## A ship whose hull runs out goes DEAD IN SPACE instead of exploding (unless the blow
## was far too big, it has no crew, or it was already dead: then it blows up).
func _hull_zero() -> void:
	if outcome != "":
		return
	if dead or died_once or float(them["hull"]) < -0.25 * float(c["hull_mj"]) or int(c["crew"]) <= 0:
		var how := "scuttled" if dead else "destroyed"
		dead = false
		_win(1.0, how)
		return
	_go_dead()

func _go_dead() -> void:
	dead = true
	died_once = true
	them["hull"] = maxf(1.0, 0.01 * float(c["hull_mj"]))
	them["shield"] = 0.0
	them["up"] = false
	stun_t = DEAD_S
	them["cd"] = DEAD_S
	them["mcd"] = DEAD_S
	burn_t = 0.0
	_fx_kill(false)
	booms.append({"p": them["p"], "life": 0.9, "size": 40.0})
	_say("%s is DEAD IN SPACE: reactor down, lights out, crew shaken. Board her (B) for double the loot, or fire again to scuttle her. Her engineer restarts the reactor in %d s." % [c["name"], int(DEAD_S)])
	_keys()

func board_ready() -> bool:
	if outcome != "" or int(c["crew"]) <= 0 or not hostile:
		return false
	# plan §1: you may board once their shields are down (pods reach POD_RANGE)
	return dead or not them["up"] or float(them["shield"]) <= 1.0

## Boarding strength against resistance (X4 idea): each fighter counts its best blow
## (gun, or hand weapon × strength) and how hard they are to put down (armour).
func board_odds() -> Dictionary:
	var s = GameState.ship
	var mine: Array = []
	for m in s.crew:
		Gear.ensure(m)
		var rc := String(m.get("race", "terran"))
		mine.append(Gear.power(Gear.stats(m["gear"], rc)))
	mine.sort()
	mine.reverse()
	var party := mini(8, mine.size())                  # squads of up to 8 (boarding chat, 20 Dec)
	var strength := 0.0
	for i in party:
		strength += float(mine[i])
	var race := String(c["race"])
	var g: Dictionary = Gear.foe_gear(race, int(GameState.story.d("foe_gear")) > 0, Gear.era_tiers(String(c.get("id", ""))))
	var one := Gear.power(Gear.stats(g, "terran" if race in ["sol", "terran"] else race)) * float(GameState.story.d("boarder"))
	var crew_n := mini(int(c["crew"]), 8)
	var cold := crew_n / 3 if dead else 0                  # a dead ship: one in three is out cold
	var morale := 0.6 + 0.4 * clampf(float(them["hull"]) / float(c["hull_mj"]), 0.0, 1.0)
	var resist := one * (crew_n - cold) * morale
	var ratio := strength / maxf(resist, 1.0)
	var word := "STRONG" if ratio >= 1.5 else ("EVEN" if ratio >= 0.9 else "RISKY")
	return {"strength": strength, "party": party, "resist": resist, "crew": crew_n, "cold": cold, "morale": morale, "ratio": ratio, "word": word, "one": one}

func _board_plan() -> void:
	if plan_box or cc or outcome != "" or not pods.is_empty():
		return
	var r: float = _rel(me["p"], them["p"]).length()
	if not board_ready():
		_say("Not ready to board: wear her down first (hull under %d%% and shields down), or leave her dead in space." % int(READY_HULL * 100.0))
		return
	if r > POD_RANGE:
		_say("Too far for boarding pods: close to %d m (now %d m)." % [int(POD_RANGE), int(r)])
		return
	var o := board_odds()
	var secs := r / POD_SPEED
	paused = true
	plan_box = PanelContainer.new()
	plan_box.position = Vector2(60, 46)
	plan_box.custom_minimum_size = Vector2(330, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	plan_box.add_child(v)
	v.add_child(UI.label("BOARDING PLAN: %s" % c["name"], UI.GOLD, 12))
	var col: Color = UI.LOGO if o["word"] == "STRONG" else (UI.GOLD if o["word"] == "EVEN" else UI.DANGER)
	v.add_child(UI.label("Your boarding strength  %d   (best %d of your crew)" % [int(o["strength"]), int(o["party"])], UI.CREAM, 10))
	v.add_child(UI.label("Their resistance  %d   = %d fit to fight × %.0f each × morale %.2f" % [int(o["resist"]), int(o["crew"]) - int(o["cold"]), float(o["one"]), float(o["morale"])], UI.CREAM, 10))
	if int(o["cold"]) > 0:
		v.add_child(UI.label("(%d of her %d crew are out cold; the rest are dazed for a few seconds)" % [int(o["cold"]), int(o["crew"])], UI.PALE, 9))
	v.add_child(UI.label("Odds: %s  (strength ÷ resistance = %.1f)" % [o["word"], float(o["ratio"])], col, 11))
	v.add_child(UI.label("Pods cross %d m at %d m/s:  t = d ÷ v = %.1f s" % [int(r), int(POD_SPEED), secs], UI.PALE, 10))
	var lines := ["Win the fight inside and she is yours: double the loot, and you choose a prize.",
		"Their crew are dazed: they wake over the first seconds." if dead else "Her crew are awake and waiting for you.",
		("Her engineer restarts the reactor in %d s: take the REACTOR room." % int(maxf(0.0, stun_t))) if dead else "Shoot her systems first to make it easier."]
	for ln in lines:
		var l := UI.label(ln, UI.CREAM, 9)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(320, 0)
		v.add_child(l)
	v.add_child(UI.row([_key("LAUNCH PODS", true, _launch_pods, 110, true), _key("NOT YET", false, _close_plan, 80, true)]))
	plan_box.add_to_group("pad_menu")
	add_child(plan_box)

func _close_plan() -> void:
	if plan_box:
		plan_box.queue_free()
		plan_box = null
	paused = false

func _launch_pods() -> void:
	_close_plan()
	var r: float = _rel(me["p"], them["p"]).length()
	var total := clampf(r / POD_SPEED, 1.0, 10.0)
	for i in mini(4, GameState.ship.crew.size()):
		pods.append({"t": -0.25 * i, "total": total})
	Sound.play("missile", -6.0)
	_say("Boarding pods away! %.1f s to cross %d m." % [total, int(r)])

func _boarding_step(delta: float, r: float) -> void:
	if outcome != "" or cc:
		return
	if dead:
		them["head"] = float(them["head"]) + 0.25 * delta    # a slow tumble: nothing holds her steady
	# their reactor comes back if nobody boards in time
	if dead and stun_t <= 0.0:
		dead = false
		them["hull"] = maxf(float(them["hull"]), 0.15 * float(c["hull_mj"]))
		them["cd"] = 1.0
		_say("Her reactor is back up! Emergency power: %d MJ of hull. She is fighting again." % int(them["hull"]))
		_keys()
	# pods in flight: when the first lands, the fight moves inside
	if not pods.is_empty():
		var landed := false
		for pd in pods:
			pd["t"] = float(pd["t"]) + delta
			if float(pd["t"]) >= float(pd["total"]):
				landed = true
		if landed:
			pods.clear()
			_start_close(true)
		return
	var ready := board_ready()
	if ready != ready_was:
		ready_was = ready
		if ready and not dead:
			_say("Her shields are down and her hull is failing: she can be boarded now (B, or Select on a controller).")
		_keys()
	# ships that like to board make grapple runs at you; burn away to break them
	grab_cd = maxf(0.0, grab_cd - delta)
	# boarding only once shields are down (plan §1): no grapple through a working shield
	if not (hostile and bool(c["boarders"]) and int(c["crew"]) > 0 and not dead and stun_t <= 0.0) or (me["up"] and float(me["shield"]) > 1.0 and not last_stand):
		grab_t = -1.0
		return
	var away: Vector2 = _rel(them["p"], me["p"]).normalized()
	var opening: float = (me["v"] - them["v"]).dot(away)
	if grab_t < 0.0:
		if grab_cd <= 0.0 and r < GRAB_M:
			grab_t = grab_secs()
			Sound.play("alarm", -6.0)
			_say("BOARDING ATTEMPT! %s grapple in %d s. Burn away: open the gap faster than %d m/s, or get past %d m." % [String(c["race"]).capitalize(), int(grab_t), int(ESCAPE_V), int(GRAB_M + 80.0)])
		return
	grab_t -= delta
	if opening > ESCAPE_V or r > GRAB_M + 80.0:
		grab_t = -1.0
		grab_cd = 30.0
		_say("You broke away (opening at %d m/s): they missed the grapple." % int(opening))
		GameState.ship.xp_for("Navigation", 4.0)
	elif grab_t <= 0.0:
		grab_t = -1.0
		_say("GRAPPLED! Their hooks bite: they are coming aboard.")
		_start_close()

## seconds of warning before a grapple bites: Support gives more, Stretch less
func grab_secs() -> float:
	match GameState.story.difficulty:
		"support": return 8.0
		"stretch": return 4.0
	return 6.0

## A clear prompt across the top of the battle view: a grapple run to escape, or a ship
## that can be boarded now.
func _banner(font: Font) -> void:
	if outcome != "" or cc:
		return
	var txt := ""
	var sub := ""
	var col: Color = UI.GOLD
	var bar := -1.0
	if grab_t >= 0.0:
		col = UI.DANGER
		var away: Vector2 = _rel(them["p"], me["p"]).normalized()
		var opening: float = (me["v"] - them["v"]).dot(away)
		txt = "THEY ARE GRAPPLING YOU: thrust away from them!  %.1f s" % grab_t
		sub = "Burn away: open the gap faster than %d m/s (now %d)" % [int(ESCAPE_V), int(opening)]
		bar = clampf(opening / ESCAPE_V, 0.0, 1.0)
	elif dead:
		txt = _board_words("DEAD IN SPACE")
		sub = "Her reactor restarts in %d s. Fire again to scuttle her instead." % int(maxf(0.0, stun_t))
	elif board_ready():
		txt = _board_words("SHE CAN BE BOARDED")
		sub = "Hull failing, shields down. Pods reach %d m." % int(POD_RANGE)
	elif my_dead_t > 0.0:
		col = UI.DANGER
		txt = "OUR REACTOR IS DOWN"
		sub = "They are coming aboard: get ready to fight inside."
	if txt == "":
		return
	txt = UI.words(txt)
	var r := banner_rect(bar >= 0.0)
	draw_rect(r, Color(0, 0, 0, 0.7))
	draw_rect(r, col, false, 1.0)
	var big := 10
	while big > 7 and font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > r.size.x - 12.0:
		big -= 1
	draw_string(font, r.position + Vector2(6, 11), txt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, big, col)
	draw_string(font, r.position + Vector2(6, 22), sub, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 7, UI.CREAM)
	if bar >= 0.0:
		draw_rect(Rect2(r.position + Vector2(6, 26), Vector2(r.size.x - 12, 4)), Color(1, 1, 1, 0.15))
		draw_rect(Rect2(r.position + Vector2(6, 26), Vector2((r.size.x - 12) * bar, 4)), UI.LOGO if bar >= 1.0 else UI.GOLD)

## where the enemy's card starts: at the left edge, or on a phone just right of the PAUSE and SHIP buttons
func foe_card_x() -> float:
	var x := 4.0
	if TouchPad.active:
		for r in TouchPad.pad_rects():
			if r.get_center().x < 100.0 and r.position.y < HUD_H + 20.0 + CARD.y:
				x = maxf(x, r.end.x + 3.0)
	return x

## the prompt sits between the two ships' cards, over neither
func banner_rect(with_bar: bool) -> Rect2:
	var left := foe_card_x() + CARD.x + 6.0
	var right := VIEW.end.x - CARD.x - 22.0 - 6.0
	return Rect2(left, VIEW.position.y + HUD_H + 4.0, right - left, 34.0 if with_bar else 26.0)

## how to board from here: how far to close, or which button (B fires on a controller, so there it is Select)
func _board_words(what: String) -> String:
	var r: float = _rel(me["p"], them["p"]).length()
	if r > POD_RANGE:
		return "%s: close to %d m to board (now %d m)" % [what, int(POD_RANGE), int(r)]
	return what + (": press Select to board" if not Input.get_connected_joypads().is_empty() and not TouchPad.active else ": press B to board")

func _grab_line() -> String:
	if grab_t < 0.0:
		return ""
	var away: Vector2 = _rel(them["p"], me["p"]).normalized()
	var opening: float = (me["v"] - them["v"]).dot(away)
	return "GRAPPLE IN %.1f s  opening %d / %d m/s" % [grab_t, int(opening), int(ESCAPE_V)]

## Our hull ran out. Boarders take the ship instead of blowing it up: a last stand inside.
func _my_hull_zero() -> bool:
	if last_stand or not (bool(c["boarders"]) and int(c["crew"]) > 0) or outcome != "" or cc:
		return false
	last_stand = true
	my_dead_t = DEAD_S
	GameState.ship.hull = 1.0
	me["up"] = false
	me["shield"] = 0.0
	Sound.play("sp_powerdown", 4.0)
	booms.append({"p": me["p"], "life": 0.9, "size": 40.0})
	# they want the ship, not a wreck: their guns go quiet and shots in flight are wasted
	bolts = bolts.filter(func(b): return bool(b["mine"]))
	missiles = missiles.filter(func(m): return bool(m.get("mine", false)))
	_say("Our reactor scrams: we are DEAD IN SPACE! They are coming alongside to board. Make a last stand inside!")
	grab_t = 3.0
	grab_cd = 0.0
	_keys()
	return true

## Lost the last stand: they take the cargo and a share of the money; you are let go.
func _taken_prisoner() -> void:
	var s = GameState.ship
	var fine := roundf(s.credits * 0.25)
	s.credits -= fine
	s.take_prisoner()
	prisoner = true
	_say("They strip your hold, take %s from the ship's account and keep your ship. A Federation patrol picks your crew up." % TelemetryExplain.mu(fine))

## Black Flag idea: a captured ship gives you a choice of prize.
func _prize_menu() -> void:
	if autopilot or ("--fightdemo" in OS.get_cmdline_user_args() and not "--showprize" in OS.get_cmdline_user_args()):
		_prize("salvage")
		return
	paused = true                       # nothing moves while the prize is chosen
	outcome = "prize"
	reward_box = PanelContainer.new()
	reward_box.position = Vector2(60, 60)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	reward_box.add_child(v)
	v.add_child(UI.label("%s IS YOURS. CHOOSE A PRIZE" % String(c["name"]).to_upper(), UI.GOLD, 12))
	var money := float(c["salvage_mu"])
	var her_gun: String = GameState.ship.gun_of(c)
	if her_gun != "":
		var known: bool = her_gun in GameState.ship.gun_plans or her_gun in GameState.ship.gun_finds
		v.add_child(UI.label("Her guns come with you too: %s%s" % [GameState.ship.module_table[her_gun]["name"], " (you know this one)" if known else ". Earth will draw up the blueprint."], UI.CREAM, 9))
	v.add_child(UI.row([_key("STRIP HER: %s" % TelemetryExplain.mu(money * 2.5), false, func(): _prize("salvage"), 150, true),
		_key("PATCH YOUR HULL TO 100%%: %s" % TelemetryExplain.mu(money * 2.0), false, func(): _prize("repair"), 180, true)]))
	v.add_child(UI.row([_key("TAKE HER STORES: fuel, 4 missiles, %s" % TelemetryExplain.mu(money * 2.0), false, func(): _prize("stores"), 210, true),
		_key("FREE HER CREW: goodwill, %s" % TelemetryExplain.mu(money * 1.6), false, func(): _prize("free"), 160, true)]))
	reward_box.add_to_group("pad_menu")
	add_child(reward_box)
	_keys()
	keys_box.visible = true

## Buck Rogers idea: better weapons are found as well as bought. A captured ship's armoury
## gives one of her crew's weapons to the officer it improves most.
func _armoury_loot() -> void:
	var s = GameState.ship
	var race := String(c["race"])
	var g: Dictionary = Gear.foe_gear(race, int(GameState.story.d("foe_gear")) > 0, Gear.era_tiers(String(c.get("id", ""))) + 1)
	var best := ""
	var best_gain := 0
	var best_i := -1
	for slot in ["gun", "hand"]:
		var id := String(g.get(slot, ""))
		var ft := Gear.family_of(id)
		if ft.is_empty():
			continue
		for i in s.crew.size():
			Gear.ensure(s.crew[i])
			var cur := Gear.family_of(String(s.crew[i]["gear"].get(slot, "")))
			var cur_t: int = int(cur[1]) if not cur.is_empty() else 0
			if int(ft[1]) - cur_t > best_gain:
				best_gain = int(ft[1]) - cur_t
				best = id
				best_i = i
	if best_i < 0:
		return
	var it := Gear.item(best)
	var had := String(s.crew[best_i]["gear"].get(String(it["slot"]), ""))
	if had.contains("~"):                       # never throw away a find: it goes in the locker
		s.add_loot(had)
	s.crew[best_i]["gear"][String(it["slot"])] = best
	_say("From her armoury: %s (tier %d) for %s." % [it["name"], int(Gear.family_of(best)[1]), String(s.crew[best_i]["name"]).split(" ")[0]])

func _prize(kind: String) -> void:
	if reward_box:
		reward_box.queue_free()
		reward_box = null
	paused = false
	outcome = ""
	var s = GameState.ship
	_armoury_loot()
	if not GameState.ctx.get("practice", false):
		var gun: String = s.capture_gun(c)
		if gun != "":
			var line := "Her guns are aboard: %s. Take them to Earth for the blueprint." % s.module_table[gun]["name"]
			_say(line)
			GameState.say(line)
	match kind:
		"salvage":
			_win(2.5, "captured and stripped for parts")
		"repair":
			s.hull = 100.0
			_win(2.0, "captured; her plating patched your hull to 100%")
		"stores":
			s.fuel_t = s.fuel_cap_t()
			s.missiles += 4
			_win(2.0, "captured; you took her fuel and 4 missiles")
		"free":
			GameState.story.stand(String(c["race"]), 15.0)
			_win(1.6, "captured; you let her crew go (standing +15)")

func _start_close(boarding: bool = false) -> void:
	grab_t = -1.0
	_close_plan()
	_say("Boarding pods are in! The fight moves inside." if boarding else "Locked together! Neither ship can flee now.")
	cc = Boarding.start(self, {"side": "attack" if boarding else "defend", "objective": "capture" if boarding else "defend", "contact": c, "party": GameState.ship.crew.size(),
		"their_crew": int(c.get("crew", 0)), "ship_state": {"hull": GameState.ship.hull, "their_hull": float(them["hull"]) / maxf(1.0, float(c["hull_mj"]))}})
	keys_box.visible = false
	if hail_box:
		hail_box.visible = false
	if helps_box:
		helps_box.queue_free()
		helps_box = null

## the boarding hand-off (docs/boarding-ruins-plan.md §4): the boarding mode reports back here
const Boarding = preload("res://src/scenes/Boarding.gd")
func boarding_done(result: Dictionary) -> void:
	# what the boarding brought back: salvage cut from her hull, and crew who need the medbay
	var st_t := float(result.get("salvage_t", 0.0))
	if st_t > 0.0 and not (c.get("salvage", {}) as Dictionary).is_empty():
		var got: float = GameState.ship.add_cargo(String(c["salvage"]["id"]), st_t, 0.7)
		if got > 0.0:
			_say("The boarding party cut %.1f t of %s from her hull." % [got, String(c["salvage"]["id"]).replace("_", " ")])
	if int(result.get("crew_hurt", 0)) > 0:
		_say("%d of the crew came back hurt: the medbay will see to them." % int(result["crew_hurt"]))
	if String(result.get("outcome", "")) in ["rescued", "salvaged", "retreated"] and String(result.get("how", "")) in ["", "broke"]:
		_say({"rescued": "The prisoners are aboard. The party pulls back across.", "salvaged": "Salvage aboard. The party pulls back across.", "retreated": "The party pulls back across."}[String(result["outcome"])])
	# the boarding scene's own word ("won", "captured", "surrendered", "lost", "broke") wins; else map the outcome
	var how := String(result.get("how", ""))
	if not how in ["won", "captured", "surrendered", "lost", "broke"]:
		how = {"captured": "captured", "disabled": "won", "repelled": "broke", "lost": "lost", "retreated": "broke"}.get(String(result.get("outcome", "")), "broke")
	close_done(how)

func close_done(how: String) -> void:
	them["shield"] = 0.0
	match how:
		"won": _win()
		"captured":
			if not GameState.ctx.get("practice", false):
				GameState.ship.deed("captures")
				GameState.ship.gain("combat", 30.0)
			cc.queue_free()
			cc = null
			_prize_menu()
		"surrendered": _win(1.5, "surrendered and paid you off")
		"lost":
			if last_stand:
				_taken_prisoner()
			_lose()
		"broke":
			cc.queue_free()
			cc = null
			if last_stand:
				# we drove the boarders off: the engineer restarts the reactor and we limp away
				last_stand = false
				my_dead_t = 0.0
				outcome = "fled"
				_say("We drove them off our ship! Engineering restarts the reactor and we limp away.")
				_keys()
				return
			close_t = -6.0               # no re-grapple for a few seconds
			var away: Vector2 = _rel(them["p"], me["p"]).normalized()
			me["v"] += away * 25.0
			them["v"] -= away * 10.0
			_say("Grapple cut. You break away!")
			keys_box.visible = true
	_keys()
	if cc:
		keys_box.visible = true
		move_child(keys_box, -1)

# --- the Vaurak breacher's ram charge (owner, 20 Dec; src/sim/Ram.gd has the rules) --------------
const Ram = preload("res://src/sim/Ram.gd")
var ram_state := ""              # "" (manoeuvring) / spool / dash / recover
var ram_t := 0.0
var ram_dir := Vector2.RIGHT
var ram_spool_dmg := 0.0
var ram_cd := 4.0                # first charge after the opening run-in
var ram_dodge := 0.0             # the test pilot's chosen dodge side for this charge
var ram_charges := 0

func _is_ram() -> bool:
	return String(c.get("special", "")) in ["ram", "cinder"]

## true when the ram state machine moved the ship this frame
func _ram_ai(delta: float, to: Vector2, r: float) -> bool:
	ram_cd -= delta
	match ram_state:
		"":
			if ram_cd <= 0.0 and first_shot_t >= 0.0 and t - first_shot_t > 4.0 and r > 300.0 and r < 850.0 and my_dead_t <= 0.0:
				ram_state = "spool"
				ram_dodge = 0.0
				ram_charges += 1
				ram_t = Ram.SPOOL_S
				ram_spool_dmg = 0.0
				Sound.play("alarm", -4.0)
				_say("RAM CHARGE! The %s glows: it will dash in a straight line in %.1f s. Move sideways!" % [String(c["name"]), Ram.SPOOL_S])
			return false
		"spool":
			ram_t -= delta
			# aim where you will be when the dash arrives; the line locks for the last second
			var eta: float = r / Ram.DASH_SPEED
			var aimp: Vector2 = to + Vector2(me["v"]) * eta
			if ram_t > 1.0:
				ram_dir = aimp.normalized()
			_their_steer(ram_dir.angle(), float(c["turn_dps"]) * ENEMY_TURN_K * 1.5, 0.3, delta)
			# it creeps forward down its own charge line while the prow charges (no dead stop, and the line stays true)
			var creep: float = float(c["top_speed"]) * ENEMY_K * CRUISE_K * 0.6
			them["v"] = Vector2(them["v"]).lerp(ram_dir * creep, minf(1.0, 1.5 * delta))
			them["p"] = _wrap(Vector2(them["p"]) + Vector2(them["v"]) * delta)
			if "--ramtrace" in OS.get_cmdline_user_args() and fmod(ram_t, 0.5) < delta:
				print("RAM spool t %.1f r %.0f off-path %.0f clear %.0f my_v %.0f" % [ram_t, r, Ram.miss_distance(Vector2(them["p"]), ram_dir, Vector2(them["p"]) + to), Ram.clear_distance(2.0 * _my_radius_m(), 2.0 * _their_radius_m()), Vector2(me["v"]).length()])
			if ram_t <= 0.0:
				ram_state = "dash"
				ram_t = Ram.DASH_MAX_S
				them["head"] = ram_dir.angle()
			return true
		"dash":
			ram_t -= delta
			them["v"] = ram_dir * Ram.DASH_SPEED          # committed: no turning now
			eng_them["L"] = 1.0; eng_them["R"] = 1.0; eng_them["w"] = 0.0     # both engines flat out
			them["p"] = _wrap(Vector2(them["p"]) + Vector2(them["v"]) * delta)
			if ram_t <= 0.0 or (to.dot(ram_dir) < -60.0):
				ram_state = "recover"
				ram_t = Ram.RECOVER_S
				_say("The %s overshoots! %d s while it turns and cools: hit its flank and stern." % [String(c["name"]), int(Ram.RECOVER_S)])
				if "--ramtrace" in OS.get_cmdline_user_args():
					print("RAM MISS at t %.0f" % t)
			return true
		"recover":
			ram_t -= delta
			# the overshoot bleeds off into a slow drift (still a fat target, but moving)
			var drift_min: float = float(c["top_speed"]) * ENEMY_K * CRUISE_K * 0.6
			var rv: Vector2 = Vector2(them["v"]) * maxf(0.0, 1.0 - 0.8 * delta)
			if rv.length() < drift_min:
				rv = (rv if rv.length() > 1.0 else ram_dir) .normalized() * drift_min
			them["v"] = rv
			_their_steer(to.angle(), float(c["turn_dps"]) * ENEMY_TURN_K * 0.5, 0.0, delta)
			them["p"] = _wrap(Vector2(them["p"]) + Vector2(them["v"]) * delta)
			if ram_t <= 0.0:
				ram_state = ""
				ram_cd = 3.0
			return true
	return false

## a dash that connects: the prow drives in, shields fail, the clamp bites and they board
func _ram_hit(e_mj: float) -> void:
	if "--ramtrace" in OS.get_cmdline_user_args():
		print("RAM HIT at t %.0f, %.0f MJ" % [t, e_mj])
	if String(c.get("special", "")) == "cinder":
		_cinder_burst(e_mj)
		return
	var sp: Dictionary = Ram.split(e_mj, GameState.ship.hull_mj() * GameState.ship.hull / 100.0)
	me["shield"] = 0.0
	me["up"] = false
	GameState.ship.damage_mj(float(sp["target_mj"]))
	sp["ram_mj"] = minf(float(sp["ram_mj"]), 0.3 * float(c["hull_mj"]))   # the armoured prow is built for this
	them["hull"] = float(them["hull"]) - float(sp["ram_mj"])
	ram_state = ""
	ram_cd = 6.0
	shake = 1.0
	_fx_number(me, float(sp["target_mj"]), 0.0)
	_say("RAMMED! E = ½ μ v² = %.0f MJ, ×1.5 through the prow = %.0f MJ; the clamp's shock absorbers stop it at %.0f MJ (they want the ship, not a wreck). Shields down. The prow takes only %.0f MJ. They are boarding!" % [e_mj, float(sp["raw_mj"]), float(sp["target_mj"]), float(sp["ram_mj"])])
	GameState.notify()
	if GameState.ship.hull <= 0.0 and outcome == "":
		if not _my_hull_zero():
			_lose()
		return
	_start_close(false)

## The Pyre cinder bursts on contact: the same capped crash share as a ram, plus its core's
## stored heat; the cinder itself is gone. No clamp, no boarding: a dodge is the whole answer.
const CINDER_CORE_MJ := 40.0
func _cinder_burst(e_mj: float) -> void:
	var sp: Dictionary = Ram.split(e_mj, GameState.ship.hull_mj() * GameState.ship.hull / 100.0)
	var dmg: float = float(sp["target_mj"]) * 0.5 + CINDER_CORE_MJ
	ram_state = ""
	shake = 1.0
	booms.append({"p": them["p"], "life": 1.0, "size": 70.0})
	Sound.play("zz_ram_burst")
	_hit_me(dmg, "CINDER BURST! Crash ½ μ v² = %.0f MJ, half through the hull, plus its %d MJ core: %.0f MJ" % [e_mj, int(CINDER_CORE_MJ), dmg])
	them["hull"] = -float(c["hull_mj"])
	if GameState.ship.hull <= 0.0 and outcome == "":
		_lose()
		return
	_hull_zero()

## the telegraph and the maths, at the player's tier
func _ram_hud_line() -> String:
	var to: Vector2 = _rel(them["p"], me["p"])
	var closing: float = Ram.DASH_SPEED if ram_state == "dash" else Ram.DASH_SPEED * 0.9
	var tti: float = (ram_t if ram_state == "spool" else 0.0) + Ram.time_to_impact(to.length(), closing)
	var clear: float = Ram.clear_distance(2.0 * _my_radius_m(), 2.0 * _their_radius_m())
	var off: float = Ram.miss_distance(Vector2(them["p"]), ram_dir, Vector2(them["p"]) + to)
	var need: float = maxf(0.0, clear - off)
	match String(GameState.story.difficulty):
		"support":
			return "RAM! Impact in %.1f s. Move sideways now!" % tti if need > 0.0 else "RAM! You are out of its path: hold your course."
		"stretch":
			return "RAM! t = d ÷ v = %.1f s. Clear %.0f m sideways: a = 2s ÷ t² = %.0f m/s². Your push: %.0f m/s²." % [tti, need, Ram.accel_needed(need, tti), _my_acc()]
	return "RAM! t = %.0f m ÷ %.0f m/s = %.1f s. Move %.0f m sideways (half the two widths = %.0f m)." % [to.length(), closing, tti, need, clear]

func _their_ai(delta: float) -> void:
	if outcome in ["won"]:
		return
	if _is_ram() and hostile and outcome == "" and not dead and stun_t <= 0.0 and cc == null:
		if _ram_ai(delta, _rel(them["p"], me["p"]), _rel(them["p"], me["p"]).length()):
			return
	if chase_mode != "":                     # the chase test: the raider cruises on a fixed line
		them["p"] = _wrap(them["p"] + them["v"] * delta)
		them["head"] = (them["v"] as Vector2).angle()
		return
	var to: Vector2 = _rel(them["p"], me["p"])
	var r := to.length()
	spec_cd -= delta
	burn_t -= delta
	var acc := float(c["accel"]) * ENEMY_K * (3.0 if burn_t > 0.0 else 1.0)
	var top := float(c["top_speed"]) * ENEMY_K * (1.6 if burn_t > 0.0 else 1.0)
	# far apart, both sides run in on main engines; the dogfight speeds apply once they are close
	var far := clampf((r - 700.0) / 600.0, 0.0, 1.0)
	top += 170.0 * far
	acc += 40.0 * far
	# keep clear of the world: inside R·√(g ÷ a) its pull beats their engines (a = GM/r², whatever their mass)
	var trap_r: float = PLANET_R * sqrt(planet_g / maxf(0.1, acc))
	if has_planet and (them["p"] as Vector2).length() < maxf(PLANET_R * 2.2, trap_r * 1.3):
		them["v"] += (them["p"] as Vector2).normalized() * acc * 0.8 * delta
	var want: Vector2
	var grappling := false
	stun_t -= delta
	if hostile and outcome == "":
		_pilot_step(delta)
	if stun_t > 0.0:
		want = Vector2.ZERO              # drifting, dead in space
	elif outcome in ["left", "parted", "fled"]:
		want = -to.normalized() * 60.0
	elif hostile and bool(c["boarders"]) and (not me["up"] or float(me["shield"]) < 2.0):
		# boarders fight first; once your shields are down or your hull hurt, they come alongside to grapple, jinking
		grappling = true
		want = to.normalized() * clampf((r - 40.0) * 0.5, -15.0, top) + me["v"] * (1.0 - far)
		want += to.normalized().orthogonal() * sin(t * 1.3) * 28.0 * (1.0 - far)
	elif hostile and their_extend_r > 0.0:
		# breaking off after a clash: run out, then turn for another pass
		want = -to.normalized() * top + to.normalized().orthogonal() * top * 0.3 * tactic_side
		if r > their_extend_r:
			their_extend_r = 0.0
			dstate = "in"
	elif hostile:
		want = _doctrine_want(to, r, top, far, delta)
	else:
		want = to.normalized() * clampf((r - 300.0) * 0.2, -20.0, 20.0 + 150.0 * far) + me["v"]
	# never park: a still ship is an easy target, so a fighting ship keeps at least CRUISE_K of its
	# top speed. Holding range becomes circling at that range (the radial part is kept, the rest goes sideways).
	var slow := false
	if hostile and outcome == "" and stun_t <= 0.0 and not grappling and want.length() < top * CRUISE_K:
		var cruise := top * CRUISE_K
		var radial: float = clampf(want.dot(to.normalized()), -cruise, cruise)
		want = to.normalized() * radial + to.normalized().orthogonal() * tactic_side * sqrt(cruise * cruise - radial * radial)
		if acc < 15.0:
			# a heavy, sluggish ship can't chase a course that swings round as you circle it: it
			# carries on along its own line at cruise and lets its guns turn instead
			var vv: Vector2 = them["v"]
			want = (vv.normalized() if vv.length() > 3.0 else Vector2.from_angle(float(them["head"]))) * cruise
	slow = hostile and not grappling and stun_t <= 0.0 and Vector2(them["v"]).length() < top * CRUISE_K
	if slow and acc < 15.0 and outcome == "":
		# sluggish and slow: build speed along her own line first, whatever the wanted course says
		var vv2: Vector2 = them["v"]
		var own: Vector2 = vv2.normalized() if vv2.length() > 3.0 else Vector2.from_angle(float(them["head"]))
		want = own * top * CRUISE_K * 1.2          # straight on until she is back up to cruise
	if not grappling and stun_t <= 0.0:
		want = _curve_turn(Vector2(them["v"]), want, top, to)
	# on the run-in, go round the world, not through it: drop the inward part of the course near the planet
	var tp: Vector2 = them["p"]
	if has_planet and tp.length() < maxf(PLANET_R * 4.0, trap_r * 1.6):
		var inward := -tp.normalized()
		var k := want.dot(inward)
		if k > 0.0:
			var tang := inward.orthogonal() * (1.0 if inward.orthogonal().dot(to) >= 0.0 else -1.0)
			want = want - inward * k + tang * k
	# a crash hurts both ships (½ μ v²): unless they mean to grapple, they sheer off before touching
	var touch_m := _my_radius_m() + _their_radius_m()
	var closing_v: float = Vector2(them["v"] - me["v"]).dot(to.normalized())
	var tc: float = (r - touch_m) / maxf(1.0, closing_v)            # seconds to contact
	if grab_t < 0.0 and (_crash_coming(to, Vector2(me["v"]) - Vector2(them["v"]), touch_m, float(c["turn_dps"]) * ENEMY_TURN_K, acc) or (closing_v > 5.0 and r < touch_m * 1.3)):
		# rule of the road: each ship turns to its own right, so a head-on pair passes side by side
		want = to.normalized().orthogonal() * top - to.normalized() * closing_v
	if dart_t > 0.0 and stun_t <= 0.0 and not grappling:
		want += to.normalized().orthogonal() * dart_side * top * 0.8
	want = want.limit_length(top)
	var dv: Vector2 = want - them["v"]
	var w: Dictionary = c["weapon"]
	var aim := to.angle()
	var face := dv.angle() if dv.length() > 4.0 else aim
	var aims_always: bool = String(_doctrine()["style"]) in ["turret", "kite", "duel", "fade", "shy"] and dstate != "heal"
	if hostile and outcome == "" and r < float(w.get("range_m", 0.0)) * 1.1 and (dv.length() < 25.0 or aims_always):
		face = aim                       # point the guns
	if slow and dv.length() > 4.0:
		face = dv.angle()                # too slow: get moving first; the guns fire as the nose crosses
	var fwd0 := Vector2.from_angle(float(them["head"]))
	_their_steer(face, float(c["turn_dps"]) * ENEMY_TURN_K, maxf(0.0, fwd0.dot(dv.normalized())) if dv.length() > 0.5 else 0.0, delta)
	var fwd := Vector2.from_angle(float(them["head"]))
	var main := maxf(0.0, fwd.dot(dv.normalized())) if dv.length() > 0.5 else 0.0
	# side thrusters: stronger while they are below cruise, so a ship that keeps its guns on you still slides
	them["v"] += fwd * minf(acc * main * delta, dv.length()) + dv.limit_length(acc * (0.6 if slow else 0.25) * delta)
	if dv.length() > 4.0:                # a sideways dodge shows on their side pods
		TwinEngine.kick(eng_them, dv.normalized().dot(fwd.rotated(PI / 2.0)))
	var tsp: float = (them["v"] as Vector2).length()
	if has_planet and (them["p"] as Vector2).length() < PLANET_R * 4.0:
		pass                             # near the planet its pull may take them past top speed (a slingshot)
	elif tsp > top:
		them["v"] = (them["v"] as Vector2).limit_length(maxf(top, tsp - 25.0 * delta))
	them["v"] += _gravity(them["p"]) * delta
	them["p"] = _wrap(them["p"] + them["v"] * delta)
	# race specials
	if c["special"] == "regrow" and float(them["hull"]) > 0.0 and not dead:
		them["hull"] = minf(float(c["hull_mj"]), float(them["hull"]) + float(c["hull_mj"]) * 0.004 * delta)
	if not hostile or outcome != "":
		return
	if c["special"] == "afterburner" and r > 250.0 and spec_cd <= 0.0:
		spec_cd = 10.0
		burn_t = 2.0
		Sound.play_var("sp_burner", 1, _far_db(r))
		_say("They light the afterburners! (×3 push for 2 s)")
	if stun_t > 0.0 or dead:
		return                           # dead in space: no flare, no guns (28 Dec: the stunned flagship went on flaring)
	if c["special"] == "flare" and r < 120.0 and spec_cd <= 0.0:
		spec_cd = 6.0
		booms.append({"p": them["p"], "life": 0.9, "size": 110.0})
		Sound.play_var("sp_flare", 1, 2.0)
		_hit_me(6.0 + float(c["mass_t"]) / 100.0, "Plasma flare at %d m" % int(r))
	them["cd"] = float(them["cd"]) - delta
	var off := absf(wrapf(aim - float(them["head"]), -PI, PI))
	if String(w["kind"]) != "none" and float(them["cd"]) <= 0.0 and my_dead_t <= 0.0 and r < float(w["range_m"]) and off < deg_to_rad(float(w["arc"])) * 0.5:
		them["cd"] = float(w["cd"])
		_foe_gun_sound(String(c.get("race", "")), r)
		if fired_first == "":
			fired_first = "them"
			first_shot_t = t if first_shot_t < 0.0 else first_shot_t
		if w["kind"] == "laser":
			beams.append({"a": them["p"], "b": me["p"], "life": PULSE_S, "mine": false})
			_fx_muzzle(them["p"], aim, Color(1.0, 0.4, 0.35))
			var mj := _laser_hit_mj(float(w["mw"]), r) * Collide.point_blank_k(r)
			if mj > 0.0:
				_hit_me(mj, "Their laser at %d m: %.1f MJ" % [int(r), mj])
		else:
			var n := int(w.get("n", 1))
			# lead the target: aim where you will be when the bolt arrives, so you have to dodge
			var tt := r / maxf(60.0, float(w["speed"]))
			var lead: Vector2 = (to + (pilot_v - Vector2(them["v"])) * tt).rotated(_pilot_wander())
			_fx_muzzle(them["p"], lead.angle(), Color(1.0, 0.6, 0.3))
			for i in n:
				var d := Vector2.from_angle(lead.angle() + (i - (n - 1) / 2.0) * 0.12)
				bolts.append({"p": them["p"] + d * them_h * 0.5 / PX_PER_M, "v": them["v"] + d * float(w["speed"]), "mj": float(w["mj"]), "mine": false, "life": float(w["range_m"]) / float(w["speed"]) * 1.6})
	them["mcd"] = float(them["mcd"]) - delta
	if int(them["missiles"]) > 0 and float(them["mcd"]) <= 0.0 and r > 200.0 and my_dead_t <= 0.0:
		them["mcd"] = 7.0
		them["missiles"] = int(them["missiles"]) - 1
		missiles.append({"p": them["p"], "v": them["v"] + to.normalized() * 50.0, "dv": 450.0, "mine": false, "mj": float(c["missile_mj"])})
		Sound.play_var("sp_missile_go", 1, _far_db(r))
		Sound.play("sp_missile_warn", -5.0)
		_say("Missile launch detected!")
		if fired_first == "":
			fired_first = "them"
			first_shot_t = t if first_shot_t < 0.0 else first_shot_t

func _bolts_step(delta: float) -> void:
	for b in bolts:
		b["p"] = _wrap(b["p"] + b["v"] * delta)
		b["life"] = float(b["life"]) - delta
		var tgt: Dictionary = them if b["mine"] else me
		var rad := (them_h if b["mine"] else 30.0) * 0.4 / PX_PER_M + float(b.get("fuse", 0.0))     # a fused shell bursts near its target
		if float(b.get("home", 0.0)) > 0.0 and outcome == "":
			# a seeker turns its velocity towards the target, at most `home` radians a second
			var bv: Vector2 = b["v"]
			var want: float = _rel(b["p"], tgt["p"]).angle()
			b["v"] = bv.rotated(clampf(wrapf(want - bv.angle(), -PI, PI), -float(b["home"]) * delta, float(b["home"]) * delta))
		if float(b.get("arm", 0.0)) > 0.0:
			b["arm"] = float(b["arm"]) - delta              # a mine takes a second to arm
			continue
		if not b["mine"] and String(ally.get("plan", "")) == "cover" and _rel(b["p"], ally["p"]).length() < WING_STOP_M and float(b["life"]) > 0.0:
			b["life"] = 0.0                                # they said they would cover you, and they do
			booms.append({"p": b["p"], "life": 0.5, "size": 22.0})
			_say("Your %s escort takes that one for you." % String(ally["race"]).capitalize())
			continue
		if _rel(b["p"], tgt["p"]).length() < rad and outcome == "":
			b["life"] = 0.0
			booms.append({"p": b["p"], "life": 0.5, "size": 22.0})
			if b["mine"]:
				st_hits += 1
				st_out += float(b["mj"])
				_hit_them(float(b["mj"]), "%s hit: %.1f MJ" % [String(b.get("name", "Bolt")), float(b["mj"])])
				if " ".join(OS.get_cmdline_user_args()).contains("--gun="):
					print("GUNHIT %s %.1f MJ" % [String(b.get("name", "")), float(b["mj"])])
				if float(b.get("drain", 0.0)) > 0.0 and me["up"]:
					var got: float = float(b["mj"]) * float(b["drain"])
					me["shield"] = minf(GameState.ship.shield_mj(), float(me["shield"]) + got)
					_say("Leech: %.1f MJ of that came back into your shields." % got)
			else:
				_hit_me(float(b["mj"]), "%s hit: %.1f MJ" % [String(b.get("name", c["weapon"].get("name", "bolt"))).capitalize(), float(b["mj"])])
	bolts = bolts.filter(func(x): return float(x["life"]) > 0.0)

func _missiles_step(delta: float) -> void:
	for m in missiles:
		var tgt: Dictionary = them if m["mine"] else me
		var lantern = spm.decoy_for(m["p"]) if (spm and m["mine"]) else null
		if lantern != null:
			tgt = lantern                    # a lit lantern is hotter than their engines: the seeker chases it
		var rel: Vector2 = _rel(m["p"], tgt["p"])
		var rv: Vector2 = tgt["v"] - m["v"]
		# steer to cancel sideways drift and close in (simple pursuit with lead)
		var tgo := rel.length() / maxf(60.0, -rv.dot(rel.normalized()) + 1.0)
		var aim: Vector2 = rel + rv * minf(tgo, 6.0)
		if float(m["dv"]) > 0.0:
			var a := aim.normalized() * MISSILE_ACC
			m["v"] += a * delta
			m["dv"] = float(m["dv"]) - MISSILE_ACC * delta
		m["v"] += _gravity(m["p"]) * delta
		m["p"] = _wrap(m["p"] + m["v"] * delta)
		var tr: Array = m.get("trail", [])                 # a smoke trail: where it has been
		tr.push_front(m["p"])
		if tr.size() > 26:
			tr.pop_back()
		m["trail"] = tr
		if m["mine"] and rel.length() < 150.0 and not m.get("checked", false):
			m["checked"] = true
			if c["special"] == "point_defence" and rng.randf() < 0.5:
				m["hit"] = true
				booms.append({"p": m["p"], "life": 0.5, "size": 16.0})
				Sound.play_var("sp_boom", 2, -5.0)
				_say("Their point-defence guns shot down your missile.")
				continue
			if c["special"] == "decoy" and rng.randf() < 0.5:
				m["hit"] = true
				booms.append({"p": m["p"] + rel.orthogonal().normalized() * 60.0, "life": 0.5, "size": 16.0})
				_say("Your missile chased a lantern decoy and missed.")
				continue
		if rel.length() < 14.0 and lantern != null:
			m["hit"] = true
			booms.append({"p": tgt["p"], "life": 0.6, "size": 22.0})
			Sound.play_var("sp_boom", 2, -4.0)
			spm.kill(lantern)
			_say("Your missile chased a lantern: the seeker locks on the hottest thing it sees.")
			continue
		if rel.length() < 14.0:
			m["hit"] = true
			booms.append({"p": tgt["p"], "life": 0.7, "size": 28.0})
			Sound.play_var("sp_boom", 2, 3.0)
			if m["mine"]:
				_hit_them(float(m["mj"]), "Missile hit: %.1f MJ" % float(m["mj"]))
			else:
				_hit_me(float(m["mj"]), "Missile hit: %.1f MJ" % float(m["mj"]))
		elif rel.length() > 1400.0 or (float(m["dv"]) <= 0.0 and rv.dot(rel) > 0.0 and rel.length() > 200.0):
			m["hit"] = true
			if m["mine"]:
				_say("Missile out of Δv — it coasts past.")
	missiles = missiles.filter(func(x): return not x.get("hit", false))

func _readout(r: float) -> String:
	var s = GameState.ship
	var lines := [
		"CONTACT: %s%s" % [(c["name"] if scanned or not bool(c["talks"]) or hails > 0 else "unknown ship"), ("  (%s %s)" % [String(c.get("race", "")).capitalize(), StarChartS.class_of(String(c["id"]))]) if scanned and StarChartS.class_of(String(c["id"])) != "other" else ""],
		"Range %d m   closing %d m/s" % [int(r), int(-(them["v"] - me["v"]).dot(_rel(me["p"], them["p"]).normalized()))],
		"Posture: %s" % ("HOSTILE" if hostile else ("wary (trust %d)" % int(trust) if bool(c["talks"]) else "?")),
	]
	if dead:
		lines.append("DEAD IN SPACE: reactor back in %d s" % int(maxf(0.0, stun_t)))
	elif board_ready():
		lines.append("READY TO BOARD: B (pods reach %d m)" % int(POD_RANGE))
	if my_dead_t > 0.0:
		lines.append("OUR REACTOR IS DOWN: %d s" % int(my_dead_t))
	if scanned:
		lines.append("Their hull %d MJ  shields %d MJ" % [int(maxf(0.0, float(them["hull"]))), int(them["shield"]) if them["up"] else 0])
		lines.append("Their push %.1f m/s²  turn %d°/s" % [float(c["accel"]), int(c["turn_dps"])])
	lines.append("")
	lines.append("YOUR SHIP  %.0f t   push %.0f m/s²" % [s.total_mass_t(), _my_acc()])
	lines.append("Engines L %d%% R %d%%   " % [int(float(eng_me["L"]) * 100.0), int(float(eng_me["R"]) * 100.0)] + ("warp %d%%" % int(warp_t / WARP_S * 100.0) if warp_t > 0.0 else ""))
	lines.append("Turn %d°/s   speed %d m/s" % [int(_my_turn()), int(me["v"].length())])
	if s.grav_store_mj() > 0.0:
		lines.append("Antigravity %d / %d MJ  (hold Shift)%s" % [int(maxf(0.0, grav_mj)), int(s.grav_store_mj()), ("  ON ×%.2f" % _grav_x()) if grav_on else ""])
	lines.append("Hull %d%%   armour −%d%%" % [int(s.hull), int(s.armour() * 100.0)])
	lines.append("Crew: Nav L%d +%d°/s  Sci L%d +%d m  Eng L%d" % [s.skill("Navigation"), 6 * (s.skill("Navigation") - 1), s.skill("Science"), 12 * (s.skill("Science") - 1), s.skill("Engineering")])
	for k in sys_out:
		if float(sys_out[k]) > 0.0:
			lines.append("! %s out: repair %d s" % [SYS_NAME[k], int(ceil(float(sys_out[k])))])
	lines.append("Shields %s %d / %d MJ" % ["UP" if me["up"] else "down", int(me["shield"]), int(s.shield_mj())])
	lines.append("")
	lines.append("WEAPONS")
	for k in s.HARDPOINTS:                                   # two hardpoints: what each holds
		var key: String = ["Space", "E"][k]
		match s.slot_group(k):
			"laser":
				lines.append("%d (%s): laser %d MW, fires ahead" % [k + 1, key, int(s.slot_laser_mw(k))])
				lines.append("  %.1f MJ a hit here (reach %d m)" % [PE.laser_hit_mj(s.slot_laser_mw(k), r, PULSE_S, _my_full_m()), int(LASER_MAX_M)])
			"missile":
				lines.append("%d (%s): missiles %d MJ ×%d" % [k + 1, key, int(s.slot_missile(k, "missile_mj")), s.missiles])
			"cannon":
				var bw: Dictionary = s.slot_bolt(k)
				lines.append("%d (%s): %s" % [k + 1, key, s.module_table[s.hardpoints()[k]]["name"]])
				lines.append("  %s%d MJ, there in %.1f s (reach %d m)" % ["%d × " % int(bw["n"]) if int(bw["n"]) > 1 else "", int(bw["mj"]), r / float(bw["speed"]), int(float(bw["range_m"]) * 1.4)])
			_:
				lines.append("%d (%s): empty (Ship & TV Yard)" % [k + 1, key])
	lines.append("F: shields %s" % ("fitted" if s.shield_mj() > 0.0 else "none fitted"))
	lines.append("R: power to %s" % String(POWER[power]["name"]).to_lower())
	if not s.armed():
		lines.append("Unarmed: hold G to warp out,")
		lines.append("or HAIL and talk.")
	if paused:
		lines.append("❚❚ PAUSED (P)")
	return UI.words("\n".join(lines))

func _say(text: String) -> void:
	text = UI.words(text)
	if "--fightdemo" in OS.get_cmdline_user_args() or "--fightlog" in OS.get_cmdline_user_args():
		print("%5.1f  me %d/%d them %d/%d  %s" % [t, int(GameState.ship.hull), int(me["shield"]), int(them["hull"]), int(them["shield"]), text])
	log_lines.append(text)
	if log_lines.size() > 4:
		log_lines.pop_front()

# --- drawing ---------------------------------------------------------------

func _w2s(p: Vector2, cam: Vector2) -> Vector2:
	return VIEW.get_center() + _rel(cam, p) * zoom

func _draw() -> void:
	var ci := get_canvas_item()
	# camera halfway between the ships (across the wrap), zoomed so both fit (Star Control style)
	var gap := _rel(me["p"], them["p"])
	var cam: Vector2 = _wrap(me["p"] + gap * 0.5)
	if shake > 0.01:                                         # a little camera shake on heavy hits and kills
		cam += Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * shake * 5.0 / maxf(zoom, 0.05)
	var want := clampf(minf(VIEW.size.x / (absf(gap.x) + 320.0), VIEW.size.y / (absf(gap.y) + 240.0)), 0.07, 1.0)
	if away_t >= 0.0:                                        # leaving: the picture closes in on our own ship
		cam = _wrap(cam + _rel(cam, me["p"]) * smoothstep(0.0, 0.6, away_t))
		want = 1.0
	zoom = lerpf(zoom, want, 1.0 - exp(-minf(get_process_delta_time(), 0.1) * 3.2))      # one smooth glide, the same at any frame rate
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var bw := 1000.0
	var off := Vector2(fposmod(cam.x * 0.03, 200.0), fposmod(cam.y * 0.03, 120.0))
	back_cam = cam
	if back != null:
		back_off = off
		back.queue_redraw()
	else:
		_space(self)
	var font := get_theme_default_font()
	# the world in the middle, with a faint ring where its pull is strong
	var pc := _w2s(Vector2.ZERO, cam)
	var pr := PLANET_R * zoom
	if has_planet and not CLASSIC:
		draw_arc(pc, pr * 2.2, 0, TAU, 64, Color(UI.PALE, 0.12), 1.0, true)
	if not has_planet:
		pass
	elif planet_sp != null:
		PlanetShade.place(planet_sp, Rect2(pc - Vector2(pr, pr), Vector2(pr, pr) * 2.0))
	elif planet_tex:
		draw_texture_rect(planet_tex, Rect2(pc - Vector2(pr, pr), Vector2(pr, pr) * 2.0), false)
	else:
		draw_circle(pc, pr, Color(0.4, 0.35, 0.3))
	# drifting rocks
	for rk in rocks:
		var q := _w2s(rk["p"], cam)
		var pts := PackedVector2Array()
		for v in rk["pts"]:
			pts.append(q + (v as Vector2).rotated(float(rk["a"])) * zoom)
		draw_colored_polygon(pts, Color(0.42, 0.38, 0.34))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.62, 0.58, 0.52), 1.0, true)
	var mp := _w2s(me["p"], cam)
	# laser reach, drawn faint round you when you carry one
	if CLASSIC:
		pass
	elif GameState.ship.laser_mw() <= 0.0 and GameState.ship.armed():
		var nose_c := Vector2.from_angle(float(me["head"]))
		draw_line(mp + nose_c * 18.0, mp + nose_c * 44.0, Color(UI.GOLD, 0.5), 1.0, true)
	if GameState.ship.laser_mw() > 0.0 and not CLASSIC:
		draw_arc(mp, _my_full_m() * zoom, 0, TAU, 48, Color(UI.LOGO, 0.25), 1.0, true)
		draw_arc(mp, LASER_MAX_M * zoom, 0, TAU, 72, Color(UI.GOLD, 0.12), 1.0, true)
		# where the laser will go: a short line off the nose
		var nose := Vector2.from_angle(float(me["head"]))
		draw_line(mp + nose * 18.0, mp + nose * (18.0 + 26.0), Color(UI.GOLD, 0.5), 1.0, true)
	for bm in beams:
		var col := Color(0.5, 1.0, 0.6) if bm["mine"] else Color(1.0, 0.35, 0.3)
		var a := _w2s(bm["a"], cam)
		draw_line(a, a + _rel(bm["a"], bm["b"]) * zoom, Color(col, clampf(float(bm["life"]) / PULSE_S, 0.0, 1.0)), 2.0, true)
	for m in missiles:
		var trl: Array = m.get("trail", [])
		for k in range(1, trl.size()):                       # smoke: puffs that widen and fade
			var sa := _w2s(trl[k], cam)
			var fk := float(k) / trl.size()
			draw_circle(sa, 1.0 + fk * 4.0, Color(0.75, 0.75, 0.78, 0.35 * (1.0 - fk)))
		var q := _w2s(m["p"], cam)
		draw_circle(q, 2.0, UI.CREAM if m["mine"] else UI.DANGER)
		if float(m["dv"]) > 0.0:
			draw_line(q, q - m["v"].normalized() * 6.0, Color(1, 0.7, 0.3, 0.8), 1.5)
	if not ally.is_empty():
		var ap := _w2s(ally["p"], cam)
		_draw_ship(ally_tex, ap, float(ally["head"]), Color(0.85, 1.0, 0.88), false, maxf(8.0, 22.0 / PX_PER_M * zoom))
		draw_string(font, ap + Vector2(-10, -12), "ally", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.LOGO)
		if float(ally.get("said_t", 0.0)) > 0.0 and VIEW.grow(-10.0).has_point(ap):
			UI.speech(self, font, ap + Vector2(0, -20), String(ally["said"]), true, float(ally["said_t"]))
	var their_px := maxf(15.0, them_h / PX_PER_M * zoom)
	if outcome != "won":
		var tp := _w2s(them["p"], cam)
		if not dead:
			_draw_twin_flames(tp, float(them["head"]), their_px, them_tex, pods_them, eng_them, Color(1.0, 0.72, 0.45))
		_draw_ship(them_tex, tp, float(them["head"]), Color(0.45, 0.42, 0.5) if dead else Color.WHITE, them["up"], their_px)
		if not dead:
			_draw_side_puffs(tp, float(them["head"]), their_px, them_tex, side_them, eng_them)
		if hostile:
			if not CLASSIC: _bars(tp + Vector2(0, their_px * 0.62 + 5.0), float(them["hull"]) / maxf(1.0, float(c["hull_mj"])), float(them["shield"]) / maxf(1.0, float(c["shield_mj"])), them["up"])
		if spm:
			spm.draw(cam, font)
			var sl: String = spm.hud_line()
			if sl != "":
				draw_string_outline(font, Vector2(VIEW.position.x + 8, VIEW.position.y + 44), sl, HORIZONTAL_ALIGNMENT_LEFT, VIEW.size.x - 16, 9, 3, Color(0, 0, 0, 0.8))
				draw_string(font, Vector2(VIEW.position.x + 8, VIEW.position.y + 44), sl, HORIZONTAL_ALIGNMENT_LEFT, VIEW.size.x - 16, 9, Color(1.0, 0.75, 0.35) if spm.phase() == "tell" else Color(0.5, 1.0, 0.6))
		if ram_state in ["spool", "dash"]:
			# the telegraph: the locked path, the prow glowing as the charge builds, and the maths
			var k: float = 1.0 if ram_state == "dash" else clampf(1.0 - ram_t / Ram.SPOOL_S, 0.0, 1.0)
			var path_end: Vector2 = tp + ram_dir * 900.0 * zoom
			draw_dashed_line(tp, path_end, Color(1.0, 0.3, 0.2, 0.4 + 0.5 * k), 2.0, 8.0)
			var halfw: float = Ram.clear_distance(2.0 * _my_radius_m(), 2.0 * _their_radius_m()) * zoom
			draw_line(tp + ram_dir.orthogonal() * halfw, path_end + ram_dir.orthogonal() * halfw, Color(1.0, 0.3, 0.2, 0.2), 1.0)
			draw_line(tp - ram_dir.orthogonal() * halfw, path_end - ram_dir.orthogonal() * halfw, Color(1.0, 0.3, 0.2, 0.2), 1.0)
			var gl: float = their_px * (0.5 + 0.8 * k)
			draw_texture_rect(glow_tex, Rect2(tp + ram_dir * their_px * 0.5 - Vector2(gl, gl) * 0.5, Vector2(gl, gl)), false, Color(1.0, 0.45, 0.2, 0.6 + 0.4 * k))
			var line := _ram_hud_line()
			draw_string_outline(font, Vector2(VIEW.position.x + 8, VIEW.position.y + 44), line, HORIZONTAL_ALIGNMENT_LEFT, VIEW.size.x - 16, 9, 3, Color(0, 0, 0, 0.8))
			draw_string(font, Vector2(VIEW.position.x + 8, VIEW.position.y + 44), line, HORIZONTAL_ALIGNMENT_LEFT, VIEW.size.x - 16, 9, Color(1.0, 0.45, 0.3))
		if dead:
			# dead in space: dark, a few sparks, a ring that shows the reactor restart
			var k := clampf(stun_t / DEAD_S, 0.0, 1.0)
			draw_arc(tp, their_px * 0.8, -PI * 0.5, -PI * 0.5 + TAU * k, 40, Color(1.0, 0.75, 0.3, 0.7), 1.5, true)
			if fmod(t, 0.7) < 0.12:
				draw_circle(tp + Vector2(sin(t * 13.0), cos(t * 7.0)) * their_px * 0.3, 2.0, Color(1, 0.9, 0.5))
		if hostile:
			draw_arc(tp, their_px * 0.62, -0.4, 0.4, 6, UI.DANGER, 1.0)
			draw_arc(tp, their_px * 0.62, PI - 0.4, PI + 0.4, 6, UI.DANGER, 1.0)
		if burn_t > 0.0:
			draw_texture_rect(glow_tex, Rect2(tp - Vector2.from_angle(float(them["head"])) * their_px * 0.5 - Vector2(7, 7), Vector2(14, 14)), false, Color(1.0, 0.6, 0.3))
	for b in bolts:
		var bq := _w2s(b["p"], cam)
		var bc: Color = b.get("col", CloseCombat.RACE_COL.get(c["race"], Color(1, 0.6, 0.3)))
		var tail: Vector2 = -Vector2(b["v"]).normalized() * clampf(Vector2(b["v"]).length() * 0.06, 6.0, 18.0)
		draw_line(bq, bq + tail, Color(bc, 0.55), 3.0, true)          # a tracer streak behind each bolt
		draw_texture_rect(glow_tex, Rect2(bq - Vector2(5, 5), Vector2(10, 10)), false, bc)
		draw_circle(bq, 1.5, Color(1, 1, 0.9))
	if outcome != "lost":
		var my_px := maxf(16.0, 30.0 / PX_PER_M * zoom) * float(GameState.ship.hull_spec()["size"])
		if away_t >= 0.0:
			_away_draw(mp, my_px)
		elif "--trackme" in OS.get_cmdline_user_args():     # demo: where our ship is on screen, for a close-up clip
			print("ME %d %.0f %.0f L %.2f R %.2f SL %.2f SR %.2f" % [Engine.get_frames_drawn(), mp.x, mp.y, float(eng_me["L"]), float(eng_me["R"]), float(eng_me["SL"]), float(eng_me["SR"])])
		if away_t >= 0.0:
			pass
		elif outcome == "" or thrusting:
			# a flame at each engine pod, each as big as that engine's own push
			_draw_twin_flames(mp, float(me["head"]), my_px, ship_tex, pods_me, eng_me, Color(0.6, 0.8, 1.0))
			if retro_on:                 # the weak reverse thrusters glow in the nose
				var nose := Vector2.from_angle(float(me["head"]))
				for sd in [-1.0, 1.0]:
					var q: Vector2 = mp + nose * my_px * 0.48 + nose.orthogonal() * sd * my_px * 0.12
					draw_texture_rect(glow_tex, Rect2(q - Vector2(4, 4), Vector2(8, 8)), false, Color(0.6, 0.8, 1.0, 0.8))
		if away_t < 0.0:
			_draw_ship(ship_tex, mp, float(me["head"]), Color.WHITE, me["up"], my_px)
		if outcome == "":
			_draw_side_puffs(mp, float(me["head"]), my_px, ship_tex, side_me, eng_me)
		if hostile and away_t < 0.0:
			if not CLASSIC: _bars(mp + Vector2(0, my_px * 0.62 + 5.0), GameState.ship.hull / 100.0, float(me["shield"]) / maxf(1.0, GameState.ship.shield_mj()), me["up"])
		if grav_on and away_t < 0.0:                       # the antigravity hold: a violet shimmer round the hull
			for k in 3:
				var rr: float = my_px * (0.62 + 0.1 * k + 0.05 * sin(Time.get_ticks_msec() * 0.012 + k))
				draw_arc(mp, rr, 0.0, TAU, 40, Color(0.72, 0.5, 1.0, 0.55 - 0.15 * k), 1.5)
		if warp_t > 0.0:
			draw_arc(mp, my_px * (1.2 - warp_t / WARP_S * 0.6), 0, TAU, 40, Color(0.7, 0.9, 1.0, 0.8), 2.0, true)
	# boarding pods crossing; a grapple run shows a countdown ring and their hooks
	var tp2 := _w2s(them["p"], cam)
	for pd in pods:
		var kp := clampf(float(pd["t"]) / float(pd["total"]), 0.0, 1.0)
		if kp > 0.0:
			var pp: Vector2 = mp.lerp(tp2, kp) + (tp2 - mp).orthogonal().normalized() * sin(kp * PI) * 10.0 * (1.0 + float(pd["total"]) * 0.0)
			# a small capsule nose-first, with its engine flame behind
			var dirp: Vector2 = (tp2 - mp).normalized()
			var side_v: Vector2 = dirp.orthogonal()
			var nose: Vector2 = pp + dirp * 4.0
			var tailp: Vector2 = pp - dirp * 3.0
			draw_colored_polygon(PackedVector2Array([nose, pp + side_v * 2.2, tailp + side_v * 1.8, tailp - side_v * 1.8, pp - side_v * 2.2]), Color(0.85, 0.88, 0.9))
			draw_line(pp - side_v * 1.6, pp + side_v * 1.6, Color(0.95, 0.75, 0.25), 1.0)
			var fl := 4.0 + 2.0 * sin(t * 40.0 + float(pd["total"]))
			draw_texture_rect(glow_tex, Rect2(tailp - dirp * fl * 0.6 - Vector2(fl, fl) * 0.5, Vector2(fl, fl)), false, Color(0.5, 0.8, 1.0, 0.9))
	if grab_t >= 0.0:
		var kg := clampf(grab_t / grab_secs(), 0.0, 1.0)
		draw_arc(mp, 22.0, -PI * 0.5, -PI * 0.5 + TAU * kg, 40, UI.DANGER, 2.0, true)
		draw_dashed_line(tp2, mp, Color(UI.DANGER, 0.6), 1.0, 4.0)
		draw_string(font, mp + Vector2(-34, -26), "GRAPPLE %.1f s" % grab_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.DANGER)
	for bo in booms:
		var sz := float(bo["size"]) * zoom * 2.0 * (1.2 - float(bo["life"]) * 0.3)
		draw_texture_rect(glow_tex, Rect2(_w2s(bo["p"], cam) - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 1, 1, clampf(float(bo["life"]), 0.0, 1.0)))
	_fx_draw(cam, font)
	last_cam = cam
	if fx_add:
		fx_add.queue_redraw()
	_chase_draw(cam, font)
	_banner(font)
	# an arrow at the edge if they are off screen
	var tq := _w2s(them["p"], cam)
	if not VIEW.grow(-6).has_point(tq) and outcome == "":
		var dirv := (tq - VIEW.get_center()).normalized()
		var e := VIEW.get_center() + dirv * minf(VIEW.size.x, VIEW.size.y) * 0.46
		draw_colored_polygon(PackedVector2Array([e + dirv * 8.0, e + dirv.orthogonal() * 5.0, e - dirv.orthogonal() * 5.0]), UI.DANGER if hostile else UI.GOLD)
	if wait_t > 0.0:
		var wr := Rect2(VIEW.get_center() - Vector2(110, 18), Vector2(220, 36))
		draw_rect(wr, Color(UI.INK, 0.85))
		draw_rect(wr, UI.GOLD, false, 1.0)
		var txt := "SCANNING..." if wait_kind == "scan" else "HAILING... waiting for a reply"
		draw_string(font, wr.position + Vector2(0, 15), txt, HORIZONTAL_ALIGNMENT_CENTER, 220, 9, UI.GOLD)
		draw_rect(Rect2(wr.position + Vector2(20, 22), Vector2(180.0 * (1.0 - wait_t / WAIT_S), 4)), UI.LOGO)
		draw_string(font, wr.position + Vector2(0, 34), "(the game waits)", HORIZONTAL_ALIGNMENT_CENTER, 220, 6, UI.PALE)
	_hud(font)
	if CLASSIC:
		_panel(font)
	if outcome != "" and GameState.ctx.get("practice", false) and cc == null:
		var sr := Rect2(VIEW.get_center().x - 160, 60, 320, 62)
		draw_rect(sr, Color(UI.INK, 0.9))
		draw_rect(sr, UI.GOLD, false, 1.0)
		var sl := _score_lines()
		for i in sl.size():
			draw_string(font, sr.position + Vector2(0, 14 + i * 13), String(sl[i]), HORIZONTAL_ALIGNMENT_CENTER, 320, 9 if i == 0 else 7, UI.GOLD if i == 0 else (UI.PALE if i == 3 else UI.CREAM))
	if coach >= 0 and coach < COACH.size():
		var cr := Rect2(VIEW.get_center().x - 196, HUD_H + 4, 392, 18)
		draw_rect(cr, Color(UI.INK, 0.88))
		draw_rect(cr, UI.GOLD, false, 1.0)
		draw_string(font, cr.position + Vector2(0, 12), UI.words(COACH[coach]), HORIZONTAL_ALIGNMENT_CENTER, 392, 8, UI.GOLD)
	# message log, bottom left (the [?] cards sit to its right)
	# on touch it sits between the stick and the thumb buttons; wrapped, whole messages only
	var box := LOG_TOUCH if TouchPad.active else LOG_BOX
	var shown: Array = []
	for i in range(log_lines.size() - 1, -1, -1):
		var part := _wrap_log(font, String(log_lines[i]), box.size.x - 14.0)
		if not shown.is_empty() and shown.size() + part.size() > 4:
			break
		shown = part + shown
	if not shown.is_empty():
		var lh := 10.0 * shown.size() + 4.0
		draw_rect(Rect2(box.position.x, box.end.y - lh, box.size.x, lh), Color(UI.INK, 0.55))
		var y := box.end.y - lh + 10.0
		for l in shown:
			draw_string(font, Vector2(box.position.x + 8, y), l, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 12, 8, UI.CREAM)
			y += 10.0
	if sheet_open:
		draw_rect(SHEET, Color(UI.INK, 0.92))
		draw_rect(SHEET, UI.GOLD, false, 1.0)
		draw_string(font, SHEET.position + Vector2(8, 10), UI.words("CONTACT AND WEAPONS  (Tab / i / Esc to close)"), HORIZONTAL_ALIGNMENT_LEFT, SHEET.size.x - 16, 7, UI.GOLD)
		for i in (0 if TouchPad.active else CONTROLS.size()):      # a phone has the pad's own labels
			draw_string(font, Vector2(SHEET.position.x + 8, SHEET.end.y - 14 + i * 8), CONTROLS[i], HORIZONTAL_ALIGNMENT_LEFT, SHEET.size.x - 16, 6, Color(UI.PALE, 0.9))
	UI.strip().draw(ci, UI.BAR)

## --- OpenFX effects (selimagirel/OpenFX, MIT; owner, 21 Dec) ---------------------------------------
## Rune Gate marks the Aethel blink: drawn additively (its dark centre adds nothing, so the ship
## shows through and only the runes glow), tinted Aethel lavender, played in 0.5 s at both ends of
## the jump. Radar is a small looping scope in the top right, tinted HUD green, with the real
## contacts plotted on it.
const RUNE_S := 0.5
const RUNE_TINT := Color("#aaa5ff")
const RADAR_PX := 53.0                       # about 160 px at 1080p (the view is 640 wide, ×3)
const RADAR_RANGE_M := 1200.0
const RADAR_TINT := Color("#5dcc6d")
var rune_frames: Array = []
var radar_frames: Array = []
var runes: Array = []                        # {p, t}
var fx_add: Node2D                           # additive layer for the glow effects
var last_cam := Vector2.ZERO

func _openfx_setup() -> void:
	for i in 28:
		var pth := "res://assets/fx/openfx/rune_gate/%03d.png" % i
		if ResourceLoader.exists(pth):
			rune_frames.append(load(pth))
	for i in 36:
		var pth2 := "res://assets/fx/openfx/radar/%03d.png" % i
		if ResourceLoader.exists(pth2):
			radar_frames.append(load(pth2))
	fx_add = Node2D.new()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	fx_add.material = mat
	fx_add.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fx_add.draw.connect(_draw_add)
	add_child(fx_add)

## a Rune Gate at this world point (the Aethel blink calls it at both ends of the jump)
func rune_gate(p: Vector2) -> void:
	runes.append({"p": p, "t": 0.0})

func _runes_step(delta: float) -> void:
	for r in runes:
		r["t"] = float(r["t"]) + delta
	runes = runes.filter(func(x): return float(x["t"]) < RUNE_S)

func _draw_add() -> void:
	if rune_frames.is_empty():
		return
	for r in runes:
		var k := clampf(float(r["t"]) / RUNE_S, 0.0, 0.999)
		var tex: Texture2D = rune_frames[int(k * rune_frames.size())]
		var q := _w2s(r["p"], last_cam)
		var sz := maxf(40.0, them_h / PX_PER_M * zoom * 2.2)
		fx_add.draw_texture_rect(tex, Rect2(q - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, RUNE_TINT)

## the scope: the looping sweep, then the real contacts (them, drones, missiles) at true bearing and range
func _radar(at: Vector2) -> void:
	if radar_frames.is_empty():
		return
	var tex: Texture2D = radar_frames[int(fmod(t * 24.0, float(radar_frames.size())))]
	var rect := Rect2(at, Vector2(RADAR_PX, RADAR_PX))
	draw_texture_rect(tex, rect, false, Color(RADAR_TINT, 0.9))
	var c0 := rect.get_center()
	var rad := RADAR_PX * 0.42
	var plot := func(p: Vector2, col: Color, size: float):
		var rel: Vector2 = _rel(me["p"], p)
		var d := minf(rel.length() / RADAR_RANGE_M, 1.0)
		draw_circle(c0 + rel.normalized() * d * rad, size, col)
	if outcome != "won":
		plot.call(them["p"], UI.DANGER if hostile else UI.GOLD, 1.6)
	if spm:
		for dr in spm.drones:
			plot.call(dr["p"], Color(1.0, 0.7, 0.3), 0.8)
	for m in missiles:
		plot.call(m["p"], Color(0.9, 0.95, 1.0) if m["mine"] else Color(1.0, 0.5, 0.4), 0.7)
	draw_circle(c0, 1.2, Color.WHITE)
	draw_string(get_theme_default_font(), rect.position + Vector2(2, RADAR_PX - 2), "%d m" % int(RADAR_RANGE_M), HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(RADAR_TINT, 0.9))

## --- the overlay (owner, 20 Dec: the right-hand panel goes; the battle gets the whole width) ---
const LOG_BOX := Rect2(4, 261, 362, 44)           # clear of the [?] cards on its right
const LOG_TOUCH := Rect2(126, 261, 326, 44)      # clear of STEER on the left and FIRE 2 / WARP on the right

func _wrap_log(font: Font, text: String, w: float) -> Array:
	var out: Array = [""]
	for word in text.split(" "):
		var trial: String = word if out[-1] == "" else out[-1] + " " + word
		if out[-1] != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > w:
			out.append(word)
		else:
			out[-1] = trial
	return out

const SHEET := Rect2(372, 28, 262, 252)
const CONTROLS := ["← → turn   ↑ thrust   ↓ reverse   X brake   Space / E fire   Q missile", "F shields   R power   G warp (hold)   B board   P pause   Tab this sheet"]
var sheet_open := false
var sheet_btn: Button

func _toggle_sheet() -> void:
	sheet_open = not sheet_open
	info.visible = sheet_open
	if sheet_open:
		move_child(info, -1)
	queue_redraw()

## a small hull bar with the shield bar over it, for the overlay
func _hud_bar(p: Vector2, w: float, hull_k: float, shield_k: float, shield_up: bool) -> void:
	draw_rect(Rect2(p, Vector2(w, 3)).grow(1.0), Color(0, 0, 0, 0.6))
	var hk := clampf(hull_k, 0.0, 1.0)
	draw_rect(Rect2(p, Vector2(w * hk, 3)), UI.LOGO if hk > 0.5 else (UI.GOLD if hk > 0.25 else UI.DANGER))
	if shield_up:
		draw_rect(Rect2(p + Vector2(0, 4), Vector2(w * clampf(shield_k, 0.0, 1.0), 2)), Color(0.45, 0.75, 1.0))

## The side panel: a card for them (top) and a card for us, each with the ship, a HULL bar on its left and a
## SHIELD bar on its right in blocks, and two or three short lines. Messages go underneath (on a phone they
## keep their place between the thumbs, and the panel stops above the thumb buttons).
func _panel(font: Font) -> void:
	var s = GameState.ship
	var nm: String = c["name"] if (scanned or not bool(c["talks"]) or hails > 0) else "Unknown ship"
	var their_lines: Array = []
	if dead:
		their_lines.append("DEAD IN SPACE %d s" % int(maxf(0.0, stun_t)))
	elif board_ready():
		their_lines.append("BOARD: tap it" if TouchPad.active else "BOARD: B")
	elif scanned:
		their_lines.append("hull %d  sh %d MJ" % [int(maxf(0.0, float(them["hull"]))), int(them["shield"]) if them["up"] else 0])
	var top := HUD_H + 4.0
	_card(font, Rect2(Vector2(foe_card_x(), top), Vector2(CARD.x, CARD.y - 9.0 * (2 - their_lines.size()))), nm, them_tex, UI.DANGER if hostile else UI.GOLD,
		float(them["hull"]) / maxf(1.0, float(c["hull_mj"])), float(them["shield"]) / maxf(1.0, float(c["shield_mj"])) if them["up"] else 0.0, their_lines, [])
	var our_lines: Array = ["REACTOR DOWN %d s" % int(my_dead_t) if my_dead_t > 0.0 else "%d m/s  %s" % [int(Vector2(me["v"]).length()), String(POWER[power]["name"]).to_lower()]]
	if not me["up"]:
		our_lines.append("shields DOWN")
	var mine := Rect2(Vector2(VIEW.end.x - CARD.x - 22.0, top), Vector2(CARD.x, CARD.y - 9.0 * (2 - our_lines.size())))      # clear of the [i] button
	_card(font, mine, "YOUR SHIP", ship_tex, UI.LOGO, float(s.hull) / 100.0, float(me["shield"]) / maxf(1.0, s.shield_mj()) if me["up"] else 0.0, our_lines, [])
	# the radar: bottom right; on a phone the thumb buttons are there, so it sits under our card
	if TouchPad.active:
		_radar(Vector2(mine.end.x - RADAR_PX, mine.end.y + 4.0))
	else:
		_radar(Vector2(VIEW.end.x - RADAR_PX - 4.0, VIEW.end.y - RADAR_PX - 4.0))

func _card(font: Font, r: Rect2, title: String, tex: Texture2D, edge: Color, hull_k: float, shield_k: float, lines: Array, lit: Array) -> void:
	draw_rect(r, Color(Color("#141c18"), 0.78))
	draw_rect(r, Color(edge, 0.7), false, 1.0)
	draw_string(font, r.position + Vector2(2, 9), title, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 4, 6, edge.lightened(0.25))
	var text_h := 9.0 * lines.size() + 11.0
	var pic := Rect2(r.position + Vector2(16, 13), Vector2(r.size.x - 32, r.size.y - 13 - text_h))
	if tex != null:
		var k := minf(pic.size.x * 0.8 / tex.get_width(), pic.size.y * 0.86 / tex.get_height())
		var sz := Vector2(tex.get_width(), tex.get_height()) * k
		draw_texture_rect(tex, Rect2(pic.get_center() - sz * 0.5, sz), false, Color(1, 1, 1, 1.0 if hull_k > 0.0 else 0.4))
	_blocks(Rect2(r.position + Vector2(4, 13), Vector2(9, pic.size.y)), hull_k, UI.LOGO if hull_k > 0.5 else (UI.GOLD if hull_k > 0.25 else UI.DANGER))
	_blocks(Rect2(Vector2(r.end.x - 13, r.position.y + 13), Vector2(9, pic.size.y)), shield_k, Color(0.4, 0.72, 1.0))
	draw_string(font, Vector2(r.position.x + 3, pic.end.y + 7), "HULL", HORIZONTAL_ALIGNMENT_LEFT, 40, 5, UI.PALE)
	draw_string(font, Vector2(r.end.x - 43, pic.end.y + 7), "SHIELD", HORIZONTAL_ALIGNMENT_RIGHT, 40, 5, UI.PALE)
	var y := pic.end.y + 17.0
	for i in lines.size():
		var on: bool = i >= lit.size() or bool(lit[i])
		var x := r.position.x + 5.0
		if i > 0 and not lit.is_empty():
			draw_circle(Vector2(x + 2, y - 2.5), 2.0, UI.LOGO if on else Color(UI.PALE, 0.35))
			x += 8.0
		draw_string(font, Vector2(x, y), String(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, r.end.x - x - 3, 6, UI.CREAM if on else Color(UI.PALE, 0.6))
		y += 9.0

## a bar of ten blocks that empties from the top, as on the old cartridge
func _blocks(r: Rect2, k: float, col: Color) -> void:
	var n := 10
	var bh := r.size.y / n
	var on := int(ceil(clampf(k, 0.0, 1.0) * n - 0.001))
	for i in n:
		var br := Rect2(r.position.x, r.end.y - (i + 1) * bh + 1.0, r.size.x, bh - 1.5)
		draw_rect(br, col if i < on else Color(col, 0.13))

## the vital numbers in a slim band along the top: them (left), us (right), weapons below
func _hud(font: Font) -> void:
	var s = GameState.ship
	draw_rect(Rect2(0, 0, VIEW.size.x, HUD_H), Color(UI.INK, 0.55))
	var to := _rel(me["p"], them["p"])
	var r := to.length()
	var closing := -(Vector2(them["v"]) - Vector2(me["v"])).dot(to.normalized())
	var nm: String = c["name"] if (scanned or not bool(c["talks"]) or hails > 0) else "unknown ship"
	var col := UI.DANGER if hostile else UI.CREAM
	# them
	draw_string(font, Vector2(6, 9), nm, HORIZONTAL_ALIGNMENT_LEFT, 120, 7, col)
	_hud_bar(Vector2(128, 4), 50, float(them["hull"]) / maxf(1.0, float(c["hull_mj"])), float(them["shield"]) / maxf(1.0, float(c["shield_mj"])), bool(them["up"]))
	var their_txt := "%d m  %s%d m/s" % [int(r), "closing " if closing >= 0.0 else "opening ", int(absf(closing))]
	if scanned:
		their_txt += "   hull %d  sh %d MJ" % [int(maxf(0.0, float(them["hull"]))), int(them["shield"]) if them["up"] else 0]
	if dead:
		their_txt += "   DEAD IN SPACE %d s" % int(maxf(0.0, stun_t))
	elif board_ready():
		their_txt += "   BOARD: B"
	draw_string(font, Vector2(184, 9), their_txt, HORIZONTAL_ALIGNMENT_LEFT, 250, 7, UI.CREAM)
	# us
	var us_x := VIEW.end.x - 196.0
	if not CLASSIC: draw_string(font, Vector2(us_x, 9), "US", HORIZONTAL_ALIGNMENT_LEFT, 20, 7, UI.LOGO)
	if not CLASSIC: _hud_bar(Vector2(us_x + 16, 4), 50, float(s.hull) / 100.0, float(me["shield"]) / maxf(1.0, s.shield_mj()), bool(me["up"]))
	var us_txt := "%d m/s  hull %d%%" % [int(Vector2(me["v"]).length()), int(s.hull)]
	if my_dead_t > 0.0:
		us_txt = "REACTOR DOWN %d s" % int(my_dead_t)
	if not CLASSIC: draw_string(font, Vector2(us_x + 70, 9), us_txt, HORIZONTAL_ALIGNMENT_LEFT, 108, 7, UI.CREAM)
	# weapons: readiness and reach
	var wx := 6.0
	for k in s.HARDPOINTS:
		var key: String = ["Space", "E"][k]
		var cdv: float = float(me.get(SLOT_CD[k], 0.0))
		var txt := ""
		var ready := false
		match s.slot_group(k):
			"laser":
				ready = cdv <= 0.0 and my_dead_t <= 0.0
				var mj: float = PE.laser_hit_mj(s.slot_laser_mw(k), r, PULSE_S, _my_full_m()) * Collide.point_blank_k(r)
				txt = "%d LASER (%s) %s  %.1f MJ here, reach %d m" % [k + 1, key, "READY" if ready else "charging", mj, int(LASER_MAX_M)]
			"missile":
				ready = float(me.get(["mcd", "mcd2"][k], 0.0)) <= 0.0 and s.missiles > 0
				txt = "%d MISSILE (%s) ×%d %s" % [k + 1, key, s.missiles, "READY" if ready else ("none left" if s.missiles <= 0 else "loading")]
			"cannon":
				ready = cdv <= 0.0 and my_dead_t <= 0.0
				var cw: Dictionary = s.slot_bolt(k)
				txt = "%d %s (%s) %s  %s%d MJ, reach %d m" % [k + 1, String(s.module_table[s.hardpoints()[k]]["name"]).to_upper(), key, "READY" if ready else "loading",
					"%d×" % int(cw["n"]) if int(cw["n"]) > 1 else "", int(cw["mj"]), int(float(cw["range_m"]) * 1.4)]
			_:
				continue
		draw_circle(Vector2(wx + 2, 18), 2.0, UI.LOGO if ready else Color(UI.PALE, 0.5))
		draw_string(font, Vector2(wx + 7, 21), txt, HORIZONTAL_ALIGNMENT_LEFT, 250, 6, UI.CREAM if ready else UI.PALE)
		wx += 250.0
	if CLASSIC:
		return
	_radar(Vector2(VIEW.end.x - RADAR_PX - 4.0, HUD_H + 4.0))
	var pw := "power: " + String(POWER[power]["name"]).to_lower() + ("   shields DOWN" if not me["up"] else "")
	draw_string(font, Vector2(VIEW.end.x - 140, 21), pw, HORIZONTAL_ALIGNMENT_LEFT, 112, 6, UI.PALE)

## a hull bar (and a shield bar over it) under a ship, so every hit shows where it landed
func _bars(p: Vector2, hull_k: float, shield_k: float, shield_up: bool) -> void:
	var w := 30.0
	var r := Rect2(p - Vector2(w * 0.5, 0), Vector2(w, 3.0))
	draw_rect(r.grow(1.0), Color(0, 0, 0, 0.6))
	var hk := clampf(hull_k, 0.0, 1.0)
	draw_rect(Rect2(r.position, Vector2(w * hk, 3.0)), UI.LOGO if hk > 0.5 else (UI.GOLD if hk > 0.25 else UI.DANGER))
	if shield_up:
		var sr := Rect2(r.position - Vector2(0, 4.0), Vector2(w * clampf(shield_k, 0.0, 1.0), 2.0))
		draw_rect(sr, Color(0.5, 0.8, 1.0, 0.9))

func _draw_twin_flames(p: Vector2, head: float, h: float, tex: Texture2D, pod: Vector2, eng: Dictionary, col: Color) -> void:
	# pod: the right-hand main engine as fractions of the sprite (nose up); the left one is its
	# mirror. Each main engine: a cone of exhaust behind its pod, longer with its throttle
	var w := h * tex.get_width() / tex.get_height()
	var rot := Transform2D(head + PI / 2.0, Vector2.ZERO)
	var back := -Vector2.from_angle(head)
	for sd in [[-1.0, "L"], [1.0, "R"]]:
		var k := float(eng.get(sd[1], 0.0))
		if k < 0.03:
			continue
		var at: Vector2 = p + rot * Vector2(float(sd[0]) * pod.x * w, pod.y * h)
		_flame(at, back, h * (0.15 + 0.6 * k) * (0.88 + 0.12 * sin(t * 40.0 + float(sd[0]))), h * 0.075, col)

func _draw_side_puffs(p: Vector2, head: float, h: float, tex: Texture2D, side: Vector2, eng: Dictionary) -> void:
	# the side thrusters, drawn over the hull so a puff is never hidden: each blows outwards
	var w := h * tex.get_width() / tex.get_height()
	var rot := Transform2D(head + PI / 2.0, Vector2.ZERO)
	var right := Vector2.from_angle(head).rotated(PI / 2.0)
	for sd in [[-1.0, "SL"], [1.0, "SR"]]:
		var k := float(eng.get(sd[1], 0.0))
		if k < 0.06:
			continue
		var at: Vector2 = p + rot * Vector2(float(sd[0]) * side.x * w, side.y * h)
		_flame(at, right * float(sd[0]), h * (0.2 + 0.5 * k) * (0.85 + 0.15 * sin(t * 55.0 + float(sd[0]))), h * 0.05, Color(0.9, 0.95, 1.0))

func _flame(at: Vector2, dir: Vector2, length: float, half_w: float, col: Color) -> void:
	# a cone of exhaust from `at` along `dir`: hot and white at the nozzle, fading to the tip
	var side := dir.orthogonal() * half_w
	draw_polygon(PackedVector2Array([at + side, at - side, at + dir * length]),
		PackedColorArray([Color(col, 0.95), Color(col, 0.95), Color(col, 0.0)]))
	draw_polygon(PackedVector2Array([at + side * 0.45, at - side * 0.45, at + dir * length * 0.5]),
		PackedColorArray([Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.0)]))
	var g := half_w * 3.2
	draw_texture_rect(glow_tex, Rect2(at - Vector2(g, g) * 0.5, Vector2(g, g)), false, Color(col, 0.8))

func _draw_ship(tex: Texture2D, p: Vector2, head: float, tint: Color, shield: bool, h: float) -> void:
	var w := h * tex.get_width() / tex.get_height()
	draw_set_transform(p, head + PI / 2.0, Vector2.ONE)
	draw_texture_rect(tex, Rect2(-w * 0.5, -h * 0.5, w, h), false, tint)
	if tex == ship_tex:
		ShipParts.draw(self, GameState.ship.modules, GameState.ship.module_table, w, h, t)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if shield:
		draw_arc(p, h * 0.75, 0, TAU, 40, Color(0.45, 0.75, 1.0, 0.35 + 0.15 * sin(t * 6.0)), 2.0, true)

# --- demo (recorded) -------------------------------------------------------

var demo_dir := Vector2.ZERO
var demo_talk_t := 0.0
var end_t := 0.0
var cc_t := 0.0
# --- the chase test: stock against fully upgraded, same raider, same start ---------------

var chase_mode := ""             # "", "stock" or "full" (from --chasedemo=)
var chase_trail: Array = []
var chase_their: Array = []
var chase_turned := -1.0
var chase_reach := -1.0
var chase_mark := 0.0
const CHASE_RANGE := 220.0

func _chase_setup() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chasedemo="):
			chase_mode = a.substr(12)
	if chase_mode == "":
		return
	hostile = false
	silent = false
	hail_in = -1.0
	me["p"] = Vector2(-300, 0); me["v"] = Vector2(40, 0); me["head"] = 0.0      # cruising east...
	them["p"] = Vector2(-1000, -320); them["v"] = Vector2(0, 30); them["head"] = PI * 0.5   # ...the raider is behind, going south

func _chase_demo(delta: float) -> void:
	var to: Vector2 = _rel(me["p"], them["p"])
	var r := to.length()
	# the test pilot: match the raider's velocity plus a closing speed, push along the nose
	var want_v: Vector2 = them["v"] + to.normalized() * minf(200.0, (r - CHASE_RANGE * 0.6) * 0.9)
	demo_dir = want_v - Vector2(me["v"])
	if demo_dir.length() < 2.0:
		demo_dir = Vector2.ZERO
	var off := absf(angle_difference(float(me["head"]), to.angle()))
	if chase_turned < 0.0 and off < deg_to_rad(10.0):
		chase_turned = t
	if chase_reach < 0.0 and r < CHASE_RANGE:
		chase_reach = t
	if t >= chase_mark:
		chase_mark = t + 0.1
		chase_trail.append(me["p"])
		chase_their.append(them["p"])
	if (chase_reach > 0.0 and t > chase_reach + 2.0) or t > 30.0:
		var h: Dictionary = GameState.ship.combat_handling()
		print("CHASE %s mass %.0f t push %.0f m/s² turn %.0f °/s  turned %.1f s  in range %.1f s" % [chase_mode, h["mass_t"], _my_acc(), _my_turn(), chase_turned, chase_reach])
		get_tree().quit()

func _chase_draw(cam: Vector2, font: Font) -> void:
	if chase_mode == "":
		return
	var col := Color(0.45, 0.85, 1.0) if chase_mode == "stock" else Color(1.0, 0.75, 0.3)
	for k in range(1, chase_trail.size()):
		draw_line(_w2s(chase_trail[k - 1], cam), _w2s(chase_trail[k], cam), Color(col, 0.75), 2.0, true)
	for k in range(1, chase_their.size()):
		draw_line(_w2s(chase_their[k - 1], cam), _w2s(chase_their[k], cam), Color(1, 0.4, 0.35, 0.5), 1.5, true)
	var s = GameState.ship
	var title := "STOCK SHIP" if chase_mode == "stock" else "UPGRADED: thrusters 5 · armour 2 · antigravity hold 4"
	var x := 10.0
	draw_rect(Rect2(4, 178, 300, 54), Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(x, 189), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)
	draw_string(font, Vector2(x, 200), "Mass %d t%s   push %d m/s²   turn %d °/s" % [int(s.total_mass_t() - (s.cargo_mass_t() if grav_on else 0.0)), " (cargo weightless)" if grav_on else "", int(_my_acc()), int(_my_turn())], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	draw_string(font, Vector2(x, 213), "Time %.1f s     Nose on target: %s" % [t, ("%.1f s" % chase_turned if chase_turned >= 0.0 else "…")], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)
	draw_string(font, Vector2(x, 226), "In gun range (%d m): %s" % [int(CHASE_RANGE), ("%.1f s" % chase_reach if chase_reach >= 0.0 else "…")], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)

## The same manoeuvre for every fit, so the difference is felt: burn east, turn round and burn west,
## then burn north. Same seconds each time; how far and how fast you get is a = F ÷ m.
func _handling_demo() -> void:
	hostile = false
	demo_dir = Vector2.ZERO
	if t < 3.0:
		demo_dir = Vector2(1, 0)
	elif t < 6.0:
		demo_dir = Vector2(-1, 0)
	elif t < 8.5:
		demo_dir = Vector2(0, -1)
	if t > 9.5:
		var h: Dictionary = GameState.ship.combat_handling()
		print("HANDLING mass %.0f t push %.0f m/s² turn %.0f °/s speed now %.0f m/s" % [h["mass_t"], h["acc"], h["turn"], Vector2(me["v"]).length()])
		get_tree().quit()

func _demo() -> void:
	var r: float = _rel(me["p"], them["p"]).length()
	demo_dir = Vector2.ZERO
	demo_throttle = 1.0
	match demo_step:
		0:
			if t > 1.5: demo_step = 1; _scan()
		1:
			if t > 4.0: demo_step = 2; _hail_menu()
		2:
			if t > 5.5:
				demo_step = 3
				if talk: talk._close()
				_hail("friendly")
		3:
			if t > 8.5: demo_step = 4; _toggle_shields()
		4:
			if t > 11.0: demo_step = 5; _toggle_arm()
		5:
			if hostile and not me["up"]: _toggle_shields()
			if hostile and not me["armed"]: _toggle_arm()
			var board := "--board" in OS.get_cmdline_user_args() or stun_t > 0.0
			# boarding the Black Flag / X4 way: once she is ready and the odds are fair, send pods
			var busy := false
			var want_board := board_ready() and float(board_odds()["ratio"]) >= 0.9
			if want_board and pods.is_empty() and r >= POD_RANGE:
				busy = false
			if want_board and pods.is_empty() and r < POD_RANGE and "--showplan" in OS.get_cmdline_user_args():
				if plan_box == null:
					_board_plan()                     # recorded demo: show the plan panel and wait
				busy = true
			elif want_board and pods.is_empty() and r < POD_RANGE:
				print("BOARD ODDS ", board_odds())
				_launch_pods()
				busy = true
			elif grab_t >= 0.0 and not board and GameState.ship.hull < 50.0:    # healthy: let them come and fight inside
				demo_dir = _rel(them["p"], me["p"]).normalized()     # burn away from a grapple run
				busy = true
			if busy:
				pass
			if not busy and not want_board and not board and GameState.ship.missiles > 0 and r > 150.0 and r < 420.0 and t - float(get_meta("mt", 0.0)) > 2.5:
				set_meta("mt", t)
				_fire_missile()
			var still: bool = (dead or stun_t > 0.0) and not want_board and not "--board" in OS.get_cmdline_user_args()
			if not busy and still:
				# a helpless ship we can't board: stop about 200 m off (v = √(2as)) and put everything into her
				var line: Vector2 = _rel(me["p"], them["p"])
				var vrel: Vector2 = Vector2(me["v"]) - Vector2(them["v"])
				var stop_v := sqrt(2.0 * maxf(0.0, r - 200.0) * _my_acc() * 0.3) if r > 200.0 else -20.0
				var dv2: Vector2 = line.normalized() * minf(stop_v, 170.0) - vrel
				demo_dir = dv2 if dv2.length() > 14.0 else line
				demo_throttle = 1.0 if dv2.length() > 14.0 else 0.0
				if r < LASER_MAX_M and absf(angle_difference(float(me["head"]), line.angle())) < AIM_CONE:
					_fire_laser()
				if GameState.ship.missiles > 0 and r > 150.0 and r < 450.0 and t - float(get_meta("mt", 0.0)) > 4.0:
					set_meta("mt", t)
					_fire_missile()
			elif not busy and dead and not want_board and r > 260.0:
				# (audit P12) a dead ship we will not board: close fast, nose on, and fire from laser reach,
				# not a minute of creeping in at 35 m/s with nothing to shoot
				var to_d: Vector2 = _rel(me["p"], them["p"])
				demo_dir = to_d                       # nose on her the whole way: a strafing pass, then round again
				demo_throttle = 1.0 if r > LASER_MAX_M else 0.0
				if r < LASER_MAX_M and absf(angle_difference(float(me["head"]), to_d.angle())) < AIM_CONE:
					_fire_laser()
			elif not busy and (board or want_board or dead):
				# (a long way off, close at speed; slow to a crawl only for the last few hundred metres)
				var want_v: Vector2 = them["v"] + _rel(me["p"], them["p"]).normalized() * clampf((r - (45.0 if board else 80.0)) * 0.3, -10.0, 35.0 if r < 400.0 else 140.0)
				var dvv: Vector2 = want_v - me["v"]
				demo_dir = dvv if dvv.length() > 1.5 else Vector2.ZERO
				if r < 300.0 and not board and not want_board: _fire_laser()      # a dead ship we will not board: scuttle her
			elif not busy:
				_pilot_dogfight(r)
			if outcome != "": demo_step = 6
		6:
			if t > 60.0 or outcome != "":
				if fmod(t, 1.0) < 0.02:
					pass
	if autopilot:
		return
	if t > 75.0 or (outcome != "" and demo_step == 6 and booms.is_empty()):
		if not get_meta("quit_t", 0.0):
			set_meta("quit_t", t)
		if t - float(get_meta("quit_t")) > 3.0:
			print("FIGHT ", outcome, " hull ", int(GameState.ship.hull), " their hull ", int(them["hull"]), " range ", int(_rel(me["p"], them["p"]).length()), " log ", log_lines)
			get_tree().quit()

## The test pilot dogfights (owner, 19 Dec: "think WWII dogfight"): each race's weakness decides
## where it wants to be (on their tail, inside their turn, or outside their gun range); it dodges
## shots by pushing sideways (a = F ÷ m), aims its nose with a lead, and fires when the nose is on.
const PILOT_RANGE := {"sol": 120.0, "terran": 200.0, "krellid": 260.0, "sylvari": 200.0, "vaurak": 240.0, "aethel": 220.0, "oort": 200.0, "pyre": 180.0}

func _pilot_dogfight(r: float) -> void:
	var s = GameState.ship
	if ram_state in ["spool", "dash"] and "--ramdemo" in OS.get_cmdline_user_args() and ram_charges >= 2:
		demo_dir = _rel(me["p"], them["p"])               # the recorded clip: take the second charge to show a hit and boarding
		demo_throttle = 0.0
		var dl := get_process_delta_time()
		if Vector2(me["v"]).length() > 1.0:              # brake (as X does), so the dash connects
			me["v"] = Vector2(me["v"]) - Vector2(me["v"]).normalized() * minf(Vector2(me["v"]).length(), _my_acc() * 0.6 * dl)
		return
	if ram_state in ["spool", "dash"]:
		# get out of the locked path: push sideways, away from the line (and shoot the prow while it spools)
		var rel_me: Vector2 = _rel(them["p"], me["p"])
		if ram_dodge == 0.0:
			# choose a side once per charge (the side you already lean towards) and stick to it
			var lean: float = rel_me.dot(ram_dir.orthogonal()) + 0.3 * Vector2(me["v"]).dot(ram_dir.orthogonal())
			ram_dodge = 1.0 if lean >= 0.0 else -1.0
		demo_dir = ram_dir.orthogonal() * ram_dodge
		pilot_evade_t = t
		demo_throttle = 1.0
		if ram_state == "spool" and absf(angle_difference(float(me["head"]), (-rel_me).angle())) < AIM_CONE:
			_fire_laser()
		return
	var race := String(c.get("race", "sol"))
	var to: Vector2 = _rel(me["p"], them["p"])
	var want_r: float = PILOT_RANGE.get(race, 260.0)
	# 1. dodge: a bolt or missile about to hit, or a Vaurak charge, means a hard push sideways
	var threat := Vector2.ZERO
	for b in bolts:
		if b["mine"]:
			continue
		var rel: Vector2 = _rel(me["p"], b["p"])
		var rvel: Vector2 = Vector2(b["v"]) - Vector2(me["v"])
		var tca := -rel.dot(rvel) / maxf(1.0, rvel.length_squared())
		if tca > 0.0 and tca < 1.4 and (rel + rvel * tca).length() < 40.0:
			threat = rvel
	if race == "vaurak" and burn_t > 0.0 and r < 700.0:
		threat = Vector2(them["v"]) - Vector2(me["v"])
	# a crash hurts us as much as them (½ μ v²): if contact is under 3 s away, sheer off to pass beside them
	var touch_p := _my_radius_m() + _their_radius_m()
	var closing_p: float = Vector2(Vector2(me["v"]) - Vector2(them["v"])).dot(to.normalized())
	if threat == Vector2.ZERO and grab_t < 0.0 and _crash_coming(to, Vector2(them["v"]) - Vector2(me["v"]), touch_p, _my_turn(), _my_acc()):
		demo_dir = to.normalized().orthogonal()        # rule of the road: turn to your own right and pass side by side
		pilot_evade_t = t
		demo_throttle = 1.0
		if r < LASER_MAX_M and absf(angle_difference(float(me["head"]), to.angle())) < AIM_CONE:
			_fire_laser()                              # a last shot as you pass
		return
	# a boarding pod or an ember drone homing in: turn and burn it before it reaches you
	if spm and threat == Vector2.ZERO:
		var near = null
		var nd := 320.0
		for dr in spm.drones:
			if String(dr["kind"]) in ["pod", "ember"]:
				var dd: float = _rel(me["p"], dr["p"]).length()
				if dd < nd:
					nd = dd
					near = dr
		if near != null:
			var to_d: Vector2 = _rel(me["p"], near["p"])
			demo_dir = to_d
			demo_throttle = 0.3
			pilot_evade_t = t
			if absf(angle_difference(float(me["head"]), to_d.angle())) < 0.12:
				_fire_laser()
			return
	if threat != Vector2.ZERO:
		var side := threat.orthogonal().normalized()
		if side.dot(Vector2.from_angle(float(me["head"]))) < 0.0:
			side = -side
		demo_dir = side
		pilot_evade_t = t
		if t - dodge_said_t > 6.0:
			dodge_said_t = t
			var a: float = _my_acc()
			_say("Dodge! Push %d kN ÷ %d t = %d m/s² sideways: in 1 s that moves you %d m out of the line (s = ½at²)." % [int(s.combat_force_kn()), int(s.total_mass_t()), int(a), int(0.5 * a)])
		return
	# 2. where to be. Slow turners (Krellid, Union): get out of their front arc, onto the beam and
	# round to the tail. Everyone else: hold your best gun range, nose on, and when you overshoot,
	# break off and come round again (boom and zoom). Short guns (Pyre): stay outside their reach.
	if String(_doctrine()["style"]) == "fade" and dstate == "heal":
		want_r = 140.0                                  # they turn tail to heal: chase them down
	var their_fwd := Vector2.from_angle(float(them["head"]))
	var from_them: Vector2 = -to.normalized()
	var in_their_arc: bool = their_fwd.dot(from_them) > 0.55
	var lead_t := r / 900.0
	var aim: Vector2 = to + (Vector2(them["v"]) - Vector2(me["v"])) * lead_t
	var off := absf(angle_difference(float(me["head"]), aim.angle()))
	var closing: float = Vector2(Vector2(me["v"]) - Vector2(them["v"])).dot(to.normalized())
	var to_spot := Vector2.ZERO
	if race in ["krellid", "terran"] or String(c.get("special", "")) == "power":
		power = "weapons" if r < LASER_MAX_M else "balanced"
	elif race in ["sylvari", "aethel"]:
		power = "weapons" if r < LASER_MAX_M else "balanced"
	var my_sp: float = Vector2(me["v"]).length()
	if jink_t > 0.0:
		jink_t -= sim_dt
	elif not pilot_extend and r < 650.0 and my_sp < my_top_now * PILOT_CRUISE_K:
		jink_t = 0.8                                    # a still ship is an easy target: slide out sideways
		var drift_side: float = Vector2(me["v"]).dot(to.normalized().orthogonal())
		if absf(drift_side) > 3.0:
			jink_side = signf(drift_side)               # keep the slide you already have; don't undo it
	if jink_t > 0.0:
		demo_dir = to.normalized().orthogonal() * jink_side + to.normalized() * 0.3
		demo_throttle = 1.0
	elif pilot_extend:
		# extend away on a curve, then come round for the next pass
		demo_dir = _curve_turn(Vector2(me["v"]), -to.normalized() + to.normalized().orthogonal() * 0.35 * tactic_side, my_top_now, to)
		demo_throttle = 1.0
		if r > maxf(pilot_extend_r, want_r * 1.35):
			pilot_extend = false
			pilot_extend_r = 0.0
	elif r > 700.0:
		# run in on a lane beside them, never straight down their throat (cross the T, no head-on crash)
		demo_dir = aim + aim.normalized().orthogonal() * 250.0 * tactic_side
		demo_throttle = 1.0
	elif race in ["krellid", "terran"] and in_their_arc and r < 650.0:
		var side: Vector2 = their_fwd.orthogonal() * (1.0 if their_fwd.orthogonal().dot(from_them) >= 0.0 else -1.0)
		var spot: Vector2 = Vector2(them["p"]) + (side - their_fwd * 0.6).normalized() * want_r
		to_spot = _rel(me["p"], spot)
		var want_v: Vector2 = Vector2(them["v"]) + to_spot.normalized() * clampf(to_spot.length() * 0.9, 0.0, 170.0)
		demo_dir = want_v - Vector2(me["v"])            # swing out of the fan, onto the beam
		demo_throttle = 1.0
		if off < AIM_CONE * 1.5 and r < LASER_MAX_M:
			demo_dir = aim                              # a snap shot as the nose crosses
	else:
		demo_dir = aim                                  # guns on: nose on them, throttle for range
		if r < want_r * 0.55 and closing > 20.0:
			pilot_extend = true                         # overshooting: break off
			pilot_extend_r = want_r * 1.35
		elif r > want_r + 40.0:
			demo_throttle = 1.0 if closing < 70.0 else 0.2
		elif r < want_r - 40.0:
			demo_throttle = 0.0
		else:
			demo_throttle = 0.35 if closing < 0.0 else 0.0
	if "--pilottrace" in OS.get_cmdline_user_args() and fmod(t, 2.0) < 0.017:
		print("TRACE pd %.0f/%.0f t %.0f r %.0f off %.2f ext %s spot %.0f my_v %.0f their_v %.0f throttle %.1f dir %s hull %d/%d sh %d" % [Vector2(me["p"]).length(), Vector2(them["p"]).length(), t, r, off, pilot_extend, to_spot.length(), Vector2(me["v"]).length(), Vector2(them["v"]).length(), demo_throttle, str(demo_dir.round()), int(GameState.ship.hull), int(them["hull"]), int(them["shield"])])
	# 3. fire when the nose is on and they are in reach
	if r < LASER_MAX_M and off < AIM_CONE:
		_fire_laser()
	if s.missiles > 0 and not String(c.get("special", "")) in ["point_defence", "decoy"] and r > 150.0 and r < 450.0 and t - float(get_meta("mt", 0.0)) > 4.0:
		set_meta("mt", t)
		_fire_missile()

func _auto(delta: float) -> void:
	# the test pilot: scan, then fight if attacked, otherwise part ways or slip away
	auto_t += delta
	if outcome != "":
		if auto_t > 2.0 and not has_meta("left"):
			set_meta("left", true)
			print("AUTO encounter %s %s after %d s (first shot at %.1f s, their hull %d%%, passes %d, longest close %.1f s): %s  hull %d" % [c["id"], outcome, int(t), first_shot_t, int(100.0 * float(them["hull"]) / maxf(1.0, float(c["hull_mj"]))), passes, max_close_s, log_lines.back() if log_lines.size() else "", int(GameState.ship.hull)])
			print("AUTO still %.1f s of %.1f s fighting (%.1f%%), spells %d" % [still_total, hostile_t, 100.0 * still_total / maxf(1.0, hostile_t), still_spells.size()])
			if "--stilltrace" in OS.get_cmdline_user_args():
				for sp in still_spells:
					print("  STILL %s at %.1f s for %.1f s: %s" % [sp["who"], float(sp["at"]), float(sp["len"]), sp["why"]])
			if "--fightlog" in OS.get_cmdline_user_args():
				for ln in log_lines:
					print("  log: ", ln)
			if " ".join(OS.get_cmdline_user_args()).contains("--practicetime=") or " ".join(OS.get_cmdline_user_args()).contains("--flagshiptest="):
				get_tree().quit()                  # a timed practice fight: done
				return
			_leave()
		auto_t = 0.0 if not has_meta("ended") else auto_t
		set_meta("ended", true)
		return
	if not scanned and t > 1.0:
		_scan()
	var s = GameState.ship
	if hostile and not s.armed():
		demo_dir = _rel(them["p"], me["p"]).normalized()     # unarmed: run for it
		if not me["up"] and s.shield_mj() > 0.0:
			_toggle_shields()
	elif hostile:
		demo_step = 5
		_demo()
	elif not silent and t > 6.0 and talk == null:
		if trust >= 50.0:
			_parted()
		else:
			demo_dir = _rel(them["p"], me["p"]).normalized()     # slip away
	if t > 240.0 and outcome == "":
		outcome = "fled"
		print("AUTO encounter timed out")

func smoke_test() -> void:
	_scan(true)
	_hail_menu(true)
	if talk:
		talk.smoke_test()
		talk._close()
	_hail("friendly")
	_toggle_shields()
	_toggle_arm()
	_fire_laser()
	_fire_missile()
	_process(0.1)
	_process(0.1)
	_go_hostile()
	_start_close()
	cc.smoke_test()
	_process(0.1)

func _draw_back(c: Control) -> void:
	_space(c)

## Black space with a few small stars, in two depths that slide a little as the fight moves (they stand
## still when the view draws back, so a turn and a drift can be judged against them).
var back_cam := Vector2.ZERO
var star_pts: Array = []
func _space(c: CanvasItem) -> void:
	if not PLAIN_SPACE:
		c.draw_texture_rect(backdrop, Rect2(Vector2(-200, -120) - back_off, Vector2(1000.0, 1000.0 * 9.0 / 16.0)), false)
		return
	c.draw_rect(Rect2(0, 0, 640, 360), Color("#020308"))
	if star_pts.is_empty():
		var sr := RandomNumberGenerator.new()
		sr.seed = 20261228
		for i in 46:
			var far := i % 3 != 0
			star_pts.append({"p": Vector2(sr.randf(), sr.randf()), "tile": 240.0 if far else 480.0, "k": 0.05 if far else 0.1,
				"r": 0.5 if far else (0.8 if sr.randf() < 0.7 else 1.1), "c": [Color(0.75, 0.8, 0.9), Color(0.45, 0.6, 1.0), Color(0.95, 0.92, 0.8)][sr.randi() % 3] * (0.55 if far else 1.0)})
	for st in star_pts:
		var tile: float = st["tile"]                 # the arena is 4800 m: 4800 × k is one tile, so crossing its edge shows no jump
		var q: Vector2 = (st["p"] as Vector2) * tile - back_cam * float(st["k"])
		q = Vector2(fposmod(q.x, tile), fposmod(q.y, tile))
		var x := q.x
		while x < VIEW.end.x:
			var y := q.y
			while y < VIEW.end.y:
				c.draw_circle(Vector2(x, y), float(st["r"]), st["c"])
				y += tile
			x += tile
