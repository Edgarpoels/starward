"""Finds where each ship sprite's two engines are, for the twin-engine flames in fights.
Sprites are drawn nose up. For each half of the ship (left, right) it takes the opaque
pixels in the rearmost 15% of the hull and uses their centre (x) and the rearmost opaque
row (y). Writes src/data/engine_pods.json: {sprite path: [x, y]} for the right-hand pod,
as fractions of the sprite's width and height from its centre (+y towards the tail); the
left pod is the mirror (-x, y). Run: python3 tools/combat/engine_pods.py  (needs Pillow)"""
from PIL import Image
import glob
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
# measured by eye where the guess picks the wrong part (the player's hulls): the scout's
# two side pods at the back corners, the Vanguard's outer pair of nozzles
BY_EYE = {"res://assets/map/ship.png": [0.42, 0.42], "res://assets/map/vanguard.png": [0.27, 0.47]}


def pods(path):
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    a = im.getchannel("A").load()
    rows = [y for y in range(h) if any(a[x, y] > 128 for x in range(w))]
    top, bot = rows[0], rows[-1]
    band = bot - int((bot - top) * 0.15)
    out = []
    for side in (0, 1):
        xs = []
        ys = []
        for y in range(band, bot + 1):
            for x in (range(0, w // 2) if side == 0 else range(w // 2, w)):
                if a[x, y] > 128:
                    xs.append(x)
                    ys.append(y)
        if not xs:
            out.append((0.25 if side else -0.25, 0.42))
            continue
        cx = sum(xs) / len(xs)
        fx = (cx + 0.5 - w / 2) / w
        fy = (max(ys) + 0.5 - h / 2) / h
        out.append((fx, fy))
    # one pair, mirrored: the average of the two sides, at least 8% off the centre line
    fx = max(0.08, (abs(out[0][0]) + abs(out[1][0])) / 2)
    fy = (out[0][1] + out[1][1]) / 2
    return [round(fx, 3), round(fy, 3)]


def main():
    res = {}
    for f in ["assets/map/ship.png", "assets/map/vanguard.png"] + sorted(glob.glob(os.path.join(ROOT, "assets/ships/*.png"))):
        rel = os.path.relpath(os.path.join(ROOT, f) if not os.path.isabs(f) else f, ROOT)
        key = "res://" + rel.replace(os.sep, "/")
        res[key] = BY_EYE.get(key) or pods(os.path.join(ROOT, rel))
    with open(os.path.join(ROOT, "src/data/engine_pods.json"), "w") as fh:
        json.dump(res, fh, indent=1, sort_keys=True)
    print(len(res), "sprites")


if __name__ == "__main__":
    main()
