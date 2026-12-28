# Star Control (Genesis) comparison: results from the PC

Written 28 December 2026 by the PC chat (Fable), for the build chat. Task page: `docs/star-control-pc-task.md`.
Our game: branch `claude/drive-and-distance` at `46a75e7`, in a separate folder on the PC. No game code was changed.

## How this was measured, and what that means
- **The Genesis game was not played.** The owner was not at the PC, so nobody opened the game page. Instead a no-commentary
  play-through on YouTube (video id `yMMbOZyWBME`, 10 minutes, 720p) was stepped frame by frame in the browser, 30 steps a second,
  and the frames were read by eye. Whoever is flying (a person or the computer) may not have held a turn the whole time, so a turn
  time from the video is "at least this quick", not exact.
- Our game: its own printed numbers (`--handlingdemo=laser_1`) and one picture of a Battle Practice fight (1280 × 720).
- **Not measured at all:** time to top speed, top speed, drift, turning a slide, time between passes (rows 4 to 7 and 9 of the task).
  The camera moves and zooms in the video, so speeds cannot be read from it honestly. These need the owner to play both, as the task says.
- **The owner's own words after playing both: still missing.** Their opinion outweighs everything below.
- Buttons on the Genesis pad: not checked (the game was not played).

## The numbers
| # | Measure | Star Control, Genesis (from the video) | Ours, this branch |
|---|---|---|---|
| 1 | Full turn | Earthling Cruiser about **2.2 s** (16 steps, one about every 0.14 s: steps seen at 264.43, .57, .70, .87, 265.00, .13, .23, .43, .53 s of the video, half a turn in 1.1 s). Ur-Quan Dreadnought about **5 s** (a step about every 0.33 s; least sure) | Unfitted scout **2.7 s** (134 °/s printed) |
| 2 | Smallest turn | **22.5°, in steps.** 16 directions; the ship holds each one for several frames, then jumps to the next | Glides: any angle |
| 3 | Start and stop of a turn | At once, both ways: it is a step or it is not | Eases in over 0.14 s (`TURN_UP_S`), stops at once |
| 8 | Ship size, share of screen height | Closest view: Dreadnought about **18%**, Cruiser about **12%** (it is long and thin). Furthest view: about **3%**. The view changes in jumps between a few fixed sizes | Scout about **11%** in the picture taken; the view glides to any size between `0.07` and `1.0` px a metre |
| 4–7, 9 | Speed, drift, slide, passes | not measured | push 70 m/s², top speed 190 m/s, `GRIP` 2.6 |

So the Genesis Cruiser turns **faster** than our scout does now (about 165 °/s against 134 °/s), and faster than the owner found "too quick" is not far off
(267 °/s before 28 December). Star Control 2's 270 °/s for the same ship does not match what the Genesis video shows: the first game looks slower.

## What I think makes the difference
1. **Steps against gliding.** This is the big one. In Star Control the nose clicks round 16 fixed directions. You always know where it points, and a
   tap is exactly one click. Ours glides, so the same rate reads as a blur and it is easy to overshoot. Slowing ours down hides this but does not cure it.
2. **How much is on the screen.** Star Control's fight screen is nearly empty: black space, a few stars, a planet, rocks, two ships. Everything
   to read (crew, fuel, name, captain) is in a grey panel down the right-hand fifth of the screen, one card for each ship, and is never over the action.
   Ours has two rows of text and bars across the top, range rings round both ships, a radar, a message box over the bottom left and a row of buttons.
   With that much moving, the ship's own turning is harder to follow.
3. **The view.** Star Control's camera jumps between a few fixed sizes, so between jumps the stars stand still and you can judge your turn and
   drift against them. Ours changes size all the time, so nothing stands still.

## The Genesis fight screen, in words (for the look the owner asked for: "exactly how I want it to look, but a little bit more modern")
- Play area: the left four-fifths, plain black, sparse small stars (white and blue), no picture behind.
- One planet (grey, cratered) and a few drifting rocks drawn as light outlines.
- Right-hand panel, grey, two cards one above the other (enemy on top, you below). Each card: the race name, the ship's outline,
  a green CREW bar on the left edge and a red FUEL bar on the right edge (both stacks of small blocks), the captain's name, and a small portrait.
- Nothing else is on screen during a fight: no numbers, no rings, no words.
- We should take the layout and the calm, not the art: our own ships, panel, portraits and names.

## Suggested changes, most important first (for the build chat; nothing is built)
1. **Turn in steps of 22.5°.** Scout: one step every 0.14 s (full turn 2.7 s → 2.2 s, as the Genesis Cruiser); the heaviest hull one step every
   0.3 s (full turn about 5 s). No easing (`TURN_UP_S` 0.14 → 0). The stick then picks one of 16 headings. Enemy ships the same.
2. **Clear the fight screen and add the side panel.** Move hull, shields, energy and missiles for both ships into a panel on the right 20% of the
   screen (two cards); take the range rings, the top text rows and the message box out of the play area (messages on the pause screen or one line
   in the panel); plain black space with sparse stars in place of the star picture. Target: nothing drawn over the play area but ships, shots, planet and rocks.
3. **Three fixed views in place of the gliding one.** For example 1.0, 0.35 and 0.12 px a metre, changing only when the ships' gap crosses a
   line (with a margin so it does not flicker). Ship length at the closest view about 15% of the screen height (11% now).

Drift (`GRIP`) is left alone on purpose: it was not measured, and the owner said the steering itself felt better on 26 December.

## Still to do, with the owner at the PC
Play both, one straight after the other, as the task page says, and time rows 4 to 7 and 9. Then add the owner's words here.
