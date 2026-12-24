// Run from the exact OROM checkout: node qa/code37_valley_seam.mjs
import fs from 'node:fs';
const read=p=>fs.readFileSync(p,'utf8'), output=o=>console.log(JSON.stringify(o,null,2));
const s64=i=>{const g='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';const nums=[];let a=0,n=0;for(const c of i){if(c==='=')break;let b=g.indexOf(c);if(b<0)continue;a=(a<<6)|b;n+=6;if(n>=8){n-=8;nums.push((a>>n)&255)}}return new Uint8Array(nums)};
const grid=p=>{const txt=read(p);const v=s64(txt.match(/OFFSETS_B64\s*:?=\s*"([^"]+)"/)[1]);return new DataView(v.buffer)};
const hg=grid('assets/panj_yozgand_real/terrain/valley_heights.gd'),ng=grid('assets/panj_yozgand_real/terrain/grid.gd');
const f=Math.fround,clamp=(x,lo,hi)=>Math.max(lo,Math.min(hi,x)), lerp=(a,b,t)=>a+(b-a)*t, smooth=(a,b,x)=>{let t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)};
function reg(x,z){const px=clamp(f(f(x+4800)/60),0,160),pz=clamp(f(f(z+4800)/60),0,160),ix=Math.min(159,Math.floor(px)),iz=Math.min(159,Math.floor(pz)),a=(u,v)=>hg.getInt16(2*(v*161+u),true)*.1;return lerp(lerp(a(ix,iz),a(ix+1,iz),px-ix),lerp(a(ix,iz+1),a(ix+1,iz+1),px-ix),pz-iz)}
function native(x,z){const qx=(x+960)/30,qz=(z+960)/30,ix=clamp(Math.floor(qx),0,63),iz=clamp(Math.floor(qz),0,63),fx=qx-ix,fz=qz-iz;const a=(u,v)=>ng.getInt16(2*(v*65+u),true)*.01;return fx>=fz?a(ix,iz)*(1-fx)+a(ix+1,iz)*(fx-fz)+a(ix+1,iz+1)*fz:a(ix,iz)*(1-fz)+a(ix,iz+1)*(fz-fx)+a(ix+1,iz+1)*fx}
const stats={queries:0,coreNativeSkipped:0,regionalBoundarySamplesSkipped:0,maxElevationDelta_m:0,vertices:0};
for(const r of [960,990,1050,1140,1320,1560,1920,2400,3000,3840,4800])for(let i=0;i<256;i++){const t=i%64*2/64-1,side=Math.floor(i/64),pv=[[t,-1],[1,t],[-t,1],[-1,-t]][side];stats.vertices++;for(const [sx,sz] of [[0,0],[-20,0],[20,0],[0,-20],[0,20]]){const x=f(pv[0]*r+sx),z=f(pv[1]*r+sz),cx=clamp(x,-960,960),cz=clamp(z,-960,960),edge=Math.max(Math.abs(x),Math.abs(z))-960,old=edge<=.01?native(cx,cz):reg(x,z)+(native(cx,cz)-reg(cx,cz))*(1-smooth(0,340,edge)),nn=edge>=340?reg(x,z):old;stats.queries++;if(edge>=340){stats.coreNativeSkipped++;stats.regionalBoundarySamplesSkipped++}stats.maxElevationDelta_m=Math.max(stats.maxElevationDelta_m,Math.abs(old-nn))}}
if(stats.maxElevationDelta_m!==0||stats.queries!==14080)throw new Error(JSON.stringify(stats));
output(stats);
