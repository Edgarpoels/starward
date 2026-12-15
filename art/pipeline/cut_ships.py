# Cut each 3-ship Gemini sheet into three transparent sprites (chroma key green or magenta).
# usage: python cut_ships.py <src_dir> <out_dir>
import sys, os
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
NAMES = {"terran": ["terran_early", "terran_middle", "terran_late"],
         "sol_civil": ["sol_drone", "sol_raider", "sol_surveyor"],
         "krellid": ["krellid_early", "krellid_middle", "krellid_late"],
         "sylvari": ["sylvari_early", "sylvari_middle", "sylvari_late"],
         "vaurak": ["vaurak_early", "vaurak_middle", "vaurak_late"],
         "aethel": ["aethel_early", "aethel_middle", "aethel_late"],
         "oort": ["oort_early", "oort_middle", "oort_late"],
         "pyre": ["pyre_early", "pyre_middle", "pyre_late"]}
def key(im, magenta):
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            k = (min(r, b) - g) if magenta else (g - max(r, b))
            if k > 100:
                px[x, y] = (0, 0, 0, 0)
            elif k > 40:
                al = int(255 * (100 - k) / 60)
                if magenta:
                    r = b = min(r, b, g + 40)   # despill
                else:
                    g = min(g, max(r, b))
                px[x, y] = (r, g, b, al)
            elif not magenta and g > max(r, b):
                px[x, y] = (r, max(r, b), b, a)
    return im
for base, names in NAMES.items():
    im = Image.open(os.path.join(src, base + ".jpg"))
    im = key(im.resize((im.width // 2, im.height // 2), Image.LANCZOS), base == "sylvari")
    a = im.split()[3]
    w, h = im.size
    cols = [max(a.getpixel((x, y)) for y in range(0, h, 2)) > 40 for x in range(w)]
    runs, start = [], None
    for x, on in enumerate(cols + [False]):
        if on and start is None: start = x
        if not on and start is not None:
            if x - start > 20: runs.append((start, x))
            start = None
    # merge runs separated by tiny gaps (booms, cables)
    merged = []
    for r in runs:
        if merged and r[0] - merged[-1][1] < 12:
            merged[-1] = (merged[-1][0], r[1])
        else:
            merged.append(r)
    merged = sorted(merged, key=lambda r: r[1] - r[0], reverse=True)[:3]
    merged.sort()
    if len(merged) != 3:
        print("WARN", base, merged)
    for (x0, x1), name in zip(merged, names):
        crop = im.crop((x0, 0, x1, h))
        bb = crop.split()[3].point(lambda v: 255 if v > 40 else 0).getbbox()
        crop = crop.crop(bb)
        crop.thumbnail((512, 512), Image.LANCZOS)
        crop.save(os.path.join(out, name + ".png"))
        print(name, crop.size)
