# OROM bounded room signaling
This Worker is disabled by default: no routes/preview, no automatic deploy,
no media relay, no raw request, SDP, or ICE logging. Enable only on verified
**Workers Free**, with a reviewed WSS hostname and a separate dedicated
project. Do not use any Paid plan or TURN service as a fallback.

- `ENABLE_SIGNALING = "0"`: closed by default.
- `MAX_GUESTS = "1"`: one guest by default. `"2"` permits two after combined
  verification; all other values fail back to one. No more than two.
- The Workers router validates the private OR2 code and maps it by SHA-256 to
  a SQLite Durable Object. The game host generates the 128-bit code. The
  Worker stores no raw invite in hibernated attachments; the host confirms
  the room hash, and a still-living host is required before guest admission.
- WSS uses `/v1/room`, `X-OROM-Room` and `X-OROM-Role`. The first native
  message is `create` or `join`. Room wire slots are 1=host and 2/3=guests;
  each reservation has a separate random 96-bit route generation. Only
  SDP/ICE to or from host is permitted. A guest cannot spoof another guest
  or negotiate directly with them. Late packets and targeted disconnects
  for a former reservation cannot affect the next occupant. The current
  OROM gameplay checkpoint/ticket separately controls stable avatar/car
  assignment. Payload and admission rate limits and session expiry are
  independent of the direct RTC gameplay byte rate.
- Unit suites: `node --test worker.test.mjs`.
- Local runtime only: run Wrangler with `dev --local --ip 127.0.0.1 --port
  27896 --var ENABLE_SIGNALING:1 --var MAX_GUESTS:2` in a disposable
  environment, then `python3 smoke-local.py ws://127.0.0.1:27896/v1/room 2`.
  Verify one-guest defaults separately with fixture capacity 1. No deploy
  occurs in local Wrangler mode.

The Android app should use a build-time approved endpoint:
`orom/private_rooms/signaling_endpoint=wss://<approved>/v1/room`; free
Cloudflare STUN is separately opt-in via `orom/private_rooms/enable_free_stun`.
The endpoint and STUN remain off in unconfigured builds. No WSS gameplay or
always-available cross-carrier guarantee; strict NAT can prevent direct
connection, with no paid relay fallback.

Native client dependency: run `python3 tools/prepare_orom_webrtc_native.py` from the repository root. Build config is disabled by default. After an approved endpoint actually exists, set `orom/private_rooms/signaling_endpoint` to its validated WSS URL ending in `/v1/room`, and opt into the verified free STUN endpoint with `orom/private_rooms/enable_free_stun=true` if appropriate. No test certificate or key belongs in the build. Test the app across actual independent connections before calling this Internet-ready.
