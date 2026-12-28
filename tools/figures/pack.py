"""pack.py <libdir> <our captain.glb> <workdir> <out.glb> <picture size>"""
import sys; sys.path.insert(0,sys.argv[1]); from glb import *
from PIL import Image; import io
our,W,out,px=sys.argv[2:5]+[int(sys.argv[5])]
o=Glb(our); j=o.j; G,par=globs(j); pos=json.load(open(W+'/pos.json')); R=lambda f,t,n:np.fromfile(W+'/'+f,t).reshape(-1,n)
I=np.fromfile(W+'/I2','<u4'); use,I=np.unique(I,return_inverse=True); P,N_,UV,J,Wt=R('P','<f4',3)[use],R('N','<f4',3)[use],R('UV','<f4',2)[use],R('J','u1',4)[use],R('W','<f4',4)[use]
bad=~np.isfinite(N_).all(1); N_=np.where(bad[:,None],np.array([0,0,1],'<f4'),N_).astype('<f4')              # a point with no direction would stop the file loading
nodes=j['nodes']; NP={}
for i,n in enumerate(nodes): NP[i]=np.array(pos.get(n.get('name'),G[i][:3,3]))
sk=j['skins'][0]; bones=set(sk['joints'])
for i in bones:
    p=par.get(i); L=(np.linalg.inv(G[p][:3,:3])@(NP[i]-NP[p])) if p is not None else NP[i]; nodes[i]['translation']=[float(x) for x in L]
ib=[]
for i in sk['joints']:
    m=G[i].copy(); m[:3,3]=NP[i]; ib.append(np.linalg.inv(m).T)
buf=b''; views=[]; acc=[]
def add(a,ct,ty,target=None):
    global buf
    b=a.tobytes(); buf+=b'\0'*(-len(buf)%4); v={'buffer':0,'byteOffset':len(buf),'byteLength':len(b)}
    if target: v['target']=target
    views.append(v); buf+=b; d={'bufferView':len(views)-1,'componentType':ct,'count':len(a),'type':ty}
    if ty=='VEC3': d['min']=a.min(0).tolist(); d['max']=a.max(0).tolist()
    acc.append(d); return len(acc)-1
at={'POSITION':add(P,5126,'VEC3',34962),'NORMAL':add(N_,5126,'VEC3',34962),'TEXCOORD_0':add(UV,5126,'VEC2',34962),'JOINTS_0':add(J,5121,'VEC4',34962),'WEIGHTS_0':add(Wt,5126,'VEC4',34962)}
ix=add(I.astype('<u2') if len(P)<65536 else I.astype('<u4'),5123 if len(P)<65536 else 5125,'SCALAR',34963)
sk['inverseBindMatrices']=add(np.array(ib,'<f4').reshape(-1,16),5126,'MAT4')
ims=[]
for k in range(3):
    b=io.BytesIO(); Image.open(W+'/img%d.jpg'%k).convert('RGB').resize((px*2,px*2) if k==0 else (px,px),Image.LANCZOS).save(b,'JPEG',quality=86); buf+=b'\0'*(-len(buf)%4); views.append({'buffer':0,'byteOffset':len(buf),'byteLength':len(b.getvalue())}); buf+=b.getvalue(); ims.append({'bufferView':len(views)-1,'mimeType':'image/jpeg','name':['albedo','normal','orm'][k]})
j['images']=ims; j['textures']=[{'source':k} for k in range(3)]; j.pop('samplers',None)
j['materials']=[{'name':'Crew','doubleSided':True,'pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicRoughnessTexture':{'index':2}},'normalTexture':{'index':1}}]
j['meshes']=[{'name':'Crew','primitives':[{'attributes':at,'indices':ix,'material':0}]}]; j.pop('animations',None); j['accessors']=acc; j['bufferViews']=views; buf+=b'\0'*(-len(buf)%4); j['buffers']=[{'byteLength':len(buf)}]
t=json.dumps(j).encode(); t+=b' '*(-len(t)%4)
open(out,'wb').write(struct.pack('<III',0x46546C67,2,28+len(t)+len(buf))+struct.pack('<II',len(t),0x4E4F534A)+t+struct.pack('<II',len(buf),0x004E4942)+buf); print(out,len(P),'points',(28+len(t)+len(buf))//1024,'KB')
