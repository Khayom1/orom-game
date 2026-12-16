import {test} from 'node:test';import assert from 'node:assert/strict';import {init,step,remaining} from '../../../tools/jarvis4/j4-013-phone-interactions/phone.mjs';
test('notifications mark read once and navigate back',()=>{
 let s=step(init(),'open','notices');assert.equal(remaining(s),2);
 s=step(s,'select','first');assert.equal(remaining(s),1);
 s=step(s,'select','first');assert.equal(remaining(s),1);
 s=step(s,'back');assert.equal(s.item,null);assert.equal(step(s,'back').screen,'home');
});
test('gallery fixture and cross-screen isolation',()=>{
 const home=init();assert.equal(step(home,'select','garden'),home);
 const g=step(home,'open','gallery');assert.equal(step(g,'select','first'),g);
 const detail=step(g,'select','river');assert.equal(detail.item,'river');assert.equal(remaining(detail),2);
 assert.equal(step(detail,'open','settings').item,null);
});
test('settings invalid bounds and transient state',()=>{
 const s=step(init(),'open','settings');
 for(const x of [-1,101,0.5,'40'])assert.equal(step(s,'volume',x),s);
 assert.equal(step(s,'volume',75).volume,75);assert.deepEqual(step(step(s,'volume',75),'reset'),init());
 assert.equal(step(s,'open','constructor'),s);assert.equal(step(init(),'volume',20).volume,50);
});