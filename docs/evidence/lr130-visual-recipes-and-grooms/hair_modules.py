#!/usr/bin/env python3
"""Procedural, original modular hair shells. Only the exact LR130 adult rig datum."""
from argparse import ArgumentParser
from collections import Counter
from functools import lru_cache
from hashlib import sha256
import importlib.util
import json
import math
from pathlib import Path
import struct
import sys

HERE=Path(__file__).resolve().parent
RIG_REL='orom-lr130-shared-character-rig/src/rig-contract.json'
RIG_SHA='3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99'
RIG_SCHEMA='orom.lr130.villager-adult-original-rig/1'
SLOT='Anchor_Hair'
RIG_PROFILE='original_adult_neutral_a'
# Whole scalp shell width is defined by the authored rig fit; the angular controls are original.
STYLES={
    'crop_soft':{
        'label':'Кӯтоҳи нарм','form':'low even crown and squared, unobtrusive temple line',
        'front':1.145,'side':1.511,'back':1.825,'height_m':.0080,'width_m':.0076,
        'rear_length_m':.0010,'scallops':3,'scallop_angle':.014,'scallop_m':.0008,
        'sweep_angle':.013,'sweep_m':.0003,'tone':'#4C3B32',
    },
    'side_part':{
        'label':'Ҷудо аз паҳлӯ','form':'offset wedge and part indentation, diagonal front line',
        'front':1.108,'side':1.536,'back':1.885,'height_m':.0130,'width_m':.0081,
        'rear_length_m':.0030,'scallops':3,'scallop_angle':.014,'scallop_m':.0008,
        'sweep_angle':.130,'sweep_m':.0047,'tone':'#594239',
    },
    'short_curl':{
        'label':'Ҷингилаи кӯтоҳ','form':'quiet scalloped outline and grouped small crown bends',
        'front':1.168,'side':1.530,'back':1.882,'height_m':.0128,'width_m':.0082,
        'rear_length_m':.0020,'scallops':9,'scallop_angle':.058,'scallop_m':.0033,
        'sweep_angle':.021,'sweep_m':.0008,'tone':'#483B3B',
    },
    'brushed_back':{
        'label':'Ба ақиб шонашуда','form':'raised temple line, broad swept crown and longer taper at the nape',
        'front':.776,'side':1.482,'back':2.050,'height_m':.0115,'width_m':.0080,
        'rear_length_m':.0100,'scallops':4,'scallop_angle':.017,'scallop_m':.0011,
        'sweep_angle':.047,'sweep_m':.0028,'tone':'#634C42',
    },
}
SLICES=32
RINGS=12

def base_helpers():
    p=HERE/'base_fit.py'
    spec=importlib.util.spec_from_file_location('lr130_exact_base_fit',p)
    module=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

BASE=base_helpers()


def check(ok,reason):
    if not ok:
        raise ValueError(reason)


def enc(o):
    return (json.dumps(o,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False)+'\n').encode('utf-8')


def digest(raw):
    return sha256(raw).hexdigest()


def read_ref(shared):
    p=shared/RIG_REL
    check(p.is_file() and p.resolve()==p and 1<=p.stat().st_size<=24000,'exact local Fleet rig contract required')
    return p.read_bytes()


def rig(raw):
    check(type(raw) is bytes and digest(raw)==RIG_SHA,'wrong unreviewed coordinate contract bytes')
    d=json.loads(raw)
    s=d['coordinate_system']
    check(d['schema']==RIG_SCHEMA and d['profile']==RIG_PROFILE and d['units']=='meter' and
          (s['handedness'],s['up'],s['character_forward'],s['anatomical_left'])==('right','+Y','+Z','+X') and
          len(d['joints'])==21 and len(d['slots'])==8 and
          d['rest']['joint_basis_rotation_xyzw']==[0,0,0,1] and
          d['rest']['joint_local_scale_xyz']==[1,1,1],'different axes, skin or rig')
    anchors={r['name']:r for r in d['slots']}
    joints={r['name']:r for r in d['joints']}
    assert_anchor=anchors[SLOT]
    check(assert_anchor['parent']=='Head' and assert_anchor['rest_m']==[0,1.752,-.010] and
          joints['Head']['rest_m']==[0,1.554,0] and
          anchors['Anchor_Headwear']['rest_m']==assert_anchor['rest_m'] and
          d['fit']['headwear_and_hair_are_different_uses_of_overlapping_datum'] is True and
          d['fit']['age_shape_or_scale'].startswith('not specified; adult art profile only'),
          'scalp and headwear must not be conflated')
    f=d['fit']
    # A constructed design ellipse from the envelope, not a measured scalp surface.
    # Preserve the Head/anchor relationship and never infer a youth or elder rig.
    radius=f['scalp_half_width_nominal']
    anchor=tuple(assert_anchor['rest_m'])
    cy=joints['Head']['rest_m'][1]+(anchor[1]-joints['Head']['rest_m'][1])*.603
    cr=d['rest']['headroom_m']-.010-cy
    return {'anchor':anchor,'center_y':cy,'crown_radius':cr,'scalp_radius':radius,
            'front_skin_limit':f['face_zone_front_z_max_nominal'],
            'outer_side_limit':f['headwear_half_width_min_where_ears_overlap'],
            'top_limit':d['rest']['headroom_m']+f['headwear_clearance_extra_over_base_groom'],
            'fit_level':'EXACT_ADULT_RIG_ANCHOR_AND_NOMINAL_ENVELOPE_ONLY'}


def shape_end(t,style):
    front=max(0.,math.cos(t))
    back=max(0.,-math.cos(t))
    end=style['side']+(style['front']-style['side'])*front**2+(style['back']-style['side'])*back**2
    end+=style['sweep_angle']*math.sin(t)*front+style['scallop_angle']*math.cos(style['scallops']*t)
    return end


def direction(t,phi):
    return (math.sin(t)*math.sin(phi),math.cos(phi),math.cos(t)*math.sin(phi))


def safe_end(ray,t,style):
    end=shape_end(t,style)
    z=math.cos(t)
    if z>=.34:
        fade=min(1.,(z-.34)/.32)
        flare=0.
        if style is STYLES['side_part']:flare=.0045*math.sin(t/.91)-.0015
        elif style is STYLES['short_curl']:flare=-.0030+.0037*math.cos(7*t+.45)
        elif style is STYLES['brushed_back']:flare=.0115
        h=1.707+(.028+flare)*fade
    else:
        h=1.704-.110*max(0.,-z)**2
    # Angles nearest the face and ears stop before the actual visible features.
    # This is an original hairline design, not part of the stock shape.
    def y(phi):
        v=direction(t,phi)
        return BASE.ORIGIN[1]+v[1]*ray(v)
    if y(end)>=h:
        return end
    lo,hi=0.,end
    for _ in range(13):
        mid=(lo+hi)/2
        if y(mid)>=h:lo=mid
        else:hi=mid
    return lo


def vertex(aa,ray,t,progress,style,inner,end):
    front=max(0.,math.cos(t))
    back=max(0.,-math.cos(t))
    phi=end*progress
    vec=direction(t,phi)
    asym=math.sin(t+.40)*math.sin(phi)*(1-.40*progress)*style['sweep_m']
    ridges=style['scallop_m']*math.cos(style['scallops']*t+.8*phi)*math.sin(phi)*(.63+.25*math.cos(2*phi))
    crease=0.
    if style is STYLES['side_part']:
        part_angle=-.64-.17*progress
        diff_angle=math.atan2(math.sin(t-part_angle),math.cos(t-part_angle))
        crease=.0029*math.exp(-(diff_angle/.14)**2)*math.sin(phi)*(1-.35*progress)
    crown=math.cos(phi)**2
    depth=style['height_m']*crown+style['width_m']*(1.-crown)
    if style is STYLES['short_curl']:
        depth-=.0030*crown*math.sin(phi)*(.5+.5*math.cos(8*t+1.6*phi))
    elif style is STYLES['side_part']:
        depth+=.0018*math.sin(phi)*math.sin(3*t+.45)
    depth+=style['rear_length_m']*back**3*(1.-crown)*.75+asym+ridges-crease
    depth=max(.0043,min(.0129,depth*(1.-.41*progress**8)))
    # The seam returns just inside the scalp; the external shell is not sunk into it.
    if inner:
        depth=(depth-.0048)*(1.-progress**5)-.0024*progress**5
    stretch=ray(vec)+depth
    w=tuple(a+x*stretch for a,x in zip(BASE.ORIGIN,vec))
    return tuple(round(x-a,5) for x,a in zip(w,aa['anchor']))



def diff(a,b):
    return tuple(x-y for x,y in zip(a,b))


def cross(a,b):
    x,y,z=a
    i,j,k=b
    return (y*k-z*j,z*i-x*k,x*j-y*i)


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def normalize(a):
    length=math.sqrt(dot(a,a))
    check(length>1e-12 and math.isfinite(length),'invalid normal')
    return tuple(x/length for x in a)


def geometry(aa,head,style):
    state=BASE.rays(head)
    ray=lru_cache(maxsize=16384)(lambda d:BASE.cast(state,d))
    ts=[2*math.pi*j/SLICES for j in range(SLICES)]
    ends=[safe_end(ray,t,style) for t in ts]
    def shell(inner):
        vs=[vertex(aa,ray,0.,0.,style,inner,ends[0])]
        vs+= [vertex(aa,ray,ts[j],i/RINGS,style,inner,ends[j])
              for i in range(1,RINGS+1) for j in range(SLICES)]
        face=[(0,1+j,1+(j+1)%SLICES) for j in range(SLICES)]
        for i in range(RINGS-1):
            p=1+i*SLICES
            q=p+SLICES
            for j in range(SLICES):
                k=(j+1)%SLICES
                face.extend(((p+j,q+j,q+k),(p+j,q+k,p+k)))
        return vs,face
    outer,oo=shell(False)
    inner,ii=shell(True)
    base=len(outer)
    faces=oo+[(c+base,b+base,a+base) for a,b,c in ii]
    rim=1+(RINGS-1)*SLICES
    for j in range(SLICES):
        a,b=rim+j,rim+(j+1)%SLICES
        c,d=a+base,b+base
        faces.extend(((a,c,d),(a,d,b)))
    verts=outer+inner
    normals=[[0.,0.,0.] for _ in verts]
    edges=Counter()
    volume=0.
    for a,b,c in faces:
        x,y,z=verts[a],verts[b],verts[c]
        n=cross(diff(y,x),diff(z,x))
        check(dot(n,n)>1.0e-12,'degenerate emitted triangle')
        volume+=dot(x,cross(y,z))/6
        for k in (a,b,c):
            for i,num in enumerate(n):
                normals[k][i]+=num
        for k,j in ((a,b),(b,c),(c,a)):
            edges[(k,j)]+=1
    check(all(num==1 and edges[(j,k)]==1 for (k,j),num in edges.items()) and volume>0.,
          'nonmanifold, non-watertight or inverted original shell')
    norms=[tuple(round(q,7) for q in normalize(n)) for n in normals]
    xyz=[tuple(p+a for p,a in zip(v,aa['anchor'])) for v in verts]
    # This is an envelope test only, not an actual face/ear/body collision scan.
    check(all(abs(x)<=aa['outer_side_limit'] and 1.597<=y<=aa['top_limit'] and
              z<=aa['front_skin_limit']-.020 and (z<.067 or y>1.676)
              for x,y,z in xyz),'nominal head/forehead envelope exceedance')
    clearance=BASE.safe_envelope(head,xyz,oo)
    check(clearance['possible_protected_AABB_overlap_pairs']==0,'possible exact brow, eye, nose or ear overlap')
    # Independently based radial tests at all outer vertices and all exterior face centroids.
    samples=xyz[:len(outer)]+[tuple(sum(xyz[i][k] for i in f)/3 for k in range(3)) for f in oo]
    separation=[]
    for pt in samples:
        direction_vector=BASE.sub(pt,BASE.ORIGIN)
        dist=BASE.norm(direction_vector)
        unit=BASE.mul(direction_vector,1/dist)
        separation.append(dist-ray(unit))
    check(min(separation)>.00045,'outer scalp surface acceptance samples clip or float at the tested scalp ring')
    rimseam=[]
    for pt in xyz[base+rim:]:
        relative=BASE.sub(pt,BASE.ORIGIN)
        dist=BASE.norm(relative)
        rimseam.append(dist-ray(BASE.mul(relative,1/dist)))
    check(max(rimseam)<-.0015,'inner rim must meet skin on same fixed adult build')
    clearance.update(sampled_exterior_scalp_points=len(samples),
                     smallest_exterior_sample_offset_mm=round(min(separation)*1000,3),
                     largest_exterior_sample_offset_mm=round(max(separation)*1000,3),
                     inner_rim_sample_count=len(rimseam),largest_inner_rim_offset_mm=round(max(rimseam)*1000,3))
    return verts,norms,faces,len(oo),xyz,volume,clearance


def linearhex(code):
    rgb=(int(code[1+i:3+i],16)/255 for i in (0,2,4))
    return [round(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4,7) for x in rgb]



def color_tints(key):
    """Quiet original strand modulation embedded as palette-neutral vertex color."""
    vals=[.91]
    for i in range(1,RINGS+1):
        p=i/RINGS
        for j in range(SLICES):
            t=2*math.pi*j/SLICES
            if key=='side_part':
                angle=-.64-.17*p
                d=math.atan2(math.sin(t-angle),math.cos(t-angle))
                line=math.exp(-(d/.145)**2)*min(1.,2*p)
                z=.80+.12*math.cos(6*t+1.4*p)**2+.19*line
            elif key=='short_curl':
                z=.68+.29*(.5+.5*math.cos(7*t+12.8*p+math.cos(3*t)))**1.5
                z=.89+(z-.89)*min(1.,3*p)
            elif key=='brushed_back':
                z=.79+.17*(.5+.5*math.cos(8*t+3.9*p))**1.3
                z=.9+(z-.9)*min(1.,3*p)
            else:
                z=.87+.08*math.cos(9*t+1.2*p)**2
            vals.append(z)
    vals+=vals.copy()
    return [b for x in vals for b in (min(255,round(x*255)),)*3+(255,)]


def glb(verts,normals,faces,key,data):
    binary=bytearray()
    views=[]
    access=[]
    def append(values,itemfmt,tn,vec,count,include_bounds):
        off=len(binary)
        binary.extend(struct.pack('<'+itemfmt*len(values),*values))
        views.append({'buffer':0,'byteLength':len(binary)-off,'byteOffset':off,'target':34963 if tn==5123 else 34962})
        ac={'bufferView':len(views)-1,'componentType':tn,'count':count,'type':vec}
        if include_bounds:
            pts=[struct.unpack('<f',struct.pack('<f',n))[0] for n in values]
            ac['min']=[min(pts[i::3]) for i in range(3)]
            ac['max']=[max(pts[i::3]) for i in range(3)]
        access.append(ac)
        while len(binary)%4:binary.append(0)
    append([q for p in verts for q in p],'f',5126,'VEC3',len(verts),True)
    append([q for p in normals for q in p],'f',5126,'VEC3',len(normals),False)
    append(color_tints(key),'B',5121,'VEC4',len(verts),False)
    access[-1]['normalized']=True
    append([j for f in faces for j in f],'H',5123,'SCALAR',3*len(faces),False)
    g={
      'asset':{'version':'2.0','generator':'OROM LR130 original portable hair-shell generator'},
      'scene':0,'scenes':[{'nodes':[0]}],
      'nodes':[{'name':'LR130_Hair_'+key,'mesh':0,'extras':{
          'attach_under_exact_anchor':SLOT,'authored_Rig_parent_bone':'Head',
          'rig_contract_sha256':RIG_SHA,'base_adult_glb_sha256':BASE.BASE_SHA,'rig_profile_only':RIG_PROFILE,
          'requires_base_hair_hidden_in_a_future_adapter':'Hair_Base',
          'headwear_or_another_hair_layer_clearance_proven':False,
          'offset_baked_inside_attachment_local_geometry_not_scene_root':True}}],
      'meshes':[{'name':key,'primitives':[{'attributes':{'POSITION':0,'NORMAL':1,'COLOR_0':2},'indices':3,'material':0,'mode':4}]}],
      'materials':[{'name':'LR130_Hair_Overrideable',
           'pbrMetallicRoughness':{'baseColorFactor':[*linearhex(data['tone']),1.0],'metallicFactor':0.0,
                                    'roughnessFactor':.94},'doubleSided':False,'alphaMode':'OPAQUE'}],
      'buffers':[{'byteLength':len(binary)}],'bufferViews':views,'accessors':access,
    }
    raw=json.dumps(g,ensure_ascii=True,sort_keys=True,separators=(',',':'),allow_nan=False).encode('ascii')
    while len(raw)%4:raw+=b' '
    return (struct.pack('<4sII',b'glTF',2,12+8+len(raw)+8+len(binary))+
            struct.pack('<I4s',len(raw),b'JSON')+raw+
            struct.pack('<I4s',len(binary),b'BIN\0')+bytes(binary))


def generated(raw,base_raw):
    aa=rig(raw)
    head=BASE.exact_base(base_raw)
    check(BASE.near(head['rig_world_anchor'],aa['anchor']),'exact rig GLB and contract anchor must match')
    artifacts={}
    evidence={}
    shaped={}
    for key,data in STYLES.items():
        verts,norms,faces,outer_count,xyz,volume,clearance=geometry(aa,head,data)
        asset=glb(verts,norms,faces,key,data)
        name=key+'.glb'
        artifacts[name]=asset
        shaped[key]=(xyz,faces[:outer_count])
        evidence[key]={'asset':name,'sha256':digest(asset),'bytes':len(asset),
                       'label_tg':data['label'],'silhouette':data['form'],
                       'vertices':len(verts),'triangles':len(faces),'outer_triangles':outer_count,
                       'bounds_abs_mm':[[round(1000*q,2) for q in op(a)] for op,a in (
                         (lambda z:map(min,zip(*z)),xyz),(lambda z:map(max,zip(*z)),xyz))],
                       'positive_shell_volume_mm3':round(volume*1e9,2),'exact_adult_rest_mesh':clearance}
    return aa,artifacts,evidence,shaped


def main():
    check(sys.flags.isolated and sys.dont_write_bytecode,'run with -IB or -IOB')
    ap=ArgumentParser(description=__doc__)
    ap.add_argument('--shared',type=Path,default=HERE.parent)
    ap.add_argument('--write',action='store_true',help='write detached pieces inside this one package only')
    args=ap.parse_args()
    aa,data,proof,_=generated(read_ref(args.shared.resolve()),BASE.checked_base(args.shared.resolve()))
    if args.write:
        dest=HERE/'hair'
        if not dest.exists():dest.mkdir(mode=0o700)
        check(dest.is_dir() and dest.resolve()==dest,'refuse alternate output target')
        for name,b in data.items():
            p=dest/name
            check(not p.exists() or p.resolve()==p,'refuse alternate output file')
            p.write_bytes(b)
    else:
        for name,b in data.items():
            p=HERE/'hair'/name
            check(p.is_file() and p.resolve()==p and p.read_bytes()==b,'replay did not match frozen GLB')
    sys.stdout.buffer.write(enc({
      'schema':'orom.lr130.original-adult-modular-hair-registry/1',
      'status':'GENERATED_ADULT_ART_MODULES_REST_MESH_CHECKED__NO_ADULT_ACTOR_MODELED_OR_IMPORTED',
      'parent_slot':SLOT,'rig_profile':RIG_PROFILE,'rig_sha256':RIG_SHA,'original_module_count':len(data),
      'adult_anchor_m':list(aa['anchor']),'fitted_to_verified_datum_and_nominal_limits':True,
      'exact_detached_base_glb_sha256':BASE.BASE_SHA,
      'neutral_rest_sampled_scalp_fit_and_conservative_feature_separation_proven':True,
      'full_motion_deformation_or_all_mesh_intersection_proven':False,
      'age_shape_scaling_or_hair_headwear_stacking_proven':False,
      'module_assets':proof,'native_or_scene_mount_or_full_NPC':False,
    }))


if __name__=='__main__':
    main()
