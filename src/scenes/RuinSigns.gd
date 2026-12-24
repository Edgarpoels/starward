extends Node3D
## The Forebears' stone slabs in a ruin: on each level one carved wall (pictures with signs under them) and one tablet.
## Walk up to one and the notebook opens at it (SignNotebook.gd; rules in src/sim/SignBook.gd). Which wall and tablet a
## ruin holds is settled the first time you find them, so they always come in a sensible order, and is kept in the save.

const SignBook = preload("res://src/sim/SignBook.gd")
const SignArt = preload("res://src/render/SignArt.gd")
const Notebook = preload("res://src/scenes/SignNotebook.gd")
const ShapeKit = preload("res://src/render/ShapeKit.gd")

var rx
var slabs: Array = []            # {tile, what, node, mat, wait}

func setup(r) -> bool:
	rx = r
	for s in rx.L.get("slabs", []):
		var k := _which(s)
		if k < 0:
			continue                                # all of them found already: a blank wall
		var p := ShapeKit.new()
		var st: Color = Color(0.3, 0.27, 0.24) if s["what"] == "wall" else Color(0.2, 0.23, 0.27)
		var w := 1.5 if s["what"] == "wall" else 0.95
		var hgt := 1.7 if s["what"] == "wall" else 2.1
		p.box(Vector3.ZERO, Vector3(w + 0.35, 0.16, 0.6), st.darkened(0.3))
		p.box(Vector3(0, 0.16, 0), Vector3(w, hgt, 0.2), st)
		p.box(Vector3(0, 0.16 + hgt, 0), Vector3(w + 0.12, 0.1, 0.28), Color(0.8, 0.62, 0.32))
		var mi := MeshInstance3D.new()
		mi.mesh = p.build()
		mi.position = rx.deck.tile3(Vector2(s["tile"])) + Vector3(0, 0, -0.55)
		mi.rotation.x = -0.32                         # leaning back, to be read from above
		add_child(mi)
		var rows: Array = SignBook.TABLETS[k]["lines"] if s["what"] == "tablet" else SignBook.WALLS[k].map(func(c): return SignBook.signs_of(c))
		var face := MeshInstance3D.new()
		face.mesh = SignArt.slab_mesh(rows, w * 0.9, hgt * 0.88)
		var m: StandardMaterial3D = rx._glow(Color(0.55, 0.95, 1.0) if s["what"] == "wall" else Color(1.0, 0.82, 0.45), 1.6)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		face.material_override = m
		face.position = Vector3(0, 0.16 + hgt * 0.5, 0.115)
		mi.add_child(face)
		slabs.append({"tile": s["tile"], "what": s["what"], "k": k, "node": mi, "on": false})
	return not slabs.is_empty()

func _kept() -> Dictionary:
	return (GameState.story.ruins.get(rx.save_key, {}) as Dictionary).get("slabs", {})

## the wall or tablet this slab shows: the one it showed before, or the next the player has not met
func _which(s: Dictionary) -> int:
	var kept := _kept()
	if kept.has(s["what"]):
		return int(kept[s["what"]])
	var b: Dictionary = GameState.story.signs
	return SignBook.next_wall(b) if s["what"] == "wall" else SignBook.next_tablet(b)

func step(_delta: float) -> void:
	if "--slabdemo=wall-near" in OS.get_cmdline_user_args():      # a picture of the slab itself
		for s in slabs:
			s["on"] = true
	for s in slabs:
		(s["node"] as Node3D).visible = rx.fog.seen.has(s["tile"])
		if rx.fog.now.has(s["tile"]) and not s.has("told"):
			s["told"] = true
			rx._say("A carved wall! Walk up to it to read the signs." if s["what"] == "wall" else "A stone tablet, covered in signs. Walk up to it.")
		var by: bool = rx.party.any(func(p): return Vector2i(p["tile"]) == Vector2i(s["tile"]) and (p["path"] as Array).is_empty() and float(p["m"]["hp"]) > 0.0)
		if by and not bool(s["on"]) and rx.puzzle_box == null and not rx._threat_seen():
			s["on"] = true
			read(s)
		elif not by and not "--slabdemo=wall-near" in OS.get_cmdline_user_args():
			s["on"] = false

func read(s: Dictionary) -> void:
	var b: Dictionary = GameState.story.signs
	# if the same one was met elsewhere since this ruin was built (another level), it is simply read again
	rx.L["slab_k"] = rx.L.get("slab_k", _kept().duplicate())
	rx.L["slab_k"][s["what"]] = s["k"]
	var head := ""
	if s["what"] == "wall":
		var fresh: bool = not b["walls"].has(s["k"])
		SignBook.find_wall(b, s["k"])
		head = "A CARVED WALL: %d NEW PICTURES" % SignBook.WALLS[s["k"]].size() if fresh else "A CARVED WALL"
	else:
		if not b["tablets"].has(s["k"]):
			b["tablets"][s["k"]] = "part"
			var got := SignBook.newly_read(b)
			if not got.is_empty():
				Notebook.reward(got)
		head = String(SignBook.TABLETS[s["k"]]["title"]).to_upper()
	Sound.play("scan", -8.0)
	rx._save_state()
	open("signs" if s["what"] == "wall" else "tablets", head, s["k"] if s["what"] == "tablet" else -1)

func open(page := "signs", head := "", tab := -1) -> void:
	open_on(rx, page, head, tab)

## also used by a ruin with no slabs (the SIGNS button)
static func open_on(r, page := "signs", head := "", tab := -1) -> void:
	if r.puzzle_box != null:
		return
	var n := Notebook.new()
	n.setup(page, head, tab)
	n.closed.connect(func():
		r._shut_puzzle()
		r._save_state())
	r.add_child(n)
	r.puzzle_box = n
