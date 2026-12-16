"""Colour-match walk frames to the same figure's side view (dir2).
Usage: python match_walk.py art/figures_painted/<key> [...]"""
import sys, os
from PIL import Image

def mean(im):
    px = [p for p in im.getdata() if p[3] > 200]
    n = len(px) or 1
    return [sum(p[c] for p in px) / n for c in range(3)]

for d in sys.argv[1:]:
    ref = mean(Image.open(os.path.join(d, "dir2.png")).convert("RGBA"))
    for i in range(8):
        p = os.path.join(d, "walk%d.png" % i)
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGBA")
        m = mean(im)
        k = [ref[c] / max(m[c], 1) for c in range(3)]
        r, g, b, a = im.split()
        r, g, b = (ch.point(lambda v, kk=k[c]: min(255, int(v * kk))) for c, ch in enumerate((r, g, b)))
        Image.merge("RGBA", (r, g, b, a)).save(p)
    print(os.path.basename(d), [round(x, 2) for x in k])
