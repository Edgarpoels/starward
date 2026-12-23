extends Node3D
## Things that are thrown or lobbed in the fights: discs, canisters and launcher rounds. The real model
## spins along a curved flight, and canisters burst in a ring of light. It looks after itself and goes.
const GearModel = preload("res://src/render/GearModel.gd")
const SPEED := 13.0           # m/s
var a := Vector3.ZERO
var b := Vector3.ZERO
var t := 0.0
var life := 0.4
var burst := false
var item: MeshInstance3D
var ring: MeshInstance3D
var mat: StandardMaterial3D

static func lobbed(gun: String) -> bool:
	return GearModel.family(gun) in ["thrown", "grenadier", "launcher"]

static func throw(on: Node, from: Vector3, to: Vector3, gun: String) -> void:
	var fam := GearModel.family(gun)
	var n = load("res://src/render/ShotFx.gd").new()
	n.a = from
	n.b = to if fam == "thrown" else to - Vector3(0, 0.9, 0)
	n.life = maxf(0.15, from.distance_to(to) / (SPEED * (1.5 if fam == "launcher" else 1.0)))
	n.burst = fam != "thrown"
	n.item = MeshInstance3D.new()
	n.item.mesh = GearModel.weapon(gun if fam != "launcher" else "grenadier")
	n.add_child(n.item)
	n.mat = StandardMaterial3D.new()
	n.mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n.mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	n.mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	n.mat.albedo_color = Color(GearModel.glow_colour(gun), 0.8)
	on.add_child(n)
	n.item.position = from

func _process(delta: float) -> void:
	t += delta
	if t < life:
		var k := t / life
		item.position = a.lerp(b, k) + Vector3(0, sin(PI * k) * (0.35 if not burst else 0.25 + life * 1.6), 0)
		item.rotation = Vector3(0, t * 22.0, 0) if not burst else Vector3(t * 14.0, t * 5.0, 0)
		return
	item.visible = false
	if not burst or t > life + 0.35:
		queue_free()
		return
	if ring == null:
		ring = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 20
		sm.rings = 10
		ring.mesh = sm
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = b + Vector3(0, 0.5, 0)
		add_child(ring)
	var u := (t - life) / 0.35
	ring.scale = Vector3.ONE * (0.3 + 1.7 * sqrt(u))
	mat.albedo_color.a = 0.7 * (1.0 - u)
