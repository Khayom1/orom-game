#!/usr/bin/env python3
"""Replay exact recipes and separately inspect the original adult modules' stored GLB."""
from collections import Counter
from hashlib import sha256
import importlib.util
from itertools import combinations
import json
import math
from pathlib import Path
from statistics import median
import sys

HERE=Path(__file__).resolve().parent
RECIPE_SHA='e0bc7147244d2f019e9d66fb51b9562fe76b3735ae9b84cfb6a5855c0b041950'
HAIR_SHA='8c6d65f1e631ba3f65fc8610fd4695b2faaff91393d50cb0385b0e4326c218ea'
FIELDS=frozenset(('actor_id','source_age_years','age_band','design_id','source_basis',
                  'rendered_actor_or_outfit','design_status','design'))
FACETS=('outer_cut','outer_material_swatch','lower_cut','lower_material_swatch','accessory_design')


def must(b,why):
    if not b:
        raise RuntimeError(why)


def h(b):
    return sha256(b).hexdigest()


def load(name):
    p=HERE/(name+'.py')
    must(p.is_file() and p.resolve()==p,'exact direct local source path')
    spec=importlib.util.spec_from_file_location('lr130_review_'+name,p)
    m=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def separate(a,b):
    return sum(x!=y for x,y in zip(a,b))


def appearance(row):
    d=row['design']
    return (d['face']['silhouette'],d['face']['material_swatch'],d['hair']['silhouette'],
            d['hair']['material_swatch'],*(d['wardrobe'][k] for k in FACETS))


def confirm_failure(fn):
    try:
        fn()
    except ValueError:
        return
    raise RuntimeError('intentional invalid detached design did not refuse')


def evidence():
    must(sys.flags.isolated and sys.dont_write_bytecode,'use -IB/-IOB')
    P=load('visual_recipes')
    G=load('base_fit')
    raw=(HERE/'visual-recipes.json').read_bytes()
    mg=(HERE/'hair-registry.json').read_bytes()
    must(h(raw)==RECIPE_SHA and h(mg)==HAIR_SHA,'exact recipe/hair registry')
    sources=P.pinned_sources(HERE.parent)
    must(P.json_bytes(P.derive(*sources))==raw,'same canonical data recipe replay')
    fixture,headlib=json.loads(raw),json.loads(mg)
    r,c=map(json.loads,sources)
    flat={p['id']:p for f in r['households'] for p in f['members']}
    ground={p['id'] for f in c['grounded_household_rows'] for p in f['adults']}
    rows=fixture['recipes']
    recipe_map={x['actor_id']:x for x in rows}
    must(len(rows)==len(recipe_map)==len(flat)==159 and len(ground)==18 and set(recipe_map)==set(flat) and
         tuple(recipe_map)==tuple(sorted(recipe_map)) and len({f['id'] for f in r['households']})==40,
         'source coverage/mapping, not live count')
    checks=Counter()
    for a,x in recipe_map.items():
        src=flat[a]
        must(set(x)==FIELDS and x['rendered_actor_or_outfit'] is False and x['design_status']=='concept_recipe_only' and
             x['source_age_years']==src['age_years'] and x['age_band']==src['life_stage'] and
             x['design_id']=='lr130:visual_recipe:v1:'+a and x['source_basis']==
             ('stock_profile_reference_only' if a in ground else 'fictional_roster_only'),'exact actor, age or source class')
        must(x==P.recipe(a,src['age_years'],src['life_stage'],a in ground),'identity design independent of in-roster slot/order')
        must(set(x['design'])=={'body_proportion_guide_permille','face','hair','wardrobe'} and
             x['design']['face']['silhouette'] in P.FACES,'age design closed data only')
        c0=x['design']['wardrobe']
        must(P.color_difference(P.SWATCHES['outer'][c0['outer_material_swatch']],
                                P.SWATCHES['lower'][c0['lower_material_swatch']])>=54,
             'top/bottom palette needs measurable difference')
        checks['exact_character_source_and_inert_design_rows']+=1
    p023={a for a in recipe_map if a.startswith('p023_')}
    must(len(p023)==3 and p023.isdisjoint(ground),'no original p023 placement/use')
    must(Counter(x['age_band'] for x in rows)=={'child':45,'adolescent':30,'adult':71,'elder':13} and
         Counter(x['age_band'] for x in rows if x['source_age_years']==12)=={'adolescent':8},
         'exact source life-stage including age twelve')
    hist=Counter(separate(appearance(a),appearance(b)) for a,b in combinations(rows,2))
    must(len({appearance(x) for x in rows})==159 and min(hist)>=2 and sum(hist.values())==12_561,
         'visually relevant categorical collision')
    family_close=min(separate(appearance(recipe_map[a]),appearance(recipe_map[b]))
                     for f in r['households'] for a,b in combinations([m['id'] for m in f['members']],2))
    must(family_close>=2,'paired adults/kin lack a separable design')
    checks['non_ID_non_continuous_categorical_pair_comparisons']=sum(hist.values())
    guide='body_proportion_guide_permille'
    st='stature_relative_to_neutral_adult_design'
    hd='head_relative_to_age_adjusted_stature'
    by_band={k:[row['design'][guide] for row in rows if row['age_band']==k] for k in P.STAGES}
    mids={k:median(q[st] for q in v) for k,v in by_band.items()}
    must(mids['child']<mids['adolescent']<mids['adult'] and
         min(q[hd] for q in by_band['child'])>max(q[hd] for q in by_band['adult']),
         'age band has no documented proportion differences')
    body_only_expected=set(FIELDS)-{'source_basis'}
    for x in rows:
        if x['age_band']=='adult':
            v=P.recipe(x['actor_id'],x['source_age_years'],x['age_band'],not (x['actor_id'] in ground))
            must(all(v[k]==x[k] for k in body_only_expected),'placement/economic role must not affect appearance')
            checks['adult_source_grounding_bit_cannot_change_art']=checks.get('adult_source_grounding_bit_cannot_change_art',0)+1
    for args in (('fixture_bad',12,'child',False),('fixture_bad',11,'adolescent',False),
                 ('fixture_bad',14,'adult',False),('fixture_bad',67,'elder',True),
                 ('fixture_bad',False,'child',False),('FIXTURE_BAD',41,'adult',False)):
        confirm_failure(lambda:P.recipe(*args))
        checks['strict_negative_age_or_actor_controls']+=1
    for inputs in ((sources[0]+b'\n',sources[1]),(sources[0],sources[1]+b'\n')):
        confirm_failure(lambda:P.derive(*inputs))
        checks['strict_negative_preimage_controls']+=1
    must(headlib['exact_detached_base_glb_sha256']==G.BASE_SHA and
         headlib['parent_slot']=='Anchor_Hair' and headlib['native_or_scene_mount_or_full_NPC'] is False,
         'only a detached original adult module')
    module_signatures=[]
    meshes={}
    for style,x in headlib['module_assets'].items():
        b=(HERE/'hair'/x['asset']).read_bytes()
        must(h(b)==x['sha256'] and len(b)==x['bytes'],'original module exact seal')
        g,p=G.glb(b)
        must(len(g['nodes'])==len(g['meshes'])==1 and 'skins' not in g and 'animations' not in g and
             all(k not in g['nodes'][0] for k in ('translation','scale','rotation','matrix','skin')) and
             g['nodes'][0]['extras']['attach_under_exact_anchor']=='Anchor_Hair' and
             g['nodes'][0]['extras']['base_adult_glb_sha256']==G.BASE_SHA,'rigid anchor-local neutral GLB')
        prim,=g['meshes'][0]['primitives']
        verts,faces=G.read_prim(g,p,prim)
        nv=G.accessor(g,p,prim['attributes']['NORMAL'],5126,'VEC3')
        tint=g['accessors'][prim['attributes']['COLOR_0']]
        cv=g['bufferViews'][tint['bufferView']]
        shades=p[cv['byteOffset']:cv['byteOffset']+cv['byteLength']]
        must(tint['normalized'] is True and tint['componentType']==5121 and tint['type']=='VEC4' and
             tint['count']==770 and len(shades)==770*4 and
             all(a==b==c and d==255 for a,b,c,d in zip(shades[::4],shades[1::4],shades[2::4],shades[3::4])) and
             len(set(shades[::4]))>=15,'original grayscale material modulation, no texture or alpha')
        must(len(verts)==len(nv)==x['vertices']==770 and len(faces)==x['triangles']==1536 and
             all(abs(G.dot(n,n)-1.)<3e-6 for n in nv),'stored geometry and normal lengths')
        ef=Counter((y,z) for a,b,c in faces for y,z in ((a,b),(b,c),(c,a)))
        must(len(ef)//2-len(faces)+2==len(verts) and all(n==1 and ef[z,y]==1 for (y,z),n in ef.items()),
             'actual index buffer topologically closed sphere')
        must(all(G.dot(G.cross(G.sub(verts[b],verts[a]),G.sub(verts[c],verts[a])),
                       G.cross(G.sub(verts[b],verts[a]),G.sub(verts[c],verts[a])))>1e-12
                 for a,b,c in faces),'decoded triangles nonzero')
        proof=x['exact_adult_rest_mesh']
        must(proof['sampled_exterior_scalp_points']==1121 and proof['inner_rim_sample_count']==32 and
             proof['smallest_exterior_sample_offset_mm']>3.0 and proof['largest_inner_rim_offset_mm']< -2.0 and
             proof['possible_protected_AABB_overlap_pairs']==0 and proof['checked_AABB_pairs']==2171200,
             'rest-only scalp and protected primitive evidence')
        module_signatures.append(tuple(tuple(round(v,4) for v in p) for p in verts))
        meshes[style]={'file':x['asset'],'sha256':x['sha256'],'vertices':len(verts),'triangles':len(faces),
                       'sampled_neutral_scalp_contacts':1121,'protected_pairs':2171200}
        checks['separate_modular_GLBs_decoded']+=1
    pairs=[sum(a!=b for a,b in zip(x,y)) for x,y in combinations(module_signatures,2)]
    must(len(meshes)==4 and len(pairs)==6 and min(pairs)>300,'modules cannot be only recolors')
    adult_module_style_match=sum(row['age_band']=='adult' and row['design']['hair']['silhouette'] in meshes for row in rows)
    return {'schema':'orom.lr130.original-roster-art-portable-replay/1',
            'status':'PASS_RECIPE_AND_4_ORIGINAL_ADULT_HAIR_MESH_MODULES__ZERO_NPC_INTEGRATION',
            'recipe_sha256':RECIPE_SHA,'hair_registry_sha256':HAIR_SHA,
            'artist_facts':[{'kind':'individual_character_design_recipe_only','count':159},
                            {'kind':'original_adult_geometry_module','count':4},
                            {'kind':'complete_character_models_by_this_package','count':0},
                            {'kind':'in_game_spawned_actors_or_complete_outfits','count':0}],
            'art_test_counts_per_mode':dict(checks),'source_age_groups':dict(Counter(x['age_band'] for x in rows)),
            'code_examples_only':{'reference_guides_stature_pm_medians':mids,'categorical_distances':dict(hist),
                                  'closest_relevant_categorical_difference':min(hist),
                                  'closest_intra_family_categorical_difference':family_close,
                                  'min_module_coordinate_differences_after_rounding_between_all_pairs':min(pairs),
                                  'adult_recipe_hair_labels_that_happen_to_match_a_module_name':adult_module_style_match},
            'neutral_module_evidence':meshes,
            'invariants':{'stock_grounded_refs_separate_from_other_roster_people':len(ground),
                          'p023_placement_inferred':False,'actual_hair_mounted':False,
                          'hair_skin_full_motion_or_engine_behavior_proven':False,
                          'hair_child_adolescent_elder_scaling_or_accessory_stacking_proven':False,
                          'actual_apparel_mesh_built':False,'actual_fixture_outfits_or_jobs_or_homes_assigned':False}}


if __name__=='__main__':
    print(json.dumps(evidence(),sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))
