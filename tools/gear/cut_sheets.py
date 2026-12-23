"""Cut the owner's Gemini weapon and armour sheets (set D, D5-D9, magenta background) into the game's pictures.
  python3 tools/gear/cut_sheets.py SHEETDIR [--v2]      (SHEETDIR holds D5.jpg ... D9.jpg, or D5v2.jpg ...)
Writes, for each family and look 1-4:
  assets/gear/<family>_<n>.png        the item's picture (armoury, shop, loot card), 256 x 160
  assets/gear/hand/<family>_<n>.png   the weapon laid level, cropped tight: GearModel stands it in the hand
  assets/gear/worn/<slot>_<n>.png     armour from the front, for wrapping round the body"""
import os
import sys
import numpy as np
from PIL import Image

SRC = sys.argv[1]
V = "v2" if "--v2" in sys.argv else ""
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets/gear")
SHEETS = {"D5": ["blade", "baton", "greatblade", "polearm"], "D6": ["gauntlet", "shield", "pistol", "arc"],
          "D7": ["smg", "rifle", "marksman", "heavy"], "D8": ["launcher", "grenadier", "thrown", "foam"], "D9": ["head", "armour", "legs"]}
# how far each family is painted tilted up (degrees), to lay it level for the hand
TILT = {"polearm": 45.0} if V else {"polearm": 45.0, "rifle": 20.0, "marksman": 25.0}
for d in ("", "hand", "worn"):
    os.makedirs(os.path.join(OUT, d), exist_ok=True)


def key(im):
    """magenta to transparent, with the magenta taken out of soft edges and glows"""
    a = np.asarray(im.convert("RGB")).astype(float) / 255
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    # how much magenta is in a pixel: red and blue both far above green, and near each other
    m = np.clip(np.minimum(r, b) - g, 0, 1) * np.clip(1.4 - 1.6 * np.abs(r - b), 0, 1)
    al = 1 - np.clip((m - 0.12) / 0.62, 0, 1)
    al = np.where(al > 0.94, 1, al)
    k = np.maximum(al, 0.05)[..., None]
    col = np.clip((a - (1 - k) * np.array([1.0, 0.0, 1.0])) / k, 0, 1)
    # leftover pink on the rim: pull red and blue down to what the green allows
    edge = (al < 1)[..., None]
    lim = np.maximum(col[..., 1:2] * 1.25 + 0.12, 0)
    spill = np.concatenate([np.minimum(col[..., 0:1], np.maximum(lim, col[..., 0:1] * (col[..., 0:1] > col[..., 2:3] + 0.15))), col[..., 1:2],
                            np.minimum(col[..., 2:3], np.maximum(lim, col[..., 2:3] * (col[..., 2:3] > col[..., 0:1] + 0.1)))], -1)
    col = np.where(edge, spill, col)
    return Image.fromarray((np.dstack([col, al]) * 255).astype("uint8"), "RGBA")


def runs(on, n):
    """the n widest-separated runs of True along an axis, small gaps joined"""
    idx = np.flatnonzero(on)
    cuts = np.flatnonzero(np.diff(idx) > 1)
    seg = []
    s = 0
    for c in list(cuts) + [len(idx) - 1]:
        seg.append([idx[s], idx[c]])
        s = c + 1
    while len(seg) > n:
        k = int(np.argmin([seg[i + 1][0] - seg[i][1] for i in range(len(seg) - 1)]))
        seg[k][1] = seg[k + 1][1]
        del seg[k + 1]
    assert len(seg) == n, (len(seg), n)
    return seg


def split(band, n):
    """which of n items each pixel belongs to: connected pieces go to the column their middle is in, so a long
    barrel that leans over its neighbour's cell stays with its own gun"""
    h, w = band.shape
    lab = np.zeros((h, w), int)
    who = [0]
    for y0 in range(h):
        for x0 in np.flatnonzero(band[y0] & (lab[y0] == 0)):
            if lab[y0, x0]:
                continue
            i = len(who)
            todo = [(y0, x0)]
            lab[y0, x0] = i
            lo = hi = x0
            size = 0
            while todo:
                y, x = todo.pop()
                size += 1
                lo, hi = min(lo, x), max(hi, x)
                for yy in range(max(0, y - 1), min(h, y + 2)):
                    for xx in range(max(0, x - 1), min(w, x + 2)):
                        if band[yy, xx] and not lab[yy, xx]:
                            lab[yy, xx] = i
                            todo.append((yy, xx))
            who.append(0 if size < 12 else 1 + min(n - 1, int((lo + hi) / 2 * n / w)))
    return np.array(who)[lab]


def tight(im, pad=2):
    al = np.asarray(im)[..., 3] > 40
    ys, xs = np.flatnonzero(al.any(1)), np.flatnonzero(al.any(0))
    return im.crop((max(0, xs[0] - pad), max(0, ys[0] - pad), min(im.width, xs[-1] + 1 + pad), min(im.height, ys[-1] + 1 + pad)))


def clean_rim(im):
    """for the 3D pieces: no pink in the outermost pixels, and clear pixels carry their neighbour's colour (no fringe)"""
    a = np.asarray(im).astype(float)
    al, col = a[..., 3], a[..., :3]
    lo = np.minimum(col[..., 0], col[..., 2])       # dark outlines that took on the background's purple go back to dark
    pur = (lo > col[..., 1] + 8) & (np.abs(col[..., 0] - col[..., 2]) < 45) & (col.max(-1) < 170)
    col[pur] = col[pur][:, 1:2] * np.array([1.12, 1.0, 0.95])
    solid = al > 200
    near = solid.copy()
    for _ in range(3):                     # pixels with three solid pixels all round them are safe
        p = np.pad(near, 1)
        near = near & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]
    r, g, b = col[..., 0], col[..., 1], col[..., 2]
    ok = near | (solid & (np.minimum(r, b) < g + 18))
    ok = ok if ok.any() else solid
    out, have = np.where(ok[..., None], col, 0), ok.copy()
    for _ in range(30):
        s, n = np.zeros_like(out), np.zeros(have.shape)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            s += np.roll(out * have[..., None], (dy, dx), (0, 1))
            n += np.roll(have, (dy, dx), (0, 1))
        new = ~have & (n > 0)
        out[new] = s[new] / n[new][:, None]
        have |= new
    return Image.fromarray(np.dstack([out, al]).clip(0, 255).astype("uint8"), "RGBA")


def unroll(im, part):
    """armour as a wrapping: every row stretched so the piece reaches both sides, so nothing is bare from the side"""
    a = np.asarray(clean_rim(im)).astype(float)
    h, w = a.shape[:2]
    on = a[..., 3] > 128
    span = np.array([[np.flatnonzero(r)[0], np.flatnonzero(r)[-1]] if r.any() else [0, -1] for r in on])
    wide = np.median(span[:, 1] - span[:, 0])
    out = np.zeros_like(a)
    u = (np.arange(w) + 0.5) / w
    for y in range(h):
        lo, hi = span[max(0, y - 2):y + 3].mean(0)
        if hi - lo < wide * (0.12 if part == "helm" else 0.45):
            continue
        cut = 0.05 * (hi - lo)                      # leave the dark outline off
        x = (lo + cut + u * (hi - lo - 2 * cut)).round().astype(int).clip(0, w - 1)
        out[y] = a[y, x]
        if part != "helm" and part != "torso":
            out[y, :, 3] = 255
        else:                                       # keep the face and neck openings, close the rest
            side = ((u < 0.22) | (u > 0.78)) & (part == "helm" or y > h * 0.3)
            out[y, side, 3] = 255
    keep = np.flatnonzero(out[..., 3].any(1))
    return Image.fromarray(out[keep[0]:keep[-1] + 1].astype("uint8"), "RGBA")


def fit(im, w, h):
    k = min((w - 6) / im.width, (h - 6) / im.height)
    r = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    o = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    o.paste(r, ((w - r.width) // 2, (h - r.height) // 2))
    return o


n = 0
for sh, fams in SHEETS.items():
    im = key(Image.open(os.path.join(SRC, sh + V + ".jpg")))
    al = np.asarray(im)[..., 3] > 60
    for fam, (y0, y1) in zip(fams, runs(al.sum(1) > 1, len(fams))):
        full = np.asarray(im)
        y0, y1 = max(0, y0 - 5), min(im.height, y1 + 6)
        own = split(full[y0:y1, :, 3] > 12, 4)
        for k in range(4):
            cut = full[y0:y1].copy()
            cut[own != k + 1] = 0
            item = tight(Image.fromarray(cut, "RGBA"))
            fit(item, 256, 160).save(os.path.join(OUT, "%s_%d.png" % (fam, k + 1)), optimize=True)
            if sh == "D9":
                w, h = item.size
                worn = {"head": [("helm", (0, 0, w, h))], "armour": [("torso", (round(w * 0.23), 0, round(w * 0.77), h)), ("shoulder", (round(w * 0.74), round(h * 0.03), w, round(h * 0.36)))],
                        "legs": [("thigh", (w // 2, round(h * 0.01), w, round(h * 0.4))), ("shin", (w // 2, round(h * 0.42), w, round(h * 0.84)))]}[fam]
                for part, box in worn:                 # the leg on the right of the picture; the other is its mirror
                    p = item.crop(box)
                    unroll(tight(p, 0), part).save(os.path.join(OUT, "worn", "%s_%d.png" % (part, k + 1)), optimize=True)
            else:
                h = item
                if fam in TILT:
                    h = tight(h.rotate(-TILT[fam], Image.BICUBIC, expand=True))
                clean_rim(h).save(os.path.join(OUT, "hand", "%s_%d.png" % (fam, k + 1)), optimize=True)
            n += 1
print("cut", n, "items")
