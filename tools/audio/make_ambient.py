# Project Starward: soft samples for the generative ambient music (Sound.gd plays them at random,
# so the music never loops). Pads: one slow chord each. Bells: single soft notes.
#   python tools/audio/make_ambient.py  -> assets/audio/amb/*.wav
import os, math, wave, random
from array import array

SR = 22050
TAU = math.tau
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "audio", "amb")
os.makedirs(OUT, exist_ok=True)

def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)

def write(name, out, peak=0.5):
    m = max(1e-6, max(abs(v) for v in out))
    g = peak / m
    data = array("h", (int(max(-1, min(1, v * g)) * 32767) for v in out))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("wrote", name, "%.1f s" % (len(out) / SR))

# chords as MIDI notes (D=62). Calm = D major colours, dark = D minor colours.
PADS = {
    "c_dmaj9": [50, 57, 61, 64, 66], "c_bm9": [47, 54, 61, 62, 66], "c_gmaj7": [43, 55, 59, 62, 66],
    "c_em9": [40, 55, 59, 62, 66], "c_asus": [45, 57, 62, 64, 69], "c_f#m7": [42, 57, 61, 64, 69],
    "d_dm9": [38, 53, 57, 60, 64], "d_bbmaj7": [46, 53, 57, 62, 65], "d_gm9": [43, 53, 57, 58, 62],
    "d_asus": [45, 52, 57, 62, 64], "d_fmaj7": [41, 53, 57, 60, 64],
}
PAD_S = 10.0
for name, notes in PADS.items():
    N = int(PAD_S * SR)
    out = [0.0] * N
    rnd = random.Random(name)
    for m in notes:
        f = hz(m)
        bass = m < 50
        for det in (-0.0018, 0.0018):
            ff = f * (1 + det)
            ph = rnd.random() * TAU
            d = TAU * ff / SR
            amp = (0.55 if bass else 0.32)
            trem = rnd.random() * TAU
            for k in range(N):
                t = k / SR
                # slow swell in, long fade out (the next pad starts while this fades)
                env = min(1.0, t / 3.0) * min(1.0, (PAD_S - t) / 4.0)
                env = env * env * (3 - 2 * env)
                v = math.sin(ph) + 0.22 * math.sin(2 * ph) + 0.06 * math.sin(3 * ph)
                v *= 1.0 + 0.12 * math.sin(TAU * 0.23 * t + trem)
                out[k] += v * amp * env
                ph += d
    write("pad_" + name, out, 0.42)

# soft bells (FM, fast attack, long decay)
BELLS = [62, 64, 65, 66, 67, 69, 70, 71, 73, 74, 76, 77, 78, 79, 81, 82, 83, 85, 86]
B_S = 3.2
for m in BELLS:
    f = hz(m)
    N = int(B_S * SR)
    out = [0.0] * N
    pc, pm = 0.0, 0.0
    dc, dm = TAU * f / SR, TAU * f * 3.5 / SR
    for k in range(N):
        t = k / SR
        env = min(1.0, t / 0.012) * math.exp(-t * 1.6)
        idx = 1.6 * math.exp(-t * 4.0)
        out[k] = math.sin(pc + idx * math.sin(pm)) * env
        pc += dc; pm += dm
    write("bell_%d" % m, out, 0.35)

# low soft heartbeat for tense moments (no drums)
N = int(1.0 * SR)
out = [0.0] * N
ph = 0.0
for k in range(N):
    t = k / SR
    f = 55 - 15 * t
    env = math.exp(-t * 7) + 0.6 * math.exp(-max(0, t - 0.28) * 9) * (t > 0.28)
    out[k] = math.sin(ph) * env
    ph += TAU * f / SR
write("pulse", out, 0.5)
