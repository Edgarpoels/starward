"""Build every crew model from the painted turnarounds in art/figures_painted/<key>/.

    /opt/bl/bin/python -I tools/blender/crew3d/build_all.py [--jobs 4] [--only vaurak_f,human_alba_m]
        [--checks DIR] [--quaternius DIR]

Each folder holds dir0..dir7 (0 front, 2 the figure's left side, i.e. facing the left of the
picture, 4 back), so dir0/dir2/dir4 are the front/side/back the pipeline wants. The model is written
to assets/models/crew/<key>.glb: the key is the folder name, which is what the game looks up
(RigSprite3D.key_for: human_<caste>_<sex>, <race>_<sex>). captain.glb (the captain's own key in
Fig3D) is built on its own from the Gemini CAPTAIN-3D pictures (see README: "The captain"), so it is
not touched here; --captain-copy makes it a copy of human_aurel_m.glb again. Vaurak get a tail (--tail).
Run from the repository root.
"""
import argparse
import os
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
ART = os.path.join(ROOT, "art", "figures_painted")
OUT = os.path.join(ROOT, "assets", "models", "crew")
FRONT, SIDE, BACK = "dir0.png", "dir2.png", "dir4.png"
TAILED = ("vaurak",)
SKIP = ()          # races left to the mannequin (none: all five read as upright figures)
CAPTAIN = "human_aurel_m"


def build(key, args):
    src = os.path.join(ART, key)
    work = os.path.join(args.work, key)
    cmd = [sys.executable, "-I", os.path.join(HERE, "make_crew3d.py"),
           "--front", os.path.join(src, FRONT), "--side", os.path.join(src, SIDE),
           "--back", os.path.join(src, BACK), "--out", os.path.join(OUT, key + ".glb"),
           "--work", work, "--quaternius", args.quaternius]
    if key.split("_")[0] in TAILED:
        cmd.append("--tail")
    if args.checks:
        cmd += ["--check", os.path.join(args.checks, key + ".png")]
    t = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True, cwd=ROOT)
    line = [ln for ln in p.stdout.splitlines() if ln.startswith("wrote ")]
    if p.returncode or not line:
        open(os.path.join(args.work, key + ".log"), "w").write(p.stdout + p.stderr)
        return key, False, "FAILED (log in %s)" % os.path.join(args.work, key + ".log")
    return key, True, "%s (%.0f s)" % (line[0].split("  ", 1)[1], time.time() - t)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) - 1))
    ap.add_argument("--only", default="", help="comma separated keys")
    ap.add_argument("--checks", default=None, help="write a check sheet per model into this folder")
    ap.add_argument("--quaternius", default=os.environ.get("QUATERNIUS_DIR", ""))
    ap.add_argument("--work", default=None)
    ap.add_argument("--captain-copy", action="store_true", help="captain.glb = a copy of human_aurel_m.glb")
    args = ap.parse_args()
    args.work = args.work or tempfile.mkdtemp(prefix="crew3d_all_")
    os.makedirs(args.work, exist_ok=True)
    if args.checks:
        os.makedirs(args.checks, exist_ok=True)
    if not args.quaternius:
        sys.path.insert(0, HERE)
        os.chdir(ROOT)
        import make_crew3d
        args.quaternius = make_crew3d._fetch_quaternius(args.work)
    keys = sorted(k for k in os.listdir(ART)
                  if all(os.path.exists(os.path.join(ART, k, f)) for f in (FRONT, SIDE, BACK)))
    if args.only:
        keys = [k for k in keys if k in args.only.split(",")]
    skipped = [k for k in keys if k.split("_")[0] in SKIP]
    keys = [k for k in keys if k not in skipped]
    os.makedirs(OUT, exist_ok=True)
    with ThreadPoolExecutor(args.jobs) as ex:
        res = list(ex.map(lambda k: build(k, args), keys))
    for key, ok, msg in res:
        print("%-16s %s" % (key, msg))
    if args.captain_copy and any(k == CAPTAIN and ok for k, ok, _ in res):
        shutil.copyfile(os.path.join(OUT, CAPTAIN + ".glb"), os.path.join(OUT, "captain.glb"))
        print("captain.glb = %s.glb" % CAPTAIN)
    for k in skipped:
        print("%-16s skipped (mannequin)" % k)
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT) if f.endswith(".glb"))
    print("%d built, %d failed, %d skipped; assets/models/crew/*.glb = %.1f MB" % (
        sum(ok for _, ok, _ in res), sum(not ok for _, ok, _ in res), len(skipped), total / 1e6))
    sys.exit(0 if all(ok for _, ok, _ in res) else 1)


if __name__ == "__main__":
    main()
