extends "res://src/render/PortProps.gd"
## Round parts on top of PortProps' boxes: posts, balls and hoops, still one mesh a prop (the ruins' statues and slabs)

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

