extends Node3D
## The Lattice Brood: an ancient warden grown out of rift crystal, fused into the dead warp core.
## About 5 m tall. A soft violet heart inside a cage of crystal spines, three heavy crystal limbs, and a
## crown of shards that ring like glass. Built here from shapes; every surface carries a painted texture
## (the station kit's trim plates under the crystal tint), never a flat colour.
##   set_phase(1..3)  windup(kind, k 0..1)  strike()  hit()  step(delta)  heart_point()

const EnvMaterials = preload("res://src/render/EnvMaterials.gd")
const ICE := Color(0.55, 0.8, 1.0)
const RIFT := Color(0.75, 0.4, 1.0)

var phase := 1
var t := 0.0
var flash := 0.0
var wind := 0.0                    # 0..1 while an attack winds up
var wind_kind := ""
var heart: MeshInstance3D
var heart_mat: StandardMaterial3D
var crack_mat: StandardMaterial3D
var crystal_mat: StandardMaterial3D
var spines: Array = []             # [MeshInstance3D, base transform, front (bool)]
var limbs: Array = []              # [pivot Node3D, base yaw]
var crown: Array = []
var back_glow: MeshInstance3D      # the cracks on its back that show the heart (phase 2 on)
var body: Node3D

func _ready() -> void:
	body = Node3D.new()
	add_child(body)
	crystal_mat = _crystal(ICE.lerp(RIFT, 0.35), 0.25)
	crack_mat = _crystal(RIFT, 0.7)
	heart_mat = _crystal(Color(0.9, 0.45, 0.9), 0.8)
	# the heart, low in the cage
	heart = _mesh(_sphere(0.75), heart_mat)
	heart.position = Vector3(0, 2.1, 0)
	body.add_child(heart)
	# the cage: tall spines leaning in over the heart
	for i in 9:
		var a := TAU * i / 9.0
		var h := 3.4 + 0.9 * sin(i * 2.3)
		var sp := _mesh(_prism(0.32, h), crystal_mat)
		var lean := Basis(Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5)), deg_to_rad(-16.0 - 6.0 * cos(i * 1.7)))
		var xf := Transform3D(lean, Vector3(cos(a) * 1.25, h * 0.5 + 0.3, sin(a) * 1.25))
		sp.transform = xf
		body.add_child(sp)
		spines.append([sp, xf, sin(a) > 0.2])           # front: towards +Z, where it faces
	# a broad crystal base grown into the floor
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var b := _mesh(_prism(0.7, 1.1), crystal_mat)
		b.position = Vector3(cos(a) * 1.6, 0.4, sin(a) * 1.6)
		b.rotation = Vector3(deg_to_rad(25.0) * sin(a), a, deg_to_rad(25.0) * cos(a))
		body.add_child(b)
	# three heavy limbs: two segments each, reaching out and down
	for i in 3:
		var yaw := TAU * i / 3.0 + PI / 6.0
		var piv := Node3D.new()
		piv.position = Vector3(0, 2.8, 0)
		piv.rotation.y = yaw
		body.add_child(piv)
		var upper := _mesh(_prism(0.38, 2.6), crystal_mat)
		upper.position = Vector3(0, 0, 1.3)
		upper.rotation.x = deg_to_rad(80.0)
		piv.add_child(upper)
		var fore := _mesh(_prism(0.3, 2.4), crystal_mat)
		fore.position = Vector3(0, -1.2, 2.55)
		fore.rotation.x = deg_to_rad(20.0)
		piv.add_child(fore)
		limbs.append([piv, yaw])
	# the crown: a ring of shards over the cage that rings when it attacks
	for i in 12:
		var a := TAU * i / 12.0
		var s := _mesh(_prism(0.14, 0.9 + 0.4 * (i % 3)), crack_mat if i % 4 == 0 else crystal_mat)
		s.position = Vector3(cos(a) * 0.8, 4.6, sin(a) * 0.8)
		s.rotation = Vector3(deg_to_rad(20.0) * sin(a), 0, deg_to_rad(-20.0) * cos(a))
		body.add_child(s)
		crown.append(s)
	# the back cracks (where the heart shows once the shell is broken): behind it, -Z
	back_glow = _mesh(_prism(0.9, 2.2), crack_mat)
	back_glow.position = Vector3(0, 2.2, -1.15)
	back_glow.scale = Vector3(1.0, 1.0, 0.25)
	back_glow.visible = false
	body.add_child(back_glow)
	var lamp := OmniLight3D.new()
	lamp.light_color = RIFT
	lamp.light_energy = 2.0
	lamp.omni_range = 9.0
	lamp.position = Vector3(0, 2.2, 0)
	body.add_child(lamp)

## a crystal surface: the station kit's painted trim texture under a cold tint, glossy, a faint inner glow
func _crystal(col: Color, glow: float) -> StandardMaterial3D:
	var src := EnvMaterials.material("station", "trim")
	var m := (src.duplicate() as StandardMaterial3D) if src is StandardMaterial3D else StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.35
	m.roughness = 0.18
	m.emission_enabled = true
	m.emission = col
	m.emission_texture = m.albedo_texture
	m.emission_energy_multiplier = glow
	return m

func _mesh(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi

func _prism(w: float, h: float) -> Mesh:
	var c := CylinderMesh.new()                       # six-sided and pointed: a crystal
	c.top_radius = 0.0
	c.bottom_radius = w
	c.height = h
	c.radial_segments = 6
	c.rings = 1
	return c

func _sphere(r: float) -> Mesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	return s

## 2: the shell cracks (front spines shatter, its back shows the heart); 3: it tears free of the core
func set_phase(p: int) -> void:
	phase = p
	for s in spines:
		if p >= 2 and bool(s[2]) and spines.find(s) % 2 == 0:
			(s[0] as MeshInstance3D).visible = false
	back_glow.visible = p >= 2
	heart_mat.emission_energy_multiplier = 0.8 if p == 1 else (1.0 if p == 2 else 1.2)

func windup(kind: String, k: float) -> void:
	wind_kind = kind
	wind = clampf(k, 0.0, 1.0)

func strike() -> void:
	wind = 0.0
	wind_kind = ""

func hit() -> void:
	flash = 0.18

## where the heart is, in world space (for the crew's bolts)
func heart_point() -> Vector3:
	return heart.global_position

func step(delta: float) -> void:
	t += delta
	flash = maxf(0.0, flash - delta)
	var breathe := 1.0 + 0.03 * sin(t * 1.6)
	heart.scale = Vector3.ONE * (breathe + 0.12 * wind + (0.12 if flash > 0.0 else 0.0))
	# the limbs: an idle sway; raised by the wind-up; a sweep turns them all one way
	for i in limbs.size():
		var piv: Node3D = limbs[i][0]
		var lift := -deg_to_rad(35.0) * wind if wind_kind in ["sweep", "shards"] else 0.0
		piv.rotation.x = lift + deg_to_rad(4.0) * sin(t * 1.1 + i * 2.0)
		piv.rotation.y = float(limbs[i][1]) + (deg_to_rad(40.0) * wind if wind_kind == "sweep" else 0.0)
	# the crown rings: it shivers while an attack winds up
	for i in crown.size():
		var s: Node3D = crown[i]
		s.position.y = 4.6 + 0.08 * wind * sin(t * 40.0 + i)
	crack_mat.emission_energy_multiplier = 0.7 + 1.0 * wind + (1.0 if flash > 0.0 else 0.0)
