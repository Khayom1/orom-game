# OROM LR-119 · isolated vehicle dynamics

This package supplies a new desktop Godot physics prototype, not a patch to the four existing vehicles or the J2 vehicle witness. The read-only reference is OROM #90 (`b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`). It does not mount the stock world or consume its assets, saves, vehicle IDs, NPCs, or pending service contracts.

## What actually runs

- Two distinct classes, a 1,475 kg farm pickup and a 930 kg small utility car. The rigid chassis uses a box collider, explicit body inertia and a center of mass below the origin. Independent contact rays at four stations feed load and travel into spring/damper forces. Layers are isolated: road/wall 1 and chassis 2.
- Wheel angular state, axle torque split, a simple torque-vs-RPM curve, five ratios with hysteresis, a reverse ratio and load-limited rolling resistance. Speed-dependent front steering uses inside/outside wheel angles. Forward drive is physically discontinued at zero engine or transmission factor.
- Longitudinal slip comes from wheel rim speed minus longitudinal contact velocity. Lateral resistance comes from projected side velocity; combined requests are capped to `μ × wheel normal load`. Dry and wet factors differ for asphalt, gravel and sand; unknown surfaces conservatively use gravel factors. A basic slip-gated ABS pressure controller changes braking torque above 2.5 m/s. No claim about production ABS or shorter stops on every surface.
- Low-speed locked-contact braking and rear parking torque counter slope forces within tire and brake capacity. After launch nothing sets chassis position, velocity, freeze, or sleep to achieve a stop. Ordinary rigid-body collisions remain active. A deliberate no-floor control falls freely. Two successive stops retain the same body and wheel state; neither a restart nor a teleport makes them agree.
- Input API: `configure("farm_pickup" | "small_utility")` before adding the node to the tree, then `set_driver(throttle, brake, steer, park, rain)`. Reverse throttle is signed. `set_condition_factors` accepts a dictionary with finite `0.0..1.0` values for `tires`, `brakes`, `suspension`, `steering`, `engine`, `transmission`. Missing factors default to healthy (1.0), invalid input is rejected atomically. A condition service may supply normalized factors and handle beyond-physics permissions separately. This prototype does not own persistence, damage, repair, workshop, traffic, prompts, costs, towing, or service scheduling.

The masses, dimensions, gear ratios, grip coefficients, spring/damper rates and wear responses are **design/calibration assumptions**, not field/OEM measurements or actual Tajik road data. For example, the assumed dry/wet effective tire coefficients are asphalt 0.90/0.61, gravel 0.65/0.48 and sand 0.43/0.31. Park/slip targets are bounded numerical fixtures, not road-safety advice. These are useful, falsifiable reference values to tune further, not a promise of simulation-grade fit.

## Exact executable and commands

Official Linux x86-64 `Godot 4.6.3.stable.official.7d41c59c4`, SHA-256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. The [official release](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable) archive was checked against upstream SHA-512 sums before extraction; no export template. The force implementation uses [Godot 4.6 PhysicsDirectBodyState3D](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectbodystate3d.html).

Run with Python 3.11+ from the exact standalone branch checkout after setting `GODOT` to the absolute path of the verified executable:

```sh
python tests/jarvis3/j3-119-vehicle-physics/run_benchmark.py --godot "$GODOT"
python -B -m unittest discover -s tests/jarvis3/j3-119-vehicle-physics -p 'test_*.py' -v
```

To inspect a single fixture, the inner entry point is `"$GODOT" --headless --fixed-fps 60 --path prototypes/jarvis3/j3-119-vehicle-physics --script res://benchmark.gd -- wet_brake`. To run multiple, prefer the Python driver: each run uses a distinct temporary copied project and writable XDG locations, checks for exits and diagnostic output, and destroys the temporary copy. A `--receipt` destination can record new evidence without replacing the checked-in file. The reference report includes runner/source digests and exact version; it never changes engine or source files.

## What the measurement does and does not show

Positive braking scenarios launch dynamically from a settled 4-wheel contact guard into a common 11.8–12.25 m/s entry band with at least three loaded wheels. The first displacement sample below 0.16 m/s is counted only if sustained for 12 ticks. The test verifies recognizable load transfer, acceleration/stop grade ordering at ±8°, grip response, real turn/reverse/collision motion, weak-component consequences, rough-strip contact transitions and static vs deliberately unrestrained slope behavior. Parking observations span 330 simulation ticks (5.5 seconds). The wet ABS check compares severe longitudinal slip samples to ABS disabled; it does not rank braking systems by stopping distance. The no-floor and disabled-engine checks require exact guarded rejection, never a fabricated stop. All fixed-step runs are **simulation time**, not FPS or wall-time data.

See `receipt.json` for all values. Distances are in metres; measurements are re-run in clean processes at 60 Hz using GodotPhysics3D, not bitwise-cross-platform claims. The report covers stationary ground contact, explicit physical brake/accelerator input and a wall collision only. Ray tires do not model finite tire patches, unknown dynamic support velocities, deforming terrain, thermal fade, sounds, body deformation, realistic rollover transitions, or full gear/clutch dynamics. Repeated braking checks consistency only; maintenance/wear is outside this scope. No stock integration, user save, mobile rendering, Galaxy A35, APK, or production acceptance.
