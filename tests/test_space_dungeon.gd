extends SceneTree
## Space dungeons and the telegraphed strike (the Rain Hollow port):
##   godot --headless --path . --script tests/test_space_dungeon.gd
## Every theme from 8 to 42 rooms over four seeds must pass verify(); broken floors must fail
## with the right reason; one attack must answer five ways on the same deadline.

const SD = preload("res://src/sim/SpaceDungeon.gd")
const SC = preload("res://src/sim/StrikeClock.gd")

var passes := 0
var fails := 0

func _init() -> void:
	_sweep()
	_regressions()
	_identity()
	_obscures()
	_strike()
	_rules()
	print("RESULT passes=%d fails=%d" % [passes, fails])
	quit(1 if fails > 0 else 0)

func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL ", label, "  ", detail)

## 5 themes x 35 room counts x 4 seeds = 700 floors
func _sweep() -> void:
	for theme in SD.THEMES:
		var bad := []
		var loops_ok := true
		for n in range(8, 43):
			for seed in [9, 7, 23, -1]:
				var f := SD.build(theme, seed, "west", 3, n)
				if f.has("error"):
					bad.append("%d/%d %s" % [n, seed, f["error"]])
					continue
				var v := SD.verify(f)
				if not v["ok"]:
					bad.append("%d/%d %s" % [n, seed, v["error"]])
				elif f["rooms"].size() != n or v["loops"] < 1 or v["route"].size() <= 50:
					loops_ok = false
					bad.append("%d/%d rooms %d loops %d route %d" % [n, seed, f["rooms"].size(), v["loops"], v["route"].size()])
		check(theme + ": 140 floors verify", bad.is_empty(), str(bad.slice(0, 4)))

func _regressions() -> void:
	var f := SD.build("mine", 9, "west", 3, 17)
	check("mine seed 9 verifies", SD.verify(f)["ok"])
	f["cells"][f["width"] + 1] = SD.DECK          # an island in the rock margin
	check("an island cell is caught", SD.verify(f).get("error", "").begins_with("Disconnected walkable"))
	# pinch a gantry: the exits stay reachable, but a crew member no longer fits
	var g := SD.build("derelict")
	var hit := false
	for e in g["edges"]:
		var path: Array = e["path"]
		for p in path:
			var k: int = p.x + (p.y + 1) * g["width"]
			if g["cells"][k] == SD.GANTRY:
				g["cells"][k] = SD.DROP
				hit = true
				break
		if hit:
			break
	check("a pinched gantry is caught", hit and SD.verify(g).get("error", "").begins_with("Narrow route"), str(SD.verify(g)))
	var h := SD.build("brig")
	h["edges"][0]["path"].remove_at(1)
	h["edges"][0]["path"].remove_at(1)
	check("a broken corridor is caught", SD.verify(h).get("error", "") in ["Broken route sample", "Mismatched route endpoints"], str(SD.verify(h)))
	var d := SD.build("station")
	d["edges"].append(d["edges"][0].duplicate())
	check("a duplicate link is caught", SD.verify(d).get("error", "") == "Invalid or duplicate edge")

func _identity() -> void:
	var a := SD.build("temple", 42, "west", 2, 20)
	var b := SD.build("temple", 42, "west", 2, 20)
	check("the same identity gives the same floor", a["cells"] == b["cells"] and a["key"] == b["key"])
	var c := SD.build("temple", 42, "west", 3, 20)
	check("another depth gives another floor", a["cells"] != c["cells"])
	var acc1 := SD.accents(a, 1)
	var acc2 := SD.accents(a, 2)
	check("new dressing never moves a room", acc1.size() == acc2.size() and SD.build("temple", 42, "west", 2, 20)["cells"] == a["cells"])
	var roles := {}
	for r in a["rooms"]:
		roles[r["role"]] = roles.get(r["role"], 0) + 1
	check("one airlock, lift, cache, captain and pod", roles.get("airlock") == 1 and roles.get("lift") == 1 and roles.get("cache") == 1 and roles.get("captain") == 1 and roles.get("pod") == 1, str(roles))
	check("bad input is refused", SD.build("cave").has("error") and SD.build("mine", 1, "west", 3, 7).has("error"))

func _obscures() -> void:
	var f := SD.build("mine", 7)
	var r: Dictionary = f["rooms"][0]
	var cam := Vector3(0.0, 1.0, 1.0).normalized()
	# a 3 m wall just in front of a room's centre, seen from the camera, lands on that room's deck
	var p := Vector3(r["x"] + 0.5, 3.0, r["z"] + 0.5 + 1.2)
	check("a tall wall in front of the crew is found", SD.obscures(f, p, cam, 1.8))
	check("scenery lower than the eye never hides", not SD.obscures(f, Vector3(p.x, 1.0, p.z), cam, 1.8))

func _strike() -> void:
	var want := {"hold": "hit", "block": "block", "dodge": "dodge", "door": "cover", "sidestep": "miss"}
	var impact := -1
	for choice in want:
		var f := SC.replay(choice)
		check("hook: %s → %s" % [choice, want[choice]], f["outcome"] == want[choice], f["outcome"])
		var strike := -1
		var damage := 0
		for e in f["events"]:
			if e["kind"] == "strike":
				strike = e["tick"]
			damage += int(e.get("damage", 0))
		if impact < 0:
			impact = strike
		check("hook: %s lands on the same tick" % choice, strike == impact and strike == 73, str(strike))
		check("hook: %s damage only when hit" % choice, (damage > 0) == (choice == "hold"), str(damage))
	# moving on the last tracking tick is still followed; one tick later it is not
	var m := SC.move("hook")
	var c := SC.clock(m)
	for late in [false, true]:
		var f := SC.start("crew", m)
		for t in c["ready"] + 1:
			var moved: bool = t >= (c["lock"] if late else c["lock"] - 1)
			SC.step(f, {"target": {"id": "crew", "z": 5.0, "x": 2.0 if moved else 0.0}})
		check("aim locks at tick %d (%s)" % [c["lock"], "late" if late else "in time"], f["outcome"] == ("miss" if late else "hit"), f["outcome"])
	var s := SC.start("crew", SC.move("blade"))
	SC.step(s, {"target": {"id": "crew", "z": 1.0}})
	SC.step(s, {"target": {"id": "crew", "z": 1.0}, "staggered": true})
	check("a staggered attacker cancels", s["state"] == "cancelled")
	check("Support reads slower than Stretch", SC.move("blade", "support")["windup"] > SC.move("blade", "stretch")["windup"])

func _rules() -> void:
	check("three may attack one crew member, not four", SC.may_attack(2) and not SC.may_attack(3))
	var h := SC.dodge_hint(SC.start("crew", SC.move("hook")), 1.2, 3.5)
	check("dodge hint: 1.2 m at 3.5 m/s beats the contact time", h["can"] and absf(h["need_s"] - 1.2 / 3.5) < 0.001, h["text"])
	var k := SC.catch_check(20.0, 3.0, 12.0, 3.5)
	check("catch: 12 m at 3.5 beats 20 m at 3", k["catch"], k["text"])
	check("captain flees when the bridge falls", SC.captain_flees(0.9, 0.9, true) and not SC.captain_flees(0.9, 0.9, false))
	check("from behind ×2", SC.damage(10, true, false)["damage"] == 20.0)
