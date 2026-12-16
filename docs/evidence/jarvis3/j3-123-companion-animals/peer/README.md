# Independent companion rig review

The first revision accepted slash/newline tails in fixture IDs. It also
accepted startup LOD 7 as ready but had a null active mesh; calling the
public inventory method produced a native script error. Both defects were
reported to the sole author. The final check tests valid far startup and
rejects path/newline/Unicode/empty/oversize IDs, negative/overflow startup
tiers and unknown species without creating visual children.

The skin-contact probe is deliberately independent of the author's
pivot-only foot statistics. It walks the actual active mesh vertices,
their four bone indices and weights, and native Skin bind transforms;
weighted joint positions are reconstructed, compared to the exported CPU
render positions and grouped by paw bone. Per-paw minimum y is checked
against the claimed contact and local plane. Both LODs, both species and
idle/intermediate/full gait are sampled. The rig is also translated and
rotated away from world origin to retain the root-local distinction.
Finite input rejection must preserve the exported mesh/pose. Geometry
checks cover metric silhouette and one opaque texture-free surface.

The deliberate disposable mutant drops **only** the rendered paw
ellipsoids by 24 mm. The author's nominal fixture results still pass
because it sees unchanged ankle targets, but the new skin-contact probe
fails. This was not a defect observed in the authored mesh.

From the branch root with an exact official Godot 4.6.3 Linux binary:

```sh
s=j3-123-companion-animals
p="docs/evidence/jarvis3/$s/peer/replay_peer.py"
python -B "$p" --godot "$GODOT" --producer-dir "prototypes/jarvis3/$s" \
  --author-test "tests/jarvis3/$s/fixture_test.gd"
```

Two isolated runs per mode are compared; normal and optimized Python
produce the same receipt. This is measured CPU reconstruction of exact
native skin arrays, not GPU skinning, terrain contact, world behavior,
production integration or mobile/device evidence.
