"""Build a walking rig for a figure from the base parts (the gold captain, human_aurel_m) and
the figure's own painted side view (art/figures_painted/<key>/dir2.png, facing left).
All figures share one body and uniform cut, so:
  head   - cut from the figure's own side view at the neck
  cloth  - base parts, gold cloth re-tinted to the figure's uniform colour (gold trim kept)
  hand   - base hand re-tinted to the figure's skin
  boot   - base boot, or the figure's own feet where they are not boots (vaurak, krellid)
  tail   - cut from the side view if there is one (vaurak)
  girth  - limbs and torso scaled to the figure's own width
Usage: python build_rig_from_base.py <key> [...]"""
import sys, os, json
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
BASE = os.path.join(ROOT, "assets", "deckcrew", "human_aurel_m", "rig")
OWN_FEET = ("vaurak", "krellid")
lum = lambda c: 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]

def median(px):
    px = sorted(px, key=lum)
    return px[len(px) // 2] if px else (128, 128, 128)

def rows(im, y):
    p = im.load(); xs = [x for x in range(im.width) if p[x, y][3] > 128]
    return (xs[0], xs[-1]) if xs else None

def cloth_tint(im, base_med, target):
    """gold cloth -> target colour by brightness. Measured on the base parts: cloth, even in
    its highlights, never goes above red 166, while the gold trim (cuffs, stripe, star) reaches
    170-230. So trim is told apart by absolute brightness, with a soft step between."""
    p = im.load(); bl = lum(base_med); w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = p[x, y]
            if a == 0 or not (r >= g >= b and g > r * 0.68):
                continue
            t = min(1.0, max(0.0, (r - 172) / 24.0))
            k = min(lum((r, g, b)) / bl, 1.7)
            n = [min(255, target[i] * k) for i in range(3)]
            p[x, y] = tuple(int(n[i] * (1 - t) + (r, g, b)[i] * t) for i in range(3)) + (a,)

def skin_tint(im, y0, base_skin, target):
    p = im.load(); bl = lum(base_skin)
    for y in range(y0, im.height):
        for x in range(im.width):
            r, g, b, a = p[x, y]
            if a == 0 or g > r * 0.72:
                continue
            k = lum((r, g, b)) / bl
            p[x, y] = tuple(int(min(255, target[i] * k)) for i in range(3)) + (a,)

def build(key):
    race = key.split("_")[0]
    out = os.path.join(ROOT, "assets", "deckcrew", key, "rig")
    os.makedirs(out, exist_ok=True)
    rig = json.load(open(os.path.join(BASE, "rig.json")))
    parts = {n: Image.open(os.path.join(BASE, n + ".png")).convert("RGBA") for n in rig}
    side = Image.open(os.path.join(ROOT, "art", "figures_painted", key, "dir2.png")).convert("RGBA")
    side = side.crop(side.getbbox())
    W, H = side.size
    sp = side.load()
    # body column: the widest run of the chest rows tells where the trunk is (tails stick out lower)
    chest = rows(side, int(H * 0.3))
    bx0, bx1 = chest
    # base standing height in part px, as CutoutRig measures it
    ln = lambda n: ((rig[n]["bot"][0] - rig[n]["top"][0]) ** 2 + (rig[n]["bot"][1] - rig[n]["top"][1]) ** 2) ** 0.5
    stand = ln("thigh") + ln("shin") + ln("boot") + (rig["torso"]["top"][1] - rig["torso"]["neck"][1]) + rig["head"]["top"][1]
    f = stand / H                                     # side-view px -> part px
    # --- head: cut at the narrowest row of the neck
    best, ny = 1e9, int(H * 0.14)
    # the neck is the narrowest row BELOW the widest row of the head (horns and hair sit above)
    wide, wy = 0, 0
    for y in range(int(H * 0.02), int(H * 0.13)):
        r = rows(side, y)
        if r and r[1] - r[0] > wide:
            wide, wy = r[1] - r[0], y
    for y in range(wy + int(H * 0.02), int(H * 0.21)):
        r = rows(side, y)
        if r and r[1] - r[0] < best:
            best, ny = r[1] - r[0], y
    cut = min(H - 1, ny + int(H * 0.025))             # a little collar, hidden under the torso
    head = side.crop((0, 0, W, cut)); hb = head.getbbox(); head = head.crop(hb)
    nr = rows(side, ny)
    neck_x = ((nr[0] + nr[1]) / 2 - hb[0]) * f
    head = head.resize((max(1, int(head.width * f)), max(1, int(head.height * f))), Image.LANCZOS)
    parts["head"] = head
    rig["head"] = {"top": [round(neck_x, 1), round((ny - hb[1]) * f, 1)], "bot": [0, 0]}
    # --- colours
    cloth_px = [sp[x, y][:3] for y in range(int(H * 0.27), int(H * 0.4), 2) for x in range(bx0, bx1, 2) if sp[x, y][3] > 200]
    target = median(cloth_px)
    bt = parts["torso"]; btp = bt.load()
    base_med = median([btp[x, y][:3] for y in range(int(bt.height * 0.3), int(bt.height * 0.7), 3) for x in range(0, bt.width, 3) if btp[x, y][3] > 200])
    hp = head.load()
    face = [hp[x, y][:3] for y in range(int(head.height * 0.4), int(head.height * 0.7), 2) for x in range(int(head.width * 0.15), int(head.width * 0.55), 2) if hp[x, y][3] > 200]
    skin = median(face)
    fa = parts["farm"]; fp = fa.load(); hy = int(fa.height * 0.78)
    base_skin = median([fp[x, y][:3] for y in range(hy, fa.height, 2) for x in range(0, fa.width, 2) if fp[x, y][3] > 200 and fp[x, y][1] <= fp[x, y][0] * 0.72])
    if not key.startswith("human_aurel"):
        for n in ("torso", "uarm", "farm", "thigh", "shin", "boot"):
            cloth_tint(parts[n], base_med, target)
    skin_tint(parts["farm"], hy, base_skin, skin)
    # --- own feet (claws, insect legs): the bottom of the side view
    if race in OWN_FEET:
        y0 = int(H * (0.74 if race == "krellid" else 0.83))
        feet = side.crop((0, y0, min(W, bx1 + int(W * 0.05)) if race == "vaurak" else W, H))
        # drop the tail from the feet crop: keep only columns near the trunk
        fb = feet.getbbox(); feet = feet.crop(fb)
        feet = feet.resize((max(1, int(feet.width * f)), max(1, int(feet.height * f))), Image.LANCZOS)
        tr = rows(feet, min(feet.height - 1, 3))
        parts["boot"] = feet
        rig["boot"] = {"top": [round((tr[0] + tr[1]) / 2, 1), round(feet.height * 0.06, 1)], "bot": [round(feet.width / 2, 1), feet.height]}
        # the trouser parts end where the feet begin: shorten the leg so the height still matches
        want = (H - y0) * f
        extra = want - ln("boot")
        if abs(extra) > 4:
            cutpx = min(ln("shin") * 0.7, max(0.0, extra))
            rig["shin"]["bot"][1] = round(rig["shin"]["bot"][1] - cutpx, 1)
            sh = parts["shin"]; parts["shin"] = sh.crop((0, 0, sh.width, int(sh.height - cutpx)))
    # --- tail: everything behind the trunk below the waist
    tail_x = bx1 + int(W * 0.02)
    tl = side.crop((tail_x, int(H * 0.45), W, H)) if W - tail_x > W * 0.2 else None
    if tl is not None and tl.getbbox():
        tb = tl.getbbox(); tl = tl.crop(tb)
        if tl.width * tl.height > 0 and tl.width > W * 0.15:
            tl = tl.resize((max(1, int(tl.width * f)), max(1, int(tl.height * f))), Image.LANCZOS)
            parts["tail"] = tl
            rig["tail"] = {"top": [0, round(tl.height * 0.08, 1)], "bot": [tl.width, tl.height],
                           "at": [round(bt.width * 0.3, 1), round(-bt.height * 0.12, 1)]}   # from the hip: back and up
    # --- girth: this figure's trunk width against the base figure's
    bs = Image.open(os.path.join(ROOT, "art", "figures_painted", "human_aurel_m", "dir2.png")).convert("RGBA")
    bs = bs.crop(bs.getbbox()); br = rows(bs, int(bs.height * 0.3))
    rig["girth"] = round(max(0.97, min(1.15, ((bx1 - bx0) / H) / ((br[1] - br[0]) / bs.height))), 3)
    for n, im in parts.items():
        if n in rig and isinstance(rig[n], dict):
            im.save(os.path.join(out, n + ".png"))
    json.dump(rig, open(os.path.join(out, "rig.json"), "w"), indent=1)
    print(key, "cloth", target, "skin", skin, "girth", rig["girth"], "tail" if "tail" in rig else "")

for k in sys.argv[1:]:
    build(k)
