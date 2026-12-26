# VEYLROAD — expanded private vehicle catalogue (source candidate)

This is source integration only. The existing published Code36 APK, Android
package identity, signing certificate and versionCode of the review preset are
unchanged. No APK or physical Galaxy A35 performance result is represented here.

The order app lists eleven distinct real game-car families: Astra G, Corolla S,
BMW M5 CS, Porsche 911 GT3 RS, Nexia, VAZ 2107, Niva, Mercedes W202, Sprinter,
UAZ 452 and IZH 2715. The last seven use the exact original in-game road or
service appearance resources. This does not commandeer a dispatched NPC taxi,
ambulance, or delivery vehicle. No model download is needed for those seven;
existing CC BY notices in `assets/traffic_fleet/ATTRIBUTION.txt` remain applicable.
Porsche is the already licensed CC0 derivative in `docs/PANJ_PORSCHE_GT3_RS.md`.

- Native asset node measurements determine axle midpoint registration, wheel
  separation, actual shell dimensions and collision/delivery clearance. Near
  wheel nodes move to native steer/roll pivots; existing far tiers stay singular.
- Old detached named-trim chassis values for Nexia, VAZ and Niva are preserved.
  Solo stage geometry is calibrated against the actual visible source meshes.
  W202, Sprinter, UAZ and IZH use new explicitly game-calibrated powertrain,
  suspension, condition and brake values; these are **not** verified real-world
  service/manufacturer settings, dyno traces, or exact gearbox ratio claims.
  Headline references: [Mercedes C-Class history](https://media.mercedes-benz.com/en/article/e8cd17bc-742d-4ef5-a784-7057c08b5975),
  [Mercedes Sprinter history](https://media.mercedes-benz.com/en/article/274edf9d-731a-4170-8f8c-17f435ce20bc),
  [UAZ SGR brochure](https://www.uazspareparts.com/images/productdownloads/BROCHUREUAZSGR2021.pdf),
  [IZH manufacturer's operating manual](https://djvu.online/file/0uyEvKvCQkgWX).
- Source-backed driver seat and grip/foot anchors; additional seats are not
  invented. These traffic cabins have baked steering wheels and merged body
  doors. Independently animated door panels and real full enter/exit clips are
  not complete. Voluntary Solo boarding now plays the existing skeletal
  hand-reach gesture before the seat attach, with real animation completion
  and a fresh handle/reach check. Walking, menus, phone, loss of ground or an
  invalid car cancel the pending entry. The actual body-to-seat transition
  remains instantaneous; no invisible door or clipping fix is claimed. No
  claim of photorealistic cabin animation or new passenger
  behavior. Solo-only orders; the existing LAN ownership protocol is unchanged.
- Existing safe placement, cooldown, distinct IDs and no-respawn-on-spam remain.
  Checkpoint cap 16 and 96 KiB permit all eleven ordered identities plus bounded
  state. Archives are content-addressed and retain prior snapshots.
- Menu retains integration's production Continue / confirmed New Game for Panj
  and Yozgand; adopts the newer BMW showroom and releases slide textures on
  world handoff. The optional user-provided track stays entirely private and
  fades down only at actual world readiness. The public tree has no track file.
- Fixed 17:00 preserves native scale and shadow range; blending cascade splits
  mitigates abrupt shadow bands. Full optical review of reported dark patches
  remains a separate gate.

## Local Godot 4.6.3 evidence

| Test | Outcome / scope |
|---|---|
| Menu interactions | 77/77, 4 real gameplay slides |
| Menu lifetime with private OGG | 36/36, 4,800 simulated transitions; not physical hours |
| Porsche native physics | 65/65, actual near/far assets, forward/reverse/brake |
| Nexia native physics | 33/33, actual native assets, calibrated forward/reverse/brake |
| Six additional rural/utility families | 198/198, actual native assets and solver |
| All-order full-world headless fixture | 49/49, 11 actual handset rows create distinct physical cars safely |
| Solo checkpoint / new-game archives | 25/25, plus 2/2 fresh-process reads |
| Order safety | 21/21 fixture cases, native solver plus real delivery policy |
| Fixed afternoon controller | 12/12, actual state/grade and split blending, not optical comparison |
| Mounted world fixed afternoon | 18/18, actual world phase/focus restoration |
| Mounted world phone-to-driver round trip | 18/18, actual Opel order, on-foot skeletal reach, interruption, fresh reach, HUD range selection, driving (4.34 m/s), braking and safe exit |

The actual motion capture dry run observed idle, ordinary walk/run, a 0.95 m ground-to-ground jump and the punch overlay. It did not reach the driver door, so it failed closed and no complete optical or entry/exit animation proof is claimed. Full-world all-order test used QA-only position changes between delivery trials.
The mounted driver test used a QA-only relocation to the actual door standing point, then exercised the ordinary context button, interrupted and repeated the actual gesture, selected Drive in the real HUD and drove and exited. It does not prove natural pedestrian pathfinding to the door or a continuous body/door animation. Individual native driving fixtures used a flat collision test strip.
Android, real-time physical device FPS, optical render-quality certification,
new driving passenger identities in LAN, complete body-door articulation and
all movement animation reviews are not claimed by this checkpoint.
