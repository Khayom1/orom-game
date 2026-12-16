# Rural seat contact and release

Original procedural material Foley authored for OROM. The source is
[`game/rural_seat_foley.gd`](../../game/rural_seat_foley.gd). It creates two
short mono 16-bit PCM waveforms from seeded noise, filters and damped resonators
locally on first use. No external audio, recordings, voices, speech models or
network services are used. The generated audio is dedicated to the public
domain under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
This dedication does not change the license of any existing assets or code.

On a real grounded seated/standing edge at a registered non-bed seat, the
mixer may sound the load or release from the resident’s location. Distant,
duplicate, streamed-in and remote replica poses do not fabricate events. The
cue follows Effects gain/mute, the finite mixer pool and the existing occlusion
smoothing; there is no per-resident audio node or idle sound loop.
