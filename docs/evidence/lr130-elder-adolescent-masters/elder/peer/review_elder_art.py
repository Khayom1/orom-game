#!/usr/bin/env python3
"""Exact detached LR130 elder review: GLB algebra and neutral surface samples only."""
from collections import Counter
from copy import deepcopy
from hashlib import sha256
import json
import math
from pathlib import Path
import struct
import subprocess
import sys

HERE=Path(__file__).resolve().parent
ELDER=HERE.parent/'orom-lr130-age-character-rigs'/'elder'
ADULT=HERE.parent/'orom-lr130-shared-character-rig-v1.1'
ELDER_MAN='8bfcd71c27a0b1769cb642ea6a0d4e56796fc10d4b25c463f1bf479949267aed'
ELDER_SUMS='45dfc5247ff20f2b7cf25baeec3257711aff6ab74f7fe175b293c7e0308d4348'
ELDER_GLB='3d9fc43437c357a00dc92d7cb6b34e7ccadb95bda9e67adfd18012bc04ee5e30'
ELDER_RIG='9bdef9b47122e9a9a7f639fce3db220e41ab1b174d53ba4fbcc3aa2328e60836'
ELDER_REF='38dd75496db9547fe3353520d8472cc03eefaf9f6002e1fcca48cc0e3ecc8466'
ADULT_MAN='03b521b3f30e2ce3652e86a031e991bcda47748855c05d54195bea20980dfb46'
ADULT_GLB='5947fb4afee1e1613d9be377a5b0b5bcb7f74aeca3d5e82e5f2d575badc0af0e'
ADULT_RIG='3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99'
ORIGIN=(0.,1.565,.050)
FMT={5121:'B',5123:'H',5126:'f'}
N={'SCALAR':1,'VEC3':3,'VEC4':4,'MAT4':16}


def need(x,why):
    if not x:raise ValueError(why)


def sha(x):
    return sha256(x).hexdigest()


def read(p,x):
    need(p.is_file() and p.resolve()==p and 0<p.stat().st_size<=3_000_000,'fixed regular preimage path')
    b=p.read_bytes()
    need(sha(b)==x,'byte pin differs: '+p.name)
    return b


def doc(p,d):
    return json.loads(read(p,d))


def closure(d,dig):
    m=doc(d/'freeze-manifest.json',dig)
    files={}
    for k,v in m['files'].items():
        need(all(q and not q.startswith('.') for q in k.split('/')),'literal file in freeze')
        files[k]=read(d/k,v['sha256'])
        need(len(files[k])==v['bytes'],'length mismatch')
    return m,files


def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))


def add(a,b):
    return tuple(x+y for x,y in zip(a,b))


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def norm(a):
    return math.sqrt(dot(a,a))


def cross(a,b):
    x,y,z=a
    i,j,k=b
    return y*k-z*j,z*i-x*k,x*j-y*i


def near(a,b,t=2e-7):
    return len(a)==len(b) and all(abs(x-y)<=t for x,y in zip(a,b))


def glb(b):
    magic,ver,total,nt,tag=struct.unpack_from('<4sIII4s',b)
    size,kind=struct.unpack_from('<I4s',b,20+nt)
    g=json.loads(b[20:20+nt])
    p=b[28+nt:]
    need((magic,ver,total,tag,kind,size)==(b'glTF',2,len(b),b'JSON',b'BIN\0',len(p)) and
         not nt%4 and not size%4,'packed GLB v2')
    need(set(g)=={'asset','accessors','bufferViews','buffers','materials','meshes','nodes','scene','scenes','skins'} and
         len(g['buffers'])==1 and set(g['buffers'][0])=={'byteLength'},'no animation or external URI/texture')
    actual=g['buffers'][0]['byteLength']
    need(actual<=len(p)<=actual+3 and p[actual:]==b'\0'*(len(p)-actual),'direct BIN range and zero pad')
    spans=sorted((v['byteOffset'],v['byteOffset']+v['byteLength']) for v in g['bufferViews'])
    need(all(0<=a<b<=actual and a%4==0 for a,b in spans) and
         all(x[1]<=y[0] for x,y in zip(spans,spans[1:])),'no overlapping or displaced accessors')
    return g,p


def packed(g,b,ix,typ,component):
    a=g['accessors'][ix]
    v=g['bufferViews'][a['bufferView']]
    need(a['type']==typ and a['componentType']==component and
         not set(a)&{'normalized','sparse','byteOffset'} and 'byteStride' not in v and v['buffer']==0,
         'known non-sparse packed attribute')
    s=struct.Struct('<'+FMT[component]*N[typ])
    start=v['byteOffset']
    end=start+v['byteLength']
    need(end-start==a['count']*s.size and 0<=start<end<=len(b),'typed reader bounds')
    return tuple(s.iter_unpack(b[start:end]))


def tree(g,rig):
    nodes=g['nodes']
    ii={n['name']:i for i,n in enumerate(nodes)}
    sk=g['skins'][0]
    need(len(nodes)==len(ii)==32 and len(g['meshes'])==len(g['skins'])==len(g['scenes'])==1 and
         g['scene']==0 and g['scenes'][0]['nodes']==[ii['Character']] and
         nodes[ii['VillagerMesh']]=={'name':'VillagerMesh','mesh':0,'skin':0},'skin and scene neutral roots')
    child_to_parent={}
    stack=[ii['Character']]
    world={ii['Character']:(0.,0.,0.)}
    while stack:
        ix=stack.pop()
        n=nodes[ix]
        need('rotation' not in n and 'scale' not in n and 'matrix' not in n and
             all(math.isfinite(q) for q in n.get('translation',(0,0,0))),'no nonuniform node transform tricks')
        for k in n.get('children',()):
            need(type(k) is int and 0<=k<len(nodes) and k not in world,'single parent, no loop')
            child_to_parent[k]=ix
            world[k]=add(world[ix],nodes[k].get('translation',(0,0,0)))
            stack.append(k)
    need(len(world)==len(ii) and child_to_parent[ii['Rig']]==ii['Character'] and
         child_to_parent[ii['VillagerMesh']]==ii['Character'] and near(world[ii['Rig']],(0.,0.,0.)) and
         near(world[ii['VillagerMesh']],(0.,0.,0.)),'origin and full tree')
    for part in rig['joints']+rig['slots']:
        ix=ii[part['name']]
        need(child_to_parent[ix]==ii[part['parent']] and near(world[ix],part['rest_m']),
             'anatomical / attach hierarchy not just names')
    for anchor in rig['slots']:
        need(set(nodes[ii[anchor['name']]])=={'name','translation','extras'} and
             nodes[ii[anchor['name']]]['extras']=={'role':'art_attachment_datum'},'slots only art datums, never collider or activity')
    need(sk['joints']==[ii[p['name']] for p in rig['joints']] and sk['skeleton']==ii['Hips'] and
         len(sk['joints'])==21 and len(rig['slots'])==8,'exact skin joint order and semantic slots')
    return sk,world


def geometry(g,b,rig,tree_=None):
    sk,w=tree(g,rig) if tree_ is None else tree_
    ib=packed(g,b,sk['inverseBindMatrices'],'MAT4',5126)
    need(len(ib)==21,'one inverse bind per joint')
    binds=[]
    for ix,mat in zip(sk['joints'],ib):
        trans=w[ix]
        expect=(1,0,0,0,0,1,0,0,0,0,1,0,-trans[0],-trans[1],-trans[2],1)
        need(near(mat,expect,1.2e-7),'translation of inverse joint bind order')
        binds.append(add(trans,mat[12:15]))
    maxerr=0.
    min_=[math.inf]*3
    max_=[-math.inf]*3
    influenced=Counter()
    both=0
    parts={}
    for p in g['meshes'][0]['primitives']:
        m=g['materials'][p['material']]
        name=m['name']
        at=p['attributes']
        need(name not in parts and p['mode']==4 and set(at)=={'POSITION','NORMAL','JOINTS_0','WEIGHTS_0'},
             'one separate opaque skin primitive per material')
        vs=packed(g,b,at['POSITION'],'VEC3',5126)
        ns=packed(g,b,at['NORMAL'],'VEC3',5126)
        js=packed(g,b,at['JOINTS_0'],'VEC4',5121)
        ws=packed(g,b,at['WEIGHTS_0'],'VEC4',5126)
        iz=[v[0] for v in packed(g,b,p['indices'],'SCALAR',5123)]
        ff=tuple(zip(iz[::3],iz[1::3],iz[2::3]))
        need(len(vs)==len(ns)==len(js)==len(ws) and len(iz)==3*len(ff) and len(vs)>0,'matching vertex records')
        need(all(len({a,b,c})==3 and max(a,b,c)<len(vs) and
                 norm(cross(sub(vs[b],vs[a]),sub(vs[c],vs[a])))>2e-8 for a,b,c in ff),
             'finite, non-degenerate physical triangles')
        for v,n,j,q in zip(vs,ns,js,ws):
            need(all(math.isfinite(x) for x in v+n+q) and abs(dot(n,n)-1)<1e-6 and
                 abs(sum(q)-1)<1e-6 and all(0<=y<=1 for y in q) and all(0<=k<21 for k in j),
                 'finite vertex/normal and normalized valid weights')
            own={k for k,y in zip(j,q) if y}
            need(len(own)==sum(y>0 for y in q) and all(k==0 for k,y in zip(j,q) if not y),'nonzero weights unique and zero pads fixed')
            rest=tuple(sum((v[a]+binds[k][a])*y for k,y in zip(j,q) if y) for a in range(3))
            maxerr=max(maxerr,norm(sub(rest,v)))
            both+=len(own)>1
            influenced.update(own)
        low=[min(q) for q in zip(*vs)]
        high=[max(q) for q in zip(*vs)]
        bounds=g['accessors'][at['POSITION']]
        need(near(low,bounds['min']) and near(high,bounds['max']),'actual independent accessor coordinate bounds')
        min_=list(map(min,zip(min_,low)))
        max_=list(map(max,zip(max_,high)))
        parts[name]=(vs,ff)
    need(len(influenced)==21 and maxerr<4e-7 and both>1500,'all bones weighted with numerically neutral rest behavior')
    return parts,{'bounds_min_m':min_,'bounds_max_m':max_,'part_count':len(parts),
                  'vertices':sum(len(v) for v,f in parts.values()),'triangles':sum(len(f) for v,f in parts.values()),
                  'vertices_with_several_nonzero_influences':both,'max_independent_rest_error_m':maxerr,
                  'used_skin_joints':len(influenced)}


def scalp_report(parts):
    vs,fs=parts['Skin_Warm']
    scalp=[tuple(vs[i] for i in tri) for tri in fs if min(tri)>=480 and max(tri)<930]
    need(len(vs)==1520 and len(scalp)==768 and 1.43<min(min(v[1] for v in tri) for tri in scalp)<1.44 and
         max(max(v[1] for v in tri) for tri in scalp)<1.69,'independently isolate original elder scalp loft by typed range')
    st=[]
    for a,b,c in scalp:
        e0,e1=sub(b,a),sub(c,a)
        tv=sub(ORIGIN,a)
        q=cross(tv,e0)
        st.append((e1,tv,q,dot(e1,q),cross(e0,e1)))
    hair,ff=parts['Hair_Base']
    samples=list(hair)+[tuple(sum(hair[j][k] for j in tri)/3 for k in range(3)) for tri in ff]
    distances=[]
    for pt in samples:
        ray=sub(pt,ORIGIN)
        far=norm(ray)
        d=tuple(x/far for x in ray)
        low=2.
        for e1,tv,q,dd,n in st:
            det=-dot(n,d)
            if abs(det)<1e-10:continue
            at=dd/det
            if not 0.<at<low:continue
            u=dot(tv,cross(d,e1))/det
            v=dot(d,q)/det
            if u>=-1e-7 and v>=-1e-7 and u+v<=1.0000001:low=at
        need(low<2.,'crown ray does not hit the exact scalp')
        distances.append(round((far-low)*1000,6))
    return {'neutral_hair_vertices':len(hair),'neutral_hair_face_centroids':len(ff),'scalp_triangles':len(scalp),
            'sample_min_above_scalp_mm':min(distances),'sample_max_above_scalp_mm':max(distances),
            'samples_at_or_below_scalp':sum(x<=0 for x in distances),
            'sampled_only_no_claim_full_scalp_ear_clothes_or_motion_intersection':True}


def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,'-IB/-IOB')
    man,docs=closure(ELDER,ELDER_MAN)
    marks=dict((p,d) for d,p in (s.split('  ') for s in read(ELDER/'SHA256SUMS',ELDER_SUMS).decode().splitlines()))
    need(marks=={'freeze-manifest.json':ELDER_MAN,**{k:sha(v) for k,v in docs.items()}},'exact outer checksum manifest')
    am,ad=closure(ADULT,ADULT_MAN)
    a=docs['asset/original_elder_neutral_a.glb'];b=ad['asset/original_adult_neutral_a.glb']
    ra=docs['src/rig-contract.json'];rb=ad['src/rig-contract.json']
    need((sha(a),sha(b),sha(ra),sha(rb))==(ELDER_GLB,ADULT_GLB,ELDER_RIG,ADULT_RIG) and
         rb==docs['src/adult-rig-reference.json'],'exact independent adult and elder versions')
    flags='-IOB' if sys.flags.optimize else '-IB'
    prior=subprocess.run((sys.executable,flags,str(ELDER/'src/verify_character.py')),capture_output=True,check=True)
    need(prior.stderr==b'' and prior.stdout==docs['evidence/portable-replay.json'] and
         sha(prior.stdout)==ELDER_REF,'exact author freeze same current mode')
    E,A=json.loads(ra),json.loads(rb)
    e,eb=glb(a)
    ad0,ab=glb(b)
    ep,eg=geometry(e,eb,E)
    ap,ag=geometry(ad0,ab,A)
    pairs=list(zip(A['joints']+A['slots'],E['joints']+E['slots']))
    need(len(pairs)==29 and all(x['name']==y['name'] and x['parent']==y['parent'] and
                              x['rest_m']!=y['rest_m'] for x,y in pairs),'all semantic names same, all 29 rest refs differ')
    es={x['name']:x['rest_m'] for x in E['joints']}
    aa={x['name']:x['rest_m'] for x in A['joints']}
    scales={x['name']:round(norm(sub(es[x['name']],es[x['parent']]))/
                            norm(sub(aa[x['name']],aa[x['parent']])),8) for x in E['joints'][1:]}
    need(min(scales.values())<.78 and max(scales.values())>1.10 and
         es['Head'][2]-aa['Head'][2]>.040,'nonuniform anatomical segment reach and authored forward head datum')
    need((eg['vertices'],eg['triangles'],eg['part_count'])==(7233,11892,25) and
         (ag['vertices'],ag['triangles'],ag['part_count'])==(6956,11407,23) and
         set(ep)-set(ap)=={'Skin_Line','Groom_Silver'},'actual master distinct vertex and primitive inventory')
    need(E['collision_proxy']['data_only'] is True and E['collision_proxy']!=A['collision_proxy'] and
         E['collision_proxy']['center_m']==[0,.82,.018] and E['collision_proxy']['axis']=='+Y' and
         E['collision_proxy']['radius_m']==.21 and E['collision_proxy']['total_height_including_caps_m']==1.57,
         'capsule data only, independently distinct age envelope')
    art=json.loads(docs['evidence/blender-render.json'])
    img={}
    for name,v in art['outputs'].items():
        png=docs['evidence/'+v['name']]
        need(png[:8]==b'\x89PNG\r\n\x1a\n' and png[12:16]==b'IHDR' and
             struct.unpack_from('>II',png,16)==tuple(v['dimensions']) and sha(png)==v['sha256'] and len(png)==v['bytes'],
             'exact viewed PNG dimensions and hash')
        img[name]={'sha256':v['sha256'],'size_px':v['dimensions']}
    need(len(img)==3 and art['input_glb_sha256']==ELDER_GLB and
         (art['actual_armatures_imported'],art['actual_meshes_imported'],art['actual_bones_imported'],
          art['actual_named_bone_attachments_imported'])==(1,1,21,8),'isolated author Blender import receipt only')
    invalid=[]
    for name,fn in (
      ('fictional_renamed_hair_slot',lambda v:next(x for x in v['nodes'] if x['name']=='Anchor_Hair').update(name='Anchor_Invented')),
      ('duplicate_root_child',lambda v:v['nodes'][0]['children'].append(1)),
      ('old_clothes_anchor_rebound',lambda v:next(x for x in v['nodes'] if x['name']=='Anchor_Torso').update(translation=[0,0,0])),
      ('painted_scale_on_rig',lambda v:v['nodes'][1].update(scale=[1,1.2,1])),
      ('skin_order_wrong',lambda v:v['skins'][0]['joints'].reverse()),
    ):
        copy=deepcopy(e)
        fn(copy)
        try:
            tree(copy,E)
        except (ValueError,KeyError):
            invalid.append(name)
        else:
            raise ValueError('false structure accepted')
    print(json.dumps({
       'schema':'orom.lr130.original-elder-neutral-art-school-independent-review/1',
       'status':'ONE_DISTINCT_DETACHED_ELDER_MASTER_GEOMETRY_ACCEPTED__NATIVE_CLOTHING_MOTION_OR_ROSTER_HELD',
       'author_and_comparison_exact':{'elder_manifest':ELDER_MAN,'elder_glb':ELDER_GLB,'elder_rig':ELDER_RIG,
          'elder_author_receipt':ELDER_REF,'adult_polish_manifest':ADULT_MAN,'adult_glb':ADULT_GLB,'adult_rig':ADULT_RIG},
       'elder_decoded':eg,'adult_baseline_decoded':ag,'semantics':{'order_and_parent_match':29,'moved_rest_samples':29,
          'bone_order':len(E['joints']),'slot_count':len(E['slots']),'head_forward_offset_m':es['Head'][2]-aa['Head'][2],
          'segment_length_ratio_range':[min(scales.values()),max(scales.values())]},
       'capsule_data_only':E['collision_proxy'],'elder_neutral_scalp_probe':scalp_report(ep),
       'local_inert_structure_mutations_held':invalid,'viewed_exact_elder_author_stills':img,
       'viewed_adult_reference_stills':{k:am['files'][k]['sha256'] for k in
                                       ('evidence/adult-a-three-quarter.png','evidence/adult-a-portrait.png')},
       'visual_read':{'older_styling':'receding silver short groom, small moustache, eye/forehead lines, wider cheeks and forward head',
                      'outfit':'clay button front coat with pale inner layer, raised cuffs and olive trousers',
                      'remaining_polish':'angular crown and dark temple rim can read as a close cap; shoulders are blocky; tiny bright stipple at the neck opening also occurs in adult still; stills alone do not establish a seam cause or motion fit'},
       'never_claimed':{'new_likeness_asset_from_this_review':False,'engine_import_or_device_native_fit':False,
                        'animations_carried_between_bodies':False,'elder_hair_adult_module_retarget':False,
                        'stock_spawn_or_40_family_models':False,'CI_APK_or_public_state_changed':False},
    },sort_keys=True,indent=2,allow_nan=False))


if __name__=='__main__':
    main()
