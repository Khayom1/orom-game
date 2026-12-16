#!/usr/bin/env python3
"""Source-only offline acceptance replay under both -IB and -IOB."""
from collections import Counter
from copy import deepcopy
from dataclasses import asdict,fields,replace
from hashlib import sha256
import importlib.util
import json
from itertools import product
from pathlib import Path
import sys

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
AUTHOR=SHARED/'orom-lr127-j2-consumer-boundary'
PEER=SHARED/'orom-lr127-j2-consumer-boundary-school-peer'
AUTHOR_SUMS='4a227052221602c2deeb491af08ddf4dd629abd72166a3933727fcca730ef398'
PEER_SUMS='78c7aa6112011331ad27cb6fed4aef9c295361a95d69869aa430df858bd4006d'
AUTH_MAN='07d5ec4a5d1fe962847f26940ca4d41c48cbc834fe4e23c6be86bbc188c5abb0'
AUTH_REP='fd183537a77a37908ec092886d42198edc1d3a30645d5f020d562d543439f596'
AUTH_CODE='706e0a11cf554888ceba42518f7e73e4452bea478558063efba3a4380dba794f'
PEER_MAN='9f1a3ffe20e3807c70425dce8550ff814d7b8e1c28f2f21c3b414e041d21a1c2'
PEER_REP='81d4f26cc1156f710f728f44caad1d0319037506b1927232accb1d9dca2a0ff5'
PROOF_NOT_EXACT='hold_independent_review_not_exact'
FIXTURE_NOT_EXACT='hold_producer_or_mapping_outside_predeclared_fixture'
AUTHOR_NOT_EXACT='hold_author_freeze_or_pin_document_not_exact'
DEP_NOT_EXACT='hold_reviewed_J2_sources_not_exact'
PUBLIC_HOLD='hold_public_intake_not_supported'
REAL_HOLD='hold_actual_J3_no_reviewed_acceptance'
REVIEW_MISSING='hold_independent_review_missing'
MISSING_OPT_IN='hold_explicit_offline_fixture_opt_in_required'
SCENARIO_HOLD='hold_scenario_not_predeclared'
READY='offline_fixture_reference_only'
ACTIVE_FIELDS={
  'is_actual_or_current_observation','live_manifest_admission','may_access_unlock_start_or_drive',
  'may_change_owner_key_or_custody','may_use_hardware_or_seat','may_dispatch_or_assign_service',
  'may_run_vehicle_or_persist','may_publish_or_charge',
}
REF_FIELDS={
  'stable_fixture_vehicle','fixture_kind','owner_key_fixture_state','eligibility_fixture_state',
  'service_schedule_fixture_state',
}
MODEL='orom.lr127.acceptance-capsule/1'


def check(b,r):
    if not b:
        raise RuntimeError(r)


def h(b):
    return sha256(b).hexdigest()


def file(p,exact=None):
    check(p.is_file() and p.resolve()==p and 0<p.stat().st_size<100_000,'exact in-scope file path')
    b=p.read_bytes()
    check(exact is None or h(b)==exact,'wrong immutable pin: '+p.name)
    return b


def closure(root,sums,manifest,replay,receipt_name):
    listed={}
    for pair in file(root/'SHA256SUMS',sums).decode('ascii').splitlines():
        digest,name=pair.split('  ')
        check(name not in listed and '/' not in name and not name.startswith('.'),
              'bad closure inventory')
        listed[name]=file(root/name,digest)
    check(h(listed['freeze-manifest.json'])==manifest and h(listed[receipt_name])==replay,
          'exact manifest and receipt pair mismatch')
    man=json.loads(listed['freeze-manifest.json'])
    check(set(listed)=={'freeze-manifest.json'}|set(man['files']) and
          all(h(listed[k])==a['sha256'] and len(listed[k])==a['bytes']
              for k,a in man['files'].items()),'closure list does not bind exact manifest members')
    return listed


def enc(x):
    return (json.dumps(x,sort_keys=True,ensure_ascii=True,separators=(',',':'),allow_nan=False)+'\n').encode('ascii')


def load():
    s=importlib.util.spec_from_file_location('lr127_acceptance_capsule_test',HERE/'acceptance_capsule.py')
    m=importlib.util.module_from_spec(s)
    sys.modules[s.name]=m
    s.loader.exec_module(m)
    return m


def main():
    check(sys.flags.isolated and sys.dont_write_bytecode,'use -IB or -IOB')
    ma=closure(AUTHOR,AUTHOR_SUMS,AUTH_MAN,AUTH_REP,'source-replay.json')
    mp=closure(PEER,PEER_SUMS,PEER_MAN,PEER_REP,'independent-result.json')
    check(h(ma['consumer_negotiation.py'])==AUTH_CODE,'wrong exact consumer source')
    m=load()
    identity=SHARED/'orom-lr125-fictional-vehicle-identity'
    custody=SHARED/'orom-lr125-fictional-vehicle-key-custody'
    hire=SHARED/'orom-lr126-fictional-hire-transit'
    extra=(
      file(SHARED/'orom-lr117-public-j2'/'author'/'driving_contract.py',
           '842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44'),
      file(identity/'vehicle_identity.py','f1bd6b1f6d1a54cf1139a37d2aa6ae955a8408953ed9f0240e5396f179c35a99'),
      file(identity/'fictional_catalog.json','98632bfae9d98a17652be022840f46fae5aead1c91402185c1237ad495b0e546'),
      file(custody/'key_custody.py','bc0c97affb270dde44e9a782ac3ed693c34c341991a016d4ee992abdb0f8e483'),
      file(hire/'hire_transit.py','eb57daef37e61fbc4fc59cb5e3576daaa67df20d69a750cb959530b1d5205bdf'),
      file(hire/'fictional_service_fixture.json','76860d9f2a55e243e2163b3c002e452a585fc2a5baf3d8621682eb65f302ae80'),
    )
    source_names=(
      'freeze-manifest.json','source-replay.json','consumer_negotiation.py','pins.fixture.json',
      'producer_artifact.fixture.json','manifest.fixture.json','compatibility.fixture.json',
      'independent_j2_witness.fixture.json','immutable_baseline.fixture.json',
    )
    pack=m.FixturePack(*(ma[k] for k in source_names),*extra)
    proof=m.ReviewerProof(mp['freeze-manifest.json'],mp['independent-result.json'])
    request=m.Request('offline_fixture','lr127:j2:offline-reviewed-fixture-v1',True)
    broken=m.Request('offline_fixture','lr127:j2:offline-reviewed-fixture-v1','true')
    base,claim=json.loads(pack.baseline),json.loads(pack.witness)
    bans={r['instance'] for r in base['instances']}
    bans.update(v for r in claim['owners'] for k,v in r.items() if k in ('actor','key'))
    bans.update(v for r in claim['hire'] for k,v in r.items() if k in ('operator','line','duty'))
    bans.add('opaque_external_probe_marker')
    expected={}
    for r in base['instances']:
        q=r['vehicle']
        owner=any(x['vehicle']==q for x in claim['owners'])
        hireflag=any(x['vehicle']==q for x in claim['hire'])
        eligibility=[x['state'] for x in claim['eligibility'] if x['vehicle']==q]
        check(len(eligibility)<=1,'fixture witness oracle shape')
        expected[q]=(
            r['kind'], 'independent_personal_owner_key_fixture_match' if owner else 'unknown',
            ('fictional_explicit_negative' if eligibility==[False] else 'fictional_explicit_positive')
            if eligibility else 'unknown',
            'independent_dedicated_hire_schedule_fixture_match' if hireflag else 'unknown',
        )
    groups=Counter()
    decision_counts=Counter()
    stage=Counter()
    equal_controls={}
    samples={}
    real_model=m._read_only_model
    real_review=m._review_agrees

    def track_model(*a):
        stage['exact_model']+=1
        return real_model(*a)

    def track_review(*a):
        stage['review_binding']+=1
        return real_review(*a)

    m._read_only_model=track_model
    m._review_agrees=track_review

    def use(group,reason,q=request,p=proof,x=pack,*,checks_review=False,checks_model=False):
        before=stage.copy()
        imports=tuple((k,sys.modules.get(k)) for k in (
            '_lr127_acceptance_capsule_pinned_consumer','_lr127_pinned_j2_identity',
            '_lr127_pinned_j2_key','_lr127_pinned_j2_hire',
        ))
        result=m.review_offline(q,p,x)
        after=stage.copy()
        check(all(sys.modules.get(k) is original for k,original in imports),'temporary modules leaked')
        check(after['exact_model']-before['exact_model']==int(checks_model) and
              after['review_binding']-before['review_binding']==int(checks_review),
              'rejected request entered reviewed path prematurely: '+group)
        out=asdict(result)
        check(set(out)==ACTIVE_FIELDS|{'status','references','required_for_actual'} and
              all(out[k] is False for k in ACTIVE_FIELDS),'active/mis-typed flag '+group)
        check(result.status==reason,'unexpected decision for '+group+': '+result.status)
        check(type(result.required_for_actual) is tuple and len(result.required_for_actual)==6 and
              len(set(result.required_for_actual))==6 and
              'exact_immutable_J3_repository_commit_tree_blob_and_artifact_binding' in result.required_for_actual
              and 'independently_verified_J2_same_cut_witness_and_versioned_owner_key_history'
              in result.required_for_actual,'future boundary lost exact immutable owner/witness binding')
        if reason==READY:
            actual={}
            for r in result.references:
                check(set(asdict(r))==REF_FIELDS and r.stable_fixture_vehicle not in actual,
                      'neutral references closed shape')
                actual[r.stable_fixture_vehicle]=(r.fixture_kind,r.owner_key_fixture_state,
                    r.eligibility_fixture_state,r.service_schedule_fixture_state)
            check(actual==expected and tuple(actual)==tuple(sorted(expected)),
                  'source projection differs from independent fixture oracle')
        else:
            check(result.references==(),'HOLD must not project partial/previous rows')
        check(all(v not in json.dumps(out,ensure_ascii=True) for v in bans),
              'raw source identifier in response')
        groups[group]+=1
        decision_counts[reason]+=1
        return out

    valid=use('exact reviewed fixture',READY,checks_review=True,checks_model=True)
    samples['authorized_offline_fixture_opt_in']={'status':valid['status'],'references':len(valid['references'])}
    for q in (None,{},[],broken,m.Request('offline_fixture',request.scenario,1),
              m.Request('offline_fixture',request.scenario,False),m.Request('elsewhere',request.scenario,True),
              m.Request(False,request.scenario,True),object.__new__(m.Request)):
        use('typed opt-in only',MISSING_OPT_IN,q=q)
    for scenario in (None,True,1,'LR127:J2:OFFLINE-REVIEWED-FIXTURE-V1',request.scenario+' ',request.scenario+'-v2'):
        use('no other predeclared scenario',SCENARIO_HOLD,q=replace(request,scenario=scenario))
    # Entire bytes payload here is synthetic and opaque; it is never parsed as a real producer.
    opaque=replace(pack,producer_manifest=b'{"opaque_external_probe_marker":true}')
    for mode,reason in (('public',PUBLIC_HOLD),('actual_j3',REAL_HOLD)):
        outs=[use('no public or actual ingress',reason,
                  q=m.Request(mode,s,c),p=p,x=x)
              for (s,c),p,x in product(((request.scenario,True),(None,False)),(None,proof),(None,pack,opaque))]
        check(all(x==outs[0] for x in outs),'closed ingress leaked proof or fixture existence')
        equal_controls[mode]=len(outs)
        samples[mode]={'status':outs[0]['status'],'references':0}
    for p in (None,{},object.__new__(m.ReviewerProof),
              m.ReviewerProof(None,proof.peer_receipt),m.ReviewerProof(proof.peer_manifest,None)):
        use('independent review required',REVIEW_MISSING,p=p)
    for f in ('peer_manifest','peer_receipt'):
        origin=getattr(proof,f)
        for data in (origin+b'\n',bytearray(origin),b'x'*32769,b'',b'{}'):
            use('exact immutable independent evidence',PROOF_NOT_EXACT,p=replace(proof,**{f:data}))
    use('exact immutable independent evidence',PROOF_NOT_EXACT,
        p=m.ReviewerProof(proof.peer_receipt,proof.peer_manifest))
    use('exact immutable independent evidence',PROOF_NOT_EXACT,
        p=m.ReviewerProof(pack.author_manifest,pack.author_replay))
    for f in (None,{},object.__new__(m.FixturePack)):
        use('predeclared inputs required','hold_predeclared_fixture_missing',x=f)
    names=tuple(n.name for n in fields(pack))
    for i,f in enumerate(names):
        want=AUTHOR_NOT_EXACT if i<4 else FIXTURE_NOT_EXACT if i<9 else DEP_NOT_EXACT
        for alt in (None,getattr(pack,f)+b'\n',bytearray(getattr(pack,f))):
            use('each exact immutable byte field separately required',want,x=replace(pack,**{f:alt}))

    artifact_alt=b'Separate synthetic string, explicitly not an actual producer artifact.\n'
    prod=json.loads(pack.producer_manifest)
    cross=json.loads(pack.compatibility)
    wit=deepcopy(claim)
    prod.update(epoch=20,revision=8,artifact_sha=h(artifact_alt))
    prod_bytes=enc(prod)
    cross.update(epoch=20,revision=8,producer_manifest_sha=h(prod_bytes))
    cross_bytes=enc(cross)
    wit.update(epoch=20,revision=8,producer_manifest_sha=h(prod_bytes),compatibility_sha=h(cross_bytes))
    wit_bytes=enc(wit)
    rehash=enc({'artifact_sha':h(artifact_alt),'manifest_sha':h(prod_bytes),
                'mapping_sha':h(cross_bytes),'witness_sha':h(wit_bytes)})
    refilled=replace(pack,producer_artifact=artifact_alt,producer_manifest=prod_bytes,
                     compatibility=cross_bytes,witness=wit_bytes)
    check(h(refilled.producer_manifest)==json.loads(rehash)['manifest_sha'] and
          json.loads(refilled.witness)['compatibility_sha']==h(refilled.compatibility),
          'rehashed negative must be consistently re-bound')
    samples['coupled_recomputed_toy_cut_original_document']=use(
        'coupled rehash cannot certify a cut',FIXTURE_NOT_EXACT,x=refilled)
    samples['coupled_recomputed_toy_cut_self_issued_document']=use(
        'coupled rehash cannot certify a cut',AUTHOR_NOT_EXACT,x=replace(refilled,reviewed_pins_doc=rehash))
    # Manufacture a consistent synthetic JSON claim of review, not reviewer authorization.
    repl_receipt=json.loads(proof.peer_receipt)
    repl_receipt['author']['manifest']=h(prod_bytes)
    repl_receipt=enc(repl_receipt)
    pm=json.loads(proof.peer_manifest)
    pm['author_exact']['manifest']=h(prod_bytes)
    pm['files']['independent-result.json']={'bytes':len(repl_receipt),'sha256':h(repl_receipt)}
    repl_proof=m.ReviewerProof(enc(pm),repl_receipt)
    samples['coupled_caller_issued_review_manifest_and_receipt']=use(
        'coupled rehash cannot certify a cut',PROOF_NOT_EXACT,p=repl_proof,
        x=replace(refilled,reviewed_pins_doc=rehash))
    for altered in (
        b'',
        opaque.producer_manifest,
        enc({**json.loads(pack.producer_manifest),'schema':'orom.lr127.fixture-only-opaque-producer/2'}),
        enc({**json.loads(pack.producer_manifest),'current':True}),
    ):
        use('new unknown and opaque producer hold before parsing',FIXTURE_NOT_EXACT,
            x=replace(pack,producer_manifest=altered))
    check(use('authorized bytes identical after failed requests',READY,checks_review=True,checks_model=True)==valid,
          'failed request tainted approved local fixture')
    check(use('value-identical immutable blobs only',READY,
          p=m.ReviewerProof(*(memoryview(b).tobytes() for b in (proof.peer_manifest,proof.peer_receipt))),
          x=m.FixturePack(*(memoryview(getattr(pack,f)).tobytes() for f in names)),
          checks_review=True,checks_model=True)==valid,'same immutable preimage not stable')

    # Test the wrapper's fail-closed boundary on an internal (not origin-controlled) discrepancy.
    m._review_agrees=lambda *a: (stage.update(['review_binding']) or False)
    use('pinned producer peer link must still bind','hold_independent_review_does_not_bind_exact_author',
        checks_review=True)
    m._review_agrees=track_review
    m._read_only_model=lambda *a: (stage.update(['exact_model']) or None)
    use('missing neutral projection is blank','hold_exact_fixture_did_not_project_neutral_rows',
        checks_review=True,checks_model=True)
    m._read_only_model=track_model
    check(use('authorized bytes identical after failed requests',READY,checks_review=True,checks_model=True)==valid,
          'internal fail-closed check produced persistence')
    check(closure(AUTHOR,AUTHOR_SUMS,AUTH_MAN,AUTH_REP,'source-replay.json')==ma and
          closure(PEER,PEER_SUMS,PEER_MAN,PEER_REP,'independent-result.json')==mp,
          'previous source or reviewer evidence changed')
    receipt={
        'schema':'orom.lr127.acceptance-capsule.portable-replay/1',
        'status':'ONE_PREDECLARED_REVIEWED_OFFLINE_FIXTURE_ONLY__ALL_REAL_PUBLIC_J3_HELD',
        'capsule_interface':MODEL,
        'closed_identities':{'offline_scenarios':1,'stable_neutral_fixture_refs':5,'personal':3,'dedicated_hire':2,
            'separate_owner_key_fixture_matches':2,'explicit_negative_eligibility_fixture_state':1,
            'service_schedule_fixture_matches':1},
        'author_freeze':{'sha256sums':AUTHOR_SUMS,'manifest':AUTH_MAN,'source':AUTH_CODE,'receipt':AUTH_REP},
        'independent_review':{'sha256sums':PEER_SUMS,'manifest':PEER_MAN,'receipt':PEER_REP},
        'cases_per_mode':sum(groups.values()),'families':dict(groups),
        'decision_counts':dict(decision_counts),'early_uniform_ingress_controls':equal_controls,
        'internal_stages':dict(stage),'flags_always_false':len(ACTIVE_FIELDS),
        'scoped_examples':{k:{'status':v['status'],
            'references':v['references'] if type(v['references']) is int else len(v['references'])}
            for k,v in samples.items()},
        'future_actual_requirements':list(valid['required_for_actual']),
        'boundary':{'public_or_actual_accepted':False,'real_schema_origin_or_currentness_established':False,
                    'caller_recomputed_pin_documents_accepted':False,'real_keys_or_transports_used':False,
                    'author_and_independent_freezes_unchanged':True,'external_or_native_mutation':False},
    }
    print(json.dumps(receipt,ensure_ascii=True,sort_keys=True,indent=2,allow_nan=False))


if __name__=='__main__':
    main()
