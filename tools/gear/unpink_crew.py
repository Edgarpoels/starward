"""Take leftover magenta key colour out of crew model skins:  python3 tools/gear/unpink_crew.py human_verd_m [...]
Each patch is filled from the paint round it (boot soles that stand alone go boot brown). Rewrites the picture
inside assets/models/crew/<name>.glb and the copy Godot unpacked beside it."""
import io
import json
import os
import struct
import sys
import numpy as np
from PIL import Image
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/models/crew"))


def clean(im):
    a = np.asarray(im.convert("RGB")).astype(float)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    bad = (np.minimum(r, b) > g + 12) & (np.abs(r - b) < 90)
    for _ in range(3):
        p = np.pad(bad, 1)
        bad = bad | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
    have = ~bad & (a.max(-1) > 14)
    out = np.where(have[..., None], a, 0)
    for _ in range(60):
        s, n = np.zeros_like(a), np.zeros(bad.shape)
        for d in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s += np.roll(out * have[..., None], d, (0, 1))
            n += np.roll(have, d, (0, 1))
        new = bad & ~have & (n > 0)
        if not new.any():
            break
        out[new] = s[new] / n[new][:, None]
        have |= new
    out[bad & ~have] = (40, 27, 24)
    a[bad] = out[bad]
    return Image.fromarray(a.clip(0, 255).astype("uint8")), int(bad.sum())


for name in sys.argv[1:]:
    d = open(name + ".glb", "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + n])
    blob = d[28 + n:]
    iv = j["images"][0]["bufferView"]
    parts, at = [], 0
    for i, v in enumerate(j["bufferViews"]):
        raw = blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        if i == iv:
            im, count = clean(Image.open(io.BytesIO(raw)))
            f = io.BytesIO()
            im.save(f, "JPEG", quality=92, subsampling=0)
            raw = f.getvalue()
            open(name + "_albedo.jpg", "wb").write(raw)
        v["byteOffset"], v["byteLength"] = at, len(raw)
        raw += b"\0" * (-len(raw) % 4)
        parts.append(raw)
        at += len(raw)
    blob = b"".join(parts)
    j["buffers"][0]["byteLength"] = len(blob)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    with open(name + ".glb", "wb") as o:
        o.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob)
    print(name, count, "pixels repaired")
