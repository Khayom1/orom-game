# Regional taxi shift closure

The existing shared game clock admits new regional taxi journeys between
05:40 and 19:10 inclusive. At a cold start outside that window, the service
does not reconstruct moving vehicles or reserve named resident drivers.
The title readiness fence treats this off-duty state as intentional.

An active service does not strand an awaiting passenger, a market visitor,
or a player occupant at closing. It retains the current journey and does
not release a nearby or observed chassis. Once no passengers or pending
door/return journeys remain and the fleet is outside observation range,
the controller releases its own driver leases and clears its simulated
units. The next operating window reconstructs the same ten identities.
A driver without a lease cannot dispatch, move virtually or board riders.

This is logical off-duty parking, not a modeled physical depot or an
exact driver home-parking itinerary. If the player remains near a cab,
the controller deliberately favors continuity rather than popping it out
of view. Local taxi services are separate and unchanged.

The deterministic calendar regression covers closed/open boundaries,
cold start, dawn restart, pending returns, near-observer closure refusal
and foreign driver leases. Physical Android performance and the complete
night depot experience require separate validation.

Native regression (Godot 4.8 headless, licensed pinned character inputs
regenerated locally) runs the active daytime window, then the evening
return and next dawn using the real world and controller. On the tested
Yozgand start: 13/13 checks, including no duplicate rank or passengers,
native departures in both directions, actual evening closure after the
return, and reopening at dawn. The existing Sprinter roundtrip passed
13/13; no pupil was lost or late. The desktop WebRTC extension was not
available and multiplayer was not certified by these Solo tests.
