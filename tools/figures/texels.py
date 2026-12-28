import numpy as np
def texels(P,UV,tris,size,pad=1.5):                       # every picture point these triangles use, and where it sits on the body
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
