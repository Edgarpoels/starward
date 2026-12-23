# Gemini prompts: brighter station, weapons and armour (set D)

**Done, 23 Dec: all nine arrived and are in the game** (first versions; see PROGRESS.md).

Nine pictures. The game works without them (Claude builds the weapons and armour as 3D parts and relights the
station); each picture replaces a stand-in when it arrives. Send them in the chat or put them in the Drive folder.
Generate **one picture per chat**. If Gemini refuses one, ask again with "toy-like prop design sheet" in the first line.

## Station: four seamless textures (2048 × 2048 each)

**D1, floor → `STARPORT-FLOOR`**
> Seamless tileable texture, seen perfectly straight down, flat even light, no shadows, no perspective. The floor of a bright,
> clean, welcoming space station: large pale warm-grey composite floor plates about one metre wide with thin brass seams, small
> rounded corners, a few round flush floor lights, fine non-slip dots, very light scuffs from footsteps. Light overall:
> average brightness about 65%. Hand-painted game texture, crisp detail. All four edges must tile perfectly. No text, no logos.

**D2, wall → `STARPORT-WALL`**
> Seamless tileable texture, seen perfectly straight on, flat even light, no perspective. An interior wall of a bright, clean space
> station: cream-white rounded panels in the upper part, a band of olive-green painted metal at waist height with a brass trim
> line, slim vertical ribs, a small ventilation grille and a flush blue-lit strip. Light overall: average brightness about 65%.
> Hand-painted game texture, crisp detail. Left and right edges must tile perfectly. No text, no logos.

**D3, trim → `STARPORT-TRIM`**
> Seamless tileable texture, seen straight on, flat even light. Polished brass and olive-green metal trim for a space station: long
> horizontal rails with neat rivets, bevelled edges and soft highlights, clean and well cared for. Medium-light brightness.
> Hand-painted game texture. Left and right edges must tile perfectly. No text, no logos.

**D4, outside roof → `STARPORT-ROOF`**
> Seamless tileable texture, seen perfectly straight down, flat even light. The outer hull of a large round space station: pale grey
> and cream plates of different sizes, olive-green access hatches, brass-edged seams, small vents, thin pipes and tiny blue and
> amber marker lights. Light overall: average brightness about 55%. Hand-painted game texture, crisp detail. All four edges must
> tile perfectly. No text, no logos.

## Weapons: four sheets (2048 × 2048 each, a grid of 4 columns × 4 rows)

**Start every weapon prompt with this:**
> Prop design sheet for a family-friendly science-fiction adventure game. Sixteen separate objects in a strict grid of 4 columns and
> 4 rows, one object centred in each cell with clear space round it, none touching or crossing into the next cell. Every object is
> seen exactly from the side in flat profile, pointing to the RIGHT, handle at the left. Richly detailed hand-painted look, crisp
> silhouette, light from the top left. Olive-green painted metal, dark steel and brass, with glowing parts. Plain flat solid magenta
> background (#FF00FF), no shadows on it, and no pink or magenta on the objects. No hands, no people, no text, no labels, no grid lines.
> In each row the same kind of object improves from left to right: column 1 simple and worn, column 2 better made with blue
> coils, column 3 advanced with orange glowing plasma, column 4 legendary, ornate, brass and white with violet-blue light.

**D5, hand-to-hand** — add:
> Row 1: one-handed swords. Row 2: stun batons and maces. Row 3: very large two-handed swords. Row 4: long spears and halberds
> (draw them diagonally from bottom left to top right so they fit).

**D6, close range** — add:
> Row 1: armoured power gloves (fist pointing right). Row 2: hand-held shields, seen from the FRONT instead of the side.
> Row 3: compact pistols. Row 4: electric arc pistols with a round coil and small sparks at the tip.

**D7, long guns** — add:
> Row 1: short rapid-fire blasters. Row 2: standard energy rifles. Row 3: very long scoped precision rifles. Row 4: short, wide,
> heavy blasters with a big round barrel.

**D8, thrown and special** — add:
> Row 1: shoulder launchers with a drum magazine. Row 2: round hand-thrown gadget canisters, one with a red light, one icy blue, one
> glowing orange, one with a violet swirl. Row 3: throwing blades and star discs. Row 4: foam sprayers with a tank and a nozzle.

## Armour: one sheet (2048 × 1536, 4 columns × 3 rows)

**D9**
> Costume design sheet for a family-friendly science-fiction adventure game. Twelve separate armour pieces in a strict grid of 4
> columns and 3 rows, one piece centred in each cell with clear space round it. Every piece is EMPTY (no person inside, no
> face, no skin) and seen from the front. Row 1: helmets with visors. Row 2: chest armour with shoulder plates. Row 3: a pair of leg
> guards with knee plates and boots. Column 1: light padded grey-green cloth and leather. Column 2: solid olive-green plates with brass
> edges. Column 3: dark steel powered armour with orange glowing seams. Column 4: legendary white and brass armour with violet-blue
> glowing lines. Richly detailed hand-painted look, crisp silhouettes, light from the top left. Plain flat solid magenta background
> (#FF00FF), no shadows on it, no pink or magenta on the pieces. No text, no labels, no grid lines.

## What Claude does with them
D1–D4 go to `assets/env/tex/` and get normal and roughness maps (`tools/env/derive_maps.py`). D5–D9 are cut from the magenta
into item pictures in `assets/gear/` for the armoury, the loot cards and the shop.
