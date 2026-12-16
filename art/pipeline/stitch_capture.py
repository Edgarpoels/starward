"""Stitch two screen captures of a 16:9 Gemini sheet (top view + bottom strip) into one image.
usage: stitch_capture.py <top.png> <bottom_strip.png> <out.png>"""
import sys
from PIL import Image
a = Image.open(sys.argv[1]).convert("RGB"); b = Image.open(sys.argv[2]).convert("RGB")
c = Image.new("RGB", (1568, 882), a.getpixel((4, 4))); c.paste(a, (0, 0)); c.paste(b, (0, 635)); c.save(sys.argv[3])
