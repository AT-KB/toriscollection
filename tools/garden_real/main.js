import * as THREE from 'three';
import {KINDS} from './plants_real.js';
let R0;
window.renderPlants=async(o)=>{const W=o.w??1080,H=o.h??1350,ss=o.ss??2.5;
  R0?.dispose();const r=R0=new THREE.WebGLRenderer({antialias:true,alpha:true,preserveDrawingBuffer:true});r.setSize(W*ss,H*ss,false);r.setClearColor(0,0);r.shadowMap.enabled=true;r.shadowMap.type=THREE.PCFShadowMap;
  r.toneMapping=THREE.NeutralToneMapping;r.toneMappingExposure=o.exp??.86;const s=new THREE.Scene();if(!o.close)s.fog=new THREE.FogExp2(0xc4d2d6,.0135);
  const cam=new THREE.PerspectiveCamera(o.fov??46,W/H,.1,200);cam.position.set(...(o.cam??[.2,1.45,9.5]));cam.lookAt(...(o.look??[-.4,1.6,0]));
  s.add(new THREE.HemisphereLight(0xd3e6ff,0x7d9154,o.hemi??1.9));const sun=new THREE.DirectionalLight(0xfff0d2,o.sun??4.6);const T=o.target??[0,0,0];sun.position.set(T[0]+7,T[1]+8.5,T[2]+4.5);sun.target.position.set(...T);s.add(sun.target);sun.castShadow=true;const e=o.ext??10;
  sun.shadow.mapSize.set(8192,8192);Object.assign(sun.shadow.camera,{left:-e,right:e,top:e,bottom:-e,near:.5,far:40});sun.shadow.bias=-.0004;sun.shadow.normalBias=.012;sun.shadow.radius=2;s.add(sun);
  const info=[];const groups=[];for(const p of o.plants){const g=await KINDS[p.kind](p.opt??{});g.position.set(p.x,0,p.z);g.scale.setScalar(p.k??1);g.rotation.y=p.rot??0;s.add(g);g.updateMatrixWorld(true);cam.updateMatrixWorld(true);groups.push(g);
    const pp=[];for(const b of g.userData.perch)for(let i=1;i<b.length;i++){const v=b[i].clone().applyMatrix4(g.matrixWorld);const q=v.clone().project(cam);pp.push([+((q.x+1)/2*W).toFixed(1),+((1-q.y)/2*H).toFixed(1),+v.distanceTo(cam.position).toFixed(2)]);}info.push({kind:p.kind,n:g.userData.n,perch:pp});}
  const gr=new THREE.Mesh(new THREE.PlaneGeometry(80,80),new THREE.ShadowMaterial({opacity:o.shadow??.4}));gr.rotation.x=-Math.PI/2;gr.receiveShadow=true;s.add(gr);
  r.render(s,cam);const url=r.domElement.toDataURL('image/png');gr.visible=false;r.render(s,cam);return{all:url,plant:r.domElement.toDataURL('image/png'),info};};
window.ready=true;
