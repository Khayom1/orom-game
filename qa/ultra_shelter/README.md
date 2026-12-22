# Ultra daylight: wall/ground contact and light shelter

Only the existing Ultra visitor viewport attaches the opt-in receiver. The existing
opaque masonry/courtyard and low roof-edge faces carry their measured height in
the unused alpha byte of their vertex color. Brick / block caps, wall feet and
actual straight overhanging eaves receive local soft ambient occlusion weighted
by their distance to the obstruction. Fully open gables and added facade
attachments are not marked. The lighting window is day-only: dusk, night and
other profiles do not opt in. It has no global parameters, polling, colliders,
new vertices, texture downloads, extra light, viewport or screen pass.

## Reproduce

Use Godot 4.6.3, the actual runtime resource pack and fresh test data.

* **Binding:** run `godot --headless --main-pack /path/to/game.zip --script /path/to/qa/ultra_shelter/binding.gd`. The visited layer remains off through High
  and toggles on for daylight only through repeated transitions on Ultra. Actual
  lighting and exterior scripts: 14/14 cases passed.
* **Mobile renderer:** point `OROM_CAPTURE` to a new absolute directory,
  render the supplied `court_probe.gd` against the game pack with a real
  display, `--rendering-method mobile --rendering-driver vulkan`. The probe
  renders the same true court builder, geometry, material, camera and illumination
  three times (effect off / on / off). Forward Mobile on llvmpipe 1.4.305, not an
  Android phone: 2 visible draws / 48 primitives throughout; first and last
  frames RGB-identical. Of 230,400 pixels, 81,568 changed. Among changed pixels
  the median reduction in mean RGB was 1.3/255; the 95th percentile was 19.3/255.
  These are local shader/geometry checks, not frame-time or whole-game ratings.
