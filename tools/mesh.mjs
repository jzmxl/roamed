// Step 2: triangles, borders and outlines for the globe. Run: node mesh.mjs <geo folder> <output folder>
import fs from 'fs';import {createRequire} from 'module';
const [G,OUT]=process.argv.slice(2),req=createRequire(G+'/');const ec=req('earcut'),earcut=ec.default||ec,flat=ec.flatten||earcut.flatten;
const J=f=>JSON.parse(fs.readFileSync(`${G}/${f}`)),meta=J('meta.json'),feats=J('r.json').features,cf=J('c.json').features,MAX=6;
const q=(x,y)=>[Math.max(-32767,Math.min(32767,Math.round(x/180*32767))),Math.max(-32767,Math.min(32767,Math.round(y/90*32767)))];
const polys=g=>!g?[]:g.type==='Polygon'?[g.coordinates]:g.type==='MultiPolygon'?g.coordinates:[];
const area=r=>{let a=0;for(let i=0,j=r.length-1;i<r.length;j=i++)a+=(r[j][0]-r[i][0])*(r[j][1]+r[i][1]);return Math.abs(a/2)};
const cen=r=>{let a=0,x=0,y=0;for(let i=0,j=r.length-1;i<r.length;j=i++){const c=r[j][0]*r[i][1]-r[i][0]*r[j][1];a+=c;x+=(r[j][0]+r[i][0])*c;y+=(r[j][1]+r[i][1])*c}return a?[x/3/a,y/3/a]:r[0]};
const verts=[],idx=[];
function tri(ps,id){const map=new Map();const V=(x,y)=>{const [a,b]=q(x,y),k=a*70000+b;let i=map.get(k);if(i===undefined){i=verts.length/3;map.set(k,i);verts.push(a,b,id)}return i};
 const long=(a,b)=>Math.max(Math.abs(a[0]-b[0]),Math.abs(a[1]-b[1]))>MAX,mid=(a,b)=>[(a[0]+b[0])/2,(a[1]+b[1])/2];
 const put=(a,b,c)=>{const i=V(...a),j=V(...b),k=V(...c);if(i!==j&&j!==k&&i!==k)idx.push(i,j,k)};
 const sub=(a,b,c)=>{const x=long(a,b),y=long(b,c),z=long(c,a),n=x+y+z;if(!n)return put(a,b,c);const ab=x&&mid(a,b),bc=y&&mid(b,c),ca=z&&mid(c,a);
  if(n===3){sub(a,ab,ca);sub(ab,b,bc);sub(ca,bc,c);sub(ab,bc,ca)}
  else if(n===1){if(x){sub(a,ab,c);sub(ab,b,c)}else if(y){sub(a,b,bc);sub(a,bc,c)}else{sub(a,b,ca);sub(ca,b,c)}}
  else if(!x){sub(a,b,bc);sub(a,bc,ca);sub(ca,bc,c)}else if(!y){sub(ab,b,c);sub(ab,c,ca);sub(a,ab,ca)}else{sub(b,bc,ab);sub(ab,bc,c);sub(a,ab,c)}};
 for(const p of ps){const f=flat(p),t=earcut(f.vertices,f.holes,f.dimensions),v=i=>[f.vertices[i*2],f.vertices[i*2+1]];for(let i=0;i<t.length;i+=3)sub(v(t[i]),v(t[i+1]),v(t[i+2]))}}
const cids=Object.keys(meta.countries).sort(),ci=Object.fromEntries(cids.map((c,i)=>[c,i]));
function frame(ps){ // where to look: the main body of land, leaving out far-off specks
 const L=ps.map(p=>({a:area(p[0])*Math.cos(cen(p[0])[1]*Math.PI/180),c:cen(p[0]),r:p[0]})).sort((a,b)=>b.a-a.a),m=L[0];let bb=null;const grow=(o)=>{const s=o.c[0]-m.c[0]>180?-360:o.c[0]-m.c[0]<-180?360:0;let x0=1e9,x1=-1e9,y0=1e9,y1=-1e9;for(const [x,y] of o.r){x0=Math.min(x0,x+s);x1=Math.max(x1,x+s);y0=Math.min(y0,y);y1=Math.max(y1,y)}return[x0,y0,x1,y1]};
 bb=grow(m);let again=true;const used=new Set([0]);while(again){again=false;L.forEach((o,i)=>{if(used.has(i))return;const b=grow(o),w=Math.max(bb[2]-bb[0],.3),h=Math.max(bb[3]-bb[1],.3),dx=Math.max(bb[0]-b[2],b[0]-bb[2],0),dy=Math.max(bb[1]-b[3],b[1]-bb[3],0);
  if((dx<w*.25&&dy<h*.25&&o.a>m.a*.001)||(o.a>m.a*.15&&dx<40)){bb=[Math.min(bb[0],b[0]),Math.min(bb[1],b[1]),Math.max(bb[2],b[2]),Math.max(bb[3],b[3])];used.add(i);again=true}})}
 return {at:m.c,bb}}
const R=[],rings=[],rp=[];const r3=x=>+x.toFixed(3);
function addRings(ps,id){for(const p of ps)for(const r of p){const pts=[];let la=null;for(const [x,y] of r){const [a,b]=q(x,y);if(la&&la[0]===a&&la[1]===b)continue;la=[a,b];pts.push(a,b)}if(pts.length>=8){rings.push([id,rp.length/2,pts.length/2]);for(const v of pts)rp.push(v)}}}
feats.sort((a,b)=>a.properties.rid<b.properties.rid?-1:1);
for(const f of feats){const ps=polys(f.geometry);if(!ps.length)continue;const id=R.length,[cid,n]=meta.regions[f.properties.rid],fr=frame(ps);R.push({r:f.properties.rid,n,c:ci[cid],at:fr.at.map(r3),b:fr.bb.map(r3)});tri(ps,id);addRings(ps,id)}
const nr=rings.length;const C=cids.map(c=>meta.countries[c]);
for(const f of cf){const ps=polys(f.geometry);if(!ps.length)continue;const i=ci[f.properties.cid],fr=frame(ps);C[i].at=fr.at.map(r3);C[i].b=fr.bb.map(r3);C[i].km=Math.round(ps.reduce((s,p)=>s+area(p[0])*Math.cos(cen(p[0])[1]*Math.PI/180),0)*12364);addRings(ps,i)}
const lake0=idx.length;for(const f of J('lk.json').features||J('lk.json').geometries)tri(polys(f.geometry||f),65534);
// borders
const segs=[];let seen=0;const lf=J('l.json').features;
for(const f of lf){const g=f.geometry;if(!g)continue;const kind={outer:0,cid:1,inner:2}[f.properties.TYPE]??2;for(const l of g.type==='LineString'?[g.coordinates]:g.coordinates)for(let i=1;i<l.length;i++){const a=l[i-1],b=l[i];
 if((Math.abs(a[0])>179.98&&Math.abs(b[0])>179.98)||(a[1]<-89.5&&b[1]<-89.5))continue;const n=Math.max(1,Math.ceil(Math.max(Math.abs(a[0]-b[0]),Math.abs(a[1]-b[1]))/MAX));for(let k=0;k<n;k++){const A=q(a[0]+(b[0]-a[0])*k/n,a[1]+(b[1]-a[1])*k/n),B=q(a[0]+(b[0]-a[0])*(k+1)/n,a[1]+(b[1]-a[1])*(k+1)/n);if(A[0]!==B[0]||A[1]!==B[1])segs.push([kind,...A,...B])}}}
segs.sort((a,b)=>a[0]-b[0]);const sc=[0,1,2].map(k=>segs.filter(s=>s[0]===k).length);
// a colour for each country that its neighbours don't have
const at=new Map(),nb=cids.map(()=>new Set());for(let i=nr;i<rings.length;i++){const [id,s,n]=rings[i];for(let k=s;k<s+n;k++){const key=rp[k*2]*70000+rp[k*2+1];const o=at.get(key);if(o){for(const x of o)if(x!==id){nb[x].add(id);nb[id].add(x)}o.add(id)}else at.set(key,new Set([id]))}}
[...cids.keys()].sort((a,b)=>nb[b].size-nb[a].size).forEach(i=>{const used=new Set([...nb[i]].map(x=>C[x].ink));const cnt=[0,1,2,3,4,5].map(k=>[C.filter(c=>c.ink===k).length,k]).filter(x=>!used.has(x[1])).sort((a,b)=>a[0]-b[0]);C[i].ink=cnt.length?cnt[0][1]:0});
const nv=verts.length/3,buf=Buffer.alloc(40+nv*6+idx.length*4+segs.length*8+rings.length*8+rp.length*2);let o=0;const u32=v=>{buf.writeUInt32LE(v,o);o+=4},i16=v=>{buf.writeInt16LE(v,o);o+=2},u16=v=>{buf.writeUInt16LE(v,o);o+=2};
[0x524f414d,nv,idx.length,lake0,...sc,nr,rings.length,rp.length/2].forEach(u32);for(let i=0;i<nv;i++){i16(verts[i*3]);i16(verts[i*3+1]);u16(verts[i*3+2])}idx.forEach(u32);for(const s of segs)for(let k=1;k<5;k++)i16(s[k]);for(const [id,s,n] of rings){u32(s);u16(id);u16(n)}rp.forEach(i16);
fs.writeFileSync(`${OUT}/world.bin`,buf);fs.writeFileSync(`${OUT}/places.json`,JSON.stringify({countries:C,regions:R,cities:meta.cities.map(c=>[c[0],ci[c[1]],...c.slice(2)])}));
console.log({nv,tris:idx.length/3,sc,rings:rings.length,rp:rp.length/2,maxring:Math.max(...rings.map(r=>r[2])),bytes:buf.length,regions:R.length});console.log(C.filter(c=>!c.at).map(c=>c.n),C.filter(c=>['GBR','FRA','USA','RUS','FJI','NLD','TUN','MDV'].includes(c.c)),R.filter(r=>/notts|nottingham/i.test(r.r)));
