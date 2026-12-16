# Project Starward: music and sound effects, made here with a small FM synthesiser
# (plain Python, no downloads). The sound aims at the feel of 16-bit FM consoles:
# bright two-operator voices, punchy bass, noise drums. All tunes are original.
#
#   python tools/audio/make_audio.py            -> assets/audio/music/*.wav, assets/audio/sfx/*.wav
#
# Made by DNEP Education

import math, os, random, struct, sys, wave
from array import array

SR = 22050
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_M = os.path.join(ROOT, "assets", "audio", "music")
OUT_S = os.path.join(ROOT, "assets", "audio", "sfx")
TAU = 2.0 * math.pi
SIN_N = 4096
SIN = [math.sin(TAU * i / SIN_N) for i in range(SIN_N)]

def s_(ph):
    return SIN[int(ph * SIN_N) & (SIN_N - 1)]

def buf(sec):
    return array("f", bytes(4 * int(sec * SR)))

def note_hz(n):
    """MIDI note number -> Hz"""
    return 440.0 * 2.0 ** ((n - 69) / 12.0)

NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
def n(name, octave):
    return 12 * (octave + 1) + NOTE[name]

# --- voices ---------------------------------------------------------------------------
def fm(out, start, dur, hz, vol, ratio=1.0, index=2.0, a=0.005, d=0.2, s=0.6, r=0.15, idx_decay=3.0, vib=0.0, pan_detune=0.0):
    """two-operator FM voice with an ADSR, written (added) into out"""
    i0 = int(start * SR)
    total = dur + r
    N = int(total * SR)
    ph_c = 0.0
    ph_m = 0.0
    dc = hz / SR
    dm = hz * ratio / SR
    for k in range(N):
        i = i0 + k
        if i >= len(out):
            break
        t = k / SR
        if t < a:
            env = t / a
        elif t < a + d:
            env = 1.0 - (1.0 - s) * (t - a) / d
        elif t < dur:
            env = s
        else:
            env = s * max(0.0, 1.0 - (t - dur) / r)
        I = index * math.exp(-idx_decay * t)
        v = 1.0 + vib * s_(t * 5.5) if vib else 1.0
        ph_m += dm * v
        ph_c += dc * v
        out[i] += vol * env * s_(ph_c + I * s_(ph_m) / TAU)

def kick(out, start, vol=0.9):
    i0 = int(start * SR)
    ph = 0.0
    for k in range(int(0.25 * SR)):
        if i0 + k >= len(out):
            break
        t = k / SR
        f = 45.0 + 110.0 * math.exp(-t * 30.0)
        ph += f / SR
        out[i0 + k] += vol * math.exp(-t * 14.0) * s_(ph)

def snare(out, start, vol=0.5, rnd=random.Random(3)):
    i0 = int(start * SR)
    ph = 0.0
    for k in range(int(0.2 * SR)):
        if i0 + k >= len(out):
            break
        t = k / SR
        ph += 190.0 / SR
        out[i0 + k] += vol * (math.exp(-t * 22.0) * (rnd.uniform(-1, 1) * 0.8) + 0.4 * math.exp(-t * 30.0) * s_(ph))

def hat(out, start, vol=0.18, open_=False, rnd=random.Random(5)):
    i0 = int(start * SR)
    last = 0.0
    L = 0.18 if open_ else 0.05
    for k in range(int(L * SR)):
        if i0 + k >= len(out):
            break
        t = k / SR
        x = rnd.uniform(-1, 1)
        hp = x - last              # crude high-pass
        last = x
        out[i0 + k] += vol * math.exp(-t * (14.0 if open_ else 60.0)) * hp * 0.6

def noise_sweep(out, start, dur, vol, f0, f1, rnd=random.Random(7)):
    """filtered noise sweep (wind, whoosh, breach)"""
    i0 = int(start * SR)
    y = 0.0
    for k in range(int(dur * SR)):
        if i0 + k >= len(out):
            break
        t = k / dur / SR
        f = f0 + (f1 - f0) * t
        a = min(0.99, TAU * f / SR)
        y += a * (rnd.uniform(-1, 1) - y)
        env = math.sin(math.pi * min(1.0, t)) if dur > 0.3 else (1.0 - t)
        out[i0 + k] += vol * env * y * 2.5

# --- output ---------------------------------------------------------------------------
def write(path, out, gain=None, fade=0.0):
    peak = max(1e-6, max(abs(x) for x in out))
    g = gain if gain is not None else 0.89 / peak
    data = array("h")
    N = len(out)
    F = int(fade * SR)
    for i, x in enumerate(out):
        y = x * g
        if F and i < 64:
            y *= i / 64.0
        y = max(-1.0, min(1.0, y))
        data.append(int(y * 32000))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("wrote", os.path.relpath(path, ROOT), "%.1f s" % (N / SR))

# --- music ----------------------------------------------------------------------------
def chord_notes(root, kind):
    iv = {"maj": [0, 4, 7], "min": [0, 3, 7], "sus": [0, 5, 7], "maj7": [0, 4, 7, 11], "min7": [0, 3, 7, 10], "add9": [0, 4, 7, 14]}[kind]
    return [root + k for k in iv]

def song(name, bpm, prog, bars_per_chord, loops, style, seed):
    rnd = random.Random(seed)
    beat = 60.0 / bpm
    bar = beat * 4
    total = len(prog) * bars_per_chord * bar * loops
    out = buf(total + 0.01)
    melody_scale = None
    t = 0.0
    for lp in range(loops):
        for ci, (root, kind) in enumerate(prog):
            notes = chord_notes(root, kind)
            for b in range(bars_per_chord):
                t0 = t + b * bar
                # pad: soft FM strings
                if style in ("space", "title", "ending", "port", "surface"):
                    for nn in notes:
                        fm(out, t0, bar * 0.98, note_hz(nn + 12), 0.05, ratio=1.001, index=0.6, a=0.4, d=0.5, s=0.8, r=0.4, idx_decay=0.3, vib=0.003)
                # bass
                for q in range(8 if style in ("combat", "title") else 4):
                    step = bar / (8 if style in ("combat", "title") else 4)
                    bn = root - 12 + (12 if (style == "combat" and q % 2) else 0)
                    if style in ("space", "ending") and q % 2:
                        continue
                    fm(out, t0 + q * step, step * 0.8, note_hz(bn), 0.22 if style != "space" else 0.16, ratio=1.0, index=2.5 if style == "combat" else 1.4, a=0.003, d=0.12, s=0.5, r=0.05, idx_decay=6.0)
                # arpeggio / lead
                if style in ("space", "surface", "port"):
                    pat = [0, 1, 2, 1, 2, 3 % len(notes), 2, 1]
                    for q in range(8):
                        nn = notes[pat[q] % len(notes)] + 24
                        fm(out, t0 + q * bar / 8, bar / 8 * 0.7, note_hz(nn), 0.07, ratio=3.5 if style == "space" else 2.0, index=1.8, a=0.002, d=0.15, s=0.2, r=0.2, idx_decay=4.0)
                if style in ("title", "combat", "ending", "port"):
                    # a lead line that walks the chord tones and steps between them
                    lead_vol = 0.12 if style != "port" else 0.08
                    rhythm = [1.5, 0.5, 1.0, 1.0] if style != "combat" else [0.5, 0.5, 1.0, 0.5, 0.5, 1.0]
                    x = 0.0
                    for k, ln in enumerate(rhythm):
                        tone = notes[rnd.randrange(len(notes))] + 12 + rnd.choice([0, 0, 2, -1 if kind == "maj" else -2]) * (1 if k % 2 else 0)
                        fm(out, t0 + x * beat, ln * beat * 0.92, note_hz(tone + 12), lead_vol, ratio=1.0, index=3.2 if style == "combat" else 2.2,
                           a=0.01, d=0.25, s=0.55, r=0.12, idx_decay=2.5, vib=0.006)
                        x += ln
                # drums
                if style in ("title", "combat", "port", "surface"):
                    for q in range(4):
                        bt = t0 + q * beat
                        if q % 2 == 0 or style == "combat":
                            kick(out, bt, 0.8 if style != "surface" else 0.5)
                        if q % 2 == 1 and style != "surface":
                            snare(out, bt, 0.35)
                        hat(out, bt + beat / 2, 0.12)
                        if style == "combat":
                            hat(out, bt, 0.08)
            t += bars_per_chord * bar
    write(os.path.join(OUT_M, name + ".wav"), out)

def music():
    A, C, D, E, F, G, Bb, Eb = (n(x, 3) for x in ("A", "C", "D", "E", "F", "G", "Bb", "Eb"))
    song("title", 112, [(D, "min"), (Bb, "maj"), (F, "maj"), (C, "maj")], 2, 2, "title", 1)
    song("space", 76, [(A, "min7"), (F, "maj7"), (C, "add9"), (G, "sus")], 2, 2, "space", 2)
    song("port", 100, [(C, "maj7"), (A, "min7"), (F, "maj7"), (G, "sus")], 2, 2, "port", 3)
    song("surface", 92, [(E, "min"), (C, "maj"), (D, "sus"), (A, "min")], 2, 2, "surface", 4)
    song("combat", 140, [(A, "min"), (A, "min"), (F, "maj"), (G, "maj"), (A, "min"), (A, "min"), (Bb, "maj"), (E, "maj")], 1, 2, "combat", 5)
    song("ending", 70, [(F, "maj7"), (G, "sus"), (A, "min7"), (C, "add9")], 2, 2, "ending", 6)

# --- sound effects --------------------------------------------------------------------
def sfx():
    def make(name, sec, fn):
        out = buf(sec)
        fn(out)
        write(os.path.join(OUT_S, name + ".wav"), out)
    def laser(o):
        for k in range(int(0.35 * SR)):
            t = k / SR
            f = 1800 * math.exp(-t * 9) + 200
            o[k] = math.exp(-t * 8) * s_(f * t + 0.3 * s_(t * 2400) / TAU)
    def sweep_tone(o, f0, f1, sec, decay, idx=1.0, ratio=1.5):
        ph = 0.0
        pm = 0.0
        for k in range(int(sec * SR)):
            t = k / SR
            f = f0 + (f1 - f0) * (t / sec)
            ph += f / SR
            pm += f * ratio / SR
            o[k] += math.exp(-t * decay) * s_(ph + idx * s_(pm) / TAU)
    make("laser", 0.35, laser)
    make("missile", 1.2, lambda o: (noise_sweep(o, 0, 1.2, 0.6, 300, 2500), sweep_tone(o, 200, 600, 1.2, 1.0, 0.5)))
    def boom(o):
        noise_sweep(o, 0, 1.4, 1.0, 1200, 60)
        kick(o, 0, 1.0)
        kick(o, 0.05, 0.6)
    make("explosion", 1.5, boom)
    make("hit", 0.4, lambda o: (noise_sweep(o, 0, 0.3, 0.8, 2000, 300), kick(o, 0, 0.6)))
    make("shield", 0.6, lambda o: sweep_tone(o, 900, 300, 0.6, 5.0, 2.0, 2.01))
    make("door", 0.5, lambda o: (noise_sweep(o, 0, 0.45, 0.5, 400, 900), sweep_tone(o, 120, 90, 0.45, 3.0, 0.5)))
    make("click", 0.06, lambda o: fm(o, 0, 0.02, 1400, 0.8, 2.0, 1.0, 0.001, 0.02, 0.0, 0.02, 10.0))
    make("confirm", 0.3, lambda o: (fm(o, 0, 0.08, note_hz(n("E", 5)), 0.6, 2.0, 1.2, 0.002, 0.08, 0.3, 0.08), fm(o, 0.09, 0.12, note_hz(n("B", 5)), 0.6, 2.0, 1.2, 0.002, 0.1, 0.3, 0.1)))
    make("error", 0.3, lambda o: (fm(o, 0, 0.1, 180, 0.6, 1.5, 3.0, 0.002, 0.1, 0.5, 0.05), fm(o, 0.12, 0.12, 150, 0.6, 1.5, 3.0, 0.002, 0.1, 0.5, 0.05)))
    def jump(o):
        sweep_tone(o, 80, 1600, 1.6, 0.3, 2.5, 0.5)
        noise_sweep(o, 0.2, 1.4, 0.4, 200, 4000)
    make("jump", 1.8, jump)
    def scan(o):
        for q in range(3):
            fm(o, q * 0.18, 0.08, 1320, 0.5, 3.0, 1.5, 0.002, 0.08, 0.2, 0.05)
    make("scan", 0.7, scan)
    def alarm(o):
        for q in range(2):
            sweep_tone_seg(o, q * 0.5, 0.45, 600, 900)
    def sweep_tone_seg(o, st, sec, f0, f1):
        i0 = int(st * SR)
        ph = 0.0
        for k in range(int(sec * SR)):
            t = k / SR
            ph += (f0 + (f1 - f0) * t / sec) / SR
            o[i0 + k] += 0.5 * (1 if s_(ph) > 0 else -1) * min(1.0, 4 * (sec - t))
    make("alarm", 1.0, alarm)
    make("punch", 0.25, lambda o: (kick(o, 0, 0.8), noise_sweep(o, 0, 0.12, 0.5, 3000, 600)))
    make("gun", 0.3, lambda o: (noise_sweep(o, 0, 0.15, 1.0, 5000, 800), kick(o, 0, 0.4)))
    make("breach", 2.2, lambda o: (kick(o, 0, 1.0), noise_sweep(o, 0.05, 2.1, 0.9, 3000, 300)))
    make("thrust", 1.0, lambda o: noise_sweep(o, 0, 1.0, 0.7, 250, 260))
    make("mine", 0.6, lambda o: (noise_sweep(o, 0, 0.5, 0.4, 3500, 2500), fm(o, 0.1, 0.3, 220, 0.3, 7.1, 3.0, 0.002, 0.3, 0.0, 0.1, 6.0)))
    make("coin", 0.4, lambda o: (fm(o, 0, 0.06, note_hz(n("B", 5)), 0.6, 3.0, 1.0, 0.001, 0.06, 0.4, 0.05), fm(o, 0.07, 0.25, note_hz(n("E", 6)), 0.6, 3.0, 1.0, 0.001, 0.2, 0.3, 0.1)))
    make("land", 0.8, lambda o: (kick(o, 0, 1.0), noise_sweep(o, 0, 0.7, 0.6, 600, 100)))
    make("rover", 1.0, lambda o: (sweep_tone(o, 70, 70, 1.0, 0.0, 3.0, 0.5), noise_sweep(o, 0, 1.0, 0.25, 300, 300)))

if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    if what in ("all", "sfx"):
        sfx()
    if what in ("all", "music"):
        music()
