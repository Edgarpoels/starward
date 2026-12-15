# Starward SNES palette: 40 colours, all on the SNES 15-bit grid (multiples of 8).
# Every finished sprite and background may use ONLY these colours.
PALETTE = [
    # ink + neutrals
    "#101018", "#282830", "#404858", "#586878", "#8090a0", "#b0c0d0", "#e0e8f0", "#f8f8f8",
    # DNEP greens
    "#183028", "#205040", "#307858", "#40a050", "#78c860", "#b8e888",
    # golds / browns
    "#403010", "#785818", "#b08828", "#e0b040", "#f8e088",
    # screen teals
    "#104048", "#207888", "#40b8d0", "#a0f0f8",
    # space + sea blues
    "#080818", "#101840", "#183880", "#2860c0", "#4890e8", "#90c8f8",
    # warm: rust / red / orange
    "#501818", "#902820", "#d04828", "#f88838", "#f8c078",
    # skin-ish + purple accents
    "#a06048", "#d89878", "#483060", "#7850a0",
    # deep floor shadows
    "#202020", "#303840",
]
INK = "#101018"

# Colour families, dark -> light. Shading may only step one place along a family.
FAMILIES = [
    ["#101018", "#282830", "#404858", "#586878", "#8090a0", "#b0c0d0", "#e0e8f0", "#f8f8f8"],
    ["#183028", "#205040", "#307858", "#40a050", "#78c860", "#b8e888"],
    ["#403010", "#785818", "#b08828", "#e0b040", "#f8e088"],
    ["#104048", "#207888", "#40b8d0", "#a0f0f8"],
    ["#080818", "#101840", "#183880", "#2860c0", "#4890e8", "#90c8f8"],
    ["#501818", "#902820", "#d04828", "#f88838", "#f8c078"],
    ["#a06048", "#d89878"],
    ["#483060", "#7850a0"],
    ["#202020", "#303840"],
]

def ramps():
    dark, light = {}, {}
    for fam in FAMILIES:
        for i, c in enumerate(fam):
            dark[c] = fam[max(0, i - 1)]
            light[c] = fam[min(len(fam) - 1, i + 1)]
    return dark, light
