#!/usr/bin/env python3
"""Folds three Poly Haven ground scans (CC0) into one small picture for ground.gdshader.
  python3 tools/surface/pack_scan.py FOLDER      -> assets/surface/scan/ground_scan.png
FOLDER holds <name>_d.jpg (colour), <name>_n.jpg (normal, OpenGL), <name>_ao.jpg, 1k each.
Red = stony dirt, green = cracked rock, blue = loose stones. Each is brightness only, 0.5 = average, with the
surface's one sun already falling on every bump, so the game needs one picture and no lighting sums."""
import sys, os, numpy as np
from PIL import Image
F, N = sys.argv[1], 512
SUN = np.array([-0.70, 0.15, 0.62]); SUN /= np.linalg.norm(SUN)      # RoverSurface.SCAN_SUN
out = []
for name, bump, tone in (("dry_ground_rocks", 1.5, 1.1), ("rock_boulder_cracked", 1.7, 1.15), ("rocks_ground_02", 1.4, 0.75)):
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
os.makedirs("assets/surface/scan", exist_ok=True)
Image.fromarray((np.stack(out, -1) * 255 + 0.5).astype(np.uint8)).save("assets/surface/scan/ground_scan.png", optimize=True)
