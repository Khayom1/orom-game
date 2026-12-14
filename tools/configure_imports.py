#!/usr/bin/env python3
from pathlib import Path
import re
root = Path(__file__).resolve().parents[1] / 'assets/visual'
for file in root.glob('*.jpg.import'):
    text = file.read_text()
    text = re.sub(r'^compress/mode=.*$', 'compress/mode=2', text, flags=re.M)
    text = re.sub(r'^mipmaps/generate=.*$', 'mipmaps/generate=true', text, flags=re.M)
    if 'ground_normal' in file.name:
        text = re.sub(r'^compress/normal_map=.*$', 'compress/normal_map=1', text, flags=re.M)
    file.write_text(text)
