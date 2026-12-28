import * as THREE from 'three';
import {Tree} from '@dgreenheck/ez-tree';
import {GLTFExporter} from 'three/examples/jsm/exporters/GLTFExporter.js';
const base=o=>{o.bark.type='birch';o.branch.levels=3;o.branch.angle={1:52,2:50,3:42};o.branch.children={0:9,1:5,2:3};o.branch.length={0:34,1:22,2:11,3:5};o.branch.radius={0:1.5,1:.75,2:.7,3:.7};o.branch.start={1:.36,2:.25,3:.2};o.branch.sections={0:8,1:5,2:3,3:1};o.branch.segments={0:8,1:5,2:3,3:3};o.branch.gnarliness={0:.03,1:.12,2:.12,3:.05};o.branch.taper={0:.7,1:.7,2:.7,3:.7};o.branch.force={direction:{x:0,y:1,z:0},strength:.012};o.leaves.billboard='double';o.leaves.count=6;o.leaves.size=3.1;o.leaves.sizeVariance=.7;o.leaves.start=.1};
// имя: [высота м, цвет листвы (яркий), цвет коры, лист, побелка, настройки, зерно]
export const K={
 chinara:[10.5,0x86f04a,0xb8a888,'oak',1,o=>{},11],
 karagach:[8,0x52dc7c,0x8a6a50,'ash',1,o=>{o.bark.type='oak';o.branch.angle={1:42,2:55,3:50};o.branch.length={0:24,1:26,2:12,3:5};o.branch.start={1:.42,2:.35,3:.2};o.branch.force.strength=.004;o.leaves.size=2.9},23],
 topol:[12.5,0xfff27a,0xc8c4b4,'aspen',1,o=>{o.branch.children={0:26,1:4,2:2};o.branch.angle={1:24,2:26,3:30};o.branch.length={0:52,1:13,2:6,3:3.5};o.branch.radius={0:1.25,1:.4,2:.6,3:.6};o.branch.start={1:.12,2:.15,3:.2};o.branch.force.strength=.03;o.leaves.size=2.2},5],
 tut:[6,0xffc46e,0xa88868,'aspen',1,o=>{o.bark.type='willow';o.branch.angle={1:62,2:48,3:45};o.branch.length={0:17,1:17,2:10,3:5};o.branch.start={1:.5,2:.2,3:.15};o.branch.force.strength=.006;o.leaves.size=3},41],
 katalpa:[7.5,0xc2f85e,0x9c8468,'oak',1,o=>{o.branch.angle={1:48,2:46,3:40};o.branch.length={0:26,1:17,2:9,3:4.5};o.branch.start={1:.5,2:.2,3:.15};o.leaves.count=5;o.leaves.size=3.8},17],
 kust:[1.2,0x8ce860,0x7a6450,'ash',0,o=>{o.branch.levels=2;o.branch.children={0:9,1:4};o.branch.angle={1:58,2:45};o.branch.length={0:7,1:12,2:6};o.branch.radius={0:.7,1:.6,2:.6};o.branch.start={1:0,2:.15};o.branch.sections={0:2,1:3,2:1};o.branch.segments={0:4,1:3,2:3};o.leaves.count=8;o.leaves.size=3.2},3],
};
const SEEDS=[0,18,36];
function part(src,idx,color,uvFlag,ce,half,h){ // выбранные треугольники -> своя сетка, COLOR = тень внутри кроны
 const P=src.attributes.position,N=src.attributes.normal,U=src.attributes.uv,p=[],n=[],u=[],c=[];const v=new THREE.Vector3(),q=new THREE.Vector3();
 for(const i of idx){v.fromBufferAttribute(P,i);p.push(v.x,v.y,v.z);
  if(uvFlag){q.copy(v).sub(ce).divide(half);const d=Math.min(1,q.length()),s=(.74+.26*d)*(.86+.22*Math.min(1,Math.max(0,q.y*.5+.5)));c.push(s,s,s);q.y+=.3;q.normalize();n.push(q.x,q.y,q.z)}
  else{c.push(color.r,color.g,color.b);n.push(N.getX(i),N.getY(i),N.getZ(i))}
  u.push(U.getX(i),U.getY(i))}
 const g=new THREE.BufferGeometry();g.setAttribute('position',new THREE.Float32BufferAttribute(p,3));g.setAttribute('normal',new THREE.Float32BufferAttribute(n,3));g.setAttribute('uv',new THREE.Float32BufferAttribute(u,2));g.setAttribute('color',new THREE.Float32BufferAttribute(c,3));return g}
export function make(name,v,mid){
 const [H,leaf,bark,lt,white,mod,seed]=K[name];const t=new Tree();t.loadPreset('Oak Medium');const o=t.options;base(o);mod(o);o.seed=seed+SEEDS[v];o.leaves.type=lt;t.generate();
 const b=t.branchesMesh.geometry,l=t.leavesMesh.geometry;b.computeBoundingBox();l.computeBoundingBox();const k=H/Math.max(l.boundingBox.max.y,b.boundingBox.max.y);
 b.scale(k,k,k);l.scale(k,k,k);l.computeBoundingBox();const ce=l.boundingBox.getCenter(new THREE.Vector3()),half=l.boundingBox.getSize(new THREE.Vector3()).multiplyScalar(.5);
 let bi=[...b.index.array],li=[...l.index.array];
 if(mid){ // те же ствол и главные ветви (идут первыми), каждый четвёртый лист, крупнее
  const S=o.branch.sections,G=o.branch.segments;const n=(S[0]*G[0]+o.branch.children[0]*S[1]*G[1])*6;bi=bi.slice(0,n);
  const P=l.attributes.position,out=[];const step=6;for(let q=0;q*6<li.length;q+=step){const i=li.slice(q*6,q*6+6),u=[...new Set(i)],m=new THREE.Vector3(),w=new THREE.Vector3();u.forEach(j=>m.add(w.fromBufferAttribute(P,j)));m.divideScalar(u.length);u.forEach(j=>{w.fromBufferAttribute(P,j).sub(m).multiplyScalar(2.05).add(m);P.setXYZ(j,w.x,w.y,w.z)});out.push(...i)}li=out}
 const gB=part(b,bi,new THREE.Color(bark),false,ce,half,H),gL=part(l,li,null,true,ce,half,H);
 if(white){const P=gB.attributes.position,C=gB.attributes.color;/* побелка: цвет вершин ниже 1 м в шейдере, тут не нужна */}
 const g=new THREE.Group();const mB=new THREE.Mesh(gB,new THREE.MeshStandardMaterial({name:'bark',color:0xffffff,vertexColors:true}));mB.name='bark';
 const mL=new THREE.Mesh(gL,new THREE.MeshStandardMaterial({name:'leaves',color:leaf,vertexColors:true,side:THREE.DoubleSide}));mL.name='leaves';g.add(mB,mL);
 g.userData={leafTint:'#'+leaf.toString(16),leaf:lt};g.tex=[t.branchesMesh.material.map,t.leavesMesh.material.map];g.tris=[bi.length/3,li.length/3];return g}
function look(g){g.traverse(m=>{if(!m.isMesh)return;m.castShadow=m.receiveShadow=true;if(m.name=='bark'){m.material=new THREE.MeshStandardMaterial({vertexColors:true,map:g.tex[0],roughness:1});m.material.onBeforeCompile=s=>{s.vertexShader=s.vertexShader.replace('#include <common>','#include <common>\nvarying float vH;').replace('#include <begin_vertex>','#include <begin_vertex>\nvH=position.y;');s.fragmentShader=s.fragmentShader.replace('#include <common>','#include <common>\nvarying float vH;').replace('#include <color_fragment>','#include <color_fragment>\ndiffuseColor.rgb=mix(vec3(.9),diffuseColor.rgb,step(1.,vH));')}}
 else{const c=m.material.color;m.material=new THREE.MeshLambertMaterial({color:c.clone().multiplyScalar(2.3),vertexColors:true,map:g.tex[1],alphaTest:.4,side:THREE.DoubleSide});m.material.onBeforeCompile=s=>{s.fragmentShader=s.fragmentShader.replace('#include <normal_fragment_begin>','float faceDirection=1.;vec3 normal=normalize(vNormal);vec3 nonPerturbedNormal=normal;')}}})}
window.stats={};
window.run=async(list,mid,W,H,cam)=>{const r=new THREE.WebGLRenderer({antialias:true,preserveDrawingBuffer:true});r.setSize(W,H);document.body.replaceChildren(r.domElement);r.shadowMap.enabled=true;
 const s=new THREE.Scene();s.background=new THREE.Color(0x8fbbe2);s.fog=new THREE.Fog(0xe6dccb,60,190);const sun=new THREE.DirectionalLight(0xfff0d8,2.6);sun.position.set(-18,30,26);sun.castShadow=true;sun.shadow.mapSize.set(4096,4096);sun.shadow.bias=-.0006;Object.assign(sun.shadow.camera,{left:-40,right:40,top:40,bottom:-40,far:120});s.add(sun,new THREE.HemisphereLight(0xe6f0ff,0xb0b080,2.6));
 const gr=new THREE.Mesh(new THREE.PlaneGeometry(400,400),new THREE.MeshLambertMaterial({color:0x8ea05a}));gr.rotation.x=-Math.PI/2;gr.receiveShadow=true;s.add(gr);
 for(const [n,v,x,z] of list){const g=make(n,v,mid);look(g);g.position.set(x,0,z);window.stats[n+v+(mid?'m':'')]=g.tris;s.add(g)}
 const c=new THREE.PerspectiveCamera(cam[6]||40,W/H,.1,500);c.position.set(...cam.slice(0,3));c.lookAt(...cam.slice(3,6));for(let i=0;i<5;i++){r.render(s,c);await new Promise(f=>setTimeout(f,300))}return window.stats};
window.glb=async(n,v,mid)=>{const g=make(n,v,mid);const b=await new GLTFExporter().parseAsync(g,{binary:true});let s='';const u=new Uint8Array(b);for(let i=0;i<u.length;i+=32768)s+=String.fromCharCode(...u.subarray(i,i+32768));return btoa(s)};
window.ready=1;
