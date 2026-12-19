"""Assemble the ~5-minute gameplay preview from recorded clips: title cards between sections,
the game's own music and sound in each clip, the title music under silent clips and cards."""
import os, subprocess

P = "/tmp/claude-0/s/357505987960/scratchpad/prev2"     # recorded clips (.avi, from tools/video/preview_clips.txt)
R = "/home/user/sw-prev"
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FONT2 = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
MUSIC = R + "/docs/music-sample-title.wav"
D = R + "/docs/"

# (title, subtitle) then clips [(file, start, duration)]
SECTIONS = [
    (("PROJECT STARWARD", "a space science adventure  ·  DNEP Education"), []),
    (("The stars are going out", "the story begins"), [(P + "/c01_intro.avi", 0, 18)]),
    (("Commission your crew", "six peoples, five officers, one captain"), [(P + "/c02_create.avi", 0, 10)]),
    (("Earth Orbital Spaceport", "walk the deck, run with Shift"), [(P + "/c03_deck.avi", 0, 6)]),
    (("The hangar", "the survey scout and the Vanguard, built from their blueprints"), [(P + "/c04a_hangar.avi", 0, 10), (P + "/c04b_lander.avi", 0, 6), (P + "/c04c_rover.avi", 0, 6), (P + "/c04d_vanguard.avi", 0, 8)]),
    (("The depot", "refine what you mined, learn what it is"), [(D + "depot-refinery-workshop.mp4", 0, 16)]),
    (("Fly the Sol system", "real orbits: Mars pulls you in"), [(P + "/c06_flight.avi", 0, 8), (D + "gravity-mars-flyby.mp4", 0, 12)]),
    (("Into orbit", "burn at the right moment, free of charge"), [(D + "orbit-insertion-mars.mp4", 0, 10)]),
    (("Land", "plan the entry, fly the descent"), [(D + "landing-mars.mp4", 0, 20), (P + "/c07b_surf.avi", 30, 8)]),
    (("Mine and drive", "drill, scan and haul samples"), [(D + "mining-drill-moon.mp4", 0, 11), (P + "/c08b_rover.avi", 1, 12)]),
    (("Launch", "from the surface back to orbit"), [(D + "launch-to-orbit-mars.mp4", 0, 14)]),
    (("The star map", "FTL jumps to new stars"), [(P + "/c09_starmap.avi", 0, 9)]),
    (("First contact", "learn their language, word by word"), [(P + "/c10_talk.avi", 0, 14)]),
    (("Space combat", "a = F ÷ m: every upgrade is felt"), [(P + "/c11_fight.avi", 3, 12), (D + "chase-compare.mp4", 0, 10)]),
    (("Boarding", "pixel-art crews, tactical close fights"), [(D + "hd2d-boarding.mp4", 0, 16), (D + "hd2d-close-combat.mp4", 0, 12)]),
    (("Comms and quests", "messages, jobs and surprises on the way"), [(D + "ships-comms-console.mp4", 0, 10), (P + "/c13b_event.avi", 0, 6)]),
    (("History of the stars", "artefacts tell what happened here"), [(P + "/c14_hist.avi", 0, 6)]),
    (("Endings", "five ways it can end"), [(P + "/c15_ending.avi", 0, 10)]),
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
