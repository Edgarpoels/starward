# Geography and fauna: research and plan (19 Dec)

The owner's ask: landing sites should teach geography (hills, rivers, seas, plateaus,
forests and other biomes), and the creatures on them should follow real science.
Maths and science happen inside the scene, never as a quiz. Tiers: Support / Core / Stretch.

## What is in the game now

- Ground types (src/sim/Terrain.gd `classify`): plains (cratered, lava, ice), hills
  (ridged ice), mountains, valley (river valley, dry river bed, lava channel, lowland
  basin), shoreline, sea (water, methane, lava; no landing).
- Fauna (src/data/life.json, src/scenes/SurfaceLife.gd): nine creatures picked by
  **world type** only (garden, desert, hazy, ice_shell...), not by the ground they stand on.
  Shellgrazer, skyray, amber crab, glow jelly, ice worm, ember spikeball, tendril stalk,
  dunerunner, tuskback. Each has a diet and a trophic level.

## The science to build on

1. **Biomes come from temperature and rainfall** (Whittaker diagram). Nine classic land
   biomes: tropical rainforest, savanna, hot desert, temperate rainforest, temperate
   deciduous forest, temperate grassland, shrubland, boreal forest (taiga), tundra.
   On a world, temperature falls with latitude and with height (on Earth about 6.5 °C
   per km), so the same planet has bands of biomes, and mountains carry colder
   biomes up their sides.
2. **Rivers run downhill** to the lowest ground: valleys, then deltas and lakes where the
   slope flattens. Rivers sort sediment: heavy grains (gold, platinum, tin) drop first
   in river gravels ("placer" deposits). Dry lakes leave salts (evaporites). Canyon
   walls show rock layers, oldest at the bottom.
3. **Energy pyramid, the 10% rule.** Only about 10% of energy passes up each feeding
   level (real values 5–20%), so food chains rarely pass five levels and big
   predators are rare. Lindeman, 1942.
4. **Size and gravity, the square–cube law.** Double an animal's length: its surface
   area ×4, its mass ×8. Legs must carry weight = mass × g, so on high-g worlds animals
   are low, squat and many-legged; on low-g worlds they can be tall and slender.
   Maximum land-animal mass falls roughly as gravity rises.
5. **Heat and shape, Bergmann's and Allen's rules.** In cold places animals tend to be
   bigger and rounder, with short limbs and ears (small surface for their volume: less heat
   lost). In hot places they are smaller, with long ears and limbs that shed heat. These
   are tendencies with exceptions, which is honest to say in game.
6. **Metabolism, Kleiber's law.** Energy use ∝ mass^¾: an animal 16× heavier needs only
   8× the food. Small animals eat a lot for their size.
7. **Life without sunlight.** At hydrothermal vents, microbes make food from chemicals
   (chemosynthesis) and tube worms live on them. This is the model for life under the
   ice of Europa and Enceladus (not found yet: say so in game).

## Plan for the game

### A. Landforms (Terrain.gd, OrbitalScan, RoverSurface)
New classes, all from the existing height map:
- **Plateau**: high and flat (high h, low slope), with cliff edges. Safe landing up high.
- **Canyon**: a narrow deep cut; layered walls where the rover's scanner reads rock age
  from the bottom up.
- **Delta / lake**: where a valley meets the sea or a basin with liquid.
- **Volcano / caldera**: on volcanic and lava worlds.
- **Dunes**: on desert worlds; soft sand needs wide wheels.
- **Glacier / ice cap**: near the poles and high up on cold worlds.

### B. Biomes (garden and super-Earth worlds, and other worlds with life)
- Each site gets a temperature from latitude and height (lapse rate) and a wetness
  from distance to water, then a biome from a small Whittaker table.
- Biomes drawn on the rover ground: forest (tree clusters that block driving),
  grassland, tundra, wetland, desert scrub, jungle.
- The orbit map has a **BIOMES** layer next to height and minerals.

### C. Fauna that fits (life.json gains "biomes", "build" and "climate")
- Creatures appear by **biome and landform**, not only by world type.
- Body shape follows the rules above: the codex card shows why
  ("g = 2.1: short thick legs", "tundra: round body, small ears").
- A food web on each site: plants → grazers → predators, with numbers that follow the
  10% rule (many grazers, few predators). The codex draws the pyramid from what you
  have seen.
- New creatures to fill gaps: forest canopy glider, grassland herd grazer, wetland
  wader, tundra burrower, canyon cliff nester, vent tube colony (ice moons: only
  as a **prediction** until found).

### D. Geography skills in the scene
- **Contours**: the orbit map can show contour lines; picking a plateau or a valley
  means reading them.
- **Latitude and longitude**: survey contracts give a site as coordinates
  ("30° N, 45° E"); the map has a grid.
- **Where does the water go?** Before a river site, the player traces downhill; ore
  bonuses for placer gravels and evaporite salts where real geology puts them.
- Contracts: "Find a delta below 200 m", "Land on a plateau above 2 km at 30° N",
  "Record three grassland grazers and one predator".

### Tiers
- **Support**: the game names the landform and biome; the codex explains each creature's
  shape in one line.
- **Core**: read contours and the grid yourself; the codex asks you to place a new
  creature on the energy pyramid.
- **Stretch**: predict the biome from latitude and height (lapse rate), predict
  where placer ore lies, estimate a predator count from the 10% rule, and
  explain a body shape from g and climate.

### Order
1. Landforms A (plateau, canyon, delta, dunes, glacier, volcano).
2. Biomes B and the BIOMES map layer.
3. Fauna C (life.json fields, placement, codex lines, food pyramid).
4. Skills D (contours, grid, contracts) and the tiers.
Tests for each step; screenshots on Earth-like, desert and ice worlds.

## Sources
- Whittaker biomes: https://serc.carleton.edu/eslabs/weather/4a.html, https://en.wikipedia.org/wiki/Biome
- 10% rule: https://education.nationalgeographic.org/resource/energy-flow-and-10-percent-rule/, https://en.wikipedia.org/wiki/Ecological_efficiency
- Square–cube law and gravity: https://www.xenology.info/Xeno/11.2.htm, https://van.physics.illinois.edu/ask/listing/16793
- Bergmann's and Allen's rules: https://en.wikipedia.org/wiki/Allen%27s_rule, https://pmc.ncbi.nlm.nih.gov/articles/PMC9968716
- Kleiber's law: https://en.wikipedia.org/wiki/Kleiber%27s_law
- Vents and ocean moons: https://oceanservice.noaa.gov/facts/extreme.html, https://astrobiology.nasa.gov/news/life-in-the-extreme-hydrothermal-vents/
