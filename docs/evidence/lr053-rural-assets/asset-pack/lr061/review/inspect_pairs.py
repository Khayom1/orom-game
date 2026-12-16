"""Independent review for the OROM orchard GLB pairs and the five LR-061 groups.
Run python3 inspect_pairs.py assets/rural/reference_pack_lr053/lr061/{orchard,riverside,stone,timber,props,materials}. Python/Numpy/Pillow.
No Blender, Godot or native slot. Mesh-only orthographic silhouettes, not renders.
"""
from collections import Counter
from pathlib import Path
import hashlib, json, math, struct, sys
import numpy as np
from PIL import Image, ImageDraw

def require(test, message):
    if not test: raise ValueError(message)

def glb(raw, atlas=None):
    """Read the constrained, self-contained static mesh subset used in this pack."""
    require(len(raw)>32 and len(raw)%4==0, 'size')
    magic, ver, size, n, typ = struct.unpack_from('<4sIII4s',raw)
    require((magic,ver,size,typ)==(b'glTF',2,len(raw),b'JSON') and n%4==0 and n+28<=size, 'container')
    j=json.loads(raw[20:20+n])
    k,typ=struct.unpack_from('<I4s',raw,n+20)
    buf=memoryview(raw)[n+28:]
    require(typ==b'BIN\0' and len(buf)==k and len(j['buffers'])==1, 'BIN')
    require(j['asset']['version']=='2.0' and not {'animations','skins','extensionsUsed','extensionsRequired','cameras'}.intersection(j),'external or animated data')
    require(set(j['buffers'][0])=={'byteLength'} and 0<=k-j['buffers'][0]['byteLength']<=3, 'buffer')
    require(all(len(j[t])==1 for t in ('meshes','nodes','scenes','materials')), 'one mesh/material')
    require(j.get('scene',0)==0 and j['scenes'][0]['nodes']==[0] and j['nodes'][0]['mesh']==0 and set(j['nodes'][0])<={'name','mesh','extras'},'identity')
    primitives=j['meshes'][0]['primitives']
    require(len(primitives)==1 and primitives[0].get('mode',4)==4 and primitives[0]['material']==0,'one TRIANGLES')
    pr=primitives[0]; m=j['materials'][0]
    require(m.get('alphaMode','OPAQUE')=='OPAQUE' and not m.get('doubleSided') and not ('targets' in pr or 'extensions' in pr),'opaque static')
    require(set(pr['attributes'])=={('TEXCOORD_0' if atlas else 'COLOR_0'),'NORMAL','POSITION'},'attribute set')
    if not atlas: require(not {'images','textures','samplers'}.intersection(j),'unexpected texture')
    def data(a,kind,typ):
        acc=j['accessors'][a]; view=j['bufferViews'][acc['bufferView']]; offset=view.get('byteOffset',0)+acc.get('byteOffset',0)
        require(acc['componentType']==kind and acc['type']==typ and view['buffer']==0 and 'sparse' not in acc,'accessor type')
        width={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[typ]; dtype=np.dtype({5121:'u1',5123:'<u2',5126:'<f4'}[kind])
        stride=view.get('byteStride',width*dtype.itemsize)
        start=offset; end=start+stride*(acc['count']-1)+width*dtype.itemsize
        require(acc['count']>0 and stride>=width*dtype.itemsize and offset%dtype.itemsize==0 and 0<=view.get('byteOffset',0)<=start<end<=view.get('byteOffset',0)+view['byteLength']<=j['buffers'][0]['byteLength'],'accessor bounds')
        out=np.ndarray((acc['count'],width),dtype=dtype,buffer=buf,offset=offset,strides=(stride,dtype.itemsize))
        if 'min' in acc: require(np.allclose(out.min(0),acc['min'],atol=1e-6,rtol=1e-6),'minimum')
        if 'max' in acc: require(np.allclose(out.max(0),acc['max'],atol=1e-6,rtol=1e-6),'maximum')
        return out
    a=pr['attributes']
    pos=data(a['POSITION'],5126,'VEC3').astype('f8'); norm=data(a['NORMAL'],5126,'VEC3').astype('f8')
    if atlas:
        uv=data(a['TEXCOORD_0'],5126,'VEC2').astype('f8')
        require(len(uv)==len(pos) and np.isfinite(uv).all(),'UV shape')
    else:
        color=data(a['COLOR_0'],5121,'VEC4')
        require(len(color)==len(pos) and (color[:,3]==255).all() and j['accessors'][a['COLOR_0']].get('normalized'),'colors')
    idx=data(pr['indices'],5123,'SCALAR').ravel()
    require(idx.size%3==0 and len(pos)==len(norm) and np.array_equal(np.unique(idx),np.arange(len(pos))),'counts, index range and coverage')
    require(np.isfinite(pos).all() and np.max(np.abs(np.linalg.norm(norm,axis=1)-1))<2e-5,'positions, normals')
    faces=idx.reshape(-1,3); tri=pos[faces]
    if atlas:
        png,cell=atlas
        require(len(j['images'])==1 and j['textures']==[{'sampler':0,'source':0}],'texture references')
        require(j['samplers']==[dict(magFilter=9729,minFilter=9729,wrapS=33071,wrapT=33071)],'linear clamp sampler')
        im=j['images'][0]
        require(im.get('mimeType')=='image/png' and 'uri' not in im,'embedded PNG')
        view=j['bufferViews'][im['bufferView']]
        offset=view.get('byteOffset',0)
        require(view['buffer']==0 and bytes(buf[offset:offset+view['byteLength']])==png,'embedded atlas mismatch')
        xy=uv*256-np.array(cell)
        require(np.min(xy)>=8.5 and np.max(xy)<=119.5,'UV core')
        # Pixel-center bilinear footprint cannot cross a cell edge through three halvings.
        for down in (1,2,4,8):
            ij=np.floor(xy/down-.5)
            require(np.min(ij)>=0 and np.max(ij)+1<128/down,'cross-cell UV footprint')
        d=xy[faces[:,1:]]-xy[faces[:,:1]]
        require(np.min(np.abs(np.linalg.det(d)))>1.e-6,'UV area')
    cr=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
    require(np.min(np.linalg.norm(cr,axis=1))>1.e-9,'degenerate triangle')
    require(np.all((cr*norm[faces].sum(1)).sum(1)>0),'normal or winding')
    # Closed, oriented triangle soups; match split-vertex seams by exact positions.
    pts, ix = np.unique(pos,axis=0,return_inverse=True)
    vi=ix.reshape(-1)[faces]
    edges=Counter(zip(vi.ravel().tolist(), np.roll(vi,-1,axis=1).ravel().tolist()))
    require(all(edges[b,a]==count for (a,b),count in edges.items()),'open shell')
    lo=pos.min(0); hi=pos.max(0)
    require(-.05 <= lo[1] <= .012 and lo[0]<0<hi[0] and lo[2]<0<hi[2] and .025<=hi[1]<=16,'ground and dimensions')
    return pos, faces, m

def clipped_points(pos,faces,lo,hi):
    """All vertices of triangles clipped to a horizontal slab, incl. cut edges."""
    points=[pos[(pos[:,1]>=lo)&(pos[:,1]<=hi)]]
    edge_a=pos[faces.ravel()];edge_b=pos[np.roll(faces,-1,axis=1).ravel()]
    for y in sorted({lo,hi}):
        cut=((edge_a[:,1]-y)*(edge_b[:,1]-y)) < 0.
        a=edge_a[cut];b=edge_b[cut]
        t=(y-a[:,1])/(b[:,1]-a[:,1])
        points.append(a+t[:,None]*(b-a))
    return np.vstack(points)[:,[0,2]]

def bands(pos,faces):
    out={}
    for a,b in ((1.55,2.00),(1.80,1.80),(1.55,2.10),(0.,2.15)):
        p=clipped_points(pos,faces,a,b)
        if len(p): out[f'{a:.2f}-{b:.2f}']=[round(np.linalg.norm(p,axis=1).max().item(),6),round(np.abs(p).max().item(),6)]
    return out

def ious(pairs):
    """Occupancy IoU, 6 azimuths, 12 degree pitch, common 224 pixel mask."""
    out=[]
    for angle in range(0,180,30):
        a,h=map(math.radians,(angle,12))
        matrix=np.array([[math.cos(a),0.,-math.sin(a)],[math.sin(h)*math.sin(a),-math.cos(h),math.sin(h)*math.cos(a)]])
        coords=[p @ matrix.T for p,f in pairs]
        joined=np.vstack(coords)
        mid=(joined.min(0)+joined.max(0))/2
        scale=212/np.ptp(joined,axis=0).max()
        masks=[]
        for c,(_,f) in zip(coords,pairs):
            px=np.rint((c-mid)*scale+111.5).astype(int)
            img=Image.new('1',(224,224))
            pen=ImageDraw.Draw(img)
            for t in px[f].reshape(-1,6).tolist(): pen.polygon(t,fill=1)
            masks.append(np.asarray(img))
        out.append(round(float(np.count_nonzero(masks[0]&masks[1])/np.count_nonzero(masks[0]|masks[1])),4))
    return out

def verify(folder):
    records={}
    inv=json.loads((folder/'inventory.json').read_bytes())
    if 'atlas' in inv:
        src=folder/'atlas.png'; png=src.read_bytes(); meta=inv['atlas']
        require(len(png)==meta['bytes'] and hashlib.sha256(png).hexdigest()==meta['sha256'],'atlas identity')
        with Image.open(src) as image:
            require(image.mode=='RGB' and image.size==(256,256),'atlas shape')
            rgb=np.array(image)
        cells={tuple(entry['cell_xy']) for entry in inv['assets'].values()}
        require(cells=={(0,0),(0,128),(128,0),(128,128)},'cell partition')
        for x,y in cells:
            tile=rgb[y:y+128,x:x+128]
            core=tile[8:-8,8:-8]
            require(np.array_equal(tile,np.pad(core,((8,8),(8,8),(0,0)),mode='edge')),'atlas extrusion')
    files=sorted(folder.glob('*.glb'))
    require(len(files)>=2 and {f.name for f in files}=={p.name.replace('_near.glb','_'+tier+'.glb') for p in folder.glob('*_near.glb') for tier in ('near','far')},'pairing')
    for path in sorted(folder.glob('*_near.glb')):
        parts=[]; counts=[]; sizes=[]; bounding=[]; materials=[]; slabs=[]; hashes=[]; vertices=[]
        for lod in ('near','far'):
            file=path.with_name(path.name.replace('_near.glb','_'+lod+'.glb'))
            raw=file.read_bytes()
            atlas=(png,inv['assets'][path.name[:-9]]['cell_xy']) if 'atlas' in inv else None
            try: p,f,m=glb(raw,atlas)
            except ValueError as exc: raise ValueError(f'{file.name}: {exc}') from exc
            parts.append((p,f)); counts.append(len(f)); sizes.append(len(raw)); materials.append(m); vertices.append(len(p))
            bounding.append([p.min(0).tolist(),p.max(0).tolist()]); slabs.append(bands(p,f) if p[:,1].max()>1.55 else {}); hashes.append(hashlib.sha256(raw).hexdigest())
        require(counts[1]<=.45*counts[0] and sizes[1]<sizes[0],'LOD cost')
        require(materials[0]==materials[1],'LOD material')
        dims=np.diff(np.array(bounding),axis=1)[:,0,:]
        require(np.all((.82<=dims[1]/dims[0]) & (dims[1]/dims[0]<=1.18)),'LOD extents')
        records[path.name[:-9]]=dict(tri=counts,bytes=sizes,v=vertices,sha=hashes,bounds=np.round(bounding,6).tolist(),m=materials[0],slabs=slabs,iou=ious(parts))
    return records

PARENT = "a930c75f42c7c20c1b5058ff2200afbf2b640af3"
MATTE = {"name": "OROM_orchard_matte", "alphaMode": "OPAQUE",
         "pbrMetallicRoughness":{"metallicFactor":0,"roughnessFactor":.94}}

def stone_scale(entry, bounds):
    variants=entry['scale_variants']; boxes=[p for p in [entry.get('proxy_hint'), *entry.get('side_proxy_hints',[])] if p]
    require(set(variants)=={'small','nominal','large'},'three size presets')
    for name, variant in variants.items():
        factor=np.array(variant['scale_xyz'])
        require(factor.shape==(3,) and np.isfinite(factor).all() and (factor>0).all() and len(variant['boxes'])==len(boxes),'scale or box count')
        require((factor<1).all() if name=='small' else (factor>1).all() if name=='large' else (factor==1).all(),'scale direction')
        for idx,tier in enumerate(('near','far')):
            actual=np.array(bounds[idx])*factor
            saved=np.array([variant['bounds'][tier][k] for k in ('min_m','max_m')])
            require(np.max(np.abs(actual-saved))<=1.1e-5,'scaled bounds')
            for src,box in zip(boxes,variant['boxes']):
                for field in ('center_m','size_m'):
                    require(np.max(np.abs(np.array(src[field])*factor-box[field]))<=1.1e-6,'scaled box')
                y=np.array(box['size_m'])/2; c=np.array(box['center_m'])
                require((y>0).all() and abs(c[1]-y[1])<=1e-6,'box floor')
                require((actual[0]-1.1e-5<=c-y).all() and (actual[1]+1.1e-5>=c+y).all(),'box containment')
    return len(boxes)

def score(folder):
    records = verify(folder)
    inv = json.loads((folder/'inventory.json').read_bytes())
    require(inv['units']=='metres' and inv['up']=='+Y' and inv['license']=='CC0-1.0', 'units or license')
    require(PARENT in (inv.get('base'),inv.get('parent')),'parent pin')
    require(set(records)==set(inv['assets']),'inventory coverage')
    for key, r in records.items():
        entry=inv['assets'][key]
        if 'atlas' in inv:
            require(r['m']==inv['material'] and r['m']['pbrMetallicRoughness']=={'baseColorTexture':{'index':0},'metallicFactor':0,'roughnessFactor':.94},'atlas material')
        else:
            require(r['m']==MATTE,key+': material parity')
        del r['m']
        if 'scale_variants' in entry: r['proxy_count']=stone_scale(entry,r['bounds'])
        for idx, tier in enumerate(('near','far')):
            lod=entry['lod'][tier]
            require(lod['file']==key+'_'+tier+'.glb' and lod['sha256']==r['sha'][idx] and lod['bytes']==r['bytes'][idx],key+': identity')
            cap=800 if 'atlas' in inv else lod['triangle_cap']
            require(lod['vertices']==r['v'][idx] and lod['triangles']==r['tri'][idx]<=cap and lod['material_slots']==1,key+': budget')
            if 'atlas' in inv: require(lod['geometry_bytes']==32*r['v'][idx]+6*r['tri'][idx],'geometry bytes')
            require(np.max(np.abs(np.array([lod['min_m'],lod['max_m']])-r['bounds'][idx]))<1e-5,key+': bounds')
            proxy=entry.get('proxy_hint')
            if proxy and proxy.get('kind')=='box':
                size=np.array(proxy['size_m'])
                dims=np.subtract(*reversed(r['bounds'][idx]))
                require(np.isfinite(size).all() and (size>0).all() and (size<=dims+.003).all(),key+': proxy dimensions')
            if key=='training_apricot':
                require(r['slabs'][idx]['0.00-2.15'][1]<=.13,'trained apricot exceeds clear trunk profile')
    return records

def negative_controls(path):
    sample=path.read_bytes()
    inv=json.loads((path.parent/'inventory.json').read_bytes())
    atlas=((path.parent/'atlas.png').read_bytes(),inv['assets'][path.name[:-9]]['cell_xy']) if 'atlas' in inv else None
    _,_,_,n,_=struct.unpack_from('<4sIII4s',sample)
    j=json.loads(sample[20:20+n])
    ac=j['accessors'][j['meshes'][0]['primitives'][0]['indices']]
    offset=28+n+j['bufferViews'][ac['bufferView']].get('byteOffset',0)+ac.get('byteOffset',0)
    bad_index=sample[:offset]+b'\xff\xff'+sample[offset+2:]
    cases=[sample[:-1], b'xxxx'+sample[4:], bad_index]
    if atlas:
        # Write one U value at the cell boundary, then collapse a UV triangle.
        tex=j['accessors'][j['meshes'][0]['primitives'][0]['attributes']['TEXCOORD_0']]
        uv_start=28+n+j['bufferViews'][tex['bufferView']].get('byteOffset',0)+tex.get('byteOffset',0)
        cases.append(sample[:uv_start]+struct.pack('<f',0.)+sample[uv_start+4:])
        p,q=struct.unpack_from('<HH',sample,offset)
        a,b=uv_start+8*p,uv_start+8*q
        cases.append(sample[:a]+sample[b:b+8]+sample[a+8:])
        im_start=28+n+j['bufferViews'][j['images'][0]['bufferView']]['byteOffset']
        cases.append(sample[:im_start]+b'x'+sample[im_start+1:])
    for broken in cases:
        try: glb(broken,atlas)
        except ValueError: pass
        else: raise ValueError('corrupt input accepted')

if __name__=='__main__':
    require(len(sys.argv)>1,'specify one or more asset directories')
    all_groups={}
    for arg in sys.argv[1:]:
        folder=Path(arg)
        require(folder.name not in all_groups,'duplicate folder')
        negative_controls(sorted(folder.glob('*_near.glb'))[0])
        all_groups[folder.name]=score(folder)
    identities=[x for items in all_groups.values() for pair in items.values() for x in pair['sha']]
    require(len(identities)==len(set(identities)),'duplicate GLB bytes')
    print(json.dumps(all_groups,sort_keys=True,separators=(',',':'),allow_nan=False))
