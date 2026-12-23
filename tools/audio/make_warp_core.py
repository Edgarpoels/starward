"""Warp-core sounds (Pluto's warden, 22 Dec): the Lattice Brood's wind-ups and blows, the coils, its fall.
Plain synthesis with numpy, no downloads, so every sound is ours to ship. Crystal = bright inharmonic bells
(partials at non-integer ratios) over a low groan; the coils are pure tones at the ring's own frequencies.
Run from the project folder:  python tools/audio/make_warp_core.py"""
import os, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx")
rng = np.random.default_rng(2512)

def T(sec): return np.arange(int(SR * sec)) / SR
def noise(n): return rng.uniform(-1, 1, n)
def sweep(f): return np.sin(2 * np.pi * np.cumsum(f) / SR)

def band(x, lo, hi):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (f / hi) ** 6)
    if lo > 0: g = g * (1 - 1 / (1 + (f / lo) ** 6))
    return np.fft.irfft(X * g, len(x))

def pad(x, sec):
    n = int(SR * sec); return np.pad(x, (0, max(0, n - len(x))))[:n]

def room(x, sec, wet, tail=1.6):
    """a big cold hall: the core chamber"""
    n = int(SR * sec); r = band(noise(int(SR * tail)), 120, 5200) * np.exp(-T(tail) * 5.0 / tail)
    r /= np.sqrt(np.sum(r ** 2))
    x = pad(x, sec); N = 1 << int(np.ceil(np.log2(n + len(r))))
    y = np.fft.irfft(np.fft.rfft(x, N) * np.fft.rfft(r, N), N)[:n]
    return x + wet * y * (np.max(np.abs(x)) / max(1e-6, np.max(np.abs(y))))

def bell(t, f0, dec=3.0, ratios=(1.0, 2.76, 5.40, 8.93), amps=(1.0, 0.6, 0.35, 0.2)):
    """glass and crystal: partials that are not whole multiples"""
    return sum(a * np.sin(2 * np.pi * f0 * r * t) * np.exp(-t * dec * (1 + 0.6 * i)) for i, (r, a) in enumerate(zip(ratios, amps)))

def groan(t, f0=48, dec=1.5):
    return np.sin(2 * np.pi * f0 * t + 3.0 * np.sin(2 * np.pi * 0.7 * t)) * np.exp(-t * dec)

def save(name, x, gain=0.9):
    x = x - np.mean(x)
    f = min(len(x) // 4, int(SR * 0.08)); x[-f:] *= np.linspace(1, 0, f); x[:44] *= np.linspace(0, 1, 44)
    x = x / np.max(np.abs(x)) * gain
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32000).astype("<i2").tobytes())

# wind-up: the crown of shards shivers and climbs (about 1 s), so you hear it coming
t = T(1.1)
shiver = sum(np.sin(2 * np.pi * (1800 + 600 * k) * t * (1 + 0.25 * t)) * (0.5 + 0.5 * np.sin(2 * np.pi * (17 + 3 * k) * t)) for k in range(3))
save("wc_windup", room(shiver * (t / 1.1) ** 1.5 * 0.5 + 0.4 * groan(t, 40, 0.4), 1.5, 0.35), 0.7)

# shard fall: crystals dropping onto the floor in a ring, several small bells and a thud
t = T(1.0)
x = np.zeros(len(t))
for k in range(7):
    i = int(SR * (0.02 + 0.05 * k + 0.02 * rng.random()))
    tt = T(0.7)
    b = bell(tt, 900 + 350 * rng.random(), 5.0)
    m = min(len(b), len(x) - i); x[i:i + m] += b[:m] * (0.9 - 0.08 * k)
x += 1.4 * np.sin(2 * np.pi * 60 * t) * np.exp(-t * 14) + 0.4 * band(noise(len(t)), 2000, 9000) * np.exp(-t * 18)
save("wc_ring", room(x, 1.4, 0.4))

# sweep: a heavy crystal limb cutting the air, low whoosh into a grinding scrape
t = T(0.9)
whoosh = band(noise(len(t)), 120, 1400) * np.sin(np.pi * np.clip(t / 0.6, 0, 1)) ** 2
scrape = band(noise(len(t)), 2500, 7000) * np.exp(-((t - 0.55) / 0.12) ** 2)
save("wc_sweep", room(1.2 * whoosh + 0.6 * scrape + 0.8 * groan(t, 55, 2.5), 1.3, 0.3))

# lance: a crystal spear racing along the floor, a bright zip and a crack
t = T(0.7)
zip_ = sweep(3200 * np.exp(-t * 3.0) + 400) * np.exp(-t * 4.5)
crack = band(noise(len(t)), 1500, 12000) * np.exp(-t * 40)
save("wc_lance", room(0.8 * zip_ + 1.2 * crack + 0.5 * bell(t, 1400, 6.0), 1.1, 0.3))

# floor: plates buckling and falling away
t = T(1.2)
creak = sweep(70 + 30 * np.sin(2 * np.pi * 3 * t)) * np.exp(-t * 2.0)
crash = band(noise(len(t)), 80, 2500) * np.exp(-((t - 0.45) / 0.2) ** 2)
save("wc_floor", room(creak + 1.5 * crash, 1.6, 0.35))

# coil lock: the coil sings at its own frequency (950, 1,425, 1,900 Hz), one per coil
for k, f in enumerate([950.0, 1425.0, 1900.0]):
    t = T(1.6)
    tone = np.sin(2 * np.pi * f * t) * (1 - np.exp(-t * 30)) * np.exp(-t * 1.4)
    tone += 0.3 * np.sin(2 * np.pi * f * 2 * t) * np.exp(-t * 2.2) + 0.2 * np.sin(2 * np.pi * f / 2 * t) * np.exp(-t * 1.2)
    save("wc_coil%d" % (k + 1), room(tone, 2.0, 0.3), 0.75)

# a wrong lock: a sour beating hum that slides down
t = T(0.6)
save("wc_coil_wrong", np.sin(2 * np.pi * 400 * t * (1 - 0.15 * t)) * np.sin(2 * np.pi * 412 * t) * np.exp(-t * 4.0), 0.6)

# the shell cracks (after the third coil): a great glassy break
t = T(1.8)
x = bell(t, 520, 1.4) + 0.8 * band(noise(len(t)), 1800, 11000) * np.exp(-t * 6) + 1.2 * groan(t, 36, 1.0)
save("wc_crack", room(x, 2.4, 0.45))

# the fall: the crystal goes dark, a long shattering cascade over a dying groan, then the gate hums
t = T(4.0)
x = 1.4 * groan(t, 42, 0.6)
for k in range(26):
    i = int(SR * (0.05 + 0.11 * k + 0.05 * rng.random()))
    tt = T(1.0)
    b = bell(tt, 700 + 900 * rng.random(), 3.5)
    m = min(len(b), len(x) - i); x[i:i + m] += b[:m] * 0.5 * (1 - k / 30)
hum = np.sin(2 * np.pi * 95 * t) * np.clip((t - 2.4) / 1.2, 0, 1) * 0.6
save("wc_fall", room(x + hum, 4.6, 0.5))

# the failing core: a short siren pulse, played each second in the last 10 s
t = T(0.45)
save("wc_vent_warn", sweep(600 + 300 * np.sin(np.pi * t / 0.45)) * np.sin(np.pi * t / 0.45), 0.55)

print("warp core sounds written to", os.path.normpath(OUT))
