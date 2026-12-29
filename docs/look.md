# How a place should look: the check list

Render it, look at the picture, tick the list, fix what fails, render again. Do this before showing the owner. First used on Mars (28 December).

1. **Materials.** Rock looks like rock, sand like sand. Sharp when the rover is still, no blur, no smears down cliffs, no repeat you can spot.
2. **It belongs there.** The colours fit the world. Nothing from another place (grey cobbles on red Mars).
3. **One sun.** Every shadow falls the same way, from the ground, the rocks, the lander and the rover. Shaded sides are cooler, not black.
4. **Things stand on the ground.** Every object has a shadow that starts at its feet.
5. **The landform reads.** You can tell a slope, a hollow and a crest at a glance: it matters for driving.
6. **Life.** Something moves a little: dust, light, plants.
7. **Readable.** Rover, ore, labels and buttons stand out, also on a phone (`--touch --touchdpi=1.75`).
8. **True.** The science is right (Mars by day has a dusty sky, not stars).
9. **Light enough.** Compare the time for a frame before and after on the same view; aim for under 15% more. New pictures under 1 MB for each place.

## Scanned ground (`_scan_look` in `RoverSurface`, `scan_ground` in `ground.gdshaderinc`)

**At most 8 pictures of our own in one shader** (phones; `test_shader_limits`). More came out black on the owner's tablet. `tools/check/live_check.sh` now has a phone's limit too.
- `LOOKS` has one look for each kind of world (desert, rock, carbon, ice_shell, geyser, volcanic, hazy), here and round other stars. Worlds with grass and
  forest keep their old ground. The world's own painting gives the colour, the scans give the detail, so three packs serve them all.
- `GREY` takes a borrowed painting's colour out: only Europa has Europa's rust. Canyon layers (`strata`) are drawn from the height, so they stay sharp.
- Patterns fit a whole number of times across a site (`fit`), so worlds drawn whole join up east to west.
- Pictures: `assets/surface/scan/`, about 2 MB in all, from Poly Haven (CC0, free for any use). desert: dry_ground_rocks, rock_boulder_cracked, rocks_ground_02;
  moon: moon_03, rock_surface, moon_meteor_02; ice: moon_01, marble_cliff_05, marble_rock_03 (the snow scans have boot prints in them); boulders:
  namaqualand_boulder_02 to 06. Made by `tools/surface/pack_scan.py` and `tools/surface/render_rocks.gd`; the originals are not kept here.
- The small stones are only to look at: the wheels ignore them. The boulders are the same ones as before, in the same places.
- 28 December, no graphics card: 52 ms a frame before, 59 ms after (14% more). Not measured on a real phone.
