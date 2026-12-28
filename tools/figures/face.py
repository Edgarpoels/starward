"""face.py <workdir> [character name in faces.json]: run after touch.py, before outer.js. Lays the face out flat (front.png), heals the outlined
blemishes and stray dark specks, paints it back, fills the gaps round the eyeballs and smooths the light over the skin."""
import sys,os,json,numpy as np
from PIL import Image,ImageDraw
D=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,D); from texels import texels
W=sys.argv[1]; spots=json.load(open(D+'/faces.json')).get(sys.argv[2],[]) if len(sys.argv)>2 else []
R=lambda f,t,n:np.fromfile(W+'/'+f,t).reshape(-1,n)
P,N,UV,I=R('P','<f4',3).copy(),R('N','<f4',3).copy(),R('UV','<f4',2),R('I','<u4',3).astype(int); part=np.fromfile(W+'/part','u1'); geo=np.fromfile(W+'/geo','<u4').astype(int)
im=np.asarray(Image.open(W+'/img0.jpg').convert('RGB')).astype(np.float32).copy(); S=im.shape[0]
h=part==2; zf=P[h][:,2].max()-.08; T=I[(h[I]&(P[I][:,:,2]>zf)).all(1)]
# --- eyeballs: loose round pieces about 3 cm across
lab=np.arange(geo.max()+1); E=np.concatenate([geo[T[:,[0,1]]],geo[T[:,[1,2]]]])
while True:
    m=np.minimum(lab[E[:,0]],lab[E[:,1]]); new=lab.copy(); np.minimum.at(new,E[:,0],m); np.minimum.at(new,E[:,1],m); new=new[new]
    if (new==lab).all(): break
    lab=new
vl=lab[geo]; used=np.unique(T); eyes=[]
for l in np.unique(vl[used]):
    v=used[vl[used]==l]; sz=np.ptp(P[v],0)
    if 100<len(v)<4000 and .02<sz[0]<.055 and .015<sz[1]<.045 and abs(P[v,0].mean()-np.median(P[h][:,0]))<.05: eyes.append(v)
isE=np.zeros(len(P),bool)
for v in eyes: isE[v]=True; print('eyeball',len(v),'points',(np.ptp(P[v],0)*1000).round(),'mm')
# --- flat picture
g=.0003; cx=np.median(P[h][:,0]); x0,y0=cx-.12,P[h][:,1].min(); nx,ny=int(.24/g),int((P[h][:,1].max()-y0)/g)+2; Z=np.full((ny,nx),-9.); A=np.zeros((ny,nx,3),np.float32)
for t in T:
    q=np.stack([(P[t,0]-x0)/g,(P[t,1]-y0)/g],1); lo=np.maximum(np.ceil(q.min(0)),0).astype(int); hi=np.minimum(np.floor(q.max(0)),[nx-1,ny-1]).astype(int); d=(q[1,1]-q[2,1])*(q[0,0]-q[2,0])+(q[2,0]-q[1,0])*(q[0,1]-q[2,1])
    if (hi<lo).any() or d<1e-9: continue
    gx,gy=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1)); a=((q[1,1]-q[2,1])*(gx-q[2,0])+(q[2,0]-q[1,0])*(gy-q[2,1]))/d; b=((q[2,1]-q[0,1])*(gx-q[2,0])+(q[0,0]-q[2,0])*(gy-q[2,1]))/d; c=1-a-b; m=(a>=-1e-6)&(b>=-1e-6)&(c>=-1e-6)
    w=np.stack([a[m],b[m],c[m]],1); z=w@P[t,2]; y,x=gy[m],gx[m]; k=z>Z[y,x]; y,x,w=y[k],x[k],w[k]; uv=w@UV[t]; Z[y,x]=z[k]; A[y,x]=im[(uv[:,1]*S).astype(int).clip(0,S-1),(uv[:,0]*S).astype(int).clip(0,S-1)]
def blur(X,s):
    r=int(3*s)+1; kn=np.exp(-.5*(np.arange(-r,r+1)/s)**2).astype(np.float32)
    for ax in(0,1):
        Y=np.zeros_like(X); 
        for i,k in enumerate(kn):
            o=i-r; a=[slice(None)]*X.ndim; b=[slice(None)]*X.ndim; a[ax]=slice(max(o,0),X.shape[ax]+min(o,0)); b[ax]=slice(max(-o,0),X.shape[ax]+min(-o,0)); Y[tuple(a)]+=X[tuple(b)]*k
        X=Y
    return X
M=(Z>-8).astype(np.float32); C=A.copy(); L=C.mean(2)
win=np.lib.stride_tricks.sliding_window_view(np.pad(np.where(M>0,L,np.nan),4,constant_values=np.nan),(9,9)).reshape(ny,nx,81)[:,:,::2]
with np.errstate(all='ignore'):
    import warnings; warnings.simplefilter('ignore'); med=np.nanmedian(win,2)
bad=(M==0)&(blur(M,2)>blur(np.ones_like(M),2)*.8)|(L<med-25); bad=blur(bad.astype(np.float32),.8)>.4                 # specks and pinholes
ok=(M>0)&~bad
def spread(ok,todo,ss):                                                                             # fill from whatever good paint is near, widening until every point is reached
    out=C.copy(); left=todo.copy()
    for s in ss:
        w=blur(ok.astype(np.float32),s); c=blur(C*ok[...,None],s)/np.maximum(w,1e-6)[...,None]; k=left&(w>.5); out[k]=c[k]; left&=~k
    return out
C=spread(ok,bad,(1.5,4,10)); mask=bad.astype(np.float32)
for p in spots:
    m=Image.new('L',(nx,ny)); ImageDraw.Draw(m).polygon([tuple(q) for q in p],fill=255); m=(np.asarray(m)[::-1]>0); lum=C.mean(2); ok=(M>0)&~m&(lum>105); F=C.copy(); F[~ok]=0; w=ok.astype(np.float32)
    ys,xs=np.where(m); a,b,c,d=max(ys.min()-40,0),ys.max()+40,max(xs.min()-40,0),xs.max()+40; f=F[a:b,c:d]; w=w[a:b,c:d]; fill=np.zeros_like(f); got=np.zeros(f.shape[:2],bool)
    for s in (3,6,12,24): ww=blur(w,s); k=~got&(ww>.8); fill[k]=(blur(f,s)/np.maximum(ww,1e-6)[...,None])[k]; got|=k
    fill=np.where(ok[a:b,c:d][...,None],C[a:b,c:d],fill); mm=m[a:b,c:d]; hold=ok[a:b,c:d][...,None]
    for _ in range(400): u=(np.roll(fill,1,0)+np.roll(fill,-1,0)+np.roll(fill,1,1)+np.roll(fill,-1,1))/4; fill=np.where(mm[...,None],u,fill)
    k=np.clip(blur(mm.astype(np.float32),2.5)/40-.0,0,1)[...,None] if False else mm[...,None]; C[a:b,c:d]=np.where(k,fill,C[a:b,c:d]); mask[a:b,c:d]=np.maximum(mask[a:b,c:d],mm)
kk=blur(np.ones((41,41),np.float32),1.5)[20,20]; soft=np.minimum(blur(mask,1.5)/kk*1.6,1)
Image.fromarray(np.concatenate([A,A*(1-soft[...,None])+C*soft[...,None]],1)[::-1].clip(0,255).astype('u1')).save(W+'/front.png')
ty,tx,tp=texels(P,UV,T,S); u,v=((tp[:,0]-x0)/g).round().astype(int).clip(0,nx-1),((tp[:,1]-y0)/g).round().astype(int).clip(0,ny-1); near=np.abs(Z[v,u]-tp[:,2])<.003; k=(soft[v,u]*near)[:,None]; im[ty,tx]=im[ty,tx]*(1-k)+C[v,u]*k
Image.fromarray(im.clip(0,255).astype('u1')).save(W+'/img0.jpg',quality=95)
# --- eyeballs a little wider than their sockets, tucked just behind the lids
for v in eyes:
    c=(P[v].max(0)+P[v].min(0))/2; r=np.linalg.norm((P[v,:2]-c[:2])/(np.ptp(P[v,:2],0)/2),axis=1); rim=np.clip((r-.75)/.25,0,1); P[v,:2]+=(P[v,:2]-c[:2])*(rim*.14)[:,None]; P[v,2]-=.0008*rim
# --- light: the bumps too small to be features go
fc=np.unique(T); fc=fc[~isE[fc]]; s=.0012/g; ok=blur(M,s); zs=blur(np.where(M>0,Z,0).astype(np.float32),s)/np.maximum(ok,1e-6); dy,dx=np.gradient(zs,g); u,v=((P[fc,0]-x0)/g).round().astype(int).clip(0,nx-1),((P[fc,1]-y0)/g).round().astype(int).clip(0,ny-1)
n=np.stack([-dx[v,u],-dy[v,u],np.ones(len(fc))],1); st=np.linalg.norm(n,axis=1); n/=st[:,None]; sk=C.mean(2)[v,u]>70; k=(.8*(np.abs(Z[v,u]-P[fc,2])<.002)*(st<1.8)*sk*(P[fc,1]>P[h][:,1].max()-.24))[:,None]; N[fc]=N[fc]*(1-k)+n*k; N/=np.linalg.norm(N,axis=1,keepdims=True)
P.astype('<f4').tofile(W+'/P'); N.astype('<f4').tofile(W+'/N'); print('face: specks',int(bad.sum()),'healed',int(mask.sum()))
