# Graphics improvement pack, for another game

The owner asked for this to be passed on (28 December). It is information: agree with the owner what to start on, and publish nothing without their yes.
Starward is made in Godot. In another engine the pictures, the check list and the Python and Node tools carry over; the shader and scene code are only a pattern.

## 1. The check list (branch `claude/mars-look`, `docs/look.md`)
Render it, look at the picture, tick the list, fix, render again, and only then show the owner.
- Materials look like what they are: sharp when still, no smears, no repeat you can spot. The colours fit the place.
- One sun: every shadow falls the same way; shaded sides are cooler, not black.
- Everything has a shadow that starts at its feet. Nothing floats.
- The shape of the land reads at a glance. Something moves a little: dust, light, plants.
- People, labels and buttons stand out, also on a phone. The science or history is right.
- Time a frame before and after on the same view: under 15% more. New pictures under 1 MB for each place.

## 2. Scanned ground (same branch)
Real ground from Poly Haven (polyhaven.com; CC0, free, no account). Take the 512 px versions, not 4K. Your own painting gives the colour, the scan gives the detail.
Pattern: `scan_ground` in `ground.gdshader`, `_scan_look` in `RoverSurface.gd`. Packing: `tools/surface/pack_scan.py`. Our pictures: `assets/surface/scan` (desert, ice, moon, rocks; 2 MB).
Cost for us: 52 to 59 ms a frame without a graphics card. Not measured on a real phone.

## 3. Characters (branch `claude/drive-and-distance`, `tools/figures/README.md`)
Tools that fit a ready-made character on the Mixamo skeleton to our skeleton, slim it (186,000 to 30,000 triangles) and clean the face and hands. No Blender. For another skeleton, change the bone names in `fit.py`.
- Take out the hidden skin inside: it shows as black marks. Keep most triangles for the face and hands.
- Soft light on skin, not cartoon light. Tint uniforms lightly.
- Hands open at ease, fists in a fight, closed round a weapon (`_fingers` in `src/render/Fighter3D.gd`).
- **OpenGame characters are free inside your own games but may not be passed on: never in a public repo or a download.** The files are not here.
Tried on two characters, never on a phone.
