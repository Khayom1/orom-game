import assert from 'node:assert/strict';import {test} from 'node:test';
import {KEY,SCALES,steps,initial,reduce,restore,save} from '../../../tools/jarvis4/j4-006-onboarding-help/help.mjs';
test('navigation, completion, back, skip and reset',()=>{
 let s=initial();assert.deepEqual(reduce(s,'back'),s);
 for(let i=0;i<steps.length;i++)s=reduce(s,'next');
 assert.equal(s.done,true);assert.equal(reduce(s,'next'),s);assert.equal(reduce(s,'back').done,false);
 s=reduce(initial(),'skip');assert.equal(s.done,true);assert.deepEqual(reduce(s,'reset'),initial());
});
test('disposable storage, corrupt state and failure recovery',()=>{
 const map=new Map(),storage={getItem:k=>map.get(k),setItem:(k,v)=>map.set(k,v)};
 const s=reduce(reduce(initial(),'scale',200),'next');assert.ok(save(storage,s));assert.deepEqual([...map.keys()],[KEY]);assert.deepEqual(restore(storage),s);
 map.set(KEY,'{');assert.deepEqual(restore(storage),initial());map.set(KEY,JSON.stringify({index:999,scale:100,done:true}));assert.deepEqual(restore(storage),initial());
 assert.equal(save({setItem(){throw Error()}},s),false);
});
test('four text scales, Tajik copy, assets and source pointers',()=>{
 assert.deepEqual(SCALES,[100,125,150,200]);for(const scale of SCALES)assert.equal(reduce(initial(),'scale',scale).scale,scale);
 assert.equal(reduce(initial(),'scale',160).scale,100);
 assert.equal(new Set(steps.map(x=>x.id)).size,5);
 for(const x of steps){assert.match(x.name,/\p{Script=Cyrillic}/u);assert.match(x.path,/^M/);assert.match(x.source,/^game\/[^:]+:\d+/);}
 assert.match(steps.find(x=>x.id==='mode').body,/санҷида нашудаанд/);
});
