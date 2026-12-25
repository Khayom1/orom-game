# Corolla S · US 2012 exterior section refit
**Identity:** US-market E140 wide-body S four-door sedan. This is a new fit of
the existing OROM vehicle, not a scan, OEM CAD, newly purchased car or a replacement of its interior/physics.

## Reference and scale
Toyota’s [2012 US press kit](https://pressroom.toyota.com/presskit/toyota-corolla-2012/),
[specification/trim notes](https://pressroom.toyota.com/2012-toyota-corolla-adds-new-audio-amenities/) and
[2012 US sales brochure](https://www.auto-brochures.com/makes/Toyota/Corolla/Toyota_US%20Corolla_2012.pdf)
identify the actual S, not the European 2014 E180. Brochure PDF pages **3** (gray, front three-quarter),
**6** (black, left-side profile), **12** (gray, rear three-quarter), **5** (S interior, automatic
illustrated, not used to change the game's manual shifter), **17** (dimensions). The original five-spoke
16-inch wheel, black lamp surrounds, integrated fog recesses, rear deck wing and sport sills identify
the trim. No Toyota image or third-party blueprint is redistributed.
A [commercial outline listing](https://getoutlines.com/vector-drawings/2753/2010-2013-toyota-corolla-blueprints)
covers E140/E150 facelift; it is not proof of a licensed US S master. The
[free E140 listing](https://3dexport.com/3d-model-toyota-corolla-e140-sedan-112909) did not establish
a matching US S and permission for sharing its source mesh in this public repository. Neither was imported.

Toyota specifies **179.3 × 69.4 × 57.7 in**, wheelbase **102.4 in**; approximately
4554 × 1763 × 1466 mm and 2601 mm. The near mesh envelope (including mirrors) measures 4553.4 mm long,
1465.5 mm high, 2039.3 mm wide; do not compare a mirror-inclusive width with the factory body width.

## What changed
- Refit both shipping meshes in car coordinates: broad convex bonnet crown, shoulders and fender
  returns, cowl and windscreen rake, roof gutter, lower door and rocker profile, glass-house shape,
  C-pillars and backlight, gentle lower bumper corner tapers. The first sculpt iteration was rejected
  because steep local deformations made the bumper/fog housing and side panels appear dented.
  The accepted candidate uses C² quintic gates and smooth monotone side tucks; the existing fog
  pocket and headlamp shapes supply the local apertures without new grooves. The second pass was
  also revised to remove a remaining wavy highlight at the lower doors. Five native views were
  inspected, including straight front and bonnet/top, with the same scene lighting.
- Housed fronts, lenses, door reveals, trim, grille and glazing follow the same continuous deformation rather than
  individually floating against the skin. Normals follow the inverse transpose of the local deformation;
  movement is baked offline. Clearcoat and glass use standard glTF PBR. No new runtime shader or update loop.
- Closed both side roof-rail backing seams. The old model had four exterior-ray hits on the interior lining
  in this audit; the refit has zero of 96. Both LODs add 40 rail triangles and remove 40 zero-area faces.
- All four original wheel pivots AND complete wheel mesh buffers compared unchanged. Cabin seat/steering
  unchanged; only the outer rim of its roof lining is tucked inside the metal. Game handling and networking unchanged.
- Near: 15,170 exterior vertices moved over 10 mm (83.37 mm maximum); far: 4,102 (82.97 mm). Positive
  sampled warp Jacobian (near minimum 0.866, far 0.870). All existing painted surface normals change
  by at most 11.24 degrees; the side-panel 95th percentile is 2.06 degrees near / 1.83 far.
  A low-curvature normal field avoids the rejected dent-like reflection artifacts. 84,998 / 16,904 triangles and 100 / 60
  authored surfaces, same in each corresponding tier as before. Compressed payloads total +46,554 bytes.
  No requirement for an additional per-frame material pass was introduced by the mesh.
- Native Godot 4.6.3 asset test: 85/85 including independent headlamps and registered wheels.
  This does not measure real Android FPS or imply photographic accuracy. The facelift is recognizable,
  but this is still a refined existing game mesh rather than an exact exterior scan; lens detailing,
  grille, wheel design, glazing, chrome and sun highlights differ from the production car.
  Keep the owner’s visual approval separate from engine QA.

## Reproducing the change
On a checkout containing the prior uncompressed SHA-256 identities `ed4131cb…` (near)
and `7ee6dd8a…` (far), decompress each with `zstd -dc`, run
`python tools/sculpt_corolla_s_shell.py old.glb new.glb` (NumPy), then compress using
`zstd -19`. The shipping pack metadata, integrity tests and vetted finish-batching pins all track
the resulting files. No need to fetch or run third-party art code.
