import assert from 'node:assert/strict';import {test} from 'node:test';import {HUD,zones} from '../../../tools/jarvis4/j4-011-contextual-hud/hud.mjs';
const c=(b)=>[b.x+b.w/2,b.y+b.h/2];
for (const [w,h] of [[360,730],[800,290],[1080,2270],[2340,1010]])test('bounded HUD '+w+'x'+h,()=>{
 for(const safe of [{left:0,right:0,top:0,bottom:0},{left:40,right:20,top:20,bottom:28}]){
  const r=Object.values(zones(w,h,safe));for(const a of r){assert.ok(a.w>=44&&a.h>=44);assert.ok(a.x>=safe.left&&a.y>=safe.top&&a.x+a.w<=w-safe.right&&a.y+a.h<=h-safe.bottom);}
  for(let i=0;i<r.length;i++)for(let j=i+1;j<r.length;j++){const a=r[i],b=r[j];assert.ok(a.x+a.w<=b.x||b.x+b.w<=a.x||a.y+a.h<=b.y||b.y+b.h<=a.y);}
 }
});
test('four simultaneous synthetic owners, duplicate owner rejection, drag retains role across zone',()=>{
 const r=zones(360,730),a=new HUD('near');
 for(const [i,k] of ['move','camera','jump','interact'].entries())assert.equal(a.begin(i,...c(r[k]),r),k);
 assert.equal(a.begin(10,...c(r.move),r),null);assert.equal(a.begin(0,...c(r.camera),r),null);
 assert.equal(a.drag(0,...c(r.camera)).action,'move');assert.equal(a.drag(2,0,0),null);
 assert.equal(a.end(1),true);assert.equal(a.begin(10,...c(r.camera),r),'camera');
 a.clear();assert.equal(a.owners.size,0);
});
test('context transitions release prohibited actions and reject stale contacts',()=>{
 const r=zones(360,730),a=new HUD('walk');
 assert.equal(a.begin(0,...c(r.interact),r),null);a.toggle('near');
 assert.equal(a.begin(0,...c(r.interact),r),'interact');assert.equal(a.begin(1,...c(r.jump),r),'jump');
 a.toggle('vehicle');assert.equal(a.end(1),false);assert.equal(a.owners.size,1);
 a.toggle('menu');assert.equal(a.owners.size,0);assert.equal(a.begin(2,...c(r.move),r),null);
});
test('invalid dimensions, edge and lost capture',()=>{
 assert.equal(zones(130,100),null);assert.throws(()=>zones(360,700,{left:-1}));
 const r=zones(360,730),a=new HUD('near');assert.equal(a.begin(0,-1,-1,r),null);
 assert.equal(a.begin(1,...c(r.jump),r),'jump');assert.equal(a.end(1),true);assert.equal(a.end(1),false);assert.equal(a.drag(1,100,100),null);
});
