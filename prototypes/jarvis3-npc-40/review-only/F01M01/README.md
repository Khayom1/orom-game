# F01M01, review only (HOLD)

**One fictional actor, two detail levels, zero accepted production characters.**
Both real GLB files are in [the review archive](F01M01-review-only.zip). They contain fitted clothes, skin and groom, one 24-joint rig, 4-second idle and 0.89014-second walking clips. The reference images were not used as textures, projections, or source assets and are not included.

| View distance | Triangle count | Exact GLB size |
| --- | ---: | ---: |
| Near | 31,958 | 2,993,588 B |
| Normal gameplay distance | 9,435 | 719,528 B |

The lighter representation is 75.96% smaller than the near GLB. This is an asset-level comparison; both are stored for review, and there is no measured APK, FPS, or Android memory reduction. [Manifest](manifest.json) pins both files and their archive. The face marker sidecar applies only to the near file; the other file is the **same** identity.

The rig, textures and idle/walk import in official Godot 4.6.3. The detached stock route confirms capsule movement and idle support, but brings down both ankles in motion instead of preserving authored swing. That is a gameplay HOLD, not an integration. The near view also remains below the owner's second reference: hair at the temple still exposes layered strips, the lower eyelid has insufficient volume, and the portrait lacks convincing variation in skin and lip shading. No build or physical phone was tested. Do not install in the stock game or count this against the 40 families.

- [Audit and motion evidence](../../evidence/f01m01/)
- [Face checks](../../IDENTITY.md)
- [Godot review runner](../../godot-review/)

The independent CPU playback also found extreme edge stretch in the underarm and inner trouser seams. Static framing and foot-marker checks do not clear that garment deformation. Keep the frozen archive as a failure control while fixing skin weights separately.
