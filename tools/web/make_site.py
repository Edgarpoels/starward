"""Copy the Godot web build into the publish folder.

Cloudflare serves files of at most 25 MiB, so index.pck and index.wasm are cut
into parts; site/worker.js joins them again when the browser asks for them.
Run:  python tools/web/make_site.py   (from E:\\Games\\Starward), then
      cd tools/web/site ; npx wrangler deploy
"""
import json, os, shutil

SRC = "E:/Games/Starward-builds/web"
OUT = "E:/Games/Starward-builds/site-public"
PART = 20 * 1024 * 1024
BIG = {"index.pck": "application/octet-stream", "index.wasm": "application/wasm"}

shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(OUT)
table = {}
for f in os.listdir(SRC):
    p = os.path.join(SRC, f)
    if f in BIG:
        data = open(p, "rb").read()
        n = 0
        for i in range(0, len(data), PART):
            open(os.path.join(OUT, "%s.part%d" % (f, n)), "wb").write(data[i:i + PART])
            n += 1
        table["/" + f] = {"parts": n, "size": len(data), "type": BIG[f]}
    else:
        shutil.copy(p, OUT)
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "site", "big_files.json"), "w").write(json.dumps(table, indent=1))
print(json.dumps(table))
