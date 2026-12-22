# Ёзғанд: night lighting and real fixtures

In the private village visit, night uses a lower ambient fill (.19 → .13) and
12% of the authored directional specular response. Diffuse moonlight, the sky,
fog, torch and local lights are retained. Day and dusk restore the original
specular scale; the default world is not affected.

The mosque's existing threshold highlight now follows its authored
`HallPracticalB` visibility and energy and uses its camera-distance fade.
It is not driven by the player's torch or a similar-looking other light.
The fix adds no mesh, light, shadow pass or texture. An off fixture omits the
existing two-triangle highlight.

## Evidence

- Godot 4.6.3 Linux OpenGL Compatibility (software), matched gate and street
  views: four day/dusk PNGs exactly unchanged. The night gate and street
  retained 279/309 draws and 181786/197899 primitives respectively.
- One fixed ordinary facade sample at x=793–817, y=268–287 in the 1008×630
  street frames: median BT.709 8-bit luminance 70.5 → 58.4 at night, with
  daytime/dusk unchanged. The gate still gained a strong localized lift
  from the real torch; the distant wall did not respond to it.
- Targeted authored mosque proof: with the Hall practical off, the
  source-bound highlight and manually hidden highlight images match,
  with and without the personal torch. At the example fixed camera the
  previously orphaned highlight affected 9,784 pixels by >3 RGB levels.
- The native Settings day/dusk/night/torch/return check passed 18/18.
  This is not physical Galaxy A35 or whole-village visual acceptance.
