"""Join the montage clips recorded by tools/record_montage.sh into one 1280x720 30 fps H.264 video,
with a short title card (white on dark) before each section, and a contact sheet with one frame per section.
  python3 tools/video/assemble_montage.py CLIPDIR OUT.mp4 SHEET.jpg
Each clip keeps the game's own sound; cards are silent."""
import os, subprocess, sys

CLIPS, OUT, SHEET = sys.argv[1], sys.argv[2], sys.argv[3]
WORK = os.path.join(CLIPS, "parts")
os.makedirs(WORK, exist_ok=True)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FONT2 = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

# the boarding demo runs outside Main, so the strip behind its buttons is bare white: paint it dark
WHITE_FIX = ("split[a][b];[b]crop=1280:106:0:564,colorkey=0xFFFFFF:0.12:0.0[k];color=c=0x0a0d12:s=1280x106[bg];"
             "[bg][k]overlay=shortest=1[band];[a][band]overlay=0:564,")

# (title, subtitle, [(clip name, start s, duration s)], sheet frame: (clip index, seconds into that cut))
SECTIONS = [
    ("Project Starward", "gameplay, December 2026", [("title", 0.5, 5.0)], (0, 3.0)),
    ("The story", "the stars are going out", [("intro", 2.5, 4.6), ("intro", 10.5, 4.4), ("intro", 18.0, 4.4), ("intro", 25.5, 4.4), ("intro", 32.5, 5.0)], (2, 3.0)),
    ("Commission your crew", "a captain and five officers, from six peoples", [("create", 0.0, 10.4)], (0, 8.0)),
    ("The station", "walk the ring and open the doors", [("station", 0.0, 12.0), ("hangar", 0.5, 6.0), ("station", 38.5, 6.5), ("station", 48.5, 6.5), ("station", 68.0, 7.0)], (0, 6.0)),
    ("Space flight in Sol", "real orbits, real gravity", [("flight", 0.0, 11.0)], (0, 4.0)),
    ("The star map", "FTL jumps to the nearest stars", [("starmap", 0.0, 10.5)], (0, 5.0)),
    ("Space combat", "lasers, missiles and shields", [("practice", 2.0, 20.0)], (0, 16.0)),
    ("Orbit, scan and land", "survey from orbit, plan the entry, fly the descent", [("surf", 0.0, 5.0), ("surf", 7.0, 5.0), ("surf", 19.5, 24.0)], (2, 12.0)),
    ("Rover and mining", "drive out, scan and drill on Mars", [("rover", 0.0, 13.0)], (0, 3.0)),
    ("Ruins", "the Forebears left more than rubble", [("ruin", 4.0, 21.0)], (0, 14.0)),
    ("Boarding", "a squad fights through their ship", [("board", 2.5, 19.0, WHITE_FIX)], (0, 10.0)),
    ("The ending", "one of five ways it can end", [("ending", 3.0, 10.0)], (0, 6.0)),
]
CARD_S = 2.2


def esc(t):
    return t.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\u2019").replace("%", "\\%")


def run(cmd):
    subprocess.run(cmd, check=True)


def src(name):
    return os.path.join(CLIPS, name + ".avi")


def card(i, title, sub):
    out = "%s/s%02d_card.mp4" % (WORK, i)
    vf = ("drawtext=fontfile=%s:text='%s':x=(w-text_w)/2:y=h/2-46:fontsize=54:fontcolor=white,"
          "drawtext=fontfile=%s:text='%s':x=(w-text_w)/2:y=h/2+26:fontsize=26:fontcolor=0xd0d6de,"
          "fade=t=in:st=0:d=0.3,fade=t=out:st=%.2f:d=0.3") % (FONT, esc(title), FONT2, esc(sub), CARD_S - 0.3)
    run(["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", "color=c=0x0a0d12:s=1280x720:r=30:d=%.2f" % CARD_S,
         "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-t", "%.2f" % CARD_S, "-vf", vf,
         "-c:v", "libx264", "-pix_fmt", "yuv420p", "-r", "30", "-c:a", "aac", "-b:a", "160k", "-shortest", out])
    return out


def clip(i, k, name, st, dur, pre=""):
    out = "%s/s%02d_%d.mp4" % (WORK, i, k)
    vf = pre + "scale=1280:720,fps=30,fade=t=in:st=0:d=0.2,fade=t=out:st=%.2f:d=0.2" % (dur - 0.2)
    af = "aresample=48000,afade=t=in:d=0.2,afade=t=out:st=%.2f:d=0.25,apad" % (dur - 0.25)
    run(["ffmpeg", "-y", "-loglevel", "error", "-ss", "%.2f" % st, "-i", src(name), "-t", "%.2f" % dur,
         "-vf", vf, "-af", af, "-ac", "2", "-c:v", "libx264", "-preset", "medium", "-crf", "22", "-pix_fmt", "yuv420p", "-r", "30",
         "-c:a", "aac", "-b:a", "160k", "-t", "%.2f" % dur, out])
    return out


parts = []
stills = []
for i, (title, sub, cuts, (si, ss)) in enumerate(SECTIONS):
    parts.append(card(i, title, sub))
    first = len(parts)
    for k, cut in enumerate(cuts):
        parts.append(clip(i, k, *cut))
    still = "%s/still_%02d.png" % (WORK, i)
    run(["ffmpeg", "-y", "-loglevel", "error", "-ss", "%.2f" % ss, "-i", parts[first + si], "-frames:v", "1",
         "-vf", "scale=426:240,drawbox=x=0:y=206:w=426:h=34:color=black@0.7:t=fill,"
         "drawtext=fontfile=%s:text='%d. %s':x=8:y=214:fontsize=17:fontcolor=white" % (FONT, i + 1, esc(title)), still])
    stills.append(still)

with open(WORK + "/concat.txt", "w") as fh:
    for p in parts:
        fh.write("file '%s'\n" % p)
run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", WORK + "/concat.txt",
     "-c:v", "libx264", "-preset", "medium", "-crf", "25", "-pix_fmt", "yuv420p", "-r", "30",
     "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", OUT])

# contact sheet: one frame per section, 4 across
ins = []
for s in stills:
    ins += ["-i", s]
cols = 4
rows = (len(stills) + cols - 1) // cols
layout = "|".join("%d_%d" % ((j % cols) * 426, (j // cols) * 240) for j in range(len(stills)))
run(["ffmpeg", "-y", "-loglevel", "error"] + ins + ["-filter_complex",
     "xstack=inputs=%d:layout=%s:fill=black" % (len(stills), layout), "-frames:v", "1", "-q:v", "3", SHEET])
d = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", OUT],
                   capture_output=True, text=True).stdout.strip()
print("montage", OUT, d, "s", os.path.getsize(OUT) // 1024, "KB;", "sheet", SHEET)
