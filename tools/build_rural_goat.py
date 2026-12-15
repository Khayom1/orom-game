#!/usr/bin/env python3
"""Original sculpted pasture goat: Blender4.3.2, metres, +Y up, faces-Z.

Connected anatomical volumes are voxel remeshed, softened and simplified.
The tapered nasal planes, continuous shoulder, cupped ears and inset eyelids
carry the close silhouette; pigment variation is baked into vertices.
The original 15-bone rest skeleton and muzzle contact marker remain unchanged.
No external model, texture or animation is used.
"""
import hashlib
import json
import math
import struct
from pathlib import Path
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/rural_fauna'
parts=[]
def point(v):return Vector((v[0],-v[2],v[1]))
def unpoint(v):return Vector((v.x,v.z,-v.y))
def smooth(a,b,v):
    t=max(0.,min(1.,(v-a)/(b-a)));return t*t*(3-2*t)
def material(name,roughness):
    m=bpy.data.materials.new(name);m.use_nodes=True
    shader=m.node_tree.nodes.get('Principled BSDF');shader.inputs['Roughness'].default_value=roughness
    # ACTIVE vertex-color export retains RGBA for our opaque semantic masks.
    # A node-tree Coat route makes Blender4.3 discard alpha for OPAQUE materials.
    shader.inputs['Base Color'].default_value=(1.,1.,1.,1.)
    shader.inputs['Alpha'].default_value=1.
    return m
def colorize(obj,function):
    attr=obj.data.color_attributes.get('Coat') or obj.data.color_attributes.new(name='Coat',type='FLOAT_COLOR',domain='POINT')
    for vertex,color in zip(obj.data.vertices,attr.data):color.color=function(unpoint(obj.matrix_world@vertex.co))
def ellipsoid(name,center,scale,mat,bone=None,rotation=0.,collect=True,segments=16,rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,location=point(center))
    obj=bpy.context.object;obj.name=name;obj.scale=Vector((scale[0],scale[2],scale[1]));obj.rotation_euler.x=rotation
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True);obj.data.materials.append(mat)
    for polygon in obj.data.polygons:polygon.use_smooth=True
    if bone:obj.vertex_groups.new(name=bone).add(list(range(len(obj.data.vertices))),1.,'REPLACE')
    if collect:parts.append(obj)
    return obj
def mesh(name,vertices,faces,mat,bone,color,collect=True):
    data=bpy.data.meshes.new(name);data.from_pydata([point(v) for v in vertices],[],faces);data.update()
    obj=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(obj);obj.data.materials.append(mat)
    if bone:obj.vertex_groups.new(name=bone).add(list(range(len(data.vertices))),1.,'REPLACE')
    for polygon in data.polygons:polygon.use_smooth=True
    colorize(obj,lambda _p:color)
    if collect:parts.append(obj)
    return obj
def tube(name,positions,radii,mat,bone,color,sides=10):
    positions=list(map(Vector,positions));verts=[]
    for i,center in enumerate(positions):
        axis=(positions[min(i+1,len(positions)-1)]-positions[max(0,i-1)]).normalized()
        u=axis.cross(Vector((0,1,0)) if abs(axis.y)<.94 else Vector((1,0,0))).normalized();v=axis.cross(u)
        for j in range(sides):
            a=j*math.tau/sides;verts.append(center+(math.cos(a)*u+math.sin(a)*v)*radii[i])
    faces=[tuple(range(sides-1,-1,-1))]
    for i in range(len(positions)-1):
        for j in range(sides):faces.append((i*sides+j,i*sides+(j+1)%sides,(i+1)*sides+(j+1)%sides,(i+1)*sides+j))
    faces.append(tuple(range((len(positions)-1)*sides,len(positions)*sides)))
    return mesh(name,verts,faces,mat,bone,color)
def coat_color(p):
    # Anatomical pigment zones rather than repeated sinusoidal zebra stripes.
    # No breed or surveyed local population is claimed for these authored coats.
    dorsal=(1-smooth(.042,.135,abs(p.x)))*smooth(.86,1.025,p.y)
    trunk=smooth(-.61,-.31,p.z)*(1-smooth(.43,.64,p.z))
    flank=.30*math.exp(-((p.z-.11)/.38)**2-((p.y-.76)/.20)**2)
    socks=(1-smooth(.16,.36,p.y))*smooth(.10,.15,abs(p.x))
    face=smooth(-.68,-.86,p.z)*smooth(.86,1.04,p.y)
    blaze=1-smooth(.015,.049,abs(p.x))
    muzzle=1-smooth(-1.085,-1.00,p.z)
    patch=max(.045,.86*dorsal*trunk,flank*trunk,.72*socks,
              face*(.74*(1-blaze)+.44*muzzle))
    patch=min(1.,patch) # Overlapping cheek/muzzle pigment can otherwise reach1.18.
    # A low-contrast baked pigment value. This is not simulated hair or a normal
    # map, and adds no texture, draw call or per-fragment noise calculation.
    pigment=.5+.5*math.sin(p.x*22+p.z*14)*math.sin(p.y*18-p.z*7)
    return (patch,pigment,patch,1)

def nasal_geometry(sections,sides=16):
    """Closed tapered volume in the exported convention, before voxel union.

    The softly squared cross sections give the nasal bridge a plane and a
    narrowing tip instead of adding another spherical bulb. Pure coordinates
    allow topology/bounds inspection without running Blender.
    """
    vertices=[]
    for z,y,rx,ry in sections:
        for j in range(sides):
            a=j*math.tau/sides;c=math.cos(a);s=math.sin(a)
            vertices.append((math.copysign(abs(c)**.84,c)*rx,
                             y+math.copysign(abs(s)**.84,s)*ry,z))
    faces=[tuple(range(sides))]
    for i in range(len(sections)-1):
        for j in range(sides):
            k=(j+1)%sides;faces.append((i*sides+j,(i+1)*sides+j,(i+1)*sides+k,i*sides+k))
    faces.append(tuple(range(len(vertices)-1,len(vertices)-sides-1,-1)))
    return vertices,faces

def _vector_add(a,b):return tuple(x+y for x,y in zip(a,b))
def _vector_sub(a,b):return tuple(x-y for x,y in zip(a,b))
def _vector_scale(a,s):return tuple(x*s for x in a)
def _vector_dot(a,b):return sum(x*y for x,y in zip(a,b))
def _vector_cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def _vector_unit(a):
    size=math.sqrt(_vector_dot(a,a))
    assert size>1.e-10,'Degenerate authored surface frame'
    return _vector_scale(a,1./size)

def horn_geometry(side,sides=12):
    """Same thirteen centres/radii, with a continuous transported ring frame.

    The previous tube swapped its global reference axis when tangentY crossed
    .94. Adjacent ring indexing then rotated64/116degrees and pinched the wall.
    Projecting the previous radial axis onto each new normal plane removes
    that discontinuity without adding rings or changing the existing root.
    """
    positions=[];radii=[]
    for i in range(13):
        t=i/12
        positions.append((side*(.075+.07*t),1.25+.31*math.sin(t*1.46),-.75+.21*t*t))
        radii.append(.040*(1-t)**.68+.001)
    vertices=[];previous=None
    for i,center in enumerate(positions):
        axis=_vector_unit(_vector_sub(positions[min(i+1,12)],positions[max(0,i-1)]))
        if previous is None:
            u=_vector_unit(_vector_cross(axis,(1.,0.,0.)))
        else:
            u=_vector_unit(_vector_sub(previous,_vector_scale(axis,_vector_dot(previous,axis))))
        v=_vector_cross(axis,u);previous=u
        for j in range(sides):
            angle=j*math.tau/sides
            radial=_vector_add(_vector_scale(u,math.cos(angle)),_vector_scale(v,math.sin(angle)))
            vertices.append(_vector_add(center,_vector_scale(radial,radii[i])))
    faces=[tuple(range(sides-1,-1,-1))]
    for i in range(12):
        for j in range(sides):
            faces.append((i*sides+j,i*sides+(j+1)%sides,(i+1)*sides+(j+1)%sides,(i+1)*sides+j))
    faces.append(tuple(range(12*sides,13*sides)))
    return vertices,faces

def ear_geometry(side,root):
    """A thin closed leaf with a curved spine, cupped interior and attached root.

    Alpha is an exposed-skin mask only on the coat surface:1 outside/rim,
    falling to0 inside the bowl. It never changes rendering transparency.
    """
    # Build a smooth canonical right ear, then mirror its actual attached root.
    # The bowl opens obliquely forward/up. Old globally-Z width was edge-on in
    # the front view even though the mesh had a small vertical cup.
    controls=[(abs(root[0]),root[1],root[2]),(.185,1.225,-.715),
              (.340,1.125,-.642),(.401,1.155,-.624)]
    spine=[];frames=[];rows=8
    for i in range(rows):
        t=i/(rows-1);s=1-t
        weights=(s*s*s,3*s*s*t,3*s*t*t,t*t*t)
        center=tuple(sum(weights[k]*controls[k][axis] for k in range(4)) for axis in range(3))
        tangent=_vector_unit(tuple(3*s*s*(controls[1][axis]-controls[0][axis])+6*s*t*(controls[2][axis]-controls[1][axis])+3*t*t*(controls[3][axis]-controls[2][axis]) for axis in range(3)))
        opening=(0.,.64,-.7683749085)
        normal=_vector_unit(_vector_sub(opening,_vector_scale(tangent,_vector_dot(opening,tangent))))
        across_axis=_vector_unit(_vector_cross(tangent,normal))
        width=.014*s+.002*t+.052*math.sin(math.pi*t)**1.1
        spine.append((*center,width));frames.append((across_axis,normal))
    across=[-1.,-.72,-.35,0.,.35,.72,1.];columns=len(across)
    vertices=[];fur=[]
    for outer in [False,True]:
        for i,(x,y,z,width) in enumerate(spine):
            fullness=min(1.,math.sin(math.pi*i/(len(spine)-1))/.95)
            across_axis,normal=frames[i]
            for t in across:
                bowl=1.-t*t
                depth=-.017*fullness*bowl
                thickness=.004+.0035*fullness*bowl
                at=_vector_add((x,y,z),_vector_scale(across_axis,t*width))
                at=_vector_add(at,_vector_scale(normal,depth-(thickness if outer else 0.)))
                vertices.append((side*at[0],at[1],at[2]))
                fur.append(1. if outer else 1.-fullness*(1.-smooth(.58,.98,abs(t))))
    count=len(spine)*columns;faces=[]
    for i in range(len(spine)-1):
        for j in range(columns-1):
            a=i*columns+j;b=(i+1)*columns+j
            faces.append((a,a+1,b+1,b))
            faces.append((count+a,count+b,count+b+1,count+a+1))
    perimeter=list(range(columns))
    perimeter += [i*columns+columns-1 for i in range(1,len(spine))]
    perimeter += [(len(spine)-1)*columns+j for j in range(columns-2,-1,-1)]
    perimeter += [i*columns for i in range(len(spine)-2,0,-1)]
    for i,a in enumerate(perimeter):
        b=perimeter[(i+1)%len(perimeter)];faces.append((a,count+a,count+b,b))
    if side<0:faces=[tuple(reversed(face)) for face in faces]
    return vertices,faces,fur

def pupil_geometry(side,eye,segments=16):
    """Closed horizontal patch conforming to the shallow iris, not a bead.

    Three radial rings bound chord error on the small curved iris. These
    provisional points are ray-projected onto its actual triangles in main,
    with a0.4mm front offset and a1.5mm embedded back.
    """
    vertices=[]
    for depth in [.0004,-.0015]:
        for radius in [1/3,2/3,1.]:
            for j in range(segments):
                a=j*math.tau/segments;y=radius*.0032*math.sin(a);z=-.003+radius*.0175*math.cos(a)
                x=.010*math.sqrt(max(0.,1.-(y/.0125)**2-(z/.027)**2))+depth
                vertices.append((eye[0]+side*x,eye[1]+y,eye[2]+z))
        x=.010*math.sqrt(1.-(.003/.027)**2)+depth
        vertices.append((eye[0]+side*x,eye[1],eye[2]-.003))
    row=3*segments+1;front=[]
    for j in range(segments):
        k=(j+1)%segments
        front.append((row-1,k,j))
        for ring in range(2):
            a=ring*segments+j;b=(ring+1)*segments+j
            front.append((a,ring*segments+k,(ring+1)*segments+k,b))
    faces=front+[tuple(row+i for i in reversed(face)) for face in front]
    for j in range(segments):
        a=2*segments+j;b=2*segments+(j+1)%segments
        faces.append((a,b,row+b,row+a))
    if side<0:faces=[tuple(reversed(face)) for face in faces]
    return vertices,faces

def hoof_geometry(x,z,split):
    # Keep the16 bottom points per foot EXACTLY compatible with the retained
    # runtime and turn QA. Only the upper wall/coronet becomes lower/tapered.
    # This silhouette change does not correct lower-leg-driven sole tilt.
    outline=[(-.62,-1),(.62,-1),(1,-.68),(1,.58),(.64,1),(-.64,1),(-1,.58),(-1,-.68)]
    upper=[(-.56,-1),(.56,-1),(1,-.65),(1,.54),(.60,1),(-.60,1),(-1,.54),(-1,-.65)]
    verts=[]
    rings=[(.003,.88,1.0,0.),(.014,1.,1.,0.),(.046,.97,.96,.003),
           (.073,.86,.85,.010),(.102,.59,.67,.017)]
    for ring,(y,width,length,back) in enumerate(rings):
        for u,v in (outline if ring<2 else upper):
            forward=.074 if v<0 else .064
            verts.append((x+split*.027+u*.023*width,y,z+v*forward*length+back))
    # Ring winding points down on the bearing surface and up on the coronet.
    faces=[tuple(range(8))]
    for ring in range(len(rings)-1):
        for j in range(8):faces.append((ring*8+j,(ring+1)*8+j,(ring+1)*8+(j+1)%8,ring*8+(j+1)%8))
    faces.append(tuple(range(len(verts)-1,len(verts)-9,-1)))
    return verts,faces

def cloven_hoof(name,x,z,split,mat,bone):
    verts,faces=hoof_geometry(x,z,split)
    obj=mesh(name,verts,faces,mat,bone,(.072,.058,.046,1))
    # Restrained longitudinal keratin/rim variation is authored into the same
    # opaque vertex-color surface; all sixteen bearing points stay unchanged.
    for vertex,entry in zip(obj.data.vertices,obj.data.color_attributes['Coat'].data):
        p=unpoint(vertex.co)
        rim=smooth(.050,.098,p.y)
        groove=.5+.5*math.cos(math.atan2((p.x-x-split*.027)/.023,(p.z-z)/.074)*8.)
        value=.070+.031*rim+.006*groove*(1.-rim)
        entry.color=(value,value*(.058/.072),value*(.046/.072),1.)
    # Caps stay visually flat; the bevels catch ordinary scene light.
    obj.data.polygons[0].use_smooth=False;obj.data.polygons[-1].use_smooth=False
    return obj
def join(objects,name):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:obj.select_set(True)
    bpy.context.view_layer.objects.active=objects[0];bpy.ops.object.join();obj=bpy.context.object;obj.name=name
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True);return obj

def skin_anchor(body,origin,direction,inset=0.):
    """Intersect the final skin, not the ellipsoids removed by voxel remeshing.

    Tiny facial details otherwise float when the smoothing pass shrinks the
    nose. All hit corners must follow the same head bone as their rigid detail,
    so the attachment also survives runtime gaze and neck/head articulation.
    Coordinates and the ray direction use the exported +Y-up convention.
    """
    origin=Vector(origin);direction=Vector(direction).normalized()
    nearest=math.inf;hit=None
    for triangle in body.data.loop_triangles:
        a,b,c=[unpoint(body.matrix_world@body.data.vertices[i].co) for i in triangle.vertices]
        edge=b-a;other=c-a;cross=direction.cross(other);det=edge.dot(cross)
        if abs(det)<1.e-9:continue
        inverse=1./det;offset=origin-a;u=offset.dot(cross)*inverse
        if u<0. or u>1.:continue
        q=offset.cross(edge);v=direction.dot(q)*inverse
        if v<0. or u+v>1.:continue
        distance=other.dot(q)*inverse
        if distance>0. and distance<nearest:
            nearest=distance;hit=triangle
    assert hit is not None,('No facial skin intersection',tuple(origin))
    for index in hit.vertices:
        assert body.vertex_groups['head'].weight(index)>.999,('Facial attachment must follow head',index)
    return origin+direction*(nearest+inset)

def main():
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    coat=material('OROM goat coat',.91);keratin=material('OROM horn hoof and eye',.53)
    anatomy=[('ribcage',(0,.795,.045),(.236,.255,.565),0),('belly',(0,.68,.13),(.207,.178,.39),0),
        ('rump',(0,.815,.435),(.224,.225,.264),0),('shoulder',(0,.822,-.325),(.205,.233,.265),0),
        ('withers',(0,.994,-.275),(.128,.067,.235),0),('brisket',(0,.70,-.385),(.132,.184,.15),0),
        ('lower neck',(0,.975,-.50),(.137,.257,.175),-.32),('upper neck',(0,1.115,-.645),(.105,.174,.147),-.25),
        ('skull',(0,1.148,-.790),(.106,.139,.190),.15),('jaw',(0,1.03,-.88),(.079,.075,.162),0)]
    objects=[ellipsoid(n,at,size,coat,rotation=rot,collect=False) for n,at,size,rot in anatomy]
    # Keep the established front/muzzle contact neighbourhood while narrowing
    # the bridge progressively. The loft is fused into the same continuous skin.
    nasal_sections=[(-.805,1.13,.092,.112),(-.89,1.11,.079,.090),
                    (-.985,1.082,.065,.069),(-1.058,1.065,.055,.052),
                    (-1.101,1.064,.046,.039),(-1.123,1.064,.028,.027)]
    nasal_verts,nasal_faces=nasal_geometry(nasal_sections)
    objects.append(mesh('Tapered nasal bridge',nasal_verts,nasal_faces,coat,None,(.5,.5,.5,1),collect=False))
    for side in [-1,1]:
        for front in [True,False]:
            z=-.39 if front else .43;x=side*.185
            objects.extend([ellipsoid('shoulder muscle' if front else 'haunch',(x,.68,z),(.079 if front else .087,.205,.108 if front else .132),coat,collect=False),
                ellipsoid('upper leg',(x,.43,z+.025),(.052,.21,.065 if front else .074),coat,collect=False),
                ellipsoid('knee' if front else 'hock',(x,.31,z+.04),(.049,.055,.058),coat,collect=False),
                ellipsoid('tapered shin',(x,.20,z+.015),(.033,.15,.043),coat,collect=False)])
    body=join(objects,'Goat anatomical skin')
    remesh=body.modifiers.new('Continuous anatomical surface','REMESH');remesh.mode='VOXEL';remesh.voxel_size=.0185;remesh.use_smooth_shade=True
    bpy.ops.object.modifier_apply(modifier=remesh.name)
    soften=body.modifiers.new('Sculpt transition smoothing','SMOOTH');soften.factor=.54;soften.iterations=4
    bpy.ops.object.modifier_apply(modifier=soften.name)
    # Spend a fixed skin budget on the shoulder/head, instead of multiplying
    # the final triangles when the voxel grid becomes finer. Details add about
    #3000 triangles; the final whole-asset cap is checked before export.
    body.data.calc_loop_triangles()
    simplify=body.modifiers.new('Mobile surface budget','DECIMATE')
    simplify.ratio=min(1.,8000/max(len(body.data.loop_triangles),1))
    bpy.ops.object.modifier_apply(modifier=simplify.name)
    body.data.calc_loop_triangles()
    colorize(body,coat_color)
    for polygon in body.data.polygons:polygon.use_smooth=True
    parts.append(body)
    names=['root','body','neck','head','tail']
    for side in ['L','R']:
        for limb in ['front','rear']:names.extend([f'{limb}_{side}_upper',f'{limb}_{side}_lower'])
    names+=['ear_L','ear_R']
    for name in names:body.vertex_groups.new(name=name)
    for vertex in body.data.vertices:
        p=unpoint(vertex.co);weights={'body':1.}
        if p.z<-.30 and p.y>.69:
            nw=smooth(-.32,-.67,p.z)*smooth(.69,.84,p.y)
            # Blend behind the cranium, on a sloping neck/skull boundary.
            # Cheeks, horn roots and facial skin follow their rigid head
            # details together when the ordinary runtime turns its gaze.
            hw=smooth(-.60,-.78,p.z-.65*(p.y-1.08))
            weights={'body':1-nw,'neck':nw*(1-hw),'head':nw*hw}
        if p.y<.70 and abs(p.x)>.10 and (p.z<-.22 or p.z>.29):
            side='L' if p.x<0 else 'R';limb='front' if p.z<0 else 'rear';lw=1-smooth(.57,.70,p.y);lower=1-smooth(.26,.39,p.y)
            weights={'body':1-lw,f'{limb}_{side}_upper':lw*(1-lower),f'{limb}_{side}_lower':lw*lower}
        for name,weight in weights.items():
            if weight>.0001:body.vertex_groups[name].add([vertex.index],weight,'REPLACE')
    feature_anchors={}
    for side in [-1,1]:
        letter='L' if side<0 else 'R'
        ear_root=skin_anchor(body,(side*.30,1.205,-.745),(-side,0,0),.009)
        verts,faces,fur=ear_geometry(side,ear_root)
        ear=mesh('Cupped ear '+letter,verts,faces,coat,'ear_'+letter,(.32,.5,.32,1))
        for vertex,entry,mask in zip(ear.data.vertices,ear.data.color_attributes['Coat'].data,fur):
            colour=coat_color(unpoint(vertex.co));entry.color=(colour[0],colour[1],colour[2],mask)
        horn_verts,horn_faces=horn_geometry(side)
        mesh('Curved horn '+letter,horn_verts,horn_faces,keratin,'head',(.29,.235,.17,1))
        # A shallow iris and narrow horizontal pupil sit inside the actual skin;
        # lids follow that same remeshed surface rather than an assumed sphere.
        # Detail-surface alpha=.5 is a material tag, never transparency.
        eye_at=skin_anchor(body,(side*.30,1.17,-.827),(-side,0,0),.0045)
        eye=ellipsoid('Inset amber iris '+letter,eye_at,(.010,.0125,.027),keratin,'head',segments=12,rings=6);colorize(eye,lambda _p:(.36,.255,.10,.5))
        eye.data.calc_loop_triangles()
        pupil_verts,pupil_faces=pupil_geometry(side,eye_at)
        pupil_verts=[skin_anchor(eye,(side*.30,p[1],p[2]),(-side,0,0),-.0004 if i<len(pupil_verts)//2 else .0015)
                     for i,p in enumerate(pupil_verts)]
        mesh('Conforming horizontal pupil '+letter,pupil_verts,pupil_faces,keratin,'head',(.018,.013,.009,.5))
        for upper_lid in [True,False]:
            points=[];radii=[]
            for i in range(11):
                t=i/10;arc=math.sin(math.pi*t)
                y=1.17+arc*(.0105 if upper_lid else -.0085)
                z=-.827+(t-.5)*.055
                anchor=skin_anchor(body,(side*.30,y,z),(-side,0,0),.0005)
                points.append(anchor+Vector((side*.0015,0,0)))
                radii.append(.0014+arc*(.0016 if upper_lid else .0011))
            tube(('Upper lid ' if upper_lid else 'Lower lid ')+letter,points,radii,coat,'head',(.58,.5,.58,1),6)
        nostril_at=skin_anchor(body,(side*.040,1.079,-1.30),(0,0,1),.003)
        nostril=ellipsoid('Nostril '+letter,nostril_at,(.011,.007,.006),keratin,'head',segments=12,rings=6);colorize(nostril,lambda _p:(.045,.027,.022,1))
        feature_anchors['eye_'+letter]=list(eye_at);feature_anchors['nostril_'+letter]=list(nostril_at)
        feature_anchors['ear_root_'+letter]=list(ear_root)
        for front in [True,False]:
            limb='front' if front else 'rear';z=-.395 if front else .425
            for split in [-1,1]:
                cloven_hoof('Cloven toe '+limb+' '+letter,side*.185,z-.018,split,keratin,f'{limb}_{letter}_lower')
                tube('Dewclaw '+limb+' '+letter,[(side*.185+split*.023,.155,z+.043),(side*.185+split*.023,.137,z+.052)],[.011,.004],keratin,f'{limb}_{letter}_lower',(.10,.081,.063,1),5)
    # Five coarse anchors buried the end chords inside the narrowed muzzle.
    # Sample the actual skin more closely while retaining lip corners and inset.
    mouth_x=[-.045+i*.09/22 for i in range(23)]
    mouth_x[0],mouth_x[11],mouth_x[-1]=-.045,0.,.045
    mouth=[skin_anchor(body,(x,1.035,-1.30),(0,0,1),.0008) for x in mouth_x]
    tube('Mouth seam',mouth,[.0022]+[.0025]*21+[.0022],keratin,'head',(.055,.036,.030,1),6)
    feature_anchors['mouth_seam']=[list(p) for p in mouth]
    tube('Raised tapering tail',[(0,.88,.60),(0,.95,.75),(0,1.02,.84),(0,1.025,.88)],[.060,.045,.027,.003],coat,'tail',(.76,.76,.76,1),10)
    tube('Beard',[(0,.995,-.90),(0,.91,-.88),(0,.86,-.86)],[.047,.029,.001],coat,'head',(.8,.8,.8,1),9)
    data=bpy.data.armatures.new('PastureGoatRig');arm=bpy.data.objects.new('PastureGoatRig',data);bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active=arm;bpy.ops.object.mode_set(mode='EDIT')
    bones={'root':((0,.64,0),(0,.79,0),None),'body':((0,.76,.35),(0,.84,-.35),'root'),
        'neck':((0,.86,-.43),(0,1.12,-.68),'body'),'head':((0,1.12,-.68),(0,1.065,-1.06),'neck'),'tail':((0,.87,.59),(0,1.02,.84),'body')}
    for side in [-1,1]:
        letter='L' if side<0 else 'R'
        for front in [True,False]:
            limb='front' if front else 'rear';z=-.39 if front else .43
            bones[f'{limb}_{letter}_upper']=((side*.185,.69,z),(side*.185,.32,z+.035),'body')
            bones[f'{limb}_{letter}_lower']=((side*.185,.32,z+.035),(side*.185,.06,z-.02),f'{limb}_{letter}_upper')
        bones['ear_'+letter]=((side*.095,1.205,-.70),(side*.38,1.14,-.65),'head')
    for name,(head,tail,parent) in bones.items():
        bone=data.edit_bones.new(name);bone.head=point(head);bone.tail=point(tail)
        if parent:bone.parent=data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT');surface=join(parts,'PastureGoat')
    modifier=surface.modifiers.new('Living skeleton','ARMATURE');modifier.object=arm;surface.parent=arm
    surface.data.calc_loop_triangles();triangles=len(surface.data.loop_triangles);OUT.mkdir(parents=True,exist_ok=True);output=OUT/'goat.glb'
    assert triangles<=12000,('FAUNA03 triangle budget exceeded',triangles)
    coat_index=surface.data.color_attributes.find('Coat')
    assert coat_index>=0,'Authored Coat attribute is missing'
    surface.data.color_attributes.active_color_index=coat_index
    surface.data.color_attributes.render_color_index=coat_index
    bpy.ops.export_scene.gltf(filepath=str(output),export_format='GLB',export_animations=False,export_yup=True,export_normals=True,
        export_materials='EXPORT',export_skins=True,export_def_bones=True,export_all_influences=False,export_attributes=True,
        export_vertex_color='ACTIVE',export_all_vertex_colors=False)
    raw=output.read_bytes()
    json_size,json_kind=struct.unpack_from('<II',raw,12)
    assert json_kind==0x4E4F534A,'Expected GLB JSON chunk'
    exported=json.loads(raw[20:20+json_size])
    primitives=[p for m in exported['meshes'] for p in m['primitives']]
    assert len(primitives)==2 and all(exported['accessors'][p['attributes']['COLOR_0']]['type']=='VEC4' for p in primitives),'Opaque semantic color alpha was lost'
    assert all(m.get('alphaMode','OPAQUE')=='OPAQUE' for m in exported['materials']),'Goat materials must remain opaque'
    result={'creator':'OROM project','asset_license':'CC0-1.0','blender':bpy.app.version_string,'bytes':len(raw),
        'sha256':hashlib.sha256(raw).hexdigest(),'triangles':triangles,'material_surfaces':2,'bones':list(bones),
        'forward':'-Z','muzzle_rest':[0,1.065,-1.112],
        'sole_rest':{'front_L':[-.185,.003,-.413],'front_R':[.185,.003,-.413],
                     'rear_L':[-.185,.003,.407],'rear_R':[.185,.003,.407]},
        'hoof_geometry':'Two bevelled eight-sided toe wedges per foot, flat bearing soles and an open cleft; rigidly weighted to the retained lower limb.',
        'feature_anchors':feature_anchors,
        'feature_attachment':'Eyes, nostrils and mouth seam inset against final skin triangle intersections; the contacted skin follows the same head bone as each detail.',
        'authorship':'Original sculpted procedural goat; no imported model, motion, texture or audio.',
        'limits':'Stylized anatomical art and procedural movement, not photogrammetry or captured animal animation.'}
    (OUT/'manifest.json').write_text(json.dumps(result,indent=2)+'\n');print('OROM_RURAL_GOAT_BUILT '+json.dumps(result))
if __name__=='__main__':main()
