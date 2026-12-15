#!/usr/bin/env python3
"""Original sculpted pasture goat: Blender4.3.2, metres, +Y up, faces-Z.

Connected anatomical volumes are voxel remeshed, softened and simplified.
The narrow face, withers, tapered legs and cloven toe wedges carry the close
silhouette; pigment variation is baked into vertices, not a runtime fur layer.
The original 15-bone rest skeleton and muzzle contact marker remain unchanged.
No external model, texture or animation is used.
"""
import hashlib
import json
import math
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
    c=m.node_tree.nodes.new('ShaderNodeVertexColor');c.layer_name='Coat'
    m.node_tree.links.new(c.outputs['Color'],shader.inputs['Base Color']);return m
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
def mesh(name,vertices,faces,mat,bone,color):
    data=bpy.data.meshes.new(name);data.from_pydata([point(v) for v in vertices],[],faces);data.update()
    obj=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(obj);obj.data.materials.append(mat)
    obj.vertex_groups.new(name=bone).add(list(range(len(data.vertices))),1.,'REPLACE')
    for polygon in data.polygons:polygon.use_smooth=True
    colorize(obj,lambda _p:color);parts.append(obj);return obj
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
    dorsal=(1-smooth(.045,.145,abs(p.x)))*smooth(.88,1.035,p.y)
    trunk=smooth(-.61,-.31,p.z)*(1-smooth(.43,.64,p.z))
    flank=.19*math.exp(-((p.z-.13)/.46)**2-((p.y-.78)/.23)**2)
    socks=(1-smooth(.16,.36,p.y))*smooth(.10,.15,abs(p.x))
    face=smooth(-.68,-.86,p.z)*smooth(.86,1.04,p.y)
    blaze=1-smooth(.018,.060,abs(p.x))
    muzzle=1-smooth(-1.085,-1.00,p.z)
    patch=max(.055,.76*dorsal*trunk,flank*trunk,.64*socks,
              face*(.63*(1-blaze)+.40*muzzle))
    # A low-contrast baked pigment value. This is not simulated hair or a normal
    # map, and adds no texture, draw call or per-fragment noise calculation.
    pigment=.5+.5*math.sin(p.x*22+p.z*14)*math.sin(p.y*18-p.z*7)
    return (patch,pigment,patch,1)

def cloven_hoof(name,x,z,split,mat,bone):
    # Flat bearing surface at the retained y=.003 rest sole. The two toes have
    # a genuine open cleft and a broad heel, bevelled toe and sloping coronet.
    # Eight-point rings replace the former ellipsoids without extra surfaces.
    outline=[(-.62,-1),(.62,-1),(1,-.68),(1,.58),(.64,1),(-.64,1),(-1,.58),(-1,-.68)]
    verts=[]
    rings=[(.003,.88,1.0,0.),(.014,1.,1.,0.),(.087,.88,.87,.009),(.116,.63,.68,.018)]
    for y,width,length,back in rings:
        for u,v in outline:
            forward=.074 if v<0 else .064
            verts.append((x+split*.027+u*.023*width,y,z+v*forward*length+back))
    # Ring winding points down on the bearing surface and up on the coronet.
    faces=[tuple(range(8))]
    for ring in range(3):
        for j in range(8):faces.append((ring*8+j,(ring+1)*8+j,(ring+1)*8+(j+1)%8,ring*8+(j+1)%8))
    faces.append(tuple(range(31,23,-1)))
    obj=mesh(name,verts,faces,mat,bone,(.072,.058,.046,1))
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
        a,b,c=[unpoint(body.data.vertices[i].co) for i in triangle.vertices]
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
    anatomy=[('ribcage',(0,.79,.05),(.245,.265,.57),0),('belly',(0,.68,.13),(.215,.19,.39),0),
        ('rump',(0,.81,.44),(.235,.235,.26),0),('shoulder',(0,.81,-.36),(.215,.255,.24),0),
        ('withers',(0,1.005,-.31),(.15,.08,.19),0),('brisket',(0,.66,-.4),(.145,.225,.17),0),
        ('lower neck',(0,.96,-.51),(.15,.278,.178),-.32),('upper neck',(0,1.12,-.64),(.115,.185,.15),-.25),
        ('skull',(0,1.145,-.795),(.116,.145,.205),.15),('nasal bridge',(0,1.11,-.931),(.086,.089,.18),.19),
        ('muzzle',(0,1.065,-1.004),(.089,.078,.122),.08),('jaw',(0,1.025,-.87),(.088,.092,.154),0)]
    objects=[ellipsoid(n,at,size,coat,rotation=rot,collect=False) for n,at,size,rot in anatomy]
    for side in [-1,1]:
        for front in [True,False]:
            z=-.39 if front else .43;x=side*.185
            objects.extend([ellipsoid('shoulder muscle' if front else 'haunch',(x,.68,z),(.092,.22,.115 if front else .139),coat,collect=False),
                ellipsoid('upper leg',(x,.43,z+.025),(.052,.21,.065 if front else .074),coat,collect=False),
                ellipsoid('knee' if front else 'hock',(x,.31,z+.04),(.049,.055,.058),coat,collect=False),
                ellipsoid('tapered shin',(x,.20,z+.015),(.033,.15,.043),coat,collect=False)])
    body=join(objects,'Goat anatomical skin')
    remesh=body.modifiers.new('Continuous anatomical surface','REMESH');remesh.mode='VOXEL';remesh.voxel_size=.0215;remesh.use_smooth_shade=True
    bpy.ops.object.modifier_apply(modifier=remesh.name)
    soften=body.modifiers.new('Sculpt transition smoothing','SMOOTH');soften.factor=.70;soften.iterations=3
    bpy.ops.object.modifier_apply(modifier=soften.name)
    simplify=body.modifiers.new('Mobile surface budget','DECIMATE');simplify.ratio=.36;bpy.ops.object.modifier_apply(modifier=simplify.name)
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
        ear=[(side*.09,1.205,-.70),(side*.22,1.18,-.67),(side*.34,1.13,-.64),(side*.395,1.14,-.65)];verts=[]
        for center,w in zip(ear,[.023,.060,.049,.001]):
            for j in range(8):
                a=j*math.tau/8;verts.append(Vector(center)+Vector((0,math.sin(a)*w*.33,math.cos(a)*w)))
        faces=[tuple(range(7,-1,-1))]
        for i in range(3):
            for j in range(8):faces.append((i*8+j,i*8+(j+1)%8,(i+1)*8+(j+1)%8,(i+1)*8+j))
        faces.append(tuple(range(24,32)));mesh('Earlobe '+letter,verts,faces,coat,'ear_'+letter,(.32,.32,.32,1))
        hp=[];hr=[]
        for i in range(13):
            t=i/12;hp.append((side*(.075+.07*t),1.25+.31*math.sin(t*1.46),-.75+.21*t*t));hr.append((.040*(1-t)**.68+.001)*(1+.075*math.sin(i*math.pi)))
        tube('Curved horn '+letter,hp,hr,keratin,'head',(.29,.235,.17,1),12)
        eye_at=skin_anchor(body,(side*.30,1.17,-.827),(-side,0,0),.006)
        eye=ellipsoid('Amber eye '+letter,eye_at,(.018,.021,.028),keratin,'head',segments=12,rings=6);colorize(eye,lambda _p:(.48,.33,.11,1))
        pupil_at=eye_at+Vector((side*.015,0,-.004))
        pupil=ellipsoid('Horizontal pupil '+letter,pupil_at,(.006,.006,.021),keratin,'head',segments=12,rings=6);colorize(pupil,lambda _p:(.018,.013,.009,1))
        nostril_at=skin_anchor(body,(side*.050,1.079,-1.30),(0,0,1),.004)
        nostril=ellipsoid('Nostril '+letter,nostril_at,(.013,.009,.008),keratin,'head',segments=12,rings=6);colorize(nostril,lambda _p:(.045,.027,.022,1))
        feature_anchors['eye_'+letter]=list(eye_at);feature_anchors['nostril_'+letter]=list(nostril_at)
        for front in [True,False]:
            limb='front' if front else 'rear';z=-.395 if front else .425
            for split in [-1,1]:
                cloven_hoof('Cloven toe '+limb+' '+letter,side*.185,z-.018,split,keratin,f'{limb}_{letter}_lower')
                tube('Dewclaw '+limb+' '+letter,[(side*.185+split*.023,.155,z+.043),(side*.185+split*.023,.137,z+.052)],[.011,.004],keratin,f'{limb}_{letter}_lower',(.10,.081,.063,1),5)
    mouth=[skin_anchor(body,(x,1.035,-1.30),(0,0,1),.0008) for x in [-.052,-.026,0,.026,.052]]
    tube('Mouth seam',mouth,[.0022,.0025,.0025,.0025,.0022],keratin,'head',(.055,.036,.030,1),6)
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
    bpy.ops.export_scene.gltf(filepath=str(output),export_format='GLB',export_animations=False,export_yup=True,export_normals=True,
        export_materials='EXPORT',export_skins=True,export_def_bones=True,export_all_influences=False,export_attributes=True)
    raw=output.read_bytes();result={'creator':'OROM project','asset_license':'CC0-1.0','blender':bpy.app.version_string,'bytes':len(raw),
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
