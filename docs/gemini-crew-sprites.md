# Gemini prompts: crew sprite sheets for the HD-2D close fight

The close fight now draws every crew member as a pixel-art sprite standing in the lit 3D rooms.
Until these sheets exist the game uses procedural placeholders (`art/crew_px`, made by
`tools/pixelcrew/make_crew_sheets.py`). Drop a finished sheet into **`art/crew_sheets/`** and the
game uses it the next time the fight opens. No code change is needed.

## The grid (the same for every sheet)

- **12 columns × 8 rows**, every cell the same size. Square-ish cells of about **128 × 150 px**
  work well, so a whole sheet is about 1536 × 1200. Any size works if the grid is even.
- **Background:** flat magenta **#FF00FF** everywhere outside the figures (or a real transparent
  PNG). No floor, no shadows, no grid lines, no labels or numbers.
- **Feet** on the same line in every cell, about 10% up from the bottom of the cell. Same figure
  height in every cell (the "down" frame lies along that floor line).
- **Rows = facing** (the figure turns clockwise, as seen from above):
  1. front (facing the viewer)
  2. front-right (turned 45° towards the viewer's right)
  3. right (side view, facing the viewer's right)
  4. back-right
  5. back (facing away)
  6. back-left
  7. left (side view, facing the viewer's left)
  8. front-left
- **Columns = frames:**
  1–2 idle (a slow breath: chest up 1 px in frame 2),
  3–8 walk (6 frames, a full stride, left foot forward in frame 3),
  9 shoot/use: aiming a compact sidearm forward with both hands,
  10 shoot/use: the same with recoil and a small bright yellow muzzle flash,
  11 hit: flinching backwards, arms up, no blood,
  12 down: lying on their back on the floor, eyes closed, no blood.

Optional: if Gemini can't fit 12 × 8, make a sheet with fewer columns and add
`art/crew_sheets/<name>.json` with `{"cols": 8, "rows": 8}`. Missing columns repeat the last frame.

## File names

The game looks for, in order: `<race>_<role>.png`, then `<race>_<sex>.png`, then `<race>.png`.

- race: `human`, `krellid`, `sylvari`, `vaurak`, `aethel`, `oort`, `pyre`
- role: `captain`, `navigation`, `communications`, `science`, `medicine`, `engineering`, `boarder` (enemy crews)
- sex: `f`, `m`, `x`

Start with one sheet per race (`human.png`, `krellid.png`, …). Add role sheets later if wanted.

## Shared style block (paste at the start of every prompt)

> A pixel-art character sprite sheet for an HD-2D sci-fi tactics game, clean modern pixel art
> in the style of 16-bit console RPG sprites redrawn at higher detail: about 64 pixels tall,
> chunky readable pixels, a limited palette (3–4 shades per colour, cool shadows, warm highlights),
> a crisp 1-pixel dark outline, slightly large head (about 1/4 of the height), no anti-aliasing,
> no blur, no gradients. Seen from slightly above (about 25°). Exactly 12 columns and 8 rows
> of equal cells on a flat magenta #FF00FF background, nothing else on the sheet: no text,
> no numbers, no grid lines, no floor, no shadows. Row 1 faces the viewer, then the figure turns
> clockwise 45° per row: front-right, right side, back-right, back, back-left, left side,
> front-left. Columns: 2 idle frames, 6 walk frames, 2 aiming frames (the second with recoil and
> a small yellow muzzle flash), 1 flinch frame, 1 lying-down frame. The same character, size and
> feet line in every cell. Friendly for a school game: no blood or gore. Original design, not
> copied from any existing game.

## One prompt per race (style block first, then this)

**human.png**
> The character: a human starship crew member in a fitted gold-and-navy flight uniform with gold
> shoulder trim, dark boots and gloves, short dark hair, medium brown skin, a small sidearm.

**krellid.png**
> The character: a Krellid, an insect-like alien with four arms (two large, two smaller below them),
> an amber chitin carapace over the chest and back, a long head with two antennae and two small
> mandibles, compound eyes, wearing a dark utility harness. Holds the sidearm in the upper hands.

**sylvari.png**
> The character: a Sylvari, a tall slender plant-like alien with green skin and a crest of three
> leaves on the head instead of hair, in a light green-and-cream uniform with a sash.

**vaurak.png**
> The character: a Vaurak, a broad heavy reptilian alien with red scaly skin, two ivory horns
> sweeping back, a thick tail, in dark red armour plates over a black suit.

**aethel.png**
> The character: an Aethel, a graceful being of violet crystal, with glowing crystal shards on
> the head and shoulders, in a pale lavender robe-like suit.

**oort.png**
> The character: an Oort, a small sturdy alien in a pressure suit with a large clear glass dome
> helmet; inside the dome a pale blue face with short tentacles. Suit in pale blue and white.

**pyre.png**
> The character: a Pyre warrior in heavy dark bronze armour with a narrow glowing orange visor
> and a short crest on the helmet; no skin shows.

## If a sheet comes out wrong

- Grid uneven or cells different sizes: ask Gemini again with "exactly 12 equal columns and 8
  equal rows", or cut it to an even grid in any image editor.
- Background not flat: the loader takes the colour of the top-left pixel as background, and
  magenta always. A white background also works if the figure has a dark outline.
- Rows in the wrong order: rename nothing; reorder the rows in an editor so row 1 faces the viewer.

## Re-prompts for the first batch (19 Dec)

The loader now mends one-way frames: list them in `art/crew_sheets/<race>.json` as
`"right_only_cols": [8, 9, 10]` (columns counted from 0). Left-facing rows get the frame mirrored, and
back rows get their idle frame. `vaurak.json` does this now, so the Vaurak sheet works as it is. A
re-made sheet is still better.

**krellid.png (four arms).** Paste the style block, then:
> The character: a Krellid, an insect-like alien with FOUR arms: two large upper arms at the shoulders
> and two smaller lower arms just below them, all four visible in every frame and every facing. An amber
> chitin carapace, a long head with two antennae and small mandibles, compound eyes, a dark utility harness.
> The upper hands hold the sidearm; the lower hands stay at the waist. Count the arms: there must be four.

**vaurak.png (aim, recoil, hit facing each row).** Paste the style block, then the Vaurak line, then:
> Columns 9, 10 and 11 (aim, recoil, flinch) must turn with the row like every other column: in row 5 (back)
> we see the gun arm from behind, in row 7 (left side) the gun points to the viewer's left. Do not draw
> these frames facing right in every row.
