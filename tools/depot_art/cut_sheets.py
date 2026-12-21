"""Cut the Gemini depot sheets into the pictures the Trade Depot draws (assets/depot/).

    python3 -I tools/depot_art/cut_sheets.py B1_ore_samples.jpg B2_refined_products.jpg

Both sheets are 2048 px squares, 4 x 4 cells of 512 px on a plain dark background, in the
order the prompts asked for (docs: Gemini prompts, Trade Depot and Ship's Comms art). The
background is removed by a flood fill from each cell's edge, so dark parts inside a sample
(basalt holes, ilmenite crystals, the acid drum's band) stay. Each sample is trimmed,
centred and saved at 192 x 192 px as ore_<id>.png or product_<id>.png."""
import sys
import numpy as np
from PIL import Image, ImageFilter

ORES = ['water_ice', 'iron_oxide', 'ilmenite', 'nickel_iron', 'olivine', 'sulfate_salts', 'rare_earths', 'sulfur',
        'diamond', 'basalt', 'platinum', 'hydrocarbons', 'ammonia_ice', 'nitrogen_ice']
PRODUCTS = ['iron', 'steel', 'titanium', 'magnesium', 'neodymium', 'sulfuric_acid', 'optics', 'glass', 'catalyst', 'FUEL']


def grow(m):
    o = m.copy(); o[1:] |= m[:-1]; o[:-1] |= m[1:]; o[:, 1:] |= m[:, :-1]; o[:, :-1] |= m[:, 1:]
    return o


def cut(sheet, names, prefix, out="assets/depot"):
    A = np.asarray(Image.open(sheet).convert("RGB")).astype(float)
    bg = np.median(np.concatenate([A[:40, :40].reshape(-1, 3), A[-40:, -40:].reshape(-1, 3)]), axis=0)
    for k, n in enumerate(names):
        r, c = divmod(k, 4)
        a = A[r * 512:r * 512 + 512, c * 512:c * 512 + 512]
        d = np.sqrt(((a - bg) ** 2).sum(2))
        near = d < 11.0
        reach = np.zeros_like(near)
        reach[0], reach[-1], reach[:, 0], reach[:, -1] = near[0], near[-1], near[:, 0], near[:, -1]
        while True:
            nx = grow(reach) & near
            if (nx == reach).all():
                break
            reach = nx
        alpha = np.where(reach, 0.0, 1.0)
        edge = grow(~reach) & reach
        alpha[edge] = np.clip((d[edge] - 4.0) / 7.0, 0, 1)
        al = Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
        cell = Image.fromarray(a.astype(np.uint8)).convert("RGBA")
        cell.putalpha(al)
        ys, xs = np.nonzero(np.asarray(al) > 60)
        side = max(xs.max() - xs.min(), ys.max() - ys.min()) + 16
        cx, cy = (xs.min() + xs.max()) // 2, (ys.min() + ys.max()) // 2
        box = (cx - side // 2, cy - side // 2, cx - side // 2 + side, cy - side // 2 + side)
        cell.crop(box).resize((192, 192), Image.LANCZOS).save("%s/%s_%s.png" % (out, prefix, n))


if __name__ == "__main__":
    cut(sys.argv[1], ORES, "ore")
    cut(sys.argv[2], PRODUCTS, "product")
