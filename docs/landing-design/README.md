# Landing redesign: space to ground, one step at a time

The owner's idea (22 December 2026). **Design only: nothing in the game has changed yet.**
Playable mock-up: `landing.html` in this folder (open it in a browser). Stills: `storyboard.jpg`.

## Why
Today: a plan made with six buttons (`_entry_mode`), a 5.4 s animation, then control at 1,150 m
(`HANDOVER_M`), sometimes at over 100 m/s and at up to x8 time. Space straight to the ground.

## The five steps
| Step | Player sees | Player does | If done badly |
|---|---|---|---|
| Space, from the exosphere | Round window: lander, curved horizon, landing site below, green corridor | Up / down keeps the needle in the green (angle) | Steep: heat. Shallow: bounce. Either way the aim starts further off |
| Parachute | Speed turns green, big button lights | Opens the parachute under 500 m/s. No air: starts the engine | The computer does it after a few seconds, lower down |
| Aim | The window looks straight down at a map | Up / down / left / right moves the crosshair to the pad, off craters, rocks and slopes | Lands off the pad or on rough ground |
| Hand over | Parachute away, engine on, the round window opens into the lander view, 3-2-1 | Gets ready | - |
| Land | Side view at about 200 m and 14 m/s, real time | Left / right leans, Burn slows | Crash card, Retry from the hand-over |

One line at the top always says the next thing to do, and a second line says why (the physics).
The maths stays in the scene: the angle corridor, drag against speed, the shrinking reach ring
(how far you can still move), and burn minus gravity.

## Tiers
- **Support:** the computer holds the angle if you let go; every prompt shows.
- **Core:** prompts show; the player flies.
- **Stretch:** fewer prompts; the player works out the parachute moment from speed and air density.

## Building it (`src/scenes/OrbitalScan.gd`, the flight chat's file)
1. Split `PE.entry_sim` into a step function, so the player's angle steers the real simulation live.
2. Add modes `space`, `chute`, `aim`, `handover` before `descent`. COMPUTER becomes "let the computer fly".
3. `aim`: reuse the map-mode terrain and slope data for hazards; reach = height x glide ratio.
4. Hand-over near 200 m at about 14 m/s; the ground under the lander is the terrain at the crosshair.
   The braking from the parachute to the hand-over costs real fuel. On Mars the parachute alone
   leaves the lander at roughly 200 m/s, so the engine is needed: show that, it is true.
5. Touch: `touch_controls()` for each step; the four directions become the stick.
6. Tests: extend `tests/test_lander.tscn` (each step, tiers, airless worlds, retry) and `test_touch_sweep`.

## Mock-up limits
About 75 seconds long. Above 200 m its speeds are simplified; the last step uses real gravity and
thrust (7.44 m/s² of push). A pilot following only the prompts lands on the pad on Mars and the Moon.
