# Task for the PC chat: compare our ship fights with Star Control (Genesis)

Written 28 December 2026 by the build chat, for a chat that runs on the owner's Windows PC.
**The owner starts it by saying: "Do the Star Control comparison in docs/star-control-pc-task.md, branch claude/drive-and-distance."**

## What the owner wants
Our space fights should feel like Star Control when you steer. The owner's words: "old manuvering still there odd in fights turns to quick",
"Watch star control 2 long plays o the fighrt and manuevring", "And star control genesis".
The build chat runs in the cloud: it cannot see the PC, play the Genesis game or watch a video. You can. Your job is to **measure and report, not to change the game**.

## Rules
- Read `CLAUDE.md` first. The owner is not a programmer: plain UK English, one question at a time.
- **Do not change game code, do not push to `master`** (a push there publishes the live website). Results go on a new branch, see "Hand back".
- Ask the owner before installing anything, and before controlling the screen or recording it.
- Do not download a game file or an emulator. The owner opens the game in their own browser, on the page they chose:
  <https://www.retrogames.cc/genesis-games/star-control-usa.html>. If it does not run, stop and say so.
- Keep recordings and pictures of the Genesis game on the PC. Only numbers and words go in the repo.
- Leave the PC's existing Starward folder as it is if it has unsaved work: use a separate folder (below).

## 1. Get the right version of our game
The live website still has the OLD, twice as fast turning. Compare the branch, not the website. In PowerShell, inside the Starward folder:

    git fetch origin
    git worktree add ../starward-compare origin/claude/drive-and-distance
    cd ../starward-compare
    git log --oneline -1

Then, with the Godot 4.3 already on this PC (`<godot>` is the path to its .exe; the "_console" one shows printed text):

    <godot> --headless --path . --import
    <godot> --path .

On the title screen: BATTLE PRACTICE, set SHIP: SCOUT, PLANET: OFF, ALLY: OFF, then choose any opponent. Do it again with SHIP: CRUISER.
Nothing in Battle Practice is saved to the owner's career.
Controller in our fights: stick turns, A thrusts, B or RT fires, Y second gun, LB missile, RB shields, X brakes, LT warp, Start pauses.

Our own numbers for the unfitted scout, without playing (about 10 seconds):

    <godot> --headless --path . --fixed-fps 60 -- --handlingdemo=laser_1

On 28 December this printed: push 70 m/s², turn 134 °/s. A Battle Practice ship carries more, so it can differ: time it as well.

## 2. Run the Genesis game
The owner starts a two-ship fight (practice or melee). Useful ships, if the game offers them:
Earthling Cruiser (middle), Ur-Quan Dreadnought (big), Syreen Penetrator and Spathi Eluder (nimble).
Buttons, from a web search and not checked by us: pad A thrusts, B fires. Check them and correct this line in your results.

## 3. Measure the same things in both games
Record both at 60 frames a second with a tool already on the PC, and count frames. Do each three times and give the middle value.
Stay away from the planet when timing: its gravity changes everything.

| # | Measure | How |
|---|---|---|
| 1 | Full turn, seconds | Hold left from still until the nose is back where it began |
| 2 | Smallest turn, degrees | One quick tap. Does it step (Star Control has 16 directions) or glide? |
| 3 | Start and stop of a turn | Does it reach full speed at once? Does it stop the moment you let go? |
| 4 | Time to top speed, seconds | Hold thrust from still until it stops getting faster |
| 5 | Top speed, ship lengths a second | Also: seconds to cross the screen at the closest zoom |
| 6 | Drift | At top speed let go of thrust: does it slow down? How much after 3 seconds? |
| 7 | Turning a slide | At top speed turn 90° and hold thrust: seconds until it flies where the nose points |
| 8 | Ship size | Ship length as a share of the screen height, closest and furthest zoom |
| 9 | A normal pass | Seconds between one firing pass and the next, over a whole fight |

Then a few plain sentences on how each game feels, and **the owner's own words** after they play both, one straight after the other. Their opinion outweighs the numbers.

## 4. What to expect (check it, do not copy it)
These come from the free published code of **Star Control 2** (Ur-Quan Masters 0.6.2), not from the Genesis game, which is the first Star Control. They may differ.
Its clock is 24 steps a second and a turn step is 22.5°.

| Ship | Turn | Full turn | Time to top speed |
|---|---|---|---|
| Ur-Quan Dreadnought | 108 °/s | 3.3 s | 1.5 s |
| Earthling Cruiser | 270 °/s | 1.3 s | 1.7 s |
| Syreen Penetrator | 270 °/s | 1.3 s | 0.3 s |
| Spathi Eluder | 270 °/s | 1.3 s | 0.3 s |
| Our unfitted scout, this branch | 134 °/s | 2.7 s | about 2.7 s (190 ÷ 70, worked out, not timed) |

In Star Control 2 a ship that stops thrusting drifts for ever. Ours turns its slide into the way the nose points while thrusting, on purpose, so number 7 should be quicker in ours.
So the owner found ours too quick at 267 °/s although some Star Control ships turn that fast. Say what you think makes the difference
(steps against gliding, ship size on screen, zoom, speed, how soon it stops): that is the most useful answer you can bring back.

## 5. Hand back
Write `docs/star-control-pc-results.md`: the table with both games side by side, the ships used, the owner's words, what you could not measure, and at most three suggested changes,
most important first, each with a number ("scout full turn from 2.7 s to 3.3 s"). For the build chat, the settings live in:
`src/scenes/Encounter.gd` (`GRIP`, `TOP_SPEED`, `TURN_UP_S`, `ENEMY_TURN_K`, `ENEMY_K`, `CRUISE_K`, and the zoom) and `src/sim/ShipState.gd` (`TURN_X`).

    git switch -c claude/star-control-results
    git add docs/star-control-pc-results.md
    git commit -m "Star Control comparison: results from the PC"
    git push -u origin claude/star-control-results

No pull request. Then tell the owner it is done; they tell the build chat "the Star Control results are in".
The build chat makes the changes, measures the last battle again, and asks before publishing.
