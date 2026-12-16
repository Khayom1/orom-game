import assert from 'node:assert/strict';import {test} from 'node:test';import {HUD,zones} from '../../../tools/jarvis4/j4-011-contextual-hud/hud.mjs';
import {readFileSync} from 'node:fs';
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

test('zero-sized stages hide zones; a shifted origin does not create movement or change roles',()=>{
 assert.equal(zones(0,640),null);
 assert.equal(zones(320,0),null);
 assert.throws(()=>zones(-1,640),RangeError);
 assert.throws(()=>zones(320,NaN),RangeError);
 const r=zones(360,400),a=new HUD();
 const [x,y]=c(r.move);
 assert.equal(a.begin(7,x,y,r),'move');
 a.rebase(-10,-64);
 assert.deepEqual(a.drag(7,x-10,y-64),{action:'move',dx:0,dy:0});
 assert.deepEqual(a.drag(7,x+2,y-60),{action:'move',dx:12,dy:4});
});

test('actual HTML entry preserves captures on header growth and releases hidden or resized zones',async()=>{
 const index=new URL('../../../tools/jarvis4/j4-011-contextual-hud/index.html',import.meta.url);
 const html=readFileSync(index,'utf8');
 const script=html.match(/<script type="module">([^]*?)<\/script>/)?.[1];
 assert.ok(script);
 assert.match(html,/body\{[^}]*flex-direction:column[^}]*block-size:100dvh/);
 assert.match(html,/header\{[^}]*flex-wrap:wrap[^}]*safe-area-inset-top/);
 assert.match(html,/#stage\{[^}]*position:relative[^}]*flex:1 1 0/);
 assert.doesNotMatch(html,/inset:\s*70px/);
 function target(props={}){
  const events=new Map();
  return Object.assign({addEventListener(type,cb){events.set(type,cb);},fire(type,e={}){events.get(type)?.(e);}},props);
 }
 let box={left:0,top:70,width:360,height:600};
 const buttons=[...html.matchAll(/<button class="zone" id="([a-z]+)" hidden>([^<]+)<\/button>/g)].map(([,id,textContent])=>{
  const captures=new Set();
  return target({id,textContent,hidden:true,dataset:{},style:{},captures,
   setPointerCapture(n){captures.add(n);},hasPointerCapture(n){return captures.has(n);},
   releasePointerCapture(n){captures.delete(n);this.fire('lostpointercapture',{pointerId:n});}});
 });
 assert.equal(buttons.length,4);
 let notify, stage=target({querySelectorAll:()=>buttons,getBoundingClientRect:()=>({...box})});
 const view=target({ResizeObserver:class {constructor(cb){notify=cb;}observe(el){assert.equal(el,stage);}},
  getComputedStyle:()=>({paddingTop:'40px',paddingLeft:'20px',paddingRight:'8px',paddingBottom:'16px'})});
 const mode=target(),safe=target();
 let onStatusChange, status={set textContent(value){this.value=value;onStatusChange?.();}};
 const doc=target({defaultView:view,hidden:false,getElementById:id=>({mode,stage,safe,status,...Object.fromEntries(buttons.map(b=>[b.id,b]))})[id]});
 const before=Object.getOwnPropertyDescriptor(globalThis,'document');
 try {
  Object.defineProperty(globalThis,'document',{value:doc,configurable:true});
  assert.match(script,/from '\.\/layout\.mjs'/);
  const moduleURL=new URL('./layout.mjs',index).href;
  await import('data:text/javascript,'+encodeURIComponent(script.replace('./layout.mjs',moduleURL)));
 } finally {
  if(before)Object.defineProperty(globalThis,'document',before);else delete globalThis.document;
 }
 const [move,camera,jump,interact]=buttons;
 const down=(b,pointerId,where=b)=>b.fire('pointerdown',{pointerId,pointerType:'touch',
  clientX:box.left+parseFloat(where.style.left)+parseFloat(where.style.width)/2,
  clientY:box.top+parseFloat(where.style.top)+parseFloat(where.style.height)/2});
 const on=b=>b.dataset.on==='true';
 assert.equal(move.hidden,false);assert.equal(interact.hidden,true);
 assert.equal(parseFloat(camera.style.top),12); // top safe area is accounted for in the header, not again in the stage
 const oldMoveTop=box.top+parseFloat(move.style.top);
 const oldCameraHeight=parseFloat(camera.style.height);
 down(move,99,camera); // DOM target disagrees with the current hit geometry
 assert.equal(on(move),false);assert.equal(on(camera),false);
 onStatusChange=()=>{box={left:0,top:220,width:360,height:450};};
 down(move,1); // Simulate the status wrapping the header during the initial capture.
 onStatusChange=null;
 notify();
 assert.equal(on(move),true);assert.deepEqual([...move.captures],[1]);
 assert.equal(box.top+parseFloat(move.style.top),oldMoveTop); // same viewport bottom, reflowed local coordinates
 assert.ok(parseFloat(camera.style.height)<oldCameraHeight);
 down(camera,2);down(jump,3);
 assert.equal(on(camera),true);assert.equal(on(jump),true);
 mode.fire('change',{target:{value:'vehicle'}});
 assert.equal(on(move),true);assert.equal(on(camera),true);
 assert.equal(jump.hidden,true);assert.equal(on(jump),false);assert.equal(jump.captures.size,0);
 box={left:0,top:560,width:360,height:110};notify();
 assert.ok(buttons.every(b=>b.hidden&&!on(b)&&b.captures.size===0));
 box={...box,top:670,height:0};notify();
 assert.ok(buttons.every(b=>b.hidden));
 box={left:0,top:130,width:360,height:540};notify();
 assert.equal(on(move),false);assert.equal(move.hidden,false);
 down(move,4);assert.equal(on(move),true);
 view.fire('resize');assert.equal(on(move),false);assert.equal(move.captures.size,0);
 down(camera,4);assert.equal(on(camera),true);
 move.fire('lostpointercapture',{pointerId:4}); // a stale event on another button does not end the current owner
 assert.equal(on(camera),true);
 doc.hidden=true;doc.fire('visibilitychange');
 assert.ok(buttons.every(b=>!on(b)&&b.captures.size===0));
 down(camera,5);assert.equal(on(camera),false);
});
