extends Node
## The Terrain Vehicle on the surface: the same painted model the hangar shows (HangarModels.build_rover
## with every fitted part), rendered live in a small 3D view and drawn into the surface scene as a
## picture. Wheels spin and ride the bumps, the body tilts with the ground, the drill arm unfolds in
## front of the cab. It keeps the old RoverModel's interface (build, draw, _w, muzzle, tip_screen, jet_pts).
##
## Surface frame: x, y on the ground, z up (metres). In 3D: (x, z, y).
## The hangar model's cab looks along its −x, so it is turned half round: here +x is ahead.

const HangarModels = preload("res://src/render/HangarModels.gd")
const S := 2.4                # drawn bigger than life so it reads on screen
const VIEW_M := 7.6           # metres of model the little view covers
const PX := 384               # its size in pixels
const K := 3.4                # RoverSurface.K: screen pixels per metre
const PIV := Vector3(-1.55, 1.05, 0.0)      # the drill arm's hinge, in the model's space
const ARM_UP := 1.85          # radians: the arm stowed, folded up in front of the cab roof

var vp: SubViewport
var root: Node3D
var hubs: Array = []          # [Node3D, rest height, which wheel_dz]
var lugs: Array = []
var arm: Node3D
var bit: Array = []
var heap: MeshInstance3D
var barrel: MeshInstance3D
var boost_glow: MeshInstance3D
var origin := Vector3.ZERO
var fx := Vector3.RIGHT
var fy := Vector3.UP
var fz := Vector3.BACK
var proj: Callable
var tip_screen := Vector2.ZERO
var muzzle := Vector3.ZERO
var jet_pts: Array = []
var at := Vector2.ZERO
var last_spin := 0.0

func setup(ship) -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(PX, PX)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.95, 0.95, 1.0)
	env.ambient_light_energy = 0.75
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	vp.add_child(sun)
	sun.look_at_from_position(Vector3(-0.6, 2.4, 1.2) * 4.0, Vector3.ZERO)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	# the surface is drawn at a true 2:1 angle: 30° down, looking along (−1, −1) on the ground
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = VIEW_M
	cam.far = 60.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(cos(deg_to_rad(30.0)) * 0.7071, 0.5, cos(deg_to_rad(30.0)) * 0.7071) * 25.0 + Vector3(0, 0.9, 0), Vector3(0, 0.9, 0))
	root = Node3D.new()
	vp.add_child(root)
	var turned := Node3D.new()
	turned.rotation.y = PI
	root.add_child(turned)
	var hm := HangarModels.new()
	var holder: Node3D = hm.build_rover(turned, ship.modules, ship.module_table)
	# wheels hang on hubs so they can spin and ride up and down
	for i in 3:
		for side in [1.0, -1.0]:
			var hub := Node3D.new()
			hub.position = Vector3([1.15, 0.0, -1.15][i], 0.45, -1.1 * side)
			holder.add_child(hub)
			hubs.append([hub, hub.position.y, (2 - i) * 2 + (1 if side > 0.0 else 0)])
	var tracked: bool = ship.fitted_class("wheels") >= 3
	for w in hm.parts.get("wheels", []):
		var mi := w as MeshInstance3D
		if tracked and mi.mesh is BoxMesh:
			if (mi.mesh as BoxMesh).size.x < 0.5 or mi.scale.x < 0.5:
				lugs.append([mi, mi.position.x])
			continue
		var best: Node3D = hubs[0][0]
		for h in hubs:
			if (h[0] as Node3D).position.distance_to(mi.position) < best.position.distance_to(mi.position):
				best = h[0]
		mi.reparent(best, true) if mi.is_inside_tree() else _adopt(mi, best)
	# the drill arm turns on its hinge
	arm = Node3D.new()
	var body: Node3D = null
	for d in hm.parts.get("drill", []):
		body = (d as Node3D).get_parent()
	if body:
		arm.position = PIV
		body.add_child(arm)
		for d in hm.parts.get("drill", []):
			_adopt(d, arm)
			if (d as MeshInstance3D).mesh is CylinderMesh:
				bit.append(d)
	# fitted weapons point ahead, not astern
	for g in ["rv_mortar", "rv_net", "rv_laser", "rv_sonic"]:
		for w in hm.parts.get(g, []):
			var mi := w as MeshInstance3D
			var home := mi.get_parent()
			var mx := 0.95 if mi.position.z < 0.1 and mi.position.z > -0.1 else (-0.85 if mi.position.x < 0.0 else 0.3)
			var tn := Node3D.new()
			tn.position = Vector3(mx, 0, mi.position.z)
			tn.rotation.y = PI
			home.add_child(tn)
			var off := mi.position - tn.position
			home.remove_child(mi)
			tn.add_child(mi)
			mi.position = off
	# the turret of the weapon in hand, on the cab roof
	barrel = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.1
	cm.height = 1.0
	barrel.mesh = cm
	barrel.rotation.z = PI * 0.5
	barrel.position = Vector3(1.4, 1.98, 0.35)
	root.add_child(barrel)
	heap = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.7
	sm.height = 0.9
	heap.mesh = sm
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.45, 0.36, 0.3)
	hmat.roughness = 1.0
	heap.material_override = hmat
	heap.position = Vector3(-0.7, 1.45, 0)
	root.add_child(heap)
	boost_glow = MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.3
	bm.height = 0.6
	boost_glow.mesh = bm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.6, 0.85, 1.0, 0.85)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	boost_glow.material_override = gm
	root.add_child(boost_glow)

static func _adopt(n: Node3D, to: Node3D) -> void:
	# move n under `to` (a node beside it), keeping where it stands
	var from := n.get_parent() as Node3D
	var xf := n.transform
	if to.get_parent() == from:
		xf = to.transform.affine_inverse() * xf
	from.remove_child(n)
	to.add_child(n)
	n.transform = xf

func _w(l: Vector3) -> Vector3:
	return origin + (fx * l.x + fy * l.y + fz * l.z) * S

static func g3(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, v.y)

func build(pos: Vector3, heading: float, normal: Vector3, st: Dictionary, p: Callable) -> void:
	# st: spin, wheel_dz [6], arm (0..1), drill (angle), load (0..1), weapon, boost (0..1)
	proj = p
	origin = pos
	var f := Vector3(cos(heading), sin(heading), 0.0)
	fz = normal.normalized()
	fx = (f - fz * f.dot(fz)).normalized()
	fy = fz.cross(fx)
	at = proj.call(pos)
	if root == null:
		return
	var ahead := g3(fx)
	var up := g3(fz)
	root.basis = Basis(ahead, up, ahead.cross(up).normalized())
	var dz: Array = st.get("wheel_dz", [0, 0, 0, 0, 0, 0])
	var spin := float(st.get("spin", 0.0))
	for h in hubs:
		var hub: Node3D = h[0]
		hub.position.y = float(h[1]) + float(dz[h[2]])
		hub.rotation.z = spin                    # the model faces −x, so rolling ahead turns this way
	for l in lugs:
		(l[0] as Node3D).position.x = fposmod(float(l[1]) + 1.65 + spin * 0.45, 3.3) - 1.65
	var a := clampf(float(st.get("arm", 0.0)), 0.0, 1.0)
	var e := a * a * (3.0 - 2.0 * a)
	arm.rotation.z = -ARM_UP * (1.0 - e)
	for b in bit:
		(b as Node3D).rotation.y = float(st.get("drill", 0.0))
	var ld := float(st.get("load", 0.0))
	heap.visible = ld > 0.02
	heap.scale = Vector3(1.0, 0.25 + ld * 0.9, 1.0)
	var bo := float(st.get("boost", 0.0))
	boost_glow.visible = bo > 0.02
	boost_glow.position = Vector3(-1.95 - 0.35 * bo, 0.75, 0)
	boost_glow.scale = Vector3(1.0 + 1.6 * bo * (0.85 + 0.3 * randf()), 0.7, 0.9)
	var wpn := String(st.get("weapon", "stun"))
	var col: Color = {"laser": Color(0.8, 0.2, 0.2), "net": Color(0.4, 0.65, 0.4), "sonic": Color(0.78, 0.78, 0.84), "mortar": Color(0.3, 0.3, 0.32)}.get(wpn, Color(0.3, 0.6, 0.85))
	if barrel.material_override == null or barrel.get_meta("w", "") != wpn:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.metallic = 0.3
		m.roughness = 0.4
		barrel.material_override = m
		barrel.set_meta("w", wpn)
	barrel.rotation.z = PI * 0.5 - {"mortar": 0.9, "net": 0.4}.get(wpn, 0.0) + PI
	muzzle = _w(Vector3(1.9, 0.35, 2.0))
	tip_screen = proj.call(_w(Vector3(2.5, 0, 0.0)))
	jet_pts = [_w(Vector3(0.15, 1.03, 0.8)), _w(Vector3(0.15, -1.03, 0.8))]

## the picture again in one dark colour, its foot at the origin: RoverSurface lays it on the ground as the shadow
func draw_shade(ci: CanvasItem, col: Color) -> void:
	if vp == null:
		return
	var px := VIEW_M * K * sqrt(2.0) * S
	var c := -Vector2(0, 0.9 * S * K * sqrt(2.0) * cos(deg_to_rad(30.0)))
	ci.draw_texture_rect(vp.get_texture(), Rect2(c - Vector2(px, px) * 0.5, Vector2(px, px)), false, Color(0, 0, 0, col.a))

func draw(ci: CanvasItem) -> void:
	if vp == null:
		return
	# one metre of the model across the view is K √2 S pixels on the surface
	var px := VIEW_M * K * sqrt(2.0) * S
	var c := at - Vector2(0, 0.9 * S * K * sqrt(2.0) * cos(deg_to_rad(30.0)))
	ci.draw_texture_rect(vp.get_texture(), Rect2(c - Vector2(px, px) * 0.5, Vector2(px, px)), false)
