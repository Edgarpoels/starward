import sys, os
from PIL import Image
src, dst, track = sys.argv[1], sys.argv[2], sys.argv[3]
L=[l.split() for l in open(track) if l.startswith('ME')]
fs=sorted(f for f in os.listdir(src) if f.endswith('.png'))
off=len(L)-len(fs)
os.makedirs(dst,exist_ok=True)
sx=sy=None
for i,f in enumerate(fs):
    x,y=float(L[i+off][2])*2,float(L[i+off][3])*2
    if sx is None: sx,sy=x,y
    sx+=0.25*(x-sx); sy+=0.25*(y-sy)
    cx=min(max(sx,240),1280-240); cy=min(max(sy,135),720-135)
    Image.open(src+'/'+f).crop((int(cx-240),int(cy-135),int(cx+240),int(cy+135))).resize((960,540),Image.LANCZOS).save(dst+'/%05d.png'%i)
