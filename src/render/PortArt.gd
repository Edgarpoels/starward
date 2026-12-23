extends RefCounted
## The owner's set E pictures standing in the starport (docs/station-props-art-prompts.md). Every object is a
## cut-out from ONE sheet (assets/port/props.png, made by tools/env/cut_props.py) on an upright card that turns
## to the camera, so all of them together cost two draw calls: the cards, and their soft shadows on the floor.
## They were painted looking down at 45°, about the station camera's own angle: the card is stretched upwards by
## 1 ÷ cos(camera pitch), so the picture is never squashed.
##   var art := PortArt.new(); art.stand("tree", at, 2.3); art.finish(world)

const SHEET := "res://assets/port/props.png"
const WALLS := "res://assets/port/walls.jpg"
const DATA := "res://assets/port/props.json"

const CARD := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform vec4 one = vec4(0.0);
uniform float bright = 0.93;
void vertex() {
	vec4 cell = one.z > 0.0 ? one : INSTANCE_CUSTOM;
	vec3 at = MODEL_MATRIX[3].xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0001, INV_VIEW_MATRIX[0].z));
	float flat_part = length(INV_VIEW_MATRIX[2].xz);
	vec3 p = at + side * VERTEX.x * w + vec3(0.0, VERTEX.y * h / max(flat_part, 0.4), 0.0);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	UV = cell.xy + UV * cell.zw;
	MODELVIEW_MATRIX = mat4(1.0);
}
void fragment() {
	vec4 c = texture(sheet, UV);
	ALBEDO = c.rgb * bright;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}"

static var _data := {}
static var _shaders := {}
var cards: Array = []          # [name, floor position, width in metres]

static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return _data

static func has(name: String) -> bool:
	return data()["props"].has(name)

## the picture's place on the sheet, as fractions
static func cell(name: String) -> Color:
	var r: Array = data()["props"][name]
	var z: Array = data()["size"]
	return Color(float(r[0]) / float(z[0]), float(r[1]) / float(z[1]), float(r[2]) / float(z[0]), float(r[3]) / float(z[1]))

static func height(name: String, w: float) -> float:
	var r: Array = data()["props"][name]
	return w * float(r[3]) / float(r[2])

static func _card() -> ArrayMesh:
	# a unit card standing on the floor: x −0.5..0.5, y 0..1
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

static func _material() -> ShaderMaterial:
	if not _shaders.has("card"):
		var sh := Shader.new()
		sh.code = CARD
		_shaders["card"] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders["card"]
	m.set_shader_parameter("sheet", load(SHEET))
	return m

func stand(name: String, at: Vector3, w: float) -> void:
	cards.append([name, at, w])

## everything placed with stand(), as one set of cards and one set of floor shadows
func finish(world: Node3D) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _card()
	mm.instance_count = cards.size()
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE
	sm.mesh = disc
	sm.instance_count = cards.size()
	for k in cards.size():
		var c: Array = cards[k]
		var w := float(c[2])
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(w, height(c[0], w), 1.0)), c[1]))
		mm.set_instance_custom_data(k, cell(c[0]))
		sm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(w * 1.1, 1.0, w * 1.1)), c[1] + Vector3(0, 0.02, 0)))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = _material()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-24, 0, -24), Vector3(48, 6, 48))
	world.add_child(n)
	var s := MultiMeshInstance3D.new()
	s.multimesh = sm
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 64
	g.height = 64
	var gr := Gradient.new()
	gr.set_color(0, Color(0.05, 0.05, 0.04, 0.6))
	gr.set_color(1, Color(0.05, 0.05, 0.04, 0.0))
	g.gradient = gr
	var m := StandardMaterial3D.new()
	m.albedo_texture = g
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.material_override = m
	world.add_child(s)

## one card of its own, for something that moves (the porter and the cleaning robot)
static func mover(name: String, w: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _card()
	var m := _material()
	var c := cell(name)
	m.set_shader_parameter("one", Vector4(c.r, c.g, c.b, c.a))
	mi.material_override = m
	mi.scale = Vector3(w, height(name, w), 1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 3, 2))
	return mi

## the pictures on the back walls, as one mesh: `list` holds [name, middle of its foot, the way along the wall, width]
static func wall_pictures(list: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z: Array = data()["walls_size"]
	for e in list:
		var r: Array = data()["walls"][e[0]]
		var along: Vector3 = (e[2] as Vector3) * float(e[3]) * 0.5
		var up := Vector3(0, float(e[3]) * float(r[3]) / float(r[2]), 0)
		var p := [e[1] - along, e[1] + along, e[1] + along + up, e[1] - along + up]
		var x0 := float(r[0]) / float(z[0])
		var x1 := float(r[0] + r[2]) / float(z[0])
		var y0 := float(r[1]) / float(z[1])
		var y1 := float(r[1] + r[3]) / float(z[1])
		var uv := [Vector2(x0, y1), Vector2(x1, y1), Vector2(x1, y0), Vector2(x0, y0)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.add_vertex(p[i])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(WALLS)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
