#!/usr/bin/env python3
"""Independent detached review. No author driver imported, no real producer or keys observed."""
import ast
from collections import Counter
from copy import deepcopy
from dataclasses import asdict
from hashlib import sha256
import importlib.util
from itertools import combinations
import json
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
SHARED = HERE.parent
AUTHOR = SHARED / 'orom-lr127-j2-consumer-boundary'
AUTHOR_SUMS = '4a227052221602c2deeb491af08ddf4dd629abd72166a3933727fcca730ef398'
AUTHOR_MAN = '07d5ec4a5d1fe962847f26940ca4d41c48cbc834fe4e23c6be86bbc188c5abb0'
AUTHOR_SRC = '706e0a11cf554888ceba42518f7e73e4452bea478558063efba3a4380dba794f'
AUTHOR_REP = 'fd183537a77a37908ec092886d42198edc1d3a30645d5f020d562d543439f596'
ID_SRC = 'f1bd6b1f6d1a54cf1139a37d2aa6ae955a8408953ed9f0240e5396f179c35a99'
KEY_SRC = 'bc0c97affb270dde44e9a782ac3ed693c34c341991a016d4ee992abdb0f8e483'
HIRE_SRC = 'eb57daef37e61fbc4fc59cb5e3576daaa67df20d69a750cb959530b1d5205bdf'
LR117 = '842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44'
ID_MAN = '5b03c0fec6e983788cbb361c56179264a804a0b02b5e780628cf303d7208bafe'
KEY_MAN = 'bccefa2f073e5ce0452d4e50d7f304b5ed3fbb781942e56bb32f5441d3b5dfbf'
HIRE_MAN = 'c43d384e6597f779ec578e891f51dd8bbdacb42c9016b62688381df85298e615'
ID_PEER = '0d146d45d8418d06f5c5ba87c2af4ea17638d614a81c24c94a63072b74921350'
KEY_PEER = '66c8bb74e2071fc189164d420701b3b7327ff4c4d0342690c20453db30579d7e'
HIRE_PEER = 'a7572124467d991fd3e0fffc7a2ba875a394b88d9dd2414d8fffea1f687fef14'
BASE = 'd9e3aacacd983a6501a13bc269be78f6335285943bb247880c634722321221ff'
PIN_DOC = '50e1192fb5fdaea827a98cdd94c0dfd3c71c75536d75726c8c93540591668cea'
CAT = '98632bfae9d98a17652be022840f46fae5aead1c91402185c1237ad495b0e546'
HIRE = '76860d9f2a55e243e2163b3c002e452a585fc2a5baf3d8621682eb65f302ae80'
AUTHOR_AT = '757eb5434166654449dc61034b00a911a39a969e'
INFO = 'detached_fixture_reference_only'
YES_KEY = 'independent_personal_owner_key_fixture_match'
YES_HIRE = 'independent_dedicated_hire_schedule_fixture_match'
NEG = 'fictional_explicit_negative'
POS = 'fictional_explicit_positive'
U = 'unknown'
EFFECTS = frozenset((
    'live_manifest_admission', 'may_access_unlock_start_or_drive',
    'may_change_owner_key_or_custody', 'may_use_hardware_or_seat',
    'may_dispatch_or_assign_service', 'may_run_vehicle_or_persist', 'may_publish_or_charge',
))
ROW_FIELDS = frozenset((
    'stable_vehicle_reference', 'intended_consumer_kind', 'owner_key_reference_state',
    'eligibility_reference_state', 'hire_assignment_reference_state',
))
NO_VALUE = object()
counts = Counter()
statuses = Counter()
witnesses = {}


def check(condition,label):
    if not condition:
        raise RuntimeError(label)


def hexdigest(b):
    return sha256(b).hexdigest()


def file(p, h):
    check(p.is_file() and p.resolve()==p and p.stat().st_size<1_000_000,
          'noncanonical fixture path')
    b=p.read_bytes()
    check(hexdigest(b)==h, 'immutable preimage mismatch')
    return b


def doc(p,h):
    return json.loads(file(p,h))


def enc(o):
    return (json.dumps(o,sort_keys=True,ensure_ascii=True,separators=(',',':'),
                       allow_nan=False)+'\n').encode('ascii')


def closure(root,digest):
    z=doc(root/'freeze-manifest.json',digest)
    for f,x in z['files'].items():
        check(type(f) is str and re.fullmatch(r'[A-Za-z0-9_.-]+',f) is not None
              and not f.startswith('.'),'bounded manifest file name')
        check(len(file(root/f,x['sha256']))==x['bytes'],'immutable file size')
    return z


def exact_author():
    z=closure(AUTHOR,AUTHOR_MAN)
    raw=file(AUTHOR/'SHA256SUMS',AUTHOR_SUMS)
    pairs=[row.split('  ') for row in raw.decode('ascii').splitlines()]
    check(len(pairs)==len(z['files'])+1 and len({f for _,f in pairs})==len(pairs),
          'author SHA list uniqueness')
    check(dict((f,h) for h,f in pairs)==
          {**{f:v['sha256'] for f,v in z['files'].items()},'freeze-manifest.json':AUTHOR_MAN},
          'unlisted manifest file or inconsistent author hash')
    ans=doc(AUTHOR/'source-replay.json',AUTHOR_REP)
    check(z['owner_J3_request']==AUTHOR_AT and z['actual_J3_implementation_or_authority'] is False
          and ans['tests']['total_cases']==125 and z['held_blank']==119 and z['detached_info_only']==6,
          'author scope/count mismatch')
    return z


def local_inputs():
    i,k,h=[SHARED/name for name in (
        'orom-lr125-fictional-vehicle-identity',
        'orom-lr125-fictional-vehicle-key-custody',
        'orom-lr126-fictional-hire-transit',
    )]
    vi,vk,vh=[closure(r,d) for r,d in ((i,ID_MAN),(k,KEY_MAN),(h,HIRE_MAN))]
    ir=doc(SHARED/'orom-lr125-fictional-vehicle-identity-root-peer'/'peer-replay.json',ID_PEER)
    kr=doc(SHARED/'orom-lr125-fictional-key-root-peer'/'peer-replay.json',KEY_PEER)
    hr=doc(SHARED/'orom-lr126-hire-root-peer'/'independent-route-result.json',HIRE_PEER)
    check(ir['identity_manifest']==ID_MAN and ir['actual_authority'] is False
          and ir['matched_only_synthetic_owner_vehicle_id_pairs']==3,
          'identity peer is not pinned synthetic three-pair review')
    check(kr['author_manifest']==KEY_MAN and kr['actual_vehicle_control'] is False
          and kr['live_cas_or_Orom_save'] is False,
          'custody peer does not license action')
    check(vh['real_service_assignments_active_or_authorized']==0
          and hr['schema']=='orom.lr126.peer.route-matrix/1'
          and 'no trusted sensor/adapter, actual operator' in hr['scope'],
          'hire peer/body asserts fictional timetable only')
    check(vi['files']['vehicle_identity.py']['sha256']==ID_SRC and
          vk['files']['key_custody.py']['sha256']==KEY_SRC and
          vh['files']['hire_transit.py']['sha256']==HIRE_SRC,
          'independent predecessor module pin mismatch')
    return (
        file(SHARED/'orom-lr117-public-j2'/'author'/'driving_contract.py',LR117),
        file(i/'vehicle_identity.py',ID_SRC),file(i/'fictional_catalog.json',CAT),
        file(k/'key_custody.py',KEY_SRC),file(h/'hire_transit.py',HIRE_SRC),
        file(h/'fictional_service_fixture.json',HIRE),
        file(AUTHOR/'immutable_baseline.fixture.json',BASE),
    )


def oracle(src):
    _,_,raw_catalog,key_source,_,raw_hire,raw_base=src
    catalog,hire,baseline=(json.loads(b) for b in (raw_catalog,raw_hire,raw_base))
    tree=ast.parse(key_source)
    matches=[n.value for n in tree.body if type(n) is ast.Assign
             and any(type(t) is ast.Name and t.id=='FIXTURE_POLICY' for t in n.targets)]
    check(len(matches)==1 and isinstance(matches[0],ast.Call) and
          matches[0].func.id=='Policy','exact static fixture policy binding')
    reg_nodes=matches[0].args[3].elts
    registrations={}
    for n in reg_nodes:
        check(n.func.id=='Registration' and not n.keywords and len(n.args)==3,
              'exact pure registration model')
        vehicle,key,owner=(ast.literal_eval(r) for r in n.args)
        check(vehicle not in registrations,'independent duplicate registration')
        registrations[vehicle]=(owner,key)
    personal={v['id']:v for v in catalog['vehicles']}
    dedicated={v['id']:v for v in hire['vehicles']}
    subjects={u['id']:u['eligibility'] for u in catalog['actors']}
    lines={l['id']:l['mode'] for l in hire['lines']}
    duties={d['id']:(d['vehicle'],d['line'],d['actor'],lines[d['line']]) for d in hire['duties']}
    check(set(personal)==set(registrations) and len(personal)==3 and len(dedicated)==2
          and set(personal).isdisjoint(dedicated) and len(duties)==4,
          'independent fictional personal-hire disjointness')
    check(all(registrations[k][0]==v['owner'] for k,v in personal.items()),
          'independent frozen identity/custody agreement')
    reference={k:('personal',U,U,U) for k in personal} | {
        k:('dedicated_hire',U,U,U) for k in dedicated}
    bx={z['instance']:(z['vehicle'],z['kind'],z['incarnation']) for z in baseline['instances']}
    check(len(bx)==5 and {v for v,_,_ in bx.values()}==set(reference) and
          all(reference[v][0]==k and n==1 and re.fullmatch(r'lr127:j3demo:[0-9a-f]{24}', a)
              for a,(v,k,n) in bx.items()), 'immutable stable pair coverage')
    return reference,bx,registrations,subjects,duties


def standalone():
    spec=importlib.util.spec_from_file_location('lr127_peer_exact_candidate',AUTHOR/'consumer_negotiation.py')
    m=importlib.util.module_from_spec(spec)
    sys.modules[spec.name]=m
    spec.loader.exec_module(m)
    return m


def run():
    author=exact_author()
    src=local_inputs()
    unknown,baseline,registrations,subjects,duties=oracle(src)
    m=standalone()
    review=m.bind_local_reviews(*src)
    check(dict(review.base)==baseline and dict(review.owners_and_keys)==registrations and
          dict(review.hire_references)==duties,'detached read differs from independent value reconstruction')
    pp=doc(AUTHOR/'pins.fixture.json',PIN_DOC)
    pinned=m.FixturePins(**pp)
    a,b,c,d=[file(AUTHOR/name,pp[k]) for name,k in (
        ('producer_artifact.fixture.json','artifact_sha'),('manifest.fixture.json','manifest_sha'),
        ('compatibility.fixture.json','mapping_sha'),
        ('independent_j2_witness.fixture.json','witness_sha'),
    )]
    raw,lx,wx=(json.loads(x) for x in (b,c,d))
    check({z['instance']:(z['kind'],z['incarnation']) for z in raw['instances']}==
          {i:(k,n) for i,(_,k,n) in baseline.items()},'producer shape no independent stable ID derivation')
    check({z['instance']:(z['vehicle'],z['kind'],z['incarnation']) for z in lx['entries']}==baseline and
          len(lx['entries'])==len(baseline),'explicit separate mapping differs from frozen baseline')
    evidence=deepcopy(unknown)
    claimant={g['vehicle'] for g in wx['owners']}
    for row in wx['owners']:
        v,p,k=row['vehicle'],row['actor'],row['key']
        check(v in registrations and registrations[v]==(p,k),'oracle owner/key correspondence')
        evidence[v]=('personal',YES_KEY,U,U)
    for row in wx['eligibility']:
        v,p,s=row['vehicle'],row['actor'],row['state']
        check(v in claimant and registrations[v][0]==p and subjects[p] is s and type(s) is bool,
              'oracle explicit known eligibility only')
        evidence[v]=('personal',YES_KEY,POS if s else NEG,U)
    for row in wx['hire']:
        v,h,l,o,k=(row[f] for f in ('vehicle','duty','line','operator','mode'))
        check(duties[h]==(v,l,o,k) and v not in registrations,'oracle dedicated hire only')
        evidence[v]=('dedicated_hire',U,U,YES_HIRE)
    blocked_tokens=set(baseline)|set(subjects)|set(duties)
    blocked_tokens|={key for _,key in registrations.values()}
    blocked_tokens|={t for _,line,operator,_ in duties.values() for t in (line,operator)}
    blocked_tokens|={'fixture_other_label','oromworld2-stock-placeholder','producer-private-marker'}

    def test(family,expected=NO_VALUE,status=None,*,review_=review,p=pinned,
             aa=a,bb=b,cc=c,dd=d):
        ans=m.negotiate_fixture(review_,p,aa,bb,cc,dd)
        wire=asdict(ans)
        check(set(wire)==EFFECTS|{'status','rows','missing_for_real'} and
              all(wire[k] is False for k in EFFECTS),'non-inert effect or added effect field')
        check(type(ans.missing_for_real) is tuple and len(ans.missing_for_real)==6 and
              len(set(ans.missing_for_real))==6,'real preconditions not retained')
        check(type(ans.status) is str and (status is None or ans.status==status),
              'unexpected status family '+family+': '+ans.status)
        if expected is NO_VALUE:
            check(ans.status.startswith('hold_') and ans.rows==(),'a refused cut returned a partial model')
        else:
            actual={}
            for r in ans.rows:
                j=asdict(r)
                check(set(j)==ROW_FIELDS and all(type(v) is str for v in j.values()),'raw model data returned')
                key=r.stable_vehicle_reference
                check(key not in actual,'repeated output reference')
                actual[key]=(r.intended_consumer_kind,r.owner_key_reference_state,
                             r.eligibility_reference_state,r.hire_assignment_reference_state)
            check(ans.status==INFO and actual==expected and tuple(actual)==tuple(sorted(actual)),
                  'wrong tuple projection or unstable ordering')
        check(all(tok not in json.dumps(wire,ensure_ascii=True) for tok in blocked_tokens),
              'actual private fixture value escaped inert output')
        counts[family]+=1
        statuses[ans.status]+=1
        return {'status':ans.status,'rows':len(ans.rows),'effect_flags_false':7}

    def rebuilt(ma=None,mp=None,wi=None,aa=a,align=True):
        ma=deepcopy(raw if ma is None else ma)
        mp=deepcopy(lx if mp is None else mp)
        wi=deepcopy(wx if wi is None else wi)
        ma['artifact_sha']=hexdigest(aa)
        bm=enc(ma)
        mp['producer_manifest_sha']=hexdigest(bm)
        if align:
            mp.update({k:ma[k] for k in ('source','scope','epoch','revision')})
        cm=enc(mp)
        wi.update(producer_manifest_sha=hexdigest(bm),compatibility_sha=hexdigest(cm))
        if align:
            wi.update({k:ma[k] for k in ('source','scope','epoch','revision')})
        dw=enc(wi)
        return dict(p=m.FixturePins(hexdigest(bm),hexdigest(aa),hexdigest(cm),hexdigest(dw)),
                    aa=aa,bb=bm,cc=cm,dd=dw)

    witnesses['exact_pinned_toy']=test('exact_independent_oracle',evidence,INFO)
    witnesses['same_review_without_claims']=test('witness_gate',unknown,INFO,dd=None,
        p=m.FixturePins(pp['manifest_sha'],pp['artifact_sha'],pp['mapping_sha'],None))
    test('witness_gate',status='hold_witness_not_independently_predeclared',
         p=m.FixturePins(pp['manifest_sha'],pp['artifact_sha'],pp['mapping_sha'],None))
    test('witness_gate',status='hold_missing_or_mismatched_j2_witness',dd=None)
    test('witness_gate',status='hold_missing_or_mismatched_j2_witness',dd=d+b'\n')
    test('predeclared_type_gate',status='hold_no_independent_fixture_pins',p=pp)
    test('predeclared_type_gate',status='hold_no_reviewed_j2_boundary',review_=None)
    for k in range(len(src)):
        alt=list(src)
        alt[k]+=b'\n'
        try:
            m.bind_local_reviews(*alt)
        except ValueError:
            counts['exact_local_preimages']+=1
        else:
            raise RuntimeError('changed local review input bound itself')

    for schema in (
        'orom.lr127.fixture-only-opaque-producer/0','orom.lr127.fixture-only-opaque-producer/2',
        'orom.lr127.fixture-only-opaque-producer/01','orom.lr127.fixture-only-opaque-producer/1 ',
        'orom.fixture.invalid.actual-current-producer/1','oromworld2-stock-placeholder',
        1,None,{},[],
    ):
        test('foreign_schema_always_held',status='hold_unreviewed_actual_J3_schema',
             **rebuilt(ma={**raw,'schema':schema}))
    for field in ('actual_J3','current','previous_generation','asserted_live_validation',
                  'native_vehicle_instance','acceptance_token'):
        test('closed_current_or_authority_claims',status='hold_unknown_producer_fields',
             **rebuilt(ma={**raw,field:'producer-private-marker'}))
    for field,val in (('epoch',True),('epoch',2147483647),('revision',0),('revision','7'),
                      ('source','fixture_other_label'),('scope','oromworld2-stock-placeholder')):
        test('strict_producer_typed_source_axes',status='hold_wrong_producer_envelope',
             **rebuilt(ma={**raw,field:val}))
    for malformed in (
        b'{"schema":1,"schema":2}',b'{"x":Infinity}',b'{"x":2.0}',b'\xff',b'{',
        b'['*11+b']'*11, b' '*32769,
    ):
        test('malformed_producer_rehashed',status='hold_unknown_or_malformed_producer',bb=malformed,
             p=m.FixturePins(hexdigest(malformed),pp['artifact_sha'],pp['mapping_sha'],pp['witness_sha']))

    for i,e in enumerate(raw['instances']):
        new=deepcopy(raw)
        new['instances'].insert(i,deepcopy(e))
        test('explicit_duplicate_blank',status='hold_invalid_or_duplicate_opaque_instance',**rebuilt(ma=new))
        mp=deepcopy(lx)
        mp['entries'].insert(i,deepcopy(lx['entries'][i]))
        test('explicit_duplicate_blank',status='hold_mapping_duplicate_or_not_one_to_one',**rebuilt(mp=mp))
        for wrong in (2,2147483646):
            ma,mp=deepcopy(raw),deepcopy(lx)
            ma['instances'][i]['incarnation']=mp['entries'][i]['incarnation']=wrong
            test('rehash_cannot_move_incarnation',status='hold_unknown_or_remapped_immutable_identity',
                 **rebuilt(ma=ma,mp=mp))
        for bad in ('fixture_other_label','OROMWORLD2-stock-placeholder',e['instance'].upper()):
            ma,mp=deepcopy(raw),deepcopy(lx)
            ma['instances'][i]['instance']=mp['entries'][i]['instance']=bad
            test('canonical_token_namespace',status='hold_invalid_or_duplicate_opaque_instance',
                 **rebuilt(ma=ma,mp=mp))
        ma,mp=deepcopy(raw),deepcopy(lx)
        ma['instances'].pop(i)
        mp['entries'].pop(i)
        test('fixed_entire_set_not_a_partial_census',status='hold_mapping_or_manifest_incomplete',
             **rebuilt(ma=ma,mp=mp))
    for i,j in combinations(range(5),2):
        mp=deepcopy(lx)
        mp['entries'][i]['vehicle'],mp['entries'][j]['vehicle']=mp['entries'][j]['vehicle'],mp['entries'][i]['vehicle']
        test('all_rehashed_identity_permutations',status='hold_unknown_or_remapped_immutable_identity',**rebuilt(mp=mp))
    for at in ('manifest','compatibility','witness'):
        ma,mp,wi=deepcopy(raw),deepcopy(lx),deepcopy(wx)
        current={'manifest':ma['instances'][0],'compatibility':mp['entries'][0],
                 'witness':wi['owners'][0]}[at]
        current['observed_plate_or_model']=True
        why={'manifest':'hold_unknown_producer_instance_fields','compatibility':'hold_unknown_mapping_edge_fields',
             'witness':'hold_invalid_owner_witness_fields'}[at]
        test('no_appearance_as_approval',status=why,**rebuilt(ma=ma,mp=mp,wi=wi))

    for k,v in registrations.items():
        for foreign,kpair in registrations.items():
            if k==foreign:
                continue
            wi=deepcopy(wx)
            x=next((x for x in wi['owners'] if x['vehicle']==k),None)
            substituted={'vehicle':k,'actor':kpair[0],'key':kpair[1]}
            if x is not None:
                x.update(substituted)
            else:
                wi['owners'].append(substituted)
            test('separate_concordance_bound_to_same_vehicle',
                 status='hold_wrong_owner_key_vehicle_binding',**rebuilt(wi=wi))
    for k,(kind,_,_,_) in unknown.items():
        if kind=='personal':
            wi=deepcopy(wx)
            wi['hire'][0]['vehicle']=k
            test('personal_never_hire',status='hold_wrong_or_foreign_dedicated_hire_assignment',**rebuilt(wi=wi))
        else:
            wi=deepcopy(wx)
            wi['owners'][0]['vehicle']=k
            test('hire_never_personal',status='hold_wrong_owner_key_vehicle_binding',**rebuilt(wi=wi))
    for kind in ('owners','eligibility','hire'):
        wi=deepcopy(wx)
        wi[kind].append(deepcopy(wi[kind][0]))
        test('late_duplicate_claim_vetoes_earlier_rows',**rebuilt(wi=wi))
    for field in ('identity','custody','eligibility','hire'):
        wi=deepcopy(wx)
        wi['sources'][field]='1'*64
        test('separate_pinned_source_anchors',status='hold_wrong_j2_source_links',**rebuilt(wi=wi))
    for field, wrong in (('epoch',20),('revision',8),('epoch',True),('revision','7')):
        for name in ('compatibility','witness'):
            mp,wi=deepcopy(lx),deepcopy(wx)
            (mp if name=='compatibility' else wi)[field]=wrong
            test('matching_typed_snapshot_bookends',status=(
                'hold_wrong_mapping_cut' if name=='compatibility' else 'hold_j2_witness_other_cut'),
                **rebuilt(mp=mp,wi=wi,align=False))
    for edge in ('producer_manifest_sha','compatibility_sha'):
        wi={**wx,edge:'2'*64}
        dd=enc(wi)
        test('matching_typed_snapshot_bookends',status='hold_j2_witness_other_cut',
             p=m.FixturePins(pp['manifest_sha'],pp['artifact_sha'],pp['mapping_sha'],hexdigest(dd)),dd=dd)
    for v,(owner,key) in registrations.items():
        if subjects[owner] is not None:
            continue
        for state in (True,False,0,None):
            wi=deepcopy(wx)
            check(any(row['vehicle']==v for row in wi['owners']),'missing exact unknown case')
            wi['eligibility'].append({'vehicle':v,'actor':owner,'state':state})
            test('unknown_eligibility_not_boolean',
                 status='hold_wrong_or_unknown_explicit_eligibility_binding',**rebuilt(wi=wi))

    # Digest equality is governed by fixture predeclaration in the caller, not host identity.
    # Keep these receipts explicitly synthetic and report neither a current nor a real manifest.
    newraw={**raw,'epoch':20,'revision':8}
    changed=rebuilt(ma=newraw,aa=b'Alternate detached fixture bytes; not a build.')
    witnesses['original_pin_rejects_fully_rehashed_synthetic_cut']=test(
        'fixed_vs_redeclared_pins',status='hold_producer_manifest_pin_mismatch',
        **{**changed,'p':pinned})
    witnesses['new_pins_agree_to_same_inert_references_not_currentness']=test(
        'fixed_vs_redeclared_pins',evidence,INFO,**changed)
    aligned_with_old_witness=changed.copy()
    p=aligned_with_old_witness['p']
    aligned_with_old_witness.update(dd=d,p=m.FixturePins(p.manifest_sha,p.artifact_sha,p.mapping_sha,
                                                        hexdigest(d)))
    test('fixed_vs_redeclared_pins',status='hold_j2_witness_other_cut',**aligned_with_old_witness)
    # The same detached precursor records do not report owner/key absent passed witness.
    # With a new caller-issued toy digest, matching known shape alone isn't an independent attestation.
    wi=deepcopy(wx)
    vehicle,(owner,key)=next((v,pair) for v,pair in registrations.items() if v not in claimant)
    wi['owners'].append({'vehicle':vehicle,'actor':owner,'key':key})
    new_only=rebuilt(wi=wi)
    witnesses['old_independent_witness_digest_rejects_new_claim']=test(
        'fixed_vs_redeclared_pins',status='hold_missing_or_mismatched_j2_witness',
        dd=new_only['dd'])
    witnesses['new_toy_witness_requires_externally_reviewed_pin_origin']=test(
        'fixed_vs_redeclared_pins',{**evidence,vehicle:('personal',YES_KEY,U,U)},INFO,**new_only)

    check(exact_author()==author,'author changed during review')
    check(local_inputs()==src,'predecessor changed during review')
    return {
        'schema':'orom.lr127.j2-consumer-boundary-independent-school-peer/1',
        'source_only_result':'PASS_INERT_SYNTHETIC_CONSUMER__CALLER_PIN_ORIGIN_AND_ALL_ACTUAL_USE_HELD',
        'author':{'owner_lr127':AUTHOR_AT,'manifest':AUTHOR_MAN,'code':AUTHOR_SRC,'replay':AUTHOR_REP,
                  'sha256sums':AUTHOR_SUMS,'replay_cases_per_mode':125,
                  'fixture_information_only':6,'blank_holds':119},
        'predecessors':{'identity_manifest':ID_MAN,'identity_independent':ID_PEER,
                        'custody_manifest':KEY_MAN,'custody_independent':KEY_PEER,
                        'hire_manifest':HIRE_MAN,'hire_independent':HIRE_PEER,'LR117_code':LR117},
        'independent_oracle':{'stable_synthetic_pairs':len(unknown),'personal':len(registrations),
                              'dedicated_hire':2,'source_duty_references':len(duties),
                              'same_exact_independent_owner_key_matches':len(claimant),
                              'eligible_state_negative_exact':1,
                              'eligible_state_positive_exact':0,
                              'dedicated_hire_witness_matches':1,
                              'raw_actor_key_opaque_instance_duty_line_or_operator_projected':False},
        'case_counts_per_mode':dict(counts),'independent_cases_per_mode':sum(counts.values()),
        'decision_counts':dict(statuses),'witnesses':witnesses,
        'scope':{'fixture_pins_are_a_harness_precondition_not_credential':True,
                 'embedded_artifact_digest_is_exact_not_currentness_or_host_attestation':True,
                 'redeclared_synthetic_cut_is_information_only_not_live':True,
                 'actual_J3_schema_or_adapter_inferred':False,
                 'real_fleet_or_21_concurrent_instances_inspected_or_verified':False,
                 'access_key_service_payment_native_or_public_effect':False},
    }


if __name__=='__main__':
    check(sys.flags.isolated and sys.dont_write_bytecode,'use isolated normal/optimized mode')
    print(json.dumps(run(),sort_keys=True,indent=2,ensure_ascii=True,allow_nan=False))
