extends RefCounted
## The race specials in a space fight (src/sim/Specials.gd has the rules and the maths).
## Encounter owns one of these: step() runs the tell → lock → active → recover cycle and the
## drones it leaves behind (boarding pods, ember drones, spore mines, decoy lanterns); draw()
## shows the tell, the locked aim and the punish window; hud_line() gives the dodge maths.

const Specials = preload("res://src/sim/Specials.gd")

var enc                      # the Encounter
var kind := ""               # salvo / pods / spores / blink / lanterns / embers ("" = none)
var t_in := -1.0             # seconds since this use's tell began (−1 = idle)
var cd := 5.0                # rest before the first use (the opening run-in comes first)
var aim := Vector2.ZERO      # world point the move is aimed at; frozen once locked
var drones: Array = []       # {kind, p, v, life, ...}
var heal_t := 0.0            # the grove's regrowth after it lays its spores
var uses := 0
var log: Array = []          # "tell/lock/active/recover at t" for the replay tests

func setup(e) -> void:
	enc = e
	var sp := String(e.c.get("special_move", ""))
	kind = sp if Specials.has(sp) else ""

func spec() -> Dictionary:
	return Specials.SPEC.get(kind, {})

func phase() -> String:
	return "" if kind == "" or t_in < 0.0 else Specials.phase(kind, t_in)

func is_locked() -> bool:
	return phase() == "tell" and Specials.locked(kind, t_in)

## damage they take: the punish window after a move
func take_mult() -> float:
	return Specials.RECOVER_TAKES if phase() == "recover" else 1.0

func step(delta: float) -> void:
	_drones_step(delta)
	if heal_t > 0.0:
		heal_t -= delta
		var hmax := float(enc.c["hull_mj"])
		enc.them["hull"] = minf(hmax, float(enc.them["hull"]) + hmax * float(spec().get("heal_k", 0.0)) * delta)
	if kind == "":
		return
	cd -= delta
	var busy: bool = not enc.hostile or enc.outcome != "" or enc.cc != null or enc.dead or enc.stun_t > 0.0 or enc.my_dead_t > 0.0
	var to: Vector2 = enc._rel(enc.them["p"], enc.me["p"])
	var r := to.length()
	if t_in < 0.0:
		if busy or cd > 0.0 or enc.first_shot_t < 0.0 or enc.t - enc.first_shot_t < 3.0:
			return
		if r < float(spec()["min_r"]) or r > float(spec()["max_r"]):
			return
		t_in = 0.0
		uses += 1
		aim = _aim_point(to, r)
		Sound.play("alarm", -8.0)
		enc._say(_tell_text())
		log.append("tell %.2f" % enc.t)
		if Specials.locked(kind, 0.0):
			log.append("lock %.2f" % enc.t)         # (the blink's destination is fixed from the first frame)
		return
	if busy and phase() == "tell":
		t_in = -1.0                          # broken off (a boarding, their reactor out…)
		cd = float(spec()["cd"])
		return
	var before := phase()
	var was_locked := Specials.locked(kind, t_in)
	t_in += delta
	var now := phase()
	if now == "tell" and not Specials.locked(kind, t_in):
		aim = _aim_point(to, r)               # tracking you until the lock
	if now == "tell" and Specials.locked(kind, t_in) and not was_locked:
		log.append("lock %.2f" % enc.t)
	if before == "tell" and now != "tell":
		log.append("active %.2f" % enc.t)
		_fire()
	if before != "recover" and now == "recover":
		log.append("recover %.2f" % enc.t)
		enc._say("The %s is spent: %.0f s while they recover. Hit them now (×%.1f)." % [String(spec()["name"]), float(spec()["recover"]), Specials.RECOVER_TAKES])
	if now == "":
		t_in = -1.0
		cd = float(spec()["cd"])

## where the move aims: where you will be when it arrives (or, for the blink, beside you)
func _aim_point(to: Vector2, r: float) -> Vector2:
	var mp: Vector2 = enc.me["p"]
	match kind:
		"salvo":
			return mp + Vector2(enc.me["v"]) * Specials.eta(r, float(spec()["speed"]))
		"blink":
			var side := to.normalized().orthogonal() * (1.0 if (uses % 2) == 0 else -1.0)
			return mp + side * float(spec()["jump_m"]) - to.normalized() * 40.0
	return mp

func _tell_text() -> String:
	match kind:
		"salvo": return "Their launch tubes glow: a %d-missile salvo in %.1f s! Get off the aim line." % [int(spec()["n"]), float(spec()["tell"])]
		"pods": return "Their bay doors open: boarding pods in %.1f s! Shoot them down or outrun them (%d m/s)." % [float(spec()["tell"]), int(spec()["speed"])]
		"spores": return "The grove swells: it will sow spore mines behind it. Keep %d m clear of them." % int(spec()["trigger_m"])
		"blink": return "Their drive shimmers: a blink jump in %.1f s to the marked ring. Turn to meet it." % float(spec()["tell"])
		"lanterns": return "They light decoy lanterns: for %d s your missiles will chase the lanterns. Use the laser." % int(spec()["life"])
		"embers": return "The mother's hatches glow: %d ember drones in %.1f s. Shoot them or dodge them." % [int(spec()["n"]), float(spec()["tell"])]
	return ""

func _fire() -> void:
	var tp: Vector2 = enc.them["p"]
	var tv: Vector2 = enc.them["v"]
	var dir: Vector2 = enc._rel(tp, aim).normalized()
	match kind:
		"salvo":
			var n := int(spec()["n"])
			for i in n:
				var d := dir.rotated(deg_to_rad(float(spec()["spread_deg"]) * (i - (n - 1) * 0.5)))
				enc.bolts.append({"p": tp + d * 20.0, "v": tv + d * float(spec()["speed"]), "mj": float(spec()["mj"]), "mine": false,
					"life": enc._rel(tp, aim).length() / float(spec()["speed"]) * 1.8, "name": "Salvo missile", "sure": true})
			enc._say("Salvo away: %d missiles at %d m/s along the locked line." % [n, int(spec()["speed"])])
			Sound.play("zz_salvo")
			Sound.play_var("sp_missile_go", 1, 2.0)
		"pods", "embers":
			Sound.play("zz_pod_launch" if kind == "pods" else "zz_ember_drone")
			var n := int(spec()["n"])
			for i in n:
				var d := dir.rotated((i - (n - 1) * 0.5) * 0.35)
				drones.append({"kind": "pod" if kind == "pods" else "ember", "p": tp + d * 25.0, "v": tv * 0.5 + d * float(spec()["speed"]), "life": float(spec()["life"])})
		"spores":
			var back: Vector2 = -tv.normalized() if tv.length() > 3.0 else -dir
			for i in int(spec()["n"]):
				drones.append({"kind": "mine", "p": tp + back * (50.0 + 55.0 * i) + back.orthogonal() * (i - 1) * 40.0, "v": back * 6.0, "life": float(spec()["life"])})
			heal_t = float(spec()["heal_s"])
			Sound.play("zz_spore_mine", -4.0)
			enc._say("Spores sown behind it; its living hull regrows %d%% a second for %d s." % [int(100.0 * float(spec()["heal_k"])), int(spec()["heal_s"])])
		"blink":
			Sound.play("zz_blink")
			enc.rune_gate(tp)                       # the OpenFX Rune Gate at both ends of the jump
			enc.rune_gate(aim)
			enc.them["p"] = enc._wrap(aim)
			enc.them["v"] = enc._rel(aim, enc.me["p"]).normalized() * 30.0
			enc.them["head"] = enc._rel(aim, enc.me["p"]).angle()
			enc.them["cd"] = 0.0                     # out of the jump, guns first

		"lanterns":
			Sound.play("zz_decoy")
			for i in int(spec()["n"]):
				var a := TAU * i / float(spec()["n"])
				drones.append({"kind": "lantern", "p": tp + Vector2.from_angle(a) * 70.0, "v": tv * 0.3 + Vector2.from_angle(a) * 8.0, "life": float(spec()["life"])})

func _drones_step(delta: float) -> void:
	if drones.is_empty():
		return
	var mp: Vector2 = enc.me["p"]
	var my_r: float = enc._my_radius_m()
	for dr in drones:
		dr["life"] = float(dr["life"]) - delta
		var rel: Vector2 = enc._rel(dr["p"], mp)
		match String(dr["kind"]):
			"pod", "ember":
				var sp: Dictionary = Specials.SPEC["pods" if dr["kind"] == "pod" else "embers"]
				var v: Vector2 = dr["v"]
				var want := rel.angle()
				var ang := rotate_toward(v.angle(), want, deg_to_rad(float(sp["turn_dps"])) * delta)
				dr["v"] = Vector2.from_angle(ang) * float(sp["speed"])
				if rel.length() < my_r + 6.0 and enc.outcome == "" and enc.cc == null:
					dr["life"] = 0.0
					if dr["kind"] == "pod":
						enc._say("A boarding pod clamps onto your hull: their boarders cut in!")
						drones = drones.filter(func(x): return x["kind"] != "pod")
						enc._start_close(false)
						return
					enc._hit_me(float(sp["mj"]), "Ember drone hit: %.1f MJ" % float(sp["mj"]))
			"mine":
				if rel.length() < float(Specials.SPEC["spores"]["trigger_m"]) and enc.outcome == "":
					dr["life"] = 0.0
					Sound.play_gap("zz_spore_mine", 0.3)
					enc.me["v"] = Vector2(enc.me["v"]) * float(Specials.SPEC["spores"]["slow"])
					enc._hit_me(float(Specials.SPEC["spores"]["mj"]), "Spore mine bursts: %.1f MJ, and the spores clog your thrusters (speed ×%.1f)" % [float(Specials.SPEC["spores"]["mj"]), float(Specials.SPEC["spores"]["slow"])])
		dr["p"] = enc._wrap(Vector2(dr["p"]) + Vector2(dr["v"]) * delta)
	drones = drones.filter(func(x): return float(x["life"]) > 0.0)

## your laser beam (from, along dir, out to reach) burns any drone within 14 m of it
func laser_shot(from: Vector2, dir: Vector2, reach: float) -> int:
	var n := 0
	for dr in drones:
		var rel: Vector2 = enc._rel(from, dr["p"])
		var along := rel.dot(dir)
		if along > 0.0 and along < reach and absf(rel.cross(dir)) < 14.0:
			dr["life"] = 0.0
			n += 1
			enc.booms.append({"p": dr["p"], "life": 0.4, "size": 14.0})
			Sound.play_var("sp_boom", 2, -5.0, 0.06)
	if n > 0:
		drones = drones.filter(func(x): return float(x["life"]) > 0.0)
		enc._say("Your beam burns %d %s out of the sky." % [n, "drone" if n == 1 else "drones"])
	return n

## a lit lantern pulls your missiles: the nearest one, or null
func decoy_for(p: Vector2):
	var best = null
	var bd := INF
	for dr in drones:
		if dr["kind"] == "lantern":
			var d: float = enc._rel(p, dr["p"]).length()
			if d < bd:
				bd = d
				best = dr
	return best

func kill(dr: Dictionary) -> void:
	dr["life"] = 0.0
	drones = drones.filter(func(x): return float(x["life"]) > 0.0)

## the dodge maths for the move in its tell (or the threats in flight)
func hud_line() -> String:
	if kind == "" or phase() == "":
		return ""
	var to: Vector2 = enc._rel(enc.them["p"], enc.me["p"])
	var a: float = enc._my_acc()
	var s: float = enc._my_radius_m() + 10.0
	var left := maxf(0.0, float(spec()["tell"]) - t_in)
	match phase():
		"tell":
			var lock_txt := "LOCKED" if is_locked() else "tracking"
			match kind:
				"salvo":
					var d: float = enc._rel(enc.them["p"], aim).length()
					s += Specials.salvo_width(kind, d) * 0.5
					return "%s (%s, fires in %.1f s)  %s" % [Specials.dodge_line(kind, d, float(spec()["speed"]), s, a), lock_txt, left, ""]
				"pods", "embers":
					return "%s in %.1f s (%s)  %s" % [String(spec()["name"]).to_upper(), left, lock_txt, Specials.dodge_line(kind, to.length(), float(spec()["speed"]), s, a)]
				"blink":
					var turn: float = enc._my_turn()
					var ang: float = rad_to_deg(absf(angle_difference(float(enc.me["head"]), enc._rel(enc.me["p"], aim).angle())))
					return "BLINK in %.1f s to the ring: turn your nose %d° at %d°/s = %.1f s" % [left, int(ang), int(turn), ang / maxf(1.0, turn)]
				"spores":
					return "SPORE MINES in %.1f s: each bursts within %d m (%d MJ, speed ×%.1f)" % [left, int(spec()["trigger_m"]), int(spec()["mj"]), float(spec()["slow"])]
				"lanterns":
					return "LANTERNS in %.1f s: missiles chase the brightest heat for %d s. Use the laser." % [left, int(spec()["life"])]
		"recover":
			var rem := float(spec()["tell"]) + float(spec()["active"]) + float(spec()["recover"]) - t_in
			return "OPEN: they recover for %.1f s — every hit ×%.1f" % [rem, Specials.RECOVER_TAKES]
	return ""

func draw(cam: Vector2, font: Font) -> void:
	var zoom: float = enc.zoom
	for dr in drones:
		var q: Vector2 = enc._w2s(dr["p"], cam)
		match String(dr["kind"]):
			"pod":
				enc.draw_circle(q, 3.5, Color(0.85, 0.65, 0.3))
				enc.draw_arc(q, 6.0, 0, TAU, 12, Color(1.0, 0.4, 0.3, 0.7), 1.0)
			"ember":
				enc.draw_circle(q, 2.5, Color(1.0, 0.55, 0.2))
				enc.draw_line(q, q - Vector2(dr["v"]).normalized() * 7.0, Color(1.0, 0.4, 0.1, 0.7), 1.5)
			"mine":
				var pr := float(Specials.SPEC["spores"]["trigger_m"]) * zoom
				enc.draw_arc(q, pr, 0, TAU, 24, Color(0.5, 0.95, 0.5, 0.35), 1.0)
				enc.draw_circle(q, 3.0, Color(0.55, 0.9, 0.45))
			"lantern":
				enc.draw_circle(q, 4.0, Color(1.0, 0.85, 0.4, 0.6 + 0.4 * sin(enc.t * 9.0)))
				enc.draw_arc(q, 9.0, 0, TAU, 14, Color(1.0, 0.85, 0.4, 0.4), 1.0)
	if kind == "" or phase() == "" or enc.outcome == "won":
		return
	var tp: Vector2 = enc._w2s(enc.them["p"], cam)
	var px: float = maxf(15.0, enc.them_h / enc.PX_PER_M * zoom)
	match phase():
		"tell":
			# the tell: a ring that tightens as it builds; the aim line tracks you, then locks (red)
			var k := clampf(t_in / float(spec()["tell"]), 0.0, 1.0)
			var col := Color(1.0, 0.3, 0.2) if is_locked() else Color(1.0, 0.8, 0.3)
			enc.draw_arc(tp, px * (1.4 - 0.6 * k), 0, TAU, 32, Color(col, 0.5 + 0.5 * k), 1.5)
			var ap: Vector2 = enc._w2s(aim, cam)
			if kind == "blink":
				enc.draw_arc(ap, px * 0.7, 0, TAU, 24, Color(0.7, 0.85, 1.0, 0.4 + 0.5 * k), 2.0)
				enc.draw_dashed_line(tp, ap, Color(0.7, 0.85, 1.0, 0.4), 1.0, 5.0)
			elif kind in ["salvo", "pods", "embers"]:
				enc.draw_dashed_line(tp, ap, Color(col, 0.4 + 0.5 * k), 2.0 if is_locked() else 1.0, 7.0)
				if kind == "salvo":
					var d: float = enc._rel(enc.them["p"], aim).length()
					enc.draw_arc(ap, maxf(6.0, Specials.salvo_width(kind, d) * 0.5 * zoom), 0, TAU, 20, Color(col, 0.35), 1.0)
		"recover":
			enc.draw_arc(tp, px * 0.75, 0, TAU, 28, Color(0.5, 1.0, 0.6, 0.5 + 0.3 * sin(enc.t * 8.0)), 1.5)
			enc.draw_string(font, tp + Vector2(-14, -px * 0.7 - 4.0), "OPEN ×%.1f" % Specials.RECOVER_TAKES, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.5, 1.0, 0.6))
