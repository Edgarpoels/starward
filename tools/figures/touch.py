"""touch.py <workdir> [brow height in metres]: run after fit.py, before slim.js. Repaints what the maker left dark between bare fingers;
with a brow height, also flattens a shelf across the forehead there and paints its edge skin colour."""
import sys,numpy as np
from PIL import Image
W=sys.argv[1]; brow=float(sys.argv[2]) if len(sys.argv)>2 else None
R=lambda f,t,n:np.fromfile(W+'/'+f,t).reshape(-1,n)
P,N,UV,I=R('P','<f4',3).copy(),R('N','<f4',3).copy(),R('UV','<f4',2),R('I','<u4',3).astype(int); part=np.fromfile(W+'/part','u1')
im=np.asarray(Image.open(W+'/img0.jpg').convert('RGB')).astype(np.float32).copy(); nm=np.asarray(Image.open(W+'/img1.jpg').convert('RGB')).astype(np.float32).copy(); S=im.shape[0]
ramp=lambda x,a,b:np.clip((x-a)/(b-a),0,1)
def texels(tris,size,pad=1.5):                       # every picture point these triangles use, and where it sits on the body
    ys,xs,ps=[],[],[]
    for t in tris:
        q=(UV[t]%1.0)*size; lo=np.floor(q.min(0)-pad).astype(int); hi=np.ceil(q.max(0)+pad).astype(int)
        if (hi-lo).max()>600: continue
        gx,gy=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1)); d=(q[1,1]-q[2,1])*(q[0,0]-q[2,0])+(q[2,0]-q[1,0])*(q[0,1]-q[2,1])
        if abs(d)<1e-9: continue
        px,py=gx+.5-q[2,0],gy+.5-q[2,1]; a=((q[1,1]-q[2,1])*px+(q[2,0]-q[1,0])*py)/d; b=((q[2,1]-q[0,1])*px+(q[0,0]-q[2,0])*py)/d; c=1-a-b
        e=pad*max(np.linalg.norm(q[i]-q[i-1]) for i in range(3))/abs(d); m=np.minimum(np.minimum(a,b),c)>-e
        w=np.clip(np.stack([a[m],b[m],c[m]],1),0,1); w/=w.sum(1,keepdims=True); ys.append(gy[m]%size); xs.append(gx[m]%size); ps.append(w@P[t])
    return np.concatenate(ys),np.concatenate(xs),np.concatenate(ps)
# bare hands: nothing on them is much darker than the skin around it
y,x,_=texels(I[(part[I]==1).all(1)],S); c=im[y,x]; L=c.mean(1); md=np.median(L)
if md>110:
    skin=np.median(c[L>md*.85],0); k=1-ramp(L/md,.62,.84); im[y,x]=c*(1-k[:,None])+skin*k[:,None]; print('hands: repainted',int((k>.5).sum()),'of',len(k))
if brow:
    h=part==2; front=h&(P[:,2]>P[h][:,2].max()-.075)&(np.abs(P[:,0]-np.median(P[h][:,0]))<.075); t=I[front[I].all(1)&(np.abs(P[I][:,:,1]-brow)<.045).any(1)]
    g=.0015; x0,y0=P[front][:,0].min(),brow-.05; nx,ny=int((P[front][:,0].max()-x0)/g)+2,int(.1/g)+2
    ty,tx,tp=texels(t,S); u,v=((tp[:,0]-x0)/g).astype(int).clip(0,nx-1),((tp[:,1]-y0)/g).astype(int).clip(0,ny-1)
    Z=np.full((ny,nx),-9.); np.maximum.at(Z,(v,u),tp[:,2]); M=(Z>-8).astype(float); Z[M==0]=0
    def blur(A,s):
        r=int(3*s)+1; kn=np.exp(-.5*(np.arange(-r,r+1)/s)**2)
        for ax in(0,1): A=np.apply_along_axis(lambda a:np.convolve(a,kn,'same')[:len(a)] if len(a)>=len(kn) else np.convolve(a,kn)[r:r+len(a)],ax,A)
        return A
    sm=blur(Z*M,5)/np.maximum(blur(M,5),1e-6); dy,dx=np.gradient(sm,g); 
    band=lambda yy:np.where(yy>brow,1-ramp(yy-brow,.010,.028),1-ramp(brow-yy,.006,.016))
    vi=np.where(front)[0]; uu,vv=((P[vi,0]-x0)/g).astype(int).clip(0,nx-1),((P[vi,1]-y0)/g).astype(int).clip(0,ny-1); near=1-ramp(sm[vv,uu]-P[vi,2],.008,.014)
    side=1-ramp(np.abs(P[vi,0]-np.median(P[h][:,0])),.052,.07); k=band(P[vi,1])*near*side
    P[vi,2]+=k*(sm[vv,uu]-P[vi,2]); n=np.stack([-dx[vv,uu],-dy[vv,uu],np.ones(len(vi))],1); n/=np.linalg.norm(n,axis=1,keepdims=True); N[vi]=N[vi]*(1-k[:,None])+n*k[:,None]; N/=np.linalg.norm(N,axis=1,keepdims=True)
    c=im[ty,tx]; L=c.mean(1); src=(tp[:,1]>brow+.012)&(tp[:,1]<brow+.026)&(L>115); col=np.zeros((nx,3)); cn=np.zeros(nx); np.add.at(col,u[src],c[src]); np.add.at(cn,u[src],1); kn=np.exp(-.5*(np.arange(-12,13)/4.)**2)
    col=np.stack([np.convolve(col[:,i],kn,'same') for i in range(3)],1)/np.maximum(np.convolve(cn,kn,'same'),1e-6)[:,None]; have=np.convolve(cn,kn,'same')>1
    b=np.where(tp[:,1]>brow,1-ramp(tp[:,1]-brow,.006,.016),1-ramp(brow-tp[:,1],.010,.020)); k=b*ramp(L,88,112)*have[u]; im[ty,tx]=c*(1-k[:,None])+col[u]*k[:,None]
    s2=nm.shape[0]; ny_,nx_,np_=texels(t,s2); k=band(np_[:,1])[:,None]; nm[ny_,nx_]=nm[ny_,nx_]*(1-k)+np.array([128,128,255])*k; print('brow: repainted',int((b>.5).sum()))
# the empty parts of the picture take the nearest colour, so nothing dark shows where slimming shifts an edge
from PIL import ImageDraw
def fill(A):
    n=A.shape[0]; m=Image.new('L',(n,n)); d=ImageDraw.Draw(m)
    for q in (UV[I]*n-.5).reshape(-1,6).tolist(): d.polygon(q,fill=255)
    M=(np.asarray(m)>0).astype(np.float32)[...,None]; lv=[(A*M,M)]
    while lv[-1][1].shape[0]>4: a,w=[x.reshape(x.shape[0]//2,2,x.shape[1]//2,2,-1).sum((1,3)) for x in lv[-1]]; k=np.maximum(w,1); lv.append((a/k,w/k))
    up=lv[-1][0]/np.maximum(lv[-1][1],1e-6)
    for a,w in lv[-2::-1]: up=np.repeat(np.repeat(up,2,0),2,1); g=np.minimum(w*4,1); up=np.where(w>0,a/np.maximum(w,1e-6),up)*g+up*(1-g)
    return np.where(M>0,A,up)
im,nm=fill(im),fill(nm)
o=np.asarray(Image.open(W+'/img2.jpg').convert('RGB')).astype(np.float32); Image.fromarray(fill(o).clip(0,255).astype('u1')).save(W+'/img2.jpg',quality=93)
P.astype('<f4').tofile(W+'/P'); N.astype('<f4').tofile(W+'/N')
Image.fromarray(im.clip(0,255).astype('u1')).save(W+'/img0.jpg',quality=95); Image.fromarray(nm.clip(0,255).astype('u1')).save(W+'/img1.jpg',quality=95)
