import {readFileSync} from 'node:fs';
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
class FixtureNode {
  constructor(tag, id='') {
    this.tag = tag; this.id = id; this.children = []; this.attrs = new Map();
    this.textContent = ''; this.value = '';
  }
  replaceChildren() { this.children = []; }
  append(...nodes) { this.children.push(...nodes); }
  focus() { this.focused = true; }
  setAttribute(key, value) { this.attrs.set(key, String(value)); }
  getAttribute(key) { return this.attrs.get(key) ?? null; }
  get valueAsNumber() { return this.value === '' ? NaN : Number(this.value); }
}

async function fromEntry(run, key) {
  const entry = new URL('../../../tools/jarvis4/j4-013-phone-interactions/index.html', import.meta.url);
  const html = readFileSync(entry, 'utf8');
  const script = html.match(/<script type="module">([\s\S]*?)<\/script>/)?.[1];
  assert.ok(script, 'entry needs the real inline phone module');
  assert.match(script, /from '\.\/phone\.mjs';/);
  // Resolve just the relative specifier as the browser would. Execute the same entry code.
  const body = script.replace("'./phone.mjs'", JSON.stringify(new URL('./phone.mjs', entry).href));
  const roots = new Map([...html.matchAll(/<(\w+)[^<>]* id="([^"]+)"/g)]
    .map(([, tag, id]) => [id, new FixtureNode(tag, id)]));
  const previous = globalThis.document;
  globalThis.document = {
    getElementById: id => roots.get(id),
    createElement: tag => new FixtureNode(tag),
  };
  try {
    await import('data:text/javascript;base64,' + Buffer.from(body).toString('base64') + '#' + key);
    run(roots);
  } finally {
    if (previous === undefined) delete globalThis.document;
    else globalThis.document = previous;
  }
}

function openSettings(roots) {
  const settings = roots.get('nav').children.find(button => button.textContent === 'Танзимот');
  assert.ok(settings);
  settings.onclick();
  return roots.get('content').children;
}

test('entry exposes a stable explicit label, native range, and distinct visual value', async () => {
  await fromEntry(roots => {
    const [label, range, output] = openSettings(roots);
    assert.deepEqual([label.tag, range.tag, output.tag], ['label', 'input', 'output']);
    assert.deepEqual(label.children, []);
    assert.equal(label.htmlFor, 'preview-volume');
    assert.equal(range.id, label.htmlFor);
    assert.equal(label.textContent, 'Садои намунавӣ');
    assert.equal(range.type, 'range');
    assert.equal(range.getAttribute('aria-label'), null);
    assert.equal(range.getAttribute('aria-labelledby'), null);
    assert.equal(range.getAttribute('aria-describedby'), null);
    assert.deepEqual([range.min, range.max, range.step], [0, 100, 1]);
    assert.equal(output.getAttribute('for'), range.id);
    assert.equal(output.getAttribute('aria-hidden'), 'true');
    assert.equal(output.value, '50%');
    for (const value of [0, 100, 37]) {
      range.value = value;
      range.oninput();
      assert.equal(output.value, value + '%');
      assert.equal(label.textContent, 'Садои намунавӣ');
      assert.equal(roots.get('content').children[1], range, 'input should not recreate the slider');
    }
    roots.get('back').onclick();
    assert.equal(openSettings(roots)[2].value, '37%');
    roots.get('reset').onclick();
    assert.equal(openSettings(roots)[2].value, '50%');
  }, 'label-and-boundaries');
});

test('entry rejects malformed synthetic slider events without changing the label or accepted value', async () => {
  await fromEntry(roots => {
    const [label, range, output] = openSettings(roots);
    range.value = 62;
    range.oninput();
    for (const attempted of [101, -1, 62.5, '', 'not numeric']) {
      range.value = attempted;
      range.oninput();
      assert.equal(range.value, 62);
      assert.equal(output.value, '62%');
      assert.equal(label.textContent, 'Садои намунавӣ');
    }
    roots.get('back').onclick();
    assert.equal(openSettings(roots)[2].value, '62%');
  }, 'invalid-events');
});
