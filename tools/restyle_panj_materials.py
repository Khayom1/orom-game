"""Apply original weathered facade textures and dielectric glazing to a Panj Blender scene.
Works on the independent scene without moving a vertex or copying map imagery.
"""
import argparse,hashlib,json,math,random,sys
from array import array
from pathlib import Path
import bpy

WALLS={
'Estimated clay plaster':(.46,.361,.246),
'Estimated light plaster':(.67,.616,.492),
}
GLASS={
'Bottle-grey shaded glazing':((.027,.039,.046),.135),
'Neutral warm shaded glazing':((.044,.045,.043),.175),
'Muted sky shaded glazing':((.026,.042,.061),.113),
'Curtain-backed shaded glazing':((.054,.056,.057),.235),
}

def create_image(name,data,n,noncolor):
    img=bpy.data.images.new(name,width=n,height=n,alpha=False)
    if noncolor:img.colorspace_settings.name='Non-Color'
    img.pixels.foreach_set(data);img.update();img.pack()
    return img

def tiles(n=512):
    rng=random.Random(9242026)
    patterns=((10,8),(25,4),(53,11),(28,23),(91,73),(211,191))
    grids=[(w,h,[[rng.uniform(-1,1) for _ in range(w)] for _ in range(h)]) for w,h in patterns]
    def vnoise(x,y,w,h,t):
        u=x*w/n;v=y*h/n;i=int(u);j=int(v);u-=i;v-=j
        u=u*u*(3-2*u);v=v*v*(3-2*v)
        p,q=t[j%h],t[(j+1)%h]
        return (1-v)*((1-u)*p[i%w]+u*p[(i+1)%w])+v*((1-u)*q[i%w]+u*q[(i+1)%w])
    relief=array('f'); rd=array('f'); dry=array('f'); damp=array('f')
    for y in range(n):
        for x in range(n):
            l,s,f,p,m,g=(vnoise(x,y,*k) for k in grids)
            wet=max(0.,.32*s+.23*f+.14*l-.10)
            grain=.28*p+.43*m+.17*g
            pits=max(0,-.80*g-.62*m-.82)
            relief.append(grain-.74*pits)
            rd.append(.84+.075*p+.035*g-.16*wet)
            dry.append(1+.14*l+.10*p+.048*g-.46*pits-.61*wet)
            damp.append(wet)
    normal=array('f');rough=array('f')
    for y in range(n):
        for x in range(n):
            k=y*n+x
            du=.62*(relief[y*n+(x+1)%n]-relief[y*n+(x-1)%n])
            dv=.62*(relief[((y+1)%n)*n+x]-relief[((y-1)%n)*n+x])
            w=2*math.sqrt(du*du+dv*dv+1)
            normal.extend((.5-du/w,.5-dv/w,.5+1/w,1))
            r=max(.59,min(.96,rd[k]));rough.extend((r,r,r,1))
    images={'Normal':create_image('Panj plaster | directional pit and trowel normal',normal,n,True),
            'Roughness':create_image('Panj plaster | mineral and rain trace roughness',rough,n,True)}
    for name,tint in WALLS.items():
        color=array('f')
        for strength,wet in zip(dry,damp):
            color.extend((min(.92,tint[0]*strength*(1-.09*wet)),min(.92,tint[1]*strength),
                          min(.92,tint[2]*strength*(1+.14*wet)),1))
        images[name]=create_image(name+' | original weathered mineral color',color,n,False)
    return images

def apply(out):
    s=bpy.context.scene
    if 'Panj original dielectric glazing' in s:
        raise ValueError('Open the base scene, not one already restyled')
    pbr=tiles()
    for name,tint in WALLS.items():
        m=bpy.data.materials[name]
        graph=m.node_tree;bs=graph.nodes.get('Principled BSDF')
        for node in list(graph.nodes):
            if node.type not in {'OUTPUT_MATERIAL','BSDF_PRINCIPLED'}:graph.nodes.remove(node)
        for field,img in (('Base Color',pbr[name]),('Normal',pbr['Normal']),('Roughness',pbr['Roughness'])):
            tex=graph.nodes.new('ShaderNodeTexImage');tex.image=img;tex.extension='REPEAT'
            if field=='Normal':
                nom=graph.nodes.new('ShaderNodeNormalMap');nom.inputs['Strength'].default_value=.59
                graph.links.new(tex.outputs['Color'],nom.inputs['Color'])
                graph.links.new(nom.outputs['Normal'],bs.inputs[field])
            else:graph.links.new(tex.outputs['Color'],bs.inputs[field])
    for name,(tint,r) in GLASS.items():
        m=bpy.data.materials[name]; b=m.node_tree.nodes.get('Principled BSDF')
        b.inputs['Base Color'].default_value=(*tint,1.)
        b.inputs['Roughness'].default_value=r
        b.inputs['Metallic'].default_value=0.
        b.inputs['IOR'].default_value=1.51
        b.inputs['Specular IOR Level'].default_value=.5
        b.inputs['Transmission Weight'].default_value=0.
        b.inputs['Emission Strength'].default_value=0.
        m.diffuse_color=(*tint,1.); m.roughness=r
    s['Panj original dielectric glazing']='Non-emissive reflectance, dark opaque backing; no fabricated interiors.'
    out.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str((out/'Panj-Independent.blend').resolve()),compress=True)
    rows=[]
    for group in ('Buildings','Exteriors'):
        bpy.ops.object.select_all(action='DESELECT')
        for o in s.objects:
            if o.type=='MESH' and o.name.startswith(group+'_'):o.select_set(True)
        f=out/f'Panj_{group}.glb'
        bpy.ops.export_scene.gltf(filepath=str(f.resolve()),export_format='GLB',use_selection=True,
                                  export_animations=False,export_cameras=False,export_lights=False)
        rows.append({'file':f.name,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()})
    (out/'panj_material_layers.json').write_text(json.dumps({'outputs':rows,'glass_roughness':{x:y[1] for x,y in GLASS.items()},
      'world_reflection_test':'Blender scene lighting only; no Unreal runtime claim'},indent=2)+'\n')

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('out',type=Path)
    apply(p.parse_args(sys.argv[sys.argv.index('--')+1:]).out)
