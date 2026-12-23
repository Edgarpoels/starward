extends Node
const Gear = preload("res://src/sim/Gear.gd")
## Plays seeded boarding fights by themselves and measures how the fighters behave.
##   godot --headless --path . --fixed-fps 30 res://tools/dev/ai/ai_probe.tscn -- --boardtest --side=attack --n=8 --tier=core --seed=1
## The player's part is a simple fixed policy (squad to the bridge, one order every 12 s; none when defending),
## the same before and after a change, so two versions can be compared. One line per fight, then a SUM line.

const DT := 1.0 / 30.0
var enc: Node
var cc: Node
var trace := false

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=")[1]
	return d

func _ready() -> void:
	GameState.testing = true
	var side := _arg("side", "attack")
	trace = "--trace" in OS.get_cmdline_user_args()
	var n := int(_arg("n", "6"))
	var s0 := int(_arg("seed", "1"))
	var foe := _arg("foe", "vaurak_early")
	GameState.story.difficulty = _arg("tier", "core")
	var sum := {"win": 0, "s": 0.0, "hp": 0.0, "idle": 0.0, "flips": 0.0, "stuck": 0.0, "together": 0.0, "us": 0.0, "open": 0}
	for k in n:
		seed(s0 + k)
		var r: Dictionary = await _one(side, foe, s0 + k)
		print("FIGHT ", JSON.stringify(r))
		sum["win"] += int(r["win"])
		sum["open"] += int(r["how"] == "open")
		for q in ["s", "hp", "idle", "flips", "stuck", "together", "us"]:
			sum[q] += float(r[q]) / n
	print("SUM side=%s tier=%s n=%d win=%d open=%d secs=%.0f our_hp=%.0f idle_while_mates_fight=%.1f%% flips_per_min=%.1f stuck_s=%.1f first_blows_together=%.0f%% us_per_frame=%.0f" % [side, _arg("tier", "core"), n,
		sum["win"], sum["open"], sum["s"], sum["hp"], sum["idle"], sum["flips"], sum["stuck"], sum["together"], sum["us"]])
	get_tree().quit(0)

func _one(side: String, foe: String, sd: int) -> Dictionary:
	if is_instance_valid(enc):
		enc.queue_free()
		await get_tree().process_frame
	GameState.new_game() if GameState.has_method("new_game") else null
	GameState.story.difficulty = _arg("tier", "core")
	GameState.ship.arm_crew()                  # the weapons a real career starts with
	GameState.ctx = {"contact": foe}
	enc = load("res://src/scenes/Encounter.tscn").instantiate()
	add_child(enc)
	enc.set_process(false)
	await get_tree().process_frame
	enc._go_hostile()
	cc = load("res://src/scenes/Boarding.gd").start(enc, {"side": side, "objective": "capture" if side == "attack" else "defend"})
	enc.cc = cc
	cc.rng.seed = sd
	cc.set_process(false)
	await get_tree().process_frame
	if cc.briefing:
		cc._begin()
	if trace:
		for m in cc.crew:
			var o: Dictionary = {}
			for q in cc.crew:
				if int(q["team"]) != int(m["team"]):
					o = q
			print("  gear %s t%d gun=%s hand=%s range=%s melee dps %.1f gun dps %.1f armour %.2f" % [m["name"], m["team"], m["gear"].get("gun", ""), m["gear"].get("hand", ""), m["st"]["range"], Gear.dps(m["st"], o["st"], false, false), Gear.dps(m["st"], o["st"], true, false), m["st"]["armour"]])
	var frames := 0
	var idle := 0
	var idle_of := 0
	var flips := 0
	var stuck := 0.0
	var last_foe := {}
	var last_act := {}
	var still := {}
	var firsts := []                     # when each fighter's first blow or shot came
	var done_first := {}
	var used := 0
	var order_t := 1.0
	var how := "open"
	var last_how := "ended"
	var mine_hp := 0.0
	var alive_s := 0.0
	while frames < 30 * 180:
		frames += 1
		if not is_instance_valid(cc) or String(cc.done) != "":
			how = String(cc.done) if is_instance_valid(cc) else last_how
			break
		if side == "defend" and cc._alive(1) == 0:
			how = "cleared"                      # every boarder down (the player may now cross to an empty ship)
			break
		if cc.offer:
			how = "surrender"
			break
		if side == "attack" and cc.t > order_t:
			order_t = cc.t + 12.0
			for i in cc._my_crew():
				if float(cc.crew[i]["hp"]) > 0.0 and int(cc.crew[i]["ship"]) == 1 and not String(cc.crew[i]["act"]) in ["fight", "close_in"] and float(cc.crew[i]["move"]) <= 0.0:
					cc._move(i, 1, "BRIDGE")
		var t0 := Time.get_ticks_usec()
		if cc.has_method("_sim"):
			cc._sim(DT * cc.PACE)
		else:
			cc._process(DT)
		if trace and frames % 150 == 0:
			var row := []
			for m in cc.crew:
				if int(m["ship"]) == cc.one_ship:
					row.append("%s/%s%s %d %s" % [String(m["name"]).substr(0, 9), m["room"], (">" + String(m["to_room"])) if float(m["move"]) > 0.0 else "", m["hp"], m["act"]])
			print("  %4.0f obj %.1f o2 %d bars %d %s " % [cc.t, cc.obj_t, cc.sides[1]["rooms"]["O2"]["o2"], cc._avail(1), cc.sides[1]["power"]], " | ".join(row))
		used += Time.get_ticks_usec() - t0
		if not is_instance_valid(cc):
			continue
		if String(cc.done) != "":
			last_how = String(cc.done)
		mine_hp = 0.0
		for i in cc._my_crew():
			mine_hp += maxf(0.0, float(cc.crew[i]["hp"]))
		var fighting := {}
		for m in cc.crew:
			if String(m["act"]) in ["fight", "close_in"] and float(m["hp"]) > 0.0:
				fighting["%d|%d|%s" % [m["team"], m["ship"], m["room"]]] = m["pos"]
		for i in cc.crew.size():
			var m: Dictionary = cc.crew[i]
			if float(m["hp"]) <= 0.0:
				continue
			alive_s += DT
			var act := String(m["act"])
			if act == "fight" and not done_first.has(i):
				done_first[i] = true
				firsts.append(cc.t)
			# idle while a team-mate fights on the same deck within 8 tiles, in another room
			if int(m["ship"]) == int(cc.one_ship) or cc.one_ship < 0:
				var near := false
				for k in fighting:
					var p: PackedStringArray = k.split("|")
					if int(p[0]) == int(m["team"]) and int(p[1]) == int(m["ship"]) and p[2] != String(m["room"]) and Vector2(fighting[k]).distance_to(Vector2(m["pos"])) < 8.0:
						near = true
				if near:
					idle_of += 1
					if float(m["move"]) <= 0.0 and not act in ["fight", "close_in", "held", "fix", "fire", "heal"]:
						idle += 1
			var fi := int(m.get("foe_i", -1))
			if act in ["fight", "close_in"]:
				if last_foe.has(i) and int(last_foe[i]) != fi and fi >= 0 and float(cc.crew[int(last_foe[i])]["hp"]) > 0.0:
					flips += 1
				last_foe[i] = fi
			if float(m["move"]) > 0.0 and float(m["fly"]) <= 0.0:
				if still.has(i) and Vector2(still[i][0]).distance_to(Vector2(m["pos"])) < 0.02:
					still[i][1] += DT
					if still[i][1] > 3.0:
						stuck += DT
				else:
					still[i] = [m["pos"], 0.0]
			else:
				still.erase(i)
		await get_tree().process_frame        # one step per drawn frame: door cutting counts frames
	firsts.sort()
	var tog := 0
	for k in range(1, firsts.size()):
		if firsts[k] - firsts[k - 1] < 0.05:
			tog += 1
	var hp := mine_hp
	var secs := frames * DT
	var win := hp > 0.0 and how in ["captured", "surrender", "won", "broke", "surrendered", "repelled", "cleared"]
	return {"how": how, "win": win, "s": secs, "hp": hp, "idle": 100.0 * idle / maxf(1, idle_of), "flips": flips / maxf(0.02, alive_s / 60.0),
		"stuck": stuck, "together": 100.0 * tog / maxf(1, firsts.size() - 1), "us": float(used) / maxi(1, frames)}
