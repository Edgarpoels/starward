"""Split a 2x2 Gemini sheet of planets on black into four round RGBA globes.
usage: split_globes.py sheet.jpg out_dir name_tl name_tr name_bl name_br"""
import sys, os
from PIL import Image, ImageDraw, ImageFilter
sheet = Image.open(sys.argv[1]).convert("RGB")
out = sys.argv[2]
names = sys.argv[3:7]
W, H = sheet.size
for i, name in enumerate(names):
    if name == "-":
        continue
    qx, qy = (i % 2) * W // 2, (i // 2) * H // 2
    q = sheet.crop((qx, qy, qx + W // 2, qy + H // 2))
    g = q.convert("L").point(lambda v: 1 if v > 28 else 0)
    w, h = g.size
    px = g.load()
    cols = [sum(px[x, y] for y in range(0, h, 2)) for x in range(w)]
    rows = [sum(px[x, y] for x in range(0, w, 2)) for y in range(h)]
    lim = 0.04 * h / 2
    xs = [x for x in range(w) if cols[x] > lim]
    ys = [y for y in range(h) if rows[y] > lim]
    x0, x1, y0, y1 = xs[0], xs[-1], ys[0], ys[-1]
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    r = max(x1 - x0, y1 - y0) / 2
    box = (int(cx - r), int(cy - r), int(cx + r), int(cy + r))
    disc = q.crop(box).resize((512, 512), Image.LANCZOS).convert("RGBA")
    m = Image.new("L", (512 * 4, 512 * 4), 0)
    ImageDraw.Draw(m).ellipse((6, 6, 512 * 4 - 6, 512 * 4 - 6), fill=255)
    m = m.resize((512, 512), Image.LANCZOS)
    disc.putalpha(m)
    disc.save(os.path.join(out, name + ".png"))
    print(name, box)
