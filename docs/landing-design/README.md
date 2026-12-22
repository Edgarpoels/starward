# Landing redesign: space, parachute, land

The owner's idea (22 December 2026), second version. **Built into the game on 22 December 2026; see "As built" at the end.**
Playable mock-up: `landing.html` in this folder (open it in a browser). Stills: `storyboard.jpg`.

## Why
Today: a plan made with six buttons (`_entry_mode`), a 5.4 s animation, then control at 1,150 m
(`HANDOVER_M`), sometimes at over 100 m/s and at up to x8 time. Space straight to the ground.

## The three steps
| Step | Player sees | Player does | If done badly |
|---|---|---|---|
| Space, from the exosphere | Round window: lander, curved horizon, landing site below, green corridor | Up / down keeps the needle in the green. That is the aiming | Heat or bounce; the parachute step starts further to one side |
| Parachute | The same round window, close on the lander, slowly zooming out to the parachute, the ground and the pad. Height, fall speed, sideways speed, distance to the pad, wind, gravity | Opens it under 500 m/s, then moves the lander left / right against the wind to line up | Starts the landing off to one side |
| Land, from 2.1 km | The parachute lets go. Two views: **lander** (side; only sky at first) and **floor** (straight down, with the pad, hazards and a crosshair where you will touch down). Both slowly zoom in until the ground comes up | Burn slows; left / right leans; up / down slides over the floor | Crash card; Try again starts where the parachute let go |

No separate aiming map and no hand-over step (the owner removed them). The top line always says the
next thing to do; the second line says why. The maths stays in the scene: angle, drag, wind drift,
burn minus gravity, and the safe speed for this height, v = √(2as).

## Why 2.1 km
- NASA's Perseverance let go of its parachute at about 2,100 m and flew on its engines:
  <https://www.jpl.nasa.gov/images/pia24318-powered-descent-for-perseverance-illustration/>
- SpaceX publishes no exact start height for a booster's last burn. One analysis (search extract only,
  page not opened) puts it at roughly 1 km: <https://spaceinformer.com/rocket-landing-analysis/>
- The Super Heavy caught on flight 5 burned from T+6:30 to T+6:54, 24 s:
  <https://en.wikipedia.org/wiki/Starship_flight_test_5>
- The 90 m/s at release is a design choice, not a quoted figure.

## Tiers
- **Support:** the computer holds the angle if you let go; every prompt shows.
- **Core:** prompts show; the player flies.
- **Stretch:** fewer prompts; the player works out when to start the burn from height and speed.

## Building it (`src/scenes/OrbitalScan.gd`, the flight chat's file)
1. Split `PE.entry_sim` into a step function, so the player's angle steers the real simulation live.
2. Modes `space` and `chute` before `descent`. COMPUTER becomes "let the computer fly".
3. `HANDOVER_M` 1150 -> 2100 with real-time flight (`warp` stays 1), and a fall speed near 90 m/s.
   On Mars the parachute alone leaves this lander at roughly 200 m/s, so either a bigger parachute or
   an engine burn under the canopy has to make up the difference; its fuel cost must be shown.
4. Descent gains a second ground axis and a floor view (SubViewport or drawn map) from the real terrain.
5. Touch: `touch_controls()` for each step; the arrows become the stick, Burn the big button.
6. Tests: extend `tests/test_lander.tscn` (each step, tiers, airless worlds, retry) and `test_touch_sweep`.

## Mock-up limits
About 90 seconds long. Above 2.1 km its speeds are simplified; the landing uses real gravity and thrust
(7.44 m/s² of push). A pilot following the prompts' own rules lands on the pad on Mars and the Moon.

## As built (22 December 2026)
- `src/scenes/Approach.gd`: the space and parachute steps. `src/scenes/OrbitalScan.gd`: the lander game with the
  lander and floor views. `PhysicsEconomy.entry_sim` can return its whole path (`trace`), so height, speed, air,
  heat and fuel on the way down are the real simulation, sped up ("time x9" shows how much).
- The angle you hold on average is flown through that simulation at the end of the space step. A poor one costs
  heat, load and fuel, and starts the parachute step further from the pad; it never ends the landing.
- The six plan buttons and the cut-scene are gone. The computer still works out the plan and shows its chance of
  a safe way down; COMPUTER flies the first two steps.
- Every lander now carries a small 150 m2 parachute. The shop's 450 and 900 m2 ones replace it.
- The floor view shows the same strip of ground as the side view, so the lander game keeps its two controls
  (tilt and burn). There is no third direction to steer, unlike the mock-up.
- Real time from 2.1 km. Only a long slow fall (Titan) is sped up, x2 or x4, with the engine off.
- `tests/test_lander.tscn` flies both steps with the arrow keys, takes the computer down to eight worlds, and
  lands eight times by obeying only the top line.
