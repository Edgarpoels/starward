"""Cut the clips listed in gameplay_6min_clips.txt into one 6-minute 1280x720 30 fps gameplay video.
  python3 tools/video/assemble_gameplay_6min.py CLIPDIR OUT.mp4 SHEET.jpg
Clip list format: name|frames|game flags, each recorded with Godot's --write-movie at 1280x720, 30 fps
and saved as CLIPDIR/<name>.mp4. Recorded from 68fec09 with three recording-only edits, never committed: comms demos do not trigger random events,
and for meet/meet2 the field guide opens at 9 s with the rover parked 6 m from the creature.
Clips keep the game's own sound; cards use the title music."""
import os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

CLIPS, OUT, SHEET = sys.argv[1:4]
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MUSIC = os.path.join(ROOT, "docs/music-sample-title.wav")
WORK = os.path.join(CLIPS, "parts6")
os.makedirs(WORK, exist_ok=True)
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
CARD_S = 1.6
# boarding demos run outside Main, so the strip behind their buttons is bare white: paint it dark
WHITE = ("split[a][b];[b]crop=1280:106:0:564,colorkey=0xFFFFFF:0.12:0.0[k];color=c=0x0a0d12:s=1280x106:r=30[bg];"
         "[bg][k]overlay=shortest=1[band];[a][band]overlay=0:564,")

# (section title, subtitle, [(clip, start s, length s, caption)])
SECTIONS = [
    ("", "", [("title", 0.5, 4, "")]),
    ("The story", "the stars are going out", [
        ("intro", 1.5, 3.8, ""), ("intro", 9, 3.8, ""), ("intro", 16.5, 3.8, ""), ("intro", 24, 3.8, ""), ("intro", 30.5, 3.8, "")]),
    ("Your crew", "a captain and five officers, from six peoples", [("create", 0, 9.5, "The 3D crew room")]),
    ("The station", "walk the ring and open the doors", [
        ("station", 0, 10, "The round station"), ("station", 29, 5, "The ship yard"),
        ("hangship", 0, 6, "Fit better parts in the hangar"), ("hangrover", 0, 4, "The rover bay"),
        ("recruit", 2, 6.5, "Hire your squad"), ("depot", 1, 5, "Trade depot: mineral cards"),
        ("depot", 8, 6, "Refine ore into elements"), ("depot", 18.5, 4, "Craft parts in the workshop"),
        ("prices", 0, 3, "Prices differ by star")]),
    ("Comms and colonies", "messages, quests and new worlds", [
        ("comms", 1, 4, "Inbox"), ("comms", 8, 3, "Quests"), ("colony", 2, 5, "Found a colony"),
        ("colmap", 4, 4, "Spheres of influence")]),
    ("Space flight", "real orbits, real gravity, FTL between stars", [
        ("flight", 0, 7, "Flying in the Sol system"), ("flyby", 1, 6, "Gravity bends your path past Mars"),
        ("starmap", 1, 7, "FTL jumps to nearby stars"), ("races", 4, 4, "What each people thinks of you"),
        ("event", 0.5, 4, "Things go wrong on the way")]),
    ("Orbit and landing", "scan, plan the entry, fly it down", [
        ("surfmars", 0, 7, "Scan the planet from orbit"), ("biomes", 5, 5, "Biome map of an alien world"),
        ("crash", 3, 6.5, "Plan the entry"), ("crash", 10, 7, "Too fast: a crash, and why"),
        ("crash", 17.5, 5, "Try again"), ("crash", 35.4, 7, "A soft landing")]),
    ("On the surface", "drive, drill, and find what lives there", [
        ("rover", 1, 8, "Driving on Mars"), ("mine", 1, 8, "Drilling on the Moon"),
        ("tricks", 1, 9, "Io: sulfur plumes and quakes"), ("forest", 1, 5, "An alien forest"),
        ("meet", 3.8, 3.5, "A thornback, warning you off"), ("meet2", 3.6, 2.3, "A shaggy tuskback"),
        ("guide", 3.8, 4, "The food web, from energy"), ("launch", 0, 4.3, "Lift off"), ("launch", 9.8, 4.2, "Dock with the ship")]),
    ("First contact", "find the pattern to be understood", [("talk", 1, 10, "A Krellid ship hails you")]),
    ("Ruins", "someone was here before us", [
        ("ruin", 3, 6, "A Forebear ruin"), ("ruin", 14, 10, "The light lock: aim the beam"), ("ruin", 27, 5, "Deeper in"),
        ("ruinfed", 5, 5, "A Federation ruin"), ("ruinfed", 19, 6, "The lost archive")]),
    ("Space combat", "each enemy fights its own way", [
        ("fight", 2, 12, "Twin engines, lasers and shields: Krellid"), ("fight", 24, 4, "Cripple her, then board"),
        ("fight2", 6, 10, "Pyre: she rams"), ("fight3", 4, 9, "Aethel: she blinks away")]),
    ("Boarding", "your squad fights through their ship", [
        ("fight3", 18, 8, "Boarding pods away"), ("board", 10, 10, "Attack: room by room"), ("defend", 17.5, 2, "Defend your own ship")]),
    ("The wider war", "history, the Kindling and the endings", [
        ("hist", 0.5, 6, "The history: the Clan Wars"), ("kindling", 1, 6, "The Kindling at the Core"),
        ("ending", 3, 9, "One of the endings: the Coalition")]),
    ("On a phone or tablet", "the same game, with touch controls", [("touch", 1, 6, "Battle practice with touch controls")]),
]
END = ("Project Starward", "Made by DNEP Education", 3.0)


def esc(t):
    return t.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\u2019").replace(",", "\\,")


def run(args):
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-filter_threads", "1"] + args, check=True)


ENC = ["-c:v", "libx264", "-preset", "veryfast", "-crf", "15", "-pix_fmt", "yuv420p", "-r", "30", "-threads", "1",
       "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2"]


def card(out, title, sub, d):
    vf = ("drawtext=fontfile=%s:text='%s':x=(w-text_w)/2:y=h/2-46:fontsize=54:fontcolor=white,"
          "drawtext=fontfile=%s:text='%s':x=(w-text_w)/2:y=h/2+26:fontsize=26:fontcolor=0xd0d6de,"
          "fade=t=in:d=0.25,fade=t=out:st=%.2f:d=0.25") % (BOLD, esc(title), FONT, esc(sub), d - 0.25)
    run(["-f", "lavfi", "-i", "color=c=0x0a0d12:s=1280x720:r=30", "-i", MUSIC, "-vf", vf,
         "-af", "volume=0.35,afade=t=in:d=0.2,afade=t=out:st=%.2f:d=0.4" % (d - 0.4), "-t", "%.3f" % d] + ENC + [out])


def clip(out, name, st, d, cap):
    vf = (WHITE if name in ("board", "defend") else "") + "scale=1280:720,fps=30"
    if cap:
        a = "if(lt(t\\,0.3)\\,t/0.3\\,if(lt(t\\,2.6)\\,1\\,max(0\\,1-(t-2.6)/0.4)))"
        vf += (",drawtext=fontfile=%s:text='%s':x=(w-text_w)/2:y=596:fontsize=28:fontcolor=white:box=1:"
               "boxcolor=0x0a0d12@0.88:boxborderw=14:alpha='%s'") % (BOLD, esc(cap), a)
    vf += ",fade=t=in:d=0.15,fade=t=out:st=%.2f:d=0.15" % (d - 0.15)
    fades = "afade=t=in:d=0.2,afade=t=out:st=%.2f:d=0.25" % (d - 0.25)
    src = ["-ss", "%.2f" % st, "-i", os.path.join(CLIPS, name + ".mp4")]
    if name == "defend":  # this demo is almost silent
        run(src + ["-i", MUSIC, "-filter_complex", "[0:v]%s[v];[1:a]volume=0.3[m];[0:a][m]amix=inputs=2:normalize=0,%s[a]" % (vf, fades),
                   "-map", "[v]", "-map", "[a]", "-t", "%.3f" % d] + ENC + [out])
    else:
        run(src + ["-vf", vf, "-af", fades + ",apad", "-t", "%.3f" % d] + ENC + [out])


jobs, parts, stills, total = [], [], [], 0.0
for i, (title, sub, cuts) in enumerate(SECTIONS):
    if title:
        parts.append("%s/%02d_card.mkv" % (WORK, i))
        jobs.append((card, parts[-1], title, sub, CARD_S))
        total += CARD_S
    for k, (name, st, d, cap) in enumerate(cuts):
        parts.append("%s/%02d_%d.mkv" % (WORK, i, k))
        jobs.append((clip, parts[-1], name, st, d, cap))
        stills.append((total + min(d / 2, 2.2), total + d - 0.4))
        total += d
parts.append(WORK + "/zz_end.mkv")
jobs.append((card, parts[-1]) + END)
total += END[2]
print("planned %.1f s" % total, flush=True)
with ThreadPoolExecutor(4) as ex:
    list(ex.map(lambda j: j[0](*j[1:]), jobs))
with open(WORK + "/concat.txt", "w") as fh:
    fh.writelines("file '%s'\n" % p for p in parts)
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", WORK + "/concat.txt",
     "-af", "loudnorm=I=-18:TP=-1.5:LRA=11", "-c:v", "libx264", "-preset", "medium", "-crf", "27", "-pix_fmt", "yuv420p", "-r", "30",
     "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-movflags", "+faststart", OUT], check=True)


# contact sheet: two frames per cut (while the caption shows, and just before the cut)
def grab(j):
    f = "%s/still_%03d.png" % (WORK, j[0])
    run(["-ss", "%.2f" % j[1], "-i", OUT, "-frames:v", "1", "-vf", "scale=320:180", f])
    return f
times = [t for s in stills for t in s]
with ThreadPoolExecutor(4) as ex:
    fs = list(ex.map(grab, enumerate(times)))
cols = 8
layout = "|".join("%d_%d" % (j % cols * 320, j // cols * 180) for j in range(len(fs)))
run([x for f in fs for x in ("-i", f)] + ["-filter_complex", "xstack=inputs=%d:layout=%s:fill=black" % (len(fs), layout),
     "-frames:v", "1", "-q:v", "3", SHEET])
print(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration,size", "-of", "csv=p=0", OUT],
                     capture_output=True, text=True).stdout.strip())
