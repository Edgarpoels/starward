# Style 2, finished: continuous smooth walls with trim, one even floor, round pillars, whole arches
_n2,_rub,_ter,_lathe,_box=n2,rubble,terrain,lathe,box
WC=(.40,.46,.55);TC=(.62,.68,.76);DK=(.13,.15,.19);FC=(.50,.53,.60)
def scol(y=9,k=1): q=min(1.1,k);return (.62*q,.66*q,.72*q)
def lathe(m,c,prof,n=12,*a,**k):
    if m not in('ice','crystal') and n>=7: n=max(n,32)
    return _lathe(m,c,prof,n,*a,**k)
def box(m,c,s,ry=0,rx=0,rz=0,ch=.03,col=(1,1,1),jit=0,uvo=True,taper=1):
    if m=='slab': col=FC;rx=rz=0;jit=0;ch=.012
    _box(m,c,s,ry,rx,rz,max(ch,.035) if m in('stone','wood','panel') and min(s)>.15 else ch,col,0,uvo,taper)
def rubble(x,z,r,n,big=.55,y=0): _rub(x,z,r*.8,max(0,int(n*.22)),big*1.15,y)
def quad(m,pts,c,want):
    a=[pts[1][i]-pts[0][i] for i in range(3)];b=[pts[2][i]-pts[0][i] for i in range(3)]
    n=(a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
    poly(m,pts,[[0,1,2,3] if sum(n[i]*want[i] for i in range(3))>=0 else [3,2,1,0]],cf=c if callable(c) else None,c=c if not callable(c) else (1,1,1))
def wcol(q): k=.62+.38*min(1,max(0,q[1])/1.6);return tuple(c*k for c in WC)
def wall(p0,p1,hf,th=.7,ops=(),plaster=0,ch=.4,bl=.8,hmin=0,ends=True):
    global n2
    L=math.hypot(p1[0]-p0[0],p1[1]-p0[1]);dx,dz=(p1[0]-p0[0])/L,(p1[1]-p0[1])/L;ry=-atan2(dz,dx);nx,nz=-dz,dx;h2=th/2
    n2=lambda *a:.5
    S={0,L}|{i*.3 for i in range(1,int(L/.3)+1) if i*.3<L}
    for o,hw,sill,sp in ops: S|={o+hw*k/12 for k in range(-12,13)}
    S=sorted(s for s in S if -1e-6<=s<=L+1e-6);S=[s for i,s in enumerate(S) if i==0 or s-S[i-1]>1e-4]
    H=[max(.02,hf(s/L,s)) for s in S];n2=_n2
    P=lambda s,y,o:(p0[0]+dx*s+nx*o,y,p0[1]+dz*s+nz*o)
    def band(a,b,ya0,yb0,ya1,yb1):       # both faces between two heights
        if max(ya1-ya0,yb1-yb0)<.01: return
        cuts=[0,.5,1] if min(ya0,yb0)<.3 and max(ya1,yb1)>2 else [0,1]
        for i in range(len(cuts)-1):
            u,v=cuts[i],cuts[i+1];A0,A1=ya0+(ya1-ya0)*u,ya0+(ya1-ya0)*v;B0,B1=yb0+(yb1-yb0)*u,yb0+(yb1-yb0)*v
            for sg in(-1,1): quad('panel',[P(a,A0,sg*h2),P(b,B0,sg*h2),P(b,B1,sg*h2),P(a,A1,sg*h2)],wcol,(nx*sg,0,nz*sg))
    for i in range(len(S)-1):
        a,b=S[i],S[i+1];ha,hb=H[i],H[i+1];m=(a+b)/2;op=None
        for o,hw,sill,sp in ops:
            if abs(m-o)<hw and min(ha,hb)>sill+.05: op=(o,hw,sill,sp)
        if op:
            o,hw,sill,sp=op;ta=arch_h(max(-hw,min(hw,a-o))*.9999,hw,sp);tb=arch_h(max(-hw,min(hw,b-o))*.9999,hw,sp);ta,tb=min(ta,ha),min(tb,hb)
            if sill>0: band(a,b,0,0,sill,sill);quad('panel',[P(a,sill,-h2),P(b,sill,-h2),P(b,sill,h2),P(a,sill,h2)],TC,(0,1,0))
            band(a,b,ta,tb,ha,hb);quad('panel',[P(a,ta,-h2),P(b,tb,-h2),P(b,tb,h2),P(a,ta,h2)],TC,(0,-1,0))
            # smooth raised frame round the opening
            for sg in(-1,1): quad('trim',[P(a,ta,sg*(h2+.07)),P(b,tb,sg*(h2+.07)),P(b,tb+.2,sg*(h2+.07)),P(a,ta+.2,sg*(h2+.07))],TC,(nx*sg,0,nz*sg));quad('trim',[P(a,ta+.2,sg*(h2+.07)),P(b,tb+.2,sg*(h2+.07)),P(b,tb+.2,sg*h2),P(a,ta+.2,sg*h2)],TC,(0,1,0))
        else: band(a,b,0,0,ha,hb)
        # coping along the top
        if not(op and min(ta,tb)>=min(ha,hb)-.01):
            w=h2+.08;t=.16
            quad('trim',[P(a,ha+t,-w),P(b,hb+t,-w),P(b,hb+t,w),P(a,ha+t,w)],TC,(0,1,0))
            for sg in(-1,1): quad('trim',[P(a,ha-.04,sg*w),P(b,hb-.04,sg*w),P(b,hb+t,sg*w),P(a,ha+t,sg*w)],TC,(nx*sg,0,nz*sg))
    if ends:
        for s,h,d in((0,H[0],-1),(L,H[-1],1)): quad('panel',[P(s,0,-h2),P(s,0,h2),P(s,h,h2),P(s,h,-h2)],wcol,(dx*d,0,dz*d));quad('trim',[P(s,h-.04,-h2-.08),P(s,h-.04,h2+.08),P(s,h+.16,h2+.08),P(s,h+.16,-h2-.08)],TC,(dx*d,0,dz*d))
    for o,hw,sill,sp in ops:
        if min(H)>-1 and hf(o/L,o)>sp:
            for sd in(-1,1): m=o+sd*(hw+.09);q=P(m,0,0);_box('trim',(q[0],(sill+sp+.1)/2,q[2]),(.18,sp-sill+.1,th+.14),ry,ch=.02,col=TC)
            if sill>0: q=P(o,sill-.06,0);_box('trim',q,(2*hw+.5,.14,th+.3),ry,ch=.03,col=TC)
    # skirting with one unbroken light line, and slim piers
    cut=sorted([(0,0)]+[(o-hw-.18,o+hw+.18) for o,hw,sill,sp in ops if sill<.2]+[(L,L)])
    for (a0,a1),(b0,b1) in zip(cut,cut[1:]):
        a,b=a1,b0
        if b-a<.3: continue
        q=P((a+b)/2,.14,0);_box('trim',q,(b-a,.28,th+.14),ry,ch=.03,col=DK)
        if max(H)>1.6:
            for sg in(-1,1): q=P((a+b)/2,.31,sg*(h2+.045));_box('neon',q,(b-a-.06,.035,.035),ry,ch=.004,col=CY)
    k=max(1,round(L/3.0))
    for i in range(k+1):
        m=min(max(i*L/k,.25),L-.25)
        if L<2.9 or any(abs(m-o)<hw+.5 for o,hw,a,b in ops): continue
        h=min(H[min(range(len(S)),key=lambda j:abs(S[j]-m))] for _ in(0,))
        if h<2.6: continue
        q=P(m,h/2,0);_box('trim',q,(.42,h,th+.24),ry,ch=.05,col=(.34,.39,.47))
        for sg in(-1,1): q=P(m,h*.5,sg*(h2+.125));_box('neon',q,(.05,h*.62,.02),ry,ch=.004,col=AM if i%2 else CY)
def pillar(x,z,h,r=.48,cap=True,y0=0):
    if not cap: h=.85-y0 if y0==0 else .85-y0
    lathe('trim',(x,y0,z),[(r*1.5,0),(r*1.5,.2),(r*1.42,.27),(r*1.2,.32),(r*1.08,.42),(r*1.0,.46)],40,DK if 0 else (.34,.39,.47))
    if cap:
        lathe('trim',(x,y0,z),[(r,.4),(r*.94,h-.1),(r*1.0,h-.04),(r*1.12,h),(r*1.45,h+.38),(r*1.5,h+.44),(r*1.5,h+.66)],40,(.46,.52,.61))
        for i in range(4): a=i*pi/2+pi/4;neon((x+cos(a)*r*.97,y0+.6+(h-1.1)/2,z+sin(a)*r*.97),(.045,h-1.1,.045),-a,CY)
        for yy in(.55,h-.16): lathe('neon',(x,y0+yy,z),[(r*1.01,0),(r*1.01,.035)],40,CY,cap=False)
    else:
        lathe('trim',(x,y0,z),[(r,.4),(r,h-.08),(r*1.12,h-.04),(r*1.12,h+.05),(r*1.04,h+.08),(.01,h+.08)],40,(.46,.52,.61));lathe('neon',(x,y0+h-.16,z),[(r*1.015,0),(r*1.015,.05)],40,CY,cap=False)
def archspan(a,b,y,w=.5,frac=1,frm=0):
    if frac<1: return
    L=math.hypot(b[0]-a[0],b[1]-a[1]);dx,dz=(b[0]-a[0])/L,(b[1]-a[1])/L;nx,nz=-dz,dx;N=24;h=w/2;B=.07;d=.24
    sec=[(-h,-d+B),(-h+B,-d),(h-B,-d),(h,-d+B),(h,d-B),(h-B,d),(-h+B,d),(-h,d-B)]
    for sd in(-1,1):
        V=[];F=[]
        for i in range(N+1):
            t=i/N*pi/3;q=(L*cos(t)-L/2)*sd;yy=y+.05+L*sin(t)*.82;c,s=cos(t)*sd,sin(t)
            for o,e in sec: V.append((a[0]+dx*(L/2+q+c*e)+nx*o,yy+s*e,a[1]+dz*(L/2+q+c*e)+nz*o))
        for i in range(N):
            for k in range(8): j=(k+1)%8;f=[i*8+k,i*8+j,i*8+8+j,i*8+8+k];F.append(f if sd<0 else f[::-1])
        poly('trim',V,F,(.46,.52,.61))
def slabs(x0,x1,z0,z1,hole=None,s=1.0,chk=True,miss=.05,y=0,cols=None):
    nx=round((x1-x0)/s);nz=round((z1-z0)/s);sx,sz=(x1-x0)/nx,(z1-z0)/nz
    for i in range(nx):
        for j in range(nz):
            cx,cz=x0+(i+.5)*sx,z0+(j+.5)*sz
            if hole and hole(cx,cz): continue
            k=1.0 if (i+j)%2 else .93;_box('slab',(cx,y-.08,cz),(sx-.012,.16,sz-.012),ch=.01,col=tuple(q*k for q in FC))
def ann(m,r0,r1,y,h,col,n=96,a0=0,a1=2*pi):
    pr=[(r0,y-h),(r0,y-.02),(r0+.02,y),(r1-.02,y),(r1,y-.02),(r1,y-h)];V=[];F=[]
    for i in range(n+1):
        a=a0+(a1-a0)*i/n
        for r,yy in pr: V.append((r*cos(a),yy,r*sin(a)))
    for i in range(n):
        for k in range(5): F.append([i*6+k,i*6+k+1,i*6+7+k,i*6+6+k])
    m,col=restyle(m,col);poly(m,V,F,col)
_aw=archspan
def archspan(a,b,y,w=.5,frac=1,frm=0):
    _aw(a,b,y,w,frac,frm)
    if frac>=1: L=math.hypot(b[0]-a[0],b[1]-a[1]);_box('trim',((a[0]+b[0])/2,y+.05+L*.866*.82-.02,(a[1]+b[1])/2),(.34,.62,w+.08),-atan2(b[1]-a[1],b[0]-a[0]),ch=.05,col=(.50,.56,.65))
def glass(x,z,w,sill,spring,col,ax='x',broken=.3):       # a whole leaded window
    N=[-w+2*w*i/4 for i in range(5)];yy=sill;k=0;C=[CY,(.08,.30,.75),(.10,.55,.85),AM,(.95,.32,.12),(.25,.9,.7)]
    while yy<spring+w*1.74:
        for i in range(4):
            c=tuple(q*R.uniform(.55,.95) for q in C[(i*2+k*3+R.randint(0,1))%6]);s=6;a,b=N[i],N[i+1]
            for j in range(s):
                u,v=a+(b-a)*j/s,a+(b-a)*(j+1)/s;e=.9999;ta=min(yy+.45,arch_h(max(-w*e,min(w*e,u)),w,spring));tb=min(yy+.45,arch_h(max(-w*e,min(w*e,v)),w,spring))
                if ta<=yy and tb<=yy: continue
                poly('glass',[(x+u,yy,z),(x+v,yy,z),(x+v,max(yy,tb),z),(x+u,max(yy,ta),z)],[[0,1,2,3]],c)
        if arch_h(0,w,spring)>yy>sill: hh=w*.98 if yy<spring else max(.02,sqrt(max(0,4*w*w-(yy-spring)**2))-w);_box('dark',(x,yy,z+.02),(2*hh,.035,.05),ch=.005,col=(.04,.05,.07))
        yy+=.45;k+=1
    for i in(1,2,3): h=arch_h(N[i],w,spring)-sill;_box('dark',(x+N[i],sill+h/2,z+.02),(.04,h,.05),ch=.005,col=(.04,.05,.07))
