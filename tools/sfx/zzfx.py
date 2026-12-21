# ZzFX sound generator, ported to Python for Starward.
# Original: ZzFX by Frank Force, MIT licence, https://github.com/KilledByAPixel/ZzFX
# (see THIRD_PARTY_NOTICES.md). The maths below follows ZzFX.js buildSamples() line for line,
# so a sound made in the ZzFX web designer gives the same result here.
#
#   python tools/sfx/zzfx.py <out_dir>      -> one .wav per sound in SOUNDS, plus _all.wav (preview)
#
# Each sound is the ZzFX parameter list:
#   volume, randomness, frequency, attack, sustain, release, shape, shapeCurve, slide, deltaSlide,
#   pitchJump, pitchJumpTime, repeatTime, noise, modulation, bitCrush, delay, sustainVolume, decay,
#   tremolo, filter
# shape: 0 sine, 1 triangle, 2 saw, 3 tan, 4 noise, 5 square.

import math, os, random, struct, sys, wave

SR = 22050
NAMES = ["volume", "randomness", "frequency", "attack", "sustain", "release", "shape", "shapeCurve",
         "slide", "deltaSlide", "pitchJump", "pitchJumpTime", "repeatTime", "noise", "modulation",
         "bitCrush", "delay", "sustainVolume", "decay", "tremolo", "filter"]
DEFAULTS = [1, .05, 220, 0, 0, .1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0]


def build(params, seed=1):
    p = list(DEFAULTS)
    for i, v in enumerate(params):
        if v is not None:
            p[i] = v
    (volume, randomness, frequency, attack, sustain, release, shape, shapeCurve, slide, deltaSlide,
     pitchJump, pitchJumpTime, repeatTime, noise, modulation, bitCrush, delay, sustainVolume, decay,
     tremolo, filt) = p
    rnd = random.Random(seed)
    PI2 = math.pi * 2
    sign = lambda v: -1 if v < 0 else 1
    slide *= 500 * PI2 / SR / SR
    startSlide = slide
    frequency *= (1 + randomness * 2 * rnd.random() - randomness) * PI2 / SR
    startFrequency = frequency
    modOffset = 0; repeat = 0; crush = 0; jump = 1; t = 0.0; s = 0.0; r = 1
    quality = 2
    w = PI2 * abs(filt) * 2 / SR
    cw = math.cos(w); alpha = math.sin(w) / 2 / quality
    a0 = 1 + alpha; a1 = -2 * cw / a0; a2 = (1 - alpha) / a0
    b0 = (1 + sign(filt) * cw) / 2 / a0; b1 = -(sign(filt) + cw) / a0; b2 = b0
    x2 = x1 = y2 = y1 = 0.0
    attack = attack * SR or 9
    decay *= SR; sustain *= SR; release *= SR; delay *= SR
    deltaSlide *= 500 * PI2 / SR ** 3
    modulation *= PI2 / SR
    pitchJump *= PI2 / SR
    pitchJumpTime *= SR
    repeatTime = int(repeatTime * SR)
    length = int(attack + decay + sustain + release + delay)
    b = [0.0] * max(length, 0)
    crush_n = int(bitCrush * 100)
    for i in range(length):
        crush += 1
        if crush_n == 0 or crush % crush_n == 0:
            if shape > 4:
                v = 1 if math.fmod(t / PI2, 1) < shapeCurve / 2 else -1  # JS % keeps the sign
            elif shape > 3:
                v = math.sin(t ** 3)
            elif shape > 2:
                v = max(min(math.tan(t), 1), -1)
            elif shape > 1:
                v = 1 - math.fmod(math.fmod(2 * t / PI2, 2) + 2, 2)
            elif shape > 0:
                v = 1 - 4 * abs(math.floor(t / PI2 + .5) - t / PI2)  # JS Math.round
            else:
                v = math.sin(t)
            trem = (1 - tremolo + tremolo * math.sin(PI2 * i / repeatTime)) if repeatTime else 1
            curved = v if shape > 4 else sign(v) * abs(v) ** shapeCurve
            if i < attack:
                env = i / attack
            elif i < attack + decay:
                env = 1 - ((i - attack) / decay) * (1 - sustainVolume)
            elif i < attack + decay + sustain:
                env = sustainVolume
            elif i < length - delay:
                env = (length - i - delay) / release * sustainVolume
            else:
                env = 0
            s = trem * curved * env
            if delay:
                if delay > i:
                    s = s / 2
                else:
                    k = 1 if i < length - delay else (length - i) / delay
                    s = s / 2 + k * b[int(i - delay)] / 2 / volume
            if filt:
                y = b2 * x2 + b1 * x1 + b0 * s - a2 * y2 - a1 * y1
                x2 = x1; x1 = s; y2 = y1; y1 = y
                s = y
        f = (frequency := frequency + (slide := slide + deltaSlide)) * math.cos(modulation * modOffset)
        modOffset += 1
        r = r * 48271 % 2147483647
        t += f + f * noise * (r / 2 ** 30 - 1)
        if jump:
            jump += 1
            if jump > pitchJumpTime:
                frequency += pitchJump
                startFrequency += pitchJump
                jump = 0
        if repeatTime:
            repeat += 1
            if repeat % repeatTime == 0:
                frequency = startFrequency
                slide = startSlide
                jump = jump or 1
        b[i] = s * volume
    return b


def write_wav(path, samples):
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(SR)
        wf.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x)) * 32000)) for x in samples))


# Starward sounds. None = keep the ZzFX default for that slot.
_ = None
SOUNDS = {
    # ship fights
    "zz_laser":        [.8, .05, 1100, _, .06, .18, 2, 1.6, -38, _, _, _, _, _, _, _, _, .7, .02, _, 2200],
    "zz_missile":      [.7, .05, 90, .05, .5, .4, 4, 1, 4, _, _, _, _, .9, _, _, _, .6, .1, _, -400],
    "zz_explosion":    [1, .1, 60, .01, .25, .9, 4, 1, -2, _, _, _, _, 1.6, _, .3, _, .5, .15, _, _],
    "zz_shield_hit":   [.7, .05, 320, _, .05, .35, 1, 2, -4, _, 220, .04, _, .2, 14, _, .08, .7, .03, _, _],
    "zz_salvo":        [.6, .05, 700, _, .02, .08, 5, .5, -30, _, _, _, .06, _, _, _, _, .8, .01, .1, _],
    "zz_blink":        [.6, 0, 300, .02, .08, .25, 0, 1, 40, 120, 500, .05, _, _, 6, _, .05, .8, .04, _, _],
    "zz_ram_burst":    [1, .1, 45, .005, .1, 1.1, 4, 1, -1, _, _, _, _, 2, _, .6, .1, .6, .1, _, -900],
    "zz_ember_drone":  [.4, .1, 520, .01, .15, .1, 5, .3, _, _, _, _, .05, .3, 30, _, _, .8, .02, .4, _],
    "zz_spore_mine":   [.6, .05, 160, .03, .1, .4, 1, 1, -6, _, _, _, _, .6, 8, _, .1, .6, .05, _, 900],
    "zz_decoy":        [.5, 0, 900, _, .3, .2, 0, 1, _, _, -300, .1, .2, _, 20, _, _, .8, .02, .3, _],
    # boarding
    "zz_keycard":      [.6, 0, 660, _, .04, .12, 1, 1, _, _, 330, .05, _, _, _, _, _, .9, .02, _, _],
    "zz_card_denied":  [.6, 0, 180, _, .12, .06, 5, .5, _, _, -40, .07, _, _, _, _, _, .9, .01, _, _],
    "zz_code_beep":    [.5, 0, 1200, _, .03, .03, 0, 1, _, _, _, _, _, _, _, _, _, 1, _, _, _],
    "zz_cutting":      [.6, .05, 400, .1, 1.4, .3, 4, 1, _, _, _, _, .03, .8, _, .05, _, .7, .05, .5, 3000],
    "zz_bulkhead":     [1, .05, 70, .01, .15, .5, 2, 2, -3, _, _, _, _, .3, _, .2, _, .6, .05, _, -700],
    "zz_alarm":        [.5, 0, 520, .02, 1.2, .1, 5, .4, _, _, -200, .25, .5, _, _, _, _, .8, _, _, _],
    "zz_pod_launch":   [.8, .05, 120, .05, .6, .5, 4, 1, 12, _, _, _, _, .7, _, _, .1, .6, .1, _, -1500],
    "zz_vent_flare":   [.7, .1, 80, .1, .4, .6, 4, 1, 3, _, _, _, _, 1.2, _, .1, _, .5, .2, .3, 2500],
    "zz_crawl":        [.4, .2, 200, .01, .05, .1, 4, 1, _, _, _, _, .25, .5, _, .1, _, .5, .02, .6, 1200],
    # interface
    "zz_reward":       [.6, 0, 520, .01, .1, .3, 1, 1, _, _, 260, .08, .18, _, _, _, .06, .8, .04, _, _],
}


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    allbuf = []
    for name, params in SOUNDS.items():
        b = build(params)
        peak = max(abs(x) for x in b) or 1
        b = [x * .8 / peak for x in b]   # same loudness for every sound, no clipping
        write_wav(os.path.join(out, name + ".wav"), b)
        allbuf += b + [0.0] * int(.45 * SR)
        print(name, round(len(b) / SR, 2), "s")
    write_wav(os.path.join(out, "_all.wav"), allbuf)
