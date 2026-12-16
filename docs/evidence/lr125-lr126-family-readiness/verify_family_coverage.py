#!/usr/bin/env python3
"""Count exact reviewed OROM family coverage; print data/checklist, never run Godot."""
from argparse import ArgumentParser
from collections import Counter
from copy import deepcopy
from hashlib import sha1,sha256
import json
from pathlib import Path
import sys

HERE=Path(__file__).resolve().parent
STOCK='b4b69a392ca76e466fcdce5cdce02d6bed38a5a1'
TREE='c22088d6472efbd1a9651ac522fd330dc6aa524b'
ROSTER='a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e'
ROSTER_BLOB='7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0'
PINS={
 'roster':('orom-lr106-civic-peer/work/roster.v1.json','5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298'),
 'graph_manifest':('orom-lr125-household-graph/freeze-manifest.json','c46fc23ba86bc4f76c48d50d93c81a47cf2d270f26ae20cf7dcc4db082505b0a'),
 'graph_replay':('orom-lr125-household-graph/source-replay.json','ed0aa9b4f3bf41b32b7fd0fe66faf852cc4799279866f7332559dcaeb65a8b1c'),
 'graph_peer':('orom-lr125-household-graph-peer/independent-household-result.json','74c1d398d13b92af0e67b2a1bbb0d1845f6ae3d402248491b52984964df584f8'),
 'routine_manifest':('orom-lr125-family-routine-v1.1/freeze-manifest.json','866c565c59e7ebeb1370b055bfa221738db4e97012ee5c82504e6301e750b260'),
 'routine_catalog':('orom-lr125-family-routine-v1.1/exact-family-catalog.json','3901ef339f179e914e72f6f81d42609e56a20b1852578959a74a9f9595b91d00'),
 'routine_replay':('orom-lr125-family-routine-v1.1/source-replay.json','41c095e2f7b213622772d57aee366f763dcb3699e5bee5c02c3418b52eed80e4'),
 'routine_boundary':('orom-lr125-family-routine-v1.1/receipt-boundary-replay.json','a5115d2141097c7fd722a51367709c763018b100fdf9db953d0e43c88a215300'),
 'routine_peer':('orom-lr125-family-routine-v1.1-continue-peer/independent-replay.json','384383833aa6564a98955228ded2555c72535faaccda873efa6403ab04db70cb'),
 'livelihood_manifest':('orom-lr126-livelihood-evidence/freeze-manifest.json','4c44be45ce911ce99f39a49a0b4a9d3ef5259360612f6bcfece513a6d5441499'),
 'livelihood_catalog':('orom-lr126-livelihood-evidence/exact-livelihood-catalog.json','a21ec8ae5962169c0a816fd05450eaedfe75b0b56649c503f7d0fc808890e19b'),
 'livelihood_replay':('orom-lr126-livelihood-evidence/source-replay.json','aa7b22a68d10f188e91c9c8aa13d41645e007b94cd984926781f7344853239b7'),
 'livelihood_peer':('orom-lr126-livelihood-evidence-continue-peer/independent-replay.json','b610ca98c6ae39ce2734a4fc91947dd12e1b40a8122c87318aa2305518cbbece'),
 'civic_manifest':('orom-lr126-civic-day-evidence/freeze-manifest.json','c5f810e2e44542ec597b84c11aba05ed1d40f08b66fd8bd80358e7e25cd45f90'),
 'civic_replay':('orom-lr126-civic-day-evidence/source-replay.json','a6c1fd381889dbeba6bb57314011d6fdba32e8920c2a1ec088c5ba707338a088'),
 'civic_peer':('orom-lr126-civic-day-root-peer/independent-civic-result.json','f827081118d75c3c6624f47a28f29c33a4f3ad06ead8dd593d6b25dfafde4566'),
 'presence':('orom-lr118-household-presence-public-j2/author/source-replay.json','ed0cb059e62107b0c1f22ef57dce80201fb7b41938a384c087e016e8e69336a5'),
 'presence_peer':('orom-lr118-household-presence-public-j2/peer/replay-IB.json','07e8530419c95b0ccff446886677f076465e5df04164f1634b2949a4fc94f30a'),
 'garden_peer':('orom-lr118-home-garden-public-j2/peer/independent-garden-result.json','527a3b2e98059a6258a77f19f0294bad2def8214b0c9531d30c7ba1aabf94f13'),
 'vehicle_seam_peer':('orom-lr125-six-producer-compatibility-v1.1-school-peer/independent-result.json','b4c7c778a1aef73c3c2eab4eed83f0e69226495c6accf9ff03ae3611d33c8b42'),
}
SITES={'sarband':'Сарбанд','bogiston':'Боғистон','chashmasor':'Чашмасор'}
CIVIC={'lr106_debland_school':'Мактаби Дебланд','lr106_chikal_suman_east_candidate':'Дармонгоҳи алтернативии Суман',
       'lr106_yoqand_public_help_candidate':'Нуқтаи роҳнамоии Ёҳғанд'}
ROLES={'baker':'нонпаз','shopkeeper':'фурӯшанда','mechanic':'усто','tea_host':'мизбони чойхона',
       'garden':'боғчаи ихтиёрии худӣ','household':'боғчаи ихтиёрии худӣ'}
FUTURE=(
  ('N1_identity_on_screen','Only when separately authorized, record actual visible NPC model and exact stable ID at each of the nine anchors. Do not treat a name/roster or scene entry as a visible NPC. Record duplicates and missing IDs instead of silently spawning replacements.'),
  ('N2_same_resident_own_home','Observe the same ID leaving an allowed state and returning to its own exact house in a later cut; audit distinct occupancy/slots and no simultaneous home and work or two rooms. No teleport or wrong-house success.'),
  ('N3_weather_rest_before_work','On matched current samples compare fair versus worsening weather, sufficient versus inadequate rest and safe versus unsafe conditions. A house meeting needs both people already there and available. Observe no work/meeting when held; stop if source changes.'),
  ('N4_actual_work_separate_authority','For any separately authorized live work, demonstrate the exact actor, own permitted post, individual shift (not opening hours), current arrival, applicable supply, qualification and work permission. Workshop and tea roles, and role/location versus repairs, remain separate. No claim for the other six homes or civic/transit jobs.'),
  ('N5_route_and_garden_veto','Record an authorized route and return on an actual loaded scene, including blocked/unsafe reroute or safe hold. An optional own-garden positive never overrides approaching weather, unknown footing or an existing route. Do not create a new farm or orchard.'),
  ('N6_no_cross_house_or_keys','Verify unrelated or foreign-house actor cannot gain a private room, bed or household role from kinship/presence. In separately scoped vehicle work require an independently authorized exact actor/current key/custody/vehicle, never a similar car, household label or registry pair.'),
  ('N7_unplaced_and_paper_stay_unknown','Neither p023 nor a roster-only child/elder gains placement, duty, school attendance or a physical bed/body from this test. Verify no derived saves or state writes in a read-only observation run.'),
  ('N8_civic_proposals_not_workplaces','Do not treat school, alternate clinic or public-help hours as a staffed service or family job. Any later activation requires its own assignment, access, authority and independent evidence.'),
)


class EvidenceMismatch(ValueError):
    pass


def requires(q,why):
    if not q:
        raise EvidenceMismatch(why)


def read(shared):
    out={}
    for name,(rel,digest) in PINS.items():
        f=shared/rel
        requires(f.is_file() and f.resolve()==f and 0<f.stat().st_size<=300_000,'not an exact staged source: '+name)
        b=f.read_bytes()
        requires(sha256(b).hexdigest()==digest,'pinned source differs: '+name)
        if name=='roster':
            requires(len(b)==43112 and sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==ROSTER_BLOB,
                     'expected roster Git object differs')
        out[name]=json.loads(b)
    return out


def pinned(name):
    return PINS[name][1]


def verify_prior(d):
    g,ga,gp=(d[n] for n in ('graph_manifest','graph_replay','graph_peer'))
    requires(g['stock']==gp['stock']==STOCK and g['stock_tree']==gp['tree']==TREE and g['roster']==gp['roster']==ROSTER,
             'graph review basis differs')
    requires(g['files']['source-replay.json']['sha256']==pinned('graph_replay') and
          gp['pins']['author_manifest']==pinned('graph_manifest') and
          gp['pins']['author_replay']==pinned('graph_replay') and
          gp['native_world_save_device_APK_stock_or_cost_changed'] is False and
          ga['live_permissions_or_devices_verified'] is False,'exact graph review linkage')
    a,b,r=(d[n] for n in ('routine_manifest','routine_boundary','routine_peer'))
    for key,name in (('exact-family-catalog.json','routine_catalog'),('source-replay.json','routine_replay'),
                     ('receipt-boundary-replay.json','routine_boundary')):
        requires(a['files'][key]['sha256']==pinned(name),'exact routine freeze member: '+name)
    requires(r['exact_v1_1_author']==pinned('routine_manifest') and
          r['exact_v1_1_author_receipt']==pinned('routine_boundary') and
          r['no_world_or_resource_or_payment_authorized'] is True and
          b['actual_live_effects'] is False and b['total']==617 and r['total']==10582,'exact corrected routine peer')
    l,lr,pr=(d[n] for n in ('livelihood_manifest','livelihood_replay','livelihood_peer'))
    requires(l['files']['exact-livelihood-catalog.json']['sha256']==pinned('livelihood_catalog') and
          pr['exact_author_manifest']==pinned('livelihood_manifest') and
          pr['exact_author_receipt']==pinned('livelihood_replay') and
          lr['catalog_sha256']==pinned('livelihood_catalog') and pr['paid_or_work_or_routing_authority'] is False,
          'exact narrow livelihood review')
    require_boundary=pr['evidence']
    requires(len(require_boundary['prior_garden_not_substitutable_by_new_positive_anchor']['sample_differences'])==8 and
          len(require_boundary['venue_vs_personal_routine']['exact_predecessor_examples'])==6,
          'garden and work-shift requirements not carried')
    c,cr,cp=d['civic_manifest'],d['civic_replay'],d['civic_peer']
    requires(c['files']['source-replay.json']['sha256']==pinned('civic_replay') and
          cr['actual_appointments_attendance_assignments_relief_referral_treatment_or_contact']==0 and
          sum(cp['checks'].values())==15648 and cp['checks']['boundary_all_effects_false_even_all_fixture_claims']==3888,
          'civic forecast not evidence of work')
    pp=d['presence']
    require_p=d['presence_peer']
    requires(pp['all_effects_false'] is True and pp['no_actual_school_or_employment_or_occupancy_verified'] is True
          and pp['source_scope']['stock_homes']==9 and pp['source_scope']['stock_residents']==18 and
          require_p['duty_cases']==144 and require_p['duplicate_or_stale_occupancy_order_cases_held']==288 and
          require_p['native'] is False,'separate presence never current occupancy')
    requires('ACTOR_MOVEMENT_WORK_PROPERTY_LIVESTOCK_NATIVE_HOLD' in d['garden_peer']['status'] and
          d['vehicle_seam_peer']['source_issued_current_observations']==0 and
          d['vehicle_seam_peer']['limits']['effectful_L5_or_L6_decisions']==0,'garden/keys source scope drift')


def join(d):
    verify_prior(d)
    roster=d['roster']['households']
    rh={x['id']:x for x in roster}
    people={m['id']:m for h in roster for m in h['members']}
    ages=Counter(m['life_stage'] for m in people.values())
    edges=Counter(edge[0] for h in roster for edge in h['family_edges'])
    graph=d['graph_replay']['canonical_summary']
    peer=d['graph_peer']['canonical_source_rebuild']
    requires(len(roster)==len(rh)==graph['roster_households']==peer['households']==40 and
          sum(len(h['members']) for h in roster)==len(people)==graph['roster_people']==peer['people']==159 and
          ages=={'child':45,'adolescent':30,'adult':71,'elder':13} and
          edges==graph['authored_roles']==peer['authored_edge_kind'] and sum(edges.values())==185 and
          graph['directed_projected_identifications']==peer['derived_directed_notes_count']==134,'roster/graph counts differ')
    f=d['routine_catalog']
    stats=d['routine_replay']['hypothetical_multi_day_household_trials']
    holds=d['routine_replay']['source_provenance']
    ls=d['livelihood_catalog']
    requires((f['base'],f['tree'],f['roster'],f['roster_blob'])==(STOCK,TREE,ROSTER,ROSTER_BLOB) and
          (ls['stock'],ls['stock_tree'],ls['roster_revision'],ls['roster_blob'])==(STOCK,TREE,ROSTER,ROSTER_BLOB),
          'catalogues not same exact basis')
    requires(f['global_roster_people']==len(ls['people'])==159 and f['global_roster_households']==40 and
          stats['days_each']==14 and stats['per_home_fixture_slices']==98 and
          stats['houses']==len(f['households'])==graph['public_stock_homes']==peer['stock_homes']==9 and
          stats['total']==stats['houses']*stats['per_home_fixture_slices']==882 and
          set(stats['per_household'])=={k['household'] for k in f['households']},'nine-home routine matrix differs')
    q=d['routine_replay']
    requires(q['world_runtime_device_game_save_J3_J4_APK_CI_or_release'] is False and
          q['actual_real_people_or_work_school_attendance_stock_crop_livestock_medical_activity'] is False and
          holds['actual_extra_roles']==0 and ls['effective_live_assignments_or_permissions']==0 and
          ls['source_grounded_stock_adults']==18,'accepted fixture effects must be none')

    rows=[]
    seen_actors,seen_homes,seen_beds,seen_paper=set(),set(),set(),set()
    paper_count=Counter()
    expected_posts=ls['stock_work_posts']
    garden_refs=ls['household_activity_refs']
    all_virtual=Counter()
    all_roles=Counter()
    for fam in f['households']:
        hh,home,site=fam['household'],fam['home'],fam['site']
        source=rh[hh]
        trial=stats['per_household'][hh]
        members={k['id']:k for k in source['members']}
        adults=fam['adults']
        ad={a['id'] for a in adults}
        requires(home not in seen_homes and site in SITES and site==source['site_id'] and
              source['home_binding']=={'state':'existing_home','home_id':home} and
              len(adults)==len(ad)==2 and not ad&seen_actors and trial['no_effects'] is True and
              set(trial['selected_only_stock_adults'])==ad,'grounded home repeated or wrong proof actor')
        seen_homes.add(home)
        seen_actors.update(ad)
        pair={frozenset((a,b)) for relation,a,b in source['family_edges'] if relation=='partner'}
        requires(frozenset(ad) in pair and all(a['partner'] in ad-{a['id']} for a in adults),'pair not an authored household edge')
        labels=[]
        role_refs=[]
        for a in adults:
            i=a['id']
            person=members[i]
            lp=ls['people'][i]
            require_legacy=person['legacy_profile']
            requires(person['life_stage']=='adult' and a['home']==require_legacy['home']==home and
                  a['household']==require_legacy['family']==hh and a['site']==site and
                  type(a['slot']) is int and a['slot'] in (1,2) and a['bed']==home+'_bed_'+str(a['slot']) and
                  a['bed'] not in seen_beds and lp['basis']=='stock_adult' and lp['home']==home and
                  lp['stock_role']==a['stock_job'] and lp['label']==person['day_role'],'no inferred actor, duplicated bed or livelihood')
            seen_beds.add(a['bed'])
            name=person['name']
            requires(type(name) is str and '\n' not in name and '\t' not in name,'fixture display name delimiters')
            labels.append({'id':i,'label':name})
            post=expected_posts.get(i)
            garden=garden_refs.get(i)
            requires(not (post is not None and garden is not None),'mixed post and garden')
            if post is not None:
                requires(post['source_role']==a['stock_job'] and post['strict_own_home'] is None and
                      post['source_role'] in {'baker','shopkeeper','mechanic','tea_host'} and
                      post['occupation']==lp['label'],'only exact existing four individual work post references')
                role_refs.append({'actor_id':i,'actor':name,'kind':'existing_work_post_reference_only',
                    'role':post['source_role'],'display_role':ROLES[post['source_role']],
                    'post':post['post'],'venue':post['venue']})
                all_roles['existing_work_post_reference_only']+=1
            if garden is not None:
                requires(garden['strict_own_home']==garden['venue']==home=='bog_home_02' and
                      garden['source_role']==a['stock_job'] and garden['occupation']==lp['label'],'only exact own garden')
                role_refs.append({'actor_id':i,'actor':name,'kind':'optional_own_garden_reference_only',
                     'role':garden['source_role'],'display_role':ROLES[garden['source_role']],
                     'post':garden['post'],'venue':garden['venue']})
                all_roles['optional_own_garden_reference_only']+=1
        own_paper=Counter()
        paper_ids=set()
        for kid in fam['paper_dependents']:
            i=kid['id']
            person=members[i]
            requires(i not in seen_actors and i not in seen_paper and kid['stock_bed'] is kid['stock_body'] is None and
                  'legacy_profile' not in person and kid['age']==person['age_years'],'no paper dependent promoted')
            got=kid['paper_role']
            req=('paper_child' if person['life_stage'] in ('child','adolescent') else
                 'paper_elder' if person['life_stage']=='elder' else None)
            requires(got==req and req is not None,'adult or different roster life stage admitted as paper')
            if req=='paper_child':
                bound={a for t,a,b in source['family_edges'] if t in ('parent_of','guardian_of') and b==i and a in ad}
            else:
                bound={b for t,a,b in source['family_edges'] if t=='parent_of' and a==i and b in ad}
            requires(bool(bound) and sorted(bound)==kid['exact_household_family_edges_to_allowed_adults'],
                  'dependent relationship not same-home original direct source')
            paper_ids.add(i)
            seen_paper.add(i)
            own_paper[req]+=1
        requires(set(members)==ad|paper_ids,'roster/grounded member count mismatch')
        virtual=trial['confirmed_virtual_counts']
        requires(all(virtual[k]>0 for k in ('cook','clean','meal','rest')) and
              (virtual.get('paper_child_check_in',0)>0)==bool(own_paper['paper_child']) and
              (virtual.get('paper_elder_help',0)>0)==bool(own_paper['paper_elder']),
              'portable sibling/care trials not aligned to author roster scope')
        paper_count.update(own_paper)
        all_virtual.update(virtual)
        rows.append({'household':hh,'source_house':home,'site':site,'site_label':SITES[site],'adults':labels,
             'paper_only':{'children_and_adolescents':own_paper['paper_child'],'elders':own_paper['paper_elder']},
             'authored_kinship_edges':dict(Counter(e[0] for e in source['family_edges'])),
             'simulated_days':stats['days_each'],'simulated_slices':stats['per_home_fixture_slices'],
             'inert_routine_examples':sorted(virtual),'livelihood_references':role_refs,
             'classification':role_refs[0]['kind'] if role_refs else 'no_accepted_specific_livelihood_reference',
             'actual_visibility_occupancy_work_or_return_verified':False})
    requires(len(seen_actors)==len(seen_beds)==graph['public_stock_residents']==peer['stock_profiles']==18 and
          seen_actors=={i for i,p in ls['people'].items() if p['basis']=='stock_adult'} and
          len(seen_homes)==9 and paper_count=={'paper_child':16,'paper_elder':3} and
          (holds['paper_children'],holds['paper_elders'])==(16,3) and all_virtual==stats['virtual_actions'],
          'model scope drift, bed duplicates or wrong virtual totals')
    requires(set(expected_posts).isdisjoint(garden_refs) and
          set(expected_posts)|set(garden_refs)=={v['actor_id'] for h in rows for v in h['livelihood_references']} and
          all_roles=={'existing_work_post_reference_only':4,'optional_own_garden_reference_only':2},
          'work reference scope was enlarged')
    roles_by_home=Counter(r['classification'] for r in rows)
    require_sites=Counter(r['site'] for r in rows)
    requires(require_sites==dict.fromkeys(SITES,3) and
          roles_by_home=={'existing_work_post_reference_only':2,'optional_own_garden_reference_only':1,
                         'no_accepted_specific_livelihood_reference':6},'grounded home kinds changed')
    p023=rh['household_p023']
    pid={v['id'] for v in p023['members']}
    require_p=peer['p023_original_facts_held_without_footing']
    requires(set(require_p)==pid and len(pid)==3 and
          all(x['catalog_household_known'] is True and x['stock_home_reference'] is False for x in require_p.values()) and
          not pid&(seen_actors|seen_paper|set(expected_posts)|set(garden_refs)) and
          p023['home_binding']['home_id'] not in seen_homes,'p023 stays known on roster but unplaced')
    civic=d['civic_replay']['scope_and_grid']
    requires(all(civic[x]['actual_open_minutes']==0 and civic[x]['missing_authority_fields'] for x in CIVIC),
          'civic proposals may not add jobs')
    return rows,ages,edges,paper_count,all_virtual,require_sites,roles_by_home,pid,civic



def targeted_negatives(d):
    """Mutate only detached dictionaries to check that the counters don't hide boundary errors."""
    cases=(
        ('40_roster_labels_are_not_40_houses',
         ('graph_replay','canonical_summary','public_stock_homes'),40,'nine-home routine matrix differs'),
        ('paper_dependent_cannot_acquire_body',
         ('routine_catalog','households',0,'paper_dependents',0,'stock_body'),
         'synthetic_test_only','no paper dependent promoted'),
        ('paper_dependent_cannot_acquire_bed',
         ('routine_catalog','households',0,'paper_dependents',0,'stock_bed'),
         'synthetic_test_only','no paper dependent promoted'),
        ('foreign_partner_not_same_home',
         ('routine_catalog','households',0,'adults',0,'partner'),
         'cha_somon','pair not an authored household edge'),
        ('routine_cannot_be_reused_for_another_pair',
         ('routine_replay','hypothetical_multi_day_household_trials','per_household','bog_family_01',
          'selected_only_stock_adults'),['bahrom','gulnora'],'grounded home repeated or wrong proof actor'),
        ('roster_teacher_label_is_not_staff_assignment',
         ('livelihood_catalog','stock_work_posts','gulnora'),
         {'source_role':'teacher','strict_own_home':None},'only exact existing four individual work post references'),
        ('own_garden_cannot_cross_home',
         ('livelihood_catalog','household_activity_refs','bog_said','strict_own_home'),
         'cha_home_01','only exact own garden'),
        ('p023_has_no_stock_footing',
         ('graph_peer','canonical_source_rebuild','p023_original_facts_held_without_footing','p023_n01',
          'stock_home_reference'),True,'p023 stays known on roster but unplaced'),
        ('reference_civic_hours_are_not_actual_open_minutes',
         ('civic_replay','scope_and_grid','lr106_debland_school','actual_open_minutes'),1,
         'civic proposals may not add jobs'),
        ('vehicle_registry_reference_cannot_be_current_source_issuance',
         ('vehicle_seam_peer','source_issued_current_observations'),1,'garden/keys source scope drift'),
    )
    out=[]
    for label,path,value,why in cases:
        alt=deepcopy(d)
        slot=alt
        for k in path[:-1]:
            slot=slot[k]
        slot[path[-1]]=value
        try:
            join(alt)
        except EvidenceMismatch as e:
            requires(str(e)==why,'detached negative reached the wrong check: '+label)
            out.append(label)
        else:
            raise EvidenceMismatch('detached negative did not hold: '+label)
    return out

def main():
    ap=ArgumentParser(description=__doc__)
    ap.add_argument('--shared',type=Path,default=HERE.parent)
    ap.add_argument('--table',action='store_true')
    a=ap.parse_args()
    requires(sys.flags.isolated and sys.dont_write_bytecode,'run in isolated mode -IB or -IOB')
    d=read(a.shared.resolve())
    rows,ages,edges,papers,virtual,site_count,classes,p023,civic=join(d)
    held_controls=targeted_negatives(d)
    rows.sort(key=lambda x:(list(SITES).index(x['site']),x['source_house']))
    if a.table:
        print('Деҳа\tХонавода\tХона дар манбаъ\tКалонсолони манбаъ\tНоболиғ танҳо дар рӯйхат\tСолхӯрда танҳо дар рӯйхат\tПайвандҳои сабтшуда\tРӯзи шартӣ\tДалели касбу боғча танҳо аз манбаъ\tGodot')
        for row in rows:
            kin=row['authored_kinship_edges']
            k=', '.join(v+':'+str(kin[v]) for v in sorted(kin))
            ref='; '.join(x['actor']+': '+x['display_role'] for x in row['livelihood_references']) or 'Нуқтаи кори санҷидашуда нест'
            print('\t'.join(map(str,(row['site_label'],row['household'],row['source_house'],
                  ', '.join(v['label'] for v in row['adults']),row['paper_only']['children_and_adolescents'],
                  row['paper_only']['elders'],k,row['simulated_days'],ref,'Санҷида нашудааст'))))
        return
    print(json.dumps({
      'schema':'orom.lr125-126.grounded-family-readiness-list/1',
      'status':'SOURCE_COVERAGE_REPRODUCED__ACTUAL_GODOT_INTEGRATION_NOT_RUN',
      'source_pins':{k:dig for k,(_,dig) in PINS.items()},
      'provenance':{'stock':STOCK,'stock_tree':TREE,'fictional_roster_revision':ROSTER,'fictional_roster_blob':ROSTER_BLOB},
      'totals':{'fictional_roster_households':40,'fictional_roster_people':159,
                'age_labels':dict(ages),'fictional_roster_minors':75,'fictional_roster_adults_and_elders':84,
                'stock_house_references':len(rows),'stock_adult_references':18,'stock_house_refs_by_site':dict(site_count),
                'roster_households_outside_nine_stock_references':31,'members_not_stock_adult_references':141,
                'dependents_in_nine_stock_houses_only_paper':dict(papers),'authored_kinship_edge_types':dict(edges),
                'source_graph_lineage_note_count_not_authored_edges':134,'simulated_slices_nine_homes':882,
                'routine_example_counts_inert':dict(virtual),'home_source_reference_classes':dict(classes),
                'existing_individual_work_post_references':4,'optional_own_garden_references':2},
      'grounded_household_rows':rows,
      'targeted_detached_negative_controls_all_held':held_controls,
      'p023':{'fictional_roster_members':len(p023),'current_stock_house_neither_assigned_nor_inferred':True,
              'current_bed_body_work_school_or_route_verified':False},
      'civic_candidates':[{'source_id':k,'label':name,'reference_window':civic[k]['hours'],
                           'real_open_or_staffed_service_evidenced':False} for k,name in CIVIC.items()],
      'future_native_handoff':[{'id':n,'must_show_when_separately_authorized':t,
                               'status':'NOT_RUN_REQUIRES_SEPARATE_AUTHORIZED_NATIVE'} for n,t in FUTURE],
      'effects':{'new_house_NPC_job_or_permission':False,'stock_shared_writer_or_save_mutated':False,
                 'current_presence_or_work_proved':False,'godot_native_device_apk_or_ci_run':False,
                 'github_or_public_state_write':False},
    },sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))


if __name__=='__main__':
    main()
