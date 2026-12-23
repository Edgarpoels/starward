extends Node
## Race special moves, replayed at the tell, lock, contact and recovery frames (Rain Hollow rules):
##   godot --headless --path . --fixed-fps 30 res://tests/test_specials.tscn -- --boardtest
## Prints RESULT passes=N fails=M and quits.

const Title = preload("res://src/scenes/Title.gd")
const Specials = preload("res://src/sim/Specials.gd")
const DT := 1.0 / 30.0

var passes := 0
var fails := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _ready() -> void:
	GameState.testing = true
	for cid in ["terran_lancer", "krellid_brood", "sylvari_grove", "aethel_blink", "oort_lantern", "pyre_mother"]:
		await _cycle(cid)
	await _salvo_dodge(false)
	await _salvo_dodge(true)
	await _cinder(false)
	await _cinder(true)
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

## a fight with the player held still, the contact 400 m off and already shooting
func _make(cid: String):
	Title.practice_setup(cid)
	GameState.ctx["planet"] = false
	var enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await get_tree().process_frame
	enc.set_process(false)
	enc._go_hostile()
	enc.me["p"] = Vector2.ZERO
	enc.me["v"] = Vector2.ZERO
	enc.them["p"] = Vector2(400, 0)
	enc.them["v"] = Vector2.ZERO
	enc.first_shot_t = 0.0
	enc.spm.cd = 0.0
	enc.ram_cd = 0.0
	return enc

func _step(enc, still: bool = true) -> void:
	if still:
		enc.me["v"] = Vector2.ZERO
	enc.hitstop_t = 0.0
	enc._process(DT)

func _cycle(cid: String) -> void:
	print("cycle ", cid)
	var enc = await _make(cid)
	var mv := String(enc.c.get("special_move", ""))
	check("%s carries a special move" % cid, Specials.has(mv) and enc.spm.kind == mv, mv)
	var lock_aim := Vector2.INF
	var aim_moved := false
	var seen := {}
	for i in int(30.0 / DT):
		_step(enc)
		var ph: String = enc.spm.phase()
		seen[ph] = true
		if enc.spm.is_locked() and lock_aim == Vector2.INF:
			lock_aim = enc.spm.aim
			enc.me["p"] = Vector2(enc.me["p"]) + Vector2(0, 90)     # move after the lock: the aim must not follow
		elif enc.spm.is_locked() and enc.spm.aim != lock_aim:
			aim_moved = true
		if ph == "recover":
			var h0 := float(enc.them["hull"])
			var s0 := float(enc.them["shield"])
			enc._hit_them(10.0, "test hit")
			var took := (h0 - float(enc.them["hull"])) + (s0 - float(enc.them["shield"]))
			check("%s: hit in recovery lands ×%.1f" % [cid, Specials.RECOVER_TAKES], is_equal_approx(took, 10.0 * Specials.RECOVER_TAKES), str(took))
			check("%s: a resolved hit sets the hitstop" % cid, is_equal_approx(enc.hitstop_t, Specials.HITSTOP_S))
			break
		if enc.cc != null or String(enc.outcome) != "":
			print("  %s ended early at %.1f s: cc %s outcome %s r %.0f grab %.1f" % [cid, enc.t, enc.cc != null, enc.outcome, enc._rel(enc.me["p"], enc.them["p"]).length(), enc.grab_t])
			break
	var lg: Array = enc.spm.log
	var order := lg.size() >= 4 and String(lg[0]).begins_with("tell") and String(lg[1]).begins_with("lock") and String(lg[2]).begins_with("active") and String(lg[3]).begins_with("recover")
	check("%s: tell → lock → active → recover" % cid, order, str(lg))
	check("%s: the aim stays locked once the lock begins" % cid, lock_aim != Vector2.INF and not aim_moved)
	if order:
		var tt := float(String(lg[2]).get_slice(" ", 1)) - float(String(lg[0]).get_slice(" ", 1))
		check("%s: the tell lasts its %.1f s" % [cid, float(Specials.SPEC[mv]["tell"])], absf(tt - float(Specials.SPEC[mv]["tell"])) < 0.1, str(tt))
	enc.queue_free()
	await get_tree().process_frame

## a salvo hits a ship that sits still and misses one that slides sideways from the lock
func _salvo_dodge(dodge: bool) -> void:
	var enc = await _make("terran_lancer")
	enc.them["up"] = true
	var went := false
	var hits := 0
	for i in int(12.0 / DT):
		var moving: bool = dodge and (enc.spm.is_locked() or enc.spm.phase() in ["active", "recover"])
		if moving:
			enc.me["v"] = Vector2(0, 1) * minf(Vector2(enc.me["v"]).length() + enc._my_acc() * DT, 120.0)
			went = true
		var before: float = enc.st_in
		_step(enc, not moving)
		hits += int((float(enc.st_in) - before) / 8.9)          # a salvo missile is 9 MJ, whole; her laser pulses are far less
		if enc.spm.phase() == "recover" and enc.bolts.filter(func(b): return not b["mine"]).is_empty():
			break
	if dodge:
		check("salvo: sliding sideways from the lock dodges every missile", went and hits == 0, "hits %d" % hits)
	else:
		check("salvo: a ship that sits still is hit", hits >= 2, "hits %d" % hits)
	enc.queue_free()
	await get_tree().process_frame

## the cinder spools, dashes and bursts on a ship that stays put; a sidestep makes it miss
func _cinder(dodge: bool) -> void:
	var enc = await _make("pyre_cinder")
	enc.t = 5.0                              # past the opening: the charge may begin at once
	enc.them["p"] = Vector2(500, 0)
	var burst := false
	var missed := false
	var spooled := false
	for i in int(15.0 / DT):
		var moving: bool = dodge and enc.ram_state in ["spool", "dash"] and enc.ram_t < 1.0 or (dodge and enc.ram_state == "dash")
		if moving:
			enc.me["v"] = Vector2(0, 1) * minf(Vector2(enc.me["v"]).length() + enc._my_acc() * DT, 140.0)
		spooled = spooled or enc.ram_state == "spool"
		_step(enc, not moving)
		if String(enc.outcome) == "won":
			burst = true
			break
		if enc.ram_state == "recover":
			missed = true
			break
	check("cinder: it spools first (the tell)", spooled)
	if dodge:
		check("cinder: a sidestep in the dash makes it miss and open up", missed and not burst)
	else:
		check("cinder: it bursts on a ship that stays put, and is gone", burst and GameState.ship.hull < 100.0, "hull %.0f" % GameState.ship.hull)
	enc.queue_free()
	await get_tree().process_frame
