extends Node
## Holds the one live ShipState + GalaxyGenerator, routes scenes and saves.

const ShipStateScript = preload("res://src/sim/ShipState.gd")
const GalaxyScript = preload("res://src/sim/GalaxyGenerator.gd")
const StoryScript = preload("res://src/sim/StoryState.gd")

signal changed
signal goto_requested(scene_name: String)
signal toast(text: String)
signal history_requested(id: String)

var ship
var galaxy
var story
var ctx: Dictionary = {}   # hand-over between scenes (landing site, flight position...)

func _init() -> void:
	_add_symbol_fonts()
	new_game()
	load_settings()

# The built-in font has no arrows, subscripts, stars or ticks. On the desktop the system
# fills them in, but in the web build they show as boxes, so bundle two free fonts as backups.
func _add_symbol_fonts() -> void:
	var base: Font = ThemeDB.fallback_font
	if base == null:
		return
	var extra: Array[Font] = []
	for path in ["res://assets/fonts/NotoSansSymbols2-Regular.woff2", "res://assets/fonts/DejaVuSansMono.woff2"]:
		var f = load(path)
		if f is Font:
			extra.append(f)
	base.fallbacks = extra

# flight controls: "free" (push the way you want to go) or "rotate" (steer and thrust).
# Kept in its own small settings file, not in the save slots.
var flight_mode := "free"
# the finisher cam in close combat (push-in and slow motion on a knockdown); some players get motion sick
var finisher_cam := true
# boarding and ruins stop by themselves when an enemy is first seen or one of ours falls (U in a fight)
var auto_pause := false

func set_auto_pause(on: bool) -> void:
	auto_pause = on
	if "--smoke" in OS.get_cmdline_user_args() or "--autoplay" in OS.get_cmdline_user_args():
		return
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("fight", "auto_pause", on)
	cf.save("user://settings.cfg")

# how fast the world runs while you fight by hand (owner, 30 Dec: "just a bit slower")
const PACES := [["slow", 0.65], ["steady", 0.85], ["full", 1.0]]
var fight_pace := 0.85

func pace_name() -> String:
	for p in PACES:
		if is_equal_approx(float(p[1]), fight_pace):
			return p[0]
	return "steady"

func next_pace() -> void:
	var k := 0
	for i in PACES.size():
		if is_equal_approx(float(PACES[i][1]), fight_pace):
			k = i
	fight_pace = float(PACES[(k + 1) % PACES.size()][1])
	if "--smoke" in OS.get_cmdline_user_args() or "--autoplay" in OS.get_cmdline_user_args():
		return
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("fight", "pace", fight_pace)
	cf.save("user://settings.cfg")

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		flight_mode = String(cf.get_value("controls", "flight", "free"))
		finisher_cam = bool(cf.get_value("view", "finisher_cam", true))
		auto_pause = bool(cf.get_value("fight", "auto_pause", false))
		fight_pace = clampf(float(cf.get_value("fight", "pace", 0.85)), 0.5, 1.0)

func set_flight_mode(m: String) -> void:
	flight_mode = m
	if "--smoke" in OS.get_cmdline_user_args() or "--autoplay" in OS.get_cmdline_user_args():
		return
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("controls", "flight", m)
	cf.save("user://settings.cfg")

func set_finisher_cam(on: bool) -> void:
	finisher_cam = on
	if "--smoke" in OS.get_cmdline_user_args() or "--autoplay" in OS.get_cmdline_user_args():
		return
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("view", "finisher_cam", on)
	cf.save("user://settings.cfg")

func new_game(p_seed: int = 1991) -> void:
	ship = ShipStateScript.new()
	galaxy = GalaxyScript.new(p_seed)
	story = StoryScript.new()
	story.luck = randi() if OS.get_cmdline_user_args().is_empty() and not testing else 1
	ctx = {}

func apply_difficulty(fresh: bool) -> void:
	# the wave moves faster or slower so it reaches Sol on the chosen day
	var k: float = 450.0 / float(story.wave_days())
	galaxy.chart.wave["speed_ly_day"] = float(galaxy.chart.base_wave_speed) * k
	ship.diff_damage = float(story.d("damage"))
	ship.diff_sell = float(story.d("sell"))
	ship.diff_grip = float(story.d("grip"))
	ship.diff_jet = float(story.d("jet"))
	if fresh:
		ship.credits = float(story.d("credits"))

func set_difficulty(id: String) -> void:
	story.difficulty = id
	apply_difficulty(true)

func story_start() -> void:
	# the commission: day 0, the briefing waits at Operations
	story.set_flag("commissioned")
	basic_guns()

## The guns every ship is commissioned with (owner, 26 Dec), once per career: a class 1 laser, and a basic missile rack
## in the second hardpoint. A career saved before that gets them when it is loaded (owner, 27 Dec). Nothing fitted is
## replaced. The Federation's skiff carries no guns: the player's own ship, held for ransom, gets them instead.
func basic_guns() -> bool:
	if story.flag("basic_guns"):
		return false
	var held: bool = ship.hull_id == "skiff"
	if held and (ship.impound as Dictionary).is_empty():
		return false                                 # no ship to put them on: they are fitted once there is one
	story.set_flag("basic_guns")
	var mods: Array = ship.impound["modules"] if held else ship.modules
	var added := false
	for g in [["laser", "laser_1"], ["missile", "missile_1"]]:
		var guns: Array = mods.filter(func(id): return ship.is_weapon(String(id)))
		if guns.size() < ship.HARDPOINTS and not guns.any(func(id): return String(ship.module_table[id]["group"]) == g[0]):
			mods.append(g[1])
			added = true
			if g[0] == "missile" and not held:
				ship.missiles = ship.missile_load()
	return added

const CargoPod = preload("res://src/sim/CargoPod.gd")
const SupplyPod = preload("res://src/sim/SupplyPod.gd")
func _process(delta: float) -> void:
	for news in [CargoPod.tick(ship, story, delta), SupplyPod.tick(ship, story, delta)]:
		if news != "":
			say(news)
			notify()

func goto(scene_name: String) -> void:
	goto_requested.emit(scene_name)

func notify() -> void:
	changed.emit()

func show_history(id: String) -> void:
	if id == "":
		return
	if not id in story.history_seen:
		story.history_seen.append(id)
	history_requested.emit(id)

func say(text: String) -> void:
	toast.emit(text)

## the scene test suites set this (however they are launched), so scenes skip briefings and report panels
## and saves go to the test slot
var testing := false

## true under a test suite, or when the given command-line flag was passed
func test_mode(flag: String = "") -> bool:
	return testing or (flag != "" and flag in OS.get_cmdline_user_args())

func save_path(slot: int) -> String:
	# any demo, test or recording flag (they all start with --) uses the test slot
	if testing:
		return "user://saves/test_slot_%d.json" % slot
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			return "user://saves/test_slot_%d.json" % slot
	if false:
		return "user://saves/test_slot_%d.json" % slot      # tests never touch real saves
	return "user://saves/slot_%d.json" % slot

## `at`: where on a planet the player is (RoverSurface.trip_state), so Continue puts them back there.
## A save without it continues at the Spaceport, as before.
func save_game(slot: int = 1, at: Dictionary = {}) -> bool:
	DirAccess.make_dir_recursive_absolute("user://saves")
	var f := FileAccess.open(save_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	var d := {"version": 1, "seed": galaxy.galaxy_seed, "ship": ship.to_dict(), "story": story.to_dict()}
	if not at.is_empty():
		d["at"] = at
	f.store_string(JSON.stringify(d, "\t"))
	return true

func has_save(slot: int = 1) -> bool:
	return FileAccess.file_exists(save_path(slot))

func load_game(slot: int = 1) -> bool:
	if not has_save(slot):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path(slot)))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	new_game(int(d.get("seed", 1991)))
	ship.from_dict(d["ship"])
	if d.has("story"):
		story.from_dict(d["story"])
	apply_difficulty(false)
	if (story.flag("commissioned") or ship.trips > 0 or story.day > 0.0) and basic_guns():
		say("Port Control has fitted your ship's basic guns: a class 1 laser and a missile rack, wherever a mount was empty.")
	var at: Variant = d.get("at", {})
	if typeof(at) == TYPE_DICTIONARY and at.has("site") and String(at.get("world", "")) == String(ship.location):
		ctx = {"site": Vector2(float(at["site"][0]), float(at["site"][1])), "trip": at, "resumed": true}
	changed.emit()
	return true

## the scene a loaded game goes on in: the planet you were on, or the Spaceport
func resume_scene() -> String:
	return "RoverSurface" if ctx.get("resumed", false) else "StarportDeck"
