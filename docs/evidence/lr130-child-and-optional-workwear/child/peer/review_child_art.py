#!/usr/bin/env python3
"""Separate exact fully clothed fictional child, neutral geometry only."""
from collections import Counter,defaultdict
from copy import deepcopy
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
import struct
import subprocess
import sys

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
SOURCE=SHARED/'orom-lr130-age-character-rigs'/'child'
ADULT=SHARED/'orom-lr130-shared-character-rig-v1.1'
TOOLS=SHARED/'orom-lr130-adolescent-art-school-peer'/'review_adolescent_art.py'
TOOLS_SHA='8396db8895d76bab56e4e5f5f61e9a776be9be40d4b5a70b3b6758e116d19f1b'
SOURCE_MAN='f155b697e3b2018910e3e8d44f8e8831aca539b520fd1a3d10d228c8a9de7d6d'
SOURCE_SUMS='58250a7a76ec09d15766f555112df14dc04b7e5bc31ef49151bf5fa5367b07d2'
SOURCE_GLB='6ced5f960fef2dce388e78a65a75187dc4a821d0a310785451471df900aab190'
SOURCE_RIG='6e6517e70d5e2cb5b72d16c062c223b4c19efdd80fdeb08088f07250954c10a5'
SOURCE_REPLAY='dd33aa89f696f28dfa7df40327a3f088625716b3cedbd71935e4dfd9b926e8c6'
CHILD_ORIGIN=(0.,1.176,.018)
AUTHORED_PREFIXES=('Jacket_Teal','Jacket_Cuff','Shirt_Canvas')


def helper():
    q=TOOLS
    if not q.is_file() or q.resolve()!=q or sha256(q.read_bytes()).hexdigest()!=TOOLS_SHA:
        raise ValueError('exact frozen general peer geometry utility only')
    spec=importlib.util.spec_from_file_location('_lr130_child_use_exact_geometry',q)
    m=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def closed_component(H,parts,name,limit,expected_vertices,expected_faces):
    vv,ff=parts[name]
    ps=vv[:limit]
    # GLTF repeats rim vertices with separate face normals; exact position weld for a topology-only check.
    uniq={v:i for i,v in enumerate(sorted(set(ps)))}
    tri=[tuple(uniq[vv[i]] for i in f) for f in ff if max(f)<limit]
    edge=Counter()
    directed=Counter()
    conn=defaultdict(set)
    for a,b,c in tri:
        H.need(len({a,b,c})==3,'welded geometry must stay nondegenerate')
        for j,k in ((a,b),(b,c),(c,a)):
            edge[tuple(sorted((j,k)))]+=1
            directed[j,k]+=1
            conn[j].add(k)
            conn[k].add(j)
    todo=[0]
    seen=set()
    while todo:
        j=todo.pop()
        if j in seen:continue
        seen.add(j)
        todo.extend(conn[j]-seen)
    H.need(len(uniq)==len(seen)==expected_vertices and len(tri)==expected_faces and
           all(n==2 for n in edge.values()) and len(uniq)-len(edge)+len(tri)==2 and
           all(n==1 and directed[k,j]==1 for (j,k),n in directed.items()),'connected closed torso or separate collar shell')
    return {'raw_vertices':len(ps),'welded_vertices':len(uniq),'triangles':len(tri),
            'welded_edges':len(edge),'connected_closed_components':1,'open_edges':0,
            'min_y_m':round(min(v[1] for v in ps),8),'max_y_m':round(max(v[1] for v in ps),8)}


def neutral_hair(H,parts):
    skin,ix=parts['Skin_Warm']
    head=[tuple(skin[i] for i in t) for t in ix if min(t)>=498 and max(t)<948]
    H.need(len(skin)==1538 and len(head)==768 and
           1.07<min(v[1] for t in head for v in t)<1.08 and
           1.28<max(v[1] for t in head for v in t)<1.29,'exact differently positioned child scalp shell')
    vectors=[]
    for a,b,c in head:
        u,v=H.sub(b,a),H.sub(c,a)
        x=H.sub(CHILD_ORIGIN,a)
        q=H.cross(x,u)
        vectors.append((H.cross(u,v),v,x,q,H.dot(v,q)))
    hair,ff=parts['Hair_Base']
    candidates=list(hair)+[tuple(sum(hair[j][k] for j in tri)/3 for k in range(3)) for tri in ff]
    gaps=[]
    for pt in candidates:
        dx=H.sub(pt,CHILD_ORIGIN)
        r=H.norm(dx)
        d=tuple(z/r for z in dx)
        best=float('inf')
        for normal,edge,A,Q,nn in vectors:
            det=-H.dot(normal,d)
            if abs(det)<1e-10:continue
            hit=nn/det
            if not 0.<hit<best:continue
            a=H.dot(A,H.cross(d,edge))/det
            b=H.dot(d,Q)/det
            if a>=-1e-7 and b>=-1e-7 and a+b<=1.000001:best=hit
        H.need(best<2.,'every sampled vertex or centroid resolves on exact scalp')
        gaps.append((r-best)*1000.)
    return {'mesh_vertices_sampled':len(hair),'face_centroids_sampled':len(ff),'scalp_triangles':len(head),
            'samples_on_or_below_scalp':sum(q<=0 for q in gaps),'minimum_sampled_gap_mm':round(min(gaps),6),
            'maximum_sampled_gap_mm':round(max(gaps),6),
            'applies_only_to_neutral_radial_sample_no_ear_motion_or_full_intersection_acceptance':True}


def main():
    V=helper()
    H=V.utility()
    H.need(sys.flags.isolated and sys.dont_write_bytecode,'-IB / -IOB')
    m,d=H.closure(SOURCE,SOURCE_MAN)
    am,ad=H.closure(ADULT,H.ADULT_MAN)
    sums=H.read(SOURCE/'SHA256SUMS',SOURCE_SUMS).decode().splitlines()
    listed=dict((n,x) for x,n in (s.split('  ') for s in sums))
    H.need(len(sums)==len(listed) and listed=={
        'freeze-manifest.json':SOURCE_MAN,**{k:H.sha(v) for k,v in d.items()}},'exact author checksum inventory')
    buf=d['asset/original_child_neutral_a.glb']
    rig=d['src/rig-contract.json']
    abuf=ad['asset/original_adult_neutral_a.glb']
    arig=ad['src/rig-contract.json']
    H.need((H.sha(buf),H.sha(rig),H.sha(abuf),H.sha(arig))==(SOURCE_GLB,SOURCE_RIG,H.ADULT_GLB,H.ADULT_RIG) and
           arig==d['src/adult-rig-reference.json'],'exact adult/child physical reference bytes')
    proc=subprocess.run((sys.executable,'-IOB' if sys.flags.optimize else '-IB',str(SOURCE/'src/verify_character.py')),
                        capture_output=True,check=True)
    H.need(proc.stderr==b'' and proc.stdout==d['evidence/portable-replay.json'] and
           H.sha(proc.stdout)==SOURCE_REPLAY,'same-mode byte exact original author probe')
    g,b=H.glb(buf)
    G,B=H.glb(abuf)
    c,a=map(json.loads,(rig,arig))
    p,rs=V.geometry(H,g,b,c)
    adult,ars=V.geometry(H,G,B,a)
    attrs=g['asset']['extras']
    pp=json.loads(d['src/age-profile.json'])
    H.need(attrs=={'age_profile':'original_child_neutral_a','art_category':'grade_school_child',
         'no_external_assets':True,'rig_contract_sha256':SOURCE_RIG,
         'scope':'original separate age-proportion art; no stock or gameplay'} and 'fully clothed' in pp['age_semantics'],
         'only neutral fictional master with no assigned roster actor')
    H.need((rs['vertices'],rs['triangles'],rs['parts'],rs['skin_count'],rs['anchors'],rs['vertices_with_multiple_influences'])
            ==(6677,10962,23,21,8,1606) and set(p)-set(adult)=={'Skin_Line'} and
            set(adult)-set(p)=={'Button_Wood'},'actual mesh data differ beyond palette')
    paired=zip(a['joints']+a['slots'],c['joints']+c['slots'])
    observe=list(paired)
    H.need(len(observe)==29 and all((r['name'],r['parent'])==(s['name'],s['parent']) and r['rest_m']!=s['rest_m']
           for r,s in observe),'all slot/bone names and hierarchy fixed but physically different')
    u={r['name']:r['rest_m'] for r in c['joints']}
    v={r['name']:r['rest_m'] for r in a['joints']}
    scales={j['name']:round(H.norm(H.sub(u[j['name']],u[j['parent']]))/
                    H.norm(H.sub(v[j['name']],v[j['parent']])),8) for j in c['joints'][1:]}
    H.need(max(scales.values())<.80 and min(scales.values())<.63 and
           max(scales.values())-min(scales.values())>.16 and abs(rs['bounds_max_m'][1]-1.292)<1e-6 and
           abs(u['Head'][1]-1.081)<1e-6 and abs(u['Hips'][1]-.655)<1e-6,'not uniformly scaled adult stock')
    capsule=c['collision_proxy']
    H.need(capsule['data_only'] is True and capsule==pp['capsule'] and capsule['radius_m']==.155 and
           capsule['total_height_including_caps_m']==1.2 and capsule['center_m']==[0,.631,.01] and
           capsule!=a['collision_proxy'],'independent proxy data only')
    shells={
       'pullover_torso_including_hem':closed_component(H,p,AUTHORED_PREFIXES[0],422,362,720),
       'crew_collar_outer_trim':closed_component(H,p,AUTHORED_PREFIXES[1],184,132,260),
       'cream_crew_collar_insert':closed_component(H,p,AUTHORED_PREFIXES[2],132,80,156),
    }
    hem=shells['pullover_torso_including_hem']['min_y_m']
    cuff=min(y for _,y,_ in p['Jacket_Cuff'][0])
    H.need(0.63<hem<0.64 and cuff-hem>.125 and
           shells['cream_crew_collar_insert']['min_y_m']>1.02 and
           shells['crew_collar_outer_trim']['min_y_m']>.99 and 'Button_Wood' not in p,
           'no separate inherited cuff at hem; distinct crew-neck shapes not the adult lapel')
    stills=json.loads(d['evidence/blender-render.json'])
    shots={}
    for name,r in stills['outputs'].items():
        raw=d['evidence/'+r['name']]
        H.need(raw[:8]==b'\x89PNG\r\n\x1a\n' and raw[12:16]==b'IHDR' and H.sha(raw)==r['sha256'] and
            len(raw)==r['bytes'] and struct.unpack_from('>II',raw,16)==tuple(r['dimensions']),
            'exact original visually reviewed PNG')
        shots[name]=r['sha256']
    H.need(len(shots)==3 and stills['input_glb_sha256']==SOURCE_GLB and
           (stills['actual_meshes_imported'],stills['actual_armatures_imported'],stills['actual_bones_imported'],
            stills['actual_named_bone_attachments_imported'])==(1,1,21,8),'only isolated author Blender import')
    unsupported=[]
    for name,fn in (
        ('turn_only_loft_hair_anchor_into_mesh',lambda q:next(n for n in q['nodes'] if n['name']=='Anchor_Hair').update(mesh=0)),
        ('detach_owned_semantic_hair_anchor',lambda q:next(n for n in q['nodes'] if n['name']=='Head').pop('children')),
        ('insert_adult_root_scale',lambda q:q['nodes'][1].update(scale=[.7,.7,.7])),
        ('flip_joint_order',lambda q:q['skins'][0]['joints'].reverse()),
    ):
        f=deepcopy(g)
        fn(f)
        try:H.tree(f,c)
        except ValueError:unsupported.append(name)
        else:raise ValueError('invalid neutral structure accepted')
    print(json.dumps({
      'schema':'orom.lr130.fully-clothed-fictional-child-school-neutral-art-peer/1',
      'status':'ONE_DISTINCT_FICTIONAL_CHILD_MASTER_NEUTRAL_ART_PASS__NO_ROSTER_NATIVE_OR_PHYSICS',
      'exact':{'child_manifest':SOURCE_MAN,'child_glb':SOURCE_GLB,'child_rig':SOURCE_RIG,
               'author_receipt':SOURCE_REPLAY,'adult_glb':H.ADULT_GLB,'adult_rig':H.ADULT_RIG,
               'general_geometry_peer_utility_pin':TOOLS_SHA,'generic_hierarchy_peer_utility_pin':V.LIB_SHA},
      'neutral_child_measurements':rs,'neutral_adult_baseline':ars,
      'changed_rest_nodes_with_same_semantics':len(observe),'typed_structure_negative_controls_held':unsupported,
      'pose_reference_not_anim_fit':{'child_head_pivot_m':u['Head'][1],'adult_head_pivot_m':v['Head'][1],
          'child_hips_y_m':u['Hips'][1],'adult_hips_y_m':v['Hips'][1],
          'segment_length_ratio_min_max':[min(scales.values()),max(scales.values())],
          'child_shin_ratio':scales['Shin.L'],'child_neck_ratio':scales['Neck']},
      'capsule_data_only':capsule,'clothing_geometry':shells,
      'separation_under_observation':{'min_y_hem_m':round(hem,6),'lowest_cuff_minus_hem_mm':round(1000*(cuff-hem),3),
           'closed_topology_not_cloth_physics_or_motion_collision_test':True},
      'exact_own_child_groom_neutral_sample':neutral_hair(H,p),
      'viewed_exact_author_stills':shots,
      'visual_assessment':{'clothed_neutral_character':'blue long-sleeved pullover, gold stripe, gray-green trousers and closed laced shoes',
          'hem_and_neck':'front and oblique show a continuous-looking blue lower edge and a closed-looking pale round crew rim; portrait has no adult V/placket',
          'limitations':'the hem retains an ordinary dark separation from trousers; shoulders and hair remain stylized/angular; stills do not establish absence of body/cloth intersections in motion'},
      'no_scope_expansion':{'real_child_likeness_or_specific_age_inferred':False,'actor_or_household_assignment':False,
          'adult_adolescent_or_elder_module_fit_inferred':False,'native_physics_or_animation_fit_claimed':False,
          'author_stock_or_APK_CI_public_changed':False},
    },sort_keys=True,indent=2,allow_nan=False))


if __name__=='__main__':
    main()
