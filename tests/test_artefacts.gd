extends Node
## Artefact placement as data (SurfaceLife.artefact_sites / force_artefact), run with the
## game's autoloads:  godot --headless --path . res://tests/test_artefacts.tscn

const SurfaceLife = preload("res://src/scenes/SurfaceLife.gd")

var passes := 0
var fails := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _ready() -> void:
	var gal = GameState.galaxy
	var triton: Dictionary = gal.body("triton")
	var ts: Array = SurfaceLife.artefact_sites(triton)
	check("Triton hides Earth's first probe", ts.size() == 1 and ts[0]["kind"] == "first_probe", str(ts))
	if ts.size() == 1:
		var p: Vector2 = ts[0]["pos"]
		check("its spot is a fraction of the rover's patch", p.x >= 0.12 and p.x <= 0.88 and p.y >= 0.12 and p.y <= 0.88, str(p))
		check("the entry names the body and the artefact", ts[0]["body"] == "triton" and ts[0]["name"] != "" and not ts[0]["forced"])
		check("the same answer every time", SurfaceLife.artefact_sites(triton) == ts)
	check("a taken artefact is no longer listed", SurfaceLife.artefact_sites(triton, ["first_probe"]).is_empty())
	# a quest plants one on a body that has none
	var plain := ""
	for id in ["moon", "mars", "io", "europa", "ganymede", "callisto", "titan", "mercury"]:
		if SurfaceLife.artefact_sites(gal.body(id)).is_empty():
			plain = id
			break
	check("found a body with no artefact", plain != "")
	SurfaceLife.force_artefact(plain, "krell_chime")
	var qs: Array = SurfaceLife.artefact_sites(gal.body(plain))
	check("a quest artefact is placed where it was asked", qs.size() == 1 and qs[0]["kind"] == "krell_chime" and qs[0]["forced"], str(qs))
	check("orbit sees the quest artefact", SurfaceLife.artefact_for(gal.body(plain), []) == "krell_chime")
	check("the quest artefact is saved with the story", GameState.story.flags.get("quest_artefact_" + plain, "") == "krell_chime")
	var life = SurfaceLife.new(gal.body(plain), "test", [], Vector2(512, 512))
	check("the surface places the quest artefact", String(life.artefact.get("id", "")) == "krell_chime", str(life.artefact))
	SurfaceLife.force_artefact(plain, "")
	check("clearing the quest removes it", SurfaceLife.artefact_sites(gal.body(plain)).is_empty())
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
