extends RefCounted
## Simple 3D stand-ins for the things on a busy station (docs/station-props-art-prompts.md, set E), until the
## owner's pictures arrive. Each bay between two doors is one shop, built as ONE mesh with two surfaces
## (painted colours, and things that give light), so a whole shop costs two draw calls.
## Local space of a bay: x along the wall, y up, z from the ring (0) back to the shop's rear wall (DEPTH).
##   var p := PortProps.new(); p.bay("cafe"); node.mesh = p.build()

const DEPTH := 3.6
const CREAM := Color(0.88, 0.85, 0.77)
const OLIVE := Color(0.36, 0.47, 0.3)
const OLIVE_D := Color(0.24, 0.32, 0.21)
const BRASS := Color(0.78, 0.6, 0.32)
const WOOD := Color(0.55, 0.37, 0.22)
const WOOD_D := Color(0.38, 0.25, 0.16)
const STEEL := Color(0.62, 0.66, 0.7)
const DARK := Color(0.2, 0.22, 0.25)
const RED := Color(0.75, 0.3, 0.22)
const BLUE := Color(0.27, 0.45, 0.65)
const LEAF := Color(0.27, 0.55, 0.25)
const SKY := Color(0.4, 0.8, 1.0)
const AMBER := Color(1.0, 0.7, 0.3)

## the shops in ring order: each stands between a door and the next one (OPERATIONS first).
## `keeper` and `guests` are spots for people: [x, z, the way they face (0 = out to the ring, degrees)]
const BAYS := [
	{"id": "info", "sign": "INFORMATION", "col": Color(0.6, 0.85, 1.0), "keeper": [0.0, 2.75, 0.0], "guests": [[-0.75, 0.75, 180.0], [1.35, 1.1, 130.0]]},
	{"id": "cafe", "sign": "NOODLES & JUICE", "col": Color(0.75, 1.0, 0.7), "keeper": [-1.6, 2.75, 0.0], "guests": [[-2.3, 0.85, 180.0], [1.0, 1.25, -90.0]]},
	{"id": "repair", "sign": "REPAIRS", "col": Color(1.0, 0.8, 0.5), "keeper": [0.3, 2.8, 0.0], "guests": [[-0.3, 0.8, 180.0]]},
	{"id": "minerals", "sign": "ROCKS & CRYSTALS", "col": Color(1.0, 0.88, 0.6), "keeper": [-0.4, 2.75, 0.0], "guests": [[-1.1, 0.8, 180.0], [0.4, 0.7, 165.0]]},
	{"id": "docks", "sign": "LUGGAGE", "col": Color(1.0, 0.7, 0.55), "keeper": [0.0, 2.7, 0.0], "guests": [[0.5, 0.75, 180.0]]},
	{"id": "garden", "sign": "GARDEN", "col": Color(0.65, 1.0, 0.65), "keeper": [2.0, 2.5, 20.0], "guests": [[1.5, 0.8, 200.0]]},
	{"id": "books", "sign": "STAR CHARTS", "col": Color(0.88, 0.8, 1.0), "keeper": [0.0, 2.8, 0.0], "guests": [[0.6, 0.8, 180.0], [-2.0, 1.0, 180.0]]},
]

var _s := [[PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()],
	[PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]]
var _at := Transform3D.IDENTITY          # where the next prop stands
static var _mats := []

func build() -> ArrayMesh:
	var am := ArrayMesh.new()
	for k in 2:
		if (_s[k][0] as PackedVector3Array).is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _s[k][0]
		a[Mesh.ARRAY_NORMAL] = _s[k][1]
		a[Mesh.ARRAY_COLOR] = _s[k][2]
		a[Mesh.ARRAY_INDEX] = _s[k][3]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		am.surface_set_material(am.get_surface_count() - 1, _material(k))
	return am

static func _material(k: int) -> Material:
	if _mats.is_empty():
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.65
		var g := StandardMaterial3D.new()          # lit things show their own colour, whatever the lamps do
		g.vertex_color_use_as_albedo = true
		g.vertex_color_is_srgb = true
		g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats = [m, g]
	return _mats[k]

# --- the parts ------------------------------------------------------------------------------------------

func _add(mesh: PrimitiveMesh, xf: Transform3D, col: Color, lit := false) -> void:
	var a := mesh.get_mesh_arrays()
	var s: Array = _s[1 if lit else 0]
	var w := _at * xf
	var nb := w.basis.inverse().transposed()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var b := (s[0] as PackedVector3Array).size()
	for i in vs.size():
		s[0].append(w * vs[i])
		s[1].append((nb * ns[i]).normalized())
		s[2].append(col)
	for i in a[Mesh.ARRAY_INDEX]:
		s[3].append(b + i)

## a box standing on its base at (x, y, z)
func box(p: Vector3, sz: Vector3, col: Color, lit := false, rot := Vector3.ZERO) -> void:
	var m := BoxMesh.new()
	m.size = sz
	_add(m, Transform3D(Basis.from_euler(rot), p + Vector3(0, sz.y * 0.5, 0)), col, lit)

## a round post, pot, drum or cone standing on its base
func drum(p: Vector3, r0: float, r1: float, h: float, col: Color, lit := false, rot := Vector3.ZERO, seg := 14) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	_add(m, Transform3D(Basis.from_euler(rot), p + Vector3(0, h * 0.5, 0)), col, lit)

func ball(p: Vector3, r: Vector3, col: Color, lit := false) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 12
	m.rings = 6
	_add(m, Transform3D(Basis.from_scale(r), p), col, lit)

func hoop(p: Vector3, r: float, thick: float, col: Color, lit := false, rot := Vector3.ZERO) -> void:
	var m := TorusMesh.new()
	m.inner_radius = r - thick
	m.outer_radius = r + thick
	m.rings = 24
	m.ring_segments = 6
	_add(m, Transform3D(Basis.from_euler(rot), p), col, lit)

func at(x: float, z: float, yaw := 0.0) -> void:
	_at = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(x, 0, z))

# --- the props (each at its own origin, its front towards −z) --------------------------------------------

func counter(w: float, col: Color) -> void:
	box(Vector3.ZERO, Vector3(w, 0.95, 0.6), col)
	box(Vector3(0, 0.12, -0.32), Vector3(w - 0.2, 0.6, 0.04), col.lightened(0.18))
	box(Vector3(0, 0.95, 0), Vector3(w + 0.12, 0.07, 0.74), WOOD)
	box(Vector3(0, 0.84, -0.33), Vector3(w, 0.05, 0.05), BRASS)

func awning(w: float, a: Color, b: Color) -> void:
	for sg in [-1.0, 1.0]:
		drum(Vector3(w * 0.5 * sg, 0, 0.35), 0.035, 0.035, 2.25, BRASS)
	var n := 8
	for k in n:
		box(Vector3(w * ((k + 0.5) / n - 0.5), 2.1, 0.15), Vector3(w / n, 0.05, 0.85), a if k % 2 == 0 else b, false, Vector3(-0.35, 0, 0))

func stool(x: float, z: float, col: Color) -> void:
	drum(Vector3(x, 0, z), 0.17, 0.05, 0.05, DARK)
	drum(Vector3(x, 0, z), 0.04, 0.04, 0.62, BRASS)
	drum(Vector3(x, 0.62, z), 0.19, 0.19, 0.08, col)

func table(cloth: Color) -> void:
	drum(Vector3.ZERO, 0.28, 0.06, 0.05, DARK)
	drum(Vector3.ZERO, 0.05, 0.05, 0.72, BRASS)
	drum(Vector3(0, 0.72, 0), 0.45, 0.45, 0.05, cloth, false, Vector3.ZERO, 20)
	drum(Vector3(0.15, 0.77, 0.08), 0.045, 0.055, 0.1, CREAM)
	drum(Vector3(-0.16, 0.77, -0.1), 0.045, 0.055, 0.1, AMBER)
	for sg in [-1.0, 1.0]:
		var x: float = 0.75 * sg
		box(Vector3(x, 0.42, 0), Vector3(0.4, 0.06, 0.4), OLIVE)
		box(Vector3(x + 0.19 * sg, 0.45, 0), Vector3(0.05, 0.45, 0.4), OLIVE)
		for q in [Vector2(-0.16, -0.16), Vector2(0.16, -0.16), Vector2(-0.16, 0.16), Vector2(0.16, 0.16)]:
			box(Vector3(x + q.x, 0, q.y), Vector3(0.04, 0.42, 0.04), BRASS)

func drinks_machine(front: Color) -> void:
	box(Vector3.ZERO, Vector3(0.85, 1.9, 0.6), OLIVE_D)
	box(Vector3(-0.08, 0.75, -0.31), Vector3(0.58, 0.95, 0.03), front, true)
	for r in 3:
		for c in 4:
			drum(Vector3(-0.29 + c * 0.14, 0.8 + r * 0.31, -0.34), 0.045, 0.035, 0.2, [RED, AMBER, LEAF, BLUE][(r + c) % 4], false, Vector3.ZERO, 8)
	box(Vector3(-0.08, 0.35, -0.31), Vector3(0.5, 0.2, 0.03), DARK)
	box(Vector3(0.32, 1.1, -0.31), Vector3(0.12, 0.3, 0.03), SKY, true)

func plant(h: float, pot_col := CREAM) -> void:
	drum(Vector3.ZERO, 0.17, 0.23, 0.34, pot_col)
	drum(Vector3(0, 0.33, 0), 0.24, 0.24, 0.04, BRASS)
	for k in 9:
		var a := TAU * k / 9.0
		var up := 0.25 + 0.2 * (k % 3)
		ball(Vector3(cos(a) * 0.2, 0.34 + h * up, sin(a) * 0.2), Vector3(0.17, 0.12 + h * 0.13, 0.17), LEAF.lightened(0.07 * (k % 4)))
	ball(Vector3(0, 0.36 + h * 0.75, 0), Vector3(0.19, h * 0.22, 0.19), LEAF.lightened(0.22))

func tree() -> void:
	drum(Vector3.ZERO, 0.75, 0.85, 0.44, CREAM, false, Vector3.ZERO, 24)
	drum(Vector3(0, 0.42, 0), 1.15, 1.15, 0.08, WOOD, false, Vector3.ZERO, 24)
	for k in 6:
		var a := TAU * k / 6.0
		drum(Vector3(cos(a) * 1.02, 0, sin(a) * 1.02), 0.04, 0.04, 0.42, BRASS)
	drum(Vector3(0, 0.5, 0), 0.62, 0.62, 0.05, OLIVE_D)
	drum(Vector3(0, 0.5, 0), 0.13, 0.08, 1.3, WOOD_D)
	for k in 9:
		var a := TAU * k / 9.0
		var r := 0.55 if k % 2 == 0 else 0.4
		ball(Vector3(cos(a) * r, 1.95 + 0.25 * (k % 3), sin(a) * r), Vector3(0.42, 0.36, 0.42), LEAF.lightened(0.07 * (k % 4)))
	ball(Vector3(0, 2.6, 0), Vector3(0.5, 0.4, 0.5), LEAF.lightened(0.25))

func crate(p: Vector3, s: float, col: Color, yaw := 0.0) -> void:
	var r := Vector3(0, yaw, 0)
	box(p, Vector3(s, s, s), col, false, r)
	for y in [0.0, s - 0.05]:
		box(p + Vector3(0, y, 0), Vector3(s + 0.04, 0.07, s + 0.04), BRASS, false, r)
	box(p + Vector3(0, s * 0.35, 0), Vector3(s + 0.03, s * 0.25, s * 0.5), col.lightened(0.25), false, r)

func suitcase(p: Vector3, sz: Vector3, col: Color, yaw := 0.0) -> void:
	box(p, sz, col, false, Vector3(0, yaw, 0))
	box(p + Vector3(0, sz.y * 0.3, 0), Vector3(sz.x + 0.02, 0.04, sz.z + 0.02), BRASS, false, Vector3(0, yaw, 0))
	box(p + Vector3(0, sz.y, 0), Vector3(sz.x * 0.3, 0.05, 0.04), DARK, false, Vector3(0, yaw, 0))

func shelves(w: float, kind: String) -> void:
	box(Vector3(0, 0, 0.12), Vector3(w, 2.0, 0.05), WOOD_D)
	for sg in [-1.0, 1.0]:
		box(Vector3(w * 0.5 * sg, 0, 0), Vector3(0.06, 2.05, 0.32), WOOD)
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	for r in 4:
		var y := 0.15 + 0.48 * r
		box(Vector3(0, y, 0), Vector3(w, 0.05, 0.32), WOOD)
		var x := -w * 0.5 + 0.12
		while x < w * 0.5 - 0.1:
			var c: Color = [RED, BLUE, OLIVE, AMBER, CREAM, Color(0.5, 0.35, 0.6)][rng.randi() % 6]
			if kind == "tools":
				box(Vector3(x, y + 0.05, -0.02), Vector3(0.2, rng.randf_range(0.12, 0.28), 0.22), [STEEL, OLIVE, BRASS, DARK][rng.randi() % 4])
				x += 0.28
			elif rng.randf() < 0.25:
				drum(Vector3(x + 0.03, y + 0.05, -0.02), 0.05, 0.05, 0.34, CREAM, false, Vector3.ZERO, 8)      # a rolled chart
				x += 0.14
			else:
				box(Vector3(x, y + 0.05, -0.02), Vector3(0.06, rng.randf_range(0.24, 0.36), 0.2), c)
				x += 0.075

func robot(body: Color, load := false) -> void:
	drum(Vector3.ZERO, 0.26, 0.24, 0.16, DARK)
	drum(Vector3(0, 0.16, 0), 0.24, 0.3, 0.6, body)
	drum(Vector3(0, 0.5, 0), 0.3, 0.3, 0.05, BRASS)
	ball(Vector3(0, 0.95, 0), Vector3(0.25, 0.22, 0.25), CREAM)
	box(Vector3(0, 0.9, -0.2), Vector3(0.3, 0.1, 0.1), DARK)
	for sg in [-1.0, 1.0]:
		ball(Vector3(0.07 * sg, 0.95, -0.25), Vector3(0.035, 0.035, 0.02), SKY, true)
		box(Vector3(0.34 * sg, 0.45, -0.12), Vector3(0.08, 0.09, 0.45), STEEL)
	drum(Vector3(0, 1.15, 0), 0.012, 0.012, 0.16, BRASS)
	ball(Vector3(0, 1.33, 0), Vector3(0.035, 0.035, 0.035), AMBER, true)
	if load:
		crate(Vector3(0, 0.52, -0.42), 0.38, OLIVE)

func cleaner() -> void:
	drum(Vector3(0, 0.06, 0), 0.34, 0.3, 0.2, CREAM, false, Vector3.ZERO, 18)
	drum(Vector3(0, 0.02, 0), 0.38, 0.38, 0.07, OLIVE, false, Vector3.ZERO, 18)
	drum(Vector3(0, 0.26, 0), 0.1, 0.07, 0.07, SKY, true)
	for sg in [-1.0, 1.0]:
		drum(Vector3(0.26 * sg, 0, -0.26), 0.13, 0.05, 0.07, BRASS)

func forklift() -> void:
	box(Vector3(0, 0.2, 0.1), Vector3(0.9, 0.5, 1.2), Color(0.86, 0.68, 0.22))
	box(Vector3(0, 0.7, 0.5), Vector3(0.9, 0.35, 0.4), OLIVE)
	box(Vector3(0, 0.7, 0.05), Vector3(0.45, 0.12, 0.4), DARK)
	for x in [-0.4, 0.4]:
		box(Vector3(x, 0.6, -0.3), Vector3(0.05, 1.2, 0.05), DARK)
		box(Vector3(x, 0.6, 0.5), Vector3(0.05, 1.2, 0.05), DARK)
		box(Vector3(x * 0.6, 0, -0.55), Vector3(0.09, 1.7, 0.07), STEEL)
		box(Vector3(x * 0.6, 0.1, -0.95), Vector3(0.11, 0.05, 0.8), STEEL)
		for z in [-0.3, 0.5]:
			drum(Vector3(x * 1.15, 0.05, z), 0.2, 0.2, 0.14, DARK, false, Vector3(0, 0, PI * 0.5))
	box(Vector3(0, 1.8, 0.1), Vector3(0.9, 0.05, 0.95), Color(0.86, 0.68, 0.22))
	ball(Vector3(0, 1.92, 0.4), Vector3(0.07, 0.08, 0.07), AMBER, true)

func screen(p: Vector3, w: float, h: float, seed_n: int) -> void:
	box(p, Vector3(w + 0.1, h + 0.1, 0.05), BRASS)
	box(p + Vector3(0, 0.05, -0.03), Vector3(w, h, 0.03), Color(0.05, 0.16, 0.24), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	for r in int(h / 0.14) - 1:
		var y := p.y + h - 0.12 - r * 0.14
		box(Vector3(p.x - w * 0.42, y, p.z - 0.05), Vector3(0.08, 0.07, 0.02), [LEAF.lightened(0.3), AMBER, SKY][rng.randi() % 3], true)
		var l := rng.randf_range(0.3, 0.7) * w
		box(Vector3(p.x - w * 0.33 + l * 0.5, y, p.z - 0.05), Vector3(l, 0.045, 0.02), Color(0.55, 0.8, 0.9), true)

func sofa(w: float, col: Color) -> void:
	box(Vector3(0, 0.1, 0), Vector3(w, 0.32, 0.75), col)
	box(Vector3(0, 0.3, 0.32), Vector3(w, 0.55, 0.2), col.darkened(0.1))
	for sg in [-1.0, 1.0]:
		box(Vector3(sg * w * 0.5, 0.1, 0), Vector3(0.18, 0.52, 0.8), col.darkened(0.15))
	box(Vector3(-w * 0.25, 0.42, 0.12), Vector3(0.35, 0.33, 0.12), AMBER.darkened(0.15), false, Vector3(0.25, 0.1, 0))
	box(Vector3(w * 0.27, 0.42, 0.12), Vector3(0.35, 0.33, 0.12), CREAM, false, Vector3(0.25, -0.1, 0))

func suit(x: float, col: Color) -> void:
	drum(Vector3(x, 0.35, 0), 0.13, 0.22, 0.45, col)
	drum(Vector3(x, 0.8, 0), 0.23, 0.2, 0.6, col)
	for sg in [-1.0, 1.0]:
		drum(Vector3(x + 0.27 * sg, 0.72, 0), 0.07, 0.09, 0.62, col, false, Vector3(0, 0, 0.12 * sg))
	drum(Vector3(x, 1.38, 0), 0.17, 0.17, 0.06, BRASS)
	ball(Vector3(x, 1.6, 0), Vector3(0.2, 0.2, 0.2), CREAM)
	ball(Vector3(x, 1.6, -0.07), Vector3(0.15, 0.13, 0.15), AMBER.darkened(0.2))
	box(Vector3(x, 0.95, -0.21), Vector3(0.2, 0.15, 0.05), STEEL)

func fern(p: Vector3, s: float) -> void:
	for k in 5:
		var a := TAU * k / 5.0
		ball(p + Vector3(cos(a) * s * 0.5, s * 0.45, sin(a) * s * 0.5), Vector3(s * 0.4, s * 0.45, s * 0.4), LEAF.lightened(0.08 * (k % 3)))

# --- the shops -------------------------------------------------------------------------------------------

func bay(id: String) -> void:
	match id:
		"info":
			at(0, 1.75)
			drum(Vector3.ZERO, 0.8, 0.95, 0.95, OLIVE, false, Vector3.ZERO, 28)
			drum(Vector3(0, 0.95, 0), 1.05, 1.05, 0.07, WOOD, false, Vector3.ZERO, 28)
			hoop(Vector3(0, 0.6, 0), 0.92, 0.03, BRASS)
			drum(Vector3(0, 1.02, 0), 0.4, 0.34, 0.07, BRASS)
			drum(Vector3(0, 1.09, 0), 0.32, 0.32, 0.01, SKY, true)
			at(2.6, 2.2, -65)
			sofa(1.9, OLIVE)
			at(-2.6, 2.2, 65)
			sofa(1.9, BLUE)
			at(0, DEPTH - 0.12)
			screen(Vector3(-1.1, 1.1, 0), 1.7, 0.95, 3)
			screen(Vector3(1.1, 1.1, 0), 1.7, 0.95, 8)
			at(-3.1, 0.7)
			plant(0.9)
			at(3.1, 0.7)
			plant(0.9)
		"cafe":
			at(-1.7, 1.95)
			counter(2.6, OLIVE)
			for k in 3:
				drum(Vector3(-0.85 + k * 0.5, 1.02, 0.02), 0.15, 0.18, 0.22, STEEL)
				drum(Vector3(-0.85 + k * 0.5, 1.2, 0.02), 0.15, 0.15, 0.03, [AMBER, RED, LEAF][k])
			drum(Vector3(0.75, 1.02, 0), 0.16, 0.16, 0.42, BRASS)
			ball(Vector3(0.75, 1.47, 0), Vector3(0.16, 0.1, 0.16), BRASS)
			for k in 3:
				stool(-0.85 + k * 0.85, -0.7, RED)
			at(-1.7, 2.3)
			awning(2.8, LEAF.darkened(0.1), CREAM)
			at(1.7, 1.25)
			table(CREAM)
			at(2.3, 2.45, 40)
			table(CREAM)
			at(0.45, DEPTH - 0.4)
			drinks_machine(Color(1.0, 0.85, 0.55))
			at(1.4, DEPTH - 0.4)
			drinks_machine(Color(0.55, 0.85, 1.0))
		"repair":
			at(0.3, 1.9)
			counter(2.0, OLIVE_D)
			box(Vector3(-0.6, 1.02, 0), Vector3(0.4, 0.22, 0.3), RED)
			drum(Vector3(0.1, 1.02, 0.1), 0.12, 0.12, 0.05, BRASS)
			drum(Vector3(0.6, 1.02, 0.1), 0.03, 0.03, 0.45, BRASS)
			ball(Vector3(0.55, 1.48, 0), Vector3(0.12, 0.07, 0.12), AMBER, true)
			at(1.95, 1.3, 25)
			robot(OLIVE)
			box(Vector3(0, 0.3, -0.29), Vector3(0.24, 0.26, 0.04), AMBER, true)      # its door is open: lit works inside
			at(-2.3, 1.9, -25)
			forklift()
			at(2.8, 2.75)
			for q in [Vector3(-0.3, 0, 0), Vector3(0.38, 0, 0.1), Vector3(0.0, 0.62, 0.05)]:
				crate(q, 0.62, OLIVE, q.x * 0.3)
			at(0.3, DEPTH - 0.25)
			shelves(2.2, "tools")
		"minerals":
			at(-0.4, 1.9)
			counter(3.2, WOOD)
			var cols := [Color(0.55, 0.35, 0.9), Color(0.3, 0.75, 0.9), Color(0.9, 0.45, 0.35), Color(0.4, 0.85, 0.5), Color(0.95, 0.8, 0.35)]
			var rng := RandomNumberGenerator.new()
			rng.seed = 12
			for k in 5:
				var x := -1.25 + k * 0.62
				box(Vector3(x, 1.02, -0.04), Vector3(0.52, 0.06, 0.5), WOOD_D)
				for j in 6:
					drum(Vector3(x + rng.randf_range(-0.17, 0.17), 1.06, rng.randf_range(-0.2, 0.14)), 0.055, 0.0, rng.randf_range(0.14, 0.32), cols[k].lightened(0.1 * (j % 3)), j % 3 == 0,
						Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)), 6)
			at(-0.4, 2.35)
			awning(3.4, BRASS, CREAM)
			at(2.35, 1.7)
			drum(Vector3.ZERO, 0.5, 0.42, 0.55, CREAM)                                 # a meteorite on a plinth
			ball(Vector3(0, 0.9, 0), Vector3(0.42, 0.36, 0.38), Color(0.36, 0.3, 0.28))
			ball(Vector3(0.14, 1.02, -0.12), Vector3(0.24, 0.2, 0.24), Color(0.46, 0.38, 0.33))
			hoop(Vector3(0, 0.75, 0), 0.72, 0.02, BRASS)
			for k in 6:
				drum(Vector3(cos(TAU * k / 6.0) * 0.72, 0, sin(TAU * k / 6.0) * 0.72), 0.02, 0.02, 0.75, BRASS)
			at(-2.9, 2.5)
			for q in [Vector3(-0.2, 0.22, 0), Vector3(0.35, 0.22, 0.1), Vector3(0.05, 0.6, 0.05)]:
				ball(q, Vector3(0.3, 0.26, 0.26), Color(0.7, 0.58, 0.4))
			at(2.2, DEPTH - 0.25)
			shelves(1.8, "tools")
		"docks":
			at(0, 1.85)
			counter(1.9, BLUE)
			box(Vector3(0.5, 1.02, 0.05), Vector3(0.4, 0.3, 0.06), DARK)
			box(Vector3(0.5, 1.05, 0.09), Vector3(0.34, 0.22, 0.02), SKY, true)
			at(-2.2, 1.5, 15)
			box(Vector3(0, 0.18, 0), Vector3(1.3, 0.08, 0.75), BRASS)                   # the luggage trolley
			for q in [Vector2(-0.5, -0.28), Vector2(0.5, -0.28), Vector2(-0.5, 0.28), Vector2(0.5, 0.28)]:
				drum(Vector3(q.x, 0.02, q.y), 0.09, 0.09, 0.06, DARK, false, Vector3(PI * 0.5, 0, 0))
			for x in [-0.62, 0.62]:
				drum(Vector3(x, 0.2, 0), 0.025, 0.025, 1.3, BRASS)
			box(Vector3(0, 1.5, 0), Vector3(1.28, 0.05, 0.05), BRASS)
			suitcase(Vector3(-0.25, 0.26, 0), Vector3(0.7, 0.35, 0.55), RED, 0.05)
			suitcase(Vector3(0.38, 0.26, 0.05), Vector3(0.4, 0.5, 0.5), OLIVE)
			suitcase(Vector3(-0.2, 0.62, 0), Vector3(0.6, 0.28, 0.45), BLUE, -0.12)
			suitcase(Vector3(-0.15, 0.91, 0), Vector3(0.45, 0.2, 0.35), AMBER.darkened(0.2), 0.2)
			at(2.4, 1.2, -10)
			for k in 3:
				var q := Vector3([-0.33, 0.33, 0.0][k], 0, [0.0, 0.0, 0.55][k])
				drum(q, 0.3, 0.3, 0.9, [OLIVE, AMBER.darkened(0.25), OLIVE][k])
				hoop(q + Vector3(0, 0.3, 0), 0.31, 0.02, DARK)
				hoop(q + Vector3(0, 0.62, 0), 0.31, 0.02, DARK)
			at(0, DEPTH - 0.4)
			box(Vector3(-1.2, 1.95, 0.05), Vector3(2.0, 0.06, 0.1), BRASS)
			suit(-1.9, CREAM)
			suit(-1.2, Color(0.85, 0.55, 0.3))
			suit(-0.5, CREAM)
			at(1.9, DEPTH - 0.5)
			crate(Vector3(-0.4, 0, 0), 0.75, OLIVE)
			crate(Vector3(0.45, 0, 0), 0.75, WOOD, 0.1)
			crate(Vector3(0, 0.75, 0), 0.7, OLIVE, -0.15)
		"garden":
			at(-0.9, 1.75)
			tree()
			at(2.0, 1.75)
			counter(1.6, WOOD)
			for k in 4:
				drum(Vector3(-0.6 + k * 0.4, 1.02, 0), 0.08, 0.11, 0.14, [RED, CREAM, BLUE, AMBER][k])
				fern(Vector3(-0.6 + k * 0.4, 1.12, 0), 0.24)
			at(1.2, DEPTH - 0.45)
			for k in 3:                                                               # garden cabinets under lamps
				box(Vector3(-0.1 + k * 0.95, 0, 0), Vector3(0.9, 0.35, 0.55), CREAM)
				box(Vector3(-0.1 + k * 0.95, 1.95, 0), Vector3(0.9, 0.08, 0.55), BRASS)
				box(Vector3(-0.1 + k * 0.95, 0.35, 0.25), Vector3(0.86, 1.6, 0.03), Color(0.75, 0.62, 0.95), true)
				for r in 3:
					box(Vector3(-0.1 + k * 0.95, 0.4 + r * 0.52, 0), Vector3(0.86, 0.05, 0.45), WOOD)
					for j in 3:
						fern(Vector3(-0.38 + k * 0.95 + j * 0.28, 0.45 + r * 0.52, -0.02), 0.2)
			at(-2.9, 0.8)
			plant(1.0, OLIVE)
			at(-2.95, 2.8)
			plant(1.5)
			at(-1.6, DEPTH - 0.35)
			plant(1.2, OLIVE)
		"books":
			at(0, 1.95)
			counter(1.8, OLIVE)
			box(Vector3(-0.45, 1.02, 0), Vector3(0.5, 0.02, 0.4), CREAM)
			ball(Vector3(0.5, 1.28, 0), Vector3(0.17, 0.17, 0.17), BLUE)
			hoop(Vector3(0.5, 1.28, 0), 0.21, 0.012, BRASS, false, Vector3(0.4, 0, 0))
			drum(Vector3(0.5, 1.02, 0), 0.12, 0.03, 0.1, BRASS)
			at(0, DEPTH - 0.25)
			shelves(3.6, "books")
			at(-2.6, 2.0)                                                             # a round aquarium
			drum(Vector3.ZERO, 0.55, 0.55, 0.45, OLIVE, false, Vector3.ZERO, 20)
			drum(Vector3(0, 0.45, 0), 0.48, 0.48, 1.3, Color(0.16, 0.5, 0.72), true, Vector3.ZERO, 20)
			drum(Vector3(0, 1.75, 0), 0.55, 0.55, 0.14, BRASS, false, Vector3.ZERO, 20)
			for k in 9:
				var a := TAU * k * 0.38
				ball(Vector3(cos(a) * 0.48, 0.65 + k * 0.11, sin(a) * 0.48), Vector3(0.07, 0.045, 0.05), [AMBER, Color(0.6, 1.0, 0.95), CREAM][k % 3], true)
			at(2.5, 1.7, 30)                                                          # a brass telescope
			for k in 3:
				var a := TAU * k / 3.0
				drum(Vector3(cos(a) * 0.22, 0, sin(a) * 0.22), 0.03, 0.03, 1.1, WOOD, false, Vector3(sin(a) * -0.35, 0, cos(a) * 0.35))
			drum(Vector3(0, 0.85, -0.1), 0.12, 0.16, 1.1, BRASS, false, Vector3(-0.9, 0, 0))
			hoop(Vector3(0, 1.74, -0.53), 0.16, 0.025, DARK, false, Vector3(-0.9, 0, 0))
	_at = Transform3D.IDENTITY

## lit skylights on the roof behind a shop: somebody lives there too
func skylights() -> void:
	for x in [-2.7, 0.0, 2.7]:
		for z in [DEPTH + 1.5, DEPTH + 3.7]:
			box(Vector3(x, 2.5, z), Vector3(1.9, 0.07, 1.3), BRASS.darkened(0.25))
			for j in 3:
				box(Vector3(x + (j - 1) * 0.58, 2.55, z), Vector3(0.5, 0.05, 1.12), Color(1.0, 0.85, 0.55).lerp(Color(0.95, 0.65, 0.35), 0.3 * j), true)

## a bench for the atrium rail, facing the glass and Earth
func bench() -> void:
	box(Vector3(0, 0.42, 0), Vector3(1.7, 0.07, 0.42), OLIVE)
	for sg in [-1.0, 1.0]:
		box(Vector3(0.7 * sg, 0, 0), Vector3(0.08, 0.42, 0.36), BRASS)

## a glowing spiral galaxy, for the information desk (it turns)
func galaxy() -> void:
	ball(Vector3.ZERO, Vector3(0.1, 0.06, 0.1), Color(0.9, 0.97, 1.0), true)
	for arm in 3:
		for k in 16:
			var f := k / 16.0
			var a := TAU * arm / 3.0 + f * 4.2
			var r := 0.1 + f * 0.55
			ball(Vector3(cos(a) * r, 0.03 * sin(k * 2.1), sin(a) * r), Vector3.ONE * lerpf(0.045, 0.018, f), Color(0.75, 0.92, 1.0).lerp(Color(0.3, 0.6, 1.0), f), true)
