extends RefCounted
## What stands in the seven shops between the station's doors and in its corridors. The things themselves are the
## owner's pictures (set E, drawn by PortArt); this file says where they go, and builds the few plain 3D parts
## (benches, skylights): one mesh with two surfaces, painted colours and things that give light.
## Local space of a bay: x along the wall, y up, z from the ring (0) back to the shop's rear wall (DEPTH).
##   var p := PortProps.new(); p.bench(); node.mesh = p.build()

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
## `props`: the owner's pictures (PortArt), [name, x, z, how wide it is in metres]. The camera looks along the ring, so a
## card is as wide in z as in the picture: keep z ± half its width inside the shop (0 to DEPTH).
## `walls`: pictures on the back wall, [name, x]. `keeper` and `guests`: people, [x, z, facing (0 = out to the ring, degrees)]
const BAYS := [
	{"id": "info", "sign": "INFORMATION", "col": Color(0.6, 0.85, 1.0), "keeper": [0.9, 1.8, 20.0], "guests": [[-1.2, 0.3, 150.0], [1.45, 0.3, 200.0]],
		"props": [["info", 0.1, 1.8, 2.5], ["galaxy", -2.4, 1.5, 1.7], ["sofa", 2.9, 2.35, 1.9], ["notices", -3.4, 2.85, 1.2]], "walls": [["w_starmap", -1.05], ["w_departures", 1.15]]},
	{"id": "cafe", "sign": "NOODLES & JUICE", "col": Color(0.75, 1.0, 0.7), "keeper": [-1.2, 1.9, 0.0], "guests": [[-2.6, 0.15, 180.0], [2.4, 0.55, -90.0]],
		"props": [["noodles", -2.1, 1.9, 2.7], ["coffee", 0.45, 2.45, 1.8], ["table", 1.6, 0.95, 1.5], ["drinks", 3.1, 2.6, 1.6], ["bins", 3.45, 0.85, 1.1]], "walls": [["w_window", 0.0]]},
	{"id": "repair", "sign": "REPAIRS", "col": Color(1.0, 0.8, 0.5), "keeper": [0.7, 1.9, 0.0], "guests": [[-0.7, 0.4, 180.0]],
		"props": [["repair", -0.2, 2.0, 2.2], ["forklift", -2.8, 1.6, 2.1], ["tools", 1.7, 0.95, 1.1], ["crates", 2.9, 2.35, 1.5]], "walls": [["w_dock", 0.9]]},
	{"id": "minerals", "sign": "ROCKS & CRYSTALS", "col": Color(1.0, 0.88, 0.6), "keeper": [-0.8, 1.9, 0.0], "guests": [[-2.2, 0.15, 180.0], [0.55, 0.25, 160.0]],
		"props": [["minerals", -1.7, 1.9, 2.7], ["meteorite", 1.4, 1.25, 1.6], ["clothes", 3.0, 2.5, 1.5]], "walls": [["w_mars", 1.0]]},
	{"id": "docks", "sign": "LUGGAGE", "col": Color(1.0, 0.7, 0.55), "keeper": [0.6, 2.3, 0.0], "guests": [[-1.6, 0.6, 160.0]],
		"props": [["luggage", -2.8, 1.1, 1.6], ["crates", -1.6, 2.75, 1.4], ["porter", -0.3, 1.3, 0.95], ["drums", 1.6, 2.5, 1.25], ["barrier", 2.9, 1.2, 1.7]], "walls": [["w_moon", 0.4]]},
	{"id": "garden", "sign": "GARDEN", "col": Color(0.65, 1.0, 0.65), "keeper": [1.2, 2.2, 0.0], "guests": [[-0.7, 0.3, 170.0]],
		"props": [["tree", -2.2, 1.65, 2.3], ["cabinet", -0.2, 2.75, 1.3], ["fountain", 0.35, 0.9, 0.75], ["plants", 2.3, 1.85, 2.2]], "walls": [["w_green", 1.2]]},
	{"id": "books", "sign": "STAR CHARTS", "col": Color(0.88, 0.8, 1.0), "keeper": [-1.5, 2.3, 0.0], "guests": [[-2.2, 0.55, 180.0], [0.8, 0.35, 160.0]],
		"props": [["books", -2.5, 2.0, 1.7], ["orrery", 0.0, 1.65, 1.6], ["telescope", 1.6, 0.95, 1.1], ["aquarium", 2.8, 2.5, 1.25], ["statue", 3.45, 0.95, 0.95]], "walls": [["w_saturn", 1.0]]},
]
## something to see inside each corridor: [name, metres to the side, metres in, width]
const LANDMARKS := {
	"ops": [["console", -0.85, 2.3, 1.5]], "crew": [["lockers", -0.95, 2.2, 1.3], ["armoury", 0.95, 2.9, 1.1]], "yard": [["engine", -0.85, 2.3, 1.5], ["model", 0.95, 3.2, 1.1]],
	"trade": [["scale", -0.85, 2.0, 1.5]], "foundry": [["furnace", -0.85, 2.3, 1.4]], "airlock": [["suits", -0.95, 2.4, 1.4]], "quarters": [["bunk", 0.95, 2.4, 1.3]],
}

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

func at(x: float, z: float, yaw := 0.0) -> void:
	_at = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(x, 0, z))

## lit skylights on the roof behind a shop: somebody lives there too
func skylights() -> void:
	for x in [-2.7, 0.0, 2.7]:
		for z in [DEPTH + 1.5, DEPTH + 3.7]:
			box(Vector3(x, 2.5, z), Vector3(1.9, 0.07, 1.3), BRASS.darkened(0.25))
			for j in 3:
				box(Vector3(x + (j - 1) * 0.58, 2.55, z), Vector3(0.5, 0.05, 1.12), Color(1.0, 0.85, 0.55).lerp(Color(0.95, 0.65, 0.35), 0.3 * j), true)

## a bench for the atrium rail, facing the glass and Earth
func bench() -> void:
	# three boards to sit on, two to lean on, iron ends with a foot and an arm
	var wood := Color(0.55, 0.33, 0.17)
	for j in 3:
		box(Vector3(0, 0.42, -0.15 + j * 0.15), Vector3(1.8, 0.045, 0.125), wood.lightened(0.05 * j))
	for j in 2:
		box(Vector3(0, 0.58 + j * 0.17, -0.27), Vector3(1.8, 0.12, 0.04), wood.lightened(0.04 * j))
	var iron := Color(0.16, 0.19, 0.19)
	for sg in [-1.0, 1.0]:
		box(Vector3(0.78 * sg, 0, -0.18), Vector3(0.07, 0.42, 0.07), iron)
		box(Vector3(0.78 * sg, 0, 0.17), Vector3(0.07, 0.42, 0.07), iron)
		box(Vector3(0.78 * sg, 0.0, 0.0), Vector3(0.09, 0.04, 0.5), iron)
		box(Vector3(0.78 * sg, 0.4, -0.26), Vector3(0.06, 0.45, 0.05), iron)
		box(Vector3(0.84 * sg, 0.62, -0.03), Vector3(0.06, 0.05, 0.46), BRASS)
