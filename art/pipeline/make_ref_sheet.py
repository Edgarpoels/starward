"""Stitch Blender reference renders (8 directions x 4 walk frames) into one 3:2 sheet
on chroma green, for Gemini to paint over.
Usage: python make_ref_sheet.py <ref dir> <out.png>"""
import os, sys
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
CW, CH = 312, 416           # 8 x 312 = 2496, 4 x 416 = 1664: Gemini's 3:2 output size
sheet = Image.new("RGB", (CW * 8, CH * 4), (0, 255, 0))
for di in range(8):
    for f in range(4):
        im = Image.open(os.path.join(src, "d%d_f%d.png" % (di, f))).convert("RGBA")
        im = im.resize((CW, int(im.height * CW / im.width)), Image.LANCZOS)
        y = f * CH + (CH - im.height) // 2
        sheet.paste(im, (di * CW, y), im)
sheet.save(out)
print("sheet", out, sheet.size)
