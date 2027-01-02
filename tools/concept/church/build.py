# Sample-picture models only (not game code). python build.py <1|2|3>; axes as in Godot: x right, y up, z to the camera
import bpy,sys,json,math,random
from math import sin,cos,pi,sqrt,atan2
LV=int(sys.argv[-2]);STY=int(sys.argv[-1]); R=random.Random(40+LV)
M={}; LIGHTS=[]; PROPS=[]
def buf(m): return M.setdefault(m,dict(v=[],f=[],uv=[],c=[]))
UV=dict(trim=1.6,panel=1.6,deck=2,basalt=2.2,hill=9,stone=1.6,plaster=2.6,slab=1.8,wood=1.5,rock=2.4,sand=5,metal=1.2,bone=.8,cloth=.7,rubble=1.8,flag=3)
def n2(x,z,s=0):
    def h(i,j): return random.Random((i*7349+j*9151+s*77)&0xffffff).random()
    i,j=math.floor(x),math.floor(z);a,b=x-i,z-j;a=a*a*(3-2*a);b=b*b*(3-2*b)
    return (h(i,j)*(1-a)+h(i+1,j)*a)*(1-b)+(h(i,j+1)*(1-a)+h(i+1,j+1)*a)*b
def rotm(ry=0,rx=0,rz=0):
    def f(p):
        x,y,z=p
        y,z=y*cos(rx)-z*sin(rx),y*sin(rx)+z*cos(rx)
        x,y=x*cos(rz)-y*sin(rz),x*sin(rz)+y*cos(rz)
        return x*cos(ry)+z*sin(ry),y,-x*sin(ry)+z*cos(ry)
    return f
def poly(m,pts,faces,c=(1,1,1),uvf=None,cf=None):
    b=buf(m);o=len(b['v']);b['v']+=pts
    for fc in faces:
        b['f'].append([o+i for i in fc]); p=[pts[i] for i in fc]
        ux=[p[1][k]-p[0][k] for k in range(3)];vx=[p[2][k]-p[0][k] for k in range(3)]
        n=(abs(ux[1]*vx[2]-ux[2]*vx[1]),abs(ux[2]*vx[0]-ux[0]*vx[2]),abs(ux[0]*vx[1]-ux[1]*vx[0]))
        k=n.index(max(n)); s=UV.get(m,1.5)
        for i in fc:
            q=pts[i]; t=[(q[2],-q[1]),(q[0],q[2]),(q[0],-q[1])][k]
            b['uv'].append((t[0]/s,t[1]/s) if not uvf else uvf(i)); b['c'].append((*(c if not cf else cf(q)),1))
def restyle(m,col):
    if STY==1 or m not in('stone','slab','wood','plaster','sand','rock','hill','cloth'): return m,col
    l=(col[0]+col[1]+col[2])/3
    if STY==2:
        if m in('stone','plaster'): return 'panel',(l*.66,l*.74,l*.86)
        if m=='slab': return 'deck',(l*.55,l*.62,l*.72)
        if m=='wood': return 'panel',(l*.55,l*.60,l*.70)
        if m=='cloth': return m,(l*.9,l*.95,l) if l>.4 else (.10,.35,.45)
    if STY==3:
        if m in('stone','plaster'): return 'basalt',(l*.95,l*.88,l*1.15)
        if m=='slab': return 'basalt',(l*.72,l*.68,l*.9)
        if m=='wood': return 'basalt',(l*.55,l*.50,l*.7)
        if m=='cloth' and l<.4: return m,(.28,.10,.45)
    return m,col
def box(m,c,s,ry=0,rx=0,rz=0,ch=.03,col=(1,1,1),jit=0,uvo=True,taper=1):
    m,col=restyle(m,col)
    if STY==2: jit=0
    hx,hy,hz=[a/2 for a in s]; ch=min(ch,min(hx,hy,hz)*.6); V=[];ix={}
    for a in(-1,1):
        for b in(-1,1):
            for d in(-1,1):
                j=[R.uniform(-jit,jit) for _ in range(3)]; t=taper if b>0 else 1
                for k in range(3):
                    p=[a*hx*t,b*hy,d*hz*t]
                    for q in range(3):
                        if q!=k: p[q]-=(a,b,d)[q]*ch
                    ix[a,b,d,k]=len(V);V.append(tuple(p[q]+j[q] for q in range(3)))
    F=[]
    for k in range(3):
        u,w=[q for q in range(3) if q!=k]
        for s1 in(-1,1):
            def g(x,y):
                t=[0,0,0];t[k]=s1;t[u]=x;t[w]=y;return ix[(*t,k)]
            q=[g(-1,-1),g(1,-1),g(1,1),g(-1,1)]
            F.append(q if (s1>0)==(k!=1) else q[::-1])
        for a in(-1,1):
            for b in(-1,1):
                def e(x,kk):
                    t=[0,0,0];t[k]=x;t[u]=a;t[w]=b;return ix[(*t,kk)]
                F.append([e(-1,u),e(1,u),e(1,w),e(-1,w)])
    for a in(-1,1):
        for b in(-1,1):
            for d in(-1,1): F.append([ix[a,b,d,k] for k in range(3)])
    # outward winding
    G=[]
    for f in F:
        p=[V[i] for i in f];cx=[sum(q[i] for q in p)/len(p) for i in range(3)]
        a=[p[1][i]-p[0][i] for i in range(3)];b=[p[2][i]-p[0][i] for i in range(3)]
        n=(a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
        G.append(f if sum(n[i]*cx[i] for i in range(3))>=0 else f[::-1])
    o=(R.random()*9,R.random()*9) if uvo else (c[0],c[2]); r=rotm(ry,rx,rz); sc=UV.get(m,1.5)
    b_=buf(m);base=len(b_['v'])
    for p in V:
        q=r(p);b_['v'].append((q[0]+c[0],q[1]+c[1],q[2]+c[2]))
    for f in G:
        b_['f'].append([base+i for i in f]);p=[V[i] for i in f]
        a=[p[1][i]-p[0][i] for i in range(3)];b=[p[2][i]-p[0][i] for i in range(3)]
        n=(abs(a[1]*b[2]-a[2]*b[1]),abs(a[2]*b[0]-a[0]*b[2]),abs(a[0]*b[1]-a[1]*b[0]));k=n.index(max(n))
        for i in f:
            q=V[i];wq=b_['v'][base+i]
            if uvo: t=[(q[2],-q[1]),(q[0],q[2]),(q[0],-q[1])][k];t=(t[0]/sc+o[0],t[1]/sc+o[1])
            else: t=[(wq[2],-wq[1]),(wq[0],wq[2]),(wq[0]+wq[2],-wq[1])][k];t=(t[0]/sc,t[1]/sc)
            b_['uv'].append(t);b_['c'].append((*col,1))
def lathe(m,c,prof,n=12,col=(1,1,1),ry=0,rx=0,rz=0,sx=1,sz=1,cap=True):
    m,col=restyle(m,col)
    r=rotm(ry,rx,rz);P=[]
    for rad,y in prof:
        for i in range(n):
            a=2*pi*i/n;q=r((rad*cos(a)*sx,y,rad*sin(a)*sz));P.append((q[0]+c[0],q[1]+c[1],q[2]+c[2]))
    F=[]
    for k in range(len(prof)-1):
        for i in range(n): j=(i+1)%n;F.append([k*n+i,(k+1)*n+i,(k+1)*n+j,k*n+j])
    if cap: F.append([(len(prof)-1)*n+i for i in range(n)][::-1]);F.append(list(range(n)))
    s=UV.get(m,1.5);L=len(prof)
    poly(m,P,F,col,uvf=lambda i:((i%n)/n*max(prof[i//n][0],.1)*6/s,-prof[i//n][1]/s))
def ball(m,c,r,col=(1,1,1),n=10,sx=1,sy=1,sz=1,ry=0): lathe(m,c,[(max(r*sin(pi*i/(n//2+1)),.001),-r*cos(pi*i/(n//2+1))*sy) for i in range(n//2+2)],n,col,ry,sx=sx,sz=sz,cap=False)
def hue():
    return R.choice([CY,CY,AM]) if STY==2 else R.choice([VI,VI,TE])
def light(p,col,e,r,sh=False,fl=0):
    if STY>1 and col[0]>.9 and col[2]<.75: col=hue()
    LIGHTS.append(dict(p=p,c=col,e=e,r=r,s=sh))
def prop(m,p,h,ry=0,rx=0,rz=0,axis='y'): PROPS.append(dict(m=m,p=p,h=h,ry=ry,rx=rx,rz=rz,a=axis))
STONE=[(.70,.56,.50),(.62,.49,.45),(.78,.65,.57),(.57,.46,.44),(.70,.60,.54)]
GREY=[(.62,.60,.60),(.52,.51,.53),(.70,.66,.62),(.47,.47,.50)]
PAL0=STONE if LV==1 else GREY if LV==2 else [(.42,.47,.52),(.50,.55,.58),(.36,.41,.47),(.55,.57,.56)]
PAL=PAL0 if STY==1 else [(.34,.38,.44),(.28,.31,.37),(.42,.46,.52),(.24,.27,.32)] if STY==2 else [(.36,.33,.44),(.28,.27,.36),(.44,.40,.52),(.30,.34,.40)]
if STY==1 and LV==1: PAL=[(.60,.52,.50),(.52,.45,.45),(.68,.60,.57),(.46,.41,.43)]
CY,AM,MG,VI,TE=(.25,.85,1),(1,.55,.16),(1,.22,.5),(.62,.32,1),(.2,1,.78)
def scol(y=9,k=1):
    c=R.choice(PAL);j=R.uniform(.82,1.1)*k; d=max(0,1-y/1.1)*.35
    return tuple(min(1,(a*(1-d)+b*d)*j) for a,b in zip(c,(.62,.30,.20) if LV==1 else (.25,.24,.24)))
def arch_h(ds,w,spring):           # pointed arch: height of the opening ds from its middle, half width w
    if abs(ds)>=w: return -1
    return spring+sqrt(max(0,(2*w)**2-(abs(ds)+w)**2))
def neon(c,s,ry=0,col=None,rx=0,rz=0): box('neon',c,s,ry,rx,rz,ch=.004,col=col or hue())
def wall(p0,p1,hf,th=.7,ops=(),plaster=0,ch=.4,bl=.8,hmin=0):
    if STY==2: ch,bl=.62,1.5
    if STY==3: ch,bl=.5,1.0
    L=math.hypot(p1[0]-p0[0],p1[1]-p0[1]);dx,dz=(p1[0]-p0[0])/L,(p1[1]-p0[1])/L;ry=-atan2(dz,dx)
    y=hmin;k=0
    while y<12:
        s=-(bl/2 if k%2 else 0);any_=False
        while s<L:
            w=bl*R.uniform(.75,1.25);a,b=max(s,0),min(s+w,L);s+=w
            if b-a<.06: continue
            m=(a+b)/2;H=hf(m/L*1.0,m)
            if y+ch*.5>H: continue
            any_=True;parts=[(a,b)]
            for o,hw,sill,spring in ops:
                np=[]
                for a1,b1 in parts:
                    ins=lambda q:sill<=y+ch*.5<arch_h(q-o,hw,spring)
                    yy=y+ch*.5
                    if yy<sill or yy>=spring+hw*1.74: np.append((a1,b1));continue
                    hh=hw if yy<=spring else max(0,sqrt(max(0,(2*hw)**2-(yy-spring)**2))-hw)
                    if b1<=o-hh or a1>=o+hh: np.append((a1,b1));continue
                    if a1<o-hh: np.append((a1,o-hh))
                    if b1>o+hh: np.append((o+hh,b1))
                parts=np
            for a1,b1 in parts:
                if b1-a1<.05: continue
                m=(a1+b1)/2;x,z=p0[0]+dx*m,p0[1]+dz*m
                pl=plaster and n2(x*.55+z*.3,y*.6,5)<plaster and y>.3
                edge=y+ch*1.6>H
                box('plaster' if pl else 'stone',(x,y+ch/2,z),(b1-a1-.015,ch-.015,th+(0.05 if pl else R.uniform(-.06,.06))),ry,rz=R.uniform(-.08,.08) if edge else 0,ch=.012 if pl else .035,
                    col=((.86,.74,.64) if LV==1 else (.7,.68,.64)) if pl else scol(y),jit=0 if pl else .018,uvo=not pl)
        y+=ch;k+=1
        if not any_: break
    n_=int(L/1.5)
    for i in range(n_):          # lit seams (style 2), glowing signs cut in the stone (style 3)
        m=(i+.5)*L/n_;H=hf(m/L,m)
        if any(abs(m-o)<hw+.45 for o,hw,a,b in ops): continue
        x,z=p0[0]+dx*m,p0[1]+dz*m;nx,nz=-dz,dx
        for sg in(-1,1):
            X,Z=x+nx*sg*(th/2+.06),z+nz*sg*(th/2+.06)
            if STY==2 and H>1.6: 
                neon((X,.16,Z),(L/n_*.86,.045,.04),ry,CY)
                if i%2==0 and H>3: box('panel',(X,H*.45,Z),(.34,H*.78,.16),ry,col=(.3,.3,.3));neon((X+nx*sg*.09,H*.45,Z+nz*sg*.09),(.05,H*.6,.02),ry,AM if i%4 else CY)
            if STY==3 and H>1.6 and R.random()<.75:
                c=hue();yy=R.uniform(.9,min(H-1,2.6));u=.34
                for q in range(R.randint(3,5)): a=R.choice([0,pi/2,pi/4,-pi/4]);o=R.uniform(-u,u);neon((X+dx*o,yy+R.uniform(-u,u),Z+dz*o),(R.uniform(.25,.6),.035,.03),ry,c,0,a)
    for o,hw,sill,spring in ops:    # dressed arch stones
        if hf(o/L,o)<spring: continue
        n=7
        for sd in(-1,1):
            for i in range(n):
                t=(i+.5)/n*pi/3;q=-hw+2*hw*cos(t);yy=spring+2*hw*sin(t);q*=sd
                x,z=p0[0]+dx*(o+q*1.06),p0[1]+dz*(o+q*1.06)
                if hf(o/L,o+q)<yy: continue
                box('stone',(x,yy+.05,z),(.26,2*hw*pi/3/n*1.0,th+.16),ry,rz=sd*t,col=scol(9,1.12),jit=.01)
            for i in range(int((spring-sill)/.45)):
                x,z=p0[0]+dx*(o+sd*(hw+.1)),p0[1]+dz*(o+sd*(hw+.1));box('stone',(x,sill+.225+i*.45,z),(.24,.43,th+.16),ry,col=scol(9,1.12))
def pillar(x,z,h,r=.48,cap=True,y0=0):
    if STY==2:
        lathe('stone',(x,y0,z),[(r*1.6,0),(r*1.6,.22),(r*1.15,.5),(r*.95,.55),(r*.95,h-.5 if cap else h)]+([(r*1.5,h),(r*1.5,h+.66)] if cap else []),8,(.6,.6,.62),pi/8)
        for i in range(4):
            a=i*pi/2;L=h-(1.1 if cap else .7)
            if L>.2: neon((x+cos(a)*r*.93,y0+.6+L/2,z+sin(a)*r*.93),(.05,L,.05),0,CY if cap or i%2 else AM)
        return
    if STY==3 and h>1:
        for i in range(5): a=R.random()*6.3;crystal(x+cos(a)*r*1.5,y0,z+sin(a)*r*1.5,R.uniform(.3,.9),R.uniform(.06,.14),R.choice([VI,TE]),.35)
    box('stone',(x,y0+.15,z),(r*2.9,.3,r*2.9),col=scol(),ch=.05);box('stone',(x,y0+.4,z),(r*2.5,.2,r*2.5),pi/4,col=scol(),ch=.05)
    y=y0+.5;k=0
    while y<y0+h-.1:
        d=min(R.uniform(.5,.75),y0+h-y);last=y+d>=y0+h-.1 and not cap
        lathe('stone',(x,y,z),[(r,0),(r,.02),(r*.985,d*.5),(r,d-.02),(r*.96,d-.005)],12,scol(y-y0),ry=R.random())
        for i in range(4):
            a=i*pi/2+pi/4;lathe('stone',(x+cos(a)*r,y,z+sin(a)*r),[(.13,0),(.13,d-.01)],7,scol(y-y0,1.08))
        y+=d
    if cap:
        lathe('stone',(x,y,z),[(r,0),(r*1.15,.12),(r*1.5,.38),(r*1.55,.5)],12,scol(9,1.1));box('stone',(x,y+.58,z),(r*3.1,.18,r*3.1),col=scol(9,1.1))
def archspan(a,b,y,w=.5,frac=1,frm=0):     # pointed arch between two springing points, frac = how much still stands
    L=math.hypot(b[0]-a[0],b[1]-a[1]);dx,dz=(b[0]-a[0])/L,(b[1]-a[1])/L;n=max(6,int(L*1.5))
    for sd in(0,1):
        for i in range(n):
            f=(i+.5)/n*.5+(0 if sd==0 else 0);pos=f if sd==0 else 1-f
            if sd==0 and pos>frm+frac or sd==1 and 1-pos>frac+frm-.5+(.5 if frac>=1 else -9): continue
            t=(i+.5)/n*pi/3;q=-L/2+L*cos(t) if 0 else L/2-L+L*cos(t)
            q=L*cos(t)-L/2;yy=y+L*sin(t)*.82;s=(L/2+q)if sd else (L/2-q)
            x,z=a[0]+dx*s,a[1]+dz*s
            box('stone',(x,yy,z),(.42,L*pi/3/n*1.02,w),-atan2(dz,dx),rz=(1 if sd else -1)*t,col=scol(9),jit=.012)
def crystal(x,y,z,h,r,c,lean=.4):
    k=R.uniform(.7,1);ry=R.random()*6.3
    lathe('crystal',(x,y-.1,z),[(r,0),(r*1.08,h*.45),(r*.72,h*.82),(.01,h)],6,tuple(q*k for q in c),ry,R.uniform(-lean,lean),R.uniform(-lean,lean))
def cluster(x,y,z,n,rad,h,c=None,e=3,rng=6,sh=False):
    c=c or R.choice([VI,TE])
    for i in range(n): d=R.random();a=R.random()*6.3;crystal(x+cos(a)*rad*d,y,z+sin(a)*rad*d,h*(1.1-d)*R.uniform(.5,1),h*.11*R.uniform(.6,1.2),c,.25+.5*d)
    light((x,y+h*.6+.4,z+rad*.5),c,e,rng,sh)
def holo(x,y,z,h=2.6,c=(.3,.9,1)):       # a figure of light over a projector
    lathe('stone',(x,y,z),[(.42,0),(.42,.1),(.3,.18)],16,(.5,.5,.5));lathe('neon',(x,y+.18,z),[(.27,0),(.27,.03)],16,c)
    lathe('holo',(x,y+.2,z),[(.24,0),(.5,h*.3),(.30,h*.52),(.36,h*.66),(.12,h*.74),(.19,h*.82),(.16,h*.9),(.02,h*.94)],14,c,cap=False,sz=.6);lathe('holo',(x,y+h*1.02,z),[(.34,0),(.38,.03)],20,c,cap=False)
    for s in(-1,1): poly('holo',[(x+s*.2,y+h*.68,z-.1),(x+s*1.25,y+h*1.05,z-.3),(x+s*1.1,y+h*.55,z-.3),(x+s*.5,y+h*.3,z-.2)],[[0,1,2,3]],c)
    light((x,y+h*.6,z+.6),c,1.7,5)
def rubble(x,z,r,n,big=.55,y=0):
    for i in range(n):
        d=r*sqrt(R.random());a=R.random()*2*pi;s=big*R.uniform(.25,1)*(1.15-.5*d/r)
        box('stone',(x+cos(a)*d,y+s*.25+max(0,(1-d/r))*r*.22,z+sin(a)*d),(s*1.3,s*.75,s*.9),R.random()*6,R.uniform(-.5,.5),R.uniform(-.5,.5),col=scol(2),jit=.05,ch=.05)
def skull(x,y,z,ry=0,s=1):
    c=(R.uniform(.78,.95),)*1;c=(c[0],c[0]*.9,c[0]*.74);ball('bone',(x,y+.12*s,z),.105*s,c,10,1,.95,1.18,ry);r=rotm(ry)
    q=r((0,.045*s,.07*s));box('bone',(x+q[0],y+q[1],z+q[2]),(.12*s,.08*s,.11*s),ry,ch=.02,col=c)
    for d in(-1,1): q=r((d*.042*s,.115*s,.108*s));ball('dark',(x+q[0],y+q[1],z+q[2]),.03*s,(0.02,.015,.01),6)
def bone(x,y,z,ry,l=.42,rx=0):
    c=R.uniform(.75,.92);c=(c,c*.9,c*.72);r=rotm(ry)
    lathe('bone',(x,y,z),[(.035,-l/2),(.045,-l/2+.03),(.02,-l/2+.08),(.02,l/2-.08),(.045,l/2-.03),(.035,l/2)],6,c,ry,0,pi/2)
def candle(x,y,z,h=.18,lit=True,r=.03):
    if STY==2: box('panel',(x,y+h/2,z),(r*2.2,h,r*2.2),col=(.25,.25,.28),ch=.01);lit and box('neon',(x,y+h+.02,z),(r*1.8,.05,r*1.8),ch=.005,col=hue());return
    if STY==3: crystal(x,y,z,h*1.9,r*1.5,hue(),.25);return
    lathe('wax',(x,y,z),[(r*1.5,0),(r,.02),(r,h),(r*.6,h+.005)],7,(.93,.86,.70))
    if lit: lathe('flame',(x,y+h,z),[(.006,0),(.021,.035),(.012,.075),(.001,.12)],6,(1,.72,.3))
def candles(x,y,z,n,r=.3,e=1.2,rng=5,sh=False):
    for i in range(n):
        a=R.random()*6.3;d=r*sqrt(R.random());candle(x+cos(a)*d,y,z+sin(a)*d,R.uniform(.06,.3),R.random()<.85,R.uniform(.022,.04))
    light((x,y+.55,z),(1,.58,.24),e,rng,sh)
def helmet(x,y,z,ry=0,c=(.85,.83,.8)):
    ball('suit',(x,y+.17,z),.17,c,14);r=rotm(ry);q=r((0,.18,.055));ball('visor',(x+q[0],y+q[1],z+q[2]),.135,(.85,.55,.2),12,1,.8,1.0,ry);lathe('suit',(x,y,z),[(.15,0),(.16,.04),(.13,.06)],12,(.45,.45,.47))
def pew(x,z,l=2.5,ry=0,rx=0,rz=0,y=0,broken=False):
    r=rotm(ry,rx,rz);c0=R.uniform(.62,.9)
    if STY==2:
        for s in(-1,1): q=r((.0,.03,s*l/2*.96));neon((x+q[0],y+q[1]+.03,z+q[2]),(.5,.03,.03),ry,CY,rx,rz)
        if R.random()<.45: q=r((-.28,1.09,0));neon((x+q[0],y+q[1]+.02,z+q[2]),(.03,.03,l*.9),ry,R.choice([CY,AM]),rx,rz)
    def b(p,s,c=1,rr=0):
        q=r(p);box('wood',(x+q[0],y+q[1],z+q[2]),s,ry,rx,rz+rr,ch=.02,col=(c0*c*.95,c0*c*.72,c0*c*.55))
    b((0,.46,0),(.46,.06,l),1.1);b((-.24,.78,0),(.06,.5,l),.95,.12);b((-.28,1.04,0),(.11,.07,l),1.2);b((.2,.3,0),(.04,.1,l))
    for s in(-1,1): b((-.03,.42,s*l/2),(.58,.84,.09),.85);b((-.24,.92,s*l/2),(.14,.3,.1),.85)
def terrain(m,x0,x1,z0,z1,st,hf,skip=None,cf=None):
    nx,nz=int((x1-x0)/st),int((z1-z0)/st);P=[(x0+i*st,hf(x0+i*st,z0+j*st),z0+j*st) for j in range(nz+1) for i in range(nx+1)];F=[]
    for j in range(nz):
        for i in range(nx):
            if skip and skip(x0+(i+.5)*st,z0+(j+.5)*st): continue
            a=j*(nx+1)+i;F.append([a,a+nx+1,a+nx+2,a+1])
    poly(m,P,F,cf=cf or (lambda q:(.9+.2*n2(q[0]*.4,q[2]*.4,3),)*3),uvf=lambda i:(P[i][0]/UV[m],P[i][2]/UV[m]))
def slabs(x0,x1,z0,z1,hole=None,s=1.0,chk=True,miss=.05,y=0,cols=None):
    i=0;x=x0
    while x<x1-.01:
        z=z0;j=0
        while z<z1-.01:
            cx,cz=x+s/2,z+s/2
            if not(hole and hole(cx,cz)) and R.random()>miss:
                c=(cols or [(.82,.62,.50),(.46,.33,.30)])[(i+j)%2 if chk else R.randrange(2)];k=R.uniform(.85,1.1);bad=R.random()<.09
                box('slab',(cx,y-.08+R.uniform(-.008,.008)-(.03 if bad else 0),cz),(s-.02,.16,s-.02),R.uniform(-.02,.02) if bad else 0,R.uniform(-.05,.05) if bad else 0,R.uniform(-.05,.05) if bad else 0,ch=.02,col=tuple(q*k for q in c))
            z+=s;j+=1
        x+=s;i+=1
def sarcoph(x,z,ry=0,lid=0,y=0,h=.8,eff=True):
    r=rotm(ry)
    def b(p,s,rr=0,m='stone',k=1.1): q=r(p);box(m,(x+q[0],y+q[1],z+q[2]),s,ry+rr,col=scol(9,k),ch=.04)
    b((0,.1,0),(2.5,.2,1.25));b((0,h/2+.1,0),(2.2,h-.1,.95),k=.95)
    for i in range(4):
        for s in(-1,1): b((-.8+i*.53,h/2+.1,s*.48),(.34,h-.35,.06),k=1.25)
    q=(0.25*lid,h+.14,.35*lid);b(q,(2.4,.16,1.15),.25*lid,k=1.2)
    if lid: b((0,h+.055,-.1),(1.9,.02,.7),m='dark')
    if eff:
        a=ry+.25*lid;r2=rotm(a);o=r(q);X,Y,Z=x+o[0],y+o[1]+.08,z+o[2]
        def e(px,sx,sz,sy,py=.06): t=r2((px,py,0));ball('stone',(X+t[0],Y+t[1],Z+t[2]),.5,scol(9,1.25),12,sx*2,sy*2,sz*2,a)
        e(.1,.5,.24,.13);e(-.72,.16,.15,.15);e(.75,.3,.17,.10)
def beam_window(x,z,w,sill,top,d,col,L):     # dusty light falling in, and its coloured patch on the floor
    lo=(x,sill,z);y1=top;P=[];C=[];col=[(.45,.6,1.0),(.3,.8,1),(.6,.4,1)][STY-1] if STY>1 else tuple(.5*a+.5*b for a,b in zip(col,(.4,.55,1)))
    n=5
    for i in range(n+1):
        t=i/n
        for xx,yy in((-w,sill),(w,sill),(w,y1),(-w,y1)):
            T=min(1.0,t*1.0)*yy/d[1];P.append((x+xx+d[0]*T,yy-d[1]*T,z+d[2]*T));C.append((1-t)**1.2)
    b=buf('beam');o=len(b['v']);b['v']+=P
    for i in range(n):
        for k in range(4):
            j=(k+1)%4;f=[i*4+k,i*4+j,(i+1)*4+j,(i+1)*4+k];b['f'].append([o+q for q in f])
            for q in f: b['uv'].append((0,0));b['c'].append((*[c*C[q] for c in col],1))
    sw=3;rows=6;cols2=[col,(col[1],col[2],col[0]),(1,.75,.4)] if STY==1 else [col,tuple(q*.5 for q in col),hue()]
    for i in range(sw):
        for j in range(rows):
            ya,yb=sill+(top-sill)*j/rows,sill+(top-sill)*(j+.86)/rows;xa,xb=x-w+2*w*i/sw,x-w+2*w*(i+.86)/sw
            if yb>top-.8*w and i!=1: continue
            q=[(xa+d[0]*ya/d[1],.035,z+d[2]*ya/d[1]),(xa+d[0]*yb/d[1],.035,z+d[2]*yb/d[1]),(xb+d[0]*yb/d[1],.035,z+d[2]*yb/d[1]),(xb+d[0]*ya/d[1],.035,z+d[2]*ya/d[1])]
            c=cols2[(i+j)%3];poly('patch',q,[[0,1,2,3]],c)
def glass(x,z,w,sill,spring,col,ax='x',broken=.3):
    yy=sill;top=spring+w*1.74
    while yy<top-.1:
        for i in range(4):
            a=-w+2*w*i/4;cx=a+w/4
            if yy+.2>arch_h(cx,w,spring) or R.random()<broken: continue
            c=tuple(q*R.uniform(.5,1.0) for q in R.choice([[col,(.9,.35,.15),(.95,.75,.3),(.25,.4,.85),(.2,.6,.5)],[CY,CY,(.1,.35,.6),AM],[VI,VI,TE,(.3,.1,.6)]][STY-1]));p=(x+cx,yy+.2,z) if ax=='x' else (x,yy+.2,z+cx)
            box('glass',p,(w/2-.04,.36,.03) if ax=='x' else (.03,.36,w/2-.04),col=c,ch=.005)
        yy+=.4
    for i in(1,2,3) if w>.9 else (2,):
        a=-w+2*w*i/4;h=arch_h(a,w,spring)-sill;p=(x+a,sill+h/2,z) if ax=='x' else (x,sill+h/2,z+a);box('stone',p,(.09,h,.14) if ax=='x' else (.14,h,.09),col=scol(9,1.1))
if STY==2: exec(open('finish.py').read())
exec(open('level%d.py'%LV).read());exec(open('extra.py').read())
Q={}
for n,b in M.items():
    c=0
    for f in b['f']:
        p=[b['v'][i] for i in f];cx=sum(q[0] for q in p)/len(p);cz=sum(q[2] for q in p)/len(p)
        g=Q.setdefault('%s__%d_%d'%(n,math.floor(cx/4)+50,math.floor(cz/4)+50),dict(v=[],f=[],uv=[],c=[],ix={}));t=[]
        for i in f:
            if i not in g['ix']: g['ix'][i]=len(g['v']);g['v'].append(b['v'][i])
            t.append(g['ix'][i])
        g['f'].append(t);g['uv']+=b['uv'][c:c+len(f)];g['c']+=b['c'][c:c+len(f)];c+=len(f)
M=Q
for n,b in M.items():
    me=bpy.data.meshes.new(n);me.from_pydata([(x,-z,y) for x,y,z in b['v']],[],b['f']);ul=me.uv_layers.new(name='UVMap');ul.data.foreach_set('uv',[q for t in b['uv'] for q in (t[0],1-t[1])])
    ca=me.color_attributes.new(name='Col',type='FLOAT_COLOR',domain='CORNER');ca.data.foreach_set('color',[q for t in b['c'] for q in t]);me.color_attributes.active_color=ca
    mt=bpy.data.materials.new(n);me.materials.append(mt);o=bpy.data.objects.new(n,me);bpy.context.scene.collection.objects.link(o)
    for p in me.polygons: p.use_smooth=True
    if n.split('__')[0] not in('bone','sand','cloth','suit','visor','wax','rock','hill','water','holo','pod'):
        me.set_sharp_from_angle(angle=math.radians(25 if n[:3]=='ice' else 50));w=o.modifiers.new('w','WEIGHTED_NORMAL');w.keep_sharp=True;w.weight=80
for o in list(bpy.data.objects):
    if o.name not in M: bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath='out/l%d%d.glb'%(LV,STY),export_format='GLB',export_apply=True,export_vertex_color='ACTIVE',export_all_vertex_colors=True)
json.dump(dict(lights=LIGHTS,props=PROPS),open('out/l%d%d.json'%(LV,STY),'w'));print(len(M),len(LIGHTS),len(PROPS))
