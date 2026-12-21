"""Import settings for the kit's textures: VRAM-compressed with mipmaps (3D use, phones), normal maps
flagged as such. Godot gives a freshly dropped picture the 2D defaults (no mipmaps); run this after
dropping Gemini textures into assets/env/tex and importing once, then import again:
    godot --headless --path . --import
    /opt/bl/bin/python -I tools/env/fix_imports.py
    godot --headless --path . --import
(EnvMaterials also builds mipmaps at load time for a texture that has none, so a missed step only costs load time.)
"""
import glob
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
n = 0
for p in glob.glob(os.path.join(ROOT, "assets", "env", "tex", "**", "*.import"), recursive=True):
    s = open(p).read()
    t = re.sub(r"compress/mode=\d", "compress/mode=2", s)
    t = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", t)
    is_n = "_normal." in os.path.basename(p)
    t = re.sub(r"compress/normal_map=\d", "compress/normal_map=%d" % (1 if is_n else 2), t)
    if t != s:
        # a changed import must be redone: drop the stale cache entry
        t = re.sub(r'\nmetadata=\{[^}]*\}', "", t)
        open(p, "w").write(t)
        n += 1
print("fixed", n, "import files")
