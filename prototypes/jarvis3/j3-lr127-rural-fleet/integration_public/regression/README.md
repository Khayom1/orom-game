# Detached manual upshift regression

The original assisted selector mistook free-revving crank RPM for a usable road gear. The candidate limits manual upshifts to a fully re-engaged clutch after the known shift dwell and bounds the selection by the driven shaft and road speed. Gear ratios, physical bodies, controller input interface, fuel and vehicle art remain as in the pinned yard. This branch retains the original `public-*-final.json` as the pre-fix witness.

Build the yard with `integration_public/stage_public.py` as shown in the [yard README](../README.md) and import it with Godot 4.6.3. Run the trace with an absolute script and output path.

```sh
godot --headless --fixed-fps 60 --path /absolute/staged-yard --script /absolute/source/integration_public/regression/manual_shift_trace.gd -- dry /absolute/dry.csv
godot --headless --fixed-fps 60 --path /absolute/staged-yard --script /absolute/source/integration_public/regression/manual_shift_trace.gd -- wet /absolute/wet.csv
```

The trace runs 600 physics ticks on eight separate lanes. Paired runs of each version and weather reproduced byte for byte. The candidate cleared the rapid upshift sequence in the six manual trims and left both automatic traces identical. All six manuals reached third gear on the dry route. On the wet route, the 2106 and 2107 reached second and the others reached third. The original yard tests passed on the new manifest, including 24 drive/entry cases, two ENet readback sessions and 2,880 wheel endpoint samples. Authentic per-trim road performance, crank/shaft oscillation, art and world/save integration remain open.
