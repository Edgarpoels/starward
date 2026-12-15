extends RefCounted
## The campaign: the flare wave, what you have learned, who you have met,
## each race's language, standing with every race, and which ending you reach.
## Pure rules, no SceneTree, so the tests can drive it.

const Data = preload("res://src/sim/Data.gd")

const WAVE_START_DAYS := 900.0     # days until the flare wave reaches Sol
const RACES := ["terran", "krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]

var day: float = 0.0               # ship days since the commission
var flags: Dictionary = {}         # story beats that have happened
var clues: Array = []              # clue ids found (see story.json)
var lexicon: Dictionary = {}       # race -> 0..1 of their words you understand
var standing: Dictionary = {}      # race -> -100..100
var met: Dictionary = {}           # race -> true
var flares_scanned: Array = []     # star ids whose flares Science has recorded
var samples: Array = []            # extremophile / xenobiology samples
var ending: String = ""
var data: Dictionary = {}

func _init() -> void:
	data = Data.load_json("res://src/data/story.json") if FileAccess.file_exists("res://src/data/story.json") else {}
	for r in RACES:
		lexicon[r] = 1.0 if r == "terran" else 0.0
		standing[r] = 0.0

func days_left() -> float:
	return maxf(0.0, WAVE_START_DAYS - day)

func pass_days(d: float) -> void:
	day += d

func flag(id: String) -> bool:
	return flags.has(id)

func set_flag(id: String) -> void:
	flags[id] = day

func has_clue(id: String) -> bool:
	return id in clues

func add_clue(id: String) -> bool:
	if id in clues:
		return false
	clues.append(id)
	return true

func clue(id: String) -> Dictionary:
	for c in data.get("clues", []):
		if c["id"] == id:
			return c
	return {}

# --- languages -----------------------------------------------------------------

func learn(race: String, amount: float) -> float:
	# returns how much was learned (a word list fills up, so later words come slower)
	var before := float(lexicon.get(race, 0.0))
	var after := minf(1.0, before + amount * (1.0 - before * 0.5))
	lexicon[race] = after
	return after - before

func understands(race: String) -> float:
	return float(lexicon.get(race, 0.0))

func stand(race: String, d: float) -> void:
	standing[race] = clampf(float(standing.get(race, 0.0)) + d, -100.0, 100.0)

func allied(race: String) -> bool:
	return float(standing.get(race, 0.0)) >= 60.0

# --- endings -------------------------------------------------------------------
# Four ways to stop the Kindling (see docs/story.md). Each has a checklist.

func path_progress() -> Dictionary:
	var langs := 0
	var allies := 0
	for r in ["krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]:
		if understands(r) >= 0.8:
			langs += 1
		if r != "pyre" and allied(r):
			allies += 1
	var core_clues := 0
	for c in ["wave_speed", "wave_origin", "forebears", "array_purpose", "array_fault"]:
		if has_clue(c):
			core_clues += 1
	return {
		"cure": {"flares": flares_scanned.size(), "flares_need": 8, "samples": samples.size(), "samples_need": 4, "clues": core_clues, "clues_need": 5},
		"coalition": {"languages": langs, "languages_need": 5, "allies": allies, "allies_need": 4, "clues": core_clues, "clues_need": 3},
		"monopoly": {"net_worth_need": 250000.0},
		"breakthrough": {"pyre_cipher": has_clue("resonance"), "clues": core_clues, "clues_need": 3},
	}

const SAVE_KEYS := ["day", "flags", "clues", "lexicon", "standing", "met", "flares_scanned", "samples", "ending"]

func to_dict() -> Dictionary:
	var d := {}
	for k in SAVE_KEYS:
		d[k] = get(k)
	return JSON.parse_string(JSON.stringify(d))

func from_dict(d: Dictionary) -> void:
	for k in SAVE_KEYS:
		if d.has(k):
			set(k, d[k])
