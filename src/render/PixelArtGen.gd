extends RefCounted
## Procedural 16-bit sprites, made at runtime so the build needs no image files.

static func _img(w: int, h: int) -> Image:
	return Image.create(w, h, false, Image.FORMAT_RGBA8)

static func _tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)

static func _quant(x: float, steps: int) -> float:
	return floorf(clampf(x, 0.0, 0.999) * steps) / float(steps - 1)

static func planet(b: Dictionary, size: int, seed_text: String) -> ImageTexture:
	var img := _img(size, size)
	var n := FastNoiseLite.new()
	n.seed = hash(seed_text)
	n.frequency = 3.0 / size
	n.fractal_octaves = 3
	var cols: Array = b.get("colours", ["#888888", "#cccccc"])
	var c0 := Color(cols[0])
	var c1 := Color(cols[1])
	var banded: bool = b.get("banded", false)
	var ice: bool = b.get("ice_caps", false)
	var cracks: bool = b.get("cracks", false)
	var is_star: bool = b.get("type", "") == "star"
	var glow: Color = Color(b["glow"]) if b.has("glow") else Color(0, 0, 0, 0)
	var r := size * 0.5 - 1.0
	var light := Vector3(-0.6, -0.5, 0.62).normalized()
	for y in size:
		for x in size:
			var dx := (x + 0.5 - size * 0.5) / r
			var dy := (y + 0.5 - size * 0.5) / r
			var d2 := dx * dx + dy * dy
			if d2 > 1.0:
				if glow.a > 0.0 and d2 < 1.12:
					img.set_pixel(x, y, Color(glow, 0.55))
				continue
			var nz := sqrt(1.0 - d2)
			var t := n.get_noise_2d(x, y) * 0.5 + 0.5
			if banded:
				t = sin(dy * 9.0 + n.get_noise_2d(x * 0.3, y) * 2.0) * 0.5 + 0.5
			if cracks and absf(n.get_noise_2d(x * 2.0, y * 2.0)) < 0.04:
				t = 1.0
			var col := c0.lerp(c1, _quant(t, 4))
			if ice and absf(dy) > 0.78:
				col = Color("#f2f6ff")
			if is_star:
				img.set_pixel(x, y, col.lerp(Color("#fff6d0"), _quant(nz, 4) * 0.6))
				continue
			var lam := clampf(Vector3(dx, dy, nz).dot(light), 0.0, 1.0)
			var shade := 0.25 + 0.75 * _quant(lam, 5)
			col = Color(col.r * shade, col.g * shade, col.b * shade)
			if glow.a > 0.0 and nz < 0.3:
				col = col.lerp(glow, 0.35)
			img.set_pixel(x, y, col)
	return _tex(img)

static func starfield(w: int, h: int, seed_value: int) -> ImageTexture:
	var img := _img(w, h)
	img.fill(Color("#0b1210"))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in (w * h) / 180:
		var c := Color("#EFEDE3")
		var pick := rng.randf()
		if pick > 0.92:
			c = Color("#E0B23E")
		elif pick > 0.85:
			c = Color("#9cc7ff")
		c.a = rng.randf_range(0.35, 1.0)
		img.set_pixel(rng.randi_range(0, w - 1), rng.randi_range(0, h - 1), c)
	return _tex(img)

static func from_pattern(rows: Array, palette: Dictionary) -> ImageTexture:
	var h := rows.size()
	var w := String(rows[0]).length()
	var img := _img(w, h)
	for y in h:
		var line: String = rows[y]
		for x in w:
			var ch := line[x]
			if palette.has(ch):
				img.set_pixel(x, y, palette[ch])
	return _tex(img)

const SHIP := [
	"......G.......",
	".....GCG......",
	".....GCG......",
	"....GCCCG.....",
	"....GCYCG.....",
	"...GCCCCCG....",
	"..GGCCCCCGG...",
	".GMGCCCCCGMG..",
	".GMGGCCCGGMG..",
	".GM..GOG..MG..",
	"......O.......",
]

static func ship() -> ImageTexture:
	return from_pattern(SHIP, {"G": Color("#3E7A5E"), "C": Color("#EFEDE3"), "Y": Color("#E0B23E"), "M": Color("#1E4D3B"), "O": Color("#ff9a3b")})

static func rover() -> ImageTexture:
	return from_pattern([
		".WW..WW.",
		"WCCCCCCW",
		".CYGGYC.",
		".CGGGGC.",
		".CGGGGC.",
		"WCCCCCCW",
		".WW..WW.",
	], {"W": Color("#1D2B22"), "C": Color("#EFEDE3"), "G": Color("#3E7A5E"), "Y": Color("#E0B23E")})

static func lander() -> ImageTexture:
	return from_pattern([
		"....CC....",
		"...CYYC...",
		"..CCCCCC..",
		"..GCCCCG..",
		"..GGGGGG..",
		".G..OO..G.",
		"G........G",
	], {"C": Color("#EFEDE3"), "Y": Color("#E0B23E"), "G": Color("#3E7A5E"), "O": Color("#ff9a3b")})

static func officer(colour: Color) -> ImageTexture:
	return from_pattern([
		"..SS..",
		"..SS..",
		".CCCC.",
		"C.CC.C",
		"..CC..",
		"..II..",
		".I..I.",
		".I..I.",
	], {"S": Color("#e3b48c"), "C": colour, "I": Color("#1D2B22")})

static func altitude_colour(h: float) -> Color:
	# colour-coded altitude map: low blue -> green -> tan -> brown -> white peaks
	var stops := [Color("#22408a"), Color("#2f7fbf"), Color("#3DA24B"), Color("#c9b26b"), Color("#8a5a32"), Color("#f2f2f2")]
	var t := clampf(h, 0.0, 1.0) * (stops.size() - 1)
	var i := mini(int(t), stops.size() - 2)
	return (stops[i] as Color).lerp(stops[i + 1], _quant(t - i, 3))

static func altitude_map(heights: PackedFloat32Array, w: int, h: int) -> ImageTexture:
	var img := _img(w, h)
	for y in h:
		for x in w:
			img.set_pixel(x, y, altitude_colour(heights[y * w + x]))
	return _tex(img)

static func surface(heights: PackedFloat32Array, w: int, h: int, b: Dictionary) -> ImageTexture:
	var cols: Array = b.get("colours", ["#777777", "#bbbbbb"])
	var c0 := Color(cols[0])
	var c1 := Color(cols[1])
	var img := _img(w, h)
	for y in h:
		for x in w:
			var v := heights[y * w + x]
			var east := heights[y * w + mini(x + 1, w - 1)]
			var shade := clampf(0.9 + (v - east) * 4.0, 0.7, 1.1)
			var col := c0.lerp(c1, _quant(v, 4))
			img.set_pixel(x, y, Color(col.r * shade, col.g * shade, col.b * shade))
	return _tex(img)
