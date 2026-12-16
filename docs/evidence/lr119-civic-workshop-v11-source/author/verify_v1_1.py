#!/usr/bin/env python3
"""LR-119 v1.1 author's source and symbolic-geometry replay, not a runtime harness."""
import argparse
from copy import deepcopy
import difflib
import hashlib
from importlib.util import module_from_spec, spec_from_file_location
from itertools import product
import json
import math
import operator
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
AUTHOR="a9a580d2f42e7233a0bc44134a469dbea7fd9e748ff03b7902948bd50ee242f4"
PEER="da40ae3b342d14ac2d2939a9daca440b386181d8de353585b1d7e95a178e64c4"
PEER_RECEIPT="44e443594c1130f48b839e3f808c5663d1c5f809764e4a4695f0e66e4a033dcc"
PEER_SCRIPT="9962e6fdc5161f2f3ec68923a00695f2427725d95e57766aec35ebc2d65d8668"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
PLAYER_OID="2d4d9fcf1b2c8595a1089927ac04b037b624cadd"
PLAYER_SHA="096dfe55d867cbbefb54879f371ed8e13a445897679c29d84d5009f0262a80ed"
FIXTURE="fixture/workshop_availability.gd"
STATUS="symbolic_inquiry_geometry_only"
OK="current_symbolic_workshop_geometry_only"
INVALID="invalid_or_unowned_fixture"
TOKS=("3"*32,"4"*32,"5"*32)
M,N="cha_somon","cha_nigina"
ADD={
 "_bound_fixture","_vector","_horizontal_distance_squared","_in_slab","_standing_band","_observer_grounded",
 "_observer_volume","_line_status","_duplicate_fixture_body","_overlap","_overlapping_bodies","_same_cut_except_phase",
}
HELD={
 "producer_authority":"HOLD_NO_INDEPENDENT_PRODUCER","source_authority":"HOLD_NO_LIVE_SOURCE_ATTESTATION",
 "freshness":"HOLD_NO_OBSERVED_EPOCH","pair_agreement_proves_freshness":False,"handoff_ready":False,
 "native_architecture_clearance_verified":False,"native_support_verified":False,"native_los_verified":False,
}


def need(v,why):
    if not v:raise RuntimeError(why)


def sha(b):return hashlib.sha256(b).hexdigest()


def raw(p,pin=None):
    need(p.is_file() and not p.is_symlink(),"not_regular_"+p.name)
    b=p.read_bytes()
    need(pin is None or sha(b)==pin,"pin_"+p.name)
    return b


def load_review(path):
    script=path/"review_workshop.py"
    raw(script,PEER_SCRIPT)
    spec=spec_from_file_location("sealed_v1_peer_adapter",script)
    pkg=module_from_spec(spec);spec.loader.exec_module(pkg)
    return pkg


def verify(args,mark):
    p=load_review(args.peer)
    m1=json.loads(raw(args.author/"freeze-manifest.json",AUTHOR))
    m2=json.loads(raw(args.peer/"freeze-manifest.json",PEER))
    prior=json.loads(raw(args.peer/"independent-workshop-result.json",PEER_RECEIPT))
    observed=set(prior["independent"]["residual_well_typed_synthetic_inputs"])
    mark("exact_v1_and_peer_frozen_manifests",m2["author_manifest_sha256"]==AUTHOR and m2["independent_named_checks"]==131
         and len(observed)==5 and m2["stock"]==BASE and m2["tree"]==TREE)
    for root,manifest in ((args.author,m1["source_files"]),(args.peer,m2["files"])):
        for k,v in manifest.items():need(len(raw(root/k,v["sha256"]))==v["bytes"],"previous_size_"+k)
    mark("all_v1_and_peer_file_bytes_rehashed",len(m1["source_files"])==6 and len(m2["files"])==3)
    old=raw(args.author/FIXTURE,p.SOURCE).decode()
    facts=json.loads(raw(args.author/"workshop-source-contract.json",p.FACTS))
    s=p.exact_stock(args.stock_git,facts,mark)
    player=subprocess.check_output(
        ["git","--no-replace-objects","--git-dir="+str(args.stock_git),"cat-file","blob",BASE+":game/player.gd"],env={
          "PATH":os.environ["PATH"],"LC_ALL":"C","GIT_CONFIG_GLOBAL":os.devnull,"GIT_CONFIG_NOSYSTEM":"1",
          "GIT_NO_LAZY_FETCH":"1","GIT_ALLOW_PROTOCOL":"","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"})
    mark("exact_player_capsule_source_at_public_commit",p.oid("blob",player)==PLAYER_OID and sha(player)==PLAYER_SHA)
    old_methods=set(re.findall(r"(?m)^static func (\w+)\(",old))
    new=raw(ROOT/FIXTURE).decode()
    names=set(re.findall(r"(?m)^static func (\w+)\(",new))
    mark("only_static_narrow_symbolic_extension",names-old_methods==ADD and len(old_methods)==17 and len(names)==29
         and not old_methods-names and re.search(r"(?m)^extends RefCounted$",new))
    for fn in ("_same","_token","_pos","_binding","_shelter"):
        mark("base_function_unchanged_"+fn,p.block(old,fn)==p.block(new,fn))
    active="\n".join(x.split("#",1)[0] for x in new.splitlines())
    mark("no_read_from_or_write_to_game_world",not re.search(
         r"\b(FileAccess|DirAccess|Engine|Node3D|SceneTree|PhysicsServer3D|ResourceLoader|Timer|OS|HTTP)\b|\.call\(|\.connect\(|\.set\(|\.append\(|\.clear\(|get_tree\(|get_world_3d\(|preload\(",
         active))
    mark("only_disjoint_fixture_source_delta",
         "".join(difflib.unified_diff(old.splitlines(True),new.splitlines(True),
                 "v1/workshop_availability.gd","v1.1/workshop_availability.gd"))==raw(ROOT/"narrow-delta.patch").decode())
    v1=p.parse(args.parser_dir,old)
    old_b,old_view=p.seed()
    mark("held_old_peer_authority_not_changed",not prior["native_admitted"]
         and v1.invoke("inspect_fixture",old_b,old_view,deepcopy(old_view))["status"]==p.CANDIDATE)
    ref=s["game/settlement.gd"]
    shell=p.block(ref,"_shell")
    mark("derive_symbolic_reference_from_exact_stock_foundation",
         "Vector3(0,-.15,-.9),Vector3(12.5,.30,12.7)" in shell
         and "Vector3(0,2.92,0),Vector3(11.9,.14,10.35)" in shell
         and "Vector3(0,.008,0),Vector3(11.9,.016,10.35)" in shell
         and "node.rotation.y = -PI/2 if center.x<site_center.x else PI/2" in p.block(ref,"_root"))
    centre=facts["site"]["community_xyz_m"]
    X,Y,Z=map(float,centre)
    dims={"SLAB_X_MIN":X-.9-12.7/2,"SLAB_X_MAX":X-.9+12.7/2,"SLAB_Z_MIN":Z-12.5/2,"SLAB_Z_MAX":Z+12.5/2,
          "SLAB_TOP":Y-.15+.30/2,"CEILING_REFERENCE":Y+2.92-.14/2}
    mark("exact_feet_origin_stock_capsules_and_loose_los",all(x in player.decode() for x in
         ("var _standing_height := 1.74","capsule.radius = 0.29","collision_shape.position.y = _standing_height * 0.5"))
         and all(x in s["game/npc.gd"] for x in
         ("const BODY_HEIGHT := 1.70","shape.radius = 0.30","collision_shape.position.y = BODY_HEIGHT * .5","collision_layer = 4"))
         and "actor.global_position+Vector3.UP*1.2,at+Vector3.UP*1.2,1|16" in p.block(s["game/rural_life.gd"],"_perform_service"))
    class Extended(p.FixtureWalker):
        defs_only=p.FixtureWalker.defs_only|ADD
        checked_calls=p.FixtureWalker.checked_calls|ADD|{"absf"}
        def __init__(self,t):
            super().__init__(t)
            self.const["absf"]=abs
        def eval(self,n,local):
            if not isinstance(n,str) and n.data in ("arith_expr","asless_arith_expr","mdr_expr","asless_mdr_expr"):
                operands=n.children
                if len(operands)==1:return self.eval(operands[0],local)
                need(len(operands)%2==1,"arithmetic_shape")
                value=self.eval(operands[0],local)
                for op,q in zip(operands[1::2],operands[2::2]):
                    value={"+":operator.add,"-":operator.sub,"*":operator.mul}[str(op)](value,self.eval(q,local))
                return value
            return super().eval(n,local)
    p.FixtureWalker=Extended
    w=p.parse(args.parser_dir,new)
    mark("all_reference_dimensions_independently_derived",all(math.isclose(w.const[k],actual,abs_tol=1e-9) for k,actual in dims.items())
         and {k:w.const[k] for k in ("PLAYER_RADIUS","PLAYER_HEIGHT","RESIDENT_RADIUS","RESIDENT_HEIGHT","LINE_Y")}==
          dict(PLAYER_RADIUS=.29,PLAYER_HEIGHT=1.74,RESIDENT_RADIUS=.30,RESIDENT_HEIGHT=1.70,LINE_Y=1.2))
    return p,w,v1,old_b,old_view,dims,observed


def exercise(p,w,v1,old_b,old,previous,mark):
    V=p.Vec
    b={"schema":"orom.lr119.workshop-fixture-binding/2","mode":"synthetic_local_offline_owner_pair","source":BASE,
       "site":"chashmasor","capture_id":"1"*32,"world_generation":2,"site_generation":4,"life_generation":8,"frame":43}
    def body(id,job,goal,pos,token):
        return dict(id=id,site="chashmasor",job=job,goal=goal,position=pos,fixture_body=token,mode="physical",
                    active_body=True,startup_pending=False,activity="work",arrived=True,route_points=0,trip_active=False)
    def access(bind,origin=V(312.55,92.02,1557.8)):
        support=V(origin.x,92.,origin.z)
        return {"observer_position":origin,"observer_body":TOKS[2],"standing":True,"on_floor":True,
                "ground":"clear","public_foot_path":"clear","counter_los":"clear",
                "support":{"binding":bind.copy(),"surface":"symbolic_original_shell_slab","at":support,
                           "normal":V(0,1,0),"layer":1},
                "volume":{"binding":bind.copy(),"shape":"symbolic_empty_aabb","minimum":V(origin.x-.38,92.,origin.z-.38),
                          "maximum":V(origin.x+.38,94.,origin.z+.38)},
                "los":{"binding":bind.copy(),"start":V(origin.x,origin.y+1.2,origin.z),
                       "finish":V(311.8,92.02+1.2,1557.8),"mask":17,"offset":1.2}}
    view={"schema":"orom.lr119.workshop-fixture-observation/2","binding":b.copy(),"phase":"before","day":3,"hour":13.3,
          "weather":{"rain":.02,"wind":.21,"fog":.20},"site_built":True,"near_life":True,"access":access(b),
          "staff":{M:body(M,"mechanic","chashmasor_staff",V(313.55,92.02,1558.),TOKS[0]),
                   N:body(N,"tea_host","chashmasor_assistant",V(311.8,92.02,1556.4),TOKS[1])}}
    old_schema="synthetic_inquiry_candidate_only"
    seen=0
    def check(label,reason,x=view,y=None,expected=b,named=True):
        nonlocal seen
        if y is None:y=deepcopy(x);y["phase"]="after"
        before=deepcopy((expected,x,y))
        r=w.invoke("inspect_fixture",expected,x,y)
        need(before==(expected,x,y),"input_mutated_"+label)
        need(all(r[k] is False for k in p.AUTH_FLAGS) and all(r[k]==v for k,v in HELD.items()),"authority_"+label)
        need(r["scope"]=="source_only_synthetic","not_source_only")
        ok=r["reason"]==reason and r["status"]==(STATUS if reason==OK else "held")
        if named:mark(label,ok)
        else:need(ok,label)
        seen+=1
        return r
    def edit(f):
        q=deepcopy(view);f(q);return q
    def set_at(a):return edit(lambda x:x.update(access=access(x["binding"],a)))
    def at_with_offset(xz,dy=0.):return set_at(V(311.8+xz,92.02+dy,1557.8))
    check("nominal_symbolic_only_never_handoff",OK)
    check("old_schema_refused",INVALID,old,deepcopy(old),old_b)
    legacy_cases={
       "coincident_observer_counter_zero_length_los":(
           lambda x:x["access"].update(observer_position=V(311.8,92.02,1557.8)),
           lambda:set_at(V(311.8,92.02,1557.8)),"degenerate_counter_line"),
       "two_distinct_roster_labels_one_input_position":(
           lambda x:x["staff"][N].update(position=x["staff"][M]["position"]),
           lambda:edit(lambda q:q["staff"][N].update(position=q["staff"][M]["position"])),"overlapping_symbolic_footprints"),
       "observer_and_mechanic_coincident_with_claimed_clearance":(
           lambda x:x["access"].update(observer_position=x["staff"][M]["position"]),
           lambda:set_at(view["staff"][M]["position"]),"overlapping_symbolic_footprints"),
       "raised_observer_with_unverified_ground_label":(
           lambda x:x["access"].update(observer_position=V(311.8,94.10,1557.8)),
           lambda:set_at(V(311.8,94.10,1557.8)),"observer_origin_not_supported_in_symbolic_cut"),
    }
    reproduced={}
    for key,(oldedit,makenew,why) in legacy_cases.items():
        prior=deepcopy(old);oldedit(prior)
        rr=v1.invoke("inspect_fixture",old_b,prior,deepcopy(prior))
        need(rr["status"]==old_schema and all(rr[k] is False for k in p.AUTH_FLAGS),"prior_not_reproduced_"+key)
        out=check("v1_residue_repro_and_cut_"+key,why,makenew())
        reproduced[key]={"prior":rr["status"],"v1_1":out["status"],"reason":out["reason"]}
    prior=deepcopy(old)
    prior["binding"].update(frame=1,world_generation=1,site_generation=1,life_generation=1);prior["day"]=0
    rr=v1.invoke("inspect_fixture",prior["binding"],prior,prior)
    need(rr["status"]==old_schema,"prior_old_alias_not_reproduced")
    def retreat(q):
        bind=q["binding"]
        bind.update(frame=1,world_generation=1,site_generation=1,life_generation=1)
        q["day"]=0
        for k in ("support","volume","los"):q["access"][k]["binding"]=bind.copy()
    v=edit(retreat)
    key="consistently_old_aliased_data_cannot_be_authenticated"
    out=check("v1_residue_literal_pair_reuse_stops","distinct_before_after_fixture_roles_required",v,v,v["binding"])
    recovered=check("same_old_values_different_labels_still_not_fresh",OK,v,expected=v["binding"])
    reproduced[key]={"prior":rr["status"],"v1_1":out["status"],"reason":out["reason"],
                     "coherently_relabelled_history_freshness":recovered["freshness"],"coherently_relabelled_history_handoff":recovered["handoff_ready"]}
    mark("all_five_prior_peer_counterexamples_accounted_for",set(reproduced)==previous)
    for phase in ("after","before"):
        q=edit(lambda x:x.update(phase=phase))
        check("same_phase_"+phase,"distinct_before_after_fixture_roles_required",q,deepcopy(q))
    check("no_real_phase_promoted",INVALID,edit(lambda q:q.update(phase="authorized_live")))
    check("raised_observer_and_raised_spoofed_slab",
          "observer_origin_not_supported_in_symbolic_cut",
          edit(lambda q:(q.update(access=access(b,V(312.55,92.7,1557.8))),
               q["access"]["support"].update(at=V(312.55,92.69,1557.8)),
               q["access"]["volume"].update(minimum=V(312.17,92.69,1557.42),maximum=V(312.93,94.5,1558.18)))))
    for label,fetch,why in (
       ("shifted_foot",lambda a:a["support"].update(at=V(312.593,92,1557.8)),"observer_origin_not_supported_in_symbolic_cut"),
       ("sloping_normal",lambda a:a["support"].update(normal=V(.42,.90,0)),"observer_origin_not_supported_in_symbolic_cut"),
       ("scaled_normal",lambda a:a["support"].update(normal=V(0,3.,0)),"observer_origin_not_supported_in_symbolic_cut"),
       ("low_headroom",lambda a:a["volume"].update(maximum=V(312.93,93.775,1558.18)),"standing_footprint_not_contained_in_symbolic_volume"),
       ("narrow_x",lambda a:a["volume"].update(maximum=V(312.86,94.,1558.18)),"standing_footprint_not_contained_in_symbolic_volume"),
       ("narrow_z",lambda a:a["volume"].update(minimum=V(312.17,92.,1557.49)),"standing_footprint_not_contained_in_symbolic_volume"),
       ("fake_huge_box",lambda a:a["volume"].update(maximum=V(500.,200.,1700.)),"standing_footprint_not_contained_in_symbolic_volume"),
       ("ceiling_overflow",lambda a:a["volume"].update(maximum=V(312.93,94.851,1558.18)),"standing_footprint_not_contained_in_symbolic_volume"),
       ("box_bottom_different_support",lambda a:a["volume"].update(minimum=V(312.17,91.99,1557.42)),"standing_footprint_not_contained_in_symbolic_volume"),
       ("wrong_start",lambda a:a["los"].update(start=V(312.57,93.22,1557.8)),"counter_line_endpoints_mismatch"),
       ("wrong_finish",lambda a:a["los"].update(finish=V(311.9,93.22,1557.8)),"counter_line_endpoints_mismatch"),
       ("old_unswept_clearance",lambda a:a["volume"].update(shape="verified_live_aabb"),INVALID),
       ("unproved_real_support_tag",lambda a:a["support"].update(surface="actual_floor"),INVALID),
       ("wrong_mask",lambda a:a["los"].update(mask=21),INVALID),("wrong_eye_offset",lambda a:a["los"].update(offset=1.3),INVALID),
       ("not_on_floor",lambda a:a.update(on_floor=False),"observer_origin_not_supported_in_symbolic_cut"),
       ("not_standing",lambda a:a.update(standing=False),"observer_origin_not_supported_in_symbolic_cut"),
       ("ground_unmeasured",lambda a:a.update(ground="unknown",support=None),"approach_unknown"),
       ("path_blocked",lambda a:a.update(public_foot_path="blocked",volume=None),"approach_blocked"),
       ("los_unmeasured",lambda a:a.update(counter_los="unknown",los=None),"approach_unknown"),
    ):
        check(label,why,edit(lambda q:fetch(q["access"])))
    check("pure_vertical_line_even_at_floor_height","degenerate_counter_line",at_with_offset(0.,.025))
    check("nonzero_but_too_short_line","degenerate_counter_line",at_with_offset(.098))
    check("small_usable_symbolic_line",OK,at_with_offset(.102))
    check("hit_y_witness_does_not_expand_reach","counter_out_of_reach",at_with_offset(-2.603))
    check("staff_above_reference_within_old_radius","work_origin_outside_symbolic_slab",
          edit(lambda q:(q["staff"][M].update(position=V(313.55,92.5,1558.)),q["staff"][N].update(activity="walk"))))
    check("vertical_offset_cannot_buy_clear_footprints","overlapping_symbolic_footprints",
          edit(lambda q:q["staff"][N].update(position=V(313.55,94.02,1558.))))
    check("close_staff_discs_without_exact_coordinate_alias","overlapping_symbolic_footprints",
          edit(lambda q:q["staff"][N].update(position=V(313.0,92.02,1558.))))
    check("two_padded_resident_discs_just_inside","overlapping_symbolic_footprints",
          edit(lambda q:q["staff"][N].update(position=V(313.55,92.02,1558.+.649))))
    check("two_padded_resident_discs_just_outside",OK,
          edit(lambda q:q["staff"][N].update(position=V(313.55,92.02,1558.+.651))))
    check("padded_observer_disc_just_inside_mechanic","overlapping_symbolic_footprints",
          set_at(V(313.55-.639,92.02,1558.)))
    check("padded_observer_disc_just_outside_mechanic",OK,
          set_at(V(313.55-.641,92.02,1558.)))
    check("origin_in_reach_but_capsule_crosses_slab_edge","observer_origin_not_supported_in_symbolic_cut",
          set_at(V(311.8,92.02,1560.24)))
    check("distinct_stock_discs_not_a_bogus_collision",OK)
    check("duplicate_fixture_body_staff","duplicate_fixture_body_label",
          edit(lambda q:q["staff"][N].update(fixture_body=TOKS[0])))
    check("duplicate_fixture_body_observer","duplicate_fixture_body_label",
          edit(lambda q:q["access"].update(observer_body=TOKS[0])))
    check("swapped_authored_roles_remain_rejected",INVALID,
          edit(lambda q:q["staff"][N].update(job="mechanic")))
    check("far_logical_label_cannot_claim_a_body",INVALID,
          edit(lambda q:q["staff"][M].update(mode="logical",active_body=False)))
    check("normal_logical_worker_refuses_mechanic", "tea_host_only_not_mechanic",
          edit(lambda q:q["staff"][M].update(mode="logical",active_body=False,fixture_body=None)))
    check("tea_host_does_not_replace_mechanic","tea_host_only_not_mechanic",
          edit(lambda q:q["staff"][M].update(activity="meal")))
    check("mechanic_is_not_dependent_on_tea_host_for_symbolic_result",OK,
          edit(lambda q:q["staff"][N].update(activity="home_rest")))
    for field,alt in (("frame",45),("world_generation",3),("site_generation",5),("life_generation",9),("capture_id","c"*32)):
        for key in ("support","volume","los"):
            check("stale_subrecord_"+key+"_"+field,INVALID,
                  edit(lambda q:q["access"][key]["binding"].update({field:alt})))
        other=edit(lambda q:(q["binding"].update({field:alt}),q.update(phase="after")))
        for key in ("support","volume","los"):other["access"][key]["binding"]=other["binding"].copy()
        check("stale_second_snapshot_"+field,"stale_or_changed_snapshot",view,other)
    changed=deepcopy(view);changed["phase"]="after"
    changed["access"]["volume"]["maximum"]=V(312.95,94.,1558.18)
    check("changed_symbolic_geometry_same_phase_binding","stale_or_changed_snapshot",view,changed)
    for hour,want in ((8.99,"closed_hours"),(9.,OK),(12.5,OK),(17.499,OK),(17.5,"closed_hours")):
        check("original_schedule_"+str(hour),want,edit(lambda x:x.update(hour=hour)))
    for k,v in (("rain",.08),("wind",.73),("fog",.55)):
        check("original_boundary_"+k,OK,edit(lambda x:x["weather"].update({k:v})))
        check("original_shelter_"+k,"weather_shelter_policy",edit(lambda x:x["weather"].update({k:v+.001})))
    # The conditions are intentionally orthogonal except for documented denial
    # precedence; moving the tea body toward the mechanic need not move either role label.
    matrix_cases=positives=0
    for hour_ok,weather_ok,mechanic,overlap,support,volume,los,match in product((False,True),repeat=8):
        def mutate(q):
            q["hour"]=10. if hour_ok else 18.
            if not weather_ok:q["weather"]["fog"]=.7
            if not mechanic:q["staff"][M].update(activity="meal")
            if overlap:q["staff"][N].update(position=q["staff"][M]["position"])
            if not support:q["access"]["support"]["at"]=V(312.65,92.,1557.8)
            if not volume:q["access"]["volume"]["maximum"]=V(312.93,93.,1558.18)
            if not los:q["access"]["los"]["finish"]=V(311.9,93.22,1557.8)
        x=edit(mutate)
        y=deepcopy(x);y.update(phase="after",day=x["day"] if match else x["day"]+1)
        why=("stale_or_changed_snapshot" if not match else "closed_hours" if not hour_ok else
             "weather_shelter_policy" if not weather_ok else "overlapping_symbolic_footprints" if overlap else
             "tea_host_only_not_mechanic" if not mechanic else "observer_origin_not_supported_in_symbolic_cut" if not support else
             "standing_footprint_not_contained_in_symbolic_volume" if not volume else
             "counter_line_endpoints_mismatch" if not los else OK)
        check("symbolic_matrix_"+str(matrix_cases),why,x,y,named=False)
        matrix_cases+=1;positives+=int(why==OK)
    mark("author_coherence_matrix",matrix_cases==256 and positives==1)
    return {"v1_peer_residuals_directly_replayed":reproduced,"symbolic_evaluations":seen,
            "symbolic_truth_table_cases":matrix_cases,"symbolic_truth_table_positives":positives,
            "true_native_freshness_or_clearance_proofs":0,"held_output_fields":HELD}


def main():
    cli=argparse.ArgumentParser()
    for flag in ("author","peer","stock-git","parser-dir"):cli.add_argument("--"+flag,type=Path,required=True)
    args=cli.parse_args()
    checks={}
    def section(name):
        checks[name]=[]
        def mark(label,ok):
            need(ok,label);need(label not in checks[name],"duplicate_"+label);checks[name].append(label)
        return mark
    p,w,v1,ob,old,dims,prior=verify(args,section("source"))
    outcomes=exercise(p,w,v1,ob,old,prior,section("symbolic"))
    pmark=section("immutability")
    pmark("older_author_and_peer_freezes_unchanged",sha(raw(args.author/"freeze-manifest.json"))==AUTHOR
          and sha(raw(args.peer/"freeze-manifest.json"))==PEER)
    print(json.dumps({"schema":"orom.lr119.workshop-v1.1-author-replay/1","status":
          "PASS_SYMBOLIC_CORRECTIONS_ONLY__INDEPENDENT_REVIEW_AND_NATIVE_HANDOFF_HELD","stock":BASE,"tree":TREE,
          "v1_author":AUTHOR,"v1_peer_freeze":PEER,"v1_peer_result":PEER_RECEIPT,"source_sha256":sha(raw(ROOT/FIXTURE)),
          "source_dimensions_only":{k:round(v,6) for k,v in dims.items()},"12_prior_stock_locks_plus_player_and_npc":True,
          "lineage_uses_paired_data_only":True,"checks":checks,"named_checks":sum(map(len,checks.values())),"outcomes":outcomes,
          "native_or_real_tool_use":False,"actual_workshop_placement_edits":0,"repair_appointment_or_handoff":False},
          indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":main()
