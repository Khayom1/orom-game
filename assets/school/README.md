# OROM village school · Чашмасор

The approved OROM school model is installed in the streamed Chashmasor/Debland village at **(X=251, Y=92, Z=1530)**, at a yaw of +90°. The door faces east, toward the west village road. A short footpath connects the doorway with the road (X=268); the phone map uses a real building marker at the school and routes walkers to its front steps, not to its centre.

- Classroom: 12 double desks (24 seats), open entrance, real floor/step/wall/furniture collision.
- Near, 1,965,748 bytes: original OROM art, exact verified optimized GLB.
- Far, 99,140 bytes: one opaque draw surface; no walkable room in the far mesh.
- Both visuals share one independent authored collision hull set. Far stays visible while the near asset loads; visual switching uses 38 m enter / 46 m exit hysteresis and considers the game's active view cameras. Repeated static desk models are batched natively. The entire school unloads with the village.
- Project-owned original art. The entry path uses the original existing project gravel texture. No additional media vendor or remote run-time dependency.
- This change does not add students/teachers, schedule simulation, player spawn, vehicles, new services, LAN state, or save schema.

Visual hashes (SHA-256):

```
36571db2821c230eabcde4c30a62d9343d295b6b56d375c9a5fef6ae7248d406  orom_school_near.glb
b8777033582b2fca803813d95f712ea23db22224e00a77b483a4848c723c72bc  orom_school_far.glb
```

After native Godot 4.6.3 imports and the project's normal licensed asset preparation, run the regression scripts from the project root:

```sh
godot --headless --path . --script res://qa/school_mount_test.gd
godot --headless --path . --script res://qa/school_walk_test.gd
godot --headless --path . --script res://qa/school_map_test.gd
```

The map and world were tested in the game, with a software graphics adapter. There was no physical Android device or APK release test.
