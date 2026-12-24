"""Take the hands off the hips:  python3 tools/gear/unhand_crew.py [--look OUT.png] assets/models/crew/captain.glb [...]
The painted turnarounds had people standing with their arms down, so a whole hand and cuff was baked on to the side of every
hip; it slid about as they walked (owner, 24 Dec: "pixels are moving out of place"). At each height the cloth in front of the
hand and the cloth behind it are carried across, so hems and belts still meet. Rewrites the picture inside the .glb and the
<name>_albedo.jpg Godot unpacked beside it. --look writes the hips laid flat (before, after) and changes nothing."""
import io
import json
import os
import struct
import sys
import numpy as np
from PIL import Image

H = 220                                             # rows and columns of the flat chart of one hip
W = 180


def read(path):
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    return json.loads(d[20:20 + n]), d[28 + n:]


def acc(j, blob, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    dt = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
    k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    size = np.dtype(dt).itemsize * k
    st = v.get("byteStride", size)
    raw = np.frombuffer(blob, np.uint8, count=st * (a["count"] - 1) + size, offset=at)
    idx = np.arange(a["count"])[:, None] * st + np.arange(size)
    return raw[idx].copy().view(dt).reshape(a["count"], k)


def texels(j, blob, w, h):
    """for every texel: the point of the body it paints, and which bone moves it most"""
    pos = np.full((h, w, 3), np.nan)
    who = np.full((h, w), -1)
    names = [j["nodes"][n]["name"] for n in j["skins"][0]["joints"]]
    for m in j["meshes"]:
        for p in m["primitives"]:
            at = p["attributes"]
            if "TEXCOORD_0" not in at or "JOINTS_0" not in at:
                continue
            P, U = acc(j, blob, at["POSITION"]), acc(j, blob, at["TEXCOORD_0"]) * (w, h) - 0.5
            J, G = acc(j, blob, at["JOINTS_0"]), acc(j, blob, at["WEIGHTS_0"])
            top = J[np.arange(len(J)), G.argmax(1)]
            for t in acc(j, blob, p["indices"]).reshape(-1, 3):
                a, b, c = U[t]
                x0, y0 = np.maximum(np.floor(U[t].min(0)).astype(int) - 1, 0)
                x1, y1 = np.minimum(np.ceil(U[t].max(0)).astype(int) + 2, (w, h))
                det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
                if abs(det) < 1e-9 or x1 <= x0 or y1 <= y0:
                    continue
                X, Y = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
                v = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / det
                u = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / det
                s = 1 - u - v
                e = 1.2 / max(1.0, abs(det) ** 0.5)          # one texel over the edge, so seams are covered too
                ok = (u > -e) & (v > -e) & (s > -e)
                pos[Y[ok], X[ok]] = s[ok][:, None] * P[t[0]] + v[ok][:, None] * P[t[1]] + u[ok][:, None] * P[t[2]]
                who[Y[ok], X[ok]] = top[t[0]]
    return pos, who, names


TOP, LOW = 1.25, 0.4                                 # the flat chart runs between these heights (m)
BACK, FRONT = -115.0, 115.0                          # degrees round the leg: 0 = straight out to the side
#           back  front  low   top   hem of the jacket
BOX = {"": (-27.0, 27.0, 0.61, 0.96, 0.835), "captain_human": (-27.0, 34.0, 0.70, 0.95, 0.80)}


def fill(c, have, rounds=400):
    """spread known colours into the empty cells of a chart"""
    c, have = np.where(have[..., None], c, 0.0), have.copy()
    for _ in range(rounds):
        if have.all():
            break
        s, n = np.zeros_like(c), np.zeros(have.shape)
        for ax, d in ((0, 1), (0, -1), (1, 1), (1, -1)):
            m = np.roll(have, d, ax)
            v = np.roll(c, d, ax)
            cut = [slice(None)] * 2
            cut[ax] = 0 if d == 1 else -1
            m[tuple(cut)] = False
            s += v * m[..., None]
            n += m
        new = ~have & (n > 0)
        c[new] = s[new] / n[new][:, None]
        have |= new
    return c


def flat(a, y, ang, q):
    r = ((TOP - y[q]) / (TOP - LOW) * H).astype(int).clip(0, H - 1)
    k = ((ang[q] - BACK) / (FRONT - BACK) * W).astype(int).clip(0, W - 1)
    c, n = np.zeros((H, W, 3)), np.zeros((H, W))
    np.add.at(c, (r, k), a[q])
    np.add.at(n, (r, k), 1)
    return fill(c / np.maximum(n, 1)[..., None], n > 0)


def pick(c, y, ang):
    r = ((TOP - y) / (TOP - LOW) * H - 0.5).clip(0, H - 1.001)
    k = ((ang - BACK) / (FRONT - BACK) * W - 0.5).clip(0, W - 1.001)
    r0, k0 = r.astype(int), k.astype(int)
    f, g = (r - r0)[:, None], (k - k0)[:, None]
    return (c[r0, k0] * (1 - g) + c[r0, k0 + 1] * g) * (1 - f) + (c[r0 + 1, k0] * (1 - g) + c[r0 + 1, k0 + 1] * g) * f


def ease(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def coat(a, y, ang, q):
    """the captain's hips came out half shirt, half coat, with smears between: the coat is carried round to the side
    seam with a straight edge, and shirt colour and pink lines on the trousers in front are filled from the trousers"""
    seam, src, top = 40.0, -21.0, 1.045
    out = a.copy()
    c = flat(a, y, ang, q)
    yy = (TOP - (np.arange(H) + 0.5) / H * (TOP - LOW))[:, None]
    gg = BACK + (np.arange(W) + 0.5) / W * (FRONT - BACK)
    zone = (gg > seam - 8) & (yy < np.where(gg < 53, top, 0.972)) & (yy > 0.6)
    warm = zone & ((c[..., 0] - c[..., 2] > 5) | (c[..., 0] - c[..., 1] > 3))
    for _ in range(3):
        m = np.pad(warm, 1)
        warm = zone & (m[1:-1, 1:-1] | m[:-2, 1:-1] | m[2:, 1:-1] | m[1:-1, :-2] | m[1:-1, 2:])
    known = ~warm & zone & (gg > seam + 4)                # never from the coat or the belt
    front = fill(np.where(known[..., None], c, 0), known)
    t = q & (ang > seam - 8) & (y < 1.05) & (y > 0.6)
    k = pick(np.repeat(warm[..., None].astype(float), 3, 2), y[t], ang[t])
    out[t] = out[t] * (1 - k) + pick(front, y[t], ang[t]) * k
    t = q & (ang > src) & (ang < seam + 16) & (y < top + 0.004) & (y > 0.6)
    g, h = ang[t], y[t]
    below = ease((0.812 - h) / 0.012)                      # under the coat's hem the two trouser colours meet softly
    k = ease((g - src) / 5) * ((1 - below) * ease((seam - g) / 2 + 0.5) + below * ease((seam + 14 - g) / 50)) * ease((top - h) / 0.004) * ease((h - 0.6) / 0.05)
    k = k[:, None]
    out[t] = out[t] * (1 - k) + pick(c, h, 2 * src - g) * k
    return out, q & (y < 1.05) & (y > 0.6)


def clean(a, pos, who, names, box, captain=False):
    back, front, low, top, hem = box
    body = np.array([any(s in n for s in ("thigh", "hips", "spine")) for n in names] + [False])[who]
    out = a.copy()
    changed = np.zeros(body.shape, bool)
    looks = []
    for sg in (1, -1):
        x, y, z = pos[..., 0] * sg, pos[..., 1], pos[..., 2]
        ang = np.degrees(np.arctan2(z + 0.02, x - 0.05))
        q = body & (x > 0) & (y > LOW) & (y < TOP) & (ang > BACK) & (ang < FRONT)
        c = flat(a, y, ang, q)
        looks.append(c)
        if captain:
            new, t = coat(out, y, ang, q)
            out[t] = new[t]
            changed |= t
            looks.append(flat(out, y, ang, q))
            continue
        t = q & (ang > back - 5) & (ang < front + 5) & (y > low - 0.02) & (y < top + 0.02)
        g, h = ang[t], y[t]
        # above the hem: the cloth in front and behind, mirrored in from both edges of the hand
        w = ease((g - back) / (front - back))[:, None]
        side = pick(c, h, 2 * back - g) * (1 - w) + pick(c, h, 2 * front - g) * w
        # below it: the trouser leg under the fingers, mirrored upwards, so a stripe down the leg runs on
        up = pick(c, low - 0.02 - np.abs((h - low + 0.09) % 0.18 - 0.09), g)          # back and forth over 9 cm: above any boot
        near = ease((g - back) / 9) * ease((front - g) / 9)
        leg = side * (1 - near[:, None]) + up * near[:, None]
        k = ease((h - hem) / 0.008 + 0.5)[:, None]
        new = leg * (1 - k) + side * k
        soft = (ease((g - back + 5) / 5) * ease((front + 5 - g) / 5) * ease((h - low + 0.02) / 0.02) * ease((top + 0.02 - h) / 0.02))[:, None]
        out[t] = a[t] * (1 - soft) + new * soft
        changed |= t
        looks.append(flat(out, y, ang, q))
    # the gutter round each patch of skin: mip levels would bleed the old hand back in
    bare = np.isnan(pos[..., 0])
    edge = changed.copy()
    for _ in range(6):
        s, n = np.zeros_like(out), np.zeros(edge.shape)
        for d in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            m = np.roll(edge, d, (0, 1))
            s += np.roll(out, d, (0, 1)) * m[..., None]
            n += m
        new = bare & ~edge & (n > 0)
        out[new] = s[new] / n[new][:, None]
        edge |= new
    return out, looks


def write(path, j, blob, a):
    iv = j["images"][0]["bufferView"]
    parts, at = [], 0
    for i, v in enumerate(j["bufferViews"]):
        raw = blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        if i == iv:
            f = io.BytesIO()
            Image.fromarray(a.clip(0, 255).round().astype("uint8")).save(f, "JPEG", quality=92, subsampling=0)
            raw = f.getvalue()
            if os.path.exists(path[:-4] + "_albedo.jpg"):
                open(path[:-4] + "_albedo.jpg", "wb").write(raw)
        v["byteOffset"], v["byteLength"] = at, len(raw)
        raw += b"\0" * (-len(raw) % 4)
        parts.append(raw)
        at += len(raw)
    blob = b"".join(parts)
    j["buffers"][0]["byteLength"] = len(blob)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    with open(path, "wb") as o:
        o.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob)


if __name__ == "__main__":
    args = sys.argv[1:]
    look = ""
    if args and args[0] == "--look":
        look, args = args[1], args[2:]
    tiles = []
    for p in args:
        j, blob = read(p)
        v = j["bufferViews"][j["images"][0]["bufferView"]]
        kind = j["images"][0].get("mimeType", "")
        a = np.asarray(Image.open(io.BytesIO(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])).convert("RGB")).astype(float)
        pos, who, names = texels(j, blob, a.shape[1], a.shape[0])
        name = os.path.basename(p)[:-4]
        out, looks = clean(a, pos, who, names, BOX.get(name, BOX[""]), name == "captain")
        tiles.append(np.concatenate(looks, 1))
        if not look:
            assert kind == "image/jpeg", kind
            write(p, j, blob, out)
        print(name, a.shape[0], kind, int((np.abs(out - a).max(-1) > 6).sum()), "pixels changed")
    if look:
        tiles += [np.zeros_like(tiles[0])] * (len(tiles) % 2)
        rows = [np.concatenate(tiles[i:i + 2], 1) for i in range(0, len(tiles), 2)]
        Image.fromarray(np.concatenate(rows).clip(0, 255).astype("uint8")).save(look)
