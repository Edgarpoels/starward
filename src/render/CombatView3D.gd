extends Control
## The two ships of a close-combat fight in real 3D: yours in the big window,
## theirs in the target frame. Each has its own camera; both share one angle,
## from straight down through 3/4 and isometric to side-on and from below.
## Drag with the right mouse button to swing round, or press V for the next view.
## CloseCombat still runs the fight in its 2D "logic" pixels; this class converts.

const Ship3D = preload("res://src/render/Ship3D.gd")

const VIEWS := [
	{"name": "TOP", "pitch": -89.0, "yaw": 0.0},
	{"name": "3/4", "pitch": -58.0, "yaw": 0.0},
	{"name": "ISO", "pitch": -35.3, "yaw": 45.0},
	{"name": "SIDE", "pitch": -8.0, "yaw": 0.0},
	{"name": "BELOW", "pitch": 50.0, "yaw": 20.0},
	{"name": "OUTSIDE", "pitch": -40.0, "yaw": 30.0},
]
const SS := 2                     # render at twice the 640×360 screen for crisp pixels

var cc                            # the CloseCombat scene
var rects: Array = []             # screen rect of each ship window
var vps: Array = []
var cams: Array = []
var ships: Array = []
var shows: Array = []
var view_i := 1
var pitch := -58.0
var yaw := 0.0
var pitch_to := -58.0
var yaw_to := 0.0
var zoom := 1.0
var focus_room := ""        # --focus=ROOM centres our camera on one room (for close shots)
var dragging := false
var drag_moved := 0.0
var crew_spr := {}                # crew index -> Sprite3D
var crew_ring := {}
var crew_rig := {}                # crew index -> RigSprite3D (painted bone-rig fighters, HD-2D style)
var t := 0.0
const TILT := preload("res://src/render/tiltshift.gdshader")
# finisher cam (Black Flag, Sifu): when someone is knocked down the camera pushes in on them
# and the fight drops to slow motion for a moment. Timed in unslowed game seconds so slow motion can't stretch it.
const KILLCAM_S := 1.5
var kc_side := -1
var kc_at := Vector3.ZERO
var kc_clock := 0.0              # game seconds, not slowed by the slow motion
var kc_t0 := 0.0                 # kc_clock when it started
var kc_next := 0.0               # not again before this real time
var killcam_on := GameState.finisher_cam and not "--nokillcam" in OS.get_cmdline_user_args()

func setup(combat, my_rect: Rect2, their_rect: Rect2) -> void:
	cc = combat
	rects = [my_rect, their_rect]
	kc_next = kc_clock + 4.0      # not for the crew stunned as a boarding starts
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(rects[side].size * SS)
		vp.own_world_3d = true
		vp.transparent_bg = false
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.015, 0.02, 0.035)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.55, 0.6, 0.7)
		e.ambient_light_energy = 0.55
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		e.glow_enabled = true
		e.glow_intensity = 0.6
		e.glow_bloom = 0.1
		env.environment = e
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-55, 35, 0)
		sun.light_energy = 0.9
		sun.shadow_enabled = true
		vp.add_child(sun)
		var ship: Node3D = Ship3D.new()
		vp.add_child(ship)
		if side == 1:
			ship.race = String(cc.c.get("race", ""))          # a hull built from that race's painting, if there is one
		ship.build(cc.lay[side], _deck_key(side), side)
		ships.append(ship)
		var cam := Camera3D.new()
		cam.fov = 32.0
		cam.far = 400.0
		vp.add_child(cam)
		cams.append(cam)
		vps.append(vp)
		var show := TextureRect.new()
		show.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		show.stretch_mode = TextureRect.STRETCH_SCALE
		show.texture = vp.get_texture()
		show.position = rects[side].position
		show.size = rects[side].size
		show.mouse_filter = Control.MOUSE_FILTER_IGNORE
		show.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if not "--notilt" in OS.get_cmdline_user_args():
			var sm := ShaderMaterial.new()          # HD-2D tilt-shift and vignette
			sm.shader = TILT
			sm.set_shader_parameter("hq", not (OS.has_feature("mobile") or OS.has_feature("web")))
			show.material = sm
		add_child(show)
		shows.append(show)
	_make_crew()
	set_view(view_i)

func _deck_key(side: int) -> String:
	if side == 0:
		return "S"
	return String(cc.RACE_DECK.get(String(cc.c["race"]), "A"))

func set_view(i: int) -> void:
	view_i = posmod(i, VIEWS.size())
	pitch_to = float(VIEWS[view_i]["pitch"])
	yaw_to = float(VIEWS[view_i]["yaw"])
	for s in ships:
		s.show_roof(VIEWS[view_i]["name"] == "OUTSIDE")

func view_name() -> String:
	return String(VIEWS[view_i]["name"])

func next_view() -> void:
	set_view(view_i + 1)

func orbit(rel: Vector2) -> void:
	yaw_to -= rel.x * 0.4
	pitch_to = clampf(pitch_to - rel.y * 0.4, -89.0, 70.0)

func _place_cams(delta: float) -> void:
	var k := 1.0 - exp(-delta * 6.0)
	pitch = lerpf(pitch, pitch_to, k)
	yaw = lerpf(yaw, yaw_to, k)
	for side in 2:
		var ship: Node3D = ships[side]
		var cam: Camera3D = cams[side]
		var c: Vector3 = ship.centre()
		if side == 0 and focus_room != "" and cc.lay[0]["rooms"].has(focus_room):
			var fr: Rect2i = cc.lay[0]["rooms"][focus_room]
			c = Vector3((fr.position.x + fr.size.x * 0.5) * Ship3D.TILE, 0.0, (fr.position.y + fr.size.y * 0.5) * Ship3D.TILE)
		var span: float = maxf(float(cc.lay[side]["W"]) * Ship3D.TILE + 8.0, float(cc.lay[side]["H"]) * Ship3D.TILE * rects[side].size.x / rects[side].size.y)
		var dist: float = span * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) / (rects[side].size.x / rects[side].size.y) * 1.05 / zoom
		var w := _killcam_w() if side == kc_side else 0.0
		if w > 0.0:
			c = c.lerp(kc_at + Vector3(0, 0.8, 0), w)
			dist = lerpf(dist, minf(dist, 9.0), w)
		var yw := yaw if side == 0 else -yaw
		var dir := Vector3(cos(deg_to_rad(pitch)) * sin(deg_to_rad(yw)), -sin(deg_to_rad(pitch)), cos(deg_to_rad(pitch)) * cos(deg_to_rad(yw)))
		cam.position = c + dir * dist
		var up := Vector3.UP if absf(pitch) < 88.5 else Vector3(0, 0, -1)
		cam.look_at(c, up)

# --- crew: the old 4-direction sheets for now, one Sprite3D per person ---------------
func _make_crew() -> void:
	var painted := not "--oldcrew" in OS.get_cmdline_user_args()
	for i in cc.crew.size():
		var m: Dictionary = cc.crew[i]
		var key := RigSprite3D.key_for(m) if painted else ""
		if key != "":
			var rs := RigSprite3D.new()
			rs.setup(m, key)
			crew_rig[i] = rs
			crew_spr[i] = rs                # placed and parented like the old sprites
			crew_ring[i] = _ring()
			continue
		var tex := _crew_tex(m)
		var sp := Sprite3D.new()
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.texture = tex
		sp.hframes = 8
		sp.vframes = 4
		sp.pixel_size = 2.3 / float(tex.get_height() / 4)
		sp.offset = Vector2(0, float(tex.get_height() / 4) * 0.5 * 0.86)
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.shaded = false
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		crew_spr[i] = sp
		crew_ring[i] = _ring()

## Teleport (owner, 18 Dec): a light column where they stand, a scan ring riding up with the build
## line, sparks rising, and a sound as each half starts. fly: 2 → 1 leaving, 1 → 0 arriving.
var beams := {}                  # crew index -> {node, col_mat, ring, ring_mat, sparks, phase}
func _beam_fx(i: int, side: int, p: Vector3, fly: float) -> void:
	if fly <= 0.0:
		if beams.has(i):
			(beams[i]["node"] as Node3D).queue_free()
			beams.erase(i)
		return
	var phase := 0 if fly > 1.0 else 1
	if not beams.has(i) or int(beams[i]["phase"]) != phase:
		if beams.has(i):
			(beams[i]["node"] as Node3D).queue_free()
		var root := Node3D.new()
		var col := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.42
		cm.bottom_radius = 0.55
		cm.height = 3.2
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(0.45, 0.9, 1.0, 0.0)
		cm.material = mat
		col.mesh = cm
		col.position = Vector3(0, 1.6, 0)
		root.add_child(col)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.5
		tm.outer_radius = 0.62
		var rm := mat.duplicate()
		rm.albedo_color = Color(0.8, 1.0, 1.0, 0.9)
		tm.material = rm
		ring.mesh = tm
		root.add_child(ring)
		var sparks: Array = []
		for k in 10:
			var sp3 := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.04
			sm.height = 0.08
			sm.material = rm
			sp3.mesh = sm
			root.add_child(sp3)
			sparks.append([sp3, randf() * TAU, randf_range(0.25, 0.6), randf()])
		vps[side].add_child(root)
		beams[i] = {"node": root, "col_mat": mat, "ring": ring, "sparks": sparks, "phase": phase}
		Sound.play("scan", -8.0)
	var b: Dictionary = beams[i]
	var root2: Node3D = b["node"]
	if root2.get_parent() != vps[side]:
		root2.get_parent().remove_child(root2)
		vps[side].add_child(root2)
	root2.position = p
	var u := fly - 1.0 if phase == 0 else fly          # 1 → 0 within this half
	var build := u if phase == 0 else 1.0 - u          # how much of the figure is there
	var glow := sin(PI * clampf(1.0 - u, 0.0, 1.0))    # the column flares up and fades within the half
	(b["col_mat"] as StandardMaterial3D).albedo_color = Color(0.45, 0.9, 1.0, 0.3 * glow + 0.04)
	(b["ring"] as MeshInstance3D).position = Vector3(0, 2.2 * build, 0)
	for sk in b["sparks"]:
		var sp4: MeshInstance3D = sk[0]
		var h := fposmod(float(sk[3]) + t * 0.9, 1.0) * 2.8
		var an := float(sk[1]) + t * 3.0
		sp4.position = Vector3(cos(an) * float(sk[2]), h, sin(an) * float(sk[2]))
		sp4.visible = glow > 0.15

## A gun bolt flying from shooter to target (X4 / Black Flag readability): a short glowing dash,
## chest high, that travels at 40 m/s and fades out on arrival. Tier 1 is a yellow tracer.
var bolts: Array = []           # {node, a, b, t, life}
func _bolt(side: int, a: Vector3, b: Vector3, col: Color) -> void:
	if bolts.size() > 24:
		return
	var up := Vector3(0, 1.1, 0)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, 0.55)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col.lightened(0.3)
	mat.emission_enabled = true
	mat.emission = col
	bm.material = mat
	mi.mesh = bm
	vps[side].add_child(mi)
	var life := maxf(0.06, a.distance_to(b) / 40.0)
	bolts.append({"node": mi, "a": a + up, "b": b + up, "t": 0.0, "life": life})

func _step_bolts(delta: float) -> void:
	for bo in bolts:
		bo["t"] = float(bo["t"]) + delta
		var k := clampf(float(bo["t"]) / float(bo["life"]), 0.0, 1.0)
		var mi: MeshInstance3D = bo["node"]
		var a: Vector3 = bo["a"]
		var b: Vector3 = bo["b"]
		mi.position = a.lerp(b, k)
		if mi.position.distance_to(b) > 0.02:
			mi.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
		if k >= 1.0:
			mi.queue_free()
	bolts = bolts.filter(func(bo): return float(bo["t"]) < float(bo["life"]))

func _ring() -> MeshInstance3D:
	if true:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.45
		tm.outer_radius = 0.55
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color(0.88, 0.7, 0.24)
		tm.material = rm
		ring.mesh = tm
		ring.visible = false
		return ring
	return null

func _crew_tex(m: Dictionary) -> Texture2D:
	# paint the layers (uniform, skin, kit, hair) into one sheet in the person's colours
	var spr: Dictionary = cc.sprites_for(m)
	if not spr.has("uniform"):
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		img.fill(Color(m["col"]))
		return ImageTexture.create_from_image(img)
	var base: Image = (spr["uniform"] as Texture2D).get_image()
	base.convert(Image.FORMAT_RGBA8)
	var out := Image.create(base.get_width(), base.get_height(), false, Image.FORMAT_RGBA8)
	var race: String = m["race"]
	var skin: Color = cc.RACE_SKIN.get(race, m["skin"])
	var hs: Array = cc.hair_for(m)
	var style: int = hs[0]
	var hair: Color = hs[1]
	var layers := [["uniform", Color(m["col"])], ["skin", skin], ["fixed", Color.WHITE]]
	if style != 2 and spr.has("hair%d" % style):
		layers.append(["hair%d" % style, hair])
	for ly in layers:
		if not spr.has(ly[0]) or spr[ly[0]] == null:
			continue                       # some bodies (Pyre armour, Oort suit) have no skin or hair layer
		var li: Image = (spr[ly[0]] as Texture2D).get_image()
		li.convert(Image.FORMAT_RGBA8)
		var col: Color = ly[1]
		for y in li.get_height():
			for x in li.get_width():
				var p := li.get_pixel(x, y)
				if p.a > 0.01:
					var q := Color(p.r * col.r, p.g * col.g, p.b * col.b, p.a * col.a)
					out.set_pixel(x, y, out.get_pixel(x, y).blend(q))
	return ImageTexture.create_from_image(out)

func _update_crew(delta: float) -> void:
	# their crew give up when morale breaks, they offer terms or the ship is taken
	var gave_up: bool = cc.offer or String(cc.done) in ["surrendered", "captured"] or float(cc.morale) < 35.0
	for i in cc.crew.size():
		var m: Dictionary = cc.crew[i]
		m["yield"] = gave_up and int(m["team"]) == 1
		var sp: Node3D = crew_spr[i]
		var ring: MeshInstance3D = crew_ring[i]
		# beaming across takes 2 s: the first second dissolves them where they stand, the second builds them at the far end
		var fly: float = float(m["fly"])
		var arriving: bool = fly > 0.0 and fly <= 1.0
		var side: int = m["to_ship"] if arriving else m["ship"]
		var vp: SubViewport = vps[side]
		if sp.get_parent() != vp:
			if sp.get_parent():
				sp.get_parent().remove_child(sp)
				ring.get_parent().remove_child(ring)
			vp.add_child(sp)
			vp.add_child(ring)
		sp.visible = m["hp"] > 0.0 or crew_rig.has(i)       # painted fighters stay, lying down
		var tp: Vector2 = Vector2(m["dest"]) if arriving else Vector2(m["pos"])
		var p: Vector3 = ships[side].tile3(tp)
		var bm := 1.0
		if fly > 1.0:
			bm = clampf(fly - 1.0, 0.0, 1.0)          # leaving: 1 → 0
		elif fly > 0.0:
			bm = clampf(1.0 - fly, 0.0, 1.0)          # arriving: 0 → 1
		if crew_rig.has(i):
			(crew_rig[i] as RigSprite3D).beam = bm
		elif fly > 0.0:
			p.y = -2.0 * (1.0 - bm)                   # old sheets: sink and rise
		_beam_fx(i, side, p, fly)
		sp.position = p
		ring.position = p + Vector3(0, 0.03, 0)
		ring.visible = sp.visible and i == cc.sel
		# which way they face, as seen from this camera, picks the sheet row
		var fw: Vector2 = m.get("face", Vector2(1, 0))
		var path: Array = m.get("path", [])
		var walking := not path.is_empty()
		if walking:
			fw = (Vector2(path[0]) - tp).normalized()
			if fw.length() > 0.1:
				m["face"] = fw
		var cam: Camera3D = cams[side]
		if crew_rig.has(i):
			(crew_rig[i] as RigSprite3D).step(m, delta, p, cam)
			var rs: RigSprite3D = crew_rig[i]
			var fi: int = int(m.get("foe_i", -1))
			if fi >= 0 and crew_rig.has(fi) and String(m.get("act", "")) == "fight":
				var vr: RigSprite3D = crew_rig[fi]
				vr.incoming = rs.anim.clip            # the victim reacts to the move that lands
				rs.foe_hurt = float(cc.crew[fi]["hp"]) < 40.0
				if rs.struck:
					# take turns: the foe answers only after this exchange has played out
					vr.atk_t = maxf(vr.atk_t, rs.anim.length() * (1 + rs.anim.chain.size()) * 0.8 + 0.5)
			rs.struck = false
			if rs.shots > 0:
				rs.shots = 0
				if m.has("foe_at") and bool(m.get("gun_on", false)):
					_bolt(side, p, ships[side].tile3(Vector2(m["foe_at"])), FightAnim.TIER_COL[clampi(rs.tier, 1, 8) - 1] if rs.tier > 1 else Color(1.0, 0.85, 0.4))
			if (crew_rig[i] as RigSprite3D).felled:
				(crew_rig[i] as RigSprite3D).felled = false
				if float(m.get("hp", 0.0)) > -999.0 and float(m.get("fly", 0.0)) <= 0.0:
					_killcam(side, p)
			continue
		var f3 := Vector3(fw.x, 0, fw.y)
		var right := cam.global_transform.basis.x
		var fwd := -cam.global_transform.basis.z
		fwd.y = 0.0
		var sx := f3.dot(right)
		var sz := f3.dot(fwd.normalized())
		var row := 0
		if absf(sx) > absf(sz):
			row = 1 if sx > 0.0 else 3
		else:
			row = 2 if sz > 0.0 else 0
		var fr := int(fposmod(t * 10.0 + i, 8.0)) if walking else 0
		(sp as Sprite3D).frame = row * 8 + fr

# --- the fight's 2D logic pixels <-> screen ----------------------------------------
func logic_to_screen(side: int, p: Vector2) -> Vector2:
	var L: Dictionary = cc.lay[side]
	var tp := (p - Vector2(L["o"])) / float(L["T"]) - Vector2(0.5, 0.5)
	return world_to_screen(side, ships[side].tile3(tp))

func world_to_screen(side: int, w: Vector3) -> Vector2:
	var cam: Camera3D = cams[side]
	var sp := cam.unproject_position(w) / float(SS)
	return rects[side].position + sp

func screen_side(p: Vector2) -> int:
	for side in [1, 0]:
		if rects[side].has_point(p):
			return side
	return -1

func screen_to_logic(p: Vector2) -> Vector2:
	var side := screen_side(p)
	if side < 0:
		return Vector2(-9999, -9999)
	var cam: Camera3D = cams[side]
	var lp: Vector2 = (p - rects[side].position) * float(SS)
	var o := cam.project_ray_origin(lp)
	var d := cam.project_ray_normal(lp)
	if absf(d.y) < 0.0001:
		return Vector2(-9999, -9999)
	var k := -o.y / d.y
	var hit := o + d * k
	var L: Dictionary = cc.lay[side]
	return Vector2(L["o"]) + Vector2(hit.x, hit.z) / Ship3D.TILE * float(L["T"])

## 0..1: how far the finisher cam is pushed in right now (eases in, holds, eases out).
func _killcam_w() -> float:
	if kc_side < 0:
		return 0.0
	var e := kc_clock - kc_t0
	if e >= KILLCAM_S:
		return 0.0
	return smoothstep(0.0, 0.18, e) * (1.0 - smoothstep(KILLCAM_S - 0.45, KILLCAM_S, e))

func _killcam(side: int, at: Vector3) -> void:
	var now := kc_clock
	if not killcam_on or not GameState.finisher_cam or now < kc_next:
		return
	kc_side = side
	kc_at = at
	kc_t0 = now
	kc_next = now + 7.0            # rare enough to stay special
	if OS.is_debug_build() and "--fightdemo" in OS.get_cmdline_user_args():
		print("  finisher cam at %.1f s" % kc_clock)

func _killcam_time() -> void:
	# slow motion for the first part of the push-in, back to full speed as it pulls out
	if kc_side < 0:
		return
	var e := kc_clock - kc_t0
	if e >= KILLCAM_S:
		kc_side = -1
		Engine.time_scale = 1.0
	else:
		Engine.time_scale = lerpf(0.3, 1.0, smoothstep(0.35, KILLCAM_S - 0.2, e))

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _process(delta: float) -> void:
	# the finisher cam keeps its own clock, so slow motion always ends even if the fight stops refreshing
	kc_clock += delta / maxf(Engine.time_scale, 0.05)
	_killcam_time()

func refresh(delta: float) -> void:
	t += delta
	_step_bolts(delta)
	_place_cams(delta)
	for side in 2:
		var ship = ships[side]
		ship.emergency = (side == 1 and bool(cc.enc.dead)) or (side == 0 and float(cc.enc.my_dead_t) > 0.0)
		for rn in cc.sides[side]["rooms"]:
			var r: Dictionary = cc.sides[side]["rooms"][rn]
			var lit: bool = not (rn in cc.SYS and cc._eff(side, rn) <= 0)
			ship.show_room(rn, int(r["hp"]), cc.ROOM_HP, float(r["fire"]), bool(r["breach"]), bool(r["vent"]), float(r["o2"]), r["hole"], lit)
		for dr in cc.lay[side]["doors"]:
			ship.set_door(dr[0], dr[1], cc._door_open(side, dr[0], dr[1]), delta)
	_update_crew(delta)
