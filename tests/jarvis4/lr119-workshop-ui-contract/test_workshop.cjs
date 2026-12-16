'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const base = path.resolve(__dirname,'../../../tools/jarvis4/lr119-workshop-ui-contract');
const a = require(path.join(base,'contract.js'));
const tire = 'demo-option-tire', routine = 'demo-option-routine';
const brakeOil = 'demo-brake-oil';
const initial = (id = 'ready') => a.start(a.rawFixture(id));
const inspect = s => a.transition(s,'inspect');
const review = (s,id = tire) => a.transition(s,'review',id);
const confirm = s => a.transition(s,'confirm');
const advance = s => a.transition(s,'advance');
const refresh = s => a.transition(s,'refresh');
const back = s => a.transition(s,'back');
const advanceFive = s => Array.from({length:5}).reduce(advanced=>advance(advanced),s);
const patch = (edit,id='ready') => {
  const data = JSON.parse(a.rawFixture(id));
  edit(data);
  return a.start(JSON.stringify(data));
};
const status = s => a.view(s).status;

test('inspection, quote, and explicit confirmation of an inert candidate are distinct', () => {
  const start = initial(), facts = inspect(start), quote = review(facts);
  assert.equal(status(start),'available');
  assert.equal(status(facts),'ready');
  assert.equal(a.view(facts).findings.length,2);
  assert.strictEqual(review(start),start);
  assert.strictEqual(confirm(start),start);
  assert.strictEqual(confirm(facts),facts);
  assert.equal(a.view(quote).quote.option.estimatedMinutes,30);
  assert.equal(a.view(quote).quote.availabilitySnapshot,'demo-service-1');
  assert.equal(a.view(quote).quote.inspectionSnapshot,'demo-condition-1');
  assert.equal(a.view(quote).quote.issuedAt,10);
  assert.equal(a.view(quote).quote.expiresAt,25);
  assert.equal(a.view(quote).quote.fee_minor_units,null);
  assert.strictEqual(refresh(quote),quote);
  assert.equal(quote.stage,'quote');
  const receipt = confirm(quote);
  assert.equal(receipt.stage,'candidate');
  assert.strictEqual(receipt.data,start.data);
  assert.strictEqual(receipt.quote,quote.quote);
  assert.strictEqual(confirm(receipt),receipt);
  assert.strictEqual(advance(receipt),receipt);
  assert.equal(back(receipt).quote,null);
});

test('closed, unstaffed, and missing authority allow read-only diagnosis but never a quote', () => {
  for (const [fixture,code] of [['closed','closed'],['noStaff','noStaff'],['uncertain','staffUnknown']]) {
    const s = initial(fixture);
    assert.equal(status(s),code);
    const diagnosis = inspect(s);
    assert.equal(a.view(diagnosis).availability,code);
    assert.equal(a.view(diagnosis).findings.length,2);
    assert.equal(a.view(diagnosis).canQuote,false);
    assert.strictEqual(review(diagnosis),diagnosis);
    assert.strictEqual(confirm(s),s);
  }
  for (const [edit,code] of [
    [x => {x.availability = null;},'noAvailability'],
    [x => {x.availability.scheduled = 'unknown';},'hoursUnknown'],
    [x => {x.availability.workshop = 'demo-other-workshop';},'wrongWorkshop'],
    [x => {x.availability.issuedAt = 11;},'availabilityFuture'],
    [x => {x.availability.expiresAt = 10;},'availabilityStale']
  ]) {
    const s = patch(edit);
    assert.equal(status(s),code);
    const diagnosis = inspect(s);
    assert.equal(a.view(diagnosis).availability,code);
    assert.equal(a.view(diagnosis).findings.length,2);
    assert.strictEqual(review(diagnosis),diagnosis);
  }
});

test('missing, false, expired, future and wrong-scope inspection carry no actionable quote', () => {
  for (const [s,code] of [
    [initial('missing'),'noInspection'],[initial('failure'),'inspectionFailed'],
    [initial('stale'),'inspectionStale'],[initial('wrongVehicle'),'inspectionMismatch'],
    [patch(x => {x.inspection.workshop = 'demo-other-workshop';}),'inspectionMismatch'],
    [patch(x => {x.inspection.issuedAt = 11;}),'inspectionFuture']
  ]) {
    const f = inspect(s);
    assert.equal(status(f),code);
    assert.deepEqual(a.view(f).findings,[]);
    assert.deepEqual(a.view(f).options,[]);
    assert.strictEqual(confirm(f),f);
    assert.strictEqual(review(f),f);
  }
  const empty = inspect(patch(x => {x.inspection.options = [];}));
  assert.equal(status(empty),'noOptions');
  assert.equal(a.view(empty).findings.length,2);
  assert.strictEqual(review(empty),empty);
});

test('unavailable and unknown parts disable only their options; all blocked gets its own status', () => {
  for (const [id,parts] of [['parts','unavailable'],['partsUnknown','unknown']]) {
    const f = inspect(initial(id));
    assert.equal(a.view(f).options[0].parts,parts);
    assert.strictEqual(review(f),f);
    assert.equal(confirm(review(f,routine)).quote.option.parts,'notRequired');
    assert.strictEqual(review(f,'demo-nonexistent'),f);
  }
  const noParts = inspect(initial('noParts'));
  assert.equal(status(noParts),'partsHold');
  assert.equal(a.view(noParts).options.length,1);
  assert.strictEqual(review(noParts),noParts);
});

test('exact-expiry and earlier source clock boundaries block stale confirm, not just its button', () => {
  const quote = review(inspect(initial()));
  const expired = advanceFive(quote);
  assert.equal(expired.at,quote.quote.expiresAt);
  assert.equal(status(expired),'quoteStale');
  assert.equal(a.view(expired).quote,null);
  assert.strictEqual(confirm(expired),expired);
  assert.strictEqual(review(expired),expired);
  const fresh = refresh(expired);
  assert.equal(fresh.quote.expiresAt,40);
  assert.equal(fresh.quote.option.id,tire);
  assert.equal(confirm(fresh).stage,'candidate');
  for (const [edit,code] of [
    [x => {x.availability.expiresAt = 11;},'availabilityStale'],
    [x => {x.inspection.expiresAt = 11;},'inspectionStale']
  ]) {
    const x = review(inspect(patch(edit)));
    assert.equal(x.quote.expiresAt,11);
    const y = advance(x);
    assert.equal(status(y),code);
    assert.strictEqual(confirm(y),y);
    assert.strictEqual(refresh(y),y);
  }
  const canceled = back(quote);
  assert.equal(canceled.stage,'inspection');
  assert.equal(canceled.quote,null);
  assert.strictEqual(confirm(canceled),canceled);
});

test('pinned J3 brake+oil presentation reproduces known parts, 84 minutes and candidate-only evidence', () => {
  const s = initial('golden');
  const q = review(inspect(s),brakeOil);
  assert.equal(q.quote.issuedAt,900);
  assert.equal(q.quote.expiresAt,a.golden.startBefore);
  assert.equal(q.quote.option.estimatedMinutes,84);
  assert.equal(q.quote.fee_minor_units,null);
  assert.deepEqual([a.golden.padSets,a.golden.fluidUnits,a.golden.oilUnits],[2,1,1]);
  assert.deepEqual([a.golden.revisionBefore,a.golden.candidateRevision],[17,18]);
  assert.deepEqual([a.golden.fuelMlBefore,a.golden.fuelMlAfter],[28703,28703]);
  const candidate = confirm(q);
  assert.equal(candidate.stage,'candidate');
  assert.strictEqual(candidate.data,s.data);
  const expired = advanceFive(q);
  assert.equal(expired.at,915);
  assert.strictEqual(confirm(expired),expired);
  const renewed = refresh(expired);
  assert.equal(renewed.quote.issuedAt,915);
  assert.equal(renewed.quote.expiresAt,930);
  assert.equal(renewed.quote.option.id,brakeOil);
});

test('validator refuses unrecognized, non-fixture, contradictory and inconsistent inputs', () => {
  for (const raw of [0, '{}','[1]', '[', ' '.repeat(5001), null, 'null']) assert.equal(status(a.start(raw)),'invalid');
  assert.throws(() => a.rawFixture('__proto__'),RangeError);
  for (const edit of [
    x => {x.schema = 'orom.j4.workshop-preview.v2';},
    x => {x.fictional = false;},
    x => {x.scope.vehicle = 'real-car';},
    x => {x.availability.source = 'j3.inspection-proposal';},
    x => {x.availability.scheduled = true;},
    x => {x.availability.expiresAt = x.availability.issuedAt;},
    x => {x.minute = 1.5;},
    x => {x.inspection.findings[0].component = ['tires'];},
    x => {x.inspection.options[0].work = ['tire'];},
    x => {x.inspection.findings.push(x.inspection.findings[0]);},
    x => {x.inspection.options[1].id = x.inspection.options[0].id;},
    x => {x.inspection.options[0].parts = 'notRequired';},
    x => {x.inspection.options[1].parts = 'available';},
    x => {x.inspection.options[0].estimatedMinutes = 0;},
    x => {x.inspection.options[0].estimatedMinutes = 181;},
    x => {x.inspection.findings.shift();},
    x => {x.inspection.outcome = 'failed';},
    x => {x.inspection.options[0].price = 100;},
    x => {x.quote = {real:true};}
  ]) {
    const s = patch(edit);
    assert.equal(status(s),'invalid');
    assert.strictEqual(advance(s),s);
    assert.strictEqual(inspect(s),s);
    assert.strictEqual(confirm(s),s);
  }
  const poisoned = a.rawFixture('ready').replace('"fictional": true','"fictional": true, "__proto__": {"repair":true}');
  assert.equal(status(a.start(poisoned)),'invalid');
});

test('both input records and review state are immutable; opening a new fixture cannot carry a quote', () => {
  const s = review(inspect(initial()));
  assert.throws(() => {s.data.availability.staff = 'absent';},TypeError);
  assert.throws(() => {s.data.inspection.findings.push({});},TypeError);
  assert.throws(() => {s.quote.option.parts = 'unavailable';},TypeError);
  const next = initial('closed');
  assert.strictEqual(confirm(next),next);
  assert.equal(next.quote,null);
});

test('bounded traversal never exposes a confirmation outside fresh explicit quote review', () => {
  const pending = Object.keys(a.fixtures).map(initial);
  const seen = new Set();
  const actions = [['inspect'],['back'],['advance'],['review',tire],['review',routine],['review',brakeOil],
    ['refresh'],['confirm'],['forceRepair']];
  while (pending.length) {
    const s = pending.pop(), serial = JSON.stringify(s);
    if (seen.has(serial)) continue;
    seen.add(serial);
    const v = a.view(s);
    if (s.stage === 'quote' && v.quote) assert.ok(s.at < v.quote.expiresAt);
    for (const action of actions) {
      if (action[0] === 'advance' && s.at >= s.data.minute + 18) continue;
      const after = a.transition(s,...action);
      if (s.stage !== 'candidate' && after.stage === 'candidate') {
        assert.equal(action[0],'confirm');
        assert.equal(s.stage,'quote');
        assert.equal(v.status,'ready');
        assert.ok(v.quote);
      }
      if (after !== s) pending.push(after);
    }
    assert.equal(JSON.stringify(s),serial);
    assert.ok(seen.size < 500);
  }
  assert.ok(seen.size > 50);
  console.log('Distinct reachable bounded preview states:',seen.size);
});

test('actual HTML scripts mount, show review details, reject detached confirmation and render validation', () => {
  const html = fs.readFileSync(path.join(base,'index.html'),'utf8');
  const ids = [...html.matchAll(/\bid="([\w-]+)"/g)].map(m=>m[1]);
  const scripts = [...html.matchAll(/<script defer src="\.\/([\w.]+)"><\/script>/g)].map(m=>m[1]);
  assert.deepEqual(scripts,['contract.js','preview.js']);
  assert.equal(new Set(ids).size,ids.length);
  assert.match(html,/<html lang="tg">/);
  assert.match(html,/<p id="status" role="status" aria-atomic="true">/);
  let focused;
  function element(id) {
    return {id,dataset:{},events:{},children:[],textContent:'',
      append(...xs) { this.children.push(...xs); },
      replaceChildren(...xs) { this.children = xs; },
      addEventListener(key,fn) { this.events[key] = fn; },
      focus() { focused = this.id; }};
  }
  const el = Object.fromEntries(ids.map(id=>[id,element(id)]));
  const doc = {getElementById:id=>el[id],createElement:tag=>element(tag)};
  const context = vm.createContext({document:doc});
  for(const src of scripts) {
    const code = fs.readFileSync(path.join(base,src),'utf8');
    assert.doesNotMatch(code,/\b(?:fetch|localStorage|sessionStorage|indexedDB|XMLHttpRequest|WebSocket|FileReader|setTimeout)\b/);
    vm.runInContext(code,context,{timeout:1000,filename:src});
  }
  const findAction = (root,action,option) => {
    if (root.dataset.action === action && (option === undefined || root.dataset.option === option)) return root;
    for (const child of root.children) { const found = findAction(child,action,option); if(found) return found; }
    return null;
  };
  const act = (action,option) => {
    const found = findAction(el.actions,action,option) || findAction(el.options,action,option);
    assert.ok(found,'Missing control: '+action);
    found.events.click(); return found;
  };
  const select = id => { el.scenario.value = id; el.scenario.events.change(); };
  assert.equal(el.scenario.value,'ready');
  assert.equal(el.panel.dataset.status,'available');
  act('inspect'); act('review',tire);
  assert.equal(focused,'heading');
  assert.equal(el.review.hidden,false);
  assert.ok(el.review.children.some(e=>e.textContent.includes('30')));
  const previousConfirm = findAction(el.actions,'confirm');
  for (let i=0;i<5;i++) el.advance.events.click();
  assert.equal(el.panel.dataset.status,'quoteStale');
  assert.equal(findAction(el.actions,'confirm'),null);
  previousConfirm.events.click();
  assert.equal(el.panel.dataset.stage,'quote');
  act('refresh'); act('confirm');
  assert.equal(el.panel.dataset.stage,'candidate');
  assert.match(el.status.textContent,/сабти тасдиқшудаи бозӣ/);
  select('noParts'); act('inspect');
  assert.equal(el.panel.dataset.status,'partsHold');
  assert.equal(findAction(el.options,'review'),null);
  select('closed');
  act('inspect');
  assert.equal(el.authority.hidden,false);
  assert.match(el.authority.textContent,/баста/);
  assert.equal(el.findings.hidden,false);
  assert.equal(findAction(el.options,'review'),null);
  select('golden'); act('inspect'); act('review',brakeOil);
  assert.match(el.status.textContent,/қисмҳоро банд намекунад/);
  for (const copy of [/84/,/2 маҷмӯаи/,/1 воҳид моеъи тормоз/,/1 воҳид равғани муҳаррик/,/маънои ройгон буданро надорад/,/пеш аз дақиқаи 915/]) {
    assert.ok(el.review.children.some(e=>copy.test(e.textContent)),String(copy));
  }
  act('confirm');
  assert.ok(el.review.children.some(e=>/17 → 18 .*28703 мл/.test(e.textContent)));
  el.proposal.value='{}'; el.validate.events.click();
  assert.equal(el.panel.dataset.status,'invalid');
  el.proposal.value=a.rawFixture('missing'); el.validate.events.click(); act('inspect');
  assert.equal(el.panel.dataset.status,'noInspection');
});
