extends Node2D
## Animation test bench (Test 1, 17 Dec). Run:
##   godot --path . res://src/scenes/AnimTest.tscn                 (one fighter, every move)
##   godot --path . res://src/scenes/AnimTest.tscn -- --races      (six races side by side)
##   add  --quit-after-show  to close when the show ends (for recordings)
## Moves: a painted captain on bones plays the whole fight set against a sparring partner,
## with hit-stop, screen shake, muzzle flashes, tracers and sparks timed to the animation.
## Races: the same programme played by one figure of each race, so the differences in
## speed, wind-up, crouch, bounce and settle can be seen at once.

const FLOOR := 300.0
const Gear = preload("res://src/sim/Gear.gd")
var rigs := {}
var figs: Array = []          # {rig, anim, x, face, tint, weapon, label, race}
var show: Array = []          # [time, callable]
var show_t := 0.0
var shake := 0.0
var fx: Array = []            # {kind, p, q, life, max}
var caption := ""
var sub := ""
var races_mode := false
var compare_mode := false        # --mocap: hand-made clip on the left, CC0 motion capture on the right
var tiers_mode := false
## weapon tiers 1-8 (chemical, magnetic, light, microwave, plasma, particle, fusion, gravity):
## the same moves, with effects that escalate (research section 4.5)
const TIER_COL := [Color(0.75, 0.75, 0.75), Color(0.8, 0.88, 1.0), Color(1.0, 0.3, 0.25), Color(1.0, 0.7, 0.25),
	Color(0.85, 0.55, 1.0), Color(0.35, 1.0, 0.6), Color(1.0, 0.95, 0.6), Color(0.6, 0.35, 1.0)]
var quit_after := false
var font: Font

func _ready() -> void:
	font = ThemeDB.fallback_font
	var args := OS.get_cmdline_user_args()
	races_mode = "--races" in args
	tiers_mode = "--tiers" in args
	quit_after = "--quit-after-show" in args
	compare_mode = "--mocap" in args
	if compare_mode:
		_build_compare()
	elif tiers_mode:
		_build_tiers()
	elif races_mode:
		_build_races()
	else:
		_build_moves()

func _rig(key: String, h: float) -> CutoutRig:
	var k := "%s@%d" % [key, int(h)]
	if not rigs.has(k):
		rigs[k] = CutoutRig.load_for(key, h)
	return rigs[k]

func _fig(key: String, race: String, x: float, face: float, h: float, tint := Color.WHITE, seed_v := 0.0) -> Dictionary:
	var f := {"rig": _rig(key, h), "anim": FightAnim.new(race, seed_v), "x": x, "face": face, "tint": tint,
		"weapon": "", "label": "", "race": race, "goal": x, "speed": 0.0, "pts": {}, "foe": null}
	figs.append(f)
	return f

func at(t: float, c: Callable) -> void:
	show.append([t, c])

# --- one fighter, every move ---------------------------------------------------------
func _build_moves() -> void:
	var me := _fig("human_aurel_m", "human", 120.0, 1.0, 170.0)
	var foe := _fig("vaurak_m", "vaurak", 470.0, -1.0, 175.0, Color(1.0, 0.9, 0.88), 1.3)
	me["foe"] = foe
	foe["foe"] = me
	foe["anim"].play("fists")
	var T := 0.5
	at(T, func(): _cap("Idle", "breathing; the body settles on a spring"))
	T += 1.6
	at(T, func(): _cap("Walk", "the step follows the distance walked: feet never slide"); _walk(me, 250.0, 1.0))
	T += 2.6
	at(T, func(): _cap("Run", "flight phase, knee folds up behind, hips highest in the air"); me["face"] = -1.0; _walk(me, 40.0, 2.0))
	T += 1.9
	at(T, func(): _cap("Run, half speed", "contact, down, push-off, flight"); Engine.time_scale = 0.5; _walk(me, 300.0, 2.0))
	T += 2.4
	at(T, func(): Engine.time_scale = 1.0; _cap("Guard up", "lead hand forward, rear fist at the jaw, step into range"); me["anim"].play("fists"); _walk(me, float(foe["x"]) - 96.0, 1.0))
	T += 1.0
	at(T, func(): _cap("Boxing combo", "jab, cross, hook, uppercut: each starts as the last one lands"); me["anim"].play_chain(FightAnim.COMBOS["boxer"]))
	T += 2.3
	at(T, func(): _cap("Kick combo", "jab, cross, ROUNDHOUSE: chamber, turn over, extend, head goes back"); _rise(foe, "fists"); me["anim"].play("fists"))
	T += 1.3
	at(T, func(): _walk(me, float(foe["x"]) - 105.0, 1.0))
	T += 1.0
	at(T, func(): me["anim"].play_chain(FightAnim.COMBOS["kicker"]))
	T += 2.8
	at(T, func(): _cap("Get up", ""); _rise(foe, "fists"))
	T += 1.6
	at(T, func(): _cap("Spinning combo", "front kick, roundhouse, spinning back kick"); _walk(me, float(foe["x"]) - 105.0, 1.0))
	T += 0.9
	at(T, func(): me["anim"].play_chain(FightAnim.COMBOS["spinner"]))
	T += 2.8
	at(T, func(): _rise(foe, "fists"))
	T += 1.4
	at(T, func(): _cap("Clinch", "step in close: knee, elbow, uppercut"); _walk(me, float(foe["x"]) - 74.0, 1.0))
	T += 0.6
	at(T, func(): me["anim"].play_chain(FightAnim.COMBOS["clinch"]))
	T += 2.4
	at(T, func(): _cap("Sweep", ""); foe["anim"].play("fists"); me["anim"].play("sweep"))
	T += 2.0
	at(T, func(): _rise(foe, "guard"); foe["weapon"] = "baton")
	T += 1.4
	at(T, func(): _cap("Sword combo", "three flowing cuts with real weight shift (CC0 motion capture), from blade range"); me["weapon"] = "blade"; me["anim"].play("guard"); _walk(me, float(foe["x"]) - 140.0, 1.0))
	T += 0.9
	at(T, func(): foe["anim"].play("block"); me["anim"].play_chain(FightAnim.COMBOS["sword"]))
	T += 0.75
	at(T, func(): foe["anim"].play("guard"))
	T += 2.6
	at(T, func(): _cap("Rising combo", "rising cut, backhand, THRUST with a lunge"); _rise(foe, "guard"))
	T += 1.3
	at(T, func(): _walk(me, float(foe["x"]) - 110.0, 1.0))
	T += 0.8
	at(T, func(): me["anim"].play_chain(FightAnim.COMBOS["sword_rise"]))
	T += 2.4
	at(T, func(): _cap("Spin slash combo", ""); _rise(foe, "guard"))
	T += 1.3
	at(T, func(): _walk(me, float(foe["x"]) - 110.0, 1.0))
	T += 1.6
	at(T, func(): me["anim"].play_chain(FightAnim.COMBOS["sword_spin"]))
	T += 2.8
	at(T, func(): _cap("Their turn", "the Vaurak roundhouse: heavy, slow wind-up"); foe["weapon"] = ""; _rise(foe, "fists"))
	T += 1.5
	at(T, func(): me["weapon"] = ""; me["anim"].play("fists"); foe["anim"].play("roundhouse"))
	T += 1.6
	at(T, func(): _cap("Out cold, then up", ""))
	T += 1.5
	at(T, func(): _rise(me, "fists"))
	T += 1.4
	at(T, func(): _cap("Surrender", "morale breaks: down on one knee, hands up (Black Flag)"); foe["anim"].play("surrender"))
	T += 1.8
	at(T, func(): _rise(foe, "fists"))
	T += 1.0
	at(T, func(): _cap("Sidearm", "back off to shooting range, recoil, hit-stop on impact"); _walk(me, float(foe["x"]) - 250.0, 1.0))
	T += 1.5
	at(T, func(): me["weapon"] = "pistol"; me["anim"].play("aim"))
	T += 0.5
	for i in 2:
		at(T, func(): me["anim"].play("shoot"))
		T += 0.5
	at(T, func(): _cap("Rifle burst", ""); me["weapon"] = "rifle"; me["anim"].play("aim_rifle"))
	T += 0.7
	at(T, func(): me["anim"].play("burst", "aim_rifle"))
	T += 0.8
	at(T, func(): _cap("Kneeling burst", "a guarding gunner drops to one knee: a smaller target"); me["anim"].play("aim_rifle_kneel"))
	T += 0.6
	at(T, func(): me["anim"].play("burst_kneel", "aim_rifle_kneel"); foe["dying"] = true)
	T += 2.4
	at(T, func(): _cap("", ""))
	T += 0.4
	if quit_after:
		at(T, func(): get_tree().quit())

## stand up if down (and step back to the middle), else just take up the stance
func _rise(f: Dictionary, then: String) -> void:
	var A: FightAnim = f["anim"]
	if A.clip in ["out", "knockdown", "die", "getup"]:
		A.play("getup", then)
	else:
		A.play(then)
	if float(f["x"]) > 500.0:
		f["goal"] = 470.0
		f["gait"] = 1.0

func _walk(f: Dictionary, x: float, gait: float) -> void:
	f["goal"] = x
	f["gait"] = gait

func _cap(a: String, b: String) -> void:
	caption = a
	sub = b

# --- hand-made against CC0 motion capture (Quaternius), side by side -----------------------
const PAIRS := [["Idle", "idle", "idle", ""], ["Walk (in place)", "walk", "walk", ""], ["Run (in place)", "run", "run", ""],
	["Guard", "fists", "guard", ""], ["Jab", "jab", "punch", ""], ["Cross", "cross", "punch_cross", ""], ["Hook", "hook", "hook", ""],
	["Front kick", "teep", "kick_front", ""], ["Stagger", "stagger", "stagger", ""], ["Dodge", "block", "roll", ""],
	["Sword guard", "guard", "sword_guard", "blade"], ["Lunge", "thrust", "lunge", "blade"], ["Rifle", "burst", "rifle_shoot", "rifle"],
	["Sword stroke", "slash_down", "melee", "blade"], ["Sword combo", "@sword", "melee_combo", "blade"], ["Heavy sword", "chop", "melee_heavy", "blade"],
	["Block", "block", "block", "blade"], ["Pistol shot", "shoot", "shoot", "pistol"], ["Reload", "reload", "reload", "pistol"],
	["Hit to the body", "hit_body", "flinch", ""], ["Hit to the head", "hit_head", "flinch_head", ""], ["Knocked down", "knockdown", "knockdown", ""],
	["Get up", "getup", "get_up", ""], ["Throw", "throw", "throw", "grenade"], ["Crouch", "weld", "crouch", ""], ["Work a panel", "console", "interact", ""],
	["Death", "die", "die", ""]]

func _build_compare() -> void:
	var a := _fig("human_aurel_m", "human", 190.0, 1.0, 170.0)
	var b := _fig("human_aurel_m", "human", 470.0, 1.0, 170.0)
	a["label"] = "HAND-MADE (FightAnim)"
	b["label"] = "MOTION CAPTURE (Quaternius, CC0)"
	var T := 0.4
	for pr in PAIRS:
		var title: String = pr[0]
		var mine: String = pr[1]
		var mc: String = "mc_" + String(pr[2])
		var wpn: String = pr[3]
		var mlen: float = 1.6
		if FightAnim._clips().has(mc):
			mlen = clampf(float(FightAnim._clips()[mc]["keys"].back()[0]), 1.2, 4.0)
		at(T, func():
			_cap(title, "same painted rig, same timing rules; left is keyed by hand, right is converted from mocap")
			for f in [a, b]:
				f["weapon"] = wpn
				f["x"] = 190.0 if f == a else 470.0
				f["goal"] = f["x"]
				f["face"] = 1.0
			if mine == "walk" or mine == "run":
				a["anim"].play("idle")
				a["tread"] = 1.0 if mine == "walk" else 2.0
			elif mine.begins_with("@"):
				a["tread"] = 0.0
				var chn: Array = FightAnim.COMBOS["sword_hand" if mine == "@sword" else mine.substr(1)]
				a["anim"].play_chain(chn.map(func(x): return "hm_" + x if FightAnim._clips().has("hm_" + x) else x))
			else:
				a["tread"] = 0.0
				a["anim"].play("hm_" + mine if FightAnim._clips().has("hm_" + mine) else mine)
			var back := ""                         # after a blow, back into that side's guard (not idle)
			if mc in ["mc_punch", "mc_punch_cross", "mc_hook", "mc_kick_front", "mc_stagger"]:
				back = "mc_guard"
			elif wpn == "blade" and FightAnim._clips().has("mc_sword_guard"):
				back = "mc_sword_guard"
			elif wpn == "rifle" and FightAnim._clips().has("mc_rifle_aim"):
				back = "mc_rifle_aim"
			b["anim"].play(mc, back))
		T += mlen + 0.5
	at(T, func(): _cap("", ""))
	T += 0.3
	if quit_after:
		at(T, func(): get_tree().quit())

# --- six races, same programme -------------------------------------------------------
const RACE_KEYS := [["human", "human_aurel_m"], ["vaurak", "vaurak_m"], ["krellid", "krellid_m"], ["sylvari", "sylvari_f"], ["aethel", "aethel_x"], ["oort", "oort_m"]]

func _build_races() -> void:
	for i in RACE_KEYS.size():
		var col := i % 3
		var row := i / 3
		var f := _fig(RACE_KEYS[i][1], RACE_KEYS[i][0], 60.0 + col * 213.0, 1.0, 105.0, Color.WHITE, i * 1.7)
		f["row"] = row
		f["cell"] = col
		f["label"] = String(RACE_KEYS[i][0]).capitalize()
	var T := 0.5
	at(T, func(): _cap("Idle", "breathing and settling: each race on its own spring"))
	T += 2.5
	at(T, func(): _cap("Walk", "cadence and stride differ; the feet stay planted"); _all(func(f): _walk(f, f["x"] + 120.0, 1.0)))
	T += 3.4
	at(T, func(): _cap("Run", ""); _all(func(f): f["face"] = -1.0; _walk(f, f["x"] - 120.0, 2.0)))
	T += 2.6
	at(T, func(): _cap("Guard", "how low each race crouches"); _all(func(f): f["face"] = 1.0; f["anim"].play("guard")))
	T += 1.8
	at(T, func(): _cap("Blade combo", "Vaurak wind up longest; Krellid hardly at all"); _all(func(f): f["weapon"] = "blade"; f["anim"].play("swing")))
	T += 2.4
	at(T, func(): _cap("Shoot", "same gun, different recoil and settle"); _all(func(f): f["weapon"] = "pistol"; f["anim"].play("aim")))
	T += 0.8
	for i in 3:
		at(T, func(): _all(func(f): f["anim"].play("shoot")))
		T += 0.6
	at(T, func(): _cap("Signature moves", "Vaurak tail whip · Krellid flurry · Sylvari lash · Aethel blink strike · Oort slam"); _all(func(f): f["weapon"] = ""; f["anim"].play("fists")))
	T += 0.6
	at(T, func(): _all(func(f): f["anim"].play_chain(FightAnim.COMBOS.get(f["race"], FightAnim.COMBOS["kicker"]))))
	T += 2.6
	at(T, func(): _cap("Work", "at a console"); _all(func(f): f["weapon"] = ""; f["anim"].play("console")))
	T += 1.4
	at(T, func(): _cap("Work", "kneeling to weld a panel"); _all(func(f): f["anim"].play("weld")))
	T += 1.4
	at(T, func(): _cap("Work", "sweeping an extinguisher over a fire"); _all(func(f): f["anim"].play("spray")))
	T += 1.4
	at(T, func(): _cap("Hit", "flinch and stagger"); _all(func(f): f["anim"].play("stagger")))
	T += 1.6
	at(T, func(): _cap("Knocked down", ""); _all(func(f): f["anim"].play("knockdown")))
	T += 2.6
	at(T, func(): _cap("Get up", ""); _all(func(f): f["anim"].play("getup")))
	T += 2.2
	at(T, func(): _cap("", ""))
	T += 0.5
	if quit_after:
		at(T, func(): get_tree().quit())

# --- eight weapon tiers, same moves ---------------------------------------------------
func _build_tiers() -> void:
	for i in 8:
		var col := i % 4
		var row := i / 4
		var f := _fig("human_aurel_m", "human", 50.0 + col * 160.0, 1.0, 105.0, Color.WHITE, i * 1.3)
		f["row"] = row
		f["cell"] = col
		f["tier"] = i + 1
		f["weapon"] = "blade"
		var fd: Dictionary = Gear.data()["families"]["blade"]
		f["label"] = "T%d %s" % [i + 1, fd["names"][i]]
		f["note"] = Gear.TIER_NAMES[i]
		f["anim"].play("guard")
	var T := 0.6
	at(T, func(): _cap("Weapon tiers 1 to 8", "same sword combo; the effects grow with the physics of each tier"))
	T += 1.0
	at(T, func(): _all(func(f): f["anim"].play_chain(FightAnim.COMBOS["sword"])))
	T += 2.6
	at(T, func(): _cap("Spin slash combo", ""); _all(func(f): f["anim"].play_chain(FightAnim.COMBOS["sword_spin"])))
	T += 2.8
	at(T, func(): _cap("Pistols, tiers 1 to 8", "chemical round, coil slug, laser, maser, plasma, ion, fusion, gravity"); _all(func(f): f["weapon"] = "pistol"; f["label"] = "T%d %s" % [int(f["tier"]), Gear.data()["families"]["pistol"]["names"][int(f["tier"]) - 1]]; f["anim"].play("aim")))
	T += 0.8
	for k in 3:
		at(T, func(): _all(func(f): f["anim"].play("shoot")))
		T += 0.6
	at(T, func(): _cap("", ""))
	T += 0.5
	if quit_after:
		at(T, func(): get_tree().quit())

func _all(c: Callable) -> void:
	for f in figs:
		c.call(f)

# --- running the show ---------------------------------------------------------------
func _process(delta: float) -> void:
	show_t += delta
	while not show.is_empty() and show_t >= float(show[0][0]):
		var e: Array = show.pop_front()
		(e[1] as Callable).call()
	for f in figs:
		var rig: CutoutRig = f["rig"]
		var A: FightAnim = f["anim"]
		var moved := 0.0
		var dx: float = float(f["goal"]) - float(f["x"])
		if absf(dx) > 0.5:
			var gait: float = f.get("gait", 1.0)
			var prof: Dictionary = A.prof
			# speed = cadence x stride: a human walks about 1.3 body heights a second
			if not f.has("rc"):
				f["rc"] = rig.run_cycle()
			# walk: one step cycle a second (times the race's cadence); run: 1.4 cycles a second
			var sp: float = rig.cycle * float(prof["stride"]) * float(prof["walk"]) if gait < 1.5 else float(f["rc"]) * 1.4 * float(prof["run"])
			var stepx := signf(dx) * minf(absf(dx), sp * delta * (0.0 if A.hold > 0.0 else 1.0))
			f["x"] = float(f["x"]) + stepx
			moved = absf(stepx)
			f["face"] = signf(dx) if not races_mode or true else f["face"]
			A.move_to = gait
		else:
			A.move_to = 0.0
			if f.has("foe") and f["foe"] != null:
				f["face"] = signf(float(f["foe"]["x"]) - float(f["x"]))
		# pressing a combo: the attacker shuffles after a knocked-back opponent so the next blow still lands
		var press: float = float(f.get("press", 0.0))
		if press > 0.0 and A.hold <= 0.0:
			var dp := minf(press, 160.0 * delta)
			f["x"] = float(f["x"]) + dp * float(f["face"])
			f["goal"] = float(f["goal"]) + dp * float(f["face"])
			f["press"] = press - dp
		if float(f.get("tread", 0.0)) > 0.0:          # walking or running on the spot (compare mode)
			var tg: float = float(f["tread"])
			A.move_to = tg
			if not f.has("rc"):
				f["rc"] = rig.run_cycle()
			moved = (rig.cycle * float(A.prof["stride"]) * float(A.prof["walk"]) if tg < 1.5 else float(f["rc"]) * 1.4 * float(A.prof["run"])) * delta
		var evs: Array = A.step(delta, moved, rig.cycle, float(f.get("rc", rig.run_cycle())))
		# when a move that shifted the body ends (lunge, knock-back, getting up), keep the body
		# where it ended up instead of snapping back
		if A.clip != String(f.get("last_clip", "")):
			var px: float = float(f.get("last_x", 0.0))
			if absf(px) > 0.001:
				f["x"] = float(f["x"]) + px * rig.stand * rig.scale * float(f["face"])
				f["goal"] = float(f["goal"]) + px * rig.stand * rig.scale * float(f["face"])
				A.pose["x"] = 0.0
			f["last_clip"] = A.clip
		f["last_x"] = float(A.pose.get("x", 0.0))
		for ev in evs:
			_event(f, ev)
		if f.get("dying", false) and A.clip != "die" and not A.busy():
			A.play("die")
	shake = maxf(0.0, shake - delta * 2.5)
	for e in fx:
		e["life"] = float(e["life"]) - delta
	fx = fx.filter(func(e): return float(e["life"]) > 0.0)
	queue_redraw()

func _event(f: Dictionary, ev: String) -> void:
	var foe = f.get("foe", null)
	var p: Dictionary = f["pts"]
	match ev:
		"fire":
			Sound.play("gun_t%d" % clampi(int(f.get("tier", 1)), 1, 8), -6.0)
			var m: Vector2 = p.get("muzzle", Vector2(f["x"], FLOOR - 100))
			fx.append({"kind": "flash", "p": m, "life": 0.06, "max": 0.06})
			if tiers_mode:
				var tr: int = int(f["tier"])
				var end := m + Vector2(float(f["face"]) * 120.0, 0)
				fx.append({"kind": "tracer", "p": m, "q": end, "life": 0.06 + 0.02 * tr, "max": 0.06 + 0.02 * tr, "col": TIER_COL[tr - 1], "w": 1.0 + 0.5 * tr})
				_tier_hit(f, end)
			if foe != null:
				var tgt: Vector2 = foe["pts"].get("chest", Vector2(foe["x"], FLOOR - 90))
				fx.append({"kind": "tracer", "p": m, "q": tgt, "life": 0.08, "max": 0.08})
				fx.append({"kind": "sparks", "p": tgt, "life": 0.3, "max": 0.3, "dir": -signf(float(foe["face"]))})
				_hit(foe, 0.045, 0.25, "flinch" if f["weapon"] == "pistol" else "stagger")
		"hit":
			if foe == null:
				_tier_hit(f, p.get("muzzle", Vector2(f["x"], 200)) if f["weapon"] != "" else p.get("hand", Vector2(f["x"], 200)))
			if foe != null:
				# hit strength sets everything (research section 4): hit-stop 3 / 5 / 9 frames,
				# shake, knock-back and the reaction; a blocked blow gets sparks and a short stop
				var pw: int = int(FightAnim._clips()[f["anim"].clip].get("pow", 2))
				var blocked: bool = foe["anim"].clip == "block"
				var tgt2: Vector2 = foe["pts"].get("chest", Vector2(foe["x"], FLOOR - 90))
				fx.append({"kind": "sparks", "p": tgt2, "life": 0.25 + 0.08 * pw, "max": 0.25 + 0.08 * pw, "dir": -signf(float(foe["face"])), "big": pw >= 2 and not blocked})
				Sound.play("punch" if f["weapon"] == "" else "hit", -8.0 + 2.0 * pw)
				if f["weapon"] in ["blade", "baton"]:
					Sound.play("swish", -12.0)
				if blocked:
					Sound.play("clang", -10.0)
				var stop: float = [0.05, 0.085, 0.15][pw - 1]
				if blocked:
					_hit(foe, stop * 0.8, 0.1 * pw, "")
					foe["x"] = float(foe["x"]) - signf(float(foe["face"])) * -3.0
				else:
					var last: bool = f["anim"].chain.is_empty()
					var react := FightAnim.react_for(f["anim"].clip, pw, false)
					if last and react in ["hit_head", "hit_body"]:
						react = "stagger"
					_hit(foe, stop, [0.12, 0.3, 0.75][pw - 1], react)
					foe["x"] = float(foe["x"]) + signf(float(foe["x"]) - float(f["x"])) * [3.0, 7.0, 14.0][pw - 1]
					if not last:
						f["press"] = float(f.get("press", 0.0)) + [3.0, 7.0, 14.0][pw - 1]
				f["anim"].freeze(stop)
		"throw":
			f["weapon"] = ""
			if foe != null:
				var from: Vector2 = p.get("hand", Vector2(f["x"], FLOOR - 120))
				fx.append({"kind": "grenade", "p": from, "q": Vector2(foe["x"], FLOOR - 6), "life": 0.7, "max": 0.7, "foe": foe})
		"thud":
			shake = maxf(shake, 0.25)
			fx.append({"kind": "dust", "p": f["pts"].get("hip", Vector2(f["x"], FLOOR)), "life": 0.5, "max": 0.5})

func _tier_hit(f: Dictionary, at_p: Vector2) -> void:
	var tier: int = int(f.get("tier", 1))
	var pw: int = int(FightAnim._clips()[f["anim"].clip].get("pow", 2))
	fx.append({"kind": "sparks", "p": at_p, "life": 0.25 + 0.04 * tier, "max": 0.25 + 0.04 * tier, "dir": float(f["face"]), "big": tier >= 4, "col": TIER_COL[tier - 1]})
	if tier >= 6:
		fx.append({"kind": "motes", "p": at_p, "life": 0.6, "max": 0.6, "col": TIER_COL[tier - 1]})
	if tier >= 8 and pw >= 2:
		fx.append({"kind": "ring", "p": at_p, "life": 0.4, "max": 0.4, "col": TIER_COL[tier - 1]})
	f["anim"].freeze(([0.05, 0.085, 0.15][pw - 1]) + 0.012 * (tier - 1))
	shake = maxf(shake, 0.04 * tier * pw * 0.5)

func _hit(foe: Dictionary, stop: float, kick: float, react: String) -> void:
	foe["anim"].freeze(stop)
	shake = maxf(shake, kick)
	foe["flash"] = 0.1
	if react != "" and foe["anim"].clip not in ["out", "knockdown", "die"]:
		var back: String = "guard" if foe["weapon"] in ["blade", "baton", ""] else "aim"
		foe["anim"].play(react, "" if react == "knockdown" else back)

# --- drawing -----------------------------------------------------------------------
func _draw() -> void:
	var sh := Vector2(sin(show_t * 61.0), cos(show_t * 47.0)) * shake * 6.0
	draw_set_transform(sh, 0.0, Vector2.ONE)
	_backdrop()
	for e in fx:
		if e["kind"] == "grenade":
			_grenade(e)
	for f in figs:
		_draw_fig(f)
	for e in fx:
		_fx(e)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if caption != "":
		draw_rect(Rect2(0, 0, 640, 34), Color(0, 0, 0, 0.55))
		draw_string(font, Vector2(14, 16), caption.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.85, 0.4))
		draw_string(font, Vector2(14, 29), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.85, 0.9, 0.95))
	draw_string(font, Vector2(470, 352), "Starward · animation test 1", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.4))

func _backdrop() -> void:
	draw_rect(Rect2(-20, -20, 680, 400), Color(0.07, 0.08, 0.11))
	# a deck: back wall panels, a lit strip and a floor in perspective
	if races_mode or tiers_mode:
		for row in 2:
			var fy: float = 165.0 + row * 175.0
			draw_rect(Rect2(-20, fy - 128, 680, 128), Color(0.11, 0.12, 0.16))
			draw_rect(Rect2(-20, fy - 128, 680, 3), Color(0.3, 0.75, 0.9, 0.35))
			draw_rect(Rect2(-20, fy, 680, 40), Color(0.15, 0.15, 0.18))
			var nc := 4 if tiers_mode else 3
			var cw := 160.0 if tiers_mode else 213.0
			for c in nc:
				var cx := float(c) * cw
				draw_line(Vector2(cx + cw, fy - 128), Vector2(cx + cw, fy + 40), Color(0, 0, 0, 0.5), 2.0)
		return
	draw_rect(Rect2(-20, 40, 680, FLOOR - 40), Color(0.11, 0.12, 0.16))
	for i in 9:
		draw_rect(Rect2(i * 80.0 - 10.0, 70, 70, 150), Color(0.14, 0.15, 0.2))
		draw_rect(Rect2(i * 80.0 + 4.0, 90, 42, 6), Color(0.3, 0.75, 0.9, 0.25))
	draw_rect(Rect2(-20, 226, 680, 3), Color(0.95, 0.7, 0.2, 0.5))
	draw_rect(Rect2(-20, FLOOR, 680, 80), Color(0.16, 0.16, 0.19))
	for i in 17:
		var x0 := i * 48.0 - 60.0
		draw_line(Vector2(x0, FLOOR), Vector2(x0 - 40.0, 380), Color(0, 0, 0, 0.35), 1.0)

func _floor_of(f: Dictionary) -> float:
	return 165.0 + float(f.get("row", 0)) * 175.0 if (races_mode or tiers_mode) else FLOOR

func _draw_fig(f: Dictionary) -> void:
	var rig: CutoutRig = f["rig"]
	if rig == null:
		return
	var A: FightAnim = f["anim"]
	var fy := _floor_of(f)
	var x: float = f["x"]
	# soft shadow under the body: smaller when off the floor
	var lift := clampf(-float(A.pose.get("y", 0.0)) * 8.0, 0.0, 0.6)
	draw_set_transform(Vector2(x, fy + 1), 0.0, Vector2(1.0, 0.25))
	draw_circle(Vector2.ZERO, rig.scale * rig.stand * 0.22 * (1.0 - lift), Color(0, 0, 0, 0.3 * (1.0 - lift)))
	var sh := Vector2(sin(show_t * 61.0), cos(show_t * 47.0)) * shake * 6.0
	draw_set_transform(sh, 0.0, Vector2.ONE)
	var tint: Color = f["tint"]
	if float(f.get("flash", 0.0)) > 0.0:
		f["flash"] = float(f["flash"]) - get_process_delta_time()
		tint = Color(2.4, 2.4, 2.4) if float(f["flash"]) > 0.067 else Color(1.5, 1.15, 1.0)
	var tier: int = int(f.get("tier", 1))
	var glow: Color = TIER_COL[tier - 1] if tier > 1 else (Color(0.4, 0.9, 1.0) if A.race != "vaurak" else Color(1.0, 0.5, 0.2))
	var steel := Color(0.72, 0.76, 0.8).lerp(Color(0.92, 0.95, 1.0), clampf((tier - 1) / 3.0, 0.0, 1.0))
	if tier >= 5:
		steel = steel.lerp(TIER_COL[tier - 1], 0.45)              # glowing edge
	# tier 7+: an afterimage a moment behind
	if tier >= 7 and FightAnim._clips()[A.clip].has("pow"):
		var ghost: Dictionary = f.get("ghost", A.pose)
		rig.draw_pose(self, Vector2(x, fy), f["face"], ghost, Color(TIER_COL[tier - 1], 0.25), f["weapon"], steel, glow)
	f["ghost"] = A.pose.duplicate()
	rig.tier = tier
	f["pts"] = rig.draw_pose(self, Vector2(x, fy), f["face"], A.pose, tint, f["weapon"], steel, glow)
	_trail(f, A)
	draw_set_transform(sh, 0.0, Vector2.ONE)
	if tiers_mode:
		draw_string(font, Vector2(float(f["cell"]) * 160.0 + 6.0, fy - 112.0), String(f["label"]), HORIZONTAL_ALIGNMENT_LEFT, 150, 9, TIER_COL[int(f["tier"]) - 1].lightened(0.3))
		draw_string(font, Vector2(float(f["cell"]) * 160.0 + 6.0, fy - 101.0), String(f["note"]), HORIZONTAL_ALIGNMENT_LEFT, 150, 8, Color(0.85, 0.9, 0.95, 0.8))
	if compare_mode:
		draw_string(font, Vector2(float(f["x"]) - 130.0, 72.0), String(f["label"]), HORIZONTAL_ALIGNMENT_CENTER, 260, 10, Color(1.0, 0.85, 0.4))
	if races_mode:
		var note: String = FightAnim.RACE[A.race]["note"]
		draw_string(font, Vector2(float(f["cell"]) * 213.0 + 8.0, fy - 112.0), String(f["label"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.85, 0.4))
		draw_string(font, Vector2(float(f["cell"]) * 213.0 + 8.0, fy - 101.0), note.split(".")[1].strip_edges() if note.split(".").size() > 1 else "", HORIZONTAL_ALIGNMENT_LEFT, 205, 8, Color(0.85, 0.9, 0.95, 0.8))

## Swing trails (smears): the striking point's last few positions drawn as a fading fan,
## only while it moves fast. Blades draw a full fan from the hand; kicks and punches a streak.
func _trail(f: Dictionary, A: FightAnim) -> void:
	var p: Dictionary = f["pts"]
	var kind := ""
	var tip: Vector2
	var root: Vector2
	var clipd: Dictionary = FightAnim._clips()[A.clip]
	if not clipd.has("pow"):
		f["trail"] = []
		return
	if f["weapon"] in ["blade", "baton"]:
		kind = "blade"
		tip = p["muzzle"]
		root = p["hand"]
	elif A.clip in ["roundhouse", "teep", "spin_kick", "sweep", "knee"]:
		kind = "foot"
		tip = p["foot_f"]
		root = tip
	else:
		kind = "fist"
		tip = p["hand_f"] if A.clip in ["cross", "uppercut"] else p["hand"]
		root = tip
	var tier: int = int(f.get("tier", 1))
	var tr: Array = f.get("trail", [])
	tr.push_front([root, tip])
	while tr.size() > (2 + tier if tiers_mode else 7):
		tr.pop_back()
	f["trail"] = tr
	if tr.size() < 2 or A.hold > 0.0 and kind != "blade" or (tiers_mode and tier <= 2 and kind == "blade"):
		return
	var speed: float = (tr[0][1] - tr[1][1]).length()
	if speed < 4.0:
		return
	var col := Color(0.75, 0.95, 1.0) if kind == "blade" else Color(1.0, 0.95, 0.8)
	if tiers_mode and tier >= 4:
		col = TIER_COL[tier - 1]
	for i in tr.size() - 1:
		var a: Array = tr[i]
		var b: Array = tr[i + 1]
		var al := 0.55 * (1.0 - float(i) / tr.size())
		if kind == "blade":
			draw_primitive(PackedVector2Array([a[0], a[1], b[1], b[0]]), PackedColorArray([Color(col, al * 0.6), Color(col, al * 0.6), Color(col, al * 0.6), Color(col, al * 0.6)]), PackedVector2Array())
			draw_line(a[1], b[1], Color(1, 1, 1, al), 2.0)
		else:
			draw_line(a[1], b[1], Color(col, al), 6.0 * (1.0 - float(i) / tr.size()) + 1.0)

func _fx(e: Dictionary) -> void:
	var k: float = float(e["life"]) / float(e["max"])
	match e["kind"]:
		"flash":
			var p: Vector2 = e["p"]
			draw_circle(p, 9.0 * k + 3.0, Color(1.0, 0.9, 0.5, 0.85 * k))
			draw_circle(p, 4.0, Color(1, 1, 1, k))
		"tracer":
			draw_line(e["p"], e["q"], Color(e.get("col", Color(1.0, 0.95, 0.6)), k), float(e.get("w", 2.0)))
		"motes":
			var pm: Vector2 = e["p"]
			for i in 12:
				var a := i * 0.52 + float(e["max"]) * 3.0
				draw_circle(pm + Vector2(cos(a), sin(a) - 0.5) * (1.0 - k) * 30.0 * (0.5 + 0.5 * sin(i * 3.7)), 1.6, Color(e["col"], k))
		"ring":
			draw_arc(e["p"], 6.0 + (1.0 - k) * 46.0, 0.0, TAU, 40, Color(e["col"], k), 2.5, true)
		"sparks":
			var p2: Vector2 = e["p"]
			var n := 10 if e.get("big", true) else 6
			for i in n:
				var a := (i * 2.4 + float(e["max"]) * 13.0)
				var d := Vector2(cos(a) * 0.6 + float(e.get("dir", 1.0)) * 0.8, sin(a) - 0.2).normalized()
				var r := (1.0 - k) * (26.0 if e.get("big", true) else 14.0) * (0.6 + 0.4 * sin(i * 7.1))
				var sc: Color = e.get("col", Color(1.0, 0.8 - 0.4 * (1.0 - k), 0.3))
				draw_line(p2 + d * r * 0.6, p2 + d * r, Color(sc, k), 1.5)
			draw_circle(p2, 6.0 * k, Color(1, 1, 0.8, 0.7 * k))
		"dust":
			var p3: Vector2 = e["p"]
			for i in 6:
				draw_circle(p3 + Vector2((i - 2.5) * 9.0 * (1.2 - k), -4.0 - 6.0 * (1.0 - k)), 5.0 + 6.0 * (1.0 - k), Color(0.6, 0.6, 0.65, 0.3 * k))
		"boom":
			var p4: Vector2 = e["p"]
			draw_circle(p4, 50.0 * (1.0 - k) + 8.0, Color(1.0, 0.6, 0.2, 0.6 * k))
			draw_circle(p4, 26.0 * (1.0 - k) + 4.0, Color(1.0, 0.95, 0.7, 0.9 * k))

func _grenade(e: Dictionary) -> void:
	var k: float = 1.0 - float(e["life"]) / float(e["max"])
	var a: Vector2 = e["p"]
	var b: Vector2 = e["q"]
	var p := a.lerp(b, k) + Vector2(0, -120.0 * 4.0 * k * (1.0 - k))
	draw_circle(p, 3.5, Color(0.3, 0.35, 0.3))
	draw_circle(p, 1.5, Color(0.4, 1.0, 0.6))
	if float(e["life"]) <= get_process_delta_time() * 1.5 and not e.get("done", false):
		e["done"] = true
		fx.append({"kind": "boom", "p": b + Vector2(0, -10), "life": 0.5, "max": 0.5})
		Sound.play("explosion", -4.0)
		var foe: Dictionary = e["foe"]
		_hit(foe, 0.1, 0.9, "knockdown")
