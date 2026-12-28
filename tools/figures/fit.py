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
# some characters have finger bones that move nothing: share the hand's points out among them, by the nearest finger and how far along it
full=np.zeros((len(P),len(sj)))
np.add.at(full,(np.arange(len(P))[:,None],J),Wt)
at_={a:sj.index(i) for a,i in sid.items()}; ss=lambda x:np.clip(x,0,1)**2*(3-2*np.clip(x,0,1))
for s_ in('Left','Right'):
    F=[[s_+'Hand'+f+k for k in'123'] for f in('Index','Middle','Ring','Pinky','Thumb')]
    if full[:,[at_[b] for f in F for b in f]].sum()>50: continue
    h=at_[s_+'Hand']; v=np.where(full[:,h]>.5)[0]; best=np.full(len(v),9.); new=np.zeros((len(v),len(sj)))
    for f in F:
        q=[G[sid[b]][:3,3] for b in f]; q.append(q[2]+(q[2]-q[1])*1.2); d=np.full(len(v),9.); along=np.zeros(len(v)); run=0.; at_j=[0.]
        for k in range(3):
            ax=q[k+1]-q[k]; L=np.linalg.norm(ax); t=(P[v]-q[k])@ax/L; c=np.clip(t,-.05 if k==0 else 0,L); dd=np.linalg.norm(P[v]-q[k]-np.outer(c,ax/L),axis=1)
            m=dd<d; d[m]=dd[m]; along[m]=run+t[m]; run+=L; at_j.append(run)
        w1,w2,w3=[ss((along-at_j[k]+.007)/.014) for k in range(3)]; w=np.zeros((len(v),len(sj))); w[:,h]=1-w1; w[:,at_[f[0]]]=w1-w1*w2; w[:,at_[f[1]]]=w1*w2-w1*w2*w3; w[:,at_[f[2]]]=w1*w2*w3
        m=d<best; best[m]=d[m]; new[m]=w[m]
    full[v]=new*full[v][:,[h]]+full[v]*(np.arange(len(sj))!=h)
    # smooth over the surface, so neighbours move together
    E=np.concatenate([I.reshape(-1,3)[:,[0,1]],I.reshape(-1,3)[:,[1,2]],I.reshape(-1,3)[:,[2,0]]]); E=np.unique(np.sort(geo[E],1),axis=0); ng=geo.max()+1; inh=np.zeros(ng,bool); inh[geo[v]]=True; E=E[inh[E].all(1)]
    X=np.zeros((ng,len(sj))); X[geo]=full
    for _ in range(6):
        Y=X.copy(); n_=np.ones(ng); np.add.at(Y,E[:,0],X[E[:,1]]); np.add.at(Y,E[:,1],X[E[:,0]]); np.add.at(n_,E[:,0],1); np.add.at(n_,E[:,1],1); X=np.where(inh[:,None],Y/n_[:,None],X)
    full[v]=X[geo[v]]; print(s_,'fingers given their own points:',len(v))
J=np.argsort(-full,axis=1)[:,:4]; Wt=np.take_along_axis(full,J,1); Wt/=Wt.sum(1,keepdims=True)
ibm=g.acc(g.j['skins'][0]['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
def dirq(a,b):
    a=a/np.linalg.norm(a); b=b/np.linalg.norm(b); v=np.cross(a,b); c=a@b; K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
CURL,THUMB=0,0            # radians: straight at rest, the game bends them (Fighter3D._fingers)
def turn(ax,t):
    x=np.array(ax,float); x/=np.linalg.norm(x); K=np.array([[0,-x[2],x[1]],[x[2],0,-x[0]],[-x[1],x[0],0]]); return np.eye(3)+np.sin(t)*K+(1-np.cos(t))*K@K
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
    if 'Hand' in a and a[-1] in '123':                                  # hands at rest are never flat: bend each finger joint a little more
        side=1 if a.startswith('Left') else -1
        if 'Thumb' in a: R[i]=turn([side*0.3,1,0],side*THUMB if a[-1]=='1' else 0)@R[i]
        else: R[i]=turn([0,0,1],-side*CURL*{'1':1,'2':2,'3':3}[a[-1]]*{'Index':.75,'Middle':1,'Ring':1.15,'Pinky':1.3}[a.split('Hand')[1][:-1]])@R[i]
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
P2.astype('<f4').tofile(W+'/P'); n2.astype('<f4').tofile(W+'/N'); UV.astype('<f4').tofile(W+'/UV'); hd=[k for k,i in enumerate(sj) if nm[i]=='Head']; hn=[k for k,i in enumerate(sj) if 'Hand' in nm[i]]     # what must stay sharp: 2 = head, 1 = hands
part=np.where((Wt*np.isin(J,hd)).sum(1)>.5,2,np.where((Wt*np.isin(J,hn)).sum(1)>.5,1,0))
if (part==1).any():                                                      # 3 = the cuffs, next to the hands
    hp=P[part==1]; part[(part==0)&(np.abs(P[:,0])>np.percentile(np.abs(hp[:,0]),2)-.05)]=3
part.astype('u1').tofile(W+'/part')
J2.astype('u1').tofile(W+'/J'); Wt.astype('<f4').tofile(W+'/W'); I.astype('<u4').tofile(W+'/I'); geo.astype('<u4').tofile(W+'/geo')
for k,im in enumerate(g.j['images']): open(W+'/img%d.jpg'%k,'wb').write(g.view(im['bufferView']))
