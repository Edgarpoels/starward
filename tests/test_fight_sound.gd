extends Node
## Every gun, missile, hit and engine in a ship battle asks for its sound, and every sound file is there:
##   godot --headless --path . --fixed-fps 30 res://tests/test_fight_sound.tscn -- --boardtest
## Prints RESULT passes=N fails=M and quits. (It cannot tell how a sound sounds: listen for that.)

const Title = preload("res://src/scenes/Title.gd")
const DT := 1.0 / 30.0

var passes := 0
var fails := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func heard(prefix: String) -> int:
	var n := 0
	for k in Sound.asked:
		if String(k).begins_with(prefix):
			n += int(Sound.asked[k])
	return n

func _ready() -> void:
	GameState.testing = true
	var foes := {}                                       # race -> an armed contact id
	for ct in JSON.parse_string(FileAccess.get_file_as_string("res://src/data/contacts.json")):
		var r := String(ct.get("race", ""))
		if not foes.has(r) and String(ct.get("weapon", {}).get("kind", "none")) != "none":
			foes[r] = String(ct["id"])
	check("all eight races have an armed ship to listen to", foes.size() == 8, str(foes))
	for race in foes:
		await _fight(race, foes[race])
	var missing: Array = []
	for k in Sound.asked:
		if not ResourceLoader.exists("res://assets/audio/sfx/%s.wav" % k):
			missing.append(k)
	check("every sound asked for has its file", missing.is_empty(), str(missing))
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

func _fight(race: String, cid: String) -> void:
	Title.practice_setup(cid)
	GameState.ctx["planet"] = false
	var enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	await get_tree().process_frame
	enc.set_process(false)
	Sound.asked.clear()
	enc._go_hostile()
	enc.me["p"] = Vector2.ZERO
	enc.them["p"] = Vector2(150, 0)
	enc.me["head"] = 0.0
	enc.them["head"] = PI
	enc.them["cd"] = 0.0
	for i in 5:
		enc.hitstop_t = 0.0
		enc.them["p"] = Vector2(150, 0)
		enc.them["head"] = PI
		enc._process(DT)
	check("%s guns are heard" % race, heard("sp_gun_" + race) > 0, str(Sound.asked))
	check("%s: your engine is heard" % race, heard("sp_engine_loop") > 0)
	enc.outcome = ""
	enc.me["p"] = Vector2.ZERO
	enc.me["head"] = 0.0
	enc.me["cd"] = 0.0
	enc.them["up"] = true
	enc.them["shield"] = 5.0
	enc._fire_laser()
	check("%s: your laser is heard" % race, heard("sp_laser") > 0, str(Sound.asked))
	enc._hit_them(2.0, "test")
	check("%s: a shield hit is heard" % race, heard("sp_shield") > 0)
	enc.them["shield"] = 0.0
	enc._hit_them(1.0, "test")
	check("%s: a hull hit is heard" % race, heard("sp_hull") > 0)
	enc._fx_kill(true)
	check("%s: the kill is heard" % race, heard("sp_kill") > 0)
	Engine.time_scale = 1.0
	enc.queue_free()
	await get_tree().process_frame
