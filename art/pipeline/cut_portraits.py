"""Cut a Gemini 2x2 portrait sheet (flat #00FF00 background) into 4 portraits.

usage: python cut_portraits.py sheet.jpg out_prefix [size]
Writes out_prefix_0..3.png (RGBA, square, transparent background).
Finds the green gutter nearest the middle in each direction, keys out the
green with a soft edge and removes green spill.
"""
import sys
from PIL import Image


def is_green(p):
    r, g, b = p[:3]
    return g > 150 and g > r * 1.35 and g > b * 1.35


def gutter(img, axis):
    w, h = img.size
    px = img.load()
    n = w if axis == 0 else h
    m = h if axis == 0 else w
    best, best_score = n // 2, -1
    for k in range(int(n * 0.35), int(n * 0.65)):
        g = 0
        for j in range(0, m, 4):
            p = px[k, j] if axis == 0 else px[j, k]
            g += is_green(p)
        if g > best_score or (g == best_score and abs(k - n // 2) < abs(best - n // 2)):
            best, best_score = k, g
    return best


def key(cell):
    cell = cell.convert("RGBA")
    px = cell.load()
    w, h = cell.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            lead = g - max(r, b)
            if g > 120 and lead > 60:
                px[x, y] = (r, g, b, 0)
            elif lead > 20:
                # soft edge, and pull the green spill back to grey
                a2 = int(255 * (1.0 - (lead - 20) / 40.0))
                g2 = max(r, b)
                px[x, y] = (r, g2, b, max(0, min(255, a2)))
    return cell


def bbox_alpha(cell):
    return cell.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox()


def main():
    src, out = sys.argv[1], sys.argv[2]
    size = int(sys.argv[3]) if len(sys.argv) > 3 else 256
    img = Image.open(src).convert("RGB")
    w, h = img.size
    gx, gy = gutter(img, 0), gutter(img, 1)
    boxes = [(0, 0, gx, gy), (gx, 0, w, gy), (0, gy, gx, h), (gx, gy, w, h)]
    for i, b in enumerate(boxes):
        cell = key(img.crop(b))
        bb = bbox_alpha(cell)
        if bb:
            cell = cell.crop(bb)
        cw, ch = cell.size
        side = max(cw, ch)
        sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        sq.paste(cell, ((side - cw) // 2, side - ch))     # sit on the bottom edge (shoulders)
        sq.resize((size, size), Image.LANCZOS).save("%s_%d.png" % (out, i))
        print("wrote %s_%d.png from %s" % (out, i, b))


if __name__ == "__main__":
    main()
