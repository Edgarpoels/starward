"""Footstep sounds for walks (18 Dec): a short soft click (heel on a metal deck) plus a
low thump, two variants for left and right. No downloads.
Run from the project folder:  python tools/audio/make_steps.py"""
import math, random, struct, wave

SR = 44100

def make(path, seed, pitch):
    r = random.Random(seed)
    n = int(SR * 0.11)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        env_click = math.exp(-t * 90)          # heel strike: short filtered noise
        env_thump = math.exp(-t * 38)          # body of the step: a low thump
        lp += (r.uniform(-1, 1) - lp) * 0.25   # soften the noise
        v = 0.55 * lp * env_click + 0.5 * math.sin(2 * math.pi * pitch * t) * env_thump \
            + 0.12 * math.sin(2 * math.pi * pitch * 2.7 * t) * env_click
        out.append(max(-1.0, min(1.0, v * 0.9)))
    w = wave.open(path, "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes(b"".join(struct.pack("<h", int(x * 32000)) for x in out))
    w.close()

make("assets/audio/sfx/step.wav", 3, 95.0)
make("assets/audio/sfx/step2.wav", 8, 105.0)
