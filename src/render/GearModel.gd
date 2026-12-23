extends RefCounted
## Weapons and armour as small 3D models, built in code from the item id (family, tier, rarity), so every
## item in gear.json can be seen in the hand, on the body, in the armoury and on a loot card.
## Each model is one mesh with at most two surfaces (painted metal with vertex colours, and glow), and is
## cached, so a room full of armed people stays cheap on a phone.
##
## Weapons: the grip is at the origin, the business end along +Z, up is +Y. Metres.
## Looks: tiers 1-2 olive and steel, 3-4 blue coils, 5-6 dark steel and orange plasma, 7-8 white, brass and
## violet. A rare or better find glows in its rarity's colour.

const Gear = preload("res://src/sim/Gear.gd")

const LOOKS := [
	{"body": Color(0.4, 0.45, 0.3), "dark": Color(0.2, 0.21, 0.22), "trim": Color(0.7, 0.55, 0.3), "edge": Color(0.75, 0.77, 0.78), "glow": Color(1.0, 0.82, 0.45)},
	{"body": Color(0.46, 0.53, 0.4), "dark": Color(0.22, 0.24, 0.28), "trim": Color(0.78, 0.62, 0.34), "edge": Color(0.8, 0.86, 0.92), "glow": Color(0.35, 0.78, 1.0)},
	{"body": Color(0.27, 0.28, 0.33), "dark": Color(0.13, 0.13, 0.16), "trim": Color(0.82, 0.42, 0.16), "edge": Color(0.95, 0.72, 0.45), "glow": Color(1.0, 0.5, 0.12)},
	{"body": Color(0.92, 0.9, 0.85), "dark": Color(0.3, 0.29, 0.34), "trim": Color(0.92, 0.72, 0.32), "edge": Color(0.86, 0.84, 1.0), "glow": Color(0.66, 0.5, 1.0)},
]
## how each family is carried, where the other hand goes and where shots leave (grip space)
const HOLD := {
	"blade": {"kind": "melee"}, "baton": {"kind": "melee"}, "greatblade": {"kind": "melee"}, "polearm": {"kind": "melee"},
	"gauntlet": {"kind": "fist"}, "shield": {"kind": "shield"},
	"pistol": {"kind": "pistol", "muzzle": 0.3}, "arc": {"kind": "pistol", "muzzle": 0.3},
	"smg": {"kind": "long", "fore": 0.3, "muzzle": 0.5}, "rifle": {"kind": "long", "fore": 0.4, "muzzle": 0.72},
	"marksman": {"kind": "long", "fore": 0.44, "muzzle": 1.0}, "heavy": {"kind": "long", "fore": 0.34, "muzzle": 0.57},
	"launcher": {"kind": "long", "fore": 0.48, "muzzle": 0.69}, "foam": {"kind": "long", "fore": 0.28, "muzzle": 0.49},
	"thrown": {"kind": "thrown", "muzzle": 0.1}, "grenadier": {"kind": "thrown", "muzzle": 0.1},
}

var v := [PackedVector3Array(), PackedVector3Array()]
var n := [PackedVector3Array(), PackedVector3Array()]
var c := [PackedColorArray(), PackedColorArray()]
var ix := [PackedInt32Array(), PackedInt32Array()]
# a third surface wearing one of the owner's painted pictures (assets/gear/hand, assets/gear/worn)
var pv := PackedVector3Array()
var pn := PackedVector3Array()
var pu := PackedVector2Array()
var pi := PackedInt32Array()
var pc := PackedColorArray()
var ptex: Texture2D
static var _pmats := {}
static var _cache := {}
static var _mat: StandardMaterial3D
static var _gmat: StandardMaterial3D

# --- the builder -------------------------------------------------------------------------------------

func put(mesh: PrimitiveMesh, xf: Transform3D, col: Color, glow := false) -> void:
	var s := 1 if glow else 0
	var a := mesh.get_mesh_arrays()
	var base: int = v[s].size()
	var nb := xf.basis.inverse().transposed()
	for p in a[Mesh.ARRAY_VERTEX]:
		v[s].append(xf * p)
		c[s].append(col)
	for q in a[Mesh.ARRAY_NORMAL]:
		n[s].append((nb * q).normalized())
	for i in a[Mesh.ARRAY_INDEX]:
		ix[s].append(base + i)

func box(at: Vector3, size: Vector3, col: Color, glow := false, rot := Vector3.ZERO) -> void:
	var m := BoxMesh.new()
	m.size = size
	put(m, Transform3D(Basis.from_euler(rot), at), col, glow)

## a cylinder along z from the middle `at`
func rod(at: Vector3, r: float, ln: float, col: Color, glow := false, r_end := -1.0, sides := 10) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if r_end < 0.0 else r_end
	m.height = ln
	m.radial_segments = sides
	m.rings = 1
	put(m, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at), col, glow)

func ball(at: Vector3, r: Vector3, col: Color, glow := false, half := false, rot := Vector3.ZERO) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 1.0 if half else 2.0
	m.is_hemisphere = half
	m.radial_segments = 14
	m.rings = 6
	put(m, Transform3D(Basis.from_euler(rot) * Basis.from_scale(r), at), col, glow)

## an upright barrel round the body: half sizes at the bottom and top, 10 sides
func band(at: Vector3, r_bot: Vector2, r_top: Vector2, h: float, col: Color, glow := false) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = 1.0
	m.top_radius = r_top.x / r_bot.x
	m.height = h
	m.radial_segments = 14
	m.rings = 1
	put(m, Transform3D(Basis.from_scale(Vector3(r_bot.x, 1.0, r_bot.y)), at), col, glow)

func build() -> ArrayMesh:
	var am := ArrayMesh.new()
	for s in 2:
		if v[s].is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v[s]
		a[Mesh.ARRAY_NORMAL] = n[s]
		a[Mesh.ARRAY_COLOR] = c[s]
		a[Mesh.ARRAY_INDEX] = ix[s]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		am.surface_set_material(am.get_surface_count() - 1, metal() if s == 0 else light())
	if not pv.is_empty() and ptex != null:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pv
		a[Mesh.ARRAY_NORMAL] = pn
		a[Mesh.ARRAY_TEX_UV] = pu
		a[Mesh.ARRAY_COLOR] = pc
		a[Mesh.ARRAY_INDEX] = pi
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		am.surface_set_material(am.get_surface_count() - 1, painted(ptex))
	return am

## the picture as a cut-out: hard edges, a little of its own light so it reads on a dark deck
static func painted(tx: Texture2D) -> StandardMaterial3D:
	if not _pmats.has(tx):
		var m := StandardMaterial3D.new()
		m.albedo_texture = tx
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.6
		m.metallic_specular = 0.35
		m.emission_enabled = true
		m.emission_texture = tx
		m.emission_energy_multiplier = 0.2
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_pmats[tx] = m
	return _pmats[tx]

static func art(kind: String, part: String, look: int) -> Texture2D:
	var p := "res://assets/gear/%s/%s_%d.png" % [kind, part, look + 1]
	return load(p) if ResourceLoader.exists(p) else null

## where each painted weapon is held: length (m), the grip in the picture (0..1 across, 0..1 down), thickness (m)
const PAINTED := {
	"blade": [0.82, 0.13, 0.5, 0.03], "baton": [0.68, 0.15, 0.5, 0.06], "greatblade": [1.4, 0.12, 0.5, 0.045], "polearm": [2.0, 0.36, 0.5, 0.04],
	"pistol": [0.34, 0.16, 0.72, 0.045], "arc": [0.4, 0.14, 0.72, 0.05], "smg": [0.58, 0.13, 0.72, 0.06], "rifle": [0.98, 0.26, 0.76, 0.06],
	"marksman": [1.28, 0.22, 0.82, 0.055], "heavy": [0.66, 0.13, 0.76, 0.1], "launcher": [0.9, 0.23, 0.74, 0.1], "foam": [0.58, 0.15, 0.5, 0.08],
	"grenadier": [0.2, 0.5, 0.5, 0.12], "thrown": [0.34, 0.5, 0.5, 0.02]}

## a painted weapon with thickness: the picture stacked in thin slices from one side to the other
func _slab(fam: String, tx: Texture2D) -> void:
	var s: Array = PAINTED[fam]
	var ln: float = s[0]
	var h := ln * tx.get_height() / tx.get_width()
	var gun := String(HOLD[fam]["kind"]) in ["long", "pistol"]
	var z0 := -ln * float(s[1]) + (0.0 if not String(HOLD[fam]["kind"]) == "thrown" else 0.09)
	var y1 := h * float(s[2]) - (0.05 if gun else 0.0)
	ptex = tx
	var flat := fam == "thrown"                    # a disc lies flat and spins about its middle
	var n_sl := 3 if flat else 7
	for i in n_sl:
		var x := float(s[3]) * (float(i) / (n_sl - 1) - 0.5)
		var shade := Color.WHITE if i == 0 or i == n_sl - 1 else Color(0.5, 0.5, 0.5)
		var nx := Vector3(signf(x) if absf(x) > 1e-5 else 1.0, 0, 0)
		var q := [Vector3(x, y1, z0), Vector3(x, y1, z0 + ln), Vector3(x, y1 - h, z0 + ln), Vector3(x, y1 - h, z0)]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var b := pv.size()
		for k in 4:
			pv.append(q[k] if not flat else Vector3(q[k].y, q[k].x, q[k].z))
			pn.append(nx if not flat else Vector3(0, nx.x, 0))
			pu.append(uv[k])
			pc.append(shade)
		for k in [0, 1, 2, 0, 2, 3]:
			pi.append(b + k)

## a shield: the picture facing ahead, bowed a little
func _slab_front(tx: Texture2D, h: float) -> void:
	ptex = tx
	var w := h * tx.get_width() / tx.get_height()
	for z in [0.04, 0.055, 0.07]:
		var b := pv.size()
		var n_col := 6
		for i in n_col + 1:
			var u := float(i) / n_col
			var bow := -0.07 * pow(absf(u * 2.0 - 1.0), 2.0)
			for k in 2:
				pv.append(Vector3((u - 0.5) * w, (0.5 - k) * h, z + bow))
				pn.append(Vector3((u - 0.5) * 0.6, 0, 1).normalized())
				pu.append(Vector2(u, k))
				pc.append(Color.WHITE)
		for i in n_col:
			for k in [0, 2, 1, 1, 2, 3]:
				pi.append(b + i * 2 + k)

## a rounded piece wearing a picture painted from the front: x across it, y down it. `back_v` squeezes the
## back of the piece into the top part of the picture (the back of a helmet has no face opening).
func _wrap(mesh: PrimitiveMesh, xf: Transform3D, box: AABB, tx: Texture2D, mirror := false, back_v := 1.0) -> void:
	ptex = tx
	var a := mesh.get_mesh_arrays()
	var b := pv.size()
	var nb := xf.basis.inverse().transposed()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in vs.size():
		var p := xf * vs[i]
		var nn := (nb * ns[i]).normalized()
		pv.append(p)
		pn.append(nn)
		var u := clampf((p.x - box.position.x) / box.size.x, 0.02, 0.98)
		var w := clampf((box.end.y - p.y) / box.size.y, 0.01, 0.99)
		pu.append(Vector2(1.0 - u if mirror else u, w * lerpf(1.0, back_v, smoothstep(0.15, -0.25, nn.z))))
		pc.append(Color.WHITE)
	for i in a[Mesh.ARRAY_INDEX]:
		pi.append(b + i)

static func metal() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.metallic = 0.35
		_mat.roughness = 0.42
		_mat.rim_enabled = true
		_mat.rim = 0.4
	return _mat

static func light() -> StandardMaterial3D:
	if _gmat == null:
		_gmat = StandardMaterial3D.new()
		_gmat.vertex_color_use_as_albedo = true
		_gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _gmat

# --- what an item is ---------------------------------------------------------------------------------

static func family(id: String) -> String:
	var ft := Gear.family_of(id)
	if not ft.is_empty():
		return String(ft[0])
	return "foam" if Gear.base_id(id) == "foam_gun" else ""

static func hold(id: String) -> Dictionary:
	return HOLD.get(family(id), {})

static func palette(id: String) -> Dictionary:
	var ft := Gear.family_of(id)
	var t := 1 if ft.is_empty() else int(ft[1])
	var lk: Dictionary = (LOOKS[clampi((t - 1) / 2, 0, 3)] as Dictionary).duplicate()
	var r := Gear.rarity_of(id)
	if r >= 2:
		lk["glow"] = Gear.rarity_colour(r)
	if r == 4:
		lk["trim"] = Color(1.0, 0.78, 0.3)
	return lk

## the colour of its shots, blades and sparks
static func glow_colour(id: String) -> Color:
	return palette(id)["glow"]

static func weapon(id: String) -> ArrayMesh:
	var fam := family(id)
	if fam == "" or not HOLD.has(fam):
		return null
	var key := "w|" + id
	if _cache.has(key):
		return _cache[key]
	var g := new()
	var ft := Gear.family_of(id)
	var t := 1 if ft.is_empty() else int(ft[1])
	var tx := art("hand", fam, clampi((t - 1) / 2, 0, 3))
	if tx != null and PAINTED.has(fam):
		g._slab(fam, tx)
	elif tx != null and fam == "shield":
		g._slab_front(tx, 0.95)
	else:
		g._weapon(fam, t, palette(id))
	_cache[key] = g.build()
	return _cache[key]

func _weapon(fam: String, t: int, p: Dictionary) -> void:
	var B: Color = p["body"]
	var D: Color = p["dark"]
	var T: Color = p["trim"]
	var E: Color = p["edge"]
	var G: Color = p["glow"]
	var hot := t >= 3                     # from light weapons up, the edge or barrel itself glows
	var k := 1.0 + 0.035 * (t - 1)        # better ones are a little bigger
	match fam:
		"blade":
			rod(Vector3(0, 0, -0.02), 0.022, 0.2, D)
			rod(Vector3(0, 0, -0.13), 0.032, 0.04, T)
			box(Vector3(0, 0, 0.1), Vector3(0.035, 0.17 + 0.01 * t, 0.035), T)
			var ln := (0.5 if t == 1 else 0.78) * k
			box(Vector3(0, 0, 0.12 + ln * 0.5), Vector3(0.018, 0.075, ln), E)
			box(Vector3(0, 0.034, 0.12 + ln * 0.5), Vector3(0.024, 0.016, ln), G if hot else E.lightened(0.2), hot)
			box(Vector3(0, -0.034, 0.12 + ln * 0.5), Vector3(0.024, 0.016, ln), G if hot else E.lightened(0.2), hot)
			box(Vector3(0, 0, 0.12 + ln + 0.03), Vector3(0.018, 0.053, 0.053), E, false, Vector3(PI * 0.25, 0, 0))
			if t >= 5:
				ball(Vector3(0, 0, 0.1), Vector3.ONE * 0.035, G, true)
		"baton":
			rod(Vector3(0, 0, -0.02), 0.024, 0.24, D)
			rod(Vector3(0, 0, 0.3), 0.026, 0.42 * k, B)
			if t <= 2:
				rod(Vector3(0, 0, 0.44), 0.032, 0.12, G, true)
			else:
				var hr := 0.055 + 0.008 * t
				rod(Vector3(0, 0, 0.56 * k), hr, 0.17, B, false, hr * 0.85, 8)
				rod(Vector3(0, 0, 0.5 * k), hr * 1.12, 0.03, G, true, -1.0, 8)
				rod(Vector3(0, 0, 0.62 * k), hr * 1.08, 0.03, G, true, -1.0, 8)
				if t >= 5:
					for a in 4:
						box(Vector3(cos(a * PI * 0.5), sin(a * PI * 0.5), 0) * hr + Vector3(0, 0, 0.56 * k), Vector3(0.03, 0.03, 0.13), T)
		"greatblade":
			rod(Vector3(0, 0, -0.1), 0.024, 0.42, D)
			ball(Vector3(0, 0, -0.33), Vector3.ONE * 0.042, T)
			box(Vector3(0, 0, 0.13), Vector3(0.05, 0.32, 0.05), T)
			var ln := 1.12 * k
			box(Vector3(0, 0, 0.15 + ln * 0.5), Vector3(0.026, 0.13, ln), E)
			box(Vector3(0, 0, 0.15 + ln * 0.45), Vector3(0.034, 0.04, ln * 0.8), G if t >= 2 else D, t >= 2)
			for sg in [1.0, -1.0]:
				box(Vector3(0, 0.066 * sg, 0.15 + ln * 0.5), Vector3(0.03, 0.018, ln), G if hot else E.lightened(0.25), hot)
			box(Vector3(0, 0, 0.15 + ln + 0.055), Vector3(0.026, 0.092, 0.092), E, false, Vector3(PI * 0.25, 0, 0))
		"polearm":
			rod(Vector3(0, 0, 0.2), 0.02, 1.9, D)
			for z in [-0.35, 0.1, 0.55]:
				rod(Vector3(0, 0, z), 0.026, 0.07, T)
			rod(Vector3(0, 0, -0.77), 0.03, 0.08, T, false, 0.02)
			rod(Vector3(0, 0, 1.33), 0.05, 0.36, G if hot else E, hot, 0.004, 6)
			if t >= 3:
				box(Vector3(0, 0.12, 1.05), Vector3(0.022, 0.22, 0.2), E)
				box(Vector3(0, 0.235, 1.05), Vector3(0.028, 0.02, 0.24), G, true)
			if t >= 5:
				box(Vector3(0, -0.1, 1.05), Vector3(0.022, 0.16, 0.12), T)
		"gauntlet":
			box(Vector3(0, 0, 0.02), Vector3(0.13, 0.12, 0.15), B)
			box(Vector3(0, 0.0, 0.11), Vector3(0.135, 0.1, 0.05), G if t >= 2 else E, t >= 2)
			rod(Vector3(0, 0, -0.13), 0.075, 0.16, B, false, 0.068)
			rod(Vector3(0, 0, -0.06), 0.08, 0.025, T)
			if t >= 5:
				for x in [-0.045, 0.0, 0.045]:
					box(Vector3(x, 0.02, 0.2), Vector3(0.016, 0.03, 0.16), E)
		"shield":
			# faces +Z; held by its back
			if t <= 2:
				box(Vector3(0, 0, 0.06), Vector3(0.52, 0.86, 0.035), B)
				box(Vector3(0, 0.2, 0.08), Vector3(0.34, 0.12, 0.02), Color(0.6, 0.8, 0.9))
				for sg in [-1.0, 1.0]:
					box(Vector3(0.265 * sg, 0, 0.065), Vector3(0.03, 0.9, 0.055), T)
					box(Vector3(0, 0.44 * sg, 0.065), Vector3(0.56, 0.03, 0.055), T)
			else:
				box(Vector3(0, 0, 0.05), Vector3(0.16, 0.5, 0.06), B)
				ball(Vector3(0, 0, 0.09), Vector3(0.07, 0.07, 0.05), G, true)
				for sg in [-1.0, 1.0]:
					box(Vector3(0.24 * sg, 0, 0.05), Vector3(0.33, 0.8, 0.012), Color(G.r, G.g, G.b).lerp(E, 0.35).darkened(0.25), true)
					box(Vector3(0.41 * sg, 0, 0.05), Vector3(0.022, 0.84, 0.03), T)
				box(Vector3(0, 0.41, 0.05), Vector3(0.84, 0.022, 0.03), T)
				box(Vector3(0, -0.41, 0.05), Vector3(0.84, 0.022, 0.03), T)
		"pistol", "arc":
			box(Vector3(0, -0.045, -0.02), Vector3(0.036, 0.12, 0.05), D, false, Vector3(-0.25, 0, 0))
			box(Vector3(0, 0.03, 0.09), Vector3(0.048, 0.066, 0.24), B)
			box(Vector3(0, 0.068, 0.07), Vector3(0.022, 0.014, 0.18), T)
			if fam == "pistol":
				rod(Vector3(0, 0.035, 0.25), 0.017 + 0.002 * t, 0.12, G if t >= 5 else D, t >= 5)
				box(Vector3(0, 0.03, 0.09), Vector3(0.052, 0.016, 0.16), G, true)
			else:
				for i in 3:
					rod(Vector3(0, 0.035, 0.22 + 0.045 * i), 0.044 - 0.008 * i, 0.02, G, true)
				rod(Vector3(0, 0.035, 0.27), 0.014, 0.16, T)
				ball(Vector3(0, 0.035, 0.36), Vector3.ONE * 0.026, G, true)
		"smg":
			_stock(-0.2, D, 0.14)
			box(Vector3(0, 0.03, 0.13), Vector3(0.065, 0.1, 0.36), B)
			box(Vector3(0, -0.09, 0.15), Vector3(0.036, 0.18, 0.06), D, false, Vector3(0.15, 0, 0))
			rod(Vector3(0, 0.04, 0.4), 0.032, 0.18, D)
			for i in 3:
				rod(Vector3(0, 0.04, 0.35 + 0.05 * i), 0.037, 0.016, G, true)
			box(Vector3(0, 0.09, 0.12), Vector3(0.026, 0.02, 0.24), T)
		"rifle":
			_stock(-0.3, B, 0.24)
			box(Vector3(0, 0.03, 0.12), Vector3(0.07, 0.11, 0.42), B)
			box(Vector3(0, -0.08, 0.16), Vector3(0.042, 0.15, 0.08), D, false, Vector3(0.2, 0, 0))
			box(Vector3(0, 0.035, 0.42), Vector3(0.062, 0.075, 0.24), D)
			rod(Vector3(0, 0.045, 0.64), 0.021, 0.24, G if t >= 5 else D, t >= 5)
			for i in (1 if t == 1 else 3):
				rod(Vector3(0, 0.045, 0.6 + 0.06 * i), 0.032, 0.018, G if t > 1 else T, t > 1)
			box(Vector3(0, 0.03, 0.2), Vector3(0.076, 0.02, 0.26), G, true)
			box(Vector3(0, 0.115, 0.1), Vector3(0.034, 0.05, 0.12), D)
		"marksman":
			_stock(-0.34, B, 0.28)
			box(Vector3(0, 0.03, 0.12), Vector3(0.06, 0.09, 0.44), B)
			box(Vector3(0, -0.07, 0.14), Vector3(0.036, 0.11, 0.07), D)
			box(Vector3(0, 0.035, 0.44), Vector3(0.05, 0.055, 0.3), D)
			rod(Vector3(0, 0.045, 0.8), 0.018, 0.5, G if t >= 5 else D, t >= 5)
			rod(Vector3(0, 0.045, 1.04), 0.032, 0.09, T)
			rod(Vector3(0, 0.135, 0.12), 0.032, 0.28, D)
			rod(Vector3(0, 0.135, 0.265), 0.034, 0.012, G, true)
			for i in mini(4, t):
				rod(Vector3(0, 0.045, 0.62 + 0.09 * i), 0.028, 0.014, G, true)
		"heavy":
			_stock(-0.26, D, 0.2)
			box(Vector3(0, 0.03, 0.12), Vector3(0.11, 0.15, 0.4), B)
			rod(Vector3(0, 0.045, 0.45), 0.068, 0.34, D, false, 0.075)
			rod(Vector3(0, 0.045, 0.6), 0.084, 0.06, T)
			rod(Vector3(0, 0.045, 0.635), 0.055, 0.02, G, true)
			for sg in [-1.0, 1.0]:
				box(Vector3(0.058 * sg, 0.03, 0.14), Vector3(0.012, 0.03, 0.28), G, true)
			box(Vector3(0, -0.1, 0.1), Vector3(0.07, 0.12, 0.12), D)
		"launcher":
			_stock(-0.24, D, 0.18)
			box(Vector3(0, 0.03, 0.08), Vector3(0.08, 0.12, 0.3), B)
			rod(Vector3(0, 0.05, 0.42), 0.058, 0.44, B)
			rod(Vector3(0, 0.05, 0.64), 0.07, 0.05, T)
			rod(Vector3(0, -0.055, 0.2), 0.085, 0.12, D, false, -1.0, 12)
			for i in 6:
				var a := TAU * i / 6.0
				rod(Vector3(cos(a) * 0.05, -0.055 + sin(a) * 0.05, 0.264), 0.018, 0.012, G, true)
		"foam":
			box(Vector3(0, 0.03, 0.1), Vector3(0.07, 0.1, 0.36), B)
			ball(Vector3(0, 0.13, 0.0), Vector3(0.075, 0.075, 0.16), Color(0.85, 0.86, 0.84))
			rod(Vector3(0, 0.035, 0.4), 0.03, 0.26, D, false, 0.05)
			rod(Vector3(0, 0.035, 0.53), 0.045, 0.02, Color(0.7, 1.0, 0.9), true)
			box(Vector3(0, -0.06, 0.02), Vector3(0.036, 0.12, 0.05), D)
		"thrown":
			var m := CylinderMesh.new()
			m.top_radius = 0.13
			m.bottom_radius = 0.13
			m.height = 0.018
			m.radial_segments = 6 if t < 3 else 12
			m.rings = 1
			put(m, Transform3D(Basis(), Vector3(0, 0, 0.1)), E)
			for i in 4 if t >= 2 else 3:
				var a := TAU * i / (4.0 if t >= 2 else 3.0)
				box(Vector3(cos(a) * 0.14, 0, 0.1 + sin(a) * 0.14), Vector3(0.09, 0.012, 0.04), T if t < 3 else G, t >= 3, Vector3(0, -a + 0.6, 0))
			ball(Vector3(0, 0, 0.1), Vector3(0.045, 0.02, 0.045), G, true)
		"grenadier":
			ball(Vector3(0, 0, 0.06), Vector3(0.062, 0.062, 0.075), B)
			rod(Vector3(0, 0, 0.06), 0.066, 0.025, G, true)
			rod(Vector3(0, 0, 0.14), 0.028, 0.05, T)
			box(Vector3(0, 0.035, 0.12), Vector3(0.02, 0.02, 0.1), D)

func _stock(z: float, col: Color, ln: float) -> void:
	box(Vector3(0, -0.05, -0.02), Vector3(0.038, 0.13, 0.055), Color(0.14, 0.14, 0.15), false, Vector3(-0.25, 0, 0))
	box(Vector3(0, 0.0, z + ln * 0.35), Vector3(0.045, 0.085, ln), col, false, Vector3(0.1, 0, 0))
	box(Vector3(0, -0.015, z - ln * 0.12), Vector3(0.05, 0.14, 0.03), Color(0.14, 0.14, 0.15))

# --- armour: built to the wearer's own measurements ----------------------------------------------------

## m = the body's boxes at rest (see Fighter3D.measure_body), in the figure's space: head, chest, shin_l, …
## Returns {part: mesh}, each in the figure's space; Fighter3D hangs each on its bone.
const WORN := [
	{"body": Color(0.6, 0.64, 0.56), "dark": Color(0.36, 0.23, 0.15), "trim": Color(0.45, 0.28, 0.17)},
	{"body": Color(0.42, 0.5, 0.31), "dark": Color(0.25, 0.27, 0.2), "trim": Color(0.72, 0.53, 0.28)},
	{"body": Color(0.36, 0.37, 0.4), "dark": Color(0.17, 0.17, 0.19), "trim": Color(0.25, 0.25, 0.28), "glow": Color(1.0, 0.5, 0.12)},
	{"body": Color(0.92, 0.9, 0.86), "dark": Color(0.35, 0.33, 0.38), "trim": Color(0.85, 0.65, 0.3), "glow": Color(0.5, 0.42, 1.0)}]

static func armour(slot: String, id: String, m: Dictionary) -> Dictionary:
	var ft := Gear.family_of(id)
	if ft.is_empty() or m.is_empty():
		return {}
	var key := "a|%s|%s" % [id, m.get("key", "")]
	if _cache.has(key):
		return _cache[key]
	var t := int(ft[1])
	var p := palette(id)
	var look := clampi((t - 1) / 2, 0, 3)
	for k in WORN[look]:                    # armour colours follow the painted sheets
		if not (k == "glow" and Gear.rarity_of(id) >= 2):
			p[k] = WORN[look][k]
	var out := {}
	match slot:
		"head":
			out["head"] = _helmet(look, p, m["head"])
		"armour":
			out["chest"] = _chest(look, p, m["chest"])
			for sd in ["l", "r"]:
				out["upper_arm_" + sd] = _pauldron(look, p, m["shoulder_" + sd], 1.0 if sd == "l" else -1.0)
		"legs":
			for sd in ["l", "r"]:
				out["shin_" + sd] = _limb("shin", look, p, m["shin_" + sd], sd == "r")
				out["thigh_" + sd] = _limb("thigh", look, p, m["thigh_" + sd], sd == "r")
	_cache[key] = out
	return out

static func _helmet(look: int, p: Dictionary, b: AABB) -> ArrayMesh:
	var g := new()
	var mid := b.get_center()
	var r := b.size * 0.5 * Vector3(1.12, 1.08, 1.12)
	var top := mid + Vector3(0, r.y * 0.12, 0)
	var tx := art("worn", "helm", look)
	if tx != null:
		r = b.size * 0.5 * Vector3(1.3, 1.16, 1.2)
		var c0 := mid + Vector3(0, r.y * 0.05, 0)
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 24
		sm.rings = 14
		g._wrap(sm, Transform3D(Basis.from_scale(r), c0), AABB(c0 - r, r * 2.0), tx, false, 0.34)
		return g.build()
	match look:
		0:      # a padded hood: the face stays open
			g.ball(top + Vector3(0, r.y * 0.05, -r.z * 0.06), Vector3(r.x, r.y * 0.9, r.z), p["body"], false, true)
			g.ball(top + Vector3(0, -r.y * 0.25, -r.z * 0.35), Vector3(r.x * 0.98, r.y * 0.72, r.z * 0.72), p["body"].darkened(0.12))
			g.band(top + Vector3(0, r.y * 0.06, -r.z * 0.03), Vector2(r.x * 1.03, r.z * 1.03), Vector2(r.x * 1.03, r.z * 1.03), r.y * 0.1, p["trim"])
		1:      # a deck helmet: shell, brow and cheeks, open face
			g.ball(top, Vector3(r.x * 1.04, r.y * 0.98, r.z * 1.05), p["body"], false, true)
			g.ball(top + Vector3(0, -r.y * 0.25, -r.z * 0.32), Vector3(r.x * 1.02, r.y * 0.78, r.z * 0.76), p["body"])
			g.band(top + Vector3(0, r.y * 0.05, 0), Vector2(r.x * 1.1, r.z * 1.12), Vector2(r.x * 1.07, r.z * 1.08), r.y * 0.14, p["trim"])
			g.box(top + Vector3(0, r.y * 0.45, r.z * 0.9), Vector3(r.x * 0.5, r.y * 0.16, r.z * 0.2), p["glow"], true)
			for sg in [-1.0, 1.0]:
				g.box(top + Vector3(r.x * 1.0 * sg, -r.y * 0.35, r.z * 0.15), Vector3(r.x * 0.16, r.y * 0.6, r.z * 0.6), p["dark"])
		_:      # sealed helmets with a lit visor; the finest wears a crest
			g.ball(mid + Vector3(0, r.y * 0.04, 0), Vector3(r.x * 1.06, r.y * 1.05, r.z * 1.04), p["body"])
			g.ball(mid + Vector3(0, r.y * 0.06, r.z * 0.24), Vector3(r.x * 0.88, r.y * 0.34, r.z * 0.9), p["glow"], true)
			g.box(mid + Vector3(0, -r.y * 0.55, r.z * 0.72), Vector3(r.x * 0.8, r.y * 0.34, r.z * 0.5), p["dark"])
			for sg in [-1.0, 1.0]:
				g.ball(mid + Vector3(r.x * 1.02 * sg, 0, -r.z * 0.05), Vector3(r.x * 0.16, r.y * 0.3, r.z * 0.32), p["trim"])
			if look == 3:
				g.box(mid + Vector3(0, r.y * 1.08, -r.z * 0.15), Vector3(r.x * 0.14, r.y * 0.36, r.z * 1.5), p["trim"], false, Vector3(-0.15, 0, 0))
				g.box(mid + Vector3(0, r.y * 1.28, -r.z * 0.2), Vector3(r.x * 0.1, r.y * 0.08, r.z * 1.3), p["glow"], true, Vector3(-0.15, 0, 0))
	return g.build()

static func _chest(look: int, p: Dictionary, b: AABB) -> ArrayMesh:
	var g := new()
	var mid := b.get_center()
	var hx := b.size.x * 0.5
	var hz := b.size.z * 0.5
	var y0 := b.position.y - b.size.y * 0.06
	var h := b.size.y * 1.06
	var grow := 1.1 + 0.015 * look
	var tx := art("worn", "torso", look)
	if tx != null:
		var cm := CylinderMesh.new()
		cm.bottom_radius = 0.9
		cm.top_radius = 0.96
		cm.height = 1.0
		cm.radial_segments = 24
		cm.rings = 4
		cm.cap_top = false
		cm.cap_bottom = false
		var sx := hx * 1.16
		var ht := h * 1.16
		var c0 := Vector3(mid.x, y0 + h * 0.5, mid.z)
		g._wrap(cm, Transform3D(Basis.from_scale(Vector3(sx, ht, hz * 1.24)), c0), AABB(c0 - Vector3(sx * 0.97, ht * 0.5, 1), Vector3(sx * 1.94, ht, 2)), tx)
		return g.build()
	g.band(Vector3(mid.x, y0 + h * 0.4, mid.z), Vector2(hx * 0.92, hz * 0.98) * grow, Vector2(hx * 1.0, hz * 1.04) * grow, h * 0.74, p["body"])
	g.band(Vector3(mid.x, y0 + h * 0.05, mid.z), Vector2(hx * 0.9, hz * 0.98) * grow, Vector2(hx * 0.9, hz * 0.98) * grow, h * 0.09, p["trim"])
	var f := mid.z + hz * 1.0 * grow
	if look >= 1:
		for sg in [-1.0, 1.0]:      # two chest plates, tilted out
			g.box(Vector3(mid.x + hx * 0.42 * sg, y0 + h * 0.6, f - 0.012), Vector3(hx * 0.74, h * 0.3, 0.05), p["body"].lightened(0.1), false, Vector3(0.12, 0.22 * sg, 0))
			g.box(Vector3(mid.x + hx * 0.42 * sg, y0 + h * 0.43, f - 0.0), Vector3(hx * 0.74, 0.016, 0.05), p["trim"], false, Vector3(0.12, 0.22 * sg, 0))
		g.box(Vector3(mid.x, y0 + h * 0.5, mid.z - hz * 1.04 * grow), Vector3(hx * 1.0, h * 0.46, 0.08), p["dark"])
	if look >= 2:
		g.ball(Vector3(mid.x, y0 + h * 0.56, f + 0.022), Vector3(0.034, 0.034, 0.02), p["glow"], true)
		for sg in [-1.0, 1.0]:
			g.box(Vector3(mid.x + hx * 0.3 * sg, y0 + h * 0.26, f - 0.012), Vector3(hx * 0.45, 0.014, 0.03), p["glow"], true, Vector3(0, 0, 0.35 * sg))
	else:
		g.box(Vector3(mid.x + hx * 0.4, y0 + h * 0.3, f - 0.004), Vector3(0.07, 0.05, 0.035), p["dark"])
		g.box(Vector3(mid.x - hx * 0.4, y0 + h * 0.3, f - 0.004), Vector3(0.07, 0.05, 0.035), p["dark"])
	return g.build()

static func _pauldron(look: int, p: Dictionary, at: Vector3, side: float) -> ArrayMesh:
	var g := new()
	var r := 0.075 + 0.012 * look
	var o := at + Vector3(0.025 * side, 0.015, 0.0)
	var tx := art("worn", "shoulder", look)
	if tx != null:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 16
		sm.rings = 8
		var rr := Vector3(r * 1.35, r * 1.4, r * 1.4)
		var c0 := o + Vector3(0.01 * side, -0.02, 0)
		g._wrap(sm, Transform3D(Basis.from_scale(rr), c0), AABB(c0 - rr, rr * 2.0), tx, side < 0.0)
		return g.build()
	g.ball(o, Vector3(r * 1.1, r, r * 1.15), p["body"], false, true, Vector3(0, 0, -0.45 * side))
	g.ball(o + Vector3(0.004 * side, -0.006, 0), Vector3(r * 1.16, r * 0.34, r * 1.21), p["trim"], false, true, Vector3(0, 0, -0.45 * side))
	if look >= 2:
		g.box(o + Vector3(0.03 * side, r * 0.86, 0), Vector3(0.018, 0.016, r * 1.4), p["glow"], true, Vector3(0, 0, -0.45 * side))
	if look == 3:
		g.box(o + Vector3(0.05 * side, r * 1.1, 0), Vector3(0.02, 0.11, r * 1.1), p["trim"], false, Vector3(0, 0, -0.7 * side))
	return g.build()

static func _limb(part: String, look: int, p: Dictionary, b: AABB, mirror: bool) -> ArrayMesh:
	var tx := art("worn", part, look)
	if tx == null:
		return _shin(look, p, b) if part == "shin" else _thigh(look, p, b)
	var g := new()
	var mid := b.get_center()
	var cm := CylinderMesh.new()
	cm.bottom_radius = 0.84 if part == "shin" else 0.94
	cm.top_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 16
	cm.rings = 3
	cm.cap_top = false
	cm.cap_bottom = false
	var ht := b.size.y * (0.86 if part == "shin" else 0.74)
	var c0 := Vector3(mid.x, b.position.y + b.size.y * (0.52 if part == "shin" else 0.44), mid.z)
	var r := Vector2(b.size.x, b.size.z) * 0.5 * (1.16 if part == "shin" else 1.12)
	r.y = minf(r.y, r.x * (1.35 if part == "shin" else 1.6))
	g._wrap(cm, Transform3D(Basis.from_scale(Vector3(r.x, ht, r.y)), c0), AABB(c0 - Vector3(r.x, ht * 0.5, 1), Vector3(r.x * 2.0, ht, 2)), tx, mirror)
	return g.build()

static func _shin(look: int, p: Dictionary, b: AABB) -> ArrayMesh:
	var g := new()
	var mid := b.get_center()
	var r := Vector2(b.size.x, b.size.z) * 0.5
	g.band(Vector3(mid.x, b.position.y + b.size.y * 0.5, mid.z), r * 1.02, r * 1.14, b.size.y * 0.62, p["body"])
	g.band(Vector3(mid.x, b.position.y + b.size.y * 0.2, mid.z), r * 1.08, r * 1.08, b.size.y * 0.06, p["trim"])
	var knee := Vector3(mid.x, b.end.y - b.size.y * 0.06, mid.z + r.y * 0.62)
	g.ball(knee, Vector3(0.058, 0.066, 0.05), p["trim"] if look != 0 else p["dark"])
	if look >= 2:
		g.box(Vector3(mid.x, b.position.y + b.size.y * 0.5, mid.z + r.y * 1.0), Vector3(0.018, b.size.y * 0.46, 0.02), p["glow"], true)
	return g.build()

static func _thigh(look: int, p: Dictionary, b: AABB) -> ArrayMesh:
	var g := new()
	var mid := b.get_center()
	var r := Vector2(b.size.x, b.size.z) * 0.5
	if look >= 1:
		g.band(Vector3(mid.x, b.position.y + b.size.y * 0.42, mid.z), r * 1.02, r * 1.1, b.size.y * 0.42, p["body"])
		g.band(Vector3(mid.x, b.position.y + b.size.y * 0.62, mid.z), r * 1.13, r * 1.13, b.size.y * 0.05, p["trim"])
	else:
		g.band(Vector3(mid.x, b.position.y + b.size.y * 0.5, mid.z), r * 1.06, r * 1.06, b.size.y * 0.08, p["dark"])
	return g.build()
