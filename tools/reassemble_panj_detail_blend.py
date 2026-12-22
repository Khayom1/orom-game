"""Reassemble the documented two Git blobs into the exact reviewed Blender file."""
import argparse,hashlib
from pathlib import Path

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('output',type=Path)
    a=p.parse_args()
    assets=Path(__file__).resolve().parents[1]/'geo'/'detail'
    dst=a.output.resolve()
    if dst.suffix.lower()!='.blend' or dst.exists():
        raise ValueError('Choose a new .blend path (the base scene will not be replaced)')
    tmp=dst.with_suffix('.blend.assembling')
    created=False
    try:
        with tmp.open('xb') as out:
            created=True
            for i,sha in enumerate(('6b09044e66f2a2c538bed272635f9b45318dd95c669465f0cd0a851fa31703c9',
                                    '201d76b76642345d2939ce9379d4e9a5a58142c236a54a8116af5ba022aefec8')):
                b=(assets/f'Scene.part-{i}').read_bytes()
                if hashlib.sha256(b).hexdigest()!=sha:raise RuntimeError(f'Scene part {i} failed its digest')
                out.write(b)
        if hashlib.sha256(tmp.read_bytes()).hexdigest()!='d450ba3ffbfbc3da86c52a9e7dff0c08a13269d43259101d0ea309751196f3bb':
            raise RuntimeError('Complete Blender scene failed digest')
        tmp.rename(dst)
    except Exception:
        if created and tmp.is_file():tmp.unlink()
        raise
    print(dst)
if __name__=='__main__':main()
