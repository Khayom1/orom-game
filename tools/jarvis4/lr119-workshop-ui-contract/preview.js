(function (api, doc) {
  'use strict';
  const messages = Object.freeze({
    invalid: ['Маълумоти намунавӣ қабул нашуд', 'Сохтор нодуруст аст. Танҳо JSON-и сохтаи ин санҷишро ворид кунед.'],
    noAvailability: ['Вазъи устохона дастрас нест', 'Ҷадвал ва ҳузури усто тасдиқ нашудаанд. Пешниҳоди хизмат баста аст.'],
    wrongWorkshop: ['Маълумоти устохонаи дигар', 'Ин пешниҳод ба устохонаи интихобшуда тааллуқ надорад.'],
    availabilityFuture: ['Вазъи устохона ҳанӯз эътибор надорад', 'Вақти санҷиш аз оғози эътибори маълумот пештар аст.'],
    availabilityStale: ['Вазъи устохона кӯҳна шудааст', 'Пеш аз идома ҷадвал ва ҳузури усто аз нав лозиманд.'],
    hoursUnknown: ['Соати кор тасдиқ нашудааст', 'То маълум шудани ҷадвал хизматрасонӣ пешниҳод намешавад.'],
    closed: ['Устохона баста аст', 'Ҳатто агар усто ҳозир бошад, берун аз вақти кор хизмат пешниҳод намешавад.'],
    noStaff: ['Усто дар устохона нест', 'Устохона дар вақти кор аст, аммо ҳоло касе барои хизмат ҳозир нест.'],
    staffUnknown: ['Ҳузури усто тасдиқ нашудааст', 'Кушода будани устохона маънои ҳозир будани усторо надорад.'],
    available: ['Устохона кушода, усто ҳозир аст', 'Аввал натиҷаи ташхиси намунавии мошинро бинед.'],
    noInspection: ['Маълумоти ташхис дастрас нест', 'Бе натиҷаи ташхис пешниҳоди хизмат нишон дода намешавад.'],
    inspectionMismatch: ['Ташхис ба ин мошин ё устохона тааллуқ надорад', 'Барои идома натиҷаи мувофиқ лозим аст.'],
    inspectionFuture: ['Натиҷаи ташхис ҳанӯз эътибор надорад', 'Вақти ташхис аз вақти намуна дертар аст.'],
    inspectionStale: ['Натиҷаи ташхис кӯҳна шудааст', 'Бо маълумоти кӯҳна пешниҳодро тасдиқ кардан мумкин нест.'],
    inspectionFailed: ['Ташхис анҷом наёфт', 'Сабаб дар ин намуна мушаххас нест. Ягон амал тасдиқ нашуд.'],
    noOptions: ['Хизмате пешниҳод нашудааст', 'Хулосаи ташхис нишон дода мешавад, вале интихобе барои тасдиқ нест.'],
    partsHold: ['Ҳоло хизмате барои тасдиқ дастрас нест', 'Дастрасии қисмҳои лозимиро дар ҳар пешниҳод бинед.'],
    ready: ['Натиҷаи ташхис', 'Пешниҳоди дастрасро интихоб кунед, то ҷузъиёташро бинед.'],
    quoteStale: ['Муҳлати пешниҳод гузашт', 'Барои идома пешниҳоди ҳамин хизматро нав кунед.']
  });
  const partLabel = Object.freeze({
    available:'Қисми эҳтиётӣ дастрас аст', unavailable:'Қисми эҳтиётӣ дастрас нест',
    unknown:'Дастрасии қисми эҳтиётӣ номаълум аст', notRequired:'Қисми эҳтиётӣ лозим нест'
  });
  const findingLabel = Object.freeze({observed:'Нишона дида шуд',recommended:'Санҷиш тавсия мешавад'});
  const el = id => doc.getElementById(id);
  const say = (id,value) => { el(id).textContent = value; };
  let state = api.start(api.rawFixture('ready'));
  function node(tag, content) {
    const item = doc.createElement(tag);
    if (content) item.textContent = content;
    return item;
  }
  function button(label, action, id, disabled = false) {
    const b = node('button',label), current = state;
    b.type = 'button';
    b.dataset.action = action;
    if (id) b.dataset.option = id;
    b.disabled = disabled;
    b.addEventListener('click', () => {
      if (state !== current) return;
      const next = api.transition(state,action,id);
      if (next === state) return;
      state = next;
      render(true);
    });
    return b;
  }
  function optionDetails(container, option) {
    container.append(node('p',partLabel[option.parts]),
      node('p','Вақти тахминӣ дар бозӣ: ' + option.estimatedMinutes + ' дақиқа'));
    if (option.work === 'brakeOil') {
      const g = api.golden;
      container.append(node('p','Қисмҳои лозим (намунаи J3): ' + g.padSets +
        ' маҷмӯаи колодкаи тормоз, ' + g.fluidUnits + ' воҳид моеъи тормоз, ' + g.oilUnits + ' воҳид равғани муҳаррик.'));
    }
  }
  function render(focus) {
    const v = api.view(state);
    const [title,body] = v.stage === 'candidate'
      ? ['Натиҷаи пешниҳодӣ, на таъмири анҷомшуда', 'Ин танҳо тасдиқи намунавист. Анҷоми воқеӣ танҳо бо сабти тасдиқшудаи бозӣ исбот мешавад.']
      : v.stage === 'quote' && v.quote
        ? ['Пешниҳодро пеш аз тасдиқ бинед', 'Ин пешниҳод қисмҳоро банд намекунад ва хидматро оғоз намекунад.']
        : v.stage === 'inspection' && v.status === 'ready' && !v.canQuote
          ? ['Натиҷаи ташхис', 'Хондани ташхис мумкин аст. Пешниҳоди хизмат ҳоло баста аст.']
          : messages[v.status];
    el('panel').dataset.stage = v.stage;
    el('panel').dataset.status = v.status;
    say('heading',title); say('status',body);
    const showAuthority = v.stage === 'inspection' && v.availability !== 'available';
    el('authority').hidden = !showAuthority;
    say('authority',showAuthority ? messages[v.availability].join('. ') : '');
    say('clock',state.data ? 'Дақиқаи намуна: ' + state.at : 'Вақти намуна дастрас нест');
    el('advance').disabled = !v.advance;
    const findings = el('findings'), options = el('options'), review = el('review'), actions = el('actions');
    for (const area of [findings,options,review,actions]) area.replaceChildren();
    findings.hidden = !v.findings.length;
    options.hidden = !v.options.length;
    review.hidden = !v.quote;
    if (v.findings.length) {
      findings.append(node('h3','Хулосаи ташхис'));
      const list = node('ul');
      for (const item of v.findings) list.append(node('li',api.component[item.component] + ': ' + findingLabel[item.level]));
      findings.append(list);
    }
    if (v.options.length) {
      options.append(node('h3','Хизматҳои пешниҳодшуда'));
      for (const opt of v.options) {
        const card = node('article');
        card.append(node('h4',api.work[opt.work].label));
        optionDetails(card,opt);
        if (v.canQuote && api.canReview(opt)) card.append(button('Баррасии пешниҳод: ' + api.work[opt.work].label,'review',opt.id));
        else card.append(node('p','Ҳоло пешниҳод дода намешавад.'));
        options.append(card);
      }
    }
    if (v.quote) {
      review.append(node('h3',api.work[v.quote.option.work].label));
      optionDetails(review,v.quote.option);
      if (v.quote.fee_minor_units === null) review.append(node('p','Иқтисоди бозӣ пайваст нест. Нарх муайян нашудааст; ин маънои ройгон буданро надорад.'));
      if (v.stage === 'quote') review.append(node('p','Танҳо пеш аз дақиқаи ' + v.quote.expiresAt + ' эътибор дорад.'));
      if (v.stage === 'candidate' && v.quote.option.work === 'brakeOil') {
        const g = api.golden;
        review.append(node('p','Дар санҷиши J3: версияи устохона ' + g.revisionBefore + ' → ' + g.candidateRevision +
          ' (натиҷаи пешниҳодӣ). Сӯзишворӣ бетағйир: ' + g.fuelMlBefore + ' мл.'));
      }
    }
    if (v.inspect) actions.append(button('Дидани натиҷаи ташхис','inspect'));
    if (v.stage === 'quote' && v.quote) actions.append(button('Тасдиқи интихоб дар намуна','confirm'));
    if (v.refresh) actions.append(button('Нав кардани пешниҳоди ҳамин хизмат','refresh'));
    if (v.stage !== 'summary') actions.append(button(v.stage === 'quote' ? 'Бозгашт ба ташхис' : 'Ба вазъи устохона','back'));
    if (focus) el('heading').focus();
  }
  const selector = el('scenario'), editor = el('proposal');
  for (const [id,label] of Object.entries(api.fixtures)) {
    const option = node('option',label);
    option.value = id;
    selector.append(option);
  }
  const edited = node('option','JSON-и намунавии воридшуда');
  edited.value = 'custom'; edited.disabled = true; selector.append(edited);
  function load(id) {
    editor.value = api.rawFixture(id);
    state = api.start(editor.value);
    selector.value = id;
  }
  selector.addEventListener('change', () => {
    if (!Object.hasOwn(api.fixtures,selector.value)) return;
    load(selector.value);
    render(false);
  });
  el('advance').addEventListener('click', () => {
    state = api.transition(state,'advance');
    render(true);
  });
  el('validate').addEventListener('click', () => {
    state = api.start(editor.value);
    selector.value = 'custom';
    render(true);
  });
  load('ready'); render(false);
})(globalThis.oromWorkshopPreview,document);
