"""Weapon sounds for close combat (18 Dec), one per tier of physics, plus a blade swish and a
parry clang. Plain synthesis, no downloads, so every sound is ours to ship.
  1 chemical  a gunpowder crack: noise burst with a low body
  2 magnetic  a coil gun: a fast rising whip and a click
  3 light     a laser: a clean falling tone
  4 microwave a maser: a buzzing hum burst
  5 plasma    a hot whoomp: low falling tone with breath
  6 particle  an ion crackle: sharp sparks over a tone
  7 fusion    a deep boom with sizzle
  8 gravity   a sub-bass thud with a sucked-in swell
Run from the project folder:  python tools/audio/make_weapons.py"""
import math, random, struct, wave

SR = 44100

def save(path, xs, gain=0.9):
    peak = max(1e-6, max(abs(x) for x in xs))
    w = wave.open(path, "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x / peak * gain)) * 32000)) for x in xs))
    w.close()

def noise(r, lp, k):
    return lp + (r.uniform(-1, 1) - lp) * k

def t1(r):
    n = int(SR * 0.22); out = []; lp = 0.0
    for i in range(n):
        t = i / SR
        lp = noise(r, lp, 0.6)
        out.append(lp * math.exp(-t * 40) + 0.7 * math.sin(2 * math.pi * 70 * t) * math.exp(-t * 25))
    return out

def t2(r):
    n = int(SR * 0.16); out = []; ph = 0.0
    for i in range(n):
        t = i / SR
        f = 300 + 3200 * (t / 0.16) ** 0.6
        ph += 2 * math.pi * f / SR
        click = r.uniform(-1, 1) * math.exp(-t * 400)
        out.append(0.6 * math.sin(ph) * math.exp(-t * 18) + click)
    return out

def t3(r):
    n = int(SR * 0.2); out = []; ph = 0.0
    for i in range(n):
        t = i / SR
        f = 1900 * math.exp(-t * 9) + 300
        ph += 2 * math.pi * f / SR
        out.append(math.sin(ph) * math.exp(-t * 14))
    return out

def t4(r):
    n = int(SR * 0.25); out = []
    for i in range(n):
        t = i / SR
        hum = math.copysign(1, math.sin(2 * math.pi * 120 * t)) * 0.4 + math.sin(2 * math.pi * 240 * t) * 0.4
        env = min(1, t * 60) * math.exp(-t * 10)
        out.append(hum * env)
    return out

def t5(r):
    n = int(SR * 0.35); out = []; ph = 0.0; lp = 0.0
    for i in range(n):
        t = i / SR
        f = 220 * math.exp(-t * 5) + 50
        ph += 2 * math.pi * f / SR
        lp = noise(r, lp, 0.08)
        out.append(0.8 * math.sin(ph) * math.exp(-t * 7) + 1.6 * lp * math.exp(-t * 9))
    return out

def t6(r):
    n = int(SR * 0.3); out = []
    for i in range(n):
        t = i / SR
        spark = r.uniform(-1, 1) if r.random() < 0.08 * math.exp(-t * 8) * 10 else 0.0
        out.append(0.5 * math.sin(2 * math.pi * 520 * t) * math.exp(-t * 12) + 0.8 * spark * math.exp(-t * 6))
    return out

def t7(r):
    n = int(SR * 0.5); out = []; lp = 0.0
    for i in range(n):
        t = i / SR
        lp = noise(r, lp, 0.03)
        sizzle = r.uniform(-1, 1) * 0.15 * math.exp(-t * 5)
        out.append(2.5 * lp * math.exp(-t * 6) + 0.6 * math.sin(2 * math.pi * 45 * t) * math.exp(-t * 6) + sizzle)
    return out

def t8(r):
    n = int(SR * 0.5); out = []; ph = 0.0
    for i in range(n):
        t = i / SR
        swell = (t / 0.12) ** 2 if t < 0.12 else math.exp(-(t - 0.12) * 9)
        f = 38 + 60 * max(0.0, 0.12 - t) / 0.12
        ph += 2 * math.pi * f / SR
        out.append(math.sin(ph) * swell + 0.3 * math.sin(ph * 3.01) * swell)
    return out

def swish(r):
    n = int(SR * 0.22); out = []; lp = 0.0
    for i in range(n):
        t = i / SR
        k = 0.05 + 0.35 * math.sin(math.pi * t / 0.22)      # the air rises in pitch through the swing
        lp = noise(r, lp, k)
        out.append(lp * math.sin(math.pi * t / 0.22) ** 2)
    return out

def clang(r):
    n = int(SR * 0.4); out = []
    parts = [(1230, 1.0), (1870, 0.6), (2990, 0.4), (4100, 0.25)]   # bell-like, not harmonic
    for i in range(n):
        t = i / SR
        v = sum(a * math.sin(2 * math.pi * f * t) for f, a in parts) * math.exp(-t * 11)
        v += r.uniform(-1, 1) * math.exp(-t * 300)
        out.append(v)
    return out

r = random.Random(7)
for k, fn in enumerate([t1, t2, t3, t4, t5, t6, t7, t8], 1):
    save("assets/audio/sfx/gun_t%d.wav" % k, fn(r))
save("assets/audio/sfx/swish.wav", swish(r), 0.7)
save("assets/audio/sfx/clang.wav", clang(r), 0.8)
print("weapon sounds written")
