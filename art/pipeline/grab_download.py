"""Copy the newest Gemini download (a finished .tmp/.png/.jpg in Downloads) to a jpg."""
import sys, os, glob
from PIL import Image
dl = os.path.expanduser("~/Downloads")
files = [f for f in glob.glob(os.path.join(dl, "*")) if os.path.splitext(f)[1].lower() in (".tmp", ".png", ".jpg", ".jpeg", ".webp")]
f = max(files, key=os.path.getmtime)
im = Image.open(f)
print(f, im.size)
im.convert("RGB").save(sys.argv[1], quality=95)
