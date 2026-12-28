"""Even out how the skin follows the bones, straight in the GLB:  python3 -I tools/blender/crew3d/even_hips.py FILE.glb [...]
The fitted characters tore at the hips and knees in deep poses (edges 10 to 16 times too long in a squat), because
neighbouring points followed different bones all at once. Each point's bone weights are blended with its neighbours' (seams
count as one point), then the four strongest are kept. From the chest up (and hands and tails) nothing
changes: evened shoulders sag, and the owner wants them high. Only the weights in the file
change: shape, picture, skeleton and moves stay byte for byte. A file is marked when done, so it is never done twice.
Vaurak enemies had this from armour_up.py."""
import json
import struct
import sys

import numpy as np

KEEP = ("DEF-head", "DEF-hand", "DEF-f_", "DEF-thumb", "Tail")
LOWER = ("DEF-hips", "DEF-spine.001", "DEF-spine_001", "DEF-thigh", "DEF-shin", "DEF-foot", "DEF-toe")
ROUNDS = 4                           # for a skin of 6,400 points; a finer one needs more to reach as far. More rounds measure better but
                                     # open a dark fold where thigh meets belly (looked at 2, 4, 6 and 10 on 26 December)
TYPES = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
SIZE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def even(path):
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    g = json.loads(d[20:20 + n])
    b = bytearray(d[28 + n:])
    mark = g["asset"].setdefault("extras", {})
    if mark.get("even_hips") or any(x.get("name", "").startswith("Swing") for x in g["nodes"]):
        return "done before, left as it is"

    def view(i):
        a, k = g["accessors"][i], SIZE[g["accessors"][i]["type"]]
        v = g["bufferViews"][a["bufferView"]]
        t = np.dtype(TYPES[a["componentType"]])
        assert v.get("byteStride", t.itemsize * k) == t.itemsize * k and "sparse" not in a
        return np.frombuffer(b, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)

    node = next(x for x in g["nodes"] if "skin" in x and "mesh" in x)
    prims = g["meshes"][node["mesh"]]["primitives"]
    assert len(prims) == 1 and "JOINTS_1" not in prims[0]["attributes"]
    p = prims[0]
    names = [g["nodes"][i].get("name", "") for i in g["skins"][node["skin"]]["joints"]]
    P, J, W = (view(p["attributes"][k]) for k in ("POSITION", "JOINTS_0", "WEIGHTS_0"))
    top = {"f": 1.0, "u": float(np.iinfo(W.dtype).max) if W.dtype.kind == "u" else 1.0}[W.dtype.kind]
    full = np.zeros((len(P), len(names)))
    np.add.at(full, (np.arange(len(P))[:, None], J.astype(int)), W / top)
    _, same = np.unique(P.round(5), axis=0, return_inverse=True)
    same = same.ravel()
    w = np.zeros((same.max() + 1, len(names)))
    w[same] = full
    t = same[view(p["indices"]).astype(int).reshape(-1, 3)]
    e = np.unique(np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1), axis=0)
    e = e[e[:, 0] != e[:, 1]]
    hold = [i for i, x in enumerate(names) if x.startswith(KEEP)]
    keep = w[:, hold].sum(1) > 0.5
    was = w.copy()
    for _ in range(round(ROUNDS * (len(P) / 6400.0) ** 2.6)):
        s, c = np.zeros_like(w), np.zeros(len(w))
        for x, y in ((0, 1), (1, 0)):
            np.add.at(s, e[:, x], w[e[:, y]])
            np.add.at(c, e[:, x], 1)
        w = np.where(keep[:, None], was, 0.4 * w + 0.6 * s / np.maximum(c, 1)[:, None])
    low = [i for i, x in enumerate(names) if x.startswith(LOWER)]
    m = np.clip((w[:, low].sum(1) - 0.2) / 0.5, 0, 1)[:, None]                  # 1 below the waist, 0 from the chest up
    w = was * (1 - m) + w * m
    keep |= m[:, 0] == 0
    order = np.argsort(-w, axis=1, kind="stable")[:, :4]
    val = np.take_along_axis(w, order, 1)
    val[val < 0.01] = 0
    val /= val.sum(1, keepdims=True)
    order = np.where(val > 0, order, 0)
    todo = ~keep[same]
    J[todo] = order[same][todo]
    if W.dtype.kind == "u":
        q = np.floor(val * top + 0.5)
        q[:, 0] += top - q.sum(1)
        val = q
    W[todo] = val[same][todo]
    mark["even_hips"] = 1
    js = json.dumps(g, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(b)) + struct.pack("<II", len(js), 0x4E4F534A) + js + d[20 + n:28 + n] + bytes(b)
    open(path, "wb").write(out)
    return "evened, %d of %d points" % (todo.sum(), len(P))


if __name__ == "__main__":
    for f in sys.argv[1:]:
        print(f.split("/")[-1], even(f))
