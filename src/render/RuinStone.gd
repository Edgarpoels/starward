extends RefCounted
## The Forebear stone look for the ruins (Gemini art on claude/gemini-art: assets/ruins).
## The textures are plain grey stone; the teal and violet glow comes from the ruin's own lamps.
##   - floors: slabs with circle engravings (floor_a) or an octagon pattern (floor_b), mixed per room;
##     rubble in collapsed rooms, at the entrance (the outdoor approach) and in corridors that fell in
##   - walls: glyph-band blocks, carved pillars or meander friezes (wall_a/b/c), per room
##   - props: cut-out Sprite3D billboards with a soft blob shadow; the big ones block a corner tile,
##     which is taken off the walking grid (never a tile anything else needs)
## The ship kit's floor plates and wall segments are removed; doors stay (they open and shut).

const Ship3D = preload("res://src/render/Ship3D.gd")
const TEX := "res://assets/ruins/tex/%s.jpg"
const PROP := "res://assets/ruins/props/%s.png"
const UV := 0.25                  # one texture repeat per 4 m (two tiles)

# props: [file, height in metres, blocks its tile]
const CORNER := [["p1_0", 2.2, true], ["p1_1", 1.3, true], ["p1_3", 1.4, true], ["p1_5", 1.7, true],
	["p1_7", 0.9, true], ["p2_0", 2.2, true], ["p2_4", 0.8, true], ["p2_5", 1.0, true], ["p2_7", 1.0, true]]
const SHRINE := ["p1_2", 1.6]     # the find (the heart of the ruin)
const LECTERN := ["p1_6", 1.2]    # a puzzle lock's door
const CHEST := ["p1_4", 0.7]      # a common cache
const SARCO := ["p2_3", 0.8]      # a rare cache

static var _mats := {}

static func available() -> bool:
	return ResourceLoader.exists(TEX % "floor_a")

static func _mat(name: String, tint: Color) -> StandardMaterial3D:
	var key := name + str(tint)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TEX % name)
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(UV, UV, UV)
	m.roughness = 0.95
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m

## which floor and wall each space gets (rooms differ; corridors and fallen places are rubble)
static func floor_for(L: Dictionary, space: String) -> String:
	if not L["rooms"].has(space):
		return "rubble" if absi(hash(String(L.get("seed", "")) + space)) % 3 == 0 else "floor_b"
	if space == "R1" or String(L["names"].get(space, "")) == "COLLAPSE":
		return "rubble"
	return ["floor_a", "floor_b"][absi(hash(String(L.get("seed", "")) + space)) % 2]

static func wall_for(L: Dictionary, space: String) -> String:
	return ["wall_a", "wall_b", "wall_c"][absi(hash(String(L.get("seed", "")) + space + "w")) % 3]

## stone floors and walls in place of the ship kit
static func dress(deck: Node3D, L: Dictionary) -> void:
	for c in deck.get_children():
		var sp := String(c.scene_file_path)
		if sp.ends_with("floor_plate.glb") or sp.ends_with("floor_grate.glb") or sp.ends_with("wall_segment.glb"):
			c.queue_free()
	var tint := Color(0.86, 0.88, 0.94)
	# floors, one multimesh per texture
	var floors := {}
	for tl in L["walk"]:
		var f := floor_for(L, String(L["walk"][tl]))
		if not floors.has(f):
			floors[f] = []
		(floors[f] as Array).append(tl)
	for f in floors:
		var pm := PlaneMesh.new()
		pm.size = Vector2(Ship3D.TILE, Ship3D.TILE)
		pm.material = _mat(f, tint)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pm
		var tls: Array = floors[f]
		mm.instance_count = tls.size()
		for k in tls.size():
			mm.set_instance_transform(k, Transform3D(Basis(), deck.tile3(Vector2(tls[k])) + Vector3(0, 0.01, 0)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		deck.add_child(mi)
	# walls: every edge between two spaces that is not a door, as in Ship3D.build
	var walls := {}
	for tl in L["walk"]:
		for dv in Ship3D.DIRS:
			var nb: Vector2i = tl + dv
			var other: String = L["walk"].get(nb, "")
			if other == L["walk"][tl] or (other != "" and (dv.x < 0 or dv.y < 0)):
				continue
			if deck.doors.has(deck._dk(tl, nb)):
				continue
			var w := wall_for(L, String(L["walk"][tl]))
			var e := (Vector2(tl) + Vector2(0.5, 0.5) + Vector2(dv) * 0.5) * Ship3D.TILE
			var basis := Basis(Vector3.UP, PI * 0.5) if dv.x != 0 else Basis()
			if not walls.has(w):
				walls[w] = []
			(walls[w] as Array).append(Transform3D(basis, Vector3(e.x, Ship3D.WALL_H * 0.5, e.y)))
	for w in walls:
		var bm := BoxMesh.new()
		bm.size = Vector3(Ship3D.TILE + 0.3, Ship3D.WALL_H, 0.3)
		bm.material = _mat(w, tint)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bm
		var tf: Array = walls[w]
		mm.instance_count = tf.size()
		for k in tf.size():
			mm.set_instance_transform(k, tf[k])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		deck.add_child(mi)

## tiles nothing may stand a prop on: doorways, consoles, the find, keys, caches, traps, vents, daises,
## the lift, where hostiles start, and the whole entrance room (where the party arrives)
static func busy_tiles(L: Dictionary) -> Dictionary:
	var b := {}
	for dr in L["doors"]:
		b[Vector2i(dr[0])] = true
		b[Vector2i(dr[1])] = true
	for rn in L["console"]:
		b[Vector2i(L["console"][rn])] = true
	if L.has("find") and L["find"].has("tile"):
		b[Vector2i(L["find"]["tile"])] = true
	for k in ["traps", "keys", "high", "terminals"]:
		for tl in (L.get(k, {}) as Dictionary):
			if tl is Vector2i:
				b[tl] = true
	for c in L.get("caches", []):
		b[Vector2i(c["tile"])] = true
	for v in L.get("vents", []):
		b[Vector2i(v)] = true
	for f in L.get("foes", []):
		b[Vector2i(f["tile"])] = true
	if not (L.get("lift", {}) as Dictionary).is_empty():
		b[Vector2i(L["lift"]["tile"])] = true
	for tl in L["tiles"].get("R1", []):
		b[Vector2i(tl)] = true
	for lk in L.get("locks", []):
		for tl in lk.get("door", []):
			b[Vector2i(tl)] = true
	return b

## pick the corner props (seeded) and take their tiles off the walking grid. Returns [{tile, prop}]
static func place_corner_props(L: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(L.get("seed", "")) + "|stone props")
	var busy := busy_tiles(L)
	var out: Array = []
	for rn in L["rooms"]:
		var r: Rect2i = L["rooms"][rn]
		if rn == "R1" or r.size.x < 3 or r.size.y < 3:
			continue
		var corners := [r.position, Vector2i(r.end.x - 1, r.position.y), Vector2i(r.position.x, r.end.y - 1), r.end - Vector2i.ONE]
		for c in corners:
			if rng.randf() < 0.45 or busy.has(c) or not L["walk"].has(c):
				continue
			var pr: Array = CORNER[rng.randi() % CORNER.size()]
			out.append({"tile": c, "prop": pr})
			if bool(pr[2]):
				L["walk"].erase(c)                   # it stands in the way: off the walking grid
				(L["tiles"][rn] as Array).erase(c)
				if L.has("adj"):
					L["adj"].erase(c)
					for t2 in L["adj"]:
						(L["adj"][t2] as Array).erase(c)
	return out

## one prop: a cut-out standing upright and turning to the camera, its foot on the floor, a soft shadow under it
static func prop(parent: Node, file_h: Array, at: Vector3, blob: Texture2D) -> Node3D:
	var root := Node3D.new()
	root.position = at
	var tex: Texture2D = load(PROP % String(file_h[0]))
	var h := float(file_h[1])
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = h / float(tex.get_height())
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.shaded = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.position.y = h * 0.5
	root.add_child(s)
	var sh := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var w := float(tex.get_width()) * s.pixel_size
	qm.size = Vector2(w * 1.1, w * 0.7)
	qm.orientation = PlaneMesh.FACE_Y
	sh.mesh = qm
	sh.position.y = 0.03
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = blob
	sm.albedo_color = Color(0, 0, 0, 0.6)
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sh.material_override = sm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sh)
	parent.add_child(root)
	return root
