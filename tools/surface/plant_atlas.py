"""Packs the 80 top-down plant sprites (assets/life/plants/<kind>_0..7.png) into one
atlas, assets/life/plants_atlas.png: 8 columns (variants) x 10 rows (kinds), 128 px
cells, each sprite fitted into 120 px and centred, with a clear gutter so mipmaps do
not bleed. One texture keeps the many plants in one draw batch and uses about 7 MB of
video memory with mipmaps (80 separate 256 px sprites would be about 28 MB).
The sprites were cut out from magenta: semi-transparent edge pixels keep a pink-purple
fringe, so magenta is pulled out of them (except the alien plants, which are purple).
Run: python3 tools/surface/plant_atlas.py   (needs Pillow)
Row order must match KINDS in RoverSurface.gd. A last row holds a soft shadow (cell 0)
and a plain white square (cell 1, tinted for trunks), so a plant's shadow, trunk and crown
all come from this one texture and draw in one batch."""
from PIL import Image
import os

KINDS = ["grass", "alien", "jungle", "reed", "acacia", "cactus", "shrub", "conifer", "broadleaf", "moss"]
CELL = 128
FIT = 120
ROOT = os.path.join(os.path.dirname(__file__), "..", "..")


def despill(im):
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if r > g and b > g:         # magenta spill: red and blue both above green;
                r = min(r, int(g * 1.15))   # pull it back to an olive-brown leaf colour
                b = min(b, int(g * 0.85))
            if a < 110:                 # the faintest fringe is mostly key colour: drop it
                a = 0
            px[x, y] = (r, g, b, a)
    return im


def main():
    atlas = Image.new("RGBA", (CELL * 8, CELL * (len(KINDS) + 1)), (0, 0, 0, 0))
    for row, kind in enumerate(KINDS):
        for v in range(8):
            im = Image.open(os.path.join(ROOT, "assets/life/plants/%s_%d.png" % (kind, v))).convert("RGBA")
            if kind != "alien":
                im = despill(im)
            im.thumbnail((FIT, FIT), Image.LANCZOS)
            x = v * CELL + (CELL - im.width) // 2
            y = row * CELL + (CELL - im.height) // 2
            atlas.paste(im, (x, y), im)
    # the extra row: a soft round shadow (alpha falls off towards the edge) and a white square
    sy = CELL * len(KINDS)
    for y in range(CELL):
        for x in range(CELL):
            d = (((x + 0.5 - CELL / 2) ** 2 + (y + 0.5 - CELL / 2) ** 2) ** 0.5) / (FIT / 2)
            a = max(0.0, min(1.0, (1.0 - d) / 0.35))
            atlas.putpixel((x, sy + y), (0, 0, 0, int(255 * a)))
            atlas.putpixel((CELL + x, sy + y), (255, 255, 255, 255))
    atlas.save(os.path.join(ROOT, "assets/life/plants_atlas.png"), optimize=True)
    print("plants_atlas.png", atlas.size)


if __name__ == "__main__":
    main()
