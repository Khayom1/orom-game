import { PALETTES, initial, change, dirty, metrics, widthFor } from './settings.mjs';

// Dependency injection allows deterministic event tests without pretending a
// lightweight event fixture is an actual browser.
export function mount(doc, observe) {
  const el = id => doc.getElementById(id);
  const preview = el('preview'), area = el('viewport');
  const fields = ['scale','palette','spacious','captions','largeTargets'];
  let state = initial();
  const say = (id, value) => { el(id).textContent = value; };
  function measure() {
    const actual = widthFor(state.width, area.clientWidth);
    say('size', 'Паҳнои ҷорӣ: ' + actual + ' px');
  }
  function draw(message) {
    const d = state.draft;
    for (const key of fields) {
      if (typeof d[key] === 'boolean') el(key).checked = d[key];
      else el(key).value = String(d[key]);
    }
    el('width').value = String(state.width);
    const p = PALETTES[d.palette], m = metrics(d);
    const props = {
      '--fg': p.fg, '--bg': p.bg, '--action': p.action, '--button-text': p.onAction,
      '--size': String(d.scale / 100), '--spacing': String(m.lineHeight),
      '--target': m.touchHeight + 'px', '--width': state.width ? state.width + 'px' : '100%'
    };
    for (const [name,value] of Object.entries(props)) preview.style.setProperty(name, value);
    el('caption').hidden = !d.captions;
    say('textRatio', m.text.toFixed(2) + ':1');
    say('actionRatio', m.action.toFixed(2) + ':1');
    say('height', m.touchHeight + ' px');
    say('status', message || (dirty(state) ? 'Тағйирот ҳанӯз татбиқ нашудааст.' : 'Тағйироти нав нест.'));
    say('actionStatus', '');
    measure();
  }
  for (const key of fields) el(key).addEventListener('change', event => {
    const input = event.currentTarget;
    const value = key === 'scale' ? Number(input.value) : key === 'palette' ? input.value : input.checked;
    state = change(state, 'edit', key, value);
    draw();
  });
  el('width').addEventListener('change', event => {
    state = change(state, 'width', null, Number(event.currentTarget.value));
    draw();
  });
  const messages = {
    apply: 'Танзимот танҳо ба ин намуна татбиқ шуд.',
    undo: 'Пешнамоиш ба ҳолати охирини татбиқшуда баргашт.',
    defaults: 'Танзимоти аввалия дар пешнамоиш аст.'
  };
  for (const [key, message] of Object.entries(messages)) {
    el(key).addEventListener('click', () => {
      state = change(state, key);
      draw(message);
    });
  }
  el('tryAction').addEventListener('click', () => say('actionStatus', 'Тугма кор кард. Ин танҳо намуна аст.'));
  draw('Тағйирот танҳо дар ҳамин саҳифа мемонад.');
  if (observe) observe(area, measure);
}
if (typeof document !== 'undefined') {
  mount(document, (target, resize) => {
    if (typeof ResizeObserver !== 'undefined') new ResizeObserver(resize).observe(target);
    else window.addEventListener('resize', resize);
  });
}
