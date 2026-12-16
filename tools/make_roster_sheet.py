# Project Starward: contact sheets of every ship and every character, for review.
#   python tools/make_roster_sheet.py   ->  docs/roster-ships.png, docs/roster-crew.png
# Made by DNEP Education
import json, os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
A = lambda *p: os.path.join(ROOT, *p)
INK, DEEP, GOLD, CREAM, LINE, MID = (29, 43, 34), (44, 58, 49), (224, 178, 62), (239, 237, 227), (62, 122, 94), (62, 122, 94)
F = "C:/Windows/Fonts/"
def font(sz, bold=False):
    try:
        return ImageFont.truetype(F + ("segoeuib.ttf" if bold else "segoeui.ttf"), sz)
    except OSError:
        return ImageFont.load_default()
H1, H2, T, S = font(44, True), font(26, True), font(18), font(15)
RACE = {r["id"]: r for r in json.load(open(A("src/data/races.json"), encoding="utf-8"))}

def hexcol(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def fit(im, w, h):
    im = im.copy()
    im.thumbnail((w, h), Image.LANCZOS)
    return im

def page(w, h, title, sub):
    im = Image.new("RGB", (w, h), INK)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, w, 92), fill=DEEP)
    d.text((32, 4), title, font=H1, fill=GOLD)
    d.text((34, 64), sub, font=S, fill=CREAM)
    d.rectangle((0, h - 34, w, h), fill=(30, 77, 59))
    d.text((32, h - 28), "PROJECT STARWARD  ·  Made by DNEP Education", font=S, fill=CREAM)
    return im, d

def String_art(v):
    return v.get("art") or v.get("sprite") or v.get("image") or ""

# --- ships --------------------------------------------------------------------------
def ships():
    data = json.load(open(A("src/data/contacts.json"), encoding="utf-8"))
    items = data.items() if isinstance(data, dict) else [(x["id"], x) for x in data]
    order = ["sol", "terran", "krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]
    rows = {}
    for k, v in items:
        rows.setdefault(v.get("race", "sol"), []).append(v)
    CW, CH, LW = 330, 250, 230
    W = LW + 3 * CW + 40
    Hh = 100 + 330 + len(order) * (CH + 20) + 60
    im, d = page(W, Hh, "Every ship", "Our ship (painted 2D and the 3D model with painted rooms), then each race's ships, early to late era")
    y = 104
    d.text((32, y), "OUR SHIP", font=H2, fill=GOLD)
    x = LW
    for p, cap in [("art/gemini/ship/ship-hero.jpg", "Painted hero view"), ("art/gemini/ship/ship-topdown.png", "Top-down (space map)"),
                   ("docs/shots/ship-S-painted-iso.png", "3D, rooms painted over the model")]:
        if os.path.exists(A(p)):
            t = fit(Image.open(A(p)).convert("RGBA"), CW - 16, 280)
            bg = Image.new("RGB", t.size, INK)
            bg.paste(t, (0, 0), t)
            im.paste(bg, (x + (CW - t.width) // 2, y + 6))
            d.text((x + 8, y + 292), cap, font=S, fill=CREAM)
        x += CW
    y += 330
    for race in order:
        vs = rows.get(race, [])
        col = hexcol(RACE.get(race, {}).get("colour", "#e0b23e")) if race in RACE else GOLD
        d.rectangle((24, y, W - 24, y + CH), outline=col, width=2)
        name = "Sol civilians" if race == "sol" else RACE.get(race, {}).get("name", race)
        d.text((36, y + 12), name.upper(), font=T, fill=col)
        if race in RACE:
            d.text((36, y + 40), "home: " + RACE[race].get("home", ""), font=S, fill=CREAM)
        x = LW
        for v in vs:
            p = A(String_art(v).replace("res://", ""))
            if os.path.isfile(p):
                t = fit(Image.open(p).convert("RGBA"), CW - 30, CH - 60)
                bg = Image.new("RGB", t.size, INK)
                bg.paste(t, (0, 0), t)
                im.paste(bg, (x + (CW - t.width) // 2, y + 10 + (CH - 60 - t.height) // 2))
            d.text((x + 12, y + CH - 40), v.get("name", ""), font=S, fill=CREAM)
            x += CW
        y += CH + 20
    im.save(A("docs/roster-ships.png"))
    print("docs/roster-ships.png", im.size)

# --- characters --------------------------------------------------------------------
SKIN = [(69, 43, 28), (102, 66, 43), (148, 99, 66), (194, 143, 102), (230, 184, 148), (247, 214, 189)]
BODY_TINT = {"sylvari": (115, 184, 89), "vaurak": (184, 89, 71), "aethel": (191, 153, 255), "krellid": (217, 153, 56),
             "oort": (158, 189, 235), "pyre": (255, 140, 51)}
HAIR = {"sylvari": (77, 153, 51, 255), "oort": (153, 217, 255, 90)}

def body(var, row, tint_skin, uniform=(30, 77, 59), hair=(40, 28, 18, 255), style=3):
    base = A("assets/crew", var)
    if not os.path.exists(os.path.join(base, "uniform.png")):
        return None
    out = None
    layers = [("uniform", uniform + (255,)), ("skin", tint_skin + (255,)), ("fixed", (255, 255, 255, 255))]
    hs = "hair%d" % style
    if os.path.exists(os.path.join(base, hs + ".png")):
        layers.append((hs, hair))
    for n, c in layers:
        if not os.path.exists(os.path.join(base, n + ".png")):
            continue
        im = Image.open(os.path.join(base, n + ".png")).convert("RGBA")
        fs = im.height // 4
        im = im.crop((0, row * fs, fs, row * fs + fs))
        r, g, b, a = im.split()
        col = Image.merge("RGBA", (r.point(lambda v: v * c[0] // 255), g.point(lambda v: v * c[1] // 255),
                                   b.point(lambda v: v * c[2] // 255), a.point(lambda v: v * c[3] // 255)))
        out = col if out is None else Image.alpha_composite(out, col)
    bb = out.getchannel("A").getbbox()
    if bb:
        out = out.crop(bb)
    return out.resize((out.width * 3, out.height * 3), Image.LANCZOS)

def crew():
    P = 150
    W = 230 + 6 * (P + 14) + 40
    Hh = 100 + 3 * (P + 40) + 60 + 7 * (P + 40) + 60 + 2 * 250 + 80
    im, d = page(W, Hh, "Every character", "Humans: female, male and other in six skin tones · every race's faces · the body models used on the ships")
    y = 104
    d.text((32, y), "HUMANS (Terran Union)", font=H2, fill=GOLD)
    y += 44
    for sx, nm in [("f", "Female"), ("m", "Male"), ("x", "Other")]:
        d.text((40, y + P // 2 - 12), nm, font=T, fill=CREAM)
        for k in range(6):
            p = A("assets/portraits/human_%s_%d.png" % (sx, k))
            x = 230 + k * (P + 14)
            if os.path.exists(p):
                im.paste(Image.open(p).convert("RGB").resize((P, P), Image.LANCZOS), (x, y))
            else:
                d.rectangle((x, y, x + P, y + P), outline=LINE)
            d.rectangle((x, y + P + 4, x + P, y + P + 14), fill=SKIN[k])
        y += P + 40
    y += 20
    d.text((32, y), "EVERY RACE (female, male and other)", font=H2, fill=GOLD)
    y += 44
    for race in ["terran", "krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]:
        r = RACE[race]
        col = hexcol(r["colour"])
        d.text((40, y + 20), r.get("short", race).upper(), font=T, fill=col)
        d.text((40, y + 50), "(enemy, not crew)" if race == "pyre" else ("first portraits" if race == "terran" else "crew race"), font=S, fill=CREAM)
        keys = ["%s_%s_%d" % (race, sx, k) for k in range(2) for sx in "fmx"]
        if race in ("terran", "pyre") or not os.path.exists(A("assets/portraits/%s.png" % keys[0])):
            keys = ["%s_%d" % (race, k) for k in range(4)]
        else:
            for k, nm in enumerate(["female", "male", "other", "female", "male", "other"]):
                d.text((230 + k * (P + 14) + 4, y + P + 2), nm, font=S, fill=CREAM)
        for k, key in enumerate(keys):
            p = A("assets/portraits/%s.png" % key)
            x = 230 + k * (P + 14)
            if os.path.exists(p):
                im.paste(Image.open(p).convert("RGB").resize((P, P), Image.LANCZOS), (x, y))
                d.rectangle((x - 2, y - 2, x + P + 1, y + P + 1), outline=col, width=2)
        y += P + 40
    y += 20
    d.text((32, y), "BODY MODELS (Blender, walking in 4 directions; uniform, skin and hair are tinted in the game)", font=H2, fill=GOLD)
    y += 50
    vars_ = [("human_f", "Human, female", SKIN[1], 3), ("human_m", "Human, male", SKIN[4], 0), ("human_x", "Human, other", SKIN[2], 1),
             ("krellid", "Krellid", BODY_TINT["krellid"], 2), ("sylvari", "Sylvari", BODY_TINT["sylvari"], 0),
             ("vaurak", "Vaurak", BODY_TINT["vaurak"], 2), ("aethel", "Aethel", BODY_TINT["aethel"], 2),
             ("oort", "Oort", BODY_TINT["oort"], 0), ("pyre", "Pyre", BODY_TINT["pyre"], 2)]
    x = 40
    cw = (W - 80) // 9
    for var, nm, sk, st in vars_:
        hair = HAIR.get(var, (40, 28, 18, 255))
        for row, dy in [(0, 0), (1, 200)]:
            b = body(var, row, sk, hair=hair, style=st)
            if b:
                b = fit(b, cw - 6, 190)
                im.paste(b, (x + (cw - b.width) // 2, y + dy), b)
        d.text((x + 6, y + 400), nm, font=S, fill=CREAM)
        x += cw
    im.save(A("docs/roster-crew.png"))
    print("docs/roster-crew.png", im.size)

if __name__ == "__main__":
    ships()
    crew()
