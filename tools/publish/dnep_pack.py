#!/usr/bin/env python3
"""Puts a Starward web build into the DNEP website, in parts named by version so an update can never mix old and new.
  python3 tools/publish/dnep_pack.py BUILD_FOLDER DNEP/apps/web/public/games/starward
BUILD_FOLDER holds the eight files of the live test page. Keeps the joining script in DNEP index.html. Then test it and open a
pull request there: the owner merges."""
import re,sys,glob,os,shutil,hashlib
L,D=sys.argv[1:3]; P=20*1024*1024
for f in glob.glob(D+'/index*.part*'): os.remove(f)
info={}
for f in ('index.pck','index.wasm'):
    b=open(f'{L}/{f}','rb').read(); h=hashlib.sha256(b).hexdigest()[:8]
    ps=[b[i:i+P] for i in range(0,len(b),P)]; info[f]=(h,len(ps),len(b))
    for i,p in enumerate(ps): open(f'{D}/{f}.{h}.part{i}','wb').write(p)
for f in ('index.js','index.png','index.icon.png','index.apple-touch-icon.png','index.audio.worklet.js'): shutil.copy(f'{L}/{f}',f'{D}/{f}')
old=open(D+'/index.html').read(); new=open(L+'/index.html').read()
i=old.index('/* DNEP ('); a=old.rindex('<script>',0,i); e=old.index('</script>',i)+len('</script>\n'); s=old[a:e]
for f,(h,n,z) in info.items():
    s,c=re.subn(r"'%s': \{ (?:id: '\w+', )?parts: \d+, size: \d+"%re.escape(f),f"'{f}': {{ id: '{h}', parts: {n}, size: {z}",s); assert c==1
assert 'big.id' in s      # DNEP's page has had version names since 28 December 2026
t='<script src="index.js"></script>'; assert new.count(t)==1
new=new.replace(t,s+t)
for f,(h,n,z) in info.items(): assert '"%s":%d'%(f,z) in new
open(D+'/index.html','w').write(new); print(info)
