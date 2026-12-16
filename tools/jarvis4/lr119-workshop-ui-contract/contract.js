/* Proposed J4 workshop UI contract. Every record and result is fictional. */
(function (global) {
  'use strict';

  const schema = 'orom.j4.workshop-preview.v1';
  const source = Object.freeze({availability: 'j2.availability-proposal', inspection: 'j3.inspection-proposal'});
  const component = Object.freeze({tires:'Шинаҳо', brakes:'Тормозҳо', engine:'Муҳаррик', routine:'Санҷиши даврӣ'});
  const work = Object.freeze({
    tire: Object.freeze({component:'tires', label:'Иваз кардани шина', needsPart:true}),
    brake: Object.freeze({component:'brakes', label:'Санҷидани тормозҳо', needsPart:false}),
    routine: Object.freeze({component:'routine', label:'Хидмати пешгирикунанда', needsPart:false}),
    brakeOil: Object.freeze({component:'brakes', also:'engine', label:'Иваз кардани тормозҳо ва равғани муҳаррик', needsPart:true})
  });
  // A presentation extract of the pinned J3 receipt, not calculated or applied here.
  const golden = Object.freeze({laborMinutes:84, startBefore:915, padSets:2, fluidUnits:1,
    oilUnits:1, revisionBefore:17, candidateRevision:18, fuelMlBefore:28703, fuelMlAfter:28703});
  const fixtures = Object.freeze({
    ready:'Устохона омода аст', closed:'Устохона баста аст', noStaff:'Усто дар ҷой нест',
    uncertain:'Ҳузури усто тасдиқ нашудааст', parts:'Қисми эҳтиётӣ нест',
    partsUnknown:'Дастрасии қисми эҳтиётӣ номаълум аст', noParts:'Ҳамаи пешниҳодҳо мунтазири қисм ҳастанд',
    stale:'Маълумоти ташхис кӯҳна аст',
    failure:'Ташхис анҷом наёфт', missing:'Пешниҳоди ташхис дастрас нест',
    wrongVehicle:'Ташхиси мошини дигар', golden:'Намунаи J3: тормоз ва равған'
  });
  const MAX_MINUTE = 1440, QUOTE_LIFE = 15, CLOCK_STEP = 3;
  const has = (obj, key) => Object.hasOwn(obj, key);
  const row = (x, fields) => x !== null && typeof x === 'object' && !Array.isArray(x) &&
    Object.keys(x).length === fields.length && fields.every(k => has(x, k));
  const member = (x, choices) => typeof x === 'string' && choices.includes(x);
  const token = x => typeof x === 'string' && /^demo-[a-z0-9][a-z0-9-]{0,35}$/.test(x);
  const minute = x => Number.isInteger(x) && x >= 0 && x <= MAX_MINUTE;
  const windowValid = x => token(x.snapshot) && minute(x.issuedAt) && minute(x.expiresAt) && x.issuedAt < x.expiresAt;
  const unique = (list, key) => new Set(list.map(x => x[key])).size === list.length;
  function deepFreeze(x) {
    if (x && typeof x === 'object') {
      Object.values(x).forEach(deepFreeze);
      Object.freeze(x);
    }
    return x;
  }
  function availabilityShape(a) {
    return row(a, ['source','workshop','snapshot','issuedAt','expiresAt','scheduled','staff']) &&
      a.source === source.availability && token(a.workshop) && windowValid(a) &&
      member(a.scheduled, ['open','closed','unknown']) &&
      member(a.staff, ['present','absent','unknown']);
  }
  function inspectionShape(i) {
    if (!row(i, ['source','workshop','vehicle','snapshot','issuedAt','expiresAt','outcome','findings','options']) ||
        i.source !== source.inspection || !token(i.workshop) || !token(i.vehicle) || !windowValid(i) ||
        !member(i.outcome, ['complete','failed']) || !Array.isArray(i.findings) || !Array.isArray(i.options) ||
        i.findings.length > 3 || i.options.length > 3) return false;
    if (!i.findings.every(f => row(f, ['component','level']) && typeof f.component === 'string' &&
        has(component, f.component) && member(f.level, ['observed','recommended'])) ||
        !unique(i.findings,'component')) return false;
    if (!i.options.every(o => row(o, ['id','work','parts','estimatedMinutes']) && token(o.id) &&
        typeof o.work === 'string' && has(work,o.work) &&
        i.findings.some(f => f.component === work[o.work].component) &&
        (!work[o.work].also || i.findings.some(f => f.component === work[o.work].also)) &&
        member(o.parts, work[o.work].needsPart ? ['available','unavailable','unknown'] : ['notRequired']) &&
        Number.isInteger(o.estimatedMinutes) && o.estimatedMinutes > 0 && o.estimatedMinutes <= 180 &&
        (o.work !== 'brakeOil' || o.estimatedMinutes === golden.laborMinutes)) ||
        !unique(i.options,'id') || !unique(i.options,'work')) return false;
    return i.outcome !== 'failed' || (!i.findings.length && !i.options.length);
  }
  function decode(raw) {
    if (typeof raw !== 'string' || raw.length > 5000) return null;
    let x;
    try { x = JSON.parse(raw); } catch (_) { return null; }
    if (!row(x, ['schema','fictional','minute','scope','availability','inspection']) ||
        x.schema !== schema || x.fictional !== true || !minute(x.minute) ||
        !row(x.scope,['workshop','vehicle']) || !token(x.scope.workshop) || !token(x.scope.vehicle) ||
        !(x.availability === null || availabilityShape(x.availability)) ||
        !(x.inspection === null || inspectionShape(x.inspection))) return null;
    return deepFreeze(x);
  }
  function rawFixture(id) {
    if (typeof id !== 'string' || !has(fixtures,id)) throw new RangeError('unknown fixture');
    const workshop = 'demo-chashmasor-workshop', vehicle = 'demo-rural-car';
    const a = {source:source.availability, workshop, snapshot:'demo-service-1', issuedAt:8, expiresAt:44,
      scheduled:'open', staff:'present'};
    const i = {source:source.inspection, workshop, vehicle, snapshot:'demo-condition-1', issuedAt:9, expiresAt:40,
      outcome:'complete', findings:[{component:'tires',level:'observed'},{component:'routine',level:'recommended'}],
      options:[{id:'demo-option-tire',work:'tire',parts:'available',estimatedMinutes:30},
        {id:'demo-option-routine',work:'routine',parts:'notRequired',estimatedMinutes:15}]};
    const x = {schema, fictional:true, minute:10, scope:{workshop,vehicle}, availability:a, inspection:i};
    if (id === 'closed') a.scheduled = 'closed';
    if (id === 'noStaff') a.staff = 'absent';
    if (id === 'uncertain') a.staff = 'unknown';
    if (id === 'parts') i.options[0].parts = 'unavailable';
    if (id === 'partsUnknown') i.options[0].parts = 'unknown';
    if (id === 'noParts') { i.options[0].parts = 'unavailable'; i.options.pop(); }
    if (id === 'stale') i.expiresAt = x.minute;
    if (id === 'failure') { i.outcome = 'failed'; i.findings = []; i.options = []; }
    if (id === 'missing') x.inspection = null;
    if (id === 'wrongVehicle') i.vehicle = 'demo-other-car';
    if (id === 'golden') {
      x.minute = 900;
      a.snapshot = 'demo-shared-workshop-rev17'; a.issuedAt = 900; a.expiresAt = 950;
      i.snapshot = 'demo-shared-brake-oil'; i.issuedAt = 900; i.expiresAt = 945;
      i.findings = [{component:'brakes',level:'observed'},{component:'engine',level:'recommended'}];
      i.options = [{id:'demo-brake-oil',work:'brakeOil',parts:'available',estimatedMinutes:golden.laborMinutes}];
    }
    return JSON.stringify(x, null, 2);
  }
  function start(raw) {
    const data = decode(raw);
    return Object.freeze({data, at:data ? data.minute : 0, stage:'summary', quote:null});
  }

  function availabilityStatus(s) {
    if (!s.data) return 'invalid';
    const {availability:a,scope} = s.data;
    if (!a) return 'noAvailability';
    if (a.workshop !== scope.workshop) return 'wrongWorkshop';
    if (s.at < a.issuedAt) return 'availabilityFuture';
    if (s.at >= a.expiresAt) return 'availabilityStale';
    if (a.scheduled === 'unknown') return 'hoursUnknown';
    if (a.scheduled === 'closed') return 'closed';
    if (a.staff === 'unknown') return 'staffUnknown';
    if (a.staff === 'absent') return 'noStaff';
    return 'available';
  }
  const canReview = o => ['available','notRequired'].includes(o.parts);
  function inspectionStatus(s) {
    if (!s.data) return 'invalid';
    const {inspection:i,scope} = s.data;
    if (!i) return 'noInspection';
    if (i.vehicle !== scope.vehicle || i.workshop !== scope.workshop) return 'inspectionMismatch';
    if (s.at < i.issuedAt) return 'inspectionFuture';
    if (s.at >= i.expiresAt) return 'inspectionStale';
    if (i.outcome === 'failed') return 'inspectionFailed';
    if (!i.options.length) return 'noOptions';
    return i.options.some(canReview) ? 'ready' : 'partsHold';
  }
  function view(s) {
    const availability = availabilityStatus(s);
    const inspection = inspectionStatus(s);
    const canQuote = availability === 'available' && inspection === 'ready';
    const options = s.stage === 'inspection' && ['ready','partsHold'].includes(inspection)
      ? s.data.inspection.options : [];
    const findings = s.stage === 'inspection' && ['ready','partsHold','noOptions'].includes(inspection)
      ? s.data.inspection.findings : [];
    const gate = availability !== 'available' ? availability : inspection;
    const quoteStatus = s.stage === 'quote' && canQuote && s.at >= s.quote.expiresAt ? 'quoteStale' : gate;
    return {
      stage:s.stage,
      status:s.stage === 'summary' ? availability : s.stage === 'quote' ? quoteStatus : inspection,
      availability, canQuote, findings, options,
      refresh:s.stage === 'quote' && quoteStatus === 'quoteStale',
      quote:s.stage === 'candidate' || (s.stage === 'quote' && quoteStatus === 'ready')
        ? s.quote : null,
      inspect:s.stage === 'summary' && !!s.data,
      advance:!!s.data && s.stage !== 'candidate' && s.at < MAX_MINUTE
    };
  }
  function transition(s, action, id) {
    const screen = view(s);
    const update = patch => Object.freeze({...s, ...patch});
    const makeQuote = option => {
      const {availability:a, inspection:i,scope} = s.data;
      const quote = deepFreeze({option, vehicle:scope.vehicle, workshop:scope.workshop,
        availabilitySnapshot:a.snapshot, inspectionSnapshot:i.snapshot, issuedAt:s.at,
        expiresAt:Math.min(a.expiresAt, i.expiresAt, s.at + QUOTE_LIFE), fee_minor_units:null});
      return update({stage:'quote',quote});
    };
    switch (action) {
      case 'advance':
        return screen.advance ? update({at:Math.min(MAX_MINUTE, s.at + CLOCK_STEP)}) : s;
      case 'inspect':
        return screen.inspect ? update({stage:'inspection'}) : s;
      case 'back':
        if (s.stage === 'inspection' || s.stage === 'candidate') return update({stage:'summary',quote:null});
        if (s.stage === 'quote') return update({stage:'inspection',quote:null});
        return s;
      case 'review': {
        const option = screen.options.find(o => o.id === id && canReview(o));
        return screen.canQuote && option ? makeQuote(option) : s;
      }
      case 'refresh':
        return screen.refresh ? makeQuote(s.quote.option) : s;
      case 'confirm':
        // No repair, reservation, funds, persisted data or call. No quote is read from input.
        return s.stage === 'quote' && screen.status === 'ready' && screen.quote
          ? update({stage:'candidate'}) : s;
      default: return s;
    }
  }

  const api = Object.freeze({component,work,golden,fixtures,rawFixture,start,view,transition,canReview});
  if (typeof module === 'object' && module.exports) module.exports = api;
  else global.oromWorkshopPreview = api;
})(globalThis);
