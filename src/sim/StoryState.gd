extends RefCounted
## The campaign: the flare wave, what you have learned, who you have met,
## each race's language, standing with every race, and which ending you reach.
## Pure rules, no SceneTree, so the tests can drive it.

const Data = preload("res://src/sim/Data.gd")

const WAVE_START_DAYS := 450.0     # days until the flare wave reaches Sol
# Support / Core / Stretch: the same game and the same maths, with more or less slack.
const DIFF := {
	"support": {"name": "Support", "wave_days": 560.0, "credits": 5000.0, "damage": 0.6, "sell": 1.15, "grip": 0.15, "jet": 4.0, "reward": 1.2, "boarder": 0.75, "gear_price": 0.8, "suit_air": 1.0, "foe_gear": 0,
		"text": "560 days before the wave. More money, gentler damage, grippier TV wheels, higher prices for ore."},
	"core": {"name": "Core", "wave_days": 450.0, "credits": 3000.0, "damage": 1.0, "sell": 1.0, "grip": 0.0, "jet": 0.0, "reward": 1.0, "boarder": 1.0, "gear_price": 1.0, "suit_air": 1.0, "foe_gear": 0,
		"text": "450 days before the wave. The game as designed."},
	"stretch": {"name": "Stretch", "wave_days": 380.0, "credits": 2000.0, "damage": 1.35, "sell": 0.9, "grip": 0.0, "jet": 0.0, "reward": 0.8, "boarder": 1.0, "gear_price": 1.0, "suit_air": 0.7, "foe_gear": 1,
		"text": "380 days. Less money, harder hits, lower prices: every calculation counts."},
}
const RACES := ["terran", "krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]

var day: float = 0.0               # ship days since the commission
var colonies: Array = []           # Sol's settlements (src/sim/Colonies.gd has the rules)
var difficulty := "core"
var flags: Dictionary = {}         # story beats that have happened
var clues: Array = []              # clue ids found (see story.json)
var signs: Dictionary = load("res://src/sim/SignBook.gd").fresh()     # the notebook of Forebear signs
var lexicon: Dictionary = {}       # race -> 0..1 of their words you understand
var standing: Dictionary = {}      # race -> -100..100
var met: Dictionary = {}           # race -> true
var flares_scanned: Array = []     # star ids whose flares Science has recorded
var samples: Array = []            # extremophile / xenobiology samples
var ending: String = ""
var data: Dictionary = {}
var qdata: Dictionary = {}
var mail: Array = []               # [{id, from, subject, text, day, read, quest}]
var quests: Dictionary = {}        # quest id -> {state: "active"/"done", day}
var counts: Dictionary = {}        # event -> amount (quakes, worlds scanned, tonnes mined...)
var artefacts: Array = []          # artefact ids found
var bestiary: Array = []           # creature ids scanned
var history_seen: Array = []       # history scene ids shown
var ruins: Dictionary = {}         # world id -> what the party has done there {seen, locks, traps, keys, loot}
var luck := 0                      # this career's own dice: who is about on each trip (src/sim/Traffic.gd)
var journal: Array = []            # the captain's log: [{day, text, mine}]
var archives: Dictionary = {}      # Federation archive entry id -> "full" or "part" (read without the language)

func _init() -> void:
	data = Data.load_json("res://src/data/story.json") if FileAccess.file_exists("res://src/data/story.json") else {}
	qdata = Data.load_json("res://src/data/quests.json") if FileAccess.file_exists("res://src/data/quests.json") else {}
	for r in RACES:
		lexicon[r] = 1.0 if r == "terran" else 0.0
		standing[r] = 0.0

func days_left() -> float:
	return maxf(0.0, wave_days() - day)

func wave_days() -> float:
	return float(d("wave_days"))

func d(key: String) -> Variant:
	return DIFF.get(difficulty, DIFF["core"])[key]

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
	# the Council pays for every clue, and more for each one: late discoveries fund the end game
	# (looked up by path: this script is also loaded alone by the tests, with no autoloads)
	var loop = Engine.get_main_loop()
	var gs = loop.root.get_node_or_null("GameState") if loop is SceneTree else null
	if gs != null and gs.ship != null:
		var bounty := 2000.0 * clues.size()
		gs.ship.credits += bounty
		gs.say("The Science Council pays a %d MU bounty for clue %d of 9." % [int(bounty), clues.size()])
	write_log("Clue: %s. %s" % [clue(id).get("title", id), clue(id).get("text", "")])
	var lead: String = qdata.get("clue_mail", {}).get(id, "")
	if lead != "":
		send_mail("clue_" + id, "Earth Science Council", "Clue: " + String(clue(id).get("title", id)), lead)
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
			return {"q": "The Hive clicks a number pattern: %d, %d, %d, %d … Click it back: set your fifth bar so it carries the pattern on." % seq,
				"opts": _shuffle(opts, rng), "a": ans,
				"why": "Each number is %d times the one before (a ratio of %d), so %d × %d = %d." % [r, r, seq[3], r, ans],
				"kind": "sequence", "title": "THE HIVE'S PATTERN", "hint": "Compare each number with the one before it: is it added on, or multiplied?",
				"data": {"seq": seq, "r": r, "target": ans, "min": 0, "max": ans * 2, "step": 1, "start": seq[3]}}
		"binary":
			var shown := 5 + rng.randi() % 10
			var ask := 9 + rng.randi() % 20
			while ask == shown:
				ask = 9 + rng.randi() % 20
			var opts := [ask, ask + 1, ask ^ 2, ask + 4]
			return {"q": "The Collective shows light lines: %s means %d. Light your own lines to say %d." % [_bars(shown), shown, ask],
				"opts": _shuffle(_unique(opts), rng), "a": ask,
				"why": "Lit lines are 1s and dark lines 0s, read as binary: place values 16, 8, 4, 2, 1. %s = %d." % [_bars(ask), ask],
				"kind": "binary", "title": "THE COLLECTIVE'S LINES", "hint": "Each line is worth double the one to its right: 1, 2, 4, 8, 16. Add the lit ones.",
				"data": {"target": ask}}
		"resonance":
			var pr: Array = [[3, 2], [4, 3], [5, 4]][rng.randi() % 3]
			var base: int = [200, 300, 400][rng.randi() % 3]
			var hi: int = base * pr[0] / pr[1]
			var mine: int = [240, 360, 480][rng.randi() % 3]
			var ans: int = mine * pr[0] / pr[1]
			var opts := [ans, mine + (hi - base), mine * 2, ans + 40]
			return {"q": "The Swarm pulses %d Hz, then %d Hz, over and over. Answer its rhythm: you send %d Hz, then tune your second tone." % [base, hi, mine],
				"opts": _shuffle(_unique(opts), rng), "a": ans,
				"why": "%d → %d is a ratio of %d:%d (×%.3f). Keep the ratio, not the gap: %d × %d ÷ %d = %d Hz." % [base, hi, pr[0], pr[1], float(pr[0]) / pr[1], mine, pr[0], pr[1], ans],
				"kind": "resonance", "title": "THE SWARM'S RHYTHM", "hint": "Keep their ratio (second ÷ first), not the gap between the tones.",
				"data": {"base": base, "hi": hi, "mine": mine, "target": ans, "min": mine, "max": mine * 2, "step": 10, "start": mine}}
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

const SAVE_KEYS := ["difficulty", "day", "flags", "clues", "lexicon", "standing", "met", "flares_scanned", "samples", "ending",
	"mail", "quests", "counts", "artefacts", "bestiary", "history_seen", "colonies", "ruins", "archives", "signs", "luck", "journal"]

func to_dict() -> Dictionary:
	var d := {}
	for k in SAVE_KEYS:
		d[k] = get(k)
	return JSON.parse_string(JSON.stringify(d))

func from_dict(d: Dictionary) -> void:
	for k in SAVE_KEYS:
		if d.has(k):
			set(k, d[k])
	signs = load("res://src/sim/SignBook.gd").fix(d.get("signs"))
	luck = int(luck)
	if not d.has("luck"):
		luck = absi(hash(JSON.stringify(d.get("counts", {})) + str(d.get("day", 0))))      # a career from before: its own dice from now on

const LOG_MAX := 120
func write_log(text: String, mine := false) -> void:
	journal.push_front({"day": int(day), "text": text, "mine": mine})
	if journal.size() > LOG_MAX:
		journal.resize(LOG_MAX)

# --- comms: mail, side quests and what counts towards them --------------------

func send_mail(id: String, from: String, subject: String, text: String, quest: String = "") -> void:
	for m in mail:
		if m["id"] == id:
			return
	mail.push_front({"id": id, "from": from, "subject": subject, "text": text, "day": int(day), "read": false, "quest": quest})

func unread() -> int:
	var n := 0
	for m in mail:
		if not m["read"]:
			n += 1
	return n

func side_quest(id: String) -> Dictionary:
	for q in qdata.get("side", []):
		if q["id"] == id:
			return q
	return {}

func note(event: String, amount: float = 1.0) -> void:
	counts[event] = float(counts.get(event, 0.0)) + amount

func quest_progress(q: Dictionary) -> Array:
	# [[event, have, need], ...]
	var out := []
	for ev in q["need"]:
		out.append([ev, float(counts.get(ev, 0.0)), float(q["need"][ev])])
	return out

func comms_tick(ship) -> Array:
	# send mail that is due, offer new side quests, pay for finished ones.
	# Returns messages to show the player.
	var said := []
	for dm in qdata.get("day_mail", []):
		if day >= float(dm["day"]):
			var before := mail.size()
			send_mail("day_%d" % int(dm["day"]), dm["from"], dm["subject"], dm["text"])
			if mail.size() > before and int(dm["day"]) > 1:
				said.append("New message: " + String(dm["subject"]))
	for q in qdata.get("side", []):
		if not quests.has(q["id"]) and day >= float(q["day"]):
			quests[q["id"]] = {"state": "active", "day": int(day)}
			send_mail("quest_" + q["id"], q["from"], "Job: " + String(q["title"]), "%s\n\nReward: %d MU." % [q["text"], int(q["reward"])], q["id"])
			if int(q["day"]) > 0:
				quests[q["id"]]["hail"] = true          # it comes in as a hail: answered on the bridge, or left
				said.append("Incoming hail: %s. Answer it on the BRIDGE." % String(q["from"]))
	for id in quests:
		if quests[id]["state"] != "active":
			continue
		var q := side_quest(id)
		if q.is_empty():
			continue
		var ok := true
		for p in quest_progress(q):
			if p[1] < p[2] - 0.0001:
				ok = false
		if ok:
			quests[id]["state"] = "done"
			if ship != null:
				ship.credits += float(q["reward"]) * float(d("reward"))
				ship.xp_for(String(q.get("skill", "Science")), 40.0)
			send_mail("paid_" + id, q["from"], "Paid: " + String(q["title"]), "Job done. %d MU has been paid into your account. Thank you, Captain." % int(float(q["reward"]) * float(d("reward"))))
			write_log("Job done for %s: %s." % [q["from"], q["title"]])
			said.append("Job done: %s (+%d MU)" % [q["title"], int(float(q["reward"]) * float(d("reward")))])
	said.append_array(load("res://src/sim/MainQuest.gd").tick(self))
	return said

## hails not answered yet
func hails() -> Array:
	return quests.keys().filter(func(id): return bool(quests[id].get("hail", false)) and quests[id]["state"] == "active")

func answer_hail(id: String, yes: bool) -> void:
	quests[id].erase("hail")
	if not yes:
		quests[id]["state"] = "declined"
	write_log(("Took the job from %s: %s." if yes else "Turned down %s: %s.") % [side_quest(id).get("from", ""), side_quest(id).get("title", id)])
