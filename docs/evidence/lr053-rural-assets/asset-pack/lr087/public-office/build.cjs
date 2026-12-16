'use strict';
// Original fictional OROM public-service office, LR-087. No third-party geometry or fonts.
// Run: node build.cjs OUTPUT_DIRECTORY. Requires only Node's standard library.
const MATERIALS={
  chalk:[.79,.69,.52],chalk_light:[.89,.81,.66],stone:[.39,.35,.28],stone_mid:[.49,.45,.36],stone_light:[.59,.53,.42],
  roof:[.28,.27,.22],ridge:[.37,.35,.27],wood:[.30,.19,.12],wood_light:[.50,.30,.16],wood_edge:[.63,.41,.24],
  ivory:[.93,.87,.71],blue:[.115,.27,.29],glass:[.26,.43,.45],glass_light:[.45,.60,.57],
  floor:[.59,.51,.40],slab:[.66,.58,.44],plaster_inner:[.86,.79,.67],dark:[.135,.102,.075]
};
const EPS=1e-7;
const sub=(a,b)=>a.map((x,i)=>x-b[i]), dot=(a,b)=>a.reduce((v,x,i)=>v+x*b[i],0), mag=v=>Math.hypot(...v);
const cross=([a,b,c],[d,e,f])=>[b*f-c*e,c*d-a*f,a*e-b*d];
const unit=v=>v.map(x=>x/mag(v));const clamp=(x,l,h)=>Math.min(Math.max(x,l),h);
const LABELS={
  'М':['10001','11011','10101','10101','10001','10001','10001'],
  'И':['10001','10001','10011','10101','11001','10001','10001'],
  'Л':['00111','01101','01001','01001','01001','11001','10001'],
  'Т':['11111','00100','00100','00100','00100','00100','00100'],
  'С':['01111','11000','10000','10000','10000','11000','01111'],
  'Я':['01111','11001','10001','01111','00101','01001','11001'],
  'Қ':['10001','10010','10100','11000','10100','10010','10011','00001'],
  'А':['00100','01010','10001','10001','11111','10001','10001'],
  'Б':['11111','10000','10000','11110','10001','10001','11110'],
  'У':['10001','10001','01010','00100','00100','01000','10000'],
  'Г':['11111','10000','10000','10000','10000','10000','10000'],
  'О':['01110','10001','10001','10001','10001','10001','01110'],
  'Ҳ':['10001','10001','10001','11111','10001','10001','10011','00001']
};
function sculpt(far=false) {
 const F=[];
 const farPalette={dark:'wood',stone_light:'stone_mid',chalk_light:'chalk',floor:'slab',plaster_inner:'chalk',wood_edge:'wood_light',glass_light:'glass'};
 function poly(v,m,group){
   if (!MATERIALS[m]) throw Error('unknown material '+m);
   const w=cross(sub(v[1],v[0]),sub(v[2],v[0]));
   if(mag(w)<EPS) throw Error('degenerate '+group);
   F.push({v,m:far?(farPalette[m]??m):m,g:group,n:unit(w)});
 }
 function box(x1,y1,z1,x2,y2,z2,m,g){
   if(x2-x1<EPS||y2-y1<EPS||z2-z1<EPS) throw Error('box '+g);
   const a=[x1,y1,z1], b=[x2,y1,z1], c=[x2,y2,z1], d=[x1,y2,z1], e=[x1,y1,z2], f=[x2,y1,z2], h=[x1,y2,z2], j=[x2,y2,z2];
   for (const face of [[b,a,d,c],[e,f,j,h],[a,e,h,d],[f,b,c,j],[a,b,f,e],[d,h,j,c]]) poly(face,m,g);
 }
 function prX(x0,x1,p,m,g){
   // Input profile in (y,z), counterclockwise seen from +x.
   const a=p.map(([y,z])=>[x0,y,z]), b=p.map(([y,z])=>[x1,y,z]);
   poly(a.slice().reverse(),m,g); poly(b,m,g);
   p.forEach((_,i)=>{const j=(i+1)%p.length;poly([a[i],a[j],b[j],b[i]],m,g);});
 }
 function prZ(z0,z1,p,m,g){
   // Input profile in (x,y), counterclockwise seen from +z.
   const a=p.map(([x,y])=>[x,y,z0]),b=p.map(([x,y])=>[x,y,z1]);
   poly(a.slice().reverse(),m,g);poly(b,m,g);
   p.forEach((_,i)=>{const j=(i+1)%p.length;poly([a[i],a[j],b[j],b[i]],m,g);});
 }
 function glyph(label,cx,y,z,w,dotY=w,group='letters'){
   const x=cx-((label.length*6-1)*w)/2;
   [...label].forEach((l,i)=>LABELS[l].forEach((row,j)=>{
     for (let a=0; a<5;){
       if(row[a]==='0'){a++;continue;}
       let b=a+1;while(b<5&&row[b]==='1')b++;
       const left=x+(i*6+a)*w,right=x+(i*6+b)*w,top=y-j*dotY,bottom=top-dotY;
       poly([[left,bottom,z],[right,bottom,z],[right,top,z],[left,top,z]],'ivory',group);a=b;
     }
   }));
 }
 function window(x,w){
   box(x-w/2,.98,2.97,x+w/2,2.14,3.16,'wood','facade');
   box(x-w/2+.105,1.077,3.16,x+w/2-.105,2.033,3.19,'glass','facade');
   if(!far){
     const l=x-w/2+.12,r=x+w/2-.12;
     poly([[l,1.98,3.191],[r,1.98,3.191],[r,1.72,3.191],[l,1.82,3.191]].reverse(),'glass_light','facade');
     box(x-.032,1.07,3.188,x+.032,2.04,3.226,'wood_light','facade');
     box(l,1.666,3.188,r,1.712,3.222,'wood_light','facade');
   }
   if(!far)box(x-w/2-.075,.91,3.065,x+w/2+.075,.99,3.25,'slab','facade');
 }
 // Y=0 is front approach grade; façade +Z. Only front visitor room is modeled.
 box(-4.36,-.04,-3.12,4.36,.24,3.18,'stone','foundation');
 if(!far)box(-4.05,.21,-2.84,4.05,.24,3.13,'floor','foundation');
 box(-4.32,.22,-3.04,-4.03,3.03,3.09,'chalk','side');
 box(4.03,.22,-3.04,4.32,3.03,3.09,'chalk','side');
 box(-4.32,.22,-3.09,4.32,3.03,-2.84,'chalk','shell');
 if(!far)box(-4.10,.24,-.69,4.10,2.83,-.49,'plaster_inner','visitor');
 // Front wall separates side masses and head; portal clear opening at x +/-0.70.
 box(-4.32,.24,2.89,-.84,3.03,3.14,'chalk','facade');
 box(.84,.24,2.89,4.32,3.03,3.14,'chalk','facade');
 box(-.84,2.24,2.89,.84,3.03,3.14,'chalk','facade');
 box(-4.32,.24,3.14,-.84,.58,3.182,'stone','facade');
 box(.84,.24,3.14,4.32,.58,3.182,'stone','facade');
 if(!far)box(-4.32,2.64,3.14,4.32,2.72,3.183,'chalk_light','facade');
 window(-2.46,1.60);window(2.46,1.60);
 if(!far){
   for(const [z,s] of [[-3.07,'back'],[3.184,'front']]){
     for(let row=0;row<2;row++)for(let i=0;i<13;i++){
       let l=-4.24+i*.655+(row?.09:0);let r=Math.min(4.24,l+.618);
       if(r<=l|| (s==='front'&&l<.84&&r>-.84)) continue;
       const y=.255+row*.145, m=['stone_mid','stone_light','stone'][((i*11+row*7)%7)%3];
       box(l,y,z-(s==='back'?.023:0),r,y+.122,z+(s==='front'?.02:0.012),m,s==='front'?'facade':'shell');
     }
   }
   for(let side of [-1,1])for(let i=0;i<12;i++){
      const z=-2.95+i*.493;
      box(side<0?-4.351:4.32,.257,z,side<0?-4.32:4.351,.397,z+.445,i%3===2?'stone_light':'stone_mid','side');
   }
   box(-4.325,2.78,3.142,4.325,2.93,3.192,'wood','facade');
   for(let i=0;i<19;i++){
     const x=-4.19+i*.465;
     poly([[x,2.856,3.197],[x+.063,2.816,3.197],[x+.132,2.856,3.197],[x+.063,2.901,3.197]],'wood_edge','facade');
   }
 }
 // Shallow gable and eaves. The gable geometry has no modeled attic/working rooms.
 prZ(-3.1,3.6,[[-4.34,3.01],[4.34,3.01],[0,3.88]],'chalk_light','roof');
 if(!far)for(const z of [-3.55,3.52]){
   box(-4.59,2.987,z,4.59,3.046,z+.1,'wood','roof');
 }
 const left=[[-4.64,3.012],[-.00,3.948],[-.00,4.015],[-4.64,3.091]];
 const right=[[.00,3.948],[4.64,3.012],[4.64,3.091],[.00,4.015]];
 for(const p of [left,right])prZ(-3.55,3.59,p,'roof','roof');
 box(-.075,3.970,-3.58,.075,4.046,3.62,'ridge','roof');
 if(!far)for(let i=0;i<13;i++){
   const z=-3.50+i*.585;
   for(const p of [left,right]){
     const elevated=p.map(([x,y])=>[x,y+.015]);prZ(z,z+.044,elevated,'ridge','roof-detail');
   }
 }
 // Open public canopy, approachable level threshold, and generic wayfinding.
 box(-1.91,2.53,3.109,1.91,2.66,4.49,'wood','porch');
 box(-2.00,2.659,3.13,2.00,2.743,4.56,'roof','porch');
 box(-2.02,2.54,4.44,2.02,2.66,4.56,'wood_light','porch');
 for(const x of [-1.74,1.74]){
   box(x-.078,.24,4.278,x+.078,2.54,4.434,'wood','porch');
   if(!far)box(x-.135,.24,4.24,x+.135,.35,4.474,'stone_mid','porch');
   if(!far)box(x-.095,2.431,4.25,x+.095,2.541,4.46,'wood_light','porch');
 }
 box(-2.10,0,3.12,2.10,.24,4.68,'slab','access');
 prX(-.86,.86,[[-.045,7.92],[-.045,4.68],[.24,4.68],[0,7.92]],'slab','access');
 for(const side of [-1,1]){
   const m=side<0?[-.91,-.86]:[.86,.91];
   prX(m[0],m[1],[[0,7.92],[.24,4.68],[.29,4.68],[.05,7.92]],'stone_mid','access');
 }
 box(-.84,.244,3.06,-.703,2.25,3.177,'wood_light','facade');
 box(.703,.244,3.06,.84,2.25,3.177,'wood_light','facade');
 box(-.84,2.23,3.06,.84,2.32,3.177,'wood_light','facade');
 // The approximate LOD has a deep shaded static entrance face; the detailed mesh leaves open space.
 if(far)box(-.70,.24,2.898,.70,2.229,2.9,'blue','facade');
 else {
   box(-.81,.28,2.56,-.718,2.18,3.04,'wood','visitor');
   box(-.719,1.10,2.66,-.684,1.133,2.74,'wood_edge','visitor');
   box(-4.01,.24,-.46,-3.81,2.45,3.047,'plaster_inner','visitor');
   box(3.81,.24,-.46,4.01,2.45,3.047,'plaster_inner','visitor');
   for(const d of [1.2,1.58]){
     box(-3.12,.245,d,-3.065,.49,d+.061,'wood','visitor-furniture');
     box(-1.74,.245,d,-1.685,.49,d+.061,'wood','visitor-furniture');
   }
   box(-3.175,.47,1.155,-1.64,.55,1.66,'wood_light','visitor-furniture');
   box(-3.175,.70,1.185,-1.64,.865,1.255,'wood_light','visitor-furniture');
   box(-3.15,.49,1.195,-3.09,.86,1.263,'wood','visitor-furniture');
   box(-1.74,.49,1.195,-1.68,.86,1.263,'wood','visitor-furniture');
   box(1.63,.244,.06,3.66,1.20,.62,'wood','visitor-furniture');
   box(1.54,1.19,.01,3.71,1.257,.69,'wood_light','visitor-furniture');
   box(.88,.244,.06,1.62,.93,.62,'wood','visitor-furniture');
   box(.83,.916,.01,1.6,.986,.69,'wood_light','visitor-furniture');
   box(1.91,1.20,.694,3.36,1.229,.701,'ivory','visitor-furniture');
   box(.73,1.49,-.48,2.21,1.83,-.443,'blue','visitor');
   glyph('ҚАБУЛГОҲ',1.47,1.772,-.441,.027,.025,'visitor');
 }
 box(-1.40,3.091,3.594,1.40,3.508,3.638,'wood_edge','marquee');
 box(-1.345,3.128,3.638,1.345,3.475,3.651,'blue','marquee');
 glyph('МИЛИТСИЯ',0,3.44,3.654,.045,.039);
 return F;
}
function triangulate(F){return F.flatMap(f=>Array.from({length:f.v.length-2},(_,i)=>({...f,v:[f.v[0],f.v[i+1],f.v[i+2]]})));}
function glb(F){
 const root={asset:{version:'2.0',generator:'OROM LR-087 procedural office',extras:{authored:'original fictional public-facing non-operational game asset',axis:'Y up, front +Z, metres'}},scene:0,scenes:[{nodes:[0]}],nodes:[{name:'LR087_Fictional_Public_Office',mesh:0}],meshes:[{name:'Office',primitives:[]}],materials:[],accessors:[],bufferViews:[],buffers:[]}, chunks=[];
 let offset=0;
 const fill=(n,fn)=>{const a=new Uint8Array(n),d=new DataView(a.buffer);fn(d);return a;};
 function arr(values,ln,typ,target,min,max){
   const size=ln===5126?4:2;
   const a=fill(values.length*size,d=>values.forEach((x,i)=>ln===5126?d.setFloat32(i*4,x,true):d.setUint16(i*2,x,true)));
   if(offset%4) {const pad=new Uint8Array(4-offset%4);chunks.push(pad);offset+=pad.length;}
   const iv=root.bufferViews.push({buffer:0,byteOffset:offset,byteLength:a.length,target})-1;
   chunks.push(a);offset+=a.length;
   return root.accessors.push({bufferView:iv,componentType:ln,type:typ,count:values.length/(typ==='VEC3'?3:1),min,max})-1;
 }
 for(const [name,base] of Object.entries(MATERIALS)){
   const faces=F.filter(f=>f.m===name); if(!faces.length)continue;
   const p=[],n=[],ix=[], min=[Infinity,Infinity,Infinity], max=[-Infinity,-Infinity,-Infinity],verts=new Map();
   for(const f of faces){
     const ids=f.v.map(v=>{
       const k=v.map(x=>Math.round(x*1e7)).concat(f.n.map(x=>Math.round(x*1e7))).join(',');
       if(verts.has(k))return verts.get(k);
       const i=p.length/3;verts.set(k,i);
       v.forEach((x,j)=>{min[j]=Math.min(min[j],Math.fround(x));max[j]=Math.max(max[j],Math.fround(x));});p.push(...v);n.push(...f.n);return i;
     });
     for(let i=1;i<ids.length-1;i++)ix.push(ids[0],ids[i],ids[i+1]);
   }
   const mat=root.materials.push({name,pbrMetallicRoughness:{baseColorFactor:[...base.map(x=>x<=.04045?x/12.92:((x+.055)/1.055)**2.4),1],metallicFactor:0,roughnessFactor:.92}})-1;
   root.meshes[0].primitives.push({attributes:{POSITION:arr(p,5126,'VEC3',34962,min,max),NORMAL:arr(n,5126,'VEC3',34962)},indices:arr(ix,5123,'SCALAR',34963),material:mat,mode:4});
 }
 const js=JSON.stringify({...root,buffers:[{byteLength:offset}]});
 const json = new Uint8Array(Math.ceil(js.length/4)*4).fill(32); [...js].forEach((c,i)=>json[i]=c.charCodeAt(0));
 const payload=new Uint8Array(Math.ceil(offset/4)*4);let s=0;for(const ch of chunks){payload.set(ch,s);s+=ch.length;}
 const out=new Uint8Array(28+json.length+payload.length);
 const hd=new DataView(out.buffer);
 [0x46546C67,2,out.length,json.length,0x4E4F534A].forEach((v,i)=>hd.setUint32(i*4,v,true));
 out.set(json,20);hd.setUint32(20+json.length,payload.length,true);hd.setUint32(24+json.length,0x004E4942,true);
 out.set(payload,28+json.length);return out;
}
function readGLB(bytes){
  const d=new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength);
  if(d.getUint32(0,true)!==0x46546C67||d.getUint32(4,true)!==2||d.getUint32(8,true)!==bytes.length||d.getUint32(16,true)!==0x4E4F534A)throw Error('bad GLB');
  const start=d.getUint32(12,true)+20;
  if(d.getUint32(start+4,true)!==0x004E4942||d.getUint32(start,true)!==bytes.length-start-8)throw Error('bad GLB buffer');
  const j=JSON.parse(String.fromCharCode(...bytes.slice(20,start)));
  if(j.images||j.textures||j.extensionsRequired||j.buffers.length!==1||'uri' in j.buffers[0]||j.buffers[0].byteLength>d.getUint32(start,true))throw Error('unsupported external GLB dependency');
  const read=(i)=>{
    const a=j.accessors[i],v=j.bufferViews[a.bufferView],n=a.type==='VEC3'?3:1,k=a.componentType===5126?4:2;
    const o=(v.byteOffset??0)+(a.byteOffset??0);
    if(o%k||o+a.count*n*k>j.buffers[0].byteLength||a.count*n*k>v.byteLength)throw Error('range');
    return Array.from({length:a.count*n},(_,e)=>k===4?d.getFloat32(start+8+o+e*k,true):d.getUint16(start+8+o+e*k,true));
  };
  let vertices=0,triangles=0;
  const box=[[Infinity,Infinity,Infinity],[-Infinity,-Infinity,-Infinity]], faces=[];
  for(const p of j.meshes[0].primitives){
    const xyz=read(p.attributes.POSITION), norm=read(p.attributes.NORMAL), ix=read(p.indices);
    if(xyz.length!==norm.length||ix.length%3||ix.some(x=>x>=xyz.length/3)||xyz.some(x=>!Number.isFinite(x)))throw Error('geometry');
    const v=(i)=>xyz.slice(i*3,i*3+3);
    const n=(i)=>norm.slice(i*3,i*3+3);
    const accessor=j.accessors[p.attributes.POSITION], ext=[[Infinity,Infinity,Infinity],[-Infinity,-Infinity,-Infinity]];
    for(let i=0;i<xyz.length;i++){const k=i%3;ext[0][k]=Math.min(ext[0][k],xyz[i]);ext[1][k]=Math.max(ext[1][k],xyz[i]);}
    if(ext.some((a,i)=>a.some((x,k)=>x!==(i?accessor.max:accessor.min)[k])))throw Error('accessor extents mismatch');
    ext[0].forEach((v,i)=>{box[0][i]=Math.min(v,box[0][i]);box[1][i]=Math.max(ext[1][i],box[1][i]);});
    for(let i=0;i<ix.length;i+=3){
      const [a,b,c]=[v(ix[i]),v(ix[i+1]),v(ix[i+2])];
      const N=cross(sub(b,a),sub(c,a));if(mag(N)<EPS||dot(unit(N),n(ix[i]))<.999||Math.abs(mag(n(ix[i]))-1)>1e-5)throw Error('face normal/winding');
      faces.push({v:[a,b,c],n:n(ix[i]),m:j.materials[p.material].name});
    }
    vertices+=xyz.length/3;triangles+=ix.length/3;
  }
  return {vertices,triangles,bytes:bytes.length,materials:j.materials.length,aabb_m:box.map(a=>a.map(x=>Math.round(x*1e4)/1e4)),faces};
}

// Exterior placement and public visitor-only collision metadata; it is NOT native game collision.
const PHYSICS={
  axes:'x width, y up, z front; metres; building centered at x0,z0; y0 at the front access route',
  shell_width_m:8.64,shell_depth_m:6.18,roof_peak_m:4.046,
  entry:{front_axis:'+Z',minimum_clear_width_m:1.387,clear_height_m:1.99,finished_floor_m:.24,
    public_ramp_width_m:1.72,run_m:3.24,rise_m:.24,grade_percent:7.4074,landing_depth_m:1.56,
    clear_turn_diameter_m:1.50,turn_center_xz_m:[0,1.64],use_case:'fictional static visitor entry; not an accessibility certification'},
  collision_source:'original abstract axis-aligned proxies and a walkable ramp plane; not linked to Godot',
  boxes:[
    {name:'visitor floor and foundation',min:[-4.36,-.04,-3.12],max:[4.36,.24,3.18]},
    {name:'front landing',min:[-2.1,0,3.12],max:[2.1,.24,4.68]},
    {name:'facade west of entry',min:[-4.32,.24,2.89],max:[-.703,3.03,3.182]},
    {name:'facade east of entry',min:[.703,.24,2.89],max:[4.32,3.03,3.182]},
    {name:'entry header',min:[-.84,2.23,2.89],max:[.84,3.03,3.182]},
    {name:'open decorative leaf and grip',min:[-.81,.28,2.56],max:[-.684,2.18,3.04]},
    {name:'west porch post',min:[-1.875,.24,4.24],max:[-1.605,2.54,4.474]},
    {name:'east porch post',min:[1.605,.24,4.24],max:[1.875,2.54,4.474]},
    {name:'public room west wall',min:[-4.32,.22,-3.04],max:[-3.81,3.03,3.09]},
    {name:'public room east wall',min:[3.81,.22,-3.04],max:[4.32,3.03,3.09]},
    {name:'public room blank backdrop',min:[-4.10,.24,-.69],max:[4.10,2.83,-.49]},
    {name:'exterior rear shell',min:[-4.32,.22,-3.09],max:[4.32,3.03,-2.84]},
    {name:'bench',min:[-3.175,.245,1.155],max:[-1.64,.865,1.66]},
    {name:'low reception counter',min:[.83,.244,.01],max:[1.62,.986,.69]},
    {name:'reception counter',min:[1.54,.244,.01],max:[3.71,1.257,.69]}
  ],
  ramp_top_vertices_xyz:[[-.86,0,7.92],[.86,0,7.92],[.86,.24,4.68],[-.86,.24,4.68]],
  anchors:{approach:[0,0,7.92],landing:[0,.24,3.92],threshold:[0,.24,3.17],visitor_turn:[0,.24,1.64]},
  expected_lod:'suggest trial 22–32 m crossfade after device profiling; do not use far mesh for collision or near visitor shots'
};
function entryChecks(){
 const q=PHYSICS; const dy=q.entry.rise_m,dz=q.entry.run_m;
 const ramp=q.ramp_top_vertices_xyz;
 if(dy/dz>1/12||ramp[0][1]!==0||ramp[3][1]!==.24||ramp[3][2]!==4.68)throw Error('ramp discontinuity');
 const coll=q.boxes.filter(x=>!x.name.includes('floor')&&!x.name.includes('landing')&&!x.name.includes('header'));
 const hit=(x,z,r,b)=>(((x-clamp(x,b.min[0],b.max[0]))**2)+((z-clamp(z,b.min[2],b.max[2]))**2))<r*r;
 let n=0;for(let i=0;i<=314;i++){const z=7.92-i*.02;if(coll.some(b=>hit(0,z,.66,b)))throw Error('center clear route blocked '+z);n++;}
 if(coll.some(b=>hit(0,1.64,.75,b)))throw Error('public turn disk blocked');
 return {sampled_center_points:n,center_probe_diameter_m:1.32,public_turn_disk_m:1.50,synthetic_collision_only:true};
}
function u8(a){return Uint8Array.from(a);}
function cat(parts){const v=new Uint8Array(parts.reduce((a,p)=>a+p.length,0));let i=0;for(const p of parts){v.set(p,i);i+=p.length;}return v;}
function be(x){return u8([x>>>24,x>>>16,x>>>8,x]);}
function ascii(s){return u8([...s].map(c=>c.charCodeAt(0)));}
function crc(a){let v=0xffffffff;for (const b of a){v^=b;for(let i=0;i<8;i++)v=(v>>>1)^((v&1)?0xedb88320:0);}return (v^0xffffffff)>>>0;}
function chunk(t,d){const b=cat([ascii(t),d]);return cat([be(d.length),b,be(crc(b))]);}
function deflateFixed(input){
 const out=[];let bits=0,acc=0;
 const put=(v,n)=>{acc|=v<<bits;bits+=n;while(bits>=8){out.push(acc&255);acc>>>=8;bits-=8;}};
 const rev=(x,n)=>{let y=0;for(let i=0;i<n;i++){y=(y<<1)|(x&1);x>>>=1;}return y;};
 function lit(v){
   if(v<144)put(rev(48+v,8),8);else if(v<256)put(rev(400+v-144,9),9);else if(v<280)put(rev(v-256,7),7);else put(rev(192+v-280,8),8);
 }
 const lengths=[3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258];
 const distances=[1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577];
 function match(len,dist){
   let l=lengths.length-1;while(lengths[l]>len)l--;lit(257+l);if(l>=8&&l<28)put(len-lengths[l],(l>>2)-1);
   let d=distances.length-1;while(distances[d]>dist)d--;put(rev(d,5),5);if(d>=4)put(dist-distances[d],(d>>1)-1);
 }
 const seen=new Int32Array(1<<16).fill(-1);
 const hash=(i)=>((input[i]*251*251+input[i+1]*251+input[i+2])&65535);
 put(3,3);
 for(let i=0;i<input.length;){
   let count=0,d=0;
   if(i+2<input.length){
      const k=hash(i), p=seen[k];seen[k]=i;
      d=i-p;if(p>=0&&d<=32768&&input[p]===input[i]&&input[p+1]===input[i+1]&&input[p+2]===input[i+2]){
       const cap=Math.min(258,input.length-i);count=3;
       while(count<cap&&input[p+count]===input[i+count])count++;
      }
   }
   if(count>=4){
     match(count,d);
     for(let j=i+1;j<i+count&&j+2<input.length;j++)seen[hash(j)]=j;
     i+=count;
   } else lit(input[i++]);
 }
 lit(256); if(bits)out.push(acc&255);
 let s=1,t=0;for(const b of input){s=(s+b)%65521;t=(t+s)%65521;}
 return cat([u8([0x78,1]),u8(out),be((t<<16)|s)]);
}
function png(w,h,rgb){
 const raw=new Uint8Array(h*(1+w*3));for(let y=0;y<h;y++)raw.set(rgb.subarray(y*w*3,(y+1)*w*3),1+(1+w*3)*y);
 return cat([u8([137,80,78,71,13,10,26,10]),chunk('IHDR',cat([be(w),be(h),u8([8,2,0,0,0])])),chunk('IDAT',deflateFixed(raw)),chunk('IEND',u8([]))]);
}
function render(F,{camera,center,span,w=512,h=320,ground=true}){
 const view=unit(camera), right=unit(cross([0,1,0],view)), up=cross(view,right), scale=w/span;
 const px=v=>{const x=sub(v,center);return [w/2+dot(x,right)*scale,h/2-dot(x,up)*scale,dot(x,view)];};
 const d=new Float32Array(w*h).fill(-Infinity), img=new Uint8Array(w*h*3), light=unit([-.42,1,.56]);
 for(let y=0;y<h;y++){
   const rgb=[170+.195*y,195+.107*y,191+.092*y];
   for(let x=0;x<w;x++)img.set(rgb,(y*w+x)*3);
 }
 if(ground){
   const gp=[[-14,-.05,-13],[-14,-.05,14],[14,-.05,14],[14,-.05,-13]];
   const shadow=F.filter(f=>f.m==='roof'&&f.v.every(x=>x[1]>3)).map(f=>({...f,v:f.v.map(([x,y,z])=>[x+y*.42,-.043,z-y*.55]),n:[0,1,0],m:'shadow'}));
   F=[{v:[gp[0],gp[1],gp[2]],n:[0,1,0],m:'ground'},{v:[gp[0],gp[2],gp[3]],n:[0,1,0],m:'ground'},...F,...shadow];
 }
 const edge=(a,b,x,y)=>(b[0]-a[0])*(y-a[1])-(b[1]-a[1])*(x-a[0]);
 for(const f of F){
   if(dot(f.n,view)<=1e-8)continue;
   const [a,b,c]=f.v.map(px);const ar=edge(a,b,c[0],c[1]);if(Math.abs(ar)<1e-6)continue;
   const minx=clamp(Math.floor(Math.min(a[0],b[0],c[0])),0,w-1),maxx=clamp(Math.ceil(Math.max(a[0],b[0],c[0])),0,w-1);
   const miny=clamp(Math.floor(Math.min(a[1],b[1],c[1])),0,h-1),maxy=clamp(Math.ceil(Math.max(a[1],b[1],c[1])),0,h-1);
   const source=MATERIALS[f.m]??(f.m==='ground'?[.66,.61,.44]:[.48,.43,.31]);
   const illumination=.58+.42*Math.max(dot(f.n,light),0);
   const m=source.map((q,k)=>255*q*illumination+(k===2?11:6)*(1-illumination));
   for(let y=miny;y<=maxy;y++)for(let x=minx;x<=maxx;x++){
     const p=x+.5, q=y+.5, a0=edge(b,c,p,q)/ar,a1=edge(c,a,p,q)/ar,a2=edge(a,b,p,q)/ar;
     if(Math.min(a0,a1,a2)<-1e-6)continue;
     const z=a0*a[2]+a1*b[2]+a2*c[2],i=y*w+x;
     if(z>d[i]+1e-6){d[i]=z;img.set(m,3*i);}
   }
 }
 return {img,w,h};
}
function build() {
 const near=sculpt(false),far=sculpt(true), N=glb(near),F=glb(far),dn=readGLB(N),df=readGLB(F);
 if(dn.triangles>3000||df.triangles>Math.min(700,.5*dn.triangles)||dn.materials>18||df.materials>14)throw Error('mobile envelope');
 if(JSON.stringify(dn.aabb_m)!==JSON.stringify(df.aabb_m))throw Error('LOD placement mismatch');
 const a=render(dn.faces,{camera:[.74,.53,1.6],center:[0,1.65,1.45],span:14,w:648,h:410});
 const b=render(df.faces,{camera:[.74,.53,1.6],center:[0,1.65,1.45],span:14,w:648,h:410});
 const cut=triangulate(near.filter(f=>['foundation','visitor','visitor-furniture'].includes(f.g)));
 const c=render(cut,{camera:[.48,.72,1.31],center:[0,.74,.96],span:11.1,w:648,h:410});
 const d=render(dn.faces,{camera:[0,.12,1],center:[0,2.57,3.048],span:10.25,w:648,h:410});
 const preview=new Uint8Array(1296*820*3);
 for(const [i,r] of [a,b,c,d].entries())for(let y=0;y<410;y++)preview.set(r.img.subarray(y*648*3,(y+1)*648*3),((i>1?410+y:y)*1296+(i%2)*648)*3);
 const report={near:{...dn,faces:undefined},far:{...df,faces:undefined},triangle_reduction_percent: Math.round(10000*(1-df.triangles/dn.triangles))/100,statically_checked:entryChecks(),
    material_factors:'embedded linear base color derived from documented sRGB palette; no textures, no external dependencies',
    source_placement:'compare frozen #64 local convention before native integration',physical_runtime:'NOT RUN',pixel_evidence:'software raster from exact decoded GLBs for exterior; visitor cutaway from same source geometry using group mask'};
 return {'public-office-near.glb':N,'public-office-far.glb':F,'public-office-plate.png':png(1296,820,preview),
     'placement.json':JSON.stringify(PHYSICS,null,2)+'\n','materials.json':JSON.stringify({color_encoding:'sRGB from source, converted to linear GLB material factors',palette:MATERIALS},null,2)+'\n',
     'validation.json':JSON.stringify(report,null,2)+'\n'};
}
if (typeof module!=='undefined')module.exports={build,readGLB,sculpt,entryChecks};
if (typeof require!=='undefined'&&typeof module!=='undefined'&&require.main===module){
 const fs=require('node:fs'), path=require('node:path'), dir=process.argv[2]??'.';
 fs.mkdirSync(dir,{recursive:true});for(const [file,bytes] of Object.entries(build()))fs.writeFileSync(path.join(dir,file),bytes);
}
