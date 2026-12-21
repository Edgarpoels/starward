# Gemini prompts: the new start of the game (set S)

These go with the new style for the start of the game: the round station, the new title and intro, the map, and crew choice. See `docs/audit-2026-12-21.md` section 0.2 on `claude/audit`.
Put the results on the Drive art folder under `start/`. Claude cuts the sheets and wires them in, using the file names below.

**Shared style line (add to every prompt):**
> Original painted concept art for a family-friendly science-fiction game: a richly detailed, hand-painted digital illustration with a slightly retro, storybook feel. Soft painterly shading, crisp silhouettes, gentle rim light. Dark, calm and spacious, mostly deep blue-black with pools of warm lamp light. Olive-green painted metal, brass trim and blue-lit screens for anything made by humans. No text, no labels, no logos, no insignia from real films or shows, no watermark.

**The station** (keep it the same in every picture): Earth Orbital Spaceport is one round drum-shaped station. It is a wide, flat cylinder that turns slowly, with a ring of six bays round the outside. On top sits a glass dome over a central atrium, with Earth visible through a glass floor below. Olive-green hull plates with brass trim, warm amber windows and a few blue docking lights. It is our own design, not based on any film or game.

**Priority:** S1, S5, S2, S4, S3, S6.

---

## S1. Title painting: the station at night (2560 × 1440, wide)

> The round drum-shaped space station at night, seen from slightly above and to one side, high over the dark side of Earth with city lights below and a thin blue line of atmosphere at the edge. A small olive-green and brass explorer ship glides in towards one of the six docking bays, its engines glowing soft blue. Warm amber light spills from the station's windows and the glass dome on top. Stars fill a deep blue-black sky. Calm and quiet, a sense of coming home. Keep the left third of the picture dark and empty (the title and buttons go there) and leave room around the station.

File: `start/title-station-night.jpg`. Replaces `art/gemini/ship/ship-hero.jpg` on the Title.

## S2. Intro slide 2: the Vaurak war, repainted (1920 × 1080, wide)

> A battle in space between human ships and the Vaurak Clans. The Vaurak are armoured reptile people with long scaled lizard faces, slit amber eyes and short back-swept horns. They have brown-bronze scaled hides, a long tail, and wear bronze-brown plate armour with rivets and spikes; their ships are heavy dark-bronze hulls shaped like spearheads. In the foreground, two Vaurak warriors stand on the bridge of their flagship looking out at the fight. Beyond the window, olive-green human ships hold a line while dark-bronze Vaurak ships charge through. Explosions and beam fire, but the mood is grim and serious, not gory. Leave the bottom fifth of the picture calm and dark (captions go there).

File: `start/intro-vaurak-war.jpg`. Replaces intro slide 2 so the Vaurak match the 3D models.
Tip: attach a still of the 3D Vaurak (`docs/enemies3d-round8.png`) to the prompt as a reference.

## S3. Intro slide 6 (optional): the station at dawn (1920 × 1080, wide)

> The round drum-shaped space station seen from the side as the sun rises over the curve of Earth. A thin gold line of sunrise runs along the horizon and the station's hull catches the first light. Inside the glass dome on top, tiny figures in olive-green uniforms walk round a ring corridor. Peaceful, hopeful, the start of a voyage. Leave the bottom fifth calm and dark (captions go there).

File: `start/intro-station-dawn.jpg`. The last slide before the player walks into the station.

## S4. Star-map backdrops, one per region (6 paintings, 2048 × 1024 each)

Use the same base prompt for each, adding the region line at the end:

> A wide, dark, low-contrast painted backdrop of deep space for a star chart, with faint nebula clouds and a soft dust lane. It must stay quiet and dim so that small bright star markers drawn on top stand out clearly. No large bright stars, no planets, no ships. The edges fade to near-black.

| File | Region line |
|---|---|
| `start/map-sol.jpg` | Our home corner of the Orion Spur: a faint blue-grey haze, very calm and familiar. |
| `start/map-spur.jpg` | Beyond a wormhole: amber and brown dust, with a faint swirl of light where the wormhole was. |
| `start/map-perseus.jpg` | The outer arm: cool violet and teal nebula veils, wide and lonely. |
| `start/map-sagittarius.jpg` | A green-tinged arm: soft emerald and gold gas clouds, lively and young. |
| `start/map-scutum.jpg` | An arm already burning: red and bronze clouds, with a faint orange glow of fire on one side. |
| `start/map-core.jpg` | Near the galactic core: crowded old gold and white stars in a warm haze, with a dark heart at one side. |

## S5. Crew portraits in post colours (4 sheets, 2048 × 2048, 2 × 2 grid, the same layout as the existing portrait sheets)

The game marks each post with a colour: Captain gold, Navigation gold, Communications violet, Science blue, Medicine green, Engineering orange.
Today every portrait wears green, so the Communications, Science and Engineering officers need new busts. Put each face on its own square cell on a flat bright green background (#00ff00), as on the current sheets.

**Write down which cell is which sex**, so the game shows the right face for Female and Male. In the prompts below, reading order is top left, top right, bottom left, bottom right.

Base prompt:
> A 2 × 2 sheet of four head-and-shoulders portraits of starship officers, each in its own square cell with a dark painted background, on a flat bright green (#00ff00) background between the cells. Each wears a high-collared, double-breasted officer's tunic with brass trim, a small six-pointed brass star on the collar and brass shoulder bars. The tunic colour is given below. Calm, confident expressions, looking at the viewer. Varied ages and ethnicities.

| File | Add to the prompt |
|---|---|
| `start/portraits-human-comms.jpg` | Tunics in deep violet. Reading order: woman, man, man, woman. |
| `start/portraits-human-science.jpg` | Tunics in deep steel blue. Reading order: man, woman, woman, man. |
| `start/portraits-human-engineering.jpg` | Tunics in burnt orange, with sleeves rolled to the elbow. Reading order: woman, man, man, woman. |
| `start/portraits-human-captain.jpg` | Dark olive-green tunics with heavy gold braid on the shoulders and a gold sash. Reading order: woman, man, woman, man. |

The alien races keep their current portraits. Claude will add a thin coloured collar band in the game rather than repaint them.

## S6. Vessa Gate card (1024 × 1024, square)

> A small orange-yellow star with a ring of ancient alien gate machinery in orbit: a huge broken circle of dark stone and brass, with faint blue light shimmering in the gap. Tiny round-domed Oort comet camps drift nearby like lanterns. Dark background, calm and mysterious. Centred with space around it, so it can sit on a side panel.

File: `start/vessa-gate.jpg`. Shown on the star map side panel for the first route choice.

---

**Not needed from Gemini:**
- Earth under the atrium: the game draws it with planet.gdshader.
- Station floors, walls and trims: already done (STATION-FLOOR / WALL / TRIM).
