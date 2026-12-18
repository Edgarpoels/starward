#!/usr/bin/env python3
"""Procedural pixel-art crew sheets for the close fight (HD-2D placeholders).

Each body is a handful of capsules posed on a small skeleton, rendered straight to
pixels (no smoothing) from the game's diorama angle, in 8 facing directions.
The sheets are *palette indexed*: the red channel holds part * 16 + 2 + shade * 4, so the
game can colour each person (skin, hair, uniform of their post, race colours) with
one shader, the way old console sprites swapped palettes.

Sheet layout (the same grid the Gemini sheets use, see docs/gemini-crew-sprites.md):
  12 columns x 8 rows, each cell 48 x 56 px, feet on y = 50.
  rows    : facing 0 front (towards the viewer), 1 front-right, 2 right, 3 back-right,
            4 back, 5 back-left, 6 left, 7 front-left (turning clockwise as seen from above)
  columns : 0-1 idle, 2-7 walk, 8 shoot/use (aim), 9 shoot/use (recoil + flash), 10 hit, 11 down

Run:  python3 tools/pixelcrew/make_crew_sheets.py   (writes art/crew_px/<body>.png)
"""
import math
import os
import sys

import numpy as np
from PIL import Image

CW, CH = 48, 56
FEET = 50
COLS, ROWS = 12, 8
PITCH = math.radians(28.0)          # the sprites are drawn as if seen from a little above

# palette parts (the game's PixelSprite3D shader knows these numbers)
SKIN, HAIR, UNI, TRIM, BOOT, GEAR, EYE, FEAT, ARMR, FLASH, PANTS = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11

LIGHT = np.array([-0.55, 0.85, -0.75])
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def v(x, y, z):
    return np.array([x, y, z], dtype=float)


def rot_x(p, a):
    """Rotate about the figure's side-to-side axis (positive leans the top forward)."""
    c, s = math.cos(a), math.sin(a)
    return v(p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c)


# --- the body plans --------------------------------------------------------------------
BODIES = {
    "human_m": dict(h=1.0, sh=4.6, hips=2.3, torso=4.3, limb=1.0, hair="short"),
    "human_f": dict(h=0.95, sh=4.0, hips=2.4, torso=3.9, limb=0.92, hair="long"),
    "human_x": dict(h=0.97, sh=4.3, hips=2.3, torso=4.1, limb=0.96, hair="crop"),
    "krellid": dict(h=0.95, sh=4.4, hips=2.4, torso=4.4, limb=0.85, hair="none", arms4=True, carapace=True, head="insect"),
    "sylvari": dict(h=1.08, sh=3.9, hips=2.1, torso=3.6, limb=0.85, hair="leaf"),
    "vaurak": dict(h=1.14, sh=5.6, hips=2.8, torso=5.2, limb=1.25, hair="none", horns=True, tail=True),
    "aethel": dict(h=1.02, sh=4.2, hips=2.1, torso=3.8, limb=0.9, hair="crystal", shards=True),
    "oort": dict(h=0.9, sh=4.8, hips=2.6, torso=4.9, limb=1.1, hair="none", dome=True),
    "pyre": dict(h=1.1, sh=5.4, hips=2.7, torso=5.0, limb=1.2, hair="none", armour=True, head="helm"),
}


def pose(name, ph):
    """Joint angles for a frame. ph = 0..1 through the cycle."""
    p = dict(hipL=0.0, hipR=0.0, kneeL=0.0, kneeR=0.0, armL=0.15, armR=0.15, elbL=0.25, elbR=0.25,
             lean=0.0, bob=0.0, head=0.0, aim=False, recoil=0.0, flash=False, down=False, spread=0.0, breathe=0.0)
    if name == "idle":
        p["breathe"] = 0.5 if ph >= 0.5 else 0.0
        p["armL"] = p["armR"] = 0.1
    elif name == "walk":
        a = math.sin(ph * math.tau)
        p["hipL"], p["hipR"] = 0.55 * a, -0.55 * a
        p["kneeL"] = 0.7 * max(0.0, -math.sin(ph * math.tau + 0.9))
        p["kneeR"] = 0.7 * max(0.0, math.sin(ph * math.tau + 0.9))
        p["armL"], p["armR"] = -0.5 * a, 0.5 * a
        p["elbL"] = p["elbR"] = 0.45
        p["bob"] = 0.7 * abs(math.cos(ph * math.tau))
        p["lean"] = 0.08
    elif name == "shoot":
        p["aim"] = True
        p["recoil"] = ph
        p["flash"] = ph > 0.5
        p["hipL"], p["hipR"] = 0.25, -0.2
        p["lean"] = 0.05 - 0.08 * ph
    elif name == "hit":
        p["lean"] = -0.38
        p["head"] = -0.45
        p["armL"], p["armR"] = 0.9, 1.1
        p["spread"] = 0.6
        p["elbL"] = p["elbR"] = 0.7
        p["hipL"], p["hipR"] = -0.15, 0.3
        p["kneeL"] = 0.3
    elif name == "down":
        p["down"] = True
        p["armL"], p["armR"] = 1.2, 0.6
        p["spread"] = 0.9
        p["hipL"], p["hipR"] = 0.15, -0.1
        p["kneeL"] = 0.5
    return p


def build(body, pz):
    """Capsules [a, b, radius, part] in figure space (x = their right, y up, z forward), px units."""
    B = BODIES[body]
    h = B["h"]
    L = B["limb"]
    caps = []
    leg = 7.4 * h
    shin = 7.2 * h
    hip_y = 1.6 + leg + shin
    bob = pz["bob"]
    pelvis = v(0, hip_y + bob, 0)
    chest_y = hip_y + 8.6 * h + pz["breathe"] * 0.6 + bob

    def body_pt(p):
        # lean the whole upper body about the pelvis
        rel = p - pelvis
        return pelvis + rot_x(rel, pz["lean"])

    chest = body_pt(v(0, chest_y, 0))
    neck = body_pt(v(0, chest_y + 2.4 * h, 0.2))
    head_c = body_pt(v(0, chest_y + 6.6 * h, 0.3))
    head_c = neck + rot_x(head_c - neck, pz["head"])
    # legs
    for side, hk, kk in ((1, "hipR", "kneeR"), (-1, "hipL", "kneeL")):
        hip = pelvis + v(side * B["hips"], -0.6, 0)
        a = pz[hk]
        knee = hip + v(0, -leg * math.cos(a), leg * math.sin(a))
        ka = a - pz[kk]
        ankle = knee + v(0, -shin * math.cos(ka), shin * math.sin(ka))
        r = 2.1 * L
        caps.append([hip, knee, r, PANTS])
        caps.append([knee, ankle, r * 0.92, PANTS if not B.get("armour") else ARMR])
        toe = ankle + v(0, -0.3, 2.4 * h)
        caps.append([ankle + v(0, 0.6, 0), toe, 1.7 * L, BOOT])
    # torso
    caps.append([pelvis + v(0, 1.0, 0), chest, B["torso"], ARMR if (B.get("carapace") or B.get("armour")) else UNI])
    caps.append([pelvis + v(-B["hips"] * 1.1, 1.2, 0), pelvis + v(B["hips"] * 1.1, 1.2, 0), 1.6 * L, TRIM])     # belt
    sh_y = chest + v(0, 1.4 * h, 0)
    caps.append([sh_y + v(-B["sh"], 0, 0), sh_y + v(B["sh"], 0, 0), 2.2 * L, TRIM])                       # shoulders
    caps.append([chest + v(0, -0.5, B["torso"] * 0.55), chest + v(0, -4.5 * h, B["torso"] * 0.6), 0.9, TRIM])  # front seam
    if B.get("tail"):
        caps.append([pelvis + v(0, 0.5, -2.0), pelvis + v(0, -3.5, -8.5), 1.8, SKIN])
        caps.append([pelvis + v(0, -3.5, -8.5), pelvis + v(0, -7.5, -11.5), 1.2, SKIN])
    # arms
    arm_list = [(1, "armR", "elbR", 0.0), (-1, "armL", "elbL", 0.0)]
    if B.get("arms4"):
        arm_list += [(1, "armL", "elbL", -3.6), (-1, "armR", "elbR", -3.6)]
    upper = 5.6 * h
    fore = 5.2 * h
    for side, ak, ek, drop in arm_list:
        sh = sh_y + v(side * (B["sh"] + 0.4), drop, 0)
        if pz["aim"] and drop == 0.0:
            # both hands up to the gun, held forward at chest height
            rc = pz["recoil"]
            hand = chest + v(0.8 if side > 0 else -0.4, 0.2 + 1.2 * rc, 8.0 * h - 1.6 * rc)
            elbow = (sh + hand) * 0.5 + v(side * 2.2, -2.2, -0.5)
            caps.append([sh, elbow, 1.75 * L, UNI])
            caps.append([elbow, hand, 1.55 * L, UNI])
            caps.append([hand, hand, 1.55 * L, BOOT])
            if side > 0:
                g0 = hand + v(-0.6, 0.5, -1.5)
                g1 = hand + v(-0.6, 1.2, 6.5 - rc)
                caps.append([g0, g1, 1.2, GEAR])
                caps.append([hand + v(-0.6, -0.4, 0.2), hand + v(-0.6, -2.4, -0.3), 0.9, GEAR])
                if pz["flash"]:
                    f = g1 + v(0, 0.2, 2.6)
                    caps.append([f, f, 2.4, FLASH])
                    caps.append([f + v(0, 0, -1.0), f + v(0, 0, 3.0), 1.0, FLASH])
            continue
        a = pz[ak]
        sp = pz["spread"] * side
        elbow = sh + v(side * 0.6 + sp * 2.6, -upper * math.cos(a), upper * math.sin(a))
        ea = a + pz[ek]
        hand = elbow + v(sp * 1.5, -fore * math.cos(ea), fore * math.sin(ea))
        caps.append([sh, elbow, 1.75 * L, UNI if drop == 0.0 else ARMR])
        caps.append([elbow, hand, 1.55 * L, UNI if drop == 0.0 else ARMR])
        caps.append([hand, hand, 1.5 * L, BOOT if not B.get("carapace") else ARMR])
    # neck and head
    caps.append([chest, neck, 1.7 * L, SKIN])
    hr = 4.5 * h
    face_fwd = rot_x(v(0, 0, 1), pz["lean"] + pz["head"])
    up = rot_x(v(0, 1, 0), pz["lean"] + pz["head"])
    kind = B.get("head", "plain")
    if kind == "insect":
        caps.append([head_c - face_fwd * 1.2 + up * 0.8, head_c + face_fwd * 1.6 - up * 0.6, 3.0, ARMR])
        for s in (1, -1):
            caps.append([head_c + face_fwd * 2.5 + v(s * 1.4, -1.6, 0), head_c + face_fwd * 3.6 + v(s * 0.6, -3.0, 0), 0.8, FEAT])
            caps.append([head_c + up * 2.5 + v(s * 1.0, 0, 0), head_c + up * 6.0 + v(s * 2.5, 0, -1.5), 0.55, FEAT])
            e = head_c + face_fwd * 2.4 + v(s * 1.6, 0.6, 0)
            caps.append([e, e, 0.95, EYE])
    elif kind == "helm":
        caps.append([head_c - up * 0.6, head_c + up * 0.8, 3.7, ARMR])
        caps.append([head_c + face_fwd * 3.0 + v(-2.2, 0.4, 0), head_c + face_fwd * 3.0 + v(2.2, 0.4, 0), 0.8, EYE])
        caps.append([head_c + up * 3.2 - face_fwd * 1.0, head_c + up * 4.6 - face_fwd * 3.0, 1.0, FEAT])
    else:
        caps.append([head_c, head_c, hr, SKIN])
        for s in (1, -1):
            e = head_c + face_fwd * (hr - 0.7) + up * -0.2 + v(s * 1.7, 0, 0)
            caps.append([e, e, 1.05, EYE])
    hair = B["hair"]
    if hair in ("short", "crop", "long"):
        back = head_c + up * 0.9 - face_fwd * 0.7
        caps.append([back, back, hr + (0.35 if hair != "crop" else 0.15), HAIR])
        if hair == "long":
            caps.append([head_c - face_fwd * 1.8 + up * 0.5, head_c - face_fwd * 2.0 - up * 4.5, 2.7, HAIR])
    elif hair == "leaf":
        for k, s in enumerate((-1, 0, 1)):
            base = head_c + up * 2.4 + v(s * 1.5, 0, -0.5)
            caps.append([base, base + up * (3.0 + (1 - abs(s)) * 1.6) - face_fwd * 2.4 + v(s * 1.6, 0, 0), 1.1, FEAT])
    elif hair == "crystal":
        for s in (-1, 0, 1):
            base = head_c + up * 2.6 + v(s * 1.4, 0, -0.3)
            caps.append([base, base + up * 3.2 + v(s * 1.0, 0, -0.6), 0.9, FEAT])
    if B.get("horns"):
        for s in (1, -1):
            b0 = head_c + up * 2.4 + v(s * 2.2, 0, 0)
            b1 = b0 + up * 2.2 + v(s * 1.6, 0, -2.2)
            caps.append([b0, b1, 1.0, FEAT])
            caps.append([b1, b1 + v(s * 0.3, -0.6, -2.0), 0.7, FEAT])
    if B.get("shards"):
        for s in (1, -1):
            b0 = sh_y + v(s * B["sh"], 1.0, -0.4)
            caps.append([b0, b0 + v(s * 1.2, 3.6, -0.8), 0.9, FEAT])
    if B.get("dome"):
        caps.append([head_c, head_c, 4.6, FEAT])               # the glass dome (drawn see-through-ish by shade)
        caps.append([neck + v(0, 0.4, 0), neck + v(0, 0.4, 0), 3.6, TRIM])
        for s in (1, -1):                                       # tentacles in the dome
            caps.append([head_c + v(s * 1.0, -1.0, 1.0), head_c + v(s * 2.0, -2.4, 2.4), 0.7, SKIN])
    if pz["down"]:
        # lying on their back: tip the whole body over backwards about the feet
        out = []
        for a, b, r, part in caps:
            out.append([_lay(a, pelvis), _lay(b, pelvis), r, part])
        caps = out
    return caps


def _lay(p, pelvis):
    q = rot_x(p - pelvis, -math.pi / 2)            # top goes backwards (-z), about the hips
    return v(q[0], q[1] + 2.6, q[2] + 4.0)


def render(body, anim, ph, d):
    caps = build(body, pose(anim, ph))
    a = d * math.pi / 4.0
    th = math.pi - a
    c, s = math.cos(th), math.sin(th)

    def world(p):
        # yaw so local +z points along the facing; then the camera's pitch
        x = p[0] * c + p[2] * s
        z = -p[0] * s + p[2] * c
        return np.array([x, p[1], z])

    cp, sp = math.cos(PITCH), math.sin(PITCH)
    U = np.array([0.0, cp, sp])          # screen up
    D = np.array([0.0, -sp, cp])         # into the screen
    X = np.array([1.0, 0.0, 0.0])
    ys, xs = np.mgrid[0:CH, 0:CW]
    u = (xs + 0.5 - CW / 2.0)
    w = (FEET - (ys + 0.5))
    O = u[..., None] * X + w[..., None] * U - 200.0 * D       # ray start in front of everything
    depth = np.full((CH, CW), np.inf)
    part = np.zeros((CH, CW), dtype=np.int32)
    nrm = np.zeros((CH, CW, 3))
    for a0, b0, r, pt in caps:
        A = world(a0)
        Bp = world(b0)
        vv = Bp - A
        w0 = O - A
        b = vv @ D
        cc = vv @ vv
        dd = w0 @ D
        e = w0 @ vv
        den = cc - b * b
        if cc < 1e-9:
            sP = np.zeros_like(dd)
        else:
            sP = np.where(np.abs(den) > 1e-9, (e - b * dd) / np.where(np.abs(den) > 1e-9, den, 1.0), 0.0)
            sP = np.clip(sP, 0.0, 1.0)
        Q = A + sP[..., None] * vv
        t = ((Q - O) @ D)
        P = O + t[..., None] * D
        dist2 = ((P - Q) ** 2).sum(-1)
        hit = dist2 < r * r
        tf = t - np.sqrt(np.maximum(r * r - dist2, 0.0))
        closer = hit & (tf < depth)
        if not closer.any():
            continue
        depth = np.where(closer, tf, depth)
        part = np.where(closer, pt, part)
        hp = O + tf[..., None] * D
        n = hp - Q
        n = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
        nrm = np.where(closer[..., None], n, nrm)
    lam = (nrm @ LIGHT)
    shade = np.select([lam < -0.05, lam < 0.45, lam < 0.82], [0, 1, 2], 3)
    # selout: a pixel just behind something nearer and of another part gets its darkest shade
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        nd = np.roll(np.roll(depth, dy, 0), dx, 1)
        npart = np.roll(np.roll(part, dy, 0), dx, 1)
        edge = (part > 0) & (npart > 0) & (npart != part) & (nd < depth - 2.5)
        shade = np.where(edge, 0, shade)
    shade = np.where(part == FLASH, 3, shade)
    img = np.zeros((CH, CW, 4), dtype=np.uint8)
    on = part > 0
    img[..., 0] = np.where(on, part * 16 + 2 + shade * 4, 0)     # margins: a small drift on the GPU still decodes
    img[..., 3] = np.where(on, 255, 0)
    return img


FRAMES = [("idle", 0.0), ("idle", 0.5)] + [("walk", k / 6.0) for k in range(6)] + [("shoot", 0.0), ("shoot", 1.0), ("hit", 0.0), ("down", 0.0)]


def sheet(body):
    out = np.zeros((CH * ROWS, CW * COLS, 4), dtype=np.uint8)
    for d in range(ROWS):
        for k, (an, ph) in enumerate(FRAMES):
            out[d * CH:(d + 1) * CH, k * CW:(k + 1) * CW] = render(body, an, ph, d)
    return out


def preview(arr, path):
    """A full-colour look at an indexed sheet (default palette), for checking by eye."""
    pal = {SKIN: (214, 160, 120), HAIR: (70, 48, 34), UNI: (60, 120, 170), TRIM: (230, 190, 80), BOOT: (40, 40, 48),
           GEAR: (120, 126, 140), EYE: (20, 20, 30), FEAT: (190, 230, 255), ARMR: (110, 100, 90), FLASH: (255, 240, 160), PANTS: (40, 70, 110)}
    k = [0.55, 0.8, 1.0, 1.2]
    rgb = np.zeros(arr.shape[:2] + (4,), dtype=np.uint8)
    idx = arr[..., 0].astype(int)
    for p, col in pal.items():
        for s in range(4):
            m = (idx == p * 16 + 2 + s * 4) & (arr[..., 3] > 0)
            rgb[m, :3] = np.clip(np.array(col) * k[s], 0, 255)
            rgb[m, 3] = 255
    im = Image.fromarray(rgb, "RGBA")
    bg = Image.new("RGBA", im.size, (52, 56, 64, 255))
    bg.alpha_composite(im)
    bg.resize((im.width * 2, im.height * 2), Image.NEAREST).save(path)


def main():
    root = os.path.join(os.path.dirname(__file__), "..", "..")
    out_dir = os.path.join(root, "art", "crew_px")
    os.makedirs(out_dir, exist_ok=True)
    only = sys.argv[1:] or list(BODIES)
    for body in only:
        arr = sheet(body)
        Image.fromarray(arr, "RGBA").save(os.path.join(out_dir, body + ".png"), optimize=True)
        if os.environ.get("PREVIEW"):
            preview(arr, os.path.join(os.environ["PREVIEW"], body + "_preview.png"))
        print("wrote", body)


if __name__ == "__main__":
    main()
