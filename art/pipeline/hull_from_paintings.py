"""Build an enemy ship's 3D hull straight from two Gemini paintings (no Blender):
  art/gemini/hulls/<race>-top.jpg   top view, nose right, flat green background
  art/gemini/hulls/<race>-side.jpg  side view, nose right, same length
The top view gives the outline and the paint; the side view gives the height along the
ship. The deck (W x H tiles of 2 m) sits sunk in the middle, as in the kit hulls, with a
rim round it at wall height, so the cutaway rooms still show from above.
Writes art/3d/ships/hull_<race>.obj and hull_<race>.png (the top painting, keyed).
Usage: python art/pipeline/hull_from_paintings.py vaurak 15 8"""
import math, os, sys
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
race = sys.argv[1]
DW, DH = int(sys.argv[2]), int(sys.argv[3])          # deck size in tiles
TILE = 2.0
RIM_Y = 1.27                                          # wall height of the cutaway rooms
STEP = 0.35                                           # mesh grid in metres


def key_mask(path):
    im = np.asarray(Image.open(path).convert("RGB")).astype(int)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    return (g - np.maximum(r, b)) <= 100, im


top_m, top_im = key_mask(os.path.join(ROOT, "art/gemini/hulls/%s-top.jpg" % race))
side_m, _ = key_mask(os.path.join(ROOT, "art/gemini/hulls/%s-side.jpg" % race))
Hh, Ww = top_m.shape

# largest deck rectangle (DW:DH) that fits inside the solid hull
ii = np.cumsum(np.cumsum(top_m, 0), 1)
def full(x0, y0, x1, y1):
    s = ii[y1 - 1, x1 - 1] - (ii[y0 - 1, x1 - 1] if y0 > 0 else 0) - (ii[y1 - 1, x0 - 1] if x0 > 0 else 0) + (ii[y0 - 1, x0 - 1] if x0 > 0 and y0 > 0 else 0)
    return s == (x1 - x0) * (y1 - y0)
ys, xs = np.where(top_m)
cy = (ys.min() + ys.max()) // 2
best = None
for w in range(xs.max() - xs.min(), 100, -10):
    h = int(w * DH / DW)
    for x0 in range(xs.min(), xs.max() - w, 10):
        for dy in range(-40, 41, 10):
            y0 = cy - h // 2 + dy
            if y0 >= 0 and y0 + h < Hh and full(x0, y0, x0 + w, y0 + h):
                best = (x0, y0, w, h)
                break
        if best:
            break
    if best:
        break
x0, y0, w, h = best
mpp = DW * TILE / w                                   # metres per pixel
print("deck rect px", best, "metres per px %.4f" % mpp, "ship length %.1f m" % ((xs.max() - xs.min()) * mpp))

# height along the ship from the side view: 0..1 above the side view's middle line
sys_, sxs = np.where(side_m)
mid = (sys_.min() + sys_.max()) / 2.0
prof = np.zeros(Ww)
for x in range(Ww):
    col = np.where(side_m[:, x])[0]
    if len(col):
        prof[x] = max(0.0, mid - col.min())
prof /= max(prof.max(), 1.0)

# half-width of the hull at each column, from the top view (for the cross-section)
cols = {}
for x in range(Ww):
    col = np.where(top_m[:, x])[0]
    if len(col):
        cols[x] = (col.min(), col.max())


def world(u, v):
    return (u - x0) * mpp, (v - y0) * mpp


def height(u, v):
    """top surface height (m) at image px (u, v); None outside the hull"""
    ui, vi = int(round(u)), int(round(v))
    if ui < 0 or vi < 0 or ui >= Ww or vi >= Hh or not top_m[vi, ui]:
        return None
    inside = x0 <= u <= x0 + w and y0 <= v <= y0 + h
    if inside:
        return -0.05                                  # under the deck plates
    lo, hi = cols[ui]
    c = (lo + hi) / 2.0
    hw = max((hi - lo) / 2.0, 1.0)
    cross = math.sqrt(max(0.0, 1.0 - ((v - c) / hw) ** 2))
    y = 0.15 + 1.9 * prof[ui] * (0.35 + 0.65 * cross)
    # a rim right round the deck, at wall height
    dx = max(x0 - u, 0, u - (x0 + w))
    dy = max(y0 - v, 0, v - (y0 + h))
    if math.hypot(dx, dy) * mpp < 0.9:
        y = max(y, RIM_Y)
    return y


step_px = STEP / mpp
us = np.arange(xs.min(), xs.max() + 1, step_px)
vs = np.arange(ys.min(), ys.max() + 1, step_px)
grid = [[height(u, v) for u in us] for v in vs]

verts, uvs, faces = [], [], []
idx = {}
def vid(i, j, bottom=False):
    k = (i, j, bottom)
    if k in idx:
        return idx[k]
    u, v = us[j], vs[i]
    X, Z = world(u, v)
    y = grid[i][j]
    if bottom:
        y = -1.6 * (0.3 + 0.7 * prof[int(round(u))]) if y is not None else -1.0
    verts.append((X, y, Z))
    uvs.append((u / Ww, 1.0 - v / Hh))
    idx[k] = len(verts)
    return idx[k]

for i in range(len(vs) - 1):
    for j in range(len(us) - 1):
        if None in (grid[i][j], grid[i][j + 1], grid[i + 1][j], grid[i + 1][j + 1]):
            continue
        a, b, c, d = vid(i, j), vid(i, j + 1), vid(i + 1, j + 1), vid(i + 1, j)
        faces.append((a, d, c, b))                      # top, facing up
        ab, bb, cb, db = vid(i, j, True), vid(i, j + 1, True), vid(i + 1, j + 1, True), vid(i + 1, j, True)
        faces.append((ab, bb, cb, db))                  # underside, facing down
# close the sides: wherever a cell has no neighbour, join top and underside edges
def edge(i1, j1, i2, j2):
    t1, t2 = vid(i1, j1), vid(i2, j2)
    b1, b2 = vid(i1, j1, True), vid(i2, j2, True)
    faces.append((t1, b1, b2, t2))
def solid(i, j):
    return 0 <= i < len(vs) - 1 and 0 <= j < len(us) - 1 and None not in (grid[i][j], grid[i][j + 1], grid[i + 1][j], grid[i + 1][j + 1])
for i in range(len(vs) - 1):
    for j in range(len(us) - 1):
        if not solid(i, j):
            continue
        if not solid(i - 1, j): edge(i, j + 1, i, j)
        if not solid(i + 1, j): edge(i + 1, j, i + 1, j + 1)
        if not solid(i, j - 1): edge(i, j, i + 1, j)
        if not solid(i, j + 1): edge(i + 1, j + 1, i, j + 1)

out = os.path.join(ROOT, "art/3d/ships/hull_%s.obj" % race)
with open(out, "w") as f:
    f.write("# %s hull built from the owner's Gemini paintings (hull_from_paintings.py)\n" % race)
    for v in verts:
        f.write("v %.4f %.4f %.4f\n" % v)
    for t in uvs:
        f.write("vt %.5f %.5f\n" % t)
    for fc in faces:
        f.write("f " + " ".join("%d/%d" % (k, k) for k in fc) + "\n")
tex = Image.fromarray(top_im.astype(np.uint8))
tex.thumbnail((2048, 2048))
tex.save(os.path.join(ROOT, "art/3d/ships/hull_%s.png" % race))
print("wrote", out, len(verts), "verts", len(faces), "faces")
