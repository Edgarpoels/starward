extends Node3D
## The doors of a ruin: two coloured leaves in every doorway that slide apart when somebody comes near and shut behind
## them (owner, 28 Dec: "they go through the wall, it should be a door that opens"). The kit's own leaves had the walls'
## paint and nothing ever moved them. A lamp on the leaves says what the door does: blue shut, green open,
## red locked, orange welded. A doorway on the camera's side is low like the walls beside it, so it hides nobody.
const EnvKit = preload("res://src/render/EnvKit.gd")
const TILE := 2.0
const HALF := 0.62             # half the opening, metres
const TALL := 2.1
const LOW := 0.7              # on the camera's side
const NEAR := 1.45             # tiles: a door opens for whoever is this close, in line with it
const SPEED := 4.5             # opens in a quarter of a second
const HOLD := 0.5              # and stays open this long after the last one is through
const SHUT := Color(0.35, 0.75, 1.0)
const OPEN := Color(0.35, 1.0, 0.5)
const LOCKED := Color(1.0, 0.25, 0.2)
const WELDED := Color(1.0, 0.55, 0.2)
const PAINT := {"stone": [Color(0.62, 0.45, 0.2), Color(0.36, 0.25, 0.12)], "metal": [Color(0.78, 0.42, 0.13), Color(0.3, 0.17, 0.09)]}

var doors := {}                # key -> {a, b, node, leaves, posts, lamp, open, hold, h, frames}
signal moved(key: String, opening: bool)

static func key_of(a: Vector2i, b: Vector2i) -> String:
	return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y] if a < b else "%d,%d|%d,%d" % [b.x, b.y, a.x, a.y]

static func _mat(col: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.55
	m.metallic = 0.25
	m.emission_enabled = glow > 0.0
	m.emission = col
	m.emission_energy_multiplier = glow
	return m

static func _box(p: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	mi.mesh = bm
	mi.position = at
	p.add_child(mi)
	return mi

func setup(deck: Node3D, L: Dictionary, info: Dictionary, stone: bool) -> void:
	var tone: Array = PAINT["stone" if stone else "metal"]
	var body := _mat(tone[0], 0.16)                 # a little light of its own: a door is seen in the dark
	var dark := _mat(tone[1], 0.1)
	for dr in L["doors"]:
		var a: Vector2i = dr[0]
		var b: Vector2i = dr[1]
		var key := key_of(a, b)
		if doors.has(key):
			continue
		var root := Node3D.new()
		root.position = Vector3((a.x + b.x + 1) * 0.5 * TILE, 0, (a.y + b.y + 1) * 0.5 * TILE)
		root.rotation.y = PI * 0.5 if a.x != b.x else 0.0        # the leaves lie along local x
		add_child(root)
		var lamp := _mat(SHUT, 1.5)
		var leaves: Array = []
		for s in [-1.0, 1.0]:
			var lf := Node3D.new()
			root.add_child(lf)
			# built one leaf wide round x = 0, with its meeting edge towards the middle of the doorway
			_box(lf, Vector3(HALF - 0.02, TALL, 0.2), Vector3(0, TALL * 0.5, 0), body)
			for y in [0.42, 1.05, 1.68]:
				_box(lf, Vector3(HALF - 0.2, 0.42, 0.24), Vector3(0.03 * s, y, 0), dark)
			_box(lf, Vector3(0.05, TALL - 0.1, 0.27), Vector3(-s * (HALF * 0.5 - 0.05), TALL * 0.5, 0), lamp)
			_box(lf, Vector3(HALF - 0.04, 0.05, 0.22), Vector3(0, TALL + 0.01, 0), lamp)       # seen from above
			leaves.append(lf)
		var posts: Array = []
		for s in [-1.0, 1.0]:
			posts.append(_box(root, Vector3(0.36, LOW + 0.1, 0.36), Vector3(s * (HALF + 0.19), (LOW + 0.1) * 0.5, 0), dark))
		_box(root, Vector3(HALF * 2.0, 0.03, 0.34), Vector3(0, 0.03, 0), dark)                 # the sill you step over
		doors[key] = {"a": a, "b": b, "node": root, "leaves": leaves, "posts": posts, "lamp": lamp, "open": 0.0, "hold": 0.0, "h": -1.0, "frames": [], "was": false}
	# the old leaves go; the kit's frames are kept in hand, to take away on the camera's side
	for k in deck.doors:
		for i in 2:
			if deck.doors[k][i] is Node3D:
				(deck.doors[k][i] as Node3D).visible = false
	for n in info.get("nodes", []):
		var mmi := n as MultiMeshInstance3D
		if mmi == null or String(mmi.get_meta("piece", String(mmi.name))) != "doorway":
			continue
		for i in mmi.multimesh.instance_count:
			var tf := mmi.multimesh.get_instance_transform(i)
			for k in doors:
				if (doors[k]["node"] as Node3D).position.distance_to(Vector3(tf.origin.x, 0, tf.origin.z)) < 0.3:
					doors[k]["frames"].append([mmi.multimesh, i, tf])

## state: "" works, "locked", "welded". people: positions in tiles of everybody who is here
func step(delta: float, people: Array, seen: Dictionary, steady: Dictionary, state: Callable) -> void:
	for key in doors:
		var d: Dictionary = doors[key]
		var a: Vector2i = d["a"]
		var b: Vector2i = d["b"]
		var root: Node3D = d["node"]
		root.visible = seen.is_empty() or seen.has(a) or seen.has(b)
		var why: String = state.call(a, b)
		var mid := (Vector2(a) + Vector2(b)) * 0.5
		var through := Vector2(b - a)
		d["hold"] = maxf(0.0, float(d["hold"]) - delta)
		if why == "":
			for p in people:
				var v: Vector2 = Vector2(p) - mid
				if absf(v.dot(through)) < NEAR and absf(v.dot(through.orthogonal())) < 0.8:
					d["hold"] = HOLD
					break
		else:
			d["hold"] = 0.0
		var want := float(d["hold"]) > 0.0
		if want != bool(d["was"]):
			d["was"] = want
			moved.emit(key, want)
		d["open"] = move_toward(float(d["open"]), 1.0 if want else 0.0, delta * SPEED)
		var o: float = smoothstep(0.0, 1.0, float(d["open"]))
		var low := not steady.is_empty() and EnvKit.hides(root.position, steady)
		var h := LOW / TALL if low else 1.0
		var w := 1.0 - 0.86 * o                         # each leaf slides into the wall at its own side
		for i in 2:
			var s := -1.0 if i == 0 else 1.0
			var lf: Node3D = d["leaves"][i]
			lf.scale = Vector3(w, h, 1)
			lf.position.x = s * (HALF - HALF * 0.5 * w)
		if h != float(d["h"]):
			d["h"] = h
			for p in d["posts"]:
				(p as Node3D).visible = low
			for f in d["frames"]:
				var tf: Transform3D = f[2]
				(f[0] as MultiMesh).set_instance_transform(int(f[1]), Transform3D(tf.basis.scaled(Vector3(1, 0.001 if low else 1.0, 1)), tf.origin))
		var col: Color = LOCKED if why == "locked" else (WELDED if why == "welded" else SHUT.lerp(OPEN, o))
		var m: StandardMaterial3D = d["lamp"]
		m.albedo_color = col
		m.emission = col

func openness(a: Vector2i, b: Vector2i) -> float:
	var d: Dictionary = doors.get(key_of(a, b), {})
	return float(d.get("open", 1.0))
