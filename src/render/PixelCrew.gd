extends RefCounted
## Crew sprite sheets for the HD-2D close fight.
##
## Two kinds of sheet, same grid (12 columns x 8 rows; see docs/gemini-crew-sprites.md):
##  * art/crew_sheets/<name>.png — the owner's Gemini sheets, full colour. Looked up as
##    <race>_<role>, then <race>_<sex>, then <race> (race: human krellid sylvari vaurak aethel oort pyre;
##    role: captain navigation communications science medicine engineering boarder; sex: f m x).
##    Any size works as long as the grid is even. A flat background (magenta, white or any
##    colour in the corner) is keyed out. An optional <name>.json can say {"cols": 12, "rows": 8}.
##  * art/crew_px/<body>.png — procedural placeholders (tools/pixelcrew/make_crew_sheets.py),
##    palette-indexed so each person gets their own skin, hair and uniform colours.

const COLS := 12
const ROWS := 8
const CELL := Vector2i(48, 56)        # placeholder cell; feet on y = 50, figure about 36 px tall
const FEET := 50.0
const FIG_PX := 40.0
const BODY_M := 2.0                   # the placeholder figure is this tall in the room (a touch over life size, so fights read)
const GEM_CELL := Vector2i(96, 112)   # Gemini cells are scaled to this (twice the detail, same size in the room)
const SHEET_DIR := "res://art/crew_sheets/"
const PX_DIR := "res://art/crew_px/"
## column of each animation's first frame, and its length
const ANIM := {"idle": [0, 2], "walk": [2, 6], "shoot": [8, 2], "hit": [10, 1], "down": [11, 1]}
## palette parts (see the generator)
enum { SKIN = 1, HAIR, UNI, TRIM, BOOT, GEAR, EYE, FEAT, ARMR, FLASH, PANTS }

static var _cache := {}

static func race_of(m: Dictionary) -> String:
	var r := String(m.get("race", "human"))
	return "human" if r in ["terran", "sol", "human"] else r

static func role_of(m: Dictionary) -> String:
	if int(m.get("team", 0)) == 1:
		return "boarder"
	var r := String(m.get("role", "")).to_lower()
	return r if r != "" else "crew"

static func sex_of(m: Dictionary) -> String:
	var s := String(m.get("sex", "x"))
	return s if s in ["f", "m", "x"] else "x"

## {tex, indexed, cell, px (metres per sheet pixel), feet_v, fig_v, name}
static func sheet_for(m: Dictionary) -> Dictionary:
	var race := race_of(m)
	for nm in [race + "_" + role_of(m), race + "_" + sex_of(m), race]:
		var got := _gemini(nm)
		if not got.is_empty():
			return got
	var body := ("human_" + sex_of(m)) if race == "human" else race
	if not ResourceLoader.exists(PX_DIR + body + ".png") and not FileAccess.file_exists(PX_DIR + body + ".png"):
		body = "human_x"
	return _indexed(body)

static func _read_image(path: String) -> Image:
	var img: Image = null
	if ResourceLoader.exists(path):
		var tx = load(path)
		if tx is Texture2D:
			img = (tx as Texture2D).get_image()
	if img == null and FileAccess.file_exists(path):
		img = Image.load_from_file(path)       # dropped in but not imported yet
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img

static func _indexed(body: String) -> Dictionary:
	var key := "px:" + body
	if _cache.has(key):
		return _cache[key]
	var img := _read_image(PX_DIR + body + ".png")
	if img == null:
		img = Image.create(CELL.x * COLS, CELL.y * ROWS, false, Image.FORMAT_RGBA8)
	var d := {"tex": ImageTexture.create_from_image(img), "indexed": true, "cell": CELL, "px": BODY_M / FIG_PX,
		"feet_v": FEET / CELL.y, "fig_v": FIG_PX / CELL.y, "name": body}
	_cache[key] = d
	return d

## a Gemini sheet, cut into the standard grid, background keyed out, each cell scaled to GEM_CELL
static func _gemini(nm: String) -> Dictionary:
	var key := "gem:" + nm
	if _cache.has(key):
		return _cache[key]
	var path := SHEET_DIR + nm + ".png"
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		_cache[key] = {}
		return {}
	var src := _read_image(path)
	if src == null:
		_cache[key] = {}
		return {}
	var cols := COLS
	var rows := ROWS
	var side_cols: Array = []
	var jp := SHEET_DIR + nm + ".json"
	if FileAccess.file_exists(jp):
		var j = JSON.parse_string(FileAccess.get_file_as_string(jp))
		if j is Dictionary:
			cols = int(j.get("cols", COLS))
			rows = int(j.get("rows", ROWS))
			side_cols = j.get("right_only_cols", [])
	var out := cut_sheet(src, cols, rows)
	if not side_cols.is_empty():
		fix_right_only(out, side_cols)
	var d := {"tex": ImageTexture.create_from_image(out), "indexed": false, "cell": GEM_CELL,
		"px": BODY_M / (FIG_PX * 2.0), "feet_v": FEET / CELL.y, "fig_v": FIG_PX / CELL.y, "name": nm}
	_cache[key] = d
	return d

## Turn any even grid into the game's grid: background out, every cell to GEM_CELL with the
## figure's feet on the same line. Extra columns are dropped; missing ones repeat the last frame.
static func cut_sheet(src: Image, cols: int, rows: int) -> Image:
	_key_background(src)
	var cw := src.get_width() / float(cols)
	var ch := src.get_height() / float(rows)
	var out := Image.create(GEM_CELL.x * COLS, GEM_CELL.y * ROWS, false, Image.FORMAT_RGBA8)
	for r in ROWS:
		var sr := mini(r, rows - 1)
		for c in COLS:
			var sc := mini(c, cols - 1)
			var cell := src.get_region(Rect2i(int(sc * cw), int(sr * ch), int(cw), int(ch)))
			# fit the cell into ours keeping its shape; the bottom of the cell is the floor line
			var k := minf(GEM_CELL.x / cw, GEM_CELL.y / ch)
			var w := maxi(1, int(cw * k))
			var h := maxi(1, int(ch * k))
			cell.resize(w, h, Image.INTERPOLATE_LANCZOS if k < 1.0 else Image.INTERPOLATE_NEAREST)
			for y in h:
				for x in w:
					var p := cell.get_pixel(x, y)
					p.a = 1.0 if p.a > 0.5 else 0.0
					cell.set_pixel(x, y, p)
			var feet_y := int(FEET / CELL.y * GEM_CELL.y)
			var dst := Vector2i(c * GEM_CELL.x + (GEM_CELL.x - w) / 2, r * GEM_CELL.y + feet_y - h + int(h * 0.06))
			out.blend_rect(cell, Rect2i(0, 0, w, h), dst)
	return out

## Some Gemini sheets draw a few frames (aim, recoil, hit) facing right in every row. Columns listed as
## "right_only_cols" in the sheet's .json are mended: rows facing left get the right-facing frame mirrored,
## rows facing away get that row's own idle frame (better a calm back than a face on the back of the head).
static func fix_right_only(img: Image, cols_fix: Array) -> void:
	var w := GEM_CELL.x
	var h := GEM_CELL.y
	for c in cols_fix:
		var right := img.get_region(Rect2i(int(c) * w, 2 * h, w, h))
		var mirrored := right.duplicate() as Image
		mirrored.flip_x()
		for r in ROWS:
			var src: Image = null
			if r in [5, 6, 7]:
				src = mirrored if r != 5 else img.get_region(Rect2i(0, r * h, w, h))
			elif r in [3, 4]:
				src = img.get_region(Rect2i(0, r * h, w, h))
			if src != null:
				img.fill_rect(Rect2i(int(c) * w, r * h, w, h), Color(0, 0, 0, 0))
				img.blit_rect(src, Rect2i(0, 0, w, h), Vector2i(int(c) * w, r * h))

static func _key_background(img: Image) -> void:
	var c0 := img.get_pixel(0, 0)
	if c0.a < 0.5:
		return                                   # already has a see-through background
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			var mag := p.r > 0.85 and p.b > 0.85 and p.g < 0.25
			if mag or (absf(p.r - c0.r) + absf(p.g - c0.g) + absf(p.b - c0.b)) < 0.12:
				img.set_pixel(x, y, Color(0, 0, 0, 0))

## one person's colours: 4 shades (x) of 16 parts (y)
static func palette(m: Dictionary, skin: Color, hair: Color, uniform: Color, trim: Color, feature: Color) -> ImageTexture:
	var img := Image.create(4, 16, false, Image.FORMAT_RGBA8)
	var team := int(m.get("team", 0))
	var base := {
		SKIN: skin, HAIR: hair, UNI: uniform, TRIM: trim,
		BOOT: Color(0.16, 0.15, 0.17) if team == 0 else Color(0.2, 0.12, 0.12),
		GEAR: Color(0.55, 0.58, 0.64), EYE: Color(0.06, 0.06, 0.1), FEAT: feature,
		ARMR: uniform.darkened(0.35).lerp(Color(0.45, 0.42, 0.4), 0.4), FLASH: Color(1.0, 0.92, 0.55),
		PANTS: uniform.darkened(0.45),
	}
	if race_of(m) == "pyre":
		base[EYE] = Color(1.0, 0.55, 0.15)
	for part in base:
		var c: Color = base[part]
		for s in 4:
			img.set_pixel(s, part, shade(c, s))
	return ImageTexture.create_from_image(img)

## pixel-art ramp: shadows cooler and darker, highlights warmer
static func shade(c: Color, s: int) -> Color:
	match s:
		0: return c.darkened(0.52).lerp(Color(0.12, 0.1, 0.28), 0.22)
		1: return c.darkened(0.24).lerp(Color(0.2, 0.2, 0.4), 0.06)
		2: return c
	return c.lightened(0.28).lerp(Color(1.0, 0.95, 0.8), 0.1)

## sheet row for a heading seen from a camera: 0 front, 2 right, 4 back, 6 left (clockwise from above)
static func dir_row(face3: Vector3, cam_basis: Basis) -> int:
	var right := cam_basis.x
	right.y = 0.0
	var fwd := -cam_basis.z
	fwd.y = 0.0
	if right.length() < 0.01 or fwd.length() < 0.01 or face3.length() < 0.01:
		return 0
	var sx := face3.dot(right.normalized())
	var sz := face3.dot(fwd.normalized())
	var a := atan2(sx, -sz)                 # 0 when facing the camera, +90° facing screen right
	return posmod(int(roundf(a / (PI / 4.0))), 8)
