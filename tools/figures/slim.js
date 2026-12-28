// slim.js <workdir> <triangles>: quadric edge collapse onto existing points; a texture seam only collapses along itself, so no cracks
const fs=require('fs'),W=process.argv[2],goal=+process.argv[3];const rd=(f,T)=>{const b=fs.readFileSync(W+'/'+f);return new T(b.buffer.slice(b.byteOffset,b.byteOffset+b.length))};
const P=rd('P',Float32Array),I=rd('I',Uint32Array),geo=rd('geo',Uint32Array),nf=I.length/3;let ng=0;for(const x of geo)if(x>=ng)ng=x+1;
const X=new Float64Array(ng*3);for(let v=0;v<geo.length;v++)for(let k=0;k<3;k++)X[geo[v]*3+k]=P[v*3+k];
const Q=new Float64Array(ng*10),F=Array.from({length:ng},()=>new Set()),dead=new Uint8Array(nf),gone=new Uint8Array(ng),ver=new Uint32Array(ng);let live=nf;
const nrm=(a,b,c)=>{const o=a*3,p=b*3,q=c*3,ux=X[p]-X[o],uy=X[p+1]-X[o+1],uz=X[p+2]-X[o+2],vx=X[q]-X[o],vy=X[q+1]-X[o+1],vz=X[q+2]-X[o+2];return[uy*vz-uz*vy,uz*vx-ux*vz,ux*vy-uy*vx]};
const addq=(v,a,b,c,d,w)=>{const q=[a*a,a*b,a*c,a*d,b*b,b*c,b*d,c*c,c*d,d*d];for(let k=0;k<10;k++)Q[v*10+k]+=q[k]*w};
const ec=new Map();
for(let f=0;f<nf;f++){const g=[0,1,2].map(k=>geo[I[f*3+k]]);if(g[0]==g[1]||g[1]==g[2]||g[0]==g[2]){dead[f]=1;live--;continue}
 const n=nrm(...g),l=Math.hypot(...n);g.forEach(v=>F[v].add(f));if(l<1e-14)continue;const a=n[0]/l,b=n[1]/l,c=n[2]/l,d=-(a*X[g[0]*3]+b*X[g[0]*3+1]+c*X[g[0]*3+2]);g.forEach(v=>addq(v,a,b,c,d,l/2));
 for(let k=0;k<3;k++){const u=g[k],v=g[(k+1)%3],key=Math.min(u,v)*ng+Math.max(u,v);const e=ec.get(key);const cu=I[f*3+k],cv=I[f*3+(k+1)%3];if(e){e[0]++;if(!(e[7]==cv&&e[8]==cu))e[6]=1}else ec.set(key,[1,u,v,a,b,c,0,cu,cv])}}
for(const[,e]of ec)if(e[0]==1||e[6]){const[,u,v,a,b,c]=e,ex=X[v*3]-X[u*3],ey=X[v*3+1]-X[u*3+1],ez=X[v*3+2]-X[u*3+2];let m=[b*ez-c*ey,c*ex-a*ez,a*ey-b*ex];const l=Math.hypot(...m)||1;m=m.map(x=>x/l);const d=-(m[0]*X[u*3]+m[1]*X[u*3+1]+m[2]*X[u*3+2]);[u,v].forEach(q=>addq(q,...m,d,(e[0]==1?10:1)*(ex*ex+ey*ey+ez*ez)))}
const err=(u,v)=>{const x=X[v*3],y=X[v*3+1],z=X[v*3+2],q=k=>Q[u*10+k]+Q[v*10+k];return q(0)*x*x+2*q(1)*x*y+2*q(2)*x*z+2*q(3)*x+q(4)*y*y+2*q(5)*y*z+2*q(6)*y+q(7)*z*z+2*q(8)*z+q(9)};
const H=[];const push=e=>{let i=H.length;H.push(e);while(i){const p=(i-1)>>1;if(H[p][0]<=H[i][0])break;[H[p],H[i]]=[H[i],H[p]];i=p}};const pop=()=>{const r=H[0],e=H.pop();if(H.length){H[0]=e;let i=0;for(;;){let c=2*i+1;if(c>=H.length)break;if(c+1<H.length&&H[c+1][0]<H[c][0])c++;if(H[i][0]<=H[c][0])break;[H[c],H[i]]=[H[i],H[c]];i=c}}return r};
// the head and hands keep most of their detail; the front of the face nearly all of it
const pv=rd('part',Uint8Array),part=new Uint8Array(ng);for(let v=0;v<geo.length;v++)part[geo[v]]=Math.max(part[geo[v]],pv[v]);
let zh=-9,zl=9;for(let v=0;v<ng;v++)if(part[v]==2){zh=Math.max(zh,X[v*3+2]);zl=Math.min(zl,X[v*3+2])}
const det=v=>part[v]==2?(X[v*3+2]>zl+(zh-zl)*.55?60:15):(part[v]==1?150:part[v]==3?8:1);
const cand=(u,v)=>{const l=(X[u*3]-X[v*3])**2+(X[u*3+1]-X[v*3+1])**2+(X[u*3+2]-X[v*3+2])**2;push([(Math.max(0,err(u,v))+1e-7*l)*det(u),u,v,ver[u],ver[v]])};
const nb=u=>{const s=new Set();for(const f of F[u])for(let k=0;k<3;k++){const g=geo[I[f*3+k]];if(g!=u)s.add(g)}return s};
for(let u=0;u<ng;u++)for(const v of nb(u))cand(u,v);
while(live>goal&&H.length){const[,u,v,a,b]=pop();if(gone[u]||gone[v]||ver[u]!=a||ver[v]!=b)continue;
 const map=new Map(),shared=[];for(const f of F[u]){let cu=-1,cv=-1;for(let k=0;k<3;k++){const c=I[f*3+k];if(geo[c]==u)cu=c;else if(geo[c]==v)cv=c}if(cv>=0){shared.push(f);if(map.has(cu)&&map.get(cu)!=cv){map.clear();break}map.set(cu,cv)}}
 if(!map.size||shared.length>2)continue;let ok=true;const mv=[];
 for(const f of F[u]){if(shared.includes(f))continue;const c=[I[f*3],I[f*3+1],I[f*3+2]],k=c.findIndex(q=>geo[q]==u);if(!map.has(c[k])){ok=false;break}const g=c.map(q=>geo[q]),n0=nrm(...g);g[k]=v;const n1=nrm(...g),l0=Math.hypot(...n0),l1=Math.hypot(...n1);if(l1<1e-12||(l0>1e-12&&(n0[0]*n1[0]+n0[1]*n1[1]+n0[2]*n1[2])<.25*l0*l1)){ok=false;break}mv.push([f,k,map.get(c[k])])}
 if(!ok)continue;const nu=nb(u),nv=nb(v);let com=0;for(const x of nu)if(nv.has(x))com++;if(com>2)continue;
 for(const f of shared){dead[f]=1;live--;for(let k=0;k<3;k++)F[geo[I[f*3+k]]].delete(f)}for(const[f,k,c]of mv){I[f*3+k]=c;F[v].add(f)}F[u].clear();gone[u]=1;for(let k=0;k<10;k++)Q[v*10+k]+=Q[u*10+k];
 ver[v]++;for(const x of nb(v)){cand(v,x);cand(x,v)}}
const out=[];for(let f=0;f<nf;f++)if(!dead[f])out.push(I[f*3],I[f*3+1],I[f*3+2]);fs.writeFileSync(W+'/I2',Buffer.from(new Uint32Array(out).buffer));const n=[0,0,0,0];for(let k=0;k<out.length;k+=3)n[part[geo[out[k]]]]++;console.log('tris',nf,'->',out.length/3,'body, hands, head, cuffs:',...n);
