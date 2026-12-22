"""Prepare just the game's driver and sit-down clips, using its pinned build inputs."""
import sys
from pathlib import Path
import subprocess

studio = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(studio.parents[1] / 'tools'))
import fetch_character as people

people.OUT = studio / 'out' / 'actor'
people.OUT.mkdir(exist_ok=True, parents=True)
sources = people.SOURCES
entry = sources['build_inputs']['decoder']
decoder = people.download(entry['url'], entry['file'], entry['sha256'], entry['bytes'])


def decode(meta, folder=''):
    src = people.download(sources['page_base'] + folder + meta['file'], meta['file'],
                          meta['sha256'], meta['bytes'])
    out = people.OUT / ('decoded-' + meta['file'])
    subprocess.run(['node', str(people.ROOT / 'tools/decode_character.mjs'),
                    str(src), str(out), str(decoder)], check=True)
    return people.load_glb(out)


actor = next(m for m in sources['models'] if m['name'] == 'player')
motion = next(m for m in sources['animations'] if m.get('skeleton') == 'male')
# Upstream now serves a revised MIT animation library. Pin only this isolated study.
motion = dict(motion, bytes=1532740, sha256='a561be52345e83d78f624c2ddc633feffb0c569a84cb0c4675c9666564dca887')
people.CACHE = people.OUT / 'cache'
doc, binary = decode(actor)
people.dequantize(doc, binary)
people.extract_textures(doc, binary, 'player')
people.reduce_expressions(doc)
people.merge_animations(doc, binary, decode(motion, 'animations/'), {'sit_down_chair','sit_chair_idle','idle','walk'})
people.save_glb(people.OUT / 'player.glb', *people.compact(doc, binary))
