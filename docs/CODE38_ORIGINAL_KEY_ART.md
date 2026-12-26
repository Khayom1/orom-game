# Original VEYLROAD title artwork

Ten original generated illustrations, inspired by the game's Panj and
Yozgand open-world setting, replace the gameplay screenshots and 3D
showroom in the title/loading slideshow. They show the bazaar, village lane, intertown road, town at dusk, school van, garage, irrigation, family courtyard, town centre and rainy road. These are concept art, not
screenshots or claims about the real map or final game graphics. No outside
game images, logos, fonts or audio were imported.

The ten near-1600 × 900 WebP source textures total 2,847,774 bytes. Older native
screenshots are preserved in the repository but no longer selected by the
title or its export closure. The two texture-rect layers crossfade, with slow bounded pan/zoom and a shuffled bag covering all ten once per cycle, never immediately repeating, and release their textures when the title is hidden. There is no active 3D
showroom on the title, reducing competing rendering and resource load.

The saved-game menu now uses a triangle Play icon for Continue (Идома)
and a plus-in-circle icon for New Game (Оғози нав). Both controls remain
native buttons; saved-world confirmation and existing settings are retained.

Godot 4.6.3 headless verified 194 menu checks including all ten actual
artwork textures, their identification, touch targets, labels, icon assets,
save confirmation and slideshow transition. The separate lifetime test passed 37 checks including 4,800 simulated transition intervals, shuffled bag uniqueness and audio lifetime. Physical Android appearance,
resource use and frame rate are not certified by headless tests.
