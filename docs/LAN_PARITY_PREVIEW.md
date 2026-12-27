# LAN / Solo parity preview

This branch is a separately installed VEYLROAD Android development preview. The base is `1b768517313303f406d473e6399b7dbd9ed7afe5` (Code38 overnight review); the original Code36 release and main branch are not changed. The room protocol is v13: every friend must install this same build before creating or joining a room. An older client receives an explicit incompatible-version message.

## Changes under native regression

- All three assigned player slots have the same eleven vehicle models exposed by the real handset ordering app. A safe order replaces that player's previous room vehicle instead of creating duplicates. An occupied vehicle cannot be replaced. The exact model and delivery generation are transmitted with the owner snapshot; other participants render a frozen replica and never drive it. Guest reconnect restores its selected model from the matching room receipt, independently of Solo save data.
- The owner's tires use the authored district surface resolver. The optional handbrake is available in Solo and LAN. An owner may use another unoccupied, physically clear door when the original exit is obstructed; a guest passenger retains reservation constraints.
- Peers present remote driver grip, wheel angle, handset/torch poses and crouch using bounded presentation state. Existing front/rear lamp states are preserved. Corrected the playable Opel driver’s original headrest intersection without removing the original seat or changing NPC profiles. Native source geometry had 57.5–59.3 mm headrest and 43.5–43.7 mm roof clearance in three tested steering poses, zero lower-body crossings of the steering rim or instrument cluster.
- LAN shares native world support, curb and water behavior, school cohorts, and scheduled named workplace personnel. The host owns the existing canonical ten household taxis and one school Sprinter (six eligible pupils); guests observe their bounded, streamed state rather than starting duplicate service economies. The host also publishes up to five actual nearby walking/waiting registered passenger figures; their identifiers are deduplicated against seats. Near car replicas have a matching passive hull with a bounded obstruction check that does not push the local player.

- Five native residential openings (three entries, one casement, one kitchen slider) share host-authoritative mesh/collider state, occupant checks, and reconnect state.

## Verification and scope

The branch workflow builds a separate ARM64 package with the pinned official Godot 4.6.3 engine, verifies its resource closure, signatures and provider isolation, and runs independent native room clients. These tests are not measurements of physical phones. The room-code path is exercised against an isolated loopback WSS worker, with no public service deployment. Neither 4K/60 FPS nor physical handset visuals or carrier connectivity is certified by this preview.

Guest-side player hiring/fare handling for public taxis and complete remote dashboard fuel/range state are not yet implemented. The full Solo household economy and all shop-opening/dynamic scenery actions are not yet replicated. Some Solo-only world interactions and state changes still require shared authority; no claim is made that every Solo feature is synchronized. The preview does not touch an existing Android package's local saves.
