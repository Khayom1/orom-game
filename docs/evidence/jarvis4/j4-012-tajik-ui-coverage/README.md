# J4-012 Tajik UI source coverage expansion

The standalone audit now reads 17 exact Godot sources from baseline #90, commit
`b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, using Git object bytes, not the working
tree. The original ten files still supply 144 candidates; the seven additional
files supply 76. Settings panel and phone-UI sources are still excluded from
this package because J4-001 already targets them. No game, asset or runtime
font files changed.

| Additional source | Candidate context | Rows |
| --- | --- | ---: |
| `game/vehicle_directory.gd` | Vehicle directory, access, descriptions and availability | 15 |
| `game/product_world.gd` | Vehicle interactions and player-facing status/denials | 15 |
| `game/shared_objects.gd` | Shared-object interaction and host status | 13 |
| `game/climate.gd` | Weather descriptions | 7 |
| `game/bird.gd` | Bird name, interaction and observation responses | 8 |
| `game/npc.gd` | Conversation interaction label | 1 |
| `game/rural_life.gd` | Rural service prompts and responses | 17 |

## Evidence and validation

`baseline.json` records all 220 candidate occurrences with path, source
line and NFC result, plus each source's SHA-256 and count. Ten original source
hashes and 144 rows are unchanged. All 220 rows are NFC. The bounded glossary
still flags four connection forms and two solo-play forms for contextual human
review, not automatic replacement. The new shared-object results add two
references for `пайваст қатъ шуд`. Other wording, spelling and grammar have
not been assessed comprehensively.

Font evidence is a character-map check against the locally available DejaVu Sans
fixture (exact SHA-256 recorded). It found no missing characters among observed
Cyrillic and all 12 prescribed uppercase/lowercase Tajik special letters, even
when a letter was not observed. No font is included in the package.

From the repository root with Python 3 and Git:

```sh
python3 -B tools/jarvis4/j4-012-tajik-ui-coverage/audit.py --repo . \
  --font /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
python3 -B tests/jarvis4/j4-012-tajik-ui-coverage/test_audit.py -v
sha256sum -c docs/evidence/jarvis4/j4-012-tajik-ui-coverage/SHA256SUMS
```

The font check needs `fontTools`; omit `--font` for static text checks only
(the report marks font fields null). For a staged copy, set `OROM_AUDIT_REPO`
to the checkout holding the pinned commit when running tests. Set
`OROM_FIXTURE_FONT` to use a different local font for the tests; the exact
fixture replay test is skipped if that font's bytes do not match the snapshot.

## Scope limits

This is a lexical inventory of quoted source text containing visible Cyrillic
characters, not a GDScript parser or an inventory of every string a player sees.
A candidate can be a static label, message fragment, or internal string. The
audit does not assemble dynamic text, recognize literals containing Cyrillic only
via source escapes, enumerate English-only strings, or scan unlisted scripts,
terrain signs, scenes, data assets or translations. It does not test Godot's
actual font selection, fallback, shaping, or rendering on a device.
