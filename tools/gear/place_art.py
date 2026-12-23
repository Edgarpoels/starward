"""Put the owner's other Gemini pictures (sets C and D1-D4) in place:  python3 tools/gear/place_art.py SHEETDIR
Then:  for s in FLOOR WALL TRIM ROOF: python3 tools/env/derive_maps.py assets/env/tex/STARPORT-$s.jpg --out assets/env/tex/derived --fmt jpg --size 512"""
import os
import sys
import numpy as np
from PIL import Image
S = sys.argv[1]
os.chdir(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
os.makedirs("assets/colonies", exist_ok=True)


def get(n):
    return Image.open(os.path.join(S, n + ".jpg")).convert("RGB")


def jpg(im, path, w):
    im.resize((w, round(im.height * w / im.width)), Image.LANCZOS).save(path, quality=88, optimize=True)


for d, s in (("D1", "FLOOR"), ("D2", "WALL"), ("D3", "TRIM"), ("D4", "ROOF")):
    jpg(get(d), "assets/env/tex/STARPORT-%s.jpg" % s, 1024)
jpg(get("federation"), "art/gemini/intro/federation.jpg", 1600)
jpg(get("federation_fall"), "art/gemini/intro/federation_fall.jpg", 1600)
jpg(get("recruit_office"), "assets/depot/recruit_office.jpg", 1280)
jpg(get("memorial"), "assets/colonies/memorial.jpg", 1280)
c = get("colonies")
jpg(c.crop((0, 0, c.width // 2 - 6, c.height)), "assets/colonies/dome.jpg", 720)
jpg(c.crop((c.width // 2 + 6, 0, c.width, c.height)), "assets/colonies/open.jpg", 720)
f = get("fighters_alien")
for i, n in enumerate(["krellid", "sylvari", "vaurak", "aethel", "oort", "krellid_2"]):
    x, y = [45, 861, 1679][i % 3], [41, 853][i // 3]
    f.crop((x, y, x + 770, y + 770)).resize((256, 256), Image.LANCZOS).save("assets/portraits/fighter_%s.png" % n, optimize=True)
k = get("colony_kit")
a = np.asarray(k).astype(float)
bg = np.median(np.concatenate([a[:20].reshape(-1, 3), a[-20:].reshape(-1, 3)]), 0)
from PIL import ImageDraw
m = k.copy()
for p in ((0, 0), (k.width - 1, 0), (0, k.height - 1), (k.width - 1, k.height - 1)):
    ImageDraw.floodfill(m, p, (255, 0, 255), thresh=34)
al = Image.fromarray(((np.asarray(m) != (255, 0, 255)).any(-1) * 255).astype("uint8"))
k.putalpha(al)
k = k.crop(al.getbbox())
k.thumbnail((184, 184), Image.LANCZOS)
o = Image.new("RGBA", (192, 192))
o.paste(k, ((192 - k.width) // 2, (192 - k.height) // 2))
o.save("assets/depot/product_colony_kit.png", optimize=True)
