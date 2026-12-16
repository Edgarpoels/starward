"""Stack the two screen tiles of a 3x2 Gemini face sheet and cut 6 square 256 px portraits.
usage: cut_face_sheet.py tile1.png tile2.png sheet_out.png portraits_dir prefix"""
import sys
from PIL import Image
t1, t2 = Image.open(sys.argv[1]).convert("RGB"), Image.open(sys.argv[2]).convert("RGB")
W = t1.width
H = round(W * 1664 / 2496)
sheet = Image.new("RGB", (W, H))
sheet.paste(t1, (0, 0))
sheet.paste(t2.crop((0, 0, W, H - t1.height)), (0, t1.height))
sheet.save(sys.argv[3])
# gutters: darkest columns / rows near the thirds and the half
g = sheet.convert("L")
def dark_line(axis, near, span=40):
    best, bv = near, 1e9
    for p in range(near - span, near + span):
        box = (p, 0, p + 1, H) if axis == "x" else (0, p, W, p + 1)
        v = sum(g.crop(box).getdata())
        if v < bv:
            best, bv = p, v
    return best
xs = [0, dark_line("x", W // 3), dark_line("x", 2 * W // 3), W]
ys = [0, dark_line("y", H // 2), H]
k = 0
for r in range(2):
    for c in range(3):
        cell = sheet.crop((xs[c] + 6, ys[r] + 6, xs[c + 1] - 6, ys[r + 1] - 6))
        s = min(cell.size)
        cell = cell.crop(((cell.width - s) // 2, 0, (cell.width - s) // 2 + s, s)).resize((256, 256), Image.LANCZOS)
        # humans: prefix_0..5 by skin tone; aliens (6th arg "alien"): top row f,m,x then bottom row f,m,x
        name = "%s_%d" % (sys.argv[5], k) if len(sys.argv) < 7 else "%s_%s_%d" % (sys.argv[5], "fmx"[k % 3], k // 3)
        cell.save("%s/%s.png" % (sys.argv[4], name))
        k += 1
print("cut", xs, ys)
