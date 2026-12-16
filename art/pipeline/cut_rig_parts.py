"""Cut a Gemini cut-out PARTS SHEET (7 parts in a row on white: head, torso, upper arm, forearm,
thigh, shin, boot) into assets/deckcrew/<key>/rig/<part>.png and write rig.json with the
joints (texture px): top = the pivot this part turns about, bot = where its child attaches.
Usage: python cut_rig_parts.py sheet.png out_dir"""
import sys, os, json
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from cut_walk_row import key_out, drop_specks

PARTS = ["head", "torso", "uarm", "farm", "thigh", "shin", "boot"]
src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
w, h = im.size
im.paste((255, 255, 255), (w - 30, h - 40, w, h))
px = im.load()
cols = [any(min(px[x, y]) < 225 for y in range(0, h, 2)) for x in range(w)]
runs, x = [], 0
while x < w:
    if cols[x]:
        s = x
        while x < w and cols[x]:
            x += 1
        if x - s > 25:
            runs.append((s, x))
    x += 1
assert len(runs) == 7, runs
os.makedirs(out, exist_ok=True)
rig = {}
def rows_centre(a, y0, y1):
    p = a.load(); xs = [x for y in range(y0, y1) for x in range(a.width) if p[x, y][3] > 128]
    return sum(xs) / len(xs) if xs else a.width / 2
def row_width(a, y):
    p = a.load(); xs = [x for x in range(a.width) if p[x, y][3] > 128]
    return (xs[-1] - xs[0]) if xs else a.width / 2
for name, (a, b) in zip(PARTS, runs):
    fr = drop_specks(key_out(im.crop((max(0, a - 4), 0, min(w, b + 4), h)).convert("RGBA")))
    fr = fr.crop(fr.getbbox())
    fr.save(os.path.join(out, name + ".png"))
    W, H = fr.size
    rt = min(row_width(fr, int(H * 0.12)) * 0.5, H * 0.2)
    rb = min(row_width(fr, int(H * 0.88)) * 0.5, H * 0.2)
    j = {"top": [rows_centre(fr, 0, max(1, int(H * 0.08))), rt * 0.95],
         "bot": [rows_centre(fr, int(H * 0.92), H), H - rb * 0.95]}
    if name == "torso":
        j = {"top": [rows_centre(fr, int(H * 0.94), H), H * 0.905],     # hip: middle of the bottom cap
             "bot": [W * 0.44, H * 0.2],                                 # shoulder: middle of the chest, not the socket Gemini draws at the back
             "neck": [W * 0.6, H * 0.09]}
    if name == "head":
        j = {"top": [rows_centre(fr, int(H * 0.86), int(H * 0.95)), H * 0.9], "bot": [0, 0]}
    if name == "boot":
        j = {"top": [rows_centre(fr, 0, max(1, int(H * 0.1))), H * 0.12], "bot": [rows_centre(fr, int(H * 0.9), H), H]}
    rig[name] = {k: [round(v[0], 1), round(v[1], 1)] for k, v in j.items()}
    print(name, (W, H), rig[name])
json.dump(rig, open(os.path.join(out, "rig.json"), "w"), indent=1)
