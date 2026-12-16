extends Node
## Music and sound effects (all made locally by tools/audio/make_audio.py).
## Music follows the scene; Sound.play("laser") anywhere plays an effect.
## M+S keys are taken by the game, so volume lives here: Sound.music_on / sfx_on.

const MUSIC := {"Title": "title", "Intro": "title", "CrewCreate": "title", "StarMap": "space", "SpaceFlight": "space",
	"OrbitalScan": "space", "StarportDeck": "port", "RoverSurface": "surface", "Encounter": "combat", "Ending": "ending"}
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
	for i in 6:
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

func music(name: String) -> void:
	if quiet or name == "" or name == now:
		return
	now = name
	var w := _load("res://assets/audio/music/%s.wav" % name)
	if w == null:
		return
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = w.data.size() / 2
	player.stream = w
	if music_on:
		player.play()

func set_music(on: bool) -> void:
	music_on = on
	if on and player.stream:
		player.play()
	else:
		player.stop()

func play(name: String, vol_db: float = 0.0) -> void:
	if quiet or not sfx_on:
		return
	var w := _load("res://assets/audio/sfx/%s.wav" % name)
	if w == null:
		return
	for p in pool:
		if not p.playing:
			p.stream = w
			p.volume_db = -9.0 + vol_db
			p.play()
			return
