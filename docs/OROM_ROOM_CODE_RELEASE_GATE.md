# Room-code internet play: release gates

## Player flow

1. Both players open the same signed OROM build. No VPN app, account in OROM, or port forwarding.
2. The host chooses **Бо дӯст аз интернет → Сохтани ҳуҷра**, copies one invite code, and can start playing immediately. Friends choose **Ворид шудан** and paste it.
3. Keep **Wi‑Fi / Хотспот** as a separate, fully offline choice. Do not silently send LAN games through internet signaling.

## Transport and cost

- Start with native ARM64 WebRTC data channels (DTLS), a small TLS WebSocket **signaling** endpoint, and direct ICE peers. Signaling exchanges offers, answers and candidates; it never forwards or stores voice or game state. The existing scene authority, PCM permissions and privacy gates still apply.
- A production build may use the official free STUN service only after approving the endpoint plan and setting an allowlist. The local prototype deliberately has no public STUN, TURN, or deployable production socket URL.
- Preferred signaling host: a dedicated **Workers Free** deployment and SQLite-backed Durable Objects with one hibernating room object per room. No Workers Paid plan, payment upgrade, or paid TURN authorization. Before deployment, verify the selected Cloudflare account is actually Free and configure a release kill switch and bounded room admission. Cloudflare Free limits are account-level; failure must be explicit rather than silently upgrading anything.
- Some mobile carriers have strict NAT or block UDP. STUN alone cannot guarantee a route. A separately approved, capped WebSocket relay could rescue game state for a small number of rooms but would use TCP and must not be called a low-latency voice solution until measured. Do not enable commercial TURN automatically, and do not promise free unlimited online play.
- No signing keys, provider credentials, raw invite codes, player addresses, SDP or audio in telemetry. Host/guest admission tokens are distinct, random, short-lived, and scoped to the room. Enforce room membership, slot limits, per-IP creation and per-connection message budgets, bounded input and expiration, with no cross-room forwarding. Do not send these tokens as URL query parameters.

## Exit criteria

- Prove actual app UI: start with no guest, paste a valid code, reject invalid/expired code before gameplay or mic capture, join ongoing game, walk/drive, hear both call and nearby voice, release mic on leave, restore guest state, revoke code on room close. For 3-player release, exercise these for both guests and validate seat/control authority independently.
- Prove two Android phones on different internet connections (Wi‑Fi versus mobile data), then exercise strict NAT / blocked UDP. Linux loopback, a synthetic isolated interface or a signed APK alone are not evidence of remote Android play.
- Validate final release package, ARM64 native extension integrity and 16 KiB load alignment, update signatures, Android permission flows, budgets/fail-closed behavior, and original offline LAN. Keep internet disabled in a public install until these gates are satisfied.

Official references: [Godot native WebRTC](https://docs.godotengine.org/en/4.6/tutorials/networking/webrtc.html), [official Godot native extension](https://github.com/godotengine/webrtc-native/releases), [Cloudflare Durable Objects pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/), [Workers limits](https://developers.cloudflare.com/workers/platform/limits/), [Cloudflare STUN/TURN FAQ](https://developers.cloudflare.com/realtime/turn/faq/), [Cloudflare realtime pricing](https://developers.cloudflare.com/realtime/sfu/platform/pricing/).
