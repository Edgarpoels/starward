"""Cut an NxN sheet of things on black into RGBA sprites (black becomes transparent).
usage: split_grid.py sheet.png n out_dir prefix"""
import sys, os
from PIL import Image, ImageFilter
sheet = Image.open(sys.argv[1]).convert("RGB")
n = int(sys.argv[2]); out = sys.argv[3]; pre = sys.argv[4]
W, H = sheet.size
for k in range(n * n):
    cx, cy = (k % n) * W // n, (k // n) * H // n
    c = sheet.crop((cx, cy, cx + W // n, cy + H // n))
    L = c.convert("L")
    a = L.point(lambda v: 0 if v < 14 else (255 if v > 40 else int((v - 14) * 255 / 26)))
    a = a.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    rgba = c.convert("RGBA"); rgba.putalpha(a)
    bb = a.point(lambda v: 255 if v > 60 else 0).getbbox()
    if bb:
        pad = 4
        rgba = rgba.crop((max(0, bb[0] - pad), max(0, bb[1] - pad), min(c.width, bb[2] + pad), min(c.height, bb[3] + pad)))
    rgba.save(os.path.join(out, "%s_%d.png" % (pre, k)))
    print(k, rgba.size)
