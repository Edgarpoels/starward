extends Node
## Plays seeded ruins by themselves (the scene's own demo policy) and counts what the hostiles and the squad do.
##   godot --headless --path . --fixed-fps 30 res://tools/dev/ai/ruin_probe.tscn -- --ruintest --tier=core --n=6 --seed=1
const DT := 1.0 / 30.0

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=")[1]
	return d

func _ready() -> void:
	GameState.testing = true
	var tier := _arg("tier", "core")
	var kinds := ["forebear", "vaurak", "sylvari", "krellid", "aethel", "oort", "pyre"]
	var sum := {"all_up": 0, "won": 0, "lost": 0, "s": 0.0, "hp": 0.0, "said": 0, "heard": 0, "home": 0, "ran": 0, "steps": 0, "us": 0.0}
	var n := int(_arg("n", "6"))
	var s0 := int(_arg("seed", "1"))
	var k := 0
	while k < n:
		seed(s0 + k)
		GameState.new_game() if GameState.has_method("new_game") else null
		GameState.story.difficulty = tier
		GameState.ship.arm_crew()
		GameState.ctx = {"ruin": {"world": "p%d" % (s0 + k), "kind": kinds[(s0 + k) % kinds.size()], "rooms": 8, "dist_ly": float(_arg("ly", "12")), "gen": "bsp"},
			"ruin_return": {"scene": "RoverSurface", "site": Vector2(5, 6), "world": "old_lantern_0"}}
		var rx = load("res://src/scenes/RuinExplore.tscn").instantiate()
		add_child(rx)
		await get_tree().process_frame
		if rx.foes.is_empty():                       # an empty ruin measures nothing: try the next world
			s0 += 1
			rx.queue_free()
			await get_tree().process_frame
			continue
		k += 1
		rx.begin()
		for lk in rx.L["locks"]:                     # this measures fights, not door puzzles: every lock starts open
			rx.RuinRules.open_lock(rx.L, lk)
		rx.set_process(false)
		var flags := {}
		var said := {}
		var used := 0
		var frames := 0
		var order_t := 0.0
		while frames < 30 * 150 and is_instance_valid(rx) and not rx.leaving:
			frames += 1
			var t0 := Time.get_ticks_usec()
			if rx.t > order_t:                         # the squad goes for the nearest hostile it can walk to
				order_t = rx.t + 2.5
				var bd := 1 << 30
				var bi := -1
				for q in rx.foes.size():
					if float(rx.foes[q]["m"]["hp"]) > 0.0 and not bool(rx.foes[q]["m"].get("yield", false)):
						var pn: int = rx.RuinGen.path(rx.L, rx.party[0]["tile"], rx.foes[q]["tile"]).size()
						if pn > 0 and pn < bd:
							bd = pn
							bi = q
				if bi < 0 and rx.foes.all(func(f): return float(f["m"]["hp"]) <= 0.0 or bool(f["m"].get("yield", false))):
					break
				if bi >= 0:
					rx.attack(bi)
				else:
					rx._demo(DT)
			if not is_instance_valid(rx) or rx.leaving:
				break
			rx._process(DT)
			used += Time.get_ticks_usec() - t0
			for u in rx.foes + rx.party:
				if u.has("heard"): flags["heard%d" % rx.fighters.find(u["m"])] = 1
				if bool(u.get("running", false)): flags["ran%d" % rx.fighters.find(u["m"])] = 1
				if u.has("plan_to"): flags["steps%d%s" % [rx.fighters.find(u["m"]), u["plan_to"]]] = 1
				if float(u["m"].get("said_t", 0.0)) > 2.1:
					var line := "%s: %s" % [u["m"]["name"], u["m"]["said"]]
					if not said.has(line) and "--trace" in OS.get_cmdline_user_args():
						print("  %5.1f %s" % [rx.t, line])
					said[line] = 1
					if String(u["m"]["said"]) in ["Nothing. Back to it.", "Must have gone."]: flags["home%d" % frames] = 1
			if frames % 20 == 0:
				await get_tree().process_frame
		var hp := 0.0
		var up := 0
		for p in rx.party:
			hp += maxf(0.0, float(p["m"]["hp"]))
			up += int(float(p["m"]["hp"]) > 0.0)
		var left := 0
		for f in rx.foes:
			left += int(float(f["m"]["hp"]) > 0.0 and not bool(f["m"].get("yield", false)))
		sum["all_up"] += int(up == rx.party.size())
		sum["won"] += int(up > 0 and left == 0)
		sum["lost"] += int(up == 0)
		sum["s"] += frames * DT / n
		sum["hp"] += hp / n
		sum["us"] += float(used) / maxi(1, frames) / n
		sum["said"] += said.size()
		for q in ["heard", "ran", "steps", "home"]:
			for f in flags:
				sum[q] += int(String(f).begins_with(q))
		print("RUIN %s up %d/%d hp %d foes left %d/%d %.0f s" % [GameState.ctx["ruin"]["kind"] if GameState.ctx.has("ruin") else "", up, rx.party.size(), hp, left, rx.foes.size(), frames * DT])
		rx.queue_free()
		await get_tree().process_frame
	print("SUM ruin tier=%s n=%d %s" % [tier, n, JSON.stringify(sum)])
	get_tree().quit(0)
