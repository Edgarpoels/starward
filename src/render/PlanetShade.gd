class_name PlanetShade
## One look for every planet in the game: lit from the Sun with a night side, a thin
## atmosphere glow on the day edge, drifting bands on gas giants (planet.gdshader).
## A scene that draws its backdrop in _draw puts it on `back` (see make_back) so the planet
## sprite can sit between the backdrop and the scene's own drawing.

const SHADER := preload("res://src/render/planet.gdshader")
const ATMO := {"earth": Color(0.35, 0.6, 1.0, 0.55), "venus": Color(1.0, 0.85, 0.55, 0.5), "mars": Color(1.0, 0.6, 0.45, 0.25),
	"titan": Color(1.0, 0.65, 0.3, 0.5), "jupiter": Color(0.9, 0.8, 0.65, 0.3), "saturn": Color(0.95, 0.85, 0.6, 0.3),
	"uranus": Color(0.55, 0.85, 0.9, 0.5), "neptune": Color(0.45, 0.65, 1.0, 0.5)}
const BANDS := {"jupiter": 1.0, "saturn": 0.0, "uranus": 0.3, "neptune": 0.7}

static func material(key: String, sun_dir := Vector2(-0.85, -0.5), b: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var atmo: Color = ATMO.get(key, Color(0, 0, 0, 0))
	# worlds from the generated catalogue borrow a Sol texture: their air comes from the body
	var made := not b.is_empty() and String(b.get("id", key)) != key
	if made:
		atmo = Color(0, 0, 0, 0)
	if made or (not ATMO.has(key) and not b.is_empty()):
		if String(b.get("type", "")) in ["gas_giant", "ice_giant"]:
			atmo = Color(String(b.get("tint", "c8d8ff"))).lightened(0.3)
			atmo.a = 0.35
		elif float(b.get("pressure_bar", 0.0)) > 0.05:
			atmo = Color(0.45, 0.65, 1.0, 0.4)
	m.set_shader_parameter("atmo", atmo)
	var bands: float = BANDS.get(key, 0.0)
	if (made or not BANDS.has(key)) and String(b.get("type", "")) in ["gas_giant", "ice_giant"]:
		bands = 0.8
	m.set_shader_parameter("bands", bands)
	m.set_shader_parameter("spin", -0.7 if key == "neptune" else 1.0)
	m.set_shader_parameter("lit", key != "saturn")      # its rings would break the sphere
	m.set_shader_parameter("sun_dir", sun_dir.normalized())
	return m

## a Sprite2D planet drawn behind the owner's own drawing; place it with place()
static func sprite(owner: CanvasItem, tex: Texture2D, key: String, sun_dir := Vector2(-0.85, -0.5), b: Dictionary = {}) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.show_behind_parent = true
	sp.material = material(key, sun_dir, b)
	owner.add_child(sp)
	return sp

static func place(sp: Sprite2D, rect: Rect2, modulate := Color.WHITE) -> void:
	sp.position = rect.get_center()
	sp.scale = rect.size / sp.texture.get_size()
	sp.modulate = modulate

## a full-screen child, drawn behind everything, for the scene's backdrop
static func make_back(owner: Control, draw_fn: Callable) -> Control:
	var back := Control.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.show_behind_parent = true
	back.size = Vector2(640, 360)
	back.draw.connect(draw_fn.bind(back))
	owner.add_child(back)
	owner.move_child(back, 0)
	return back
