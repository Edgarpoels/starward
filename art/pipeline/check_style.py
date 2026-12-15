"""Starward style gate: every finished sprite must pass before it is used.
Usage: python -I check_style.py <art_dir>
Checks: only palette colours, alpha is 0 or 255, reports lone stray pixels."""
import sys, os, glob
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from snes_palette import PALETTE

PAL = {tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) for h in PALETTE}
bad_total = 0
for path in sorted(glob.glob(os.path.join(sys.argv[1], "*.png"))):
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    px = im.load()
    off_pal = half_alpha = strays = 0
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a not in (0, 255):
                half_alpha += 1
            if a == 255 and (r, g, b) not in PAL:
                off_pal += 1
            if a == 255 and 0 < x < w - 1 and 0 < y < h - 1:
                same = sum(px[x + dx, y + dy] == px[x, y] for dx in (-1, 0, 1) for dy in (-1, 0, 1)) - 1
                if same == 0:
                    strays += 1
    ok = off_pal == 0 and half_alpha == 0
    bad_total += 0 if ok else 1
    print(f"{'PASS' if ok else 'FAIL'}  {os.path.basename(path):12s} {w}x{h}  off-palette={off_pal}  half-alpha={half_alpha}  lone-pixels={strays}")
sys.exit(1 if bad_total else 0)
