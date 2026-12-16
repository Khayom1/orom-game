# LR‑102 / LR‑095 · Offline contextual Tajik dialogue v2

Separate, optional v2 candidate; the original v1 review files are unchanged. Against [OROM PR #90, exact head
b4b69a39](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1).
This is **Tajik subtitle selection, turn state and a native handoff**,
not a new NPC voice bank, a game integration, or an APK. The GDScript
port passes a standalone gdtoolkit 4.5.0 syntax parse, **not Godot
semantic analysis or execution**. Do not switch live routes until current owners reconcile private
work and the native acceptance gates pass.

## What changes, and why

The old selector can fall back to an unrelated `quiet` topic. The rural
interaction uses a rain caption whenever `needs_shelter()` is true, even
when rain is not why people took shelter. Family routines can say generic
quiet lines instead of answering each other. Multiple scene senders can
also call the same speech player, whose current method stops the old clip.

The candidate uses 58 Tajik subtitle rules (55 newly written and three
exact legacy captions) and **24 real source actor
identities**: six lake guests, six original villagers, six in Боғистон
and six in Чашмасор. It distinguishes actual rain, light rain, fog, wind,
forecast, time, place, occupation, current activity, mood, nearby household
or player, and known encounters. Actual presence and line-of-sight must be
reported by the host; it never infers a place or family from an NPC name.
Unknown, asleep, fleeing, busy, stale and out-of-range requests stay silent.

* **Choice and delivery are separate.** `propose` offers a short-lived
  ticket. The host checks presence and caption availability again, then
  `commit` returns the sole deliverable. A declined, expired, altered or
  wrong-authority offer does not count as a delivered line.
* **Two coherent turn flows.** Household question → answer requires the
  reciprocal authored household, reversed participants and the exact
  opening ticket, after the original caption and before expiry. An
  explicit player decision can answer a shelter offer; no reply plays
  just because time passes. Changes in the situation can cancel the reply.
* **One channel, explicit priority.** An active caption blocks competing
  chatter. A fresh, typed host incident may interrupt only the same audience.
  Other audiences never receive or consume that audience's token.
  Unload, sight/distance loss, pause or scene change cancels the relevant
  ticket through an exact-audience request.
  Anti-repeat uses recent meanings, not only identical text IDs. Ambient
  opener cooldown is 20 seconds; no engine timer causes new conversations.
* **Predictable bounds.** At most 96 remembered actor/listener scopes, 8
  recent rules per scope, 32 fresh incidents, one pending offer, one
  active caption and one question. Speaker IDs and rules are fixed;
  no microphone, LLM, raw player chat, sockets, TTS or hosted dependency.

[Source readback](source-evidence.json) verifies 12 Git/source bytes and
the baseline cast. Three proven exact legacy caption IDs map to six
existing high/low manifest rows. The original 121 clips are synthetic
examples from two registers, not proof of natural or distinct voices
for 24 people. Their source metadata declares CC BY‑NC; no new right,
performance, audio quality or speech reuse is asserted. The candidate
returns **`voice_available=false` and an empty path on every line**.
Old clip identifiers are provenance only. No third-party voice was
cloned, generated, loaded, played or distributed here.

## v2 peer corrections

* A p1 request never cancels or claims a p0 subtitle or offer. Commit and
  cancel check the original audience; a denied cross-audience commit leaves
  the proper audience’s offer intact. A successful replacement carries both
  the exact previous token and the same `replace_audience`.
* A same-instance restore rejects backward time and any live offer/caption.
  Its short-lived incident/ambient and per-pair gates are not reset by
  supplying an empty or old sidecar. Fresh-instance restore stays supported.

## Integration contract

`dialogue_context_native.gd` contains the native-source policy port;
`dialogue_host_bridge.gd` supplies the opt-in adapter and existing
`text / speaker / duration / voice_path / voice_available` shape.
Only a local trusted owner-host invokes this bridge. A remote peer can
request a permitted interaction, never supply native facts, actor
identity, a private audience ID, text, audio path, priority, timestamps
or state restoration. Keep existing peer ownership and isolation rules.
Show a successful returned caption only to its authorized audience; an
ambient event additionally requires the authorized listener to be close
and clear. A canceled token may stop only its own caption/channel slot.

Use one shared arbitration instance per appropriate listening scope,
not one per NPC. At the existing sites:

* Use `LivingWorld.interact`, `VillageResidents.interact` and
  `RuralResidents.interact` only after their host-side reachability,
  ownership, line-of-sight and state checks. Ordinary `talk/interact`,
  `greet` and `help/reassure` have explicit mappings; don't automatically
  fire new family or weather topics from an arbitrary click.
* Obtain time and weather from the current host climate snapshot,
  `actor_id` and the existing authored lists for identities, current
  `daily_activity` or shore state for activity, and current host-verified
  location/occlusion/admissible listener. Never copy a forecast into the
  rain measurement. Supplying an unverified fact to obtain a line fails
  the handoff, even if an individual caption sounds plausible.
* Keep the current life/world/native subtitle HUD, soundscape buses and
  mix protections. Use the existing subtitle entry point when ready.
  Do not call `voice_requested` or drive lip-sync using subtitle duration.
  Do not let the previous emitter speak the same event as well.
* The optional bounded memory sidecar is serialized/imported only by an
  explicitly wired host. No new disk save is written here. Current
  `world_save.gd` schema version 2 and its `guests` and
  `households.dialogue` remain unchanged. Existing encounter dictionaries
  can seed the default local audience; no active dialogue, expired turn,
  physical coordinates or external profile identifiers survive export.
  Same-instance restore cannot move the monotonic clock backward or replace
  a live offer/caption. Retire it explicitly first. Live incident, ambient,
  pair and semantic repeat guards persist across an accepted restore.
  A fresh instance may restore at its own starting monotonic timestamp.

**Host fact frame**: `intent, actor, to, audience, site, place, minute,
rain, wind, fog, approaching, mood, activity, actor_state, to_state,
distance_mm, audience_mm, same_space, line_clear, observer_clear,
shelter_open, hazard, event_id, event_age_ms, turn`. Time is monotonic
integer milliseconds supplied separately; clock-of-day is minute 0–1439;
weather intensity integers are 0–1000; distances are host-measured
millimetres. `to` is `player` for explicit interaction and a verified
reciprocal family member for ambient turns. The audience is a host
session slot `p0` through `p3`, not a real person's identifier.
`event_id/event_age_ms/hazard` are meaningful only for fresh typed
warnings; turn tickets are meaningful only for exact follow-ups.
Leave optional paths uncalled if the necessary scene observations can't
be obtained. Do not substitute generic chatter as an error handler.

## Replay and remaining gates

From this folder, Python 3.10+ standard library:

```sh
python3 -I -B audit_baseline.py --baseline /path/to/exact/b4b69a39-checkout
python3 -I -B test_contextual_dialogue.py
python3 -I -B generate_native_trace.py > /tmp/dialogue-native-trace.json
cmp /tmp/dialogue-native-trace.json native-trace.json
```

The offline suite has 45 cases; the checked-in fixture contains 46 exact
input/result operations. The [source parser receipt](source-parser-receipt.json)
covers the policy, bridge and future native fixture syntax only.
When the exclusive native test slot and owner approval are available,
run `check_native_contract.gd` as a headless SceneTree with user
arguments `<dialogue_context_native.gd> <corpus.tg.json> <native-trace.json>`.
It must reproduce the reference. Then test actual talks, interrupt the
right caption on movement/unload, test missing lines and saved state,
verify audience isolation, validate quiet indoor/noisy outdoor behavior
and regression in the original phone/environment/bus routes. Roll back
by not enabling this candidate, keeping the last separately approved
dialogue and saves. Do not treat older audio quality as approved by this.

No native runtime, hearing/listening study, natural Tajik performance,
animal or vehicle sweep, ambient audio, mixing, handset or release gate
is completed. Age/sex-appropriate authored performances, rights and
listening evidence are outstanding and cannot be inferred from captions.

### References used

* [Rockstar's official GTA VI materials](https://www.rockstargames.com/VI)
  show characters, places and audio presentation; they do not establish a
  public dialogue engine or authoring algorithm. No Rockstar audio,
  scripts, code or behavior descriptions are imported.
* [Elan Ruskin's authored GDC presentation on contextual dialogue](https://gdcvault.com/play/1015317/AI-driven-Dynamic-Dialog-through)
  supports finite rule criteria and bounded context as a documented
  design reference. This implementation uses OROM-specific authored
  facts and captions rather than another game's rule set.
* [Godot 4.5 AudioStreamPlayer3D](https://docs.godotengine.org/en/4.5/classes/class_audiostreamplayer3d.html)
  and [AudioStream](https://docs.godotengine.org/en/4.5/classes/class_audiostream.html)
  inform the future existing-channel handoff and why a subtitle reading
  duration is not substitute evidence for audio length or playback.
