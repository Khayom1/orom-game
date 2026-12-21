"""Re-use an empty UV column of the OROM-owned native clinic rather than enlarging the atlas or adding surfaces."""
from __future__ import annotations
import io, json, os, pathlib, shutil, struct, subprocess, sys, tempfile
import numpy as np
from PIL import Image,ImageDraw,ImageFont,JpegImagePlugin
NORMAL='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
BOLD='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
META={ (0,2):('ҚАБУЛ',.56/.34), (1,2):('ИНТИЗОРӢ',.54/.34), (2,2):('ҲОҶАТХОНА',.70/.34), (3,2):('ДАСТШӮЯК',.58/.32), (4,2):('ЁРИИ АВВАЛ',.70/.44) }
def board(w,h,title,subtitle='',outside=False):
    # Draw at physical proportions before mapping to the authored square label UVs.
    s=3;w*=s;h*=s
    a=np.zeros((h,w,3),dtype='uint8');y,x=np.mgrid[0:h,0:w]
    tone=(np.cos(2*np.pi*y/max(1,h)*.68)*2.5+np.cos(2*np.pi*x/w)*1.5)
    for i,c in enumerate((21,64,72) if outside else (40,72,73)):
        a[:,:,i]=np.clip(c+tone,0,255)
    im=Image.fromarray(a);d=ImageDraw.Draw(im)
    stroke=max(2,round(h*(.024 if outside else .028)))
    ink='#fff8dc';muted='#cfddd0'
    d.rounded_rectangle((stroke*1.7,stroke*1.7,w-stroke*1.7-1,h-stroke*1.7-1),radius=stroke*2,outline=muted,width=max(1,stroke//2))
    def fit(t,lim,y0,maximum,file,color):
        px=max(10,int(maximum))
        while True:
            f=ImageFont.truetype(file,px);bb=d.textbbox((0,0),t,font=f)
            if (bb[2]-bb[0]<=lim and bb[3]-bb[1]<=h*.70) or px<12:break
            px-=1
        xx=(w-bb[2]+bb[0])/2-bb[0];yy=y0-(bb[3]-bb[1])/2-bb[1]
        d.text((round(xx),round(yy)),t,font=f,fill=color)
    if outside:
        fit(title,w*.87,h*.412,h*.55,BOLD,ink)
        fit(subtitle,w*.67,h*.774,h*.273,BOLD,muted)
        b=max(1,round(h*.017))
        for cx in [w*.035,w*.965]:
            for cy in [h*.21,h*.79]:
                d.ellipse((cx-b,cy-b,cx+b,cy+b),fill='#aec0bc')
    else:
        fit(title,w*.84,h*.50,h*.50,BOLD,ink)
    return im.resize((round(w/s),round(h/s)),Image.Resampling.LANCZOS)
def author(p,out):
    blob=p.read_bytes();assert blob[:4]==b'glTF';n=struct.unpack_from('<I',blob,12)[0];g=json.loads(blob[20:20+n]);data=bytearray(blob[28+n:])
    def arr(i):
        a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];dt={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']];c={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']];k=np.dtype(dt).itemsize
        return np.ndarray((a['count'],c),dtype=dt,buffer=data,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',k*c),k))
    assert g['images'][0]['mimeType']=='image/jpeg' and len(g['meshes'])==3
    iv=g['images'][0]['bufferView'];v=g['bufferViews'][iv];start=v.get('byteOffset',0);old_img=bytes(data[start:start+v['byteLength']])
    old=Image.open(io.BytesIO(old_img)).convert('RGB');assert old.size==(960,960)
    atlas=old.copy()
    # Retire only the UVs on the two existing front faces; geometry/winding/collision remain identical.
    changed=[]
    for node in g['nodes']:
        for prim in g['meshes'][node['mesh']]['primitives']:
            if prim.get('material',0)!=0:continue
            iu=prim['attributes']['TEXCOORD_0'];raw=arr(iu);a=g['accessors'][iu];assert a['normalized'] and a['componentType']==5123
            uv=raw.astype('float64')/65535;ix=arr(prim['indices']).reshape(-1,3);cell=np.floor(uv[ix].mean(axis=1)*5).astype(int)
            assert not np.any(np.all(cell==[4,3],axis=1)), 'new content collided with occupied cell'
            ulo=uv[ix].min(axis=1)*960;uhi=uv[ix].max(axis=1)*960
            assert not np.any((ulo[:,0]<752)&(uhi[:,0]>592)&(ulo[:,1]<368)&(uhi[:,1]>208)), 'old unused badge was unexpectedly sampled'
            if node['name']=='yard':
                # The old plate was partially submerged in the street wall: its
                # visible face z=-.108 sat behind the wall's z=0 front and coping.
                # Mount its original backing and face on the wall below the cap,
                # keeping the projection just 22 mm, out of the gate passage.
                posid=prim['attributes']['POSITION'];pos=arr(posid);assert pos.dtype==np.dtype('<f4')
                coords=pos[ix]
                within=np.all((coords>=[1.76,1.35,-.19])&(coords<=[3.39,1.79,-.1]),axis=(1,2))
                plate=within&(np.all(cell==[0,3],axis=1)|np.all(cell==[4,4],axis=1))
                assert int(plate.sum())==14,'original gate plaque/backing geometry changed'
                pts=np.unique(ix[plate]);assert not set(pts).intersection(ix[~plate].ravel())
                original_pos=pos[pts].copy();back=original_pos[:,2].min()
                pos[pts,0]=original_pos[:,0]+.20;pos[pts,1]=original_pos[:,1]-.39
                pos[pts,2]=(original_pos[:,2]-back)*.28+.001
                assert pos[pts,1].max()<1.414 and pos[pts,2].max()<.023 and pos[pts,2].min()>0.
                if 'min' in g['accessors'][posid]:g['accessors'][posid]['min']=pos.min(axis=0).tolist()
                if 'max' in g['accessors'][posid]:g['accessors'][posid]['max']=pos.max(axis=0).tolist()
            use=np.all(cell==[4,4],axis=1)
            if not use.any():continue
            assert node['name'] in ('shell','yard') and use.sum()==2
            ids=np.unique(ix[use]);assert not set(ids).intersection(ix[~use].ravel())
            q=uv[ids];lo,hi=q.min(axis=0),q.max(axis=0);norm=(q-lo)/(hi-lo);u,vv=norm.T
            # Rotated 368x80 source area, 8+ pixels of apron from adjacent allocated material.
            px=800+(1-vv)*80;py=584+u*368
            raw[ids]=np.rint(np.stack((px,py),axis=1)/960*65535).astype('<u2')
            if 'min' in a:a['min']=raw.min(axis=0).astype(int).tolist()
            if 'max' in a:a['max']=raw.max(axis=0).astype(int).tolist()
            changed.append((node['name'],len(ids),(hi-lo)*960))
    assert len(changed)==2
    # An eight-texel gutter around the newly used area avoids mipmap bleed. No visible non-sign pixels repainted.
    sign=board(368,80,'Бунгоҳи тиббӣ','ЁЗҒАНД',True).transpose(Image.Transpose.ROTATE_270)
    atlas.paste(Image.fromarray(np.pad(np.array(sign),((8,8),(8,8),(0,0)),mode='edge')),(792,576))
    # Retire a genuinely unused duplicate sign, leaving its outer 16-pixel
    # edge/padding untouched. Per-block averages keep the coarse mip appearance.
    oldbadge=np.array(atlas.crop((592,208,752,368)));avg=oldbadge.reshape(10,16,10,16,3).mean(axis=(1,3)).round().astype(np.uint8)
    atlas.paste(Image.fromarray(np.repeat(np.repeat(avg,16,axis=0),16,axis=1)),(592,208))
    for (u,v),(title,ratio) in META.items():
        physical=board(round(192*ratio),192,title)
        atlas.paste(physical.resize((192,192),Image.Resampling.LANCZOS),(u*192,v*192))
    # Copy only the six edited MCU-aligned blocks into the original JPEG. Outside
    # the new sign row and strip, even the original quantized JPEG coefficients
    # remain exactly intact. Avoid adding new textures or a second lossy pass.
    binary=os.environ.get('OROM_JPEGTRAN') or shutil.which('jpegtran')
    if not binary: raise RuntimeError('jpegtran from libjpeg-turbo required')
    with tempfile.TemporaryDirectory() as tmp:
        tp=pathlib.Path(tmp); original=tp/'orig.jpg';original.write_bytes(old_img)
        guide=Image.open(io.BytesIO(old_img))
        prepared=tp/'prepared.jpg'
        atlas.save(prepared,'JPEG',qtables=guide.quantization,subsampling=JpegImagePlugin.get_sampling(guide),optimize=True)
        prior=original
        for id,(sw,sh,x0,y0) in enumerate([(960,192,0,384),(112,384,784,576),(160,160,592,208)]):
            crop=tp/f'crop{id}.jpg';next_file=tp/f'out{id}.jpg'
            subprocess.run([binary,'-copy','none','-crop',f'{sw}x{sh}+{x0}+{y0}','-outfile',str(crop),str(prepared)],check=True)
            subprocess.run([binary,'-copy','none','-optimize','-drop',f'+{x0}+{y0}',str(crop),'-outfile',str(next_file),str(prior)],check=True)
            prior=next_file
        new_img=prior.read_bytes()
        decoded=np.array(Image.open(io.BytesIO(new_img)).convert('RGB'));original_rgb=np.array(old)
        # Chroma interpolation can touch one neighboring scanline beyond a replaced MCU.
        keep=np.ones((960,960),dtype=bool);keep[382:578,:]=False;keep[574:,782:898]=False;keep[206:370,590:754]=False
        assert np.array_equal(decoded[keep],original_rgb[keep]),'non-target JPEG pixels changed'
    # Glass is a dielectric: no metallic tint on reflections. Retain the old alpha to preserve interior visibility.
    glass=g['materials'][1];assert glass['name']=='WindowGlass'
    glass['pbrMetallicRoughness']['metallicFactor']=0.0
    glass['pbrMetallicRoughness']['roughnessFactor']=.16
    # Rebuild packed buffer views from their unmodified original bytes unless the sole revised atlas.
    merged=bytearray()
    for i,bv in enumerate(g['bufferViews']):
        bb=new_img if i==iv else bytes(data[bv.get('byteOffset',0):bv.get('byteOffset',0)+bv['byteLength']])
        while len(merged)%4:merged.append(0)
        bv['byteOffset']=len(merged);bv['byteLength']=len(bb);merged.extend(bb)
    g['buffers'][0]['byteLength']=len(merged)
    while len(merged)%4:merged.append(0)
    js=json.dumps(g,ensure_ascii=False,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
    out.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(js)+len(merged))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(merged),b'BIN\0')+merged)
    print('sign UVs',[(a,b,c.round(1).tolist()) for a,b,c in changed],'atlas source bytes',len(old_img),'→',len(new_img),'GLB bytes',len(blob),'→',out.stat().st_size)
if __name__=='__main__':author(pathlib.Path(sys.argv[1]),pathlib.Path(sys.argv[2]))
