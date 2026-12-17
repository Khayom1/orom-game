# Chashmasor street plan

This is a **diagram**, not game footage. Its axes match the live phone map: X to the right, Z down. Distances use horizontal world metres. The two-way market aisle is pedestrian space. Dotted links include the approaches indicated by the phone, including a short shared-road section. The bus symbol marks a physical shelter, not a scheduled service.

## Rebuild

Run from a trusted OROM checkout. Requires Python 3.9+ (standard library only) and the same Godot 4.6.3 executable as the game. Specify the executable with `--godot PATH` or the environment variable `GODOT`; the default is `godot`. Inkscape is used only with the optional `--png` switch.

```sh
python3 tools/chashmasor_plan/build.py
python3 tools/chashmasor_plan/build.py --check
python3 tools/chashmasor_plan/build.py --png /tmp/Chashmasor.png --width 2180 --report /tmp/plan.json
```

The first command writes [the plan](../../docs/chashmasor-plan/plan.svg). The second verifies that a fresh render is byte-identical without altering that document. Supply `--project PATH` to read a different checkout or `--svg FILE` to choose another output path. A stale or absent SVG fails `--check`. The optional report records source hashes, marker coordinates, native routes, and sampled ground checks.

## Sources and limits

- The exporter runs the game's layout, terrain and phone code in a temporary headless project, not the world scene. It reads the surveyed local streets and walking links, six public approaches, three residential plots and the workshop/teahouse. It also extracts the four public-space anchors and the planted grove positions. Relief is interpolated from a two-metre ground-height grid.
- The SVG keeps its own outlined Tajik lettering in the artwork. No external styles, font files, network requests or bitmap dependencies are needed. The complete word and phrase outlines in `lettering.json` were set in Inter and Lora. No installable font is distributed.
- Building symbols and residential gardens are schematic. Decorative canopy symbols are omitted where a place name would cover them. After a relocation, inspect the labels at phone size. New places, renamed labels, altered town extents, new street types or a changed grove-source format can require a drawing update.
- Ground-class checks sample the street, footway and phone-route centrelines at up to 12.5 cm intervals. These are map consistency checks, **not** collision tests or hardware performance measurements.
- Keep the diagram outside runtime imports. Its docs directory has a local `.gdignore`; the renderer lives under the project's tools exclusion.
