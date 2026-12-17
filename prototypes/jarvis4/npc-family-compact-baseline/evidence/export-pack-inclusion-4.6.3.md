# Keep NPC work files out of shipments (Godot 4.6.3)

Verified on Godot 4.6.3 stable official build 7d41c59c4, Linux headless, with **data-only ZIP exports under local Android presets**, not an APK. Both presets used `export_filter="all_resources"`. Only the scratch candidate added `exclude_filter="prototypes/*"`. The production project and export presets were untouched.

The scratch scene referenced one 512×512 RGB texture in `delivery/`. A 1024×1024 RGB `prototypes/rejected_master.png` was deliberately unreferenced. Both textures were deterministic random fixtures, generated with Python `random.Random(1)` and `random.Random(2)` respectively; neither is character art. Default PNG import, sequential headless import followed by `--export-pack` for each configured preset, then compare ZIP entry sets and bytes.

| Case | Data-only ZIP bytes | Rejected fixture included? |
| --- | ---: | --- |
| All resources | 3,936,067 | Yes, both imported texture and remap |
| All resources, prototype path excluded | 788,716 | No |

The scene-referenced texture and its import record matched byte for byte. Imported texture SHA-256: `0a2719e0c505269246fd1b952799849db96dd42bc0a51ef11a34b94dfbdc2f96`; import record SHA-256: `e8943f06ae9c29ca17018a20eb1db2e5db1b2af4741c3be47c1df921c1725016`. The fixture name was required present in the unfiltered ZIP and absent from the filtered ZIP.

**Decision:** retain editable masters, rejected GLBs and comparisons outside the project delivered to players. Inspect the exact package list before reporting real build savings, including mobile texture remaps and runtime-loaded resources. Do not exclude the whole production prototypes tree without auditing dependencies. The delta above is specific to synthetic fixtures, not a measured OROM reduction, a quality or physics test, or a device run. Zero households certified by this check.

[Godot 4.6 export resource options](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_projects.html#resource-options).
