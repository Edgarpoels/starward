extends RefCounted
## One table of real lengths (metres) for the craft that carry each other:
## the ship carries the lander, and the lander carries the rover (TV).
## Wherever two appear together (docking, launch to orbit, the deorbit cut-in,
## the rover at the lander) they are drawn from these numbers at one scale,
## so the ship is clearly bigger than the lander and the lander than the rover.

const SHIP_M := 48.0      # scout hull, nose to tail (hangar model: 19.2 m rim radius plus nacelles)
const LANDER_M := 14.0    # lander across its legs
const ROVER_M := 3.6      # terrain vehicle, nose to tail (RoverModel body)

static func px(metres: float, px_per_m: float) -> float:
	return metres * px_per_m

static func line(a: String, b: String) -> String:
	# "Ship 48 m · Lander 14 m"
	return "%s %s m · %s %s m" % [_name(a), _fmt(_len(a)), _name(b), _fmt(_len(b))]

static func _fmt(m: float) -> String:
	return ("%.1f" % m) if m < 10.0 else ("%d" % int(round(m)))

static func _len(k: String) -> float:
	return {"ship": SHIP_M, "lander": LANDER_M, "rover": ROVER_M}.get(k, 1.0)

static func _name(k: String) -> String:
	return {"ship": "Ship", "lander": "Lander", "rover": "TV"}.get(k, k)

static func draw_bar(ci: CanvasItem, font: Font, at: Vector2, px_per_m: float, metres: float, col := Color(1, 1, 1, 0.8)) -> void:
	# a scale bar: a line `metres` long with ticks and its length written under it
	var w := metres * px_per_m
	ci.draw_line(at, at + Vector2(w, 0), col, 1.5)
	ci.draw_line(at + Vector2(0, -3), at + Vector2(0, 3), col, 1.0)
	ci.draw_line(at + Vector2(w, -3), at + Vector2(w, 3), col, 1.0)
	ci.draw_string(font, at + Vector2(0, 11), "%d m" % int(metres), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, col)
