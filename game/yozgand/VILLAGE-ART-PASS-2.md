# Ёзғанд: visual-first district pass

Visual reference: the [Rockstar Blaine County vistas](https://www.rockstargames.com/newswire/article/o349k552514831/new-grand-theft-auto-v-screenshots.html?output=1) illustrate scene depth, environmental continuity and material response. They are an art reference only. No Rockstar content is in the project. The owner’s target is GTA V = 100 and OROM ≥ 80; this is not a claimed grade.

The new layers address separate visual problems:

- Roofs: physically modeled caps, soffits, gutter profiles, downpipe connections and gable edges resolve the silhouette at a normal camera height. Existing background props remain separate from the 20 playable homes. Added close-detail geometry is intentional for visual review.
- Day atmosphere: separate lower and high cloud banks and distance-dependent haze distinguish foreground buildings from the horizon. Keep the approved dusk, night and torch behavior.
- Fields: fictional worked/harvested plots, turning ends and softer transitions. The new mask is generated from the existing project plots, under their existing OSM attribution. The shader and texture do not claim surveyed crop type or grow real fields.
- One street frontage: a timber grape bower and planted soil composition beside existing walls. It is a scoped visual treatment, not a new house, service or gate.

## Reproduction and review

Base: `aa2c5125865ed46e4a16d305a03e81a717cacdc1`. Matched frames render the actual isolated district with its private-visit lighting controller, a fixed QA camera, identical FOV and no external color grading. This is not a physical Android benchmark or a driven end-to-end recording.

Run `qa/yozgand_art_review_capture.gd` in a rendered Godot 4.6.3 Linux session with an existing output directory in `OROM_CAPTURE`. Analyze the street, west roofs and farmland close to play height before considering the optional overhead. Use day, dusk, night and torch as distinct conditions; a single favorable image is not sufficient. For a full acceptance judgment also include household interiors, gate paths, moving corridor sequence, and Panj arrival. Strong local visuals do not erase rough distant boundaries, simple background shapes or animation/LOD gaps in other sequences.

At the visual gate use the owner's reference in five categories: composition and depth (25), forms and scale (25), material and ground contact (20), light coherence (15), and local environmental detail/temporal consistency (15). Missing views and motion tests are not a pass. Judge graphics first; the optimization pass follows once the selected appearance is independently accepted.

The native Settings visit/return and lighting checks passed 22/22 each. The
127-cell exterior collision fingerprint matched the base exactly. All 145
fence contacts and 40/40 gate/road support samples passed. The daylight
shader also compiled and rendered a controlled authored scene in software
Forward Mobile Vulkan. No APK or phone FPS was measured.
