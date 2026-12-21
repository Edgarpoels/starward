class_name FightAnim
extends RefCounted
## Fight animation for a painted, bone-rigged figure (CutoutRig). Every action is a short
## list of key poses with smooth curves between them; walking and running are worked out
## from the distance moved, so feet never slide. Nothing is a fixed frame: the pose is
## worked out fresh every frame, so it stays smooth at any frame rate.
##
## Each race moves in its own way (RACE): faster or slower, longer or shorter wind-ups,
## deeper crouch, more bounce, and a spring on the body that settles heavily (Vaurak),
## snaps and jitters (Krellid), flows (Sylvari), floats (Aethel) or wobbles (Oort).
##
## Timing follows the classic rules: anticipation (a wind-up you can read), a fast strike,
## follow-through and a slower recovery. Events ("fire", "hit", "throw") mark the frame the
## game should act on, so sound, sparks and hit-stop land on the same frame as the blow.

const NEUTRAL := {"x": 0.0, "y": 0.0, "rot": 0.0, "lean": 0.0, "head": 0.0,
	"sh_n": 3.0, "el_n": 4.0, "sh_f": 3.0, "el_f": 4.0, "wr": 0.0,
	"hip_n": 2.0, "kn_n": 4.0, "ank_n": 0.0, "hip_f": -2.0, "kn_f": 4.0, "ank_f": 0.0, "tail": 0.0,
	"flip": 0.0, "arm_f_front": 0.0, "leg_f_front": 0.0, "fade": 0.0}

## Run cycle from the research (docs/combat-animation-research.md, section 1): stance is
## about a third of the cycle, so there are two flight phases; the swing knee folds to
## about 115° (heel to the buttock); the hips are lowest in the "down" pose just after
## landing and highest in flight. One leg: [phase, thigh, knee, foot angle to the floor].
## weapon-tier colours (chemical, magnetic, light, microwave, plasma, particle, fusion, gravity)
const TIER_COL := [Color(0.75, 0.75, 0.75), Color(0.8, 0.88, 1.0), Color(1.0, 0.3, 0.25), Color(1.0, 0.7, 0.25),
	Color(0.85, 0.55, 1.0), Color(0.35, 1.0, 0.6), Color(1.0, 0.95, 0.6), Color(0.6, 0.35, 1.0)]
const RUN_STANCE := 0.32
const RUN_KEYS := [[0.0, 27.0, 22.0, 8.0], [0.12, 5.0, 42.0, 0.0], [0.32, -22.0, 15.0, -40.0], [0.42, -16.0, 70.0, -55.0],
	[0.55, 8.0, 115.0, -75.0], [0.7, 45.0, 95.0, -25.0], [0.85, 40.0, 45.0, 5.0], [1.0, 27.0, 22.0, 8.0]]

## [thigh, knee, foot] of one running leg at phase ph (Catmull-Rom through the keys)
static func run_leg(ph: float) -> Array:
	var p := fposmod(ph, 1.0)
	var n := RUN_KEYS.size()
	var i := 1
	while i < n - 1 and p > float(RUN_KEYS[i][0]):
		i += 1
	var k0: Array = RUN_KEYS[(i - 2 + n - 1) % (n - 1)] if i >= 2 else RUN_KEYS[n - 2]
	var k1: Array = RUN_KEYS[i - 1]
	var k2: Array = RUN_KEYS[i]
	var k3: Array = RUN_KEYS[(i + 1) % (n - 1)] if i + 1 < n else RUN_KEYS[1]
	var f := (p - float(k1[0])) / maxf(0.0001, float(k2[0]) - float(k1[0]))
	var out := []
	for j in [1, 2, 3]:
		var a: float = k0[j]
		var b: float = k1[j]
		var c: float = k2[j]
		var d: float = k3[j]
		out.append(0.5 * ((2.0 * b) + (-a + c) * f + (2.0 * a - 5.0 * b + 4.0 * c - d) * f * f + (-a + 3.0 * b - 3.0 * c + d) * f * f * f))
	return out

## How each race moves. tempo: speed of every action. antic: length of wind-ups.
## walk / run: steps per second against a human. stride: step length. crouch: how low the
## fighting stance is. lean: how far they lean into moves. bounce: up-and-down in steps.
## arms: arm swing. w / z: the body's spring (higher w = quicker; z < 1 overshoots).
## jitter: quick small head and hand twitches. float: hovers. wobble: soft sway. sway: slow flow.
const RACE := {
	"human":   {"tempo": 1.0,  "antic": 1.0, "walk": 1.0,  "run": 1.0,  "stride": 1.0,  "crouch": 1.0, "lean": 1.0, "bounce": 1.0, "arms": 1.0, "w": 30.0, "z": 0.8,  "jitter": 0.0, "float": 0.0, "wobble": 0.0, "sway": 0.0,
		"note": "Human: the yardstick. Balanced, trained, readable."},
	"vaurak":  {"tempo": 0.82, "antic": 1.5, "walk": 0.82, "run": 0.85, "stride": 1.18, "crouch": 1.3, "lean": 1.3, "bounce": 1.45, "arms": 0.8, "w": 17.0, "z": 0.55, "jitter": 0.0, "float": 0.0, "wobble": 0.0, "sway": 0.0,
		"note": "Vaurak: heavy and strong. Big wind-ups, long strides, the body settles after each blow."},
	"krellid": {"tempo": 1.35, "antic": 0.55, "walk": 1.45, "run": 1.35, "stride": 0.72, "crouch": 1.55, "lean": 1.5, "bounce": 0.55, "arms": 0.35, "w": 48.0, "z": 0.5,  "jitter": 1.0, "float": 0.0, "wobble": 0.0, "sway": 0.0,
		"note": "Krellid: quick and twitchy. Short fast steps, low crouch, almost no wind-up."},
	"sylvari": {"tempo": 0.95, "antic": 1.15, "walk": 0.88, "run": 0.95, "stride": 1.22, "crouch": 0.8, "lean": 0.7, "bounce": 0.7, "arms": 1.35, "w": 15.0, "z": 0.95, "jitter": 0.0, "float": 0.0, "wobble": 0.0, "sway": 1.0,
		"note": "Sylvari: graceful. Long flowing steps, wide arm arcs, smooth turns."},
	"aethel":  {"tempo": 1.15, "antic": 0.8, "walk": 1.0,  "run": 1.05, "stride": 0.9,  "crouch": 0.6, "lean": 0.5, "bounce": 0.15, "arms": 0.55, "w": 26.0, "z": 1.0,  "jitter": 0.0, "float": 1.0, "wobble": 0.0, "sway": 0.0,
		"note": "Aethel: light and precise. Barely touches the floor, no wasted movement."},
	"oort":    {"tempo": 0.72, "antic": 1.3, "walk": 0.7,  "run": 0.75, "stride": 0.82, "crouch": 0.7, "lean": 0.8, "bounce": 1.6, "arms": 0.9, "w": 11.0, "z": 0.42, "jitter": 0.0, "float": 0.0, "wobble": 1.0, "sway": 0.0,
		"note": "Oort: slow and soft in a heavy suit. Wobbles, rocks and takes time to settle."},
}

## Stances used inside the clips.
## sword guard: sword hand at the waist, forearm level, blade angled up at the foe;
## the free arm back and bent for balance (fencing / kendo-like side view)
const GUARD := {"lean": 6.0, "head": -3.0, "sh_n": 22.0, "el_n": 74.0, "sh_f": -18.0, "el_f": 62.0, "hip_n": 22.0, "kn_n": 34.0, "ank_n": 0.0, "hip_f": -16.0, "kn_f": 26.0, "ank_f": -10.0, "wr": 48.0}
const AIM_P := {"lean": 4.0, "head": -2.0, "sh_n": 88.0, "el_n": 2.0, "sh_f": 72.0, "el_f": 22.0, "hip_n": 16.0, "kn_n": 18.0, "hip_f": -12.0, "kn_f": 14.0, "wr": 0.0}
const AIM_R := {"lean": 6.0, "head": 2.0, "sh_n": 30.0, "el_n": 58.0, "sh_f": 78.0, "el_f": 14.0, "hip_n": 18.0, "kn_n": 22.0, "hip_f": -14.0, "kn_f": 16.0, "wr": 2.0}
const FISTS := {"lean": 6.0, "head": -5.0, "sh_n": 42.0, "el_n": 84.0, "sh_f": 22.0, "el_f": 118.0, "hip_n": 15.0, "kn_n": 22.0, "hip_f": -15.0, "kn_f": 22.0, "ank_f": -12.0}

## Clips: keys are [time s, pose, phase]. Phase "a" = anticipation (stretched by the race's
## antic), "s" = strike (kept fast), "r" = recovery. Poses list only what differs from
## NEUTRAL, or from the base pose named in "base". ev: [time, name].
static var CLIPS := {}

static func _clips() -> Dictionary:
	if not CLIPS.is_empty():
		return CLIPS
	var g := GUARD
	CLIPS = {
		"idle": {"loop": true, "keys": [[0.0, {}, "r"], [1.6, {"lean": 1.5, "sh_n": 4.5, "sh_f": 4.5, "head": -1.0}, "r"], [3.2, {}, "r"]]},
		"guard": {"loop": true, "keys": [[0.0, g, "r"], [0.7, _mix(g, {"lean": 10.0, "kn_n": 40.0, "kn_f": 30.0}), "r"], [1.4, g, "r"]]},
		"aim": {"loop": true, "keys": [[0.0, AIM_P, "r"], [1.2, _mix(AIM_P, {"lean": 5.0, "sh_n": 87.0}), "r"], [2.4, AIM_P, "r"]]},
		"shoot": {"keys": [[0.0, AIM_P, "s"], [0.045, _mix(AIM_P, {"sh_n": 100.0, "el_n": -8.0, "lean": 0.0, "head": -6.0, "x": 0.008}), "s"], [0.2, AIM_P, "r"], [0.32, AIM_P, "r"]], "ev": [[0.0, "fire"]]},
		"aim_rifle": {"loop": true, "keys": [[0.0, AIM_R, "r"], [1.3, _mix(AIM_R, {"lean": 7.0}), "r"], [2.6, AIM_R, "r"]]},
		"burst": {"keys": [[0.0, AIM_R, "s"], [0.04, _mix(AIM_R, {"sh_n": 36.0, "el_n": 50.0, "lean": 2.0, "x": 0.01}), "s"], [0.11, AIM_R, "s"], [0.15, _mix(AIM_R, {"sh_n": 36.0, "el_n": 50.0, "lean": 2.0, "x": 0.01}), "s"],
			[0.22, AIM_R, "s"], [0.26, _mix(AIM_R, {"sh_n": 37.0, "el_n": 48.0, "lean": 1.0, "x": 0.012}), "s"], [0.42, AIM_R, "r"], [0.55, AIM_R, "r"]], "ev": [[0.0, "fire"], [0.11, "fire"], [0.22, "fire"]]},
		"reload": {"keys": [[0.0, AIM_P, "r"], [0.18, _mix(AIM_P, {"sh_n": 40.0, "el_n": 70.0, "head": 18.0, "sh_f": 10.0, "el_f": 20.0}), "a"],
			[0.42, _mix(AIM_P, {"sh_n": 40.0, "el_n": 70.0, "head": 20.0, "sh_f": -10.0, "el_f": 30.0}), "r"], [0.62, _mix(AIM_P, {"sh_n": 44.0, "el_n": 66.0, "head": 18.0, "sh_f": 34.0, "el_f": 58.0}), "s"],
			[0.7, _mix(AIM_P, {"sh_n": 46.0, "el_n": 62.0, "head": 16.0, "sh_f": 36.0, "el_f": 54.0}), "s"], [0.95, AIM_P, "r"]], "ev": [[0.66, "click"]]},
		"swing": {"keys": [[0.0, g, "r"],
			[0.2, _mix(g, {"sh_n": 165.0, "el_n": 35.0, "wr": 110.0, "lean": -6.0, "head": -8.0, "hip_n": 12.0, "kn_n": 22.0, "hip_f": -20.0, "kn_f": 34.0, "sh_f": 20.0}), "a"],
			[0.29, _mix(g, {"sh_n": 40.0, "el_n": 8.0, "wr": 70.0, "lean": 24.0, "x": 0.06, "hip_n": 36.0, "kn_n": 42.0, "hip_f": -24.0, "kn_f": 12.0, "sh_f": -20.0}), "s"],
			[0.38, _mix(g, {"sh_n": 8.0, "el_n": 4.0, "wr": 55.0, "lean": 28.0, "x": 0.07, "hip_n": 36.0, "kn_n": 46.0, "hip_f": -24.0, "kn_f": 12.0, "sh_f": -24.0}), "s"],
			[0.56, _mix(g, {"sh_n": 100.0, "el_n": 95.0, "wr": 100.0, "lean": 12.0, "x": 0.06, "head": -4.0}), "a"],
			[0.66, _mix(g, {"sh_n": 72.0, "el_n": -10.0, "wr": 85.0, "lean": 20.0, "x": 0.1, "hip_n": 34.0, "kn_n": 40.0}), "s"],
			[0.76, _mix(g, {"sh_n": 52.0, "el_n": -6.0, "wr": 80.0, "lean": 22.0, "x": 0.1}), "s"],
			[1.08, g, "r"]], "ev": [[0.28, "hit"], [0.64, "hit"]]},
		"punch": {"keys": [[0.0, FISTS, "r"],
			[0.08, _mix(FISTS, {"sh_f": 20.0, "el_f": 125.0, "lean": 6.0}), "a"],
			[0.13, _mix(FISTS, {"sh_f": 86.0, "el_f": 4.0, "lean": 14.0, "x": 0.015}), "s"],
			[0.24, FISTS, "r"],
			[0.32, _mix(FISTS, {"sh_n": 10.0, "el_n": 125.0, "lean": 4.0, "hip_f": -20.0}), "a"],
			[0.4, _mix(FISTS, {"sh_n": 90.0, "el_n": 0.0, "lean": 22.0, "x": 0.04, "hip_n": 26.0, "kn_n": 34.0, "hip_f": -22.0, "kn_f": 16.0}), "s"],
			[0.6, FISTS, "r"]], "ev": [[0.12, "hit"], [0.39, "hit"]]},
		"kick": {"keys": [[0.0, FISTS, "r"], [0.14, _mix(FISTS, {"hip_n": 70.0, "kn_n": 110.0, "lean": -10.0}), "a"],
			[0.22, _mix(FISTS, {"hip_n": 85.0, "kn_n": 6.0, "ank_n": 70.0, "lean": -18.0, "x": 0.02}), "s"], [0.34, _mix(FISTS, {"hip_n": 60.0, "kn_n": 90.0, "lean": -8.0}), "r"], [0.55, FISTS, "r"]], "ev": [[0.21, "hit"]]},
		"block": {"loop": true, "keys": [[0.0, {"lean": -4.0, "head": -12.0, "sh_n": 62.0, "el_n": 118.0, "sh_f": 74.0, "el_f": 108.0, "hip_n": 16.0, "kn_n": 30.0, "hip_f": -18.0, "kn_f": 26.0, "wr": 120.0}, "r"],
			[0.8, {"lean": -3.0, "head": -10.0, "sh_n": 60.0, "el_n": 116.0, "sh_f": 72.0, "el_f": 110.0, "hip_n": 16.0, "kn_n": 32.0, "hip_f": -18.0, "kn_f": 28.0, "wr": 120.0}, "r"],
			[1.6, {"lean": -4.0, "head": -12.0, "sh_n": 62.0, "el_n": 118.0, "sh_f": 74.0, "el_f": 108.0, "hip_n": 16.0, "kn_n": 30.0, "hip_f": -18.0, "kn_f": 26.0, "wr": 120.0}, "r"]]},
		"flinch": {"keys": [[0.0, {}, "s"], [0.06, {"lean": -16.0, "head": -22.0, "sh_n": -20.0, "el_n": 40.0, "sh_f": 40.0, "el_f": 30.0, "x": -0.025, "hip_f": -10.0, "kn_n": 14.0}, "s"],
			[0.18, {"lean": -8.0, "head": -10.0, "sh_n": 0.0, "el_n": 20.0, "sh_f": 20.0, "el_f": 20.0, "x": -0.03}, "r"], [0.4, {"x": -0.03}, "r"]]},
		# where a blow lands decides the reaction (Sifu, Arkham): the head snaps, the body folds, the legs go
		"hit_head": {"keys": [[0.0, {}, "s"], [0.05, {"head": -36.0, "lean": -12.0, "sh_n": -14.0, "el_n": 50.0, "sh_f": 34.0, "el_f": 40.0, "kn_n": 10.0, "x": -0.02}, "s"],
			[0.15, {"head": -16.0, "lean": -7.0, "sh_n": 4.0, "el_n": 30.0, "sh_f": 20.0, "x": -0.035}, "r"], [0.36, {"x": -0.035}, "r"]]},
		"hit_body": {"keys": [[0.0, {}, "s"], [0.06, {"lean": 26.0, "head": 16.0, "sh_n": 24.0, "el_n": 120.0, "sh_f": 34.0, "el_f": 118.0, "hip_n": 22.0, "kn_n": 34.0, "hip_f": 12.0, "kn_f": 28.0, "x": -0.03}, "s"],
			[0.22, {"lean": 14.0, "head": 8.0, "sh_n": 14.0, "el_n": 90.0, "sh_f": 24.0, "el_f": 90.0, "kn_n": 20.0, "kn_f": 18.0, "x": -0.045}, "r"], [0.46, {"x": -0.045}, "r"]]},
		"hit_fold": {"keys": [[0.0, {}, "s"], [0.07, {"lean": 38.0, "head": 22.0, "sh_n": 30.0, "el_n": 130.0, "sh_f": 40.0, "el_f": 128.0, "hip_n": 34.0, "kn_n": 52.0, "hip_f": 20.0, "kn_f": 44.0, "x": -0.05}, "s"],
			[0.3, {"lean": 30.0, "head": 14.0, "el_n": 120.0, "el_f": 118.0, "hip_n": -10.0, "kn_n": 40.0, "hip_f": 30.0, "kn_f": 40.0, "x": -0.12}, "r"],
			[0.55, {"lean": 12.0, "head": 4.0, "el_n": 70.0, "el_f": 70.0, "hip_n": 14.0, "kn_n": 30.0, "hip_f": -12.0, "kn_f": 24.0, "x": -0.15}, "r"], [0.85, {"x": -0.15}, "r"]]},
		"stagger": {"keys": [[0.0, {}, "s"], [0.07, {"lean": -22.0, "head": -20.0, "sh_n": -30.0, "sh_f": 50.0, "el_f": 30.0, "x": -0.04}, "s"],
			[0.3, {"lean": -12.0, "x": -0.12, "hip_n": -18.0, "kn_n": 26.0, "hip_f": 14.0, "kn_f": 10.0, "sh_n": -10.0, "sh_f": 30.0}, "r"],
			[0.55, {"lean": 4.0, "x": -0.17, "hip_n": 10.0, "kn_n": 30.0, "hip_f": -16.0, "kn_f": 30.0}, "r"], [0.85, {"x": -0.17}, "r"]]},
		"knockdown": {"keys": [[0.0, {}, "s"], [0.08, {"lean": -24.0, "head": -26.0, "sh_n": -40.0, "sh_f": 60.0, "x": -0.03}, "s"],
			[0.26, {"rot": 30.0, "lean": -10.0, "kn_n": 60.0, "hip_n": 40.0, "kn_f": 50.0, "hip_f": 30.0, "sh_n": -60.0, "sh_f": 80.0, "x": -0.08}, "s"],
			[0.46, {"rot": 88.0, "lean": 0.0, "head": -10.0, "hip_n": 30.0, "kn_n": 40.0, "hip_f": 10.0, "kn_f": 20.0, "sh_n": 150.0, "el_n": 20.0, "sh_f": 120.0, "x": -0.16}, "s"],
			[0.56, {"rot": 93.0, "head": -20.0, "hip_n": 34.0, "kn_n": 44.0, "hip_f": 14.0, "kn_f": 24.0, "sh_n": 160.0, "sh_f": 128.0, "x": -0.17}, "r"],
			[0.8, {"rot": 90.0, "head": -12.0, "hip_n": 24.0, "kn_n": 30.0, "hip_f": 8.0, "kn_f": 14.0, "sh_n": 150.0, "el_n": 10.0, "sh_f": 120.0, "x": -0.17}, "r"]], "ev": [[0.47, "thud"]]},
		"out": {"loop": true, "keys": [[0.0, {"rot": 90.0, "head": -12.0, "hip_n": 24.0, "kn_n": 30.0, "hip_f": 8.0, "kn_f": 14.0, "sh_n": 150.0, "el_n": 10.0, "sh_f": 120.0}, "r"],
			[1.5, {"rot": 90.0, "lean": 2.0, "head": -13.0, "hip_n": 24.0, "kn_n": 30.0, "hip_f": 8.0, "kn_f": 14.0, "sh_n": 152.0, "el_n": 12.0, "sh_f": 121.0}, "r"],
			[3.0, {"rot": 90.0, "head": -12.0, "hip_n": 24.0, "kn_n": 30.0, "hip_f": 8.0, "kn_f": 14.0, "sh_n": 150.0, "el_n": 10.0, "sh_f": 120.0}, "r"]]},
		"getup": {"keys": [[0.0, {"rot": 90.0, "head": -12.0, "hip_n": 24.0, "kn_n": 30.0, "hip_f": 8.0, "kn_f": 14.0, "sh_n": 150.0, "el_n": 10.0, "sh_f": 120.0}, "r"],
			[0.35, {"rot": 70.0, "head": 20.0, "lean": 40.0, "hip_n": 80.0, "kn_n": 110.0, "hip_f": 60.0, "kn_f": 100.0, "sh_n": -40.0, "el_n": 10.0, "sh_f": -30.0}, "a"],
			[0.7, {"rot": 15.0, "lean": 30.0, "head": 10.0, "hip_n": 70.0, "kn_n": 120.0, "hip_f": -20.0, "kn_f": 90.0, "sh_n": 40.0, "el_n": 30.0, "sh_f": 10.0}, "a"],
			[1.0, GUARD, "r"], [1.2, GUARD, "r"]]},
		"die": {"keys": [[0.0, {}, "s"], [0.1, {"lean": -18.0, "head": -30.0, "sh_n": -30.0, "sh_f": 40.0}, "s"],
			[0.35, {"lean": 30.0, "head": 20.0, "hip_n": 40.0, "kn_n": 80.0, "hip_f": 30.0, "kn_f": 75.0, "sh_n": 10.0, "sh_f": 0.0, "x": 0.02}, "s"],
			[0.62, {"rot": -70.0, "lean": 10.0, "head": 10.0, "hip_n": 10.0, "kn_n": 30.0, "hip_f": 0.0, "kn_f": 20.0, "sh_n": 60.0, "sh_f": 40.0, "x": 0.06}, "s"],
			[0.74, {"rot": -93.0, "head": 0.0, "hip_n": 4.0, "kn_n": 10.0, "kn_f": 8.0, "sh_n": 160.0, "el_n": 10.0, "sh_f": 140.0, "x": 0.08}, "r"],
			[0.9, {"rot": -90.0, "head": 4.0, "hip_n": 4.0, "kn_n": 8.0, "kn_f": 6.0, "sh_n": 165.0, "el_n": 6.0, "sh_f": 145.0, "x": 0.08}, "r"]], "ev": [[0.75, "thud"]]},
		"throw": {"keys": [[0.0, g, "r"], [0.25, _mix(g, {"sh_n": -60.0, "el_n": 70.0, "wr": 0.0, "lean": -8.0, "sh_f": 70.0, "el_f": 10.0, "hip_n": 10.0, "hip_f": -24.0, "kn_f": 30.0}), "a"],
			[0.36, _mix(g, {"sh_n": 135.0, "el_n": 10.0, "lean": 22.0, "sh_f": -20.0, "el_f": 20.0, "hip_n": 30.0, "kn_n": 40.0, "hip_f": -20.0, "kn_f": 10.0, "x": 0.03}), "s"],
			[0.5, _mix(g, {"sh_n": 40.0, "el_n": 10.0, "lean": 24.0, "x": 0.03}), "s"], [0.85, g, "r"]], "ev": [[0.34, "throw"]]},
	}
	var more := _moves()
	for k in more:
		CLIPS[k] = more[k]
	# a blocked blow: forearms knocked back into the face, a half step back, guard comes up again
	var bp: Dictionary = CLIPS["block"]["keys"][0][1]
	CLIPS["parry"] = {"keys": [[0.0, bp, "s"], [0.05, _mix(bp, {"lean": -12.0, "head": -18.0, "sh_n": 52.0, "el_n": 132.0, "sh_f": 64.0, "el_f": 124.0, "kn_n": 38.0, "x": -0.02}), "s"],
		[0.32, _mix(bp, {"x": -0.025}), "r"]], "ev": [[0.0, "parry"]]}
	# surrender (Black Flag): down on one knee, hands up, a small tremble
	var sur := {"lean": -4.0, "head": 6.0, "sh_n": 168.0, "el_n": 24.0, "sh_f": 160.0, "el_f": 30.0, "wr": 0.0,
		"hip_n": 70.0, "kn_n": 110.0, "ank_n": 0.0, "hip_f": -5.0, "kn_f": 100.0, "ank_f": -60.0}
	CLIPS["surrender"] = {"loop": true, "keys": [[0.0, sur, "r"], [0.18, _mix(sur, {"sh_n": 171.0, "sh_f": 157.0, "head": 8.0}), "r"],
		[0.36, _mix(sur, {"sh_n": 166.0, "sh_f": 162.0}), "r"], [0.54, sur, "r"]]}
	_load_mocap()
	_mix_in()
	# kneeling to shoot (a guarding gunner makes a smaller target): the same arms on the weld kneel
	var kneel := {"hip_n": 70.0, "kn_n": 110.0, "ank_n": 0.0, "hip_f": -5.0, "kn_f": 100.0, "ank_f": -60.0}
	for k in ["aim", "shoot", "aim_rifle", "burst"]:
		var c: Dictionary = CLIPS[k].duplicate(true)
		for key in c["keys"]:
			key[1] = _mix(key[1], kneel)
		CLIPS[k + "_kneel"] = c
	return CLIPS

## Hand-to-hand and sword moves, keyed from docs/combat-animation-research.md (sections 2
## and 3): anticipation you can read, a fast active part, follow-through, and the off hand
## back to guard. "pow": 1 light, 2 medium, 3 heavy (sets hit-stop, shake and knock-back).
## Near limbs = lead (towards the camera), far limbs = rear.
static func _moves() -> Dictionary:
	var F := FISTS
	var B := GUARD
	return {
		"fists": {"loop": true, "keys": [[0.0, F, "r"], [0.55, _mix(F, {"kn_n": 28.0, "kn_f": 28.0, "lean": 7.0, "sh_n": 47.0}), "r"], [1.1, F, "r"]]},
		"jab": {"pow": 1, "keys": [[0.0, F, "r"], [0.05, _mix(F, {"lean": 3.0, "sh_n": 40.0}), "a"], [0.1, _mix(F, {"sh_n": 88.0, "el_n": 5.0, "lean": 10.0, "x": 0.01}), "s"], [0.26, F, "r"]], "ev": [[0.1, "hit"]]},
		"cross": {"pow": 2, "keys": [[0.0, F, "r"], [0.08, _mix(F, {"kn_f": 30.0, "lean": -3.0}), "a"],
			[0.15, _mix(F, {"ank_f": -28.0, "hip_f": -2.0, "kn_f": 10.0, "lean": 16.0, "sh_f": 90.0, "el_f": 0.0, "arm_f_front": 1.0, "sh_n": 40.0, "el_n": 125.0, "x": 0.025}), "s"],
			[0.22, _mix(F, {"ank_f": -24.0, "lean": 14.0, "sh_f": 86.0, "el_f": 4.0, "arm_f_front": 1.0, "x": 0.025}), "s"], [0.42, F, "r"]], "ev": [[0.15, "hit"]]},
		"hook": {"pow": 2, "keys": [[0.0, F, "r"], [0.09, _mix(F, {"lean": -5.0, "sh_n": 62.0, "el_n": 92.0, "kn_n": 28.0}), "a"],
			[0.16, _mix(F, {"sh_n": 86.0, "el_n": 90.0, "lean": 12.0, "ank_n": -10.0, "x": 0.015}), "s"], [0.23, _mix(F, {"sh_n": 98.0, "el_n": 96.0, "lean": 14.0, "x": 0.015}), "s"], [0.44, F, "r"]], "ev": [[0.16, "hit"]]},
		"uppercut": {"pow": 3, "keys": [[0.0, F, "r"], [0.14, _mix(F, {"kn_n": 38.0, "kn_f": 38.0, "hip_n": 26.0, "lean": 16.0, "sh_f": -10.0, "el_f": 92.0}), "a"],
			[0.22, _mix(F, {"kn_n": 8.0, "kn_f": 8.0, "ank_n": -14.0, "ank_f": -26.0, "sh_f": 58.0, "el_f": 70.0, "arm_f_front": 1.0, "lean": -6.0, "x": 0.02, "y": -0.012}), "s"],
			[0.27, _mix(F, {"sh_f": 66.0, "el_f": 66.0, "arm_f_front": 1.0, "lean": -8.0, "x": 0.02, "y": -0.012}), "s"], [0.58, F, "r"]], "ev": [[0.22, "hit"]]},
		"elbow": {"pow": 2, "keys": [[0.0, F, "r"], [0.07, _mix(F, {"lean": -5.0}), "a"], [0.13, _mix(F, {"sh_n": 90.0, "el_n": 150.0, "lean": 16.0, "x": 0.02}), "s"], [0.34, F, "r"]], "ev": [[0.13, "hit"]]},
		"knee": {"pow": 2, "keys": [[0.0, F, "r"], [0.1, _mix(F, {"sh_n": 72.0, "el_n": 60.0, "sh_f": 72.0, "el_f": 60.0, "lean": 6.0}), "a"],
			[0.2, _mix(F, {"hip_f": 92.0, "kn_f": 122.0, "leg_f_front": 1.0, "ank_n": -12.0, "lean": -10.0, "sh_n": 45.0, "el_n": 40.0, "sh_f": 45.0, "el_f": 40.0, "x": 0.02}), "s"],
			[0.3, _mix(F, {"hip_f": 70.0, "kn_f": 110.0, "leg_f_front": 1.0, "lean": -4.0}), "r"], [0.5, F, "r"]], "ev": [[0.2, "hit"]]},
		"teep": {"pow": 2, "keys": [[0.0, F, "r"], [0.15, _mix(F, {"hip_f": 85.0, "kn_f": 100.0, "leg_f_front": 1.0, "lean": -8.0}), "a"],
			[0.22, _mix(F, {"hip_f": 88.0, "kn_f": 14.0, "ank_f": 22.0, "leg_f_front": 1.0, "lean": -18.0, "x": 0.01}), "s"],
			[0.32, _mix(F, {"hip_f": 80.0, "kn_f": 100.0, "leg_f_front": 1.0, "lean": -8.0}), "r"], [0.52, F, "r"]], "ev": [[0.22, "hit"]]},
		# the roundhouse: shift, chamber, turn over, extend (head goes the other way), recoil, land
		"roundhouse": {"pow": 3, "keys": [[0.0, F, "r"],
			[0.07, _mix(F, {"hip_f": -25.0, "kn_f": 30.0, "ank_f": -22.0, "kn_n": 26.0, "lean": 10.0, "sh_f": 5.0}), "a"],
			[0.14, _mix(F, {"hip_f": 75.0, "kn_f": 125.0, "leg_f_front": 1.0, "lean": -15.0, "sh_f": -40.0, "el_f": 40.0, "sh_n": 52.0, "el_n": 110.0, "ank_n": -14.0}), "a"],
			[0.19, _mix(F, {"hip_f": 95.0, "kn_f": 100.0, "leg_f_front": 1.0, "lean": -30.0, "sh_f": -60.0, "el_f": 20.0, "ank_n": -18.0}), "s"],
			[0.25, _mix(F, {"hip_f": 102.0, "kn_f": 8.0, "ank_f": -40.0, "leg_f_front": 1.0, "lean": -42.0, "sh_f": -72.0, "el_f": 5.0, "kn_n": 15.0, "ank_n": -18.0, "head": 12.0}), "s"],
			[0.31, _mix(F, {"hip_f": 98.0, "kn_f": 14.0, "ank_f": -36.0, "leg_f_front": 1.0, "lean": -40.0, "sh_f": -70.0, "kn_n": 15.0, "head": 10.0}), "s"],
			[0.4, _mix(F, {"hip_f": 80.0, "kn_f": 118.0, "leg_f_front": 1.0, "lean": -20.0, "sh_f": -30.0}), "r"],
			[0.62, F, "r"]], "ev": [[0.25, "hit"]]},
		# spinning back kick: step across, turn (facing flips on a fast frame), heel thrust back
		"spin_kick": {"pow": 3, "keys": [[0.0, F, "r"],
			[0.1, _mix(F, {"hip_n": -10.0, "hip_f": 12.0, "lean": -6.0, "head": 8.0}), "a"],
			[0.17, _mix(F, {"hip_f": 60.0, "kn_f": 120.0, "lean": 8.0, "flip": 1.0, "head": -25.0, "sh_n": 20.0, "sh_f": 30.0}), "s"],
			[0.25, _mix(F, {"hip_f": -85.0, "kn_f": 6.0, "ank_f": 12.0, "lean": 50.0, "flip": 1.0, "head": -30.0, "sh_n": 10.0, "sh_f": 40.0, "x": 0.03}), "s"],
			[0.33, _mix(F, {"hip_f": -80.0, "kn_f": 10.0, "lean": 46.0, "flip": 1.0, "head": -28.0, "x": 0.03}), "s"],
			[0.45, _mix(F, {"hip_f": 40.0, "kn_f": 110.0, "lean": 10.0, "flip": 1.0, "x": 0.03}), "r"],
			[0.55, _mix(F, {"flip": 0.0, "x": 0.03}), "r"], [0.72, _mix(F, {"x": 0.03}), "r"]], "ev": [[0.25, "hit"]]},
		"sweep": {"pow": 2, "keys": [[0.0, F, "r"], [0.14, _mix(F, {"hip_n": 70.0, "kn_n": 125.0, "lean": 30.0, "hip_f": -60.0, "kn_f": 8.0, "sh_n": 60.0, "sh_f": 50.0}), "a"],
			[0.24, _mix(F, {"hip_n": 72.0, "kn_n": 128.0, "lean": 32.0, "hip_f": 80.0, "kn_f": 6.0, "ank_f": 15.0, "leg_f_front": 1.0, "sh_n": 70.0, "sh_f": 40.0}), "s"],
			[0.36, _mix(F, {"hip_n": 60.0, "kn_n": 110.0, "lean": 26.0, "hip_f": 40.0, "kn_f": 60.0, "leg_f_front": 1.0}), "r"], [0.7, F, "r"]], "ev": [[0.22, "hit"]]},
		# --- work: consoles, repairs, fire-fighting (crew look busy, not frozen) ---
		"console": {"loop": true, "keys": [[0.0, {"lean": 8.0, "head": 6.0, "sh_n": 34.0, "el_n": 62.0, "sh_f": 30.0, "el_f": 66.0}, "r"],
			[0.25, {"lean": 8.0, "head": 6.0, "sh_n": 37.0, "el_n": 58.0, "sh_f": 29.0, "el_f": 68.0}, "r"],
			[0.5, {"lean": 8.5, "head": 5.0, "sh_n": 33.0, "el_n": 64.0, "sh_f": 33.0, "el_f": 62.0}, "r"],
			[0.75, {"lean": 8.0, "head": 7.0, "sh_n": 35.0, "el_n": 60.0, "sh_f": 30.0, "el_f": 66.0}, "r"],
			[1.0, {"lean": 8.0, "head": 6.0, "sh_n": 34.0, "el_n": 62.0, "sh_f": 30.0, "el_f": 66.0}, "r"]]},
		"weld": {"loop": true, "keys": [[0.0, {"lean": 20.0, "head": 10.0, "hip_n": 70.0, "kn_n": 110.0, "ank_n": 0.0, "hip_f": -5.0, "kn_f": 100.0, "ank_f": -60.0, "sh_n": 62.0, "el_n": 30.0, "sh_f": 40.0, "el_f": 50.0}, "r"],
			[0.4, {"lean": 22.0, "head": 12.0, "hip_n": 70.0, "kn_n": 110.0, "ank_n": 0.0, "hip_f": -5.0, "kn_f": 100.0, "ank_f": -60.0, "sh_n": 66.0, "el_n": 26.0, "sh_f": 42.0, "el_f": 48.0}, "r"],
			[0.8, {"lean": 20.0, "head": 10.0, "hip_n": 70.0, "kn_n": 110.0, "ank_n": 0.0, "hip_f": -5.0, "kn_f": 100.0, "ank_f": -60.0, "sh_n": 62.0, "el_n": 30.0, "sh_f": 40.0, "el_f": 50.0}, "r"]]},
		"spray": {"loop": true, "keys": [[0.0, {"lean": 4.0, "sh_n": 70.0, "el_n": 10.0, "sh_f": 60.0, "el_f": 30.0, "hip_n": 16.0, "kn_n": 18.0, "hip_f": -12.0, "kn_f": 14.0}, "r"],
			[0.5, {"lean": 6.0, "sh_n": 58.0, "el_n": 14.0, "sh_f": 52.0, "el_f": 34.0, "hip_n": 16.0, "kn_n": 18.0, "hip_f": -12.0, "kn_f": 14.0}, "r"],
			[1.0, {"lean": 4.0, "sh_n": 70.0, "el_n": 10.0, "sh_f": 60.0, "el_f": 30.0, "hip_n": 16.0, "kn_n": 18.0, "hip_f": -12.0, "kn_f": 14.0}, "r"]]},
		# --- race signature moves (so races do not just differ in speed) ---
		# Vaurak: spin and whip the tail across (the body turns away for a moment)
		"tail_whip": {"pow": 3, "keys": [[0.0, F, "r"], [0.16, _mix(F, {"lean": 12.0, "tail": -40.0, "kn_n": 34.0, "kn_f": 34.0}), "a"],
			[0.24, _mix(F, {"lean": 28.0, "flip": 1.0, "tail": 60.0, "sh_n": 60.0, "sh_f": 70.0, "hip_f": 20.0}), "s"],
			[0.32, _mix(F, {"lean": 30.0, "flip": 1.0, "tail": 85.0, "sh_n": 70.0, "sh_f": 75.0}), "s"],
			[0.46, _mix(F, {"lean": 10.0, "flip": 0.0, "tail": 10.0}), "r"], [0.7, F, "r"]], "ev": [[0.3, "hit"]]},
		# Krellid: four fast strikes, alternating hands, no wind-up to speak of
		"flurry": {"pow": 1, "keys": [[0.0, F, "r"],
			[0.05, _mix(F, {"sh_n": 85.0, "el_n": 10.0, "lean": 12.0}), "s"], [0.1, F, "r"],
			[0.15, _mix(F, {"sh_f": 85.0, "el_f": 10.0, "arm_f_front": 1.0, "lean": 14.0}), "s"], [0.2, F, "r"],
			[0.25, _mix(F, {"sh_n": 70.0, "el_n": 40.0, "lean": 12.0}), "s"], [0.3, F, "r"],
			[0.35, _mix(F, {"sh_f": 95.0, "el_f": 0.0, "arm_f_front": 1.0, "lean": 18.0, "x": 0.02}), "s"], [0.55, F, "r"]],
			"ev": [[0.05, "hit"], [0.15, "hit"], [0.25, "hit"], [0.35, "hit"]]},
		# Aethel: fade, blink forward, strike, fade back (the body turns to light for a moment)
		"blink_strike": {"pow": 2, "keys": [[0.0, F, "r"], [0.12, _mix(F, {"fade": 0.9, "lean": 4.0}), "a"],
			[0.2, _mix(F, {"fade": 0.9, "x": 0.25, "sh_n": 90.0, "el_n": 0.0, "lean": 16.0}), "s"],
			[0.26, _mix(F, {"fade": 0.0, "x": 0.25, "sh_n": 92.0, "el_n": 0.0, "lean": 18.0}), "s"],
			[0.46, _mix(F, {"fade": 0.85, "x": 0.25}), "r"], [0.56, _mix(F, {"fade": 0.85, "x": 0.0}), "r"], [0.7, _mix(F, {"fade": 0.0}), "r"]], "ev": [[0.26, "hit"]]},
		# Sylvari: a long whip of the arm in a wide arc, like a branch in the wind
		"lash": {"pow": 2, "keys": [[0.0, F, "r"], [0.18, _mix(F, {"sh_n": -60.0, "el_n": 30.0, "lean": -10.0, "head": 6.0}), "a"],
			[0.27, _mix(F, {"sh_n": 60.0, "el_n": 10.0, "lean": 14.0}), "s"], [0.33, _mix(F, {"sh_n": 115.0, "el_n": -10.0, "lean": 18.0, "x": 0.02}), "s"],
			[0.6, _mix(F, {"sh_n": 80.0, "el_n": 40.0, "lean": 8.0}), "r"], [0.85, F, "r"]], "ev": [[0.29, "hit"]]},
		# Oort: both arms up, a slow wobbling double slam
		"slam": {"pow": 3, "keys": [[0.0, F, "r"], [0.3, _mix(F, {"sh_n": 175.0, "el_n": 30.0, "sh_f": 170.0, "el_f": 30.0, "lean": -12.0, "kn_n": 10.0, "kn_f": 10.0, "y": -0.01}), "a"],
			[0.42, _mix(F, {"sh_n": 175.0, "el_n": 35.0, "sh_f": 172.0, "el_f": 35.0, "lean": -14.0}), "a"],
			[0.5, _mix(F, {"sh_n": 70.0, "el_n": 0.0, "sh_f": 65.0, "el_f": 0.0, "lean": 30.0, "kn_n": 40.0, "kn_f": 40.0, "x": 0.03}), "s"],
			[0.7, _mix(F, {"sh_n": 60.0, "el_n": 0.0, "sh_f": 55.0, "el_f": 0.0, "lean": 32.0, "kn_n": 44.0, "kn_f": 44.0, "x": 0.03}), "r"], [1.05, F, "r"]], "ev": [[0.5, "hit"]]},
		# --- sword strokes (near hand) ---
		"slash_down": {"pow": 1, "keys": [[0.0, B, "r"], [0.13, _mix(B, {"sh_n": 150.0, "el_n": 90.0, "wr": 70.0, "lean": -5.0, "head": -6.0}), "a"],
			[0.19, _mix(B, {"sh_n": 85.0, "el_n": 30.0, "wr": 45.0, "lean": 12.0, "x": 0.02}), "s"], [0.25, _mix(B, {"sh_n": 18.0, "el_n": 10.0, "wr": 30.0, "lean": 20.0, "kn_n": 46.0, "x": 0.03}), "s"],
			[0.5, B, "r"]], "ev": [[0.19, "hit"]]},
		"slash_back": {"pow": 2, "keys": [[0.0, _mix(B, {"sh_n": 30.0, "el_n": 20.0, "wr": 40.0, "lean": 16.0}), "r"],
			[0.1, _mix(B, {"sh_n": 40.0, "el_n": 115.0, "wr": 160.0, "lean": 14.0, "arm_f_front": 0.0}), "a"],
			[0.17, _mix(B, {"sh_n": 92.0, "el_n": 12.0, "wr": 95.0, "lean": 2.0, "x": 0.02}), "s"], [0.23, _mix(B, {"sh_n": 112.0, "el_n": 0.0, "wr": 70.0, "lean": -6.0, "x": 0.025}), "s"],
			[0.5, B, "r"]], "ev": [[0.17, "hit"]]},
		"slash_rise": {"pow": 2, "keys": [[0.0, B, "r"], [0.13, _mix(B, {"sh_n": 8.0, "el_n": 15.0, "wr": 150.0, "lean": 16.0, "kn_n": 46.0, "kn_f": 40.0}), "a"],
			[0.2, _mix(B, {"sh_n": 98.0, "el_n": 10.0, "wr": 95.0, "lean": 0.0, "x": 0.015}), "s"], [0.27, _mix(B, {"sh_n": 150.0, "el_n": 20.0, "wr": 80.0, "lean": -10.0, "ank_n": -14.0, "ank_f": -20.0, "y": -0.01, "x": 0.02}), "s"],
			[0.55, B, "r"]], "ev": [[0.2, "hit"]]},
		"chop": {"pow": 3, "keys": [[0.0, B, "r"], [0.2, _mix(B, {"sh_n": 172.0, "el_n": 118.0, "wr": 100.0, "lean": -10.0, "head": -8.0}), "a"], [0.32, _mix(B, {"sh_n": 176.0, "el_n": 122.0, "wr": 102.0, "lean": -12.0, "head": -8.0}), "a"],
			[0.38, _mix(B, {"sh_n": 95.0, "el_n": 25.0, "wr": 80.0, "lean": 15.0, "x": 0.04}), "s"],
			[0.44, _mix(B, {"sh_n": 45.0, "el_n": 0.0, "wr": 60.0, "lean": 30.0, "hip_n": 46.0, "kn_n": 62.0, "hip_f": -26.0, "kn_f": 6.0, "x": 0.07}), "s"],
			[0.6, _mix(B, {"sh_n": 44.0, "el_n": 0.0, "wr": 60.0, "lean": 30.0, "hip_n": 46.0, "kn_n": 62.0, "hip_f": -26.0, "kn_f": 6.0, "x": 0.07}), "r"], [0.9, _mix(B, {"x": 0.07}), "r"]], "ev": [[0.39, "hit"]]},
		"thrust": {"pow": 2, "keys": [[0.0, B, "r"], [0.15, _mix(B, {"sh_n": -20.0, "el_n": 110.0, "wr": 0.0, "lean": -3.0}), "a"],
			[0.21, _mix(B, {"sh_n": 90.0, "el_n": 0.0, "wr": 0.0, "lean": 20.0, "hip_n": 45.0, "kn_n": 70.0, "hip_f": -26.0, "kn_f": 0.0, "x": 0.1}), "s"],
			[0.33, _mix(B, {"sh_n": 88.0, "el_n": 2.0, "wr": 0.0, "lean": 18.0, "hip_n": 45.0, "kn_n": 70.0, "hip_f": -26.0, "kn_f": 2.0, "x": 0.1}), "r"], [0.6, _mix(B, {"x": 0.1}), "r"]], "ev": [[0.21, "hit"]]},
		"spin_slash": {"pow": 3, "keys": [[0.0, B, "r"], [0.12, _mix(B, {"lean": -20.0, "sh_n": 20.0, "el_n": 40.0, "wr": 140.0}), "a"],
			[0.18, _mix(B, {"lean": 0.0, "sh_n": 80.0, "el_n": 10.0, "wr": 100.0, "flip": 1.0, "x": 0.02}), "s"],
			[0.25, _mix(B, {"lean": 10.0, "sh_n": 95.0, "el_n": 5.0, "wr": 90.0, "flip": 0.0, "x": 0.04}), "s"], [0.31, _mix(B, {"lean": 12.0, "sh_n": 115.0, "el_n": 5.0, "wr": 80.0, "x": 0.045}), "s"],
			[0.6, _mix(B, {"x": 0.045}), "r"]], "ev": [[0.25, "hit"]]},
	}

## Combo strings from the research's combo grammar: alternate limbs and sides, escalate to
## a heavy finisher. Each race leans to its own strings.
const COMBOS := {
	"boxer": ["jab", "cross", "hook", "uppercut"],
	"kicker": ["jab", "cross", "roundhouse"],
	"spinner": ["teep", "roundhouse", "spin_kick"],
	"clinch": ["knee", "elbow", "uppercut"],
	"sword": ["mc_melee_combo"],                     # motion capture: three cuts in one flowing string
	"sword_heavy": ["mc_melee_heavy"],
	"sword_hand": ["slash_down", "slash_back", "chop"],
	"sword_rise": ["slash_rise", "slash_back", "thrust"],
	"sword_spin": ["slash_down", "spin_slash", "chop"],
	"vaurak": ["cross", "hook", "tail_whip"],
	"krellid": ["flurry", "knee", "flurry"],
	"aethel": ["jab", "blink_strike", "spin_kick"],
	"sylvari": ["lash", "teep", "lash"],
	"oort": ["jab", "slam"],
}

## CC0 motion capture (Quaternius UAL1/UAL2) turned into our pose keys by tools/anim/mocap_to_poses.py.
## Each becomes a clip "mc_<name>" with a key every frame (30 fps), so it can be shown beside the
## hand-made clip (AnimTest --mocap) or used in their place. Strikes get a "hit" at the moment the
## blow lands (a share of the clip), and a power for the hit-stop.
const MC_HIT := {"punch": [[0.33], 1], "punch_cross": [[0.35], 2], "hook": [[0.4], 2], "melee": [[0.42], 2],
	"melee_combo": [[0.2, 0.47, 0.75], 2], "melee_heavy": [[0.3, 0.7], 3], "throw": [[0.45], 1], "shoot": [[0.05], 1],
	"kick_front": [[0.5], 2], "lunge": [[0.2], 2]}

## The owner's mix (18 Dec): moves where the motion capture looked better replace the hand-made
## ones; the hand-made clip stays as "hm_<name>". Roundhouse, spinning kick, sweep, clinch, the race
## moves, walk and run, the falls, work, parry and surrender stay hand-made.
const MIX := {"fists": "mc_guard", "jab": "mc_punch", "cross": "mc_punch_cross", "hook": "mc_hook", "teep": "mc_kick_front",
	"slash_down": "mc_melee", "thrust": "mc_lunge", "stagger": "mc_stagger", "aim_rifle": "mc_rifle_aim", "burst": "mc_rifle_shoot"}
static func _mix_in() -> void:
	for k in MIX:
		var mc: String = MIX[k]
		if not CLIPS.has(mc) or not CLIPS.has(k):
			continue
		var hm: Dictionary = CLIPS[k]
		CLIPS["hm_" + k] = hm
		var c: Dictionary = CLIPS[mc].duplicate(true)
		if hm.has("pow") and not c.has("pow"):
			c["pow"] = hm["pow"]
		if k == "burst":                          # three rounds, as the fight rules expect
			c["ev"] = [[0.0, "fire"], [0.11, "fire"], [0.22, "fire"]]
		CLIPS[k] = c
static func _load_mocap() -> void:
	var path := "res://assets/anim/mocap_poses.json"
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(d) != TYPE_DICTIONARY:
		return
	for name in d["clips"]:
		var c: Dictionary = d["clips"][name]
		var frames: Array = c["frames"]
		if frames.is_empty():
			continue
		var fps: float = float(c["fps"])
		var keys: Array = []
		for i in frames.size():
			keys.append([i / fps, frames[i], "r"])
		var loop: bool = bool(c["loop"])
		if loop:
			keys.append([frames.size() / fps, frames[0], "r"])    # the loop closes on its first frame
		elif frames.size() == 1:
			keys.append([0.5, frames[0], "r"])                     # a held pose
		var clip := {"keys": keys, "loop": loop, "mocap": true}
		if MC_HIT.has(name):
			var length: float = float(keys.back()[0])
			var evs: Array = []
			if c.has("hits"):                        # the frames where the fist, foot or blade is furthest forward
				for ht in c["hits"]:
					evs.append([float(ht), "hit"])
			else:
				for share in MC_HIT[name][0]:
					evs.append([float(share) * length, "fire" if name == "shoot" else ("throw" if name == "throw" else "hit")])
			clip["ev"] = evs
			if name != "shoot" and name != "throw":
				clip["pow"] = MC_HIT[name][1]
		CLIPS["mc_" + name] = clip

static func _mix(a: Dictionary, b: Dictionary) -> Dictionary:
	var r := a.duplicate()
	for k in b:
		r[k] = b[k]
	return r

# --- one figure's animation state ---------------------------------------------------
var race := "human"
var prof: Dictionary
var clip := "idle"
var t := 0.0
var times: Array = []           # key times for this clip, stretched for this race
var evs: Array = []             # [time, name] stretched
var fired := {}                 # event index -> true once sent this play
var queue: Array = []           # [clip, ...] to play after a one-shot ends
var chain: Array = []           # combo: the next moves, each starting in the cancel window
## Where each move lands: "head", "body" or "legs".
const ZONE := {"jab": "head", "cross": "head", "hook": "head", "uppercut": "head", "elbow": "head", "roundhouse": "head",
	"spin_kick": "head", "chop": "head", "tail_whip": "head", "blink_strike": "head", "slash_rise": "head",
	"knee": "body", "teep": "body", "punch": "body", "kick": "body", "flurry": "body", "lash": "body", "slam": "body",
	"swing": "body", "slash_down": "body", "slash_back": "body", "thrust": "body", "spin_slash": "body", "sweep": "legs"}

## The reaction to a blow from `clip` with power `pw` (1 light, 2 heavy, 3 finisher); `last` is the combo's last hit.
static func react_for(clip_name: String, pw: int, last: bool) -> String:
	var z: String = ZONE.get(clip_name, "body")
	if z == "legs" or pw >= 3:
		return "knockdown"
	if pw == 1:
		return "hit_head" if z == "head" else "hit_body"
	if z == "body":
		return "hit_fold"
	return "stagger"

const UNARMED := ["jab", "cross", "hook", "uppercut", "elbow", "knee", "teep", "roundhouse", "spin_kick", "sweep", "punch", "kick",
	"tail_whip", "flurry", "blink_strike", "lash", "slam"]
var pose := {}                  # shown pose (after the spring)
var vel := {}                   # spring velocities
var move := 0.0                 # 0 standing, 1 walking, 2 running (eased)
var move_to := 0.0
var phase := 0.0                # step phase 0..1, driven by distance
var hold := 0.0                 # hit-stop: frozen for this long
var clock := 0.0
var sd := 0.0

func _init(race_name: String = "human", seed_in: float = 0.0) -> void:
	race = race_name if RACE.has(race_name) else "human"
	prof = RACE[race]
	sd = seed_in
	pose = NEUTRAL.duplicate()
	for k in NEUTRAL:
		vel[k] = 0.0
	play("idle")

## Start a clip now; then = clip to loop afterwards.
func play(name: String, then: String = "") -> void:
	var c: Dictionary = _clips().get(name, {})
	if c.is_empty():
		return
	clip = name
	t = 0.0
	fired = {}
	queue = [then] if then != "" else []
	times = []
	var tempo: float = prof["tempo"]
	var acc := 0.0
	var keys: Array = c["keys"]
	for i in keys.size():
		if i == 0:
			times.append(0.0)
			continue
		var dt: float = float(keys[i][0]) - float(keys[i - 1][0])
		var ph: String = keys[i][2]
		if ph == "a":
			dt *= float(prof["antic"])
		elif ph == "s":
			dt *= lerpf(1.0, 1.0 / tempo, 0.5)        # strikes stay fast for everyone
		else:
			dt /= tempo
		if bool(c.get("loop", false)):
			dt *= 1.0 + 0.06 * sin(sd * 7.0)          # each person breathes and sways at their own pace
		acc += dt
		times.append(acc)
	# loops start part-way through, different for each person, so a crowd is never in step
	if bool(c.get("loop", false)) and acc > 0.0:
		t = fposmod(sd * 0.37, acc)
	# events sit at the same place between their keys
	evs = []
	for e in c.get("ev", []):
		evs.append([_warp(float(e[0]), keys), e[1]])

## Play a combo: each move starts as soon as the last one has landed its blow
## (a short cancel window after the active part), so the string flows.
func play_chain(names: Array) -> void:
	if names.is_empty():
		return
	play(names[0])
	chain = names.slice(1)

func _warp(et: float, keys: Array) -> float:
	for i in range(1, keys.size()):
		var k0: float = keys[i - 1][0]
		var k1: float = keys[i][0]
		if et <= k1:
			var f := 0.0 if k1 <= k0 else (et - k0) / (k1 - k0)
			return lerpf(times[i - 1], times[i], f)
	return times[times.size() - 1]

func length() -> float:
	return times[times.size() - 1] if not times.is_empty() else 0.0

func busy() -> bool:
	var c: Dictionary = _clips()[clip]
	return not bool(c.get("loop", false)) and t < length()

## Hit-stop: freeze this figure for a moment when a blow lands.
func freeze(s: float) -> void:
	hold = maxf(hold, s)

## Advance by dt. moved = distance moved this frame in screen px (for steps);
## rig_cycle = the rig's step cycle in px. Returns the events that happened.
func step(dt: float, moved: float = 0.0, rig_cycle: float = 80.0, run_cycle: float = 160.0) -> Array:
	var out: Array = []
	clock += dt
	if hold > 0.0:
		hold -= dt
		return out
	t += dt
	var c: Dictionary = _clips()[clip]
	for i in evs.size():
		if not fired.has(i) and t >= float(evs[i][0]):
			fired[i] = true
			out.append(evs[i][1])
	if not chain.is_empty() and hold <= 0.0:
		var le: float = float(evs[evs.size() - 1][0]) if not evs.is_empty() else length() * 0.6
		if t >= le + 0.08 / float(prof["tempo"]):
			var nxt: String = chain.pop_front()
			var rest := chain.duplicate()
			play(nxt)
			chain = rest
			c = _clips()[clip]
	if not bool(c.get("loop", false)) and t >= length():
		if not queue.is_empty():
			play(queue.pop_front())
		elif clip in ["knockdown"]:
			play("out")
		elif clip in ["die"]:
			t = length()
		else:
			var nxt2 := "idle"
			if clip in UNARMED:
				nxt2 = "fists"
			elif clip.begins_with("slash") or clip in ["chop", "thrust", "spin_slash", "swing", "throw", "getup"]:
				nxt2 = "guard"
			elif clip in ["shoot", "reload"]:
				nxt2 = "aim"
			elif clip == "burst":
				nxt2 = "aim_rifle"
			play(nxt2)
	# walking and running: the step follows distance, so feet stay planted
	move = move_to if absf(move - move_to) < 0.02 else lerpf(move, move_to, 1.0 - exp(-dt * 8.0))
	if absf(moved) > 0.0:
		var cyc := rig_cycle * float(prof["stride"]) if move < 1.5 else run_cycle
		phase = fposmod(phase + absf(moved) / maxf(cyc, 1.0), 1.0)
	var target := _sample()
	if move > 0.02:
		target = _locomotion(target)
	target = _flavour(target)
	if not target.has("run_w"):
		target["run_w"] = 0.0
	# the spring: follow-through, overshoot and settling, different for each race
	var w: float = prof["w"]
	var z: float = prof["z"]
	# small steps keep the spring stable even after a long frame (loading, a hitch)
	var sdt := minf(dt, 0.1)
	var sub := maxi(2, int(ceil(sdt * w * 2.0)))
	var h := sdt / sub
	for _i in sub:
		for k in target:
			if k in ["x", "rot", "y", "run_w", "run_ph", "bob", "flip", "arm_f_front", "leg_f_front", "fade"] or (move > 0.3 and (k.begins_with("hip") or k.begins_with("kn") or k.begins_with("ank"))):
				pose[k] = target[k]           # positions and stepping legs: exact, so nothing slides
				vel[k] = 0.0
				continue
			var x: float = pose.get(k, 0.0)
			var v: float = vel.get(k, 0.0)
			var a: float = w * w * (float(target[k]) - x) - 2.0 * z * w * v
			v += a * h
			x += v * h
			if is_nan(x) or absf(x) > 1000.0:
				x = float(target[k])            # never let a bad frame throw the body apart
				v = 0.0
			vel[k] = v
			pose[k] = x
	return out

func _sample() -> Dictionary:
	var c: Dictionary = _clips()[clip]
	var keys: Array = c["keys"]
	var n := keys.size()
	var L := length()
	var tt := fposmod(t, L) if bool(c.get("loop", false)) and L > 0.0 else minf(t, L)
	var i := 1
	while i < n - 1 and tt > float(times[i]):
		i += 1
	var t0: float = times[i - 1]
	var t1: float = times[i]
	var f := 0.0 if t1 <= t0 else clampf((tt - t0) / (t1 - t0), 0.0, 1.0)
	var ph: String = keys[i][2]
	# strikes accelerate into the blow; everything else eases in and out
	f = f * f if ph == "s" else f * f * (3.0 - 2.0 * f)
	var p0 := _full(keys[maxi(i - 2, 0)][1])
	var p1 := _full(keys[i - 1][1])
	var p2 := _full(keys[i][1])
	var p3 := _full(keys[mini(i + 1, n - 1)][1])
	var out := {}
	for k in NEUTRAL:
		# Catmull-Rom through the keys: smooth curves, no corners, passes every key
		var a: float = p0[k]
		var b: float = p1[k]
		var cc: float = p2[k]
		var d: float = p3[k]
		out[k] = 0.5 * ((2.0 * b) + (-a + cc) * f + (2.0 * a - 5.0 * b + 4.0 * cc - d) * f * f + (-a + 3.0 * b - 3.0 * cc + d) * f * f * f)
	return out

func _full(p: Dictionary) -> Dictionary:
	var r := NEUTRAL.duplicate()
	var cr: float = prof["crouch"]
	var le: float = prof["lean"]
	for k in p:
		var v: float = p[k]
		if k.begins_with("kn") or k.begins_with("hip"):
			var dv := v - float(NEUTRAL[k])
			v = float(NEUTRAL[k]) + dv * (cr if absf(dv) < 45.0 else 1.0)    # stance depth only; kicks keep their reach
		elif k == "lean":
			v *= le
		r[k] = v
	return r

func _locomotion(p: Dictionary) -> Dictionary:
	var run := clampf(move - 1.0, 0.0, 1.0)
	var walk := clampf(move, 0.0, 1.0)
	var st: float = prof["stride"]
	var ar: float = prof["arms"]
	var q := p.duplicate()
	for s in [["n", 0.0], ["f", 0.5]]:
		var ph: float = phase + float(s[1])
		var wthigh := CutoutRig.thigh_deg(ph) * minf(st, 1.15)
		var wknee := CutoutRig.knee_deg(ph)
		var wank := CutoutRig.boot_world_deg(ph)
		var rl := run_leg(ph)
		var rthigh: float = rl[0]
		var rknee: float = float(rl[1]) * lerpf(0.85, 1.1, clampf(float(prof["arms"]), 0.0, 1.0))
		var rank: float = rl[2]
		var sid: String = s[0]
		q["hip_" + sid] = lerpf(float(p["hip_" + sid]), lerpf(wthigh, rthigh, run), walk)
		q["kn_" + sid] = lerpf(float(p["kn_" + sid]), lerpf(wknee, rknee, run), walk)
		q["ank_" + sid] = lerpf(float(p["ank_" + sid]), lerpf(wank, rank, run), walk)
	var sw := sin(TAU * phase)
	var rs := sin(TAU * (phase - 0.1))                 # running arms: near arm forward at the near push-off
	var upper_free: bool = clip in ["idle", "guard", "fists"]
	if upper_free:
		q["sh_n"] = lerpf(float(p["sh_n"]), lerpf(2.0 - 19.0 * sw * ar, 4.0 + 38.0 * rs * ar, run), walk)
		q["sh_f"] = lerpf(float(p["sh_f"]), lerpf(2.0 + 19.0 * sw * ar, 4.0 - 38.0 * rs * ar, run), walk)
		q["el_n"] = lerpf(float(p["el_n"]), lerpf(8.0, 88.0 + 5.0 * rs, run), walk)
		q["el_f"] = lerpf(float(p["el_f"]), lerpf(8.0, 88.0 - 5.0 * rs, run), walk)
	q["lean"] = float(p["lean"]) + walk * lerpf(4.0, 9.0 + 2.0 * sin(TAU * phase * 2.0), run) * float(prof["lean"])
	var b: float = prof["bounce"]
	q["run_w"] = run * walk
	q["run_ph"] = phase
	q["bob"] = b
	q["head"] = float(p["head"]) + walk * 1.5 * sin(TAU * phase * 2.0 + 0.5) * b
	return q

func _flavour(p: Dictionary) -> Dictionary:
	var q := p
	var lying: bool = absf(float(p["rot"])) > 45.0
	if float(prof["jitter"]) > 0.0 and not lying:
		var j: float = prof["jitter"]
		q["head"] = float(q["head"]) + j * 3.0 * sin(clock * 23.0 + sd) * maxf(0.0, sin(clock * 3.1 + sd))
		q["el_f"] = float(q["el_f"]) + j * 4.0 * sin(clock * 19.0 + sd * 2.0) * maxf(0.0, sin(clock * 2.3))
	if float(prof["float"]) > 0.0 and not lying:
		var f: float = prof["float"]
		q["y"] = float(q["y"]) - f * (0.025 + 0.008 * sin(clock * 2.2 + sd))
		q["ank_n"] = float(q["ank_n"]) + 18.0 * f * (1.0 - clampf(move, 0.0, 1.0))
		q["ank_f"] = float(q["ank_f"]) + 22.0 * f * (1.0 - clampf(move, 0.0, 1.0))
	if float(prof["wobble"]) > 0.0 and not lying:
		var wb: float = prof["wobble"]
		q["lean"] = float(q["lean"]) + wb * 3.5 * sin(clock * 2.6 + sd)
		q["sh_f"] = float(q["sh_f"]) + wb * 6.0 * sin(clock * 2.6 + sd + 1.0)
		q["head"] = float(q["head"]) + wb * 4.0 * sin(clock * 2.6 + sd + 2.0)
	if float(prof["sway"]) > 0.0 and not lying:
		var sy: float = prof["sway"]
		q["lean"] = float(q["lean"]) + sy * 2.0 * sin(clock * 1.1 + sd)
		q["sh_n"] = float(q["sh_n"]) + sy * 4.0 * sin(clock * 1.1 + sd + 0.8)
		q["sh_f"] = float(q["sh_f"]) + sy * 4.0 * sin(clock * 1.1 + sd + 1.6)
	q["tail"] = float(q.get("tail", 0.0)) + 6.0 * sin(clock * 1.7 + sd) + float(q["lean"]) * 0.4
	if race == "krellid" and not lying:
		# the lower pair echoes the upper one a beat behind, with its own small twitch
		q["arms2"] = 1.0
		q["sh2_n"] = float(q["sh_n"]) * 0.8 + 12.0 + 6.0 * sin(clock * 9.0 + sd)
		q["el2_n"] = float(q["el_n"]) * 0.7 + 30.0
		q["sh2_f"] = float(q["sh_f"]) * 0.8 + 8.0 + 6.0 * sin(clock * 8.0 + sd + 1.0)
		q["el2_f"] = float(q["el_f"]) * 0.7 + 30.0
	return q
