"""Cut a one-row walk sheet of N frames (figures may nearly touch) into walk0..N-1.png.
Cuts at the emptiest column near each k*W/N, keys out the background with cut_turnaround's
key_out, and trims. Usage: python cut_walk_row.py sheet.png out_dir [N]"""
import sys, os
from PIL import Image
from collections import deque

def key_out(fr):
    """white background -> transparent, flooding in from the edges so white inside the
    figure stays; a soft 1-px rim takes alpha from how white it is"""
    w, h = fr.size
    p = fr.load()
    white = lambda c: min(c[:3]) > 228 and max(c[:3]) - min(c[:3]) < 22
    bg = bytearray(w * h)
    q = deque()
    for x in range(w):
        q.append((x, 0)); q.append((x, h - 1))
    for y in range(h):
        q.append((0, y)); q.append((w - 1, y))
    while q:
        x, y = q.popleft()
        i = y * w + x
        if bg[i] or not white(p[x, y]):
            continue
        bg[i] = 1
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and not bg[ny * w + nx]:
                q.append((nx, ny))
    # white pockets the figure encloses (between the legs): pure white blobs of 30+ px
    pure = lambda c: min(c[:3]) > 238 and max(c[:3]) - min(c[:3]) < 14
    seen = bytearray(w * h)
    for y0 in range(h):
        for x0 in range(w):
            i0 = y0 * w + x0
            if bg[i0] or seen[i0] or not pure(p[x0, y0]):
                continue
            comp = []
            q = deque([(x0, y0)])
            seen[i0] = 1
            while q:
                x, y = q.popleft()
                comp.append(y * w + x)
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        j = ny * w + nx
                        if not seen[j] and not bg[j] and pure(p[nx, ny]):
                            seen[j] = 1
                            q.append((nx, ny))
            if len(comp) >= 30:
                for j in comp:
                    bg[j] = 1
    for y in range(h):
        for x in range(w):
            if bg[y * w + x]:
                p[x, y] = (0, 0, 0, 0)
            elif any(bg[yy * w + xx] for yy in (y - 1, y, y + 1) for xx in (x - 1, x, x + 1) if 0 <= xx < w and 0 <= yy < h):
                r, g, b, _ = p[x, y]
                a = int(255 * min(1.0, (255 - min(r, g, b)) / 90.0))
                p[x, y] = (r, g, b, max(a, 60))
    return fr

def drop_specks(fr, keep=400):
    """remove loose bits (a neighbour's boot tip) smaller than `keep` pixels"""
    w, h = fr.size
    p = fr.load()
    seen = bytearray(w * h)
    for y0 in range(h):
        for x0 in range(w):
            if seen[y0 * w + x0] or p[x0, y0][3] == 0:
                continue
            comp = []
            q = deque([(x0, y0)])
            seen[y0 * w + x0] = 1
            while q:
                x, y = q.popleft()
                comp.append((x, y))
                for nx in (x - 1, x, x + 1):
                    for ny in (y - 1, y, y + 1):
                        if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx] and p[nx, ny][3] > 0:
                            seen[ny * w + nx] = 1
                            q.append((nx, ny))
            if len(comp) < keep:
                for x, y in comp:
                    p[x, y] = (0, 0, 0, 0)
    return fr

def main():
    src, out = sys.argv[1], sys.argv[2]
    n = int(sys.argv[3]) if len(sys.argv) > 3 else 8
    im = Image.open(src).convert("RGB")
    w, h = im.size
    im.paste((255, 255, 255), (w - 30, h - 40, w, h))      # the mouse pointer parked in the corner
    px = im.load()
    def ink(x):
        return sum(1 for y in range(0, h, 2) if min(px[x, y]) < 225)
    cuts = [0]
    for k in range(1, n):
        c = int(k * w / n)
        r = int(w / n * 0.25)
        cuts.append(min(range(c - r, c + r), key=lambda x: (ink(x), abs(x - c))))
    cuts.append(w)
    os.makedirs(out, exist_ok=True)
    for k in range(n):
        fr = drop_specks(key_out(im.crop((cuts[k], 0, cuts[k + 1], h)).convert("RGBA")))
        bb = fr.getbbox()
        fr.crop(bb).save(os.path.join(out, "walk%d.png" % k))
        print(k, cuts[k], cuts[k + 1], bb)

if __name__ == "__main__":
    main()
