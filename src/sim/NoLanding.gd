extends RefCounted
## Why some worlds cannot be landed on, in plain words, and what to do there instead.
## (Owner, 30 December 2026: "Does not allow to land in Venus, does not explain why".)

static func closed(b: Dictionary) -> bool:
	return not bool(b.get("landable", true))

## {title, lines}: the reasons come from the world's own numbers
static func card(b: Dictionary, tier: String = "core") -> Dictionary:
	var n := String(b["name"])
	var hot := float(b.get("temp_max_c", 0.0))
	var bar := float(b.get("pressure_bar", 0.0))
	var lines: Array[String] = []
	if String(b.get("type", "")) == "star":
		lines.append("%s is a star: a ball of glowing gas at about %d °C. There is no ground, and nothing the lander is made of stays solid." % [n, int(hot)])
	elif String(b.get("id", "")) == "earth":
		lines.append("You do not need the lander at Earth: dock at the Spaceport above it for fuel, repairs, trade and orders.")
	elif String(b.get("world", "")) == "hycean":
		lines.append("There is no dry ground on %s: a deep ocean lies under thick air, and the lander's legs need something solid." % n)
	else:
		if hot > 200.0:
			lines.append("HEAT: the ground is at %d °C%s. The lander's seals and electronics would fail." % [int(hot), ", hot enough to melt lead (327 °C)" if hot > 327.0 else ""])
		if bar > 20.0:
			if tier == "support":
				lines.append("PRESSURE: the air presses %d times harder than Earth's, like being %d m under the sea. It would crush the cabin." % [int(bar), depth_m(bar)])
			else:
				lines.append("PRESSURE: %d bar. Under water, depth = P ÷ (ρg) = %d × 100 000 ÷ (1025 × 9.81) ≈ %d m. The cabin would be crushed." % [int(bar), int(bar), depth_m(bar)])
		if lines.is_empty():
			lines.append("The ground on %s is not safe for the lander." % n)
	if String(b.get("id", "")) == "venus":
		lines.append("This is real: the Soviet lander Venera 13 lasted 127 minutes here in 1982, longer than any other. A better heat shield does not help: it guards you on the way down, not on the ground.")
	if String(b.get("id", "")) != "earth":
		lines.append("WHAT YOU CAN DO HERE: SCAN and ANALYSE from orbit, press LOG SURVEY, then report it at Operations in the Spaceport for pay.")
	return {"title": "Why you cannot land on %s" % n, "lines": lines}

## metres of sea water that press as hard
static func depth_m(bar: float) -> int:
	return int(roundf(bar * 1.0e5 / (1025.0 * 9.81) / 10.0) * 10.0)
