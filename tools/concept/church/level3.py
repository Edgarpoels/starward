# the drowned crypt: a round hall, black water, and ice breaking in from outside
def ins(x,z): return math.hypot(x,z)<7.6 or (-15<x<-6.5 and -2.2<z<2.2)
N=30
for i in range(N):
    a0,a1=2*pi*i/N,2*pi*(i+1)/N;am=(a0+a1)/2
    if abs((am-pi+pi)%(2*pi)-pi)<.28: continue
    far=-sin(am);HH=lambda a:.95+3.5*(lambda u:u*u*(3-2*u))(min(1,max(0,(-sin(a)+.25)/.5)))*(1 if not -1.25<(a if a<pi else a-2*pi)<-.0 else max(0,min(1,(-.95-(a-2*pi))/.3)) if a>pi else 1);h=HH(am)
    r=8.0;a0-=.012;a1+=.012;wall((r*cos(a0),r*sin(a0)),(r*cos(a1),r*sin(a1)),lambda t,s,a=a0,b=a1:HH(a+(b-a)*t),.8,[(.83,.5,.9,2.2)] if far>.3 and i%2==0 and h>4 else [],plaster=0,ends=abs(am-.3)<.15 or abs(am-5.98)<.15)
    if far>.3 and i%2==0 and h>4: 
        x,z=8.3*cos(am),8.3*sin(am);box('stone',(x,1.9,z),(.2,2.6,1.7),-am,col=(.13,.15,.17));helmetq=(7.9*cos(am),.9,7.9*sin(am));helmet(*helmetq,-am-pi/2);candle(helmetq[0]-.3,.9,helmetq[2]+.05,.2);light((7.3*cos(am),1.5,7.3*sin(am)),(1,.6,.28),1.0,3)
for z,far in((-2.55,1),(2.55,0)): wall((-15,z),(-7.2,z),(lambda t,s:3.5) if far else (lambda t,s:.95),.7)
wall((-15.35,-2.9),(-15.35,2.9),lambda t,s:3.5-2.55*t*t*(3-2*t),.7)
terrain('rock',-26,26,-20,18,.25,lambda x,z:.6+.22*n2(x*.5,z*.5,2)+.25*max(0,-z-9.5),skip=lambda x,z:math.hypot(x,z)<8.6 or (-15.6<x<-6 and -2.9<z<2.9) or ((x-10.8)/4.9)**2+((z+4.6)/3.3)**2<1,cf=lambda q:tuple(c*(.8+.4*n2(q[0]*.6,q[2]*.6,3)) for c in (.15,.18,.22)))
# water, floor under it
poly('water',[(-16,-.34,-9),(16,-.34,-9),(16,-.34,9),(-16,-.34,9)],[[0,3,2,1]],(.05,.20,.26),uvf=lambda i:[(0,0),(8,0),(8,4.5),(0,4.5)][i])
terrain('flag',-16,16,-9.5,9,.8,lambda x,z:-1.0+.1*n2(x,z),skip=lambda x,z:not(ins(x,z) or x>6 and z<0),cf=lambda q:(.34,.5,.56))
def ring(r0,r1,y,n,c=(1,1,1),hh=.3,skip=None): 
    ann('slab',r0,r1,y,hh,(.50,.53,.60) if r1-r0>.6 else (.34,.39,.47))
    for i in range(n if r1-r0>.9 else 0): a=i*2*pi/n;_box('dark',((r0+r1)/2*cos(a),y+.001,(r0+r1)/2*sin(a)),(r1-r0-.06,.006,.016),-a,ch=.001,col=(.05,.06,.08))
ann('trim',7.9,8.75,.97,.6,(.34,.39,.47),96,.28,pi*2-1.25)
SL=(.50,.56,.60);ring(6.3,7.6,0,40,SL,1.0,lambda a:.9<a<1.35 or 4.0<a<4.3);ring(3.5,3.95,-.05,30,(.60,.66,.70),.9);ring(2.3,3.5,.12,24,SL,1.0);ring(1.2,2.3,.12,16,SL,1.0);lathe('trim',(0,-.5,0),[(1.2,0),(1.2,.62)],16,SL);ring(1.75,2.3,.3,18,(.66,.72,.75),.3);lathe('trim',(0,0,0),[(1.8,0),(1.8,.3)],20,(.6,.66,.7))
i=0;x=-14.8
while x<-7.2:
    for z in(-1.65,-.55,.55,1.65): 
        k=1;box('slab',(x+.5,-.5,z),(.98,1.0,1.06),0,R.uniform(-.02,.02),R.uniform(-.02,.02),col=tuple(q*k for q in SL),ch=.03)
    x+=1
for k in range(4): 
    k2=R.uniform(.9,1.1);box('slab',(-6.05+k*.72,-.45,0),(.715,.95,1.9),0,col=tuple(q*k2 for q in(.6,.66,.7)),ch=.04)       # the causeway
for (x,z) in((3.9,3.6),(4.6,4.2),(5.3,4.7)): box('slab',(x,-.45,z),(.8,.8,.8),R.random(),col=SL,ch=.05)
# the ring of pillars
PP=[]
for i in range(8):
    a=pi/8+i*pi/4;x,z=5.1*cos(a),5.1*sin(a);h=3.3 if z<0 else [.8,1.5,.6,1.1][i%4];PP.append((x,z));pillar(x,z,h+.6,.36,cap=z<0,y0=-.7)
for i in range(4,7): archspan(PP[i],PP[i+1],3.35,.5)
for i in(4,5,6,7): archspan(PP[i],(-PP[i][0]*.6,-PP[i][1]*.6),3.1,.36,[.28,.34,.3,.24][i-4])
# the founder's tomb: the thing you came for
sarcoph(0,0,.0,0,.3,.95);prop('brass_candleholders',(-1.55,.3,-.75),.9);prop('brass_candleholders',(1.55,.3,-.75),.9);helmet(-.95,1.65,0,pi/2,(.95,.93,.88));prop('kite_shield',(.0,.32,.72),.85,0,-.25);prop('treasure_chest',(1.75,.3,.55),.55,-.5);prop('book_encyclopedia_set_01',(1.1,1.42,.3),.18)
candles(0,.3,-1.15,14,.6,3.4,6,True);candles(-1.5,.3,.95,7,.3,1.6,4);light((0,3.6,1.2),(1,.78,.5),2.2,6)
for a in(3.9,5.5): prop('gothic_statue',(6.9*cos(a),0,6.9*sin(a)),2.3,-a-pi/2)
prop('large_castle_door',(-14.8,0,0),2.9,pi/2);prop('lion_head',(-10.5,1.6,-2.1),.9);candles(-10.5,0,-1.7,8,.4,2.2,4.5);candles(-13.5,0,1.6,5,.25,1.4,4)
# the ice: it broke the wall and keeps growing
def shard(x,z,h,r,ry,lean,y=-.9): 
    c=R.uniform(.75,1);lathe('ice',(x,y,z),[(r,0),(r*1.1,h*.35),(r*.75,h*.8),(.01,h)],6,(.45*c,.78*c,.95*c),ry,lean*cos(ry),lean*sin(ry))
for i in range(95):
    t=R.random()**.8;x=14.2-t*9.2;z=-4.4+R.uniform(-1,1)*(3.4-1.9*t);h=(1-t)*3.4+R.uniform(.4,1.3);shard(x,z,h,R.uniform(.16,.48)*(1.3-.6*t),R.random()*6,R.uniform(-.55,.55))
for i in range(30): a=-R.uniform(.2,1.15);r=R.uniform(5.6,7.6);shard(r*cos(a),r*sin(a),R.uniform(.5,1.2),.13,R.random()*6,R.uniform(-.5,.5),-.4)
for i in range(22): x,z=R.uniform(1.5,6),R.uniform(-5.5,-1.5);lathe('ice',(x,-.36,z),[(R.uniform(.2,.6),0),(.3,.07)],6,(.6,.85,.95),R.random()*6)
rubble(6.6,-4.2,1.5,34,.6,-.3);light((11,2.6,-4.6),(.35,.75,1),7,8,True);light((6.2,1.6,-3.2),(.35,.75,1),3.2,6);light((7.5,.4,2.5),(.3,.6,.8),1.4,5)
for i in range(26): bone(7*cos(i*.5)+R.uniform(-.4,.4),.03,7*sin(i*.5)+R.uniform(-.3,.3),R.random()*6)
for i in range(9): a=R.uniform(.2,6);skull(7.2*cos(a),0,7.2*sin(a),R.random()*6,1.15)
pew(-1.9,5.0,2.2,.5,.15,-.25,-.55);prop('wooden_crate_01',(3.0,-.62,5.6),.6,.5,.2,.15);prop('wooden_crate_01',(-4.2,-.6,-3.4),.5,1,.1,.3);box('wood',(-3.0,-.33,4.0),(2.4,.08,.3),.8,col=(.5,.4,.33))
