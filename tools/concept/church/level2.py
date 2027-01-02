# the burial galleries: rooms cut out of the rock
ROOMS=[(-15,-9,-3.5,3),(-9,9,-1.8,1.8),(-7,-2,-8,-1.8),(2.5,8,-8,-1.8),(-5,1.5,1.8,6),(9,15.5,-4.5,4)]
def ins(x,z): return any(a<x<b and c<z<d for a,b,c,d in ROOMS)
S=.5
def edges():
    H={};V={}
    xs=[i*S for i in range(-36,38)];zs=[i*S for i in range(-20,18)]
    for x in xs:
        for z in zs:
            a=ins(x+S/2,z+S/2)
            if a!=ins(x+S/2,z-S/2): H.setdefault((z,'n' if a else 's'),[]).append(x)
            if a!=ins(x-S/2,z+S/2): V.setdefault((x,'w' if a else 'e'),[]).append(z)
    for D in(H,V):
        for (k,sd),L in D.items():
            L.sort();st=L[0];pr=st
            for q in L[1:]+[999]:
                if q-pr>S*1.1: yield sd,k,st,pr+S;st=q
                pr=q
def loculi(x0,x1,z):          # burial shelves, three high, cut into the far wall
    wall((x0-.1,z-1.15),(x1+.1,z-1.15),lambda t,s:3.1,.4);n=max(1,round((x1-x0)/2.1));w=(x1-x0)/n
    for i in range(n+1): box('trim',(x0+i*w,1.55,z-.44),(.3,3.1,1.0),col=(.40,.46,.55))
    for i in range(n):
        cx=x0+(i+.5)*w
        for k,y in enumerate((.1,1.05,2.0,2.92)):
            box('trim',(cx,y,z-.44),(w-.2,.2 if k else .22,.96),col=(.46,.52,.61))
            if k==3: continue
            t=y+.1;q=R.random()
            if STY==2 and q<.72:     # sleep pods that never opened
                c=R.choice([CY,CY,CY,AM,(.9,.12,.1)]);zz=z-.38;ball('suit',(cx-.5,t+.2,zz),.15,(.5,.55,.6),10);ball('suit',(cx+.1,t+.2,zz),.2,(.4,.45,.5),12,2.4,.8,1);helmet(cx-.55,t+.05,zz,pi/2)
                lathe('pod',(cx,t+.36,zz),[(.34,-.86),(.38,-.8),(.38,.8),(.34,.86)],14,c,0,0,pi/2);neon((cx,t+.06,z+.05),(1.5,.03,.03),0,c);box('panel',(cx+.78,t+.36,z-.05),(.2,.62,.2),col=(.5,.5,.55));neon((cx+.78,t+.5,z+.06),(.1,.1,.02),0,c);continue
            if q<.34:       # wrapped in cloth, as they were laid
                c=R.uniform(.55,.8);c=(c,c*.9,c*.76);zz=z-.38
                ball('cloth',(cx-.55,t+.14,zz),.14,c,10);ball('cloth',(cx-.12,t+.17,zz),.21,c,12,1.9,.8,.95);ball('cloth',(cx+.48,t+.12,zz),.15,c,10,2.4,.75,1)
                for j in range(5): lathe('cloth',(cx-.35+j*.2,t+.15,zz),[(.20-.018*j,-.02),(.20-.018*j,.02)],12,(.34,.26,.2),0,0,pi/2,sx=.8)
                if R.random()<.5: helmet(cx-.78,t,z-.25,0)
            elif q<.68:     # skulls in rows, long bones behind
                for j in range(6): skull(cx-.68+j*.27,t,z-.2+R.uniform(-.04,.04),R.uniform(-.4,.4),1.25)
                for j in range(4): skull(cx-.5+j*.3,t+.2,z-.42,R.uniform(-.4,.4),1.25)
                for j in range(9): bone(cx+R.uniform(-.3,.3),t+.04+.02*j,z-.66,pi/2+R.uniform(-.1,.1),.6)
            elif q<.84:     # sealed, with a name stone
                box('plaster',(cx,t+.38,z-.06),(w-.34,.74,.1),col=(.72,.68,.62),ch=.02);box('stone',(cx,t+.42,z),(.8,.32,.05),col=(.85,.82,.78),ch=.01)
                for j in range(3): box('dark',(cx,t+.5-j*.08,z+.03),(.5-.1*j,.02,.01),col=(.1,.1,.1),ch=.001)
            else:           # broken open and empty
                for j in range(7): bone(cx+R.uniform(-.6,.6),t+.04,z-.3+R.uniform(-.2,.2),R.random()*6,.4)
                candle(cx+.5,t,z-.1,.16);candle(cx+.38,t,z-.16,.1)
E0=list(edges())
for sd,k,a,b in E0:
    if sd=='n':
        gal=(k==-1.8 or abs(k+1.8)<.35)
        if b-a>1.7: loculi(a+.1,b-.1,k)
        else: wall((a,k-.35),(b,k-.35),lambda t,s:3,.7)
    elif sd=='s': wall((a,k+.35),(b,k+.35),lambda t,s:.95,.7)
    else:
        x=k-.35 if sd=='w' else k+.35;wall((x,a-.1),(x,b+.1),lambda t,s,a=a:.95+2.15*(lambda u:u*u*(3-2*u))(min(1,max(0,(1.6-(a+s))/2.6))),.7)
# rock all round, cut away
def near_n(x,z): return any(a-.9<x<b+.9 and c-1.1<z<c for a,b,c,d in ROOMS)
terrain('rock',-26,26,-18,16,.5,lambda x,z:(3.1 if z<-7.6 or near_n(x,z) and not ins(x,z+1.3)==False and False else .72)-.15+.22*n2(x*.5,z*.5,2)+(max(0,-9.5-z)*.25),skip=lambda x,z:any(a-.35<x<b+.35 and c-1.0<z<d+.35 for a,b,c,d in ROOMS),cf=lambda q:(.20+.08*n2(q[0]*.4,q[2]*.4,3),)*3)
# floors
def fl(a,b,c,d,**k): slabs(a,b,c,d,**k)
def hole(x,z): return (x-12.3)**2+(z+.2)**2<2.0**2
for a,b,c,d in ROOMS:
    x=a
    while x<b-.01:
        z=c
        while z<d-.01:
            w=min(.9,b-x);h=min(.9,d-z)
            if not hole(x+w/2,z+h/2) and R.random()>-1: c0=R.uniform(.55,.85);box('slab',(x+w/2,-.1,z+h/2),(w-.025,.2,h-.025),R.uniform(-.02,.02),R.uniform(-.015,.015),0,col=(c0*.72,c0*.70,c0*.74),ch=.025,jit=.012)
            z+=.9
        x+=.9
terrain('sand',-16,16,-9,7,.5,lambda x,z:-.13+.05*n2(x,z),skip=lambda x,z:hole(x,z) or not ins(x,z),cf=lambda q:(.5,.42,.4))
# ribs across the gallery
for x in(-7.6,-1.2,1.7,8.4): 
    for z in(-1.55,1.55): pillar(x,z,1.7 if z<0 else .5,.24,cap=z<0)
    archspan((x,-1.55),(x,1.55),2.3,.4,.33)
# stairs from the church, with daylight and sand coming down
for k in range(9): box('stone',(-14.6+k*.36,1.95-k*.24,-2.3),(.37,.26+0*k,1.9),col=scol(9,1.1));box('stone',(-14.6+k*.36,(1.95-k*.24)/2-.06,-2.3),(.36,1.95-k*.24-.1,1.8),col=scol(1))
rubble(-10.6,-2.3,.8,16,.3);light((-13.6,4.2,-2.0),(1,.72,.55),6,8,True)
P=[];C=[]
beam_window(-14,-2.9,1.0,2.6,4.6,(.35,1.0,.35),(.7,.5,.38),1)
terrain('sand',-13.2,-9.4,-3.2,1.2,.3,lambda x,z:-.16+.75*max(0,1-math.hypot((x+11.9)*.55,(z+1.9)*.55)))
prop('Lantern_01',(-10,0,1.9),.42);light((-10,.9,1.9),(1,.66,.34),2,5);prop('wooden_crate_01',(-10.6,0,2.4),.6,.3);prop('wooden_ladder',(-14.55,0,1.4),2.6,pi/2,0,.0)
prop('bull_head',(-14.6,1.3,-.2),.7,pi/2);helmet(-10.6,.6,2.4,.3)
# the bone chapel
for i in range(26):
    for k in range(5):
        for zz in range(1): skull(-6.75+i*.178,.02+k*.215,-7.45+.05*(k%2),R.uniform(-.25,.25),1.05)
for sx in(-6.75,-2.25):
    for j in range(24):
        for k in range(3): skull(sx+.05*(k%2),.02+k*.215,-7.1+j*.178,(pi/2 if sx<-5 else -pi/2)+R.uniform(-.2,.2),1.05)
for (x,z) in((-5.9,-4.4),(-3.1,-4.4)):       # pillars made of bones
    lathe('stone',(x,0,z),[(.5,0),(.5,.18),(.3,.2)],10,scol(9,1.1))
    for k in range(9):
        for j in range(9):
            a=j*2*pi/9+k*.35
            if k%3==2: skull(x+.3*cos(a),.2+k*.2,z+.3*sin(a),pi/2-a,1.1)
            else: bone(x+.27*cos(a),.3+k*.2,z+.27*sin(a),a,.3)
    lathe('stone',(x,.2,z),[(.22,0),(.22,1.8)],8,(.3,.28,.27));lathe('stone',(x,2.0,z),[(.34,0),(.46,.2)],10,scol(9,1.1));candles(x,2.2,z,4,.25,1.5,4.5)
box('stone',(-4.5,.42,-6.6),(1.7,.84,.7),col=(.8,.77,.72),ch=.05);candles(-4.5,.84,-6.6,9,.55,3.0,5.5,True);skull(-4.5,.86,-6.45,0,1.7);prop('brass_goblets',(-3.95,.84,-6.5),.2)
for i in range(60): bone(R.uniform(-6.4,-2.5),.03,R.uniform(-6.9,-2.2),R.random()*6,R.uniform(.25,.45))
for i in range(14): skull(R.uniform(-6.3,-2.7),0,R.uniform(-6.6,-2.6),R.random()*6,1.1)
# the founders' chapel: stone coffins, one pushed open
sarcoph(3.9,-5.6,pi/2,0);sarcoph(6.5,-5.6,pi/2,1.0);sarcoph(5.2,-3.1,0.04,0)
for x in(3.9,6.5): prop('gothic_statue',(x,.0,-7.45),1.7);helmet(x,.96,-4.5,0)
candles(5.2,.0,-7.3,12,.5,2.6,5.5,True);candles(3.0,0,-3.0,6,.3,1.2,3.5);prop('kite_shield',(5.2,.9,-7.75),1.0);prop('antique_ceramic_vase_01',(7.5,0,-2.7),.7);prop('ceramic_vase_02',(7.3,0,-3.5),.55);bone(6.6,.7,-4.9,.5)
# the fallen-in room: somebody was digging here
rubble(-3.6,5.0,1.7,95,.75);rubble(-1.0,5.5,1.0,30,.5);prop('moon_rock_03',(-4.2,.0,5.2),1.7,.8);prop('wooden_lantern_01',(-.4,0,3.1),.5);light((-.4,.9,3.1),(1,.66,.34),2.6,5.5,True)
for p,s,a in(((-1.6,.85,3.9),3.6,(.5,0,.42)),((-3.2,1.1,3.6),3.4,(1.35,0,.5)),((.6,.5,5.2),2.4,(2.4,0,.2))): box('wood',p,(s,.22,.2),*a,col=(.55,.40,.31),ch=.02)
prop('wooden_crate_01',(.8,0,2.9),.6,.5);prop('wooden_crate_01',(.9,.6,2.9),.4,.1);prop('propane_tank',(.9,0,4.0),.8)
# the way down
for i in range(14):
    a=-2.4+i*.42;rr=1.35;box('stone',(12.3+rr*cos(a),-.12-i*.2,-.2+rr*sin(a)),(1.3,.22,.62),-a,col=scol(9,1.05))
def at(f,x,z):
    b={m:len(M[m]['v']) for m in M};f()
    for m in M: M[m]['v'][b.get(m,0):]=[(p[0]+x,p[1],p[2]+z) for p in M[m]['v'][b.get(m,0):]]
at(lambda:(ann('trim',1.95,2.4,.62,.7,(.5,.56,.65),64,-2.1,3.0),ann('neon',2.02,2.07,.64,.03,CY,64,-2.1,3.0),ann('trim',1.96,2.7,.012,.2,(.34,.39,.47),64),ann('panel',2.0,2.3,-.05,3.4,(.34,.40,.50),64)),12.3,-.2)
lathe('stone',(12.3,-3,-.2),[(.22,0),(.22,3.5),(.34,3.6),(.34,3.75)],10,scol(9,1.1));light((12.3,-1.3,-.2),(.3,.7,1),7,5);prop('large_iron_gate',(9.3,0,-1.2),2.0,pi/2+.5)
candles(14.7,0,-3.6,9,.4,2.4,5,True);candles(14.8,0,3.2,6,.3,1.5,4);prop('marble_bust_01',(10.2,.0,-4.0),.8);prop('gothic_statue',(12.3,0,-4.1),2.0)
# candles along the gallery: small pools of light to walk between
for x in(-5.4,0.2,5.3): candles(x,0,1.35,6,.25,1.5,4.2);
for x in(-8.3,2.0): candles(x,0,-1.3,5,.2,1.4,4)
for i in range(40): bone(R.uniform(-8.5,8.5),.03,R.uniform(-1.4,1.5),R.random()*6,R.uniform(.25,.45))
for i in range(9): skull(R.uniform(-8.5,8.5),0,R.choice([-1.3,1.35]),R.random()*6,1.1)
for i in range(6): rubble(R.uniform(-8,8),R.choice([-1.2,1.4]),.4,6,.25)
