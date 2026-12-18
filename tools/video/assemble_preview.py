"""Assemble the ~5-minute gameplay preview from recorded clips: title cards between sections,
the game's own music and sound in each clip, the title music under silent clips and cards."""
import os, subprocess

P = "/tmp/claude-0/s/094133689898/scratchpad/prev"
R = "/home/user/starward"
S = "/tmp/claude-0/s/094133689898/scratchpad"
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FONT2 = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
MUSIC = R + "/docs/music-sample-title.wav"

# (title, subtitle) then clips [(file, start, duration)]
SECTIONS = [
    (("PROJECT STARWARD", "a space science adventure  ·  DNEP Education"), []),
    (("The stars are going out", "the story begins"), [(P + "/c01_intro.mp4", 0, 21)]),
    (("Commission your crew", "six peoples, five officers, one captain"), [(P + "/c02_create.mp4", 0, 10.4)]),
    (("Earth Orbital Spaceport", "walk the deck, run with Shift"), [(P + "/c03_deck.mp4", 0.5, 13)]),
    (("The hangar", "every upgrade fitted on the model"), [(R + "/docs/hangar-ship.mp4", 0, 8), (R + "/docs/hangar-lander.mp4", 0, 6), (R + "/docs/hangar-rover.mp4", 0, 6)]),
    (("Operations and trade", "contracts, cargo and prices"), [(P + "/c05_ops.mp4", 1, 5), (P + "/c05b_trade.mp4", 1, 5)]),
    (("Fly the Sol system", "real orbits, real push"), [(P + "/c06_flight.mp4", 0, 12)]),
    (("Orbit, scan and land", "survey from orbit, plan the entry, fly the descent"), [(P + "/c07_surf.mp4", 0, 9), (P + "/c07_surf.mp4", 22, 16)]),
    (("Drive and mine", "the rover on Mars, dust and weather"), [(P + "/c08_rover.mp4", 1, 20)]),
    (("The star map", "FTL jumps to new stars"), [(P + "/c09_starmap.mp4", 0, 11)]),
    (("First contact", "learn their language, word by word"), [(P + "/c10_talk.mp4", 0, 18)]),
    (("Space combat", "a = F ÷ m: every upgrade is felt"), [(P + "/c11_fight.mp4", 3, 20), (R + "/docs/handling-compare.mp4", 2, 8)]),
    (("Boarding", "pods, teleports and tactical close fights"), [(P + "/c12_board.mp4", 0, 16), (R + "/docs/teleport.mp4", 0, 5), (S + "/tac.mp4", 4, 7), (S + "/kc2.mp4", 9.6, 4.5)]),
    (("Comms, events and quests", "messages, jobs and surprises on arrival"), [(P + "/c13_comms.mp4", 0, 5), (P + "/c13b_event.mp4", 0, 8)]),
    (("History of the stars", "artefacts tell what happened here"), [(P + "/c14_hist.mp4", 0, 8)]),
    (("Endings", "five ways it can end"), [(P + "/c15_ending.mp4", 0, 12)]),
    (("PROJECT STARWARD", "made by DNEP Education  ·  built in Godot"), []),
]
CARD_S = 2.2
OPEN_S = 3.5

def has_audio(f):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a", "-show_entries", "stream=codec_name", "-of", "csv=p=0", f], capture_output=True, text=True).stdout
    return out.strip() != ""

def esc(t):
    return t.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\u2019")

parts = []
music_at = 0.0
def music_bed(dur):
    global music_at
    a = music_at % 55.0
    music_at += dur
    return ["-ss", "%.2f" % a, "-t", "%.2f" % dur, "-i", MUSIC]

def card(i, title, sub, dur):
    out = "%s/p%02d_card.mp4" % (P, i)
    vf = ("drawtext=fontfile=%s:text='%s':x=(w-text_w)/2:y=h/2-46:fontsize=54:fontcolor=0xffd966,"
          "drawtext=fontfile=%s:text='%s':x=(w-text_w)/2:y=h/2+26:fontsize=26:fontcolor=0xd8e4ee,"
          "fade=t=in:st=0:d=0.4,fade=t=out:st=%.2f:d=0.4") % (FONT, esc(title), FONT2, esc(sub), dur - 0.4)
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", "color=c=0x05070c:s=1280x720:r=30:d=%.2f" % dur] + music_bed(dur) + [
        "-vf", vf, "-af", "volume=0.6,afade=t=in:d=0.3,afade=t=out:st=%.2f:d=0.4,aresample=48000" % (dur - 0.4),
        "-ac", "2", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-r", "30", "-c:a", "aac", "-b:a", "160k", "-shortest", out]
    subprocess.run(cmd, check=True)
    return out

def clip(i, k, f, st, dur):
    out = "%s/p%02d_%d.mp4" % (P, i, k)
    vf = "scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2,fps=30,fade=t=in:st=0:d=0.25,fade=t=out:st=%.2f:d=0.25" % (dur - 0.25)
    if has_audio(f):
        cmd = ["ffmpeg", "-y", "-loglevel", "error", "-ss", "%.2f" % st, "-t", "%.2f" % dur, "-i", f, "-vf", vf,
               "-af", "aresample=48000,afade=t=in:d=0.2,afade=t=out:st=%.2f:d=0.3" % (dur - 0.3), "-ac", "2"]
    else:
        cmd = ["ffmpeg", "-y", "-loglevel", "error", "-ss", "%.2f" % st, "-t", "%.2f" % dur, "-i", f] + music_bed(dur) + [
               "-map", "0:v", "-map", "1:a", "-vf", vf, "-af", "volume=0.55,aresample=48000,afade=t=in:d=0.3,afade=t=out:st=%.2f:d=0.4" % (dur - 0.4), "-ac", "2"]
    cmd += ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-r", "30", "-c:a", "aac", "-b:a", "160k", "-shortest", out]
    subprocess.run(cmd, check=True)
    return out

for i, ((title, sub), clips) in enumerate(SECTIONS):
    parts.append(card(i, title, sub, OPEN_S if i in (0, len(SECTIONS) - 1) else CARD_S))
    for k, (f, st, dur) in enumerate(clips):
        parts.append(clip(i, k, f, st, dur))

with open(P + "/concat.txt", "w") as fh:
    for p in parts:
        fh.write("file '%s'\n" % p)
out = R + "/docs/gameplay-preview.mp4"
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", P + "/concat.txt",
                "-c:v", "libx264", "-preset", "medium", "-crf", "24", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", out], check=True)
d = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", out], capture_output=True, text=True).stdout.strip()
print("preview", out, d, "s", os.path.getsize(out) // 1024, "KB")
