"""Stitch two 1568x726 captures of a Gemini sheet shown at page width.
Capture 1: overlay top=0. Capture 2: overlay scrolled so its bottom meets the window bottom
(fpos((Hcss-808)/808) where Hcss = 1745*h/w).
Usage: python stitch_any.py top.png bottom.png <sheet_w> <sheet_h> out.png"""
import sys
from PIL import Image
a = Image.open(sys.argv[1]).convert("RGB"); b = Image.open(sys.argv[2]).convert("RGB")
w, h = int(sys.argv[3]), int(sys.argv[4])
k = 726 / 808.0
H = round(1745 * h / w * k)
c = Image.new("RGB", (1568, H), a.getpixel((4, 4))); c.paste(a, (0, 0)); c.paste(b, (0, H - 726))
c.save(sys.argv[5]); print(c.size)
