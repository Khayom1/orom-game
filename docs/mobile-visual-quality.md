# OROM visual quality and mobile acceptance

The benchmark is above **80/100** per asset, judged against the owner's AAA-quality reference. A previous evaluation at 70–79 is not approval under this standard. The number is a documented art judgment, not an objective similarity measurement. Character quality must not be achieved by copying the reference person's identity.

## Every change has two separate gates

1. **Appearance.** Review the exact asset inside OROM against the previous exact asset at matched camera, lighting, renderer and resolution. Assess close materials and edges, spatial plausibility and human scale, visual variety and authored detail, and continuity across ordinary gameplay and distance transitions. See a person in motion as well as close up; examine eyelids, skin and hairline without making everyone look alike. See a building at street level, from both public approaches, and in visitor-facing rooms. An asset with only a packer result is not upgraded art.
2. **Cost and playability.** Report resource bytes, materials/surfaces, triangle counts, texture dimensions and observed render calls/primitives. Keep stable collision, world coordinates and routes. A smaller source file is not evidence of better FPS or reduced render load. A Godot Mobile desktop Vulkan run is not physical Android profiling. Capture exact before/after screenshots plus a reproducible test or inventory.

Keep results separate per model and revision. Never promote an unreviewed family, neighboring building or entire roster because one benchmark passed. Treat untested and below-80 assets as unfinished. Leave the established playable branch intact until a candidate passes; do not send below-gate preview art as a finished result.
