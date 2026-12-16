"""Cut a Gemini turnaround sheet (rows of 8 figures on #00FF00) into transparent frames.
usage: python cut_turnaround.py <sheet.png> <out_root> <name_row1> [<name_row2> ...]
Frames go to <out_root>/<name>/dir0..dir7.png in the order front, front-left, left, back-left,
back, back-right, right, front-right."""
import sys, os
from PIL import Image

MAGENTA = os.environ.get("KEY") == "magenta"   # KEY=magenta for green-uniformed figures on #FF00FF

def green(p):
    if MAGENTA:
        return p[0] > 150 and p[2] > 150 and p[0] > p[1] * 1.6 and p[2] > p[1] * 1.6
    return p[1] > 150 and p[1] > p[0] * 1.4 and p[1] > p[2] * 1.4

def key_out(fr):
    """green -> transparent; remove green spill only on the rim (2 px from the background),
    so the dark green uniforms keep their colour"""
    p = fr.load(); w, h = fr.size
    bg = [[green(p[x, y][:3]) for x in range(w)] for y in range(h)]
    for y in range(h):
        for x in range(w):
            if bg[y][x]:
                p[x, y] = (0, 0, 0, 0); continue
            rim = any(bg[yy][xx] for yy in range(max(0, y - 2), min(h, y + 3)) for xx in range(max(0, x - 2), min(w, x + 3)))
            r, g, b, _ = p[x, y]
            if MAGENTA:
                if rim and min(r, b) > g + 30:
                    m = g + 30
                    p[x, y] = (min(r, max(m, b if r > b else r)), g, min(b, max(m, r if b > r else b)), 255)
                continue
            if rim and g > max(r, b):
                p[x, y] = (r, max(r, b), b, 200 if g > max(r, b) + 60 else 255)

def runs(flags, minlen):
    out, s = [], None
    for i, f in enumerate(flags + [False]):
        if f and s is None: s = i
        if not f and s is not None:
            if i - s >= minlen: out.append((s, i))
            s = None
    return out

def main():
    src, root, names = sys.argv[1], sys.argv[2], sys.argv[3:]
    im = Image.open(src).convert("RGB"); W, H = im.size; px = im.load()
    rows = runs([any(not green(px[x, y]) for x in range(0, W, 2)) for y in range(H)], 40)
    # join row pieces separated by tiny gaps (antennae etc.)
    merged = []
    for a, b in rows:
        if merged and a - merged[-1][1] < 12: merged[-1] = (merged[-1][0], b)
        else: merged.append((a, b))
    rows = [r for r in merged if r[1] - r[0] > H / (len(names) * 3)]
    print("rows", rows)
    for name, (y0, y1) in zip(names, rows):
        cols = runs([any(not green(px[x, y]) for y in range(y0, y1, 2)) for x in range(W)], 15)
        cm = []
        for a, b in cols:
            if cm and a - cm[-1][1] < 6: cm[-1] = (cm[-1][0], b)
            else: cm.append((a, b))
        print(name, len(cm), "figures")
        os.makedirs(os.path.join(root, name), exist_ok=True)
        prefix = os.environ.get("PREFIX", "dir")    # PREFIX=walk for a walk-cycle row
        for i, (a, b) in enumerate(cm[:8]):
            fr = im.crop((a, y0, b, y1)).convert("RGBA"); p = fr.load()
            key_out(fr)
            fr.crop(fr.getbbox()).save(os.path.join(root, name, "%s%d.png" % (prefix, i)))

main()
