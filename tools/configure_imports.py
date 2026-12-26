#!/usr/bin/env python3
from pathlib import Path
import re
root = Path(__file__).resolve().parents[1] / 'assets'
for file in root.rglob('*.import'):
    if not file.name.lower().endswith(('.jpg.import', '.jpeg.import', '.png.import', '.webp.import')):
        continue
    if not any(folder in file.parts for folder in ('visual', 'characters', 'wildlife', 'surfaces')):
        continue
    # These authored imports deliberately keep the character colour maps
    # lossless. Changing them also invalidates exact-source soak evidence.
    if file.relative_to(root).as_posix() in {
        'characters/textures/kamol_m002_body_color.png.import',
        'characters/textures/player_m017_body_color.png.import',
        'characters/textures/player_m017_head_color.png.import',
    }:
        continue
    text = file.read_text()
    # Sky gradients suffer visibly from ETC2 blocks. Keep panoramic skies lossless
    # (4K default is ~32 MiB before mipmaps); normal/surface maps use GPU compression.
    mode = 0 if file.name.startswith(('panorama_', 'cloud_field')) else 2
    text = re.sub(r'^compress/mode=.*$', f'compress/mode={mode}', text, flags=re.M)
    text = re.sub(r'^mipmaps/generate=.*$', 'mipmaps/generate=true', text, flags=re.M)
    if '_normal' in file.name:
        text = re.sub(r'^compress/normal_map=.*$', 'compress/normal_map=1', text, flags=re.M)
    file.write_text(text)
