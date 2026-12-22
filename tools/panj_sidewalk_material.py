"""Concrete PBR for Panj's authored sidewalk panels, with no mapped-surface claim.

Blender integration: call apply(mats) once after sidewalks() appends its stock
slots; call add_uv(mesh) on the Curbs_* mesh after polygons/materials are set.
Uses original baked tileable PNG data, embedded in .blend/GLB; no geometry edits.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
from struct import pack
import zlib
import numpy as np

TILE_METERS=.512
SLOTS={
    'Pale clean sidewalk concrete':('Panj_Walk_Concrete',(.418,.399,.366)),
    'Panj precast curb, vertical face':('Panj_Walk_Precast',(.328,.318,.287)),
    'Sidewalk expansion joint':('Panj_Walk_Seam',(.236,.228,.203)),
}


def _noise(rng, dim, k):
    # Exactly periodic four-corner lattice interpolation.
    g=rng.uniform(-1.,1.,(k,k))
    s=np.arange(dim)*k/dim
    ii=s.astype(int);jj=(ii+1)%k
    w=s-ii;w=w*w*(3.-2.*w)
    a=g[ii[:,None],ii[None,:]]*(1-w[None,:])+g[ii[:,None],jj[None,:]]*w[None,:]
    b=g[jj[:,None],ii[None,:]]*(1-w[None,:])+g[jj[:,None],jj[None,:]]*w[None,:]
    return a*(1-w[:,None])+b*w[:,None]


def _srgb(x):
    x=np.clip(x,0,1)
    return np.where(x<=.0031308,x*12.92,1.055*x**(1/2.4)-.055)


def _u8(x):return np.uint8(np.rint(255*np.clip(x,0,1)))


def bake(dim=512):
    if dim not in (128,256,512,1024):
        raise ValueError('Texture edge must be 128, 256, 512 or 1024')
    rng=np.random.default_rng(228316)
    n={k:_noise(rng,dim,k) for k in (5,11,23,49,101,min(211,dim))}
    broad=.49*n[5]+.31*n[11]+.20*n[23]
    fine=n[min(211,dim)]
    chip=np.clip((.45*n[101]+.55*fine-.45)*2.6,0,1)
    pore=np.clip((-.55*n[101]-.45*fine-.51)*3.2,0,1)
    # Smooth binder with restrained cream fines, river aggregate and pinholes.
    mix=.037*broad+.021*n[49]+.022*n[101]+.012*fine+.042*chip-.033*pore
    out={}
    for name,base in SLOTS.values():
        amount=.65 if name.endswith('Seam') else 1.0
        out[name+'_basecolor']=_u8(_srgb(np.array(base)[None,None,:]+mix[:,:,None]*amount))
    # ~sub-millimetre measured-in-model relief only; no collision bump involved.
    h=.00029*n[49]+.00026*n[101]+.00018*fine+.00021*chip-.00017*pore
    pitch=TILE_METERS/dim
    dx=(np.roll(h,-1,axis=1)-np.roll(h,1,axis=1))/(2*pitch)
    dy=(np.roll(h,-1,axis=0)-np.roll(h,1,axis=0))/(2*pitch)
    denom=np.sqrt(1+dx*dx+dy*dy)
    # Array rows grow down the PNG, while tangent V increases up the image.
    normal=np.stack((-.5*dx/denom+.5,.5*dy/denom+.5,.5/denom+.5),axis=-1)
    out['Panj_Walk_aggregate_normal']=_u8(normal)
    rough=np.clip(.835+.07*broad+.095*n[101]-.041*chip+.045*pore,.70,.96)
    # glTF ORM conventions (R occlusion unused/neutral, G roughness, B metallic=0).
    out['Panj_Walk_aggregate_mr']=_u8(np.stack((np.ones_like(rough),rough,np.zeros_like(rough)),axis=-1))
    return out


def png(rgb):
    h,w,c=rgb.shape
    if c!=3 or rgb.dtype!=np.uint8:raise ValueError('Expected RGB u8')
    def chunk(kind,v):return pack('>I',len(v))+kind+v+pack('>I',zlib.crc32(kind+v)&0xffffffff)
    raw=b''.join(b'\0'+row.tobytes() for row in rgb)
    return (b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',pack('>IIBBBBB',w,h,8,2,0,0,0))
            +chunk(b'IDAT',zlib.compress(raw,7))+chunk(b'IEND',b''))


def apply(materials,dim=512):
    import bpy
    by_name={m.name:m for m in materials if m.name in SLOTS}
    if set(by_name)!=set(SLOTS):
        raise ValueError('Expected all three Panj authored sidewalk material slots; found '+str(sorted(by_name)))
    if all(m.get('panj_walk_pbr_v1') for m in by_name.values()):
        return {'panj_walk_textured_slots':3,'panj_walk_meters_per_tile':TILE_METERS}
    images={}
    with TemporaryDirectory(prefix='panj-walk-pbr-') as temp:
        for name,data in bake(dim).items():
            p=Path(temp)/(name+'.png');p.write_bytes(png(data))
            im=bpy.data.images.load(str(p),check_existing=False);im.name=name
            im.colorspace_settings.name='sRGB' if name.endswith('_basecolor') else 'Non-Color'
            im.pack();images[name]=im
    for name,mat in by_name.items():
        prefix,_=SLOTS[name]
        mat.use_nodes=True
        tree=mat.node_tree;bs=tree.nodes.get('Principled BSDF')
        if not bs:raise ValueError('Sidewalk material requires Principled BSDF')
        def image(n):
            x=tree.nodes.new('ShaderNodeTexImage');x.image=images[n];x.extension='REPEAT';x.interpolation='Linear'
            return x
        albedo=image(prefix+'_basecolor')
        nm_in=image('Panj_Walk_aggregate_normal')
        mr=image('Panj_Walk_aggregate_mr')
        normal=tree.nodes.new('ShaderNodeNormalMap');normal.space='TANGENT'
        normal.inputs['Strength'].default_value=.46 if prefix.endswith('Seam') else .72
        separate=tree.nodes.new('ShaderNodeSeparateColor');separate.mode='RGB'
        tree.links.new(albedo.outputs['Color'],bs.inputs['Base Color'])
        tree.links.new(nm_in.outputs['Color'],normal.inputs['Color'])
        tree.links.new(normal.outputs['Normal'],bs.inputs['Normal'])
        tree.links.new(mr.outputs['Color'],separate.inputs['Color'])
        tree.links.new(separate.outputs['Green'],bs.inputs['Roughness'])
        tree.links.new(separate.outputs['Blue'],bs.inputs['Metallic'])
        mat['panj_walk_pbr_v1']=True
    return {'panj_walk_textured_slots':3,'panj_walk_meters_per_tile':TILE_METERS,
            'panj_walk_texture_px':dim,'panj_walk_pbr_design_only':True}


def project_uv(co,normal):
    x,y,z=co;nx,ny,nz=normal
    if abs(nz)>=max(abs(nx),abs(ny)):
        return (x/TILE_METERS,(y if nz>=0 else -y)/TILE_METERS)
    if abs(nx)>=abs(ny):
        return ((y if nx>=0 else -y)/TILE_METERS,z/TILE_METERS)
    return ((-x if ny>=0 else x)/TILE_METERS,z/TILE_METERS)


def add_uv(mesh):
    polys=[p for p in mesh.polygons if mesh.materials[p.material_index].name in SLOTS]
    if not polys:return 0
    uv=mesh.uv_layers.get('Panj sidewalk metres') or mesh.uv_layers.new(name='Panj sidewalk metres')
    mesh.uv_layers.active=uv
    for p in polys:
        for i in p.loop_indices:
            loop=mesh.loops[i]
            uv.data[i].uv=project_uv(mesh.vertices[loop.vertex_index].co,p.normal)
    return len(polys)
