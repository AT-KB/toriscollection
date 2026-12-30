import * as THREE from 'three';
import {KINDS} from './plants_real.js';
let R0;
// 庭の距離の絵(tools/garden_render/depth.js、軸に沿った距離 / 60m を 24 ビット)。庭のほうが手前なら、植物のその点は描かない。
const FAR=60, GLSL=`uniform sampler2D uGD; uniform vec2 uRes; varying float vDist;
float gardenZ(){vec3 c=texture2D(uGD,gl_FragCoord.xy/uRes).rgb*255.;return dot(c,vec3(65536.,256.,1.))/16777215.*${FAR.toFixed(1)};}`;
function clip(m,u,test){const old=m.onBeforeCompile;m.onBeforeCompile=(s,r)=>{old?.call(m,s,r);Object.assign(s.uniforms,u);
    s.vertexShader='varying float vDist;\n'+s.vertexShader.replace('#include <project_vertex>','#include <project_vertex>\nvDist=-mvPosition.z;');
    s.fragmentShader=GLSL+'\n'+s.fragmentShader.replace('void main() {','void main() {\n'+test);};
  const k=m.uuid;m.customProgramCacheKey=()=>k;}
// 鳥の止まる所: 枝の上の点から、絵の上で散らばるように選ぶ(てっぺん・左右・低い所)。低い所は地面の場所と 2.2m 以内でつながるように。
const WANT={tree:[[0,1],[-.8,.62],[.8,.66],[-.35,.28],[.5,.2]],low:[[-.75,.72],[.05,1],[.8,.7]]};
function places(g,cam,form,W,H){const c=[];for(const b of g.userData.perch)for(let i=form=='low'?b.length-1:2;i<b.length;i++){const v=b[i].clone().applyMatrix4(g.matrixWorld),q=v.clone().project(cam);c.push({v,x:(q.x+1)/2*W,y:(1-q.y)/2*H,d:v.distanceTo(cam.position)});}
  const X=c.map(p=>p.x),Y=c.map(p=>p.y),x0=Math.min(...X),x1=Math.max(...X),y0=Math.min(...Y),y1=Math.max(...Y),out=[];
  for(const [u,t] of WANT[form]){const tx=(x0+x1)/2+u*(x1-x0)/2,ty=y1+(y0-y1)*t;let best=null,bd=1e9;for(const p of c){if(out.some(o=>o.v.distanceTo(p.v)<.3))continue;const dd=Math.hypot((p.x-tx)/(x1-x0),(p.y-ty)/(y1-y0));if(dd<bd){bd=dd;best=p;}}if(best)out.push(best);}
  return out.map(p=>({x:+p.x.toFixed(1),y:+p.y.toFixed(1),d:+p.d.toFixed(2),g:[p.v.x,p.v.y,p.v.z].map(n=>+n.toFixed(2))}));}
window.renderPlants=async(o)=>{const W=o.w??1080,H=o.h??1350,ss=o.ss??2;
  R0?.dispose();const r=R0=new THREE.WebGLRenderer({antialias:true,alpha:true,preserveDrawingBuffer:true});r.setSize(W*ss,H*ss,false);r.setClearColor(0,0);r.shadowMap.enabled=true;r.shadowMap.type=THREE.PCFShadowMap;
  r.toneMapping=THREE.NeutralToneMapping;r.toneMappingExposure=o.exp??.86;const s=new THREE.Scene();if(!o.close)s.fog=new THREE.FogExp2(0xc4d2d6,.0135);
  const cam=new THREE.PerspectiveCamera(o.fov??46,W/H,.1,200);cam.position.set(...(o.cam??[.2,1.45,9.5]));cam.lookAt(...(o.look??[-.4,1.6,0]));cam.updateMatrixWorld(true);
  s.add(new THREE.HemisphereLight(0xd3e6ff,0x7d9154,o.hemi??1.9));const sun=new THREE.DirectionalLight(0xfff0d2,o.sun??4.6);const T=o.target??[0,0,0];sun.position.set(T[0]+7,T[1]+8.5,T[2]+4.5);sun.target.position.set(...T);s.add(sun.target);sun.castShadow=true;const e=o.ext??10;
  sun.shadow.mapSize.set(8192,8192);Object.assign(sun.shadow.camera,{left:-e,right:e,top:e,bottom:-e,near:.5,far:40});sun.shadow.bias=-.0004;sun.shadow.normalBias=.012;sun.shadow.radius=2;s.add(sun);
  const info=[];for(const p of o.plants){const g=await KINDS[p.kind](p.opt??{});g.position.set(p.x,0,p.z);g.scale.setScalar(p.k??1);g.rotation.y=p.rot??0;s.add(g);g.updateMatrixWorld(true);
    info.push({kind:p.kind,n:g.userData.n,perches:places(g,cam,p.form??'tree',W,H)});}
  const gr=new THREE.Mesh(new THREE.PlaneGeometry(80,80),new THREE.ShadowMaterial({opacity:o.shadow??.4}));gr.rotation.x=-Math.PI/2;gr.receiveShadow=true;s.add(gr);
  if(o.depth){const t=await new THREE.TextureLoader().loadAsync(o.depth);t.minFilter=t.magFilter=THREE.NearestFilter;t.generateMipmaps=false;const u={uGD:{value:t},uRes:{value:new THREE.Vector2(W*ss,H*ss)}};
    const seen=new Set();s.traverse(m=>{if(m.isMesh&&m!==gr&&!seen.has(m.material)){seen.add(m.material);clip(m.material,u,'if(gardenZ()<vDist-.02)discard;');}});
    // 影は地面と草(高さ 35cm まで)に落とす。餌台・丸太の上のほう・空には落とさない。高さは、その点の視線から。
    const th=Math.tan(THREE.MathUtils.degToRad(cam.fov/2));clip(gr.material,{...u,uM:{value:cam.matrixWorld},uT:{value:new THREE.Vector2(th*W/H,th)}},
      'float gz=gardenZ();vec2 nd=gl_FragCoord.xy/uRes*2.-1.;float gy=(uM*vec4(nd*uT*gz,-gz,1.)).y;if(gz>58.||gy>.35)discard;');
    const f=gr.material.onBeforeCompile;gr.material.onBeforeCompile=(a,b)=>{f(a,b);a.fragmentShader='uniform mat4 uM;uniform vec2 uT;\n'+a.fragmentShader;};}
  r.render(s,cam);const url=r.domElement.toDataURL('image/png');gr.visible=false;r.render(s,cam);return{all:url,plant:r.domElement.toDataURL('image/png'),info};};
window.ready=true;
