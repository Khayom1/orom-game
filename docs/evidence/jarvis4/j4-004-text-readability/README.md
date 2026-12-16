# J4-004: text scaling and contrast fixtures

Pinned OROM Settings labels, extracted by key and line from baseline b4b69a392ca76e466fcdce5cdce02d6bed38a5a1. The harness measures actual glyph advances (Pillow/FreeType), wraps at word boundaries, flags unbreakable overflow and height overflow, and checks 100/125/150/200% against 150×48 and 240×72 standalone fixtures. It checks a supplied existing font's cmap and sample light/dark contrast; these sizes and colors are fixtures, not evidence of production geometry or Godot rendering. No fonts vendored; original OROM code, using installed Pillow, fontTools and a user-supplied licensed/system font.

Run `python3 tools/jarvis4/j4-004-text-readability/readability.py --font /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf`. Run `PYTHONDONTWRITEBYTECODE=1 python3 tests/jarvis4/j4-004-text-readability/test_readability.py -v`; optional OROM_FIXTURE_FONT overrides the fixture font. No integrated theme edits or physical device tests.
