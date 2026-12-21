"""Cut Gemini turnaround pictures into the clean front / side / back cut-outs make_crew3d.py wants.

    /opt/bl/bin/python -I tools/blender/crew3d/prep_sheet.py --sheet ENEMY-R8-VAURAK-WARRIOR.jpg --out DIR
    /opt/bl/bin/python -I tools/blender/crew3d/prep_sheet.py --front F.jpg --side S.jpg --back B.jpg --out DIR \
        [--erase front:x0,y0,x1,y1 ...] [--badge front:cx,cy,r]

Writes DIR/front.png, DIR/side.png, DIR/back.png (RGBA, transparent background) and DIR/masks.png
(the three masks side by side, to check).

The Gemini renders sit on a studio backdrop: grey, lighter towards the floor, with soft contact
shadows under the feet. A flat grey key (make_crew3d's own) takes the floor shadows and the light
floor in, so here the backdrop is modelled first: a smooth surface (cubic in x and y) fitted per
colour channel to the pixels that are surely backdrop, refitted once with the figure masked out.
A pixel is figure when its colour is far from that backdrop, or when it is much darker than it
(dark armour on a mid-grey floor); a soft shadow is neither (grey, and only a little darker).

A sheet holds the three views side by side (front, side, back from left to right): it is cut at the
two emptiest columns between them. --flip-side mirrors a side view that faces right.

--erase paints a box out with the colours around it (for a badge or logo that must not appear);
--badge then draws a small original Starward badge (a gold six-point star) at the given centre.
Coordinates are pixels of the input picture.
"""
import argparse
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def _poly_terms(x, y, deg=3):
    return np.stack([x ** i * y ** j for i in range(deg + 1) for j in range(deg + 1 - i)], -1)


def backdrop(rgb, fg_guess):
    """Smooth backdrop colour per pixel, fitted to the pixels not in fg_guess: a profile down the
    rows (the studio wall and floor brighten towards the camera, with a soft horizon) plus a smooth
    cubic surface for what is left (vignetting)."""
    H, W, _ = rgb.shape
    sel = ~fg_guess
    prof = np.zeros((H, 3), np.float32)
    have = np.zeros(H, bool)
    for r in range(H):
        px = rgb[r, sel[r]]
        if len(px) > 0.05 * W:
            prof[r] = np.median(px, axis=0)
            have[r] = True
    idx = np.nonzero(have)[0]
    for c in range(3):
        prof[:, c] = np.interp(np.arange(H), idx, prof[idx, c])
    k = max(1, H // 120)
    prof = np.stack([np.convolve(np.pad(prof[:, c], k, mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), "valid")
                     for c in range(3)], -1)
    base = np.broadcast_to(prof[:, None, :], rgb.shape)
    yy, xx = np.mgrid[0:H, 0:W]
    x, y = xx / W - 0.5, yy / H - 0.5
    step = max(1, int(np.sqrt(sel.sum() / 40000)))
    ys, xs = np.nonzero(sel[::step, ::step])
    ys, xs = ys * step, xs * step
    A = _poly_terms(x[ys, xs], y[ys, xs])
    T = _poly_terms(x, y)
    out = np.array(base)
    for c in range(3):
        coef, *_ = np.linalg.lstsq(A, rgb[ys, xs, c] - base[ys, xs, c], rcond=None)
        out[..., c] += T @ coef
    return out


def fill_holes(m, max_frac=0.08, seal=4):
    """Background pockets enclosed by the figure (grey highlights on armour plates read as backdrop)
    become figure. Thin cracks to the outside are sealed first (a closing of `seal` px); big enclosed
    pockets (between the legs when a foot closes them off) stay background."""
    closed = _filt(_filt(m, ImageFilter.MaxFilter, seal), ImageFilter.MinFilter, seal)
    inv = ~closed
    lab, sizes = _blobs(inv[::2, ::2])
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    lim = max_frac * m.sum() / 4
    fill = np.zeros(len(sizes), bool)
    for i in range(1, len(sizes)):
        if i not in border and sizes[i] < lim:
            fill[i] = True
    f = np.repeat(np.repeat(fill[lab], 2, 0), 2, 1)[:m.shape[0], :m.shape[1]]
    return closed | (f & inv)


def _filt(m, f, n):
    img = Image.fromarray((m * 255).astype(np.uint8)).filter(f(2 * n + 1))
    return np.asarray(img) > 127


def _blobs(m, min_frac=0.002):
    """Label 8-connected blobs (numpy flood fill on a coarse copy is too slow; use PIL-free BFS)."""
    H, W = m.shape
    lab = np.zeros((H, W), np.int32)
    sizes = [0]
    cur = 0
    for y0, x0 in zip(*np.nonzero(m)):
        if lab[y0, x0]:
            continue
        cur += 1
        stack = [(y0, x0)]
        lab[y0, x0] = cur
        n = 0
        while stack:
            y, x = stack.pop()
            n += 1
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    yy, xx = y + dy, x + dx
                    if 0 <= yy < H and 0 <= xx < W and m[yy, xx] and not lab[yy, xx]:
                        lab[yy, xx] = cur
                        stack.append((yy, xx))
        sizes.append(n)
    return lab, np.array(sizes)


def _box(a, r):
    """Box blur of radius r along both axes (cumulative sums), edges clamped."""
    for ax in (0, 1):
        pad = [(0, 0)] * a.ndim
        pad[ax] = (r + 1, r)
        c = np.cumsum(np.pad(a, pad, mode="edge"), axis=ax)
        n = a.shape[ax]
        a = (np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=ax) - np.take(c, np.arange(n), axis=ax)) / (2 * r + 1)
    return a


def local_backdrop(rgb, fg, r):
    """Backdrop colour per pixel from the backdrop pixels around it (normalised blur), so the
    spotlit patches of floor under each figure are followed; the figure itself is filled in."""
    w = (~fg).astype(np.float32)
    num, den = rgb * w[..., None], w
    for _ in range(3):
        num, den = _box(num, r), _box(den, r)
    bg = num / np.maximum(den, 1e-6)[..., None]
    far = den < 1e-4
    if far.any():
        bg[far] = backdrop(rgb, fg)[far]
    return bg


def classify(rgb, bg, dist_t, dark_t):
    L, Lb = rgb.mean(-1), np.maximum(bg.mean(-1), 1e-3)
    chroma = rgb - L[..., None]
    chroma_b = bg - Lb[..., None]
    cdist = np.sqrt(((chroma - chroma_b) ** 2).sum(-1))
    ratio = L / Lb
    shade = np.clip(ratio, 0, 1.0)[..., None] * bg     # the backdrop, uniformly darkened (a shadow)
    sdist = np.sqrt(((rgb - shade) ** 2).sum(-1))
    m = (cdist > 0.045) | (ratio < dark_t) | (ratio > 1.15) | ((sdist > dist_t) & (ratio < 0.85))
    return _filt(_filt(m, ImageFilter.MinFilter, 1), ImageFilter.MaxFilter, 1)


def figure_mask(rgb, dist_t=0.075, dark_t=0.62):
    H, W, _ = rgb.shape
    # first guess against the rows' backdrop at the picture's left and right edges
    edge = np.concatenate([rgb[:, :12], rgb[:, -12:]], 1)
    prof = np.median(edge, axis=1)
    bg = np.broadcast_to(prof[:, None, :], rgb.shape)
    m = classify(rgb, bg, 0.12, 0.7)
    r = max(4, H // 60)
    for grow in (8, 5):
        # the figure's own pixels must never count as backdrop: holes filled, edge grown
        bg = local_backdrop(rgb, _filt(fill_holes(m, 0.2, 6), ImageFilter.MaxFilter, grow), r)
        m = classify(rgb, bg, dist_t, dark_t)
    # contact shadows only lie on the floor: above the feet a pixel a quarter darker than the
    # backdrop is figure (navy cloth on a mid-grey backdrop is only that much darker)
    ys = np.nonzero(m.any(1))[0]
    if len(ys):
        top, bot = ys.min(), ys.max()
        rows = np.full(H, 0.76, np.float32)
        rows[int(bot - 0.08 * (bot - top)):] = dark_t
        m = classify(rgb, bg, dist_t, rows[:, None])
    return m, bg


def split_columns(m, n=3):
    """Cut points between n figures side by side: the emptiest columns between the thirds."""
    W = m.shape[1]
    col = _filt(m, ImageFilter.MinFilter, 1).sum(0).astype(float)
    cuts = [0]
    for k in range(1, n):
        lo, hi = int(W * (k / n - 0.12)), int(W * (k / n + 0.12))
        seg = col[lo:hi]
        best = np.nonzero(seg == seg.min())[0]
        cuts.append(lo + int(best[len(best) // 2]))
    cuts.append(W)
    return cuts


def keep_figure(m):
    """The figure is the biggest blob plus every sizeable blob within its width (a leg cut off at a
    translucent knee, antenna tips, floating crystals); specks and flat slivers on the floor go."""
    small = m[::2, ::2]
    lab, sizes = _blobs(small)
    if len(sizes) <= 1:
        return m
    big = int(np.argmax(sizes))
    keep = np.zeros(len(sizes), bool)
    keep[big] = True
    ys, xs = np.nonzero(lab == big)
    y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
    allys = np.nonzero(small.any(1))[0]
    floor = allys.max()
    for i in range(1, len(sizes)):
        if i == big or sizes[i] < max(12, 0.002 * sizes[big]):
            continue
        yi, xi = np.nonzero(lab == i)
        flat = (yi.max() - yi.min()) < 0.03 * (y1 - y0) and yi.min() > floor - 0.06 * (y1 - y0)
        if not flat and xi.min() > x0 - 20 and xi.max() < x1 + 20:
            keep[i] = True
    km = keep[lab]
    km = np.repeat(np.repeat(km, 2, 0), 2, 1)[:m.shape[0], :m.shape[1]]
    return m & _filt(km, ImageFilter.MaxFilter, 1)


def close_vertical(m, frac=0.012):
    """Bridge short vertical gaps (a translucent crystal knee, a lit strap): a closing along the
    columns only, so the gaps that open downwards (between the legs, arm and body) stay open."""
    ys = np.nonzero(m.any(1))[0]
    n = max(2, int(frac * (ys.max() - ys.min()))) if len(ys) else 2
    d = m.copy()
    for k in range(1, n + 1):
        d[k:] |= m[:-k]
        d[:-k] |= m[k:]
    e = d.copy()
    for k in range(1, n + 1):
        e[k:] &= d[:-k]
        e[:-k] &= d[k:]
    e[:n] &= m[:n]
    e[-n:] &= m[-n:]
    return m | e


def erase(rgb, box, mask):
    """Paint a box out with the figure's colours around it (diffusion from the box edge inwards;
    the backdrop is neither used nor painted)."""
    x0, y0, x1, y1 = box
    out = rgb.copy()
    hole = np.zeros(rgb.shape[:2], bool)
    hole[y0:y1, x0:x1] = True
    hole &= mask
    known = ~hole & mask
    for _ in range(4 * max(x1 - x0, y1 - y0)):
        if not (hole & ~known).any():
            break
        acc = np.zeros_like(out)
        cnt = np.zeros(hole.shape, np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            acc += np.roll(np.roll(out * known[..., None], dy, 0), dx, 1)
            cnt += np.roll(np.roll(known, dy, 0), dx, 1)
        new = hole & ~known & (cnt > 0)
        out[new] = acc[new] / cnt[new, None]
        known |= new
    # a little of the cloth's grain back, so the patch is not a flat smear
    rng = np.random.default_rng(1)
    noise = rng.normal(0, 0.012, (y1 - y0, x1 - x0, 1))
    out[y0:y1, x0:x1] = np.where(hole[y0:y1, x0:x1, None], np.clip(out[y0:y1, x0:x1] + noise, 0, 1), out[y0:y1, x0:x1])
    return out


def star(rgb, cx, cy, r):
    """A small gold six-point star (two triangles): an original Starward badge."""
    H, W, _ = rgb.shape
    k = 4
    img = Image.new("L", (W * k, H * k), 0)
    d = ImageDraw.Draw(img)
    for rot in (0, np.pi / 3):
        pts = [((cx + r * np.sin(rot + a)) * k, (cy - r * np.cos(rot + a)) * k)
               for a in (0, 2 * np.pi / 3, 4 * np.pi / 3)]
        d.polygon(pts, fill=255)
    a = np.asarray(img.resize((W, H), Image.LANCZOS)).astype(np.float32)[..., None] / 255
    yy = (np.arange(H)[:, None, None] - cy) / max(r, 1)
    gold = np.concatenate([0.86 - 0.18 * yy, 0.68 - 0.16 * yy, 0.25 - 0.08 * yy], -1)
    gold = np.clip(np.broadcast_to(gold, (H, 1, 3)), 0, 1)
    return rgb * (1 - a) + gold * a


def save_rgba(rgb, m, path):
    a = (m * 255).astype(np.uint8)
    im = np.concatenate([(np.clip(rgb, 0, 1) * 255).astype(np.uint8), a[..., None]], -1)
    ys, xs = np.nonzero(m)
    pad = 8
    y0, y1 = max(0, ys.min() - pad), min(m.shape[0], ys.max() + 1 + pad)
    x0, x1 = max(0, xs.min() - pad), min(m.shape[1], xs.max() + 1 + pad)
    Image.fromarray(im[y0:y1, x0:x1], "RGBA").save(path)
    return im[y0:y1, x0:x1]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet")
    ap.add_argument("--front")
    ap.add_argument("--side")
    ap.add_argument("--back")
    ap.add_argument("--out", required=True)
    ap.add_argument("--flip-side", action="store_true")
    ap.add_argument("--erase", action="append", default=[], help="view:x0,y0,x1,y1")
    ap.add_argument("--badge", action="append", default=[], help="view:cx,cy,r")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    views = {}
    if args.sheet:
        rgb = np.asarray(Image.open(args.sheet).convert("RGB")).astype(np.float32) / 255
        m, _ = figure_mask(rgb)
        cuts = split_columns(m)
        # whole blobs go to the view their centre lies in (a Vaurak tail reaches past the cut)
        lab, sizes = _blobs(m[::2, ::2])
        lab = np.repeat(np.repeat(lab, 2, 0), 2, 1)[:m.shape[0], :m.shape[1]]
        home = np.zeros(len(sizes), int)
        for i in range(1, len(sizes)):
            xi = np.nonzero(lab == i)[1]
            home[i] = int(np.searchsorted(cuts[1:-1], xi.mean()))
        for k, name in enumerate(("front", "side", "back")):
            own = m & (lab > 0) & (home[lab] == k)
            xs = np.nonzero(own.any(0))[0]
            a, b = min(cuts[k], xs.min() if len(xs) else cuts[k]), max(cuts[k + 1], xs.max() + 1 if len(xs) else cuts[k + 1])
            views[name] = (rgb[:, a:b], own[:, a:b])
    else:
        for name in ("front", "side", "back"):
            rgb = np.asarray(Image.open(getattr(args, name)).convert("RGB")).astype(np.float32) / 255
            views[name] = (rgb, figure_mask(rgb)[0])
    for spec in args.erase:
        v, box = spec.split(":")
        rgb, m = views[v]
        views[v] = (erase(rgb, [int(t) for t in box.split(",")], m), m)
    for spec in args.badge:
        v, c = spec.split(":")
        rgb, m = views[v]
        cx, cy, r = (float(t) for t in c.split(","))
        views[v] = (star(rgb, cx, cy, r), m)
    outs = []
    for name in ("front", "side", "back"):
        rgb, m = views[name]
        m = fill_holes(close_vertical(keep_figure(m)))
        if name == "side" and args.flip_side:
            rgb, m = rgb[:, ::-1], m[:, ::-1]
        outs.append(save_rgba(rgb, m, os.path.join(args.out, name + ".png")))
    h = max(o.shape[0] for o in outs)
    sheet = Image.new("RGB", (sum(o.shape[1] for o in outs), h), (255, 0, 255))
    x = 0
    for o in outs:
        im = Image.fromarray(o, "RGBA")
        sheet.paste(im, (x, 0), im)
        x += o.shape[1]
    sheet.save(os.path.join(args.out, "masks.png"))
    print("prepared", args.out, [o.shape[:2] for o in outs])


if __name__ == "__main__":
    main()
