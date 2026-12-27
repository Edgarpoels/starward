extends Node
## The round station (StarportDeck + StationRing3D): doors on the ring, walking round, the tutorial's
## names (px, open_door), tapping the floor and a door, every room panel, the music slot.
##   godot --headless --path . res://tests/test_station_ring.tscn
const Art = preload("res://src/render/PortArt.gd")
const Props = preload("res://src/render/PortProps.gd")
var passes := 0
var fails := 0
var sd: Control

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL %s  %s" % [label, detail])

func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame

func _ready() -> void:
	GameState.testing = true
	sd = load("res://src/scenes/StarportDeck.tscn").instantiate()
	sd.size = Vector2(640, 360)
	add_child(sd)
	await _frames(3)
	var ring = sd.ring
	check("the station is built (a 3D ring, not the painted deck)", ring != null and ring.captain != null and ring.officers.size() >= 1, "%d officers" % (ring.officers.size() if ring else -1))
	# every door has an angle, all different, six of them
	var angs := {}
	for d in sd.DOORS:
		angs[int(d.get("ang", -1))] = true
	check("seven doors, each at its own angle round the ring", sd.DOORS.size() == 7 and angs.size() == 7 and not angs.has(-1))
	# door_near finds each door when standing in its doorway, and nothing halfway between two
	var all_found := true
	for d in sd.DOORS:
		ring.ang = deg_to_rad(float(d["ang"]))
		if ring.door_near() != String(d["id"]):
			all_found = false
	check("door_near() finds each door within its arc", all_found)
	ring.ang = deg_to_rad(float(sd.DOORS[0]["ang"]) + 30.0)
	check("halfway between two doors: no door", ring.door_near() == "")
	# a shop between every two doors, with a keeper and customers, and nobody standing in the walking line
	check("seven shops, one between every two doors", ring.shops.size() == 7 and ring.shops.all(func(s): return (s["node"] as MeshInstance3D).mesh.get_surface_count() == 2))
	var stray := []
	for b in Props.BAYS:
		for e in b["props"]:
			if not Art.has(e[0]) or float(e[2]) - float(e[3]) * 0.5 < 0.0 or float(e[2]) + float(e[3]) * 0.5 > Props.DEPTH + 0.05:
				stray.append(e)
		for e in b["walls"]:
			if not Art.data()["walls"].has(e[0]):
				stray.append(e)
	check("every picture exists and stands inside its shop, off the walkway", stray.is_empty(), str(stray))
	check("every corridor has something to see", ring.doors.all(func(d): return Props.LANDMARKS.get(String(d["id"]), []).size() > 0 and Props.LANDMARKS[String(d["id"])].all(func(e): return Art.has(e[0]))))
	check("a keeper and at least one customer in each", ring.folk.size() >= 14, "%d" % ring.folk.size())
	check("the walking line stays clear", ring.folk.all(func(w): return Vector2(w["fig"].position.x, w["fig"].position.z).length() > ring.R_OUT) and ring.walkers.all(func(w): return absf(float(w["r"]) - ring.R_MID) > 0.7))
	# nobody hovers (owner, 23 Dec): everyone strolling bends their knees, always has a foot on the floor,
	# and a foot that is down stays where it was put
	for w in ring.walkers:
		var f = w["fig"]
		var knee := 0.0
		var wide := 0.0
		var close := INF
		var sway := [INF, -INF, 0.0]
		var head := [INF, -INF]
		var gap := 0.0
		var slid := 0.0
		var last := {}
		f.visible = true
		f.set_ground_speed(float(w["ms"]))
		for i in 150:
			w["ang"] = fposmod(float(w["ang"]) + float(w["dir"]) * float(w["ms"]) / 60.0 / float(w["r"]), TAU)
			f.position = ring.ring_xf(float(w["ang"]), float(w["r"]))
			f.heading = atan2(-sin(float(w["ang"])) * float(w["dir"]), cos(float(w["ang"])) * float(w["dir"]))
			f.step(1.0 / 60.0)
			if i < 30:
				continue
			gap = maxf(gap, absf(minf(f.sole_height("l"), f.sole_height("r"))))
			var across: float = absf((f.bone_world_position("foot_l") - f.bone_world_position("foot_r")).dot(f.global_transform.basis.x))
			wide = maxf(wide, across)
			close = minf(close, across)
			var hx: float = f.to_local(f.bone_world_position("hips")).x
			var hd: float = f.to_local(f.bone_world_position("head")).x
			sway = [minf(sway[0], hx), maxf(sway[1], hx), float(sway[2]) + hx * signf(f.bone_world_position("foot_l").y - f.bone_world_position("foot_r").y)]
			head = [minf(head[0], hd), maxf(head[1], hd)]
			for sd in ["l", "r"]:
				var toe: Vector3 = f.bone_world_position("toe_" + sd)
				if f.feet[sd]["locked"] and last.has(sd):
					slid = maxf(slid, Vector2(toe.x - last[sd].x, toe.z - last[sd].z).length())
				elif f.feet[sd]["locked"]:
					last[sd] = toe                    # where this step was put down
				else:
					last.erase(sd)
				var hip: Vector3 = f.bone_world_position("thigh_" + sd)
				var kn: Vector3 = f.bone_world_position("shin_" + sd)
				knee = maxf(knee, rad_to_deg((kn - hip).angle_to(f.bone_world_position("foot_" + sd) - kn)))
		check("%s walks: knees bend 45° or more" % String(f.model_path).get_file(), knee > 45.0, "%.0f°" % knee)
		check("%s walks: feet close together, never crossing (real people: 10 to 13 cm)" % String(f.model_path).get_file(), wide < 0.17 + 2.0 * f._broad and close > 0.05, "%.2f to %.2f m" % [close, wide])
		check("%s walks: the hips do not swing (4 cm in real people)" % String(f.model_path).get_file(), sway[1] - sway[0] < 0.045, "%.3f m" % (sway[1] - sway[0]))
		check("%s walks: the hips go over the standing foot" % String(f.model_path).get_file(), sway[2] < 0.0)
		check("%s walks: the head stays steady" % String(f.model_path).get_file(), head[1] - head[0] < 0.065, "%.3f m" % (head[1] - head[0]))
		check("%s walks: a foot is always on the floor" % String(f.model_path).get_file(), gap < 0.03, "%.3f m" % gap)
		check("%s walks: planted feet do not slide" % String(f.model_path).get_file(), slid < 0.05, "%.3f m" % slid)
	# walking: px grows (the tutorial's step 6 waits for 90), a full turn comes back to the start
	var a0: float = ring.ang
	var px0: float = ring.px
	var t := 0.0
	var turned := 0.0
	while turned < TAU and t < 200.0:
		var before: float = ring.ang
		ring.walk(1.0, true, 1.0 / 30.0)
		turned += absf(ring._wrap(ring.ang - before))
		t += 1.0 / 30.0
	check("walking round: px grows past the tutorial's 90", ring.px - px0 > 90.0, "%.0f" % (ring.px - px0))
	check("a full turn comes back to the start", absf(ring._wrap(ring.ang - a0)) < 0.05, "%.3f rad" % ring._wrap(ring.ang - a0))
	check("a full turn is 2π × 11 m = %.0f m of walking" % (TAU * 11.0), absf((ring.px - px0) / ring.PX_PER_M - TAU * 11.0) < 2.0, "%.1f m" % ((ring.px - px0) / ring.PX_PER_M))
	# walk_to stops at the target
	ring.walk_to(deg_to_rad(float(sd.DOORS[2]["ang"])))
	for k in 900:
		ring.walk(0.0, false, 1.0 / 30.0)
	# the controller's stick walks any way over the ring floor
	ring.walk(0.0, false, 1.0 / 30.0)
	ring.heading_dir = 1.0
	var a1: float = ring.ang
	for i in 30:
		ring.walk_free(Vector2(-1, 0), 1.0 / 30.0)       # stick left: out towards the doors
	check("stick sideways walks across the ring to the wall", absf(ring.rad - ring.R_WALK_OUT) < 0.01 and absf(ring._wrap(ring.ang - a1)) < 0.01 and ring.pushing_out, "rad %.2f" % ring.rad)
	for i in 30:
		ring.walk_free(Vector2(1, 0), 1.0 / 30.0)
	check("and back to the atrium rail, never through it", absf(ring.rad - ring.R_WALK_IN) < 0.01 and not ring.pushing_out, "rad %.2f" % ring.rad)
	var r1: float = ring.rad
	for i in 30:
		ring.walk_free(Vector2(-0.7, -0.7), 1.0 / 30.0)  # a diagonal: forward and out at once
	check("a diagonal push moves round the ring and across it together", ring._wrap(ring.ang - a1) > 0.05 and ring.rad > r1 + 0.5, "ang %.2f rad %.2f" % [ring._wrap(ring.ang - a1), ring.rad])
	for i in 45:
		ring.walk_free(Vector2(0, 1), 1.0 / 30.0)        # stick down: back towards the camera
	check("walking back towards the camera brings it round behind", ring.heading_dir == -1.0 and ring._wrap(ring.ang - a1) < 0.0)
	ring.walk(0.0, false, 1.0 / 30.0)
	ring.rad = ring.R_MID
	ring.walk_to(deg_to_rad(float(sd.DOORS[2]["ang"])))
	for k in 900:
		ring.walk(0.0, false, 1.0 / 30.0)
	check("walk_to() walks to a door and stops there", ring.door_near() == String(sd.DOORS[2]["id"]) and not ring.walking())
	# taps: put the camera over a door, then tap the floor in front of the captain and the door itself
	ring.step(1.0)
	await _frames(2)
	var scale: Vector2 = ring.size / Vector2(ring.vp.size)
	var door_id: String = sd.DOORS[1]["id"]
	var da: float = ring.door_angle(door_id)
	var dp: Vector2 = ring.cam.unproject_position(ring.ring_xf(da, ring.R_OUT + 4.0)) * scale
	var hit: Dictionary = ring.pick(dp)
	check("a tap on a wedge (its lit door) picks that door", String(hit.get("door", "")) == door_id, str(hit))
	var fp: Vector2 = ring.cam.unproject_position(ring.ring_xf(da + 0.25, ring.R_MID)) * scale
	var hit2: Dictionary = ring.pick(fp)
	check("a tap on the ring floor gives a walk target on the ring", hit2.has("ang") and absf(ring._wrap(float(hit2.get("ang", 0.0)) - (da + 0.25))) < 0.08, str(hit2))
	# the same through the scene's input: a click on the door walks there and opens it
	ring.ang = da - 0.35                            # 4 m short of the door, facing it
	ring.heading_dir = 1.0
	ring.cam_fwd = Vector3.ZERO
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ring.step(1.0)
	ev.position = ring.cam.unproject_position(ring.ring_xf(da, ring.R_OUT + 4.0)) * scale
	# through the window, as a real click comes: calling the handler hid that no click ever reached it (22 Dec)
	ev.position = get_viewport().get_final_transform() * (ev.position + sd.global_position)
	Input.parse_input_event(ev)
	await _frames(2)
	for k in 600:
		if sd.open_door != "":
			break
		await get_tree().process_frame
	check("a tap on a door far off walks there and goes in", sd.open_door == door_id, sd.open_door)
	sd._close()
	check("closing a room: back on the ring", sd.open_door == "")
	# every room panel still opens (the tutorial and the career read them)
	var ok := true
	var where := {}
	for d in sd.DOORS:
		var id := String(d["id"])
		sd._open(id)
		if sd.open_door != id:
			ok = false
		where[id] = "hangar" if sd.hangar != null else ("depot:" + String(sd.depot.tab) if sd.depot != null else "panel")
		if sd.hangar != null:
			sd.hangar._leave()                     # out of the hangar: back at the yard's counter
			ok = ok and sd.hangar == null and sd.open_door == "yard"
		sd._close()
	check("the doors open the scenes that exist: yard → 3D hangar, trade → depot, foundry → depot refinery",
		where.get("yard") == "hangar" and String(where.get("trade", "")).begins_with("depot") and where.get("foundry") == "depot:refinery", str(where))
	sd._open("quarters")
	var qtxt := ""
	for c in sd.panel_box.get_children():
		if c is Label:
			qtxt += (c as Label).text + "\n"
	sd._close()
	check("CREW QUARTERS opens the memorial wall", "MEMORIAL" in qtxt, qtxt.left(80))
	sd._open("ops")
	var has_comms := false
	for c in sd.panel_box.get_children():
		if c is Button and "Comms console" in (c as Button).text:
			has_comms = true
	sd._close()
	check("OPERATIONS reaches the comms console when the game's main scene is there", has_comms or not get_tree().current_scene.has_method("_toggle_comms"))
	check("seven doors, a FOUNDRY among them, and no furnished rooms", sd.DOORS.size() == 7 and sd.DOORS.any(func(d): return d["id"] == "foundry") and not "_dress" in (ring.get_script() as Script).source_code)
	sd._open("recruit")
	ok = ok and sd.open_door == "recruit"
	sd._close()
	check("every door opens and closes (ops, personnel, yard, trade, foundry, airlock, quarters, recruit)", ok)
	check("the tutorial's door pointer finds a door on screen", sd.door_rect("ops").size.x > 4.0)
	# music: the station hub slot falls back to the port's generative mood while there is no track
	Sound.music("station_hub")                      # no error either way
	check("the station hub's music slot falls back to the port's mood while there is no track", Sound.resolve("station_hub") == ("station_hub" if ResourceLoader.exists("res://assets/music/station_hub.ogg") else "port"), Sound.resolve("station_hub"))
	check("the starport scene asks for the station hub slot", Sound.MUSIC.get("StarportDeck", "") == "station_hub")
	var tc: Dictionary = sd.touch_controls()
	check("the station's touch layout is one BACK button, no stick", not tc.has("stick") and (tc.get("context", []) as Array).size() == 1)
	# every officer's model: 6 races × 3 sexes × 6 posts resolve to a crew GLB that exists (or the mannequin)
	var F = load("res://src/render/Fig3D.gd")
	var missing := 0
	for race in ["terran", "aethel", "krellid", "oort", "sylvari", "vaurak"]:
		for sx in ["f", "m", "x"]:
			for role in ["captain", "Navigation", "Engineering", "Science", "Medicine", "Communications"]:
				var key: String = F.model_key({"race": race, "sex": sx, "role": role, "name": "Test %s" % role})
				if key != "" and not ResourceLoader.exists(F.CREW_DIR % key):
					missing += 1
	check("every officer's model (6 races × 3 sexes × 6 posts) exists or falls back to the mannequin", missing == 0, "%d missing" % missing)
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)
