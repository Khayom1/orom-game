"""Recessed, faceted US 2012 Corolla S headlight optics (Blender authoring coordinates, metres).
Source wraparound rim, gasket, body, separate fog lamps and lamp locations stay intact.
Reference arrangement: Toyota USA 2012 Corolla S and owner's manual CTN43AK163.
Not Toyota CAD, photometry or a physical emitter/beam prescription.
"""
import math
import bpy
import numpy as np

EMITTER = 'Corolla_LowBeam_Emitter_'

def material(name, rgb, metallic, rough):
    m = bpy.data.materials.new(name); m.use_nodes = True
    p = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    p.inputs['Base Color'].default_value = (*rgb,1)
    p.inputs['Metallic'].default_value=metallic; p.inputs['Roughness'].default_value=rough
    return m

def recolor(obj,mat):
    obj.data=obj.data.copy(); obj.data.materials.clear();obj.data.materials.append(mat)
    for p in obj.data.polygons:p.material_index=0

def mesh_of(obj,vertices,faces,mat):
    data=bpy.data.meshes.new(obj.name+' shaped');data.from_pydata(vertices,[],faces);data.materials.append(mat)
    data.update();obj.data=data

def unit(a):
    return a/np.linalg.norm(a)

def convex(points):
    """Return source indices around the convex aperture in the dish plane."""
    pts=sorted(range(len(points)),key=lambda i: tuple(points[i]))
    def half(ids):
        h=[]
        for i in ids:
            while len(h)>1:
                a=points[h[-1]]-points[h[-2]];b=points[i]-points[h[-1]]
                if a[0]*b[1]-a[1]*b[0]>1.e-10:break
                h.pop()
            h.append(i)
        return h
    return half(pts)[:-1]+half(pts[::-1])[:-1]

def rim_sample(proj,raw,ang):
    vec=np.array([math.cos(ang),math.sin(ang)])
    def cross(a,b):return a[0]*b[1]-a[1]*b[0]
    for i,a in enumerate(proj):
        j=(i+1)%len(proj);edge=proj[j]-a;det=cross(vec,edge)
        if abs(det)<1e-12:continue
        t=cross(a,edge)/det;s=cross(a,vec)/det
        if t>0 and -.00001<=s<=1.00001:return raw[i]+s*(raw[j]-raw[i])
    raise ValueError('aperture center outside rim')

def make_reflector(obj,shield,D,segments,depth,trim,metal,side,low):
    points=np.array([tuple(v.co) for v in obj.data.vertices]);C=np.array([tuple(v.co) for v in shield.data.vertices]).mean(0)
    U=unit(np.cross([0,0,1.],D)); V=unit(np.cross(D,U))
    uv=np.column_stack(((points-C)@U,(points-C)@V))
    h=convex(uv); P=points[h];Q=uv[h]
    ts=[2*math.pi*i/segments for i in range(segments)]
    perimeter=np.array([rim_sample(Q,P,t) for t in ts])
    # Aperture wrap is not planar. Every strip seats into its original R3 rim;
    # its central depression reveals back-set facets rather than a chrome disk.
    C=C+D*(np.mean((perimeter-C)@D)-depth)
    verts=[C.tolist()]; faces=[]
    levels=[.25,.59,1.] if trim else [.40,1.]
    for r in levels:
        for i,t in enumerate(ts):
            P=perimeter[i];d=P-C
            # Up to 1.4mm alternating molded flute and inner stepped tier.
            groove=math.sin(math.pi*r)*(0.0014 if i%2==1 else -.0004)
            verts.append(tuple(C+r*(d-D*np.dot(d,D))+D*(np.dot(d,D)*r*r+groove)))
    for j in range(len(levels)):
        row=1+j*segments
        for i in range(segments):
            ni=(i+1)%segments
            if j==0:faces.append((0,row+i,row+ni))
            else:
                faces.extend([(row-segments+i,row+i,row+ni),(row-segments+i,row+ni,row-segments+ni)])
    mesh_of(obj,verts,faces,metal)
    if low:obj.name=EMITTER+side
    else:obj.name='Corolla chamber '+('high' if 'high' in obj.name else 'parking')+' '+side
    return C,U,V

def make_bulb(parent,center,U,V,D,r,depth,mat,name):
    # An actual convex cap with distinct axial depth and a neck, not a flat
    # painted disk. Only near detail includes the parts under the cover.
    data=bpy.data.meshes.new(name);o=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(o);o.parent=parent
    coords=[];faces=[];N=10
    for t,scale in [(0,.47),(.35,1.),(.78,.91),(1.,.38)]:
        for i in range(N):
            a=2*math.pi*i/N
            coords.append(tuple(center+D*(t*depth)+r*scale*(U*math.cos(a)+V*math.sin(a))))
    for r0 in range(3):
        for i in range(N):
            n=(i+1)%N;faces.append((r0*N+i,r0*N+n,(r0+1)*N+n,(r0+1)*N+i))
    faces.append(tuple(3*N+i for i in range(N)))
    mesh_of(o,coords,faces,mat)

def refine_headlamps(far):
    silver=material('EXT | Faceted halogen reflector aluminum',(.79,.78,.72),.90,.175)
    bulb=material('EXT | Shielded halogen bulb cap',(.31,.306,.284),.78,.27)
    amber=material('EXT | Amber parking bulb glass',(.74,.18,.016),.22,.21)
    cassette=material('EXT | S black headlight surround',(.018,.019,.021),.16,.33)
    original=bpy.data.materials['EXT | Clear optical lens']
    lens=original.copy();lens.name='EXT | Clear optical lens - neutral headlight polycarbonate'
    p=next(n for n in lens.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    p.inputs['Base Color'].default_value=(.86,.9,.92,1)
    p.inputs['Alpha'].default_value=.10;p.inputs['Metallic'].default_value=.016
    p.inputs['Roughness'].default_value=.105
    for side,s in [('L',-1),('R',1)]:
        cover=bpy.data.objects['One molded wraparound clear headlamp lens '+side];recolor(cover,lens)
        shell=bpy.data.objects['Shaped black headlamp cassette '+side];recolor(shell,cassette)
        for key,nx,ny,nz,dep in [('Inner high beam',.37,.92,.068,.012),('Main low beam',.54,.84,.023,.014),('Outboard light optic',.89,.33,.26,.009)]:
            D=unit(np.array([s*nx,ny,nz]))
            dish=bpy.data.objects[key+' fluted reflector '+side]
            bulb_shield=bpy.data.objects[key+' bulb shield '+side]
            bp=np.array([tuple(v.co) for v in bulb_shield.data.vertices]).mean(0)
            C,U,V=make_reflector(dish,bulb_shield,D,10 if far else 22,dep,not far,silver,side,'low' in key)
            # Deepen only the inside of the rear wall; the narrow gasket
            # perimeter and hardware aren't shifted. Prevent flicker where
            # stock bowl faces/cassette intersected near their centres.
            for v in shell.data.vertices:
                d=np.asarray(v.co)-bp
                weight=math.exp(-((d@U/(.17 if 'Outboard' in key else .098))**4+(d@V/.098)**4))
                if abs(d@D)<.075 and weight>.001:v.co=tuple(np.asarray(v.co)-D*(dep+.007)*weight)
            if not far:
                if 'Outboard' in key:
                    make_bulb(shell.parent,bp-D*.006,U,V,D,.009,.011,amber,'Halogen parking bulb '+side)
                else:
                    make_bulb(shell.parent,bp-D*.005,U,V,D,.0085,.007,bulb,'Halogen bulb cap '+key+' '+side)
        # The orange strip is passive. Its supplied left/right polygons had
        # inward (or downward) normals; keep both outward for direct sunlight.
        patch=bpy.data.objects['Amber reflector inside swept clear lens '+side]
        pts=[tuple(v.co) for v in patch.data.vertices];faces=[list(p.vertices) for p in patch.data.polygons]
        fsum=np.zeros(3)
        for f in faces:fsum+=np.cross(np.subtract(pts[f[1]],pts[f[0]]),np.subtract(pts[f[2]],pts[f[0]]))
        if fsum[0]*s<0:faces=[list(reversed(f)) for f in faces]
        mesh_of(patch,pts,faces,patch.data.materials[0])
    bpy.context.view_layer.update()
