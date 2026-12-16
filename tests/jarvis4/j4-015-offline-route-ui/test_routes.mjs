import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {route,stops,roads,isOnPath} from '../../../tools/jarvis4/j4-015-offline-route-ui/routes.mjs';

test('fictional route and bridge detour include only traversed edges',()=>{
  assert.deepEqual(route('gate','school'),{state:'ready',path:['gate','grove','bridge','school'],cost:6});
  const r=route('gate','school',true);
  assert.deepEqual(r,{state:'ready',path:['gate','square','mill','school'],cost:10});
  assert.equal(roads.filter(e=>isOnPath(e,r.path)).length,3);
  assert.deepEqual(route('school','gate',true).path,r.path.toReversed());
});
test('incomplete, unknown, unreachable, same, closed and empty are distinct',()=>{
  for(const [expected,args] of [
    ['choose',['','grove']],['unknown',['gate','missing']],['unreachable',['gate','island']],
    ['closed',['bridge','school',true]],['empty',['gate','school',false,[],[]]]
  ])assert.deepEqual(route(...args),{state:expected,path:[],cost:null});
  assert.deepEqual(route('island','island'),{state:'same',path:['island'],cost:0});
});
test('invalid graph and ambiguous road arrays fail closed',()=>{
  for(const args of [
    [[...stops,stops[0]],roads],[stops,[...roads,{a:'school',b:'grove',weight:-1}]],
    [stops,[...roads,{a:'grove',b:'gate',weight:99}]], [stops,[{a:'gate',b:'missing',weight:1}]],
    [stops,[{a:'grove',b:'gate',weight:Infinity}]], [[{...stops[0],x:NaN}],[]],
    [stops,[{a:'school',b:'school',weight:1}]], [stops,null],
  ])assert.deepEqual(route('gate','grove',false,...args),{state:'invalid',path:[],cost:null});
});
test('all 98 queries agree with independent Floyd-Warshall oracle and witnesses',()=>{
  const ids=stops.map(n=>n.id);
  for (const closed of [false,true]) {
    const d=ids.map(a=>ids.map(b=>a===b?0:Infinity));
    for(const {a,b,weight} of roads){
      if(closed&&(a==='bridge'||b==='bridge'))continue;
      const i=ids.indexOf(a),j=ids.indexOf(b);
      d[i][j]=d[j][i]=weight;
    }
    for(const k of ids.keys())for(const i of ids.keys())for(const j of ids.keys())
      d[i][j]=Math.min(d[i][j],d[i][k]+d[k][j]);
    for(const [i,a] of ids.entries())for(const [j,b] of ids.entries()){
      const r=route(a,b,closed);
      if(closed&&(a==='bridge'||b==='bridge')){assert.equal(r.state,'closed');continue;}
      if(d[i][j]===Infinity){assert.equal(r.state,'unreachable');continue;}
      assert.equal(r.cost,d[i][j]);
      assert.equal(r.path[0],a);assert.equal(r.path.at(-1),b);
      assert.equal(new Set(r.path).size,r.path.length);
      if(closed)assert.equal(r.path.includes('bridge'),false);
      let cost=0;
      for(let k=1;k<r.path.length;k++){
        const [x,y]=r.path.slice(k-1,k+1);
        const edge=roads.find(e=>(e.a===x&&e.b===y)||(e.a===y&&e.b===x));
        assert.ok(edge);cost+=edge.weight;
      }
      assert.equal(cost,r.cost);
    }
  }
});
test('entry HTML is a labeled Tajik offline form with a polite result and local module',async()=>{
  const html=await readFile(new URL('../../../tools/jarvis4/j4-015-offline-route-ui/index.html',import.meta.url),'utf8');
  assert.match(html,/<html lang="tg">/);
  for(const id of ['from','to'])assert.ok(html.includes('label for="'+id+'"'));
  assert.match(html,/role="status" aria-atomic="true"/);
  assert.match(html,/src="\.\/app\.mjs"/);
  assert.doesNotMatch(html,/(?:src|href)="(?:https?:|\/\/)/);
  assert.ok(html.includes("default-src 'none'"));assert.ok(html.includes('Ҷойҳо ва роҳҳо сохтаанд'));
});
test('real UI entry module with a DOM double clears stale paths, swaps and resets focus',async()=>{
  class Element {
    constructor(tag){this.tag=tag;this.dataset={};this.value='';this.checked=false;this.children=[];this.events={};this.attrs={};}
    append(...children){this.children.push(...children);}
    setAttribute(k,v){this.attrs[k]=String(v);}
    replaceChildren(...children){this.children=children;}
    addEventListener(k,fn){this.events[k]=fn;}
    focus(){this.focused=true;}
  }
  const ids=['from','to','closed','swap','reset','status','map','plan','steps','key'];
  const el=Object.fromEntries(ids.map(k=>[k,new Element(k)]));
  globalThis.document={getElementById:id=>el[id],createElement:tag=>new Element(tag),createElementNS:(_,tag)=>new Element(tag)};
  try {
    await import('../../../tools/jarvis4/j4-015-offline-route-ui/app.mjs');
    assert.equal(el.from.children.length,7);
    assert.equal(el.steps.children.length,0);
    el.from.value='gate';el.to.value='school';el.to.events.change();
    assert.match(el.status.textContent,/Арзиш: 6\./);
    assert.equal(el.map.children.filter(i=>i.attrs['stroke-width']==='9').length,3);
    el.closed.checked=true;el.closed.events.change();
    assert.match(el.status.textContent,/Арзиш: 10\./);
    assert.ok(el.map.children.some(i=>i.attrs['stroke-dasharray']==='5 8'));
    el.swap.events.click();assert.equal(el.steps.children[0].textContent,'Мактаб');
    el.to.value='island';el.to.events.change();
    assert.equal(el.status.dataset.error,'true');assert.equal(el.steps.children.length,0);
    assert.equal(el.map.children.some(i=>i.attrs['stroke-width']==='9'),false);
    let prevented=false;el.plan.events.submit({preventDefault:()=>{prevented=true;}});assert.ok(prevented);
    el.reset.events.click();assert.equal(el.from.value,'');assert.equal(el.closed.checked,false);
    assert.equal(el.status.dataset.error,'false');assert.ok(el.from.focused);
  }finally{delete globalThis.document;}
});
