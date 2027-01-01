extends Control
## Close combat, FTL-style. Two ships locked in orbit round each other (neither
## can flee), seen from above as
## cutaways: tiled decks, walls, doors, consoles and crew who walk room to room.
## Share the reactor between shields, weapons, engines and oxygen; move crew
## between rooms to man stations, fight fires and repair; vent rooms to space;
## pick an enemy room for your guns; board them. Space pauses (orders still work).
## Knock out enough and they surrender.

const ShipParts = preload("res://src/render/ShipParts.gd")
const UI = preload("res://src/scenes/ui_kit.gd")
const RoomProps = preload("res://src/render/RoomProps.gd")
const Downed = preload("res://src/sim/Downed.gd")
const Locomotion = preload("res://src/sim/Locomotion.gd")
const Strikes = preload("res://src/sim/Strikes.gd")
const StrikeClock = preload("res://src/sim/StrikeClock.gd")
const CombatView3D = preload("res://src/render/CombatView3D.gd")
const Gear = preload("res://src/sim/Gear.gd")
const LootCard = preload("res://src/scenes/LootCard.gd")
const Tactics = preload("res://src/sim/Tactics.gd")
const ShipLayout = preload("res://src/sim/ShipLayout.gd")
const HEAVY_DOOR := 16.0      # a core door's strength: cut at 1 a second (2 with a cutter)
const CORE_CUT_S := 12.0      # cutting in through the hull at the core
const LOCK_CUT := 20.0        # a locked door with no card or code: cut it, 20 at 1 a second (2 with a cutter)
const CRAWL_S := 8.0          # squeezing through a maintenance crawlway round a locked door
const HATCH := 10.0           # a sealed bulkhead hatch: boarders cut it at 1 a second (2 with a cutter); its own crew pass and it reseals
const CK = preload("res://src/scenes/crew_kit.gd")
const STANCES := ["attack", "guard", "grapple"]
const DEAL := {"attack": 1.3, "guard": 0.6, "grapple": 0.0}
const TAKE := {"attack": 1.15, "guard": 0.5, "grapple": 0.4}

const ROOMS := ["BRIDGE", "WEAPONS", "SHIELDS", "O2", "ENGINES", "REACTOR"]
const SYS := ["SHIELDS", "WEAPONS", "ENGINES", "O2"]       # systems that take power
const MW_PER_BAR := 5.0
const ROOM_HP := 3
const MY_BARS := 8
const WALK := 2.0                                          # tiles per second (of fight time): a steady walk
const CLASH := 1.8                                         # close-quarters fights resolve in seconds: damage per second × 1.8
const PACE := 1.0                                          # fight time runs at real time: calm and readable (was 1.8)
const RACE_COL := {"sol": Color(0.9, 0.5, 0.35), "terran": Color(0.75, 0.85, 1.0), "krellid": Color(1.0, 0.7, 0.2),
	"sylvari": Color(0.5, 1.0, 0.45), "vaurak": Color(0.9, 0.35, 0.3), "aethel": Color(0.7, 0.6, 1.0),
	"oort": Color(0.7, 0.9, 1.0), "pyre": Color(1.0, 0.5, 0.1)}
const HOME := {"Navigation": "BRIDGE", "Communications": "WEAPONS", "Science": "SHIELDS", "Medicine": "MEDBAY", "Engineering": "ENGINES"}
const NAMES := {"BRIDGE": "COCKPIT", "BAY": "LOADING BAY", "QUARTERS": "BUNKS", "R1": "AIRLOCK"}
const SHORT := {"BRIDGE": "BRG", "WEAPONS": "WPN", "SHIELDS": "SHD", "O2": "O2", "ENGINES": "ENG", "REACTOR": "RCT"}
const ROLE_COL := {"Navigation": Color(0.95, 0.78, 0.3), "Communications": Color(0.7, 0.55, 0.95), "Science": Color(0.35, 0.75, 0.95),
	"Medicine": Color(0.45, 0.85, 0.5), "Engineering": Color(0.95, 0.55, 0.25)}
# deck plans, drawn nose-right; [x, y, w, h] in tiles; doors join two tiles
const DECKS := {
	# your ship: engines are the hub in the middle, loading bay at the front, cockpit top right
	"S": {"W": 16, "H": 8, "halls": [[0, 4, 6, 1], [9, 4, 3, 1]],
		"rooms": {"LAB": [0, 1, 3, 3], "REACTOR": [3, 1, 3, 3], "QUARTERS": [6, 0, 3, 3], "WEAPONS": [9, 1, 3, 3], "BRIDGE": [12, 0, 3, 3],
			"MEDBAY": [0, 5, 3, 3], "O2": [3, 5, 3, 2], "ENGINES": [6, 3, 3, 3], "COMMS": [6, 6, 3, 2], "SHIELDS": [9, 5, 3, 3], "BAY": [12, 3, 4, 4]},
		"doors": [[1, 3, 1, 4], [2, 2, 3, 2], [4, 3, 4, 4], [1, 5, 1, 4], [2, 5, 3, 5], [4, 5, 4, 4], [5, 4, 6, 4], [7, 2, 7, 3],
			[7, 5, 7, 6], [8, 4, 9, 4], [10, 3, 10, 4], [10, 5, 10, 4], [11, 1, 12, 1], [11, 4, 12, 4], [13, 2, 13, 3], [11, 6, 12, 6]]},
	"A": {"W": 15, "H": 8, "halls": [[3, 3, 10, 2]],
		"rooms": {"ENGINES": [0, 2, 3, 4], "REACTOR": [3, 1, 3, 2], "O2": [3, 5, 3, 2], "SHIELDS": [7, 1, 3, 2], "WEAPONS": [7, 5, 3, 2], "BRIDGE": [13, 3, 2, 2]},
		"doors": [[2, 3, 3, 3], [2, 4, 3, 4], [4, 2, 4, 3], [4, 5, 4, 4], [8, 2, 8, 3], [8, 5, 8, 4], [12, 3, 13, 3], [12, 4, 13, 4]]},
	"B": {"W": 12, "H": 8, "halls": [[2, 4, 8, 1]],
		"rooms": {"ENGINES": [0, 3, 2, 3], "REACTOR": [3, 1, 2, 3], "O2": [3, 5, 2, 3], "WEAPONS": [6, 1, 2, 3], "SHIELDS": [6, 5, 2, 3], "BRIDGE": [10, 3, 2, 3]},
		"doors": [[1, 4, 2, 4], [3, 3, 3, 4], [3, 5, 3, 4], [6, 3, 6, 4], [6, 5, 6, 4], [9, 4, 10, 4]]},
	"C": {"W": 8, "H": 6, "halls": [],
		"rooms": {"ENGINES": [0, 1, 2, 4], "REACTOR": [2, 0, 2, 3], "O2": [2, 3, 2, 3], "SHIELDS": [4, 0, 2, 3], "WEAPONS": [4, 3, 2, 3], "BRIDGE": [6, 1, 2, 4]},
		"doors": [[1, 1, 2, 1], [1, 4, 2, 4], [3, 2, 3, 3], [3, 1, 4, 1], [3, 4, 4, 4], [5, 2, 5, 3], [5, 1, 6, 1], [5, 4, 6, 4]]},
}
const RACE_DECK := {"sol": "A", "terran": "A", "vaurak": "A", "aethel": "B", "oort": "B", "krellid": "C", "sylvari": "C", "pyre": "C"}
const AREA := [Rect2(62, 40, 340, 178), Rect2(408, 40, 226, 176)]
const PANEL := Rect2(404, 24, 232, 206)
const FLOOR := Color(0.36, 0.4, 0.45)
const HALL_FLOOR := Color(0.27, 0.3, 0.34)
const WALL := Color(0.06, 0.07, 0.09)
const DOOR := Color(0.9, 0.78, 0.3)
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var enc                         # the Encounter that started the fight
var c: Dictionary
var t := 0.0
var paused := false
var done := ""
var rng := RandomNumberGenerator.new()
var sides: Array = []           # 0 = you, 1 = them
var lay: Array = []             # deck plan per side (tiles, doors, paths, pixels)
var crew: Array = []            # {name, team, ship, room, hp, tile, pos, path, dest, to_ship, to_room, move, fly}
var sel := -1                   # selected crew index (yours)
var sel_room := ""              # your room picked for venting
var log_lines: Array = []
var booms: Array = []           # {p, life}
var shots: Array = []           # {a, b, life, mine, missile}
var keys_box: HBoxContainer
var crew_box: Container
var offer := false              # surrender offer on screen
var offered := false
var ai_t := 0.0
var boarded := false
var charge_room := ""            # our breach charge goes off when the party reaches this room
var foe_charges := 0
var told := {}                   # teaching hints said once per fight
var miss_cd := 0.0
var my_tex: Texture2D
var their_tex: Texture2D
var demo_step := 0
var rt := 0.0                   # time that runs even while paused (demo timing)
var cv: CanvasItem = self       # where the drawing helpers draw (world or HUD layer)
var world: Node2D               # both ships: zooms and pans
var hud: Control                # bars, log and power panel: never zooms
# Crew sprites (Blender renders, art/pipeline/build_crew_sprites.py): tintable layers,
# 8 walk frames x 4 facings (down, right, up, left). Humanoid races share the body.
const SPRITE_RACES := ["human", "sylvari", "vaurak", "aethel"]
const RACE_SKIN := {"sylvari": Color(0.45, 0.72, 0.35), "vaurak": Color(0.72, 0.35, 0.28), "aethel": Color(0.75, 0.6, 1.0), "krellid": Color(0.85, 0.6, 0.22), "oort": Color(0.62, 0.74, 0.92), "pyre": Color(1.0, 0.55, 0.2)}
var spr: Dictionary = {}
var zoom := 1.0
var zoom_to := 1.0
var focus := Vector2(320, 128)  # world point at the middle of the view
var focus_to := Vector2(320, 128)
# trial: a tilted (isometric-style) view. V or the VIEW key switches; stays for the session.
static var iso := false
var v3                          # the 3D view (null in the old 2D view, --2d)
const BATTLE := Rect2(0, 34, 640, 200)      # the HD-2D diorama on screen (both ships)
var squad: Array = []           # Myth-style group: our crew picked with a drag box (shift adds)
var formation := "line"         # how a squad stands at a right-click: line or wedge
var box_from := Vector2(-1, -1) # left-drag selection box
var box_to := Vector2.ZERO
var view_clip: Control
var saved_squads := {}          # Ctrl+1..3: squads to call back with 1..3
var pad_cursor := Vector2(320, 140)   # controller: a cursor moved with the left stick
var pad_used := false
var cam_auto := true            # the action camera: close on the fight, cutting to events (O: overview)
var cam_hold := 0.0             # the player moved the camera: the director waits until this time
var cam_want := {}              # what the camera is on: {kind, side, room / crew}
var cam_since := 0.0
var cam_event := {}
var cam_event_t := -10.0
var help_t := 0.0               # when the controls line was last shown
const SQUAD_MAX := 8
const BoardDrive = preload("res://src/scenes/BoardDrive.gd")
var drive                       # walking one of ours by hand (one-ship boardings only; null otherwise)
var door_busy := {}             # ship -> {door: the crew member crossing it}
var one_ship := -1             # Boarding.start: the fight is inside this one ship only (1 theirs, 0 ours), shown under fog
var tube_walk := false          # 3D view: crossings go on foot through the boarding tube (airlock to airlock)
var airlocks := {}              # side -> the deck tile at the tube's mouth
var breach := "airlock"       # how the party came in: "airlock", or "core" (cut through the hull)
const MY_WIN := Rect2(0, 20, 402, 212)
const ISO_X := Vector2(1.0, 0.0)               # where a world step right lands on screen
const ISO_Y := Vector2(0.0, 0.78)              # 3/4 view: floor seen at a slant, walls stand up
var tilt := 0.0                                # 0 flat .. 1 tilted, eased

var boarding := false           # we came over in boarding pods (Black Flag / X4 style)
var morale := 100.0             # their crew's will to fight; they give up when it breaks

func setup(e) -> void:
	enc = e
	c = e.c
	rng.seed = 11

func _ready() -> void:
	# anchors AND offsets: with anchors alone the control stayed 0 x 0, so clicks and taps on
	# the deck (box select, right-click orders) fell through to the Encounter (22 Dec sweep)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_load_sprites()
	my_tex = enc.ship_tex
	their_tex = enc.them_tex
	world = Node2D.new()
	world.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	world.draw.connect(_on_world_draw)
	var clip := Control.new()                 # the zoomed view stays inside the battle area
	clip.position = VIEW.position
	clip.size = VIEW.size
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	view_clip = clip
	clip.add_child(world)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_on_hud_draw)
	add_child(hud)
	if "--smalldeck" in OS.get_cmdline_user_args():
		lay.append(_make_deck("S", 0))
		lay.append(_make_deck(RACE_DECK.get(String(c["race"]), "A"), 1))
	else:
		lay.append(_ship_deck(0))                    # full-size decks (owner, 20 Dec): the lander fits in the hangar
		lay.append(_ship_deck(1))
	var s = GameState.ship
	for i in 2:
		var rooms := {}
		for rn in lay[i]["rooms"]:
			rooms[rn] = {"hp": ROOM_HP, "o2": 100.0, "fire": 0.0, "breach": false, "vent": false, "fix": 0.0, "burn": 0.0,
				"rect": _room_px(i, rn), "hole": Vector2i.ZERO}
		for rn in lay[i].get("core", []):
			rooms[rn]["heavy"] = HEAVY_DOOR                # the armoured core: boarders cut its doors (slow, loud)
		var hz: Array = []
		for k in (lay[i].get("hatches", []) as Array).size():
			hz.append(0.0)
		var lks := {}
		for dk in lay[i].get("locks", {}):
			lks[dk] = {"open": false, "cut": LOCK_CUT, "told": false}
		sides.append({"rooms": rooms, "power": {}, "bars": 0, "shield": 0.0, "charge": 0.0, "target": "", "hatch": hz, "hatch_heard": {}, "locks": lks})
	if s.outfit.has("armoury"):                    # the armoury re-arms the crew between fights
		for k in ["medkit", "patch_kit"]:
			if int(s.kit.get(k, 0)) < 1:
				s.kit[k] = 1
	sides[0]["bars"] = MY_BARS
	sides[0]["power"] = {"SHIELDS": 2, "WEAPONS": 3, "ENGINES": 2, "O2": 1}
	sides[0]["shield"] = float(enc.me["shield"])
	sides[1]["bars"] = int(c["reactor"])
	sides[1]["power"] = {"SHIELDS": 0, "WEAPONS": 0, "ENGINES": 0, "O2": 0}
	sides[1]["shield"] = float(enc.them["shield"]) if enc.them["up"] else 0.0
	if not GameState.test_mode("--boardtest"):
		s.arm_crew()
	for m in s.crew:
		if String(m.get("state", "ok")) != "ok":
			continue                                   # the wounded are in the medbay, not in the fight
		var rc := String(m.get("race", "terran"))
		_add_crew(String(m["name"]).split(" ")[0], 0, HOME.get(m["role"], "O2"), ROLE_COL.get(m["role"], UI.LOGO), "human" if rc == "terran" else rc)
		Gear.ensure(m)
		_set_gear(crew[crew.size() - 1], (m["gear"] as Dictionary).duplicate())
		_tint(crew[crew.size() - 1], int(m.get("portrait", 0)), String(m.get("sex", "")))
		crew[crew.size() - 1]["role"] = String(m.get("role", ""))
		_rank(crew[crew.size() - 1], m)
	if not s.cap.is_empty():
		var cr := String(s.cap.get("race", "terran"))
		var parts: PackedStringArray = String(s.captain).split(" ")
		_add_crew(parts[parts.size() - 1], 0, "BRIDGE", UI.GOLD, "human" if cr == "terran" else cr)
		Gear.ensure(s.cap)
		_set_gear(crew[crew.size() - 1], (s.cap["gear"] as Dictionary).duplicate())
		_tint(crew[crew.size() - 1], int(s.cap.get("portrait", 0)), String(s.cap.get("sex", "")))
		crew[crew.size() - 1]["role"] = "captain"
		_rank(crew[crew.size() - 1], s.cap)
	var posts := ["BRIDGE", "WEAPONS", "SHIELDS", "ENGINES", "O2", "REACTOR", "WEAPONS", "SHIELDS"]
	var race := String(c["race"])
	for i in mini(int(c["crew"]), 8):
		_add_crew("%s %d" % [race.capitalize(), i + 1], 1, posts[i], RACE_COL.get(race, UI.DANGER),
			"human" if race in ["sol", "terran"] else race)
		_set_gear(crew[crew.size() - 1], Gear.foe_gear(race, int(GameState.story.d("foe_gear")) > 0, Gear.era_tiers(String(c.get("id", ""))), i))
		crew[crew.size() - 1]["lv"] = 2 + Gear.era_tiers(String(c.get("id", ""))) / 2        # later crews are better trained
		_tint(crew[crew.size() - 1], 0, CK.SEXES[i % 3])
		# their job, for their outfit (Fig3D.enemy_path): guards on the guns and the reactor are heavies,
		# the engine and air techs are scouts, the bridge and shields crew wear the race's base kit
		crew[crew.size() - 1]["kit_role"] = {"WEAPONS": "heavy", "REACTOR": "heavy", "ENGINES": "scout", "O2": "scout"}.get(posts[i], "")
	_make_captain()
	_give_cards()
	foe_charges = int(Gear.foe_extra(race, "charges"))
	_ai_power()
	sides[1]["target"] = "WEAPONS"
	if enc.dead:
		# a dead ship: everyone aboard is dazed, and one in three is out cold
		for i in crew.size():
			if crew[i]["team"] == 1:
				crew[i]["stun"] = 8.0 + 3.0 * (i % 4)
				if i % 3 == 0:
					crew[i]["down"] = 30.0
		sides[1]["shield"] = 0.0
		_say("Her lights are out and her crew are dazed. Take the REACTOR before her engineer restarts it.")
	if enc.last_stand:
		sides[0]["shield"] = 0.0
		sides[0]["power"] = {"SHIELDS": 0, "WEAPONS": 0, "ENGINES": 0, "O2": 1}
		_say("LAST STAND: our reactor is down. Hold the ship: put them down or drive them out.")
	_say("Locked together, %d m apart: neither ship can flee. Click one of their rooms to aim." % int(enc.me["p"].distance_to(enc.them["p"])))
	if "--2d" in OS.get_cmdline_user_args():
		_say("Click a crew member (or press 1–5), then a room. Mouse wheel or Z zooms in. Space pauses.")
	else:
		_say("Drag a box round your crew, right-click to move or attack. T: line / wedge. Q / E turn the view. Space pauses.")
	_say(("Orders: M to me · J hold · L retreat · V seal the room · G stance · I gear · K finisher cam." if drive else "Orders: H to the medbay · A all repel boarders · B board · X recall · G stance · K finisher cam."))
	if "--iso" in OS.get_cmdline_user_args():
		iso = true
	_setup_objective()
	if has_meta("params") and not bool((get_meta("params") as Dictionary).get("diorama", false)) and not "--diorama" in OS.get_cmdline_user_args():
		one_ship = 1 if boarding else 0
	if not "--2d" in OS.get_cmdline_user_args():
		v3 = CombatView3D.new()
		add_child(v3)
		move_child(v3, 0)
		tube_walk = true
		v3.setup(self, BATTLE)
		view_clip.position = BATTLE.position
		view_clip.size = BATTLE.size
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--view="):
				v3.set_view(int(a.substr(7)))
			elif a.begins_with("--zoom="):
				v3.zoom = float(a.substr(7))
				v3.zoom_to = v3.zoom
			elif a.begins_with("--focus="):
				v3.focus_room = a.substr(8)
	if one_ship >= 0:
		_enter_ship(one_ship)
		if v3:
			drive = BoardDrive.new(self)
	elif boarding:
		# the pods carry the best fighters across; on a dead ship they go for the reactor
		var tgt := "REACTOR" if enc.dead else "WEAPONS"
		var sent := 0
		for i in _my_crew():
			if sent >= 4:
				break
			if crew[i]["room"] == "BRIDGE":
				continue
			_move(i, 1, tgt)
			sent += 1
		_say("Boarding party (%d) cutting in to their %s!" % [sent, tgt])
	_build_keys()
	if v3:
		_brief()

## the short briefing before a boarding (Myth): the objective, their crew, what we know; the fight waits
var briefing: Control
func _brief(force: bool = false) -> void:
	var args := OS.get_cmdline_user_args()
	if not force and GameState.test_mode("--boardtest") or "--smoke" in args or "--shots" in args or (enc and enc.autopilot):
		return
	paused = true
	var v := VBoxContainer.new()
	var ob: Array = objective_text()
	v.add_child(UI.label("BRIEFING — %s" % ("DEFEND THE SHIP" if objective == "defend" else "BOARDING ACTION"), UI.GOLD, 11))
	var race := String(c.get("race", "")).capitalize()
	var lines: Array = [
		"Objective: %s." % String(ob[0]).to_lower().capitalize(),
		"Their crew: %d %s aboard the %s. They give up when their morale breaks." % [_alive(1), race if race != "" else "crew", c["name"]],
		("You walk one person with the left stick; the right stick aims, RB (R1) shoots, LB (L1) strikes. X rolls, B uses a medkit, Y opens the gear, LT / RT turn the view, D-pad left and right change person. The others %s." if Pad.on() else "You walk one person: W A S D or the arrow keys. In a fight hold the mouse button to aim and shoot. Shift rolls, R strikes, H uses a medkit, Tab changes person. The others %s.") % ("come along and fight for themselves" if one_ship == 1 else "keep their posts and answer the alarm; TO ME (M) calls them"),
		"Orders still work: drag a box round your crew to make a squad; right-click to move or attack. J holds, L retreats, T changes formation, I opens gear and stats.",
		"Cover (consoles, door frames) makes people harder to hit. From the side or behind you hit more often. One defender can hold a doorway.",
		"Space pauses; orders still work while paused.",
	]
	if lay[1].get("kind", "") == "ship":
		lines[0] = "Objective: %s." % String(ob[0])
		lines.insert(1, "Every door carries its room's code, deck-frame-side: frames count up from the bow, 2 m apart; 0 is the centreline, odd starboard, even port.")
	# the notes scroll if they are long, so BEGIN (or the entry choices) always stays on screen:
	# on a 640 x 360 screen the full list pushed BEGIN off the bottom (22 Dec touch sweep)
	var notes := VBoxContainer.new()
	for l in lines:
		var lb := UI.label(String(l), UI.CREAM, 9)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD
		lb.custom_minimum_size = Vector2(440, 0)
		notes.add_child(lb)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(452, 0)
	scroll.add_child(notes)
	v.add_child(scroll)
	if one_ship == 1 and objective != "defend" and lay[1].has("breach_core"):
		var row := HBoxContainer.new()
		row.add_child(UI.button("AIRLOCK %s: QUIET, LONG WAY" % ShipLayout.code(lay[1], "R1"), _begin, 220))
		row.add_child(UI.button("CUT IN AT %s: %d s, LOUD" % [ShipLayout.code(lay[1], String(lay[1]["walk"].get(lay[1]["breach_core"], "REACTOR"))), int(CORE_CUT_S)], _breach_core, 220))
		if lay[1]["rooms"].has("HANGAR") and have_lander():
			row.add_child(UI.button("HANGAR %s: LANDER, NO TUBE" % ShipLayout.code(lay[1], "HANGAR"), _land_hangar, 220))
		v.add_child(row)
	else:
		v.add_child(UI.button("BEGIN", _begin, 90))
	var pc := PanelContainer.new()
	pc.add_child(v)
	pc.position = Vector2(90, 60)
	pc.add_to_group("pad_menu")
	add_child(pc)
	briefing = pc
	_fit_brief.call_deferred(scroll, notes)

## the briefing card fits the screen: the notes take what height is left, the card is centred
func _fit_brief(scroll: ScrollContainer, notes: Control) -> void:
	if briefing == null or not is_instance_valid(scroll):
		return
	var room: float = (size.y if size.y > 0.0 else 334.0) - 8.0
	var other: float = briefing.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	scroll.custom_minimum_size.y = clampf(notes.get_combined_minimum_size().y, 40.0, room - other)
	briefing.reset_size()
	briefing.position = Vector2(roundf(((size.x if size.x > 0.0 else 640.0) - briefing.size.x) * 0.5),
		maxf(4.0, roundf((room - briefing.size.y) * 0.5)))

func _begin() -> void:
	if briefing:
		briefing.queue_free()
		briefing = null
	paused = false
	if drive:
		drive.start()
	_build_keys()

func _load_sprites() -> void:
	for n in ["uniform", "skin", "fixed", "hair0", "hair1", "hair3"]:
		var path := "res://assets/crew/%s.png" % n
		if ResourceLoader.exists(path):
			spr[n] = load(path)

var spr_sets := {}
## each race has its own body model (art/pipeline/build_race_sprites.py); humans by build
func sprites_for(m: Dictionary) -> Dictionary:
	var race: String = m["race"]
	var v: String = ("human_" + String(m.get("sex", "x"))) if race in ["human", "terran", "sol"] else race
	if not spr_sets.has(v):
		var d := {}
		for n in ["uniform", "skin", "fixed", "hair0", "hair1", "hair3"]:
			var path := "res://assets/crew/%s/%s.png" % [v, n]
			if ResourceLoader.exists(path):
				d[n] = load(path)
		spr_sets[v] = d if d.has("uniform") else spr
	return spr_sets[v]

## hair layer colour and style for a body: Sylvari leaves, the Oort suit dome
func hair_for(m: Dictionary) -> Array:
	match String(m["race"]):
		"sylvari": return [0, Color(0.3, 0.6, 0.2)]
		"oort": return [0, Color(0.6, 0.85, 1.0, 0.35)]
		"human", "terran", "sol": return [int(m["style"]), m["hair"]]
	return [2, m["hair"]]

func _draw_sprite(p: Vector2, fw: Vector2, m: Dictionary, r: float, walking: bool, ph: float) -> bool:
	var spr: Dictionary = sprites_for(m)
	if not spr.has("uniform"):
		return false
	var row := 0
	if absf(fw.x) > absf(fw.y):
		row = 1 if fw.x > 0.0 else 3
	else:
		row = 0 if fw.y > 0.0 else 2
	var fr := int(floor(fposmod(ph, TAU) / TAU * 8.0)) % 8 if walking else 0
	var fs: float = spr["uniform"].get_height() / 4.0
	var src := Rect2(fr * fs, row * fs, fs, fs)
	var sz := r * 4.6
	var dst := Rect2(p - Vector2(sz * 0.5, sz * 0.62), Vector2(sz, sz))
	var race: String = m["race"]
	var skin: Color = RACE_SKIN.get(race, m["skin"])
	cv.draw_texture_rect_region(spr["uniform"], dst, src, m["col"])
	cv.draw_texture_rect_region(spr["skin"], dst, src, skin)
	cv.draw_texture_rect_region(spr["fixed"], dst, src, Color.WHITE)
	var hs: Array = hair_for(m)
	var style: int = hs[0]
	var hair: Color = hs[1]
	if style != 2 and spr.has("hair%d" % style):
		cv.draw_texture_rect_region(spr["hair%d" % style], dst, src, hair)
	if race == "vaurak" and spr == self.spr:                # horns (old shared body only)
		var hc := dst.position + Vector2(sz * 0.5, sz * 0.2)
		cv.draw_line(hc + Vector2(-r * 0.35, 0), hc + Vector2(-r * 0.6, -r * 0.5), Color(0.9, 0.85, 0.7), maxf(1.0, r * 0.15))
		cv.draw_line(hc + Vector2(r * 0.35, 0), hc + Vector2(r * 0.6, -r * 0.5), Color(0.9, 0.85, 0.7), maxf(1.0, r * 0.15))
	elif race == "aethel":                                  # inner glow
		cv.draw_circle(dst.position + Vector2(sz * 0.5, sz * 0.24), r * 0.5, Color(0.9, 0.8, 1.0, 0.25 + 0.1 * sin(ph * 0.4)))
	return true

func _tint(m: Dictionary, face: int, sex: String = "") -> void:
	if sex != "":
		m["sex"] = sex
		m["style"] = {"f": 3, "m": 0, "x": 1}.get(sex, 0)
	if face >= 100:
		m["sex"] = CK.face_sex(face)
		m["skin"] = CK.SKINS[CK.face_skin(face)]
		m["style"] = {"f": 3, "m": 0, "x": 1}.get(CK.face_sex(face), 0)

func _add_crew(nm: String, team: int, rn: String, col: Color, race: String) -> void:
	var k := crew.size()
	var skins := [Color(0.95, 0.78, 0.62), Color(0.78, 0.56, 0.4), Color(0.55, 0.36, 0.24), Color(0.4, 0.26, 0.17), Color(0.88, 0.68, 0.52)]
	var hairs := [Color(0.15, 0.1, 0.06), Color(0.55, 0.3, 0.12), Color(0.85, 0.7, 0.35), Color(0.08, 0.08, 0.1), Color(0.6, 0.6, 0.62)]
	var m := {"skin": skins[(k * 3) % 5], "hair": hairs[(k * 2 + 1) % 5], "style": k % 4, "name": nm, "team": team, "ship": team, "room": rn, "hp": 100.0, "move": 0.0, "fly": 0.0,
		"path": [], "col": col, "race": race, "act": "", "face": Vector2(1 if team == 0 else -1, 0), "to_ship": team, "to_room": rn}
	m["stance"] = "attack"
	m["stun"] = 0.0
	m["glue"] = 0.0
	m["down"] = 0.0
	m["pin"] = 0.0
	m["hit_t"] = 0.0
	_set_gear(m, Gear.default_gear())
	crew.append(m)
	var tl := _pick_tile(team, rn, crew.size() - 1)
	m["tile"] = tl
	m["dest"] = tl
	m["pos"] = Vector2(tl)

func _set_gear(m: Dictionary, g: Dictionary) -> void:
	m["gear"] = g
	m["st"] = Gear.stats(g, String(m["race"]) if m["race"] != "human" else "terran")
	if int(m["team"]) != 0:
		Gear.tame(m["st"], g)
	m["air"] = float(m["st"]["air"]) * float(GameState.story.d("suit_air"))

## a room with a wall onto space (a miss there can hole the hull)
func _outer(side: int, rn: String) -> bool:
	for tl in lay[side]["tiles"][rn]:
		for dv in DIRS:
			if not lay[side]["walk"].has(tl + dv):
				return true
	return false

## no working engines, no spin: the ship floats in zero g
func _zero_g(side: int) -> bool:
	return sides[side]["rooms"].has("ENGINES") and int(sides[side]["rooms"]["ENGINES"]["hp"]) <= 0

func _hint(id: String, text: String) -> void:
	if not told.has(id):
		told[id] = true
		_say(text)

## a breach charge (or a stray shot) blows a hole: air rushes out and knocks people down
func _blow(side: int, rn: String, why: String) -> void:
	var r: Dictionary = sides[side]["rooms"][rn]
	r["breach"] = true
	Sound.play("breach")
	var tl: Array = lay[side]["tiles"][rn]
	r["hole"] = tl[rng.randi() % tl.size()]
	booms.append({"p": _px(side, Vector2(r["hole"])), "life": 0.6})
	var down := 0
	for o in crew:
		if o["hp"] > 0.0 and int(o["ship"]) == side and o["room"] == rn and float(o["move"]) <= 0.0 and not o["st"]["mag"]:
			o["down"] = 2.0
			down += 1
	var kn: float = Gear.vent_force_kn(101.0 * float(r["o2"]) / 100.0, 0.5)
	_say("%s Air rushes out of %s: %.0f kPa × 0.5 m² = %.0f kN.%s" % [why, rn, 101.0 * float(r["o2"]) / 100.0, kn,
		" %d knocked down." % down if down > 0 else ""])

# --- deck plans ---------------------------------------------------------------

func _make_deck(key: String, side: int) -> Dictionary:
	var d: Dictionary = DECKS[key]
	var W: int = d["W"]
	var H: int = d["H"]
	var flip := side == 1                       # their nose points left, at you
	var fx := func(x: int) -> int: return W - 1 - x if flip else x
	var area: Rect2 = AREA[side]
	var T: float = floorf(minf(280.0 / W, 150.0 / H)) if side == 0 else clampf(floorf(minf(180.0 / W, 110.0 / H)), 10.0, 17.0)
	var o := area.get_center() - Vector2(W, H) * T * 0.5
	o = Vector2(roundf(o.x), roundf(o.y))
	var L := {"W": W, "H": H, "T": T, "o": o, "rooms": {}, "halls": [], "walk": {}, "adj": {}, "doors": [], "nb": {}, "console": {}, "cdir": {}, "tiles": {}}
	for rn in d["rooms"]:
		var a: Array = d["rooms"][rn]
		var x0: int = (W - a[0] - a[2]) if flip else a[0]
		var r := Rect2i(x0, a[1], a[2], a[3])
		L["rooms"][rn] = r
		var tl := []
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				L["walk"][Vector2i(x, y)] = rn
				tl.append(Vector2i(x, y))
		L["tiles"][rn] = tl
	for a in d["halls"]:
		var x0: int = (W - a[0] - a[2]) if flip else a[0]
		var r := Rect2i(x0, a[1], a[2], a[3])
		L["halls"].append(r)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				L["walk"][Vector2i(x, y)] = "HALL"
	for a in d["doors"]:
		L["doors"].append([Vector2i(fx.call(a[0]), a[1]), Vector2i(fx.call(a[2]), a[3])])
	# who can step where: same room (or hall), or through a door
	for tl in L["walk"]:
		var nbrs := []
		for dv in DIRS:
			var n: Vector2i = tl + dv
			if L["walk"].has(n) and L["walk"][n] == L["walk"][tl]:
				nbrs.append(n)
		L["adj"][tl] = nbrs
	for dr in L["doors"]:
		L["adj"][dr[0]].append(dr[1])
		L["adj"][dr[1]].append(dr[0])
	# rooms that share a wall (fire spreads through walls)
	for rn in L["rooms"]:
		var nb := []
		for tl in L["tiles"][rn]:
			for dv in DIRS:
				var o2: String = L["walk"].get(tl + dv, "")
				if o2 != "" and o2 != "HALL" and o2 != rn and not o2 in nb:
					nb.append(o2)
		L["nb"][rn] = nb
	# each station's console sits on the wall farthest from the doors
	for rn in L["rooms"]:
		var best: Vector2i = L["tiles"][rn][0]
		var best_d := -1.0
		for tl in L["tiles"][rn]:
			var dmin := 99.0
			for dr in L["doors"]:
				for e in dr:
					if L["walk"].get(e, "") == rn:
						dmin = minf(dmin, Vector2(tl - e).length())
			if dmin > best_d:
				best_d = dmin
				best = tl
		if key == "S" and rn == "BRIDGE" and L["tiles"][rn].has(Vector2i(13, 1)):
			best = Vector2i(13, 1)              # the captain's chair, not inside the canopy
		L["console"][rn] = best
		var cd := Vector2i(0, -1)
		for dv in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1 if not flip else -1, 0), Vector2i(-1 if not flip else 1, 0)]:
			if L["walk"].get(best + dv, "") != rn:
				cd = dv
				break
		L["cdir"][rn] = cd
	return L

## Support: a compass in the corner showing which way the frame numbers rise on screen (bow to stern),
## so a code like 1-26-2 can be walked to; it turns with the camera
func _frame_arrow(font: Font) -> void:
	if drive and drive.leading:
		return                                      # the small map is there, with the way on it
	if one_ship < 0 or lay[one_ship].get("kind", "") != "ship" or Downed.tier() != "support":
		return
	var L: Dictionary = lay[one_ship]
	var mid := float(L.get("mid", int(L["H"]) / 2))
	var bow := 0.0 if not bool(L.get("mirrored", false)) else float(L["W"]) - 1.0
	var stern := float(L["W"]) - 1.0 - bow
	var s0: Vector2 = v3.world_to_screen(one_ship, v3.w3(one_ship, Vector2(bow, mid)))
	var s1: Vector2 = v3.world_to_screen(one_ship, v3.w3(one_ship, Vector2(stern, mid)))
	if s0.distance_to(s1) < 1.0:
		return
	var d := (s1 - s0).normalized()
	var at := Vector2(BATTLE.end.x - 46.0, BATTLE.position.y + 26.0)
	cv.draw_circle(at, 19.0, Color(0.02, 0.03, 0.05, 0.75))
	cv.draw_line(at - d * 13.0, at + d * 13.0, UI.GOLD, 2.0, true)
	var n := Vector2(-d.y, d.x)
	cv.draw_colored_polygon(PackedVector2Array([at + d * 16.0, at + d * 8.0 + n * 5.0, at + d * 8.0 - n * 5.0]), UI.GOLD)
	cv.draw_string(font, at + Vector2(-22, 29), "frames rise", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	cv.draw_string(font, at - d * 17.0 + Vector2(-6, 3), "BOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 5, UI.CREAM)

## one cutter at a time on any door, lock or hatch (so the sum on screen is the time it takes): the
## first to reach it this frame cuts, the rest wait behind
var _cutting := {}
func _may_cut(key: String) -> bool:
	var f := t                                      # (the fight's own clock, not the pictures drawn)
	if float(_cutting.get(key, -1.0)) == f:
		return false
	_cutting[key] = f
	Sound.play_gap("zz_cutting", 0.55, -7.0)        # the cutter's rasp, steady while anyone cuts
	return true

# --- heat vents (Pyre ships): every VENT_CYCLE s the vents round the forge flare for VENT_BURN s ------
const VENT_CYCLE := 6.0
const VENT_BURN := 1.5
const VENT_DPS := 12.0
func vent_phase() -> float:
	return fmod(t, VENT_CYCLE)

func vents_hot() -> bool:
	return vent_phase() >= VENT_CYCLE - VENT_BURN

func _vents_step(delta: float) -> void:
	for side in 2:
		var vs: Array = lay[side].get("vents", [])
		if vs.is_empty() or (one_ship >= 0 and one_ship != side):
			continue
		if not vents_hot():
			continue
		Sound.play_gap("zz_vent_flare", VENT_CYCLE - 0.5, -8.0)   # once per flare, not every frame
		for m in crew:
			if int(m["ship"]) == side and float(m["hp"]) > 0.0 and float(m["fly"]) <= 0.0 \
					and Vector2i(roundi(float(m["pos"].x)), roundi(float(m["pos"].y))) in vs and int(m["team"]) != side:
				m["hp"] = float(m["hp"]) - VENT_DPS * delta
				_hint("vents", "Heat vents flare every %d s for %.1f s; the floor between them stays cool. Vent to vent is 4 m: 4 ÷ 3.5 m/s = %.1f s, well inside the %.1f s of cool. Cross between bursts." % [int(VENT_CYCLE), VENT_BURN,
					4.0 / 3.5, VENT_CYCLE - VENT_BURN])

# --- keycards and locks (ShipLayout.locks): three card colours and a puzzle lock on their ship -------
var cards := {}                  # colour -> true: the cards our party holds
var card_drops: Array = []       # {colour, side, tile}: cards on the floor, picked up by walking over them

## who carries which card: GOLD their captain; RED and BLUE a crewman (seeded) posted in that card's room
func _give_cards() -> void:
	var L: Dictionary = lay[1]
	var cr: Dictionary = L.get("card_room", {})
	if cr.is_empty():
		return
	if captain_i >= 0 and cr.has("GOLD"):
		crew[captain_i]["card"] = "GOLD"
	for col in ["RED", "BLUE"]:
		if not cr.has(col):
			continue
		var rn: String = cr[col]
		var who := -1
		for i in crew.size():
			if int(crew[i]["team"]) == 1 and not bool(crew[i].get("captain", false)) and not crew[i].has("card"):
				who = i
				break
		if who < 0:
			card_drops.append({"colour": col, "side": 1, "tile": L["console"][rn]})   # nobody to carry it: on the desk
			continue
		var m: Dictionary = crew[who]
		m["card"] = col
		var tl: Vector2i = _pick_tile(1, rn, who)
		m["room"] = rn
		m["to_room"] = rn
		m["tile"] = tl
		m["pos"] = Vector2(tl)
		m["dest"] = Vector2(tl)

## a beaten carrier drops their card where they fall; a captain who runs drops his at the pod bay;
## any of ours who walks over a card picks it up for the whole party
func _cards_step() -> void:
	for i in crew.size():
		var m: Dictionary = crew[i]
		if not m.has("card"):
			continue
		var gone: bool = float(m["hp"]) <= 0.0 or bool(m.get("downed", false))
		var ran: bool = bool(m.get("captain", false)) and captain_state in ["fled", "caught"]
		if gone or ran:
			var at: Vector2i = _pod() if (ran and captain_state == "fled") else Vector2i(m["tile"])
			card_drops.append({"colour": String(m["card"]), "side": int(m["ship"]), "tile": at})
			_say("%s drops a %s keycard%s." % [m["name"], m["card"], " at the pod bay" if ran else ""])
			m.erase("card")
	for k in range(card_drops.size() - 1, -1, -1):
		var cd: Dictionary = card_drops[k]
		for o in crew:
			if int(o["team"]) == 0 and float(o["hp"]) > 0.0 and int(o["ship"]) == int(cd["side"]) and float(o["fly"]) <= 0.0 \
					and Vector2(o["pos"]).distance_to(Vector2(cd["tile"])) < 0.8:
				cards[String(cd["colour"])] = true
				_say("%s picks up the %s keycard: %s doors open for us now." % [o["name"], cd["colour"], cd["colour"]])
				Sound.play("zz_keycard")
				card_drops.remove_at(k)
				break

## a puzzle lock on their ship (DoorPuzzles): the fight stops while you work it. Solved, the door opens at once
## and quietly; left, the crew cut it instead, which takes time.
const PuzzlePanel = preload("res://src/scenes/PuzzlePanel.gd")
const DoorPuzzles = preload("res://src/sim/DoorPuzzles.gd")
var puzzle: Control = null
static var last_kind := ""             # not the same puzzle two ships running
func open_puzzle(side: int, dk, lk: Dictionary) -> void:
	if puzzle != null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lk.get("seed", 1)) + int(GameState.story.day if GameState.story else 0)
	var kinds: Array = DoorPuzzles.pick_kinds(DoorPuzzles.SHIP, 2, rng)
	var kd: String = kinds[1] if kinds[0] == last_kind else kinds[0]
	last_kind = kd
	var tier := String(GameState.story.difficulty) if GameState.story else "core"
	var was := paused
	paused = true
	puzzle = PuzzlePanel.new()
	puzzle.setup(kd, DoorPuzzles.level_for(tier, 0), int(rng.randi() % 100000), "ship", tier)
	puzzle.solved.connect(func(_clean): _puzzle_end(side, dk, lk, true, was))
	puzzle.closed.connect(func(): _puzzle_end(side, dk, lk, false, was))
	add_child(puzzle)

func _puzzle_end(side: int, dk, lk: Dictionary, ok: bool, was_paused: bool) -> void:
	puzzle.queue_free()
	puzzle = null
	paused = was_paused
	_build_keys()
	var where := _where(side, String(lk["room"]), String(lk["room"]))
	if ok:
		sides[side]["locks"][dk]["open"] = true
		Sound.play("zz_keycard", -4.0)
		_say("The lock gives: %s opens without a sound." % where)
	else:
		_say("Leaving the lock on %s: cutting through instead." % where)

## recordings and tests play themselves, so they cut puzzle locks rather than wait for a player
func _puzzles_on() -> bool:
	var args := OS.get_cmdline_user_args()
	return one_ship >= 0 and not (GameState.test_mode("--boardtest") or "--smoke" in args or "--shots" in args or (enc and enc.autopilot))

## a locked door in the way (going in only): a card swipes it, a puzzle lock is worked (once), anything else is cut
func _locked_for(m: Dictionary, a: Vector2i, b: Vector2i, delta: float) -> bool:
	var side: int = int(m["ship"])
	var dk := ShipLayout.dkey(a, b)
	var lk: Dictionary = lay[side].get("locks", {}).get(dk, {})
	if lk.is_empty() or int(m["team"]) == side or String(lay[side]["walk"].get(b, "")) != String(lk["room"]):
		return false
	var st: Dictionary = sides[side]["locks"][dk]
	if bool(st["open"]):
		return false
	var where := _where(side, String(lk["room"]), String(lk["room"]))
	if String(lk["kind"]) == "card" and cards.has(String(lk["colour"])):
		st["open"] = true
		_say("%s swipes the %s card: %s opens." % [m["name"], lk["colour"], where])
		Sound.play("zz_keycard", -4.0)
		return false
	if String(lk["kind"]) == "puzzle" and int(m["team"]) == 0 and not bool(st.get("tried", false)) and _puzzles_on():
		st["tried"] = true
		open_puzzle(side, dk, lk)
		return true
	var rate := 2.0 if bool(m["st"]["cuts"]) else 1.0
	if not bool(st["told"]):
		st["told"] = true
		var need := ("a %s card" % lk["colour"]) if String(lk["kind"]) == "card" else "its puzzle solved"
		_say("%s is locked: it wants %s. Cutting it instead: %d ÷ %d a second = %d s." % [where, need, int(LOCK_CUT), int(rate), int(LOCK_CUT / rate)])
		Sound.play("zz_card_denied")
	if _may_cut("lock|%d|%s" % [side, dk]):
		m["cutting"] = true
		st["cut"] = maxf(0.0, float(st["cut"]) - delta * rate)
	if float(st["cut"]) <= 0.0:
		st["open"] = true
		_say("%s's lock is cut through." % where)
		return false
	return true

## Seal the spine's bulkheads between the boarders on this ship and its bridge (frames count from the
## bow, where the bridge is): the hatches whose frame lies between the nearest boarder and the bridge.
## Returns how many were sealed.
func seal_hatches(side: int) -> int:
	var L: Dictionary = lay[side]
	var hs: Array = L.get("hatches", [])
	if hs.is_empty():
		return 0
	var near := 1 << 20
	for m in crew:
		if int(m["team"]) != side and int(m["ship"]) == side and float(m["hp"]) > 0.0 and float(m["fly"]) <= 0.0:
			near = mini(near, ShipLayout.frame_at(L, Vector2i(m["tile"]).x))
	if near == 1 << 20:
		return 0
	var n := 0
	for k in hs.size():
		if int(hs[k]["frame"]) <= near and float(sides[side]["hatch"][k]) <= 0.0 and not bool(hs[k].get("engines", false)):
			sides[side]["hatch"][k] = HATCH * float(hs[k].get("strength", 1.0))     # a citadel's bulkheads are twice as strong
			n += 1
	if n > 0:
		var fr: Array = []
		for k in hs.size():
			if float(sides[side]["hatch"][k]) > 0.0:
				fr.append(str(int(hs[k]["frame"])))
		var hst2 := HATCH * float(hs[0].get("strength", 1.0))
		Sound.play("zz_bulkhead")
		_say("%s the bulkhead%s at frame %s: %d each to cut, %d ÷ 1 a second = %d s." % ["They seal" if side == 1 else "We seal", "s" if fr.size() > 1 else "",
			" and ".join(fr), int(hst2), int(hst2), int(hst2)])
	return n

## noise in the core (a heavy door being cut, a hull cut): up to three of the ship's own crew who are
## free run to that room; their captain stays put
func _alarm(side: int, rn: String) -> void:
	Sound.play_gap("zz_alarm", 4.0, -4.0)          # the core alarm, once when the cutting starts
	var n := 0
	for j in crew.size():
		var o: Dictionary = crew[j]
		if int(o["team"]) == side and int(o["ship"]) == side and float(o["hp"]) > 0.0 and not bool(o.get("captain", false)) \
				and String(o["room"]) != rn and float(o["move"]) <= 0.0 and n < 3:
			_move(j, side, rn)
			n += 1
	if n > 0:
		_say("%d of them come running to %s." % [n, _where(side, rn, rn)])

## our ship carries a lander (the hangar's lander bay) unless it has been lost
func have_lander() -> bool:
	return not bool(GameState.ship.get_meta("no_lander", false))

## the third way in (the briefing's choice, only with a lander): it flies across and sets down in their
## hangar. Forward and quiet, no tube to queue through, but far from anything at the stern.
func _land_hangar() -> void:
	var L: Dictionary = lay[one_ship]
	if not L["rooms"].has("HANGAR"):
		return
	var r: Rect2i = L["rooms"]["HANGAR"]
	var tiles: Array = (L["tiles"]["HANGAR"] as Array).filter(func(tl): return absi(tl.x - r.get_center().x) >= 3 or absi(tl.y - r.get_center().y) >= 3)
	tiles.sort_custom(func(x, y): return absi(x.y - r.end.y) < absi(y.y - r.end.y) if r.end.y <= int(L.get("mid", 0)) else absi(x.y - r.position.y) < absi(y.y - r.position.y))
	var n := 0
	for i in crew.size():
		var m: Dictionary = crew[i]
		if int(m["team"]) != 0 or int(m["ship"]) != one_ship or float(m["hp"]) <= 0.0:
			continue
		var tl: Vector2i = tiles[n % tiles.size()]
		m["room"] = "HANGAR"
		m["to_room"] = "HANGAR"
		m["tile"] = tl
		m["pos"] = Vector2(tl)
		m["dest"] = Vector2(tl)
		m["path"] = []
		m["move"] = 0.0
		n += 1
	breach = "hangar"
	log_lines = log_lines.filter(func(l): return not String(l).begins_with("Through their airlock"))     # we did not come that way
	if v3:
		v3.show_lander(one_ship)
	_say("Our lander sets down in their hangar at %s: %d of us out on the deck, no tube to queue through, but the stern is a long way off." % [_where(one_ship, "HANGAR", "HANGAR"), n])
	_begin()

## the other way in (the briefing's choice): cut through the hull into the core next to their reactor.
## Slow (the party is held while the cutter works) and loud (defenders come), but halfway to the bridge.
func _breach_core() -> void:
	var L: Dictionary = lay[one_ship]
	if not L.has("breach_core"):
		return
	var at: Vector2i = L["breach_core"]
	var rn: String = L["walk"].get(at, "")
	var who: Array = []
	for i in crew.size():
		if int(crew[i]["team"]) == 0 and int(crew[i]["ship"]) == one_ship and float(crew[i]["hp"]) > 0.0:
			who.append(i)
	var tiles: Array = (L["tiles"][rn] as Array).duplicate()
	tiles.sort_custom(func(x, y): return Vector2(x).distance_to(Vector2(at)) < Vector2(y).distance_to(Vector2(at)))
	for n in who.size():
		var m: Dictionary = crew[who[n]]
		var tl: Vector2i = tiles[n % tiles.size()]
		m["room"] = rn
		m["to_room"] = rn
		m["tile"] = tl
		m["pos"] = Vector2(tl)
		m["dest"] = Vector2(tl)
		m["path"] = []
		m["move"] = 0.0
		m["cut"] = CORE_CUT_S
	sides[one_ship]["rooms"][rn]["heavy"] = 0.0
	breach = "core"
	log_lines = log_lines.filter(func(l): return not String(l).begins_with("Through their airlock"))     # we did not come that way
	_say("We cut in through the hull at %s: %d s with the cutter, and the whole core hears it." % [_where(one_ship, rn, rn), int(CORE_CUT_S)])
	Sound.play_gap("zz_alarm", 4.0, -4.0)
	_alarm(one_ship, rn)
	_begin()

## how an order names a room on a full-size deck: by its compartment code at this tier (ShipLayout.clue),
## never by name; the small decks keep the name
func _where(side: int, rn: String, plain: String) -> String:
	if lay[side].get("kind", "") != "ship" or not lay[side]["rooms"].has(rn):
		return plain
	return ShipLayout.clue(lay[side], rn, Downed.tier())

## where crates and the retreating go on our ship: the loading bay (small deck), the hangar (full size), else O2
func _cargo_room() -> String:
	for rn in ["BAY", "HANGAR", "O2"]:
		if lay[0]["rooms"].has(rn):
			return rn
	return String(lay[0]["rooms"].keys()[0])

## A full-size ship deck (ShipLayout), the same for a ship every time: from our hull, or their ship's
## name and race. Ours is turned to face theirs (bow to the right). The 2D scale fits it in its area.
func _ship_deck(side: int) -> Dictionary:
	var race := "terran" if side == 0 else String(c.get("race", "terran"))
	if race == "" or race == "sol" or race == "human":
		race = "terran"
	var seed_text := ("ours|" + String(GameState.ship.hull_id)) if side == 0 else ("theirs|%s|%s" % [String(c.get("id", c.get("name", "ship"))), race])
	var L: Dictionary = ShipLayout.generate(seed_text, race)
	if side == 0:
		L = ShipLayout.mirrored(L)
	var area: Rect2 = AREA[side]
	var T := maxf(2.0, floorf(minf(area.size.x / float(L["W"]), area.size.y / float(L["H"]))))
	L["T"] = T
	var o := area.get_center() - Vector2(L["W"], L["H"]) * T * 0.5
	L["o"] = Vector2(roundf(o.x), roundf(o.y))
	return L

func _room_px(side: int, rn: String) -> Rect2:
	var L: Dictionary = lay[side]
	var r: Rect2i = L["rooms"][rn]
	return Rect2(L["o"] + Vector2(r.position) * L["T"], Vector2(r.size) * L["T"])

func _px(side: int, tp: Vector2) -> Vector2:
	var L: Dictionary = lay[side]
	return L["o"] + (tp + Vector2(0.5, 0.5)) * float(L["T"])

func _deck_rect(side: int) -> Rect2:
	var L: Dictionary = lay[side]
	return Rect2(L["o"], Vector2(L["W"], L["H"]) * float(L["T"]))

func _taken(side: int, i: int) -> Dictionary:
	var out := {}
	for j in crew.size():
		var o: Dictionary = crew[j]
		if j == i or o["hp"] <= 0.0:
			continue
		if float(o["move"]) > 0.0:
			if int(o["to_ship"]) == side:
				out[o["dest"]] = true
		elif int(o["ship"]) == side:
			out[o["tile"]] = true
	return out

func _pick_tile(side: int, rn: String, i: int) -> Vector2i:
	var L: Dictionary = lay[side]
	var taken := _taken(side, i)
	var m: Dictionary = crew[i]
	var con: Vector2i = L["console"][rn]
	if int(m["team"]) == side and not taken.has(con):
		return con                              # crew on their own ship go to the console
	for tl in L["tiles"][rn]:
		if not taken.has(tl):
			return tl
	return L["tiles"][rn][rng.randi() % L["tiles"][rn].size()]

func _path(side: int, a: Vector2i, goal: Vector2i) -> Array:
	if a == goal:
		return []
	var adj: Dictionary = lay[side]["adj"]
	var prev := {a: a}
	var q := [a]
	var qi := 0
	while qi < q.size():
		var cur: Vector2i = q[qi]
		qi += 1
		if cur == goal:
			break
		for n in adj.get(cur, []):
			if not prev.has(n):
				prev[n] = cur
				q.append(n)
	if not prev.has(goal):
		return [goal]
	var out := []
	var x: Vector2i = goal
	while x != a:
		out.push_front(x)
		x = prev[x]
	return out

# --- keys --------------------------------------------------------------------

func _build_keys() -> void:
	if keys_box:
		keys_box.queue_free()
	if crew_box:
		crew_box.queue_free()
	var s = GameState.ship
	var fin := done != ""
	if fin:
		keys_box = UI.row([])
	elif offer:
		keys_box = UI.row([
			UI.label("They offer to surrender:", UI.GOLD, 9),
			UI.button("ACCEPT", _accept, 70),
			UI.button("REFUSE", _refuse, 70),
		])
	elif v3:
		# the boarding RTS: no ship guns here (space fights are decided in space)
		keys_box = UI.row([
			_key("ALL", false, select_all, 34, not fin),
			_key("TO ME", false, drive.gather, 46, not fin) if drive else null,
			_key("HOLD", false, func(): order_hold(_told(false)), 44, not fin and not _squad().is_empty()),
			_key("RETREAT", false, func(): order_retreat(_told(true)), 58, not fin and not _squad().is_empty()),
			# touch: inside one ship there is nothing to board, so the picked crew member's DODGE and STANCE are here
			_key("HEAL", false, func(): drive.arms.heal(), 44, not fin and drive != null) if one_ship >= 0 else _key("BOARD", false, _board, 50, not fin),
			_key("GEAR", false, open_gear, 44, not fin) if one_ship >= 0 else _key("PAUSED" if paused else "PAUSE", paused, _toggle_pause, 52, not fin),
			_key("PAUSED" if paused else "PAUSE", paused, _toggle_pause, 52, not fin) if one_ship >= 0 else null,
			_key("VENT " + sel_room, sides[0]["rooms"][sel_room]["vent"], _vent, 70, not fin) if sel_room != "" else _key("TURN " + v3.view_name(), true, toggle_view, 50),
			_key(formation.to_upper(), false, toggle_formation, 50, not fin),
			_key("OVERVIEW" if cam_auto else "ACTION CAM", not cam_auto, toggle_overview, 76),
			UI.help(func(): TelemetryExplain.show_card("boarding", {})),
			UI.help(_gear_card),
			UI.help(_clash_card),
		].filter(func(x): return x != null))
	else:
		keys_box = UI.row([
			_key("MISSILE ×%d" % s.missiles, false, _fire_missile, 76, not fin and s.missiles > 0),
			_key("BOARD", false, _board, 52, not fin),
			_key("RECALL", false, _recall, 56, not fin),
			_key("VENT " + (sel_room if sel_room != "" else "room"), sel_room != "" and sides[0]["rooms"][sel_room]["vent"], _vent, 70 if v3 else 96, not fin and sel_room != ""),
			_key("PAUSED" if paused else "PAUSE", paused, _toggle_pause, 58, not fin),
			_key(("TURN " + v3.view_name()) if v3 else ("VIEW: " + ("3/4" if iso else "PLAN")), iso or v3 != null, toggle_view, 52 if v3 else 70),
			_key(formation.to_upper(), false, toggle_formation, 50, not fin),
			UI.help(func(): TelemetryExplain.show_card("power", {"bars": MY_BARS, "mw_per_bar": MW_PER_BAR})),
			UI.help(func(): TelemetryExplain.show_card("fire", {})),
			UI.help(func(): TelemetryExplain.show_card("boarding", {})),
			UI.help(_gear_card),
			UI.help(_clash_card),
			UI.help(func(): TelemetryExplain.show_card("orbit_lock", {"m1": _mass(0), "m2": _mass(1), "d": _gap()})),
		])
	keys_box.position = Vector2(8, 293)
	if v3:
		# one row that fits the strip: tighter gaps and a smaller face
		keys_box.add_theme_constant_override("separation", 3)
		for b in keys_box.get_children():
			if b is Button:
				(b as Button).add_theme_font_size_override("font_size", 9)
	add_child(keys_box)
	var over := keys_box.get_combined_minimum_size().x / 620.0      # a long row (VENT and a room's name) shrinks to stay inside the frame
	if v3 and over > 1.0:
		keys_box.scale = Vector2.ONE / over
	if v3:
		crew_box = GridContainer.new()
		var ours_n := 0
		for m0 in crew:
			if int(m0["team"]) == 0:
				ours_n += 1
		(crew_box as GridContainer).columns = 4 if ours_n > 6 else 3     # up to 8 in two rows
		crew_box.add_theme_constant_override("h_separation", 2)
		crew_box.add_theme_constant_override("v_separation", 1)
	else:
		crew_box = VBoxContainer.new()
		crew_box.add_theme_constant_override("separation", 2)
	var n := 0
	for i in crew.size():
		var m: Dictionary = crew[i]
		if m["team"] != 0:
			continue
		n += 1
		var idx := i
		var where := " ✈" if float(m["fly"]) > 0.0 else (" ⚔" if int(m["ship"]) == 1 else "")
		var b := _key("%d %s %d%s %s" % [n, m["name"], int(maxf(m["hp"], 0.0)), where, String(m["stance"]).substr(0, 1).to_upper()], is_selected(i), func(): _select(idx), 96 if v3 else 54, m["hp"] > 0.0 and not fin)
		b.add_theme_font_size_override("font_size", 7)
		if v3:
			b.custom_minimum_size = Vector2(72 if (crew_box as GridContainer).columns == 4 else 96, 14)
			b.clip_text = true
		crew_box.add_child(b)
	crew_box.position = Vector2(6, 238) if v3 else Vector2(4, 44)
	add_child(crew_box)

func _pbtn(k: int, d: int) -> Rect2:
	if v3:
		return Rect2(8.0 + k * 46.0 + 25.0, 249.0 if d > 0 else 263.0, 11.0, 11.0)
	return Rect2(8.0 + k * 46.0 + 26.0, 246.0 if d > 0 else 264.0, 12.0, 12.0)

func _key(text: String, lit: bool, cb: Callable, w: float, enabled: bool = true) -> Button:
	var k := UI.button(text, cb, w)
	k.focus_mode = Control.FOCUS_NONE
	if lit:
		k.add_theme_stylebox_override("normal", UI.key(true))
		k.add_theme_color_override("font_color", UI.INK)
	k.disabled = not enabled
	return k

# --- orders -----------------------------------------------------------------

func _power(sy: String, d: int) -> void:
	var p: Dictionary = sides[0]["power"]
	if d > 0 and _used(0) >= _avail(0):
		_say("No spare power. Take a bar from another system first.")
		return
	p[sy] = clampi(int(p[sy]) + d, 0, 4)
	_build_keys()

func _select(i: int) -> void:
	if drive:
		drive.pick(i)                                   # always somebody in your hands: a second tap does not let go
		return
	sel = -1 if sel == i else i
	squad = [] if sel < 0 else [sel]
	_build_keys()

func is_selected(i: int) -> bool:
	return i == sel or squad.has(i)

# --- controller: left stick moves a cursor, A picks, B orders (docs/boarding-ruins-plan.md §1) ---
func _pad(delta: float) -> void:
	if drive and not paused:
		pad_used = false                               # no order pointer while you walk (View brings it)
		return
	if drive and (not Pad.on() or Pad._menu() != null):
		return
	if drive:
		pad_used = true
	var lx: float = Pad.axis(JOY_AXIS_LEFT_X)
	var ly: float = Pad.axis(JOY_AXIS_LEFT_Y)
	var mv := Vector2(lx, ly)
	if mv.length() > 0.2:
		pad_used = true
		pad_cursor = (pad_cursor + mv * 260.0 * delta).clamp(BATTLE.position, BATTLE.end)
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rs.length() > 0.2:
		v3.orbit(-rs * 300.0 * delta)
		cam_hold = rt + 6.0
	var zt := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	if absf(zt) > 0.2:
		v3.zoom_at(1.0 + zt * delta * 1.5, pad_cursor)
		cam_hold = rt + 6.0

func _pad_button(b: int) -> void:
	pad_used = true
	match b:
		JOY_BUTTON_A: _left_click(pad_cursor, false)
		JOY_BUTTON_X: _left_click(pad_cursor, true)
		JOY_BUTTON_B: _right_click(pad_cursor)
		JOY_BUTTON_Y: order_hold(_squad())
		JOY_BUTTON_BACK: order_retreat(_squad())
		JOY_BUTTON_START: _toggle_pause()
		JOY_BUTTON_LEFT_SHOULDER: v3.turn(-1)
		JOY_BUTTON_RIGHT_SHOULDER: v3.turn(1)
		JOY_BUTTON_DPAD_DOWN: toggle_formation()
		JOY_BUTTON_DPAD_UP: select_all()
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			var mine: Array = []
			for i in _my_crew():
				if float(crew[i]["hp"]) > 0.0:
					mine.append(i)
			if not mine.is_empty():
				var k := mine.find(sel)
				k = posmod(k + (1 if b == JOY_BUTTON_DPAD_RIGHT else -1), mine.size())
				_set_squad([mine[k]])
	_build_keys()

# --- step 3: cover, flanking, chokepoints and race traits (docs/boarding-ruins-plan.md §3) ---------
const COVER := 0.5          # gunfire at someone in cover does half damage
const FLANK := 1.25         # a blow or shot from the side or behind: +25%, and cover does not help

## the rules themselves live in src/sim/Tactics.gd (shared with the ruins)
func in_cover(side: int, tile: Vector2i) -> bool:
	return Tactics.in_cover(lay[side], tile)

func door_tile(side: int, tile: Vector2i) -> bool:
	return Tactics.door_tile(lay[side], tile)

func flanked(m: Dictionary, f: Dictionary) -> bool:
	return Tactics.flanked(m, f)

func hit_mods(m: Dictionary, f: Dictionary, use_gun: bool) -> Dictionary:
	return Tactics.hit_mods(lay[int(f["ship"])], crew, m, f, use_gun)

## traits that do more than damage: Vaurak shove a doorway holder out, Aethel stun pulse, Pyre heat lights fires
func _race_trait(m: Dictionary, f: Dictionary, use_gun: bool, delta: float) -> void:
	var race := String(m["race"])
	if use_gun:
		return
	if race == "vaurak" and (bool(f.get("hold", false)) or door_tile(int(f["ship"]), Vector2i(f["tile"]))) and rng.randf() < 0.35 * delta:
		vaurak_shove(m, f)
	elif race == "aethel" and rng.randf() < 0.15 * delta:
		var n := 0
		for o in crew:
			if int(o["team"]) != int(m["team"]) and float(o["hp"]) > 0.0 and int(o["ship"]) == int(m["ship"]) and Vector2(o["pos"]).distance_to(Vector2(m["pos"])) < 1.6:
				o["stun"] = maxf(float(o["stun"]), 1.0)
				n += 1
		if n > 0:
			_hint("aethel_pulse", "%s's crystal pulses: %d stunned for 1 s." % [m["name"], n])
	elif race == "pyre" and rng.randf() < 0.06 * delta:
		var r: Dictionary = sides[int(m["ship"])]["rooms"].get(String(m["room"]), {})
		if not r.is_empty() and float(r["fire"]) <= 0.0 and float(r["o2"]) > 20.0:
			r["fire"] = 0.2
			_say("%s's heat sets %s alight!" % [m["name"], m["room"]])

## the Vaurak heavy blow: the holder is knocked a tile back into their room, dazed, and loses the hold
func vaurak_shove(m: Dictionary, f: Dictionary) -> void:
	var side: int = f["ship"]
	var L: Dictionary = lay[side]
	var away := (Vector2(f["pos"]) - Vector2(m["pos"])).normalized()
	var to := Vector2i((Vector2(f["tile"]) + away).round())
	if L["walk"].get(to, "") != String(f["room"]):
		var best: Vector2i = f["tile"]
		var bd := -INF
		for tl in L["tiles"].get(String(f["room"]), []):
			var dd := (Vector2(tl) - Vector2(m["pos"])).length()
			if dd > bd and dd < 3.0:
				bd = dd
				best = tl
		to = best
	f["tile"] = to
	f["pos"] = Vector2(to)
	f["hold"] = false
	f["stun"] = maxf(float(f["stun"]), 0.8)
	_say("%s's heavy blow throws %s back from the doorway!" % [m["name"], f["name"]])

# --- step 4: objectives (docs/boarding-ruins-plan.md §4) ------------------------------------------
const HOLD_S := 10.0        # hold their bridge this long, with none of theirs in it, to take the ship
const REACTOR_S := 6.0      # hold their reactor this long to shut it down: she is dead in space
const SALVAGE_S := 90.0     # the salvage window before their reinforcements come round
const CRATE_T := 2.5        # tonnes of cargo in one crate
var objective := "capture"  # capture | defend | rescue | salvage
var obj_t := 0.0            # seconds held (capture, defend) or seconds gone (salvage)
var bonus_t := 0.0
var bonus_done := false
var crates: Array = []      # salvage: {tile, carried: crew index or -1, delivered}
var prisoners: Array = []   # rescue: crew indices of the prisoners (ours, held on their ship)
var outcome_note := ""      # set for results that are not a plain capture (rescued, salvaged)

func _setup_objective() -> void:
	var p: Dictionary = get_meta("params", {})
	objective = String(p.get("objective", "defend" if enc.last_stand else "capture"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--objective="):
			objective = a.substr(12)
	match objective:
		"salvage":
			for rn in ["ENGINES", "O2", "REACTOR"]:
				if lay[1]["tiles"].has(rn):
					var tl: Array = lay[1]["tiles"][rn]
					crates.append({"tile": tl[tl.size() / 2], "carried": -1, "delivered": false})
			_say("SALVAGE: carry their cargo crates to our airlock within %d s (%.1f t each)." % [int(SALVAGE_S), CRATE_T])
		"rescue":
			for k in 2:
				_add_crew(["Ade", "Mira"][k], 0, "O2", Color(0.85, 0.85, 0.8), "human")
				var i := crew.size() - 1
				var m: Dictionary = crew[i]
				var tl: Array = lay[1]["tiles"]["ENGINES"]
				m["ship"] = 1
				m["to_ship"] = 1
				m["room"] = "ENGINES"
				m["to_room"] = "ENGINES"
				m["tile"] = tl[k % tl.size()]
				m["dest"] = m["tile"]
				m["pos"] = Vector2(m["tile"])
				m["stun"] = 9999.0              # bound until one of ours reaches them
				m["prisoner"] = true
				m["role"] = "prisoner"
				prisoners.append(i)
			_say("RESCUE: two of ours are held in their ENGINES room. Reach them and bring them to our airlock.")
		"defend":
			_say("DEFEND: keep them off our BRIDGE. If they hold it for %d s with none of us there, the ship is theirs." % int(HOLD_S))
		_:
			_say("OBJECTIVE: take %s and hold it %d s. Bonus: hold %s %d s to shut it down." % [_where(1, "BRIDGE", "their BRIDGE"), int(HOLD_S), _where(1, "REACTOR", "their REACTOR"), int(REACTOR_S)])

func _count_in(side: int, rn: String) -> Array:
	var ours := 0
	var theirs := 0
	for m in crew:
		if float(m["hp"]) > 0.0 and float(m["fly"]) <= 0.0 and float(m["move"]) <= 0.0 and int(m["ship"]) == side and _zone(m) == rn and not bool(m.get("prisoner", false)) and not bool(m.get("yield", false)):
			if int(m["team"]) == 0:
				ours += 1
			else:
				theirs += 1
	return [ours, theirs]

func _objectives(delta: float) -> void:
	if done != "" or v3 == null:
		return
	match objective:
		"capture":
			var c2 := _count_in(1, "BRIDGE")
			if int(c2[0]) > 0 and int(c2[1]) == 0:
				if obj_t == 0.0:
					_say("We hold their BRIDGE: keep it for %d s." % int(HOLD_S))
				obj_t += delta
			else:
				obj_t = maxf(0.0, obj_t - delta * 0.5)
			if obj_t >= HOLD_S:
				_say("Their bridge is ours. The ship surrenders to us.")
				_finish("captured")
				return
			_bonus_reactor(delta)
		"defend":
			var c3 := _count_in(0, "BRIDGE")
			if int(c3[1]) > 0 and int(c3[0]) == 0:
				if obj_t == 0.0:
					_say("They are on our BRIDGE! Get someone in there.")
				obj_t += delta
			else:
				obj_t = maxf(0.0, obj_t - delta * 0.5)
			if obj_t >= HOLD_S:
				_say("They held our bridge: the ship is theirs.")
				_finish("lost")
		"rescue":
			var home := 0
			for i in prisoners:
				var m: Dictionary = crew[i]
				if float(m["stun"]) > 100.0:
					var c4 := _count_in(int(m["ship"]), String(m["room"]))
					if int(c4[0]) > 0:
						m["stun"] = 0.0
						_move(i, 0, _cargo_room())
						m["run"] = true
						_say("%s is free! They run for our airlock." % m["name"])
				elif int(m["ship"]) == 0 and float(m["fly"]) <= 0.0:
					home += 1
			if home == prisoners.size() and not prisoners.is_empty():
				outcome_note = "rescued"
				_say("Both prisoners are home. We cut the grapple.")
				_finish("broke")
		"salvage":
			obj_t += delta
			var got := 0
			for cr in crates:
				if bool(cr["delivered"]):
					got += 1
					continue
				var ci: int = cr["carried"]
				if ci < 0:
					for i in _my_crew():
						var m: Dictionary = crew[i]
						if float(m["hp"]) > 0.0 and int(m["ship"]) == 1 and float(m["fly"]) <= 0.0 and Vector2i(m["tile"]) == Vector2i(cr["tile"]) and not m.has("crate"):
							cr["carried"] = i
							m["crate"] = true
							_say("%s picks up a crate (%.1f t): get it to our airlock." % [m["name"], CRATE_T])
							_move(i, 0, _cargo_room())
							break
				else:
					var m2: Dictionary = crew[ci]
					if float(m2["hp"]) <= 0.0:
						cr["carried"] = -1                  # dropped where they fell
						cr["tile"] = m2["tile"]
						m2.erase("crate")
					elif int(m2["ship"]) == 0 and float(m2["fly"]) <= 0.0:
						cr["delivered"] = true
						m2.erase("crate")
						set_meta("salvage_t", float(get_meta("salvage_t", 0.0)) + CRATE_T)
						_say("Crate aboard: %.1f t salvaged." % float(get_meta("salvage_t", 0.0)))
			if got == crates.size() or obj_t >= SALVAGE_S:
				outcome_note = "salvaged" if got > 0 else ""
				_say("Salvage window closed: %.1f t aboard." % float(get_meta("salvage_t", 0.0)) if got < crates.size() else "Every crate aboard. We cut the grapple.")
				_finish("broke")

## bonus: hold their reactor and shut it down (she goes dead in space; their crew reel)
func _bonus_reactor(delta: float) -> void:
	if bonus_done or not lay[1]["rooms"].has("REACTOR"):
		return
	var c5 := _count_in(1, "REACTOR")
	if int(c5[0]) > 0 and int(c5[1]) == 0:
		bonus_t += delta
	if bonus_t >= REACTOR_S:
		bonus_done = true
		enc.dead = true
		enc.stun_t = enc.DEAD_S
		for m in crew:
			if int(m["team"]) == 1 and float(m["hp"]) > 0.0:
				m["stun"] = maxf(float(m["stun"]), 4.0)
		_say("Their reactor is off: she is DEAD IN SPACE and her crew reel in the dark.")

func objective_text() -> Array:
	# [title, progress 0..1, detail]
	match objective:
		"defend": return ["DEFEND our BRIDGE", obj_t / HOLD_S, "they hold it %.0f / %d s" % [obj_t, int(HOLD_S)] if obj_t > 0.0 else "keep them out"]
		"rescue":
			var free := 0
			for i in prisoners:
				if float(crew[i]["stun"]) < 100.0:
					free += 1
			return ["RESCUE the prisoners (%s)" % _where(1, "ENGINES", "their ENGINES"), float(free) / maxf(1.0, prisoners.size()), "%d of %d freed" % [free, prisoners.size()]]
		"salvage":
			var got := 0
			for cr in crates:
				if bool(cr["delivered"]):
					got += 1
			return ["SALVAGE: crates to our airlock", float(got) / maxf(1.0, crates.size()), "%d of %d · %.0f s left" % [got, crates.size(), maxf(0.0, SALVAGE_S - obj_t)]]
	var cutting := 0.0
	for m in crew:
		cutting = maxf(cutting, float(m.get("cut", 0.0)))
	return ["TAKE %s: hold %d s" % [_where(1, "BRIDGE", "their BRIDGE"), int(HOLD_S)], obj_t / HOLD_S, ("%.1f s" % obj_t) + ("   bonus: REACTOR %s" % ("off ✓" if bonus_done else "%.0f / %d s" % [bonus_t, int(REACTOR_S)]))
		+ ("   CUTTING IN: %.0f s" % cutting if cutting > 0.0 else "") + ("   cards: " + " ".join(cards.keys()) if not cards.is_empty() else "")]

## a foe that one of the picked squad is told to fight
func is_target(i: int) -> bool:
	for j in _squad():
		if int(crew[j].get("focus", -1)) == i:
			return true
	return false

func _squad() -> Array:
	var out: Array = []
	for i in squad:
		if float(crew[i]["hp"]) > 0.0 and int(crew[i]["team"]) == 0:
			out.append(i)
	if out.is_empty() and sel >= 0 and float(crew[sel]["hp"]) > 0.0:
		out.append(sel)
	return out

## who an order without a place is for. Walking one person by hand, HOLD is for the others and RETREAT for everyone
func _told(and_me: bool) -> Array:
	return drive.others(and_me) if drive and drive.leading and _squad().size() == 1 else _squad()

## picked, and the player means to say what they do (not only picked for them at the start)
func _spoken_for(i: int) -> bool:
	return is_selected(i) and not (drive and drive.fresh)

func _set_squad(list: Array) -> void:
	squad = list
	sel = list[0] if not list.is_empty() else -1
	_build_keys()

func toggle_formation() -> void:
	formation = "wedge" if formation == "line" else "line"
	help_t = rt
	_say("Formation: %s. Right-click a spot and the picked squad stands that way, facing where they walked." % formation.to_upper())
	_build_keys()

## stance: attack (more damage, less guard) / guard (block) / grapple (pin a foe)
func _cycle_stance(i: int) -> void:
	var m: Dictionary = crew[i]
	m["stance"] = STANCES[(STANCES.find(m["stance"]) + 1) % STANCES.size()]
	_say("%s: %s." % [m["name"], {"attack": "ATTACK — hits harder, guards less", "guard": "GUARD — blocks half, pushes forward slowly",
		"grapple": "GRAPPLE — pins one foe so they cannot reach a console"}[m["stance"]]])
	_build_keys()

## flash grenade into the selected crew member's room: everyone there is stunned, unless helmeted
func _flash() -> void:
	if sel < 0 or done != "" or not GameState.ship.use_kit("flash_grenade"):
		_say("Pick a crew member first, and carry flash grenades (Outfitter).")
		return
	var m: Dictionary = crew[sel]
	var n := 0
	for o in crew:
		if o["hp"] > 0.0 and o["ship"] == m["ship"] and o["room"] == m["room"] and float(o["move"]) <= 0.0 and not o["st"]["helmet"]:
			o["stun"] = 3.0
			n += 1
	Sound.play("explosion", -4.0)
	_say("FLASH! %d stunned in %s for 3 s (helmets protect)." % [n, m["room"]])

## weld the doors of the picked crew member's room (door seal kit), or close the blast doors from the bridge
func _seal() -> void:
	var s = GameState.ship
	if sel < 0 or done != "" or int(crew[sel]["ship"]) != 0:
		_say("Pick one of your crew on your own ship: D seals the doors of their room.")
		return
	if not (lay[0].get("hatches", []) as Array).is_empty() and _manned(0, "BRIDGE") and seal_hatches(0) > 0:
		return                                         # full-size deck: the bridge seals the spine's bulkheads
	var rn: String = crew[sel]["room"]
	var blast: bool = s.outfit.has("blast_doors") and _manned(0, "BRIDGE")
	if not blast and not s.use_kit("door_seal"):
		_say("No door seal kits left (Outfitter), and no blast doors.")
		return
	sides[0]["rooms"][rn]["seal"] = 20.0
	Sound.play("zz_bulkhead")
	_say("%s: doors of %s sealed%s. Strength %d ÷ their cutting rate %d a second = %d s to cut through." % [crew[sel]["name"], rn, " from the bridge" if blast else "",
		int(Tactics.WELD_STRENGTH), int(Tactics.CUT_RATE["boarder"]), int(Tactics.cut_time(Tactics.WELD_STRENGTH, Tactics.CUT_RATE["boarder"]))])

func _gear_card() -> void:
	TelemetryExplain.show_custom("Boarding physics", "F = Δp × A      m₁v₁ = m₂v₂      to hit: d20 + bonus ≥ 10 + defence", [
		"A hole in the hull: air at 101 kPa pushes through a 0.5 m² hole with 101 000 × 0.5 = 50 500 N, about the weight of a large car. People are knocked off their feet unless their boots are magnetic.",
		"In zero g (engines out, no spin) every blow pushes BOTH fighters apart. Momentum is shared: a 30 kg·m/s punch moves a 45 kg Aethel at 0.67 m/s but a 140 kg Vaurak at only 0.21 m/s.",
		"Every attack rolls a 20-sided dice and adds the fighter's bonus. Armour, a shield, cover and quick feet raise the number needed.",
		"Guns inside a ship can hole the hull. The hull risk is the chance per second that a miss punches through an outer wall.",
		"Keys: G changes the picked crew member's stance (Attack / Guard / Grapple). F throws a flash grenade into their room. V seals the doors of their room.",
	])

## whose record a fighter of ours is (the captain, or one of the crew): what they own is written there
func source_of(i: int) -> Dictionary:
	var src: Dictionary = crew[i].get("src", {})
	return src if not src.is_empty() and src.has("gear") else {}

## the locker was opened: what everyone here wears and does from now on
func gear_changed() -> void:
	for i in crew.size():
		var src := source_of(i)
		if int(crew[i]["team"]) != 0 or src.is_empty():
			continue
		var m: Dictionary = crew[i]
		var air := float(m["air"])
		var was := float(m["st"].get("hp", 0.0))
		_set_gear(m, (src["gear"] as Dictionary).duplicate())
		m["air"] = minf(air, float(m["air"]))
		var more := float(m["st"].get("hp", 0.0)) - was
		m["hp_max"] = float(m.get("hp_max", 100.0)) + more
		if float(m["hp"]) > 0.0:
			m["hp"] = clampf(float(m["hp"]) + more, 1.0, float(m["hp_max"]))
	_build_keys()

var gear_box: Control
## I, GEAR: what everyone wears, how good it is and what is in the locker; the clock stops
func open_gear() -> void:
	if gear_box != null or drive == null or done != "" or drive.wearers().is_empty():
		return
	var was := paused
	paused = true
	var a = load("res://src/scenes/Armoury.gd").new()
	a.field = self
	if drive.who() >= 0:
		a.who = maxi(0, drive.wearers().find(source_of(sel)))
	a.z_index = 60
	a.closed.connect(func():
		gear_box = null
		a.queue_free()
		paused = was
		gear_changed())
	gear_box = a
	add_child(a)

func _toggle_pause() -> void:
	paused = not paused
	_build_keys()

func _input(event: InputEvent) -> void:
	if gear_box != null:
		if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_I]:
			gear_box.closed.emit()
			get_viewport().set_input_as_handled()
		return
	if drive and done == "" and puzzle == null and event is InputEventKey and event.pressed and not event.echo and _by_hand_key(event.keycode):
		get_viewport().set_input_as_handled()
		return
	if drive and done == "" and puzzle == null and Pad._menu() == null:
		if event is InputEventJoypadButton:
			pad_used = pad_used or paused
			drive.button(Pad.code(event), event.pressed)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			var tb: int = Pad.LT if event.axis == JOY_AXIS_TRIGGER_LEFT else Pad.RT
			if (event.axis_value > 0.5) != bool(drive.swallowed.get(tb, false)):
				drive.button(tb, event.axis_value > 0.5)
			get_viewport().set_input_as_handled()
			return
	elif v3 and drive == null and event is InputEventJoypadButton and event.pressed and done == "" and Pad._menu() == null:
		_pad_button(event.button_index)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_P] and done == "" and not offer:
			_toggle_pause()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_V or (event.keycode == KEY_E and v3):
			toggle_view()
			cam_hold = rt + 4.0
		elif event.keycode == KEY_Q and v3:
			v3.turn(-1)
			cam_hold = rt + 4.0
			_build_keys()
		elif event.keycode == KEY_U:
			GameState.set_auto_pause(not GameState.auto_pause)
			_say("Auto-pause %s." % ("on: the fight stops when an enemy is first seen or someone falls" if GameState.auto_pause else "off"))
		elif event.keycode == KEY_T:
			toggle_formation()
		elif event.keycode == KEY_C and v3:
			_frame_squad()
			cam_hold = rt + 6.0
		elif event.keycode == KEY_O and v3:
			toggle_overview()
		elif drive and event.keycode == KEY_TAB and done == "":
			drive.switch(1)
			get_viewport().set_input_as_handled()
		elif drive and event.keycode == KEY_M and done == "":
			drive.gather()                              # M: everyone to me
		elif drive and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			pass                                       # the arrow keys walk (BoardDrive)
		elif v3 and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			var dv: Vector2 = {KEY_LEFT: Vector2(40, 0), KEY_RIGHT: Vector2(-40, 0), KEY_UP: Vector2(0, 40), KEY_DOWN: Vector2(0, -40)}[event.keycode]
			v3.pan_by(dv)
		elif event.keycode == KEY_G and sel >= 0:
			_cycle_stance(sel)
		elif event.keycode == KEY_N and sel >= 0:
			dodge(sel)                                 # N: the selected crew member rolls out of the line
		elif event.keycode == KEY_F:
			_flash()
		elif event.keycode == KEY_D:
			_seal()
		elif event.keycode == KEY_H and done == "" and event.shift_pressed:
			_order_medbay()
		elif event.keycode == KEY_H and done == "" and v3:
			order_hold(_told(false))
		elif event.keycode == KEY_H and done == "":
			_order_medbay()
		elif event.keycode == KEY_R and done == "" and v3:
			order_retreat(_told(true))
		elif event.keycode == KEY_A and done == "":
			_order_repel()
		elif event.keycode == KEY_B and done == "":
			_board()
		elif event.keycode == KEY_X and done == "":
			_recall()
		elif event.keycode == KEY_K:
			GameState.set_finisher_cam(not GameState.finisher_cam)
			_say("Finisher cam %s (K)." % ("on" if GameState.finisher_cam else "off"))
		elif event.keycode == KEY_Z:
			if zoom_to > 1.01:
				set_zoom(1.0, VIEW.get_center())
			else:
				set_zoom(2.5, _crew_pos(sel) if sel >= 0 else _deck_rect(0).get_center())
		elif v3 and event.keycode >= KEY_1 and event.keycode <= KEY_3 and event.ctrl_pressed:
			save_squad(event.keycode - KEY_1)
		elif v3 and event.keycode >= KEY_1 and event.keycode <= KEY_3 and saved_squads.has(event.keycode - KEY_1) and not event.shift_pressed:
			recall_squad(event.keycode - KEY_1)
		elif event.keycode >= KEY_1 and event.keycode <= KEY_8:
			var n: int = event.keycode - KEY_1
			var mine := _my_crew()
			if n < mine.size():
				if event.shift_pressed and v3:
					var sq := _squad()
					if sq.has(mine[n]):
						sq.erase(mine[n])
					else:
						sq.append(mine[n])
					_set_squad(sq)
				elif drive:
					drive.pick(mine[n])
				else:
					_select(mine[n])

## walking a boarding by hand W A S D are for walking, so these moved: R strike, H medkit, I gear, V seal, J hold, L fall back
func _by_hand_key(k: int) -> bool:
	match k:
		KEY_W, KEY_A, KEY_S, KEY_D: pass
		KEY_R: drive.arms.strike()
		KEY_H: drive.arms.heal()
		KEY_I: open_gear()
		KEY_V: _seal()
		KEY_J: order_hold(_told(false))
		KEY_L: order_retreat(_told(true))
		KEY_SHIFT, KEY_N: drive.arms.roll()
		_: return false
	return true

func _gui_input(event: InputEvent) -> void:
	if v3:
		_gui_3d(event)
		return
	if not (event is InputEventMouseButton and event.pressed):
		return
	if v3 and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		v3.zoom = clampf(v3.zoom * (1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15), 0.7, 3.0)
		return
	if done != "":
		return
	var p: Vector2 = event.position
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		set_zoom(zoom_to + 0.5, _to_world(p))
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		set_zoom(zoom_to - 0.5, _to_world(p) if zoom_to > 1.5 else VIEW.get_center())
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		sel = -1                                    # right-click lets go of a crew member
		_build_keys()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	for k in SYS.size():
		for d in [-1, 1]:
			if _pbtn(k, d).has_point(p):
				_power(SYS[k], d)
				return
	if not VIEW.has_point(p):
		return
	if v3 and sel >= 0:                             # with one of ours picked, click a foe: target them
		for i in crew.size():
			var e: Dictionary = crew[i]
			if int(e["team"]) == 0 or float(e["hp"]) <= 0.0 or float(e["fly"]) > 0.0:
				continue
			var esd: int = e["ship"]
			var efoot: Vector2 = v3.logic_to_screen(esd, _crew_pos(i))
			var ehead: Vector2 = v3.world_to_screen(esd, v3.w3(esd, Vector2(e["pos"])) + Vector3(0, 1.9, 0))
			if Geometry2D.get_closest_point_to_segment(p, efoot, ehead).distance_to(p) < 7.0:
				_target(sel, i)
				return
	if v3:                                          # crew stand up in 3D: pick them on screen
		for i in _my_crew():
			var sd: int = crew[i]["ship"]
			var foot: Vector2 = v3.logic_to_screen(sd, _crew_pos(i))
			var head: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(crew[i]["pos"])) + Vector3(0, 1.9, 0))
			if Geometry2D.get_closest_point_to_segment(p, foot, head).distance_to(p) < 7.0:
				_select(i)
				return
	p = _to_world(p)
	# click on one of your crew to pick them up
	for i in _my_crew():
		if _crew_pos(i).distance_to(p) < float(lay[crew[i]["ship"]]["T"]) * 0.45:
			_select(i)
			return
	for side in 2:
		for rn in sides[side]["rooms"]:
			if (sides[side]["rooms"][rn]["rect"] as Rect2).has_point(p):
				_click_room(side, rn)
				return

# --- Myth-style control in the 3D view: drag a box, right-click to move or attack ---------------
func _gui_3d(event: InputEvent) -> void:
	# touch (TouchPad): pinch zooms at the fingers, two fingers drag the view like a middle-drag
	if event is InputEventMagnifyGesture:
		v3.zoom_at(event.factor, event.position)
		cam_hold = rt + 6.0
		return
	if event is InputEventPanGesture:
		v3.orbit(event.delta)
		cam_hold = rt + 6.0
		return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			v3.orbit(event.relative)
			cam_hold = rt + 6.0
		elif box_from.x >= 0.0 and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			box_to = event.position
		return
	if not event is InputEventMouseButton:
		return
	var p: Vector2 = event.position
	if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		v3.zoom_at(1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15, p)
		cam_hold = rt + 6.0
		return
	if done != "":
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if BATTLE.has_point(p) and drive and not paused and (drive.leading or drive.fresh) and drive.fight():
				drive.arms.press()                         # in a fight the button (or a finger) aims and shoots
				return
			if BATTLE.has_point(p):
				box_from = p
				box_to = p
				if drive:
					drive.hold_t = 0.0
			return
		if box_from.x < 0.0:
			return
		var a := box_from
		box_from = Vector2(-1, -1)
		if a.distance_to(p) > 5.0:
			_box_select(Rect2(a, Vector2.ZERO).expand(p), event.shift_pressed)
		else:
			_left_click(p, event.shift_pressed)
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_right_click(p)

# --- the action camera (director) ---------------------------------------------------------
## something worth seeing happened in a room: the camera cuts there for a moment
func _event(side: int, rn: String, dur: float, big: bool = false) -> void:
	if not v3 or cam_event_t > -4.0:
		return                                  # at most one cut every few seconds
	cam_event = {"kind": "room", "side": side, "room": rn, "big": big}
	cam_event_t = dur

func _fight_rooms() -> Array:
	# rooms where both crews stand: [score, side, room, centre (world)]
	var out: Array = []
	for side in 2:
		for rn in sides[side]["rooms"]:
			var ours := 0
			var theirs := 0
			var sum := Vector3.ZERO
			for m in crew:
				if float(m["hp"]) > 0.0 and float(m["fly"]) <= 0.0 and int(m["ship"]) == side and String(m["room"]) == rn:
					if int(m["team"]) == 0:
						ours += 1
					else:
						theirs += 1
					sum += v3.w3(side, Vector2(m["pos"]))
			if ours > 0 and theirs > 0:
				var score := float(ours + theirs) + (3.0 if side == 0 else 0.0)    # a fight on our own ship matters most
				out.append([score, side, rn, sum / float(ours + theirs)])
	out.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	return out

func _director(delta: float) -> void:
	cam_event_t -= delta
	cam_since += delta
	if not cam_auto or rt < cam_hold or "--nodirector" in OS.get_cmdline_user_args():
		return
	var want := {}
	var at := Vector3.ZERO
	var z := 1.0
	var fights_now := _fight_rooms()
	if cam_event_t > 0.0 and not cam_event.is_empty() and (fights_now.is_empty() or bool(cam_event.get("big", false))):
		want = cam_event
		var ri: Rect2i = lay[int(want["side"])]["rooms"][want["room"]]
		at = v3.w3(int(want["side"]), Vector2(ri.position) + Vector2(ri.size) * 0.5 - Vector2(0.5, 0.5))
		z = 3.0
	else:
		var fights := fights_now
		var crossing := -1
		for i in crew.size():
			if float(crew[i]["fly"]) > 0.0 and float(crew[i]["hp"]) > 0.0:
				crossing = i
		if not fights.is_empty():
			var f: Array = fights[0]
			# stay on the current fight a little while unless the new one is much bigger
			if String(cam_want.get("kind", "")) == "fight" and cam_since < 3.0:
				for g in fights:
					if int(g[1]) == int(cam_want["side"]) and String(g[2]) == String(cam_want["room"]):
						f = g
			want = {"kind": "fight", "side": f[1], "room": f[2]}
			at = f[3]
			z = 3.5
		elif crossing >= 0:
			want = {"kind": "tube"}
			at = (v3.tube_a + v3.tube_b) * 0.5
			z = 2.6
		else:
			var sq := _squad()
			var lead: int = sq[0] if not sq.is_empty() else -1
			if lead >= 0:
				want = {"kind": "crew", "i": lead}
				at = v3.w3(int(crew[lead]["ship"]), Vector2(crew[lead]["pos"]))
				z = 2.8
			else:
				want = {"kind": "overview"}
				at = Vector3.INF
	var same: bool = String(want.get("kind", "")) == String(cam_want.get("kind", "")) and int(want.get("side", -1)) == int(cam_want.get("side", -1)) and String(want.get("room", "")) == String(cam_want.get("room", ""))
	if not same:
		cam_since = 0.0
	if at == Vector3.INF:
		v3.pan_to = Vector3.ZERO
		v3.zoom_to = 1.0
	else:
		var cur: Vector3 = v3.ship_box(0).merge(v3.ship_box(1)).get_center() + v3.pan
		var far: bool = Vector2(cur.x - at.x, cur.z - at.z).length() > 14.0
		if not same and far:
			v3.cut_to(at, z)             # a cut, as an editor would, to the other ship or a far room
		else:
			v3.look(at, z)
	cam_want = want

## O: the whole battle (both ships); O again: back to the action camera
func toggle_overview() -> void:
	cam_auto = not cam_auto
	if not cam_auto:
		v3.look(v3.ship_box(0).merge(v3.ship_box(1)).get_center(), 1.0)
		v3.pan_to = Vector3.ZERO
		_say("Overview: both ships. Press O to follow the action again.")
	else:
		_say("Action camera: it follows the fight and cuts to hits.")
	_build_keys()

## an idle crew member of ours runs to a broken, burning or holed room that nobody is fixing
func _auto_repair() -> void:
	for rn in sides[0]["rooms"]:
		var r: Dictionary = sides[0]["rooms"][rn]
		if not (int(r["hp"]) < ROOM_HP or float(r["fire"]) > 0.0 or bool(r["breach"])):
			continue
		var covered := false
		for m in crew:
			if int(m["team"]) == 0 and float(m["hp"]) > 0.0 and ((int(m["ship"]) == 0 and String(m["room"]) == rn and float(m["move"]) <= 0.0) or (float(m["move"]) > 0.0 and int(m["to_ship"]) == 0 and String(m["to_room"]) == rn)):
				covered = true
		if covered:
			continue
		var best := -1
		var bd := INF
		for i in _my_crew():
			var m: Dictionary = crew[i]
			if float(m["hp"]) < 40.0 or int(m["ship"]) != 0 or float(m["move"]) > 0.0 or float(m["fly"]) > 0.0 or _spoken_for(i) or drive and drive.called and drive.comes(i) or int(m.get("focus", -1)) >= 0 or bool(m.get("hold", false)):
				continue
			if String(m["act"]) in ["fight", "grapple", "close_in", "fix", "fire", "held"] or String(m["room"]) == "BRIDGE":
				continue
			var d := Vector2(m["tile"]).distance_to(Vector2(lay[0]["console"][rn]))
			if d < bd:
				bd = d
				best = i
		if best >= 0:
			_move(best, 0, rn)
			crew[best]["run"] = true
			_say("%s runs to %s %s." % [crew[best]["name"], "put out the fire in" if float(r["fire"]) > 0.0 else "repair", NAMES.get(rn, rn)])
			return

## [?] Who wins a clash: the fight maths with the numbers of the fighters on screen (Support / Core / Stretch)
func _clash_card() -> void:
	var a := -1
	for i in _squad() + _my_crew():
		if String(crew[i]["act"]) in ["fight", "close_in", "grapple"] and int(crew[i].get("foe_i", -1)) >= 0:
			a = i
			break
	if a < 0:
		a = _my_crew()[0] if not _my_crew().is_empty() else 0
	var m: Dictionary = crew[a]
	var fi: int = int(m.get("foe_i", -1))
	if fi < 0:
		for i in crew.size():
			if int(crew[i]["team"]) == 1 and float(crew[i]["hp"]) > 0.0:
				fi = i
				break
	var f: Dictionary = crew[fi]
	var tier := String(GameState.story.difficulty)
	var gun: bool = bool(m.get("gun_on", false))
	var fgun: bool = bool(f.get("gun_on", String(f["st"]["gun"]) != ""))
	var look := RandomNumberGenerator.new()                # only to read the numbers: nothing is rolled in the fight
	var ha := D20.gun_s(m) if gun else D20.blow_s(m, tier)
	var hb := D20.gun_s(f) if fgun else D20.blow_s(f, tier)
	var a1 := D20.attack(m, f, gun, ha, _dmg_k(m, gun), D20.situation(m, f, gun, hit_mods(m, f, gun), 1.0, tier), look)
	var a2 := D20.attack(f, m, fgun, hb, _dmg_k(f, fgun), D20.situation(f, m, fgun, hit_mods(f, m, fgun), 1.0, tier), look)
	TelemetryExplain.show_custom("Will it hit? %s against %s" % [m["name"], f["name"]], "d20 + your bonus ≥ their defence      chance = faces that hit ÷ 20", D20.card(m, f, a1, a2, ha, hb, tier))

## C: the camera frames the rooms the picked squad (or the whole crew) stand in, tightly
func _frame_squad() -> void:
	var who := _squad()
	if who.is_empty():
		who = _my_crew()
	var rooms: Array = []
	for i in who:
		var m: Dictionary = crew[i]
		if float(m["hp"]) > 0.0 and float(m["fly"]) <= 0.0 and lay[int(m["ship"])]["rooms"].has(m["room"]):
			var k := [int(m["ship"]), String(m["room"])]
			if not rooms.has(k):
				rooms.append(k)
	frame_rooms(rooms)

func frame_rooms(rooms: Array) -> void:
	if rooms.is_empty():
		return
	var box := AABB()
	for k2 in rooms.size():
		var ri: Rect2i = lay[int(rooms[k2][0])]["rooms"][rooms[k2][1]]
		var a: Vector3 = v3.w3(int(rooms[k2][0]), Vector2(ri.position) - Vector2(0.5, 0.5))
		var b: AABB = AABB(a, Vector3(ri.size.x, 0, ri.size.y) * 2.0 + Vector3(0, 2.2, 0))
		box = b if k2 == 0 else box.merge(b)
	v3.look_box(box, 0.8)

## the crew member (of that team) drawn under a screen point, or -1
func _unit_at(p: Vector2, team: int) -> int:
	var best := -1
	var bd := 8.0
	for i in crew.size():
		var e: Dictionary = crew[i]
		if int(e["team"]) != team or float(e["hp"]) <= 0.0 or float(e["fly"]) > 0.0:
			continue
		var sd: int = e["ship"]
		var foot: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(e["pos"])))
		var head: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(e["pos"])) + Vector3(0, 2.2, 0))
		var d := Geometry2D.get_closest_point_to_segment(p, foot, head).distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best

func _box_select(r: Rect2, add: bool) -> void:
	var got: Array = _squad() if add else []
	for i in _my_crew():
		var m: Dictionary = crew[i]
		if float(m["hp"]) <= 0.0 or float(m["fly"]) > 0.0:
			continue
		var sd: int = m["ship"]
		var mid: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(m["pos"])) + Vector3(0, 0.8, 0))
		if r.grow(3.0).has_point(mid) and not got.has(i):
			got.append(i)
	_set_squad(got)
	if not got.is_empty():
		_say("Squad of %d picked. Right-click to move them (%s) or right-click a foe to attack." % [got.size(), formation])

func _left_click(p: Vector2, add: bool) -> void:
	var u := _unit_at(p, 0)
	if u >= 0:
		if add:
			var sq := _squad()
			if sq.has(u):
				sq.erase(u)
			else:
				sq.append(u)
			_set_squad(sq)
		else:
			_set_squad([u])
		return
	var sq2 := _squad()
	if not sq2.is_empty():
		var foe := _unit_at(p, 1)
		if foe >= 0:                                  # a tap on a foe: attack (works on touch screens too)
			_attack(sq2, foe)
			return
	var lp := _to_world(p)
	for side in 2:
		for rn in sides[side]["rooms"]:
			if (sides[side]["rooms"][rn]["rect"] as Rect2).has_point(lp):
				if not sq2.is_empty():
					var st: Array = v3.screen_to_tile(p)
					_formation_move(sq2, side, Vector2i(st[1]) if int(st[0]) == side else lay[side]["console"][rn])
				else:
					_click_room(side, rn)
				return
	if not sq2.is_empty():
		_set_squad([])                               # a click on empty space lets go

func _right_click(p: Vector2) -> void:
	var units := _squad()
	if units.is_empty():
		return
	var foe := _unit_at(p, 1)
	if foe >= 0:
		_attack(units, foe)
		return
	var st: Array = v3.screen_to_tile(p)
	if int(st[0]) < 0:
		return
	if Input.is_key_pressed(KEY_SHIFT):
		queue_move(units, int(st[0]), st[1])        # shift: go here after the current move
		return
	_formation_move(units, int(st[0]), st[1])

# --- orders (step 2): hold, retreat, queued moves, saved squads ---------------------------------
## HOLD: stand fast in guard stance, fight what comes in, do not chase or get sent to repairs
func order_hold(units: Array) -> void:
	for i in units:
		var m: Dictionary = crew[i]
		if float(m["fly"]) > 0.0:
			continue
		m["hold"] = true
		m["stance"] = "guard"
		m["focus"] = -1
		m["queue"] = []
		if not (m["path"] as Array).is_empty():
			# stop on the next tile
			m["path"] = [m["path"][0]]
			m["dest"] = m["path"][0]
	if not units.is_empty():
		_say("%s: HOLD — guard stance, holding the ground." % _who(units))
		v3.mark(int(crew[units[0]]["ship"]), Vector2(crew[units[0]]["pos"]))
	_build_keys()

## RETREAT: off their ship back to our airlock, or on our own ship back to the medbay; nobody chases
func order_retreat(units: Array) -> void:
	if drive:
		drive.leading = false
	for i in units:
		var m: Dictionary = crew[i]
		m["apart"] = true
		m["hold"] = false
		m["focus"] = -1
		m["queue"] = []
		m["stance"] = "guard"
		var home: String = _cargo_room()
		if int(m["ship"]) == 0 and float(m["fly"]) <= 0.0:
			home = "MEDBAY" if sides[0]["rooms"].has("MEDBAY") else home
		_move(i, 0, home)
		m["run"] = true
	if not units.is_empty():
		_say("%s: RETREAT — falling back." % _who(units))
		set_meta("retreating", true)
	_build_keys()

## shift + right-click: a waypoint after the current move (each one shown with a marker)
func queue_move(units: Array, side: int, tile: Vector2i) -> void:
	if drive:
		drive.ordered(units)
	var L: Dictionary = lay[side]
	var rn: String = L["walk"].get(tile, "")
	if rn == "" or rn == "HALL" or not sides[side]["rooms"].has(rn):
		return
	for i in units:
		var m: Dictionary = crew[i]
		if float(m["move"]) <= 0.0 and (m.get("queue", []) as Array).is_empty():
			_move_tile(i, side, rn, tile)
		else:
			if not m.has("queue"):
				m["queue"] = []
			(m["queue"] as Array).append([side, rn, tile])
	v3.mark(side, Vector2(tile))
	_say("%s: then → %s%s." % [_who(units), "their " if side == 1 else "", NAMES.get(rn, rn)])

## arrived: take the next queued waypoint, if any
func _next_waypoint(m: Dictionary) -> void:
	var q: Array = m.get("queue", [])
	if q.is_empty():
		return
	var w: Array = q.pop_front()
	_move_tile(crew.find(m), int(w[0]), String(w[1]), Vector2i(w[2]))

func save_squad(k: int) -> void:
	var sq := _squad()
	if sq.is_empty():
		return
	saved_squads[k] = sq.duplicate()
	_say("Squad %d saved (%d). Press %d to pick them again." % [k + 1, sq.size(), k + 1])

func recall_squad(k: int) -> void:
	var sq: Array = []
	for i in saved_squads.get(k, []):
		if float(crew[i]["hp"]) > 0.0:
			sq.append(i)
	_set_squad(sq)

func select_all() -> void:
	var sq: Array = []
	for i in _my_crew():
		if float(crew[i]["hp"]) > 0.0 and String(crew[i]["room"]) != "BRIDGE":
			sq.append(i)
	_set_squad(sq)

func _who(units: Array) -> String:
	return String(crew[units[0]]["name"]) if units.size() == 1 else "Squad (%d)" % units.size()

func _attack(units: Array, foe: int) -> void:
	for i in units:
		_target(i, foe, false)
	v3.mark(int(crew[foe]["ship"]), Vector2(crew[foe]["pos"]), true)
	_say("%s: attack %s." % [crew[units[0]]["name"] if units.size() == 1 else "Squad (%d)" % units.size(), crew[foe]["name"]])
	_build_keys()

## Formations (Myth): the squad stands in a line across, or a wedge behind the first, at the clicked
## spot, facing the way they walked. Spots stay inside the room clicked; the rules are unchanged.
func _formation_move(units: Array, side: int, tile: Vector2i) -> void:
	var L: Dictionary = lay[side]
	var rn: String = L["walk"].get(tile, "")
	if rn == "" or rn == "HALL":
		# a corridor or outside: the nearest room
		var bd := INF
		for r2 in L["rooms"]:
			for tl in L["tiles"][r2]:
				var d := Vector2(tl - tile).length()
				if d < bd:
					bd = d
					rn = r2
					tile = tl
	if rn == "" or not sides[side]["rooms"].has(rn):
		return
	var from := Vector2.ZERO
	for i in units:
		from += Vector2(crew[i]["pos"]) if int(crew[i]["ship"]) == side else Vector2(-3 if side == 1 else L["W"] + 3, L["H"] * 0.5)
	from /= float(units.size())
	var fwd := (Vector2(tile) - from)
	fwd = fwd.normalized() if fwd.length() > 0.3 else Vector2(1 if side == 0 else -1, 0)
	var side_v := Vector2(-fwd.y, fwd.x)
	var spots: Array = []
	var n := units.size()
	for k in n:
		var off := Vector2.ZERO
		if formation == "line":
			off = side_v * (k - (n - 1) * 0.5)
		else:
			var rank := (k + 1) / 2
			off = -fwd * rank + side_v * rank * (1 if k % 2 == 1 else -1)
		spots.append(Vector2(tile) + off)
	# snap each spot to a free floor tile of that room, nearest first
	var free: Array = (L["tiles"][rn] as Array).duplicate()
	var taken := {}
	for j in crew.size():
		if not units.has(j) and float(crew[j]["hp"]) > 0.0 and int(crew[j]["ship"]) == side and float(crew[j]["move"]) <= 0.0:
			taken[crew[j]["tile"]] = true
	if drive:
		drive.ordered(units)
	for k in n:
		var i: int = units[k]
		var best: Vector2i = L["console"][rn]
		var bd2 := INF
		for tl in free:
			if taken.has(tl):
				continue
			var d2 := (Vector2(tl) - Vector2(spots[k])).length()
			if d2 < bd2:
				bd2 = d2
				best = tl
		taken[best] = true
		_move_tile(i, side, rn, best)
		v3.mark(side, Vector2(best))
	_say("%s → %s%s (%s)." % [crew[units[0]]["name"] if n == 1 else "Squad (%d)" % n, "their " if side == 1 else "", NAMES.get(rn, rn) if side == 0 else rn, formation])
	_build_keys()

## move to one floor tile (inside room rn), across in a pod if it is on the other ship
func _move_tile(i: int, side: int, rn: String, tile: Vector2i) -> void:
	_move(i, side, rn)
	var m: Dictionary = crew[i]
	m["dest"] = tile
	if float(m["fly"]) > 0.0:
		return
	m["path"] = _path(side, m["tile"], tile)
	m["move"] = 0.0 if (m["path"] as Array).is_empty() else 1.0
	if (m["path"] as Array).is_empty():
		m["room"] = rn

## Target order (FTL): the picked crew member goes after one foe, following them room to room.
func _target(i: int, foe: int, tell: bool = true) -> void:
	var m: Dictionary = crew[i]
	var e: Dictionary = crew[foe]
	m["focus"] = foe
	_move(i, int(e["ship"]), String(e["room"]))
	if tell:
		_say("%s: target %s." % [m["name"], e["name"]])
		sel = -1
		squad = []
		_build_keys()

func _click_room(side: int, rn: String) -> void:
	if sel >= 0 and crew[sel]["hp"] > 0.0:
		_move(sel, side, rn)
		_say("%s → %s%s" % [crew[sel]["name"], "their " if side == 1 else "", rn])
		sel = -1
	elif side == 1 and v3:
		_say("Pick a squad first (drag a box round them), then right-click their %s." % rn)
	elif side == 1:
		sides[0]["target"] = rn
		_say("Guns aimed at their %s." % rn)
	else:
		sel_room = "" if sel_room == rn else rn
	_build_keys()

func _move(i: int, side: int, rn: String) -> void:
	var m: Dictionary = crew[i]
	if bool(m.get("downed", false)):
		return                                         # the downed can't walk
	m["hold"] = false
	m.erase("step_to")
	m["order_t"] = t                               # (a move of their own choosing puts this back: see _go)
	if int(m["team"]) == 0:
		Mind.feel(m, "order")
	if int(m.get("focus", -1)) >= 0 and (int(crew[int(m["focus"])]["ship"]) != side or String(crew[int(m["focus"])]["room"]) != rn):
		m["focus"] = -1                             # sent somewhere else: the target order ends
	if float(m["fly"]) > 0.0 and int(m["to_ship"]) == side:
		m["to_room"] = rn                           # already crossing: just land somewhere else
		m["dest"] = _pick_tile(side, rn, i)
		return
	m["to_ship"] = side
	m["to_room"] = rn
	m["dest"] = _pick_tile(side, rn, i)
	if tube_walk and side != int(m["ship"]) and float(m["fly"]) <= 0.0:
		# across on foot: walk to our airlock first, then run the tube (see _walk)
		m["xfer"] = true
		m["run"] = true
		m["path"] = _path(int(m["ship"]), m["tile"], _airlock(int(m["ship"])))
		m["move"] = 1.0
		if (m["path"] as Array).is_empty():
			_start_cross(i)
		return
	m["xfer"] = false
	if side != int(m["ship"]) or float(m["fly"]) > 0.0:
		# across to the other ship in a boarding pod
		m["from_px"] = _crew_pos(i)
		m["fly"] = 2.0
		m["path"] = []
		m["move"] = 1.0
		return
	m["path"] = _path(side, m["tile"], m["dest"])
	if m["path"].is_empty():
		m["room"] = rn
		m["move"] = 0.0
	else:
		m["move"] = 1.0

## inside one ship (the owner's boarding): the boarders come in at its airlock, everyone else is at their posts.
## Attack: up to four of ours in their airlock. Defend: up to four of theirs in ours. The fight stays on that deck.
func _enter_ship(side: int) -> void:
	var team := 0 if side == 1 else 1
	var cap_n := SQUAD_MAX if team == 0 else 4      # X-COM: up to 8 of ours (officers and fighters); their boarding party is 4
	var picked: Array = (get_meta("params", {}) as Dictionary).get("squad", [])
	var who: Array = []
	if team == 0 and not picked.is_empty():          # names picked before the boarding
		for i in crew.size():
			if int(crew[i]["team"]) == 0 and String(crew[i]["name"]) in picked and who.size() < cap_n:
				who.append(i)
	for i in crew.size():
		if int(crew[i]["team"]) == team and float(crew[i]["hp"]) > 0.0 and who.size() < cap_n and String(crew[i].get("role", "")) != "captain" and not bool(crew[i].get("captain", false)):
			who.append(i)
	if who.size() < cap_n:                          # a small crew: the captain comes too
		for i in crew.size():
			if int(crew[i]["team"]) == team and float(crew[i]["hp"]) > 0.0 and not i in who and who.size() < cap_n:
				who.append(i)
	var L: Dictionary = lay[side]
	var tiles: Array = [_airlock(side)]
	var k := 0
	while tiles.size() < who.size() + 2 and k < tiles.size():     # the free floor nearest the airlock
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var tl: Vector2i = tiles[k] + dv
			if L["walk"].has(tl) and not tl in tiles:
				tiles.append(tl)
		k += 1
	for n in who.size():
		var m: Dictionary = crew[who[n]]
		var tl: Vector2i = tiles[n % tiles.size()]
		m["ship"] = side
		m["to_ship"] = side
		m["room"] = _room_near(side, tl)
		m["to_room"] = m["room"]
		m["tile"] = tl
		m["pos"] = Vector2(tl)
		m["dest"] = Vector2(tl)
		m["path"] = []
		m["move"] = 0.0
		m["fly"] = 0.0
		m["xfer"] = false
		m["face"] = Vector2(1, 0) if side == 1 else Vector2(-1, 0)
	boarded = true                                  # no second boarding party from their side
	if side == 1:
		_say("Through their airlock: %d of us aboard. Nothing past the next door is known yet." % who.size())
	else:
		_say("Boarders! %d of them are through our airlock." % who.size())

# --- X-COM casualties (Downed.gd): ours fall, bleed out unless a squadmate stays beside them 3 s ---
func _casualties(delta: float) -> void:
	var tr := Downed.tier()
	for i in crew.size():
		var m: Dictionary = crew[i]
		if int(m["team"]) != 0:
			continue
		if float(m["hp"]) <= 0.0 and not bool(m.get("downed", false)):
			Downed.fall(m, tr)
			m["path"] = []
			m["move"] = 0.0
			_say("%s is down! %s" % [m["name"], "A squadmate beside them for %d s saves them." % int(Downed.STAB_S) if not is_inf(float(m["bleed"])) else "They will be carried out."])
			_auto_pause("%s is down" % m["name"])
		if not bool(m.get("downed", false)):
			continue
		match Downed.step(m, delta, nearest_up(i)):
			"stable":
				_say("%s is stable: down, but they will live." % m["name"])
			"dead":
				_say("%s has bled out." % m["name"])

## tiles to the nearest of ours still standing on the same deck
func nearest_up(i: int) -> float:
	var m: Dictionary = crew[i]
	var best := INF
	for j in crew.size():
		var o: Dictionary = crew[j]
		if j == i or int(o["team"]) != 0 or float(o["hp"]) <= 0.0 or int(o["ship"]) != int(m["ship"]) or float(o["fly"]) > 0.0:
			continue
		best = minf(best, Vector2(o["pos"]).distance_to(Vector2(m["pos"])))
	return best

## after the fight: the squad report, written to the roster (Downed.write_back)
func squad_report() -> Array:
	var entries: Array = []
	var all_down := true
	for m in crew:
		if int(m["team"]) == 0 and float(m["hp"]) > 0.0:
			all_down = false
	for m in crew:
		if int(m["team"]) != 0:
			continue
		if all_down and bool(m.get("downed", false)) and not bool(m.get("dead", false)) and String(done) != "lost":
			m["stable"] = true
		entries.append({"m": m, "src": m.get("src", {}), "hp_max": float(m.get("hp_max", 100.0)), "role": String(m.get("role", ""))})
	return Downed.write_back(entries, Downed.tier())

## the room a deck tile belongs to, or (in a corridor) the nearest room
func _room_near(side: int, tl: Vector2i) -> String:
	var L: Dictionary = lay[side]
	var rn := String(L["walk"].get(tl, ""))
	if sides[side]["rooms"].has(rn):
		return rn
	var best := ""
	var bd := INF
	for t2 in L["walk"]:
		var r2 := String(L["walk"][t2])
		if sides[side]["rooms"].has(r2) and Vector2(t2).distance_to(Vector2(tl)) < bd:
			bd = Vector2(t2).distance_to(Vector2(tl))
			best = r2
	return best

## is this person drawn (and their bar shown)? In a one-ship boarding only what our people can see
func shown(i: int) -> bool:
	return v3 == null or v3.crew_shown(i)

## the deck tile at the boarding tube's mouth: our ship's right side, their ship's nose (left), mid-deck
func _airlock(side: int) -> Vector2i:
	if not airlocks.has(side) and lay[side].get("kind", "") == "ship" and lay[side]["tiles"].has("R1"):
		var best: Vector2i = lay[side]["tiles"]["R1"][0]     # the airlock's outer row (on the hull), its middle
		var r: Rect2i = lay[side]["rooms"]["R1"]
		for tl in lay[side]["tiles"]["R1"]:
			if tl.y > best.y or (tl.y == best.y and absi(tl.x - r.get_center().x) < absi(best.x - r.get_center().x)):
				best = tl
		airlocks[side] = best
	if not airlocks.has(side):
		var L: Dictionary = lay[side]
		var want := Vector2(float(L["W"]) - 0.5 if side == 0 else -0.5, float(L["H"]) * 0.5 - 0.5)
		var best: Vector2i = L["walk"].keys()[0]
		for tl in L["walk"]:
			if Vector2(tl).distance_to(want) < Vector2(best).distance_to(want):
				best = tl
		airlocks[side] = best
	return airlocks[side]

## at the airlock: two seconds' run through the tube (the same crossing time as before)
func _start_cross(i: int) -> void:
	var m: Dictionary = crew[i]
	m["xfer"] = false
	m["from_px"] = _crew_pos(i)
	m["fly"] = 1.2                                  # 6 m of tube at a run
	m["fly0"] = 1.2
	m["path"] = []
	m["move"] = 1.0

func _board() -> void:
	var tgt: String = sides[0]["target"] if sides[0]["target"] != "" else "WEAPONS"
	var sent := []
	if sel >= 0:
		sent.append(sel)
	else:
		for i in _my_crew():
			if crew[i]["ship"] == 0 and crew[i]["room"] != "BRIDGE" and sent.size() < 2:
				sent.append(i)
	for i in sent:
		_move(i, 1, tgt)
	if not sent.is_empty() and GameState.ship.use_kit("breach_charge"):
		charge_room = tgt
		_say("They carry a breach charge for the %s wall." % tgt)
	sel = -1
	if sent.is_empty():
		return
	_say("Boarding party (%d) crossing to their %s!" % [sent.size(), tgt])
	_build_keys()

## Orders (the crew still decide how): H heals, A repels boarders.
func _order_medbay() -> void:
	var sent := 0
	for i in _my_crew():
		var m: Dictionary = crew[i]
		if m["hp"] <= 0.0 or int(m["ship"]) != 0:
			continue
		if (sel >= 0 and i == sel) or (sel < 0 and float(m["hp"]) < 50.0):
			_move(i, 0, "MEDBAY")
			sent += 1
	_say("%d to the medbay: it heals 6 health a second while it has power." % sent if sent > 0 else "Nobody hurt enough to send to the medbay (select someone to send them anyway).")

func _order_repel() -> void:
	var count := {}
	for m in crew:
		if m["team"] == 1 and m["hp"] > 0.0 and int(m["ship"]) == 0:
			# a boarder still walking in counts at the room they are heading for
			var where: String = String(m["to_room"]) if float(m["move"]) > 0.0 and int(m["to_ship"]) == 0 else String(m["room"])
			if sides[0]["rooms"].has(where):
				count[where] = int(count.get(where, 0)) + 1
	if count.is_empty():
		_say("No boarders on our ship.")
		return
	var worst := ""
	for rn in count:
		if worst == "" or int(count[rn]) > int(count[worst]):
			worst = rn
	var sent := 0
	for i in _my_crew():
		var m: Dictionary = crew[i]
		if m["hp"] > 0.0 and int(m["ship"]) == 0 and m["room"] != worst and float(m["hp"]) >= 30.0 and not bool(m.get("hold", false)):
			_move(i, 0, worst)
			sent += 1
	_say("All hands to %s: %d going to repel %d boarder%s." % [worst, sent, int(count[worst]), "" if int(count[worst]) == 1 else "s"])

func _recall() -> void:
	for i in _my_crew():
		if crew[i]["ship"] == 1 or int(crew[i]["to_ship"]) == 1:
			_move(i, 0, "O2")
	_say("Boarders recalled.")

func _vent() -> void:
	if sel_room == "":
		return
	var r: Dictionary = sides[0]["rooms"][sel_room]
	r["vent"] = not r["vent"]
	_say(("%s VENTED to space: the air rushes out." if r["vent"] else "%s sealed again — the oxygen system refills it.") % sel_room)
	_build_keys()

func _fire_missile() -> void:
	if v3:
		return                              # no ship guns in the boarding mode
	var s = GameState.ship
	if s.missiles <= 0 or miss_cd > 0.0 or done != "":
		return
	if sides[0]["target"] == "":
		_say("Pick a target room first (click one of their rooms).")
		return
	if _eff(0, "WEAPONS") < 1:
		_say("WEAPONS has no power — missiles cannot launch.")
		return
	s.missiles -= 1
	miss_cd = 2.0
	_shoot(0, sides[0]["target"], s.missile_mj(), true)
	_build_keys()

func _accept() -> void:
	offer = false
	paused = false
	_finish("surrendered")

func _refuse() -> void:
	offer = false
	paused = false
	_say("You refuse. The fight goes on.")
	_build_keys()

# --- systems ----------------------------------------------------------------

func _my_crew() -> Array:
	var out := []
	for i in crew.size():
		if crew[i]["team"] == 0 and crew[i]["hp"] > 0.0:
			out.append(i)
	return out

func _alive(team: int) -> int:
	var n := 0
	for m in crew:
		if m["team"] == team and m["hp"] > 0.0:
			n += 1
	return n

func _avail(side: int) -> int:
	# a damaged reactor makes less power: 2 bars lost per broken part
	return maxi(0, int(sides[side]["bars"]) - 2 * (ROOM_HP - int(sides[side]["rooms"]["REACTOR"]["hp"])))

func _used(side: int) -> int:
	var n := 0
	for sy in SYS:
		n += int(sides[side]["power"][sy])
	return n

func _eff(side: int, sy: String) -> int:
	# a room can only use as many bars as it has working parts
	return mini(int(sides[side]["power"][sy]), int(sides[side]["rooms"][sy]["hp"]) + 1 if int(sides[side]["rooms"][sy]["hp"]) > 0 else 0)

func _manned(side: int, rn: String) -> bool:
	for m in crew:
		if m["team"] == side and m["ship"] == side and m["room"] == rn and m["hp"] > 0.0 and float(m["move"]) <= 0.0:
			return true
	return false

func _shield_max(side: int) -> float:
	var base: float = GameState.ship.shield_mj() if side == 0 else float(c["shield_mj"])
	return base * minf(1.0, _eff(side, "SHIELDS") / 3.0)

func _dodge(side: int) -> float:
	if not _manned(side, "BRIDGE"):
		return 0.0
	return _eff(side, "ENGINES") * 0.06 + (0.05 if _manned(side, "ENGINES") else 0.0)

func _shot_mj(side: int) -> float:
	if side == 0:
		return GameState.ship.laser_mw() * 0.5       # full-power pulse at point-blank range
	var w: Dictionary = c["weapon"]
	match String(w["kind"]):
		"laser": return float(w["mw"]) * 0.5
		"bolt": return float(w["mj"]) * int(w.get("n", 1))
	return 0.0

func _shot_cd(side: int) -> float:
	return 1.0 if side == 0 else float(c["weapon"].get("cd", 1.3))

# --- simulation ------------------------------------------------------------

func _process(delta: float) -> void:
	rt += delta
	for bo in booms:
		bo["life"] = float(bo["life"]) - delta
	booms = booms.filter(func(x): return float(x["life"]) > 0.0)
	for sh in shots:
		sh["life"] = float(sh["life"]) - delta
	shots = shots.filter(func(x): return float(x["life"]) > 0.0)
	if briefing and ("--hd2ddemo" in OS.get_cmdline_user_args() or "--fightdemo" in OS.get_cmdline_user_args()) and rt > 2.5:
		_begin()
	if v3 and "--hd2ddemo" in OS.get_cmdline_user_args():
		_demo_hd2d()
	elif "--fightdemo" in OS.get_cmdline_user_args() or (enc and enc.autopilot):
		_demo()
	_camera(delta)
	if not dice_line.is_empty():
		dice_line["life"] = float(dice_line["life"]) - delta
		if float(dice_line["life"]) <= 0.0:
			dice_line = {}
	if v3:
		_pad(delta)
		_director(delta)
		v3.refresh(delta)
	if paused or done != "" or offer:
		_redraw()
		return
	_sim(delta * PACE * (drive.arms.pace(delta, drive.fight()) if drive else 1.0))      # a little slower while you fight by hand
	_redraw()

## one step of the fight itself, without the picture (the fight probe in tools/dev/ai runs this alone)
func _sim(delta: float) -> void:
	t += delta
	miss_cd = maxf(0.0, miss_cd - delta)
	for side in 2:
		_side_step(side, delta)
	if minds:
		_mind_step(delta)
	_crew_step(delta)
	_casualties(delta)
	_auto_pause_step()
	_captain_step()
	_cards_step()
	_vents_step(delta)
	_damage_pops(delta)
	_reactor_restart(delta)
	ai_t -= delta
	if ai_t <= 0.0:
		ai_t = 1.0
		_ai()
		if minds:
			_our_ai()
		if v3:
			_auto_repair()
	_objectives(delta)
	if "--dicecard" in OS.get_cmdline_user_args() and t > 6.5 and not has_meta("dicecard"):
		set_meta("dicecard", true)                   # (for a picture of the [?] card, at any level)
		for g in OS.get_cmdline_user_args():
			if g.begins_with("--tier="):
				GameState.story.difficulty = g.substr(7)
		for i in crew.size():                        # someone with a gun that hurts
			if int(crew[i]["team"]) == 0 and float(crew[i]["st"]["gun_dmg"]) > 0.0:
				sel = i
				break
		_clash_card()
	_check_end()
	if int(t * 4.0) != int((t - delta) * 4.0):
		_build_keys()

## A dead ship's engineer works to restart the reactor unless we hold her REACTOR room.
func _reactor_restart(delta: float) -> void:
	if enc == null or not enc.dead:
		return
	for i in _my_crew():
		if crew[i]["ship"] == 1 and crew[i]["room"] == "REACTOR" and crew[i]["hp"] > 0.0 and float(crew[i]["move"]) <= 0.0:
			_hint("reactor_held", "We hold her REACTOR room: her engineer cannot restart it.")
			return
	enc.stun_t = float(enc.stun_t) - delta
	if float(enc.stun_t) <= 0.0:
		enc.dead = false
		enc.them["hull"] = maxf(float(enc.them["hull"]), 0.15 * float(c["hull_mj"]))
		remove_meta("held") if has_meta("held") else null
		_say("Her reactor is back up! Emergency power, %d MJ of hull: she fights on and our guns open fire again." % int(enc.them["hull"]))
		_build_keys()

func _redraw() -> void:
	queue_redraw()
	world.queue_redraw()
	hud.queue_redraw()

# --- camera: mouse wheel zooms at the pointer, Z zooms on the picked crew member ---

const VIEW := Rect2(0, 20, 640, 212)        # the part of the screen the ships live in

func _camera(delta: float) -> void:
	if v3:
		world.transform = Transform2D(0.0, -BATTLE.position)    # overlays are drawn in screen pixels
		return
	if sel >= 0 and zoom_to > 1.01 and crew[sel]["hp"] > 0.0:
		focus_to = _crew_pos(sel)                # follow them as they walk
	var k := 1.0 - exp(-delta * 8.0)
	zoom = lerpf(zoom, zoom_to, k)
	focus = focus.lerp(focus_to, k)
	if zoom_to <= 1.01:
		focus_to = VIEW.get_center()
	# keep the view inside the battle area
	var half := VIEW.size / (2.0 * zoom)
	focus.x = clampf(focus.x, VIEW.position.x + half.x, VIEW.end.x - half.x)
	focus.y = clampf(focus.y, VIEW.position.y + half.y, VIEW.end.y - half.y)
	tilt = move_toward(tilt, 1.0 if iso else 0.0, delta * 3.0)
	var e := tilt * tilt * (3.0 - 2.0 * tilt)
	var bx := Vector2(1, 0).lerp(ISO_X, e) * zoom
	var by := Vector2(0, 1).lerp(ISO_Y, e) * zoom
	var lin := Transform2D(bx, by, Vector2.ZERO)
	world.transform = Transform2D(bx, by, VIEW.get_center() - VIEW.position - lin * focus)

func _to_world(p: Vector2) -> Vector2:
	if v3:
		return v3.screen_to_logic(p)
	return world.transform.affine_inverse() * (p - VIEW.position)

# world-space vector that points straight up the screen (for wall height and upright crew)
func _up(h: float) -> Vector2:
	var lin := Transform2D(world.transform.x, world.transform.y, Vector2.ZERO).affine_inverse()
	return lin * Vector2(0, -h) * zoom

func _upright(p: Vector2) -> void:
	if tilt <= 0.001:
		return
	var lin := Transform2D(world.transform.x / zoom, world.transform.y / zoom, Vector2.ZERO).affine_inverse()
	cv.draw_set_transform_matrix(Transform2D(0.0, p) * lin * Transform2D(0.0, -p))

func toggle_view() -> void:
	if v3:
		v3.next_view()
		_say("View turned to face %s (Q / E turn it, the wheel zooms, middle-drag pans)." % v3.view_name())
		_build_keys()
		return
	iso = not iso
	_say("3/4 view: walls stand up, like looking in from above. Press V to go back." if iso else "Plan view, straight down.")
	_build_keys()

func set_zoom(z: float, at: Vector2) -> void:
	zoom_to = clampf(z, 1.0, 3.0)
	focus_to = at

func _side_step(side: int, delta: float) -> void:
	var sd: Dictionary = sides[side]
	# not enough power (reactor hit)? switch off bars, oxygen first
	while _used(side) > _avail(side):
		for sy in ["O2", "ENGINES", "WEAPONS", "SHIELDS"]:
			if int(sd["power"][sy]) > 0:
				sd["power"][sy] = int(sd["power"][sy]) - 1
				break
	# shields recharge in MW (= MJ per second)
	var stunned: bool = side == 1 and enc != null and float(enc.stun_t) > 0.0
	var base_mw: float = GameState.ship.shield_mw() if side == 0 else (0.0 if stunned else float(c["shield_mw"]))
	var smax := _shield_max(side)
	sd["shield"] = minf(smax, float(sd["shield"]) + base_mw * _eff(side, "SHIELDS") / 2.0 * (1.25 if _manned(side, "SHIELDS") else 1.0) * delta)
	# weapons charge, then fire at the target room
	var hold: bool = enc != null and ((side == 0 and bool(enc.dead)) or (side == 1 and bool(enc.last_stand)))   # nobody shoots a ship they mean to take
	if hold and side == 0 and v3 == null and float(sd["charge"]) == 0.0 and not has_meta("held"):
		set_meta("held", true)
		_say("Guns hold fire: her reactor is down and our party is aboard. Take her intact.")
	if v3 == null and _eff(side, "WEAPONS") > 0 and _shot_mj(side) > 0.0 and not stunned and not hold:
		sd["charge"] = minf(1.0, float(sd["charge"]) + _eff(side, "WEAPONS") * 0.25 / _shot_cd(side) * (1.2 if _manned(side, "WEAPONS") else 1.0) * delta)
		if float(sd["charge"]) >= 1.0 and sd["target"] != "":
			sd["charge"] = 0.0
			_shoot(side, sd["target"], _shot_mj(side), false)
	# air, fire and breaches in every room
	var o2_eff := _eff(side, "O2")
	for rn in sd["rooms"]:
		var r: Dictionary = sd["rooms"][rn]
		var o2: float = r["o2"]
		if r["vent"]:
			o2 -= 35.0 * delta
		elif r["breach"]:
			o2 -= 10.0 * delta
		elif o2_eff > 0:
			o2 += o2_eff * 5.0 * delta
		else:
			o2 -= 0.8 * delta
		if float(r["fire"]) > 0.0:
			o2 -= 3.0 * float(r["fire"]) * delta       # fire eats oxygen
			if o2 < 15.0:
				r["fire"] = maxf(0.0, float(r["fire"]) - 0.6 * delta)
			else:
				r["fire"] = minf(1.0, float(r["fire"]) + 0.06 * delta)
				r["burn"] = float(r["burn"]) + float(r["fire"]) * delta / 7.0
				if float(r["burn"]) >= 1.0:
					r["burn"] = 0.0
					r["hp"] = maxi(0, int(r["hp"]) - 1)
				var nbs: Array = lay[side]["nb"][rn]
				if float(r["fire"]) > 0.6 and not nbs.is_empty() and rng.randf() < 0.03 * delta * 10.0:
					var nb: String = nbs[rng.randi() % nbs.size()]
					if float(sd["rooms"][nb]["fire"]) <= 0.0 and float(sd["rooms"][nb]["o2"]) > 20.0:
						sd["rooms"][nb]["fire"] = 0.2
						_say("Fire spreads through the wall into %s%s!" % ["your " if side == 0 else "their ", nb])
		r["o2"] = clampf(o2, 0.0, 100.0)

## how fast they are on their feet: air, kit, build and what they carry
func _pace_k(m: Dictionary) -> float:
	var k := 1.0
	if float(sides[m["ship"]]["rooms"].get(m["room"], {"o2": 100.0})["o2"]) < 30.0:
		k *= 0.7                                    # short of breath
	k *= Gear.speed_k(m) if m.has("st") else 1.0
	if minds:
		k *= Mind.pace(m)                           # nobody walks in step
	if m.has("crate"):
		k *= 0.7                                    # carrying a crate
	if String(m["race"]) == "sylvari":
		k *= 1.25                                   # Sylvari: light and quick on their feet
	return k

## the way from tile a to b is shut for them (sealed, locked, a crawlway): they work at it for this frame. False: through they go
func _gate(m: Dictionary, a: Vector2i, b: Vector2i, delta: float) -> bool:
	# a sealed door stops anyone coming in until it is cut open
	var into: String = lay[m["ship"]]["walk"].get(b, "")
	var here_rn: String = lay[m["ship"]]["walk"].get(a, "")
	var rd: Dictionary = sides[m["ship"]]["rooms"].get(into, {})
	if into != here_rn and float(rd.get("seal", 0.0)) > 0.0:
		if m["st"]["cuts"]:
			rd["seal"] = maxf(0.0, float(rd["seal"]) - delta * 2.0)
			_hint("cut%s" % into, "%s is cutting through the sealed door of %s." % [m["name"], into])
		return true
	var ck := ShipLayout.dkey(a, b)
	if lay[m["ship"]].get("crawl", {}).has(ck) and String(m.get("crawl_done", "")) != ck:
		m["crawl_done"] = ck                     # the crawlway: CRAWL_S on hands and knees, then through
		m["crawl"] = CRAWL_S
		Sound.play_gap("zz_crawl", 1.0, -6.0)
		if int(m["team"]) != int(m["ship"]):
			_hint("crawl" + ck, "%s squeezes through the maintenance crawlway into %s: %d s on hands and knees." % [m["name"],
				_where(int(m["ship"]), String(lay[m["ship"]]["crawl"][ck]), String(lay[m["ship"]]["crawl"][ck])), int(CRAWL_S)])
		return true
	if _locked_for(m, a, b, delta):
		return true
	var hk: int = int(lay[m["ship"]].get("hatch_of", {}).get(ShipLayout.dkey(a, b), -1))
	if hk >= 0 and float(sides[m["ship"]]["hatch"][hk]) > 0.0 and int(m["team"]) != int(m["ship"]):
		# a sealed bulkhead: its own crew cycle it and it seals behind them; boarders have to cut it
		var own := false
		var hr := 2.0 if bool(m["st"]["cuts"]) else 1.0
		if _may_cut("hatch|%d|%d" % [int(m["ship"]), hk]):
			m["cutting"] = true
			sides[m["ship"]]["hatch"][hk] = maxf(0.0, float(sides[m["ship"]]["hatch"][hk]) - delta * hr)
		if not own and not (sides[m["ship"]]["hatch_heard"] as Dictionary).has(hk):
			sides[m["ship"]]["hatch_heard"][hk] = true
			var hst: float = HATCH * float(lay[m["ship"]]["hatches"][hk].get("strength", 1.0))
			_say("%s cuts at the sealed bulkhead at frame %d: %d ÷ %d a second = %d s." % [m["name"], int(lay[m["ship"]]["hatches"][hk]["frame"]), int(hst), int(hr), int(hst / hr)])
		if float(sides[m["ship"]]["hatch"][hk]) <= 0.0:
			_say("The bulkhead at frame %d is open." % int(lay[m["ship"]]["hatches"][hk]["frame"]))
		return true
	if into != here_rn and float(rd.get("heavy", 0.0)) > 0.0 and int(m["team"]) != int(m["ship"]):
		var rate := 2.0 if bool(m["st"]["cuts"]) else 1.0
		if _may_cut("heavy|%d|%s" % [int(m["ship"]), into]):
			m["cutting"] = true
			rd["heavy"] = maxf(0.0, float(rd["heavy"]) - delta * rate)
		if not bool(rd.get("heard", false)):
			rd["heard"] = true
			_say("%s starts cutting the heavy door of %s: %d ÷ %d a second = %d s, and they can hear it." % [m["name"], _where(int(m["ship"]), into, into),
				int(HEAVY_DOOR), int(rate), int(HEAVY_DOOR / rate)])
			_alarm(int(m["ship"]), into)
		if float(rd["heavy"]) <= 0.0:
			_say("The heavy door of %s is cut open." % _where(int(m["ship"]), into, into))
		return true
	return false

## the same question without touching anything
func gate_shut(m: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var side := int(m["ship"])
	var L: Dictionary = lay[side]
	var into := String(L["walk"].get(b, ""))
	var inside := into != String(L["walk"].get(a, ""))
	var rd: Dictionary = sides[side]["rooms"].get(into, {})
	var dk := ShipLayout.dkey(a, b)
	if inside and float(rd.get("seal", 0.0)) > 0.0 or L.get("crawl", {}).has(dk) and String(m.get("crawl_done", "")) != dk:
		return true
	if int(m["team"]) == side:
		return false                                    # our own ship's locks and bulkheads know us
	var lk: Dictionary = L.get("locks", {}).get(dk, {})
	if not lk.is_empty() and into == String(lk["room"]) and not bool(sides[side]["locks"][dk]["open"]):
		return true
	var hk := int(L.get("hatch_of", {}).get(dk, -1))
	return hk >= 0 and float(sides[side]["hatch"][hk]) > 0.0 or inside and float(rd.get("heavy", 0.0)) > 0.0

func _walk(m: Dictionary, delta: float) -> void:
	m["cutting"] = false
	if float(m.get("cut", 0.0)) > 0.0:                # still cutting in through the hull: nobody leaves yet
		m["cut"] = maxf(0.0, float(m["cut"]) - delta)
		Locomotion.stop(m)
		return
	if float(m.get("crawl", 0.0)) > 0.0:              # in a maintenance crawlway: slow going
		m["crawl"] = maxf(0.0, float(m["crawl"]) - delta)
		Locomotion.stop(m)
		return
	# walk 1.4 m/s or run 3.5 m/s (ordered, or under fire), ramped up and down, turning before going (Locomotion)
	var top := Locomotion.top_ms(m) * _pace_k(m)
	var path: Array = m["path"]
	while not path.is_empty() and Vector2(path[0]).distance_to(Vector2(m["pos"])) < 0.001:
		m["tile"] = path[0]                         # already standing on the next waypoint
		path.pop_front()
	var step := 0.0
	if Locomotion.wait_at_door(lay[m["ship"]], m, m, door_busy.get(int(m["ship"]), {}), delta):
		Locomotion.stop(m)                          # someone else is in the doorway: wait a moment
		return
	if not path.is_empty():
		step = Locomotion.advance(m, delta, top, Vector2(path[0]) - Vector2(m["pos"]), Locomotion.path_left_m(m["pos"], path)) / Locomotion.TILE_M
	while step > 0.0 and not path.is_empty():
		if _gate(m, Vector2i(m["tile"]), Vector2i(path[0]), delta):
			break
		var nx := Vector2(path[0])
		var d: Vector2 = nx - m["pos"]
		var L := d.length()
		if L <= step:
			m["pos"] = nx
			m["tile"] = path[0]
			path.pop_front()
			step -= L
		else:
			m["pos"] = m["pos"] + d / L * step
			step = 0.0
	if path.is_empty():
		Locomotion.stop(m)
	if path.is_empty() and bool(m.get("xfer", false)):
		_start_cross(crew.find(m))
		return
	if path.is_empty():
		m["run"] = false
		if not (m.get("queue", []) as Array).is_empty():
			m["room"] = m["to_room"]
			m["move"] = 0.0
			_next_waypoint(m)
			return
		if String(m["room"]) != String(m["to_room"]) or float(m["move"]) > 0.0:
			m["entered_t"] = t                     # just came through the door (see _fight: holding a door)
		m["room"] = m["to_room"]
		m["move"] = 0.0

func _crew_step(delta: float) -> void:
	if drive:
		drive.step(delta)
		drive.follow(delta, drive.threat())
		drive.find_way(delta)
	for sd in sides:
		for rn in sd["rooms"]:
			var rr: Dictionary = sd["rooms"][rn]
			if float(rr.get("seal", 0.0)) > 0.0:
				rr["seal"] = maxf(0.0, float(rr["seal"]) - delta)
	for side in 2:                                  # who is in a doorway right now (one at a time)
		var on: Array = []
		for m0 in crew:
			if int(m0["ship"]) == side and float(m0["fly"]) <= 0.0 and float(m0["hp"]) > 0.0:
				on.append(m0)
		door_busy[side] = Locomotion.doors_busy(lay[side], on)
	for i in crew.size():
		var m: Dictionary = crew[i]
		if float(m["hp"]) < float(m.get("hp_seen", m["hp"])) - 0.5:
			m["under_fire"] = 3.0                    # hit: they run for the next 3 s
		m["hp_seen"] = float(m["hp"])
		m["under_fire"] = maxf(0.0, float(m.get("under_fire", 0.0)) - delta)
		Strikes.tick_timers(m, delta)
		if m["hp"] <= 0.0:
			continue
		m["act"] = ""
		m["in_cover"] = false
		m["flank"] = false
		if drive and i == sel and drive.arms.busy():
			drive.arms.pose(m)                           # (aiming and shooting by hand: TwinStick)
		if drive and (drive.pushing or drive.arms.busy()) and i == sel:         # walked by hand this frame (BoardDrive moved them)
			Gear.tick(m, delta)
			m["hit_t"] = maxf(0.0, float(m["hit_t"]) - delta)
			if _zone(m) != "HALL":
				_hazards(m, sides[m["ship"]]["rooms"][m["room"]], delta)
			continue
		if float(m["move"]) > 0.0:
			if float(m["fly"]) > 0.0:
				m["fly"] = float(m["fly"]) - delta
				if float(m["fly"]) <= 0.0:
					m["fly"] = 0.0
					m["ship"] = m["to_ship"]
					m["room"] = m["to_room"]
					m["tile"] = m["dest"]
					m["pos"] = Vector2(m["dest"])
					m["path"] = []
					m["move"] = 0.0
					if tube_walk:
						# out of the tube at their airlock, then on foot to the room
						var al := _airlock(int(m["ship"]))
						m["tile"] = al
						m["pos"] = Vector2(al)
						m["path"] = _path(int(m["ship"]), al, m["dest"])
						m["run"] = true
						if not (m["path"] as Array).is_empty():
							m["move"] = 1.0
							m["room"] = lay[int(m["ship"])]["walk"].get(al, m["to_room"])
					booms.append({"p": _crew_pos(i), "life": 0.3})
					# a breach charge goes off at the room they were sent to (not the airlock they come in by)
					if m["team"] == 0 and int(m["ship"]) == 1 and charge_room == m["to_room"]:
						charge_room = ""
						_blow(1, m["to_room"], "Breach charge!")
					elif m["team"] == 1 and int(m["ship"]) == 0 and foe_charges > 0:
						foe_charges -= 1
						_blow(0, m["to_room"], "They blew a breach charge!")
			elif not _met(i, m, delta):
				_walk(m, delta)
			continue
		var r: Dictionary = sides[m["ship"]]["rooms"][m["room"]]
		# stunned, glued, knocked down or pinned: no fighting, no work
		var held := 0.0
		Gear.tick(m, delta)
		for k in ["stun", "glue", "down", "pin", "cut"]:
			m[k] = maxf(0.0, float(m.get(k, 0.0)) - delta)
			held = maxf(held, float(m[k]))
		m["hit_t"] = maxf(0.0, float(m["hit_t"]) - delta)
		# medkits: used by themselves when one of ours is badly hurt
		if m["team"] == 0 and float(m["hp"]) < 35.0 and GameState.ship.use_kit("medkit"):
			m["hp"] = float(m["hp"]) + 40.0
			_say("%s uses a medkit (+40)." % m["name"])
		# badly hurt with no medkit left: fall back to the medbay by themselves (not when told to guard)
		if m["team"] == 0 and float(m["hp"]) < 20.0 and m["stance"] != "guard" and int(m["ship"]) == 0 and m["room"] != "MEDBAY" \
				and not bool(m.get("fell_back", false)) and not (drive and drive.led(i)) and int(sides[0]["rooms"]["MEDBAY"]["hp"]) > 0:
			m["fell_back"] = true
			_move(i, 0, "MEDBAY")
			_say("%s is badly hurt and falls back to the medbay." % m["name"])
			continue
		if float(m["hp"]) >= 90.0:
			m["fell_back"] = false
		# enemies in the same room fight
		var foes := []
		if minds:
			foes = _foes_of(m)
		else:
			for o in crew:
				if o["team"] != m["team"] and o["hp"] > 0.0 and o["ship"] == m["ship"] and o["room"] == m["room"] and float(o["move"]) <= 0.0:
					foes.append(o)
		if held > 0.0:
			m["act"] = "held"
		elif minds and int(m["team"]) == 1 and _run_away(i, m):
			pass
		elif not foes.is_empty():
			var f: Dictionary = _pick_foe(i, foes)
			var fc: int = int(m.get("focus", -1))      # the player's target order wins over the nearest foe
			if fc >= 0 and fc < crew.size() and foes.has(crew[fc]):
				f = crew[fc]
			if not minds or not _tactics(i, m, f, foes, delta):
				_fight(m, f, foes, r, delta)
		elif m["ship"] == m["team"]:
			# on your own ship: put out fires, then mend the room, else work the console
			var cd: Vector2i = lay[m["ship"]]["cdir"][m["room"]]
			if float(r["fire"]) > 0.4 and m["team"] == 0 and GameState.ship.use_kit("foam_grenade"):
				r["fire"] = 0.0
				_say("%s throws a foam grenade: the fire in %s is out." % [m["name"], m["room"]])
			if float(r["fire"]) > 0.0:
				m["act"] = "fire"
				r["fire"] = maxf(0.0, float(r["fire"]) - 0.22 * delta)
			elif r["breach"] or int(r["hp"]) < ROOM_HP:
				m["act"] = "fix"
				m["face"] = Vector2(cd)
				var patch := 1.5 if r["breach"] and m["team"] == 0 and int(GameState.ship.kit.get("patch_kit", 0)) > 0 else 1.0
				r["fix"] = float(r["fix"]) + delta / 4.0 * patch
				if float(r["fix"]) >= 1.0:
					r["fix"] = 0.0
					if r["breach"]:
						r["breach"] = false
						if patch > 1.0:
							GameState.ship.use_kit("patch_kit")
					else:
						r["hp"] = int(r["hp"]) + 1
			elif m["room"] == "MEDBAY" and int(r["hp"]) > 0 and float(m["hp"]) < 100.0:
				m["act"] = "heal"
				m["hp"] = minf(float(m.get("hp_max", 100.0)), float(m["hp"]) + 6.0 * delta)
			elif m["tile"] == lay[m["ship"]]["console"][m["room"]]:
				m["act"] = "station"
				m["face"] = Vector2(cd)
		else:
			m["act"] = "sabotage"                   # boarders smash what they can reach
		if minds and foes.is_empty() and held <= 0.0:
			_off_duty(i, m, delta)
		_hazards(m, r, delta)

## fire burns, and bad air chokes whoever has no suit air left
func _hazards(m: Dictionary, r: Dictionary, delta: float) -> void:
	if float(r["fire"]) > 0.0:
		m["hp"] = float(m["hp"]) - 4.0 * float(r["fire"]) * delta
	if float(r["o2"]) < 15.0 and float(m["air"]) > 0.0:
		m["air"] = float(m["air"]) - delta              # the suit's own air
		_hint("suit", "%s's suit is feeding them air (%d s left)." % [m["name"], int(m["air"])])
	elif float(r["o2"]) < 15.0 and not m["race"] in ["aethel", "oort"]:      # Oort live in their suits
		m["hp"] = float(m["hp"]) - 7.0 * delta
		if m["hp"] <= 0.0:
			_say("%s ran out of air%s." % [m["name"], " (rescued later)" if m["team"] == 0 else ""])

## one second of close fighting between m and the foe f (scaled by delta)
func _fight(m: Dictionary, f: Dictionary, foes: Array, r: Dictionary, delta: float) -> void:
	var st: Dictionary = m["st"]
	var fst: Dictionary = f["st"]
	m["act"] = "fight"
	var d := Vector2(f["pos"]) - Vector2(m["pos"])
	if d.length() > 0.01:
		if minds:
			Locomotion.turn_to(m, d, delta)                 # round in a third of a second, never a snap
		else:
			m["face"] = d.normalized()
	var dist := d.length()
	var vacuum := float(r["o2"]) < 15.0
	var use_gun: bool = st["gun"] != "" and dist <= float(st["range"]) and (dist > 1.2 or float(st["gun_dmg"]) > float(st["melee"]) * float(st["strength"]))
	m["gun_on"] = use_gun                 # the view shows a gun or a blow to match, and a bolt to the foe
	m["foe_at"] = f["pos"]
	m["foe_i"] = crew.find(f)
	# hand-to-hand needs reach: close in first (the fighter steps towards the foe in the room)
	if not use_gun and dist > 1.15 + float(st.get("reach", 0.0)) and (bool(m.get("hold", false)) or drive and drive.hands_t < 1.5 and is_same(m, drive.me())):
		m["act"] = "held_ground"                   # HOLD: wait for them to come into reach
		return
	if not use_gun and dist > 1.15 + float(st.get("reach", 0.0)):
		var reach := 1.15 + float(st.get("reach", 0.0))
		var stepv: Vector2 = d.normalized() * Locomotion.advance(m, delta, Locomotion.WALK_MS, d, (dist - reach) * Locomotion.TILE_M) / Locomotion.TILE_M
		m["pos"] = _clamp_room(int(m["ship"]), _zone(m), Vector2(m["pos"]) + stepv)
		m["act"] = "close_in"
		return
	if m["stance"] == "grapple":
		m["act"] = "grapple"
		m["gun_t"] = float(m.get("gun_t", 0.0)) - delta
		if float(m["gun_t"]) <= 0.0:                 # both roll; the winner of the hold pins them until the next try
			m["gun_t"] = D20.HOLD_TRY_S
			var g := D20.grapple(m, f, rng)
			if bool(g["ok"]):
				f["pin"] = maxf(float(f["pin"]), D20.HOLD_TRY_S + 0.2)        # pinned: cannot reach a console or hit back hard
			D20.note_line("%s grapples %s: both roll and add training and strength. %d against %d: %s." % [m["name"], f["name"], g["a"], g["b"], "held" if g["ok"] else "they slip free"])
		return
	# holding a door (FTL chokepoints): stepping into a room held by a defender on guard, you need
	# a moment to find your feet; you can be hit but you cannot hit back yet
	if not use_gun and t - float(m.get("entered_t", -99.0)) < 1.2 and String(f["stance"]) == "guard" and int(f["ship"]) == int(f["team"]):
		m["act"] = "fight"
		if t - float(m.get("door_hint_t", -99.0)) > 20.0 and int(f["team"]) == 0:
			m["door_hint_t"] = t
			_hint("door", "%s holds the door: boarders coming through get no blow in for a moment. Guard stance (G) on a doorway is strong." % f["name"])
		return
	var hm := hit_mods(m, f, use_gun)
	if float(hm["mult"]) <= 0.0:
		m["act"] = "close_in" if not use_gun else "fight"     # waiting at the doorway behind a comrade
		return
	m["flank"] = bool(hm["flank"])
	f["in_cover"] = bool(hm["cover"])
	_race_trait(m, f, use_gun, delta)
	var aim := Mind.aim(m, delta) if minds and use_gun else 1.0
	var dmg := 0.0                                         # what lands on this frame
	if use_gun and bool(st["arc"]) and vacuum:
		_hint("arc", "%s's arc pistol fizzles: with no air there is nothing to carry the spark." % m["name"])
	elif use_gun:
		var by_eye: bool = drive != null and int(m["team"]) == 1 and drive.leading and is_same(f, drive.me())
		if by_eye and v3 and v3.crew_spr.has(crew.find(m)) and "gun_t" in v3.crew_spr[crew.find(m)]:
			v3.crew_spr[crew.find(m)].gun_t = 9.0      # their shots at you are real ones (TwinStick), not tracers
		if D20.gun_step(m, delta, int(m["foe_i"])) and not (by_eye and drive.arms.foe_shot(m, f)):
			dmg = _shot(m, f, foes, r, D20.situation(m, f, true, hm, aim, Downed.tier()))
		Tactics.melee_reset(m)
		m["strike"] = null
	else:
		dmg = _swing(m, f, hm, delta)
	# zero g: every blow pushes both apart, equal and opposite momentum
	if rng.randf() < 1.2 * delta and dmg > 0.0:
		if not (use_gun and v3 != null):   # the pixel fighters play their own gun sounds
			Sound.play("gun" if use_gun else "punch", -8.0)
	if _zero_g(int(m["ship"])) and float(m["hit_t"]) <= 0.0 and dmg > 0.0:
		m["hit_t"] = 1.0
		var p: float = (30.0 + 40.0 * float(st["recoil"])) if use_gun else 30.0     # kg·m/s in one blow
		var v: Array = Gear.push(p, float(st["mass"]), float(fst["mass"]))
		var dir := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
		f["pos"] = _clamp_room(int(f["ship"]), _zone(f), Vector2(f["pos"]) + dir * float(v[1]) * 0.6)
		m["pos"] = _clamp_room(int(m["ship"]), _zone(m), Vector2(m["pos"]) - dir * float(v[0]) * 0.6)
		_hint("zerog", "Zero g (their engines are out): each blow pushes both apart. p = 30 kg·m/s → %s %.2f m/s, %s %.2f m/s. Heavier moves less." % [m["name"], v[0], f["name"], v[1]])
	if f["hp"] <= 0.0:
		if int(f["team"]) == 1:
			_say("%s is down." % f["name"])          # ours: the casualty line comes from _casualties
		booms.append({"p": _px(f["ship"], f["pos"]), "life": 0.4})

## who to fight: one on one where possible (a foe nobody else of ours is fighting), the nearest of those;
## keep the current foe unless they are being ganged up on and someone is left free
func _pick_foe(i: int, foes: Array) -> Dictionary:
	var m: Dictionary = crew[i]
	var taken := {}
	for j in crew.size():
		var o: Dictionary = crew[j]
		if j != i and int(o["team"]) == int(m["team"]) and float(o["hp"]) > 0.0 and String(o.get("act", "")) in ["fight", "close_in"]:
			var fj := int(o.get("foe_i", -1))
			taken[fj] = int(taken.get(fj, 0)) + 1
	var cur := int(m.get("foe_i", -1))
	var best: Dictionary = {}
	if minds:
		var bs := -1.0
		for o in foes:
			var oi := crew.find(o)
			var sc := Mind.foe_score(m, o, int(taken.get(oi, 0)), oi == cur)
			if sc > bs:
				bs = sc
				best = o
		return best
	var bk := 1 << 30
	var bd := INF
	for o in foes:
		var oi := crew.find(o)
		var k := int(taken.get(oi, 0))
		var d := Vector2(o["pos"]).distance_to(Vector2(m["pos"])) - (0.6 if oi == cur else 0.0)
		if k < bk or (k == bk and d < bd):
			bk = k
			bd = d
			best = o
	return best

## hand to hand through StrikeClock (Strikes.gd): a readable wind-up with a glint at 60 %, the aim locks,
## one strike resolves exactly once (hit, block, dodge, miss or cover), then a recovery: the punish window.
## Hits from behind do ×2 and on a staggered foe ×1.6; poise breaks into a stagger; a block costs stamina.
## Every blow that reaches them is one roll of the d20 (src/sim/D20.gd). Returns the damage that landed.
func _swing(m: Dictionary, f: Dictionary, hm: Dictionary, delta: float) -> float:
	var mi := crew.find(m)
	var fi := crew.find(f)
	var landed := 0.0
	for ev in Strikes.engage(m, f, 1.0, delta, Downed.tier(), crew, rng.randf()):
		match String(ev["ev"]):
			"windup":
				Tactics.push_ev(m, {"ev": "windup", "foe": fi, "impact_s": ev["impact_s"], "glint_s": ev["glint_s"], "move": ev["move"]})
			"lock":
				Tactics.push_ev(m, {"ev": "lock", "foe": fi})
			"hit":
				var a := D20.attack(m, f, false, D20.blow_s(m, Downed.tier()), _dmg_k(m, false), D20.situation(m, f, false, hm, 1.0, Downed.tier()), rng)
				_rolled(m, f, a)
				if not bool(a["hit"]):
					Tactics.push_ev(f, {"ev": "block", "from": mi})          # turned aside by armour, shield or footwork
					continue
				var dmg := float(a["dmg"]) * float(ev["mult"]) * (1.0 + Gear.ab(m["st"], false, "finish") if float(f["hp"]) < 30.0 else 1.0)
				dmg *= drive.arms.soft(f) if drive else 1.0
				landed += dmg
				f["hp"] = float(f["hp"]) - dmg
				Gear.on_hit(m, f, dmg, false)
				if float(m["st"]["stun"]) > 0.0:
					var sv := D20.save(f, "fort", D20.SAVE_STUN, rng)
					if not bool(sv["ok"]):
						f["stun"] = float(m["st"]["stun"]) * (0.75 if f["st"]["helmet"] else 1.0) * float(f["st"].get("stun_k", 1.0))
				Tactics.push_ev(f, {"ev": "hurt", "dmg": dmg, "from": mi, "mult": ev["mult"], "stagger": ev["stagger"]})
				var note := "" if float(ev["mult"]) <= 1.0 else (" ×2 from behind" if bool(ev["behind"]) else " ×1.6 staggered")
				if bool(a["crit"]) or note != "" or bool(ev["stagger"]):
					_say("%s %s %s (−%d%s)%s" % [m["name"], "lands a critical on" if bool(a["crit"]) else "hits", f["name"], roundi(dmg), note, " — staggered!" if bool(ev["stagger"]) else ""])
				if v3:
					v3.shake = maxf(v3.shake, 0.12 if float(ev["mult"]) <= 1.0 and not bool(a["crit"]) else 0.22)
			"block":
				Tactics.push_ev(f, {"ev": "block", "from": mi})
			"dodge":
				Tactics.push_ev(f, {"ev": "dodge", "from": mi})
				_say("%s dodges %s's blow." % [f["name"], m["name"]])
			"miss", "cover":
				Tactics.push_ev(m, {"ev": "miss"})
			"recover":
				Tactics.push_ev(m, {"ev": "open"})
	return landed

# --- the dice (src/sim/D20.gd, docs/d20-fights.md) --------------------------------------------------------
const D20 = preload("res://src/sim/D20.gd")
var dice_line := {}              # {text, life}: why the fight paused itself

## what scales a blow besides the roll: the pace of close fighting, the tier, and Krellid claws
func _dmg_k(m: Dictionary, gun: bool) -> float:
	var k := CLASH
	if String(m["race"]) == "krellid" and not gun:
		k *= 1.15
	if int(m["team"]) == 1:
		k *= float(GameState.story.d("boarder"))
		if not gun:
			k *= maxf(1.0, Gear.foe_extra(String(c["race"]), "claws"))
	return k

## one shot: a roll, then whatever the gun does. Returns the damage that landed on f.
func _shot(m: Dictionary, f: Dictionary, foes: Array, r: Dictionary, sit: Dictionary) -> float:
	var st: Dictionary = m["st"]
	var a := D20.attack(m, f, true, D20.gun_s(m), _dmg_k(m, true), sit, rng)
	_rolled(m, f, a)
	if not bool(a["hit"]):
		# a miss can hole the hull: the gun's risk a second, shared over the shots that miss
		if float(st["hull"]) > 0.0 and _zone(m) == String(m["room"]) and _outer(int(m["ship"]), m["room"]) and not r["breach"] \
				and rng.randf() < float(st["hull"]) * D20.gun_s(m) / maxf(0.05, 1.0 - D20.chance(a["bonus"], a["def"])):
			_blow(int(m["ship"]), m["room"], "A stray %s round holed the hull!" % Gear.item(st["gun"]).get("name", "gun"))
		return 0.0
	var dmg: float = float(a["dmg"]) * (1.0 + Gear.ab(st, true, "finish") if float(f["hp"]) < 30.0 else 1.0) * (drive.arms.soft(f) if drive else 1.0)
	f["hp"] = float(f["hp"]) - dmg
	Gear.on_hit(m, f, dmg, true)
	for sp in Gear.splash(m, f, foes):                     # a burst, or a chain to a second foe
		(sp[0] as Dictionary)["hp"] = float((sp[0] as Dictionary)["hp"]) - dmg * float(sp[1])
	if bool(st["arc"]) and foes.size() > 1:
		var g2: Dictionary = foes[1] if foes[0] == f else foes[0]
		g2["hp"] = float(g2["hp"]) - dmg * 0.5               # the arc jumps to a second foe
	if float(st["glue"]) > 0.0 and not bool(D20.save(f, "ref", D20.SAVE_GLUE, rng)["ok"]):
		f["glue"] = float(st["glue"])
		r["fire"] = 0.0
		_hint("foam", "Foam! %s is glued to the floor for %d s (and the foam smothers fire)." % [f["name"], int(st["glue"])])
	if bool(a["crit"]):
		_say("%s lands a critical on %s (−%d)." % [m["name"], f["name"], roundi(dmg)])
	return dmg

## TwinStick: what else a hit by hand does (foam, stun batons, the arc's jump)
func after_hit(m: Dictionary, f: Dictionary, dmg: float, gun: bool) -> void:
	var st: Dictionary = m["st"]
	if gun and float(st["glue"]) > 0.0 and not bool(D20.save(f, "ref", D20.SAVE_GLUE, rng)["ok"]):
		f["glue"] = float(st["glue"])
	if not gun and float(st["stun"]) > 0.0 and not bool(D20.save(f, "fort", D20.SAVE_STUN, rng)["ok"]):
		f["stun"] = float(st["stun"]) * (0.75 if f["st"]["helmet"] else 1.0) * float(f["st"].get("stun_k", 1.0))
	if gun and bool(st["arc"]):
		for o in crew:
			if not is_same(o, f) and int(o["team"]) == int(f["team"]) and float(o["hp"]) > 0.0 and int(o["ship"]) == int(f["ship"]) and Vector2(o["pos"]).distance_to(f["pos"]) < 2.0:
				o["hp"] = float(o["hp"]) - dmg * 0.5
				break

## ... and what a round does that reaches the wall
func stray(m: Dictionary, every: float) -> void:
	var r: Dictionary = sides[int(m["ship"])]["rooms"].get(String(m["room"]), {})
	if not r.is_empty() and float(m["st"]["hull"]) > 0.0 and _zone(m) == String(m["room"]) and _outer(int(m["ship"]), m["room"]) and not r["breach"] \
			and rng.randf() < float(m["st"]["hull"]) * every:
		_blow(int(m["ship"]), m["room"], "A stray %s round holed the hull!" % Gear.item(m["st"]["gun"]).get("name", "gun"))

func felled(f: Dictionary) -> void:
	booms.append({"p": _px(f["ship"], f["pos"]), "life": 0.4})
	if int(f["team"]) != 1:
		return
	_say("%s is down." % f["name"])
	if one_ship >= 0 and rng.randf() < 0.3:
		GameState.ship.kit["medkit"] = int(GameState.ship.kit.get("medkit", 0)) + 1
		_say("%s carried a medkit: %d now." % [f["name"], int(GameState.ship.kit["medkit"])])

## remember the roll for the DICE button at the end of the fight (Encounter)
func _rolled(m: Dictionary, f: Dictionary, a: Dictionary) -> void:
	if "--dicelog" in OS.get_cmdline_user_args():
		print("DICE ", JSON.stringify({"team": m["team"], "gun": a["gun"], "roll": a["roll"], "bonus": a["bonus"], "def": a["def"], "hit": a["hit"], "crit": a["crit"], "dmg": a["dmg"]}))
	if not bool(a["hit"]):
		pops.append({"i": crew.find(f), "n": 0, "life": 0.8})
	D20.note_attack(m, f, a)

## Real time with a pause: the fight can stop by itself when it matters (U turns this off and on)
func _auto_pause(why: String) -> void:
	if not GameState.auto_pause or paused or done != "" or offer or briefing or one_ship < 0 or not _puzzles_on():
		return
	if "--fightdemo" in OS.get_cmdline_user_args():
		return
	paused = true
	dice_line = {"text": "PAUSED: %s. Give your orders, then PAUSE to go on." % why, "life": 6.0}
	_build_keys()

func _auto_pause_step() -> void:
	if get_meta("seen_foe", false):
		return
	for i in crew.size():
		if int(crew[i]["team"]) == 1 and float(crew[i]["hp"]) > 0.0 and int(crew[i]["ship"]) == one_ship and float(crew[i]["fly"]) <= 0.0 and shown(i) and t > 0.5:
			set_meta("seen_foe", true)
			_auto_pause("enemy in sight")
			return

## autopilot and demos on our own ship: every couple of seconds each idle defender goes for the nearest
## boarder that has fewer than three of ours on it already (StrikeClock.MAX_ATTACKERS)
func _auto_repel() -> void:
	if t - float(get_meta("repel_t", -9.0)) < 1.5:
		return
	set_meta("repel_t", t)
	var on := {}
	for j in _my_crew():
		var oj: Dictionary = crew[j]
		if int(oj["ship"]) == 0 and float(oj["hp"]) > 0.0 and String(oj.get("act", "")) in ["fight", "close_in"]:
			on[int(oj.get("foe_i", -1))] = int(on.get(int(oj.get("foe_i", -1)), 0)) + 1
	for j in _my_crew():
		var d: Dictionary = crew[j]
		if int(d["ship"]) != 0 or float(d["hp"]) <= 0.0 or bool(d.get("downed", false)) or float(d["move"]) > 0.0 \
				or String(d.get("act", "")) in ["fight", "close_in", "grapple"] or bool(d.get("hold", false)):
			continue
		var best := -1
		var bd := INF
		for i in crew.size():
			var b: Dictionary = crew[i]
			if int(b["team"]) != 1 or float(b["hp"]) <= 0.0 or int(b["ship"]) != 0 or float(b["fly"]) > 0.0 or bool(b.get("yield", false)):
				continue
			if int(on.get(i, 0)) >= StrikeClock.MAX_ATTACKERS:
				continue
			var dd := Vector2(b["pos"]).distance_to(Vector2(d["pos"]))
			if dd < bd:
				bd = dd
				best = i
		if best >= 0:
			on[best] = int(on.get(best, 0)) + 1
			d["focus"] = best
			_move(j, 0, String(crew[best]["room"]))

## the selected crew member rolls out of the line of whoever is winding up on them (V): i-frames mid-roll
func dodge(i: int) -> void:
	var m: Dictionary = crew[i]
	if float(m["hp"]) <= 0.0 or float(m.get("dodge_t", 0.0)) > 0.0 or bool(m.get("downed", false)):
		return
	var away := Vector2(0, 1)
	for o in crew:
		if is_same(o.get("strike_on", null), m) and o.get("strike") != null and String(o["strike"]["state"]) in ["windup", "swing"]:
			var d: Vector2 = Vector2(m["pos"]) - Vector2(o["pos"])
			away = Vector2(-d.y, d.x).normalized() if d.length() > 0.01 else away
			break
	if drive and drive.led(i) and drive.want() != Vector2.ZERO:
		away = drive.want().normalized()                # the way you push
	m["dodge_t"] = Strikes.DODGE_S
	m["pos"] = _clamp_room(int(m["ship"]), _zone(m), Vector2(m["pos"]) + away * Strikes.DODGE_M / Locomotion.TILE_M)
	Tactics.push_ev(m, {"ev": "roll"})

func _clamp_room(side: int, rn: String, p: Vector2) -> Vector2:
	if rn == "HALL":                                    # a corridor: stay on its floor
		if String(lay[side]["walk"].get(Vector2i(p.round()), "")) == "HALL":
			return p
		var near := p
		var nd := INF
		for tl in lay[side]["walk"]:
			if String(lay[side]["walk"][tl]) == "HALL" and Vector2(tl).distance_to(p) < nd:
				nd = Vector2(tl).distance_to(p)
				near = Vector2(tl)
		return p.clamp(near - Vector2(0.45, 0.45), near + Vector2(0.45, 0.45))
	var tl: Array = lay[side]["tiles"][rn]
	var lo := Vector2(tl[0])
	var hi := Vector2(tl[0])
	for t2 in tl:
		lo = Vector2(minf(lo.x, t2.x), minf(lo.y, t2.y))
		hi = Vector2(maxf(hi.x, t2.x), maxf(hi.y, t2.y))
	return p.clamp(lo, hi)

func _shoot(side: int, rn: String, mj: float, missile: bool) -> void:
	var o := 1 - side
	var od: Dictionary = sides[o]
	var r: Dictionary = od["rooms"][rn]
	var rr: Rect2 = r["rect"]
	var from_r: Rect2 = sides[side]["rooms"]["WEAPONS"]["rect"]
	var hit := rr.get_center() + Vector2(rng.randf_range(-0.3, 0.3) * rr.size.x, rng.randf_range(-0.3, 0.3) * rr.size.y)
	var who := "Your" if side == 0 else "Their"
	Sound.play("missile" if missile else "laser", -3.0)
	if rng.randf() < _dodge(o):
		shots.append({"a": from_r.get_center(), "b": hit + Vector2(0, -40 if hit.y > 128 else 40), "hit": hit, "life": 0.5, "mine": side == 0, "missile": missile})
		if v3:
			return                          # a miss shows as the shot flying over; the log stays for what changes
		_say("%s %s missed — %s." % [who, "missile" if missile else "shot", "they dodged" if side == 0 else "you dodged"])
		return
	shots.append({"a": from_r.get_center(), "b": hit, "life": 0.5, "mine": side == 0, "missile": missile})
	var soak := 0.0
	if not missile:                     # missiles are solid: energy shields cannot stop them
		soak = minf(float(od["shield"]), mj)
		od["shield"] = float(od["shield"]) - soak
	var rest := mj - soak
	if rest <= 0.0:
		Sound.play("shield", -4.0)
		if v3:
			v3.shield_flash(o, rn)          # the bubble flashes; nothing else changed, so no log line
			return
		_say("%s shot: shields soaked all %.1f MJ." % [who, mj])
		return
	booms.append({"p": hit, "life": 0.6})
	Sound.play("explosion" if missile else "hit")
	if v3:
		v3.room_hit(o, rn, true, missile)
	if o == 0:
		GameState.ship.damage_mj(rest)
	else:
		enc.them["hull"] = float(enc.them["hull"]) - rest
	# a shot knocks out one part of the room; a missile two
	var broke := mini(int(r["hp"]), 2 if missile else 1)
	r["hp"] = int(r["hp"]) - broke
	var extra := ""
	if rng.randf() < 0.3 and float(r["o2"]) > 20.0:
		r["fire"] = maxf(float(r["fire"]), 0.3)
		extra = ", FIRE"
	if (missile or String(c["weapon"].get("kind", "")) == "bolt" and side == 1) and rng.randf() < 0.25:
		r["breach"] = true
		var tl: Array = lay[o]["tiles"][rn]
		r["hole"] = tl[rng.randi() % tl.size()]
		extra += ", hull BREACH"
	for m in crew:
		if m["ship"] == o and m["room"] == rn and m["hp"] > 0.0 and float(m["move"]) <= 0.0:
			m["hp"] = float(m["hp"]) - 12.0
	if v3 and (missile or extra != "" or int(r["hp"]) <= 0):
		_event(o, rn, 2.4, o == 0 or missile)        # something changed there: a fire, a breach, a system out
	_say("%s %s hit %s %s: %.1f MJ%s%s." % [who, "missile" if missile else "shot", "their" if side == 0 else "your", rn, rest,
		(" (shields took %.1f)" % soak) if soak > 0.0 else "", extra])

func _check_end() -> void:
	if done != "":
		return
	if float(enc.them["hull"]) <= 0.0:
		if not enc.dead and not enc.died_once and float(enc.them["hull"]) > -0.25 * float(c["hull_mj"]) and _alive(1) > 0:
			# her hull gives out while we are locked together: dead in space, not blown up
			enc.dead = true
			enc.died_once = true
			enc.stun_t = enc.DEAD_S
			enc.them["hull"] = maxf(1.0, 0.01 * float(c["hull_mj"]))
			sides[1]["shield"] = 0.0
			for i in crew.size():
				if crew[i]["team"] == 1 and crew[i]["hp"] > 0.0:
					crew[i]["stun"] = maxf(float(crew[i]["stun"]), 6.0)
			_say("Her reactor scrams: she is DEAD IN SPACE. Board her and take the REACTOR (B sends a party).")
			_build_keys()
			return
		_finish("won")
	elif GameState.ship.hull <= 0.0 or _alive(0) == 0:
		_finish("lost")
	elif enc.last_stand and _boarders_left() > 0 and _defenders_home() == 0:
		taken_t += 1.0 / 60.0 if Engine.get_frames_per_second() <= 0 else get_process_delta_time()
		if taken_t > 10.0:
			_say("Nobody is left to hold our ship: they take the bridge.")
			_finish("lost")
	elif enc.last_stand and t > 20.0 and _boarders_left() == 0:
		_say("The last boarder is down: their ship cuts the grapple and pulls away.")
		_finish("broke")
	elif has_meta("retreating") and objective != "defend" and _aboard_them() == 0 and _crossing() == 0 and t > 5.0 and _boarders_left() == 0:
		outcome_note = "retreated"
		_say("Everyone is back aboard. We cut the grapple and break away.")
		_finish("broke")
	elif _alive(1) == 0:
		var aboard := false
		for i in _my_crew():
			if crew[i]["ship"] == 1:
				aboard = true
		if aboard:
			_finish("captured")
		else:
			_hint("empty", "Nobody is left aboard their ship: send someone across to take her.")
	elif not offered and int(c["crew"]) > 0:
		# morale (Black Flag idea): falls as their crew go down, as you hold their rooms and
		# as their ship breaks up; when it breaks they surrender
		var total := 0
		for m in crew:
			if m["team"] == 1:
				total += 1
		var held := {}
		for i in _my_crew():
			if crew[i]["ship"] == 1 and crew[i]["hp"] > 0.0 and float(crew[i]["move"]) <= 0.0:
				held[crew[i]["room"]] = true
		var hull_frac := clampf(float(enc.them["hull"]) / float(c["hull_mj"]), 0.0, 1.0)
		var toothless := int(sides[1]["rooms"]["WEAPONS"]["hp"]) == 0 and int(sides[1]["rooms"]["SHIELDS"]["hp"]) == 0
		morale = 100.0 * (0.6 * float(_alive(1)) / maxf(1.0, float(total)) + 0.25 * (1.0 - float(held.size()) / 6.0) + 0.15 * (0.0 if toothless else 1.0))
		morale *= 0.75 + 0.25 * hull_frac
		if morale < 35.0:
			offered = true
			offer = true
			_say("%s: \"Enough! We surrender. Take what you want.\"" % enc._lines()[0] if bool(c["talks"]) else "Their ship powers down its guns: surrender.")
			_build_keys()

var taken_t := 0.0               # last stand: how long our ship has had no defenders aboard
var pops: Array = []             # damage numbers rising over heads: {i, n, life}
var dmg_acc := {}                # crew index -> damage not yet shown
var dmg_last := {}               # crew index -> health last frame
var pop_t := 0.0

## gather damage over a short moment and pop it up as one number (readable auto-fights)
func _damage_pops(delta: float) -> void:
	for i in crew.size():
		var hp: float = crew[i]["hp"]
		var was: float = dmg_last.get(i, hp)
		if hp < was:
			dmg_acc[i] = float(dmg_acc.get(i, 0.0)) + (was - hp)
		dmg_last[i] = hp
	pop_t -= delta
	if pop_t <= 0.0:
		pop_t = 0.45
		for i in dmg_acc:
			if float(dmg_acc[i]) >= 1.0:
				pops.append({"i": i, "n": int(round(float(dmg_acc[i]))), "life": 1.0})
		dmg_acc.clear()
	for pp in pops:
		pp["life"] = float(pp["life"]) - delta
	pops = pops.filter(func(pp): return float(pp["life"]) > 0.0)

## our people still standing on our own ship
func _defenders_home() -> int:
	var n := 0
	for i in _my_crew():
		if crew[i]["hp"] > 0.0 and int(crew[i]["ship"]) == 0 and int(crew[i]["to_ship"]) == 0:
			n += 1
	return n

## enemies still on our ship, or on their way over
func _aboard_them() -> int:
	var n := 0
	for i in _my_crew():
		if float(crew[i]["hp"]) > 0.0 and int(crew[i]["ship"]) == 1 and float(crew[i]["fly"]) <= 0.0:
			n += 1
	return n

func _crossing() -> int:
	var n := 0
	for i in _my_crew():
		if float(crew[i]["fly"]) > 0.0 or bool(crew[i].get("xfer", false)):
			n += 1
	return n

func _boarders_left() -> int:
	var n := 0
	for m in crew:
		if m["team"] == 1 and m["hp"] > 0.0 and (int(m["ship"]) == 0 or int(m["to_ship"]) == 0):
			n += 1
	return n

func _finish(how: String) -> void:
	done = how
	if how == "won":
		for m in crew:
			if m["team"] == 0 and m["ship"] == 1 and m["hp"] > 0.0:
				m["hp"] = 1.0
				_say("%s jumped back across as their ship broke up!" % m["name"])
	_build_keys()
	var res := result_for(how)
	if String(res["outcome"]) in ["captured", "disabled", "repelled"]:
		res["promoted"] = _veterancy()
		res["loot"] = _loot()
	res["squad"] = squad_report()
	_show_report(res["squad"])
	if enc.has_method("boarding_done"):
		enc.boarding_done(res)              # the new hand-off (Boarding.finish), once Encounter has it
	else:
		enc.close_done(how)

## what the fight leaves behind: one find, and one more for every three foes down (four at most);
## catching their captain makes the first one rare or better
func _loot() -> Array:
	if GameState.ctx.get("practice", false):
		return []
	var down := 0
	for m in crew:
		if int(m["team"]) == 1 and float(m["hp"]) <= 0.0:
			down += 1
	var n := mini(4, 1 + down / 3 + (1 if captain_state == "caught" else 0))
	var lr := RandomNumberGenerator.new()
	lr.seed = hash("%s|%s|%d" % [String(c.get("id", "")), str(GameState.story.day), int(t * 10.0)])
	var out: Array = []
	for k in n:
		var id := Gear.roll(lr, GameState.ship.loot_level(Gear.era_tiers(String(c.get("id", "")))), 0.25, 2 if k == 0 and captain_state == "caught" else 0)
		GameState.ship.add_loot(id)
		out.append(id)
	if not GameState.test_mode("--boardtest"):
		LootCard.show_on(enc if enc is CanvasItem else self, out)
	return out

## the squad report panel: it stays over the encounter after the boarding scene closes (CONTINUE shuts it)
func _show_report(rows: Array) -> void:
	var hurt := false
	for r in rows:
		if String(r["result"]) != "ok":
			hurt = true
	if not hurt or enc == null or GameState.test_mode("--boardtest"):
		return
	var v := VBoxContainer.new()
	v.add_child(UI.label("SQUAD REPORT", UI.GOLD, 11))
	for r in rows:
		var res := String(r["result"])
		var txt := "%s — %s" % [r["name"], {"ok": "fit", "wounded": "wounded", "killed": "killed in action"}.get(res, res)]
		if res == "wounded" and float(r["days"]) > 0.0:
			txt += " (medbay %.0f days)" % float(r["days"])
		v.add_child(UI.label(txt, UI.DANGER if res == "killed" else (UI.GOLD if res == "wounded" else UI.CREAM), 9))
	var pc := PanelContainer.new()
	v.add_child(UI.button("CONTINUE", pc.queue_free, 100))
	pc.add_child(v)
	pc.position = Vector2(200, 80)
	pc.add_to_group("pad_menu")
	enc.add_child(pc)
	if "--fightdemo" in OS.get_cmdline_user_args() or "--boardone" in OS.get_cmdline_user_args():
		get_tree().create_timer(5.0).timeout.connect(pc.queue_free)

## veterancy (as in the ruins): ranks carry from fight to fight on the crew's own record
func _rank(f: Dictionary, src: Dictionary) -> void:
	f["src"] = src
	var rb: Dictionary = Tactics.rank_bonus(int(src.get("missions", 0)))
	f["rank_dmg"] = float(rb["dmg"])
	f["hp"] = float(f["hp"]) + float(rb["hp"]) + float((f.get("st", {}) as Dictionary).get("hp", 0.0))
	f["hp_max"] = float(f["hp"])

## everyone of ours still standing after a fight we won gains a mission; returns who went up a rank
func _veterancy() -> Array:
	var up: Array = []
	for m in crew:
		if int(m["team"]) != 0 or float(m["hp"]) <= 0.0 or not m.has("src"):
			continue
		var src: Dictionary = m["src"]
		var before := int(src.get("missions", 0))
		src["missions"] = before + 1
		if Tactics.rank_of(before + 1) > Tactics.rank_of(before):
			up.append(String(m["name"]))
			_say("%s is now %s." % [m["name"], Tactics.rank_name(before + 1)])
	return up

## what the boarding came to, for the space fight and the story (docs/boarding-ruins-plan.md §4)
func result_for(how: String) -> Dictionary:
	var outcome: String = {"captured": "captured", "surrendered": "captured", "won": "disabled", "broke": "repelled", "lost": "lost"}.get(how, how)
	if outcome_note != "":
		outcome = outcome_note
	elif how == "broke" and bonus_done:
		outcome = "disabled"
	var hurt := 0
	for m in crew:
		if int(m["team"]) == 0 and float(m["hp"]) < 50.0:
			hurt += 1
	# their captain: caught = a ransom or intel (more), got away in the pod = less
	var reward_k := 1.0
	if captain_state == "caught":
		reward_k = 1.3
	elif captain_state == "fled":
		reward_k = 0.6
	return {"outcome": outcome, "how": how, "prize": outcome == "captured", "crew_hurt": hurt, "salvage_t": float(get_meta("salvage_t", 0.0)), "time_s": t,
		"captain": captain_state, "reward_k": reward_k}

# --- their captain (owner: no bosses, just the captain, who can choose to flee) ------------------------
var captain_i := -1
var captain_state := ""          # "", "fleeing", "caught", "fled"
var pod_tile := Vector2i(-1, -1)

## the one on their bridge is the captain: tougher, steadier, better armed, with a signature move
## (a chain hook: long, narrow, with a clear tell, so it can be sidestepped)
func _make_captain() -> void:
	for i in crew.size():
		var m: Dictionary = crew[i]
		if int(m["team"]) == 1 and String(m["room"]) == "BRIDGE":
			captain_i = i
			m["captain"] = true
			m["name"] = "Captain " + String(m["name"]).split(" ")[0]
			m["hp"] = 160.0
			m["hp_max"] = 160.0
			m["poise"] = 200.0
			_set_gear(m, Gear.foe_gear(String(c["race"]), true, Gear.era_tiers(String(c.get("id", "")))))
			break

## the escape pod: the tile of their ship farthest from the boarding airlock (the stern)
func _pod() -> Vector2i:
	if pod_tile.x < 0 and lay[1]["tiles"].has("POD"):
		var best: Vector2i = lay[1]["tiles"]["POD"][0]       # the pod's launch cradle: the outer row
		for tl in lay[1]["tiles"]["POD"]:
			if tl.y > best.y:
				best = tl
		pod_tile = best
	if pod_tile.x < 0:
		var al := _airlock(1)
		var best: Vector2i = lay[1]["walk"].keys()[0]
		for tl in lay[1]["walk"]:
			if Vector2(tl).distance_to(Vector2(al)) > Vector2(best).distance_to(Vector2(al)):
				best = tl
		pod_tile = best
	return pod_tile

## each frame: he runs when it goes badly (StrikeClock.captain_flees); ours next to him cut him off;
## if he reaches the pod he is gone, and his crew give up
func _captain_step() -> void:
	if captain_i < 0 or done != "":
		return
	var m: Dictionary = crew[captain_i]
	if float(m["hp"]) <= 0.0 or int(m["ship"]) != 1 or captain_state in ["caught", "fled"]:
		return
	if captain_state == "":
		if float(m.get("stun", 0.0)) > 0.0 or bool(m.get("yield", false)):
			return                                      # dazed or given up: not running anywhere
		var total := 0
		var left := 0
		for o in crew:
			if int(o["team"]) == 1 and not o.get("captain", false):
				total += 1
				if float(o["hp"]) > 0.0:
					left += 1
		var falling: bool = objective == "capture" and obj_t > 5.0
		if StrikeClock.captain_flees(float(m["hp"]) / float(m.get("hp_max", 160.0)), float(left) / maxf(1.0, float(total)), falling):
			captain_state = "fleeing"
			m["strike"] = null
			m["path"] = _path(1, m["tile"], _pod())
			m["dest"] = Vector2(_pod())
			m["to_room"] = String(lay[1]["walk"].get(_pod(), m["room"]))
			m["move"] = 1.0
			m["run"] = true
			m["hold"] = true
			_say("Their captain runs for the escape pod!")
			Sound.play("zz_pod_launch")
		return
	# fleeing: caught by anyone of ours beside him, gone if he reaches the pod
	for o in crew:
		if int(o["team"]) == 0 and float(o["hp"]) > 0.0 and int(o["ship"]) == 1 and Vector2(o["pos"]).distance_to(Vector2(m["pos"])) <= 1.1:
			captain_state = "caught"
			m["path"] = []
			m["move"] = 0.0
			m["yield"] = true
			m["stun"] = 9999.0
			_say("%s cuts him off: their captain is caught (a ransom, and what he knows)." % o["name"])
			return
	if Vector2(m["pos"]).distance_to(Vector2(_pod())) < 0.2 or ((m["path"] as Array).is_empty() and float(m["move"]) <= 0.0):
		captain_state = "fled"
		m["fled"] = true                                # in the pod and away (no longer drawn)
		m["stun"] = 9999.0
		_say("Their captain got away in the pod. His crew give up.")
		_finish("surrendered")

## the chase sum for the nearest of ours: his time to the pod against yours to cut him off
func chase_text() -> String:
	if captain_state != "fleeing":
		return ""
	var m: Dictionary = crew[captain_i]
	var his_m := Locomotion.path_left_m(m["pos"], m["path"])
	var best := INF
	for o in crew:
		if int(o["team"]) == 0 and float(o["hp"]) > 0.0 and int(o["ship"]) == 1:
			best = minf(best, Vector2(o["pos"]).distance_to(Vector2(_pod())) * Locomotion.TILE_M)
	if is_inf(best):
		return ""
	return String(StrikeClock.catch_check(his_m, Locomotion.RUN_MS, best, Locomotion.RUN_MS)["text"])

# --- enemy brain -------------------------------------------------------------

# --- making up their own minds (Mind.gd, docs/fighter-minds.md) --------------------------------------
const Mind = preload("res://src/sim/Mind.gd")
const HALL_SIGHT := 5.0     # tiles: how far they see down a corridor
const ANSWER := {"support": 0.5, "core": 0.75, "stretch": 1.0}   # how many of them come to meet each of ours
const JOIN_TILES := 9       # they go to help a friend this near by themselves (steps along the floor)
var minds := true           # off: everyone only does as they are told (tests that place people by hand)
var side_say := [{}, {}]    # what each side last said, and when

## where somebody is standing: the room their tile belongs to, or "HALL"
func _zone(m: Dictionary) -> String:
	return String(lay[int(m["ship"])]["walk"].get(Vector2i(m["tile"]), m["room"]))

## can these two get at each other? Same room, or near each other in a corridor. Someone walking through counts too.
func _contact(m: Dictionary, o: Dictionary) -> bool:
	if int(o["team"]) == int(m["team"]) or float(o["hp"]) <= 0.0 or int(o["ship"]) != int(m["ship"]) or float(o["fly"]) > 0.0 \
			or bool(o.get("yield", false)) or float(o["stun"]) > 100.0 and bool(o.get("prisoner", false)):
		return false
	var z := _zone(m)
	if z != _zone(o):
		return false
	return z != "HALL" or (Vector2(m["pos"]).distance_to(Vector2(o["pos"])) <= HALL_SIGHT and _clear(int(m["ship"]), Vector2(m["pos"]), Vector2(o["pos"])))

## nothing solid between two spots in a corridor: no wall, no sealed bulkhead
func _clear(side: int, a: Vector2, b: Vector2) -> bool:
	var L: Dictionary = lay[side]
	var hatch_of: Dictionary = L.get("hatch_of", {})
	var n := ceili(a.distance_to(b) * 3.0)
	var was := Vector2i(a.round())
	for k in range(1, n + 1):
		var tl := Vector2i(a.lerp(b, float(k) / n).round())
		if tl == was:
			continue
		if not L["walk"].has(tl):
			return false
		for nx in [Vector2i(tl.x, was.y), tl]:
			var hk := int(hatch_of.get(ShipLayout.dkey(was, nx), -1))
			if hk >= 0 and float(sides[side]["hatch"][hk]) > 0.0:
				return false
		was = tl
	return true

func _foes_of(m: Dictionary) -> Array:
	var out := []
	for o in crew:
		if _contact(m, o):
			out.append(o)
	return out

## a line over their head (and never two at once from one side)
func _speak(m: Dictionary, what: String) -> void:
	if minds and Mind.speak(m, what, side_say[int(m["team"])], t, rng.randf()) != "":
		pass

## send someone by their own choice, not the player's
func _go(i: int, side: int, rn: String, why: String = "") -> void:
	var m: Dictionary = crew[i]
	var was := float(m.get("order_t", -99.0))
	_move(i, side, rn)
	m["order_t"] = was
	m["run"] = true
	if why != "":
		_speak(m, why)

## towards a person, wherever they are (a corridor too): they stop and fight when they meet
func _go_to(i: int, o: Dictionary, why: String = "") -> void:
	var m: Dictionary = crew[i]
	var side := int(m["ship"])
	if _zone(o) != "HALL":
		if String(m["room"]) != _zone(o) or float(m["move"]) > 0.0:
			_go(i, side, _zone(o), why)
		return
	var pth := _path(side, m["tile"], Vector2i(o["tile"]))
	if pth.size() > 2:
		pth.pop_back()
		_go(i, side, _room_near(side, Vector2i(pth[-1])), why)
		m["dest"] = pth[-1]
		m["path"] = pth
		m["move"] = 1.0

## every frame: timers and nerve; and what the fall of a fighter does to those who see it
func _mind_step(delta: float) -> void:
	for i in crew.size():
		var m: Dictionary = crew[i]
		if float(m["hp"]) > 0.0:
			m["contact"] = _foes_of(m)
			m["quiet_t"] = 0.0 if float(m["move"]) > 0.0 or not (m["contact"] as Array).is_empty() else float(m.get("quiet_t", 0.0)) + delta
			Mind.step(m, delta, (m["contact"] as Array).is_empty())
			m["fell_seen"] = false
			continue
		m["contact"] = []
		if bool(m.get("fell_seen", false)):
			continue
		m["fell_seen"] = true
		var spoke := {}
		for o in crew:
			if float(o["hp"]) <= 0.0 or int(o["ship"]) != int(m["ship"]):
				continue
			var near: bool = Vector2(o["pos"]).distance_to(Vector2(m["pos"])) < 5.0
			var ours: bool = int(o["team"]) == int(m["team"])
			if ours and (near or bool(m.get("captain", false))):
				Mind.feel(o, "leader_down" if bool(m.get("captain", false)) else "mate_down")
			elif near and not ours:
				Mind.feel(o, "foe_down")
			if near and not spoke.has(ours):
				spoke[ours] = true
				_speak(o, "man_down" if ours else "foe_down")

## a fighter with enemies in reach. Returns true when this frame is used up (noticing, or on the move)
func _tactics(i: int, m: Dictionary, f: Dictionary, foes: Array, delta: float) -> bool:
	var fresh := not bool(m.get("alert", false))
	if not Mind.noticed(m, delta, Downed.tier(), rng.randf()):
		Locomotion.turn_to(m, Vector2(f["pos"]) - Vector2(m["pos"]), delta)     # the head comes round first
		return true
	if fresh:
		_speak(m, "notice")
	if drive and drive.led(i):
		return false                                       # where they stand is up to you
	if m.has("step_to"):
		return _sidestep(m, delta)
	if float(m["think_t"]) > 0.0 or float(m["commit_t"]) > 0.0 or Strikes.busy(m) or bool(m.get("hold", false)) or String(m["stance"]) == "grapple" \
			or float(m["move"]) > 0.0 or (int(m["team"]) == 0 and String(m["stance"]) == "guard"):
		return false
	var side := int(m["ship"])
	var rn := _zone(m)
	if rn == "HALL":
		return false
	var taken := {}
	var mates := 0
	var busy := false
	var hurt_mate := {}
	for o in crew:
		if is_same(o, m) or int(o["ship"]) != side:
			continue
		if float(o["hp"]) > 0.0:
			taken[Vector2i(Vector2(o["pos"]).round())] = true
			if o.has("step_to"):
				taken[Vector2i(o["step_to"])] = true
			if int(o["team"]) == int(m["team"]) and _zone(o) == rn:
				mates += 1
				busy = busy or (int(o.get("foe_i", -1)) == crew.find(f) and String(o["act"]) == "fight")
		elif int(m["team"]) == 0 and _needs_help(o) and _zone(o) == rn:
			hurt_mate = o
	var st: Dictionary = m["st"]
	var dist := Vector2(f["pos"]).distance_to(Vector2(m["pos"]))
	var v := {"gun": bool(m.get("gun_on", false)), "has_gun": String(st["gun"]) != "", "foe_gun": String(f["st"]["gun"]) != "", "dist": dist,
		"hp_k": float(m["hp"]) / float(m.get("hp_max", 100.0)), "mates": mates, "foes": foes.size(), "in_cover": in_cover(side, Vector2i(m["tile"])),
		"flanking": flanked(m, f), "foe_busy": busy, "spots": Mind.spots(lay[side], rn, m, f, taken, maxf(2.0, float(st["range"])))}
	if not hurt_mate.is_empty() and Vector2(hurt_mate["pos"]).distance_to(Vector2(m["pos"])) > Downed.NEXT_TO - 0.3:
		var by := _beside(side, rn, Vector2i(hurt_mate["tile"]), m, taken)
		if by.x >= 0:
			v["help"] = by
	var d: Dictionary = Mind.decide(m, v, rng.randf())
	if d["at"] != null and String(d["do"]) != "attack":
		m["step_to"] = Vector2i(d["at"])
		if bool(d["new"]):
			_speak(m, String(d["do"]))
		return _sidestep(m, delta)
	return false

## bleeding, and nobody of ours beside them yet
func _needs_help(o: Dictionary) -> bool:
	return bool(o.get("downed", false)) and not bool(o.get("stable", false)) and not bool(o.get("dead", false)) and nearest_up(crew.find(o)) > Downed.NEXT_TO

func _beside(side: int, rn: String, at: Vector2i, m: Dictionary, taken: Dictionary) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := INF
	for tl in lay[side]["tiles"].get(rn, []):
		if Vector2(tl).distance_to(Vector2(at)) < 1.2 and not taken.has(Vector2i(tl)):
			var d := Vector2(tl).distance_to(Vector2(m["pos"]))
			if d < bd:
				bd = d
				best = tl
	return best

## a few steps inside the room (to cover, round the side, back a little). They can still be hit on the way.
func _sidestep(m: Dictionary, delta: float) -> bool:
	var to := Vector2(m["step_to"])
	var d := to - Vector2(m["pos"])
	m["step_s"] = float(m.get("step_s", 0.0)) + delta
	if d.length() < 0.06 or float(m["step_s"]) > 3.0:
		m.erase("step_to")
		m["step_s"] = 0.0
		m["tile"] = Vector2i(Vector2(m["pos"]).round())
		m["aim_t"] = float(m.get("aim_t", 0.0)) * 0.4            # the gun has to settle again
		m["spd"] = 0.0
		return false
	var go := Locomotion.advance(m, delta, 2.6 * Mind.pace(m), d, d.length() * Locomotion.TILE_M) / Locomotion.TILE_M
	m["pos"] = _clamp_room(int(m["ship"]), _zone(m), Vector2(m["pos"]) + d.normalized() * minf(go, d.length()))
	m["act"] = "close_in"
	m["gun_on"] = String(m["st"]["gun"]) != ""
	return true

## somebody walking meets an enemy. True: they stop and fight this frame.
## Our own keep going when the player sent them, unless a door has them waiting; enemies stop, unless they are running away.
func _met(i: int, m: Dictionary, delta: float) -> bool:
	if not minds or bool(m.get("fleeing", false)) or bool(m.get("captain", false)) and captain_state == "fleeing" or m.has("crate") or bool(m.get("prisoner", false)):
		return false
	for k in ["stun", "glue", "down", "pin", "cut", "crawl"]:
		if float(m.get(k, 0.0)) > 0.0:
			return false
	var foes: Array = _foes_of(m)
	if foes.is_empty():
		return false
	if int(m["team"]) == 0 and bool(m.get("cutting", false)) and float(m.get("under_fire", 0.0)) <= 0.0:
		return false                                       # the one with the cutter keeps cutting
	var f := _pick_foe(i, foes)
	# the player's people: told to go somewhere that leads away from the enemy, they go (that is a retreat);
	# told to go through them, they stop, shoot back and carry on afterwards
	if int(m["team"]) == 0 and t - float(m.get("order_t", -99.0)) < 60.0 and not (m["path"] as Array).is_empty() and float(m.get("spd", 0.0)) > 0.1:
		var next := Vector2((m["path"] as Array)[mini(1, (m["path"] as Array).size() - 1)])
		if next.distance_to(Vector2(f["pos"])) > Vector2(m["pos"]).distance_to(Vector2(f["pos"])) + 0.2:
			return false
	var reach := maxf(float(m["st"]["range"]) if String(m["st"]["gun"]) != "" else 0.0, 2.5)
	if Vector2(f["pos"]).distance_to(Vector2(m["pos"])) > reach and not _shot_at(m):
		return false                                       # out of reach and nobody is shooting: carry on
	Locomotion.stop(m)
	if drive and drive.leading and drive.comes(i) and _zone(m) != "HALL":      # they only came along with you: free to fight here as they think best
		m["room"] = _zone(m)
		m["to_room"] = m["room"]
		m["dest"] = m["tile"]
		m["path"] = []
		m["move"] = 0.0
		m["entered_t"] = t
	if not _tactics(i, m, f, foes, delta):
		_fight(m, f, foes, sides[int(m["ship"])]["rooms"][m["room"]], delta)
	return true

## they, or a friend close by, were hit in the last moments: nobody queues at a door while that goes on
func _shot_at(m: Dictionary) -> bool:
	for o in crew:
		if int(o["team"]) == int(m["team"]) and int(o["ship"]) == int(m["ship"]) and float(o.get("under_fire", 0.0)) > 0.0 \
				and Vector2(o["pos"]).distance_to(Vector2(m["pos"])) < 4.0:
			return true
	return false

## nobody to fight here: go to a friend in trouble, look after the fallen, or look about
func _off_duty(i: int, m: Dictionary, delta: float) -> void:
	var side := int(m["ship"])
	if int(m["team"]) == 1 and Mind.broken(m) and not bool(m.get("fleeing", false)):
		return
	if String(m["act"]) == "" and _zone(m) != "HALL":
		var pts: Array = []
		for dr in lay[side]["doors"]:
			for e in dr:
				if String(lay[side]["walk"].get(e, "")) == String(m["room"]):
					pts.append(e)
		var look := Mind.glance(m, delta, pts, rng.randf())
		if look != Vector2.ZERO:
			Locomotion.turn_to(m, look, delta * 0.45)
	if float(m["think_t"]) > 0.0:
		return
	m["think_t"] = lerpf(Mind.THINK_S[0], Mind.THINK_S[1], rng.randf())
	if bool(m.get("hold", false)) or String(m["stance"]) != "attack" or m.has("crate") or bool(m.get("prisoner", false)):
		return
	if int(m["team"]) == 0 and (_spoken_for(i) or float(m.get("quiet_t", 0.0)) < 2.0 or t - float(m.get("order_t", -99.0)) < 3.0 or _keeps(m)):
		return                                             # the player's people first do what the player says
	if bool(m.get("captain", false)) and int(m["team"]) == 1 and side == 1:
		return                                             # their captain holds the bridge
	if int(m["team"]) == 0:
		for o in crew:
			if int(o["team"]) == 0 and int(o["ship"]) == side and _needs_help(o) and not _someone_coming(o, m):
				if _path(side, m["tile"], Vector2i(o["tile"])).size() <= JOIN_TILES + 3:
					m["helping"] = crew.find(o)
					_go_to(i, o, "help")
					if _zone(o) == String(m["room"]) and float(m["move"]) <= 0.0:
						_move_tile(i, side, String(m["room"]), Vector2i(o["tile"]))
						m["order_t"] = -99.0
					return
	if int(m["team"]) == 1 and _zone(m) == "HALL" and float(m["move"]) <= 0.0 and float(m.get("quiet_t", 0.0)) > 4.0:
		_go(i, side, String(m["room"]))                    # left standing outside a door: go in
		return
	var best := -1
	var bd := JOIN_TILES + 1
	for j in crew.size():
		var o: Dictionary = crew[j]
		if j == i or int(o["team"]) != int(m["team"]) or int(o["ship"]) != side or (o.get("contact", []) as Array).is_empty() or _zone(o) == _zone(m):
			continue
		var n := _path(side, m["tile"], Vector2i(o["tile"])).size()
		if n > 0 and n < bd:
			bd = n
			best = j
	if best < 0:
		return
	var mates := 0
	for o in crew:
		if int(o["team"]) == int(m["team"]) and float(o["hp"]) > 0.0 and int(o["ship"]) == side and (_zone(o) == _zone(crew[best]) or (float(o["move"]) > 0.0 and String(o["to_room"]) == String(crew[best]["room"]))):
			mates += 1
	if Mind.will_join(m, mates, (crew[best]["contact"] as Array).size(), float(bd)):
		_go_to(i, (crew[best]["contact"] as Array)[0], "join")

func _someone_coming(o: Dictionary, but: Dictionary) -> bool:
	for q in crew:
		if not is_same(q, but) and int(q["team"]) == 0 and float(q["hp"]) > 0.0 and float(q["move"]) > 0.0 and int(q.get("helping", -1)) == crew.find(o):
			return true
	return false

## a post nobody should wander off from: the room being held for the objective, and our own bridge
func _keeps(m: Dictionary) -> bool:
	var rn := String(m["room"])
	return (rn == "BRIDGE" and (int(m["ship"]) == 0 or objective == "capture")) or (rn == "REACTOR" and int(m["ship"]) == 1 and not bonus_done and objective == "capture")

## lost their nerve: they run for the room farthest from us; with nowhere to go they turn and fight.
## Never more than a third of them at once.
func _run_away(i: int, m: Dictionary) -> bool:
	if not Mind.broken(m):
		if bool(m.get("fleeing", false)):
			m["fleeing"] = false
			_speak(m, "steady")
		return false
	if bool(m.get("fleeing", false)):
		return float(m["move"]) > 0.0 or (m.get("contact", []) as Array).is_empty()
	var side := int(m["ship"])
	var up := 0
	var off := 0
	for o in crew:
		if int(o["team"]) == int(m["team"]) and float(o["hp"]) > 0.0:
			up += 1
			off += int(bool(o.get("fleeing", false)))
	var best := ""
	var bd := 3.0
	if off < maxi(1, up / 3):
		for rn in lay[side]["rooms"]:
			var c0: Vector2i = lay[side]["console"][rn]
			if rn == String(m["room"]) or not sides[side]["rooms"].has(rn):
				continue
			var dmin := INF
			for o in crew:
				if int(o["team"]) != int(m["team"]) and float(o["hp"]) > 0.0 and int(o["ship"]) == side:
					dmin = minf(dmin, Vector2(o["pos"]).distance_to(Vector2(c0)))
			dmin -= 0.35 * Vector2(m["pos"]).distance_to(Vector2(c0))
			if dmin > bd:
				bd = dmin
				best = rn
	if best == "":
		m["nerve"] = Mind.RALLY + 5.0                       # cornered: they turn and fight
		m["broken"] = false
		return false
	m["fleeing"] = true
	m["strike"] = null
	m.erase("step_to")
	_go(i, side, best, "break")
	return true

## ours aboard our own ship: the nearest few who are free go for boarders without being told (the bridge keeps its watch)
func _our_ai() -> void:
	if one_ship != 0 or t < 3.0:
		return
	var there: Array = []
	for o in crew:
		if int(o["team"]) == 1 and int(o["ship"]) == 0 and float(o["hp"]) > 0.0 and float(o["fly"]) <= 0.0 and not bool(o.get("yield", false)):
			there.append(o)
	if there.is_empty():
		return
	var going := 0
	var free: Array = []
	for i in _my_crew():
		var m: Dictionary = crew[i]
		if float(m["hp"]) <= 0.0 or int(m["ship"]) != 0:
			continue
		if float(m["move"]) > 0.0 or not (m.get("contact", []) as Array).is_empty():
			going += 1
		elif float(m["hp"]) >= 40.0 and not bool(m.get("hold", false)) and String(m["stance"]) == "attack" and not _spoken_for(i) and not (drive and drive.called and drive.comes(i)) and not _keeps(m) \
				and float(m.get("quiet_t", 0.0)) > 2.0 and t - float(m.get("order_t", -99.0)) > 8.0 and not String(m["act"]) in ["fix", "fire", "heal"]:
			free.append(i)
	free.sort_custom(func(a, b): return _near_any(crew[a], there) - 4.0 * float(Mind.of(crew[a])["bold"]) < _near_any(crew[b], there) - 4.0 * float(Mind.of(crew[b])["bold"]))
	if going < there.size() + 1 and not free.is_empty():     # one a second: they do not all set off together
		var m2: Dictionary = crew[free[0]]
		var o2: Dictionary = there[0]
		for o in there:
			if Vector2(o["pos"]).distance_to(Vector2(m2["pos"])) < Vector2(o2["pos"]).distance_to(Vector2(m2["pos"])):
				o2 = o
		_go_to(free[0], o2, "join")

func _near_any(m: Dictionary, list: Array) -> float:
	var best := INF
	for o in list:
		best = minf(best, Vector2(o["pos"]).distance_to(Vector2(m["pos"])))
	return best

func _ai_power() -> void:
	var sd: Dictionary = sides[1]
	var left := _avail(1)
	var want := {"WEAPONS": 3, "SHIELDS": 3 if float(c["shield_mj"]) > 0.0 else 0, "ENGINES": 1, "O2": 1}
	for sy in ["O2", "WEAPONS", "SHIELDS", "ENGINES"]:            # air first: they used to choke in their own ship after two minutes
		var n: int = mini(int(want[sy]), left)
		sd["power"][sy] = n
		left -= n
	sd["power"]["ENGINES"] = int(sd["power"]["ENGINES"]) + mini(left, 2)

func _ai() -> void:
	_ai_power()
	var sd: Dictionary = sides[1]
	if rng.randf() < 0.15:
		sd["target"] = ["WEAPONS", "SHIELDS", "BRIDGE", "O2", "ENGINES"][rng.randi() % 5]
	var free := []
	for i in crew.size():
		var m: Dictionary = crew[i]
		if m["team"] == 1 and m["hp"] > 0.0 and float(m["move"]) <= 0.0 and m["ship"] == 1 and not bool(m.get("captain", false)) \
				and not Mind.broken(m) and (m.get("contact", []) as Array).is_empty() and float(m["stun"]) <= 0.0 and float(m["down"]) <= 0.0:
			free.append(i)
	# boarders aboard and past the stern bulkhead: they seal the spine between them and the bridge (once)
	if not bool(sd.get("sealed_once", false)) and t > 6.0:
		for i in _my_crew():
			if int(crew[i]["ship"]) == 1 and float(crew[i]["hp"]) > 0.0 and float(crew[i]["fly"]) <= 0.0:
				if seal_hatches(1) > 0:
					sd["sealed_once"] = true
				break
	# boarders in their ship? The nearest and boldest go to meet each group: half as many as we are on Support, as many on Stretch.
	# One sets off at a time, so they arrive like people, not like a drill.
	var met := {}
	for i in _my_crew():
		var q: Dictionary = crew[i]
		if int(q["ship"]) != 1 or float(q["hp"]) <= 0.0 or float(q["fly"]) > 0.0 or bool(q.get("prisoner", false)) or t < 4.0:
			continue
		var z := _zone(q)
		if not met.has(z):
			met[z] = []
		(met[z] as Array).append(q)
	for z in met:
		var group: Array = met[z]
		var coming := 0
		for o in crew:
			if int(o["team"]) == 1 and float(o["hp"]) > 0.0 and int(o["ship"]) == 1 and not bool(o.get("fleeing", false)) and (_zone(o) == z or int(o.get("after", -1)) == crew.find(group[0]) and float(o["move"]) > 0.0):
				coming += 1
		if coming >= ceili(group.size() * float(ANSWER.get(Downed.tier(), 0.75))) or free.is_empty():
			continue
		free.sort_custom(func(x, y): return _near_any(crew[x], group) - 4.0 * float(Mind.of(crew[x])["bold"]) > _near_any(crew[y], group) - 4.0 * float(Mind.of(crew[y])["bold"]))
		var j: int = free.pop_back()
		crew[j]["after"] = crew.find(group[0])
		_go_to(j, group[0], "join")
	# fires and damage: one crew each
	for rn in ROOMS:
		var r: Dictionary = sd["rooms"][rn]
		if (float(r["fire"]) > 0.0 or int(r["hp"]) < ROOM_HP or r["breach"]) and not free.is_empty() and not _manned(1, rn):
			_move(free.pop_back(), 1, rn)
	# boarding party (races that like to board)
	if bool(c["boarders"]) and not boarded and t > 6.0 and free.size() >= 2 and not enc.dead:
		boarded = true
		var tgt := "WEAPONS" if rng.randf() < 0.6 else "SHIELDS"
		for k in 2:
			_move(free.pop_back(), 0, tgt)
		_say("Boarders! Two of them are cutting into your %s room." % tgt)
	# aboard our ship and nobody in the way: on to the bridge, which is what they came for
	if not enc.last_stand and objective == "defend" and t > 2.0:
		for i in crew.size():
			var b: Dictionary = crew[i]
			if int(b["team"]) == 1 and float(b["hp"]) > 0.0 and int(b["ship"]) == 0 and float(b["move"]) <= 0.0 and String(b["room"]) != "BRIDGE" \
					and (b.get("contact", []) as Array).is_empty() and not Mind.broken(b) and rng.randf() < 0.6:
				_go(i, 0, "BRIDGE")
	# a last stand: they want the ship, so everyone comes across and hunts our people down
	if enc.last_stand:
		var prey := ""
		var prey_ship := 0
		for i in _my_crew():
			if crew[i]["hp"] > 0.0 and float(crew[i]["move"]) <= 0.0:
				prey = crew[i]["room"]
				prey_ship = int(crew[i]["ship"])
				if prey_ship == 0:
					break                          # defenders on our ship come first
		if prey != "":
			for j in free:
				_move(j, prey_ship, prey)
			free.clear()
			for i in crew.size():
				var m: Dictionary = crew[i]
				if m["team"] == 1 and m["hp"] > 0.0 and int(m["ship"]) == prey_ship and float(m["move"]) <= 0.0 and m["room"] != prey and prey_ship == 0:
					var busy := false
					for o in crew:
						if o["team"] == 0 and o["hp"] > 0.0 and o["ship"] == 0 and o["room"] == m["room"]:
							busy = true
					if not busy:
						_move(i, 0, prey)
	# hurt fighters guard; below 30 % strength the boarders pull back
	var total := 0
	for m in crew:
		if m["team"] == 1:
			total += 1
			m["stance"] = "guard" if float(m["hp"]) < 40.0 else "attack"
	var weak: bool = total > 0 and float(_alive(1)) / float(total) < 0.3
	for i in crew.size():
		var m: Dictionary = crew[i]
		if weak and m["team"] == 1 and m["hp"] > 0.0 and m["ship"] == 0 and float(m["move"]) <= 0.0:
			_move(i, 1, "O2")
			m["fleeing"] = true
			_hint("retreat", "Their boarders fall back: they are down to under 30 %% of their crew.")
		elif m["team"] == 1 and m["hp"] > 0.0 and m["ship"] == 0 and float(m["move"]) <= 0.0 and m["room"] == "WEAPONS" and int(sides[0]["rooms"]["WEAPONS"]["hp"]) <= 0:
			_move(i, 0, "BRIDGE")                    # weapons smashed: on to the bridge
	# boarders on your ship whose room has no air come home
	for i in crew.size():
		var m: Dictionary = crew[i]
		if m["team"] == 1 and m["hp"] > 0.0 and m["ship"] == 0 and float(m["move"]) <= 0.0 and float(sides[0]["rooms"][m["room"]]["o2"]) < 25.0:
			_move(i, 1, "O2")

# --- drawing -----------------------------------------------------------------

func _say(text: String) -> void:
	text = UI.words(text)
	if "--fightdemo" in OS.get_cmdline_user_args() or "--fightlog" in OS.get_cmdline_user_args():
		print("  cc %5.1f  %s" % [t, text])
	log_lines.append(text)
	if log_lines.size() > 4:
		log_lines.pop_front()

func _mass(side: int) -> float:
	return GameState.ship.total_mass_t() if side == 0 else float(c["mass_t"])

func _gap() -> float:
	return enc.me["p"].distance_to(enc.them["p"])

func _crew_pos(i: int) -> Vector2:
	var m: Dictionary = crew[i]
	if float(m["fly"]) > 0.0:
		var a: Vector2 = m["from_px"]
		var b := _px(m["to_ship"], Vector2(m["dest"]))
		var f := clampf(1.0 - float(m["fly"]) / 2.0, 0.0, 1.0)
		return a.lerp(b, f) + Vector2(0, -sin(f * PI) * 34.0)
	return _px(m["ship"], m["pos"])

func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 360), UI.SPACE)
	draw_texture_rect(enc.backdrop, Rect2(Vector2(-100, -60), Vector2(860, 484)), false, Color(1, 1, 1, 0.35))

func _on_world_draw() -> void:
	cv = world
	var font := get_theme_default_font()
	if v3:
		_draw_overlay3d(font)
		cv = self
		return
	# their ship sits in a target frame, like a gun-sight view
	var rc: Color = RACE_COL.get(c["race"], UI.CREAM)
	cv.draw_rect(PANEL, Color(0.02, 0.03, 0.05, 0.55))
	cv.draw_rect(PANEL, Color(rc, 0.7), false, 1.5)
	for k in 4:                                         # corner ticks
		var cx := PANEL.position.x + (0.0 if k % 2 == 0 else PANEL.size.x)
		var cy := PANEL.position.y + (0.0 if k < 2 else PANEL.size.y)
		var sx := 1.0 if k % 2 == 0 else -1.0
		var sy := 1.0 if k < 2 else -1.0
		cv.draw_line(Vector2(cx, cy), Vector2(cx + 12.0 * sx, cy), rc, 3.0)
		cv.draw_line(Vector2(cx, cy), Vector2(cx, cy + 12.0 * sy), rc, 3.0)
	for side in 2:
		_draw_ship(side, font)
	# the two ships circle their shared centre of mass (the heavier sits closer)
	var c0 := _deck_rect(0).get_center()
	var c1 := _deck_rect(1).get_center()
	var bary := c0.lerp(c1, _mass(1) / (_mass(0) + _mass(1)))
	var ra := bary.distance_to(c0)
	var rb := bary.distance_to(c1)
	for k in 2:
		var rad := ra if k == 0 else rb
		var col := Color(UI.LOGO if k == 0 else rc, 0.85)
		for j in 36:                                    # dashed circle, dashes drifting round
			var a0 := TAU * j / 36.0 + t * 0.15
			var mp := bary + Vector2(cos(a0), sin(a0)) * rad
			if j % 2 == 0 and not _deck_rect(0).grow(8.0).has_point(mp) and not _deck_rect(1).grow(8.0).has_point(mp):
				cv.draw_arc(bary, rad, a0, a0 + TAU / 72.0, 4, col, 2.5, true)
		var ah := (PI if k == 0 else 0.0) + 0.9         # arrow: which way round they go
		var ap := bary + Vector2(cos(ah), sin(ah)) * rad
		var tg := Vector2(-sin(ah), cos(ah))
		cv.draw_line(ap, ap - tg * 6.0 + (ap - bary).normalized() * 4.0, col, 1.5)
		cv.draw_line(ap, ap - tg * 6.0 - (ap - bary).normalized() * 4.0, col, 1.5)
	cv.draw_line(bary - Vector2(5, 0), bary + Vector2(5, 0), UI.GOLD, 1.5)
	cv.draw_line(bary - Vector2(0, 5), bary + Vector2(0, 5), UI.GOLD, 1.5)
	if zoom < 1.3:
		cv.draw_rect(Rect2(bary + Vector2(-28, 7), Vector2(56, 9)), Color(0, 0, 0, 0.6))
	cv.draw_string(font, bary + Vector2(-25, 14), "centre of mass" if zoom < 1.3 else "", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
	# crew on top of both decks
	for i in crew.size():
		if crew[i]["hp"] > 0.0:
			_draw_crew(i, font)
	# shots and hits
	for sh in shots:
		var col := Color(0.5, 1.0, 0.6) if sh["mine"] else Color(1.0, 0.4, 0.3)
		if sh["missile"]:
			col = UI.CREAM
		var f := 1.0 - float(sh["life"]) / 0.5
		var head: Vector2 = Vector2(sh["a"]).lerp(sh["b"], clampf(f * 1.6, 0.0, 1.0))
		var tail: Vector2 = Vector2(sh["a"]).lerp(sh["b"], clampf(f * 1.6 - 0.25, 0.0, 1.0))
		cv.draw_line(tail, head, col, 3.0 if sh["missile"] else 2.0, true)
		cv.draw_circle(head, 2.5 if sh["missile"] else 1.8, Color.WHITE)
	for bo in booms:
		var sz := 30.0 * (1.3 - float(bo["life"]))
		cv.draw_texture_rect(enc.glow_tex, Rect2(bo["p"] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 1, 1, clampf(float(bo["life"]) * 1.6, 0.0, 1.0)))
	cv = self

func _scr(p: Vector2) -> Vector2:
	# a logic point (either ship) on screen in the 3D view
	var best := 0
	var bd := INF
	for side in 2:
		var d := _deck_rect(side).get_center().distance_to(p)
		if _deck_rect(side).grow(float(lay[side]["T"])).has_point(p):
			d = 0.0
		if d < bd:
			bd = d
			best = side
	return v3.logic_to_screen(best, p)

## labels over heads never overlap: a label that would sit on one already drawn moves up a line
var label_rects: Array = []
func _free_spot(r: Rect2) -> Rect2:
	for k in 6:
		var hit := false
		for q in label_rects:
			if (q as Rect2).intersects(r):
				hit = true
				break
		if not hit:
			break
		r.position.y -= r.size.y + 1.0
	label_rects.append(r)
	return r

func _draw_overlay3d(font: Font) -> void:
	label_rects.clear()
	_frame_arrow(font)
	# name plates on the two frames, one plate per room, then marks, crew bars and shots, all over the diorama
	var plates: Array = []                     # screen rects already used: nothing is drawn on top of another
	for side in 2:
		if one_ship >= 0:
			break                                 # one ship, no frames: nothing to label
		var at: Vector2 = v3.frame_label_at(side)
		var nm: String = "OUR SHIP" if side == 0 else "ENEMY · " + String(c["name"]).to_upper()
		var col: Color = Color(0.35, 0.95, 0.85) if side == 0 else Color(1.0, 0.35, 0.3)
		var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x + 8.0
		var r := Rect2(at + Vector2(0, -12), Vector2(w, 10))
		r.position.x = clampf(r.position.x, BATTLE.position.x + 2, BATTLE.end.x - w - 2)
		r.position.y = clampf(r.position.y, BATTLE.position.y + 2, BATTLE.end.y - 12)
		cv.draw_rect(r, Color(0.02, 0.03, 0.05, 0.85))
		cv.draw_rect(Rect2(r.position, Vector2(2, r.size.y)), col)
		cv.draw_string(font, r.position + Vector2(5, 8), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, col)
		plates.append(r)
	# order lines (FTL): where each of ours is walking to, and who they are told to fight
	for i in _my_crew():
		var m: Dictionary = crew[i]
		if m["hp"] <= 0.0 or float(m["fly"]) > 0.0:
			continue
		var sd: int = m["ship"]
		var feet: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(m["pos"])))
		if not (m.get("path", []) as Array).is_empty() and not (drive and drive.leading and drive.comes(i)):      # (those coming along with you need no line)
			# the route they will walk, through the doors (a straight line would cut across walls)
			var to: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(m["dest"])))
			var pts := PackedVector2Array([feet])
			for wp in m["path"]:
				pts.append(v3.world_to_screen(sd, v3.w3(sd, Vector2(wp))))
			if pts[pts.size() - 1].distance_to(to) > 1.0:
				pts.append(to)
			var run := 0.0                               # dashes 6 px on, 6 px off, carried round the corners
			for s in pts.size() - 1:
				var a := pts[s]
				var seg := pts[s + 1] - a
				var L := seg.length()
				var u := 0.0
				while u < L:
					var step := minf(6.0 - fmod(run, 6.0), L - u)
					if int(run / 6.0) % 2 == 0:
						cv.draw_line(a + seg * (u / L), a + seg * ((u + step) / L), Color(UI.GOLD, 0.8), 1.0)
					u += step
					run += step
			cv.draw_arc(to, 4.0, 0, TAU, 14, UI.GOLD, 1.0, true)
		var fc: int = int(m.get("focus", -1))
		if fc >= 0 and fc < crew.size() and float(crew[fc]["hp"]) > 0.0 and int(crew[fc]["ship"]) == sd:
			var fh: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(crew[fc]["pos"])) + Vector3(0, 1.2, 0))
			var mh: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(m["pos"])) + Vector3(0, 1.2, 0))
			cv.draw_line(mh, fh, Color(UI.DANGER, 0.75), 1.0, true)
			cv.draw_arc(fh, 5.0 + sin(t * 6.0), 0, TAU, 16, UI.DANGER, 1.2, true)
	# who is fighting whom, hand to hand: a thin line between each pair's feet
	for i in crew.size():
		var pm: Dictionary = crew[i]
		var pj := int(pm.get("foe_i", -1))
		if pj < 0 or pj >= crew.size() or bool(pm.get("gun_on", false)) or String(pm.get("act", "")) != "fight" or float(pm["hp"]) <= 0.0:
			continue
		if not shown(i) or not shown(pj) or not v3.crew_spr.has(i) or not v3.crew_spr.has(pj):
			continue
		var fa: Vector2 = v3.world_to_screen(int(pm["ship"]), (v3.crew_spr[i] as Node3D).global_position)
		var fb: Vector2 = v3.world_to_screen(int(pm["ship"]), (v3.crew_spr[pj] as Node3D).global_position)
		var pc := Color(1, 1, 1, 0.45) if int(pm["team"]) == 0 else Color(1.0, 0.45, 0.4, 0.45)
		cv.draw_line(fa, fb, pc, 1.0, true)
		cv.draw_arc(fa, 4.0, 0, TAU, 12, pc, 1.0, true)
	# strikes being read: the dodge sum over ours who are aimed at (not on Stretch), OPEN over a foe recovering
	var tier := Downed.tier()
	for i in crew.size():
		var am: Dictionary = crew[i]
		var sf = am.get("strike", null)
		if sf == null or not shown(i) or float(am["hp"]) <= 0.0:
			continue
		var tgt = am.get("strike_on", null)
		if String(sf["state"]) == "windup" and tgt != null and int(tgt["team"]) == 0 and int(sf["tick"]) >= int(sf["clock"]["lock"]):
			var txt := Strikes.dodge_text(am, tier)
			if txt != "":
				# its own slot just above the head: the health bar is under it, damage numbers in a lane to the right
				var hp3: Vector2 = v3.world_to_screen(int(tgt["ship"]), v3.w3(int(tgt["ship"]), Vector2(tgt["pos"])) + Vector3(0, 2.4, 0)) + Vector2(0, -8)
				var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
				var hr := _free_spot(Rect2(hp3 + Vector2(-tw * 0.5 - 3, -9), Vector2(tw + 6, 9)))
				cv.draw_rect(hr, Color(0.25, 0.02, 0.02, 0.85))
				cv.draw_string(font, hr.position + Vector2(3, 7), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
		elif String(sf["state"]) == "recovery" and int(am["team"]) == 1:
			var op: Vector2 = v3.world_to_screen(int(am["ship"]), v3.w3(int(am["ship"]), Vector2(am["pos"])) + Vector3(0, 2.7, 0))
			cv.draw_string(font, op + Vector2(-10, 0), "OPEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	# their captain running for the pod: a marker on him, the pod, and the chase sum
	if captain_state == "fleeing" and captain_i >= 0:
		var cm: Dictionary = crew[captain_i]
		var pod_s: Vector2 = v3.world_to_screen(1, v3.w3(1, Vector2(_pod())) + Vector3(0, 0.2, 0))
		cv.draw_arc(pod_s, 7.0 + 2.0 * sin(t * 6.0), 0, TAU, 16, UI.GOLD, 1.5, true)
		cv.draw_string(font, pod_s + Vector2(-8, 14), "POD", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
		if shown(captain_i):
			var ch: Vector2 = v3.world_to_screen(1, v3.w3(1, Vector2(cm["pos"])) + Vector3(0, 3.0, 0))
			cv.draw_colored_polygon(PackedVector2Array([ch + Vector2(-5, -8), ch + Vector2(5, -8), ch]), UI.GOLD)
			var ctx := chase_text()
			if ctx != "":
				var tw := font.get_string_size(ctx, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
				cv.draw_rect(Rect2(ch + Vector2(-tw * 0.5 - 3, -20), Vector2(tw + 6, 9)), Color(0.02, 0.03, 0.05, 0.85))
				cv.draw_string(font, ch + Vector2(-tw * 0.5, -13), ctx, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
	# the downed: bleed-out bar with the time left and the reach sum for the nearest squadmate
	for i in crew.size():
		var dm: Dictionary = crew[i]
		if not bool(dm.get("downed", false)) or bool(dm.get("dead", false)) or bool(dm.get("stable", false)) or not shown(i):
			continue
		var dsd: int = dm["ship"]
		var sp: Vector2 = v3.world_to_screen(dsd, v3.w3(dsd, Vector2(dm["pos"])) + Vector3(0, 1.0, 0))
		var left := float(dm["bleed"])
		var share := 1.0 if is_inf(left) else clampf(left / maxf(1.0, float(dm["bleed0"])), 0.0, 1.0)
		cv.draw_rect(Rect2(sp + Vector2(-22, -4), Vector2(44, 5)), Color(0, 0, 0, 0.8))
		cv.draw_rect(Rect2(sp + Vector2(-21, -3), Vector2(42 * share, 3)), UI.DANGER.lerp(UI.GOLD, share))
		if float(dm["stab_t"]) > 0.0:
			cv.draw_rect(Rect2(sp + Vector2(-21, 2), Vector2(42 * clampf(float(dm["stab_t"]) / Downed.STAB_S, 0.0, 1.0), 2)), UI.LOGO)
		var near := nearest_up(i)
		var txt: String = Downed.reach_text(near * 2.0, Locomotion.RUN_MS, left) if not is_inf(near) else "nobody standing"
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
		cv.draw_rect(Rect2(sp + Vector2(-tw * 0.5 - 3, 5), Vector2(tw + 6, 9)), Color(0, 0, 0, 0.75))
		cv.draw_string(font, sp + Vector2(-tw * 0.5, 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
	for i in crew.size():
		var m: Dictionary = crew[i]
		if m["hp"] <= 0.0 or float(m["fly"]) > 0.0 or not shown(i):
			continue
		var sd: int = m["ship"]
		var head: Vector2 = v3.world_to_screen(sd, v3.w3(sd, Vector2(m["pos"])) + Vector3(0, 2.4, 0))
		cv.draw_circle(head + Vector2(0, -1), 1.6, UI.LOGO if m["team"] == 0 else UI.DANGER)
		# health over every head that is fighting, hurt, picked, or a boarder
		if float(m["hp"]) < 99.0 or is_selected(i) or int(m["team"]) == 1 or String(m["act"]) in ["fight", "grapple", "close_in", "sabotage"]:
			var hc: Color = UI.LOGO if int(m["team"]) == 0 else UI.DANGER
			cv.draw_rect(Rect2(head + Vector2(-9, 1), Vector2(18, 4)), Color(0, 0, 0, 0.75))
			cv.draw_rect(Rect2(head + Vector2(-8, 2), Vector2(16.0 * clampf(float(m["hp"]) / 100.0, 0.0, 1.0), 2)), hc if m["hp"] > 40.0 else Color(1.0, 0.55, 0.2))
		var close_up: bool = v3.zoom > 1.4
		if is_selected(i) and close_up:
			cv.draw_string(font, head + Vector2(-12, -4), m["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
		var tag := ""
		for k in [["down", "DOWN"], ["glue", "GLUED"], ["stun", "STUN"], ["pin", "PINNED"]]:
			if float(m.get(k[0], 0.0)) > 0.0:
				tag = k[1]
				break
		if bool(m.get("in_cover", false)) and String(m["act"]) in ["fight", "close_in", "held_ground", ""]:
			# a small shield: in cover, gunfire does half
			var sc := head + Vector2(10, 3)
			cv.draw_colored_polygon(PackedVector2Array([sc + Vector2(-3, -3), sc + Vector2(3, -3), sc + Vector2(3, 1), sc + Vector2(0, 4), sc + Vector2(-3, 1)]), Color(0.5, 0.8, 1.0, 0.9))
		if bool(m.get("flank", false)) and String(m["act"]) == "fight":
			cv.draw_string(font, head + Vector2(-12, -10), "FLANK", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1.0, 0.8, 0.3))
		if tag == "" and bool(m.get("hold", false)):
			tag = "HOLD"
		if tag == "" and m["act"] in ["fight", "grapple"] and m["stance"] != "attack":
			tag = String(m["stance"]).to_upper()
		if tag != "" and (close_up or tag == "DOWN"):
			cv.draw_string(font, head + Vector2(-10, 10), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
		match String(m["act"]):
			"fight", "sabotage":
				if fmod(t * 5.0 + i * 0.7, 1.0) < 0.35:
					for k in 4:
						var an := k * PI / 2.0 + t * 3.0
						cv.draw_line(head + Vector2(6, 8), head + Vector2(6, 8) + Vector2(cos(an), sin(an)) * 4.0, Color(1, 0.95, 0.6), 1.0)
			"fix":
				if fmod(t * 4.0 + i * 0.3, 1.0) < 0.5:
					cv.draw_circle(head + Vector2(5, 10) + Vector2(sin(t * 20.0), cos(t * 17.0)) * 2.0, 0.9, Color(1, 0.85, 0.3))
	# what they say, over their heads
	for i in crew.size():
		var sm: Dictionary = crew[i]
		if float(sm.get("said_t", 0.0)) <= 0.0 or float(sm["hp"]) <= 0.0 or float(sm["fly"]) > 0.0 or not shown(i):
			continue
		var at: Vector2 = v3.world_to_screen(int(sm["ship"]), v3.w3(int(sm["ship"]), Vector2(sm["pos"])) + Vector3(0, 2.4, 0))
		UI.speech(cv, font, at + Vector2(0, -8), String(sm["said"]), int(sm["team"]) == 0, float(sm["said_t"]))
	if not dice_line.is_empty():
		var dw := font.get_string_size(String(dice_line["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		var dp := Vector2(320.0 - dw * 0.5, 64.0)
		var da := minf(1.0, float(dice_line["life"]))
		cv.draw_rect(Rect2(dp + Vector2(-6, -9), Vector2(dw + 12, 13)), Color(0.02, 0.06, 0.05, 0.8 * da))
		cv.draw_string(font, dp, String(dice_line["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(UI.GOLD, da))
	for pp in pops:
		var pm: Dictionary = crew[int(pp["i"])]
		var psd: int = pm["ship"]
		var ph: Vector2 = v3.world_to_screen(psd, v3.w3(psd, Vector2(pm["pos"])) + Vector3(0, 2.4, 0)) + Vector2(12, 4)    # a lane right of the bar
		var k: float = pp["life"]
		var big: bool = int(pp["n"]) >= 15
		var pc: Color = (UI.DANGER if pm["team"] == 0 else Color(1.0, 0.95, 0.75))
		var fs := (9 if big else 7) + (4 if v3.zoom > 2.0 else 0)
		var pt := ph + Vector2(4, -6 - (1.0 - k) * 16.0)
		var ptx: String = String(pp["text"]) if pp.has("text") else ("-%d" % int(pp["n"]) if int(pp["n"]) > 0 else "miss")
		pc = pp.get("col", pc)
		pt = _free_spot(Rect2(pt + Vector2(0, -float(fs)), Vector2(font.get_string_size(ptx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, float(fs)))).position + Vector2(0, float(fs))
		cv.draw_string_outline(font, pt, ptx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, minf(1.0, k * 2.0)))
		cv.draw_string(font, pt, ptx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(pc, minf(1.0, k * 2.0)))
	# swing arcs: a bright crescent in front of each blow (a heavy Vaurak blow is wide and orange)
	for a3 in v3.arcs:
		var c0: Vector2 = v3.world_to_screen(0, a3["at"])
		var tip: Vector2 = v3.world_to_screen(0, Vector3(a3["at"]) + Vector3(a3["dir"]) * (1.1 if a3["big"] else 0.8))
		var rad: float = maxf(6.0, (tip - c0).length())
		var ang := (tip - c0).angle()
		var kk: float = clampf(float(a3["life"]) / 0.22, 0.0, 1.0)
		var sd: float = float(a3["side"])
		var sweep := 1.9 if a3["big"] else 1.4
		var a0 := ang - sd * sweep * 0.5
		var a1 := a0 + sd * sweep * (1.0 - kk * 0.4)
		var acol: Color = Color(1.0, 0.6, 0.2) if a3["big"] else (Color(1.0, 0.97, 0.85) if int(a3["team"]) == 0 else Color(1.0, 0.8, 0.7))
		cv.draw_arc(c0, rad, minf(a0, a1), maxf(a0, a1), 14, Color(acol, kk), (4.0 if a3["big"] else 2.5) * kk + 0.5, true)
		cv.draw_arc(c0, rad * 0.82, minf(a0, a1), maxf(a0, a1), 12, Color(acol, kk * 0.5), 1.0, true)
	for sh in shots:
		var col := Color(0.5, 1.0, 0.6) if sh["mine"] else Color(1.0, 0.4, 0.3)
		if sh["missile"]:
			col = UI.CREAM
		var f := 1.0 - float(sh["life"]) / 0.5
		var a: Vector2 = _scr(sh["a"])
		var b: Vector2 = _scr(sh["hit"]) + Vector2(0, -26) if sh.has("hit") else _scr(sh["b"])   # a miss flies just over
		var head2: Vector2 = a.lerp(b, clampf(f * 1.6, 0.0, 1.0))
		var tail: Vector2 = a.lerp(b, clampf(f * 1.6 - 0.25, 0.0, 1.0))
		cv.draw_line(tail, head2, col, 3.0 if sh["missile"] else 2.0, true)
		cv.draw_circle(head2, 2.5 if sh["missile"] else 1.8, Color.WHITE)
	for bo in booms:
		var sz := 30.0 * (1.3 - float(bo["life"]))
		cv.draw_texture_rect(enc.glow_tex, Rect2(_scr(bo["p"]) - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 1, 1, clampf(float(bo["life"]) * 1.6, 0.0, 1.0)))
	# rooms: the aimed-at room first, then the systems, then the rest; a plate that would overlap is left out
	var order: Array = []
	for side in [1, 0]:
		for rn in sides[side]["rooms"]:
			var pri := 2
			if side == 1 and sides[0]["target"] == rn:
				pri = 0
			elif rn in SYS or rn == "BRIDGE" or rn == "REACTOR":
				pri = 1
			order.append([pri, side, rn])
	order.sort_custom(func(x, y): return x[0] < y[0])
	for o in order:
		var side: int = o[1]
		var rn: String = o[2]
		if one_ship >= 0 and (side != one_ship or not v3.room_seen(rn)):
			continue                              # rooms nobody has seen yet keep their names to themselves
		var r: Dictionary = sides[side]["rooms"][rn]
		var ri: Rect2i = lay[side]["rooms"][rn]
		var corners: Array = []
		for k in 4:
			var tp := Vector2(ri.position) + Vector2(ri.size) * Vector2(1.0 if k == 1 or k == 2 else 0.0, 1.0 if k >= 2 else 0.0) - Vector2(0.5, 0.5)
			corners.append(v3.world_to_screen(side, v3.w3(side, tp)))
		var poly := PackedVector2Array(corners)
		if side == 1 and sides[0]["target"] == rn:
			cv.draw_polyline(poly + PackedVector2Array([corners[0]]), Color(UI.DANGER, 0.7 + 0.3 * sin(t * 6.0)), 1.5, true)
			var cpt: Vector2 = (corners[0] + corners[2]) * 0.5
			cv.draw_arc(cpt, 8.0, 0, TAU, 20, UI.DANGER, 1.2, true)
			for dv in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				cv.draw_line(cpt + dv * 4.0, cpt + dv * 12.0, UI.DANGER, 1.0)
		elif side == 0 and sel_room == rn:
			cv.draw_polyline(poly + PackedVector2Array([corners[0]]), UI.GOLD, 1.5, true)
		# the plate hangs on the room's far wall (whichever is far for this camera turn), clear of the heads
		var rc := Vector2(ri.position) + Vector2(ri.size) * 0.5 - Vector2(0.5, 0.5)
		var mid := Vector2(INF, INF)
		for ev in [Vector2(0, -0.5), Vector2(0, 0.5), Vector2(-0.5, 0), Vector2(0.5, 0)]:
			var ep: Vector2 = v3.world_to_screen(side, v3.w3(side, rc + Vector2(ri.size) * ev) + Vector3(0, 2.7, 0))
			if ep.y < mid.y:
				mid = ep
		var nm: String = NAMES.get(rn, rn)
		if lay[side].get("kind", "") == "ship":
			nm = "%s · %s" % [ShipLayout.code(lay[side], rn), nm]     # the code on its door, and what it turned out to be
		var hp := int(r["hp"])
		var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
		var pw := 12.0 + tw + 2.0 + ROOM_HP * 4.0 + 2.0
		var pr := Rect2(mid - Vector2(pw * 0.5, 5), Vector2(pw, 10))
		if not BATTLE.grow(-1).encloses(pr):
			continue
		var clash := false
		for q in plates:
			if (q as Rect2).grow(1.0).intersects(pr):
				clash = true
				break
		if clash:
			continue
		plates.append(pr)
		var tint: Color = Color(0.35, 0.95, 0.85) if side == 0 else Color(1.0, 0.45, 0.38)
		var lit: bool = not (rn in SYS and _eff(side, rn) <= 0)
		cv.draw_rect(pr, Color(0.02, 0.03, 0.05, 0.78))
		cv.draw_rect(Rect2(pr.position, Vector2(pr.size.x, 1)), Color(tint, 0.8))
		_draw_icon(rn, pr.position + Vector2(6, 5), 4.0, tint if lit else Color(0.5, 0.5, 0.55), side)
		cv.draw_string(font, pr.position + Vector2(12, 8), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM if lit else Color(0.6, 0.6, 0.65))
		var bx := pr.position.x + 12.0 + tw + 2.0
		for k in ROOM_HP:
			cv.draw_rect(Rect2(bx + k * 4.0, pr.position.y + 3.5, 3.0, 3.0), UI.LOGO if k < hp else UI.DANGER)
		if float(r["o2"]) < 98.0:
			# the air in the room as a bar under the plate: it drains through a breach or a vent
			var of := clampf(float(r["o2"]) / 100.0, 0.0, 1.0)
			cv.draw_rect(Rect2(pr.position + Vector2(0, 9), Vector2(pr.size.x, 2.5)), Color(0, 0, 0, 0.8))
			cv.draw_rect(Rect2(pr.position + Vector2(0, 9), Vector2(pr.size.x * of, 2.5)), Color(0.45, 0.8, 1.0) if of > 0.3 else UI.DANGER)
		var warn := ""
		if float(r["fire"]) > 0.0:
			warn = "FIRE"
		elif bool(r["breach"]):
			warn = "BREACH · air %d%%" % int(r["o2"])
		elif rn in SYS and _eff(side, rn) <= 0 and int(r["hp"]) <= 0:
			warn = "KNOCKED OUT"
		elif float(r["o2"]) < 40.0:
			warn = "air %d%%" % int(r["o2"])
		if warn != "":
			var wr := Rect2(pr.position + Vector2(0, 12), Vector2(font.get_string_size(warn, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x + 4, 8))
			cv.draw_rect(wr, Color(0.3, 0.02, 0.02, 0.85))
			cv.draw_string(font, wr.position + Vector2(2, 6.5), warn, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1.0, 0.75, 0.5))
			plates.append(wr)
	if drive:
		drive.draw_over(cv, font)
	if pad_used:
		cv.draw_arc(pad_cursor, 5.0, 0, TAU, 16, Color(1, 1, 1, 0.9), 1.5, true)
		cv.draw_line(pad_cursor + Vector2(-8, 0), pad_cursor + Vector2(8, 0), Color(1, 1, 1, 0.7), 1.0)
		cv.draw_line(pad_cursor + Vector2(0, -8), pad_cursor + Vector2(0, 8), Color(1, 1, 1, 0.7), 1.0)
	if box_from.x >= 0.0 and box_from.distance_to(box_to) > 5.0:
		var br := Rect2(box_from, Vector2.ZERO).expand(box_to)
		cv.draw_rect(br, Color(0.35, 1.0, 0.55, 0.12))
		cv.draw_rect(br, Color(0.35, 1.0, 0.55, 0.9), false, 1.0)

func _on_hud_draw() -> void:
	cv = hud
	if v3:
		_draw_hud3d(get_theme_default_font())
	else:
		_draw_hud(get_theme_default_font())
	cv = self

## One HUD for the 3D fight: a status strip over the view (ours left, theirs right, never overlapping),
## then under it the reactor, the crew cards and the log, each in its own box.
func _draw_hud3d(font: Font) -> void:
	var strip := Rect2(0, 20, 640, 14)
	cv.draw_rect(strip, Color(0.02, 0.03, 0.05, 0.92))
	cv.draw_line(Vector2(0, 33.5), Vector2(640, 33.5), Color(UI.GOLD, 0.35), 1.0)
	# (audit P9) the header says which fight this is: they boarded us, or we boarded them
	cv.draw_string(font, Vector2(6, 30), "DEFEND THE SHIP" if enc.last_stand else ("REPEL BOARDERS" if objective == "defend" else "BOARDING ACTION"), HORIZONTAL_ALIGNMENT_LEFT, 100, 8, UI.GOLD)
	# ours: who is standing, who is over there
	var teal := Color(0.35, 0.95, 0.85)
	var up := 0
	var over := 0
	var all := 0
	for i in _my_crew():
		all += 1
		if float(crew[i]["hp"]) > 0.0:
			up += 1
			if int(crew[i]["ship"]) == 1:
				over += 1
	cv.draw_string(font, Vector2(110, 30), "OUR CREW", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, teal)
	_bar(Rect2(150, 25, 60, 5), float(up) / maxf(1.0, float(all)), UI.LOGO)
	cv.draw_string(font, Vector2(214, 30), "%d of %d standing · %d aboard them" % [up, all, over], HORIZONTAL_ALIGNMENT_LEFT, 104, 6, UI.CREAM)
	# theirs: crew and morale (they surrender when it breaks)
	var red := Color(1.0, 0.38, 0.32)
	cv.draw_rect(Rect2(322, 21, 1, 12), Color(UI.GOLD, 0.35))
	cv.draw_string(font, Vector2(328, 30), String(c["name"]), HORIZONTAL_ALIGNMENT_LEFT, 120, 7, red)
	var total := 0
	for m in crew:
		if int(m["team"]) == 1:
			total += 1
	_bar(Rect2(452, 25, 40, 5), float(_alive(1)) / maxf(1.0, float(total)), red)
	cv.draw_string(font, Vector2(496, 30), "crew %d" % _alive(1) if one_ship < 0 else "crew ?", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
	var mk := clampf(morale / 100.0, 0.0, 1.0)
	cv.draw_string(font, Vector2(528, 30), "morale", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
	_bar(Rect2(556, 26, 40, 4), mk, UI.GOLD if mk > 0.35 else UI.DANGER)
	cv.draw_line(Vector2(556 + 40 * 0.35, 25), Vector2(556 + 40 * 0.35, 31), UI.CREAM, 1.0)
	if enc.dead:
		cv.draw_string(font, Vector2(600, 30), "DEAD", HORIZONTAL_ALIGNMENT_LEFT, 38, 6, UI.DANGER)
	# the objective, bottom left of the view: what to do and how far along it is
	var ob: Array = objective_text()
	var ow := maxf(font.get_string_size(String(ob[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x, font.get_string_size(String(ob[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x) + 12.0
	var orr := Rect2(4, BATTLE.end.y - 34, maxf(ow, 120.0), 30)
	cv.draw_rect(orr, Color(0.02, 0.03, 0.05, 0.85))
	cv.draw_rect(Rect2(orr.position, Vector2(2, orr.size.y)), UI.GOLD)
	cv.draw_string(font, orr.position + Vector2(6, 9), String(ob[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)
	_bar(Rect2(orr.position + Vector2(6, 13), Vector2(orr.size.x - 12, 4)), float(ob[1]), UI.DANGER if objective == "defend" else UI.LOGO)
	cv.draw_string(font, orr.position + Vector2(6, 26), String(ob[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
	# the controls line shows for the first seconds (and after T), then fades so it never sits on the plates
	var ha := 1.0 - smoothstep(6.0, 7.0, rt - help_t)
	if ha > 0.01 and not (drive and Pad.on()):          # (a controller has its own line at the foot of the screen)
		var help := "drag: pick squad · right-click: move / attack · T: %s · O: overview · Q/E: turn · wheel: zoom" % formation
		if drive:
			help = "W A S D: walk · hold the button in a fight: shoot · Shift: roll · R: strike · H: medkit · Tab: change person · drag: pick a squad · right-click: send"
		help = UI.words(help)
		var hw := font.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
		cv.draw_rect(Rect2(320 - hw * 0.5 - 3, BATTLE.end.y - 12, hw + 6, 9), Color(0.02, 0.03, 0.05, 0.75 * ha))
		cv.draw_string(font, Vector2(320 - hw * 0.5, BATTLE.end.y - 5), help, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(UI.PALE, 0.9 * ha))
	if paused:
		var pt := "❚❚ PAUSED — give orders"
		if drive and Pad.on():
			pt += "   (stick, A pick, B send, View: go on)"
		var pw := font.get_string_size(pt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 12
		cv.draw_rect(Rect2(320 - pw * 0.5, BATTLE.position.y + 12, pw, 13), Color(0.02, 0.03, 0.05, 0.85))
		cv.draw_string(font, Vector2(320 - pw * 0.5 + 6, BATTLE.position.y + 22), pt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.GOLD)
	# crew cards (buttons, built in _build_keys) and the log, each in its own box
	cv.draw_rect(Rect2(4, 236, 300, 46), Color(UI.INK, 0.9))
	var lb := Rect2(308, 236, 328, 46)
	cv.draw_rect(lb, Color(UI.INK, 0.9))
	var ly := 246.0
	for l in log_lines.slice(maxi(0, log_lines.size() - 3)):
		cv.draw_string(font, Vector2(312, ly), _fit(font, String(l), 320.0, 6), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
		ly += 13.0
	UI.strip().draw(cv.get_canvas_item(), Rect2(0, 284, 640, 50))
	if drive:
		drive.draw_mini(cv, font)

func _bar(r: Rect2, f: float, col: Color) -> void:
	cv.draw_rect(r, Color(0, 0, 0, 0.7))
	cv.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(f, 0.0, 1.0), r.size.y)), col)

## shorten a line with an ellipsis so it fits a width
func _fit(font: Font, txt: String, w: float, size: int) -> String:
	if font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= w:
		return txt
	var lo := 0
	var hi := txt.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if font.get_string_size(txt.substr(0, mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= w:
			lo = mid
		else:
			hi = mid - 1
	return txt.substr(0, lo) + "…"

func _draw_ship(side: int, font: Font) -> void:
	var L: Dictionary = lay[side]
	var T: float = L["T"]
	var deck := _deck_rect(side)
	var tex: Texture2D = my_tex if side == 0 else their_tex
	var len := deck.size.x * 1.22
	var wid := deck.size.y * 1.5
	# shield bubble
	var smax := _shield_max(side)
	if float(sides[side]["shield"]) > 0.5:
		var a := 0.2 + 0.4 * float(sides[side]["shield"]) / maxf(smax, 1.0)
		var rx := len * 0.58
		var ry := minf(wid * 0.6, 92.0 if side == 0 else 96.0)
		var pts := PackedVector2Array()
		for k in 49:
			var an := TAU * k / 48.0
			pts.append(deck.get_center() + Vector2(cos(an) * rx, sin(an) * ry))
		cv.draw_colored_polygon(pts, Color(0.35, 0.65, 1.0, a * 0.25))
		cv.draw_polyline(pts, Color(0.5, 0.8, 1.0, a * (0.8 + 0.2 * sin(t * 5.0))), 1.5, true)
	# painted hull, nose towards the other ship
	if tilt > 0.01:
		cv.draw_set_transform(deck.get_center() - _up(9.0 * tilt), PI / 2.0 if side == 0 else -PI / 2.0, Vector2.ONE)
		cv.draw_texture_rect(tex, Rect2(-wid * 0.5, -len * 0.5, wid, len), false, Color(0.25, 0.25, 0.3, 0.9))
	cv.draw_set_transform(deck.get_center(), PI / 2.0 if side == 0 else -PI / 2.0, Vector2.ONE)
	cv.draw_texture_rect(tex, Rect2(-wid * 0.5, -len * 0.5, wid, len), false, Color(0.78, 0.78, 0.84))
	if side == 0:
		ShipParts.draw(cv, GameState.ship.modules, GameState.ship.module_table, wid, len, t)
	cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# cutaway: dark plating under every room and corridor
	var pieces: Array = []
	for rn in L["rooms"]:
		pieces.append(L["rooms"][rn])
	pieces.append_array(L["halls"])
	for r in pieces:
		cv.draw_rect(Rect2(L["o"] + Vector2(r.position) * T, Vector2(r.size) * T).grow(T * 0.2), WALL)
	# floor tiles: air tints them pink as it runs out; fire flickers
	for tl in L["walk"]:
		var rn: String = L["walk"][tl]
		var tr := Rect2(L["o"] + Vector2(tl) * T, Vector2(T, T))
		var col := HALL_FLOOR
		if rn != "HALL":
			var r: Dictionary = sides[side]["rooms"][rn]
			col = FLOOR.lerp(Color(0.78, 0.36, 0.42), clampf((85.0 - float(r["o2"])) / 85.0, 0.0, 1.0))
			if r["vent"]:
				col = col.darkened(0.25)
		RoomProps.floor_tile(cv, tr, col, rn == "HALL", tl.x * 7 + tl.y * 3)
	# lamps, machines and furniture, then the room's status on top
	for rn in sides[side]["rooms"]:
		var rr: Rect2 = sides[side]["rooms"][rn]["rect"]
		var lit := 1.0
		if rn in SYS and _eff(side, rn) <= 0:
			lit = 0.35
		RoomProps.light(cv, rr, Color(1.0, 0.95, 0.85), lit, enc.glow_tex)
		RoomProps.draw(cv, rn, rr, T, 1.0 if side == 0 else -1.0, t, lit, int(sides[side]["rooms"][rn]["hp"]))
		if lit < 0.5:
			cv.draw_rect(rr, Color(0, 0, 0.02, 0.3))
	for rn in sides[side]["rooms"]:
		_draw_room(side, rn, font)
	# walls and doors on every tile edge between two different spaces
	for tl in L["walk"]:
		for dv in DIRS:
			var n: Vector2i = tl + dv
			var other: String = L["walk"].get(n, "")
			if other == L["walk"][tl]:
				continue
			var door := _door_at(side, tl, n)
			if other != "" and (dv.x < 0 or dv.y < 0):
				continue                            # inner edges drawn once
			var p0: Vector2
			var p1: Vector2
			var o: Vector2 = L["o"]
			if dv.x != 0:
				var x: float = o.x + (tl.x + (1 if dv.x > 0 else 0)) * T
				p0 = Vector2(x, o.y + tl.y * T)
				p1 = Vector2(x, o.y + (tl.y + 1) * T)
			else:
				var y: float = o.y + (tl.y + (1 if dv.y > 0 else 0)) * T
				p0 = Vector2(o.x + tl.x * T, y)
				p1 = Vector2(o.x + (tl.x + 1) * T, y)
			if door:
				var open := _door_open(side, tl, n)
				var mid := (p0 + p1) * 0.5
				var gap := 0.42 if open else 0.06
				cv.draw_line(p0, p0.lerp(p1, 0.12), WALL, 3.0)
				cv.draw_line(p1, p1.lerp(p0, 0.12), WALL, 3.0)
				cv.draw_line(p0.lerp(p1, 0.12), mid.lerp(p0, gap), DOOR, 2.5)
				cv.draw_line(p1.lerp(p0, 0.12), mid.lerp(p1, gap), DOOR, 2.5)
			else:
				cv.draw_line(p0, p1, WALL, 3.0 if other == "" else 2.5)
				if tilt > 0.01:                     # 3/4 view: walls stand up towards the camera
					var up := _up(T * 0.55 * tilt)
					if dv.y != 0:
						cv.draw_colored_polygon(PackedVector2Array([p0, p1, p1 + up, p0 + up]), Color(0.36, 0.4, 0.46) if dv.y > 0 else Color(0.28, 0.31, 0.36))
						for k in 3:                 # panel seams on the wall face
							var sx := p0.lerp(p1, (k + 0.5) / 3.0)
							cv.draw_line(sx, sx + up, Color(0, 0, 0, 0.25), 1.0)
						cv.draw_line(p0 + up, p1 + up, Color(0.78, 0.82, 0.88), 2.0)
					else:
						var top := minf(p0.y, p1.y) + up.y
						cv.draw_rect(Rect2(Vector2(p0.x - 1.5, top), Vector2(3.0, maxf(p0.y, p1.y) - top)), Color(0.3, 0.33, 0.38))
						cv.draw_line(p0 + up, p1 + up, Color(0.78, 0.82, 0.88), 2.0)

func _door_at(side: int, a: Vector2i, b: Vector2i) -> bool:
	for dr in lay[side]["doors"]:
		if (dr[0] == a and dr[1] == b) or (dr[0] == b and dr[1] == a):
			return true
	return false

func _door_open(side: int, a: Vector2i, b: Vector2i) -> bool:
	var mid := (Vector2(a) + Vector2(b)) * 0.5
	for m in crew:
		if m["hp"] > 0.0 and int(m["ship"]) == side and float(m["fly"]) <= 0.0 and Vector2(m["pos"]).distance_to(mid) < 0.9:
			return true
	return false

func _draw_room(side: int, rn: String, font: Font) -> void:
	var L: Dictionary = lay[side]
	var T: float = L["T"]
	var r: Dictionary = sides[side]["rooms"][rn]
	var rr: Rect2 = r["rect"]
	var hp := int(r["hp"])
	var icol := UI.LOGO if hp == ROOM_HP else (UI.GOLD if hp > 0 else UI.DANGER)
	# system mark painted on the floor
	if not rn in ["BRIDGE", "WEAPONS", "SHIELDS", "O2", "ENGINES", "REACTOR", "LAB", "QUARTERS", "MEDBAY", "COMMS", "BAY"]:
		_draw_icon(rn, rr.get_center(), T * 0.42, Color(icol, 0.55), side)
	if rn == "BAY":
		_draw_bay(rr, T)
	# console against the wall
	var con: Vector2i = L["console"][rn]
	var cd: Vector2i = L["cdir"][rn]
	var cc := _px(side, Vector2(con)) + Vector2(cd) * T * 0.36
	var cs := Vector2(T * 0.7, T * 0.22) if cd.y != 0 else Vector2(T * 0.22, T * 0.7)
	cv.draw_rect(Rect2(cc - cs * 0.5, cs), Color(0.12, 0.14, 0.17))
	var glow := Color(0.4, 0.95, 0.9) if hp > 0 else Color(0.9, 0.2, 0.2)
	glow.a = 0.7 + 0.3 * sin(t * 3.0 + rr.position.x)
	cv.draw_rect(Rect2(cc - cs * 0.35, cs * 0.7), glow)
	# damage: red hatching, one band per broken part
	if hp < ROOM_HP:
		var a := 0.18 + 0.12 * (ROOM_HP - hp)
		var stepv := T * 0.5
		var x := -rr.size.y
		while x < rr.size.x:
			var p0 := rr.position + Vector2(maxf(x, 0.0), maxf(-x, 0.0))
			var len := minf(rr.size.x - maxf(x, 0.0), rr.size.y - maxf(-x, 0.0))
			cv.draw_line(p0, p0 + Vector2(len, len), Color(0.95, 0.2, 0.15, a), 2.0)
			x += stepv
	# vent: air streaming out to space
	if r["vent"]:
		for k in 6:
			var fx := fmod(t * 1.6 + k * 0.37, 1.0)
			var px := rr.position + Vector2(fmod(k * 0.53, 1.0) * rr.size.x, fx * rr.size.y)
			cv.draw_line(px, px + Vector2(0, 6), Color(0.85, 0.95, 1.0, 0.5 * (1.0 - fx)), 1.0)
	# breach: a hole in the floor plating
	if r["breach"]:
		var hc := _px(side, Vector2(r["hole"]))
		cv.draw_circle(hc, T * 0.28, Color(0.0, 0.0, 0.02))
		for k in 6:
			var an := k * TAU / 6.0 + 0.4
			cv.draw_line(hc + Vector2(cos(an), sin(an)) * T * 0.25, hc + Vector2(cos(an), sin(an)) * T * 0.45, Color(0.1, 0.1, 0.12), 1.0)
		cv.draw_arc(hc, T * 0.3, 0, TAU, 14, Color(UI.DANGER, 0.6 + 0.4 * sin(t * 8.0)), 1.0)
	# fire: flames on some tiles, more as it grows
	var f := float(r["fire"])
	if f > 0.0:
		var tl: Array = L["tiles"][rn]
		var n := int(ceil(f * tl.size()))
		cv.draw_rect(rr, Color(0.1, 0.05, 0.0, 0.25 * f))
		for k in n:
			var c0 := _px(side, Vector2(tl[(k * 3) % tl.size()]))
			for j in 3:
				var fl := sin(t * 13.0 + k * 2.1 + j * 1.7)
				var bx := c0 + Vector2((j - 1) * T * 0.22, T * 0.25)
				var h := T * (0.45 + 0.15 * fl) * (0.6 + 0.4 * f)
				cv.draw_colored_polygon(PackedVector2Array([bx + Vector2(-T * 0.14, 0), bx + Vector2(T * 0.14, 0), bx + Vector2(fl * 2.0, -h)]),
					Color(1.0, 0.45 + 0.15 * fl, 0.08, 0.9))
				cv.draw_colored_polygon(PackedVector2Array([bx + Vector2(-T * 0.07, 0), bx + Vector2(T * 0.07, 0), bx + Vector2(fl, -h * 0.55)]),
					Color(1.0, 0.9, 0.4, 0.9))
	# selection / target marks
	if side == 1 and sides[0]["target"] == rn:
		cv.draw_rect(rr.grow(1.0), Color(UI.DANGER, 0.7 + 0.3 * sin(t * 6.0)), false, 1.5)
		var cpt := rr.get_center()
		cv.draw_arc(cpt, T * 0.55, 0, TAU, 20, UI.DANGER, 1.2, true)
		cv.draw_line(cpt - Vector2(T * 0.8, 0), cpt - Vector2(T * 0.3, 0), UI.DANGER, 1.0)
		cv.draw_line(cpt + Vector2(T * 0.3, 0), cpt + Vector2(T * 0.8, 0), UI.DANGER, 1.0)
		cv.draw_line(cpt - Vector2(0, T * 0.8), cpt - Vector2(0, T * 0.3), UI.DANGER, 1.0)
		cv.draw_line(cpt + Vector2(0, T * 0.3), cpt + Vector2(0, T * 0.8), UI.DANGER, 1.0)
	elif side == 0 and sel_room == rn:
		cv.draw_rect(rr.grow(1.0), UI.GOLD, false, 1.5)
	# name, air and working parts
	var nm: String = NAMES.get(rn, rn) if side == 0 else rn
	cv.draw_string(font, rr.position + Vector2(2, 7), nm if rr.size.x >= 44.0 else SHORT.get(rn, rn.substr(0, 3)), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(UI.CREAM, 0.9))
	if float(r["o2"]) < 75.0:
		cv.draw_string(font, rr.position + Vector2(2, rr.size.y - 2), "air %d%%" % int(r["o2"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 6,
			UI.DANGER if float(r["o2"]) < 30.0 else Color(UI.PALE, 0.9))
	for k in ROOM_HP:
		cv.draw_rect(Rect2(rr.end.x - 5.0 - k * 5.0, rr.position.y + 2.0, 3.5, 3.5), UI.LOGO if k < hp else UI.DANGER)

func _draw_bay(rr: Rect2, T: float) -> void:
	# hazard stripes on the front ramp, the lander parked inside, crates for the cargo
	var ramp := Rect2(rr.end.x - T * 0.35, rr.position.y + T * 0.5, T * 0.3, rr.size.y - T)
	cv.draw_rect(ramp, Color(0.15, 0.15, 0.15))
	var y := ramp.position.y
	while y < ramp.end.y:
		cv.draw_line(Vector2(ramp.position.x, y), Vector2(ramp.end.x, y + T * 0.2), Color(0.95, 0.8, 0.2, 0.8), 1.5)
		y += T * 0.35
	var lc := rr.position + Vector2(rr.size.x * 0.58, rr.size.y * 0.38)
	cv.draw_circle(lc + Vector2(1, 2), T * 0.75, Color(0, 0, 0, 0.35))
	for k in 4:
		var an := PI / 4.0 + k * PI / 2.0
		cv.draw_line(lc, lc + Vector2(cos(an), sin(an)) * T * 0.95, Color(0.55, 0.57, 0.6), 2.0)
		cv.draw_circle(lc + Vector2(cos(an), sin(an)) * T * 0.95, T * 0.12, Color(0.3, 0.32, 0.35))
	cv.draw_circle(lc, T * 0.62, Color(0.78, 0.8, 0.82))
	cv.draw_circle(lc, T * 0.42, Color(0.62, 0.65, 0.7))
	cv.draw_circle(lc + Vector2(T * 0.15, -T * 0.1), T * 0.2, Color(0.35, 0.6, 0.85))
	var tonnes := 0.0
	for cg in GameState.ship.cargo:
		tonnes += float(cg.get("tonnes", 0.0))
	var n := clampi(int(ceil(tonnes / 2.0)), 0, 6)
	for k in n:
		var cp := rr.position + Vector2(T * (0.2 + (k % 3) * 0.55), rr.size.y - T * (0.75 + (k / 3) * 0.55))
		cv.draw_rect(Rect2(cp, Vector2(T * 0.48, T * 0.48)), Color(0.55, 0.42, 0.25))
		cv.draw_rect(Rect2(cp, Vector2(T * 0.48, T * 0.48)), Color(0.3, 0.22, 0.12), false, 1.0)
		cv.draw_line(cp, cp + Vector2(T * 0.48, T * 0.48), Color(0.3, 0.22, 0.12), 1.0)

func _draw_icon(rn: String, p: Vector2, s: float, col: Color, side: int) -> void:
	var fw := Vector2(1 if side == 0 else -1, 0)
	match rn:
		"BRIDGE":
			cv.draw_polyline(PackedVector2Array([p - fw * s * 0.6 + Vector2(0, -s * 0.8), p + fw * s * 0.6, p - fw * s * 0.6 + Vector2(0, s * 0.8)]), col, 2.0)
		"WEAPONS":
			cv.draw_arc(p, s * 0.6, 0, TAU, 16, col, 1.5)
			for dv in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				cv.draw_line(p + dv * s * 0.3, p + dv * s * 0.95, col, 1.5)
		"SHIELDS":
			cv.draw_arc(p + Vector2(0, s * 0.4), s * 0.8, PI, TAU, 14, col, 2.0)
			cv.draw_arc(p + Vector2(0, s * 0.4), s * 0.45, PI, TAU, 10, col, 1.5)
		"O2":
			cv.draw_arc(p + Vector2(-s * 0.3, s * 0.2), s * 0.38, 0, TAU, 12, col, 1.5)
			cv.draw_arc(p + Vector2(s * 0.35, -s * 0.3), s * 0.28, 0, TAU, 10, col, 1.5)
			cv.draw_arc(p + Vector2(s * 0.3, s * 0.45), s * 0.16, 0, TAU, 8, col, 1.2)
		"ENGINES":
			for k in 2:
				var b := p - fw * s * (0.2 + 0.5 * k)
				cv.draw_polyline(PackedVector2Array([b + fw * s * 0.4 + Vector2(0, -s * 0.6), b, b + fw * s * 0.4 + Vector2(0, s * 0.6)]), col, 2.0)
		"MEDBAY":
			cv.draw_rect(Rect2(p - Vector2(s * 0.2, s * 0.65), Vector2(s * 0.4, s * 1.3)), col)
			cv.draw_rect(Rect2(p - Vector2(s * 0.65, s * 0.2), Vector2(s * 1.3, s * 0.4)), col)
		"LAB":
			cv.draw_polyline(PackedVector2Array([p + Vector2(-s * 0.2, -s * 0.7), p + Vector2(-s * 0.2, -s * 0.1), p + Vector2(-s * 0.6, s * 0.6),
				p + Vector2(s * 0.6, s * 0.6), p + Vector2(s * 0.2, -s * 0.1), p + Vector2(s * 0.2, -s * 0.7)]), col, 1.5)
		"COMMS":
			cv.draw_line(p + Vector2(0, s * 0.7), p + Vector2(0, -s * 0.1), col, 1.5)
			for k in 2:
				cv.draw_arc(p + Vector2(0, -s * 0.1), s * (0.35 + 0.3 * k), -PI * 0.8, -PI * 0.2, 8, col, 1.5)
		"QUARTERS":
			for k in 2:
				cv.draw_rect(Rect2(p + Vector2(-s * 0.7, -s * 0.6 + k * s * 0.7), Vector2(s * 1.4, s * 0.45)), col, false, 1.5)
		"BAY":
			pass
		"REACTOR":
			cv.draw_circle(p, s * 0.22, col)
			for k in 3:
				var an := t * 0.8 + k * TAU / 3.0
				cv.draw_arc(p, s * 0.75, an, an + 0.9, 6, col, 2.0)

func _draw_crew(i: int, font: Font) -> void:
	var m: Dictionary = crew[i]
	var side: int = m["to_ship"] if float(m["fly"]) > 0.0 else m["ship"]
	var T: float = lay[side]["T"]
	var r := T * 0.36
	var p := _crew_pos(i)
	var fw: Vector2 = Vector2(m["face"]).normalized() if Vector2(m["face"]).length() > 0.01 else Vector2.RIGHT
	var walking := float(m["move"]) > 0.0
	var act: String = m["act"]
	if act == "fight":
		p += fw * sin(t * 14.0 + i) * r * 0.45
	# side ring under the feet: green yours, red theirs
	cv.draw_circle(p + Vector2(0.8, 1.0), r * 1.15, Color(0, 0, 0, 0.35))
	cv.draw_arc(p, r * 1.2, 0, TAU, 14, Color(UI.LOGO if m["team"] == 0 else UI.DANGER, 0.8), 1.0)
	if float(m["fly"]) > 0.0:                          # crossing in a boarding pod
		cv.draw_circle(p, r * 1.6, Color(0.6, 0.65, 0.7))
		cv.draw_arc(p, r * 1.6, 0, TAU, 16, Color(0.2, 0.22, 0.25), 1.0)
		cv.draw_circle(p - Vector2(r * 1.9, 0) * (1.0 if int(m["to_ship"]) == 1 else -1.0), r * 0.6, Color(1.0, 0.7, 0.3, 0.8))
	_upright(p)
	_draw_person(p, fw, m, r, walking, t * 9.0 + i, act)
	cv.draw_set_transform_matrix(Transform2D.IDENTITY)
	if i == sel:
		cv.draw_arc(p, r * 1.7, 0, TAU, 16, UI.GOLD, 1.5, true)
	# what they are doing
	match act:
		"fight", "sabotage":
			if fmod(t * 5.0 + i * 0.7, 1.0) < 0.35:
				var sp := p + fw * r * 1.4
				for k in 4:
					var an := k * PI / 2.0 + t * 3.0
					cv.draw_line(sp, sp + Vector2(cos(an), sin(an)) * r * 0.8, Color(1, 0.95, 0.6), 1.0)
		"fix":
			if fmod(t * 4.0 + i * 0.3, 1.0) < 0.5:
				var sp := p + fw * r * 1.5
				cv.draw_circle(sp + Vector2(sin(t * 20.0), cos(t * 17.0)) * r * 0.4, 0.9, Color(1, 0.85, 0.3))
				cv.draw_circle(sp + Vector2(cos(t * 23.0), sin(t * 19.0)) * r * 0.5, 0.7, Color(1, 1, 0.7))
		"fire":
			for k in 3:
				var fx := fmod(t * 3.0 + k * 0.33, 1.0)
				var dv := fw.rotated((k - 1) * 0.35)
				cv.draw_circle(p + dv * r * (1.2 + fx * 2.2), 0.6 + fx * 1.4, Color(0.9, 0.95, 1.0, 0.8 * (1.0 - fx)))
	# health bar when hurt or picked
	if float(m["hp"]) < 99.0 or i == sel:
		var w := T * 0.8
		cv.draw_rect(Rect2(p + Vector2(-w * 0.5, -r * 2.2), Vector2(w, 2)), Color(0, 0, 0, 0.7))
		cv.draw_rect(Rect2(p + Vector2(-w * 0.5, -r * 2.2), Vector2(w * float(m["hp"]) / 100.0, 2)), UI.LOGO if m["hp"] > 40.0 else UI.DANGER)
	if i == sel:
		cv.draw_string(font, p + Vector2(-T * 0.5, r * 2.8 + 4.0), m["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.GOLD)

func _draw_person(p: Vector2, fw: Vector2, m: Dictionary, r: float, walking: bool, ph: float, act: String) -> void:
	var race: String = m["race"]
	var col: Color = m["col"]
	var sd := Vector2(-fw.y, fw.x)
	var step := sin(ph) * r * 0.5 if walking else 0.0
	if race in SPRITE_RACES and _draw_sprite(p, fw, m, r, walking, ph):
		return
	match race:
		"krellid":
			for k in 3:                             # six legs scuttling
				var b := p + fw * r * (0.5 - k * 0.55)
				var w := sin(ph + k) * r * 0.25 if walking else 0.0
				cv.draw_line(b, b + sd * r * 0.95 + fw * w, Color(0.35, 0.22, 0.08), 1.0)
				cv.draw_line(b, b - sd * r * 0.95 - fw * w, Color(0.35, 0.22, 0.08), 1.0)
			cv.draw_circle(p - fw * r * 0.7, r * 0.55, col.darkened(0.25))
			cv.draw_circle(p, r * 0.5, col)
			cv.draw_circle(p + fw * r * 0.65, r * 0.38, col.lightened(0.15))
			cv.draw_line(p + fw * r * 0.9 + sd * r * 0.15, p + fw * r * 1.3 + sd * r * 0.35, Color(0.3, 0.2, 0.05), 1.0)
			cv.draw_line(p + fw * r * 0.9 - sd * r * 0.15, p + fw * r * 1.3 - sd * r * 0.35, Color(0.3, 0.2, 0.05), 1.0)
		"sylvari":
			cv.draw_circle(p, r * 0.8, col.darkened(0.35))
			var hc := p + fw * r * 0.15
			for k in 5:
				var an := k * TAU / 5.0 + ph * 0.05
				cv.draw_circle(hc + Vector2(cos(an), sin(an)) * r * 0.42, r * 0.3, col)
			cv.draw_circle(hc, r * 0.25, Color(1.0, 0.9, 0.4))
		"vaurak":
			cv.draw_circle(p + sd * r * 0.6, r * 0.55, col.darkened(0.3))
			cv.draw_circle(p - sd * r * 0.6, r * 0.55, col.darkened(0.3))
			cv.draw_circle(p, r * 0.75, col.darkened(0.15))
			var hc := p + fw * r * 0.2
			cv.draw_circle(hc, r * 0.45, Color(0.45, 0.42, 0.4))
			cv.draw_line(hc + sd * r * 0.3, hc + sd * r * 0.75 - fw * r * 0.5, Color(0.9, 0.85, 0.7), 1.2)
			cv.draw_line(hc - sd * r * 0.3, hc - sd * r * 0.75 - fw * r * 0.5, Color(0.9, 0.85, 0.7), 1.2)
		"aethel":
			cv.draw_circle(p, r * 1.3, Color(col, 0.22 + 0.1 * sin(ph * 0.4)))
			cv.draw_circle(p, r * 0.65, col.lightened(0.3))
			cv.draw_circle(p + fw * r * 0.1, r * 0.28, Color.WHITE)
		"oort":
			cv.draw_circle(p, r * 0.85, col.darkened(0.1))
			cv.draw_circle(p + fw * r * 0.3, r * 0.4, Color(0.08, 0.12, 0.3))
			cv.draw_circle(p + fw * r * 0.4 + sd * r * 0.12, r * 0.12, Color(0.8, 0.9, 1.0))
		"pyre":
			var fl := 1.0 + 0.15 * sin(ph * 1.3)
			cv.draw_circle(p, r * 0.9 * fl, Color(1.0, 0.35, 0.05, 0.85))
			cv.draw_circle(p + fw * r * 0.1, r * 0.55 * fl, Color(1.0, 0.7, 0.2))
			cv.draw_circle(p + fw * r * 0.15, r * 0.25, Color(1.0, 1.0, 0.8))
		_:
			# a person seen from above: boots, arms, uniform with shoulder flashes, head and hair
			var skin: Color = m["skin"]
			var hair: Color = m["hair"]
			var swing := sin(ph) * r * 0.4 if walking else 0.0
			var reach := 0.0
			match act:
				"station", "fix", "fire", "heal":
					reach = r * 0.55
				"fight", "sabotage":
					reach = r * 0.8 * maxf(0.0, sin(ph * 1.6))
			if walking:
				cv.draw_circle(p + fw * step + sd * r * 0.32, r * 0.24, Color(0.12, 0.1, 0.1))
				cv.draw_circle(p - fw * step - sd * r * 0.32, r * 0.24, Color(0.12, 0.1, 0.1))
			for sg in [1.0, -1.0]:
				var hand: Vector2 = p + sd * r * 0.82 * sg + fw * (swing * sg + reach)
				cv.draw_line(p + sd * r * 0.62 * sg, hand, col.darkened(0.25), r * 0.36)
				cv.draw_circle(hand, r * 0.19, skin)
			cv.draw_circle(p + sd * r * 0.5, r * 0.4, col.darkened(0.1))
			cv.draw_circle(p - sd * r * 0.5, r * 0.4, col.darkened(0.1))
			cv.draw_circle(p, r * 0.58, col)
			cv.draw_line(p + sd * r * 0.75 - fw * r * 0.05, p + sd * r * 0.35 - fw * r * 0.05, UI.GOLD, 1.0)   # shoulder flashes
			cv.draw_line(p - sd * r * 0.75 - fw * r * 0.05, p - sd * r * 0.35 - fw * r * 0.05, UI.GOLD, 1.0)
			var hc := p + fw * r * 0.1
			cv.draw_circle(hc, r * 0.4, skin)
			match int(m["style"]):
				0: cv.draw_circle(hc - fw * r * 0.1, r * 0.34, hair)                       # short
				1:
					cv.draw_circle(hc - fw * r * 0.08, r * 0.35, hair)                      # bun
					cv.draw_circle(hc - fw * r * 0.45, r * 0.18, hair)
				2: cv.draw_circle(hc - fw * r * 0.14, r * 0.28, hair.lerp(skin, 0.5))     # shaved
				3:
					cv.draw_circle(hc - fw * r * 0.12, r * 0.4, hair)                       # long
					cv.draw_circle(hc - fw * r * 0.5, r * 0.3, hair)
			cv.draw_circle(hc + fw * r * 0.33, r * 0.08, skin.darkened(0.25))              # nose: which way they face
			# what is in their hands
			var hp_: Vector2 = p + fw * (r * 0.9 + reach * 0.5)
			match act:
				"fix":
					cv.draw_line(hp_ - sd * r * 0.3, hp_ + sd * r * 0.3 + fw * r * 0.2, Color(0.7, 0.72, 0.75), 1.5)
				"fire":
					cv.draw_rect(Rect2(hp_ - Vector2(r * 0.2, r * 0.2), Vector2(r * 0.4, r * 0.4)), Color(0.85, 0.15, 0.1))

func _draw_hud(font: Font) -> void:
	var s = GameState.ship
	# your hull bar and shields, top left
	cv.draw_string(font, Vector2(8, 14), "BOARDING ACTION" if boarding else ("LAST STAND" if enc.last_stand else "CLOSE COMBAT — locked together"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.GOLD)
	if paused:
		cv.draw_string(font, Vector2(170, 14), "❚❚ PAUSED — give orders", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.GOLD)
	var hull_f := clampf(float(s.hull) / 100.0, 0.0, 1.0)
	cv.draw_string(font, Vector2(64, 30), "HULL", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	cv.draw_rect(Rect2(86, 24, 120, 7), Color(0, 0, 0, 0.6))
	cv.draw_rect(Rect2(86, 24, 120 * hull_f, 7), UI.LOGO if hull_f > 0.4 else UI.DANGER)
	cv.draw_string(font, Vector2(212, 30), "%d%%  shields %d/%d MJ  dodge %d%%" % [int(s.hull), int(sides[0]["shield"]), int(_shield_max(0)), int(_dodge(0) * 100.0)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	cv.draw_string(font, Vector2(64, 226), "Guns %s %d%% → %s" % ["laser %d MW" % int(s.laser_mw()) if s.laser_mw() > 0.0 else "none", int(float(sides[0]["charge"]) * 100.0),
		("their " + sides[0]["target"]) if sides[0]["target"] != "" else "no target"], HORIZONTAL_ALIGNMENT_LEFT, 336, 7, UI.CREAM)
	# their name, hull and guns in the frame
	var rc: Color = RACE_COL.get(c["race"], UI.CREAM)
	cv.draw_string(font, PANEL.position + Vector2(6, 11), c["name"], HORIZONTAL_ALIGNMENT_LEFT, PANEL.size.x - 12, 8, rc)
	var th := clampf(float(enc.them["hull"]) / float(c["hull_mj"]), 0.0, 1.0)
	cv.draw_rect(Rect2(PANEL.position + Vector2(6, 15), Vector2(110, 5)), Color(0, 0, 0, 0.6))
	cv.draw_rect(Rect2(PANEL.position + Vector2(6, 15), Vector2(110 * th, 5)), UI.LOGO if th > 0.4 else UI.DANGER)
	cv.draw_string(font, PANEL.position + Vector2(120, 20), "%d/%d MJ  sh %d" % [int(maxf(0.0, float(enc.them["hull"]))), int(c["hull_mj"]), int(sides[1]["shield"])],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
	# morale bar: when it falls under the mark they surrender
	var mk := clampf(morale / 100.0, 0.0, 1.0)
	cv.draw_rect(Rect2(PANEL.position + Vector2(6, 23), Vector2(110, 4)), Color(0, 0, 0, 0.6))
	cv.draw_rect(Rect2(PANEL.position + Vector2(6, 23), Vector2(110 * mk, 4)), UI.GOLD if mk > 0.35 else UI.DANGER)
	cv.draw_line(PANEL.position + Vector2(6 + 110 * 0.35, 22), PANEL.position + Vector2(6 + 110 * 0.35, 28), UI.CREAM, 1.0)
	cv.draw_string(font, PANEL.position + Vector2(120, 28), "morale %d%%%s" % [int(morale), "  DEAD IN SPACE" if enc.dead else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.CREAM)
	cv.draw_string(font, PANEL.position + Vector2(6, PANEL.size.y - 4), "Crew %d   guns %d%% → your %s   dodge %d%%" % [_alive(1), int(float(sides[1]["charge"]) * 100.0), sides[1]["target"], int(_dodge(1) * 100.0)],
		HORIZONTAL_ALIGNMENT_LEFT, PANEL.size.x - 12, 6, UI.CREAM)
	# reactor: bars stacked under each system, − / + beside them
	cv.draw_rect(Rect2(4, 232, 190, 50), Color(UI.INK, 0.85))
	cv.draw_string(font, Vector2(8, 240), "REACTOR  %d of %d bars in use (%d MW each)" % [_used(0), _avail(0), int(MW_PER_BAR)], HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD)
	for k in SYS.size():
		var sy: String = SYS[k]
		var x := 8.0 + k * 46.0
		for b in 4:
			var on: bool = b < int(sides[0]["power"][sy])
			var works: bool = b < _eff(0, sy)
			cv.draw_rect(Rect2(x, 268.0 - b * 7.0, 22.0, 5.5), (UI.LOGO if works else UI.GOLD) if on else Color(UI.MID, 0.35))
		cv.draw_string(font, Vector2(x, 281), sy, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.PALE)
		for d in [-1, 1]:
			var br := _pbtn(k, d)
			cv.draw_rect(br, UI.DEEP)
			cv.draw_rect(br, UI.GOLD, false, 1.0)
			cv.draw_string(font, br.position + Vector2(3.0, 10), "−" if d < 0 else "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.CREAM)
	# ship's log
	cv.draw_rect(Rect2(198, 232, 438, 50), Color(UI.INK, 0.8))
	var ly := 243.0
	for l in log_lines:
		cv.draw_string(font, Vector2(204, ly), l, HORIZONTAL_ALIGNMENT_LEFT, 428, 7, UI.CREAM)
		ly += 11.0
	UI.strip().draw(cv.get_canvas_item(), Rect2(0, 284, 640, 50))

# --- demo (recorded) -------------------------------------------------------

## The HD-2D boarding demo (-- --fightdemo --closedemo --hd2ddemo): pick a squad with a box, march in
## a wedge, board them, attack, turn the camera round the diorama, zoom in and back out.
var hd_step := 0
func _demo_hd2d() -> void:
	if "--defend" in OS.get_cmdline_user_args() and hd_step >= 5 and not has_meta("repelled"):
		for e in crew:
			if int(e["team"]) == 1 and int(e["ship"]) == 0 and float(e["hp"]) > 0.0 and float(e["fly"]) <= 0.0:
				set_meta("repelled", true)
				_order_repel()                 # boarders are aboard: everyone goes for them
				break
	var beats := [1.0, 2.0, 2.8, 3.6, 6.0, 9.5, 13.0, 16.0, 19.0, 21.0, 25.0, 28.0, 34.0]
	if hd_step >= beats.size() or rt < float(beats[hd_step]):
		if hd_step == 3 and box_from.x >= 0.0:
			box_to = box_to.lerp(Vector2(get_meta("box_end", box_to)), 0.25)
		return
	var mine: Array = []
	for i in _my_crew():
		if String(crew[i]["room"]) != "BRIDGE" and float(crew[i]["hp"]) > 0.0 and int(crew[i]["ship"]) == 0:
			mine.append(i)
	match hd_step:
		0:
			_say("Their shields are down and the tube is locked on: board her.")
		1:
			_say("Drag a box round the crew you want: they become a squad.")
		2:
			var pts: Array = []
			for i in mine.slice(0, 4):
				pts.append(v3.world_to_screen(0, v3.w3(0, Vector2(crew[i]["pos"])) + Vector3(0, 0.8, 0)))
			if pts.size() > 0:
				var r := Rect2(pts[0], Vector2.ZERO)
				for q in pts:
					r = r.expand(q)
				r = r.grow(14.0)
				box_from = r.position
				box_to = r.position
				set_meta("box_end", r.end)
				set_meta("box_list", mine.slice(0, 4))
		3:
			box_from = Vector2(-1, -1)
			_set_squad(get_meta("box_list", []))
			formation = "wedge"
			_say("Squad of %d, WEDGE. Right-click a spot to march." % squad.size())
			_formation_move(_squad(), 0, lay[0]["console"][_cargo_room()])
			_build_keys()
		4:
			if "--defend" in OS.get_cmdline_user_args():
				pass
			else:
				_formation_move(_squad(), 1, lay[1]["console"]["WEAPONS"])
				_say("Right-click their WEAPONS room: the squad runs the boarding tube.")
		5:
			if "--defend" in OS.get_cmdline_user_args():
				hd_step += 1
				return
			var foe := -1
			for i in crew.size():
				if int(crew[i]["team"]) == 1 and float(crew[i]["hp"]) > 0.0 and int(crew[i]["ship"]) == 1:
					foe = i
					if String(crew[i]["room"]) == "WEAPONS":
						break
			if foe >= 0 and not _squad().is_empty():
				_attack(_squad(), foe)
		6:
			pass
		7:
			v3.turn(-1)
			_say("Q / E turn the diorama in 90° steps; every figure turns to match.")
		8:
			v3.turn(1)
		9:
			if not "--defend" in OS.get_cmdline_user_args():
				var sq2: Array = []
				for i in get_meta("box_list", []):
					if float(crew[i]["hp"]) > 0.0:
						sq2.append(i)
				if not sq2.is_empty():
					_set_squad(sq2)
					_formation_move(sq2, 1, lay[1]["console"]["BRIDGE"])
					_say("Now their BRIDGE: hold it %d s and the ship is ours." % int(HOLD_S))
		10:
			toggle_overview()
		11:
			toggle_overview()
		12:
			_say("Both crews, room by room: the camera follows the fight.")
	hd_step += 1

func _demo() -> void:
	if one_ship == 0 or objective == "defend":
		_auto_repel()                                   # defending our ship: keep going for the boarders
		if offer:
			_accept()
		return
	if t > 7.5 and not has_meta("zoomed"):
		set_meta("zoomed", true)
		set_zoom(2.6, sides[0]["rooms"]["SHIELDS"]["rect"].get_center())
	if t > 13.5 and not has_meta("unzoomed"):
		set_meta("unzoomed", true)
		set_zoom(1.0, VIEW.get_center())
	if offer:
		if not has_meta("offer_t"):
			set_meta("offer_t", rt)
		elif rt - float(get_meta("offer_t")) > 2.5:
			_accept()
		return
	match demo_step:
		0:
			if t > 1.0:
				demo_step = 1
				_click_room(1, "SHIELDS")
				_fire_missile()
		1:
			if t > 3.5:
				demo_step = 2
				_power("ENGINES", -1)
				_power("WEAPONS", 1)
				_click_room(1, "WEAPONS")
		2:
			if t > 6.0:
				demo_step = 3
				_fire_missile()
		3:
			if t > 5.0:
				demo_step = 4
				_board()
		4:
			# keep a boarding party over there until their crew is beaten
			if enc and (enc.autopilot or enc.dead) and t - float(get_meta("board_t", 0.0)) > 8.0 and _alive(1) > 0:
				set_meta("board_t", t)
				var over := 0
				for i in _my_crew():
					if crew[i]["ship"] == 1 or int(crew[i]["to_ship"]) == 1:
						over += 1
				if over < (4 if enc.dead else 2):
					_board()
			# boarders in your ship? idle defenders keep going for the nearest one; fire? vent it
			_auto_repel()
			for rn in sides[0]["rooms"]:
				var r: Dictionary = sides[0]["rooms"][rn]
				if float(r["fire"]) > 0.4 and not r["vent"] and not _manned(0, rn) and not get_meta("vented", false):
					set_meta("vented", true)
					sel_room = rn
					_vent()
					set_meta("vent_t", t)
			if get_meta("vented", false) and t - float(get_meta("vent_t", 0.0)) > 5.0 and sel_room != "" and sides[0]["rooms"][sel_room]["vent"]:
				_vent()
			if t > 14.0 and not paused and not has_meta("pause_t"):
				_toggle_pause()
				set_meta("pause_t", t)
	if paused and has_meta("pause_t") and not has_meta("unpaused"):
		if not has_meta("pause_real"):
			set_meta("pause_real", rt)
		elif rt - float(get_meta("pause_real")) > 2.0:
			set_meta("unpaused", true)
			_toggle_pause()

func smoke_test() -> void:
	_click_room(1, "WEAPONS")
	_power("SHIELDS", 1)
	_fire_missile()
	_select(_my_crew()[0])
	_click_room(0, "O2")
	_board()
	sel_room = "O2"
	_vent()
	_toggle_pause()
	_toggle_pause()
	_order_medbay()
	_order_repel()
	for k in 60:
		_process(0.1)
	# every deck plan must let crew reach every room
	for key in DECKS:
		var L := _make_deck(key, 1)
		var start: Vector2i = L["tiles"]["BRIDGE"][0]
		var seen := {start: true}
		var q := [start]
		while not q.is_empty():
			for n in L["adj"][q.pop_back()]:
				if not seen.has(n):
					seen[n] = true
					q.append(n)
		if seen.size() != L["walk"].size():
			push_error("deck %s: %d of %d tiles cannot be reached" % [key, L["walk"].size() - seen.size(), L["walk"].size()])
	print("CLOSE_COMBAT_SMOKE ok, crew walking: ", crew.filter(func(m): return float(m["move"]) > 0.0).size())
