# Panj civic exteriors • original 3D architectural prototypes

Three separately editable Blender source files, meter-scale static GLBs and one actual
Blender render per model. No game, Unreal, Android, scanned imagery, Google-derived
facades, interiors, NPCs or cars. These are original visual typologies of local public
buildings. They are not measured reconstructions and have no verified locations in town.
Do not position them on official pins unless the corresponding placements are confirmed.

- The market model is a six-store arcade with a sealed central entry, opaque shutters,
  timber/iron frames, variable canvas overhangs, and Tajik signs. Khatlon's official
  [2024 Rudaki Street shopping and hotel profile](https://khatlon.tj/?p=8176) confirms
  local commerce use; **that hotel is not this arcade**, and the
  [district's central-market reference](https://panj.tj/2024/05/02/%D0%B4%D0%B0%D1%80-%D0%BF%D1%80%D0%BE%D0%BA%D1%83%D1%80%D0%B0%D1%82%D1%83%D1%80%D0%B0%D0%B8-%D0%BD%D0%BE%D2%B3%D0%B8%D1%8F%D0%B8-%D0%BF%D0%B0%D0%BD%D2%B7-%D2%B7%D0%B0%D0%BB%D0%B0%D1%81%D0%B0%D0%B8/)
  supplies no verified dimensions or storefront geometries.
- The school is a two-storey public-learnings typology with 308 m² main floor footprint,
  hipped metal roof and a column-marked entrance. A
  [regional Registon school example](https://khatlon.tj/?p=9396) reported two floors and
  a 338 m² footprint in December 2024. This original model is **not** Registon school
  17 or Panj town’s named school 1. Its number is intentionally unspecified.
- The clinic is a low outpatient typology with a covered entrance, stairs, visual ramp,
  handrails, and opaque panel windows. The procurement register
  [confirms a Panj health centre on A. Rudaki Street](https://eprocurement.gov.tj/tj/register/kzoreg?page=3)
  but supplies no verified exterior shape. This is **not** a replica of the central district
  hospital or any specific clinic. Graphics ramp is not a verified accessibility design.

**Import:** Use one GLB per exterior. Mesh origin is centered horizontally on the main
body and sits at the ground plane, metres. Blender rear +Y, front −Y; glTF forward
(front of building) is +Z, with +Y up. The local presentation JPEGs are rendered
with Blender's own Cycles lighting; render stage, light and camera are not in the GLB.
Tajik signage has been converted to mesh geometry. Game collision, occlusion, LOD,
screenshot and device performance are not verified. Use opaque window shading rather
than representing nonexistent interiors. Public source pages are factual references;
no source-site textures, photos or architectural drawings are redistributed.

**Reproduce:** Blender 4.3+; run blender --background --threads 4 --python build_civic.py.
Verify glTF structure, scale, geometries and renders with python verify_civic.py (Pillow).

## Separate Central Hospital photo-informed front

panj_central_hospital is distinct from the clinic type. It interprets the publicly photographed
blue, three-storey front of the Central Hospital: thin light window frames, a flat light-gray
canopy on slim posts, steps and ground-level gray bands. Reference: [Tojikiston no. 21,
2025, page 10, bottom-right](https://pressa.tj/wp-content/uploads/2025/05/%E2%84%96-21-toch_compressed.pdf#page=10).
The publishing photograph is not included, traced into geodata, or used as a texture.
Approximate proportions reconstructed from a single perspective; depth, back, side, roof, small
lettering and occluded zones are design assumptions, not photographed site facts. The geometry
is original, exterior only, and not a survey; it should not be used as engineering drawings.
Run blender --background --threads 4 --python build_central_hospital.py to reproduce this model.
