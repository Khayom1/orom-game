# OROM LR-127/128: detached fictional vehicle yard

This public-source edition is authored from scratch around 24 fictional demo
identities, three per exact named model and trim. Its coordinates are only a
regular grid in this isolated flat yard. The packet has no historical row,
relationship, home, owner, key, former identifier, actual game placement,
save, raw legacy log, or migration. An aggregate count and content hashes are
reference-only; they are never runtime inputs. No content is staged into the
stock world or sent to an external LAN server.

## Cold replay

From this artifact root, the official Linux x86_64 Godot 4.6.3 executable must
be independently obtained. The runners enforce binary SHA-256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.

```sh
scratch="$(mktemp -d)"
python -B -O integration_public/stage_public.py --output "$scratch/yard"
python -B -O integration_public/verification/verify.py \
  --godot "$GODOT_463" --manifest "$scratch/yard/integration-manifest.json" \
  --receipt "$scratch/native.json"
python -B -O integration_public/verification/keyboard_check.py \
  --godot "$GODOT_463" --manifest "$scratch/yard/integration-manifest.json" \
  --receipt "$scratch/keyboard.json"
python -B -O integration_public/verification/asset_check.py \
  --godot "$GODOT_463" --manifest "$scratch/yard/integration-manifest.json" \
  --receipt "$scratch/wheels.json"
```

These commands create clean writable temporary directories. The stage reads
only explicit approved chassis/powertrain/condition runtime modules, art
builders and locks; it generates 40 glTF meshes and checks the revised art
catalog and every mesh hash. It needs no old registry or historical checkout.
Measured timings vary between replays. The named receipts describe the
captured run, not a universal timing promise.

To open the actual keyboard yard on a desktop with a display:

```sh
"$GODOT_463" --headless --editor --import --path "$scratch/yard"
"$GODOT_463" --path "$scratch/yard"
```

Tab selects a vehicle. E claims/releases only a local virtual driver's camera
and controls after static ground and external capsule clearance checks. W/S
drives forward/reverse, A/D steers, Space brakes, and R toggles wet pavement.
There is no stock character, cabin/actor seating system or authority to write
any player's data. The 60 Hz Jolt body uses exactly one signed wheel torque
distribution; grade/loss/condition behavior is model-dependent but not an
exact trim road-test or dyno certification. Same-step fuel denial zeros all
four wheel torques, with service brakes remaining available. The limited
fixture fixes working coolant at 90°C and does not infer condition damage
from an unclassified hull collision.

The ENet host runs the same actual local bodies and broadcasts validated
read-only motion observations strictly on loopback. No remote drive input,
seat assignment, writer side effects, external peer or stock LAN compatibility
is implemented. Revised wheels, exterior and interior opening geometry are
tested across both LODs at bounded pose endpoints; no rendered FPS, Android,
A35, stock game, terrain traversal, actor collision or production claim.
