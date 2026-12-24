// Read the actual OROM map, emulate Godot float32 Vector2 operations, compare ordered native stroke endpoints. Run from the project root: node qa/code37_minimap_strokes.mjs
import fs from 'node:fs';
import assert from 'node:assert/strict';
const j=p=>JSON.parse(fs.readFileSync(p==='west'?'game/yozgand/west-neighborhood.json':p,'utf8')),f=Math.fround;
const village=j("game/yozgand/yozgand.json"), town=j("game/yozgand/panj-quarter.json"), west=j("west"), fits=j("game/yozgand/route_play_clearance.json"), family=j("world/yozgand/family_sites.json"), civic=j("game/yozgand/civic.json");
const lines=[];function add(pts,layer,width,close=false){if(!pts?.length||pts.length<2)return;pts=pts.map(p=>[f(p[0]),f(p[1])]);if(close && !same(pts[0],pts.at(-1)))pts.push(pts[0]); const xs=pts.map(p=>p[0]),ys=pts.map(p=>p[1]); const lo=[f(Math.min(...xs)-1),f(Math.min(...ys)-1)],hi=[f(Math.max(...xs)+1),f(Math.max(...ys)+1)];lines.push({pts,layer,width,lo,hi})}
function same(a,b){return a[0]===b[0]&&a[1]===b[1]}function vplus(a,b){return [f(a[0]+b[0]),f(a[1]+b[1])]}function minus(a,b){return [f(a[0]-b[0]), f(a[1]-b[1])]}function scale(a,b){return [f(a[0]*b),f(a[1]*b)]}function dot(a,b){return f(f(a[0]*b[0])+f(a[1]*b[1]))}const d2=a=>dot(a,a);
const hidden=new Set();const fit=Object.fromEntries(fits.shells.map(h=>[h.id,h.outline]));for(const h of family.placements){hidden.add(h.source_id);add(h.lot_corners,2,1,true);add([h.gate_xz,h.road_join_xz],3,1.45)}for(const h of civic){h.removed_ids.forEach(id=>hidden.add(id));add(h.polygon,2,1.2,true);add([h.gate,h.join],3,1.7)}for(const a of village.fields)add(a.polygon,0,1,true);for(const h of village.buildings)if(!hidden.has(h.id))add(fit[h.id]??h.footprint,2,1,true);for(const h of [...west.buildings,...town.buildings])add(h.footprint,2,1,true);for(const h of [...village.roads,...west.roads,...town.roads,...town.game_access])add(h.points,4,h.width_m);
lines.sort((a,b)=>a.layer-b.layer);
function clip(c,a,b,r){const d=minus(b,a),dd=d2(d);if(dd<.000001)return [];const u=-dot(a,d)/dd,across=r*r-d2(vplus(a,scale(d,u)));if(across<=0)return [];const span=Math.sqrt(across/dd),lo=Math.max(0,u-span),hi=Math.min(1,u+span);return hi>lo?[vplus(vplus(c,a),scale(d,lo)),vplus(vplus(c,a),scale(d,hi))]:[]}
function run(origins){const out={poses:0,lines:lines.length,segments_tested_old:0,quadratics_new:0,draw_calls_old:0,script_native_batches:0,different_pairs:0,largest_dpx:0};
for(const po of origins){out.poses++;const r=po[2],o=po.slice(0,2).map(f),cm=[r+16,r+16],rad=r-3,sz=r/.48;let prev="",has=false;
for(const L of lines){const {pts,layer,width,lo,hi}=L;const w=Math.min(layer>=4?8:3,Math.max(layer==5?2.8:1,width*.48)),sty=layer+":"+w; if(hi[0]<o[0]-sz||hi[1]<o[1]-sz||lo[0]>o[0]+sz||lo[1]>o[1]+sz)continue;
const close=lo.map((v,i)=>Math.max(v,Math.min(hi[i],o[i]))),far=lo.map((v,i)=>f(Math.max(Math.abs(f(v-o[i])),Math.abs(f(hi[i]-o[i])))*.48));const omit=d2(minus(close,o))*.48*.48>(rad+.1)**2,enclosed=d2(far)<(rad-.1)**2;
if(!omit&&prev!==sty){if(has)out.script_native_batches++;has=false;prev=sty}
for(let i=1;i<pts.length;i++){const a=scale(minus(pts[i-1],o),.48),b=scale(minus(pts[i],o),.48),d=minus(b,a);const ov=clip(cm,a,b,rad);out.segments_tested_old++;if(ov.length)out.draw_calls_old++;let nv=[];if(!omit){if(enclosed){if(d2(d)>=.000001)nv=[vplus(cm,a),vplus(vplus(cm,a),d)]}else{out.quadratics_new++;nv=clip(cm,a,b,rad)}}if(nv.length)has=true;
if(ov.length!==nv.length){out.different_pairs++;continue}for(let k=0;k<ov.length;k++){const diff=Math.sqrt(d2(minus(ov[k],nv[k])));out.largest_dpx=Math.max(out.largest_dpx,diff);if(diff>0)out.different_pairs++}
}}
if(has)out.script_native_batches++;
}return out}
const results={};for(const [name,x,y] of [['village',-73,-15],['panj',town.center[0],town.center[1]],['west',-440,-92]]){const os=[];for(const r of [52,68,74]){for(let t=0;t<27;t++)for(let u=0;u<5;u++)os.push([x+(t-13)*11.51+.211*u,y+(u-2)*34.89+4.755*Math.sin(t),r])}results[name]=run(os)}for(const r of Object.values(results)){assert.equal(r.different_pairs,0);assert.ok(r.draw_calls_old>20000);assert.ok(r.script_native_batches<r.draw_calls_old*.05);assert.ok(r.quadratics_new<r.segments_tested_old*.45)}
console.log(JSON.stringify(results,null,2));
