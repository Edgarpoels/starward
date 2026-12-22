"""Space-fight sounds (22 Dec): every gun, missile, hit, blast and engine in the ship battles.
Plain synthesis with numpy, no downloads, so every sound is ours to ship. Each shot has layers:
a punch (low sine drop), a voice (what the weapon is), grit (noise) and a tail (a big dark room).
Real space is silent: in the game the ship's computer makes these for the crew.
Run from the project folder:  python tools/audio/make_space_fight.py"""
import os, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx")
rng = np.random.default_rng(2212)

def T(sec): return np.arange(int(SR * sec)) / SR
def noise(n): return rng.uniform(-1, 1, n)
def sweep(f): return np.sin(2 * np.pi * np.cumsum(f) / SR)
def drop(t, hi, lo, k): return lo + (hi - lo) * np.exp(-t * k)

def band(x, lo, hi):
    """keep lo..hi Hz, with soft edges"""
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (f / hi) ** 6)
    if lo > 0: g = g * (1 - 1 / (1 + (f / lo) ** 6))
    return np.fft.irfft(X * g, len(x))

def punch(t, hi=170, lo=42, k=26, dec=11): return sweep(drop(t, hi, lo, k)) * np.exp(-t * dec)
def pad(x, sec):
    n = int(SR * sec); return np.pad(x, (0, max(0, n - len(x))))[:n]
def at(out, x, sec, vol=1.0):
    i = int(sec * SR); m = min(len(x), len(out) - i)
    if m > 0: out[i:i + m] += x[:m] * vol
def room(x, sec, wet, tail=0.9, dark=2600):
    """a long dark echo, so shots sound big"""
    n = int(SR * sec); r = band(noise(int(SR * tail)), 90, dark) * np.exp(-T(tail) * 6.5 / tail)
    r /= np.sqrt(np.sum(r ** 2))
    x = pad(x, sec); N = 1 << int(np.ceil(np.log2(n + len(r))))
    y = np.fft.irfft(np.fft.rfft(x, N) * np.fft.rfft(r, N), N)[:n]
    return x + wet * y * (np.max(np.abs(x)) / max(1e-6, np.max(np.abs(y))))
def drive(x, k): return np.tanh(x / np.max(np.abs(x)) * k)

def save(name, x, gain=0.9, loop=False):
    x = x - np.mean(x)
    if not loop:
        f = min(len(x) // 4, int(SR * 0.06)); x[-f:] *= np.linspace(1, 0, f); x[:44] *= np.linspace(0, 1, 44)
    x = x / np.max(np.abs(x)) * gain
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32000).astype("<i2").tobytes())

# --- your guns: a heavy cutting beam, three takes so holding fire never sounds like a machine ---
for i, (hi, lo) in enumerate([(2300, 210), (2050, 190), (2600, 230)]):
    t = T(0.34)
    mod = np.sin(2 * np.pi * np.cumsum(drop(t, hi * 0.51, 90, 15)) / SR) * 5.0 * np.exp(-t * 9)
    v = np.sin(2 * np.pi * np.cumsum(drop(t, hi, lo, 17)) / SR + mod) * np.exp(-t * 9)
    v2 = sweep(drop(t, hi * 1.006, lo * 0.99, 17)) * np.exp(-t * 11)
    grit = band(noise(len(t)), 1800, 9000) * np.exp(-t * 32)
    save("sp_laser%d" % (i + 1), room(drive(v + 0.6 * v2 + 1.3 * punch(t) + 0.8 * grit, 1.7), 0.75, 0.32))

# --- their guns, one voice for each race ---
t = T(0.26)                                   # pirates: a cheap raspy pulse
v = np.sign(sweep(drop(t, 1300, 240, 16))) * np.exp(-t * 14)
save("sp_gun_sol", room(band(v, 120, 5200) + 0.8 * punch(t, 140, 50), 0.6, 0.3))
t = T(0.30)                                   # Union: a clean double pulse
v = sweep(drop(t, 3100, 620, 22)) * np.exp(-t * 17); o = np.zeros(int(SR * 0.42)); at(o, v + 0.7 * punch(t, 160, 55), 0); at(o, v, 0.085, 0.8)
save("sp_gun_terran", room(o, 0.75, 0.3))
t = T(0.5)                                    # Aethel: struck glass over a falling fifth
v = sum(a * np.sin(2 * np.pi * f * t * (1 - 0.05 * t)) * np.exp(-t * k) for f, a, k in [(1318, 1, 8), (1976, .8, 9), (2794, .5, 12), (4430, .35, 18)])
save("sp_gun_aethel", room(v + 0.9 * punch(t, 200, 60) + 0.5 * band(noise(len(t)), 5000, 12000) * np.exp(-t * 40), 0.95, 0.4))
t = T(0.4)                                    # Oort: a soft watery warble
v = np.sin(2 * np.pi * np.cumsum(drop(t, 900, 330, 7) + 90 * np.sin(2 * np.pi * 24 * t)) / SR) * np.exp(-t * 8)
save("sp_gun_oort", room(v + 0.6 * punch(t, 120, 48), 0.8, 0.4))
o = np.zeros(int(SR * 0.5))                   # Krellid: a rattle of stingers
for k in range(6):
    t = T(0.09); f = 1900 + 260 * (k % 3)
    at(o, sweep(drop(t, f, 420, 38)) * np.exp(-t * 42) + 0.9 * band(noise(len(t)), 2200, 8000) * np.exp(-t * 70), 0.034 * k, 1 - 0.09 * k)
at(o, punch(T(0.25), 150, 55), 0, 0.8)
save("sp_gun_krellid", room(o, 0.7, 0.28))
t = T(0.45)                                   # Sylvari: a wet organic thoomp
v = sweep(80 + 340 * np.exp(-((t - 0.05) / 0.045) ** 2)) * np.exp(-t * 10)
save("sp_gun_sylvari", room(v + 0.55 * band(noise(len(t)), 250, 1100) * np.exp(-t * 14) * (1 + 0.8 * np.sin(2 * np.pi * 31 * t)), 0.8, 0.4))
t = T(0.6)                                    # Vaurak: a mass driver, a huge steel slam
ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * k) for f, k in [(187, 9), (311, 12), (523, 17), (871, 24)])
save("sp_gun_vaurak", room(drive(2.2 * punch(t, 230, 34, 20, 7) + 0.6 * ring + 1.3 * band(noise(len(t)), 300, 6500) * np.exp(-t * 26), 2.4), 1.1, 0.4))
t = T(0.45)                                   # Pyre: a gout of plasma
v = band(noise(len(t)), 160, 2400) * np.exp(-t * 8) * (1 + 0.6 * np.sin(2 * np.pi * 47 * t))
save("sp_gun_pyre", room(drive(v / np.max(np.abs(v)) + 0.9 * sweep(drop(t, 520, 70, 9)) * np.exp(-t * 7), 1.8), 0.8, 0.3))

# --- missiles ---
t = T(1.3)
rush = band(noise(len(t)), 140, 3200); rush /= np.max(np.abs(rush))
v = rush * np.minimum(1, t / 0.05) * np.exp(-t * 2.6) + 0.5 * sweep(70 + 160 * np.minimum(1, t / 0.5)) * np.exp(-t * 3)
at(v, punch(T(0.3), 260, 60, 30, 14), 0, 1.1)
save("sp_missile_go", room(drive(v, 1.6), 1.6, 0.25))
o = np.zeros(int(SR * 0.42))                  # missile coming at you: a two-note warning
for k, f in enumerate([1175, 880, 1175, 880]):
    t = T(0.09); at(o, (np.sin(2 * np.pi * f * t) + 0.3 * np.sin(6 * np.pi * f * t)) * np.minimum(1, t / 0.004) * np.minimum(1, (0.09 - t) / 0.01), 0.1 * k)
save("sp_missile_warn", o)

# --- what a hit sounds like ---
for i, b in enumerate([1.0, 1.14]):           # shields: an electric bell that shivers
    t = T(0.55)
    v = sum(np.sin(2 * np.pi * f * b * t + 2.2 * np.sin(2 * np.pi * 53 * t)) * np.exp(-t * k) for f, k in [(420, 7), (633, 9), (1131, 12), (1690, 16)])
    save("sp_shield%d" % (i + 1), room(v + 1.6 * band(noise(len(t)), 3000, 11000) * np.exp(-t * 22) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 88 * t))) + punch(t, 140, 60), 0.9, 0.35))
for i, b in enumerate([1.0, 0.86, 1.19]):     # bare hull: a crunch, then the plates ring
    t = T(0.6)
    ring = sum(np.sin(2 * np.pi * f * b * t + p) * np.exp(-t * k) for f, k, p in [(143, 6, 0), (229, 8, 1), (397, 10, 2), (642, 14, 0), (1013, 20, 1)])
    save("sp_hull%d" % (i + 1), room(drive(1.6 * punch(t, 190, 40) + 0.55 * ring + 1.8 * band(noise(len(t)), 200, 5200) * np.exp(-t * 20), 2.2), 1.0, 0.35))

# --- blasts ---
def blast(sec, low, k, bright):
    t = T(sec); n = noise(len(t))
    body = band(n, 25, 420) * np.exp(-t * k); fire = band(n, 300, bright) * np.exp(-t * k * 2.3)
    crack = band(noise(len(t)), 1500, 12000) * np.exp(-t * 60)
    m = lambda x: x / np.max(np.abs(x))
    return drive(1.2 * m(body) + 0.7 * m(fire) + 0.6 * m(crack) + 1.3 * punch(t, low * 4, low, 14, k), 2.4)
for i, (lo, br) in enumerate([(38, 3600), (44, 4800)]):
    save("sp_boom%d" % (i + 1), room(blast(0.9, lo, 5.5, br), 1.4, 0.35))
o = np.zeros(int(SR * 3.4))                   # a ship dies: three blasts, the big one last, then a long rumble
at(o, blast(0.8, 46, 7, 5200), 0, 0.6); at(o, blast(0.8, 52, 8, 4200), 0.24, 0.55); at(o, blast(2.6, 30, 2.1, 4200), 0.52, 1.0)
for k in range(12):
    t = T(0.12); at(o, band(noise(len(t)), 900, 5000) * np.exp(-t * 45), 0.9 + rng.uniform(0, 1.6), 0.35)
save("sp_kill", room(o, 3.6, 0.3, 1.8, 1500))
t = T(1.6)                                    # reactor down: everything winds down to nothing
v = sum(sweep(drop(t, f, f * 0.12, 2.2)) / (j + 1) for j, f in enumerate([220, 331, 662])) * np.exp(-t * 1.6)
at(v, blast(0.8, 40, 6, 3600), 0, 1.4)
save("sp_powerdown", room(v, 2.0, 0.3))

# --- ship systems ---
t = T(0.6); env = np.sin(np.pi * np.minimum(1, t / 0.6)) ** 0.7
save("sp_shield_up", room(env * (sweep(180 + 520 * (t / 0.6) ** 2) + 0.6 * sweep(271 + 780 * (t / 0.6) ** 2)) + 0.3 * env * band(noise(len(t)), 2500, 9000), 0.9, 0.35))
save("sp_shield_down", room(env * (sweep(700 - 520 * (t / 0.6) ** 0.5) + 0.6 * sweep(1050 - 780 * (t / 0.6) ** 0.5)), 0.9, 0.35))
t = T(0.34); save("sp_guns_hot", room(sweep(240 + 900 * (t / 0.34) ** 3) * np.minimum(1, t / 0.03) * np.exp(-((t - 0.3) / 0.2) ** 2) + 0.7 * pad(np.zeros(1), 0.34), 0.55, 0.3))
t = T(1.5)                                    # an afterburner lights
v = band(noise(len(t)), 60, 1500); v /= np.max(np.abs(v))
save("sp_burner", room(drive(v * np.minimum(1, t / 0.12) * np.exp(-t * 1.9) + 0.8 * sweep(48 + 40 * np.exp(-t * 2)) * np.exp(-t * 2), 2.2), 1.7, 0.2))
t = T(1.0)                                    # a plasma flare vents
v = band(noise(len(t)), 200, 4200); v /= np.max(np.abs(v))
save("sp_flare", room(drive(v * np.exp(-((t - 0.12) / 0.16) ** 2) + v * np.exp(-t * 5) + 1.1 * sweep(drop(t, 340, 45, 5)) * np.exp(-t * 4), 2.0), 1.4, 0.3))
t = T(1.1)                                    # the warp drive lets go
save("sp_warp_go", room(sweep(90 + 2600 * (t / 1.1) ** 3) * np.minimum(1, t / 0.05) * np.exp(-t * 1.5) + 1.5 * pad(np.concatenate([np.zeros(int(SR * 0.7)), punch(T(0.4), 260, 30, 12, 6)]), 1.1), 1.9, 0.5, 1.4))

# --- loops: noise built from whole cycles, so the ends meet exactly ---
def loopnoise(sec, shape):
    n = int(SR * sec); f = np.fft.rfftfreq(n, 1 / SR)
    x = np.fft.irfft(shape(f) * np.exp(2j * np.pi * rng.uniform(0, 1, len(f))), n); return x / np.max(np.abs(x))
t = T(2.0)                                    # your engines: a deep roar (the game turns it up with the throttle)
roar = loopnoise(2.0, lambda f: (f > 28) / (1 + (f / 150) ** 2.2))
hum = np.sin(2 * np.pi * 55 * t) + 0.6 * np.sin(2 * np.pi * 82.5 * t) + 0.35 * np.sin(2 * np.pi * 110 * t + np.sin(2 * np.pi * 3 * t))
hiss = loopnoise(2.0, lambda f: (f > 600) * (f < 5000) / (1 + f / 900))
save("sp_engine_loop", np.tanh(1.3 * (roar + 0.35 * hum + 0.22 * hiss)), 0.8, True)
save("sp_warp_loop", 0.6 * np.sin(2 * np.pi * 110 * t + 3 * np.sin(2 * np.pi * 8 * t)) + 0.4 * np.sin(2 * np.pi * 165 * t) + 0.3 * np.sin(2 * np.pi * 330 * t) * (1 + np.sin(2 * np.pi * 12 * t)), 0.7, True)
