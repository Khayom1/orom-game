# J4-012 Tajik UI source coverage expansion

Ten pinned UI-facing or status-producing files beyond J4-001's Settings panel and phone-UI sources. Locations and exact source SHA-256 accompany candidates. Review glossary flags competing forms; similar strings can intentionally differ by grammatical context. This is not exhaustive recognition of dynamic labels nor a diagnosis of missing translations. Font evidence refers only to the supplied legally available system font; no font or third-party data redistributed, no in-engine claim. No stock sources changed.

Run `python3 tools/jarvis4/j4-012-tajik-ui-coverage/audit.py --repo . --font /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf` (fontTools needed only for the selected font) and `PYTHONDONTWRITEBYTECODE=1 python3 tests/jarvis4/j4-012-tajik-ui-coverage/test_audit.py -v`.
