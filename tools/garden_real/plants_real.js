// 本物寄りの植物(先に描く用)。葉を1枚ずつ置く。枝は骨組みから管にする。
import * as THREE from 'three';
const V=(x,y,z)=>new THREE.Vector3(x,y,z), UP=V(0,1,0);
// 花・実は本物より少し大きく描く(CEO 2026-12-30「特徴出るものは少し特徴を大きめに」)
export const FEATURE=1.35;
// 季節の姿(アプリの plant_season.dart の名前): fruit 実 / green 緑 / bud 芽ぶき / colour 紅葉 / dormant 葉が落ちた / fruitBare 葉が落ちて実だけ / bloom 花。
// 枝(鳥の止まる所)はどの姿でも同じ。葉と実だけを足し引きする。
const BARE=new Set(['dormant','fruitBare']);
const budLeaf=(L)=>{for(const e of L.l){e.size*=.5;e.color.lerp(new THREE.Color(.52,.62,.2),.55);}};
export function rng(seed){let a=seed>>>0;return()=>{a=(a+0x6D2B79F5)|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296;};}
const lerp=(a,b,t)=>a+(b-a)*t, clamp=(x,a,b)=>Math.min(b,Math.max(a,x));

// ── 葉の絵(1枚) ──
function canvas(w,h){const c=document.createElement('canvas');c.width=w;c.height=h;return c;}
function tex(c){const t=new THREE.CanvasTexture(c);t.colorSpace=THREE.SRGBColorSpace;t.anisotropy=8;return t;}
function leafOvate({w=.62,tip=.18,veins=7,base='#7f9a4a',edge='#5f7d33',vein='rgba(225,235,170,.55)'}={}){
  const W=256,H=384,c=canvas(W,H),g=c.getContext('2d');
  const half=t=>w*W/2*Math.pow(Math.sin(Math.PI*Math.pow(t,.82)),.72)*(t>1-tip?Math.pow((1-t)/tip,.45):1);
  g.beginPath();g.moveTo(W/2,H-6);
  for(let i=0;i<=60;i++){const t=i/60;g.lineTo(W/2-half(t),H-6-t*(H-12));}
  for(let i=60;i>=0;i--){const t=i/60;g.lineTo(W/2+half(t),H-6-t*(H-12));}
  g.closePath();const gr=g.createLinearGradient(W/2-w*W/2,0,W/2+w*W/2,0);
  gr.addColorStop(0,edge);gr.addColorStop(.47,base);gr.addColorStop(.5,'#a9bd6c');gr.addColorStop(.53,base);gr.addColorStop(1,edge);g.fillStyle=gr;g.fill();g.save();g.clip();
  g.strokeStyle=vein;g.lineWidth=5;g.beginPath();g.moveTo(W/2,H);g.lineTo(W/2,8);g.stroke();g.lineWidth=2;
  for(let i=1;i<=veins;i++){const y=H-6-(i/(veins+1.2))*(H-12);for(const s of[-1,1]){g.beginPath();g.moveTo(W/2,y);g.quadraticCurveTo(W/2+s*W*.2,y-14,W/2+s*W*.4,y-62);g.stroke();}}
  g.restore();return tex(c);
}
function leafPalmate(lobes=7,base='#8aa850'){
  const W=384,c=canvas(W,W),g=c.getContext('2d'),cx=W/2,cy=W*.72;
  const ang=[...Array(lobes)].map((_,i)=>(i-(lobes-1)/2)*(lobes>5?.62:.72));
  const len=ang.map(a=>W*.66*(1-.36*Math.pow(Math.abs(a)/ang[lobes-1],1.35)));
  g.fillStyle=base;
  ang.forEach((a,i)=>{const L=len[i],ww=L*.155;g.save();g.translate(cx,cy);g.rotate(a);g.beginPath();g.moveTo(0,8);
    const N=26;for(let k=0;k<=N;k++){const t=k/N;const h=ww*Math.pow(Math.sin(Math.PI*Math.pow(clamp(t,0,1),.74)),.9)+(k%2?3.2:0)*(t<.93?1:0)+(1-t)*6;g.lineTo(-h*(t<1?1:0),-t*L);}
    for(let k=N;k>=0;k--){const t=k/N;const h=ww*Math.pow(Math.sin(Math.PI*Math.pow(clamp(t,0,1),.74)),.9)+(k%2?3.2:0)*(t<.93?1:0)+(1-t)*6;g.lineTo(h*(t<1?1:0),-t*L);}
    g.closePath();g.fill();g.strokeStyle='rgba(222,232,165,.6)';g.lineWidth=3;g.beginPath();g.moveTo(0,0);g.lineTo(0,-L*.92);g.stroke();g.restore();});
  g.strokeStyle='#9a5b48';g.lineWidth=5;g.beginPath();g.moveTo(cx,cy);g.lineTo(cx,W);g.stroke();return tex(c);
}
// 葉の形(中肋で折れて、先が垂れる)
function leafGeo(w,l,fold=.18,droop=.22){
  const g=new THREE.PlaneGeometry(w,l,2,4);g.translate(0,l/2,0);const p=g.attributes.position;
  for(let i=0;i<p.count;i++){const x=p.getX(i),y=p.getY(i),t=y/l;p.setZ(i,Math.abs(x)*fold*2-t*t*l*droop);}
  g.computeVertexNormals();return g;   // 付け根が原点・先が +y・表が +z
}
const NF=THREE.ShaderChunk.normal_fragment_begin.replace(/gl_FrontFacing \? 1\.0 : - 1\.0/,'1.0');
function leafMat(map,{blend=.62,rough=.55,alphaTest=.45}={}){
  const m=new THREE.MeshStandardMaterial({map,alphaTest,side:THREE.DoubleSide,roughness:rough});m.alphaToCoverage=!!map;
  m.onBeforeCompile=s=>{
    s.vertexShader=s.vertexShader.replace('#include <common>','#include <common>\nattribute vec3 aOut;')
      .replace('#include <defaultnormal_vertex>',`#include <defaultnormal_vertex>
        { vec3 o=normalize(normalMatrix*aOut); vec3 n=normalize(transformedNormal); if(dot(n,o)<0.) n=-n; transformedNormal=normalize(mix(n,o,${blend.toFixed(2)})); }`);
    s.fragmentShader=s.fragmentShader.replace('#include <normal_fragment_begin>',NF);
  };return m;
}
class Leaves{constructor(){this.l=[];}
  add(pos,dir,face,size,color,out){this.l.push({pos,dir,face,size,color,out});}
  mesh(geo,mat){const n=this.l.length,m=new THREE.InstancedMesh(geo,mat,n),out=new Float32Array(n*3),M=new THREE.Matrix4();
    this.l.forEach((e,i)=>{const y=e.dir.clone().normalize();let z=e.face.clone().addScaledVector(y,-e.face.dot(y));if(z.lengthSq()<1e-6)z=V(.3,.2,.9).cross(y);z.normalize();
      const x=y.clone().cross(z);M.makeBasis(x,y,z).scale(V(e.size,e.size,e.size)).setPosition(e.pos);m.setMatrixAt(i,M);m.setColorAt(i,e.color);out.set([e.out.x,e.out.y,e.out.z],i*3);});
    m.geometry=geo.clone();m.geometry.setAttribute('aOut',new THREE.InstancedBufferAttribute(out,3));m.castShadow=m.receiveShadow=true;m.frustumCulled=false;return m;}}
// ── 枝 ──
class Wood{constructor(){this.pos=[];this.nor=[];this.uv=[];this.idx=[];this.col=[];}
  tube(pts,rad,seg=8,colAt=null,vs=1.2){const base=this.pos.length/3;let u=0,prev=null;const n0=V(1,0,0);let N=n0.clone();
    pts.forEach((p,i)=>{const T=(i<pts.length-1?pts[i+1].clone().sub(p):p.clone().sub(pts[i-1])).normalize();N.addScaledVector(T,-N.dot(T));if(N.lengthSq()<1e-5)N=V(0,0,1).cross(T);N.normalize();const B=T.clone().cross(N);
      if(prev)u+=p.distanceTo(prev);prev=p;const c=colAt?colAt(p,i/(pts.length-1)):[1,1,1];
      for(let k=0;k<=seg;k++){const a=k/seg*Math.PI*2,d=N.clone().multiplyScalar(Math.cos(a)).addScaledVector(B,Math.sin(a));
        this.pos.push(p.x+d.x*rad[i],p.y+d.y*rad[i],p.z+d.z*rad[i]);this.nor.push(d.x,d.y,d.z);this.uv.push(k/seg,u*vs);this.col.push(...c);}});
    for(let i=0;i<pts.length-1;i++)for(let k=0;k<seg;k++){const a=base+i*(seg+1)+k,b=a+seg+1;this.idx.push(a,a+1,b,b,a+1,b+1);}}
  mesh(mat){const g=new THREE.BufferGeometry();g.setAttribute('position',new THREE.Float32BufferAttribute(this.pos,3));g.setAttribute('normal',new THREE.Float32BufferAttribute(this.nor,3));g.setAttribute('uv',new THREE.Float32BufferAttribute(this.uv,2));g.setAttribute('color',new THREE.Float32BufferAttribute(this.col,3));g.setIndex(this.idx);
    const m=new THREE.Mesh(g,mat);m.castShadow=m.receiveShadow=true;return m;}}
async function bark(name,tint,ns=1){const L=new THREE.TextureLoader();const [a,b]=await Promise.all([L.loadAsync(`bark/${name}_color_1k.jpg`),L.loadAsync(`bark/${name}_normal_1k.jpg`)]);a.colorSpace=THREE.SRGBColorSpace;for(const t of[a,b]){t.wrapS=t.wrapT=THREE.RepeatWrapping;t.anisotropy=8;}
  return new THREE.MeshStandardMaterial({map:a,normalMap:b,normalScale:new THREE.Vector2(ns,ns),color:tint,roughness:.95,vertexColors:true});}
function path(p0,dir,len,n,R,{gnarl=.12,up=0,flat=0}={}){const pts=[p0.clone()];let d=dir.clone().normalize();const s=len/n;for(let i=0;i<n;i++){d.add(V((R()-.5)*gnarl*2,(R()-.5)*gnarl*2,(R()-.5)*gnarl*2)).addScaledVector(UP,up);if(flat)d.y*=(1-flat);d.normalize();pts.push(pts[i].clone().addScaledVector(d,s));}return pts;}
const at=(pts,t)=>{const x=clamp(t,0,.9999)*(pts.length-1),i=Math.floor(x);return pts[i].clone().lerp(pts[i+1],x-i);};
const dirAt=(pts,t)=>{const i=Math.min(pts.length-2,Math.floor(clamp(t,0,.9999)*(pts.length-1)));return pts[i+1].clone().sub(pts[i]).normalize();};
const taper=(r0,r1,n)=>[...Array(n+1)].map((_,i)=>lerp(r0,r1,Math.pow(i/n,.8)));
function side(d,ang,az){const a=(Math.abs(d.y)>.95?V(1,0,0):UP).clone().cross(d).normalize();const s=a.applyAxisAngle(d,az);return d.clone().multiplyScalar(Math.cos(ang)).addScaledVector(s,Math.sin(ang)).normalize();}
const col=(h,s,l)=>new THREE.Color().setHSL(((h%360)+360)%360/360,s,l);
// 樹冠の奥ほど暗く(枝葉のかげ)
function crown(c,r){return p=>{const q=V((p.x-c.x)/r.x,(p.y-c.y)/r.y,(p.z-c.z)/r.z);const d=q.length();return{out:V(q.x/r.x,q.y/r.y+.25,q.z/r.z).normalize(),k:lerp(.5,1.06,THREE.MathUtils.smoothstep(d,.3,1))};};}

// ── カキ ──
export async function kaki(o={}){const S=o.state??'fruit',R=rng(o.seed??11),G=new THREE.Group(),w=new Wood(),L=new Leaves(),H=2.35,perch=[],fr=[];
  const tr=path(V(0,0,0),V(.05,1,.03),.95,9,R,{gnarl:.07});w.tube(tr,taper(.075,.055,9).map((r,i)=>i==0?.1:r),12,null,1.1);
  const C=crown(V(.03,1.52,0),V(1.0,.86,1.0));const tips=[];
  const N=7;for(let i=0;i<N;i++){const t=lerp(.72,1,i/(N-1)),a=i*2.4+R()*.5,ang=lerp(1.12,.3,i/(N-1));
    const len=lerp(.98,.86,i/(N-1))*(.88+R()*.24),b=path(at(tr,t),side(dirAt(tr,t),ang,a),len,8,R,{gnarl:.17,up:.05});w.tube(b,taper(.036,.013,8),8,null,1.6);perch.push(b);
    for(let j=0;j<9;j++){const tt=.2+.8*j/8,l2=lerp(.54,.3,j/8)*(.8+R()*.4),s=path(at(b,tt),side(dirAt(b,tt),.6+R()*.5,j*2.5+R()),l2,5,R,{gnarl:.2,up:.03});w.tube(s,taper(.012,.005,5),5,null,2);tips.push(s);
      for(let k=0;k<4;k++){const t3=.25+.25*k,q=path(at(s,t3),side(dirAt(s,t3),.7,k*2.6+R()*2),.2+R()*.12,3,R,{gnarl:.2,up:-.03});w.tube(q,taper(.0055,.003,3),4,null,2);tips.push(q);}}}
  for(const s of tips){const n=s.length>4?12:9;for(let i=0;i<n;i++){const t=.18+.82*i/(n-1),p=at(s,t),d=side(dirAt(s,t),.95+R()*.4,i*2.4+R());d.y-=.28;const c=C(p),r=R();
      const co=r<.1?col(14+R()*14,.8,.45):r<.22?col(36+R()*14,.75,.46):col(84+R()*22,.52+R()*.14,.36+R()*.12);co.multiplyScalar(c.k*1.6);
      L.add(p,d,V((R()-.5)*.9,1,(R()-.5)*.9),.82+R()*.42,co,c.out);}}
  // 実: 枝先からぶら下がる平たい玉とへた
  const order=tips.map((s,i)=>[R(),s]).sort((a,b)=>a[0]-b[0]).map(e=>e[1]);for(const s of order){const p=s[s.length-1].clone();p.y-=.055*FEATURE;const q=C(p);const dd=V((p.x-.03)/1,(p.y-1.52)/.86,p.z).length();if(dd<.72||p.z<-.55||fr.some(f=>f.distanceTo(p)<.2))continue;fr.push(p);if(fr.length>=(o.fruit??40))break;}
  if(S!='fruit'&&S!='fruitBare')fr.length=0;if(BARE.has(S))L.l.length=0;if(S=='bud')budLeaf(L);
  const fg=new THREE.SphereGeometry(.05*FEATURE,20,14);{const p=fg.attributes.position;for(let i=0;i<p.count;i++){const x=p.getX(i),z=p.getZ(i),a=Math.atan2(z,x),k=1+.035*Math.cos(4*a);p.setXYZ(i,x*k,p.getY(i)*.8,z*k);}fg.computeVertexNormals();}
  const fm=new THREE.InstancedMesh(fg,new THREE.MeshPhysicalMaterial({color:0xffffff,roughness:.42,clearcoat:.2,clearcoatRoughness:.4}),fr.length);
  const cg=new THREE.CircleGeometry(.034*FEATURE,4);cg.rotateX(-Math.PI/2);const cm=new THREE.InstancedMesh(cg,new THREE.MeshStandardMaterial({color:0x6d7434,side:THREE.DoubleSide}),fr.length);
  fr.forEach((p,i)=>{const M=new THREE.Matrix4().makeRotationY(R()*3).setPosition(p);fm.setMatrixAt(i,M);fm.setColorAt(i,col(15+R()*8,1,.43+R()*.05));cm.setMatrixAt(i,M.clone().setPosition(p.x,p.y+.0405*FEATURE,p.z));});for(const m of[fm,cm]){m.castShadow=m.receiveShadow=true;m.frustumCulled=false;G.add(m);}
  G.add(w.mesh(await bark('oak',0xf2e6d8,1.4)),L.mesh(leafGeo(.085,.128,.2,.28),leafMat(leafOvate({w:.86}),{rough:.42})));G.userData={perch,n:L.l.length,H};return G;}

// ── イロハモミジ ──
export async function momiji(o={}){const S=o.state??'green',R=rng(o.seed??5),G=new THREE.Group(),w=new Wood(),L=new Leaves(),perch=[],autumn=S=='colour';
  const C=crown(V(0,1.45,0),V(1.18,.84,1.1)),bc=()=>[1,1,1],sprays=[];
  const stems=[[.42,.2,1],[.5,2.4,.92],[.36,4.3,1.02]];const tr=path(V(0,0,0),V(.02,1,0),.42,4,R,{gnarl:.08});w.tube(tr,[.085,.066,.06,.058,.055],12,bc,1.3);
  for(const [ang,az,k] of stems){const s=path(tr[4],side(UP,ang,az),1.3*k,10,R,{gnarl:.14,up:.045});w.tube(s,taper(.046,.012,10),9,bc,1.5);
    for(let i=0;i<11;i++){const t=.16+.84*i/10,l=lerp(.95,.42,i/10)*(.8+R()*.4),b=path(at(s,t),side(dirAt(s,t),1.0-R()*.35,i*2.4+az),l,7,R,{gnarl:.2,flat:.13,up:.012});w.tube(b,taper(.017,.005,7),6,bc,2);perch.push(b);
      for(let j=0;j<11;j++){const tt=.14+.86*j/10,sd=j%2?1:-1,d=dirAt(b,tt),h=V(-d.z,0,d.x).normalize().multiplyScalar(sd);const dd=d.clone().multiplyScalar(.75).add(h).normalize();const q=path(at(b,tt),dd,lerp(.36,.18,j/10)*(.8+R()*.4),4,R,{gnarl:.2,flat:.2,up:-.035});w.tube(q,taper(.005,.002,4),4,bc,2);sprays.push(q);}}}
  for(const s of sprays)for(let i=0;i<17;i++){const t=.04+.96*i/16,p=at(s,t),d=dirAt(s,t),h=V(-d.z,0,d.x).normalize().multiplyScalar(i%2?1:-1);const dir=d.clone().multiplyScalar(.6+R()*.5).add(h.multiplyScalar(i==16?.1:.9));dir.y-=.22+R()*.25;p.add(V((R()-.5)*.03,(R()-.5)*.03,(R()-.5)*.03));const c=C(p),r=R();
      const co=autumn?(r<.2?col(20+R()*12,.9,.42):col(1+R()*11,.86,.3+R()*.1)):(r<.05?col(18+R()*12,.6,.42):col(76+R()*20,.5+R()*.12,.36+R()*.12));co.multiplyScalar(c.k*1.45);
      L.add(p,dir,V((R()-.5)*.8,1,(R()-.5)*.8+.25),.75+R()*.5,co,c.out);}
  if(BARE.has(S))L.l.length=0;if(S=='bud')budLeaf(L);
  G.add(w.mesh(await bark('willow',0xf4eee0,.5)),L.mesh(leafGeo(.088,.088,.08,.2),leafMat(leafPalmate(7,autumn?'#f4e4d4':undefined),{rough:.6})));G.userData={perch,n:L.l.length};return G;}

// ── ナンテン ──
export async function nanten(o={}){const S=o.state??'fruit',R=rng(o.seed??3),G=new THREE.Group(),w=new Wood(),L=new Leaves(),be=[],perch=[];const C=crown(V(0,.78,0),V(.56,.56,.54));
  const cane=(p,t)=>[1,.84,.64],pet=()=>[.78,.42,.34];const N=o.canes??10;
  for(let i=0;i<N;i++){const a=i*2.4,r=.05+.17*Math.sqrt(i/N),hgt=lerp(.92,.46,i/(N-1))*(.92+R()*.16);const p0=V(Math.cos(a)*r,0,Math.sin(a)*r);const s=path(p0,V(Math.cos(a)*.17,1,Math.sin(a)*.17),hgt,9,R,{gnarl:.045,up:.03});w.tube(s,taper(.0145,.0095,9),8,cane,5);perch.push(s);
    const whorls=[[1,7,.40],[.84,5,.38],[.66,i<7?4:2,.33]];
    for(const [tt,nl,len0] of whorls)for(let k=0;k<nl;k++){const az=k*2.4+R()*.6+i,el=tt>.95?lerp(.45,1.15,k/nl):1.05;const len=len0*(.8+R()*.35),d=side(UP,el,az);
        const m=path(at(s,tt),d,len,8,R,{gnarl:.04,up:-.075});w.tube(m,taper(.0045,.0018,8),4,pet,2);const red=R()<.2;
        for(let j=0;j<5;j++){const t=.34+.62*j/4,md=dirAt(m,t),h=V(-md.z,0,md.x).normalize();const sides=j==4?[0]:[-1,1];
          for(const sd of sides){const pl=len*lerp(.44,.24,j/4),pd=md.clone().multiplyScalar(sd?.62:1).addScaledVector(h,sd);const q=path(at(m,t),pd,pl,4,R,{gnarl:.05,up:-.06});w.tube(q,taper(.0022,.0012,4),3,pet,2);
            for(let z=0;z<9;z++){const last=z==8,tz=last?1:.2+.75*Math.floor(z/2)/3.6,qd=dirAt(q,tz),qh=V(-qd.z,0,qd.x).normalize(),ld=qd.clone().multiplyScalar(.75).addScaledVector(qh,last?0:(z%2?1:-1));ld.y-=.12;const p=at(q,tz),c=C(p),rr=R();
              const co=red?col(4+R()*22,.62,.36+R()*.1):rr<.07?col(20+R()*12,.6,.42):col(92+R()*24,.42+R()*.12,.3+R()*.13);co.multiplyScalar(c.k*1.5);L.add(p,ld,V((R()-.5)*.5,1,(R()-.5)*.5),.78+R()*.45,co,c.out);}}}}
    // 実の房: 茎の先から立ち、重みで少し傾く円すい形
    if(S!='green'&&i<(o.pan??6)){const top=s[s.length-1],ax=path(top,V(Math.cos(a)*.7+.1,1,Math.sin(a)*.5+.5),.30,7,R,{gnarl:.05,up:-.12});w.tube(ax,taper(.004,.002,7),4,pet,2);
      for(let k=0;k<13;k++){const t=.2+.8*k/12,q=path(at(ax,t),side(dirAt(ax,t),1.05,k*2.4),lerp(.15,.04,k/12),3,R,{gnarl:.1,up:-.09});w.tube(q,taper(.0018,.001,3),3,pet,2);const nb=Math.round(lerp(9,3,k/12));for(let z=0;z<nb;z++){const p=at(q,.25+.75*z/Math.max(1,nb-1));p.add(V((R()-.5)*.03,(R()-.5)*.026,(R()-.5)*.03));be.push(p);}}}}
  const bm=new THREE.InstancedMesh(new THREE.SphereGeometry(.0125*FEATURE*(S=='bloom'?.72:1),12,9),new THREE.MeshPhysicalMaterial({color:0xffffff,roughness:.25,clearcoat:.6,clearcoatRoughness:.25}),be.length);be.forEach((p,i)=>{const s=.85+R()*.3;bm.setMatrixAt(i,new THREE.Matrix4().makeScale(s,s,s).setPosition(p));bm.setColorAt(i,S=='bloom'?col(48+R()*8,.4,.88+R()*.06):col(354+R()*8,.95,.36+R()*.08));});bm.castShadow=bm.receiveShadow=true;bm.frustumCulled=false;
  G.add(bm,w.mesh(await bark('willow',0xffe2b4,.4)),L.mesh(leafGeo(.021,.058,.2,.18),leafMat(leafOvate({w:.8,tip:.4,veins:4}),{rough:.45,blend:.55})));G.userData={perch,n:L.l.length,berries:be.length};return G;}

// ── アカマツ ──
export async function pine(o={}){const R=rng(o.seed??8),G=new THREE.Group(),w=new Wood(),L=new Leaves(),perch=[],shoots=[];
  const red=(p)=>{const t=THREE.MathUtils.smoothstep(p.y,.25,1.15);return[lerp(1.15,2.9,t),lerp(.95,1.3,t),lerp(.85,.8,t)];};
  const cur=new THREE.CatmullRomCurve3([V(0,0,0),V(.07,.35,.02),V(.2,.72,.03),V(.17,1.1,0),V(.02,1.45,-.02),V(-.03,1.78,0),V(.05,2.08,.02)]);const tr=cur.getPoints(26);w.tube(tr,tr.map((_,i)=>i==0?.115:lerp(.088,.018,Math.pow(i/26,.9))),14,red,1.0);
  const br=[[.40,.25,.92],[.47,3.3,.78],[.56,1.7,.55],[.62,5.4,.72],[.69,2.9,.72],[.76,.5,.66],[.82,4.2,.5],[.88,2.2,.46],[.93,5.9,.38],[.99,3.6,.26],[.995,1.0,.24]];
  for(const [t,az,len] of br){const d=V(Math.cos(az),t>.95?.8:.16,Math.sin(az)*.85);const b=path(at(tr,t),d,len,9,R,{gnarl:.2,flat:.1,up:.02});w.tube(b,taper(lerp(.034,.012,(t-.4)/.6),.007,9),8,red,1.6);perch.push(b);
    const nb=Math.round(lerp(6,11,len/.92));for(let j=0;j<nb;j++){const tt=.34+.66*j/(nb-1),dd=dirAt(b,tt),sd=j%2?1:-1,h=V(-dd.z,0,dd.x).normalize().multiplyScalar(sd);const q=path(at(b,tt),dd.clone().multiplyScalar(.7).add(h).add(V(0,.22,0)),lerp(.33,.17,j/nb)*(.8+R()*.4),4,R,{gnarl:.16,up:.05});w.tube(q,taper(.0085,.004,4),5,red,2);
      for(let k=0;k<9;k++){const t3=.2+.8*k/8,sd2=dirAt(q,t3);const e=at(q,t3),sdir=V(sd2.x*.55+(R()-.5)*1.1,.85+R()*.3,sd2.z*.55+(R()-.5)*1.1).normalize();shoots.push([e,sdir,.07+R()*.05,b]);}}}
  for(const [p,d,l,b] of shoots){const s=[p,p.clone().addScaledVector(d,l)];w.tube(s,[.0042,.003],4,()=>[.95,.62,.4],2);const mid=at(b,.6);const out=p.clone().sub(mid);out.y=out.y*1.2+.22;out.normalize();const k=lerp(.62,1.08,clamp((p.y-mid.y+.06)/.2,0,1));
    const n=o.needles??52;for(let i=0;i<n;i++){const t=.15+.85*Math.sqrt(i/n),nd=side(d,lerp(1.25,.35,t)+(R()-.5)*.25,i*2.4);const co=col(92+R()*26,.46+R()*.14,.13+R()*.1).multiplyScalar(k*1.25);const o2=out.clone().multiplyScalar(.8).add(nd.clone().multiplyScalar(.6)).normalize();L.add(p.clone().addScaledVector(d,l*t),nd,V(R()-.5,R()-.5,1),.8+R()*.4,co,o2);}}
  const ng=new THREE.PlaneGeometry(.0042,.088,1,2);ng.translate(0,.044,0);{const p=ng.attributes.position;for(let i=0;i<p.count;i++){const y=p.getY(i)/.088;p.setZ(i,-y*y*.008);if(y>.9)p.setX(i,p.getX(i)*.35);}ng.computeVertexNormals();}
  G.add(w.mesh(await bark('oak',0xffffff,1.5)),L.mesh(ng,leafMat(null,{rough:1,alphaTest:0,blend:.7})));G.userData={perch,n:L.l.length};return G;}
export const KINDS={kaki,momiji,nanten,pine};
