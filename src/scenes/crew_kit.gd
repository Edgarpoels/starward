extends RefCounted
## Shared crew pieces: race data, painted portraits (Gemini, 4 per race) and
## drawing an officer's portrait in its race-coloured frame with skill bars.

const UI = preload("res://src/scenes/ui_kit.gd")
const Data = preload("res://src/sim/Data.gd")

const ROLES := ["Science", "Navigation", "Engineering", "Communications", "Medicine"]
const POST := {"Science": "SCIENCE OFFICER", "Navigation": "NAVIGATOR", "Engineering": "ENGINEER",
	"Communications": "COMMS OFFICER", "Medicine": "DOCTOR"}
const POST_JOB := {
	"Science": "Reads scanners and spectra: finds minerals, judges purity, studies life and flaring stars.",
	"Navigation": "Flies the ship: FTL jumps that burn less fuel, steadier arrivals and safer wormhole exits; dodges fire.",
	"Engineering": "Keeps the ship alive: repairs in and after fights, cheaper refits, faster mining.",
	"Communications": "Talks to aliens: learns their languages faster and reads what they really mean.",
	"Medicine": "Heals the crew: runs the medbay, treats injuries and studies alien life safely."}
const NAMES := {
	"terran": ["Rin Calder", "Tomas Vey", "Priya Holm", "Juno Adeyemi", "Ezra Lind", "Mara Quill", "Dev Okafor", "Lena Sato", "Kofi Brandt", "Ana Reyes", "Sam Ito", "Noor Haddad"],
	"krellid": ["Tik-Ka-Ix", "Krr-Seven", "Zzt-Ama", "Chk-Tor", "Ix-Rr-Ka", "Tikka-Nine"],
	"sylvari": ["Aelwyn", "Thilora", "Faelis", "Seliath", "Orawyn", "Liswen"],
	"vaurak": ["Grak Vor-Dun", "Ushtor", "Krag Rekoth", "Dunagrak", "Torvush", "Reka Oth"],
	"aethel": ["Lumen-011", "Phi Velaa", "Tri-Ix", "Aalum", "Vel-10", "Ixphi"],
	"oort": ["Oolu", "Whamoo", "Nooble", "Lulee", "Boowha", "Ulnoo"]}

static var _races: Dictionary = {}
static var _tex: Dictionary = {}

static func races() -> Dictionary:
	if _races.is_empty():
		for r in Data.load_json("res://src/data/races.json"):
			_races[r["id"]] = r
	return _races

static func crew_races() -> Array:
	var out := []
	for id in ["terran", "krellid", "sylvari", "vaurak", "aethel", "oort"]:
		out.append(id)
	return out

static func race(id: String) -> Dictionary:
	return races().get(id, races().get("terran", {}))

static func colour(id: String) -> Color:
	return Color(String(race(id).get("colour", "#ffffff")))

const SEXES := ["f", "m", "x"]
const SEX_NAME := {"f": "Female", "m": "Male", "x": "Other"}
## skin tones for human crew, deepest to palest (portraits human_<sex>_<k>, sprite tints)
const SKINS := [Color(0.27, 0.17, 0.11), Color(0.4, 0.26, 0.17), Color(0.58, 0.39, 0.26), Color(0.76, 0.56, 0.4), Color(0.9, 0.72, 0.58), Color(0.97, 0.84, 0.74)]

## humans pick a face by sex and skin tone: portrait = 100 + sex×10 + skin
static func human_face(sex: String, skin: int) -> int:
	return 100 + maxi(0, SEXES.find(sex)) * 10 + clampi(skin, 0, 5)

static func face_sex(idx: int) -> String:
	return SEXES[(idx / 10) % 10 % 3] if idx >= 100 else ""

static func face_skin(idx: int) -> int:
	return idx % 10 if idx >= 100 and idx < 200 else -1

## other races: two faces per sex (portrait = 200 + sex×10 + k) as well as the four shared ones
static func alien_face(sex: String, k: int) -> int:
	return 200 + maxi(0, SEXES.find(sex)) * 10 + clampi(k, 0, 1)

## faces offered for a race and sex
static func faces(race_id: String, sex: String) -> Array:
	var out := []
	if race_id == "terran":
		for k in 6:
			out.append(human_face(sex, k))
		return out
	for k in 2:
		var f := alien_face(sex, k)
		if portrait(race_id, f) != null:
			out.append(f)
	return out + [0, 1, 2, 3]

static func portrait(race_id: String, idx: int) -> Texture2D:
	var key := "%s_%d" % [race_id, idx % 4]
	if idx >= 300:
		# the security crew (ShipState.face_for): fighter_human_0..5 in sheet order f, m, x, f, m, x
		key = "fighter_human_%d" % ((idx / 10) % 10 % 3 + 3 * (idx % 10 % 2))
	elif idx >= 200:
		key = "%s_%s_%d" % [race_id, face_sex(idx), idx % 10]
	elif idx >= 100:
		key = "human_%s_%d" % [face_sex(idx), face_skin(idx)]
	if not _tex.has(key):
		var path := "res://assets/portraits/%s.png" % key
		_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex[key]

## a crew member's portrait (the face ShipState.face_for chose for their race, sex and role)
static func draw_member(ci: CanvasItem, rect: Rect2, m: Dictionary, lit: bool = false) -> void:
	draw_portrait(ci, rect, String(m.get("race", "terran")), int(m.get("portrait", 0)), lit, fighter_face(m))

## the other races' security crew in their kit (assets/portraits/fighter_<race>.png); the two painted with a
## woman's or a man's face are only for those they suit
static func fighter_face(m: Dictionary) -> Texture2D:
	var rc := String(m.get("race", "terran"))
	if String(m.get("role", "")) != "Fighter" or rc == "terran":
		return null
	var sex := String(m.get("sex", "x"))
	if (rc == "sylvari" and sex == "m") or (rc == "aethel" and sex == "f"):
		return null
	var key := "fighter_" + rc
	if rc == "krellid" and int(m.get("portrait", 0)) % 2 == 1:
		key = "fighter_krellid_2"
	if not _tex.has(key):
		var path := "res://assets/portraits/%s.png" % key
		_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex[key]

static func max_level(race_id: String, skill: String) -> int:
	return maxi(1, int(float(race(race_id).get("caps", {}).get(skill, 180)) / 25.0))

static func draw_portrait(ci: CanvasItem, rect: Rect2, race_id: String, idx: int, lit: bool = false, face: Texture2D = null) -> void:
	var col := colour(race_id)
	ci.draw_rect(rect.grow(2.0), Color(col, 0.9 if lit else 0.55))
	ci.draw_rect(rect, Color(col.darkened(0.75), 1.0))
	var tx := face if face != null else portrait(race_id, idx)
	if tx:
		ci.draw_texture_rect(tx, rect, false)
	else:
		ci.draw_circle(rect.get_center(), rect.size.x * 0.3, col)
	if lit:
		ci.draw_rect(rect.grow(3.0), UI.GOLD, false, 1.5)

static func draw_skills(ci: CanvasItem, font: Font, at: Vector2, w: float, officer: Dictionary, show_caps: bool = true) -> void:
	# one row per skill: name, level pips up to the race ceiling, the post's skill in gold
	var race_id: String = officer.get("race", "terran")
	var sk: Dictionary = officer.get("skills", {})
	var y := at.y
	for r in ROLES:
		var lvl: int = int(sk.get(r, {}).get("level", 1)) if not sk.is_empty() else 1
		var top := max_level(race_id, r)
		var on_post: bool = officer.get("role", "") == r
		ci.draw_string(font, Vector2(at.x, y + 6), r.substr(0, 3).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, UI.GOLD if on_post else UI.PALE)
		var px := at.x + 20.0
		var pw := (w - 22.0) / 10.0
		for k in 10:
			var r2 := Rect2(px + k * pw, y + 1, pw - 1.0, 5)
			if k < lvl:
				ci.draw_rect(r2, UI.GOLD if on_post else UI.LOGO)
			elif k < top and show_caps:
				ci.draw_rect(r2, Color(colour(race_id), 0.28))
			else:
				ci.draw_rect(r2, Color(0, 0, 0, 0.35))
		y += 8.0

static func random_name(race_id: String, rng: RandomNumberGenerator, taken: Array = []) -> String:
	var list: Array = NAMES.get(race_id, NAMES["terran"])
	for k in 20:
		var n: String = list[rng.randi() % list.size()]
		if not n in taken:
			return n
	return list[0]
