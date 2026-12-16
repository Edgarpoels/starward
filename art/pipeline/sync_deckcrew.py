"""Copy painted turnaround frames (art/figures_painted/<key>/dirN.png) into assets/deckcrew,
scaled to at most 280 px tall (3x the 92 px deck height, so full screen at 1080p stays sharp)."""
import os
from PIL import Image
SRC, DST, H = "art/figures_painted", "assets/deckcrew", 280
for key in sorted(os.listdir(SRC)):
    files = ["dir%d.png" % i for i in range(8)]
    if not all(os.path.exists(os.path.join(SRC, key, f)) for f in files):
        continue
    os.makedirs(os.path.join(DST, key), exist_ok=True)
    files += [f for f in ("walk%d.png" % i for i in range(8)) if os.path.exists(os.path.join(SRC, key, f))]
    for f in files:
        im = Image.open(os.path.join(SRC, key, f))
        if im.height > H:
            im = im.resize((round(im.width * H / im.height), H), Image.LANCZOS)
        im.save(os.path.join(DST, key, f))
    print("synced", key)
