"""A small reader for .glb files, shared by fit.py and pack.py."""
import json,struct,numpy as np
T={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'}; N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
class Glb:
    def __init__(s,p):
        b=open(p,'rb').read(); l=struct.unpack('<I',b[12:16])[0]; s.j=json.loads(b[20:20+l]); s.b=b[28+l:]
    def acc(s,i):
        a=s.j['accessors'][i]; v=s.j['bufferViews'][a['bufferView']]; t=np.dtype(T[a['componentType']]); n=N[a['type']]
        o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',0) or t.itemsize*n
        r=np.ndarray((a['count'],n),t,s.b,o,(st,t.itemsize)).copy()
        if a.get('normalized'): r=r.astype('f8')/np.iinfo(t).max
        return r
    def view(s,i):
        v=s.j['bufferViews'][i]; o=v.get('byteOffset',0); return s.b[o:o+v['byteLength']]
def qm(q):
    x,y,z,w=q; return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
def globs(j):
    par={c:i for i,n in enumerate(j['nodes']) for c in n.get('children',[])}; G={}
    def g(i):
        if i in G: return G[i]
        n=j['nodes'][i]; m=np.eye(4)
        if 'matrix' in n: m=np.array(n['matrix']).reshape(4,4).T
        else:
            m[:3,:3]=qm(n.get('rotation',[0,0,0,1]))*np.array(n.get('scale',[1,1,1])); m[:3,3]=n.get('translation',[0,0,0])
        G[i]=(g(par[i])@m) if i in par else m; return G[i]
    for i in range(len(j['nodes'])): g(i)
    return G,par
