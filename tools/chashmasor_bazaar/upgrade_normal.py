"""Add the authored heightmap-derived tangent normal to the *existing* near asset.

No change to old bufferViews, vertices, indices, color/roughness textures,
UVs, collider data or far model. Original market author already derived this
height field in appearance.art; use full 2048 resolution and lossless WebP.
"""
import argparse, hashlib, io, json, struct
from pathlib import Path
from PIL import Image
from build import atlas
from appearance import art
def read_glb(path):
    raw=path.read_bytes()
    magic,version,total=struct.unpack_from('<4sII',raw)
    assert magic==b'glTF' and version==2 and total==len(raw)
    n,t=struct.unpack_from('<II',raw,12);assert t==0x4e4f534a
    j=json.loads(raw[20:20+n]); m,t=struct.unpack_from('<II',raw,20+n);assert t==0x004e4942
    return j,bytearray(raw[28+n:28+n+m])
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('near',type=Path)
    p.add_argument('--font',type=Path,default=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'))
    args=p.parse_args()
    j,b=read_glb(args.near); old_data=bytes(b); old_views=json.loads(json.dumps(j['bufferViews']))
    assert len(j['materials'])==1 and 'normalTexture' not in j['materials'][0]
    _,normal,_=art(atlas(args.font),args.font); assert normal.size==(2048,2048)
    tex=io.BytesIO();normal.save(tex,'WEBP',lossless=True,method=4)
    payload=tex.getvalue()
    b.extend(b'\0'*(-len(b)%4))
    index=len(j['bufferViews'])
    j['bufferViews'].append(dict(buffer=0,byteOffset=len(b),byteLength=len(payload)))
    b.extend(payload)
    j['images'].append(dict(name='Bazaar_surface_relief',mimeType='image/webp',bufferView=index))
    j['textures'].append(dict(extensions={'EXT_texture_webp':{'source':len(j['images'])-1}}))
    j['materials'][0]['normalTexture']=dict(index=len(j['textures'])-1,scale=.63)
    # Existing views and bytes remain untouched.
    assert j['bufferViews'][:-1]==old_views and b[:len(old_data)]==old_data
    j['buffers'][0]['byteLength']=len(b);b.extend(b'\0'*(-len(b)%4))
    js=json.dumps(j,separators=(',',':'),ensure_ascii=False).encode();js+=b' '*(-len(js)%4)
    raw=struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(b),len(js),b'JSON')+js+struct.pack('<I4s',len(b),b'BIN\0')+b
    args.near.write_bytes(raw)
    print(json.dumps(dict(old_buffer_views=len(old_views),old_binary_bytes=len(old_data),new_normal_pixel_size=normal.size,normal_bytes=len(payload),total_bytes=len(raw),sha256=hashlib.sha256(raw).hexdigest())))
if __name__=='__main__':main()
