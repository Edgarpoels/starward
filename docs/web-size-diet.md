# Web size diet, 22 December 2026

The web game file (`index.pck`) was 309 MB on the live site (92 MB on 17 Dec). Too heavy for phones.

Estimated from Godot's imported files (the same data the export packs), plus about 3 MB of scripts and data:

| Step | Estimate |
|---|---|
| Start | 307 MB |
| Paintings, sheets, portraits, backdrops, 3D colour maps: lossless → lossy WebP, quality 0.8 | 195 MB |
| Sounds and ambience: PCM → QOA (Godot's own compressed WAV, no file renames) | (in the line above) |
| Painted figures (`art/figures_painted`, used by no code) left out of every export | (in the line above) |
| Character models: no automatic LOD copies or shadow meshes; rooms: no shadow meshes | 158 MB |
| Deck colour maps: VRAM (stored twice, desktop + phone) → lossy WebP 0.8 | (in the line above) |
| Deck AO and roughness maps → lossy 0.8; cut-out crew parts over 16 KB → lossy 0.85 | 127 MB |
| Deck normal maps → lossy 0.9 | **about 112 MB + 3 MB** |

Rules kept:
- Files under 16 KB, UI and pixel art stay lossless. The 2D normal maps (rover, lander) stay lossless.
- `art/3d/rooms` is still loaded by the ruins (Ship3D), so it stays in.
- `assets/deckcrew` is still used by the starport and the fighters, so it stays in.

Looks the same: renders of the ruin, boarding, starport, title and rover, before and after, differ by
40–48 dB PSNR (title identical). Zoomed crops: `docs/web-diet-before-after.jpg` (left before, right after).

Trade-off: textures that were VRAM-compressed are now decoded to full size on the GPU. A scene uses only
its own deck set, so this is tens of MB of GPU memory. On phones without S3TC the old textures were
decoded too.

23 December: the new art (starport paintings, weapons, armour, intro halls, colonies) came in lossless again; 89 files
set to lossy (0.8, cut-outs 0.85, normal maps 0.9): estimate 133.7 → 125.5 MB, stills before and after at 40 dB or better.
Every new picture over 16 KB needs `compress/mode=1` in its `.import`. Check with `tools/dev/pcksize.py`.

Not measured here: the real `index.pck` (no web export templates on this machine). The publish workflow
prints `ls -la build/web` after export.
