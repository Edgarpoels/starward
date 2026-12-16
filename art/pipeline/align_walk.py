"""Steady the painted walk cycles.
Each walkN.png is cut tight, so frames differ in size: drawn at one height they squash, and
centred on their box the body slides about. This puts every frame of a figure on one canvas:
same scale, feet on the bottom edge, and the chest/head (the top 40% of the figure) on the
centre line. The canvas is 10% taller than the median figure, so the game draws it at
BODY_H / 0.9 with the feet on the floor.
Usage: python align_walk.py art/figures_painted/<key> [...]"""
import sys, os
from PIL import Image

def torso_x(im):
    w, h = im.size
    a = im.split()[3]
    top = int(h * 0.4)
    sx = n = 0
    px = a.load()
    for y in range(0, top, 2):
        for x in range(0, w, 2):
            if px[x, y] > 128:
                sx += x; n += 1
    return sx / n if n else w / 2

for d in sys.argv[1:]:
    fr = []
    for i in range(8):
        p = os.path.join(d, "walk%d.png" % i)
        if os.path.exists(p):
            im = Image.open(p).convert("RGBA")
            im = im.crop(im.getbbox())
            fr.append((p, im))
    if not fr:
        continue
    hs = sorted(im.size[1] for _, im in fr)
    hm = hs[len(hs) // 2]
    H = int(round(hm / 0.9))
    cx = [torso_x(im) for _, im in fr]
    left = max(c for c in cx)
    right = max(im.size[0] - c for (_, im), c in zip(fr, cx))
    half = int(max(left, right)) + 2
    for (p, im), c in zip(fr, cx):
        cv = Image.new("RGBA", (half * 2, H), (0, 0, 0, 0))
        cv.paste(im, (int(round(half - c)), H - im.size[1]), im)
        cv.save(p)
    print(os.path.basename(d), len(fr), "frames ->", (half * 2, H))
