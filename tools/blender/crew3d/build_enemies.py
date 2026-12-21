"""Build the enemy boarding outfits from the round-8 Gemini sheets (one picture per race and role,
front / side / back side by side), cut first by prep_sheet.py.

    # 1. cut every sheet (untrusted pictures: run with -I, each in its own folder)
    for f in ENEMY-R8-*.jpg; do n=${f#ENEMY-R8-}; /opt/bl/bin/python -I tools/blender/crew3d/prep_sheet.py \
        --sheet "$f" --out prep/${n%.jpg}; done
    # 2. build them all
    /opt/bl/bin/python -I tools/blender/crew3d/build_enemies.py --prep prep [--jobs 4] [--checks DIR]

prep/<RACE>-<ROLE>/ (front.png, side.png, back.png) becomes assets/models/enemy/:
  <race>.glb          the race's rank and file (WARRIOR; TROOPER for human and pyre; RAIDER for scavenger),
                      what Fig3D.enemy_path loads for every boarder of that race
  captain_<race>.glb  the CAPTAIN sheet, what Fig3D.enemy_path loads for the enemy captain
  <race>_<role>.glb   every other role (heavy, scout, ...), for the game to pick when it knows the role
No file is a copy of another, so the defaults cost nothing extra.

Enemies are seen small on a phone, so they are lighter than the crew: 512 px texture and 9,000
triangles (crew: 1024 px, 12,000), and no clips of their own (--no-clips, 0.46 MB instead of 0.96):
Fighter3D borrows the mannequin's clips and carries the hips' moves over as offsets from each
skeleton's own rest, which is exactly what the exported clips hold (checked bone by bone, within
1 cm). Vaurak keep their own clips, because the tail's sway is baked into them, and get the tail
(tail.py), found between armoured legs (--tail-cut runs). Run from the repository root.
"""
import argparse
import os
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "enemy")
BASE_ROLE = {"human": "trooper", "pyre": "trooper", "scavenger": "raider"}   # else warrior
TAILED = ("vaurak",)


def out_name(race, role):
    if role == "captain":
        return "captain_%s" % race
    if role == BASE_ROLE.get(race, "warrior"):
        return race
    return "%s_%s" % (race, role)


def build(job, args):
    folder, race, role = job
    name = out_name(race, role)
    src = os.path.join(args.prep, folder)
    cmd = [sys.executable, "-I", os.path.join(HERE, "make_crew3d.py"),
           "--front", os.path.join(src, "front.png"), "--side", os.path.join(src, "side.png"),
           "--back", os.path.join(src, "back.png"), "--out", os.path.join(OUT, name + ".glb"),
           "--work", os.path.join(args.work, name), "--quaternius", args.quaternius,
           "--tex", str(args.tex), "--tris", str(args.tris)]
    if race in TAILED:
        cmd += ["--tail", "--tail-cut", "runs"]      # the tail's sway is baked into its own clips
    elif not args.keep_clips:
        cmd.append("--no-clips")                     # Fighter3D borrows the mannequin's clips

    if args.checks:
        cmd += ["--check", os.path.join(args.checks, name + ".png")]
    t = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True, cwd=ROOT)
    line = [ln for ln in p.stdout.splitlines() if ln.startswith("wrote ")]
    if p.returncode or not line:
        log = os.path.join(args.work, name + ".log")
        open(log, "w").write(p.stdout + p.stderr)
        return name, False, "FAILED (log in %s)" % log
    return name, True, "%-28s %s (%.0f s)" % (folder, line[0].split("  ", 1)[1], time.time() - t)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--prep", required=True, help="folder of <RACE>-<ROLE>/ cut-outs from prep_sheet.py")
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) - 1))
    ap.add_argument("--only", default="", help="comma separated folder names")
    ap.add_argument("--checks", default=None)
    ap.add_argument("--quaternius", default=os.environ.get("QUATERNIUS_DIR", ""))
    ap.add_argument("--work", default=None)
    ap.add_argument("--tex", type=int, default=512)
    ap.add_argument("--tris", type=int, default=9000)
    ap.add_argument("--keep-clips", action="store_true", help="give every model its own 19 clips (+0.5 MB each)")
    args = ap.parse_args()
    import tempfile
    args.work = args.work or tempfile.mkdtemp(prefix="enemy3d_")
    os.makedirs(args.work, exist_ok=True)
    if args.checks:
        os.makedirs(args.checks, exist_ok=True)
    if not args.quaternius:
        sys.path.insert(0, HERE)
        os.chdir(ROOT)
        import make_crew3d
        args.quaternius = make_crew3d._fetch_quaternius(args.work)
    jobs = []
    for d in sorted(os.listdir(args.prep)):
        if "-" not in d or not os.path.exists(os.path.join(args.prep, d, "front.png")):
            continue
        if args.only and d not in args.only.split(","):
            continue
        race, role = d.lower().split("-", 1)
        jobs.append((d, race, role))
    os.makedirs(OUT, exist_ok=True)
    with ThreadPoolExecutor(args.jobs) as ex:
        res = list(ex.map(lambda j: build(j, args), jobs))
    for name, ok, msg in res:
        print("%-22s %s" % (name, msg))
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT) if f.endswith(".glb"))
    print("%d built, %d failed; assets/models/enemy/*.glb = %.1f MB" % (
        sum(ok for _, ok, _ in res), sum(not ok for _, ok, _ in res), total / 1e6))
    sys.exit(0 if all(ok for _, ok, _ in res) else 1)


if __name__ == "__main__":
    main()
