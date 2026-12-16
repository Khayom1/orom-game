/* Standalone OROM fixture. No persistence, timers, filesystem, network or game APIs. */
(function (global) {
  'use strict';

  const examples = {
    ready:       ['Сабти солим', 'primary', 'ok'],
    empty:       ['Бе сабт', 'new', 'ok'],
    backup:      ['Сабти вайрон, нусхаи солим', 'backup', 'ok'],
    unsupported: ['Версияи номувофиқ', 'blocked', 'unsupported'],
    interrupted: ['Сабти нотамом', 'blocked', 'interrupted'],
    damaged:     ['Сабт ва нусха вайронанд', 'blocked', 'damaged'],
    timeout:     ['Таъхири боркунӣ', 'primary', 'timeout'],
    writeError:  ['Хатои сабт', 'primary', 'writeError'],
    guest:       ['Меҳмони шабака', 'guest', 'guest']
  };
  for (const row of Object.values(examples)) Object.freeze(row);
  Object.freeze(examples);
  const dictionary = {
    continue: 'Идома додан', new: 'Оғози нав', inspect: 'Дидани нусха',
    recover: 'Кушодани нусха', next: 'Қадами навбатӣ', cancel: 'Бекор кардан',
    save: 'Сабт кардан', confirm: 'Тасдиқи сабт', retry: 'Аз нав санҷидан',
    back: 'Бозгашт', menu: 'Ба меню', reset: 'Аз аввал'
  };
  const errors = {
    unsupported: ['Версия мувофиқ нест', 'Ин сабт бо версияи дигар сохта шудааст. Сабти нав баста аст. Версияи мувофиқро интихоб кунед.'],
    interrupted: ['Сабт нотамом монд', 'Нусхаи пурра дастрас нест. Сабти нав баста аст. Барои санҷиш ҳолати дигарро интихоб кунед.'],
    damaged: ['Нусхаи солим ёфт нашуд', 'Сабти асосӣ ва нусхаи эҳтиётӣ кушода нашуданд. Ҳеҷ чиз пок ё иваз нашуд.'],
    timeout: ['Боркунӣ тӯл кашид', 'Ҷойи бехатар омода нашуд. Сабти пешина бетағйир монд. Метавонед бори дигар санҷед.'],
    writeError: ['Сабт нашуд', 'Сабти пешина бетағйир монд. Имкони сабтро аз нав санҷед.']
  };

  function choose(id) {
    if (typeof id !== 'string' || !Object.hasOwn(examples, id)) throw new RangeError('unknown fixture');
    const [, kind, fault] = examples[id];
    const phase = kind === 'blocked' ? 'error' : kind === 'guest' ? 'playing' : 'menu';
    return Object.freeze({id, phase, kind, fault, stage: 0, retryState: 'none', saved: false});
  }

  function screen(s) {
    const page = (heading, message, actions, progress, total) => ({
      heading, message, actions: actions.map(id => ({id, label: dictionary[id]})), progress, total
    });
    switch (s.phase) {
      case 'menu':
        if (s.saved) return page('Сабти намунавии нав', 'Барои санҷиши бозгашт ба бозӣ онро кушоед.', ['continue']);
        if (s.kind === 'new') return page('Ҳанӯз сабт нест', 'Намунаи навро аз аввал оғоз кунед.', ['new']);
        if (s.kind === 'backup') return page('Сабти асосӣ кушода нашуд', 'Нусхаи эҳтиётӣ дастрас аст. Аввал маълумоти онро бинед.', ['inspect']);
        return page('Бозгашт ба деҳа', 'Намунаи сабти охирин дастрас аст.', ['continue']);
      case 'confirmRecovery':
        return page('Нусхаи эҳтиётӣ', 'Ин нусха кӯҳнатар аст. Пешрафти охирин шояд дар он набошад. Сабти асосӣ иваз намешавад.', ['recover', 'cancel']);
      case 'loading':
        return page('Боркунӣ', ['Санҷиши маълумоти намунавӣ', 'Омодасозии ҷойи бехатар'][s.stage], ['next', 'cancel'], s.stage + 1, 2);
      case 'playing':
        if (s.kind === 'guest') return page('Ҳолати меҳмон', 'Меҳмон сабти худро аз ин ҷо тағйир дода наметавонад. Пайвастшавии воқеӣ вуҷуд надорад.', ['reset']);
        return page('Омода', s.kind === 'backup' && !s.saved ? 'Нусхаи эҳтиётӣ кушода шуд. Сабти асосӣ нигоҳ дошта шуд.' : 'Намуна бор шуд. Акнун метавонед сабтро санҷед.', ['save', 'menu']);
      case 'confirmSave':
        return page('Пешрафтро сабт мекунед?', 'Ин намоиш танҳо ҳолати муваққатии ҳамин саҳифаро дигар мекунад.', ['confirm', 'cancel']);
      case 'saving':
        return page('Сабт идома дорад', 'Санҷиши нусхаи нави намунавӣ', ['next', 'cancel'], 1, 1);
      case 'saved':
        return page('Намуна сабт шуд', 'Бо навсозии саҳифа ҳамаи тағйироти намунавӣ гум мешаванд.', ['menu', 'back']);
      case 'error': {
        const options = s.fault === 'timeout' ? ['retry', 'menu'] : s.fault === 'writeError' ? ['retry', 'back'] : ['reset'];
        return page(...errors[s.fault], options);
      }
      default: throw new RangeError('unknown phase');
    }
  }

  function transition(s, action) {
    if (!screen(s).actions.some(a => a.id === action)) return s;
    const go = (phase, patch = {}) => Object.freeze({...s, phase, stage: 0, ...patch});
    const completedRetry = s.retryState === 'pending' ? {retryState: 'completed'} : {};
    switch (action) {
      case 'reset': return choose('ready');
      case 'menu': return go('menu');
      case 'back': return go('playing');
      case 'new':
      case 'continue':
      case 'recover': return go('loading');
      case 'inspect': return go('confirmRecovery');
      case 'save': return go('confirmSave');
      case 'confirm': return go('saving');
      case 'cancel':
        return go(['saving', 'confirmSave'].includes(s.phase) ? 'playing' : 'menu',
          s.retryState === 'pending' ? {retryState: 'none'} : {});
      case 'retry': return go(s.fault === 'timeout' ? 'loading' : 'saving', {retryState: 'pending'});
      case 'next':
        if (s.phase === 'loading' && s.stage === 0) return go('loading', {stage: 1});
        if (s.phase === 'loading') {
          if (s.fault === 'timeout' && s.retryState === 'none') return go('error');
          return go('playing', completedRetry);
        }
        if (s.fault === 'writeError' && s.retryState === 'none') return go('error');
        return go('saved', {...completedRetry, saved: true});
      default: return s;
    }
  }

  function mount(doc) {
    const el = id => doc.getElementById(id);
    let state = choose('ready');
    for (const [key, [label]] of Object.entries(examples)) {
      const option = doc.createElement('option');
      option.value = key;
      option.textContent = label;
      el('fixture').append(option);
    }
    function render(focus) {
      const page = screen(state);
      el('fixture').value = state.id;
      el('title').textContent = page.heading;
      el('message').textContent = page.message;
      el('panel').dataset.phase = state.phase;
      el('meter').hidden = !page.progress;
      el('meter').max = page.total || 1;
      el('meter').value = page.progress || 0;
      el('step').textContent = page.progress ? 'Қадам ' + page.progress + ' аз ' + page.total + ' · Санҷиши дастӣ' : '';
      el('actions').replaceChildren();
      const rendered = state;
      for (const action of page.actions) {
        const button = doc.createElement('button');
        button.type = 'button';
        button.textContent = action.label;
        button.dataset.action = action.id;
        button.addEventListener('click', () => {
          // Ignore a second activation from a detached control after a scene change.
          if (state !== rendered) return;
          state = transition(state, action.id);
          render(true);
        });
        el('actions').append(button);
      }
      if (focus) el('title').focus();
    }
    el('fixture').addEventListener('change', event => {
      state = choose(event.target.value);
      render(false);
    });
    el('restart').addEventListener('click', () => { state = choose(state.id); render(true); });
    render(false);
  }

  const api = Object.freeze({choose, screen, transition, examples, mount});
  if (typeof module === 'object' && module.exports) module.exports = api;
  else mount(global.document);
})(globalThis);
