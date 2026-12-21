"""contact sheet: each texture tiled 2x2 with its name.  python -I contact.py OUT.png TEX..."""
import os, sys
from PIL import Image, ImageDraw, ImageFont
out, files = sys.argv[1], sys.argv[2:]
C, COLS, LH = 300, 6, 22
rows = (len(files) + COLS - 1) // COLS
sheet = Image.new("RGB", (COLS * C, rows * (C + LH) + 34), (18, 19, 22))
d = ImageDraw.Draw(sheet)
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 15)
    big = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 20)
except OSError:
    font = big = ImageFont.load_default()
d.text((8, 6), "Starward env kit, round 7: Gemini textures in assets/env/tex (each tiled 2x2)", fill=(230, 230, 230), font=big)
for i, f in enumerate(files):
    t = Image.open(f).convert("RGB").resize((C // 2, C // 2), Image.LANCZOS)
    x, y = (i % COLS) * C, 34 + (i // COLS) * (C + LH)
    for k in range(4):
        sheet.paste(t, (x + (k % 2) * C // 2, y + (k // 2) * C // 2))
    d.text((x + 6, y + C + 2), os.path.splitext(os.path.basename(f))[0], fill=(235, 220, 160), font=font)
sheet.save(out, optimize=True)
print(out, sheet.size, os.path.getsize(out) // 1024, "KB")
