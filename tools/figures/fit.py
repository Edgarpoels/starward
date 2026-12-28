"""fit.py <libdir> <new.glb> <our captain.glb> <workdir>: weld, pose to our rest pose, map weights onto our bones -> raw arrays for slim.js"""
import sys; sys.path.insert(0,sys.argv[1]); from glb import *
new,our,W=sys.argv[2:5]
g=Glb(new); G,par=globs(g.j); o=Glb(our); OG,opar=globs(o.j)
pr=g.j['meshes'][0]['primitives'][0]; at=pr['attributes']
P,N_,UV=[g.acc(at[k]).astype('f8') for k in('POSITION','NORMAL','TEXCOORD_0')]; J=g.acc(at['JOINTS_0']).astype(int); Wt=g.acc(at['WEIGHTS_0']).astype('f8'); I=g.acc(pr['indices']).ravel().astype(int)
Wt/=Wt.sum(1,keepdims=True)
# weld what differs only by normal
key=np.round(np.c_[P*1e5,UV*1e5]).astype('i8'); _,first,inv=np.unique(key,axis=0,return_index=True,return_inverse=True); inv=inv.ravel()
n=np.zeros((len(first),3)); np.add.at(n,inv,N_); P,UV,J,Wt=P[first],UV[first],J[first],Wt[first]; I=inv[I]
_,geo=np.unique(np.round(P*1e5).astype('i8'),axis=0,return_inverse=True); geo=geo.ravel(); gn=np.zeros((geo.max()+1,3)); np.add.at(gn,geo,n); n=gn[geo]; n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-9)
print('welded',len(P),'points',geo.max()+1,'tris',len(I)//3)
M={'Hips':'hips','Spine':'spine.001','Spine1':'spine.002','Spine2':'spine.003','Neck':'neck','Head':'head'}
for s,t in(('Left','L'),('Right','R')):
    M.update({s+'Shoulder':'shoulder.'+t,s+'Arm':'upper_arm.'+t,s+'ForeArm':'forearm.'+t,s+'Hand':'hand.'+t,s+'UpLeg':'thigh.'+t,s+'Leg':'shin.'+t,s+'Foot':'foot.'+t,s+'ToeBase':'toe.'+t})
    for f in('Index','Middle','Pinky','Ring','Thumb'):
        for k in'123': M[s+'Hand'+f+k]=('thumb.0' if f=='Thumb' else 'f_'+f.lower()+'.0')+k+'.'+t
nn=g.j['nodes']; on=o.j['nodes']; oid={x.get('name'):i for i,x in enumerate(on)}
sj=g.j['skins'][0]['joints']; nm={i:nn[i]['name'].split(':')[-1] for i in sj}; sid={v:k for k,v in nm.items()}
ibm=g.acc(g.j['skins'][0]['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
def dirq(a,b):
    a=a/np.linalg.norm(a); b=b/np.linalg.norm(b); v=np.cross(a,b); c=a@b; K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
nxt={}
for s in('Left','Right'):
    nxt.update({s+'Arm':s+'ForeArm',s+'ForeArm':s+'Hand',s+'Hand':s+'HandMiddle1'})
    for f in('Index','Middle','Pinky','Ring','Thumb'):
        for k in'12': nxt[s+'Hand'+f+k]=s+'Hand'+f+str(int(k)+1)
R={};O={}
def walk(i):
    a=nm[i]; p=par.get(i)
    if p in nm: R0=R[p]; O[i]=O[p]+R0@(G[i][:3,3]-G[p][:3,3])
    else: R0=np.eye(3); O[i]=G[i][:3,3].copy()
    R[i]=R0
    if a in nxt and nxt[a] in sid:
        d=R0@(G[sid[nxt[a]]][:3,3]-G[i][:3,3]); w=OG[oid['DEF-'+M[nxt[a]]]][:3,3]-OG[oid['DEF-'+M[a]]][:3,3]; R[i]=dirq(d,w)@R0
    elif a.endswith('3') and p in nm: R[i]=R[p]
    for c in nn[i].get('children',[]):
        if c in nm: walk(c)
root=[i for i in sj if par.get(i) not in nm]; [walk(i) for i in root]
# where the file's own bind pose is not its node pose, trust the bind
A=[]
for k,i in enumerate(sj):
    B=G[i]@ibm[k]; T4=np.eye(4); T4[:3,:3]=R[i]; T4[:3,3]=O[i]-R[i]@G[i][:3,3]; A.append(T4@B)
A=np.array(A); S=np.einsum('vk,vkij->vij',Wt,A[J]); P2=np.einsum('vij,vj->vi',S[:,:3,:3],P)+S[:,:3,3]; n2=np.einsum('vij,vj->vi',S[:,:3,:3],n); n2/=np.maximum(np.linalg.norm(n2,axis=1,keepdims=True),1e-9)
ground=P2[:,1].min(); P2[:,1]-=ground
oj=o.j['skins'][0]['joints']; idx={on[i]['name']:k for k,i in enumerate(oj)}
J2=np.array([idx['DEF-'+M[nm[i]]] for i in sj])[J]
pos={'DEF-'+M[nm[i]]:(O[i]-[0,ground,0]).tolist() for i in sj}
json.dump(pos,open(W+'/pos.json','w')); print('height',P2[:,1].max(),'span',np.ptp(P2[:,0]))
P2.astype('<f4').tofile(W+'/P'); n2.astype('<f4').tofile(W+'/N'); UV.astype('<f4').tofile(W+'/UV'); J2.astype('u1').tofile(W+'/J'); Wt.astype('<f4').tofile(W+'/W'); I.astype('<u4').tofile(W+'/I'); geo.astype('<u4').tofile(W+'/geo')
for k,im in enumerate(g.j['images']): open(W+'/img%d.jpg'%k,'wb').write(g.view(im['bufferView']))
