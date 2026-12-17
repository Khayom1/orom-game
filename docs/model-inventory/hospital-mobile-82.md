# Chashmasor hospital: art review 82/100

Approved only for the hospital over the playable town, school and grocery parent.
Independent rubric: form 17, materials 16, functional detail 17, local identity 17,
in-engine finish 15. This is an art review, not a hardware benchmark.

- Close model: 2,090,927 bytes; distant shell: 99,918 bytes. The pair replaces
  2,824,420 bytes with 2,190,845 (22.43% smaller).
- Close model: 15 to 7 authored material surfaces; 28,330 to 33,062 resource
  triangles (+16.70%) for distinct clinical equipment, bedding, wayfinding
  and fitted facade. No claim of faster device frame times or lower RAM.
- Both portable scenes have no imported or external resource dependencies.
  Baked ambient/contact and interior practical detail do not add dynamic lights.
- The review caught three old canopies intersecting hospital rooms. Only those
  three tree coordinates changed. The same 45 trees, all three exact geometry
  LODs, the wind envelope and the neighboring pharmacy clearance were tested:
  270 tree/LOD/room pairs, no intersection. No collider or road changed.
- Native Godot Mobile, 1280×720 Vulkan software adapter, real `Main.tscn`
  and stock movement: 89 checks, 332.93 m across three interiors, zero jumps
  and off-floor ticks. The in-game phone map route to the ramp was traversed.
  No physical Android device, APK or FPS claim.

| Reviewed input | SHA-256 |
|---|---|
| Hospital close scene | `5afaeaf41c818bfad0242114b67d126d8e0f3ac030ef9ff1579ba508be52edcc` |
| Hospital distance scene | `a277f11507b34fbcc1ad8bc8a43ff450f9164bea2fac45ebc1b0bdf3bcc5e8de` |
| Exact reviewed town tree positions | `cd1ef3832cfc11efde0ab53d115acdf8365e16b733ff913883b59026b358b624` |

Bazaar, pharmacy and police reception are unchanged. The reception candidate
that scored 79 was not promoted.
