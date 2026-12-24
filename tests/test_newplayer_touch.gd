extends Node
## A new captain on a phone plays the whole tutorial, New Career to step 46, by touch only
## (InputEventScreenTouch / Drag on what is on screen). Every step must be passable by hand.
## Written for the 22 Dec audit, which it took from "stuck at step 6" to the end.
##   godot --headless --path . --fixed-fps 30 res://tests/test_newplayer_touch.tscn
##   AUD_TIER=SUPPORT|CORE|STRETCH picks the tier; AUD_OUT=<dir> (with a display) saves a still a step.
var main: Node
var out := OS.get_environment("AUD_OUT")
var held := {}            # finger -> canvas position
var frames := 0
var step_frames := 0
var last_step := -1
var last_note := ""
var act_cd := 0
var lander_tested := false
var blocked := 0            # times a pad button lay over Next

func _xf(p: Vector2) -> Vector2: return get_viewport().get_final_transform() * p
func _down(i: int, p: Vector2) -> void:
	var e := InputEventScreenTouch.new(); e.index = i; e.pressed = true; e.position = _xf(p)
	Input.parse_input_event(e); held[i] = p
func _up(i: int) -> void:
	if not held.has(i): return
	var e := InputEventScreenTouch.new(); e.index = i; e.pressed = false; e.position = _xf(held[i])
	Input.parse_input_event(e); held.erase(i)
func _move(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = i; e.position = _xf(p)
	Input.parse_input_event(e); held[i] = p
func _fr(n: int) -> void:
	for k in n: await get_tree().process_frame
func _tap(p: Vector2) -> void:
	_down(0, p); await _fr(3); _up(0); await _fr(3)
func _shot(n: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
var seen := {}
func note(s: String) -> void:
	seen[s] = int(seen.get(s, 0)) + 1
	if s != last_note and seen[s] < 4: print("  [%5.1fs] %s" % [frames / 30.0, s]); last_note = s
func _btn(prefix: String) -> Button:
	# the last one drawn whose middle is on screen; else the last one, off screen
	var all: Array = []; _all(get_tree().root, prefix, all)
	for k in range(all.size() - 1, -1, -1):
		if get_viewport().get_visible_rect().has_point(all[k].get_global_rect().get_center()): return all[k]
	return all.back() if all else null
func _all(n: Node, prefix: String, out_: Array) -> void:
	if n is CanvasItem and not n.is_visible_in_tree(): return
	if n is Button and n.text.begins_with(prefix) and n != Guide.next_b and n != Guide.skip_b: out_.append(n)
	for c in n.get_children(): _all(c, prefix, out_)
func _tapb(prefix: String) -> bool:
	var b := _btn(prefix)
	if b == null: return false
	if b.disabled: note("button '%s' is disabled" % prefix); return false
	var c := b.get_global_rect().get_center()
	if not get_viewport().get_visible_rect().has_point(c):
		note("OFF SCREEN: '%s' at %s" % [prefix, c]); return false
	if Guide.root.visible and Guide.panel.get_global_rect().has_point(c): note("UNDER THE GUIDE CARD: '%s' at %s" % [prefix, c])
	if TouchPad._button_at(c) >= 0: note("PAD %s OVER BUTTON '%s'" % [TouchPad.buttons[TouchPad._button_at(c)]["label"], b.text])
	note("tap '%s'" % b.text)
	await _tap(c)
	return true
func _pad(label: String, on: bool, f: int) -> void:
	for b in TouchPad.buttons:
		if b["label"] == label:
			if on and not held.has(f): _down(f, b["centre"])
			elif not on: _up(f)
			return
	if on: note("pad has no %s button" % label)
func _padtap(label: String) -> void:
	note("pad tap " + label)
	_pad(label, true, 3); await _fr(4); _pad(label, false, 3); await _fr(6)
func _stick(v: Vector2) -> void:
	var o := Vector2(95, 255)
	if v.length() < 0.08: _up(1); return
	if not held.has(1): _down(1, o); await _fr(1)
	_move(1, o + v.limit_length(1.0) * TouchPad.px(60.0))
func _process(_d: float) -> void: frames += 1; step_frames += 1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(7)
	TouchPad.mode = "on"; TouchPad.dpi_override = 2.625; TouchPad._apply_mode()
	GameState.testing = false
	main = load("res://src/scenes/Main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	await _fr(40)
	await _shot("00-title")
	await _tapb("NEW CAREER"); await _fr(20); await _shot("00-tier")
	await _tapb(OS.get_environment("AUD_TIER") if OS.get_environment("AUD_TIER") != "" else "CORE"); await _fr(30)
	await _tapb("Skip"); await _fr(60)
	print("tutorial active: ", Guide.active(), " scene ", Guide.scene_name)
	while Guide.active() and Guide.step_i() < Guide.steps.size() and frames < 30 * 1500:
		var i := Guide.step_i()
		var s: Dictionary = Guide.steps[i]
		if i != last_step:
			if last_step >= 0: print("     took %.1fs" % (step_frames / 30.0))
			for f in held.keys(): _up(f)
			last_step = i; step_frames = 0; last_note = ""
			print("STEP %d %s : %s  fuel %.1f vel %s" % [i + 1, Guide.scene_name, s["title"], GameState.ship.fuel_t, str(main.current.get("vel"))])
			await _fr(12)
			await _shot("s%02d" % (i + 1))
			if Guide.root.visible:
				var pr := Guide.panel.get_global_rect()
				for r in TouchPad.pad_rects():
					if (r as Rect2).intersects(pr) and s["wait"] is Callable: note("guide card covers a pad button at %s" % r.get_center()); break
			continue
		if step_frames > 30 * 150:
			await _shot("STUCK-s%02d" % (i + 1))
			print("STUCK at step %d (%s) in %s after 150 s: robot gives up" % [i + 1, s["title"], Guide.scene_name])
			break
		await _act(s)
		await _fr(1)
	print("END step %d of %d, tut_done=%s, %.0f s of play, day %s, MU %.0f" % [Guide.step_i() + 1, Guide.steps.size(), GameState.story.flags.has("tut_done"), frames / 30.0, str(GameState.ship.get("day")), GameState.ship.credits])
	var ok: bool = GameState.story.flags.has("tut_done") and blocked == 0
	print("RESULT passes=%d fails=%d" % [Guide.step_i() + (1 if ok else 0), 0 if ok else 1])
	get_tree().quit(0 if ok else 1)

func _act(s: Dictionary) -> void:
	var sc: Node = main.current
	var here: String = Guide.scene_name
	if s["wait"] is String and s["wait"] == "next" and Guide.root.visible:
		var c := Guide.next_b.get_global_rect().get_center()
		if not get_viewport().get_visible_rect().has_point(c): note("NEXT OFF SCREEN %s" % c)
		if TouchPad._button_at(c) >= 0:
			var hit := String(TouchPad.buttons[TouchPad._button_at(c)]["label"])
			await _tap(c)                      # what a player does first
			if Guide.step_i() == last_step:
				var nr := Guide.next_b.get_global_rect()
				var free := -1.0
				for k in range(1, int(nr.size.x)):
					if TouchPad._button_at(Vector2(nr.position.x + k, c.y)) < 0: free = nr.position.x + k; break
				blocked += 1
				note("BLOCKED: pad %s lies over Next; a tap on it does nothing. Free sliver at x=%.0f" % [hit, free])
				if free > 0.0: await _tap(Vector2(free, c.y))
				if Guide.step_i() == last_step: note("NO WAY PAST BY TOUCH: forced"); Guide._next()
			return
		await _tap(c); return
	match here:
		"CrewCreate": await _tapb("LAUNCH CAREER"); await _fr(30)
		"StarportDeck": await _deck(s, sc)
		"SpaceFlight": await _fly(s, sc)
		"OrbitalScan": await _orbit(s, sc)
		"RoverSurface": await _rover(s, sc)
		"Encounter":
			if s["title"] == "Scan first": await _tapb("SCAN"); await _fr(40)
			elif s["title"] == "Hail them": await _tapb("HAIL"); await _fr(60)
			else:
				var done := false
				for p in ["CONTINUE", "Close", "Leave", "LEAVE", "Goodbye", "Farewell", "End", "WARP", "BREAK OFF"]:
					if await _tapb(p): done = true; break
				if not done:
					var names: Array = []; var bs: Array = []; _all(get_tree().root, "", bs)
					for q in bs: names.append(q.text + ("(off)" if q.disabled else ""))
					note("buttons: %s pad: %s" % [names, TouchPad.buttons.map(func(q): return q["label"])])
					if sc.get("talk") == null:
						note("no leave button: hold the pad WARP for 7 s")
						_pad("WARP", true, 6)
						await _fr(210)
						_pad("WARP", false, 6); await _fr(30)
						if Guide.scene_name == "Encounter": note("info: %s" % sc.info.text.right(160))
						return
					var b := _first_choice(sc)
					if b: note("choice '%s'" % b.text); await _tap(b.get_global_rect().get_center())
				await _fr(40)
		_: note("no action for scene " + here); await _fr(20)

func _first_choice(n: Node) -> Button:
	if n.get("talk") and is_instance_valid(n.talk): n = n.talk
	var st := [n]
	while st:
		var x = st.pop_front()
		if x is Button and x.is_visible_in_tree() and not x.disabled and x.text.length() > 4 and not x.text.ends_with("?"): return x
		st.append_array(x.get_children())
	return null

func _deck(s: Dictionary, sc: Node) -> void:
	var t: String = s["title"]
	var want: String = {"Operations": "ops", "Trade Depot": "trade", "The yard": "yard", "The airlock": "airlock", "Launch again": "airlock", "Launch": "airlock", "Sell your ore": "trade"}.get(t, "")
	if t == "Walking":
		var f := _find(sc, "", sc.ring.ang + 0.5)
		note("tap the floor"); await _tap(f); await _fr(60); return
	if t == "Back to the deck":
		if not await _tapb("Back to the deck"): await _padtap("BACK")
		await _fr(20); return
	var hangar_up: bool = sc.get("hangar") != null and is_instance_valid(sc.hangar)
	if sc.open_door == want and want != "" and not hangar_up:
		if t in ["Launch", "Launch again"]: await _tapb("Launch into"); await _fr(40)
		elif t == "Sell your ore":
			var mu: float = GameState.ship.credits
			await _shot("s37-depot")
			await _tapb("Fill tank"); await _fr(10)
			print("     refuel cost %.0f MU, cargo %s" % [mu - GameState.ship.credits, str(GameState.ship.cargo)])
			for p in ["Sell all", "SELL ALL", "Sell", "SELL"]:
				if await _tapb(p): break
			await _fr(20)
		return
	if sc.open_door != "" or hangar_up:
		if not await _tapb("Back"):
			if not await _tapb("◀"): await _padtap("BACK")
		await _fr(20); return
	var at := _find(sc, want, 0.0)
	if at.x < 0:
		var f := _find(sc, "", sc.ring.door_angle(want))
		note("door %s is not in view: tap the floor to walk towards it." % want)
		await _tap(f); await _fr(50); return
	note("tap door %s" % want)
	await _tap(at); await _fr(60)

## a free spot on screen that picks this door, or the floor nearest an angle
func _find(sc: Node, door: String, ang: float) -> Vector2:
	var best := Vector2(-1, -1); var bd := 1e9
	for y in range(30, 300, 10):
		for x in range(8, 636, 12):
			var p := Vector2(x, y)
			if TouchPad._button_at(p) >= 0 or (Guide.root.visible and Guide.panel.get_global_rect().grow(8).has_point(p)): continue
			var h: Dictionary = sc.ring.pick(p - sc.global_position)
			if door != "":
				if h.get("door", "") == door: return p
			elif h.has("ang") and absf(wrapf(float(h["ang"]) - ang, -PI, PI)) < bd: bd = absf(wrapf(float(h["ang"]) - ang, -PI, PI)); best = p
	return best

func _fly(s: Dictionary, sc: Node) -> void:
	var t: String = s["title"]
	if t == "Engines": await _stick(Vector2(0.9, -0.3)); return
	if t == "Braking":
		if sc.vel.length() < 1.2 and float(Guide.memo.get("top", 0.0)) < 1.2: await _stick(Vector2(0.9, 0)); _pad("BRAKE", false, 2)
		else: await _stick(Vector2.ZERO); _pad("BRAKE", true, 2)
		return
	var goal := Vector2.ZERO; var id := ""
	if t == "To the Moon": id = "moon"
	elif t == "Home to Earth": id = "earth"
	if id != "": goal = GameState.galaxy.map_pos(id)
	else:
		for c in sc.contacts:
			if not c["hostile"]: goal = c["p"]
		if goal == Vector2.ZERO: note("no friendly contact on the map"); return
		if step_frames < 3: print("     contact at ", goal, " earth ", GameState.galaxy.map_pos("earth"), " ship ", sc.pos)
	if id != "" and sc.near_id == id and sc.vel.length() < 7.0:
		await _stick(Vector2.ZERO); _pad("BRAKE", false, 2); await _padtap("ORBIT"); await _fr(20); return
	for w in ["earth", "moon"]:                  # go round a world in the way, not through it
		if w == id: continue
		var c: Vector2 = GameState.galaxy.map_pos(w)
		var cl := Geometry2D.get_closest_point_to_segment(c, sc.pos, goal)
		if cl.distance_to(c) < minf(34.0, goal.distance_to(c) - 4.0):
			var side: Vector2 = (goal - sc.pos).normalized().orthogonal()
			if (sc.pos - c).dot(side) < 0.0: side = -side
			goal = c + side * 55.0; break
	var want: Vector2 = (goal - sc.pos).limit_length(60.0) / 60.0 * 5.0
	var dv: Vector2 = want - sc.vel
	note("steer to %s" % (id if id != "" else "the friendly ship"))
	await _stick(dv / 2.0 if dv.length() > 0.4 else Vector2.ZERO)

func _orbit(s: Dictionary, sc: Node) -> void:
	var t: String = s["title"]
	if t in ["Analyse", "The map", "Leave orbit"]: await _tapb(String(s["target"])); await _fr(30); return
	if t == "Choose a landing site": note("tap the map"); await _tap(sc.global_position + sc.MAP_RECT.position + sc.MAP_RECT.size * Vector2(0.4, 0.42)); await _fr(10); return
	if t == "Land": await _tapb("LAND"); await _fr(30); return
	# the landing itself
	if sc.mode == "entry":                       # space, then the parachute or the engine, by thumb
		var a = sc.approach
		match a.step:
			"ready": await _shot("s26-entry"); await _padtap("BEGIN")
			"space": await _stick(Vector2(0, -1 if a.u > 0.3 else (1 if a.u < -0.3 else 0)))
			"wait": await _stick(Vector2.ZERO); await _shot("s26-open"); await _padtap("CHUTE" if a.canopy else "ENGINE")
			"chute": await _stick(Vector2(-1 if a.off > 25.0 else (1 if a.off < -25.0 else 0), 0))
		await _fr(3); return
	if sc.mode != "descent": await _fr(10); return
	if sc.guide_box != null: await _shot("s26-guide"); await _tapb("START DESCENT"); await _fr(5); return
	if sc.landed:
		_up(1); _up(4)
		await _fr(60); await _shot("s28-landed")
		for p in ["TO THE ROVER", "Drive", "DRIVE", "OUT", "RETRY"]:
			if await _tapb(p): break
		return
	if not lander_tested:
		lander_tested = true
		await _fr(12); await _shot("s28-descent")
		_pad("BURN", true, 4); await _fr(4); print("  thumb on BURN: burning=", sc._keys_burn())
		await _stick(Vector2(-1, 0)); await _fr(4)
		print("  stick left as well: burning=", sc._keys_burn(), " tilting=", Input.is_key_pressed(KEY_LEFT))
		_up(1); _up(4); await _fr(4)
	# the demo pilot's decisions, carried out by two thumbs on the pad
	sc._autopilot()
	var wb: bool = sc.burn_hold; var wr: int = sc.rot_hold
	sc.burn_hold = false; sc.rot_hold = 0
	if wb: _pad("BURN", true, 4)
	else: _up(4)
	await _stick(Vector2(wr, 0))

func _rover(s: Dictionary, sc: Node) -> void:
	var t: String = s["title"]

	if t == "Driving": await _stick(Vector2(0.9, 0.5)); _pad("DRIVE", true, 2); return
	_pad("DRIVE", false, 2)
	if t == "Scanner pulse": await _stick(Vector2.ZERO); await _padtap("SCAN"); return
	if sc.launching != null: await _fr(10); return
	if sc.dialog.visible: _up(1); _up(2); _up(5); await _fr(20); await _tapb("Launch"); await _fr(20); return
	if sc.mining >= 0: await _stick(Vector2.ZERO); return
	var goal: Vector2 = sc.lander_pos
	var reach: float = sc.lander_r() + 5.0
	if t == "Mining":
		var bd := 1e9
		for d in sc.deposits:
			if d["revealed"] and sc.rp.distance_to(d["pos"]) < bd: bd = sc.rp.distance_to(d["pos"]); goal = d["pos"]
		reach = 6.0
		if bd > 1e8: note("no deposit revealed: scan again (at %s, %.1f m/s, controls %s, grounded %s, nearest ore %.0f m)" % [str(sc.rp.round()), sc.vel.length(), str(sc._controls()), str(sc.grounded), sc.nearest_r]); await _padtap("SCAN"); await _fr(60); return
	if sc.rp.distance_to(goal) < reach: await _stick(Vector2.ZERO); await _padtap("ACTION"); await _fr(20); return
	note("drive to %s" % ("ore" if t == "Mining" else "the lander"))
	sc.auto_goal = goal; var a: Vector3 = sc._autopilot(); sc.auto_goal = Vector2(-1, -1)
	# steer by pointing the stick at a spot on the screen, drive with the other thumb
	var to := Vector2.from_angle(sc.heading + a.y * 0.8)
	await _stick(Vector2(to.x - to.y, (to.x + to.y) * 0.5).normalized())
	if a.x > 0.1: _up(5); _pad("DRIVE", true, 2)
	elif a.x < -0.1: _up(2); _pad("REVERSE", true, 5)
	else: _up(2); _up(5)
