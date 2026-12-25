"""Pack public CC0 source, no network. Pass directory with 1k 'release_*.jpg' from SOURCES.md."""
import argparse,hashlib
from pathlib import Path
from PIL import Image
p=argparse.ArgumentParser();p.add_argument('source',type=Path);p.add_argument('out',type=Path);a=p.parse_args()
def read(name):
    return Image.open(a.source/('release_'+name+'.jpg'))
normal=read('nor_gl').convert('RGB')
r,g,_=normal.split()
# Mip-filter the geometric slopes in linear/encoded-normal space, not sRGB.
maps=[r,g,read('diff').convert('L'),read('rough').convert('L')]
out=Image.merge('RGBA',[im.resize((512,512),Image.Resampling.LANCZOS) for im in maps])
out.save(a.out,'WEBP',lossless=True,method=6,exact=True)
print(a.out, hashlib.sha256(a.out.read_bytes()).hexdigest())
# Preserve original full-size cedar asset and its import settings elsewhere.
# Separate filtered grayscale tile for this façade use only.
cedar=Path(__file__).resolve().parents[2]/'assets/surfaces/japanese_cedar_planks.jpg'
board=cedar if cedar.exists() else None
if board is not None:
    gable=a.out.with_name('gable_boards.webp')
    Image.open(board).convert('L').resize((384,384),Image.Resampling.LANCZOS).save(gable,'WEBP',lossless=True,method=6)
    print(gable,hashlib.sha256(gable.read_bytes()).hexdigest())
