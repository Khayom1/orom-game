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
- Delivery now verifies the actual driver-side approach, outside the future car hull, with sampled support, water clearance and a swept walking capsule. It refuses unreachable delivery pads instead of putting the car behind an obstacle. Cooldown, distinct IDs and no-respawn-on-spam remain.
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
| All-order full-world headless fixture | 49/49 after driver-path fix, 11 actual handset rows create distinct physical cars safely |
| Solo checkpoint / new-game archives | 25/25, plus 2/2 fresh-process reads |
| Order safety | 23/23 fixture cases, including future-hull and pedestrian-obstruction rejection |
| Fixed afternoon controller | 12/12, actual state/grade and split blending, not optical comparison |
| Mounted world fixed afternoon | 18/18, actual world phase/focus restoration |
| Mounted world phone-to-driver round trip | 21/21, actual Opel order, skeletal reach, interruption, seated phone/camera/pocket, real HUD range selection, driving (4.66 m/s), braking and safe exit |
| Original three native vehicle families | 33/33, original Astra, Corolla and BMW actual detailed art, genuine solver propulsion, steering, brake and reverse |
| HUD layout | 63/63, 720×480, 1280×720 and 2340×1080 control geometry and nearest-touch resolver; not a physical phone test |
| Original Opel source door sweep | 286/286 Blender BVH geometry checks against wheels and other doors; not an integrated animated body or optical gameplay approval |

Actual dry-motion Panj QA ran 420 frames using ordinary walking/running, a 0.950 m ground-to-ground jump, gesture, actual handset, a safe refused order, then ordinary walking to a different location, a fulfilled order six metres away, ordinary walking to its driver door, and the real entry and exit buttons. No QA relocation was used in that run. The strict natural-motion gate **rejects** the result: pelvis jumps 1.842 m on entry and 1.185 m on exit in one frame (threshold 0.35 m/frame). This is a failure of the animation gate despite a completed interaction route, not quality acceptance. No true optical capture was available in the headless environment. The separate mounted driver test does use a QA relocation to the actual door standing point; it proves controls and physics rather than natural approach or continuous animation. Individual driving fixtures used a flat collision test strip.
Android, real-time physical device FPS, optical render-quality certification,
new driving passenger identities in LAN, complete body-door articulation and
all movement animation reviews are not claimed by this checkpoint.

## Local recovery and Earth gravity

The top-centre walking HUD now offers a vector **🔄** recovery icon with no lettering. It is hidden in vehicle/phone/menu modes and while a drop is active. The former text button in the options panel was removed. The touch recognizer commits only on releasing the same visible icon, never a canceled or dragged-away finger.
The native placement probe checks playable ground, open sky, occupancy,
water, a full standing-capsule sweep from ten metres above the destination,
and two walkable escape directions. It tries the current location, nearby
rings and a nearby last-safe fallback. It refuses if every candidate is
unsafe. It is unavailable in vehicles, during an active drop or within the
five-second cooldown. One explicit relocation to the validated overhead
point is followed by native collision, gravity and ordinary landing, not a
second teleport. Input cannot steer the rescue fall through an obstruction.
A Solo checkpoint taken during the fall records the verified ground target and zero velocity, not the mid-air body; existing vehicle and LAN ownership data are not changed by this action;
the real mounted Solo path is tested, a separate remote peer session is not.

The project has explicit 9.81 m/s² 3D gravity. The CharacterBody player reads
the same project setting rather than the previous 18 m/s² arcade value. The
launch is 3.25 m/s, not a scaled-up jump. Physical tests measured 0.566 m
jump rise, 9.80999 m/s² player and rigid-body acceleration and a 1.45 s,
ten-metre fall under the 60 Hz solver. The rigid-bodied car solver already
used 9.81 for force calibration; the world default is now explicit as well.

| Additional native QA | Outcome |
|---|---|
| Recovery placement and actual mounted Solo top-icon/fall | 21/21 (roof, water, invalid domain, repeat/canceled/dragged touches, safe checkpoint while airborne, real landing) |
| Jump contact and evaluated skeletal pose | 15/15 (0.566 m rise, supported preparation, actual collision/landing) |
| Independent rigid-body gravity | 3/3 (native 9.80999 m/s², 1.45 s real physics fall) |

No physical Android FPS or rendered motion certification is implied.

Post-gravity regression: all native vehicle suites re-run successfully (33/33 original three, 65/65 Porsche, 33/33 Nexia, 198/198 six utility/rural cars). Exact public source export closure: 806 resources after hydration, with the private optional track excluded.
