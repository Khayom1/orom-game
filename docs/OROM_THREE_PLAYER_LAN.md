# OROM 0.5.5: three-player local Wi-Fi

The existing **Бо дӯст бозӣ кардан** menu supports one host and up to two guests on the same Wi‑Fi or hotspot. The host can start before either connects. A fourth player is denied. Each member has a different safe outdoor spawn and their own gray Opel Astra. The three parked cars were checked against the actual terrain/collision layout, with a nearest pair of centers 4.80 m apart.

Each driver controls only their own car. Friends may use different passenger seats of a stopped car at once; the actual driver and occupants see one another move as the car moves. Guests have distinct rejoin identities and state. When a saved location conflicts with the currently live world, use safe outward recovery rather than overlapping another player. Closing the host's room still ends the session.

With three present, spatial voice can send one microphone stream to each consenting nearby player and mix the two friends independently by position. A remote friend's mute/permission change neither turns off one's own microphone nor hides the other source. Private handset calling still works when only two are in the room; the phone explicitly describes its limitation when three are present. No audio is stored.

This is local Wi‑Fi code, not public room-code Internet play. LAN protocol 10 requires 0.5.5 on every device. On the game payload sealed into the signed Android APK, the native Linux tests passed 54/54 gameplay checks and 64/64 three-person spatial voice checks in separate Godot instances including a fourth-client admission check. Separate parking geometry QA passed 22/22. Physical Android phones were not used for these tests.
