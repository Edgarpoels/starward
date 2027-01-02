SUN=(.22,.95,1.05)
def far(t,s):
    x=-17+s;h=6.7
    u=min(1,max(0,(abs(x-3.6)-.9)/2.0));return 2.6+(h-2.6)*u*u*(3-2*u)          # a breach where the roof came down
WX=[-10.2,-5.2,-.6,7.6,11.2];COL=[(.45,.6,1),(1,.55,.3),(.5,.8,.7),(1,.5,.35),(.55,.55,1)]
wall((-17,-7.5),(13,-7.5),far,.8,[(x+17,.85,1.7,4.1) for x in WX],plaster=.47)
for x,c in zip(WX,COL):
    glass(x,-7.5,.85,1.7,4.1,c,broken=0);beam_window(x,-7.3,.75,1.7,5.3,SUN,tuple(.75*q for q in c),1)
def near(t,s): return .95
wall((-17,7.5),(13,7.5),near,.8,[],plaster=.3)
def west(t,s): z=-7.5+s;u=min(1,max(0,(z-2.0)/4.5));return 6.7-5.75*u*u*(3-2*u)
wall((-17,-7.5),(-17,7.5),west,.9,[(7.5,1.6,0,2.6)],plaster=.3)
def eastN(t,s): return 6.7
wall((13,-7.5),(13,-4.4),eastN,.8,plaster=.4);wall((13,4.4),(13,7.5),lambda t,s:.95,.8)
pts=[(13+4.6*cos(a),4.4*sin(a)) for a in [-pi/2+pi*i/5 for i in range(6)]]
for i in range(5):
    a,b=pts[i],pts[i+1];L=math.hypot(a[0]-b[0],a[1]-b[1]);h=([6.7,6.7,6.7,4.6,.95][i],[6.7,6.7,4.6,.95,.95][i])
    wall(a,b,lambda t,s,h=h:h[0]+(h[1]-h[0])*t*t*(3-2*t),.7,[(L/2,.6,1.5,4.3)] if i<3 else [],plaster=.4)
    if i<3:
        m=((a[0]+b[0])/2,(a[1]+b[1])/2);poly('glassw',[(a[0]*.72+b[0]*.28,1.5,a[1]*.72+b[1]*.28),(a[0]*.28+b[0]*.72,1.5,a[1]*.28+b[1]*.72),(a[0]*.28+b[0]*.72,4.6,a[1]*.28+b[1]*.72),(m[0],5.3,m[1]),(a[0]*.72+b[0]*.28,4.6,a[1]*.72+b[1]*.28)],[[0,1,2,3,4]],([(.3,.4,.8),(.8,.42,.2),(.3,.4,.8)] if STY==1 else [CY,(.1,.4,.7),CY] if STY==2 else [VI,TE,VI])[i])
# bell tower behind, and its fallen bell
for p,q in(((-17,-12.5),(-11.8,-12.5)),((-17,-12.5),(-17,-7.5)),((-11.8,-12.5),(-11.8,-7.5))): wall(p,q,lambda t,s:8.2,.8,[(2.55,.7,5.6,7.0)])
PX=[-11.5,-7,-2.5,2,6.5]
for i,x in enumerate(PX): pillar(x,-4,4.3)
for i,h in enumerate([1.3,.7,2.0,.6,1.5]): pillar(PX[i],4,h,cap=False)
for i in(0,1,2,3): archspan((PX[i],-4),(PX[i+1],-4),5.0,.62)
archspan((6.5,-4),(13,-4.4),5.0,.62,.0);archspan((-17,-4),(-11.5,-4),5,.62)
for i in(0,1,2,4): archspan((PX[i],-4),(PX[i],4),5.0,.5,[.3,.2,.26,0,.34][i])
for i in range(5): archspan((PX[i],-7.3),(PX[i],-4),4.9,.4)
STAIR=lambda x,z:9.2<x<12.4 and -7<z<-5
slabs(-17,8.7,-7,7,miss=.05);slabs(8.7,13,-7,7,STAIR,miss=.02);slabs(13,17,-4,4,lambda x,z:(x-13)**2+z*z>18,miss=0)
# chancel steps, altar, cross
_box('trim',(8.95,.09,.1),(.7,.18,8.7),ch=.03,col=(.46,.52,.61));_box('trim',(9.35,.18,.1),(.5,.36,8.7),ch=.03,col=(.46,.52,.61))
for xx,yy in((8.59,.1),(9.09,.27)): _box('neon',(xx,yy,.1),(.02,.03,8.4),ch=.004,col=CY)
slabs(9.5,13.5,-4,5,lambda x,z:z>4.5,y=.36,miss=.03,cols=[(.9,.72,.58),(.55,.20,.16)]);slabs(13.5,17,-4,4,lambda x,z:(x-13)**2+z*z>16,y=.36,miss=0,cols=[(.9,.72,.58),(.55,.20,.16)])
for k in range(5): box('stone',(8.9+1.1+k*0+.0,.42,0),(.01,.01,.01))
box('stone',(13.2,.85,0),(1.1,.95,2.7),col=(.95,.84,.74),ch=.04);box('stone',(13.2,1.39,0),(1.4,.16,3.1),col=(1,.9,.8),ch=.04);box('cloth',(13.2,1.485,0),(1.43,.03,1.3),col=(.55,.08,.08),ch=.01);box('cloth',(12.49,1.1,0),(.02,.75,1.3),col=(.55,.08,.08),ch=.005)
box('wood',(15.9,2.5,0),(.26,4.4,.26),rz=.05,col=(.55,.38,.28));box('wood',(15.85,3.6,0),(.24,.26,2.3),rx=.07,col=(.55,.38,.28))
prop('brass_candleholders',(13.2,1.5,-.95),.5);prop('brass_candleholders',(13.2,1.5,.95),.5);prop('book_encyclopedia_set_01',(13.1,1.5,.35),.2,1.2);prop('brass_goblets',(13.1,1.5,-.35),.2)
for z in(-1.2,-.8,.8,1.2): candle(13.3,1.48,z,.22)
light((13.0,2.5,0),(1,.62,.3),3.2,7,True)
for z in(-2.6,2.6): lathe('stone',(11,.36,z),[(.3,0),(.14,.1),(.12,1.1),(.28,1.25)],8,scol(9,1.1));candles(11,1.62,z,7,.2,1.1,4)
# stairs down to the catacombs: the way on, warm light coming up
for k in range(9): box('stone',(12.2-k*.33,-.16-k*.24,-6),(.34,.24,1.9),col=scol(9,.95))
for z in(-7.05,-4.95): box('stone',(10.8,-1.2,z),(3.4,2.4,.12),col=scol(1,.8),ch=.02);box('stone',(10.8,.16,z),(3.5,.34,.28),col=scol(9,1.2))
box('stone',(9.1,-1.2,-6),(.1,2.4,2),col=scol(1,.6));light((9.9,-.6,-6),(1,.5,.18),5,5.5);prop('large_iron_gate',(12.75,0,-6.2),1.7,pi/2+.9)
# pews
for i in range(11):
    x=-10.6+i*1.5
    for sd in(-1,1):
        if (i,sd) in((6,1),(7,1),(5,1),(0,1),(10,-1)): continue
        t=R.random();z=sd*2.15
        if t<.22: pew(x+R.uniform(-.3,.3),z+R.uniform(-.3,.3),2.5,R.uniform(-.5,.5))
        elif t<.34: pew(x,z,2.5,R.uniform(-.3,.3),0,-1.45,y=.35)
        else: pew(x,z,2.5,R.uniform(-.05,.05))
pew(-1.3,2.9,2.5,.9,.25,0);pew(1.4,1.4,1.5,2.2,0,1.5,y=.3)
for i in range(5): box('wood',(R.uniform(-2.5,2.5),.06+R.random()*.1,R.uniform(.6,4.6)),(R.uniform(.4,1.4),.05,.12),R.random()*6,rz=R.uniform(-.1,.1),col=(.6,.42,.32),ch=.01)
# roof timbers that came down through the breach
for p,s,a in(((3.2,1.5,-3.6),6.5,(.7,0,.42)),((4.6,1.1,-2.2),5.5,(1.5,0,.33)),((2.2,.8,-4.6),4.5,(.2,0,.25)),((5.4,.5,-5.2),4,(2.3,0,.12))): box('wood',p,(s,.3,.26),*a,col=(.50,.36,.28),ch=.03)
rubble(3.6,-6.2,2.6,120,.75);rubble(2.2,-3.6,1.5,36,.5);rubble(-.2,4.6,1.3,24,.45);rubble(6.6,4.6,1.1,20,.45);rubble(-7,4.4,1,14,.4);rubble(-15,5.6,1.5,22,.5);rubble(12,6,1.2,18,.5)
for i in range(12): rubble(R.uniform(-16,12),R.uniform(-6.8,6.8),.3,1,.2)
# the bell, where it fell
lathe('bronze',(-13.3,.62,2.2),[(1.02,0),(1.0,.08),(.86,.22),(.72,.6),(.64,1.0),(.5,1.22),(.2,1.34),(.14,1.5)],22,(.36,.27,.17),ry=.4,rx=.35,rz=.75);rubble(-13.0,2.6,1.1,22,.32);box('wood',(-12.3,.35,3.6),(2.6,.24,.24),.5,col=(.5,.36,.28))
# font, statues, candles that someone still lights
lathe('stone',(-13.6,0,-4.6),[(.75,0),(.75,.14),(.42,.2),(.3,.5),(.34,.72),(.72,.95),(.76,1.12),(.62,1.12),(.5,1.0)],8,scol(9,1.2));lathe('sand',(-13.6,1.0,-4.6),[(.55,0),(.3,.08),(.01,.12)],10)
for x in(-7.7,-2.9): box('stone',(x,.35,-6.6),(1.1,.7,1.0),col=scol(9,1.15),ch=.05);prop('gothic_statue',(x,.7,-6.6),2.2);candles(x,0.0,-6.1,13,.5,1.7,4.5);
prop('marble_bust_01',(9.0,.0,-3.2),.7,.6);candles(-7.7,1.02,-6.5,3,.25,0,1)
prop('Chandelier_02',(-4.6,.12,.0),1.5,.4,0,.32);prop('lion_head',(-16.45,2.4,-3.6),.8,pi/2)
# the settlers: helmets on the pews, air tanks and pipes, the pressure door
for p in((-9.1,.49,-1.6),(-6.1,.49,2.4),(-4.6,.49,-2.9),(1.4,.49,-1.5),(4.4,.49,2.2)): helmet(*p,pi/2+R.uniform(-.4,.4))
helmet(13.1,1.5,.75-.3,-pi/2)
V=[];F=[];N=40
for i in range(N+1):
    a=-.9+(pi+1.8)*i/N;c,s=cos(a),sin(a)
    for r,X in((1.55,-.3),(1.5,-.24),(1.5,.24),(1.55,.3),(1.95,.3),(2.02,.22),(2.02,-.22),(1.95,-.3)): V.append((-16.3+X,1.5+r*s,-r*c))
for i in range(N):
    for k in range(8): q=(k+1)%8;F.append([i*8+k,i*8+q,i*8+8+q,i*8+8+k])
poly('trim',V,F,(.60,.62,.66));V=[];F=[]
for i in range(N+1):
    a=-.6+(pi+1.2)*i/N
    for r in(1.72,1.80): V.append((-15.985,1.5+r*sin(a),-r*cos(a)))
for i in range(N): F.append([i*2,i*2+1,i*2+3,i*2+2])
poly('neon',V,F,AM)
for k,(x,z) in enumerate(((-15.9,-3.0),(-15.9,-3.5),(-15.5,-3.25))): prop('propane_tank',(x,0,z),.95,k)
for y in(.35,.6): lathe('metal',(-10.2,y,-6.98),[(.05,-5.6),(.05,5.6)],8,(.5,.42,.38),0,0,pi/2)
lathe('trim',(-14.9,1.45,4.3),[(1.35,-.12),(1.45,-.06),(1.45,.06),(1.35,.12),(1.1,.12),(1.05,.07),(.3,.07),(.28,.16),(.01,.16)],48,(.46,.52,.61),.5,1.25);lathe('neon',(-14.85,1.5,4.42),[(.8,0),(.8,.03)],48,AM,.5,1.25,cap=False);prop('caged_hanging_light',(-16.2,3.0,2.9),.5)
prop('wooden_crate_01',(-15.6,0,-6.3),.75,.3);prop('wooden_crate_01',(-14.7,0,-6.5),.6,1.0);prop('Lantern_01',(-15.6,.76,-6.3),.4);light((-15.3,1.5,-5.6),(1,.66,.35),1.6,4.5)
prop('kite_shield',(-16.4,1.1,-5.4),.95,pi/2);prop('wooden_candlestick',(8.3,0,3.4),1.1);prop('dry_branches_medium_01',(5.5,.1,5.6),.5)
# red sand: outside, and blown in through the door and the breach
def inside(x,z): return -17<x<13 and -7.4<z<7.4 or (x-13)**2+(z*1.04)**2<20 and x>=13
def sh(x,z):
    g=.35*n2(x*.35,z*.35,1)+.1*n2(x*1.3,z*1.3,2)
    if inside(x,z):
        d=max(0,1-math.hypot((x+16.6)*.42,z*.62)/2.1)*1.0+max(0,1-math.hypot((x-3.8)*.5,(z+7.3)*.62)/1.9)*1.15
        d=max(d,max(0,1-(7.4-z)/1.5)*.42*n2(x*.5,7),max(0,1-(z+7.3)/1.0)*.3*n2(x*.6,8),max(0,1-math.hypot(x+15.8,(z-6.6)*.8)/2.6)*.6)
        return -.16+d*(.8+.4*g)+.12*n2(x*.8,z*.8,5)*(1 if d>.05 else .3) - (3 if STAIR(x,z) or x>8.5 and abs(z)<4.3 and d<.05 else 0)
    return .0+g+.5*max(0,(abs(z)-9)*.06)
terrain('sand',-24,24,-16,14,.3,sh)
for p,h in(((-20,0,5),1.5),((-21,0,-5),2.2),((-9,0,-10.5),1.3),((3,.1,-10.5),1.8),((19.5,.1,5.5),1.9),((8,0,10.2),1.0),((-6,0,10),.8),((15.5,0,-10),2.4)): prop(R.choice(['boulder_01','namaqualand_boulder_03']),p,h,R.random()*6)
for x in(-20.6,-19.4,-21.6): 
    z=1.9+abs(x+20)*.9;box('metal',(x,.75,z),(.08,1.1,.08),col=(.6,.6,.62));box('metal',(x,1.0,z),(.5,.08,.08),col=(.6,.6,.62));helmet(x,1.28,z,.5);rubble(x,z+.1,.5,9,.2,.1)
light((-18.6,2.2,0),(1,.75,.6),2.0,7)

terrain('hill',-70,70,-90,-15.6,1.2,lambda x,z:.1+.5*n2(x*.2,z*.2,1)+max(0,-z-17)*.05+(max(0,-z-22)*.35*n2(x*.05,z*.05,6))**1.15)
terrain('hill',-70,-22.5,-15.8,30,1.2,lambda x,z:-1.0*max(0,min(1,(x+27)/3))+.15+.5*n2(x*.2,z*.2,1)+max(0,-x-25)*.12*n2(x*.1,z*.1,6));terrain('hill',22.8,70,-15.8,30,1.2,lambda x,z:-1.0*max(0,min(1,(27-x)/3))+.15+.5*n2(x*.2,z*.2,1)+max(0,x-25)*.12*n2(x*.1,z*.1,6))

light((10.9,.9,-5.6),(1,.55,.2),3.2,4.5)

for a,b in((-70,-22),(22,70)): terrain('hill',a,b,-17,30,2,lambda x,z:.02)
