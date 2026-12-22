"""Original seamless aggregate/normal/roughness tile for clean asphalt."""
import math,random
from array import array
import bpy
def apply(material,dim=256):
    rng=random.Random(403923)
    bands=[(dim//k,k,[[rng.uniform(-1,1) for _ in range(k)] for _ in range(k)]) for k in (8,16,32,64,128,256)]
    def sm(x):return x*x*(3-2*x)
    def per(x,y,k,g):
        a=x*k/dim;b=y*k/dim;i=math.floor(a);j=math.floor(b);u=sm(a-i);v=sm(b-j)
        return (1-v)*((1-u)*g[j%k][i%k]+u*g[j%k][(i+1)%k])+v*((1-u)*g[(j+1)%k][i%k]+u*g[(j+1)%k][(i+1)%k])
    weight=(.11,.15,.18,.25,.25,.16)
    H=[[sum(w*per(x,y,k,g) for w,(_,k,g) in zip(weight,bands)) for x in range(dim)] for y in range(dim)]
    col=array('f'); normal=array('f'); rough=array('f')
    for y,row in enumerate(H):
       for x,h in enumerate(row):
          # Sparse pale stone and deep binder: low-contrast, no fake broad cracks.
          fine=bands[-1][2][y][x]; bas=max(.032,min(.096,.056+.027*h+(.012 if fine>.87 else 0.)))
          col.extend((bas*1.02,bas*1.00,bas*.955,1.))
          dx=.68*(row[(x+1)%dim]-row[(x-1)%dim]);dy=.68*(H[(y+1)%dim][x]-H[(y-1)%dim][x]);ln=math.sqrt(dx*dx+dy*dy+1.)
          normal.extend((.5-dx/(2*ln),.5-dy/(2*ln),.5+1/(2*ln),1.))
          r=.80+.13*h;rough.extend((r,r,r,1.))
    bs=material.node_tree.nodes.get('Principled BSDF')
    for label,values,nc in [('Panj_Asphalt_Aggregate_Albedo',col,False),('Panj_Asphalt_Micro_Normal',normal,True),('Panj_Asphalt_Micro_Roughness',rough,True)]:
        img=bpy.data.images.new(label,width=dim,height=dim,alpha=False,float_buffer=False)
        if nc:img.colorspace_settings.name='Non-Color'
        img.pixels.foreach_set(values);img.update();img.pack()
        node=material.node_tree.nodes.new('ShaderNodeTexImage');node.image=img;node.extension='REPEAT';node.interpolation='Linear'
        if label.endswith('Normal'):
            nm=material.node_tree.nodes.new('ShaderNodeNormalMap');nm.inputs['Strength'].default_value=.63
            material.node_tree.links.new(node.outputs['Color'],nm.inputs['Color'])
            material.node_tree.links.new(nm.outputs['Normal'],bs.inputs['Normal'])
        elif label.endswith('Roughness'):
            material.node_tree.links.new(node.outputs['Color'],bs.inputs['Roughness'])
        else:material.node_tree.links.new(node.outputs['Color'],bs.inputs['Base Color'])
