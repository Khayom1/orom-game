#!/usr/bin/env python3
"""Read-only runtime-free replay of v2.1 numeric GDScript fragments, plus separate exact rational witnesses."""
import hashlib
import json
import math
import os
from pathlib import Path
from fractions import Fraction
import random
import re
import subprocess
import sys
import unittest

TEST_DIR=Path(__file__).resolve().parent
sys.path.insert(0,str(TEST_DIR))
from replay_preview import V,allowed

ROOT=TEST_DIR.parent
V2=ROOT.parent/'orom-lr106-livestock-v2'
PEER=ROOT.parent/'orom-lr106-livestock-v2-peer'
TRAVEL_ROOT=ROOT.parent/'orom-lr106-travel-spine-v2'
TRAVEL=TRAVEL_ROOT/'game/lr106_travel/travel_spine.gd'
FILES=('corrected_geometry.gd','preview_needs.gd','preview_cohort.gd')
OLD_DIR=V2/'game/lr106_livestock_v2'
NEW_DIR=ROOT/'game/lr106_livestock_v21'
OLD_PIN='e83ed2b69162c9642dfd884429407bb2e4d97c72560be3f3064d52c899653d9f'
SITE_PIN='6392fc84105ec7969f41f724a9534ca8b92a22b8633c01c11fc709c7d4555988'
SITE_LOCK='57f7f9ccb536b5fb56d93a37f808de9666cee27232aa4e4a4ec3a0f5f383ab5f'
PEER_PIN='3c6d8a7f14038c15c3c45288bf94dbe4d2e52fb43e3b3a4efc22d963926b6253'
PEER_REPLAY_PIN='617e14d02ace0962e57ffda2fe81a7c4409b0ba142a794e0b59833f62f91793d'
TRAVEL_PIN='e0bef3d166534d3a65f11a1009449655ff955e4ae012b5ba356f061acdfa1fb0'
TRAVEL_MANIFEST='403ad4256ef91be3d1242eceb72b1dcc1b7224aa76d9ccf77dcad3fa66175bf6'
P021_PIN='870bc3b11228538cc36c0acf0bd657d8b723c0ba'

def check(test,reason):
    if not test:
        raise ValueError(reason)

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def blob(raw):
    return hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()

def exact(filename,digest):
    check(filename.is_file() and not filename.is_symlink(),str(filename))
    raw=filename.read_bytes()
    check(sha(raw)==digest,f'changed immutable input: {filename.name}')
    return raw

def old_inputs():
    package=json.loads(exact(V2/'freeze-manifest.json',OLD_PIN))
    for rel,f in package['entries'].items():
        check(len(exact(V2/rel,f['sha256']))==f['bytes'],'wrong immutable predecessor length')
    check(len(package['entries'])==10 and package['candidate_total_bytes']==61340 and not package['native_mount_allowed'],'wrong v2 predecessor')
    receipt=json.loads(exact(V2/'site-source-receipt.json',SITE_PIN))
    exact(V2/'site-source.lock.json',SITE_LOCK)
    peer=json.loads(exact(PEER/'independent-livestock-v2.json',PEER_PIN))
    exact(PEER/'independent_livestock.py',PEER_REPLAY_PIN)
    return receipt,peer

def one_geo(d=NEW_DIR):
    return allowed(d/FILES[0])[0]

def one_needs(d=NEW_DIR,geo=None):
    ns,e=allowed(d/FILES[1],geo or one_geo(d))
    check(ns.begin_paper(),'initial paper rows')
    return ns,e

def one_cohort():
    return allowed(NEW_DIR/FILES[2],one_geo())[0]

def gate_pair():
    return V(2.73,2.87),V(3.03,2.844)

def crowd_pair():
    return V(3.84,1.02),V(4.23,1.02),V(4.035,1.47)

def fraction(x):
    return Fraction(float(x))

def bounds(r):
    return tuple(map(fraction,(r.position.x,r.end.x,r.position.y,r.end.y)))

def exact_area_specs(g):
    p=g.PORTAL
    return dict(
        pen=bounds(g.PEN.grow(-.34)),
        barn=bounds(g.BARN.grow(-.26)),
        indoor=bounds(g.IN_TROUGH.grow(.31)),
        outdoor=bounds(g.OUT_TROUGH.grow(.31)),
        gate=tuple(map(fraction,(p.x-.30,p.x,p.y-.36,p.y+.36))),
    )

def exact_segment(a,b,boundaries):
    # Independent method: classify closed event points and open chambers between every wall intersection.
    a=[fraction(a.x),fraction(a.y)]
    d=[fraction(b.x)-a[0],fraction(b.y)-a[1]]
    cuts={Fraction(0),Fraction(1)}
    for limits in boundaries.values():
        for axis in range(2):
            for plane in limits[2*axis:2*axis+2]:
                if d[axis]:
                    t=(plane-a[axis])/d[axis]
                    if 0<t<1:cuts.add(t)
    def inside(x,y,r,closed_y=False):
        ax,bx,ay,by=r
        return ax<=x<bx and ay<=y and (y<=by if closed_y else y<by)
    def permitted(t):
        x,y=[u+v*t for u,v in zip(a,d)]
        return (inside(x,y,boundaries['pen']) and
                not inside(x,y,boundaries['indoor']) and
                not inside(x,y,boundaries['outdoor']) and
                (x>=boundaries['gate'][1] or inside(x,y,boundaries['barn']) or
                 inside(x,y,boundaries['gate'],True)))
    cuts=sorted(cuts)
    return all(permitted(t) for t in cuts) and all(permitted((t+u)/2) for t,u in zip(cuts,cuts[1:]))

def exact_distance2(a,b,p):
    ax,ay,bx,by,px,py=map(fraction,(a.x,a.y,b.x,b.y,p.x,p.y))
    dx,dy=(bx-ax,by-ay)
    sx,sy=(px-ax,py-ay)
    ab=dx*dx+dy*dy
    dot=dx*sx+dy*sy
    if dot<=0:return sx*sx+sy*sy
    if dot>=ab:return (px-bx)**2+(py-by)**2
    return (dx*sy-dy*sx)**2/ab

def source_repro():
    _,peer=old_inputs()
    facts=peer['literal_inert_state']['movement_counterexamples']
    check(facts['function_segment_clear_literal_result_despite_rejected_interval'] and
          facts['rejected_internal_sample']==[2.76,2.8674] and
          facts['midpoint_minimum_axis_m']==.45 and facts['sum_actual_modeled_radii_m']==.46 and
          facts['no_native_obstacle_seen'],'unchanged independent source findings')
    old,now=one_geo(OLD_DIR),one_geo()
    a,b=gate_pair()
    mid=a.lerp(b,.1)
    check(old.area_ok(a) and old.area_ok(b) and old.segment_clear(a,b)
          and not old.area_ok(mid) and now.area_ok(a) and now.area_ok(b)
          and not now.area_ok(mid) and not now.segment_clear(a,b) and not now.segment_clear(b,a),'exact published doorway mechanism')
    first,last,second=crowd_pair()
    tested=[]
    for d,g in ((OLD_DIR,old),(NEW_DIR,now)):
        model,env=one_needs(d,g)
        for row,p in zip(env['_rows'],(first,second,V(8.3,2.2))):
            row.update(at=p,hunger=100,thirst=30)
        env['_advance_one'](0,False)
        tested.append(model.preview_value()['rows'][0]['at'])
    distance=math.sqrt(float(exact_distance2(first,last,second)))
    check(abs(tested[0].x-last.x)<1e-8 and tested[0].y==last.y and tested[1]==first and
          first.distance_to(second)>.49 and last.distance_to(second)>.49 and abs(distance-.45)<1e-8,
          'exact previously accepted adult move must now stop')
    return {
        'prior_v2_manifest_sha256':OLD_PIN,'prior_v2_peer_receipt_sha256':PEER_PIN,'unchanged_external_site_receipt_sha256':SITE_PIN,
        'exact_portal':{'a':[a.x,a.y],'b':[b.x,b.y],'v2_false_accept':True,'t':.1,
                        'interior_forbidden':[round(mid.x,6),round(mid.y,6)],'v2_1_both_directions_refuse':True},
        'exact_adult':{'start':[first.x,first.y],'requested':[last.x,last.y],'neighbor':[second.x,second.y],
                       'minimum_continuous_distance_m':round(distance,9),'declared_proxy_capsule_sum_m':.46,'retained_model_guard_m':.49,
                       'v2_moved_to':[round(tested[0].x,8),tested[0].y],'v2_1_stays_at':[tested[1].x,tested[1].y]},
    }

def geometry_corpus():
    rng=random.Random(106021)
    g=one_geo()
    b=exact_area_specs(g)
    proposed=[]
    def v(x,y):
        return V(float(x),float(y))
    # Stock geometry box walls, portal geometry, broad and tight lines with endpoints around the two frozen counterexamples.
    for i in range(1000):
        proposed.append((v(rng.randint(-10,210)/20,rng.randint(-8,110)/20),v(rng.randint(-10,210)/20,rng.randint(-8,110)/20)))
    for i in range(600):
        proposed.append((v(rng.randint(264,289)/100,rng.randint(210,291)/100),v(rng.randint(295,335)/100,rng.randint(210,291)/100)))
    for i in range(300):
        proposed.append((v(rng.randint(577,865)/100,rng.randint(35,120)/100),v(rng.randint(533,916)/100,rng.randint(35,180)/100)))
    low,high=g.PORTAL.y-.36,g.PORTAL.y+.36
    for edge in (low,high):
        for y in (math.nextafter(edge,-math.inf),edge,math.nextafter(edge,math.inf)):
            proposed.append((v(2.65,y),v(3.45,y)))
            proposed.append((v(3.0,y),v(3.0,y)))
    for y in (g.OUT_TROUGH.grow(.31).end.y, math.nextafter(g.OUT_TROUGH.grow(.31).end.y,-math.inf),math.nextafter(g.OUT_TROUGH.grow(.31).end.y,math.inf)):
        proposed.append((v(5.35,y),v(8.83,y)))
    proposed.append(gate_pair())
    yes=no=0
    for a,c in proposed:
        want=exact_segment(a,c,b)
        check(g.segment_clear(a,c)==g.segment_clear(c,a)==want,f'exact classification mismatch: {a} → {c}, oracle {want}')
        if want:yes+=1
        else:no+=1
    for left,right,result in (([0,.5,True,False],[.5,1,False,True],False),
                               ([0,.5,True,False],[.5,1,True,True],True),
                               ([0,.5,True,True],[.5,1,False,True],True)):
        check(g._unit_covered([right,left])==result,'isolated union open/closed meeting')
    check(g._unit_covered([[.5,1,False,True],[.5,.5,True,True],[0,.5,True,False]]),'included singleton can bridge two open adjacent regions')
    check(not g.segment_clear(V(math.nan,2.5),V(3.4,2.5)) and not g.segment_clear(V(2.5,2.5),V(math.inf,2.5)),'nonfinite trajectories refuse')
    return {'rational_wall_pairs':len(proposed),'both_directions':2*len(proposed),'accepted_pairs':yes,'refused_pairs':no,'interval_and_nonfinite_controls':6}

def capsule_corpus():
    rng=random.Random(106073)
    g=one_geo()
    passed=refused=0
    for i in range(1600):
        a,p,b=(V(rng.randrange(120)/16,rng.randrange(70)/16) for _ in range(3))
        lift=.49 if i%2 else .42
        expect=exact_distance2(a,b,p)>=fraction(lift)**2
        check(g.neighbor_clear(a,b,p,lift)==g.neighbor_clear(b,a,p,lift)==expect,'exact squared cross-product witness disagrees')
        if expect:passed+=1
        else:refused+=1
    x=V(0,0);y=V(2,0)
    check(g.neighbor_clear(x,y,V(1,.5),.5),'an exact represented tangent at required margin')
    check(not g.neighbor_clear(x,y,V(1,math.nextafter(.5,-math.inf)),.5),'one ULP intrusion')
    check(not g.neighbor_clear(x,y,V(.1,.1),.5),'incomplete initial separation is not permitted recovery')
    check(g.neighbor_clear(x,x,V(-1,0),.5) and not g.neighbor_clear(x,x,V(.1,0),.5),'point segment')
    check(not g.neighbor_clear(x,y,V(math.inf,0),.5) and not g.neighbor_clear(x,y,V(1,1),math.nan),'finite parameters')
    return {'rational_neighbor_cases':passed+refused,'both_directions':2*(passed+refused),'accepted':passed,'refused':refused,'extra_boundary_controls':7}

def fixtures():
    g=one_geo()
    for shelter in (False,True):
        m,e=one_needs(geo=g)
        stands=g.INSIDE_DRINK if shelter else g.OUTSIDE_DRINK
        for k,r in enumerate(e['_rows']):
            r.update(at=stands[k],thirst=220)
        own,other=('indoor','outdoor') if shelter else ('outdoor','indoor')
        e['_water_in' if shelter else '_water_out']=2
        t=360 if shelter else 600
        pre=m.preview_value()
        check(m.advance_paper(1,t,0,.2,shelter),'water fixture admits stock-shaped paper tick')
        post=m.preview_value()
        check(post[own]==0 and pre[other]==post[other] and sum(q['debited_drinks'] for q in post['rows'])==2,
              'two exact debits from only the matching finite reservoir')
        check(sorted(q['thirst'] for q in post['rows'])==[200,200,222],'empty third slot stays thirsty')
        for k in range(2,20):
            check(m.advance_paper(k,t,0,.2,shelter),'monotonic dry ledger')
            cur=m.preview_value()
            check(sum(q['debited_drinks'] for q in cur['rows'])==2 and cur[own]==0 and
                  all(x['thirst']>=z['thirst'] for x,z in zip(cur['rows'],post['rows'])),'zero store permits no new hydration')
            post=cur
        check(m.paper_refill(0)==shelter and not m.paper_refill(0),'one exact scheduled paper refill never duplicated')
        check(not m.advance_paper(20,t-1,0,.2,shelter),'time cannot rewind')
    m,e=one_needs(geo=g)
    init=m.preview_value()
    stock=init['indoor']+init['outdoor']
    moved=0
    candidate_paths=0
    move=e['_advance_one']
    def one(i,shelter):
        nonlocal moved,candidate_paths
        before=[r['at'] for r in e['_rows']]
        move(i,shelter)
        z=e['_rows'][i]['at']
        candidate_paths+=1
        check(all(before[k]==r['at'] for k,r in enumerate(e['_rows']) if k!=i),'sequential model during each step')
        if before[i]!=z:
            moved+=1
            check(z.distance_to(before[i])<=(.310000001 if i==2 else .390000001),'bounded displacement')
            # Every actually committed move is checked against the independent exact wall and capsule oracle.
            check(g.segment_clear(before[i],z) and exact_segment(before[i],z,exact_area_specs(g)),'committed chord source and exact oracle')
            for k,v in enumerate(before):
                if i==k:continue
                needed=.42 if 2 in (i,k) else .49
                check(exact_distance2(before[i],z,v)>=fraction(needed)**2,'continuous closest approach of actual committed movement')
    e['_advance_one']=one
    credited=0
    for i in range(1,901):
        minute=i+350
        check(m.advance_paper(i,minute,.15 if i<200 else .0,.2,False),'original 900-tick weather/admission')
        before=m.preview_value()
        if minute in (360,720,1060):
            k={360:0,720:1,1060:2}[minute]
            check(m.paper_refill(k) and not m.paper_refill(k),'explicit genuine model window exactly once')
            after=m.preview_value()
            credited+=after['indoor']+after['outdoor']-before['indoor']-before['outdoor']
        check(before['native_bodies']==0 and before['no_sidecar_writes'] and not before['real_care_or_durable_owner'],'native or durable authority is not possible')
    out=m.preview_value()
    debits=sum(q['debited_drinks'] for q in out['rows'])
    remaining=out['indoor']+out['outdoor']
    check(moved>0 and debits>0 and stock+credited-debits==remaining,'live-zero data movement and exact accounting')
    return {'paper_ticks':900,'paper_candidate_checks':candidate_paths,'committed_nonzero_paper_moves':moved,
            'initial':stock,'credited':credited,'debited':debits,'remaining':remaining,'native_placed_animals':0}

class Tests(unittest.TestCase):
    def test_old_pins_and_actual_published_regressions(self):
        p=source_repro()
        self.assertTrue(p['exact_portal']['v2_1_both_directions_refuse'])
        self.assertEqual(p['exact_adult']['minimum_continuous_distance_m'],.45)

    def test_no_unapproved_source_change_water_ownership_lifecycle(self):
        site,_=old_inputs()
        self.assertFalse(site['to_mount'])
        self.assertEqual(len(site['known_reservations_and_clearances']),40)
        self.assertEqual([site[k] for k in ('old_site_pad_overlap_m2','old_site_footway_overlap_m2','old_route_yard_link_cross_m')],[17.425,13.5,1.2])
        self.assertEqual((site['mounted_enclosures'],site['live_animals_or_owner_claims']),(0,0))
        old,now=(p.read_text() for p in (OLD_DIR/FILES[0],NEW_DIR/FILES[0]))
        self.assertEqual(old.split('static func area_ok')[0],now.split('static func _in_axis')[0])
        self.assertEqual(old.split('static func seed_intent')[1],now.split('static func seed_intent')[1])
        old,now=(p.read_text() for p in (OLD_DIR/FILES[1],NEW_DIR/FILES[1]))
        now=now.replace('game/lr106_livestock_v21/','game/lr106_livestock_v2/').replace('_separated(i,at,there)','_separated(i,there)')
        self.assertEqual(re.sub(r'(?s)func _separated\(.*?\nfunc advance_paper','func advance_paper',old),
                         re.sub(r'(?s)func _separated\(.*?\nfunc advance_paper','func advance_paper',now))
        self.assertEqual((OLD_DIR/FILES[2]).read_text(),(NEW_DIR/FILES[2]).read_text().replace('game/lr106_livestock_v21/','game/lr106_livestock_v2/'))
        for file in FILES:
            active='\n'.join(l.split('#',1)[0] for l in (NEW_DIR/file).read_text().splitlines())
            self.assertTrue(active.startswith('extends RefCounted\n'))
            self.assertIsNone(re.search(r'\b(Node|SceneTree|OS|AudioStream|ResourceLoader|FileAccess|DirAccess|set_multiplayer_authority|add_child|queue_free)\b|user://',active))

    def test_external_site_only_cross_cut_not_promoted(self):
        c=json.loads((ROOT/'site-handoff.NON_RUNNABLE.json').read_bytes())
        self.assertEqual(c['external_site_receipt_sha256'],SITE_PIN)
        self.assertEqual(c['site_lock_sha256'],SITE_LOCK)
        p021=(V2/'reference/a627/rural_home_plots.gd').read_bytes()
        self.assertEqual(blob(p021),P021_PIN)
        travel=exact(TRAVEL,TRAVEL_PIN)
        exact(TRAVEL_ROOT/'freeze-manifest.json',TRAVEL_MANIFEST)
        p023=(V2/'reference/a627/bogiston_p023_home.gd').read_bytes()
        self.assertEqual(blob(p023),'39d5387244ea1eea582305d71ae207cd79af45bb')
        self.assertEqual(c['baselines']['p023_a627_git_blob'],blob(p023))
        self.assertEqual(c['baselines']['travel_v2_manifest_sha256'],TRAVEL_MANIFEST)
        self.assertIn(b'BOG_BOUNDS := Rect2(-299.0,795.0,54.0,10.0)',travel)
        self.assertIn(b'Vector2(-279,800)',p021)
        self.assertIn(b'road.x<road.z+1.2',p021)
        self.assertEqual(c['blocked_cross_cut']['p021_sample_xz_m'][1],c['blocked_cross_cut']['travel_v2_centerline_z_m'])
        self.assertLess(c['blocked_cross_cut']['overlay_road_nearest_m'],c['blocked_cross_cut']['nominal_half_width_m']+c['blocked_cross_cut']['historical_p021_road_margin_m'])
        self.assertGreater(c['blocked_cross_cut']['old_stock_road_nearest_m'],c['blocked_cross_cut']['nominal_half_width_m']+c['blocked_cross_cut']['historical_p021_road_margin_m'])
        self.assertEqual(c['provisional_path_xz'],[[v.x,v.y] for v in one_geo().CARE_PATH])
        self.assertTrue(c['blocked_cross_cut']['unknown_routes_and_missing_whole_world_composition_are_not_admitted'])
        self.assertEqual(c['baselines']['travel_v2_gd_sha256'],TRAVEL_PIN)
        self.assertEqual(c['baselines']['p021_a627_git_blob'],P021_PIN)
        self.assertTrue(c['blocked_cross_cut']['holds_joint_mount'])
        self.assertFalse(c['may_mount'])
        self.assertEqual(c['actually_mounted_enclosures'],0)
        self.assertEqual(c['actually_live_owned_animals'],0)
        self.assertTrue(all(v is None for v in c['required_native_receipts'].values()))

    def test_exact_rational_geometry(self):
        obs=geometry_corpus()
        self.assertGreater(obs['accepted_pairs'],200)
        self.assertGreater(obs['refused_pairs'],200)

    def test_exact_rational_capsule_sweep(self):
        obs=capsule_corpus()
        self.assertGreater(obs['accepted'],1000)
        self.assertGreater(obs['refused'],50)

    def test_model_weather_separation_and_debits(self):
        self.assertEqual(fixtures()['paper_candidate_checks'],2700)

    def test_inert_generation_veto_survives_reentry_and_invalid_scopes(self):
        c=one_cohort()
        old,new=object(),object()
        first=c.open_preview(old)
        later=[]
        def abandon(_id,_generation):
            self.assertTrue(c.reset_preview(old,first))
            ticket=c.open_preview(new)
            self.assertIsNotNone(ticket)
            self.assertTrue(c.prepare_one(new,ticket,c.IDS[0],lambda ident,ep:ident==c.IDS[0] and ep==2))
            later.append(ticket)
            return True
        self.assertFalse(c.prepare_one(old,first,c.IDS[0],abandon))
        self.assertFalse(c.reset_preview(old,first))
        self.assertEqual(c.preview_status()['staged_metadata_count'],1)
        self.assertEqual(c.preview_status()['native_present_bodies'],0)
        self.assertFalse(c.admit_native(new,'a'*64)['admitted'])
        self.assertFalse(c.admit_native({'approved':True,'place':True},'b'*64)['admitted'])
        self.assertTrue(c.reset_preview(new,later[0]))
        self.assertEqual(c.preview_status()['paper_animal_ids'],[])

    @unittest.skipUnless(os.getenv('LR106_V21_STANDALONE_GDTOOLKIT'),'syntax-only existing parser not selected')
    def test_separate_syntax(self):
        path=os.environ['LR106_V21_STANDALONE_GDTOOLKIT']
        for f in FILES:
            r=subprocess.run([sys.executable,'-B',str(Path(path)/'bin/gdparse'),str(NEW_DIR/f)],
                             env={**os.environ,'PYTHONPATH':path},capture_output=True)
            self.assertEqual(r.returncode,0,r.stderr.decode())

def receipt():
    r=source_repro()
    r['geometry']=geometry_corpus()
    r['analytic_capsule']=capsule_corpus()
    r['sequential_bookkeeping']=fixtures()
    r['status']='LOCAL_PURE_ANALYTIC_PROJECTION_ONLY__CROSS_CUT_AND_NATIVE_HOLD'
    r['native_engine_or_media']=False
    return r

if __name__=='__main__':
    if sys.argv[1:]==['--emit-receipt']:
        print(json.dumps(receipt(),sort_keys=True,ensure_ascii=False,indent=2))
    else:
        unittest.main(verbosity=2)
