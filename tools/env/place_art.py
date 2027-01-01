"""Shrink the new paintings (made for this project with Gemini by the picture chat, 30 Dec 2026) into assets/bridge.
   python tools/env/place_art.py <folder with the originals>"""
import os, sys
from PIL import Image
src, out = sys.argv[1], "assets/bridge"
os.makedirs(out, exist_ok=True)
SIZE = {"bridge": 1920, "quarters": 1600, "mars_computer": 1280, "director": 512, "port_mark": 512, "hail_miner": 512}
for f in sorted(os.listdir(src)):
    name, ext = os.path.splitext(f)
    if ext.lower() not in (".jpg", ".jpeg", ".png"): continue
    im = Image.open(os.path.join(src, f)).convert("RGB")
    w = SIZE.get(name, 720)
    im = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)
    im.save(f"{out}/{name}.jpg", quality=86, optimize=True)
    print(name, im.size, os.path.getsize(f"{out}/{name}.jpg") // 1024, "KB")
