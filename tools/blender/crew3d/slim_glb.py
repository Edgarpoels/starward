"""Make a GLB smaller without changing what it shows.

- Animation channels whose every key equals the node's rest value (most bone translations and
  scales, which the clips never move) are dropped: a glTF node without a channel stays at its rest
  value, which is what those keys said anyway. Godot drops such tracks on import too, so the
  imported clips are the same.
- With --no-anims, every animation is dropped (a mesh + skin only file; see the README for why the
  crew models keep their own clips).
- The binary chunk is rebuilt with only what is still used.

    python slim_glb.py file.glb [--no-anims]
"""
import json
import struct
import sys

import numpy as np

NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
REST = {"translation": [0, 0, 0], "rotation": [0, 0, 0, 1], "scale": [1, 1, 1]}


def _read(path):
    b = open(path, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    g = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off:off + 4])[0]
    return g, b[off + 8:off + 8 + bl]


def _array(g, binc, i):
    a = g["accessors"][i]
    v = g["bufferViews"][a["bufferView"]]
    assert a["componentType"] == 5126
    k = NCOMP[a["type"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(binc, np.float32, a["count"] * k, o).reshape(a["count"], k)


def slim(path, no_anims=False, tol=1e-4):
    g, binc = _read(path)
    before = len(open(path, "rb").read())
    dropped = kept = 0
    anims = []
    for an in g.get("animations", []) if not no_anims else []:
        chans = []
        for c in an["channels"]:
            s = an["samplers"][c["sampler"]]
            p = c["target"]["path"]
            node = g["nodes"][c["target"]["node"]]
            if p in REST:
                out = _array(g, binc, s["output"])
                ref = np.array(node.get(p, REST[p]), np.float32)
                diff = np.abs(out - ref).max()
                if p == "rotation":  # q and -q are the same turn
                    diff = np.minimum(np.abs(out - ref).max(1), np.abs(out + ref).max(1)).max()
                if diff < tol:
                    dropped += 1
                    continue
            chans.append(c)
            kept += 1
        if not chans:
            continue
        used = sorted({c["sampler"] for c in chans})
        remap = {o: n for n, o in enumerate(used)}
        an["samplers"] = [an["samplers"][o] for o in used]
        for c in chans:
            c["sampler"] = remap[c["sampler"]]
        an["channels"] = chans
        anims.append(an)
    if anims:
        g["animations"] = anims
    else:
        g.pop("animations", None)

    # which accessors and buffer views are still used
    acc_used = set()
    for m in g.get("meshes", []):
        for pr in m["primitives"]:
            acc_used.update(pr["attributes"].values())
            if "indices" in pr:
                acc_used.add(pr["indices"])
            for t in pr.get("targets", []):
                acc_used.update(t.values())
    for sk in g.get("skins", []):
        if "inverseBindMatrices" in sk:
            acc_used.add(sk["inverseBindMatrices"])
    for an in g.get("animations", []):
        for s in an["samplers"]:
            acc_used.update((s["input"], s["output"]))
    acc_list = sorted(acc_used)
    acc_map = {o: n for n, o in enumerate(acc_list)}
    bv_used = sorted({g["accessors"][i]["bufferView"] for i in acc_list} |
                     {im["bufferView"] for im in g.get("images", []) if "bufferView" in im})
    bv_map = {o: n for n, o in enumerate(bv_used)}
    out = bytearray()
    new_bv = []
    for o in bv_used:
        v = dict(g["bufferViews"][o])
        s = v.get("byteOffset", 0)
        data = binc[s:s + v["byteLength"]]
        while len(out) % 4:
            out.append(0)
        v["byteOffset"] = len(out)
        v["buffer"] = 0
        out += data
        new_bv.append(v)
    while len(out) % 4:
        out.append(0)
    new_acc = []
    for o in acc_list:
        a = dict(g["accessors"][o])
        a["bufferView"] = bv_map[a["bufferView"]]
        new_acc.append(a)
    g["accessors"], g["bufferViews"] = new_acc, new_bv
    g["buffers"] = [{"byteLength": len(out)}]
    for m in g.get("meshes", []):
        for pr in m["primitives"]:
            pr["attributes"] = {k: acc_map[v] for k, v in pr["attributes"].items()}
            if "indices" in pr:
                pr["indices"] = acc_map[pr["indices"]]
            if "targets" in pr:
                pr["targets"] = [{k: acc_map[v] for k, v in t.items()} for t in pr["targets"]]
    for sk in g.get("skins", []):
        if "inverseBindMatrices" in sk:
            sk["inverseBindMatrices"] = acc_map[sk["inverseBindMatrices"]]
    for an in g.get("animations", []):
        for s in an["samplers"]:
            s["input"], s["output"] = acc_map[s["input"]], acc_map[s["output"]]
    for im in g.get("images", []):
        if "bufferView" in im:
            im["bufferView"] = bv_map[im["bufferView"]]
    js = json.dumps(g, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(out)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<I4s", len(js), b"JSON") + js)
        f.write(struct.pack("<I4s", len(out), b"BIN\x00") + bytes(out))
    print("slim %s: %.2f -> %.2f MB (%d channels kept, %d at rest dropped)" % (
        path, before / 1e6, total / 1e6, kept, dropped))


if __name__ == "__main__":
    slim(sys.argv[1], "--no-anims" in sys.argv[2:])
