#!/usr/bin/env python3
"""Folds Poly Haven ground scans (CC0), three at a time, into small pictures for ground.gdshaderinc.
  python3 tools/surface/pack_scan.py FOLDER      -> assets/surface/scan/desert.png, moon.png, ice.png
FOLDER holds <name>_d.jpg (colour), <name>_n.jpg (normal, OpenGL), <name>_ao.jpg, 1k each.
Red = open ground, green = bare rock (or cracked ice), blue = loose stones (little craters, broken ice). Each is brightness only, 0.5 = average, with the
surface's one sun already falling on every bump, so the game needs one picture and no lighting sums."""
import sys, os, numpy as np
from PIL import Image
if sys.argv[1] == "--grey-rocks":
    # after render_rocks.gd, once: takes most of the desert orange out, so each world can colour the boulders its own way
    p = "assets/surface/scan/rocks.png"
    a = np.asarray(Image.open(p).convert("RGBA")).astype(float)
    m = a[..., 3] > 200
    avg = a[..., :3][m].mean(0)
    g = 0.55 * (a[..., :3] @ [0.35, 0.45, 0.2])[..., None] + 0.45 * a[..., :3] / avg * avg.mean()
    a[..., :3] = np.clip(g * 150 / g[m].mean(), 0, 255)
    Image.fromarray(a.astype(np.uint8)).save(p, optimize=True)
    sys.exit()
F, N = sys.argv[1], 512
#        scan, how strong its bumps are, how strong its light and dark patches are
PACKS = {
    "desert": (("dry_ground_rocks", 1.5, 1.1), ("rock_boulder_cracked", 1.7, 1.15), ("rocks_ground_02", 1.4, 0.75)),
    "moon": (("moon_03", 2.2, 0.8), ("rock_surface", 2.8, 0.7), ("moon_meteor_02", 2.6, 0.8)),
    "ice": (("moon_01", 1.3, 0.8), ("marble_cliff_05", 1.8, 1.1), ("marble_rock_03", 1.0, 0.7)),
}
SUN = np.array([-0.70, 0.15, 0.62]); SUN /= np.linalg.norm(SUN)      # RoverSurface.SCAN_SUN
os.makedirs("assets/surface/scan", exist_ok=True)
for pack, scans in PACKS.items():
    out = []
    for name, bump, tone in scans:
        rd = lambda k: np.asarray(Image.open(f"{F}/{name}_{k}.jpg").convert("RGB"), dtype=np.float32) / 255.0
        d = (rd("d") ** 2.2) @ np.array([0.3, 0.5, 0.2], np.float32)
        n = rd("n") * 2 - 1
        v = np.stack([n[..., 0] * bump, -n[..., 1] * bump, n[..., 2]], -1)      # OpenGL green points up the picture, our y runs down it
        v /= np.linalg.norm(v, axis=-1, keepdims=True)
        lit = np.clip(v @ SUN, 0, None) / SUN[2]
        big = np.asarray(Image.fromarray(d).resize((8, 8), Image.BOX).resize(d.shape[::-1], Image.BICUBIC))
        d = d / (0.35 * d.mean() + 0.65 * big)                                   # no large blotches: they would show the repeat
        c = (d ** tone) * (0.25 + 0.75 * lit) * rd("ao")[..., 0]
        c = np.asarray(Image.fromarray(c.astype(np.float32)).resize((N, N), Image.LANCZOS))
        out.append(np.clip((np.clip(c, 0, None) / c.mean()) ** (1 / 1.4) * 0.5, 0, 1))
    Image.fromarray((np.stack(out, -1) * 255 + 0.5).astype(np.uint8)).save(f"assets/surface/scan/{pack}.png", optimize=True)
