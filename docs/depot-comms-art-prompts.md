# Gemini prompts: Trade Depot and Ship's Comms art

The Depot (`src/scenes/Depot.gd`) and the comms console (`src/scenes/CommsPanel.gd`) draw procedural
placeholders today (`src/render/MineralArt.gd`). These prompts make painted replacements in the house
style. Put the results on Google Drive; Claude cuts the sheets into `assets/depot/` and swaps them in.

Shared style line (add to every prompt):
> Painted game art in the style of a modern HD-2D space game, like a SNES-era sci-fi game repainted in high
> resolution. Soft painterly shading, crisp silhouettes, light from the top left, gentle rim light. No text,
> no labels, no logos, no watermark.

## 1. Ore samples sheet (2048 × 2048, 4 × 4 grid, 512 px cells)

> A specimen sheet of 14 raw mineral samples from the Solar System, each a single hand-sized rock or ice
> sample sitting on a small dark slate plinth with a soft shadow, centred in its own square cell on a plain
> very dark blue-grey background (#0b1820), evenly spaced in a 4 × 4 grid, the last two cells empty.
> In reading order: 1 water ice (clear pale blue blocky ice with trapped bubbles); 2 haematite iron oxide
> (rust-red earthy rock with metallic grey glints); 3 ilmenite (black glassy columnar crystals); 4 nickel-iron
> meteorite (dark silver metal lump with a cut, polished face showing a criss-cross Widmanstätten pattern);
> 5 olivine (bright bottle-green glassy grains in dark rock); 6 sulfate salts (white and cream crumbly
> crystalline crust); 7 rare-earth monazite (reddish-brown crystals with a violet tint); 8 sulfur (bright
> yellow crystalline lumps); 9 rough diamond (clear octahedral crystal on dark kimberlite); 10 basalt (dark grey
> rock with small gas holes); 11 platinum nugget (bright silver-white rounded nugget); 12 hydrocarbon slush
> (amber-brown liquid methane in a small glass sample flask with frost on the outside); 13 ammonia ice (pale
> green-white frosted ice); 14 nitrogen ice (pinkish-white smooth translucent ice with cracks).
> Scientific, museum-specimen look, accurate colours.

## 2. Refined products sheet (2048 × 2048, 4 × 4 grid, 512 px cells)

> A sheet of 10 refined industrial materials made at a space station refinery, each centred in its own
> square cell on a plain very dark blue-grey background (#0b1820), soft shadow, 4 × 4 grid, last six cells empty.
> In reading order: 1 a small pyramid stack of three grey iron ingots; 2 a stack of thin brushed steel plates;
> 3 three pale silver titanium ingots with a faint blue sheen; 4 three bright white-silver magnesium ingots;
> 5 a stack of round neodymium disc magnets, nickel-plated, one standing on edge; 6 a small yellow chemical
> drum with a black band (sulfuric acid), no text; 7 a polished round diamond lens in a brass ring;
> 8 a pane of green-tinted glass leaning at an angle; 9 a square of fine platinum wire gauze in a brass frame;
> 10 a white cryogenic fuel cylinder with a blue band, frost at the valve.

## 3. Refinery machinery strip (2048 × 512)

> A side view of a compact space-station ore refinery, wide strip, flat side-on view like a 2D platform game:
> on the left a riveted olive-green ore hopper with brass trim above a short conveyor belt; in the middle a brick
> and steel smelting furnace with a glowing orange mouth and a short chimney; on the right a conveyor leading to
> a casting bench with fresh metal ingots. Olive-green painted metal walls with brass trim and small blue-lit
> screens, like a 1990s console sci-fi game repainted in HD. The belts and furnace mouth must be clear of clutter
> (they are animated on top). Plain dark background above the machines.

## 4. Workshop bench and shelves (2048 × 1024)

> A space-station workshop wall, flat front view: three long brass-edged storage shelves across the top half
> with empty bays (nothing on them), and below on the right a sturdy wooden and steel workbench with a vice, a
> hanging work lamp throwing a warm cone of light, and tool racks on the wall. Olive-green riveted wall panels,
> brass trim, a few small blue-lit screens. Leave the shelf bays and the bench top empty (items are drawn on top).

## 5. Ship's comms console frame (2048 × 1100, landscape)

> A starship communications console seen straight on, as a frame for a game menu: a thick olive-green metal bezel
> with brass trim, rivets and small status lights, a small antenna-signal indicator lamp at top left, a name plate
> area at top left (blank), and a large empty dark blue glass screen in the middle with faint scanlines (keep the
> screen area completely empty and evenly dark: it is filled by the game). Late-1990s sci-fi console look repainted
> in HD-2D. Front-on, no perspective.

## 6. Sender video-feed frame (512 × 512)

> A small square brass-framed video monitor for a portrait call, front view, thick rounded brass bezel with
> four screws, a tiny red LIVE lamp at the top left corner, the screen area completely empty and transparent-looking
> dark blue. Clean, readable at 48 px.
