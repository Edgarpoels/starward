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
var rigs := {}
var figs: Array = []          # {rig, anim, x, face, tint, weapon, label, race}
var show: Array = []          # [time, callable]
var show_t := 0.0
var shake := 0.0
var fx: Array = []            # {kind, p, q, life, max}
var caption := ""
var sub := ""
var races_mode := false
var quit_after := false
var font: Font

func _ready() -> void:
	font = ThemeDB.fallback_font
	var args := OS.get_cmdline_user_args()
	races_mode = "--races" in args
	quit_after = "--quit-after-show" in args
	if races_mode:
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
	foe["anim"].play("guard")
	var T := 0.5
	at(T, func(): _cap("Idle", "breathing; the body settles on a spring"))
	T += 2.0
	at(T, func(): _cap("Walk", "steps follow the distance walked: the feet never slide"); _walk(me, 250.0, 1.0))
	T += 3.2
	at(T, func(): _cap("Run", "longer stride, both feet leave the floor"); _walk(me, 80.0, 2.0))
	T += 2.2
	at(T, func(): _walk(me, 220.0, 2.0))
	T += 2.0
	at(T, func(): _cap("Draw and aim", "sidearm"); me["weapon"] = "pistol"; me["anim"].play("aim"))
	T += 1.0
	for i in 3:
		at(T, func(): _cap("Shoot", "recoil kicks the arm up; hit-stop on impact"); me["anim"].play("shoot"))
		T += 0.55
	at(T, func(): _cap("Reload", "eyes on the gun, hands meet, click"); me["anim"].play("reload"))
	T += 1.4
	at(T, func(): _cap("Rifle", "two hands, stock to the shoulder"); me["weapon"] = "rifle"; me["anim"].play("aim_rifle"))
	T += 0.9
	at(T, func(): _cap("Burst fire", "three rounds; the target staggers"); me["anim"].play("burst"))
	T += 1.4
	at(T, func(): _cap("Close in", "blade drawn"); me["weapon"] = "blade"; me["anim"].play("guard"); _walk(me, 340.0, 1.0))
	T += 1.6
	at(T, func(): _cap("Blade combo", "wind-up, fast strike, follow-through; the partner blocks"); foe["anim"].play("block"); me["anim"].play("swing"))
	T += 1.5
	at(T, func(): _cap("Blade combo", "this time it lands: knocked down"); foe["anim"].play("guard"); me["anim"].play("swing"))
	T += 1.6
	at(T, func(): _cap("Out cold", "lying still, breathing"))
	T += 1.6
	at(T, func(): _cap("Get up", "roll, sit, crouch, guard"); foe["anim"].play("getup"))
	T += 1.6
	at(T, func(): _cap("Hand to hand", "jab, cross"); me["weapon"] = ""; me["anim"].play("punch"))
	T += 1.1
	at(T, func(): _cap("Kick", "push them back"); me["anim"].play("kick"))
	T += 1.0
	at(T, func(): _cap("Their turn", "the Vaurak swings: a heavy, slow wind-up"); foe["weapon"] = "baton"; foe["anim"].play("swing"))
	T += 0.25
	at(T, func(): me["anim"].play("block"))
	T += 1.6
	at(T, func(): _cap("Grenade", "wind-up, throw, blast"); _walk(me, 230.0, 1.0); me["anim"].play("guard"))
	T += 1.3
	at(T, func(): me["weapon"] = "grenade"; me["anim"].play("throw"))
	T += 2.4
	at(T, func(): _cap("Get up again", ""); foe["anim"].play("getup"))
	T += 1.6
	at(T, func(): _cap("Hit and knocked down", "the captain this time"); foe["weapon"] = "pistol"; foe["anim"].play("aim"))
	T += 0.6
	at(T, func(): foe["anim"].play("shoot"))
	T += 0.5
	at(T, func(): foe["anim"].play("shoot"))
	T += 1.0
	at(T, func(): _cap("Defeated", "an enemy can go down for good"); me["weapon"] = "pistol"; me["anim"].play("getup", "aim"))
	T += 1.6
	at(T, func(): me["anim"].play("shoot"))
	T += 0.4
	at(T, func(): me["anim"].play("shoot"); foe["dying"] = true)
	T += 2.6
	at(T, func(): _cap("", ""))
	T += 0.5
	if quit_after:
		at(T, func(): get_tree().quit())

func _walk(f: Dictionary, x: float, gait: float) -> void:
	f["goal"] = x
	f["gait"] = gait

func _cap(a: String, b: String) -> void:
	caption = a
	sub = b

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
	at(T, func(): _cap("Punches", ""); _all(func(f): f["weapon"] = ""; f["anim"].play("punch")))
	T += 1.6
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
			var sp: float = (rig.cycle * float(prof["stride"]) * (1.0 if gait < 1.5 else 1.75)) * (float(prof["walk"]) * 1.0 if gait < 1.5 else float(prof["run"]) * 1.55)
			var stepx := signf(dx) * minf(absf(dx), sp * delta * (0.0 if A.hold > 0.0 else 1.0))
			f["x"] = float(f["x"]) + stepx
			moved = absf(stepx)
			f["face"] = signf(dx) if not races_mode or true else f["face"]
			A.move_to = gait
		else:
			A.move_to = 0.0
			if f.has("foe") and f["foe"] != null:
				f["face"] = signf(float(f["foe"]["x"]) - float(f["x"]))
		var evs: Array = A.step(delta, moved, rig.cycle)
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
			Sound.play("gun", -6.0)
			var m: Vector2 = p.get("muzzle", Vector2(f["x"], FLOOR - 100))
			fx.append({"kind": "flash", "p": m, "life": 0.06, "max": 0.06})
			if foe != null:
				var tgt: Vector2 = foe["pts"].get("chest", Vector2(foe["x"], FLOOR - 90))
				fx.append({"kind": "tracer", "p": m, "q": tgt, "life": 0.08, "max": 0.08})
				fx.append({"kind": "sparks", "p": tgt, "life": 0.3, "max": 0.3, "dir": -signf(float(foe["face"]))})
				_hit(foe, 0.045, 0.25, "flinch" if f["weapon"] == "pistol" else "stagger")
		"hit":
			if foe != null:
				var blocked: bool = foe["anim"].clip == "block"
				var tgt2: Vector2 = foe["pts"].get("chest", Vector2(foe["x"], FLOOR - 90))
				fx.append({"kind": "sparks", "p": tgt2, "life": 0.35, "max": 0.35, "dir": -signf(float(foe["face"])), "big": not blocked})
				Sound.play("punch", -4.0)
				if blocked:
					_hit(foe, 0.06, 0.2, "")
				else:
					var heavy: bool = f["anim"].clip == "swing" and f["anim"].t > f["anim"].length() * 0.5
					_hit(foe, 0.09 if heavy else 0.06, 0.5 if heavy else 0.3, "knockdown" if heavy else ("stagger" if f["anim"].clip == "kick" else "flinch"))
				f["anim"].freeze(0.07)
		"throw":
			f["weapon"] = ""
			if foe != null:
				var from: Vector2 = p.get("hand", Vector2(f["x"], FLOOR - 120))
				fx.append({"kind": "grenade", "p": from, "q": Vector2(foe["x"], FLOOR - 6), "life": 0.7, "max": 0.7, "foe": foe})
		"thud":
			shake = maxf(shake, 0.25)
			fx.append({"kind": "dust", "p": f["pts"].get("hip", Vector2(f["x"], FLOOR)), "life": 0.5, "max": 0.5})

func _hit(foe: Dictionary, stop: float, kick: float, react: String) -> void:
	foe["anim"].freeze(stop)
	shake = maxf(shake, kick)
	foe["flash"] = 0.08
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
	if races_mode:
		for row in 2:
			var fy: float = 165.0 + row * 175.0
			draw_rect(Rect2(-20, fy - 128, 680, 128), Color(0.11, 0.12, 0.16))
			draw_rect(Rect2(-20, fy - 128, 680, 3), Color(0.3, 0.75, 0.9, 0.35))
			draw_rect(Rect2(-20, fy, 680, 40), Color(0.15, 0.15, 0.18))
			for c in 3:
				var cx := 60.0 + c * 213.0
				draw_line(Vector2(cx + 150, fy - 128), Vector2(cx + 150, fy + 40), Color(0, 0, 0, 0.5), 2.0)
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
	return 165.0 + float(f.get("row", 0)) * 175.0 if races_mode else FLOOR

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
		tint = Color(2.2, 2.0, 1.8)
	var glow := Color(0.4, 0.9, 1.0) if A.race != "vaurak" else Color(1.0, 0.5, 0.2)
	f["pts"] = rig.draw_pose(self, Vector2(x, fy), f["face"], A.pose, tint, f["weapon"], Color(0.72, 0.76, 0.8), glow)
	draw_set_transform(sh, 0.0, Vector2.ONE)
	if races_mode:
		var note: String = FightAnim.RACE[A.race]["note"]
		draw_string(font, Vector2(float(f["cell"]) * 213.0 + 8.0, fy - 112.0), String(f["label"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.85, 0.4))
		draw_string(font, Vector2(float(f["cell"]) * 213.0 + 8.0, fy - 101.0), note.split(".")[1].strip_edges() if note.split(".").size() > 1 else "", HORIZONTAL_ALIGNMENT_LEFT, 205, 8, Color(0.85, 0.9, 0.95, 0.8))

func _fx(e: Dictionary) -> void:
	var k: float = float(e["life"]) / float(e["max"])
	match e["kind"]:
		"flash":
			var p: Vector2 = e["p"]
			draw_circle(p, 9.0 * k + 3.0, Color(1.0, 0.9, 0.5, 0.85 * k))
			draw_circle(p, 4.0, Color(1, 1, 1, k))
		"tracer":
			draw_line(e["p"], e["q"], Color(1.0, 0.95, 0.6, k), 2.0)
		"sparks":
			var p2: Vector2 = e["p"]
			var n := 10 if e.get("big", true) else 6
			for i in n:
				var a := (i * 2.4 + float(e["max"]) * 13.0)
				var d := Vector2(cos(a) * 0.6 + float(e.get("dir", 1.0)) * 0.8, sin(a) - 0.2).normalized()
				var r := (1.0 - k) * (26.0 if e.get("big", true) else 14.0) * (0.6 + 0.4 * sin(i * 7.1))
				draw_line(p2 + d * r * 0.6, p2 + d * r, Color(1.0, 0.8 - 0.4 * (1.0 - k), 0.3, k), 1.5)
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
