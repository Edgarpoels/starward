extends Control

func _init() -> void:
	add_to_group("pad_menu")      # a controller steps from button to button here (autoload/Pad.gd)
## Talking to another ship. Their words come through in their own language
## until your lexicon knows them. Your Comms officer learns words every time you
## talk (faster with skill); an officer of their race understands everything.
## Some races talk in codes you crack inside the conversation.

const UI = preload("res://src/scenes/ui_kit.gd")
const CK = preload("res://src/scenes/crew_kit.gd")
const Data = preload("res://src/sim/Data.gd")
const Story = preload("res://src/sim/StoryState.gd")

const BOX := Rect2(16, 18, 608, 232)

var enc                       # the Encounter
var race := "sol"
var d: Dictionary = {}
var lines: Array = []         # [{who, text, raw}]
var asked: Array = []
var cipher: Dictionary = {}
var cipher_done := false
var portrait := 0
var buttons: VBoxContainer
var rng := RandomNumberGenerator.new()
var t := 0.0
var learned_here := 0.0        # words learned in this conversation (capped: one talk only teaches so much)

func setup(e, r: String) -> void:
	enc = e
	race = r
	rng.seed = hash(str(e.c.get("id", "")) + str(Time.get_ticks_msec()))
	portrait = absi(hash(str(e.c.get("id", "")))) % 4
	var all: Dictionary = Data.load_json("res://src/data/talk.json")
	d = all.get(race, all["sol"])

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var st = GameState.story
	if st:
		st.met[race] = true
	if d.has("cipher"):
		cipher = Story.cipher(d["cipher"], rng)
	if race == "pyre":
		_them(d["greet"], true)
		_note("They do not speak. The pulse has a rhythm: answer it in kind and they may fall silent.")
	else:
		_them(d["greet"])
	if not cipher.is_empty():
		_them(cipher["q"], true)
	_build()

func _known() -> float:
	if race in ["sol", "terran"]:
		return 1.0
	for o in GameState.ship.crew:
		if o.get("race", "terran") == race:
			return 1.0
	var st = GameState.story
	return st.understands(race) if st else 0.0

func _them(text: String, plain: bool = false) -> void:
	var shown := text if plain else Story.garble(text, race, _known(), CK.race(race if race != "sol" else "terran").get("syllables", []))
	lines.append({"who": d.get("speaker", "Them"), "text": shown, "raw": text})
	_trim()
	_learn(0.022)
	queue_redraw()

func _me(text: String) -> void:
	lines.append({"who": "You", "text": text})
	_trim()
	queue_redraw()

func _note(text: String) -> void:
	lines.append({"who": "", "text": text})
	_trim()
	queue_redraw()

func _trim() -> void:
	while lines.size() > 7:
		lines.pop_front()

func _learn(base: float) -> void:
	var st = GameState.story
	if st == null or race in ["sol", "terran", "pyre"]:
		return
	var s = GameState.ship
	var i: int = s.officer("Communications")
	var rate := 1.0
	if i >= 0:
		rate = s.learn_rate(s.crew[i].get("race", "terran"), "Communications")
	var factor: float = (0.6 + 0.2 * s.skill("Communications")) * rate
	if String(GameState.ctx.get("contact_key", "")).begins_with("call_"):
		factor *= 2.0                         # they came because we called: time to go through a list of words
	var cap: float = 0.09 * factor
	var amount: float = minf(base * factor, cap - learned_here)
	if amount <= 0.0:
		return
	var gain: float = st.learn(race, amount)
	learned_here += amount
	if gain > 0.0:
		s.xp_for("Communications", 4.0)

func _build() -> void:
	if buttons:
		buttons.queue_free()
	buttons = VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 2)
	buttons.position = Vector2(BOX.position.x + 392, BOX.position.y + 40)
	add_child(buttons)
	var st = GameState.story
	if not cipher.is_empty() and not cipher_done:
		# (audit P3) not a quiz: tune the signal on an instrument until it matches theirs
		var tb := UI.button("TUNE THE SIGNAL", _open_signal, 180)
		tb.add_theme_font_size_override("font_size", 8)
		buttons.add_child(tb)
	var shown := 0
	for tp in d.get("topics", []):
		var topic: Dictionary = tp
		if topic["id"] in asked:
			continue
		if topic.has("after") and not topic["after"] in asked:
			continue                  # a follow-up: appears once its first question has been asked
		if topic.has("needs_clue") and st and not st.has_clue(topic["needs_clue"]):
			continue
		shown += 1
		if shown > 4:                 # four questions fit; the next ones appear as these are asked
			break
		var b := UI.button(topic["ask"], func(): _ask(topic), 210)
		b.add_theme_font_size_override("font_size", 8)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		buttons.add_child(b)
	if race != "pyre":
		var tones := UI.row([
			UI.button("Friendly", func(): _tone("friendly"), 66),
			UI.button("Firm", func(): _tone("firm"), 50),
			UI.button("Threaten", func(): _tone("hostile"), 70)])
		for b in tones.get_children():
			b.add_theme_font_size_override("font_size", 8)
		buttons.add_child(tones)
	# plan §5: give a race its own relic back
	var gift_a: String = preload("res://src/sim/Diplomacy.gd").giftable(GameState.story, String(enc.c.get("race", "")))
	if gift_a != "" and not enc.hostile:
		buttons.add_child(UI.button("Return their %s (standing +30)" % gift_a.replace("_", " "), func():
			enc.gift_relic()
			_me(enc.log_lines.back())
			_build(), 210))
	var bye := UI.button("End transmission", _bye, 210)
	bye.add_theme_font_size_override("font_size", 8)
	buttons.add_child(bye)
	buttons.add_child(UI.row([UI.help(func(): TelemetryExplain.show_card("language", {"known": _known(), "race": CK.race(race).get("name", race)}))]))

func _ask(topic: Dictionary) -> void:
	var st = GameState.story
	var s = GameState.ship
	asked.append(topic["id"])
	_me(topic["ask"])
	if float(st.standing.get(race, 0.0)) < float(topic.get("min_stand", -999)) and enc.trust < 70.0:
		_them("We do not do that for strangers.")
		_build()
		return
	if topic.has("pay"):
		if s.credits < float(topic["pay"]):
			_note("You do not have %s." % TelemetryExplain.mu(float(topic["pay"])))
			asked.erase(topic["id"])
			_build()
			return
		s.credits -= float(topic["pay"])
	if topic.get("needs_cipher", false) and not cipher_done:
		_them("Answer our numbers first.")
		asked.erase(topic["id"])
		_build()
		return
	_them(topic["say"])
	var need := float(topic.get("need", 0.0))
	var got := _known() >= need
	if topic.has("clue"):
		if got:
			if st.add_clue(topic["clue"]):
				_note("★ New clue in the Captain's Log: " + str(st.clue(topic["clue"]).get("title", topic["clue"])))
		else:
			_note("You catch only part of it (you know %d%% of their words; this needs %d%%). Talk more to learn." % [int(_known() * 100.0), int(need * 100.0)])
			asked.erase(topic["id"])
	if topic.has("heal") and got:
		var before: float = s.hull
		s.hull = minf(100.0, s.hull + float(topic["heal"]))
		_note("Hull %d%% → %d%%." % [int(before), int(s.hull)])
	st.stand(race, float(topic.get("stand", 2.0)) if got else 0.5)
	enc.trust += 4.0
	_build()

const LockPanelS = preload("res://src/scenes/LockPanel.gd")
var signal_box: Control
func _open_signal() -> void:
	if signal_box or cipher.is_empty() or not cipher.has("data"):
		return
	var lp = LockPanelS.new()
	var tier: String = String(GameState.story.difficulty) if GameState.story else "core"
	lp.setup(cipher, tier)
	lp.solved.connect(func():
		await get_tree().create_timer(0.8).timeout
		_close_signal()
		_answer(int(cipher["a"])))
	lp.closed.connect(_close_signal)
	lp.position = Vector2(BOX.position.x + 90, BOX.position.y + 10)
	add_child(lp)
	signal_box = lp

func _close_signal() -> void:
	if signal_box:
		signal_box.queue_free()
		signal_box = null

func _answer(v: int) -> void:
	var st = GameState.story
	_me(str(v) + (" Hz" if race == "pyre" else ""))
	if v == int(cipher["a"]):
		cipher_done = true
		_note("✓ " + cipher["why"])
		enc.trust += 25.0
		st.stand(race, 10.0)
		_learn(0.07)
		match race:
			"pyre":
				st.add_clue("resonance")
				_note("★ The Swarm ship shudders and falls silent. New clue: the resonance counter-pulse.")
				enc.pyre_stunned()
			"krellid":
				_them("Correct count! The Hive likes a counter. Ask.")
			"aethel":
				_them("Your query is well formed. Ask.")
	else:
		_note("✗ Not that one. " + ("The pulse grows angry." if race == "pyre" else "They wait."))
		enc.trust -= 10.0
		if race == "pyre":
			_close()
			enc._go_hostile()
			return
	_build()

func _tone(tone: String) -> void:
	enc._hail(tone)
	_me(enc.log_lines.back() if enc.log_lines.size() > 0 else tone)
	if enc.hostile or enc.outcome != "":
		_close()
		return
	_build()

func _bye() -> void:
	_close()
	if enc.trust >= 50.0 and enc.outcome == "":
		enc._parted()

func _close() -> void:
	enc.talk = null
	enc._keys()
	queue_free()

func _process(delta: float) -> void:
	t += delta
	if "--fightdemo" in OS.get_cmdline_user_args() and t > 3.0:
		_close()
		return
	if "--talkdemo" in OS.get_cmdline_user_args():
		_talk_demo()
	queue_redraw()

func _talk_demo() -> void:
	var step := int(t / 2.2)
	if step == get_meta("st", -1):
		return
	set_meta("st", step)
	if step == 1 and not cipher.is_empty() and not cipher_done:
		_answer(int(cipher["a"]))
	elif step >= 2 and step < 6:
		for tp in d.get("topics", []):
			if not tp["id"] in asked:
				_ask(tp)
				break
	elif step >= 8:
		get_tree().quit()

func _draw() -> void:
	var font := get_theme_default_font()
	var col := CK.colour(race if race != "sol" else "terran")
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 334)), Color(0, 0, 0, 0.35))
	draw_rect(BOX, Color(0.02, 0.04, 0.05, 0.94))
	draw_rect(BOX, Color(col, 0.7), false, 1.5)
	# their face on the comm screen, with scan lines
	var pr := Rect2(BOX.position + Vector2(8, 8), Vector2(96, 96))
	var pid := race if race in CK.crew_races() else ("terran" if race == "sol" else race)
	CK.draw_portrait(self, pr, pid, portrait, false)
	for k in 24:
		draw_line(pr.position + Vector2(0, k * 4 + fmod(t * 12.0, 4.0)), pr.position + Vector2(96, k * 4 + fmod(t * 12.0, 4.0)), Color(0, 0, 0, 0.18))
	draw_string(font, pr.position + Vector2(0, 108), d.get("speaker", ""), HORIZONTAL_ALIGNMENT_LEFT, 120, 8, col)
	var known := _known()
	draw_string(font, pr.position + Vector2(0, 120), "Words known: %d%%" % int(known * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	draw_rect(Rect2(pr.position + Vector2(0, 124), Vector2(96, 4)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(pr.position + Vector2(0, 124), Vector2(96 * known, 4)), col)
	var st = GameState.story
	if st and race in st.standing:
		draw_string(font, pr.position + Vector2(0, 140), "Standing: %+d" % int(st.standing[race]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	draw_string(font, pr.position + Vector2(0, 152), "Trust now: %d" % int(enc.trust), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.PALE)
	# the transcript
	var x := BOX.position.x + 114
	var y := BOX.position.y + 14
	draw_string(font, Vector2(x, y), "COMMS — channel open", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)
	y += 6
	for ln in lines:
		var who: String = ln["who"]
		var c2: Color = UI.CREAM if who == "You" else (UI.PALE if who == "" else col.lightened(0.35))
		var txt: String = (who + ": " if who != "" else "") + ln["text"]
		var h := _height(font, txt, 268, 8)
		draw_multiline_string(font, Vector2(x, y + 9), txt, HORIZONTAL_ALIGNMENT_LEFT, 268, 8, 6, c2)
		y += h + 3
	draw_string(font, Vector2(BOX.position.x + 392, BOX.position.y + 30), "Ask or answer:", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.GOLD)

func _height(font: Font, txt: String, w: float, fs: int) -> float:
	return font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y

func smoke_test() -> void:
	for tp in d.get("topics", []):
		_ask(tp)
	if not cipher.is_empty():
		_answer(int(cipher["a"]))
	queue_redraw()
