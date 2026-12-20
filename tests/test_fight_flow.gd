extends Node
## Space-fight flow checks (owner, 20 Dec: "on the ship still some standstill happens"):
##   godot --headless --path . --fixed-fps 30 res://tests/test_fight_flow.tscn -- --boardtest
## The test pilot flies each Battle Practice fight; the fight is stepped at a fixed 1/30 s.
## Across all of them, the time either ship sits nearly still (under Encounter.STILL_K of its top
## speed, within STILL_RANGE_M, beyond the first STILL_S of a spell) must stay under 2% of the fighting.
## Prints RESULT passes=N fails=M and quits.

const Title = preload("res://src/scenes/Title.gd")
const DT := 1.0 / 30.0
const MAX_S := 240.0
const FIGHTS := ["raiders", "aethel_middle", "pyre_middle", "vaurak_middle", "krellid_middle", "sylvari_middle", "terran_late", "vaurak_breacher"]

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
	var still := 0.0
	var fighting := 0.0
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for cid in FIGHTS:
		if only != "" and cid != only:
			continue
		var r: Dictionary = await _fly(cid)
		still += float(r["still"])
		fighting += float(r["fighting"])
		print("FIGHT %-16s %-8s %5.1f s  still %4.1f s (%.1f%%)  %s" % [cid, r["outcome"], r["fighting"], r["still"], 100.0 * float(r["still"]) / maxf(1.0, float(r["fighting"])), r["worst"]])
		check("%s: the fight ends or runs its time without a script fault" % cid, float(r["fighting"]) > 1.0)
	if only == "":
		await _player_still()
	var k := still / maxf(1.0, fighting)
	print("STILL total %.1f s of %.1f s fighting = %.2f%%" % [still, fighting, 100.0 * k])
	check("standstill under 2%% of fighting time across the practice fights (%.2f%%)" % (100.0 * k), k < 0.02)
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

## one practice fight, flown by the test pilot until it ends (or MAX_S of fight time)
func _fly(cid: String) -> Dictionary:
	Title.practice_setup(cid)
	var enc = load("res://src/scenes/Encounter.tscn").instantiate()
	enc.autopilot = true
	add_child(enc)
	await get_tree().process_frame
	enc.set_process(false)
	var n := int(MAX_S / DT)
	for i in n:
		enc._process(DT)
		if String(enc.outcome) != "" or enc.cc != null:
			break
		if i % 300 == 0:
			await get_tree().process_frame
	var worst := ""
	var wl := 0.0
	for sp in enc.still_spells:
		if float(sp["len"]) > wl:
			wl = float(sp["len"])
			worst = "longest %.1f s (%s, %s)" % [wl, sp["who"], sp["why"]]
	var rs: Array = []
	for ln in enc.log_lines:
		var m := RegEx.create_from_string("Laser \\d hit at (\\d+) m: ([0-9.]+) MJ").search(String(ln))
		if m:
			rs.append(Vector2(float(m.get_string(1)), float(m.get_string(2))))
	var avg := Vector2.ZERO
	for v in rs:
		avg += v
	if rs.size() > 0:
		avg /= rs.size()
	var hk := 100.0 * float(enc.them["hull"]) / maxf(1.0, float(enc.c["hull_mj"]))
	worst = "their hull %d%%, ours %d, shots %d hits %d at %d m avg %.1f MJ  %s" % [int(hk), int(GameState.ship.hull), int(enc.st_shots), int(enc.st_hits), int(avg.x), avg.y, worst]
	var out := {"still": enc.still_total, "fighting": enc.hostile_t, "outcome": String(enc.outcome) if enc.cc == null else "boarding", "worst": worst}
	enc.queue_free()
	await get_tree().process_frame
	return out

## the player's own ship, left still with no keys held: a hint, then a gentle sideways drift
func _player_still() -> void:
	Title.practice_setup("raiders")
	var enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await get_tree().process_frame
	enc.set_process(false)
	enc._go_hostile()
	enc.me["v"] = Vector2.ZERO
	enc.them["p"] = Vector2(enc.me["p"]) + Vector2(350, 0)
	var said := false
	for i in int(4.0 / DT):
		enc.me["p"] = Vector2(enc.me["p"])          # (no keys are held in a headless run)
		enc._process(DT)
		for ln in enc.log_lines:
			if String(ln).contains("easy target"):
				said = true
	var sp: float = Vector2(enc.me["v"]).length()
	check("a still player ship gets the 'easy target' hint", said)
	check("after %.1f s still, station-keeping thrusters drift it (speed %.0f m/s)" % [enc.DRIFT_S, sp], bool(enc.drifting) or sp > enc.STILL_K * float(enc.my_top_now) * 0.8, "speed %.1f" % sp)
	enc.queue_free()
	await get_tree().process_frame
