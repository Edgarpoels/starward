"""Bright starport textures (floor, wall, trim, roof), drawn here until the owner's Gemini set D arrives.
  /opt/bl/bin/python tools/env/make_starport.py          -> assets/env/tex/STARPORT-*.jpg (all tile)
A Gemini picture replaces one by taking its file name; then run tools/env/derive_maps.py on it."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets/env/tex")
N = 1024
SS = 2
rng = np.random.default_rng(7)


def noise(n, cells, seed):
    """smooth noise that wraps round, 0..1"""
    r = np.random.default_rng(seed)
    acc = np.zeros((n, n))
    amp = 1.0
    for c in cells:
        g = r.random((c, c))
        x = np.arange(n) * c / n
        i = x.astype(int)
        f = x - i
        f = f * f * (3 - 2 * f)
        a = g[i % c][:, i % c]
        b = g[i % c][:, (i + 1) % c]
        d = g[(i + 1) % c][:, i % c]
        e = g[(i + 1) % c][:, (i + 1) % c]
        fx, fy = f[None, :], f[:, None]
        acc += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (d * (1 - fx) + e * fx) * fy)
        amp *= 0.55
    acc -= acc.min()
    return acc / acc.max()


def canvas(col):
    im = Image.new("RGB", (N * SS, N * SS), col)
    return im, ImageDraw.Draw(im)


def plate(d, x0, y0, x1, y1, col, r=14, gap=4, seam=None):
    """a bevelled plate: light top-left edge, dark bottom-right edge"""
    k = SS
    b = [(x0 + gap) * k, (y0 + gap) * k, (x1 - gap) * k, (y1 - gap) * k]
    hi = tuple(min(255, int(c * 1.13 + 12)) for c in col)
    lo = tuple(int(c * 0.72) for c in col)
    d.rounded_rectangle(b, r * k, fill=lo)
    d.rounded_rectangle([b[0], b[1], b[2] - 3 * k, b[3] - 3 * k], r * k, fill=hi)
    d.rounded_rectangle([b[0] + 3 * k, b[1] + 3 * k, b[2] - 3 * k, b[3] - 3 * k], r * k, fill=col)


def finish(im, name, grime=0.12, seed=1, q=90):
    a = np.asarray(im.resize((N, N), Image.LANCZOS)).astype(float)
    n1 = noise(N, [4, 8, 16, 32], seed)[..., None]
    n2 = noise(N, [64, 128, 256], seed + 9)[..., None]
    a *= 1.0 - grime * (n1 - 0.35).clip(0) - 0.05 * n2 + 0.02
    Image.fromarray(a.clip(0, 255).astype("uint8")).save(os.path.join(OUT, name + ".jpg"), quality=q)
    print(name, "mean", round(a.mean() / 255, 2))


def floor():
    im, d = canvas((150, 122, 74))                       # brass shows in the seams
    h = N // 2
    tones = [(196, 193, 184), (206, 203, 194), (201, 197, 187), (191, 189, 182)]
    for j in range(2):
        for i in range(2):
            x, y = i * h, j * h
            c = tones[(i + 2 * j) % 4]
            plate(d, x, y, x + h, y + h, c, 22, 5)
            if (i + j) % 2 == 0:                          # a smooth plate with a ring and a light
                cx, cy = (x + h / 2) * SS, (y + h / 2) * SS
                for r, col in ((74, (150, 122, 74)), (68, (182, 180, 172)), (30, (150, 122, 74)), (24, (214, 240, 250))):
                    d.ellipse([cx - r * SS, cy - r * SS, cx + r * SS, cy + r * SS], fill=col)
            else:                                         # a non-slip plate: rows of small studs
                for v in range(9):
                    for u in range(9):
                        cx, cy = (x + 72 + u * 46) * SS, (y + 72 + v * 46) * SS
                        r = 9 * SS
                        d.ellipse([cx - r + 3, cy - r + 3, cx + r + 3, cy + r + 3], fill=(150, 148, 141))
                        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(218, 215, 206))
            for sx in (0, 1):
                for sy in (0, 1):
                    cx, cy = (x + (34 if sx == 0 else h - 34)) * SS, (y + (34 if sy == 0 else h - 34)) * SS
                    d.ellipse([cx - 7 * SS, cy - 7 * SS, cx + 7 * SS, cy + 7 * SS], fill=(120, 116, 106))
    finish(im, "STARPORT-FLOOR", 0.16, 3)


def wall():
    """2.5 m tall: ceiling at the top, floor at the bottom; repeats every 2 m along"""
    im, d = canvas((120, 118, 108))
    cream, olive, brass = (222, 217, 202), (104, 122, 88), (190, 152, 84)
    h = N // 2
    for i in range(2):
        x = i * h
        plate(d, x, 26, x + h, 330, cream, 30, 7)
        plate(d, x, 330, x + h, 560, (212, 206, 190), 24, 7)
        d.rectangle([(x + 60) * SS, 372 * SS, (x + h - 60) * SS, 384 * SS], fill=(90, 86, 78))
        if i == 0:                                       # a grille
            for k in range(7):
                yy = 412 + k * 17
                d.rounded_rectangle([(x + 110) * SS, yy * SS, (x + h - 110) * SS, (yy + 9) * SS], 4 * SS, fill=(92, 92, 86))
        else:                                            # a small lit panel
            d.rounded_rectangle([(x + 130) * SS, 408 * SS, (x + h - 130) * SS, 526 * SS], 12 * SS, fill=(60, 66, 64))
            d.rounded_rectangle([(x + 140) * SS, 418 * SS, (x + h - 140) * SS, 516 * SS], 8 * SS, fill=(120, 200, 222))
            for k in range(4):
                d.rectangle([(x + 156) * SS, (434 + k * 19) * SS, (x + 220 + (k * 53) % 120) * SS, (440 + k * 19) * SS], fill=(226, 250, 255))
        plate(d, x, 600, x + h, 900, olive, 18, 7)
        for sx in (36, h - 36):
            for yy in (636, 864):
                d.ellipse([(x + sx - 9) * SS, (yy - 9) * SS, (x + sx + 9) * SS, (yy + 9) * SS], fill=brass)
        d.rounded_rectangle([(x + 90) * SS, 690 * SS, (x + h - 90) * SS, 810 * SS], 14 * SS, outline=(74, 90, 62), width=6 * SS)
    d.rectangle([0, 0, N * SS, 24 * SS], fill=(250, 240, 214))        # a light cove under the ceiling
    for y0, y1, c in ((564, 598, brass), (904, 926, brass), (926, N, (70, 74, 70))):
        d.rectangle([0, y0 * SS, N * SS, y1 * SS], fill=c)
    d.rectangle([0, 568 * SS, N * SS, 574 * SS], fill=(236, 206, 140))
    d.rectangle([0, 940 * SS, N * SS, 952 * SS], fill=(130, 214, 240))      # floor-level guide light
    finish(im, "STARPORT-WALL", 0.10, 11)


def trim():
    im, d = canvas((96, 110, 82))
    y = 0
    for hgt, c in ((150, (196, 158, 90)), (212, (112, 130, 96)), (150, (206, 170, 100)), (212, (120, 138, 104)), (150, (196, 158, 90)), (150, (204, 198, 182))):
        plate(d, -40, y, N + 40, y + hgt, c, 6, 3)
        for k in range(8):
            cx, cy = (64 + k * 128) * SS, (y + hgt / 2) * SS
            d.ellipse([cx - 13 * SS, cy - 13 * SS, cx + 13 * SS, cy + 13 * SS], fill=tuple(int(v * 0.62) for v in c))
            d.ellipse([cx - 11 * SS, cy - 12 * SS, cx + 9 * SS, cy + 8 * SS], fill=tuple(min(255, int(v * 1.18)) for v in c))
        y += hgt
    finish(im, "STARPORT-TRIM", 0.12, 21)


def roof():
    im, d = canvas((92, 94, 92))
    q = N // 4
    used = np.zeros((4, 4), bool)
    r = np.random.default_rng(5)
    for j in range(4):
        for i in range(4):
            if used[j, i]:
                continue
            w = 2 if i < 3 and not used[j, i + 1] and r.random() < 0.45 else 1
            hh = 2 if j < 3 and not used[j + 1, i:i + w].any() and r.random() < 0.4 else 1
            used[j:j + hh, i:i + w] = True
            v = int(r.integers(-12, 13))
            hatch = w * hh == 1 and r.random() < 0.45
            c = (108, 126, 92) if hatch else (178 + v, 178 + v, 170 + v)
            x0, y0, x1, y1 = i * q, j * q, (i + w) * q, (j + hh) * q
            plate(d, x0, y0, x1, y1, c, 12, 4)
            if hatch:
                d.rounded_rectangle([(x0 + 50) * SS, (y0 + 50) * SS, (x1 - 50) * SS, (y1 - 50) * SS], 30 * SS, outline=(190, 152, 84), width=7 * SS)
            elif w * hh >= 2:
                for k in range(5):
                    d.rounded_rectangle([(x0 + 40) * SS, (y0 + 48 + k * 26) * SS, (x0 + 170) * SS, (y0 + 58 + k * 26) * SS], 4 * SS, fill=(112, 114, 110))
            for px, py in ((x0 + 22, y0 + 22), (x1 - 22, y0 + 22), (x0 + 22, y1 - 22), (x1 - 22, y1 - 22)):
                d.ellipse([(px - 5) * SS, (py - 5) * SS, (px + 5) * SS, (py + 5) * SS], fill=(108, 108, 102))
            col = (255, 196, 90) if r.random() < 0.5 else (120, 214, 250)
            d.ellipse([(x1 - 52) * SS, (y1 - 52) * SS, (x1 - 36) * SS, (y1 - 36) * SS], fill=col)
    finish(im, "STARPORT-ROOF", 0.24, 31)


floor()
wall()
trim()
roof()
