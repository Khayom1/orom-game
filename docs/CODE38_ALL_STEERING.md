# All eleven orderable steering wheels

Two additional cabins complete physical steering-wheel control across the
eleven orderable models. The same calibrated steering telemetry already
verified in nine cabins now drives both additional pivots.

## BMW M5 CS: original steering geometry

The original owner-supplied credited F90 source contains 7,337 wheel
triangles (rim, spokes, horn, emblem, buttons and rotating paddle assembly).
The five material index tails and their disjoint vertex tails are sliced
at the original source accessors. The three original binary files remain
byte-identical; a new 44,024-byte index buffer uses compact rebased indices.
No extra vertex data or substitute geometry is inserted. The glTF importer
regenerates independent native LODs and shadows. Original and final mesh
triangle totals match, original 59 generated LOD levels become 64 across
the two assemblies, unaffected material LOD counts remain unchanged.
The independent review sampled 73 pivot angles: no outer-rim or stalk
intersection, with an existing hidden rear hub/column coupling overlap
retained. It is not a universal zero-intersection claim.

Godot 4.8 headless: 13/13 native source/chassis/LOD checks, and 32/32
actual title→phone order→entry/drive/exit checks with BMW in the game world.

## VAZ 2107: original new steering assembly

The supplied near cabin had no usable steering geometry at the measured
driver grip. A new small VAZ-style original wheel was authored in Blender
with rounded molded spokes, black grip and horn pad. It is not a claimed
factory-exact part or an extraction of a missing original mesh. Its compact
GLB is 128 KiB and loads only with the near cabin; the far cabin releases
it. The original shell remains unchanged.

Godot 4.8 headless: 10/10 native source/rotation/grip/LOD checks. 29,376
moving surface point samples across 24 angular positions found no contact
within 3 mm with nearby original static cabin triangles (minimum sampled
distance 7.29 cm). This is sampled mesh clearance, not a proof of the
entire dynamic person or vehicle at every angle. The real title→phone
order→entry/drive/exit world check passed 31/31 with the VAZ.

The player's physical Android rendering, full-world behavior and phone
performance remain distinct from these local native tests. No new APK
or online/multiplayer claim is made by this source update.

Final eleven-car regression after both additions: 162/162 native instrument
checks and 147/147 native lamp checks. Android explicit resource closure:
819 entries. The saved source BMW original buffers and new VAZ GLB are
included; no soundtrack or other unrelated private file was published.
