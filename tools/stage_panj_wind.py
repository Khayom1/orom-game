"""Stage the verified optional masked vegetation GLB without modifying the art export."""
import argparse,hashlib,json,shutil
from pathlib import Path
from verify_panj_wind_glb import verify

def main():
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument('base',type=Path)
    a.add_argument('output',type=Path)
    args=a.parse_args()
    source=Path(__file__).resolve().parents[1]/'geo/detail/wind/Panj_Vegetation.glb'
    content=source.read_bytes()
    sha=hashlib.sha256(content).hexdigest()
    if sha!='694194c0786e908a4ec357263f6714aa5c218ddf1a74acef9d3a1d59c6903471':
        raise RuntimeError('Wind vegetation source hash does not match the checked GLB')
    verify(source)
    m=json.loads((args.base/'panj_scene.json').read_text(encoding='utf-8'))
    rows=m['outputs']
    if sum(row['file']=='Panj_Vegetation.glb' for row in rows)!=1:raise RuntimeError('Missing original vegetation layer')
    for row in rows:
        fn=args.base/row['file']
        if fn.parent!=args.base or hashlib.sha256(fn.read_bytes()).hexdigest()!=row['sha256']:
            raise RuntimeError(f'Input checksum mismatch: {row["file"]}')
    args.output.mkdir(parents=True,exist_ok=False)
    for row in rows:
        name=row['file']
        if name=='Panj_Vegetation.glb':
            row['sha256']=sha
            (args.output/name).write_bytes(content)
        else:shutil.copyfile(args.base/name,args.output/name)
    m['vegetation_wind_uv1']={'contract':'TEXCOORD_1.x normalized grass root/height','editor_setup_required':True}
    (args.output/'panj_scene.json').write_text(json.dumps(m,indent=2)+'\n',encoding='utf-8')
    print(f'Verified wind-capable art staging: {args.output}')

if __name__=='__main__':main()
