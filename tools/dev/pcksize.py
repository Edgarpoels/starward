#!/usr/bin/env python3
"""Estimates the web download (index.pck) from the imported files. Run from the project folder after an import."""
import os,re,glob,fnmatch,collections
ex=[e.strip() for e in re.search(r'exclude_filter="([^"]*)"',open('export_presets.cfg').read()).group(1).split(',')]
kinds=collections.Counter(); tot=collections.Counter(); stale=0
for imp in glob.glob('**/*.import',recursive=True):
    if imp.startswith('.godot'): continue
    src=imp[:-7]
    if any(fnmatch.fnmatch(src,e) for e in ex): continue
    t=open(imp).read()
    if 'importer="keep"' in t or 'importer="skip"' in t: continue
    m=re.search(r'dest_files=\[(.*?)\]',t)
    if not m: continue
    ps=re.findall(r'"res://(\.godot/imported/[^"]+)"',m.group(1))
    sz=sum(os.path.getsize(p) for p in ps if os.path.exists(p))
    stale+=sum(1 for p in ps if not os.path.exists(p))
    imp_t=re.search(r'importer="([^"]+)"',t).group(1); mode=re.search(r'compress/mode=(\d)',t)
    kinds[imp_t+(':'+mode.group(1) if mode else '')]+=sz; tot['/'.join(src.split('/')[:3])]+=sz
# plus raw files that export as-is (json, gd scripts etc.) roughly
raw=sum(os.path.getsize(f) for f in glob.glob('src/**/*',recursive=True) if os.path.isfile(f) and not f.endswith('.import'))
print("imported MB %.1f  (+ src %.1f)  missing dests %d"%(sum(kinds.values())/1e6, raw/1e6, stale))
for k,v in kinds.most_common(): print(f"{v/1e6:8.1f} {k}")
for k,v in tot.most_common(12): print(f"{v/1e6:8.1f} {k}")
