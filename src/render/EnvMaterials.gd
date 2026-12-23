extends RefCounted
## Materials for the environment kit (assets/env/<style>/kit.glb), per style and surface slot.
## The kit's meshes carry only slot names (floor, wall, trim, dark, glow, bulb, cone, wood, cable,
## hazard); this turns each into a StandardMaterial3D with albedo, normal, roughness and AO maps,
## and multiplies in the kit's vertex colour (baked AO and grime at the foot of walls).
##
## Where the colour texture comes from, first found wins (a Gemini texture is a file drop):
##   1. res://assets/env/tex/<STYLE>-<SURF>.png|jpg|webp  (MINE-FLOOR.png, BRIG-WALL.png, DERELICT-TRIM.png)
##      also <STYLE>-DECK-<SURF> (VAURAK-DECK-FLOOR.png) and lower case; a "<name>_tile" twin made by
##      tools/env/derive_maps.py --tileable is preferred when it exists
##      also RUIN-<STYLE>-<SURF> (RUIN-FED-FLOOR.png, the Federation ruins' "fed" style)
##   2. the temple's stone: the ruins' own Gemini art (assets/ruins/tex)
##   3. res://assets/env/tex/placeholder/<style>_<surf>.jpg  (tools/env/make_placeholders.py)
## Its maps: <name>_normal / _rough / _ao beside it or in assets/env/tex/derived/ (derive_maps.py).
## A colour texture without maps still works: the normal map is made from it at load time
## (Image.bump_map_to_normal_map), roughness falls back to the style's value, AO to the vertex colour.
## Measured on the gl_compatibility renderer (docs/env-kit.md): normal, roughness and AO maps all
## render; AO only darkens ambient light there, so the kit's baked vertex AO does the contact work.

const STYLES := ["mine", "brig", "derelict", "station", "temple",
	"terran", "vaurak", "krellid", "sylvari", "aethel", "oort", "pyre"]
const RACES := ["terran", "vaurak", "krellid", "sylvari", "aethel", "oort", "pyre"]
const SURFACES := ["floor", "wall", "trim", "wood", "roof"]
## styles with no kit of their own: they use the base style's meshes, and their own Gemini textures
## where there are some (else the base style's). scavenger: a scavenger ship's deck (boarding);
## fed: the Federation ruins (RuinExplore), white and blue where the derelict wrecks are rust
## starport: the walk-round starport, bright and clean (owner, 22 Dec: the old one was too dark)
const ALIAS := {"scavenger": "derelict", "fed": "derelict", "starport": "station"}
const TEX_DIR := "res://assets/env/tex/"
const PH_DIR := "res://assets/env/tex/placeholder/"
const DERIVED_DIR := "res://assets/env/tex/derived/"
const EXTS := ["png", "jpg", "jpeg", "webp"]
const TEMPLE_SRC := {"floor": "res://assets/ruins/tex/floor_a.jpg", "wall": "res://assets/ruins/tex/wall_a.jpg",
	"trim": "res://assets/ruins/tex/wall_c.jpg"}

## per style: accent glow, metallic per surface, roughness fallback, tint, normal strength, uv scale
## (uv: texture repeats per 2 m; a Gemini texture painted at another scale sets its own here)
const LOOK := {
	"mine": {"glow": Color(0.3, 0.9, 1.0), "metal": {"trim": 0.55}, "rough": 0.85, "normal": 1.2},
	"brig": {"glow": Color(1.0, 0.2, 0.12), "metal": {"floor": 0.5, "wall": 0.45, "trim": 0.6}, "rough": 0.7},
	"derelict": {"glow": Color(1.0, 0.62, 0.25), "metal": {"floor": 0.4, "wall": 0.3, "trim": 0.55}, "rough": 0.72},
	"station": {"glow": Color(0.45, 0.75, 1.0), "metal": {"floor": 0.45, "wall": 0.2, "trim": 0.6}, "rough": 0.6},
	"temple": {"glow": Color(0.45, 1.0, 0.9), "metal": {}, "rough": 0.9, "tint": Color(0.86, 0.88, 0.94), "uv": 0.5},
	"terran": {"glow": Color(0.5, 0.85, 1.0), "metal": {"floor": 0.45, "wall": 0.2, "trim": 0.6}, "rough": 0.6},
	"vaurak": {"glow": Color(1.0, 0.3, 0.15), "metal": {"floor": 0.5, "wall": 0.55, "trim": 0.6}, "rough": 0.62},
	"krellid": {"glow": Color(0.75, 1.0, 0.25), "metal": {}, "rough": 0.45, "normal": 0.8},
	"sylvari": {"glow": Color(0.4, 1.0, 0.7), "metal": {}, "rough": 0.85},
	"aethel": {"glow": Color(0.8, 0.55, 1.0), "glow_e": 0.9, "metal": {"trim": 0.4}, "rough": 0.35},
	"oort": {"glow": Color(1.0, 0.55, 0.2), "metal": {"floor": 0.4, "wall": 0.35, "trim": 0.55}, "rough": 0.7},
	"pyre": {"glow": Color(1.0, 0.4, 0.08), "glow_e": 0.7, "metal": {"trim": 0.5}, "rough": 0.8},
	"starport": {"glow": Color(0.45, 0.8, 1.0), "metal": {"trim": 0.25}, "rough": 0.55, "normal": 0.8},
	"fed": {"glow": Color(0.45, 0.75, 1.0), "metal": {"floor": 0.4, "wall": 0.2, "trim": 0.55}, "rough": 0.6},
}

static var _mats := {}
static var _tex := {}
static var tex_dir := TEX_DIR          # where Gemini textures are looked for (tests point it at a fixture folder)

## the style whose kit (meshes) a style uses: itself, or its ALIAS base
static func base_style(style: String) -> String:
	return String(ALIAS.get(style, style))

## the colour texture a style's surface uses, and where it came from: [path, "gemini"|"ruins"|"placeholder"|""]
static func albedo_source(style: String, surf: String) -> Array:
	var S := style.to_upper()
	var F := surf.to_upper()
	for stem in ["%s-%s" % [S, F], "%s-DECK-%s" % [S, F], "RUIN-%s-%s" % [S, F], "%s_%s" % [S, F], ("%s-%s" % [S, F]).to_lower(), ("%s-deck-%s" % [S, F]).to_lower()]:
		for ext in EXTS:
			var tiled: String = tex_dir + stem + "_tile." + ext
			if ResourceLoader.exists(tiled):
				return [tiled, "gemini"]
			var p: String = tex_dir + stem + "." + ext
			if ResourceLoader.exists(p):
				return [p, "gemini"]
	if ALIAS.has(style):
		return albedo_source(ALIAS[style], surf)
	if style == "temple" and TEMPLE_SRC.has(surf) and ResourceLoader.exists(TEMPLE_SRC[surf]):
		return [TEMPLE_SRC[surf], "ruins"]
	var ph := PH_DIR + "%s_%s.jpg" % [style, surf]
	if ResourceLoader.exists(ph):
		return [ph, "placeholder"]
	return ["", ""]

## a derived map (normal / rough / ao) for a colour texture, or ""
static func map_for(albedo: String, kind: String) -> String:
	if albedo == "":
		return ""
	var dir := albedo.get_base_dir() + "/"
	var stem := albedo.get_file().get_basename().trim_suffix("_tile")
	for d in [dir, tex_dir + "derived/"]:          # (tex_dir + derived/ is DERIVED_DIR unless a test moved tex_dir)
		for ext in EXTS:
			var p: String = d + stem + "_" + kind + "." + ext
			if ResourceLoader.exists(p):
				return p
	return ""

## a texture with mipmaps (a file dropped in with the 2D import defaults has none: 3D needs them)
static func tex(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	if _tex.has(path):
		return _tex[path]
	var t: Texture2D = load(path)
	var img := t.get_image() if t else null
	if img and not img.has_mipmaps() and not img.is_compressed():
		img.generate_mipmaps()
		t = ImageTexture.create_from_image(img)
	_tex[path] = t
	return t

## a normal map made from the colour picture (when derive_maps.py has not been run on it)
static func normal_from(albedo: Texture2D, strength: float) -> Texture2D:
	var key := "nrm:%s:%s" % [albedo.resource_path if albedo.resource_path != "" else str(albedo.get_instance_id()), strength]
	if _tex.has(key):
		return _tex[key]
	var img := albedo.get_image()
	if img.is_compressed():
		img.decompress()
	img = img.duplicate()
	img.clear_mipmaps()
	if img.get_width() > 512:
		img.resize(512, 512 * img.get_height() / img.get_width(), Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	img.bump_map_to_normal_map(strength * 4.0)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t

static func look(style: String) -> Dictionary:
	return LOOK.get(style, LOOK.get(base_style(style), LOOK["derelict"]))

static func accent(style: String) -> Color:
	return look(style)["glow"]

## the material for one slot of one style (cached; shared by every piece of that style)
static func material(style: String, slot: String) -> Material:
	var key := style + "|" + slot
	if _mats.has(key):
		return _mats[key]
	var m: Material
	match slot:
		"glow":
			m = _emissive(accent(style), float(look(style).get("glow_e", 1.3)))
		"bulb":
			m = _emissive(Color(1.0, 0.92, 0.75), 6.0)
		"cone":
			m = cone_material(Color(1.0, 0.8, 0.5))
		"cable":
			var c := StandardMaterial3D.new()
			c.albedo_color = Color(0.035, 0.035, 0.04)
			c.roughness = 0.55
			c.vertex_color_use_as_albedo = true
			m = c
		"hazard":
			m = _surface(style, "hazard")
		"dark":
			m = _surface(style, "dark")
		"wood":
			m = _surface(style, "wood" if albedo_source(style, "wood")[0] != "" else "trim")
		_:
			m = _surface(style, slot if slot in SURFACES else "trim")
	m.resource_name = slot
	_mats[key] = m
	return m

static func _emissive(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col * 0.4
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	return m

static func _surface(style: String, surf: String) -> StandardMaterial3D:
	var lk := look(style)
	var m := StandardMaterial3D.new()
	var src_surf := surf
	if surf == "dark":
		src_surf = "floor"
	var src: Array
	if surf == "hazard":
		src = [PH_DIR + "hazard_stripes.jpg", "placeholder"]
		for ext in EXTS:
			if ResourceLoader.exists(tex_dir + "HAZARD." + ext):
				src = [tex_dir + "HAZARD." + ext, "gemini"]
	else:
		src = albedo_source(style, src_surf)
	var path: String = src[0]
	var alb := tex(path)
	m.albedo_texture = alb
	m.albedo_color = lk.get("tint", Color.WHITE)
	if surf == "dark":
		m.albedo_color = m.albedo_color * Color(0.22, 0.22, 0.24)          # the grime in the recesses
	m.vertex_color_use_as_albedo = true                                     # baked AO from the kit
	m.metallic = float((lk["metal"] as Dictionary).get(src_surf, 0.0))
	m.metallic_specular = 0.5
	m.roughness = 1.0
	var r := tex(map_for(path, "rough"))
	if r:
		m.roughness_texture = r
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	else:
		m.roughness = float(lk.get("rough", 0.75))
	var nstr := float(lk.get("normal", 1.0))
	var n := tex(map_for(path, "normal"))
	if n == null and alb != null:
		n = normal_from(alb, nstr)
	if n:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = nstr * (0.6 if surf == "dark" else 1.0)
	var ao := tex(map_for(path, "ao"))
	if ao:
		m.ao_enabled = true
		m.ao_texture = ao
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = 0.35
	var uv := float(lk.get("uv", 1.0))
	m.uv1_scale = Vector3(uv, uv, uv)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.set_meta("source", src[1])
	m.set_meta("albedo", path)
	return m

## an additive cone of lamp light (the compatibility renderer has no volumetric fog): bright at the
## bulb, gone at the rim, soft at the silhouette so it reads as lit air, not a lampshade
static func cone_material(col: Color, strength: float = 0.22) -> ShaderMaterial:
	var key := "cone|%s|%s" % [col, strength]
	if _mats.has(key):
		return _mats[key]
	var sm := ShaderMaterial.new()
	sm.shader = _cone_shader()
	sm.set_shader_parameter("col", col)
	sm.set_shader_parameter("strength", strength)
	_mats[key] = sm
	return sm

static var _cone_sh: Shader
static func _cone_shader() -> Shader:
	if _cone_sh == null:
		_cone_sh = Shader.new()
		_cone_sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float strength = 0.22;
void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float fall = pow(1.0 - along, 1.6) * smoothstep(0.0, 0.08, along);
	float edge = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = col.rgb * strength * fall * smoothstep(0.05, 0.75, edge);
}"""
	return _cone_sh

## put the style's materials on every kit mesh under node (by the slot names the GLB carries)
static func apply(node: Node, style: String) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var sm := mesh.surface_get_material(s)
			if sm:
				(mi as MeshInstance3D).set_surface_override_material(s, material(style, slot_of(sm)))

## a copy of a kit mesh with this style's materials baked in (for MultiMesh, which has no overrides)
static func dress_mesh(mesh: Mesh, style: String) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), mesh.surface_get_arrays(s))
		var sm := mesh.surface_get_material(s)
		out.surface_set_material(s, material(style, slot_of(sm)) if sm else material(style, "trim"))
	return out

static func slot_of(m: Material) -> String:
	var n := m.resource_name.to_lower()
	for k in ["floor", "wall", "trim", "dark", "glow", "bulb", "cone", "wood", "cable", "hazard"]:
		if n == k or n.begins_with(k + ".") or n.begins_with(k + "_"):
			return k
	return "trim"

## forget the cache (after Gemini textures were dropped in while running, or in tests)
static func clear_cache() -> void:
	_mats.clear()
	_tex.clear()
