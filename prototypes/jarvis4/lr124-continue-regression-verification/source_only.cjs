'use strict';

// Test-room join: informational receipts, mock read-only gates, then a local
// visual witness. There is deliberately no parser, I/O, restore, or writer.
const HELD = 'native_continue_held';
const PREVIEW = 'mock_preview_only';

function publishedHolds(pose, desktop, peer) {
  return pose?.format === 'orom.lr116.continue-pose-signed-zero-source-review/3'
    && pose.native_approval === false && pose.activation === false
    && pose.runtime_tested === false && pose.game_writes === false
    && pose.live_world_or_profile_read === false
    && pose.signed_zero?.all_native_approval_false === true
    && desktop?.desktop_continue_terminal_hold === true
    && desktop?.managed_writer_admitted === false
    && desktop?.engine_executed === false
    && peer?.native === false && peer?.real_save_profile_access === false;
}

const POSITIVE_FIXTURE_GATES = Object.freeze([
  'mockAdmission', 'exactMenuAck', 'drained', 'externalGuardLive', 'writerHeld'
]);

function localDisposition(loadingFrame, currentFrame, gates, edge, original) {
  // A painted 'playing' state is not a boot receipt. The positive control is
  // the exact current second loading frame of the ready *fixture* only.
  if (loadingFrame !== currentFrame || currentFrame?.id !== 'ready'
      || currentFrame.phase !== 'loading' || currentFrame.stage !== 1) return HELD;
  if (!POSITIVE_FIXTURE_GATES.every(k => gates?.[k] === true)) return HELD;
  for (const k of ['attempt', 'originEpoch', 'serial', 'contact']) {
    if (!Number.isSafeInteger(edge?.[k]) || edge[k] < 0 || edge[k] !== original?.[k]) return HELD;
  }
  if (original.kind !== 'down' || edge.kind !== 'tap' || original.serial === 0
      || original.attempt !== gates.attempt || original.originEpoch !== gates.originEpoch) return HELD;
  return PREVIEW;
}

function evaluate({pose, desktop, peer, loadingFrame, currentFrame, gates, edge, original}) {
  return Object.freeze({
    disposition: publishedHolds(pose, desktop, peer)
      ? localDisposition(loadingFrame, currentFrame, gates, edge, original) : HELD,
    nativeContinue: false,
    forwarded: false,
    performed: false,
    writes: 0
  });
}

module.exports = Object.freeze({HELD, PREVIEW, publishedHolds, evaluate, POSITIVE_FIXTURE_GATES});
