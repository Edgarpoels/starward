// outer.js <workdir>: run after touch.py, before slim.js. Drops the triangles nobody can see from outside (these models often have a second skin inside)
const fs=require('fs'),W=process.argv[2],rd=(n,T)=>{const b=fs.readFileSync(W+'/'+n);return new T(b.buffer.slice(b.byteOffset,b.byteOffset+b.length))}
const P=rd('P',Float32Array),I=rd('I',Uint32Array),nf=I.length/3,keep=new Uint8Array(nf),R=0.0009,EPS=0.0006,V=90
for(let v=0;v<V;v++){
  const y=1-2*(v+.5)/V,r=Math.sqrt(1-y*y),a=v*2.39996323,d=[r*Math.cos(a),y,r*Math.sin(a)]           // evenly round the body
  let u=Math.abs(d[1])<.9?[d[2],0,-d[0]]:[0,-d[2],d[1]];const l=Math.hypot(...u);u=u.map(x=>x/l);const w=[d[1]*u[2]-d[2]*u[1],d[2]*u[0]-d[0]*u[2],d[0]*u[1]-d[1]*u[0]]
  const n=P.length/3,X=new Float32Array(n),Y=new Float32Array(n),Z=new Float32Array(n);let x0=9,x1=-9,y0=9,y1=-9
  for(let i=0;i<n;i++){const p=P[i*3],q=P[i*3+1],s=P[i*3+2];X[i]=(p*u[0]+q*u[1]+s*u[2])/R;Y[i]=(p*w[0]+q*w[1]+s*w[2])/R;Z[i]=p*d[0]+q*d[1]+s*d[2];x0=Math.min(x0,X[i]);x1=Math.max(x1,X[i]);y0=Math.min(y0,Y[i]);y1=Math.max(y1,Y[i])}
  const w_=Math.ceil(x1-x0)+3,h_=Math.ceil(y1-y0)+3,B=new Float32Array(w_*h_).fill(-9)
  for(let f=0;f<nf;f++){const a=I[f*3],b=I[f*3+1],c=I[f*3+2],ax=X[a]-x0+1,ay=Y[a]-y0+1,bx=X[b]-x0+1,by=Y[b]-y0+1,cx=X[c]-x0+1,cy=Y[c]-y0+1,D=(by-cy)*(ax-cx)+(cx-bx)*(ay-cy);if(Math.abs(D)<1e-9)continue
    const lx=Math.ceil(Math.min(ax,bx,cx)),hx=Math.floor(Math.max(ax,bx,cx)),ly=Math.ceil(Math.min(ay,by,cy)),hy=Math.floor(Math.max(ay,by,cy))
    for(let j=ly;j<=hy;j++)for(let i=lx;i<=hx;i++){const s=((by-cy)*(i-cx)+(cx-bx)*(j-cy))/D,t=((cy-ay)*(i-cx)+(ax-cx)*(j-cy))/D;if(s<0||t<0||s+t>1)continue;const z=s*Z[a]+t*Z[b]+(1-s-t)*Z[c],k=j*w_+i;if(z>B[k])B[k]=z}}
  for(let f=0;f<nf;f++){if(keep[f])continue;const a=I[f*3],b=I[f*3+1],c=I[f*3+2]
    if((X[b]-X[a])*(Y[c]-Y[a])-(Y[b]-Y[a])*(X[c]-X[a])<=0)continue                                    // turned away
    const x=Math.round((X[a]+X[b]+X[c])/3-x0+1),y=Math.round((Y[a]+Y[b]+Y[c])/3-y0+1);if((Z[a]+Z[b]+Z[c])/3>B[y*w_+x]-EPS*2)keep[f]=1}
}
// away from the face and fingers keep the neighbours too, or pinholes open in folds and collars
const geo=rd('geo',Uint32Array),part=rd('part',Uint8Array);let zh=-9,zl=9;for(let v=0;v<part.length;v++)if(part[v]==2){zh=Math.max(zh,P[v*3+2]);zl=Math.min(zl,P[v*3+2])}
const fold=v=>part[v]!=1&&!(part[v]==2&&P[v*3+2]>zl+(zh-zl)*.7);for(let r=0;r<3;r++){const on=new Uint8Array(P.length/3);for(let f=0;f<nf;f++)if(keep[f])for(let k=0;k<3;k++)on[geo[I[f*3+k]]]=1
  for(let f=0;f<nf;f++)if(!keep[f]&&[0,1,2].every(k=>fold(I[f*3+k]))&&[0,1,2].some(k=>on[geo[I[f*3+k]]]))keep[f]=1}
const out=[];for(let f=0;f<nf;f++)if(keep[f])out.push(I[f*3],I[f*3+1],I[f*3+2])
if(out.length<I.length*.3)throw Error('almost everything looks hidden: are the triangles inside out?')
fs.writeFileSync(W+'/I',Buffer.from(Uint32Array.from(out).buffer));console.log('seen from outside',out.length/3,'of',nf)
