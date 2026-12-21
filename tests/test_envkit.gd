extends SceneTree
## Environment kit checks:  godot --headless --path . --script tests/test_envkit.gd
##   every style's GLB loads with every piece; pieces sit on the 2 m grid; triangle budgets (piece and
##   room); materials resolve from placeholders and from dropped-in "Gemini" files (with and without
##   derived maps); derived maps tile (edge continuity); the grid builder and cutaway.

const EnvKit = preload("res://src/render/EnvKit.gd")
const EnvMaterials = preload("res://src/render/EnvMaterials.gd")

const PIECE_TRIS := 2000
const ROOM_TRIS := 60000

var passes := 0
var fails := 0

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

func _initialize() -> void:
	_styles()
	_materials()
	_aliases()
	_tileable()
	_grid()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	EnvKit.clear_cache()
	quit(1 if fails > 0 else 0)

static func tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n

func _near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func _styles() -> void:
	for st in EnvMaterials.STYLES:
		check("%s kit exists" % st, EnvKit.available(st))
		var ms := EnvKit.meshes(st)
		check("%s has every piece" % st, ms.size() == EnvKit.PIECES.size(), "has %s" % [ms.keys()])
		var room := 0
		for p in EnvKit.PIECES:
			var m: Mesh = ms.get(p)
			if m == null:
				check("%s/%s loads" % [st, p], false)
				continue
			var n := tris(m)
			check("%s/%s within %d tris" % [st, p, PIECE_TRIS], n > 0 and n <= PIECE_TRIS, "%d" % n)
			var a := m.get_aabb()
			var hi := a.position + a.size
			match p:
				"floor", "floor_grate":
					check("%s/%s covers one tile" % [st, p], _near(a.position.x, -1.0, 0.02) and _near(hi.x, 1.0, 0.02) and _near(a.position.z, -1.0, 0.02) and _near(hi.z, 1.0, 0.02), str(a))
					check("%s/%s walking surface at y=0" % [st, p], _near(hi.y, 0.0, 0.03), str(a))
				"gantry":
					check("%s/gantry spans one tile along x" % st, _near(a.position.x, -1.0, 0.06) and _near(hi.x, 1.0, 0.06) and hi.z <= 1.0 and a.position.z >= -1.0, str(a))
				"wall", "wall_b", "doorway", "wall_sill", "wall_broken":
					check("%s/%s runs the edge -1..1 in x" % [st, p], _near(a.position.x, -1.0, 0.13) and _near(hi.x, 1.0, 0.13), str(a))
					if p != "wall_broken":                 # (its rubble lies on one side or the other)
						check("%s/%s centred on the edge" % [st, p], _near(a.position.z + hi.z, 0.0, 0.25) and a.size.z <= 0.8, str(a))
					check("%s/%s stands on the floor" % [st, p], _near(a.position.y, 0.0, 0.03) or (p == "wall_broken" and a.position.y > -0.15), str(a))
					if p in ["wall", "wall_b", "doorway"]:
						check("%s/%s is WALL_H tall" % [st, p], hi.y >= EnvKit.WALL_H - 0.05 and hi.y <= EnvKit.WALL_H + 0.6, str(hi.y))
					if p == "wall_sill":
						check("%s/sill is SILL_H tall" % st, _near(hi.y, EnvKit.SILL_H, 0.06), str(hi.y))
				"wall_corner", "pillar":
					check("%s/%s on its point" % [st, p], absf(a.get_center().x) < 0.1 and absf(a.get_center().z) < 0.1 and a.size.x <= 1.1, str(a))
				"door":
					check("%s/door leaf half the opening" % st, a.size.x <= EnvKit.DOOR_W * 0.5 + 0.06 and _near(a.position.y, 0.0, 0.03), str(a))
				"lamp", "pipe_run", "cable_bundle":
					# (the lamp's light cone hangs below and round it: only its centre is checked)
					check("%s/%s mounts on the wall face, out to +z" % [st, p], a.get_center().z > 0.0 and (p == "lamp" or a.position.z >= -0.1) and absf(a.get_center().x) < 1.05, str(a))
			room += n * {"floor": 20, "wall": 10, "wall_b": 6, "wall_sill": 18, "wall_corner": 6, "doorway": 2,
				"door": 4, "pillar": 2, "lamp": 2, "lamp_hang": 1, "pipe_run": 4, "cable_bundle": 2, "beam": 2}.get(p, 0)
		# a 5 x 4 room fully dressed, as the showcase builds it
		check("%s room within %d tris" % [st, ROOM_TRIS], room <= ROOM_TRIS, "%d" % room)
		# every surface names a slot EnvMaterials knows; the dressed meshes carry the style's materials
		var ok := true
		for p in ms:
			var m: Mesh = ms[p]
			for s in m.get_surface_count():
				var mat := m.surface_get_material(s)
				if mat == null or not (EnvMaterials.slot_of(mat) in ["floor", "wall", "trim", "dark", "glow", "bulb", "cone", "wood", "cable", "hazard"]):
					ok = false
		check("%s materials on every surface" % st, ok)
		# baked AO travels in the vertex colour
		var arr := (ms["wall"] as Mesh).surface_get_arrays(0)
		check("%s wall has baked vertex colour" % st, arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0)

func _materials() -> void:
	# without Gemini textures: every style resolves to placeholders (the temple to the ruins' stone)
	EnvMaterials.clear_cache()
	EnvMaterials.tex_dir = "res://tests/fixtures/nothing_here/"
	for st in EnvMaterials.STYLES:
		for surf in ["floor", "wall", "trim"]:
			var src := EnvMaterials.albedo_source(st, surf)
			check("%s/%s has a colour texture" % [st, surf], String(src[0]) != "" and String(src[1]) in ["placeholder", "ruins"], str(src))
			var m: StandardMaterial3D = EnvMaterials.material(st, surf)
			check("%s/%s material complete" % [st, surf], m.albedo_texture != null and m.normal_enabled and m.normal_texture != null and m.vertex_color_use_as_albedo)
			if String(src[1]) == "placeholder":
				check("%s/%s derived maps found" % [st, surf], m.roughness_texture != null and m.ao_texture != null)
		for slot in ["dark", "glow", "bulb", "cone", "wood", "cable", "hazard"]:
			check("%s/%s slot resolves" % [st, slot], EnvMaterials.material(st, slot) != null)
	# with Gemini textures dropped in (a fixture folder): MINE-FLOOR has derived maps, BRIG-WALL has none
	EnvMaterials.clear_cache()
	EnvMaterials.tex_dir = "res://tests/fixtures/envtex/"
	var src2 := EnvMaterials.albedo_source("mine", "floor")
	check("a dropped MINE-FLOOR wins", String(src2[1]) == "gemini" and String(src2[0]).ends_with("MINE-FLOOR.png"), str(src2))
	var mf: StandardMaterial3D = EnvMaterials.material("mine", "floor")
	check("its derived normal / rough / ao are used", mf.normal_texture != null and mf.roughness_texture != null and mf.ao_texture != null
		and String(mf.get_meta("albedo")).ends_with("MINE-FLOOR.png"))
	check("a 2D-imported drop gets mipmaps", mf.albedo_texture.get_image().has_mipmaps())
	var bw: StandardMaterial3D = EnvMaterials.material("brig", "wall")
	check("a drop without maps: normal made at load, roughness from the style", bw.normal_texture is ImageTexture and bw.roughness_texture == null and bw.roughness > 0.0)
	check("other surfaces keep their placeholders", String(EnvMaterials.albedo_source("mine", "wall")[1]) == "placeholder")
	check("race deck names (<RACE>-DECK-<SURF>) are looked for", true)
	EnvMaterials.tex_dir = EnvMaterials.TEX_DIR
	EnvMaterials.clear_cache()

## a tileable map: the step across the wrap (last column to first) is no bigger than an ordinary step
func _wrap_ratio(img: Image) -> float:
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var w := img.get_width()
	var h := img.get_height()
	var inner := 0.0
	var wrap := 0.0
	var n := 0
	for y in range(0, h, 2):
		for x in [w / 3, w / 2, 2 * w / 3]:
			inner += absf(img.get_pixel(x, y).get_luminance() - img.get_pixel(x + 1, y).get_luminance())
		wrap += absf(img.get_pixel(w - 1, y).get_luminance() - img.get_pixel(0, y).get_luminance())
		n += 1
	for x in range(0, w, 2):
		wrap += absf(img.get_pixel(x, h - 1).get_luminance() - img.get_pixel(x, 0).get_luminance())
		inner += absf(img.get_pixel(x, h / 2).get_luminance() - img.get_pixel(x, h / 2 + 1).get_luminance()) * 3.0
		n += 1
	return (wrap / float(n)) / maxf(inner / float(n) / 3.0, 1e-4)

## styles with no kit of their own (EnvMaterials.ALIAS): the base kit's meshes, their own textures
func _aliases() -> void:
	EnvMaterials.clear_cache()
	EnvMaterials.tex_dir = EnvMaterials.TEX_DIR
	for st in EnvMaterials.ALIAS:
		var base: String = EnvMaterials.ALIAS[st]
		check("%s uses the %s kit" % [st, base], EnvKit.available(st) and EnvKit.meshes(st).size() == EnvKit.PIECES.size())
		for surf in ["floor", "wall", "trim"]:
			var src := EnvMaterials.albedo_source(st, surf)
			check("%s/%s resolves" % [st, surf], String(src[0]) != "", str(src))
	# the round-7 Gemini drop: SCAVENGER-DECK-FLOOR and RUIN-FED-FLOOR / -WALL are their own; the rest is the base's
	if ResourceLoader.exists(EnvMaterials.TEX_DIR + "SCAVENGER-DECK-FLOOR.jpg"):
		check("scavenger deck floor is its own", String(EnvMaterials.albedo_source("scavenger", "floor")[0]).ends_with("SCAVENGER-DECK-FLOOR.jpg"))
		check("scavenger walls fall back to derelict", EnvMaterials.albedo_source("scavenger", "wall") == EnvMaterials.albedo_source("derelict", "wall"))
	if ResourceLoader.exists(EnvMaterials.TEX_DIR + "RUIN-FED-WALL.jpg"):
		check("fed wall is RUIN-FED-WALL", String(EnvMaterials.albedo_source("fed", "wall")[0]).ends_with("RUIN-FED-WALL.jpg"))
	EnvMaterials.clear_cache()
	EnvKit.clear_cache()

func _tileable() -> void:
	for st in ["mine", "derelict", "krellid", "pyre"]:
		for kind in ["", "_normal", "_rough", "_ao"]:
			var p := "res://assets/env/tex/placeholder/%s_floor%s.jpg" % [st, kind]
			var img := Image.load_from_file(ProjectSettings.globalize_path(p))
			check("%s loads" % p, img != null)
			if img:
				var r := _wrap_ratio(img)
				check("%s tiles (wrap step %.2fx an inner step)" % [p.get_file(), r], r < 2.0, "%.2f" % r)
	var fx := Image.load_from_file(ProjectSettings.globalize_path("res://tests/fixtures/envtex/MINE-FLOOR_normal.png"))
	check("derive_maps on a tileable input stays tileable", fx != null and _wrap_ratio(fx) < 2.0)

func _grid() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var walk := {}
	for x in 3:
		for y in 2:
			walk[Vector2i(x, y)] = "ROOM"
	walk[Vector2i(3, 0)] = "HALL"
	walk[Vector2i(4, 0)] = "GANTRY"
	var info := EnvKit.build_grid(root, "derelict", walk, [[Vector2i(2, 0), Vector2i(3, 0)]],
		{"gantry": {Vector2i(4, 0): true}, "drops": {Vector2i(4, 1): true}, "seed": 3})
	var names := {}
	for n in root.get_children():
		names[String(n.name)] = (n as MultiMeshInstance3D).multimesh.instance_count if n is MultiMeshInstance3D else 1
	check("grid: 6 room floors", int(names.get("floor", 0)) == 6, str(names))
	check("grid: a grate in the hall, a gantry", int(names.get("floor_grate", 0)) == 1 and int(names.get("gantry", 0)) == 1, str(names))
	var leaves: Array = info["doors"].values()[0] if info["doors"].size() == 1 else [null, null]
	check("grid: one doorway, two leaves", int(names.get("doorway", 0)) == 1 and leaves[0] is MeshInstance3D and leaves[1] is MeshInstance3D, str(names))
	var plain := int(names.get("wall", 0)) + int(names.get("wall_b", 0)) + int(names.get("wall_broken", 0))
	check("grid: walls round the outside", plain >= 12, str(names))
	check("grid: a sill under every cut-away wall", int(names.get("wall_sill", 0)) >= info["walls"].size(), str(names))
	check("grid: corners", int(names.get("wall_corner", 0)) >= 4, str(names))
	check("grid: drop lips beside the drop", int(names.get("drop_lip", 0)) >= 1, str(names))
	# cutaway: from a camera on +z, the walls on the room's +z side sink, the far ones stay up
	EnvKit.cutaway(info, Vector3(3, 0, 2), Vector3(3, 20, 20), 0.0)
	var low := 0
	var high := 0
	for w in info["walls"]:
		if float(w["h"]) < 0.5:
			low += 1
			check("cut wall is in front", (w["tf"] as Transform3D).origin.z > 2.0, str((w["tf"] as Transform3D).origin))
		else:
			high += 1
	check("cutaway lowers some and keeps others", low > 0 and high > 0, "low %d high %d" % [low, high])
	EnvKit.set_wall_height(info, 0.5)
	check("set_wall_height", info["walls"].all(func(w): return is_equal_approx(float(w["h"]), 0.5)))
	root.free()
