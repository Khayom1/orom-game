'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const base = path.resolve(__dirname, '../../../tools/jarvis4/j4-016-save-recovery-ux');
const api = require(path.join(base, 'recovery.js'));
const {choose, transition, screen, examples} = api;
const run = (state, ...actions) => actions.reduce(transition, state);
const actions = s => screen(s).actions.map(a => a.id);
const done = s => run(s, 'next', 'next');

test('Continue progresses through two manual stages; Save needs separate confirmation', () => {
  const start = choose('ready');
  assert.deepEqual(actions(start), ['continue']);
  const loading = transition(start, 'continue');
  assert.equal(screen(loading).progress, 1);
  assert.equal(screen(loading).total, 2);
  assert.equal(screen(transition(loading,'next')).progress, 2);
  const playing = done(loading);
  assert.equal(playing.phase, 'playing');
  assert.strictEqual(transition(playing,'confirm'), playing);
  assert.equal(run(playing,'save','cancel').phase,'playing');
  const saving = run(playing,'save','confirm');
  assert.equal(saving.phase,'saving');
  assert.equal(screen(saving).progress, 1);
  assert.equal(screen(saving).total, 1);
  assert.equal(transition(saving,'cancel').saved, false);
  const saved = transition(saving,'next');
  assert.ok(saved.saved);
  assert.equal(run(saved,'menu','continue','next','next').phase,'playing');
  assert.equal(start.saved,false);
});
test('empty slot cannot Continue; new session can save, then Continue', () => {
  const empty = choose('empty');
  assert.deepEqual(actions(empty), ['new']);
  assert.strictEqual(transition(empty, 'continue'),empty);
  const saved = run(empty,'new','next','next','save','confirm','next','menu');
  assert.deepEqual(actions(saved), ['continue']);
  assert.equal(saved.saved,true);
  assert.equal(choose('empty').saved,false);
});
test('backup is opt-in; refusal, cancellation and successful recovery are distinct', () => {
  const broken = choose('backup');
  assert.deepEqual(actions(broken),['inspect']);
  assert.strictEqual(transition(broken,'recover'),broken);
  assert.deepEqual(run(broken,'inspect','cancel'),broken);
  assert.deepEqual(run(broken,'inspect','recover','next','cancel'),broken);
  const recovered = done(run(broken,'inspect','recover'));
  assert.equal(recovered.phase,'playing');
  assert.match(screen(recovered).message,/эҳтиётӣ/);
  assert.equal(recovered.saved,false);
});
test('unknown, interrupted and unsupported fixtures never authorize writes or fallback', () => {
  for (const id of ['unsupported','interrupted','damaged','guest']) {
    const locked = choose(id);
    assert.deepEqual(actions(locked), ['reset']);
    for(const key of ['continue','new','save','confirm','recover','retry','back','menu','next','__proto__']) {
      assert.strictEqual(transition(locked,key),locked);
    }
    assert.equal(transition(locked,'reset').id,'ready');
  }
  for(const id of ['__proto__','constructor',null,{},'READY']) assert.throws(()=>choose(id), RangeError);
});
test('timeout preserves prior checkpoint; retry alone permits recovery', () => {
  const failed = done(transition(choose('timeout'),'continue'));
  assert.equal(failed.phase,'error');
  assert.equal(failed.saved,false);
  assert.strictEqual(transition(failed,'save'),failed);
  assert.equal(done(transition(failed,'retry')).phase,'playing');
  assert.equal(done(run(failed,'menu','continue')).phase,'error');
});
test('write failure never reports a save, Back preserves state, retry succeeds', () => {
  const playing = done(transition(choose('writeError'),'continue'));
  const failed = run(playing,'save','confirm','next');
  assert.equal(failed.phase,'error');
  assert.equal(failed.saved,false);
  assert.equal(transition(failed,'back').phase,'playing');
  assert.equal(run(failed,'retry','next').saved,true);
});
test('canceling a pending retry does not cure loading or save failure', () => {
  const timeout = run(choose('timeout'),'continue','next','next');
  for (const extra of [[], ['next']]) {
    const cancel = run(timeout,'retry',...extra,'cancel');
    assert.equal(cancel.phase,'menu');
    assert.equal(cancel.retryState,'none');
    const repeated = run(cancel,'continue','next','next');
    assert.equal(repeated.phase,'error');
    const recovered = run(repeated,'retry','next','next');
    assert.equal(recovered.phase,'playing');
    assert.equal(recovered.retryState,'completed');
    assert.equal(run(recovered,'menu','continue','next','next').phase,'playing');
  }
  const writeError = run(choose('writeError'),'continue','next','next','save','confirm','next');
  const cancel = run(writeError,'retry','cancel');
  assert.equal(cancel.phase,'playing');
  assert.equal(cancel.retryState,'none');
  assert.equal(cancel.saved,false);
  const repeated = run(cancel,'save','confirm','next');
  assert.equal(repeated.phase,'error');
  assert.equal(repeated.saved,false);
  const recovered = run(repeated,'retry','next');
  assert.equal(recovered.phase,'saved');
  assert.equal(recovered.retryState,'completed');
  assert.equal(run(recovered,'back','save','confirm','cancel').saved,true);
});
test('all reachable fixture states have labelled actions and reject disallowed events', () => {
  const pending = Object.keys(examples).map(choose);
  const visited = new Set();
  const vocabulary = ['next','continue','new','confirm','inspect','recover','reset','save','retry','cancel','menu','back'];
  while(pending.length) {
    const state=pending.pop(), key=JSON.stringify(state);
    if(visited.has(key)) continue;
    visited.add(key);
    const page=screen(state);
    assert.ok(Object.isFrozen(state));
    assert.ok(page.actions.length && page.heading && page.message);
    assert.ok(page.actions.every(a=>a.label && vocabulary.includes(a.id)));
    assert.equal(new Set(actions(state)).size, page.actions.length);
    if (state.retryState === 'pending') assert.ok(['loading','saving'].includes(state.phase));
    for(const event of vocabulary){
      const next = transition(state,event);
      if(!actions(state).includes(event)) assert.strictEqual(next,state);
      else pending.push(next);
      if(!state.saved && next.saved) assert.ok(state.phase==='saving' && event==='next');
    }
    assert.equal(JSON.stringify(state),key);
    assert.ok(visited.size < 200);
  }
  assert.ok(visited.size > 40);
  console.log('Distinct reachable synthetic states:', visited.size);
});

// Read the same HTML and external script a visitor gets. This minimal DOM adapter
// exercises actual mount handlers, not browser layout, accessibility or native input.
test('entry HTML wires fixture selection, focus, stale clicks, reset and transient state', () => {
  const html=fs.readFileSync(path.join(base,'index.html'),'utf8');
  const ids=[...html.matchAll(/\bid="([^"]+)"/g)].map(match=>match[1]);
  assert.equal(new Set(ids).size, ids.length);
  const source=html.match(/<script defer src="([a-z.]+)"><\/script>/)[1];
  assert.equal(source,'recovery.js');
  assert.match(html,/lang="tg"/);assert.match(html,/role="status"/);
  assert.match(html,/<label for="fixture">/);assert.match(html,/id="title" tabindex="-1"/);
  const js=fs.readFileSync(path.join(base,source),'utf8');
  assert.doesNotMatch(js,/\b(fetch|localStorage|sessionStorage|indexedDB|XMLHttpRequest|document\.cookie|FileReader|WebSocket)\b/);
  let focus;
  function element(id) {
    return {id,dataset:{},events:{},children:[],append(x){this.children.push(x);},
      replaceChildren(){this.children=[];},focus(){focus=this.id;},
      addEventListener(key,f){this.events[key]=f;}};
  }
  const elements=Object.fromEntries(ids.map(id=>[id,element(id)]));
  const document={getElementById:id=>elements[id],createElement:tag=>element(tag)};
  vm.runInNewContext(js,{document},{timeout:1000,filename:source});
  const click=id=>elements.actions.children.find(c=>c.dataset.action===id).events.click();
  const select=id=>elements.fixture.events.change({target:{value:id}});
  assert.equal(elements.fixture.children.length,Object.keys(examples).length);
  assert.equal(elements.fixture.value,'ready');
  select('backup');click('inspect');click('recover');
  assert.equal(focus,'title');assert.equal(elements.meter.hidden,false);
  assert.equal(elements.meter.max,2);
  assert.match(elements.step.textContent,/Қадам 1 аз 2/);
  const oldNext=elements.actions.children[0];
  click('next');oldNext.events.click();
  assert.equal(elements.meter.value,2);
  assert.match(elements.step.textContent,/Қадам 2 аз 2/);
  assert.equal(elements.panel.dataset.phase,'loading');
  click('next');assert.equal(elements.panel.dataset.phase,'playing');
  assert.equal(elements.meter.hidden,true);
  select('writeError');
  for (const key of ['continue','next','next','save','confirm','next'])click(key);
  assert.equal(elements.panel.dataset.phase,'error');
  click('retry');
  assert.equal(elements.meter.max,1);
  assert.equal(elements.meter.value,1);
  assert.match(elements.step.textContent,/Қадам 1 аз 1/);
  for (const key of ['cancel','save','confirm','next'])click(key);
  assert.equal(elements.panel.dataset.phase,'error');
  click('retry');click('next');assert.equal(elements.panel.dataset.phase,'saved');
  elements.restart.events.click();assert.equal(elements.panel.dataset.phase,'menu');
  assert.equal(elements.fixture.value,'writeError');
  select('unsupported');assert.equal(elements.actions.children.length,1);
  click('reset');assert.equal(elements.fixture.value,'ready');
});
