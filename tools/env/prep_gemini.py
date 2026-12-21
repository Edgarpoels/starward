"""Turn the owner's Gemini env pictures (Drive "Starward Gemini art") into kit textures in assets/env/tex:
square, phone-sized (floors 1024, walls and trims 512), 4:1 trim strips stacked into a square, seams
made to wrap (a smooth ramp takes out the step across each edge, detail kept). Then run derive_maps.py.
    /opt/bl/bin/python -I tools/env/prep_gemini.py DOWNLOAD_DIR assets/env/tex
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

SRC, OUT = sys.argv[1], sys.argv[2]
# source -> (kit stem, kind, size)
JOBS = {}
for st in ("MINE", "BRIG", "DERELICT", "STATION"):
    JOBS[st + "-FLOOR"] = (st + "-FLOOR", "sq", 1024)
    JOBS[st + "-WALL"] = (st + "-WALL", "sq", 512)
    JOBS[st + "-TRIM"] = (st + "-TRIM", "strip", 512)
for r in ("TERRAN", "VAURAK", "KRELLID", "SYLVARI", "AETHEL", "OORT", "PYRE", "SCAVENGER"):
    JOBS["DECK-" + r] = (r + "-DECK-FLOOR", "sq", 1024)
JOBS["RUIN-FED-FLOOR"] = ("RUIN-FED-FLOOR", "sq", 1024)
JOBS["RUIN-FED-WALL"] = ("RUIN-FED-WALL", "sq", 512)


def blur1d(a, sigma, axis):
    """gaussian blur along one axis (wrapping), via FFT"""
    n = a.shape[axis]
    f = np.fft.rfftfreq(n)
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * f ** 2)
    shape = [1] * a.ndim
    shape[axis] = len(f)
    return np.fft.irfft(np.fft.rfft(a, axis=axis) * g.reshape(shape), n=n, axis=axis)


def fix_seam(a, axis, band_frac=0.06, lines=2, sigma=1.5):
    """make the wrap along `axis` continuous: the step between the last and the first line is
    spread out as a smooth ramp over a band on each side (detail is kept, only the step goes)"""
    a = np.moveaxis(a, axis, 0).copy()
    n = a.shape[0]
    b = max(4, int(n * band_frac))
    # robust edge lines: mean of 2 lines (jpeg edges are noisy)
    top = a[:lines].mean(0)
    bot = a[-lines:].mean(0)
    delta = blur1d(bot - top, sigma, 0) if sigma > 0 else bot - top          # step across the wrap, lightly smoothed along the seam
    t = np.arange(b) / b
    ramp = (0.5 * (1 + np.cos(np.pi * t)))[:, None, None]   # 1 at the seam -> 0 inside
    a[:b] += 0.5 * delta[None] * ramp
    a[n - b:] -= 0.5 * delta[None] * ramp[::-1]
    return np.moveaxis(a, 0, axis)


def wrap_ratio(a, axis):
    inner = np.abs(np.diff(a, axis=axis)).mean()
    first = np.take(a, 0, axis=axis)
    last = np.take(a, -1, axis=axis)
    return np.abs(first - last).mean() / inner


os.makedirs(OUT, exist_ok=True)
for src, (stem, kind, size) in JOBS.items():
    im = Image.open(os.path.join(SRC, src + ".jpg")).convert("RGB")
    if kind == "sq":
        im = im.resize((size, size), Image.LANCZOS)
    else:
        im = im.resize((size, size // 4), Image.LANCZOS)        # keep the strip's 4:1 shape
    a = np.asarray(im).astype(np.float64)
    before = (wrap_ratio(a, 1), wrap_ratio(a, 0))
    for ax in (0, 1):
        if wrap_ratio(a, ax) > 1.15:
            a = fix_seam(a, ax)
        if wrap_ratio(a, ax) > 1.15:                            # what is left is line detail: a narrow exact pass
            a = fix_seam(a, ax, 0.015, 1, 0.0)
    after = (wrap_ratio(a, 1), wrap_ratio(a, 0))
    if kind == "strip":
        a = np.concatenate([a] * 4, 0)                          # four bands = one square tile
    out = Image.fromarray(np.clip(a + 0.5, 0, 255).astype(np.uint8))
    p = os.path.join(OUT, stem + ".jpg")
    out.save(p, quality=88, subsampling=0, optimize=True)
    print("%-22s -> %-24s %dx%d  wrap x %.2f->%.2f  y %.2f->%.2f  %d KB" % (src, stem + ".jpg", out.size[0], out.size[1], before[0], after[0], before[1], after[1], os.path.getsize(p) // 1024))
