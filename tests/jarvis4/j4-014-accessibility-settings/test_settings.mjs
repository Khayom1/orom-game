import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { SCALES, WIDTHS, PALETTES, DEFAULTS, initial, change, dirty, metrics, widthFor, contrast } from '../../../tools/jarvis4/j4-014-accessibility-settings/settings.mjs';
import { mount } from '../../../tools/jarvis4/j4-014-accessibility-settings/app.mjs';

const page = new URL('../../../tools/jarvis4/j4-014-accessibility-settings/index.html', import.meta.url);
const html = readFileSync(page,'utf8');
const css = readFileSync(new URL('./style.css',page),'utf8');
const events = () => {
  const ids = [...html.matchAll(/\bid="([^"]+)"/g)].map(m=>m[1]);
  assert.equal(new Set(ids).size, ids.length);
  const elements = new Map(ids.map(id => [id,{
    id, value:'', checked:false, clientWidth:340, textContent:'', listeners:new Map(),
    style:{props:new Map(), setProperty(k,v){ this.props.set(k,v); }},
    addEventListener(type,fn) { this.listeners.set(type,fn); },
    fire(type){ this.listeners.get(type)({ currentTarget:this }); }
  }]));
  const get = id => {
    assert.ok(elements.has(id), 'Missing index.html element: '+id);
    return elements.get(id);
  };
  let sizeChanged;
  mount({getElementById:get}, (target,callback) => {
    assert.equal(target.id,'viewport'); sizeChanged=callback;
  });
  return { get, resize(w){ get('viewport').clientWidth=w;sizeChanged(); } };
};
test('apply, undo and defaults are distinct; no mutation of previous snapshots',()=>{
  const a=initial(),b=change(a,'edit','scale',200),c=change(b,'apply');
  assert.ok(dirty(b));assert.equal(a.draft.scale,100);
  assert.equal(c.applied.scale,200);assert.equal(dirty(c),false);
  const reset=change(c,'defaults');
  assert.ok(dirty(reset));assert.equal(reset.draft,DEFAULTS);assert.equal(reset.applied.scale,200);
  assert.equal(change(reset,'undo').draft.scale,200);
  assert.equal(initial().applied.scale,100);
  assert.throws(()=>{ c.applied.scale=125; },TypeError);
});
test('negative state inputs do not poison accepted settings',()=>{
  const s=initial();
  for(const [k,v] of [['scale',0],['scale','200'],['scale',195],['palette','constructor'],['palette','__proto__'],
    ['largeTargets',1],['captions','false'],['spacious',null],['__proto__',true],['other',true]]) {
    assert.equal(change(s,'edit',k,v),s);
  }
  for (const w of [800.5,undefined,-100,NaN]) assert.equal(change(s,'width',null,w),s);
  assert.equal(change(s,'unknown'),s);
});
test('contrast includes both text and action on every palette; rejects bad colors',()=>{
  assert.equal(contrast('#ffffff','#000000'),21);
  assert.equal(contrast('#000000','#ffffff'),21);
  assert.equal(contrast('#aaaaaa','#aaaaaa'),1);
  assert.ok(contrast('#777777','#ffffff')<4.5);
  for (const hex of ['#bbb','orange','abcde1','#fffffff',null]) assert.throws(()=>contrast(hex,'#000000'));
  for (const palette of Object.keys(PALETTES)){
    const m=metrics({...DEFAULTS,palette});
    assert.ok(m.text>=7 && m.action>=7, palette);
  }
});
test('width caps and invalid dimensions across phone, landscape, desktop',()=>{
  for(const w of [0,240,320,360,800,1080,1440]){
    for(const cap of WIDTHS) assert.equal(widthFor(cap,w),cap===0?w:Math.min(w,cap));
  }
  assert.throws(()=>widthFor(900,300),RangeError);
  assert.throws(()=>widthFor(320,-1),RangeError);
  assert.throws(()=>widthFor(0,Infinity),RangeError);
});
test('real entry module wires HTML controls and updates preview / action states',()=>{
  const {get,resize}=events();
  assert.equal(get('actionStatus').textContent,'');
  const set=(id,value)=>{ const x=get(id); if(typeof value==='boolean') x.checked=value;else x.value=String(value); x.fire('change'); };
  const vars=get('preview').style.props;
  for(const s of SCALES){set('scale',s);assert.equal(vars.get('--size'),String(s/100));}
  for(const name of Object.keys(PALETTES)){
    set('palette',name);assert.equal(vars.get('--fg'),PALETTES[name].fg);
    assert.equal(vars.get('--bg'),PALETTES[name].bg);
    assert.equal(get('textRatio').textContent,metrics({...DEFAULTS,palette:name}).text.toFixed(2)+':1');
  }
  set('width',800);resize(320);assert.match(get('size').textContent,/320 px/);
  resize(1200);assert.match(get('size').textContent,/800 px/);
  set('captions',false);assert.equal(get('caption').hidden,true);
  set('largeTargets',true);assert.equal(vars.get('--target'),'64px');
  set('spacious',true);assert.equal(vars.get('--spacing'),'1.85');
  get('apply').fire('click');assert.match(get('status').textContent,/татбиқ шуд/);
  get('defaults').fire('click');assert.equal(get('scale').value,'100');
  assert.equal(get('caption').hidden,false);assert.equal(get('width').value,'800');
  get('undo').fire('click');assert.equal(get('scale').value,'200');
  assert.equal(get('caption').hidden,true);assert.equal(get('largeTargets').checked,true);
  get('tryAction').fire('click');assert.match(get('actionStatus').textContent,/Тугма кор кард/);
  set('scale',125);assert.equal(get('actionStatus').textContent,'');
});
test('entry markup declares language, labeled form semantics and responsive behavior',()=>{
  assert.match(html,/<html lang="tg">/);
  for(const k of ['scale','palette','width']) assert.ok(html.includes('for="'+k+'"'));
  for(const k of ['captions','spacious','largeTargets']) assert.ok(html.includes('<label><input type="checkbox" id="'+k+'"'));
  assert.ok(html.includes('aria-labelledby="sample-title"'));
  assert.match(html,/<script type="module" src="\.\/app\.mjs">/);
  assert.equal((html.match(/role="status"/g)||[]).length,2);
  assert.match(html,/<p id="actionStatus" role="status" aria-atomic="true"><\/p>/);
  const emptyStatus = css.match(/#actionStatus:empty\s*\{([^}]*)\}/)?.[1] ?? '';
  assert.match(emptyStatus,/position\s*:\s*absolute/);
  assert.doesNotMatch(emptyStatus,/display\s*:\s*none|visibility\s*:\s*(?:hidden|collapse)|content-visibility\s*:\s*hidden/);
  assert.match(css,/minmax\(0,\s*1fr\)/);
  assert.ok(css.includes('overflow-wrap: anywhere'));
  assert.ok(css.includes(':focus-visible'));
  assert.ok(css.includes('width: min(var(--width), 100%)'));
  assert.doesNotMatch(css,/overflow\s*:\s*(hidden|clip)/);
  assert.doesNotMatch(html,/https?:\/\//);
});
