#!/usr/bin/env python3
"""Exact detached fully-clothed fictional adolescent static art peer; engine never run."""
from collections import Counter
from copy import deepcopy
import importlib.util
import json
import math
from pathlib import Path
import struct
import subprocess
import sys

HERE=Path(__file__).resolve().parent
SOURCE=HERE.parent/'orom-lr130-age-character-rigs'/'adolescent'
ADULT=HERE.parent/'orom-lr130-shared-character-rig-v1.1'
LIB=HERE.parent/'orom-lr130-elder-art-school-peer'/'review_elder_art.py'
LIB_SHA='b5a9aefb6581d4a532142b6d5e598103056af4dcfc555cbd473a7aa20a0b39dc'
SOURCE_MAN='93295a639fa0d385e26ee732307adb686f233878adc97de9cedb88255bc9edc6'
SOURCE_SUM='24a2d437badf9f5d66f3ac883198f9b0b254494b29f98d2356cfb980a2149acb'
SOURCE_GLB='3efd7cf701f52234e2865907fb49ece9acd38f7d938e41c832c042b3d461092e'
SOURCE_RIG='ebe1b88cfa9a82da79b1edd395c94ff3667ad130948a3f5c2e46f03a836273c0'
SOURCE_REPLAY='d8e02aaf667a6ce19620847db646703c736097bfe2efaeb3bcf25c5736c21de7'
ORIGIN=(0.,1.447,.001)


def utility():
    from hashlib import sha256
    raw=LIB.read_bytes()
    if not LIB.is_file() or LIB.resolve()!=LIB or sha256(raw).hexdigest()!=LIB_SHA:
        raise ValueError('exact immutable algebra helper required')
    spec=importlib.util.spec_from_file_location('lr130_peer_general_glb',LIB)
    m=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def geometry(H,g,b,c):
    sk,rest=H.tree(g,c)
    ib=H.packed(g,b,sk['inverseBindMatrices'],'MAT4',5126)
    H.need(len(ib)==21,'proper local bind surface')
    matrices=[]
    for j,row in zip(sk['joints'],ib):
        v=rest[j]
        expected=(1,0,0,0,0,1,0,0,0,0,1,0,-v[0],-v[1],-v[2],1)
        H.need(H.near(row,expected,1.2e-7),'only inverse translations of exact order')
        t=H.add(v,row[12:15]);matrices.append(t)
    parts,coverage={},Counter()
    total=M=0
    maxerr=0.
    for pm in g['meshes'][0]['primitives']:
        role=g['materials'][pm['material']]['name']
        at=pm['attributes']
        H.need(set(at)=={'POSITION','NORMAL','JOINTS_0','WEIGHTS_0'} and pm['mode']==4 and role not in parts,'closed skin primitive')
        vv=H.packed(g,b,at['POSITION'],'VEC3',5126)
        nn=H.packed(g,b,at['NORMAL'],'VEC3',5126)
        jj=H.packed(g,b,at['JOINTS_0'],'VEC4',5121)
        ww=H.packed(g,b,at['WEIGHTS_0'],'VEC4',5126)
        ii=[x[0] for x in H.packed(g,b,pm['indices'],'SCALAR',5123)]
        ff=list(zip(ii[::3],ii[1::3],ii[2::3]))
        H.need(len(ii)==3*len(ff) and len(vv)==len(nn)==len(jj)==len(ww),'exact vertex/index shape')
        for tri in ff:
            H.need(len(set(tri))==3 and max(tri)<len(vv),'physical triangle indices')
            a,u,d=(vv[i] for i in tri)
            H.need(H.norm(H.cross(H.sub(u,a),H.sub(d,a)))>2e-8,'nondegenerate real triangle')
        for v,n,j,w in zip(vv,nn,jj,ww):
            H.need(all(math.isfinite(q) for q in v+n+w) and abs(H.dot(n,n)-1)<1e-6 and
                   all(0<=q<=1 for q in w) and abs(sum(w)-1)<1e-6 and all(0<=k<21 for k in j),
                   'finite data and skin weighting')
            own={k for k,q in zip(j,w) if q}
            H.need(len(own)==sum(q>0 for q in w) and all(k==0 for k,q in zip(j,w) if not q),
                   'no duplicate, hidden or foreign weight')
            pp=tuple(sum((v[i]+matrices[k][i])*q for k,q in zip(j,w) if q) for i in range(3))
            maxerr=max(maxerr,H.norm(H.sub(v,pp)))
            coverage.update(own);M+=len(own)>1
        bound=g['accessors'][at['POSITION']]
        H.need(H.near(tuple(map(min,zip(*vv))),bound['min']) and H.near(tuple(map(max,zip(*vv))),bound['max']),
               'actual position bounds not dressed by metadata')
        parts[role]=(vv,ff)
        total+=len(ff)
    flat=[v for vv,_ in parts.values() for v in vv]
    low=tuple(map(min,zip(*flat)))
    high=tuple(map(max,zip(*flat)))
    H.need(len(coverage)==21 and M*5>len(flat) and maxerr<4e-7 and .008<low[1]<.010,
           'standing neutral skin and distributed weights')
    return parts,{'bounds_min_m':low,'bounds_max_m':high,'vertices_with_multiple_influences':M,
                  'max_neutral_error_m':maxerr,'vertices':len(flat),'triangles':total,'parts':len(parts),
                  'skin_count':len(coverage),'anchors':len(c['slots'])}


def scalp(H,p):
    vs,fs=p['Skin_Warm']
    scalp=[tuple(vs[k] for k in t) for t in fs if min(t)>=480 and max(t)<930]
    H.need(len(scalp)==768 and len(vs)==1520 and
           1.32<min(q[1] for t in scalp for q in t)<1.33 and
           1.55<max(q[1] for t in scalp for q in t)<1.56,'independently extract exact adolescent head shell')
    plane=[]
    for a,b,c in scalp:
        e,d=H.sub(b,a),H.sub(c,a)
        t=H.sub(ORIGIN,a)
        q=H.cross(t,e)
        plane.append((d,t,q,H.dot(d,q),H.cross(e,d)))
    hair,idx=p['Hair_Base']
    out=[]
    for point in list(hair)+[tuple(sum(hair[j][k] for j in t)/3 for k in range(3)) for t in idx]:
        r=H.sub(point,ORIGIN)
        length=H.norm(r)
        v=tuple(z/length for z in r)
        near=3.
        for d,t,q,ss,nn in plane:
            det=-H.dot(nn,v)
            if abs(det)<1e-10:continue
            rho=ss/det
            if not 0.<rho<near:continue
            z=H.dot(t,H.cross(v,d))/det
            w=H.dot(v,q)/det
            if z>=-1e-7 and w>=-1e-7 and z+w<=1.000001:near=rho
        H.need(near<3.,'known radial intersection with exact adolescent scalp')
        out.append((length-near)*1000)
    return {'skin_shell_triangle_count':len(scalp),'hair_vertex_count':len(hair),'hair_face_centroid_count':len(idx),
            'sampled_clearance_min_mm':round(min(out),6),'sampled_clearance_max_mm':round(max(out),6),
            'samples_below_or_at_skin':sum(d<=0. for d in out),
            'only_radial_and_neutral_not_full_triangle_collision_or_motion':True}


def main():
    H=utility()
    H.need(sys.flags.isolated and sys.dont_write_bytecode,'-IB or -IOB')
    man,d=H.closure(SOURCE,SOURCE_MAN)
    am,ad=H.closure(ADULT,H.ADULT_MAN)
    all_sum=dict((f,s) for s,f in (k.split('  ') for k in H.read(SOURCE/'SHA256SUMS',SOURCE_SUM).decode().splitlines()))
    H.need(all_sum=={'freeze-manifest.json':SOURCE_MAN,**{k:H.sha(b) for k,b in d.items()}},'exact source and scope')
    glb=d['asset/original_adolescent_neutral_a.glb']
    cr=d['src/rig-contract.json']
    ag=ad['asset/original_adult_neutral_a.glb']
    ar=ad['src/rig-contract.json']
    H.need((H.sha(glb),H.sha(cr),H.sha(ag),H.sha(ar))==(SOURCE_GLB,SOURCE_RIG,H.ADULT_GLB,H.ADULT_RIG) and
           ar==d['src/adult-rig-reference.json'],'exact reference age-profile and previous adult')
    r=subprocess.run((sys.executable,'-IOB' if sys.flags.optimize else '-IB',
                     str(SOURCE/'src/verify_character.py')),capture_output=True,check=True)
    H.need(r.stderr==b'' and r.stdout==d['evidence/portable-replay.json'] and H.sha(r.stdout)==SOURCE_REPLAY,
           'author bytes exactly match in active mode')
    c,a=map(json.loads,(cr,ar))
    g,b=H.glb(glb)
    ga,ba=H.glb(ag)
    sy=g['asset']['extras']
    exact_hair_profile=json.loads(d['src/age-profile.json'])
    H.need(sy['art_category']=='adolescent' and
           c['profile']==sy['age_profile']==exact_hair_profile['id']=='original_adolescent_neutral_a' and
           'fully clothed neutral' in exact_hair_profile['age_semantics'] and
           'no exact age or identity inferred' in exact_hair_profile['age_semantics'],
           'fictional adolescent body, no attributed person or real age')
    p,u=geometry(H,g,b,c)
    op,v=geometry(H,ga,ba,a)
    H.need((u['vertices'],u['triangles'],u['parts'])==(6724,10990,22) and
           (v['vertices'],v['triangles'],v['parts'])==(6956,11407,23) and
           u['vertices_with_multiple_influences']==1420 and set(op)-set(p)=={'Button_Wood'},'actual distinct art data, not recolor')
    pairs=list(zip(a['joints']+a['slots'],c['joints']+c['slots']))
    H.need(len(pairs)==29 and all(
        (x['name'],x['parent'])==(y['name'],y['parent']) and x['rest_m']!=y['rest_m'] for x,y in pairs),
        'same semantic rig but physically different every slot/joint rest')
    adult={j['name']:j['rest_m'] for j in a['joints']}
    younger={j['name']:j['rest_m'] for j in c['joints']}
    rr={j['name']:round(H.norm(H.sub(younger[j['name']],younger[j['parent']]))/
                        H.norm(H.sub(adult[j['name']],adult[j['parent']])),8) for j in c['joints'][1:]}
    shoulders=[round(H.norm(H.sub(x['Shoulder.L'],x['Shoulder.R'])),6) for x in (adult,younger)]
    crown=[z['bounds_max_m'][1] for z in (v,u)]
    H.need(1.562<crown[1]<1.564 and crown[0]-crown[1]>.22 and
           rr['Shin.L']<.80 and rr['Neck']>.96 and max(rr.values())-min(rr.values())>.16 and
           shoulders[1]<shoulders[0]*.9,'nonuniform independent lower proportions')
    capsule=c['collision_proxy']
    H.need(capsule==exact_hair_profile['capsule'] and capsule['data_only'] is True and capsule['radius_m']==.18 and
           capsule['center_m']==[0,.755,-.006] and capsule['total_height_including_caps_m']==1.45 and
           capsule!=a['collision_proxy'],'data only independent age-capsule')
    preview=json.loads(d['evidence/blender-render.json'])
    pictures={}
    for label,ib in preview['outputs'].items():
        raw=d['evidence/'+ib['name']]
        H.need(raw[:8]==b'\x89PNG\r\n\x1a\n' and raw[12:16]==b'IHDR' and len(raw)==ib['bytes'] and
               H.sha(raw)==ib['sha256'] and tuple(ib['dimensions'])==struct.unpack_from('>II',raw,16),
               'exact viewed author still bytes and PNG dimensions')
        pictures[label]=ib['sha256']
    H.need(len(pictures)==3 and preview['input_glb_sha256']==SOURCE_GLB and
           (preview['actual_bones_imported'],preview['actual_named_bone_attachments_imported'],
            preview['actual_meshes_imported'],preview['actual_armatures_imported'])==(21,8,1,1),'isolated author Blender evidence')
    neg=[]
    for name,fn in (('reused_adult_translation',lambda q:q['nodes'][1].update(translation=[0,.1,0])),
                    ('reordered_joint_number',lambda q:q['skins'][0]['joints'].reverse()),
                    ('wrong_skin_or_root',lambda q:q['nodes'][2].update(skin=1)),
                    ('missing_anchor_binding',lambda q:next(x for x in q['nodes'] if x['name']=='Anchor_Hair').pop('extras'))):
        f=deepcopy(g)
        fn(f)
        try:H.tree(f,c)
        except ValueError:neg.append(name)
        else:raise ValueError('altered fixture hierarchy unexpectedly accepted')
    print(json.dumps({
       'schema':'orom.lr130.original-adolescent-school-independent-neutral-art/1',
       'status':'ONE_DISTINCT_FULLY_CLOTHED_FICTIONAL_ADOLESCENT_MASTER__NO_CHILD_OR_NATIVE_AUTHORITY',
       'exact':{'author_manifest':SOURCE_MAN,'adolescent_glb':SOURCE_GLB,'adolescent_rig':SOURCE_RIG,
                'author_replay':SOURCE_REPLAY,'peer_common_glb_reader':LIB_SHA,
                'adult_manifest':H.ADULT_MAN,'adult_glb':H.ADULT_GLB,'adult_rig':H.ADULT_RIG},
       'measurements':{'adolescent':u,'adult':v,'adolescent_crown_m':round(crown[1],3),
                       'adult_crown_m':round(crown[0],4),'adult_then_adolescent_shoulder_rest_span_m':shoulders,
                       'same_semantic_moved_rest_nodes':len(pairs),'same_bone_parent_anchor_count':8,
                       'segment_length_ratio_range':[min(rr.values()),max(rr.values())],
                       'shin_ratio':rr['Shin.L'],'neck_ratio':rr['Neck']},
       'capsule_data_only':capsule,'scalp_neutral_sample_probe':scalp(H,p),
       'viewed_exact_author_blender_stills':pictures,'negative_static_structure_controls_held':neg,
       'visual_observations':{'younger_cues':'narrower shoulders and trunk; shorter shin; young cheek planes and smaller nose',
            'clothing':'fully clothed purple/aubergine zip front, mint welts and laces, neutral practical lower layers',
            'residual':'angular groom has subtle sweep but can look cap-like; shoulders and head-neck transition are stylized and blocky; tiny highlight at collar visible, not a measured seam or motion defect'},
       'no_scope_expansion':{'actual_engine_integration':False,'adult_motion_or_module_transferred':False,
            'exact_real_world_age_or_identity':False,'younger_child_master_claim':False,
            'roster_assignment_or_spawn':False,'asset_source_or_stock_public_native_CI_APK_changed':False},
    },sort_keys=True,indent=2,allow_nan=False))


if __name__=='__main__':
    main()
