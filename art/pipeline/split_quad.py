"""Cut a 2x2 sheet of 16:9 panels (thin black borders) into four jpgs.
usage: split_quad.py sheet out_dir n_tl n_tr n_bl n_br"""
import sys, os
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
W, H = im.size
for i, n in enumerate(sys.argv[3:7]):
    if n == "-":
        continue
    x, y = (i % 2) * W // 2, (i // 2) * H // 2
    c = im.crop((x + 6, y + 6, x + W // 2 - 6, y + H // 2 - 6))
    c.save(os.path.join(sys.argv[2], n + ".jpg"), quality=92)
    print(n, c.size)
