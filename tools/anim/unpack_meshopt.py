"""Unpack GLB files that use EXT_meshopt_compression (which Godot 4.3 cannot read) into plain ones.
  python3 -I tools/anim/unpack_meshopt.py IN_DIR OUT_DIR      keeps the folder layout; plain files are copied as they are
Handles what Mesh2Motion's files use: attribute data, version 0, with the quaternion and exponential filters."""
import json
import os
import shutil
import struct
import sys
import numpy as np


def attributes(src, count, stride):
    assert src[0] == 0xA0, "meshopt version %x" % src[0]
    last = np.frombuffer(src[len(src) - stride:], np.uint8).copy()
    out = np.zeros((count, stride), np.uint8)
    p, at = 1, 0
    most = min((8192 // stride) & ~15, 256)
    while at < count:
        n = min(most, count - at)
        full = (n + 15) & ~15
        for k in range(stride):
            groups = full // 16
            head = src[p:p + (groups + 3) // 4]
            p += (groups + 3) // 4
            d = np.zeros(full, np.uint8)
            for g in range(groups):
                bits = head[g // 4] >> (g % 4 * 2) & 3
                if bits == 3:
                    d[g * 16:g * 16 + 16] = np.frombuffer(src[p:p + 16], np.uint8)
                    p += 16
                elif bits:
                    w = 2 if bits == 1 else 4
                    pack = src[p:p + 2 * w]
                    p += 2 * w
                    for i in range(16):
                        b = pack[i * w // 8] >> (8 - w - i * w % 8) & (1 << w) - 1
                        if b == (1 << w) - 1:
                            b = src[p]
                            p += 1
                        d[g * 16 + i] = b
            z = d[:n].astype(np.int32)
            z = (z >> 1) ^ -(z & 1)
            out[at:at + n, k] = (np.cumsum(z) + int(last[k])) & 255
        last = out[at + n - 1].copy()
        at += n
    assert p <= len(src)
    return out.tobytes()


def quaternion(raw):
    a = np.frombuffer(raw, np.int16).reshape(-1, 4).astype(np.float64)
    top = a[:, 3].astype(int) & 3
    s = (1 / np.sqrt(2)) / (a[:, 3].astype(int) | 3)
    xyz = a[:, :3] * s[:, None]
    q = np.zeros((len(a), 4))
    r = np.arange(len(a))
    for k in range(3):
        q[r, (top + 1 + k) % 4] = xyz[:, k]
    q[r, top] = np.sqrt(np.maximum(0, 1 - (xyz ** 2).sum(1)))
    return np.round(q * 32767).astype(np.int16).tobytes()


def exponential(raw):
    v = np.frombuffer(raw, np.int32)
    return (np.ldexp(((v << 8) >> 8).astype(np.float64), v >> 24)).astype(np.float32).tobytes()


def unpack(data):
    n = struct.unpack("<I", data[12:16])[0]
    j = json.loads(data[20:20 + n])
    if "EXT_meshopt_compression" not in j.get("extensionsUsed", []):
        return None
    blob = data[28 + n:]
    out = b""
    for v in j["bufferViews"]:
        e = v.get("extensions", {}).pop("EXT_meshopt_compression", None)
        if e:
            raw = attributes(blob[e.get("byteOffset", 0):e.get("byteOffset", 0) + e["byteLength"]], e["count"], e["byteStride"])
            f = e.get("filter", "NONE")
            raw = quaternion(raw) if f == "QUATERNION" else exponential(raw) if f == "EXPONENTIAL" else raw
            assert f in ("NONE", "QUATERNION", "EXPONENTIAL") and e["mode"] == "ATTRIBUTES"
        else:
            raw = blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        if not v.get("extensions"):
            v.pop("extensions", None)
        v.update(buffer=0, byteOffset=len(out), byteLength=len(raw))
        out += raw + b"\0" * (-len(raw) % 4)
    j["buffers"] = [{"byteLength": len(out)}]
    for k in ("extensionsUsed", "extensionsRequired"):
        j[k] = [x for x in j.get(k, []) if x != "EXT_meshopt_compression"]
        if not j[k]:
            del j[k]
    js = json.dumps(j).encode()
    js += b" " * (-len(js) % 4)
    return struct.pack("<IIIII", 0x46546C67, 2, 28 + len(js) + len(out), len(js), 0x4E4F534A) + js + struct.pack("<II", len(out), 0x004E4942) + out


if __name__ == "__main__":
    src, dst = sys.argv[1:3]
    done = [0, 0]
    for d, _, fs in os.walk(src):
        for f in fs:
            if f.endswith(".glb"):
                o = os.path.join(dst, os.path.relpath(d, src), f)
                os.makedirs(os.path.dirname(o), exist_ok=True)
                r = unpack(open(os.path.join(d, f), "rb").read())
                if r is None:
                    shutil.copy(os.path.join(d, f), o)
                else:
                    open(o, "wb").write(r)
                done[r is None] += 1
    print("unpacked %d, copied %d" % tuple(done))
