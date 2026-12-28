extends RefCounted
## The environment kit in Godot: modular pieces built in Blender (tools/env/env_kit.py) on the
## game's 2 m grid, one GLB per style (assets/env/<style>/kit.glb), dressed by EnvMaterials.
##
##   var info := EnvKit.build_grid(parent, "derelict", walk, doors, {"gantry": g, "drops": d})
##   EnvKit.lamp(parent, "derelict", "lamp", xform, Color(1, 0.62, 0.25))
##   EnvKit.cutaway(info, focus, cam.global_position, delta)     # walls in front sink into their sills
##
## Piece conventions (Godot axes; see tools/env/env_kit.py): floor tiles centred on the tile, walking
## surface at y = 0; edge pieces run along X centred on the tile edge; wall-mounted pieces stick
## out to +Z from the wall face; drop_lip has the floor on +Z; door is one sliding leaf.

const EnvMaterials = preload("res://src/render/EnvMaterials.gd")

const TILE := 2.0
const WALL_H := 2.5
const WALL_T := 0.3
const SILL_H := 0.32
const DOOR_W := 1.24
const KIT := "res://assets/env/%s/kit.glb"
const PIECES := ["floor", "floor_grate", "wall", "wall_b", "wall_corner", "doorway", "door", "wall_broken",
	"wall_sill", "pillar", "beam", "pipe_run", "cable_bundle", "gantry", "drop_lip", "lamp", "lamp_hang"]
## where the bulb sits in a lamp piece (the light goes there)
const BULB := {"lamp": Vector3(0, -0.03, 0.4), "lamp_hang": Vector3(0, -0.76, 0)}
## the glow far down a drop, per style (as RuinStone.PIT_GLOW, with the races added)
const PIT_GLOW := {"derelict": Color(0.25, 0.35, 0.9), "station": Color(1.0, 0.5, 0.15), "mine": Color(0.2, 0.9, 1.0),
	"brig": Color(0.9, 0.15, 0.1), "temple": Color(0.3, 0.9, 0.8), "terran": Color(0.3, 0.5, 1.0),
	"vaurak": Color(1.0, 0.25, 0.1), "krellid": Color(0.6, 0.9, 0.2), "sylvari": Color(0.3, 0.9, 0.6),
	"aethel": Color(0.7, 0.45, 1.0), "oort": Color(1.0, 0.5, 0.2), "pyre": Color(1.0, 0.35, 0.05)}
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static var _meshes := {}

static func available(style: String) -> bool:
	return ResourceLoader.exists(KIT % EnvMaterials.base_style(style))

## every piece of a style as a mesh with the style's materials in it (cached)
static func meshes(style: String) -> Dictionary:
	if _meshes.has(style):
		return _meshes[style]
	var out := {}
	if available(style):
		var root: Node = (load(KIT % EnvMaterials.base_style(style)) as PackedScene).instantiate()
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var nm := String(mi.name)
			var key := nm if nm in PIECES else String(mi.get_parent().name)
			if key in PIECES and (mi as MeshInstance3D).mesh:
				out[key] = EnvMaterials.dress_mesh((mi as MeshInstance3D).mesh, style)
		root.free()
	_meshes[style] = out
	return out

static func mesh(style: String, piece: String) -> Mesh:
	return meshes(style).get(piece)

static func put(parent: Node, style: String, piece: String, xf: Transform3D) -> MeshInstance3D:
	var m := mesh(style, piece)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.transform = xf
	mi.name = piece
	parent.add_child(mi)
	return mi

static func tile3(tl: Vector2i) -> Vector3:
	return Vector3((tl.x + 0.5) * TILE, 0.0, (tl.y + 0.5) * TILE)

## the transform for an edge piece between tile tl and its neighbour tl + dv; with face, the piece's
## +Z (its front: lamp, pipes, a drop lip's floor side) turns back towards tl
static func edge_xf(tl: Vector2i, dv: Vector2i, face := false, y := 0.0) -> Transform3D:
	var e := (Vector2(tl) + Vector2(0.5, 0.5) + Vector2(dv) * 0.5) * TILE
	var a := atan2(-float(dv.x), -float(dv.y)) if face else (PI * 0.5 if dv.x != 0 else 0.0)
	return Transform3D(Basis(Vector3.UP, a), Vector3(e.x, y, e.y))

static func _dk(a: Vector2i, b: Vector2i) -> String:
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		var s := a
		a = b
		b = s
	return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y]

## Build floors, walls, doorways, corners, gantries and drop lips for a grid:
##   walk:  {Vector2i: space name} (spaces named "HALL" get grates); doors: [[a, b], ...]
##   opts:  gantry {tile: true}, drops {tile: true}, seed (int), dress (pipes/cables on walls, default true),
##          broken (share of walls that are broken, default 0.06), batch (MultiMesh per piece, default true)
## Returns {walls: [{mm, i, tf, h}] (for cutaway), doors: {key: [leaf_a, leaf_b, axis, pos, open]}, nodes: [...]}
static func build_grid(parent: Node3D, style: String, walk: Dictionary, doors: Array, opts: Dictionary = {}) -> Dictionary:
	var gantry: Dictionary = opts.get("gantry", {})
	var drops: Dictionary = opts.get("drops", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opts.get("seed", 1))
	var dress := bool(opts.get("dress", true))
	var broken := float(opts.get("broken", 0.06))
	var batches := {}               # piece -> [Transform3D]
	var walls: Array = []           # [piece, xf, place in its batch] for the cutaway
	var hung: Array = []            # pipes and cables: they go when the wall they hang on is lowered
	var door_set := {}
	for d in doors:
		door_set[_dk(d[0], d[1])] = true
	var add := func(piece: String, xf: Transform3D) -> void:
		if not batches.has(piece):
			batches[piece] = []
		(batches[piece] as Array).append(xf)
	var vert_count := {}            # grid vertex -> [horizontal walls, vertical walls]
	var info := {"walls": [], "doors": {}, "nodes": []}
	for tl in walk:
		var t3 := tile3(tl)
		if gantry.has(tl):
			var along_x := walk.has(tl + Vector2i(1, 0)) or walk.has(tl + Vector2i(-1, 0))
			add.call("gantry", Transform3D(Basis(Vector3.UP, 0.0 if along_x else PI * 0.5), t3))
		else:
			add.call("floor_grate" if String(walk[tl]) == "HALL" else "floor", Transform3D(Basis(Vector3.UP, PI * 0.5 * (rng.randi() % 4)), t3))
		for dv in DIRS:
			var nb: Vector2i = tl + dv
			var other: String = walk.get(nb, "")
			if gantry.has(tl) and (drops.has(nb) or other == ""):
				continue                               # railings are part of the gantry
			if drops.has(nb):
				if not gantry.has(tl):
					add.call("drop_lip", edge_xf(tl, dv, true))
					add.call("wall", edge_xf(tl, dv, false, -WALL_H - 0.3))     # the shaft's side below the lip
				continue
			if other == String(walk[tl]) or gantry.has(nb):
				continue
			if other != "" and (dv.x < 0 or dv.y < 0):
				continue                               # a shared edge is built once, from its first side
			var piece := "wall"
			if door_set.has(_dk(tl, nb)):
				piece = "doorway"
			elif rng.randf() < broken:
				piece = "wall_broken"
			elif rng.randf() < 0.35:
				piece = "wall_b"
			var xf := edge_xf(tl, dv)
			add.call(piece, xf)
			if piece != "doorway":
				add.call("wall_sill", xf)              # the wall sinks into its sill when cut away
				walls.append([piece, xf, (batches[piece] as Array).size() - 1])
			else:
				var axis := Vector3(1, 0, 0) if dv.x == 0 else Vector3(0, 0, 1)
				var la := put(parent, style, "door", Transform3D(xf.basis, xf.origin - axis * DOOR_W * 0.25))
				var lb := put(parent, style, "door", Transform3D(xf.basis, xf.origin + axis * DOOR_W * 0.25))
				info["doors"][_dk(tl, nb)] = [la, lb, axis, xf.origin, 0.0]
			# corners: count walls meeting at each grid vertex
			var a: Vector2i
			var b: Vector2i
			if dv.x != 0:
				a = Vector2i(tl.x + (1 if dv.x > 0 else 0), tl.y)
				b = a + Vector2i(0, 1)
			else:
				a = Vector2i(tl.x, tl.y + (1 if dv.y > 0 else 0))
				b = a + Vector2i(1, 0)
			for v in [a, b]:
				if not vert_count.has(v):
					vert_count[v] = [0, 0]
				vert_count[v][0 if dv.y != 0 else 1] += 1
			# dressing on the room side of a plain wall
			if dress and piece in ["wall", "wall_b"] and other == "" and rng.randf() < 0.45:
				var fx := edge_xf(tl, dv, true)
				var off := -fx.basis.z * 0.0 + fx.basis.z * (WALL_T * 0.5 + 0.02)
				var pc := "pipe_run" if rng.randf() < 0.6 else "cable_bundle"
				add.call(pc, Transform3D(fx.basis, fx.origin + off + Vector3(0, 1.85 if pc == "pipe_run" else 2.2, 0)))
				hung.append([pc, (batches[pc] as Array).size() - 1, (batches[pc] as Array)[-1], xf.origin])
	# a drop's open sides (onto nothing): the shaft wall, down from the floor and up as a parapet
	for tl in drops:
		for dv in DIRS:
			var nb: Vector2i = tl + dv
			if walk.has(nb) or drops.has(nb):
				continue
			var xf := edge_xf(tl, dv)
			add.call("wall", Transform3D(xf.basis, xf.origin + Vector3(0, -WALL_H - 0.3, 0)))
			add.call("wall_sill", xf)
			add.call("drop_lip", edge_xf(nb, -dv, true))
	for v in vert_count:
		var c: Array = vert_count[v]
		if c[0] + c[1] >= 1 and not (c[0] == 2 and c[1] == 0) and not (c[1] == 2 and c[0] == 0):
			add.call("wall_corner", Transform3D(Basis(), Vector3(v.x * TILE, 0, v.y * TILE)))
	# one MultiMesh per piece (a few draw calls per piece, whatever the size of the floor)
	var mmi_for := {}
	for piece in batches:
		var m := mesh(style, piece)
		if m == null:
			continue
		var tfs: Array = batches[piece]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = tfs.size()
		for k in tfs.size():
			mm.set_instance_transform(k, tfs[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = piece
		mmi.multimesh = mm
		if piece in ["floor", "floor_grate", "wall_sill", "drop_lip"]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # receivers only: cheaper shadow passes
		parent.add_child(mmi)
		mmi_for[piece] = mm
		info["nodes"].append(mmi)
	for w in walls:
		var mm: MultiMesh = mmi_for.get(w[0])
		if mm == null:
			continue
		# (the place each wall was given when it was added: a shaft's side walls share the list, so counting along went wrong)
		info["walls"].append({"mm": mm, "i": int(w[2]), "tf": w[1], "h": 1.0})
	info["hung"] = []
	for w in hung:
		if mmi_for.has(w[0]):
			info["hung"].append({"mm": mmi_for[w[0]], "i": int(w[1]), "tf": w[2], "at": w[3], "off": false})
	return info

## Opt-in (--envkit): swap a built Ship3D deck's floor plates, grates, wall segments and door pieces
## for this kit. Ship3D.set_door keeps working: it moves our door leaves (same layout of deck.doors).
## Painted rooms are left alone. The info goes in deck meta "env_info" for cutaway().
static func dress_deck(deck: Node3D, L: Dictionary, style: String) -> Dictionary:
	if not available(style):
		return {}
	var painted: Dictionary = deck.get("painted") if deck.get("painted") != null else {}
	var walk := {}
	for tl in L["walk"]:
		if not painted.has(L["walk"][tl]):
			walk[tl] = L["walk"][tl]
	var info := build_grid(deck, style, walk, L["doors"], {"gantry": L.get("gantry", {}), "drops": L.get("drops", {}),
		"seed": absi(hash(String(L.get("seed", style))))})
	# doors we rebuilt: their old frame and leaves go, ours take their place in deck.doors
	var dd: Dictionary = deck.get("doors") if deck.get("doors") != null else {}
	var gone := {}
	var spots: Array = []
	for k in info["doors"]:
		if dd.has(k):
			var d: Array = dd[k]
			for i in 2:
				if d[i] is Node:
					gone[d[i]] = true
			d[0] = info["doors"][k][0]
			d[1] = info["doors"][k][1]
			spots.append(Vector3(d[3]))
	for c in deck.get_children():
		var sp := String(c.scene_file_path)
		if gone.has(c):
			c.queue_free()
		elif sp.ends_with("door_frame.glb"):
			for p in spots:
				if (c as Node3D).position.distance_to(p) < 0.05:
					c.queue_free()
		elif sp.ends_with("floor_plate.glb") or sp.ends_with("floor_grate.glb") or sp.ends_with("wall_segment.glb"):
			if walk.has(Vector2i(floori((c as Node3D).position.x / TILE), floori((c as Node3D).position.z / TILE))) or sp.ends_with("wall_segment.glb"):
				c.queue_free()
	if not (L.get("drops", {}) as Dictionary).is_empty():
		pit(deck, style, L["drops"])
	deck.set_meta("env_info", info)
	return info

## every wall at one height (1 = full, 0.5 = the old 1.25 m ship walls); for views without a cutaway
static func set_wall_height(info: Dictionary, h: float) -> void:
	for w in info.get("walls", []):
		w["h"] = h
		var tf: Transform3D = w["tf"]
		(w["mm"] as MultiMesh).set_instance_transform(int(w["i"]), Transform3D(tf.basis.scaled(Vector3(1, h, 1)), tf.origin))

## Lower the walls between the camera and the focus into their sills (RuinStone.cutaway's rule),
## raise the rest. A wall at h = 0.12 is hidden inside its sill.
const CUT_H := 0.12
const LOW_H := 0.15            # a ruin's lowered walls are a kerb: the room keeps its edges and nobody's feet are hidden (they seemed to stand in the wall)
## does this wall hide floor behind it from a camera on side dir (a step in tiles)? steady = {walk, dir}
static func hides(o: Vector3, steady: Dictionary) -> bool:
	var dir: Vector2i = steady["dir"]
	var q := Vector2(o.x, o.z) / TILE
	var along := q.x if dir.x != 0 else q.y
	if absf(along - roundf(along)) > 0.2:
		return false                       # it runs along the view: it hides nothing
	var back := q - Vector2(dir) * 0.5
	return (steady["walk"] as Dictionary).has(Vector2i(floori(back.x), floori(back.y)))

static func cutaway(info: Dictionary, focus: Vector3, cam_pos: Vector3, delta: float, steady := {}) -> void:
	var to_cam := Vector3(cam_pos.x - focus.x, 0.0, cam_pos.z - focus.z)
	if to_cam.length() < 0.01:
		return
	to_cam = to_cam.normalized()
	var k := 1.0 if delta <= 0.0 else 1.0 - exp(-delta * 8.0)
	if not steady.is_empty():
		for w in info.get("hung", []):
			var off := hides(w["at"], steady)
			if off != bool(w["off"]):
				w["off"] = off
				var ht: Transform3D = w["tf"]
				(w["mm"] as MultiMesh).set_instance_transform(int(w["i"]), Transform3D(ht.basis.scaled(Vector3.ONE * (0.001 if off else 1.0)), ht.origin))
	for w in info["walls"]:
		var tf: Transform3D = w["tf"]
		var v := Vector3(tf.origin.x - focus.x, 0.0, tf.origin.z - focus.z)
		var along := v.dot(to_cam)
		var lateral := (v - to_cam * along).length()
		var want := CUT_H if (along > 0.6 and along < 10.0 and lateral < 8.0) else float(info.get("max_h", 1.0))
		if not steady.is_empty():
			want = LOW_H if hides(tf.origin, steady) else 1.0
		var h := lerpf(float(w["h"]), want, k)
		if absf(h - float(w["h"])) < 0.002 and absf(h - want) < 0.002:
			continue
		w["h"] = h
		(w["mm"] as MultiMesh).set_instance_transform(int(w["i"]), Transform3D(tf.basis.scaled(Vector3(1, h, 1)), tf.origin))

## a practical lamp: the housing piece, a key light shaped by a spot cone (with shadows), a small
## omni for the housing's own glow, a faint bounce from the floor below, and the additive light cone
## tinted to match. Returns {node, key, glow, bounce, bulb_pos}.
static func lamp(parent: Node3D, style: String, piece: String, xf: Transform3D, col: Color, energy: float = 2.4, shadows: bool = true) -> Dictionary:
	var root := Node3D.new()
	root.transform = xf
	root.name = piece
	parent.add_child(root)
	var mi := put(root, style, piece, Transform3D())
	if mi:
		var m := mi.mesh
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			if mat == null:
				continue
			if mat.resource_name == "cone":
				mi.set_surface_override_material(s, EnvMaterials.cone_material(col, 0.16 if piece == "lamp" else 0.2))
			elif mat.resource_name == "bulb":
				var b := StandardMaterial3D.new()
				b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				b.albedo_color = col.lightened(0.55) * 2.2
				mi.set_surface_override_material(s, b)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulb: Vector3 = BULB.get(piece, Vector3.ZERO)
	var key := SpotLight3D.new()
	key.position = bulb
	key.light_color = col
	key.light_energy = energy
	key.spot_range = 9.0
	key.spot_angle = 70.0
	key.spot_angle_attenuation = 0.8
	key.spot_attenuation = 1.4
	key.shadow_enabled = shadows
	key.shadow_bias = 0.04
	# wall lamps throw their light down and out into the room; hanging lamps straight down
	key.rotation = Vector3(-deg_to_rad(62.0), PI, 0) if piece == "lamp" else Vector3(-PI * 0.5, 0, 0)
	root.add_child(key)
	var glow := OmniLight3D.new()            # the housing and the wall round it
	glow.position = bulb
	glow.light_color = col
	glow.light_energy = energy * 0.45
	glow.omni_range = 3.4
	glow.omni_attenuation = 1.8
	root.add_child(glow)
	var bounce := OmniLight3D.new()          # the lit floor gives a little back (no GI in compatibility)
	var down := root.global_transform.origin.y + bulb.y if root.is_inside_tree() else xf.origin.y + bulb.y
	bounce.position = bulb + Vector3(0, -down + 0.4, 0) + (Vector3(0, 0, 1.2) if piece == "lamp" else Vector3.ZERO)
	bounce.light_color = col.lerp(Color(0.6, 0.6, 0.65), 0.5)
	bounce.light_energy = energy * 0.12
	bounce.omni_range = 4.5
	bounce.light_specular = 0.0
	root.add_child(bounce)
	return {"node": root, "key": key, "glow": glow, "bounce": bounce, "bulb_pos": root.transform * bulb}

## the drop: darkness, haze sheets at falling depths (a fake for volumetric fog, which compatibility
## lacks) and a far glow, under every drop tile; plus a light coming up from below
static func pit(parent: Node3D, style: String, drops: Dictionary, depth := 7.0) -> Node3D:
	var root := Node3D.new()
	root.name = "pit"
	parent.add_child(root)
	if drops.is_empty():
		return root
	var col: Color = PIT_GLOW.get(style, PIT_GLOW.get(EnvMaterials.base_style(style), Color(0.3, 0.3, 0.4)))
	var tls: Array = drops.keys()
	# the far floor of the drop, tile by tile, faintly lit by its own glow
	var far := StandardMaterial3D.new()
	far.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	far.albedo_color = col * 0.06
	var pm := PlaneMesh.new()
	pm.size = Vector2(TILE, TILE)
	pm.material = far
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pm
	mm.instance_count = tls.size()
	for k in tls.size():
		mm.set_instance_transform(k, Transform3D(Basis(), tile3(tls[k]) + Vector3(0, -depth, 0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	# haze: soft round sheets of glow at falling depths, one per drop tile and a little larger, so
	# they overlap into one cloud with no tile edges (no volumetric fog in compatibility)
	var haze := StandardMaterial3D.new()
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	haze.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	haze.albedo_texture = _soft_tex()
	haze.albedo_color = Color(col.r, col.g, col.b, 0.07)
	var qm := PlaneMesh.new()
	qm.size = Vector2(TILE * 1.9, TILE * 1.9)
	qm.material = haze
	var hm := MultiMesh.new()
	hm.transform_format = MultiMesh.TRANSFORM_3D
	hm.mesh = qm
	var depths := [-1.2, -2.6, -4.2]
	hm.instance_count = tls.size() * depths.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = tls.size()
	for k in tls.size():
		for j in depths.size():
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2))
			hm.set_instance_transform(k * depths.size() + j, Transform3D(b, tile3(tls[k]) + Vector3(rng.randf_range(-0.3, 0.3), float(depths[j]), rng.randf_range(-0.3, 0.3))))
	var hmi := MultiMeshInstance3D.new()
	hmi.multimesh = hm
	hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(hmi)
	var c := Vector3.ZERO
	for t in tls:
		c += tile3(t)
	c /= float(tls.size())
	var up := OmniLight3D.new()                  # rim light up the gantry from the depths
	up.position = c + Vector3(0, -4.0, 0)
	up.light_color = col
	up.light_energy = 0.9
	up.omni_range = 6.5
	up.omni_attenuation = 1.6
	root.add_child(up)
	return root

## a reflection probe over a room (measured: ReflectionProbe renders in compatibility), so wet floors
## and iron catch the lamps and the lit walls instead of the flat ambient colour. Updated once.
static func room_probe(parent: Node3D, centre: Vector3, size: Vector3) -> ReflectionProbe:
	var rp := ReflectionProbe.new()
	rp.position = centre + Vector3(0, 1.2, 0)
	rp.size = size
	rp.box_projection = true
	rp.interior = true
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	rp.intensity = 1.0
	parent.add_child(rp)
	return rp

static var _soft: Texture2D
static func _soft_tex() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.45))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_soft = gt
	return _soft

static func clear_cache() -> void:
	_meshes.clear()
	EnvMaterials.clear_cache()
