# Gemini prompts: filling the starport (set E)

**Done, 23 December 2026.** The owner made all six sheets and they are in the starport: `tools/env/cut_props.py` cuts them into
`assets/port/props.png` and `walls.jpg`, `src/render/PortArt.gd` draws them, and `src/render/PortProps.gd` says where each one stands.

Six sheets of things that belong on a busy station. The walk ring is 4 m wide, so everything stands along the outer wall,
between the doors, or in the short corridors behind them; the middle stays clear for walking. Send the sheets in the chat or
put them in the Drive folder. Generate **one sheet per chat**, in this order: E1 and E2 make the biggest difference.

**Start every prompt E1–E5 with this:**
> Prop sheet for a family-friendly science-fiction adventure game: the inside of a bright, clean, welcoming space station with cream
> walls, olive-green painted metal and brass trim. Eight separate objects in a strict grid of 4 columns and 2 rows, one object centred
> in each cell with clear space round it, none touching or crossing into the next cell. Every object is seen from the front and from
> above, as if the camera looks down at 45 degrees, all from exactly the same angle, standing upright. Richly detailed hand-painted
> look, warm soft light from the top left, crisp clean outline. Plain flat solid magenta background (#FF00FF), no shadow on the
> background, and no pink or magenta on the objects. No people, no text, no letters, no logos, no labels, no grid lines. Size 2048 × 1024.

**E1, shops and stalls** — add:
> 1: a noodle and soup counter with a small green awning, steaming pots and three stools. 2: a coffee and juice cart with a brass
> machine and cups. 3: a mineral trader's stall with trays of coloured crystals and ores. 4: a plant seller's stall full of pots and
> hanging leaves. 5: a gadget repair stand with tools and a half-open robot. 6: a round information desk with a glowing blue map above
> it. 7: a small bookshop shelf with rolled star charts. 8: a clothes rail with space jackets and helmets on a shelf.

**E2, places to sit and greenery** — add:
> 1: a large leafy tree in a round cream planter with a bench all round it. 2: a tall glass garden cabinet growing vegetables
> under purple-white lamps. 3: a café table with two chairs and cups. 4: a curved olive-green sofa with cushions. 5: a small water
> fountain with a brass bowl. 6: two drinks machines side by side with lit fronts. 7: a set of three recycling bins. 8: a tall brass
> lamp post with a warm round light.

**E3, docks and cargo** — add:
> 1: a stack of olive-green cargo crates with brass corners. 2: a luggage trolley piled with suitcases. 3: a small yellow-and-olive
> loading vehicle with two forks. 4: a friendly round-headed porter robot holding a box. 5: a low cleaning robot with brushes.
> 6: three fuel drums strapped together. 7: a tool trolley with open drawers. 8: a folding safety barrier with amber lights.

**E4, sights and science** — add:
> 1: a glowing hologram of a spiral galaxy above a round brass base. 2: a brass model of the solar system with planets on arms.
> 3: a large model starship on a stand under glass. 4: a big brass telescope on a tripod. 5: a tall round aquarium with glowing
> blue sea creatures. 6: a meteorite on a plinth with a rail round it. 7: a notice board with blank coloured cards. 8: a stone
> statue of an explorer in a spacesuit pointing at the stars.

**E5, one landmark for each door** — add:
> 1: a command console with three curved blue screens (Operations). 2: a row of steel lockers with a bench (Personnel). 3: a large
> engine part on a work stand (Ship yard). 4: a market scale with sacks and ore boxes (Trade depot). 5: a small glowing furnace with
> a ladle and metal bars (Foundry). 6: a rack of three empty spacesuits (Airlock). 7: a cosy bunk bed with a reading lamp (Crew
> quarters). 8: a weapons and armour display cabinet with a glass front (Armoury).

**E6, wall pictures and screens** (2048 × 1024, 4 columns × 2 rows)
> Eight flat rectangular wall panels for the inside of a bright space station, in a strict grid of 4 columns and 2 rows, each seen
> perfectly straight on and filling most of its cell, each in a thin brass frame. Hand-painted game art, evenly lit. 1: a window
> onto a docked starship. 2: a window onto the Moon and stars. 3: a glowing blue star map. 4: a departures screen made only of small
> coloured icons and bars. 5: a living wall of green plants. 6: a travel poster of Saturn's rings. 7: a travel poster of a red
> desert with a small rover. 8: a shop window full of warm light and shelves. Plain flat solid magenta background (#FF00FF). No text,
> no letters, no logos.

## Where they go
| Place on the ring | From the sheets |
|---|---|
| Between Operations and Personnel | information desk, galaxy hologram, sofa, star-map and departures screens |
| Between Personnel and the Ship yard | noodle counter, café tables, coffee cart, drinks machines |
| By the Ship yard and Foundry | loading vehicle, crates, tool trolley, repair stand, porter robot |
| By the Trade depot | mineral stall, plant seller, clothes rail, luggage trolley |
| By the Airlock | luggage, barrier, drums, window onto a docked ship |
| By Crew quarters | tree with a bench, fountain, garden cabinet, bookshop, aquarium |
| In each corridor | its own landmark from E5 |

Claude cuts them out into `assets/port/props/`, stands each one on the floor facing the camera with a soft shadow, and sets the size
from real heights (a counter 1.1 m, a tree 3 m). **People need no new art:** the crew and alien 3D figures already in the game can
stand at the stalls and stroll about, so more of them get added at the same time.
