# Ёзғанд house sides: mobile art checkpoint

This revision updates the service/back/side facades on the 279 exterior-only buildings and drapes 60 existing gate aprons onto the authored terrain. There are still 20 enterable fictional family homes, and their interiors, addresses and placements are unchanged. The background art reuses the preceding shared tile; no new runtime texture. No new colliders. Existing gate access and setbacks retained.

- 3 matched level render angles under Godot 4.6.3 Forward Mobile/Vulkan software: draws 33/27/37 before and after, visible triangles 46,191→45,579, 36,133→35,675, 44,114→43,566. GPU workload measures, not physical Android FPS.
- Shell render buffers 15,145,090→13,203,362 bytes (−12.82%), near shell triangles 154,828→131,180. Same 249 surfaces. The slight base-triangle increase is visual apron segmentation, not collision data.
- Integrated latest playable district: 145 frontage frames and 40 gate/road support checks passed; 6,720 drape checks on the 60 thresholds stayed between 1.609 and 21.001 mm above the game terrain; exact SHA256 of the 127 batches' collision data unchanged `a3c7fd66e0921be260f0816f6cdf3fab339027c0a16a289aec156185eb447a42`. Chorsu road support 21/21 and native visit/control/regression 20/20 passed.
- This is one stage toward the owner’s GTA V=100/Orom>90 visual and asset benchmark, not a visual acceptance score. Yard diversity, long-route roadside composition, actual phone rendering/performance and other visual conditions remain separate acceptance work.
