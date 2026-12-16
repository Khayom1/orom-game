# LR-060 | Local cattle silhouettes and reusable visual rig

This package is **art only**. Four adult and four calf morphs, two mesh tiers
and one shared bone naming/pose contract are original game geometry.
No cows are spawned in Main, and no animals are added to saves, inventories,
collision, navigation, sounds, J2 assets, or the count of working households.
Base e9421b6f6cc0d0ed65f31fcba5396abb15728cd9.

## Regional and anatomical references

- The [2025 Tajik Academy of Agricultural Sciences study, p.93](https://doc.taas.tj/wp-content/uploads/2025/07/guzorishhoi-aikt-2-2025_compressed-1_compressed-szhatyj.pdf#page=93)
  reports about 130 cm at the withers, 68 cm chest depth and 156 cm oblique
  body length in the first-lactation cattle studied. These are a scale
  reference for the larger adult morph, not dimensions for every local
  cow or a claim that game morphs represent that breed.
- [FAO's historical Central Asian zebuoid survey](https://www.fao.org/4/ah759e/ah759e09.htm)
  gives around 109.6 cm withers in the historical Tajik sample and
  describes varied white markings. It is not a modern frequency estimate.
  [FAO's Chapaev dairy-farm photo and caption](https://digital-media.fao.org/archive/Tajikistan--2019--Local-produce-2A6XC5CFQEBM.html)
  give concrete visual context for a tall black-pied dairy silhouette.
  The photo is a visual reference only, not embedded or traced.
- [USDA NAHMS heifer survey, p.93](https://www.aphis.usda.gov/sites/default/files/dairy07_ir_calfhealth.pdf#page=93)
  reports median withers heights approximately 0.826, 0.889 and 0.940 m
  at one, two and three months in its Holstein sample. This supports the
  age-scale contrast; it is not a Tajik growth standard.
- [University of Kentucky cattle anatomy diagrams](https://afs.mgcafe.uky.edu/extension/4-h-youth/dairy/discovery/parts)
  identify the poll, brisket, dewlap, hock and related landmarks.
  [The veterinary distal limb diagram](https://www.merckvetmanual.com/multimedia/image/anatomy-of-the-distal-limb-of-a-cow)
  informs the separate near claw/toe geometry. No treatment, breeding or
  health mechanic is inferred from these references.
- [Godot 4.6 Skeleton3D](https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html)
  and [Skin](https://docs.godotengine.org/en/4.6/classes/class_skin.html)
  describe the native skeletal/skin binding contract. The generated mesh
  does not require Blender, commercial stock, external scans or textures.
  No reference image, chart, brand or third-party model is copied into OROM;
  the source links retain their original attribution and permissions.

## The actual authored morphs

| Cohort / ID | Game withers, nominal barrel | Non-color differences | Markings |
|---|---|---|---|
| Adult amber_dun | 1.107 m / 1.380 m | Compact barrel, raised shoulders, deeper hanging fold, low swept horns | Amber body, pale upper relief |
| Adult tall_pied | 1.306 m / 1.558 m | Taller angular frame and flat poll, large chest, slim loin | Irregular contrasting black/cream patches |
| Adult chestnut_blaze | 1.223 m / 1.578 m | Broad brisket and hips, wide low horns, wider poll | Chestnut, pale facial blaze and rear socks |
| Adult dark_dorsal | 1.167 m / 1.429 m | Broad ears, cut-in loin, raised horn curve, heavy rump | Dark warm coat, pale dorsal stripe |
| Calf slim_grey | .832 m / .850 m | Long ears, narrow shallow chest, straight poll | Grey coat, dark muzzle |
| Calf ivory_cap | .906 m / .982 m | Round proportions, wider head, modest nubs | Ivory body, chestnut cap and saddle |
| Calf charcoal_socks | .930 m / .940 m | Slender taller chest and ear proportions, small poll, no horns | Charcoal, light lower legs |
| Calf honey_patch | .996 m / 1.077 m | Stockier calf, broad face and short horn buds | Honey-red, asymmetric flank and facial patch |

Nominal barrel length and withers frame are authoring dimensions, not
certified measured animal statistics. Young shapes are authored separately
including legs, growth silhouette, ears and absence of an adult udder; they
are not scaled copies of the adults. Some calf nubs are simplified at far
LOD, not a statement about horn management.

## Contract

Instantiate cattle_rig.gd as a Node3D and call configure(age, index, near).
Allowed cohorts are adult and calf, four zero-based variants each. Root is
at the ground, Y-up, −Z-forward. 27 named rest/bind joints cover spine,
chest, neck, head, jaw, ears, tail and four legs. apply_rotations accepts
validated local Quaternion values keyed by bone name; invalid batches
must leave all poses intact. rest_pose and hoof_tips are visual hooks
only. Four contact anchors are not ground contacts; a separate gameplay
change must define actor shape, behavior, IK and network state.

Each morph/LOD caches one original opaque surface and mesh resources
are shared between instances. Near budget 4,500 adult / 3,000 calf
triangles; far 1,100 adult / 800 calf. Far disables additional shadow work
and keeps distinct silhouettes. Independent Skeleton3D and Skin pose per
instance; the art code adds no frame loop. An integrator chooses which
LOD/animals to activate. Planning AABBs are not colliders.

## Native visual-unit gate

Use official Godot 4.6.3 with exact committed bytes. This unit does not
load Main or rely on licensed environment assets. In a private snapshot,
prepare an ignored build/ directory and run:

~~~sh
godot --headless --audio-driver Dummy --path "$PRIVATE_SNAPSHOT" \
  --script res://qa/cattle_rig_art_test.gd
~~~

Tests check geometry, buffers/weights, registered Skeleton3D and Skin,
rest hoof references, preserved poses across LOD, and vertex movement
using the actual native pose+bind matrices. Distinct normalized side
and front silhouettes are computed from triangles in CPU orthographic
projection; the optional SVG output is a schematic shape comparison,
not a renderer screenshot or playable evidence. No claim of animal
behavior, household integration, target handset FPS or release readiness.

Checkpoint: source and visual-unit gate written; native execution pending.
