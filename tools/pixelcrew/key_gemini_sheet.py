#!/usr/bin/env python3
"""Turn an owner's Gemini crew sheet (JPG on magenta) into a clean, even 12 x 8 PNG for art/crew_sheets/.

Usage: key_gemini_sheet.py <in.jpg> <out.png> [--debug <grid.png>]

Gemini gets the look right but not the spacing: margins differ, rows drift, and a lying-down
frame can be wider than its cell. So:
  1. key out the magenta, including the pink JPG fringe next to it;
  2. find the 8 rows and, in each row, the 12 figures by the gaps between them;
  3. paste every figure into an exact 128 x 150 cell, centred, feet on one line (y = 141),
     all at one scale per sheet so the standing height is the same for every race (FIG_H).
The game's loader (src/render/PixelCrew.gd) then cuts the sheet as an even grid.
"""
import sys
import numpy as np
from PIL import Image

COLS, ROWS = 12, 8
CELL_W, CELL_H = 128, 150
FEET_Y = 141          # the loader puts the cell bottom 6% below the feet line
FIG_H = 118           # standing height in the cell, px


def magenta_score(a):
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    return np.minimum(r, b) - g          # high for magenta, low for skin, red armour, green leaves


def keyed(src):
    a = np.asarray(Image.open(src).convert("RGB")).copy()
    s = magenta_score(a)
    bg = s > 90
    for _ in range(2):                    # eat the pink fringe next to the background
        near = np.zeros_like(bg)
        near[1:, :] |= bg[:-1, :]; near[:-1, :] |= bg[1:, :]
        near[:, 1:] |= bg[:, :-1]; near[:, :-1] |= bg[:, 1:]
        bg |= near & (s > 35)
    rgba = np.dstack([a, np.where(bg, 0, 255).astype(np.uint8)])
    rgba[bg, :3] = 0
    return rgba


def bands(profile, want, min_gap):
    """Runs of non-empty entries, split at gaps of at least min_gap; merged down to `want` bands."""
    on = profile > 0
    runs, start, gap = [], None, 0
    for i, v in enumerate(on):
        if v:
            if start is None:
                start = i
            gap = 0
            end = i
        elif start is not None:
            gap += 1
            if gap >= min_gap:
                runs.append([start, end]); start = None
    if start is not None:
        runs.append([start, end])
    runs = [r for r in runs if profile[r[0]:r[1] + 1].sum() > 0]
    while len(runs) > want:              # glue the smallest run (a muzzle flash, an antenna) to its nearest neighbour
        k = min(range(len(runs)), key=lambda i: profile[runs[i][0]:runs[i][1] + 1].sum())
        if k == 0:
            j = 1
        elif k == len(runs) - 1:
            j = k - 1
        else:
            j = k - 1 if runs[k][0] - runs[k - 1][1] <= runs[k + 1][0] - runs[k][1] else k + 1
        a, b = sorted([k, j])
        runs[a] = [min(runs[a][0], runs[b][0]), max(runs[a][1], runs[b][1])]
        del runs[b]
    return runs


def relayout(src, dst, debug=None):
    rgba = keyed(src)
    alpha = rgba[..., 3] > 0
    h, w = alpha.shape
    rows = bands(alpha.sum(axis=1), ROWS, max(4, h // 200))
    if len(rows) != ROWS:
        raise SystemExit(f"{src}: found {len(rows)} rows, not {ROWS}")
    figs = []
    for r0, r1 in rows:
        cols = bands(alpha[r0:r1 + 1].sum(axis=0), COLS, max(4, w // 300))
        if len(cols) != COLS:
            raise SystemExit(f"{src}: a row has {len(cols)} figures, not {COLS}")
        row = []
        for c0, c1 in cols:
            m = alpha[r0:r1 + 1, c0:c1 + 1]
            ys = np.where(m.any(axis=1))[0]
            row.append((c0, r0 + ys[0], c1, r0 + ys[-1]))
        figs.append(row)
    # one scale for the sheet: the median height of the idle frames (columns 1-2)
    stand = np.median([f[3] - f[1] + 1 for row in figs for f in row[:2]])
    k = FIG_H / stand
    out = Image.new("RGBA", (CELL_W * COLS, CELL_H * ROWS), (0, 0, 0, 0))
    img = Image.fromarray(rgba, "RGBA")
    for ri, row in enumerate(figs):
        for ci, (x0, y0, x1, y1) in enumerate(row):
            fig = img.crop((x0, y0, x1 + 1, y1 + 1))
            fw, fh = max(1, round(fig.width * k)), max(1, round(fig.height * k))
            fig = fig.resize((fw, fh), Image.LANCZOS)
            fa = np.asarray(fig).copy()
            fa[..., 3] = np.where(fa[..., 3] > 127, 255, 0)
            fig = Image.fromarray(fa, "RGBA")
            if fw > CELL_W - 2 or fh > FEET_Y - 2:   # too big for the cell (a long tail lying down): shrink to fit
                s = min((CELL_W - 2) / fw, (FEET_Y - 2) / fh)
                fig = fig.resize((max(1, int(fw * s)), max(1, int(fh * s))), Image.NEAREST)
                fw, fh = fig.size
            px = ci * CELL_W + (CELL_W - fw) // 2
            py = ri * CELL_H + FEET_Y - fh
            out.alpha_composite(fig, (px, py))
    out.save(dst, optimize=True)
    print(f"{dst}: from {w}x{h}, standing {stand:.0f} px -> {FIG_H}, scale {k:.2f}")
    if debug:
        dbg = Image.new("RGBA", out.size, (40, 44, 52, 255))
        dbg.alpha_composite(out)
        d = np.asarray(dbg).copy()
        d[::CELL_H, :, :3] = (90, 90, 110); d[:, ::CELL_W, :3] = (90, 90, 110)
        for r in range(ROWS):
            d[r * CELL_H + FEET_Y, :, :3] = (200, 160, 60)
        Image.fromarray(d).save(debug)


if __name__ == "__main__":
    dbg = sys.argv[sys.argv.index("--debug") + 1] if "--debug" in sys.argv else None
    relayout(sys.argv[1], sys.argv[2], dbg)
