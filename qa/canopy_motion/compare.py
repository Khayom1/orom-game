"""Compare the directly saved Godot images. Requires Pillow and NumPy; does not synthesize gameplay art."""
from pathlib import Path
import argparse, hashlib, json
import numpy as np
from PIL import Image
parser=argparse.ArgumentParser()
parser.add_argument("renders",type=Path)
parser.add_argument("--save",type=Path)
args=parser.parse_args()
def load(label):
    return np.array(Image.open(args.renders/(label+'.png')).convert('RGB'),dtype=np.int16)
def delta(lhs,rhs):
    a=np.abs(lhs-rhs).max(axis=2)
    return {'pixels_changed':int(np.count_nonzero(a)),'pixels_over_8':int(np.count_nonzero(a>8)),'max_channel_difference':int(a.max())}
m={};bound=2
for cam in ('near','distant'):
    original=load(cam+'-stock');rest=load(cam+'-calm')
    m[cam]={'static':delta(original,rest),'pressure':delta(original,load(cam+'-pressure')),'phases':{}}
    assert m[cam]['static']['max_channel_difference']<=bound, m[cam]['static']
    assert m[cam]['pressure']['pixels_changed']==0, m[cam]['pressure']
    for phase in (1,3,5):
        current=load(cam+'-wind-'+str(phase))
        group=m[cam]['phases'][str(phase)]={'vs_calm':delta(rest,current)}
        if cam=='distant':
            assert group['vs_calm']['pixels_changed']==0,group
        else:
            root_pixels=np.any(rest[290:]!=rest[-1,0],axis=2)
            group['lower_region_over_8']=delta(current[290:],rest[290:])['pixels_over_8']
            group['lower_region_subject_pixels']=int(np.count_nonzero(root_pixels))
            assert group['lower_region_over_8']==0 and group['lower_region_subject_pixels']>500,group
            assert group['vs_calm']['pixels_over_8']>100,group
print(json.dumps(m,indent=2))
if args.save: args.save.write_text(json.dumps(m,indent=2)+'\n')
