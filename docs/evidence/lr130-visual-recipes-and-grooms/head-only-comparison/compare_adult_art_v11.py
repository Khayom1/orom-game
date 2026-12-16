#!/usr/bin/env python3
"""Detached v1/v1.1 replacement comparison, never reissues a module pin."""
from argparse import ArgumentParser
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
import sys

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
OLD=SHARED/'orom-lr130-shared-character-rig'
NEW=SHARED/'orom-lr130-shared-character-rig-v1.1'
ART=SHARED/'orom-lr130-roster-visual-variants'
RIG='3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99'
OLD_MAN='ec8dc51ae069232280cbcca6042a12e925f5fadcedc2c9e90771fe480fb460c2'
NEW_MAN='03b521b3f30e2ce3652e86a031e991bcda47748855c05d54195bea20980dfb46'
ART_MAN='e0c48c4a50450cf81d6b4e320fbb788ea92d6f1425c84e833df9195188389958'
OLD_GLB='9fa71560e5b3c37593b2dcf2b9e6443b97cf40f174ce32b683177d4e2e146230'
NEW_GLB='5947fb4afee1e1613d9be377a5b0b5bcb7f74aeca3d5e82e5f2d575badc0af0e'
OLD_BOUND='e2b4bab320bb759b13b61bedbc3eaa3ab683bd503e2ee782d149afabaee23d6a'
NEW_BOUND='b06504ecb77ec500cf66282971e033b3ba9e73bc24a488469264f1d09f188313'
NEW_REVIEW='4c825fd357f602d24e986f730723739a9a3aaf998e054a25bc14401777dc8e00'
HAIR_REGISTRY='8c6d65f1e631ba3f65fc8610fd4695b2faaff91393d50cb0385b0e4326c218ea'
HEAD_PARTS=frozenset(('Skin_Warm','Skin_Shaded','Skin_Lip','Nostril','Eye_Ivory','Eye_Iris',
                      'Eye_Pupil','Eye_Glint','Face_Brow'))
DISPLAY=(('crop_soft','SOFT CROP'),('side_part','SIDE PART'),
         ('short_curl','SHORT CURL'),('brushed_back','BRUSHED BACK'))


def need(ok,why):
    if not ok:
        raise RuntimeError(why)


def h(x):
    return sha256(x).hexdigest()


def file(path,d):
    need(path.is_file() and path.resolve()==path and path.stat().st_size<=3_000_000,'only known exact artifact files')
    r=path.read_bytes()
    need(h(r)==d,'wrong exact artifact: '+path.name)
    return r


def doc(d,path,dig):
    return json.loads(file(d/path,dig))


def closure(path,digest):
    manifest=doc(path,'freeze-manifest.json',digest)
    for name,q in manifest['files'].items():
        bits=name.split('/')
        need(all(x and not x.startswith('.') for x in bits),'literal manifest file path required')
        need(len(file(path/name,q['sha256']))==q['bytes'],'exact complete package member')
    return manifest


def module(name,manifest):
    p=ART/(name+'.py')
    file(p,manifest['files'][p.name]['sha256'])
    spec=importlib.util.spec_from_file_location('lr130_compare_'+name,p)
    m=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def span(g,b,i):
    a=g['accessors'][i]
    v=g['bufferViews'][a['bufferView']]
    need(v['buffer']==0 and 'byteStride' not in v and 'byteOffset' not in a,'known packed Fleet input')
    at,len_=v['byteOffset'],v['byteLength']
    need(0<=at<at+len_<=len(b),'packed attribute bounds')
    # Headers and binary geometry must match; only packed buffer relocation is ignored.
    return ({k:z for k,z in a.items() if k!='bufferView'},
            b[at:at+len_])


def parts(g):
    return {g['materials'][p['material']]['name']:p for p in g['meshes'][0]['primitives']}


def content(g,b,p):
    material=g['materials'][p['material']]
    return (material,{k:span(g,b,i) for k,i in p['attributes'].items()},
            span(g,b,p['indices']),p['mode'])


def origins(B,g):
    idx={n['name']:i for i,n in enumerate(g['nodes'])}
    pp={i:j for j,n in enumerate(g['nodes']) for i in n.get('children',())}
    current=idx['Anchor_Hair']
    need(pp[current]==idx['Head'],'same exact Slot parent')
    out=(0.,0.,0.)
    while True:
        n=g['nodes'][current]
        need(not set(n)&{'rotation','scale','matrix'},'local axes not unrotated')
        out=B.add(out,n.get('translation',(0.,0.,0.)))
        if current not in pp:break
        current=pp[current]
    return idx,out


def art_bodies(V,B,g,b):
    mats=g['materials']
    v=[]
    for name,p in parts(g).items():
        if name not in HEAD_PARTS:
            continue # Exact head/face only; leave collar and old Hair_Base out.
        pts,tri=B.read_prim(g,b,p)
        ff=[x for x in tri if max(pts[j][1] for j in x)>1.54]
        v.append((pts,ff,mats[p['material']]['pbrMetallicRoughness']['baseColorFactor'][:3],None))
    return v


def board(V,B,bod,modules,anchor):
    can=V.Canvas()
    can.text('OROM / LR-130 SAME HEAD ART GEOMETRY',24,16,3)
    can.text('V1 AND V11 / NEUTRAL ADULT HEAD ONLY / NO BASE HAIR STACK',26,43,2)
    for i,(key,label) in enumerate(DISPLAY):
        x0=24+i*270
        x1=x0+254
        rec,raw=modules[key]
        asset=V.hair(B,raw,rec['sha256'],anchor)
        for j,yaw in enumerate((-.35,1.326)):
            y0=77+j*251
            y1=y0+241
            can.box(x0,y0,x1,y1,V.PANEL)
            V.view(can,B,[*bod,asset],yaw,(x0,y0+8,x1,y1-27))
            can.text(label,x0+14,y0+13,2)
            can.text('THREE QUARTER' if j==0 else 'SIDE',x0+14,y1-18,1)
    can.text('EXACT CPU PROJECTIONS MATCH / MODULES KEEP ONLY THE ORIGINAL V1 PIN',26,595,2)
    return can


def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,'-IB / -IOB')
    ap=ArgumentParser(description=__doc__)
    ap.add_argument('--image',action='store_true')
    a=ap.parse_args()
    o,n,ar=(closure(*p) for p in ((OLD,OLD_MAN),(NEW,NEW_MAN),(ART,ART_MAN)))
    need(n['immutable_predecessor_manifest']==OLD_MAN and
         ar['only_exact_detached_original_adult_rig']['Fleet_v1_GLTF']==OLD_GLB,
         'do not overwrite predecessor or clothing/skin ownership')
    og,ng=(file(p/'asset/original_adult_neutral_a.glb',dig) for p,dig in ((OLD,OLD_GLB),(NEW,NEW_GLB)))
    need(file(OLD/'src/rig-contract.json',RIG)==file(NEW/'src/rig-contract.json',RIG),
         'the rig contract must be identical')
    orpt,nrpt=(doc(p,'evidence/mesh-bounds.json',d) for p,d in ((OLD,OLD_BOUND),(NEW,NEW_BOUND)))
    vr=doc(NEW,'evidence/visual-polish-replay.json',NEW_REVIEW)
    need(orpt['glb_sha256']==OLD_GLB and nrpt['glb_sha256']==NEW_GLB,'exact material envelope witnesses')
    B=module('base_fit',ar)
    V=module('render_atlas',ar)
    base=B.exact_base(og)
    try:
        B.exact_base(ng)
    except ValueError:
        pass
    else:
        raise RuntimeError('old acceptance source must not admit a different GLB')
    g0,b0=B.glb(og)
    g1,b1=B.glb(ng)
    i0,x0=origins(B,g0)
    i1,x1=origins(B,g1)
    need(i0==i1 and g0['nodes']==g1['nodes'] and len(i0)==32 and
         len(g0['skins'][0]['joints'])==len(g1['skins'][0]['joints'])==21 and
         g0['skins'][0]['joints']==g1['skins'][0]['joints'] and
         span(g0,b0,g0['skins'][0]['inverseBindMatrices'])==span(g1,b1,g1['skins'][0]['inverseBindMatrices']) and
         B.near(x0,x1) and B.near(x0,base['rig_world_anchor']),'exact neutral skin and anchor')
    old_parts,new_parts=parts(g0),parts(g1)
    need(set(old_parts)==set(new_parts) and set(old_parts)>=HEAD_PARTS|{'Hair_Base'},'same named part set and groom channel')
    equals={}
    for k in sorted(old_parts):
        equals[k]=content(g0,b0,old_parts[k])==content(g1,b1,new_parts[k])
    need(all(equals[k] and orpt['per_material'][k]==nrpt['per_material'][k] for k in HEAD_PARTS),
         'the head/scalp or protected feature raw preimage differs')
    need(not equals['Hair_Base'] and orpt['per_material']['Hair_Base']!=nrpt['per_material']['Hair_Base'],
         'original-groom update must not be mistaken for own geometry or allowed to stack')
    reg=doc(ART,'hair-registry.json',HAIR_REGISTRY)
    modules={}
    for name,row in reg['module_assets'].items():
        blob=file(ART/'hair'/row['asset'],row['sha256'])
        j,_=B.glb(blob)
        e=j['nodes'][0]['extras']
        need(e['base_adult_glb_sha256']==OLD_GLB and e['attach_under_exact_anchor']=='Anchor_Hair' and
             e['requires_base_hair_hidden_in_a_future_adapter']=='Hair_Base','old modules may not silently re-target v1.1')
        modules[name]=row,blob
    d0=art_bodies(V,B,g0,b0)
    d1=art_bodies(V,B,g1,b1)
    need(d0==d1,'visible head geometry subset mismatch')
    x=board(V,B,d0,modules,x0)
    y=board(V,B,d1,modules,x1)
    need(x.raw==y.raw and x.png()==y.png(),'detached exact three-quarter/side views do not match')
    if a.image:
        sys.stdout.buffer.write(y.png())
        return
    result={
       'schema':'orom.lr130.adult-hair-v1-v11-detached-comparison/1',
       'status':'HEAD_PREIMAGE_AND_EIGHT_CPU_VIEWS_EQUAL__MODULE_PINS_STILL_V1_ONLY',
       'scope':'same original adult head and rigid local slot in neutral rest only, both projections exclude original Hair_Base',
       'data':{'rig_coordinates':RIG,'v1_manifest':OLD_MAN,'v1_glb':OLD_GLB,'v1_mesh_bounds':OLD_BOUND,
               'v11_manifest':NEW_MAN,'v11_glb':NEW_GLB,'v11_mesh_bounds':NEW_BOUND,'v11_polish_replay':NEW_REVIEW,
               'original_module_manifest':ART_MAN,'original_hair_registry':HAIR_REGISTRY},
       'verified':{'head_material_primitives_and_bounds_byte_equal':sorted(HEAD_PARTS),
                   'all_nodes_equal':len(i0),'joints_equal':21,'actual_head_slot':[round(q,3) for q in x0],
                   'changed_non_overlaid_original_materials':[k for k,v in equals.items() if not v],
                   'polish_replay_schema':vr['schema'],'groom_replaced_in_both_read_only_projections':True,
                   'matched_assets':4,'matched_views':8,'matched_rgb_pixels_including_canvas':len(x.raw)//3,
                   'image_sha256':h(y.png()),'source_v1_module_hard_pin_refuses_v11':True,
                   'module_GLBS_all_still_name_original_v1':True},
       'not_run_or_authorized':{'game_or_native_or_engine_import':True,'v11_module_metadata_reissuing':True,
           'headwear_stacking':True,'youth_or_elder_fit':True,'animated_fit_or_clothing':True,'stock_public_or_game_mutation':True},
    }
    print(json.dumps(result,sort_keys=True,ensure_ascii=True,indent=2,allow_nan=False))


if __name__=='__main__':
    main()
