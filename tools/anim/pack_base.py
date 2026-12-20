"""Pack the CC0 Quaternius mannequin (our crew base) and its clips into one small GLB.

Takes the mannequin mesh and skeleton from UAL1 and only the clips the 3D fighter needs from
UAL1 and UAL2 (same skeleton, matched by bone name), and writes assets/models/base/mannequin.glb.
Standard library only (json + struct), so it runs anywhere.

    git show origin/claude/assets-cc0:art/ref/anim/quaternius/UAL1_Standard.gltf > /tmp/q/UAL1_Standard.gltf
    (and AnimationLibrary_Godot_Standard.bin, UAL2_Standard.glb into the same folder)
    python3 tools/anim/pack_base.py /tmp/q assets/models/base/mannequin.glb
"""
import json
import os
import struct
import sys

# (source file, animation name). Names are kept as in the source so the clip table in
# src/render/Fighter3D.gd reads the same for the Quaternius files and for the pack.
CLIPS = [
    ("UAL1", "Idle_Loop"),
    ("UAL1", "Walk_Loop"),
    ("UAL1", "Jog_Fwd_Loop"),
    ("UAL1", "Sword_Attack"),
    ("UAL1", "Punch_Jab"),
    ("UAL1", "Punch_Enter"),
    ("UAL1", "Hit_Chest"),
    ("UAL1", "Roll"),
    ("UAL1", "Sword_Idle"),
    ("UAL2", "Melee_Hook"),
    ("UAL2", "Melee_Hook_Rec"),
    ("UAL2", "Sword_Block"),
    ("UAL2", "Hit_Knockback"),
    ("UAL2", "LayToIdle"),
    ("UAL1", "Sprint_Loop"),
    ("UAL2", "Sword_Heavy_Combo"),
    ("UAL2", "Sword_Dash"),
]


# UAL2 names its bones the Unreal way; the skeleton and rest pose are the same as UAL1's.
UE_TO_DEF = {"pelvis": "DEF-hips", "spine_01": "DEF-spine.001", "spine_02": "DEF-spine.002",
             "spine_03": "DEF-spine.003", "neck_01": "DEF-neck", "Head": "DEF-head", "root": "root"}
for side, S in (("l", "L"), ("r", "R")):
    UE_TO_DEF.update({"clavicle_" + side: "DEF-shoulder." + S, "upperarm_" + side: "DEF-upper_arm." + S,
                      "lowerarm_" + side: "DEF-forearm." + S, "hand_" + side: "DEF-hand." + S,
                      "thigh_" + side: "DEF-thigh." + S, "calf_" + side: "DEF-shin." + S,
                      "foot_" + side: "DEF-foot." + S, "ball_" + side: "DEF-toe." + S})
    for f in ("index", "middle", "pinky", "ring"):
        for k in ("01", "02", "03"):
            UE_TO_DEF["%s_%s_%s" % (f, k, side)] = "DEF-f_%s.%s.%s" % (f, k, S)
    for k in ("01", "02", "03"):
        UE_TO_DEF["thumb_%s_%s" % (k, side)] = "DEF-thumb.%s.%s" % (k, S)


def load(path):
    if path.endswith(".glb"):
        b = open(path, "rb").read()
        jl = struct.unpack("<I", b[12:16])[0]
        doc = json.loads(b[20:20 + jl])
        off = 20 + jl
        bl = struct.unpack("<I", b[off:off + 4])[0]
        return doc, b[off + 8:off + 8 + bl]
    doc = json.load(open(path))
    blob = open(os.path.join(os.path.dirname(path), doc["buffers"][0]["uri"]), "rb").read()
    return doc, blob


class Out:
    def __init__(self):
        self.data = bytearray()
        self.views = []
        self.accessors = []
        self.memo = {}

    def accessor(self, key, doc, blob, ai):
        if (key, ai) in self.memo:
            return self.memo[(key, ai)]
        a = dict(doc["accessors"][ai])
        bv = doc["bufferViews"][a["bufferView"]]
        while len(self.data) % 4:
            self.data.append(0)
        start = bv.get("byteOffset", 0)
        nbv = {"buffer": 0, "byteOffset": len(self.data), "byteLength": bv["byteLength"]}
        for k in ("byteStride", "target"):
            if k in bv:
                nbv[k] = bv[k]
        self.data += blob[start:start + bv["byteLength"]]
        self.views.append(nbv)
        a["bufferView"] = len(self.views) - 1
        self.accessors.append(a)
        self.memo[(key, ai)] = len(self.accessors) - 1
        return self.memo[(key, ai)]


def main(src, dst):
    docs = {
        "UAL1": load(os.path.join(src, "UAL1_Standard.gltf")),
        "UAL2": load(os.path.join(src, "UAL2_Standard.glb")),
    }
    base, bblob = docs["UAL1"]
    out = Out()
    doc = {k: base[k] for k in ("asset", "scene", "scenes", "nodes", "materials", "meshes", "skins")}
    doc = json.loads(json.dumps(doc))
    doc["asset"]["generator"] = "starward tools/anim/pack_base.py (from Quaternius UAL, CC0)"
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            p["attributes"] = {k: out.accessor("UAL1", base, bblob, v) for k, v in p["attributes"].items()
                               if k != "TEXCOORD_1"}
            p["indices"] = out.accessor("UAL1", base, bblob, p["indices"])
    for s in doc["skins"]:
        s["inverseBindMatrices"] = out.accessor("UAL1", base, bblob, s["inverseBindMatrices"])
    names = {n["name"]: i for i, n in enumerate(doc["nodes"])}
    anims = []
    for key, name in CLIPS:
        sd, sb = docs[key]
        src_anim = next(a for a in sd["animations"] if a["name"] == name)
        samplers, channels = [], []
        for ch in src_anim["channels"]:
            node = sd["nodes"][ch["target"]["node"]]["name"]
            node = UE_TO_DEF.get(node, node) if key == "UAL2" else node
            if node not in names:
                continue
            smp = src_anim["samplers"][ch["sampler"]]
            samplers.append({"input": out.accessor(key, sd, sb, smp["input"]),
                             "output": out.accessor(key, sd, sb, smp["output"]),
                             "interpolation": smp.get("interpolation", "LINEAR")})
            channels.append({"sampler": len(samplers) - 1,
                             "target": {"node": names[node], "path": ch["target"]["path"]}})
        hit = {c["target"]["node"] for c in channels}
        assert len(hit) >= 50, (name, len(hit))
        anims.append({"name": name, "samplers": samplers, "channels": channels})
    doc["animations"] = anims
    doc["accessors"] = out.accessors
    doc["bufferViews"] = out.views
    while len(out.data) % 4:
        out.data.append(0)
    doc["buffers"] = [{"byteLength": len(out.data)}]
    js = json.dumps(doc, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    total = 12 + 8 + len(js) + 8 + len(out.data)
    with open(dst, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(out.data), 0x004E4942) + bytes(out.data))
    print("wrote", dst, total, "bytes,", len(anims), "clips")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
