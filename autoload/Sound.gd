extends Node
## Sound effects (tools/audio/make_audio.py) and generative ambient music (tools/audio/make_ambient.py).
## Music follows the scene; Sound.play("laser") anywhere plays an effect.
## M+S keys are taken by the game, so volume lives here: Sound.music_on / sfx_on.

const MUSIC := {"Title": "title", "Intro": "title", "CrewCreate": "title", "StarMap": "space", "SpaceFlight": "space",
	"OrbitalScan": "space", "StarportDeck": "station_hub", "RoverSurface": "surface", "Encounter": "combat", "Ending": "ending"}
var music_on := true
var sfx_on := true
var player: AudioStreamPlayer
var pool: Array = []
var now := ""
var cache := {}
var quiet := false

func _ready() -> void:
	quiet = DisplayServer.get_name() == "headless"
	player = AudioStreamPlayer.new()
	player.volume_db = -13.0
	add_child(player)
	for i in 14:                                      # a fight has guns, hits and blasts at once
		var p := AudioStreamPlayer.new()
		p.volume_db = -9.0
		add_child(p)
		pool.append(p)
	GameState.goto_requested.connect(func(sc: String): music(MUSIC.get(sc, now)))
	process_mode = Node.PROCESS_MODE_ALWAYS

func _load(path: String) -> AudioStreamWAV:
	if cache.has(path):
		return cache[path]
	if not ResourceLoader.exists(path):
		return null
	var w: AudioStreamWAV = load(path)
	cache[path] = w
	return w

# Generative ambient music: soft chord pads and sparse bells picked at random, so it never loops.
const MOODS := {
	"title": {"pads": ["c_dmaj9", "c_gmaj7", "c_bm9", "c_em9", "c_asus"], "bells": [66, 69, 71, 74, 78, 81], "pad_s": 7.5, "bell": [2.5, 7.0], "pulse": false},
	"port": {"pads": ["c_dmaj9", "c_f#m7", "c_gmaj7", "c_asus", "c_bm9"], "bells": [62, 66, 69, 71, 73, 74, 78], "pad_s": 7.0, "bell": [3.0, 8.0], "pulse": false},
	"space": {"pads": ["c_em9", "c_dmaj9", "c_bm9", "c_gmaj7", "c_asus", "c_f#m7"], "bells": [71, 74, 76, 78, 81, 83, 86], "pad_s": 8.0, "bell": [4.0, 11.0], "pulse": false},
	"surface": {"pads": ["c_gmaj7", "c_em9", "c_asus", "c_dmaj9"], "bells": [64, 67, 69, 71, 74, 76, 79], "pad_s": 7.5, "bell": [3.0, 9.0], "pulse": false},
	"combat": {"pads": ["d_dm9", "d_bbmaj7", "d_gm9", "d_asus", "d_fmaj7"], "bells": [62, 65, 69, 70, 74, 77, 81], "pad_s": 6.0, "bell": [3.5, 8.0], "pulse": true},
	"ending": {"pads": ["c_dmaj9", "c_gmaj7", "c_asus", "c_bm9", "c_em9"], "bells": [66, 69, 74, 78, 81, 86], "pad_s": 7.5, "bell": [1.8, 5.0], "pulse": false},
}
var pads: Array = []
var pad_i := 0
var pad_t := 0.0
var bell_t := 3.0
var pulse_t := 0.0
var last_pad := ""
var rng := RandomNumberGenerator.new()

## a slot for a composed track (res://assets/music/<name>.ogg): until the file is there, the slot
## falls back to a generative mood (the station hub plays the port's)
const FALLBACK := {"station_hub": "port"}
var track: AudioStreamPlayer
var track_name := ""

## what a music slot plays now: its track if the file is there, else its generative mood, else its fallback
func resolve(name: String) -> String:
	if MOODS.has(name) or ResourceLoader.exists("res://assets/music/%s.ogg" % name):
		return name
	return String(FALLBACK.get(name, ""))

func music(name: String) -> void:
	var file := "res://assets/music/%s.ogg" % name
	if name != "" and not MOODS.has(name) and ResourceLoader.exists(file):
		_play_track(name, file)
		return
	if name != "" and not MOODS.has(name):
		name = String(FALLBACK.get(name, ""))
	if track and track.playing and name != "":
		track.stop()
		track_name = ""
	if quiet or name == "" or name == now or not MOODS.has(name):
		return
	now = name
	pad_t = 0.0
	bell_t = rng.randf_range(2.0, 4.0)

func _play_track(name: String, file: String) -> void:
	if quiet or track_name == name:
		return
	if track == null:
		track = AudioStreamPlayer.new()
		track.volume_db = -8.0
		add_child(track)
	var st = load(file)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	track.stream = st
	track.play()
	track_name = name
	now = ""                                          # the generative moods rest while a track plays

func _process(delta: float) -> void:
	_loops_step(delta)
	if quiet or not music_on or now == "":
		return
	var m: Dictionary = MOODS[now]
	pad_t -= delta
	if pad_t <= 0.0:
		pad_t = float(m["pad_s"]) * rng.randf_range(0.9, 1.15)
		var choices: Array = (m["pads"] as Array).filter(func(x): return x != last_pad)
		last_pad = choices[rng.randi() % choices.size()]
		_amb("pad_" + last_pad, -9.0)
	bell_t -= delta
	if bell_t <= 0.0:
		var r: Array = m["bell"]
		bell_t = rng.randf_range(r[0], r[1])
		var b: Array = m["bells"]
		_amb("bell_%d" % b[rng.randi() % b.size()], rng.randf_range(-17.0, -11.0))
		if rng.randf() < 0.3:
			_amb("bell_%d" % b[rng.randi() % b.size()], rng.randf_range(-20.0, -15.0))
	if m["pulse"]:
		pulse_t -= delta
		if pulse_t <= 0.0:
			pulse_t = 1.6
			_amb("pulse", -13.0)

func _amb(file: String, db: float) -> void:
	var w := _load("res://assets/audio/amb/%s.wav" % file)
	if w == null:
		return
	var p: AudioStreamPlayer = null
	for q in pads:
		if not q.playing:
			p = q
			break
	if p == null:
		if pads.size() >= 8:
			return
		p = AudioStreamPlayer.new()
		add_child(p)
		pads.append(p)
	p.stream = w
	p.volume_db = db
	p.play()

func set_music(on: bool) -> void:
	music_on = on
	if not on:
		for q in pads:
			q.stop()
	else:
		pad_t = 0.0

## the same as play, but at most once every `gap` seconds per sound (cutting, vents, repeated hits:
## a steady rhythm, never machine-gun spam)
var last_at := {}
func play_gap(name: String, gap: float, vol_db: float = 0.0) -> void:
	var now_s := Time.get_ticks_msec() / 1000.0
	if now_s - float(last_at.get(name, -99.0)) < gap:
		return
	last_at[name] = now_s
	play(name, vol_db)

## steady sounds (engines, a charging warp drive): call loop() every frame while it should run, with
## k = 0..1 for how hard. It swells and fades by itself, and stops when nobody asks for it any more
## (a pause, a menu, the scene ending), so no engine is ever left running.
var loops := {}                                       # name -> {p, k, want, pitch, at}
func loop(name: String, k: float, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	asked[name] = int(asked.get(name, 0)) + 1
	if quiet:
		return
	if not loops.has(name):
		var w := _load("res://assets/audio/sfx/%s.wav" % name)
		if w == null:
			return
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(round(w.get_length() * w.mix_rate))
		var p := AudioStreamPlayer.new()
		p.stream = w
		add_child(p)
		loops[name] = {"p": p, "k": 0.0}
	var l: Dictionary = loops[name]
	l["want"] = clampf(k, 0.0, 1.0) if sfx_on else 0.0
	l["pitch"] = pitch
	l["db"] = vol_db
	l["at"] = Time.get_ticks_msec()

func _loops_step(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.05)
	for name in loops:
		var l: Dictionary = loops[name]
		var p: AudioStreamPlayer = l["p"]
		if Time.get_ticks_msec() - int(l["at"]) > 250:
			l["want"] = 0.0
		l["k"] = move_toward(float(l["k"]), float(l["want"]), real * 5.0)
		var k: float = l["k"]
		if k <= 0.001:
			if p.playing:
				p.stop()
			continue
		p.volume_db = -9.0 + float(l["db"]) + linear_to_db(k)
		p.pitch_scale = maxf(0.1, lerpf(p.pitch_scale, float(l["pitch"]), minf(1.0, real * 6.0)))
		if not p.playing:
			p.play()

## one of `n` takes (sp_hull1..n), a touch higher or lower each time, so repeats never sound the same
func play_var(name: String, n: int, vol_db: float = 0.0, gap: float = 0.0) -> void:
	var now_s := Time.get_ticks_msec() / 1000.0
	if gap > 0.0 and now_s - float(last_at.get(name, -99.0)) < gap and not quiet:
		return
	last_at[name] = now_s
	play(name if n <= 1 else "%s%d" % [name, 1 + rng.randi() % n], vol_db, rng.randf_range(0.94, 1.06))

## how often each sound was asked for (counted even without a speaker, so the tests can listen)
var asked := {}
func play(name: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	asked[name] = int(asked.get(name, 0)) + 1
	if quiet or not sfx_on:
		return
	var w := _load("res://assets/audio/sfx/%s.wav" % name)
	if w == null:
		return
	for p in pool:
		if not p.playing:
			p.stream = w
			p.volume_db = -9.0 + vol_db
			p.pitch_scale = pitch
			p.play()
			return
