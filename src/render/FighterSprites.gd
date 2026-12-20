extends RefCounted
## Which figure stands in for a fighter in the boarding RTS and the ruins: the painted rig
## (RigFighter3D, art from assets/deckcrew) for every body that has one, otherwise the pixel
## sprite (ruin guardians, swarmers). The pixel sheets and PixelCrew stay in the repo for
## other games; these scenes only fall back to them.

const RigFighter3D = preload("res://src/render/RigFighter3D.gd")
const PixelSprite3D = preload("res://src/render/PixelSprite3D.gd")
const RigSprite3D = preload("res://src/render/RigSprite3D.gd")

static func make(m: Dictionary, colours: Dictionary) -> Node3D:
	var key := "" if "--pixelcrew" in OS.get_cmdline_user_args() else RigSprite3D.key_for(m)
	if key != "":
		var rf = RigFighter3D.new()
		rf.setup_fighter(m, key)
		return rf
	var ps = PixelSprite3D.new()
	ps.setup(m, colours)
	return ps

static func is_rig(n: Node) -> bool:
	return n != null and n.get_script() == RigFighter3D

## Keep figures from standing inside one another: each one is eased away from any other figure
## closer than GAP (m), never more than MAX_OFF from its own spot, so it stays on its floor tile.
## p: where the figure is drawn now; off: its current offset (eased); others: where the others are drawn.
const GAP := 0.7
const MAX_OFF := 0.45

static func spread(p: Vector3, off: Vector3, others: Array, salt: int, delta: float) -> Vector3:
	var push := Vector3.ZERO
	for q in others:
		var d := Vector3(p.x - q.x, 0.0, p.z - q.z)
		var l := d.length()
		if l >= GAP:
			continue
		if l < 0.01:
			var a := float(salt) * 2.399              # same spot: split them by a fixed angle per figure
			d = Vector3(cos(a), 0.0, sin(a))
			l = 0.0
		push += d.normalized() * (GAP - l)
	# push from where it is now; with nothing close it drifts back to its own spot
	var want := (off + push * 0.5).limit_length(MAX_OFF) if push.length() > 0.0 else Vector3.ZERO
	return off.lerp(want, 1.0 - exp(-delta * (6.0 if push.length() > 0.0 else 1.0)))     # back home slowly: no jitter


