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
	var cut: Array = []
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
			cut.append({"mm": mm, "i": k, "tf": tf[k], "h": 1.0})
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		deck.add_child(mi)
	deck.set_meta("cut_walls", cut)

# --- cutaway: walls between the camera and the squad lower, so nobody is ever hidden ----------------
const CUT_H := 0.18               # a lowered wall keeps a low sill, so the room still reads
## every wall, whichever way it was built (stone multimesh rows, or the ship kit's wall pieces)
static func cut_walls(deck: Node3D) -> Array:
	if deck.has_meta("cut_walls"):
		return deck.get_meta("cut_walls")
	var cut: Array = []
	for c in deck.get_children():
		if String(c.scene_file_path).ends_with("wall_segment.glb"):
			cut.append({"node": c, "h": 1.0})
	deck.set_meta("cut_walls", cut)
	return cut

## lower the walls in front of the focus (on the camera's side, within reach of the view), raise the rest
static func cutaway(deck: Node3D, focus: Vector3, cam_pos: Vector3, delta: float, steady := {}) -> void:
	var to_cam := Vector3(cam_pos.x - focus.x, 0.0, cam_pos.z - focus.z)
	if to_cam.length() < 0.01:
		return
	to_cam = to_cam.normalized()
	var k := 1.0 - exp(-delta * 8.0)
	for w in cut_walls(deck):
		var pos: Vector3 = (w["tf"] as Transform3D).origin if w.has("tf") else (w["node"] as Node3D).position
		var v := Vector3(pos.x - focus.x, 0.0, pos.z - focus.z)
		var along := v.dot(to_cam)
		var lateral := (v - to_cam * along).length()
		var front := along > 0.6 and along < 10.0 and lateral < 8.0
		if not steady.is_empty():
			front = preload("res://src/render/EnvKit.gd").hides(pos, steady)
		var want := (0.24 if not steady.is_empty() else CUT_H) if front else 1.0
		var h := lerpf(float(w["h"]), want, k)
		if absf(h - float(w["h"])) < 0.002 and absf(h - want) < 0.002:
			continue
		w["h"] = h
		if w.has("tf"):
			var tf: Transform3D = w["tf"]
			var b := tf.basis.scaled(Vector3(1, h, 1))
			(w["mm"] as MultiMesh).set_instance_transform(int(w["i"]), Transform3D(b, Vector3(tf.origin.x, Ship3D.WALL_H * 0.5 * h, tf.origin.z)))
		else:
			(w["node"] as Node3D).scale.y = h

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
	for s in L.get("slabs", []):
		b[Vector2i(s["tile"])] = true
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
			if bool(pr[2]) and not _can_block(L, c):
				continue                                # it would cut something off: no prop here
			out.append({"tile": c, "prop": pr})
			if bool(pr[2]):
				_block(L, rn, c)                     # it stands in the way: off the walking grid
	return out

## waist-high walls out in the bigger rooms (owner, 30 Dec: "with cover"): nobody walks through one, everybody sees
## over it, and a shot from the far side stops in it. Kept off the doors and away from each other, so nothing is cut off.
static func place_cover(L: Dictionary, parent: Node, deck: Node3D, style: String) -> Array:
	var EnvKit = load("res://src/render/EnvKit.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(L.get("seed", "")) + "|cover")
	var busy := busy_tiles(L)
	var low := {}
	var out: Array = []
	var hall := String((L.get("hall", {}) as Dictionary).get("room", ""))
	for rn in L["rooms"]:
		var r: Rect2i = L["rooms"][rn]
		if rn == "R1" or rn == hall or mini(r.size.x, r.size.y) < 4:
			continue
		var cells: Array = []
		for y in range(r.position.y + 1, r.end.y - 1):
			for x in range(r.position.x + 1, r.end.x - 1):
				cells.append(Vector2i(x, y))
		for k in range(cells.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var c0: Vector2i = cells[k]
			cells[k] = cells[j]
			cells[j] = c0
		var most := clampi(r.size.x * r.size.y / 12, 1, 4)
		for c in cells:
			if most <= 0:
				break
			var ok: bool = L["walk"].has(c) and not busy.has(c) and not L.get("high", {}).has(c)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var n: Vector2i = c + Vector2i(dx, dy)
					ok = ok and not low.has(n) and L["walk"].has(n) and String(L["walk"][n]) == String(rn)
			for dr in L["doors"]:
				ok = ok and Vector2(dr[0]).distance_to(Vector2(c)) > 1.5 and Vector2(dr[1]).distance_to(Vector2(c)) > 1.5
			if not ok:
				continue
			most -= 1
			low[c] = true
			_block(L, rn, c)
			var mi := MeshInstance3D.new()
			var ms: Mesh = EnvKit.mesh(style, "wall") if style != "" else null
			var at: Vector3 = deck.tile3(Vector2(c))
			if ms != null:
				var bb := ms.get_aabb()
				mi.mesh = ms
				mi.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 * rng.randi_range(0, 1)) * Basis.from_scale(Vector3(0.94, 1.05 / bb.size.y, 2.0)), Vector3.ZERO)
				mi.position = at - mi.transform.basis * Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
			else:
				var bm := BoxMesh.new()
				bm.size = Vector3(1.85, 1.0, 0.8)
				var mt := StandardMaterial3D.new()
				mt.albedo_color = Color(0.42, 0.44, 0.5)
				mt.roughness = 0.9
				bm.material = mt
				mi.mesh = bm
				mi.position = at + Vector3(0, 0.5, 0)
				mi.rotation.y = PI * 0.5 * rng.randi_range(0, 1)
			parent.add_child(mi)
			out.append({"tile": c, "node": mi})
	L["low"] = low
	return out

static func _block(L: Dictionary, rn: String, c: Vector2i) -> void:
	L["walk"].erase(c)
	(L["tiles"][rn] as Array).erase(c)
	if L.has("adj"):
		L["adj"].erase(c)
		for t2 in L["adj"]:
			(L["adj"][t2] as Array).erase(c)

## would taking this tile off the grid leave every walkable tile reachable from the entrance?
static func _can_block(L: Dictionary, c: Vector2i) -> bool:
	var RG = load("res://src/sim/RuinGen.gd")
	var trial := {"walk": L["walk"].duplicate(), "adj": {}}
	trial["walk"].erase(c)
	for t in L["adj"]:
		if t != c:
			trial["adj"][t] = (L["adj"][t] as Array).filter(func(x): return x != c)
	var start: Vector2i = L["console"]["R1"]
	var reach: Dictionary = RG.reachable(trial, start)
	return reach.size() == (trial["walk"] as Dictionary).size()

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


## the drops (SpaceDungeon floors): a hull breach shows the stars far below, a reactor shaft glows
## orange, a coolant channel cyan, a slaver drop shaft red. The walls Ship3D puts along their edges
## are the gantries' parapets.
const PIT_GLOW := {"derelict": Color(0.25, 0.35, 0.9), "station": Color(1.0, 0.5, 0.15), "mine": Color(0.2, 0.9, 1.0), "brig": Color(0.9, 0.15, 0.1)}
static func pits(deck: Node3D, L: Dictionary) -> void:
	var drops: Dictionary = L.get("drops", {})
	if drops.is_empty():
		return
	var col: Color = PIT_GLOW.get(String(L.get("theme", "")), Color(0.3, 0.3, 0.4))
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.01, 0.012, 0.02)
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var glow := StandardMaterial3D.new()
	glow.albedo_color = col * 0.15
	glow.emission_enabled = true
	glow.emission = col
	glow.emission_energy_multiplier = 0.35
	if String(L.get("theme", "")) == "derelict":
		glow.emission_texture = _stars()            # a hull breach: open space far below
		glow.emission_energy_multiplier = 1.2
		glow.uv1_triplanar = true
		glow.uv1_world_triplanar = true
		glow.uv1_scale = Vector3(0.12, 0.12, 0.12)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tls: Array = drops.keys()
	for part in [["walls", dark], ["glow", glow]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		if part[0] == "walls":
			var bm := BoxMesh.new()
			bm.size = Vector3(Ship3D.TILE, 0.1, Ship3D.TILE)
			bm.material = part[1]
			mm.mesh = bm
		else:
			var pm := PlaneMesh.new()
			pm.size = Vector2(Ship3D.TILE, Ship3D.TILE)
			pm.material = part[1]
			mm.mesh = pm
		mm.instance_count = tls.size()
		for k in tls.size():
			var y := -0.06 if part[0] == "walls" else -6.0
			mm.set_instance_transform(k, Transform3D(Basis(), deck.tile3(Vector2(tls[k])) + Vector3(0, y, 0)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		deck.add_child(mi)
		if part[0] == "walls":
			mi.visible = false                  # open to the drop: only the far glow shows


static var _star_tex: Texture2D
static func _stars() -> Texture2D:
	if _star_tex == null:
		var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
		img.fill(Color(0.01, 0.015, 0.04))
		var rng := RandomNumberGenerator.new()
		rng.seed = 4242
		for k in 70:
			var b := rng.randf_range(0.4, 1.0)
			img.set_pixel(rng.randi() % 128, rng.randi() % 128, Color(b, b, b * 1.1))
		_star_tex = ImageTexture.create_from_image(img)
	return _star_tex


## floor grime (with the env kit): soft dark blotches of different sizes and strengths over about a
## third of the floor tiles, so the one floor piece stops reading as a repeated grid. One MultiMesh.
static func grime(deck: Node3D, L: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(L.get("seed", "")) + "|grime")
	var spots: Array = []
	for tl in L["walk"]:
		if rng.randf() < 0.35 and not (L.get("gantry", {}) as Dictionary).has(tl):
			spots.append(tl)
	if spots.is_empty():
		return
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	qm.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://src/render/SpaceMood.gd").halo_tex()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	qm.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = qm
	mm.instance_count = spots.size()
	for k in spots.size():
		var tl: Vector2i = spots[k]
		var sz := rng.randf_range(1.0, 3.0)
		var at: Vector3 = deck.tile3(Vector2(tl)) + Vector3(rng.randf_range(-0.7, 0.7), 0.015 + 0.001 * (k % 7), rng.randf_range(-0.7, 0.7))
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sz, 1, sz * rng.randf_range(0.6, 1.0))), at))
		var dk := rng.randf_range(0.02, 0.08)
		mm.set_instance_color(k, Color(dk, dk * 0.95, dk * 0.85, rng.randf_range(0.25, 0.55)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck.add_child(mi)

## a low cool fill from the camera's side, so the front half of a room never falls to black
## (the compatibility renderer has no GI); no shadows, so it costs almost nothing
static func fill_light(parent: Node) -> DirectionalLight3D:
	var d := DirectionalLight3D.new()
	d.light_color = Color(0.55, 0.62, 0.8)
	d.light_energy = 0.22
	d.shadow_enabled = false
	parent.add_child(d)
	return d

## calm the env kit's floor and wall materials for a style (the placeholder textures carry a strong
## lattice that fights the figures): softer relief, a bigger repeat, a darker, flatter tone.
## Changes the cached kit materials once, so ruins and boarding both get it. --busykit skips it.
static func calm_kit(style: String) -> void:
	if "--busykit" in OS.get_cmdline_user_args():
		return
	for slot in ["floor", "wall"]:
		var m := preload("res://src/render/EnvMaterials.gd").material(style, slot) as StandardMaterial3D
		if m == null or m.has_meta("calm"):
			continue
		m.set_meta("calm", true)
		if String(m.get_meta("source", "")) == "gemini":
			# a painted texture (round 7): keep the paint, only lift the floor a touch so the figures read
			# against it and soften its relief; no contrast cut, no change of scale
			m.normal_scale *= 0.6
			if slot == "floor" and m.albedo_texture:
				# bring every race's deck to the same middle brightness (a pale deck is not lifted, a dark one is)
				var img2 := m.albedo_texture.get_image()
				if img2:
					img2 = img2.duplicate()
					if img2.is_compressed():
						img2.decompress()
					var sum := 0.0
					var n := 0
					for y in range(0, img2.get_height(), 16):
						for x in range(0, img2.get_width(), 16):
							sum += img2.get_pixel(x, y).get_luminance()
							n += 1
					var mean := sum / maxf(1.0, float(n))
					var f := clampf(0.34 / maxf(0.05, mean), 0.8, 1.12)        # a gentle lift at most: past ~1.1 a pale deck washes out under the forge light
					m.albedo_color = m.albedo_color * Color(f, f, f * 1.03)
					m.set_meta("lift", f)
			continue
		if m.albedo_texture:                         # half the texture's contrast: the lattice lines fade into the plate
			var img := m.albedo_texture.get_image()
			if img:
				img = img.duplicate()
				if img.is_compressed():
					img.decompress()
				img.clear_mipmaps()
				img.adjust_bcs(1.0, 0.5, 0.85)
				img.generate_mipmaps()
				m.albedo_texture = ImageTexture.create_from_image(img)
		m.normal_scale *= 0.3                        # the lattice relief catches every lamp: keep a hint of it
		m.uv1_scale = m.uv1_scale * 0.5              # half as many lattice lines per metre
		var g := 0.62 if slot == "wall" else 0.75    # walls sit behind the figures: darker still
		m.albedo_color = Color(m.albedo_color.r * g, m.albedo_color.g * g, m.albedo_color.b * g * 1.04)
		if slot == "wall":                           # matte walls: no glints off the lattice behind a fighter
			m.roughness_texture = null
			m.roughness = 0.8

## Low walls for a view that looks down from far off (boarding): every kit wall, corner, doorway frame
## and door leaf at cap × full height (0.6 = 1.5 m), the wall dressing above that height hidden, and
## the cutaway told to raise walls no higher. Nothing tall left at the screen edges to lean over a figure.
static func low_kit(info: Dictionary, cap: float) -> void:
	if info.is_empty():
		return
	info["max_h"] = cap
	preload("res://src/render/EnvKit.gd").set_wall_height(info, cap)
	for n in info.get("nodes", []):
		var mmi := n as MultiMeshInstance3D
		if mmi == null:
			continue
		if _piece(mmi) in ["pipe_run", "cable_bundle"]:
			mmi.visible = false
		elif _piece(mmi) in ["wall_corner", "doorway"]:
			var mm := mmi.multimesh
			for k in mm.instance_count:
				var tf := mm.get_instance_transform(k)
				mm.set_instance_transform(k, Transform3D(tf.basis.scaled(Vector3(1, cap, 1)), tf.origin))
	for k in info.get("doors", {}):
		for i in 2:
			var leaf = info["doors"][k][i]
			if leaf is Node3D:
				(leaf as Node3D).scale.y = cap

## The old ship kit's floor pieces (art/3d/items floor_plate / floor_grate) in place of the env kit's
## floor on a boarded deck: plain blue-grey steel plates with dark seams, nothing busy behind the
## figures (the kit floor has its lattice in its shape, not only its texture). Only this deck's
## floor MultiMeshes change; the kit's walls stay.
static func clean_floor(info: Dictionary, style: String = "") -> void:
	var paint: Material = null
	if style != "" and not "--plainplates" in OS.get_cmdline_user_args():
		var fm := preload("res://src/render/EnvMaterials.gd").material(style, "floor") as StandardMaterial3D
		if fm and String(fm.get_meta("source", "")) == "gemini":
			paint = fm                               # round 7: the race's painted deck on the flat plates
	for n in info.get("nodes", []):
		var mmi := n as MultiMeshInstance3D
		if mmi == null or not _piece(mmi) in ["floor", "floor_grate"]:
			continue
		var m := _old_piece("floor_plate" if _piece(mmi) == "floor" else "floor_grate")
		if m:
			mmi.multimesh.mesh = m
			if paint and _piece(mmi) == "floor":
				mmi.material_override = paint

static var _old_pieces := {}
static func _old_piece(item: String) -> Mesh:
	if _old_pieces.has(item):
		return _old_pieces[item]
	var out: Mesh = null
	var path := "res://art/3d/items/%s.glb" % item
	if ResourceLoader.exists(path):
		var r: Node = (load(path) as PackedScene).instantiate()
		var mis := r.find_children("*", "MeshInstance3D", true, false)
		if mis.size() > 0:
			out = (mis[0] as MeshInstance3D).mesh
		r.free()
	_old_pieces[item] = out
	return out

static func _piece(mmi: MultiMeshInstance3D) -> String:
	return String(mmi.get_meta("piece", String(mmi.name)))

## Split each of the kit's deck-wide MultiMeshes into blocks of cell × cell metres. The compatibility
## renderer draws an object once more for every light that touches it, and one MultiMesh over the whole
## deck is touched by every lamp: the whole deck redrawn per lamp. In blocks, a lamp redraws only the
## blocks it reaches. The cutaway's wall list follows the instances to their new blocks.
static func chunk_kit(info: Dictionary, cell: float = 12.0) -> void:
	if info.is_empty():
		return
	var nodes: Array = []
	var remap := {}                                   # old MultiMesh -> {old index: [new MultiMesh, new index]}
	for n in info.get("nodes", []):
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			nodes.append(n)
			continue
		var mm := mmi.multimesh
		var groups := {}
		for k in mm.instance_count:
			var o := mm.get_instance_transform(k).origin
			var c := Vector2i(floori(o.x / cell), floori(o.z / cell))
			if not groups.has(c):
				groups[c] = []
			(groups[c] as Array).append(k)
		if groups.size() <= 1:
			nodes.append(mmi)
			continue
		var parent := mmi.get_parent()
		var piece := _piece(mmi)
		var rm := {}
		for c in groups:
			var idxs: Array = groups[c]
			var m2 := MultiMesh.new()
			m2.transform_format = MultiMesh.TRANSFORM_3D
			m2.mesh = mm.mesh
			m2.instance_count = idxs.size()
			for j in idxs.size():
				m2.set_instance_transform(j, mm.get_instance_transform(int(idxs[j])))
				rm[int(idxs[j])] = [m2, j]
			var n2 := MultiMeshInstance3D.new()
			n2.multimesh = m2
			n2.name = piece
			n2.set_meta("piece", piece)
			n2.transform = mmi.transform
			n2.cast_shadow = mmi.cast_shadow
			n2.visible = mmi.visible
			n2.material_override = mmi.material_override
			parent.add_child(n2)
			nodes.append(n2)
		remap[mm] = rm
		parent.remove_child(mmi)
		mmi.queue_free()
	for w in info.get("walls", []) + info.get("hung", []):
		if remap.has(w["mm"]):
			var e: Array = remap[w["mm"]][int(w["i"])]
			w["mm"] = e[0]
			w["i"] = e[1]
	info["nodes"] = nodes
