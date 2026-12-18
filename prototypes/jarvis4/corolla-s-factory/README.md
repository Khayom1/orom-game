# Toyota Corolla S — OROM review asset

**Status: review build, not a verified 98/100 match. No game integration.**

The exterior is newly authored against the Toyota USA model-year 2012 Corolla S factory comparator, rather than copying the photographed vehicle's condition. The dark two-tone, left-hand-drive manual cabin and the five-spoke wheels follow the supplied visual brief. User reference photographs are excluded. Exterior model-year is a chosen comparator for the 2011–2012 facelift styling, not a VIN identification for a photographed vehicle.

## Asset and evidence

- `Toyota_Corolla_S_2012.glb`: self-contained static vehicle (metres), with exterior, manual cabin and four separately pivoted wheel stations. Cabin art and the tyre-normal tile are authored, embedded textures.
- Blender authoring coordinates: +X passenger/right, +Y front, +Z up; the export is +X right, +Y up, -Z front. Wheelbase about 2.601 m. Body approximately 4.554 × 1.763 × 1.466 m, excluding mirrors. These dimensions are not a likeness score.
- `verification.json`: format, exact file hash, embedded-image exclusions, and wheel hierarchy and coordinates.
- `native_import.json`: isolated Godot desktop import of this exact export. This is not an Android, performance, physics, or integrated gameplay check.
- `source/`: original mesh-building and assembly code for editable rebuilding; no private or brochure images.

Factory visual reference: [Toyota USA Corolla archive](https://pressroom.toyota.com/album/2011-2013-toyota-corolla-tenth-10th-generation/) and [Toyota 2012 U.S. brochure](https://autocatalogarchive.com/wp-content/uploads/2019/05/Toyota-Corolla-2012-USA.pdf) (S-grade geometry and trim on pp. 3, 6, 12, 17). No factory CAD was used. The exact percentage cannot be established by matching dimensions: independent inspection still finds departures in light/bezel curvature, bumper sculpting, and body surface transitions. The cabin and rims are visual references, not metrology.

This package does not install a vehicle or change stock vehicles, world, input, or saves. Do not treat it as a released asset or a ready-to-drive scene.
