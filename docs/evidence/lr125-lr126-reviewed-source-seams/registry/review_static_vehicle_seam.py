#!/usr/bin/env python3
"""Independent LR125 L4/L5 seam review; no author driver, runtime, or actual custody."""
import ast
from collections import Counter
from dataclasses import asdict,fields,replace
from hashlib import sha256
import json
from itertools import permutations,product
from pathlib import Path
import sys
from types import ModuleType

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
AUTHOR=SHARED/'orom-lr125-six-producer-compatibility-v1.1'
OLD=SHARED/'orom-lr125-six-producer-compatibility'
ROAD=SHARED/'orom-lr125-six-producer-compatibility-peer'
AUTHOR_MAN='fc03c638230cce76f1ebbdbd6bd23c2c1da395205dc5a8ce5beaa9dd05d8aec4'
AUTHOR_SRC='b1dd2717faed5373d91c41c89c3b185df9546e6074f66bac541d69cd13f5f4c1'
AUTHOR_REP='14779df69822040b22ccfff21c94e0af6349e43bceb0868db6b9e303ff5cd2fd'
AUTHOR_TSV='c1b9424b055ed0b8405e7c8aa74a677680ebdb00ab4f954333adc2c49409f5ae'
AUTHOR_SUMS='df8a4ad572d2a3cf053fe9ecb335b7321f39521bf73188cda04847eb9906982c'
OLD_MAN='da9dc4582e2a3f3923f52e8dfaa675e2414ebc75cf59c48e87a1125d03e6f359'
OLD_SRC='03b3c0b287f14f980a72722242369261099988dc9f838103de6961070a6def45'
OLD_REP='c3bd8834a9e3b01312ab81d134eeecab89ae286aadb22404ef58ccd3496caeb8'
ROAD_MAN='67254b10b45c28bfb049a941459654a0bc52dfbd2818746e808c8c7b308a7a3b'
ROAD_REP='33942580349a7ccccd7a14ccbb62b09c9a82a404d5989e1208a8be94345ff102'
L4_MAN='5b03c0fec6e983788cbb361c56179264a804a0b02b5e780628cf303d7208bafe'
L4_SRC='f1bd6b1f6d1a54cf1139a37d2aa6ae955a8408953ed9f0240e5396f179c35a99'
L5_MAN='bccefa2f073e5ce0452d4e50d7f304b5ed3fbb781942e56bb32f5441d3b5dfbf'
L5_SRC='bc0c97affb270dde44e9a782ac3ed693c34c341991a016d4ee992abdb0f8e483'
L6_EXACT=(
    ('orom-lr125-village-scenario-verifier','6db48ba570fcfdffc08b58c836dd4c2c4fb2fa55382e311afd6d7db35a0b02b0',
     '410fa882b4e0a73e1479f0d76e9d410cae80b354d722a6c10792599543d591ef'),
    ('orom-lr125-village-scenario-verifier-v1.1','beead69c025887b05f80f5c0e9dcec51a8ef6f6694f252280208fc8e5c93c719',
     '357b5f0636a9a1398a055f3794a8cdb7b7236d21c057093c8d68d4512d06e6a4'),
)
PAIR='MATCH_CANONICAL_FICTIONAL_REGISTRY_PAIR_LOOKUP_ONLY'
MISMATCH='HOLD_REGISTRY_PAIR_NOT_EXACT'
BAD='HOLD_MALFORMED_REGISTRY_LOOKUP_REFERENCE'
HELD='HOLD_SOURCE_ISSUED_CURRENT_OBSERVATION_UNAVAILABLE'
NO_PAIR='HOLD_NO_EXACT_ACTOR_VEHICLE_PAIR_FOR_OBSERVATION'
NO_CUT='HOLD_NO_IDENTICAL_PINNED_FIXTURE_CUT'
NO_TYPED='HOLD_INPUT_IS_NOT_A_COMPLETE_INERT_L4_DIAGNOSTIC'
NO_MATCH='HOLD_L4_DIAGNOSTIC_DOES_NOT_MATCH_REQUESTED_REFERENCE'
NO_AUTH='pending_exact_LR125_peer_and_authority_binding'


def check(b,r):
    if not b:
        raise RuntimeError(r)


def sha(b):
    return sha256(b).hexdigest()


def file(p,h):
    check(p.is_file() and p.resolve()==p and 0<p.stat().st_size<500_000,'noncanonical input')
    data=p.read_bytes()
    check(sha(data)==h,'frozen input changed')
    return data


def scope(d,n,h):
    raw=file(d/n,h)
    x=json.loads(raw)
    b={}
    for name,desc in x['files'].items():
        check('/' not in name and not name.startswith('.'),'non-literal manifest member')
        b[name]=file(d/name,desc['sha256'])
        check(len(b[name])==desc['bytes'],'frozen byte count drift')
    return x,b


def caller_json(o):
    return json.dumps(o,ensure_ascii=True,sort_keys=True,separators=(',',':'),allow_nan=False).encode('ascii')


def module(b,n):
    m=ModuleType(n)
    m.__file__='fixture/interface/read-only.py'
    sys.modules[n]=m
    exec(compile(b,m.__file__,'exec'),m.__dict__)
    return m


def main():
    check(sys.flags.isolated and sys.dont_write_bytecode,'run under -IB/-IOB')
    az,ap=scope(AUTHOR,'freeze-manifest.json',AUTHOR_MAN)
    actions=az['all_effects']
    check(sha(ap['vehicle_reference_seam.py'])==AUTHOR_SRC and sha(ap['vehicle-seam-replay.json'])==AUTHOR_REP and
          sha(ap['vehicle-seam-results.tsv'])==AUTHOR_TSV and az['new_assertions']==281 and
          len(actions)==18 and all(v is False for v in actions.values()),'exact successor receipt and source')
    check(dict((name,dig) for dig,name in (r.split('  ') for r in file(AUTHOR/'SHA256SUMS',AUTHOR_SUMS)
          .decode('ascii').splitlines()))==
          {**{k:sha(v) for k,v in ap.items()},'freeze-manifest.json':AUTHOR_MAN},'outer successor file closure')
    a_result=json.loads(ap['vehicle-seam-replay.json'])
    check(a_result['new_assertion_count']==len(a_result['rows'])==281 and
          a_result['road_forged_shapes_denied_current_observation']==3 and
          a_result['road_relabelled_copies_denied_current_observation']==6 and
          a_result['source_issued_current_observations']==0,'current author case count')
    oz,op=scope(OLD,'freeze-manifest.json',OLD_MAN)
    rz,rp=scope(ROAD,'peer-manifest.json',ROAD_MAN)
    rr=json.loads(rp['peer-replay.json'])
    check(sha(op['check_compatibility.py'])==OLD_SRC and sha(op['join-replay.json'])==OLD_REP and
          oz['assertions']==476 and sha(rp['peer-replay.json'])==ROAD_REP and
          rz['exact_author_manifest']==OLD_MAN and rr['assertions']==1114 and rr['all_real_effects'] is False,
          'Road original evidence scope inaccurate')
    rr_count=rr['check_counts']
    check(rr_count['residual_exact_typed_report_without_any_observation_cites_static_ref']==3 and
          rr_count['residual_owner_pointer_posthoc_rekeyed_to_other_valid_static_pair_but_no_custody']==6 and
          rr['details']['vehicle']['source_result_bound_to_inspection_cut'] is False,
          'Road exact unresolved findings not retained')

    _,ip=scope(SHARED/'orom-lr125-fictional-vehicle-identity','freeze-manifest.json',L4_MAN)
    _,kp=scope(SHARED/'orom-lr125-fictional-vehicle-key-custody','freeze-manifest.json',L5_MAN)
    check(sha(ip['vehicle_identity.py'])==L4_SRC and sha(kp['key_custody.py'])==L5_SRC,'exact author L4/L5 sources')
    static_catalog=dict((r['id'],r['owner']) for r in json.loads(ip['fictional_catalog.json'])['vehicles'])
    contract=json.loads(ip['identity-lane-contract.json'])
    parsed=ast.parse(kp['key_custody.py'])
    policy=[n.value for n in parsed.body if isinstance(n,ast.Assign) and
            any(isinstance(t,ast.Name) and t.id=='FIXTURE_POLICY' for t in n.targets)]
    check(len(policy)==1 and policy[0].func.id=='Policy','closed static custody registration fixture')
    registry_rows=[tuple(ast.literal_eval(a) for a in n.args) for n in policy[0].args[3].elts
                   if n.func.id=='Registration']
    static_k={v:o for v,_,o in registry_rows}
    check(static_catalog==contract['stable_seed_refs']==static_k and len(static_catalog)==3,
          'independent three-way literal registry does not agree')
    S=module(ap['vehicle_reference_seam.py'],'_peer_lr125_l4_l5')
    J=module(op['check_compatibility.py'],'_peer_lr125_v1_legacy')
    b=S._open_frozen_replay_inputs(SHARED)
    b_separate=S._open_frozen_replay_inputs(SHARED)
    v,k,reg,cut=b.V,b.K,b.registry,b.cut
    seam=b.seam
    check(not hasattr(seam,'cite_vehicle_reference'),'legacy crosswalk alias accidentally exported')
    old_and_new=[]
    for ix,(name,man,code) in enumerate(L6_EXACT):
        lm,lf=scope(SHARED/name,'freeze-manifest.json',man)
        check(sha(lf['verify_scenarios.py'])==code,'exact L6 oracle code mismatch')
        old_and_new.append(module(lf['verify_scenarios.py'],'_peer_lr125_fixture_oracle_l6_'+str(ix)))

    def hold(exception,f,why):
        try:
            f()
        except exception:
            return
        raise RuntimeError(why)

    def genuine(car):
        av=reg.vehicles[car]
        site='lr125:place:yard_00'
        rows=tuple(v.Sighting(cut,a['object'],site,c.model,c.paint,c.marker_refs,'readable',c.plate)
                   for a in json.loads(b.inspection_raw)['objects'] for c in (reg.vehicles[a['vehicle']],))
        mem=v.Memory(reg.digest,av.owner,car,av.plate,av.model,av.paint,site,av.marker_refs,
                      cut.epoch,cut.frame-1,cut.minute-1)
        return v.recognize(reg,cut,av.owner,mem,v.Capture(cut,'initial',rows),
                           v.Capture(cut,'terminal',tuple(reversed(rows))),b.inspection)

    sample={}
    count=Counter()
    def lookup(a,car,expected,group='static_lookup'):
        x=seam.lookup_registry_pair(actor_reference=a,vehicle_reference=car)
        check(type(x) is S.RegistryLookup and x.status==expected
              and x.domain=='CANONICAL_FICTIONAL_REGISTRY_LOOKUP_ONLY'
              and x.is_current_observation is x.actual_authority is False,'registry-only type/status')
        if expected==PAIR:
            check(type(x.static_pair) is S.RegistryOnlyPair and
                  asdict(x.static_pair)=={'vehicle_reference':car,'registered_fixture_owner_reference':a},
                  'pair payload exact immutable stable literal')
        else:
            check(x.static_pair is None,'disallowed registry name emitted payload')
        count[group]+=1
        return x

    def obs(a,car,packet,expected,t=cut,group='observation_hold'):
        r=seam.review_current_fixture_observation(actor_reference=a,vehicle_reference=car,current_cut=t,diagnostic=packet)
        check(type(r) is S.ObservationHold and asdict(r)=={
             'status':expected,'domain':'CURRENT_OBSERVATION_REVIEW','admitted_current_observation':False,
             'actual_authority':False},'held observation projected subject or privilege: '+group)
        count[group]+=1
        return r

    corpus=[]
    for a,car in product(static_catalog.values(),static_catalog):
        lookup(a,car,PAIR if static_catalog[car]==a else MISMATCH)
    for car,a in static_catalog.items():
        pos=lookup(a,car,PAIR)
        real=genuine(car)
        check(type(real) is v.Result and real.state=='reference_match_after_predeclared_inspection' and
              all(x is False for f,x in asdict(real).items() if f.startswith('may_') or f=='actual_authority'),
              'source exact fixture diagnostic quality')
        clone=v.Result(real.state,real.stable_vehicle_reference,real.relation_reference,real.eligibility_reference)
        check(clone is not real and asdict(clone)==asdict(real),'constructed full exact public shape')
        mark=obs(a,car,real,HELD,group='exact_L4_diagnostic_not_source_issued')
        obs(a,car,clone,HELD,group='three_equal_constructed_diagnostics')
        prev_status,prev=J.cite_vehicle_reference(k,v,contract,reg,clone,a,car)
        check(prev_status=='MATCH_OPAQUE_REGISTRY_REFERENCE_ONLY' and
              prev.get('stable_vehicle_reference')==car and prev.get('custody_or_ignition_admitted') is False,
              'Road v1 reproduced literal never authority')
        count['three_Road_historical_citations']+=1
        for other in (replace(cut),b_separate.cut,replace(cut,frame=cut.frame+1),
                      replace(cut,registry=b_separate.registry),None,b.inspection):
            obs(a,car,real,NO_CUT,other,group='foreign_or_equal_value_cut')
        equal_cut=replace(cut)
        check(equal_cut is not cut and all(getattr(equal_cut,f.name)==getattr(cut,f.name) for f in fields(cut)),
              'equal field fixture cut negative must truly equal')
        for wrong in (pos,pos.static_pair,mark,asdict(clone),prev):
            obs(a,car,wrong,NO_TYPED,group='other_type_no_observation')
        forged_effect=replace(real)
        object.__setattr__(forged_effect,'actual_authority',True)
        for noninert in (forged_effect,object.__new__(v.Result)):
            obs(a,car,noninert,NO_TYPED,group='partial_or_noninert_typed_shape_held')
        broken=replace(real,relation_reference='unproved_owner_placeholder')
        obs(a,car,broken,NO_MATCH,group='role_not_repaired')
        # The optional eligibility dx is intentionally not relied on by the adapter.
        # The reason means missing issuance, not that all input evidence was proved.
        obs(a,car,replace(real,eligibility_reference=['arbitrary_inert_value']),HELD,
            group='uninterpreted_eligibility_still_never_authority')
        for alias in (car.upper(),reg.vehicles[car].plate,reg.vehicles[car].model,
                      reg.vehicles[car].paint,'sim125_car_a',[car],True):
            lookup(a,alias,BAD)
        lookup(a,'lr125:vehicle:unmapped_peer_fixture',MISMATCH)
        hold(TypeError,lambda:seam.lookup_registry_pair(actor_reference=a,vehicle_reference=car,diagnostic=real),
             'static mapping accepted observation argument')
        count['static_no_diagnostic_parameter']+=1
        obs(a,car,real,HELD,group='exact_L4_diagnostic_not_source_issued')
        check(lookup(a,car,PAIR)==pos,'observations changed the literal registry')
        sample[car]=(real,clone)
        corpus.extend((pos,pos.static_pair,mark,real,clone,prev))

    for source,target in permutations(static_catalog,2):
        a=static_catalog[target]
        genuine_other,copy=sample[source]
        rekey=replace(copy,stable_vehicle_reference=target)
        prev_status,prev=J.cite_vehicle_reference(k,v,contract,reg,rekey,a,target)
        check(prev_status=='MATCH_OPAQUE_REGISTRY_REFERENCE_ONLY' and
              prev['stable_vehicle_reference']==target and prev['custody_or_ignition_admitted'] is False,
              'Road v1 rekey history diverged')
        count['six_Road_historical_rekeyed_citations']+=1
        obs(a,target,rekey,HELD,group='six_rekeyed_no_current_observation')
        obs(a,target,genuine_other,NO_MATCH,group='unmodified_other_subject_held')
        obs(static_catalog[source],target,rekey,NO_PAIR,group='different_actor_vehicle_pair_held')
        check(lookup(a,target,PAIR).static_pair.vehicle_reference==target,'rekey changed literal registry')
        corpus.extend((rekey,prev))

    p=k.FIXTURE_POLICY
    state=k.initial(p)
    original=k.checkpoint(p,state)
    good=k.readback(p,original.content,original.expectation,state)
    check(good.status=='read_only' and good.candidate is state and good.installation_authorized is False,
          'L5 independent checkpoint control was not read-only')
    count['L5_own_checkpoint_control']+=1
    known_car,known_key,known_actor=registry_rows[0]
    for item in corpus:
        out=k.project(p,state,(item,))
        check(out.status=='hold' and out.reason=='invalid_typed_intent_batch' and out.state is state and
              out.cues==() and out.detached_only is True,'L4 shape became a custody operation')
        count['L5_direct_intent_type_hold']+=1
        same_fields=k.Intent(item,state.world_id,state.epoch,state.revision,
                             known_actor,known_car,known_key,'take_out')
        rebound=k.project(p,state,(same_fields,))
        check(rebound.reason=='stale_or_foreign_current_cut' and rebound.state is state and rebound.cues==(),
              'static output replaced exact typed custody scope')
        count['L5_typed_intent_foreign_scope_held']+=1
        check(k.checkpoint(p,item) is None,'L4 output persisted as a valid L5 checkpoint')
        count['L5_checkpoint_writer_type_hold']+=1
        raw=caller_json(item if type(item) is dict else asdict(item))
        readback=k.readback(p,raw,replace(original.expectation,expected_content_sha256=sha(raw)),state)
        check(readback.status=='hold' and readback.reason=='invalid_snapshot_structure_or_provenance' and
              readback.candidate is None and readback.installation_authorized is False,
              'self-hashed fixture lookup became a L5 save or peer state')
        count['L5_self_hashed_wire_hold']+=1

    for index,l6 in enumerate(old_and_new):
        L=l6.Ledger()
        s=l6.fleet(1)
        z=s.cars[0]
        key=s.keys[0]
        s=replace(s,keys=(replace(key,slot='held'),*s.keys[1:]))
        prior=s
        prior_wire=l6.snapshot(s)
        now=501
        eye=l6.examine(s,now,(l6.sight(s,0,now),),L,1)
        lineage=(s.lineage,) if index else ()
        custody=l6.Custody(s.day,s.revision,now,z.owner,key.id,'held',True,*lineage)
        local=l6.Intent(z.owner,'entry_review',z.id,eye,custody,'preview_control')
        p0,=l6.preview(s,now,(local,),L,1)
        check(p0.code=='owner_key_identity_preview_only' and p0.effect is False,
              'L6 policy control must be an inert local oracle')
        count['L6_separate_local_preview_only']+=1
        for item in corpus:
            r,=l6.preview(s,now,(item,),L,1)
            check(r.code=='batch_untyped_duplicate_or_foreign' and r.effect is False,'cross-seam direct preview')
            count['L6_foreign_typed_intent_held']+=1
            r,=l6.preview(s,now,(replace(local,visual=item),),L,1)
            check(r.code=='appearance_or_social_fact_is_not_authority' and r.effect is False,'seam as visual')
            count['L6_foreign_perception_held']+=1
            r,=l6.preview(s,now,(replace(local,custody=item),),L,1)
            check(r.code=='owner_absent_or_custody_not_current' and r.effect is False,'seam as current custody')
            count['L6_foreign_custody_held']+=1
            raw=caller_json(item if type(item) is dict else asdict(item))
            hold(l6.Refused,lambda:l6.restore(raw),'seam output parsed as a mock L6 save')
            count['L6_foreign_checkpoint_held']+=1
            for kind in ('car_identity','key_custody'):
                check(l6.future_admission_stamp(kind,sha(raw))==NO_AUTH,'self-labeled hash activated future producer')
                count['L6_hash_not_activation']+=1
        for car,a in static_catalog.items():
            rr,=l6.preview(s,now,(replace(local,actor=a,resource=car),),L,1)
            check(rr.code=='batch_untyped_duplicate_or_foreign' and rr.effect is False,
                  'static registry salted into independent L6 namespace')
            count['L6_literal_registry_ids_remain_foreign']+=1
        check(s is prior and l6.snapshot(s)==prior_wire and all(v is False for v in l6.ALL_EFFECTS.values()),
              'L6 preview has implied effect or state change')
    check(scope(AUTHOR,'freeze-manifest.json',AUTHOR_MAN)==(az,ap) and
          scope(OLD,'freeze-manifest.json',OLD_MAN)==(oz,op) and
          scope(ROAD,'peer-manifest.json',ROAD_MAN)==(rz,rp),'candidate or predecessor changed')
    print(json.dumps({
      'schema':'orom.lr125.l4-l5-static-versus-observation-independent-school-peer/1',
      'status':'STATIC_OPAQUE_REGISTRY_ONLY__ALL_SOURCE_ISSUANCE_AND_CUSTODY_HELD',
      'source':{'manifest':AUTHOR_MAN,'adapter':AUTHOR_SRC,'replay':AUTHOR_REP,'tsv':AUTHOR_TSV,
                'author_cases_per_mode':281,'road_prior':ROAD_REP,'road_cases':1114,
                'prior_author_manifest':OLD_MAN,'prior_literal_cases':476},
      'exact_L4_manifest':L4_MAN,'exact_L5_manifest':L5_MAN,
      'exact_L6_oracle_sources':[{'manifest':f[1],'code':f[2]} for f in L6_EXACT],
      'static_pairs':len(static_catalog),'synthetic_corpus_size':len(corpus),
      'source_issued_current_observations':0,
      'checks_by_family':dict(count),'independent_checks_per_mode':sum(count.values()),
      'limits':{'local_fixture_object_identity_is_not_actor_cut_provenance':True,
                'unused_diagnostic_eligibility_type_is_not_certified':True,
                'in_process_host_authentication_or_real_permission_proven':False,
                'effectful_L5_or_L6_decisions':0,'native_key_stock_save_APK_CI_or_public_effect':False},
    },sort_keys=True,indent=2,ensure_ascii=True,allow_nan=False))


if __name__=='__main__':
    main()
