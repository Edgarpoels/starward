import numpy as np, wave, subprocess, sys, os
ROOT=os.path.abspath(os.path.join(os.path.dirname(__file__),"../../..")); os.chdir(os.environ.get("TRAILER","/tmp/starward/trailer"))
R=48000; BAR=2.4; B=BAR/4; N=int(R*51.0); A=ROOT+"/assets/audio/"
rng=np.random.default_rng(7); dry=np.zeros((N,2)); wet=np.zeros((N,2)); duck=np.ones(N)
def load(p):
    r=subprocess.run(["ffmpeg","-loglevel","error","-i",A+p,"-f","f32le","-ac","2","-ar",str(R),"-"],capture_output=True).stdout
    x=np.frombuffer(r,np.float32).reshape(-1,2).astype(float); return x/max(1e-6,abs(x).max())
def put(x,t,g,pan=0.,w=.25,bus=None):
    if x.ndim==1: x=np.stack([x*(1-max(0,pan)),x*(1+min(0,pan))],1)
    i=int(t*R); n=min(len(x),N-i)
    if n<=0: return
    dry[i:i+n]+=x[:n]*g*(1-w); wet[i:i+n]+=x[:n]*g*w
def tt(d): return np.arange(int(R*d))/R
def f(m): return 440*2**((m-69)/12)
def lp(x,c):
    X=np.fft.rfft(x); q=np.fft.rfftfreq(len(x),1/R); return np.fft.irfft(X/np.sqrt(1+(q/c)**6),len(x))
def hp(x,c): return x-lp(x,c)
def saw(fr,t,k=14): return sum(np.sin(2*np.pi*fr*h*t)/h for h in range(1,k))
def kick(): t=tt(.45); return np.sin(2*np.pi*(46*t+ 9*(1-np.exp(-t*28))))*np.exp(-t*8)
def tom(p=70): t=tt(.8); return (np.sin(2*np.pi*(p*t+5*(1-np.exp(-t*18))))+.25*lp(rng.normal(size=len(t)),900)*np.exp(-t*25))*np.exp(-t*5)
def snare(): t=tt(.3); return hp(rng.normal(size=len(t)),1200)*np.exp(-t*16)*.5+np.sin(2*np.pi*190*t)*np.exp(-t*25)*.6
def hat(): t=tt(.07); return hp(rng.normal(size=len(t)),7000)*np.exp(-t*70)
def boom(): t=tt(3.2); return np.sin(2*np.pi*(33*t+14*(1-np.exp(-t*7))))*np.exp(-t*1.5)+.35*lp(rng.normal(size=len(t)),500)*np.exp(-t*4)
def riser(d): t=tt(d); return hp(rng.normal(size=len(t)),1500)*(t/d)**3*.5+np.sin(2*np.pi*(200*t+300*t*t/d))*(t/d)**3*.15
# chords: Dm Bb F C / Gm ... roots and triads
CH={'Dm':(38,[62,65,69]),'Bb':(34,[58,62,65]),'F':(41,[60,65,69]),'C':(36,[60,64,67]),'Gm':(31,[58,62,67]),'A':(33,[57,61,64]),'D':(38,[62,66,69])}
P=['Dm','Bb','Dm','Bb','F','C','Dm','Bb','F','C','Dm','Bb','F','C','Gm','Bb','Dm','A','Bb','D','D']
kk,sn,hh=kick(),snare(),hat()
for b,c in enumerate(P):
    t0=b*BAR; root,tri=CH[c]; big=10<=b<=17; mid=2<=b<10
    # strings
    d=BAR+.5 if b<19 else 5; t=tt(d); env=np.minimum(1,t/.35)*np.minimum(1,(d-t)/.5)
    for m in tri+[tri[0]+12]:
        x=sum(saw(f(m)*(1+q),t,9) for q in(-.004,.003,.006)); x=lp(x,2600 if big or b>=18 else 1100)*env
        put(x,t0,.022 if big or b>=18 else .016,pan=(m%5-2)*.2,w=.5)
    # bass
    if b>=2 and b<18:
        for e in range(8):
            t=tt(B/2*.95); x=lp(saw(f(root),t,8),500 if mid else 800)*np.exp(-t*4); put(x,t0+e*B/2,.17 if big else .11,w=.03)
    else:
        t=tt(BAR if b<20 else 3); put(np.sin(2*np.pi*f(root)*t)*np.minimum(1,t/.1)*np.minimum(1,(t[-1]-t)/.4),t0,.16,w=.1)
    # arpeggio
    if b>=2 and b<18:
        seq=[0,1,2,3,2,1,2,3]*2
        for e in range(16):
            m=(tri+[tri[0]+12])[seq[e]]+12; t=tt(.35); x=(np.sin(2*np.pi*f(m)*t)+.35*np.sin(4*np.pi*f(m)*t))*np.exp(-t*11)
            put(x,t0+e*B/4,.045 if mid else .06,pan=.5 if e%2 else -.5,w=.35)
    # tune: horn line
    TUNE={4:[(0,69,2),(2,72,2)],5:[(0,67,3),(3,64,1)],6:[(0,65,2),(2,69,2)],7:[(0,74,3.8)],10:[(0,74,2),(2,77,2)],11:[(0,77,3),(3,74,1)],12:[(0,72,2),(2,77,2)],13:[(0,79,3.8)],14:[(0,79,2),(2,82,2)],15:[(0,81,2),(2,77,2)],16:[(0,74,2),(2,77,2)],17:[(0,76,3.8)],18:[(0,77,4)],19:[(0,78,8)]}
    for s,m,l in TUNE.get(b,[]):
        d=l*B+.25; t=tt(d); v=1+.004*np.sin(2*np.pi*5*t)*np.minimum(1,t/.5)
        x=lp(saw(f(m-12),t*1.0,10)*1.0+.6*saw(f(m)*1.002,t,6),1900)*np.minimum(1,t/.06)*np.minimum(1,(d-t)/.2)
        put(x,t0+s*B,.07 if big or b>=18 else .05,w=.45)
    # drums
    if mid and b>=4:
        for e in(0,2): put(kk,t0+e*B,.45,w=.05)
        for e in range(8): put(hh,t0+e*B/2,.05+.03*(e%2),pan=.3)
    if mid and b<4: put(tom(60),t0,.4); put(tom(75),t0+3*B,.25)
    if big:
        for e in range(4): put(kk,t0+e*B,.55,w=.05)
        for e in(1,3): put(sn,t0+e*B,.32,w=.25)
        for e in range(16): put(hh,t0+e*B/4,.05 if e%4 else .09,pan=.3 if e%2 else -.3)
        for e in(1.5,2.75,3.5): put(tom(85),t0+e*B,.22,w=.3)
for t,g in((0,.7),(2*BAR,.55),(4*BAR,.45),(10*BAR,.9),(15*BAR,.6),(18*BAR,.75),(19*BAR,.95)): put(boom(),t,g,w=.3)
for t,d in((2*BAR,2),(4*BAR,2),(10*BAR,3),(18*BAR,1.5),(19*BAR,2.2)): put(riser(d),t-d,.33,w=.3)
for i in range(6): put(tom(60+6*i),10*BAR-B*1.5+i*B/4,.2+.05*i)
for m,t in((86,45.9),(81,46.5),(78,47.1),(74,47.7)):
    try: put(load("amb/bell_%d.wav"%m),t,.12,w=.5)
    except Exception as e: print(e)
# hall reverb
L=int(R*2.6); t=np.arange(L)/R
for c in(0,1):
    ir=lp(rng.normal(size=L),5000)*np.exp(-t*2.4); ir/=np.sqrt((ir**2).sum()); n=N+L
    wet[:,c]=np.fft.irfft(np.fft.rfft(wet[:,c],n)*np.fft.rfft(ir,n),n)[:N]*.9
x=dry+wet; x=np.tanh(x*1.25/ np.percentile(abs(x),99.8)*.75); x*=.89/abs(x).max()
fade=np.clip((50.4-np.arange(N)/R)/1.6,0,1); x*=fade[:,None]
w=wave.open("score.wav","wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(R); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
