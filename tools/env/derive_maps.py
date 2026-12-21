"""Derive normal, roughness and AO maps from a colour texture (PIL + numpy only), keeping them tileable.

    /opt/bl/bin/python -I tools/env/derive_maps.py assets/env/tex/MINE-FLOOR.png [more.png ...]
        [--out DIR] [--strength 3.0] [--rough 0.75] [--fmt png|jpg] [--tileable] [--size N]

For IN = <dir>/<name>.<ext> it writes <out or dir>/<name>_normal.<fmt>, _rough.<fmt>, _ao.<fmt>.
  height    ~ blurred luminance, with dark creases (seams, cracks, rivet rims) pushed down
  normal    OpenGL convention (green up), as Godot wants; from the wrapped height gradient
  roughness wet / dark = smoother, worn edges (strong local contrast) = rougher, around --rough
  ao        cavities at three scales (seams, plates, blotches)
Every filter wraps round the edges (FFT blur, np.roll gradients), so a tileable input gives tileable
maps. --tileable first makes a non-tileable picture tile (offset-and-blend) and writes it as
<name>_tile.<fmt>; EnvMaterials prefers that file when it exists.
"""
import os
import sys

import numpy as np
from PIL import Image


def lum(rgb):
    return rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114


def blur(a, sigma):
    """periodic Gaussian blur via FFT (wraps round the edges)"""
    if sigma <= 0:
        return a
    h, w = a.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.rfftfreq(w)[None, :]
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx ** 2 + fy ** 2))
    return np.fft.irfft2(np.fft.rfft2(a) * g, s=a.shape)


def make_tileable(rgb, frac=0.25):
    """blend the picture with itself shifted by half, the seams hidden under the middle"""
    h, w, _ = rgb.shape
    sh = np.roll(np.roll(rgb, h // 2, 0), w // 2, 1)
    yy = np.minimum(np.arange(h), h - 1 - np.arange(h)) / (h * frac)
    xx = np.minimum(np.arange(w), w - 1 - np.arange(w)) / (w * frac)
    m = np.clip(np.minimum(yy[:, None], xx[None, :]), 0, 1)[..., None]
    m = m * m * (3 - 2 * m)
    return rgb * m + sh * (1 - m)


def height_of(rgb):
    L = lum(rgb)
    L = (L - L.mean()) / (L.std() + 1e-6)
    s = max(1.0, L.shape[0] / 512.0)          # the same physical scale whatever the resolution
    h = 0.55 * blur(L, 1.0 * s) + 0.45 * blur(L, 5.0 * s)
    crease = np.clip(blur(L, 3.0 * s) - L, 0, None)          # dark lines are cuts, not paint
    h -= 0.9 * blur(crease, 0.8 * s)
    return h


def normal_of(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    k = strength * 512.0 / h.shape[0] * 0.25
    n = np.stack([-dx * k, dy * k, np.ones_like(h)], -1)     # image rows run down; OpenGL green is up
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def rough_of(rgb, h, base):
    L = lum(rgb)
    s = max(1.0, L.shape[0] / 512.0)
    dark = np.clip((blur(L, 4 * s).mean() - blur(L, 2 * s)) / (L.std() * 2 + 1e-6), 0, 1)   # grime, damp
    edge = np.abs(h - blur(h, 2 * s))
    edge = np.clip(edge / (np.percentile(edge, 95) + 1e-6), 0, 1)
    r = base - 0.35 * dark + 0.18 * edge + 0.04 * (blur(np.random.default_rng(1).standard_normal(L.shape), 6 * s))
    return np.clip(r, 0.08, 1.0)


def ao_of(h):
    s = max(1.0, h.shape[0] / 512.0)
    hn = (h - h.mean()) / (h.std() + 1e-6)
    cav = 0.0
    for sig, w in ((2, 0.35), (8, 0.4), (24, 0.25)):
        cav = cav + w * np.clip(blur(hn, sig * s) - hn, 0, None)
    ao = 1.0 - 0.45 * cav
    return np.clip(ao, 0.25, 1.0)


def save(a, path, fmt, mode):
    im = Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8), mode)
    if fmt == "jpg":
        im.save(path, quality=90, subsampling=0 if mode == "RGB" else None) if mode == "RGB" else im.save(path, quality=90)
    else:
        im.save(path, optimize=True)


def derive(path, out=None, strength=3.0, rough=0.75, fmt="png", tileable=False, size=0):
    im = Image.open(path).convert("RGB")
    if size and im.size[0] != size:
        im = im.resize((size, size), Image.LANCZOS)
    rgb = np.asarray(im).astype(np.float64) / 255.0
    d = out or os.path.dirname(path)
    os.makedirs(d, exist_ok=True)
    name = os.path.splitext(os.path.basename(path))[0]
    if tileable:
        rgb = make_tileable(rgb)
        save(rgb, os.path.join(d, name + "_tile." + fmt), fmt, "RGB")
    h = height_of(rgb)
    outs = {
        "normal": (normal_of(h, strength), "RGB"),
        "rough": (rough_of(rgb, h, rough), "L"),
        "ao": (ao_of(h), "L"),
    }
    paths = []
    for k, (a, mode) in outs.items():
        p = os.path.join(d, "%s_%s.%s" % (name, k, fmt))
        save(a, p, fmt, mode)
        paths.append(p)
    return paths


def main(argv):
    files, opts = [], {"out": None, "strength": 3.0, "rough": 0.75, "fmt": "png", "tileable": False, "size": 0}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a.startswith("--"):
            k = a[2:].split("=")[0]
            if k == "tileable":
                opts["tileable"] = True
            else:
                v = a.split("=", 1)[1] if "=" in a else argv[i + 1]
                if "=" not in a:
                    i += 1
                opts[k] = v if k in ("out", "fmt") else (int(v) if k == "size" else float(v))
        else:
            files.append(a)
        i += 1
    for f in files:
        for p in derive(f, **opts):
            print("wrote", p)


if __name__ == "__main__":
    main(sys.argv[1:])
