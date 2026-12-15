extends RefCounted
## The campaign: the flare wave, what you have learned, who you have met,
## each race's language, standing with every race, and which ending you reach.
## Pure rules, no SceneTree, so the tests can drive it.

const Data = preload("res://src/sim/Data.gd")

const WAVE_START_DAYS := 450.0     # days until the flare wave reaches Sol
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

# Alien speech: each word is either understood (shown as English) or heard as the
# race's own syllables. Which words you know is fixed per word, so the same
# word stays known once known. Numbers are the same in every language.
static func garble(text: String, race: String, known: float, syll: Array) -> String:
	if known >= 0.999 or syll.is_empty():
		return text
	var out: PackedStringArray = []
	for w in text.split(" "):
		var core := w.strip_edges().trim_suffix(".").trim_suffix(",").trim_suffix("?").trim_suffix("!").trim_suffix(":")
		var tail := w.substr(core.length())
		if core == "" or core.is_valid_float() or core.is_valid_int():
			out.append(w)
			continue
		var h := absi(hash(race + core.to_lower())) % 1000
		if float(h) / 1000.0 < known:
			out.append(w)
			continue
		var n := maxi(1, int(ceil(core.length() / 3.0)))
		var g := ""
		for k in n:
			g += String(syll[(h + k * 7) % syll.size()])
			if k < n - 1 and (h + k) % 3 == 0:
				g += "-"
		if core[0] == core[0].to_upper() and core[0] != core[0].to_lower():
			g = g.capitalize()
		out.append(g + tail)
	return " ".join(out)

# Ciphers solved inside a conversation. Each returns {q, opts, a, why}.
static func cipher(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	match kind:
		"sequence":
			var a: int = [2, 3, 5][rng.randi() % 3]
			var r: int = [2, 3][rng.randi() % 2]
			var seq := []
			for k in 4:
				seq.append(a * int(pow(r, k)))
			var ans: int = a * int(pow(r, 4))
			var opts := [ans, seq[3] + (seq[3] - seq[2]), seq[3] * 2 + r, ans + a * r]
			return {"q": "The Hive clicks a number pattern: %d, %d, %d, %d, … What comes next?" % seq,
				"opts": _shuffle(opts, rng), "a": ans,
				"why": "Each number is %d times the one before (a ratio of %d), so %d × %d = %d." % [r, r, seq[3], r, ans]}
		"binary":
			var shown := 5 + rng.randi() % 10
			var ask := 9 + rng.randi() % 20
			while ask == shown:
				ask = 9 + rng.randi() % 20
			var opts := [ask, ask + 1, ask ^ 2, ask + 4]
			return {"q": "The Collective shows light lines: %s means %d. What does %s mean?" % [_bars(shown), shown, _bars(ask)],
				"opts": _shuffle(_unique(opts), rng), "a": ask,
				"why": "Lit lines are 1s and dark lines 0s, read as binary: place values 16, 8, 4, 2, 1. %s = %d." % [_bars(ask), ask]}
		"resonance":
			var pr: Array = [[3, 2], [4, 3], [5, 4]][rng.randi() % 3]
			var base: int = [200, 300, 400][rng.randi() % 3]
			var hi: int = base * pr[0] / pr[1]
			var mine: int = [240, 360, 480][rng.randi() % 3]
			var ans: int = mine * pr[0] / pr[1]
			var opts := [ans, mine + (hi - base), mine * 2, ans + 40]
			return {"q": "The Swarm pulses %d Hz, then %d Hz, over and over. Answer its rhythm: you send %d Hz, then …?" % [base, hi, mine],
				"opts": _shuffle(_unique(opts), rng), "a": ans,
				"why": "%d → %d is a ratio of %d:%d (×%.3f). Keep the ratio, not the gap: %d × %d ÷ %d = %d Hz." % [base, hi, pr[0], pr[1], float(pr[0]) / pr[1], mine, pr[0], pr[1], ans]}
	return {}

static func _bars(n: int) -> String:
	var s := ""
	for k in range(4, -1, -1):
		s += "▮" if (n >> k) & 1 else "▯"
	return s

static func _unique(a: Array) -> Array:
	var out := []
	for x in a:
		if not x in out:
			out.append(x)
	return out

static func _shuffle(a: Array, rng: RandomNumberGenerator) -> Array:
	var b := a.duplicate()
	for i in range(b.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = b[i]
		b[i] = b[j]
		b[j] = tmp
	return b

# --- endings -------------------------------------------------------------------
# Four ways to stop the Kindling (see docs/story.md). Each has a checklist.

var crew_races: Array = []        # races aboard (set by the game): they translate perfectly

func set_crew(crew: Array) -> void:
	crew_races = []
	for o in crew:
		crew_races.append(o.get("race", "terran"))

func path_progress() -> Dictionary:
	var langs := 0
	var allies := 0
	for r in ["krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]:
		if understands(r) >= 0.8 or r in crew_races:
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
