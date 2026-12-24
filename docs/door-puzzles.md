# Door puzzles: research, design and what comes next (23 Dec)

Owner: "The door code is not that interesting. This is first a game, then a learning tool. So design puzzles to open the door,
with hints if stuck."

**What was there.** On enemy ships the code door opened by itself once you had walked past another door's sign. In ruins every
lock was a slider dragged to a number: maths with a door painted on.

## What the research says
Most of this is designers and players talking, not controlled studies; the exceptions are marked. It was read as search
summaries, not in full.

| Finding | What we did | Source |
|---|---|---|
| Players put up with a door mini-game a few times, then hate it. BioShock's pipes and Mass Effect's hacking are the usual examples | Seven kinds, never two alike in one ruin; one puzzle door a ship | [TTLG](https://www.ttlg.com/forums/showthread.php?t=145803), [TechRadar](https://www.techradar.com/news/gaming/before-watch-dogs-the-best-and-worst-hacking-games-1250541/2) |
| A good puzzle leads you to a wrong idea first, then lets you see the catch | Rings that drag their neighbours, a stone that will not stop, mirrors that only mislead | [paper on Mark Brown's framework](https://ceur-ws.org/Vol-2282/EXAG_121.pdf) |
| The Room was built from what fingers like doing, and everything has weight | Tap, drag and spin the thing itself; it swings, glides and pours | [PlayStation blog](https://blog.playstation.com/2020/03/23/how-fireproof-games-brought-puzzle-sensation-the-room-to-ps-vr/), [Gamer Horizon](https://gamerhorizon.com/2014/08/19/room-interview-fireproof-studios-barry-meade/) |
| Chants of Sennaar: working out a language from pictures feels like being clever, not being taught | The Speaking Wall | [Mark Brown](https://gmtk.substack.com/p/a-puzzle-game-where-you-decipher) |
| Puzzles that follow the real world can be solved by instinct (Zelda's team) | No friction, reflection, circuits and gears all behave as they really do | [Thumbsticks on GDC 2017](https://www.thumbsticks.com/gdc-17-breath-of-the-wild-science-lies/) |
| Hints should climb from nudge to near-answer; The Room shows an icon when one is ready. Studies of adaptive hints disagree on whether they cut frustration (*two studies*) | Nudge, point, play a move; the button glows when you seem stuck but never butts in | [thesis](https://umu.diva-portal.org/smash/get/diva2:1875098/FULLTEXT01.pdf), [He et al.](https://faculty.washington.edu/weicaics/paper/papers/HaoHZC2022.pdf), [UX Magazine](https://uxmag.com/articles/player-centric-design-the-ux-of-the-room) |
| Children learned more, and played far longer, when the maths was the game rather than a gate in front of it (*study, ages 7 to 11, one game*) | Nothing asks for a number. One line afterwards says what real thing you just used | [Habgood and Ainsworth](https://shura.shu.ac.uk/3556/1/Habgood_Ainsworth_final.pdf) |
| Build a random puzzle from its solution, then prove it with a solver | Each one is generated solvable; tests solve hundreds from messy positions | [Mirrorlight devlog](https://shadownonox.itch.io/mirrorlight-source/devlog/1814769/how-i-generate-laser-puzzles-that-are-always-solvable-a-generator-a-brute-force-solver) |

## The seven
| Puzzle | You do | The real thing | Where |
|---|---|---|---|
| The Light Lock | turn mirrors to send a beam through every crystal | reflection | ruins, ships |
| The Star Wheels | spin linked stone rings until the carving is whole | gears | Forebear ruins |
| The Speaking Wall | read alien signs from pictures, then write three | decipherment, logic | Forebear ruins |
| The Gliding Stone | push a stone that will not stop until it hits something | inertia | ruins, ships |
| The Three Vessels | pour between three vessels to reach the line | volume | ruins |
| The Jammed Store | slide crates to free the power cell | planning in space | Federation ruins, ships |
| The Dead Circuit | turn conduits until every lamp is lit | circuits | Federation ruins, ships |

- **Hints:** 1 a nudge, 2 points at the piece, 3 plays a move, as often as you like. After two played moves OPEN IT appears, so
  nobody is shut out. Undo and Start again are free. No hints in a ruin: 75 MU.
- **Time stops** while a puzzle is up. On a ship, LEAVE IT means the crew cut the door instead, as before.
- **Tiers:** Support smaller, Stretch bigger; the first door of a ruin, and a ship's one puzzle door, are a step easier.
- **Code:** rules `src/sim/DoorPuzzles.gd`, screen `src/scenes/PuzzlePanel.gd`, crate yards `tools/dungeon/bake_crates.py`.
  Look at one: `res://tests/demo_puzzle.tscn -- --puzzle=light --plevel=2 [--pplay]`; in a ruin: `--ruindemo --doordemo`.

## Puzzles as big as the room, and the signs (23 Dec, the owner said "Both")
**The Hall of Light.** One big room in each ruin (Forebear and Federation; about two thirds of the deeper levels) has a beam crossing it. Tap a statue:
arrows and a turn mark appear, and the nearest of the squad walks over and pushes or turns it. Bend the beam through every
crystal and into the eye in the wall. 2, 3 or 4 statues by tier. It pays 300 MU and a piece of gear. HINT works as on the doors.
No trap or hazard lies in the hall, no wrong move, no clock. Rules `src/sim/LightHall.gd`, scene `src/scenes/RuinHall.gd`.

**The Forebear signs.** Fourteen signs that mean the same in every Forebear ruin. Each level has a carved wall (pictures over signs) and one of eight
stone tablets; the Speaking Wall door uses the same signs. The notebook (SIGNS in a ruin, or COMMS, ARCHIVE) shows every
carving a sign is under; you write down what you think it means, and three right guesses lock in together (two on Support),
which stops anyone getting there by trying every word. Known signs show their word on doors and tablets. A tablet read right
through pays 200 MU and goes in the log; all eight give a legendary piece of gear. The tablets tell how the Forebears came to feed old suns,
and what went wrong. Walls and tablets come in a fixed order, so whichever ruins you visit it always makes sense. Five of the
six walls are enough to work out everything. Rules `src/sim/SignBook.gd`, screen `src/scenes/SignNotebook.gd`, slabs `src/scenes/RuinSigns.gd`.

See them: `--ruindemo --halldemo`, `--ruindemo --slabdemo=wall|tablet`, `res://tests/demo_signs.tscn -- --page=signs|tablets`.

## Ideas not built (for the owner to pick)
1. **Slide on a frozen floor yourself:** the Gliding Stone, as big as the room.
2. **Two-person doors:** send half the squad to one side to hold a lever while the rest work the lock.
3. **Clues in the ruin:** the answer to a door is carved on a wall two rooms back.
