import assert from 'node:assert/strict';
import {test} from 'node:test';
import {layout,PointerState} from '../../../tools/jarvis4/j4-002-touch-layout/layout.mjs';
for (const [w,h] of [[360,800],[800,360],[1080,2340],[2340,1080]]) {
  test('bounds and non-overlap '+w+'×'+h,()=>{
    for(const safe of [{left:0,right:0,top:0,bottom:0},{left:40,right:22,top:28,bottom:34}]){
      const spec=layout(w,h,safe);assert.ok(spec);
      assert.deepEqual(layout(w,h,safe),spec);
      const v=Object.values(spec);
      for (const r of v){
        assert.ok(r.w>=44 && r.h>=44);
        assert.ok(r.x>=safe.left && r.y>=safe.top && r.x+r.w<=w-safe.right && r.y+r.h<=h-safe.bottom);
      }
      for(let i=0;i<v.length;i++)for(let j=i+1;j<v.length;j++){
        const a=v[i],b=v[j];assert.ok(a.x+a.w<=b.x||b.x+b.w<=a.x||a.y+a.h<=b.y||b.y+b.h<=a.y);
      }
    }
  });
}
test('synthetic multitouch and cancel',()=>{
 const s=new PointerState();
 assert.ok(s.start(1,'move'));assert.ok(s.start(2,'look'));assert.ok(s.start(3,'interact'));
 assert.equal(s.start(4,'look'),false);assert.equal(s.start(1,'interact'),false);
 assert.equal(s.active.size,3);assert.ok(s.end(2));assert.equal(s.end(2),false);
 assert.ok(s.start(5,'look'));s.clear();assert.equal(s.active.size,0);
});
test('invalid and undersized dimensions',()=>{
 assert.throws(()=>layout(360,Infinity));assert.throws(()=>layout(360,800,{top:-1}));assert.equal(layout(140,180),null);
});
