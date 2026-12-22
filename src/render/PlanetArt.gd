extends RefCounted
## Planet pictures. Uses the painted globe (assets/map/<tex>.png) when there is
## one; otherwise paints a globe from the world's colours and noise, so every
## world type has a picture. Generated worlds carry a "tint" so two moons that
## share a painting still look different.

static var _cache := {}

const GROUND_FALLBACK := {
	"io": "io", "volcanic": "io", "lava": "lava", "titan": "titan", "hazy": "titan",
	"enceladus": "europa", "geyser": "europa", "triton": "triton", "pluto": "triton", "ganymede": "europa", "ice_shell": "europa",
	"callisto": "moon", "mercury": "moon", "rock": "moon", "carbon": "ceres", "desert": "mars", "super_earth": "mars",
	"garden": "garden", "earth": "garden", "iron": "moon", "diamond": "ceres",
}

const STYLE := {
	"lava": ["#1a1010", "#ff5a1a"], "hycean": ["#123a5a", "#5aa8d8"], "iron": ["#4a4a52", "#a8a8b4"],
	"diamond": ["#141418", "#4a4a5a"], "io": ["#c9a63a", "#f0e27a"], "titan": ["#b5822e", "#e2b25a"],
	"venus": ["#d9b26b", "#f2dca0"], "enceladus": ["#d8e8f0", "#ffffff"], "triton": ["#c8a8a0", "#f0dcd4"],
	"ganymede": ["#7d7468", "#c8bfae"], "callisto": ["#3e3a36", "#8a8070"], "mercury": ["#6e6a66", "#b4aca2"],
	"pluto": ["#7a4a34", "#ead9c4"], "neptune": ["#2a4fb0", "#6b9bff"], "saturn": ["#c8a86a", "#f2e2b0"],
}

static func tex_key(b: Dictionary) -> String:
	return String(b.get("tex", b.get("id", "moon")))

static func tint(b: Dictionary) -> Color:
	return Color(String(b.get("tint", "ffffff")))

static func globe(b: Dictionary) -> Texture2D:
	var key := tex_key(b)
	var path := "res://assets/map/%s.png" % key
	if ResourceLoader.exists(path):
		return load(path)
	if _cache.has(key):
		return _cache[key]
	var cols: Array = b.get("colours", [])
	if cols.size() < 2:
		cols = STYLE.get(key, ["#666666", "#bbbbbb"])
	var tex := _paint(key, Color(cols[0]), Color(cols[1]), bool(b.get("banded", false)) or b.get("type", "") == "gas_giant")
	_cache[key] = tex
	return tex

static func ground(b: Dictionary) -> Texture2D:
	var key := tex_key(b)
	for k in [key, GROUND_FALLBACK.get(key, ""), GROUND_FALLBACK.get(String(b.get("world", "")), "")]:
		if k == "":
			continue
		var p := "res://assets/surface/%s_ground.jpg" % k
		if ResourceLoader.exists(p):
			return load(p)
	return load("res://assets/surface/moon_ground.jpg")

static func horizon(b: Dictionary) -> Texture2D:
	var key := tex_key(b)
	for k in [key, GROUND_FALLBACK.get(key, ""), GROUND_FALLBACK.get(String(b.get("world", "")), "")]:
		if k == "":
			continue
		var p := "res://assets/surface/%s_horizon.jpg" % k
		if ResourceLoader.exists(p):
			return load(p)
	return load("res://assets/surface/moon_horizon.jpg")

static func ground_tint(b: Dictionary) -> Color:
	# when a world borrows another's ground painting, shade it toward its own colours
	var key := tex_key(b)
	if ResourceLoader.exists("res://assets/surface/%s_ground.jpg" % key):
		return tint(b)
	var cols: Array = b.get("colours", [])
	if cols.size() < 2:
		cols = STYLE.get(key, [])
	if cols.size() < 2:
		return tint(b)
	return Color(cols[1]).lerp(Color.WHITE, 0.45) * tint(b)

static func _paint(key: String, dark: Color, light: Color, banded: bool) -> ImageTexture:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = hash(key)
	noise.fractal_octaves = 5
	noise.frequency = 0.018
	var light_dir := Vector3(-0.5, -0.45, 0.74).normalized()
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r2 := u * u + v * v
			if r2 > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var z := sqrt(1.0 - r2)
			var h := noise.get_noise_3d(u * 90.0, v * 90.0, z * 90.0) * 0.5 + 0.5
			if banded:
				h = 0.5 + 0.35 * sin(v * 18.0 + h * 3.0) + 0.15 * (h - 0.5)
			var c := dark.lerp(light, clampf(h, 0.0, 1.0))
			if key == "lava" and h > 0.62:
				c = c.lerp(Color(1.0, 0.75, 0.2), (h - 0.62) * 2.5)
			var lit := clampf(Vector3(u, v, z).dot(light_dir) * 0.85 + 0.25, 0.08, 1.0)
			var edge := clampf((1.0 - r2) * 8.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(c.r * lit, c.g * lit, c.b * lit, edge))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
