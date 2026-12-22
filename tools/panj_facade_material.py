"""Seamless original mineral wall PBR, clean plaster with realistic micro-relief."""
import math,random
from array import array
import bpy

def build_wall_finish(mats,dim=256):
    rng=random.Random(68643468)
    atlas={n:[[rng.uniform(-1.,1.) for _ in range(n)] for _ in range(n)] for n in (8,32,96,192)}
    def field(px,py,n):
        a=px*n/dim; b=py*n/dim;i=math.floor(a);j=math.floor(b)
        u=a-i;v=b-j;u=u*u*(3-2*u);v=v*v*(3-2*v)
        t=atlas[n]
        return (1-v)*((1-u)*t[j%n][i%n]+u*t[j%n][(i+1)%n])+v*((1-u)*t[(j+1)%n][i%n]+u*t[(j+1)%n][(i+1)%n])
    profile=[[.12*field(i,j,8)+.25*field(i,j,32)+.35*field(i,j,96)+.28*field(i,j,192) for i in range(dim)] for j in range(dim)]
    normal=array('f'); rough=array('f')
    for j,r in enumerate(profile):
        for i,h in enumerate(r):
            dx=(r[(i+1)%dim]-r[(i-1)%dim])*.52;dy=(profile[(j+1)%dim][i]-profile[(j-1)%dim][i])*.52
            ln=math.sqrt(dx*dx+dy*dy+1)
            normal.extend((.5-.5*dx/ln,.5-.5*dy/ln,.5+.5/ln,1.))
            v=.80+.11*h;rough.extend((v,v,v,1.))
    def image(name,data,noncolor):
        im=bpy.data.images.new(name,width=dim,height=dim,alpha=False,float_buffer=False)
        if noncolor:im.colorspace_settings.name='Non-Color'
        im.pixels.foreach_set(data);im.update();im.pack()
        return im
    nmap=image('Original mineral plaster normal',normal,True);rmap=image('Original mineral plaster roughness',rough,True)
    for m,tint in mats:
        c=array('f')
        for row in profile:
            for h in row:
                t=1.+.15*h
                c.extend((*[min(1,max(0,x*t)) for x in tint],1.))
        cmap=image(m.name+' | original mineral colour',c,False)
        nodes=m.node_tree.nodes;ls=m.node_tree.links;bs=nodes.get('Principled BSDF')
        for name,im in [('Wall colour',cmap),('Wall roughness',rmap),('Wall normal',nmap)]:
            t=nodes.new('ShaderNodeTexImage');t.image=im;t.extension='REPEAT';t.label=name
            if name=='Wall normal':
                n=nodes.new('ShaderNodeNormalMap');n.inputs['Strength'].default_value=.51
                ls.new(t.outputs['Color'],n.inputs['Color']);ls.new(n.outputs['Normal'],bs.inputs['Normal'])
            else:ls.new(t.outputs['Color'],bs.inputs['Base Color' if name=='Wall colour' else 'Roughness'])
