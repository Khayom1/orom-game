"""Static ambient and practical luminance charts; Blender author space, metres."""
import os, sys, struct, subprocess, math, json
from pathlib import Path
import bpy
import numpy as np
from PIL import Image,ImageFilter
import mathutils
def add_color(m):
    # Bind the new interior vertex colour stream just as on the mineral finish.
    nodes=m.node_tree.nodes; links=m.node_tree.links
    bs=nodes.get('Principled BSDF'); c=bs.inputs['Base Color']
    orig=c.links[0].from_socket
    vc=nodes.new('ShaderNodeVertexColor'); vc.layer_name='Tint'
    mul=nodes.new('ShaderNodeMix');mul.data_type='RGBA';mul.blend_type='MULTIPLY';mul.inputs[0].default_value=1
    links.new(vc.outputs['Color'],mul.inputs[6]);links.new(orig,mul.inputs[7]);links.new(mul.outputs[2],c)
def bake(hosp,path,root):
    # UV2 packing is per flat major face. Tiny props get corner occlusion only.
    W,D,H=(7.68,4.38,3.25) if hosp else (4.05,2.83,3.05)
    S=1152 if hosp else 896
    P=4
    rec=[]; triangles=[]; charts=[]; probes=[];base=0
    for obj in sorted((o for o in bpy.context.scene.objects if o.type=='MESH'),key=lambda o:o.name):
        me=obj.data
        if not me.materials: continue
        m=me.materials[0]
        if 'Glazing' in m.name: continue
        mat=np.array(obj.matrix_world,dtype='f')
        vals=np.zeros(len(me.vertices)*3,dtype='f')
        me.vertices.foreach_get('co',vals)
        pos=vals.reshape(-1,3)@mat[:3,:3].T+mat[:3,3]
        me.calc_loop_triangles()
        tris=np.empty(len(me.loop_triangles)*3,dtype=np.int32)
        me.loop_triangles.foreach_get('vertices',tris)
        triangles.append(pos[tris].reshape(-1,3,3))
        if 'Enamel' in m.name: continue
        loops=len(me.loops)
        idx=np.empty(loops,dtype=np.int32);me.loops.foreach_get('vertex_index',idx)
        pts=pos[idx]
        nface=len(me.polygons)
        norms=np.empty((nface,3),dtype='f')
        me.polygons.foreach_get('normal',norms.ravel());norms=norms@mat[:3,:3].T
        side=np.empty(nface,dtype='i');me.polygons.foreach_get('loop_total',side)
        start=np.empty(nface,dtype='i');me.polygons.foreach_get('loop_start',start)
        normals=np.repeat(norms,side,axis=0)
        centers=np.add.reduceat(pts,start,axis=0)/side[:,None]
        inset=np.repeat(centers,side,axis=0)-pts
        inset*=np.minimum(.28,.022/np.maximum(.006,np.linalg.norm(inset,axis=1)))[:,None]
        probes.append(np.column_stack((pts+inset,normals)).astype('f'))
        uv2=np.full((loops,2),.5/S,dtype='f')
        uv2[:]=(.5/S,1-.5/S)
        previous=me.color_attributes.get('Tint')
        if previous:
            allc=np.empty((len(me.vertices),4),dtype='f')
            previous.data.foreach_get('color',allc.ravel()); tint=allc[idx].copy()
        else:
            tint=np.ones((loops,4),dtype='f')
        litmask=np.zeros(loops,dtype=bool)
        rec.append((me,tint,litmask,uv2,loops,previous is not None,base))
        # Skip floor bottoms, wall cavities, hidden awning and tiny sides.
        # Rectangular charts follow the actual face edge directions, not its AABB.
        for a in np.where(side==4)[0]:
            k=start[a]; q=pts[k:k+4]; p=centers[a]
            h=q[3]-q[0]; w=q[1]-q[0]
            hd=float(np.sqrt(h@h));wd=float(np.sqrt(w@w))
            if min(hd,wd)<.061 or wd*hd<.061 or abs(h@w)>.045*hd*wd:continue
            if np.max(np.abs(q[2]-q[0]-h-w))>.033:continue
            if p[2] <.13 or p[2]>H+.21:continue
            if normals[k,2]<-.95 and p[2]<.275:continue
            inside=(abs(p[0])<=W+.03 and abs(p[1])<=D+.03)
            density=(52 if p[2]<.32 else 37) if inside else 28
            if 'EXT_' in obj.name and p[2]<.32 and inside:continue
            if 'INT_' in obj.name and wd*hd<1.6:density*=1.32
            if wd>hd: axis=(q[0],w,h);sw=False
            else:axis=(q[0],h,w);wd,hd=hd,wd;sw=True
            charts.append((wd*density,hd*density,len(rec)-1,k,axis,normals[k],sw))
        base+=loops
    scale=1.
    while True:
        rects=[];X=0;Y=16;Hrow=0
        for wd,hd,j,k,axis,n,sw in sorted(charts,key=lambda t:-t[1]):
            w=max(4,math.ceil(wd*scale)); h=max(4,math.ceil(hd*scale))
            if X+w+2*P>S: X=0; Y+=Hrow+P*2; Hrow=0
            if Y+h+P*2>S or w+2*P>S:break
            rects.append((X+P,Y+P,w,h,j,k,axis,n,sw))
            X+=w+P*2;Hrow=max(Hrow,h)
        if len(rects)==len(charts):break
        scale*=.955
        assert scale>.2
    print('UV2',len(rects),'charts packed at density',scale,'samples',base,flush=True)
    for x,y,w,h,j,k,axis,n,sw in rects:
        me,tint,lit,uv2,_,_,_=rec[j]
        a,b,c=axis
        yy,xx=np.mgrid[0:h,0:w].astype('f')
        pp=a+((xx.ravel()+.50)/w)[:,None]*b+((yy.ravel()+.50)/h)[:,None]*c
        probes.append(np.column_stack((pp,np.broadcast_to(n,pp.shape))).astype('f'))
        uvs=[(x,y),(x+w,y),(x+w,y+h),(x,y+h)]
        uv2[k:k+4]=np.array(uvs if not sw else [uvs[i] for i in (0,3,2,1)],dtype='f')/S
        uv2[k:k+4,1]=1-uv2[k:k+4,1]
        lit[k:k+4]=True
    mesh=np.concatenate(triangles,axis=0).astype('f');probes=np.concatenate(probes,axis=0).astype('f')
    with open(path/'probes.bin','wb') as f:
        f.write(struct.pack('<II',len(mesh),len(probes)));mesh.tofile(f);probes.tofile(f)
    subprocess.run([str(root/'temp/illum'),str(int(hosp)),os.environ.get('BAKE_RAYS','32'),str(path/'probes.bin'),str(path/'baked.bin')],check=True)
    lit=np.fromfile(path/'baked.bin','f').reshape(-1,2)
    assert len(lit)==len(probes) and np.all(np.isfinite(lit))
    ambient=np.full((S,S),255,dtype='u1');lamp=np.zeros((S,S),dtype='u1')
    for x,y,w,h,j,k,axis,n,sw in rects:
        area=lit[base:base+w*h].reshape(h,w,2)
        area=np.pad(area,((P,P),(P,P),(0,0)),mode='edge')
        # Keep tiny bevels crisp and denoise in incident-light space.
        for idx,out in [(0,ambient),(1,lamp)]:
            im=Image.fromarray(np.uint8(np.clip(area[:,:,idx]*255,0,255)))
            if idx==1:
                # Godot interprets emission as sRGB.
                im=im.point([255*(q/255)**.54 for q in range(256)])
            bl=im.filter(ImageFilter.GaussianBlur(1.3 if idx else .82))
            out[y-P:y+h+P,x-P:x+w+P]=np.array(bl)
        base+=w*h
    assert base==len(lit)
    Image.fromarray(ambient).save(path/'ambient.png')
    Image.fromarray(lamp).save(path/'lamp.png')
    # All mobile shadowing is authored. No additional lights or passes required.
    active=set()
    for me,tint,mask,uv,loops,has_tint,s in rec:
        m=me.materials[0]
        if not has_tint and m not in active:
            add_color(m);active.add(m)
        p=probes[s:s+loops,:3];probe=lit[s:s+loops,:]
        inside=(np.abs(p[:,0])<W+.06)&(np.abs(p[:,1])<D+.06)&(p[:,2]<H+.006)
        # Warmer balance to counter cool sky illumination under the roof.
        tint[:,:3]*=np.where(inside[:,None],np.array([[1.,.914,.821]]),np.array([[1.,.974,.943]]))
        # Bake the small fixture-only shadow term where no second chart is used.
        l=np.minimum(1.,.043+probe[:,0]*.953+probe[:,1]*.07)
        l=np.where(mask,1,l)
        tint[:,:3]*=l[:,None]
        attr=me.color_attributes.get('Tint')
        if attr:me.color_attributes.remove(attr)
        c=me.color_attributes.new(name='Tint',type='BYTE_COLOR',domain='CORNER')
        c.data.foreach_set('color',np.ascontiguousarray(tint).ravel())
        me.color_attributes.active_color=c
        me.color_attributes.render_color_index=0
        layer=me.uv_layers.new(name='CivicLight',do_init=False)
        layer.data.foreach_set('uv',uv.ravel())
        me.uv_layers.active_index=0;me.uv_layers[0].active_render=True
        me.update()
    bpy.context.view_layer.update()
    (path/'bake.json').write_text(json.dumps(dict(charts=len(charts),side=S,probes=len(probes),rays=int(os.environ.get('BAKE_RAYS','32')),occluder_triangles=len(mesh),density=scale,irradiance_quantiles=np.quantile(lit[:,0],[.05,.5,.95]).tolist()),indent=2))
