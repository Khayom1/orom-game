# Panj work clothing

These four variants use the existing Kamol character, UVs, skin and original fabric folds. They are derivatives of Microsoft Rocketbox Male Adult 01, under the same MIT notices in `assets/characters/LICENSE-MICROSOFT.md` and `assets/characters/LICENSE-CONVERSION.md`. The pharmacy assistant wears a light dispensary jacket with a green collar and pen; the orderly wears blue scrubs; grocery and bazaar workers wear different bib aprons. No real-world badges or organizations are represented.

To rebuild the role artwork with Pillow and NumPy, run `python tools/bake_panj_workwear.py` on a hydrated source checkout. No downloads or services run at game time. Overrides are loaded by role on appearance, not for every district character. The one-surface handheld items are original low-poly geometry. All cloth and tools are presentation-only and non-interactive.
