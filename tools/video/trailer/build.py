import subprocess,os,sys
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from concurrent.futures import ThreadPoolExecutor
ROOT=os.environ.get("ROOT",os.path.abspath(os.path.join(os.path.dirname(__file__),"../../..")))+"/"; os.chdir(os.environ.get("TRAILER","/tmp/starward/trailer")); G=ROOT+"art/gemini/"; BAR=2.4; W,H=1920,1080; os.makedirs("p",exist_ok=True)
F="/usr/share/fonts/opentype/inter/"; GOLD=(236,190,84); CREAM=(246,238,216)
def run(c):
    r=subprocess.run(["ffmpeg","-y","-loglevel","error"]+c,capture_output=True,text=True)
    if r.returncode or "Conversion failed" in r.stderr: print(r.stderr[:500]); sys.exit(1)
# name, source, start, bars, crop x,y,w  (stills: zoom from,to and centre)
S=[("still",G+"intro/intro1.jpg",1,(1.0,1.10,.45,.45)),
 ("still",G+"intro/intro2.jpg",1,(1.12,1.02,.5,.5)),
 ("station",.25,1,(195,56,1560)),
 ("station",4.7,1,(120,56,1560)),
 ("flight",3.0,1,(290,190,1080),dict(g=1.06)),
 ("flight",13.2,1,(190,100,1180),dict(g=1.05)),
 ("starmap",3.75,1,(150,200,1000),dict(g=1.08)),
 ("land",32.2,1,(440,240,1040),dict(a=.5)),
 ("drive",3.0,1,(270,112,1136),dict(a=.6)),
 ("drive2",2.5,1,(270,112,1136),dict(a=.6)),
 ("fight",15.0,1,(290,130,1244),dict(a=1.5,g=1.1)),
 ("fight",18.25,1,(300,130,1240),dict(a=1.5,g=1.1)),
 ("fight",22.0,1,(400,204,1096),dict(a=1.5,g=1.1)),
 ("fight",25.55,1,(20,172,1000),dict(a=1.5,g=1.25)),
 ("fight",27.95,1,(130,185,800),dict(a=1.5,g=1.25)),
 ("ruin",7.2,1,(560,100,1120),dict(g=1.45)),
 ("ruin",16.75,1,(130,222,1200),dict(g=1.1)),
 ("hall",18.3,.5,(400,195,1060),dict(g=1.35)),
 ("hall720",30.35,.5,(655,128,520),dict(g=1.15,slow=1.28)),
 ("still",G+"intro/intro3.jpg",1,(1.0,1.16,.7,.42)),
 ("still",G+"ship/ship-hero.jpg",2,(1.10,1.0,.5,.5))]
CAP=[(0,1,"The stars are burning."),(1,1,"One ship.  Five officers.  450 days."),(2,2,"Your home, high above Earth"),(4,2,"Fly by real physics"),(6,1,"Jump to real stars"),
 (7,1,"Land"),(8,2,"Drive across new worlds"),(10,3,"Fight"),(13,2,"Board"),(15,1,"Search ancient ruins"),(16,2,"Solve what they left behind"),(18,1,"Find out why.  Then stop it.")]
def shot(i):
    s=S[i]; n=int(round(s[2]*BAR*30)); out="p/%02d.mp4"%i
    enc=["-an","-c:v","libx264","-preset","veryfast","-crf","12","-pix_fmt","yuv420p","-r","30",out]
    if s[0]=="still":
        im=Image.open(s[1]).convert("RGB"); a,b,cx,cy=s[3]
        p=subprocess.Popen(["ffmpeg","-y","-loglevel","error","-f","rawvideo","-pix_fmt","rgb24","-s","1920x1080","-r","30","-i","-"]+enc,stdin=subprocess.PIPE)
        for k in range(n):
            z=a+(b-a)*k/(n-1); w=im.width/z; h=im.height/z; x=(im.width-w)*cx; y=(im.height-h)*cy
            p.stdin.write(im.resize((W,H),Image.BICUBIC,box=(x,y,x+w,y+h)).tobytes())
        p.stdin.close(); p.wait()
    else:
        x,y,w=s[3]; h=int(w*9/16)//2*2; o=s[4] if len(s)>4 else {}; f="raw/%s.%s"%(s[0],"mp4" if "720" in s[0] else "avi")
        run(["-ss","%.3f"%s[1],"-i",f,"-frames:v",str(n),"-vf","setpts=%.2f*PTS,crop=%d:%d:%d:%d,scale=1920:1080:flags=lanczos,unsharp=5:5:0.5,eq=contrast=1.05:saturation=1.08:gamma=%.2f,fps=30"%(o.get("slow",1),w,h,x,y,o.get("g",1))]+enc)
    return out
def caption(j):
    b,l,t=CAP[j]; im=Image.new("RGBA",(W,H)); px=im.load()
    g=Image.new("L",(1,H)); dk=t=="Board"; [g.putpixel((0,y),int(min(255,460*(y-790)/290) if dk and y>790 else 0 if dk else 205*((y-700)/380)**.8)) for y in range(700,H)]
    im.paste(Image.new("RGBA",(W,H),(4,8,12,255)),(0,0),g.resize((W,H)))
    d=ImageDraw.Draw(im); short=len(t)<8; f=ImageFont.truetype(F+"InterDisplay-Bold.otf",104 if short else 68)
    w=d.textlength(t,font=f); y=930 if short else 945
    sh=Image.new("RGBA",(W,H)); ImageDraw.Draw(sh).text((W/2,y),t,font=f,fill=(0,0,0,230),anchor="mm"); im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(9)))
    d=ImageDraw.Draw(im); d.text((W/2,y),t,font=f,fill=CREAM,anchor="mm"); d.rectangle((W/2-45,y+66,W/2+45,y+70),fill=GOLD)
    im.save("p/c%d.png"%j)
def title():
    im=Image.new("RGBA",(W,H),(4,8,12,0)); g=Image.new("L",(W,1)); [g.putpixel((x,0),int(225*max(0,1-x/1350)**.7)) for x in range(W)]
    im.paste(Image.new("RGBA",(W,H),(4,8,12,255)),(0,0),g.resize((W,H))); d=ImageDraw.Draw(im); X=120
    d.text((X,330),"PROJECT",font=ImageFont.truetype(F+"InterDisplay-Medium.otf",62),fill=CREAM)
    d.text((X-6,390),"STARWARD",font=ImageFont.truetype(F+"InterDisplay-Bold.otf",168),fill=GOLD)
    d.text((X,620),"Play free in your browser",font=ImageFont.truetype(F+"Inter-SemiBold.otf",52),fill=CREAM)
    d.text((X,692),"edgarpoels.github.io/starward",font=ImageFont.truetype(F+"Inter-Medium.otf",42),fill=GOLD)
    d.text((X,960),"Made by DNEP Education",font=ImageFont.truetype(F+"Inter-Medium.otf",30),fill=CREAM); im.save("p/title.png")
[caption(j) for j in range(len(CAP))]; title()
todo=[i for i in range(len(S)) if not os.environ.get("ONLY") or str(i) in os.environ["ONLY"].split(",")]
with ThreadPoolExecutor(4) as ex: list(ex.map(shot,todo))
outs=["p/%02d.mp4"%i for i in range(len(S))]
open("p/l.txt","w").write("".join("file '%s'\n"%os.path.basename(o) for o in outs)); T=sum(s[2] for s in S)*BAR
run(["-f","concat","-safe","0","-i","p/l.txt","-c","copy","p/v.mp4"])
inp=["-i","p/v.mp4"]; fc=""; last="0:v"
for j,(b,l,t) in enumerate(CAP+[(19,2,"")]):
    a=b*BAR+(0 if t=="Board" else .1); e=(b+l)*BAR-.08 if t else T; inp+=["-loop","1","-framerate","30","-t","%.2f"%(e-a+.1),"-i","p/%s.png"%("c%d"%j if t else "title")]
    fc+="[%d:v]format=rgba%s%s,setpts=PTS+%.2f/TB[k%d];[%s][k%d]overlay=enable='between(t,%.2f,%.2f)'[o%d];"%(j+1,"" if t=="Board" else ",fade=in:st=0:d=0.25:alpha=1",",fade=out:st=%.2f:d=0.2:alpha=1"%(e-a-.2) if t else "",a,j,last,j,a,e,j); last="o%d"%j
# white flash on the drop and into the title
fc+="[%s]fade=in:st=0:d=0.01,fade=out:st=%.2f:d=0.5[v]"%(last,T-.5)
# sound: score plus the game's own effects
A=ROOT+"assets/audio/sfx/"
FX=[(4.8,"sp_warp_go",.35),(9.6,"thrust",.35),(14.5,"sp_warp_go",.5),(16.9,"thrust",.3),(39.4,"zz_reward",.3),(42.0,"wc_ring",.5),(43.2,"sp_warp_loop",.3),(45.6,"sp_boom2",.6)]
FX=[(t,A+f+".wav",g,0) for t,f,g in FX]; p=0
for x in S:
    if len(x)>4 and x[4].get("a"): FX.append((p*BAR,"raw/%s.avi"%x[0],x[4]["a"],x[1]))
    p+=x[2]
k=len(CAP)+2; inp+=["-i","score.wav"]; mix="[%d:a]volume=0.95[m];"%k; names="[m]"
for q,(t,f,g,ss) in enumerate(FX):
    inp+=["-ss",str(ss),"-t","2.5","-vn","-i",f]; mix+="[%d:a]"%(k+1+q)+"aresample=48000,aformat=channel_layouts=stereo,atrim=0:2.4,"+("highpass=f=250,afade=t=in:d=0.03,afade=t=out:st=2.2:d=0.2," if ss else "afade=t=out:st=1.8:d=0.6,")+"volume=%.2f,adelay=%d:all=1[f%d];"%(g,int(t*1000),q); names+="[f%d]"%q
fc+=";"+mix+names+"amix=inputs=%d:normalize=0:duration=first,loudnorm=I=-15:TP=-2.5:LRA=9,aresample=48000[a]"%(len(FX)+1)
run(inp+["-filter_complex",fc,"-map","[v]","-map","[a]","-t","%.2f"%T,"-c:v","libx264","-preset","medium","-crf","23","-pix_fmt","yuv420p","-r","30","-c:a","aac","-b:a","192k","-movflags","+faststart",sys.argv[1]])
print(sys.argv[1],T,os.path.getsize(sys.argv[1])//1024,"KB")
