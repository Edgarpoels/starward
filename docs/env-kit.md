# Environment kit: ship decks and space dungeons in the Rain Hollow look

Modular 3D pieces for the boarding decks and the SpaceDungeon ruins, built from code in Blender on
the game's 2 m grid, with a material pipeline that takes the owner's Gemini colour textures as a
file drop. Contact sheet: `docs/envkit-styles.png`; old vs new: `docs/envkit-before-after.png`.

## 1. What the gl_compatibility renderer really does (Godot 4.3)

Measured, not guessed: `tools/env/probe_compat.gd` renders each feature on and off into a
SubViewport and compares the frames (llvmpipe, OpenGL 4.5 core, Mesa 25.2, under xvfb).
Run: `xvfb-run -a godot --path . --script tools/env/probe_compat.gd`.

| Feature | Result | Notes / what the kit does |
| --- | --- | --- |
| Normal maps (StandardMaterial3D) | works (28% of pixels change) | used on every surface |
| Roughness value / roughness texture | works | per-pixel roughness from derive_maps (wet = smoother) |
| Metallic | works | per style and surface (EnvMaterials.LOOK) |
| ORMMaterial3D (packed AO/rough/metal) | works | the kit uses separate maps (simpler file drop), ORM is an option |
| AO texture | works, **ambient light only** | `ao_light_affect` has no effect; contact darkness is baked into vertex colour instead |
| Triplanar UVs | works | not needed: the kit has box-projected UVs at one tile per 2 m |
| Height map / parallax | works | not used (cost on phones) |
| Decals | **no effect** | grime and wetness are baked into textures and vertex colour |
| Glow (bloom) | works | bulbs, glow strips, lava |
| Depth fog | works | |
| Height fog (`fog_height_density`) | works | haze settling into the drops |
| SSAO | **no effect** | baked AO: vertex colour (ray-cast in Blender) + AO maps + blob shadows under the crew |
| SSR | **no effect** | wet sheen from low roughness and lamp speculars |
| Volumetric fog | **no effect** | additive light-cone meshes under lamps, soft haze sheets in drops |
| Shadows: omni, spot, directional | all work | lamps' spot keys cast shadows (off on phones is the integrator's call) |
| Spot light projector (cookie) | **no effect** | the spill is shaped by spot angle/attenuation + a small omni for the housing |
| ReflectionProbe | works (renders) | tried in look round 4: a probe of a dark room only darkened the floor; rejected, `EnvKit.room_probe` kept |
| Sky / environment reflections | works | |
| Vertex colour as albedo | works | carries the baked AO |
| Custom spatial shaders | work | the light-cone shader |
| LightmapGI | class exists; baking is editor-only | not measurable headless; not used. No GI: a faint "bounce" omni under each lamp fakes it |
| Lights per object | max 8 (`rendering/limits/opengl/max_lights_per_object`), 32 renderable | each lamp is 3 lights (key spot, housing omni, bounce omni): keep ≤ 2 lamps reaching any one piece, or drop the bounce on phones |

## 2. The pieces (`tools/env/env_kit.py`)

`/opt/bl/bin/python -I tools/env/env_kit.py [--style=mine,brig] [--report]` writes
`assets/env/<style>/kit.glb`, one node per piece. Units metres; Godot axes:

| Piece | Origin / extent |
| --- | --- |
| `floor` | one tile (−1..1 in x and z), walking surface y = 0; plates/stones/scales... with real gaps |
| `floor_grate` | frame + grate bars, a 0.55 m pit below with pipes (and a light strip in some styles) |
| `wall`, `wall_b` (variant: screen / barred window / missing panels / niche...) | along x −1..1, centred on the tile edge, two-sided, `WALL_H` 2.5 m, ~0.3 m thick |
| `wall_corner` | a post on a tile corner |
| `doorway` | frame for a 1.24 × 2.12 m opening, status light over it |
| `door` | one sliding leaf (two make a door, centred ±0.31 m when shut, as Ship3D.set_door expects) |
| `wall_broken` | wall torn to a jagged line, rubble at its foot, bent rods |
| `wall_sill` | the 0.32 m sill the cutaway leaves; the wall sinks into it |
| `pillar` | on a point, style shaped (timber prop, stone column, root bundle, crystal, basalt...) |
| `beam` | hangs down from y = 0, along x |
| `pipe_run`, `cable_bundle` | wall face at z = 0, out to +z |
| `gantry` | one tile span along x, 1.4 m deck, railings, truss; posts at x = −1 and 0 so spans chain |
| `drop_lip` | edge of floor over a drop: floor on +z, torn plates/rock 2.5 m down on −z |
| `lamp` | wall lamp: bracket at the wall face, head 0.4 m out (+z); bulb mesh + additive light cone |
| `lamp_hang` | hangs 0.8 m from y = 0, bulb + light cone; the lights are added in Godot (`EnvKit.lamp`) |

Every hard edge is chamfered; UVs are a box projection at one texture tile per 2 m (neighbours
line up across the grid); vertex colour holds AO ray-cast against the piece and the floor plus
grime at the foot of walls. Material slots by name: floor, wall, trim, dark, glow, bulb, cone,
wood, cable, hazard.

Styles and their silhouettes: **mine** (rock Voronoi walls, timber props and lintels, rusty iron
caps, plank gantry), **brig** (heavy riveted plates and straps, barred window, barred gate door),
**derelict** (buckled panels, missing panels with pipes behind, torn plates), **station** (clean
panels, light strip, screens, hazard foot), **temple** (staggered stone, cornice, plinths, glyph
niche; uses the ruins' Gemini stone), **terran** (big chamfered panels, handrail, hazard trim),
**vaurak** (angular scales whose lower points stand proud, spurs on caps and corners),
**krellid** (domed hex resin, blobby pillars, glowing pods), **sylvari** (rounded roots over the
walls, root arches and planked floors), **aethel** (faceted triangle panels, crystal prisms),
**oort** (overlapping patch panels, tubes and bolts), **pyre** (cracked basalt plates, lava in the
wall cracks, jagged caps).

Sizes and budgets (`--report`): every piece ≤ 1.8k triangles (gantry 1.66k, krellid wall_b 1.75k);
a whole style 7.3k–11.7k; a fully dressed 5 × 4 room (20 floors, 34 walls/sills, corners, doorway, pillars, lamps, pipes) 19k–56k triangles, krellid the heaviest (tested ≤ 60k).
GLBs: 0.66–1.08 MB per style, 9.2 MB for all twelve (only the styles in use load).

## 3. Materials (`tools/env/derive_maps.py`, `src/render/EnvMaterials.gd`)

`derive_maps.py IN.png [--out DIR] [--strength 3] [--rough 0.75] [--fmt png|jpg] [--tileable] [--size N]`
writes `<name>_normal`, `_rough`, `_ao` (PIL + numpy only; every filter wraps, so a tileable input
gives tileable maps; `--tileable` first makes a non-tiling picture tile and writes `<name>_tile`).

EnvMaterials looks for, in order: `assets/env/tex/<STYLE>-<SURF>.png|jpg|webp` (also
`<STYLE>-DECK-<SURF>`, `RUIN-<STYLE>-<SURF>`, lower case, and a `_tile` twin; an ALIAS style then falls back to its base style's files) → the ruins' stone for the temple →
`assets/env/tex/placeholder/<style>_<surf>.jpg`. Surfaces: FLOOR, WALL, TRIM (and WOOD for mine;
HAZARD shared). Maps are found beside the colour file or in `assets/env/tex/derived/`. A colour
file with no maps still works (normal made at load with `Image.bump_map_to_normal_map`, roughness
from the style, AO from the vertex colour); a file imported without mipmaps gets them at load.

**Gemini drop, step by step** (round 7: MINE-FLOOR.png, BRIG-WALL.png, VAURAK-DECK-FLOOR.png...):
1. put the files in `assets/env/tex/`
2. `/opt/bl/bin/python -I tools/env/derive_maps.py assets/env/tex/*.png` (add `--tileable` if a picture does not tile)
3. `godot --headless --path . --import`, then `/opt/bl/bin/python -I tools/env/fix_imports.py`, then `--import` again (VRAM compression + mipmaps)
4. if a texture shows more or less than 2 m of surface, set `uv` for that style in `EnvMaterials.LOOK`

**Round 7 drop (done):** `docs/envtex-round7.png` (each texture tiled 2×2), `docs/envtex-round7-deck.png`
(vaurak deck before/after, `--close`). `tools/env/prep_gemini.py` squares and sizes the Drive pictures
(floors 1024, walls/trims 512 JPG; the 4:1 TRIM strips are stacked four high so they keep their
shape), and takes out the step across any edge that did not wrap; maps were derived at 512 (floors)
and 256 (walls/trims) into `derived/` (`--size`). Slots: MINE/BRIG/DERELICT/STATION -FLOOR/-WALL/-TRIM;
DECK-<RACE> → `<RACE>-DECK-FLOOR` (race walls and trims stay placeholders: no art yet).
Styles without a kit of their own (`EnvMaterials.ALIAS`): **scavenger** (derelict meshes,
`SCAVENGER-DECK-FLOOR`; used by `--envkit=scavenger` or a ship whose race is "scavenger") and **fed**
(the Federation ruins, chosen by RuinExplore for a federation floor with the derelict theme: derelict
meshes, `RUIN-FED-FLOOR` / `RUIN-FED-WALL`, derelict trim). Not used: RUIN-FED-RUBBLE (a rubble-strewn
floor; the kit has one floor texture per style, no variant slot) and the four PROPS sheets (separate
isometric objects on magenta; the kit has no prop sprites, and decals do nothing on gl_compatibility).

Placeholders: `tools/env/make_placeholders.py` (numpy noise: plates, tread, rivets, rust, chipped
paint, grime blotches and drip streaks, Voronoi rock and basalt with lava veins, hex resin, scales,
facets, wood grain and bark). 512 px colour, 256 px maps, 7.3 MB.

## 4. EnvKit.gd (for integration)

* `EnvKit.build_grid(parent, style, walk, doors, {gantry, drops, seed, dress, broken})` builds
  floors (grates in "HALL" spaces), walls/variants/broken walls, doorways + door leaves, corner
  posts, sills, gantries (oriented by their neighbours), drop lips, shaft walls round drops, and
  pipes/cables on some walls, one MultiMesh per piece. Returns `{walls, doors, nodes}`.
* `EnvKit.cutaway(info, focus, cam_pos, delta)` sinks the walls between camera and focus into
  their sills (RuinStone's rule). `EnvKit.set_wall_height(info, h)` for views without a cutaway.
* `EnvKit.lamp(parent, style, "lamp"|"lamp_hang", xform, colour, energy, shadows)` adds the housing,
  a shadowed spot key, a housing omni, a bounce omni and the tinted light cone.
* `EnvKit.pit(parent, style, drops)` dark far floor, soft additive haze sheets at three depths, a
  glow light from below.
* `EnvKit.dress_deck(deck, L, style)` swaps a built Ship3D deck's plates, walls and doors for the
  kit (Ship3D.set_door keeps working with the new leaves). Opt-in flags: ruins
  `-- --ruindemo --envkit` (the floor's theme) or `--envkit=<style>`; boarding `--envkit` (ours
  terran, theirs their race; walls at half height since boarding has no cutaway).

## 5. Showcase and review

`tests/demo_envkit.tscn -- --envstyle=<style>|old` (old = the ship kit and one lamp per space, the
before picture). Locked comparison view: the game's camera (pitch 52°, fov 30°, zoom 1.6), same
layout, lamps and captain for every style. Scores on Meng To's sheet (composition /3, lighting /3,
materials /3, detail /1), derelict, one cause per round:

| Round | Change | Score | Kept |
| --- | --- | --- | --- |
| 0 | first render (camera too far, no zoom) | 3 | – |
| 1 | lock the view at the game zoom; soft haze sheets instead of flat pit planes | 4.5 | yes |
| 2 | enclose drops with shaft walls; less height fog | 5 | yes |
| 3 | stronger shaped lamps (spot 5, wider housing spill), captain into the pool | 6 | yes |
| 3b | pit haze 0.22 → 0.07 (the drop read as a blue pool, now as depth) | 6 | yes |
| 4 | reflection probe per room | 6 (darker floor) | **no** |
| 5 | wetter floors (rough 0.72 → 0.6), calmer accents (pyre, aethel) | 6.5 | yes |
| 6 | baked vertex AO actually exported (COLOR_0), foot grime on walls only | 6.5 (more depth, darker) | yes |
| 7 | aim wall lamps further into the room (48°, range 11) | 6.5, wall band lost light | **no** |

Kept: round 6, 6.5/10 (the build's GLBs are not byte-identical between Blender runs; the geometry is). What still falls short of Rain Hollow: the front half of a room falls to
black (no GI; only two practicals); every floor tile is the same mesh (rotations only), so the
plate grid repeats; placeholder textures are noise, not painted surfaces (the Gemini set should
lift materials most); walls are read mainly from their tops at this camera; no props or set
dressing beyond pipes/cables (crates, consoles, debris piles are the boarding chat's/Ship3D's);
the light cones are subtle; puddles are flat SpaceMood quads.

Untested: phones (Android APK) and web exports. The kit uses VRAM-compressed textures (ETC2/ASTC
are imported), shadowed spot lights and up to 3 lights per lamp; on phones turn lamp shadows off
and drop the bounce omni if frame time suffers.
