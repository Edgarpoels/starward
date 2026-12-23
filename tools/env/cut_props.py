#!/usr/bin/env python3
"""Cuts the owner's set E sheets (docs/station-props-art-prompts.md) into one picture sheet for the starport.
  python3 tools/env/cut_props.py <folder with E1.jpg .. E6.jpg>
Writes assets/port/props.png (40 cut-outs), assets/port/walls.jpg (8 wall pictures) and assets/port/props.json
(where each one is: x, y, w, h in pixels). Needs Pillow and numpy."""
import json, sys
import numpy as np
from PIL import Image, ImageFilter

NAMES = {
    1: ["noodles", "coffee", "minerals", "plants", "repair", "info", "books", "clothes"],
    2: ["tree", "cabinet", "table", "sofa", "fountain", "drinks", "bins", "lamp"],
    3: ["crates", "luggage", "forklift", "porter", "cleaner", "drums", "tools", "barrier"],
    4: ["galaxy", "orrery", "model", "telescope", "aquarium", "meteorite", "notices", "statue"],
    5: ["console", "lockers", "engine", "scale", "furnace", "suits", "bunk", "armoury"],
}
WALLS = ["w_dock", "w_moon", "w_starmap", "w_departures", "w_green", "w_saturn", "w_mars", "w_window"]
GLASS = {"model", "armoury", "cabinet"}       # magenta seen through their glass turns pale, not to a hole
SOFT = {"galaxy": 0.5}                        # its own purple reaches the edge: cut only the strong magenta
SHEET_W, PAD = 2048, 6


def cut(im, name):
    a = np.asarray(im.convert("RGB")).astype(np.float32) / 255.0
    r, g, b = a[..., 0].copy(), a[..., 1].copy(), a[..., 2].copy()
    mag = np.clip(np.minimum(r, b) - g, 0.0, 1.0)     # 1 on the bare background, 0 on greys, greens and browns
    out = flood(mag > SOFT.get(name, 0.22))           # the background joined to the edge, with its pink glow
    hole = mag > 0.62                                 # and what shows through frames and railings
    if name in GLASS:
        hole = np.zeros_like(out)
        glass = (mag > 0.10) & ~out
        lum = np.clip((r + g + b) / 3.0, 0.0, 1.0)
        for c, v in ((r, 0.60), (g, 0.71), (b, 0.76)):
            c[glass] = v * (0.55 + 0.6 * lum[glass])
    clear = out | hole
    alpha = np.where(clear, 0.0, 1.0)
    # no purple rim: the pixels next to the cut lose the magenta that bled into them; inside, purple things keep theirs
    near = grow(clear, 4 if name not in SOFT else 1)
    k = np.where(near, 1.0, np.clip((mag - 0.35) / 0.3, 0.0, 1.0) * (0.0 if name in SOFT else 0.6))
    if name not in GLASS:
        r = r - k * np.maximum(r - (g + 0.10 + 0.35 * np.maximum(r - b, 0)), 0.0) * (np.minimum(r, b) > g)
        b = b - k * np.maximum(b - (g + 0.02), 0.0) * (np.minimum(r, b) > g)
    else:
        b = np.where(near, np.minimum(b, g + 0.04), b)
        r = np.where(near & (np.minimum(r, b) > g), np.minimum(r, g + 0.12), r)
    if name in ("galaxy", "info"):                    # holograms: their magenta tint becomes deep blue light
        t = np.clip((mag - 0.12) / 0.25, 0.0, 1.0)
        r = r - t * np.maximum(r - g * 0.9, 0.0) * 0.9
        g = g + t * 0.10
    im = Image.fromarray((np.clip(np.dstack([r, g, b, alpha]), 0, 1) * 255).astype(np.uint8), "RGBA")
    # a soft one-pixel edge
    al = Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
    im.putalpha(Image.fromarray(np.clip(np.asarray(al).astype(int) * 2 - 200, 0, 255).astype(np.uint8)))
    box = Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).getbbox()
    return bleed(im.crop((max(0, box[0] - 2), max(0, box[1] - 2), box[2] + 2, box[3] + 1)))


def grow(m, n):
    for _ in range(n):
        o = m.copy()
        o[1:] |= m[:-1]; o[:-1] |= m[1:]; o[:, 1:] |= m[:, :-1]; o[:, :-1] |= m[:, 1:]
        m = o
    return m


def flood(m):
    """the part of the mask that is joined to the border"""
    out = np.zeros_like(m)
    out[0], out[-1], out[:, 0], out[:, -1] = m[0], m[-1], m[:, 0], m[:, -1]
    while True:
        n = out.copy()
        n[1:] |= out[:-1]; n[:-1] |= out[1:]; n[:, 1:] |= out[:, :-1]; n[:, :-1] |= out[:, 1:]
        n &= m
        if (n == out).all():
            return out
        out = n


def bleed(im):
    """clear pixels take the colour of the nearest edge, so smaller copies have no dark or pink rim"""
    a = np.asarray(im).astype(np.float32)
    solid = (a[..., 3:] > 200).astype(np.float32)
    col, w = a[..., :3] * solid, solid.copy()
    for _ in range(10):
        c2, w2 = col.copy(), w.copy()
        for ax, d in ((0, 1), (0, -1), (1, 1), (1, -1)):
            c2 += np.roll(col, d, ax); w2 += np.roll(w, d, ax)
        fill = (w == 0) & (w2 > 0)
        col = np.where(fill, c2 / np.maximum(w2, 1), col); w = np.where(fill, 1.0, w)
    rgb = np.where(solid > 0, a[..., :3], col)
    return Image.fromarray(np.dstack([rgb, a[..., 3:]]).astype(np.uint8), "RGBA")


def main(src):
    parts = []
    for s, names in NAMES.items():
        im = Image.open(f"{src}/E{s}.jpg").convert("RGB")
        cw, ch = im.width // 4, im.height // 2
        for i, n in enumerate(names):
            x, y = (i % 4) * cw, (i // 4) * ch
            parts.append((n, cut(im.crop((x, y, x + cw, y + ch)), n)))
    parts.sort(key=lambda p: -p[1].height)
    x = y = row = 0
    at = {}
    for n, p in parts:
        if x + p.width + PAD > SHEET_W:
            x, y, row = 0, y + row + PAD, 0
        at[n] = [x, y, p.width, p.height]
        x += p.width + PAD
        row = max(row, p.height)
    sheet = Image.new("RGBA", (SHEET_W, y + row), (90, 90, 70, 0))
    for n, p in parts:
        sheet.paste(p, tuple(at[n][:2]))
    sheet.save("assets/port/props.png")
    im = Image.open(f"{src}/E6.jpg").convert("RGB")
    cw, ch = im.width // 4, im.height // 2
    walls, wat = Image.new("RGB", (304 * 4, 183 * 2)), {}
    for i, n in enumerate(WALLS):
        x, y = (i % 4) * cw, (i // 4) * ch
        c = im.crop((x, y, x + cw, y + ch))
        a = np.asarray(c).astype(int)
        m = np.minimum(a[..., 0], a[..., 2]) - a[..., 1] < 120
        ys, xs = np.nonzero(m)
        c = c.crop((xs.min() + 2, ys.min() + 2, xs.max() - 1, ys.max() - 1)).resize((304, 183), Image.LANCZOS)
        walls.paste(c, ((i % 4) * 304, (i // 4) * 183))
        wat[n] = [(i % 4) * 304, (i // 4) * 183, 304, 183]
    walls.save("assets/port/walls.jpg", quality=92)
    json.dump({"size": list(sheet.size), "props": at, "walls_size": list(walls.size), "walls": wat}, open("assets/port/props.json", "w"), indent=1)
    print(sheet.size, len(at), "props")


main(sys.argv[1])
