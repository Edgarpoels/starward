"""Procedural placeholder colour textures for the environment kit (numpy + PIL), until the Gemini
textures arrive. Every texture is periodic (2 m of surface = one 512 px tile) and dark, worn and
dirty in the Rain Hollow way: grime in blotches and streaks, rust, scratches, chipped paint.

    /opt/bl/bin/python -I tools/env/make_placeholders.py [--style mine,brig]

Writes assets/env/tex/placeholder/<style>_<surface>.jpg (floor, wall, trim; wood for mine; one
shared hazard_stripes.jpg) and derives their normal / rough / ao maps (tools/env/derive_maps.py).
A Gemini file (assets/env/tex/MINE-FLOOR.png ...) dropped in later wins over these; see EnvMaterials.gd.
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import derive_maps as dm  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "env", "tex", "placeholder")
N = 512


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def spec_noise(rng, beta=2.0, sx=1.0, sy=1.0):
    """periodic 1/f^beta noise, unit std; sx / sy stretch it (a large sy: long vertical streaks)"""
    fy = np.fft.fftfreq(N)[:, None] * sy
    fx = np.fft.rfftfreq(N)[None, :] * sx
    f = np.sqrt(fx ** 2 + fy ** 2)
    f[0, 0] = 1.0
    amp = f ** (-beta / 2.0)
    amp[0, 0] = 0.0
    ph = rng.standard_normal((N, N // 2 + 1)) + 1j * rng.standard_normal((N, N // 2 + 1))
    a = np.fft.irfft2(ph * amp, s=(N, N))
    return (a - a.mean()) / (a.std() + 1e-9)


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cells(rng, n, jitter=1.0, lattice=None):
    """periodic Worley: F1, F2 distances (px) and the cell id per pixel"""
    if lattice is not None:
        pts = lattice
    else:
        pts = rng.uniform(0, N, (n, 2))
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    f1 = np.full((N, N), 1e9, np.float32)
    f2 = np.full((N, N), 1e9, np.float32)
    idx = np.zeros((N, N), np.int32)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(xx - px)
        dx = np.minimum(dx, N - dx)
        dy = np.abs(yy - py)
        dy = np.minimum(dy, N - dy)
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < f1
        f2 = np.where(closer, f1, np.minimum(f2, d))
        idx = np.where(closer, i, idx)
        f1 = np.where(closer, d, f1)
    return f1, f2, idx


def scratches(rng, n, length=(20, 90)):
    a = np.zeros((N, N))
    for k in range(n):
        x, y = rng.uniform(0, N, 2)
        ang = rng.uniform(0, np.pi)
        L = rng.uniform(*length)
        for t in np.linspace(0, L, int(L)):
            a[int(y + np.sin(ang) * t) % N, int(x + np.cos(ang) * t) % N] = rng.uniform(0.5, 1.0)
    return dm.blur(a, 0.6) * 3


def rivet_dots(step, r=4.0, off=0):
    yy, xx = np.mgrid[0:N, 0:N]
    dx = (xx - off) % step - step / 2
    dy = (yy - off) % step - step / 2
    d = np.sqrt(dx * dx + dy * dy)
    return smooth(r - d, -1, 1)


def tread():
    """diamond tread plate: raised lozenges alternating ±45°"""
    yy, xx = np.mgrid[0:N, 0:N].astype(float)
    c = 32.0
    i = np.floor(xx / c)
    j = np.floor(yy / c)
    lx = xx % c - c / 2
    ly = yy % c - c / 2
    s = np.where((i + j) % 2 == 0, 1.0, -1.0)
    u = (lx + s * ly) / np.sqrt(2)
    v = (lx - s * ly) / np.sqrt(2)
    return smooth(1.0 - (u / 11.0) ** 2 - (v / 2.6) ** 2, 0.0, 0.35)


def compose(st, surf, rng):
    """-> rgb in 0..1 (sRGB)"""
    base = BASE[st][surf]
    tone = spec_noise(rng, 2.2)
    fine = spec_noise(rng, 0.8)
    grime_n = spec_noise(rng, 2.6)
    streak = spec_noise(rng, 1.6, sx=1.0, sy=0.06)        # long vertical runs: drips down walls
    rgb = np.ones((N, N, 3)) * hexc(base)
    rgb *= (1 + 0.08 * tone[..., None] + 0.05 * fine[..., None])
    kind = PATTERN[st][surf]
    rust_c = hexc("#6a3418")
    dark = hexc("#0d0b0a")
    if kind in ("tread",):
        t = tread()
        rgb *= (0.85 + 0.3 * t[..., None])
    if kind in ("paint", "panel"):
        # paint over metal, chipped where things knock it
        chip = smooth(spec_noise(rng, 1.9) + 0.35 * fine, 1.5, 1.8)
        rgb = rgb * (1 - chip[..., None]) + hexc("#3c3d3e") * (0.8 + 0.2 * fine[..., None]) * chip[..., None]
    if kind == "panel":
        yy, xx = np.mgrid[0:N, 0:N]
        seam = ((xx % 256) < 3) | ((yy % 256) < 3)
        rgb[seam] *= 0.35
        rgb *= (1 - 0.6 * rivet_dots(64, 3.5, 12))[..., None]
    if kind in ("iron",):
        rgb *= (1 - 0.5 * rivet_dots(42, 4.5, 21)[..., None])
        rgb += 0.25 * rivet_dots(42, 3.0, 20)[..., None] * 0.2
    if kind in ("rock", "stone", "basalt"):
        n = {"rock": 26, "stone": 14, "basalt": 18}[kind]
        f1, f2, idx = cells(rng, n)
        edge = smooth(f2 - f1, 0, {"rock": 10, "stone": 5, "basalt": 4}[kind])
        per = rng.uniform(0.75, 1.2, n)[idx]
        rgb *= (per[..., None] * (0.45 + 0.55 * edge[..., None]))
        if kind == "rock":
            rgb *= (1 + 0.2 * spec_noise(rng, 1.2)[..., None])
        if kind == "basalt":
            vein = smooth(3.0 - (f2 - f1), 0, 3.0) * smooth(spec_noise(rng, 2.0), 0.2, 1.0)
            rgb = rgb * (1 - vein[..., None]) + hexc("#ff5a10") * vein[..., None]
    if kind == "hex":
        lat = []
        for j in range(10):
            for i in range(8):
                lat.append(((i + 0.5 * (j % 2)) * 64.0, (j + 0.5) * 51.2))
        f1, f2, idx = cells(rng, 0, lattice=lat)
        edge = smooth(f2 - f1, 0, 7)
        dome = np.clip(1 - f1 / 34.0, 0, 1)
        rgb *= (0.4 + 0.6 * edge[..., None]) * (0.8 + 0.4 * dome[..., None])
        rgb += hexc("#3a2a05") * (dome ** 3)[..., None]                       # translucent resin centres
    if kind in ("scale",):
        yy, xx = np.mgrid[0:N, 0:N].astype(float)
        u = (xx / 64.0 + yy / 48.0) % 1.0
        v = (xx / 64.0 - yy / 48.0) % 1.0
        e = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))
        rgb *= (0.45 + 0.55 * smooth(e, 0.0, 0.08))[..., None]
        rgb *= (0.8 + 0.4 * ((u + v) % 1.0))[..., None]                       # each scale lit from one edge
    if kind == "facet":
        f1, f2, idx = cells(rng, 34)
        per = rng.uniform(0.7, 1.35, 34)[idx]
        rgb *= per[..., None] * (0.55 + 0.45 * smooth(f2 - f1, 0, 3))[..., None]
        rgb += 0.12 * smooth(3 - (f2 - f1), 0, 3)[..., None] * hexc("#c8b0ff")
    if kind in ("grain", "bark"):
        g = spec_noise(rng, 1.4, sx=0.04 if kind == "grain" else 1.0, sy=1.0 if kind == "grain" else 0.04)
        rings = np.sin(g * 9.0)
        rgb *= (0.75 + 0.25 * rings[..., None])
        if kind == "bark":
            groove = smooth(-g, 0.6, 1.4)
            rgb *= (1 - 0.7 * groove[..., None])
            moss = smooth(spec_noise(rng, 2.4), 0.8, 1.6)
            rgb = rgb * (1 - 0.6 * moss[..., None]) + hexc("#2c3a1c") * 0.6 * moss[..., None]
    if kind == "patch":
        f1, f2, idx = cells(rng, 9)
        tints = np.array([hexc(c) for c in ("#56605e", "#5d5048", "#4a5a5e", "#5a5a50", "#4c4c4c", "#3e5048")])
        tint = tints[rng.integers(0, len(tints), 9)][idx]
        rgb = rgb * 0.4 + tint * (1 + 0.08 * tone[..., None]) * 0.6
        yy, xx = np.mgrid[0:N, 0:N]
        seam = smooth(3.0 - np.abs(f2 - f1), 0, 3)
        rgb *= (1 - 0.6 * seam[..., None])
        rgb *= (1 - 0.5 * rivet_dots(40, 3.0, 8)[..., None] * seam[..., None] * 0 + 0)
    if kind == "hazard":
        yy, xx = np.mgrid[0:N, 0:N]
        band = ((xx + yy) // 64) % 2 == 0
        rgb[band] = hexc("#c9a01c")
        rgb[~band] = hexc("#161412")
        rgb *= (1 + 0.08 * tone[..., None])
        chip = smooth(spec_noise(rng, 1.8) + 0.4 * fine, 1.2, 1.6)
        rgb = rgb * (1 - chip[..., None]) + hexc("#3a3836") * chip[..., None]
    # rust: blooms at mid frequency, runs down
    ra = RUST[st].get(surf, 0.0)
    if ra > 0:
        r = smooth(spec_noise(rng, 2.0) + 0.5 * fine + 0.4 * streak, 1.6 - ra * 1.6, 2.2 - ra * 1.6)
        rgb = rgb * (1 - r[..., None]) + rust_c * (0.7 + 0.5 * fine[..., None]) * r[..., None]
    # grime: blotches and (on walls) streaks, the Rain Hollow damp
    gm = GRIME[st]
    g = smooth(grime_n + (0.9 * streak if surf == "wall" else 0.2 * streak), 0.2, 1.8) * gm
    rgb = rgb * (1 - 0.7 * g[..., None]) + dark * 0.7 * g[..., None]
    # scratches catch the light: brighter metal lines
    if surf in ("floor", "trim") and kind not in ("rock", "stone", "basalt", "grain", "bark"):
        sc = scratches(rng, 70 if surf == "floor" else 40)
        rgb = rgb + 0.18 * np.clip(sc, 0, 1)[..., None] * (hexc("#9aa0a6") - rgb)
    return np.clip(rgb, 0, 1)


BASE = {
    "station": {"floor": "#5a6068", "wall": "#7c838b", "trim": "#3b4047"},
    "terran": {"floor": "#565d66", "wall": "#868e98", "trim": "#30363f"},
    "brig": {"floor": "#3d3935", "wall": "#47423c", "trim": "#2c2825"},
    "derelict": {"floor": "#3f433f", "wall": "#67705f", "trim": "#353a36"},
    "mine": {"floor": "#4a4038", "wall": "#584e44", "trim": "#4e3a2c", "wood": "#5a4028"},
    "temple": {"floor": "#64646a", "wall": "#6c6c72", "trim": "#55555b"},
    "vaurak": {"floor": "#3d392b", "wall": "#4a4432", "trim": "#2c2a22"},
    "krellid": {"floor": "#5a4320", "wall": "#6a4d22", "trim": "#3a2a14"},
    "sylvari": {"floor": "#4c3b27", "wall": "#433727", "trim": "#2f3a2a"},
    "aethel": {"floor": "#75708a", "wall": "#8a86a0", "trim": "#4a465c"},
    "oort": {"floor": "#4f5454", "wall": "#56605e", "trim": "#3a3e3e"},
    "pyre": {"floor": "#2c2624", "wall": "#322b28", "trim": "#3a2c24"},
}
PATTERN = {
    "station": {"floor": "tread", "wall": "paint", "trim": "panel"},
    "terran": {"floor": "tread", "wall": "paint", "trim": "panel"},
    "brig": {"floor": "iron", "wall": "iron", "trim": "iron"},
    "derelict": {"floor": "tread", "wall": "paint", "trim": "panel"},
    "mine": {"floor": "rock", "wall": "rock", "trim": "iron", "wood": "grain"},
    "temple": {"floor": "stone", "wall": "stone", "trim": "stone"},
    "vaurak": {"floor": "scale", "wall": "scale", "trim": "iron"},
    "krellid": {"floor": "hex", "wall": "hex", "trim": "paint"},
    "sylvari": {"floor": "grain", "wall": "bark", "trim": "bark"},
    "aethel": {"floor": "facet", "wall": "facet", "trim": "panel"},
    "oort": {"floor": "patch", "wall": "patch", "trim": "panel"},
    "pyre": {"floor": "basalt", "wall": "basalt", "trim": "iron"},
}
RUST = {
    "station": {"floor": 0.1, "trim": 0.15}, "terran": {"trim": 0.1}, "brig": {"floor": 0.35, "wall": 0.4, "trim": 0.45},
    "derelict": {"floor": 0.35, "wall": 0.3, "trim": 0.45}, "mine": {"trim": 0.75, "floor": 0.1},
    "temple": {}, "vaurak": {"trim": 0.3, "floor": 0.15}, "krellid": {}, "sylvari": {},
    "aethel": {}, "oort": {"floor": 0.3, "wall": 0.3, "trim": 0.4}, "pyre": {"trim": 0.5},
}
GRIME = {"station": 0.45, "terran": 0.35, "brig": 0.7, "derelict": 0.85, "mine": 0.6, "temple": 0.55,
         "vaurak": 0.5, "krellid": 0.45, "sylvari": 0.5, "aethel": 0.3, "oort": 0.65, "pyre": 0.55}
# roughness level per surface for derive_maps (metal trim is smoother than stone)
ROUGH = {"floor": 0.72, "wall": 0.78, "trim": 0.55, "wood": 0.85}
STRENGTH = {"floor": 3.0, "wall": 3.0, "trim": 2.5, "wood": 2.5}


def main(argv):
    styles = list(BASE)
    for a in argv:
        if a.startswith("--style="):
            styles = a.split("=", 1)[1].split(",")
    os.makedirs(OUT, exist_ok=True)
    jobs = [(st, s) for st in styles for s in BASE[st]]
    if "--style=" not in " ".join(argv):
        jobs.append(("hazard", "stripes"))
        BASE["hazard"] = {"stripes": "#c9a01c"}
        PATTERN["hazard"] = {"stripes": "hazard"}
        RUST["hazard"] = {}
        GRIME["hazard"] = 0.5
    for st, s in jobs:
        rng = np.random.default_rng(abs(hash(st + s)) % (2 ** 32) if False else sum(map(ord, st + s)) * 101)
        rgb = compose(st, s, rng)
        p = os.path.join(OUT, "%s_%s.jpg" % (st, s))
        Image.fromarray((rgb * 255 + 0.5).astype(np.uint8)).save(p, quality=90)
        dm.derive(p, OUT, strength=STRENGTH.get(s, 3.0), rough=ROUGH.get(s, 0.6), fmt="jpg", size=256)   # maps at half size: plenty at the game camera
        print("wrote", p)


if __name__ == "__main__":
    main(sys.argv[1:])
