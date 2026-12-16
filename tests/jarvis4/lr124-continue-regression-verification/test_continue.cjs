'use strict';

const assert = require('node:assert/strict');
const {readFileSync} = require('node:fs');
const {join, resolve} = require('node:path');
const oracle = require('../../../prototypes/jarvis4/lr124-continue-regression-verification/source_only.cjs');

const input = resolve(process.argv[2]);
const json = name => JSON.parse(readFileSync(join(input, name), 'utf8'));
const sources = {pose: json('pose.json'), desktop: json('desktop.json'), peer: json('desktop-peer.json')};
const ux = require(join(input, 'recovery.js'));
const {HELD, PREVIEW, POSITIVE_FIXTURE_GATES} = oracle;
let checks = 0;

function check(assertion, label) {
  checks++;
  assert.ok(assertion, label);
}
const boot = ux.choose('ready');
const stage0 = ux.transition(boot, 'continue');
const stage1 = ux.transition(stage0, 'next');
const gates = {attempt: 12, originEpoch: 3, ...Object.fromEntries(POSITIVE_FIXTURE_GATES.map(k => [k, true]))};
const original = {kind: 'down', attempt: 12, originEpoch: 3, serial: 5, contact: 7};
const edge = {...original, kind: 'tap'};
const base = {...sources, loadingFrame: stage1, currentFrame: stage1, gates, original, edge};

function result(patch, asked, label) {
  const actual = oracle.evaluate({...base, ...patch});
  check(actual.disposition === asked && actual.nativeContinue === false && actual.forwarded === false
      && actual.performed === false && actual.writes === 0, label);
}

check(oracle.publishedHolds(...Object.values(sources)), 'exact source packets all deny native authorization');
check(sources.peer.physical?.physical_replayed === true && sources.peer.native === false,
  'physical source replay is not a native run');
check(sources.desktop.desktop_new_source_path === true && sources.desktop.desktop_continue_terminal_hold === true,
  'New-source permission does not lift Continue');
const schema = readFileSync(join(input, 'edge-schema.md'), 'utf8');
check(schema.includes('origin_epoch') && schema.includes('not reconstructed'), 'read exact original-edge schema');
const fits = Object.values(sources.pose.independent_controls.dry_source_fit_only);
check(fits.length === 5 && fits.every(r => r.disposition === 'source_fit_only_native_hold'), 'published dry data remains hold-only');
const signed = sources.pose.signed_zero;
check(signed.v3_zero_word_checks === 180 && signed.v3_zero_word_mismatches === 0
  && signed.all_native_approval_false === true, 'signed-zero proof is source scope only');
check(signed.word_cases.length === 18 && signed.word_cases.filter(r => r.expected_word === 2147483648).length === 1,
  'positive and negative binary32 words remain distinct in supplied evidence');
result({}, PREVIEW, 'fresh typed mock positive control, zero action');
for (const entry of fits) {
  result({gates: {...gates, mockAdmission: entry.disposition}}, HELD, 'dry fit cannot stand in for boolean mock admission');
}
for (const control of Object.values(signed.additional_held_controls)) {
  result({gates: {...gates, mockAdmission: control}}, HELD, 'published lexical refusal cannot grant admission');
}
for (const row of signed.word_cases) {
  for (const token of signed.all_v3_spellings) {
    // Keep text as text: the UX boundary is not a checkpoint decoder and never
    // interprets the floating sign or learns authority from a fitter verdict.
    const disposition = row.v3_fit_only_tokens.includes(token)
      ? 'source_fit_only_native_hold' : 'keep_existing_world_hold';
    result({gates: {...gates, mockAdmission: {token, disposition}}}, HELD, 'never promote an observed source projection');
  }
}
for (const [section, field, value] of [
  ['pose', 'native_approval', true], ['pose', 'activation', true], ['pose', 'runtime_tested', true],
  ['pose', 'game_writes', true], ['pose', 'live_world_or_profile_read', true],
  ['desktop', 'desktop_continue_terminal_hold', false], ['desktop', 'managed_writer_admitted', true],
  ['desktop', 'engine_executed', true], ['peer', 'native', true], ['peer', 'real_save_profile_access', true],
]) {
  result({[section]: {...sources[section], [field]: value}}, HELD, 'disagreement on immutable source evidence');
}
const combinations = 1 << POSITIVE_FIXTURE_GATES.length;
for (let mask = 0; mask < combinations; mask++) {
  const bits = Object.fromEntries(POSITIVE_FIXTURE_GATES.map((k, i) => [k, (mask & (1 << i)) !== 0]));
  result({gates: {...gates, ...bits}}, mask === combinations - 1 ? PREVIEW : HELD, 'every separate mock gate is required');
}
for (const key of POSITIVE_FIXTURE_GATES) {
  for (const wrong of [null, 'true', 1, {}]) {
    result({gates: {...gates, [key]: wrong}}, HELD, 'truthy receipt field does not stand in for typed gate');
  }
}
for (const key of ['attempt', 'originEpoch', 'serial', 'contact']) {
  result({edge: {...edge, [key]: edge[key] + 1}}, HELD, 'late or reused typed input cannot inherit new ownership');
  result({original: {...original, [key]: String(original[key])}}, HELD, 'origin descriptor must be typed');
}
result({original: null}, HELD, 'no independent original stamp');
result({edge: {kind: 'tap', count: 1}}, HELD, 'batch count is not original touch');
result({edge: {...edge, kind: 'confirm'}}, HELD, 'a routed tap is not critical confirmation');
result({gates: {...gates, originEpoch: 4}}, HELD, 'admission after focus/layout invalidation does not carry old origin');
result({gates: {...gates, attempt: 13}}, HELD, 'new boot attempt does not carry previous origin');

const cancelled = ux.transition(stage1, 'cancel');
check(cancelled.phase === 'menu' && ux.screen(cancelled).actions.some(a => a.id === 'continue'), 'cancel returns to original fixture menu');
result({currentFrame: cancelled}, HELD, 'old loading edge cannot recommit after cancellation');
const retry0 = ux.transition(cancelled, 'continue');
const retry1 = ux.transition(retry0, 'next');
result({currentFrame: retry1}, HELD, 'identical second loading frame is a distinct attempt');
const simulatedPlaying = ux.transition(stage1, 'next');
check(simulatedPlaying.phase === 'playing', 'published fixture paints a synthetic success');
result({loadingFrame: simulatedPlaying, currentFrame: simulatedPlaying}, HELD, 'rendered playing is not native receipt');
let timeout = ux.choose('timeout');
for (const action of ['continue', 'next', 'next']) timeout = ux.transition(timeout, action);
check(timeout.phase === 'error' && ux.screen(timeout).actions.some(a => a.id === 'retry'), 'prior timeout offers manual retry');
const abortedRetry = ux.transition(ux.transition(timeout, 'retry'), 'cancel');
check(abortedRetry.phase === 'menu' && abortedRetry.fault === 'timeout' && !abortedRetry.saved, 'cancelled retry preserves prior state and fault');
result({loadingFrame: abortedRetry, currentFrame: abortedRetry}, HELD, 'cancelled retry cannot promote Continue');
const backup = ux.choose('backup');
check(ux.transition(backup, 'continue') === backup && ux.screen(backup).actions.some(a => a.id === 'inspect'), 'older backup still explicitly inspected');
const inspected = ux.transition(backup, 'inspect');
check(ux.transition(inspected, 'cancel').kind === 'backup', 'cancel inspection does not silently replace source');
for (const name of ['empty', 'unsupported', 'interrupted', 'damaged', 'guest', 'backup']) {
  const view = ux.choose(name);
  result({loadingFrame: view, currentFrame: view}, HELD, 'source still held across UX scenario');
}
console.log('LR124_CONTINUE_PORTABLE_PASS checks=' + checks);
