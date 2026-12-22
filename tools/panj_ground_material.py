"""Original packed Panj verge/yard soil material; no imagery is copied."""
import math,random
from array import array
import bpy

METRES_PER_TILE=4.2
DIM=256

def apply(material):
    rng=random.Random(615209)
    col,normal,rough=(array('f') for _ in range(3))
    tables=[(k,[[rng.random() for _ in range(k)] for _ in range(k)]) for k in (4,9,22,51,103,256)]
    def noise(x,y,k,g):
        u,v=x*k/DIM,y*k/DIM
        i,j=int(u),int(v);u-=i;v-=j
        u=u*u*(3-2*u);v=v*v*(3-2*v)
        f=lambda a,b:g[b%k][a%k]
        return (1-v)*((1-u)*f(i,j)+u*f(i+1,j))+v*((1-u)*f(i,j+1)+u*f(i+1,j+1))
    fields=[[tuple(noise(x,y,k,g) for k,g in tables) for x in range(DIM)] for y in range(DIM)]
    def height(a):
        return .18*a[1]+.20*a[2]+.31*a[3]+.18*a[4]+.10*a[5]+.12*max(0,(a[5]-.93)*12)
    h=[[height(a) for a in row] for row in fields]
    for y,row in enumerate(fields):
        for x,(macro,clod,patch,grit,micro,speck) in enumerate(row):
            # Near dusty compacted earth with muted drier/wetter patches and
            # sparse stones, not a uniform solid color or an image from a map.
            value=.145+.108*macro+.05*patch+.025*(micro-.5)+.045*(speck-.5)
            stone=max(0,(speck-.965)*18)*max(0,(grit-.45)*2.3)
            col.extend((value+.10*stone,value*(.75+.11*clod)+.11*stone,
                        value*(.48+.20*clod)+.13*stone,1))
            dx=.45*(h[y][(x+1)%DIM]-h[y][(x-1)%DIM])
            dy=.45*(h[(y+1)%DIM][x]-h[(y-1)%DIM][x])
            den=2*math.sqrt(dx*dx+dy*dy+1)
            normal.extend((.5-dx/den,.5-dy/den,.5+1/den,1))
            r=.79+.12*patch-.15*stone
            rough.extend((r,r,r,1))
    tree=material.node_tree
    shader=tree.nodes.get('Principled BSDF')
    uv=tree.nodes.new('ShaderNodeUVMap');uv.uv_map='Panj soil metres'
    for field,pixels,linear in (('Albedo',col,False),('Normal',normal,True),('Roughness',rough,True)):
        img=bpy.data.images.new('Panj original yard soil – '+field,width=DIM,height=DIM,alpha=False)
        if linear:img.colorspace_settings.name='Non-Color'
        img.pixels.foreach_set(pixels);img.update();img.pack()
        nd=tree.nodes.new('ShaderNodeTexImage');nd.image=img;nd.extension='REPEAT'
        tree.links.new(uv.outputs['UV'],nd.inputs['Vector'])
        if field=='Normal':
            node=tree.nodes.new('ShaderNodeNormalMap');node.uv_map=uv.uv_map
            node.inputs['Strength'].default_value=.63
            tree.links.new(nd.outputs['Color'],node.inputs['Color'])
            tree.links.new(node.outputs['Normal'],shader.inputs['Normal'])
        else:tree.links.new(nd.outputs['Color'],shader.inputs['Base Color' if field=='Albedo' else 'Roughness'])
