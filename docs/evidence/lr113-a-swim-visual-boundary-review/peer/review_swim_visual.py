#!/usr/bin/env python3
"""Independent portable role/scope/transition review of the disconnected swim boundary."""
from base64 import b64decode
from collections import Counter
from dataclasses import fields,replace
from hashlib import sha1,sha256
import importlib.util
from itertools import product
import json
import math
from pathlib import Path
import re
import subprocess
import sys

HERE=Path(__file__).resolve().parent
D=HERE.parent/"orom-lr113-swim-visual-boundary-source"
MAN="587adc764019a39a738bf5430e355641eb14d40555e661f3a7a374393ae07ff0"
REC="8d7ed9a92457e77bc9a2c8508464c605fcf040e8ce24e147b6dc9a8277525500"
POL="a69c50ce27f9fd2ea74c99a2cb6c3f06d9e4cb006183ce90f0a4256f0f54a145"
H="f4c6767c7fdf3c8d1daa3e0cf13a43588f518fb267f44f90a8c5ab04476e216f"
P="933cf52403197c0d3585aab87af0f9dc6b3a9ab68f6a065a4ee3db870c95bcfb"
SCOPE="hold_not_same_harness_sample"
HIST="hold_duplicate_out_of_order_or_unknown_toy_history"
J2="hold_no_current_j2_swim_advice"
J3="hold_no_current_quiet_j3_swim"
INFO="information_only"
RAW="hold_no_common_producer_scope"

def need(ok,label):
    if not ok:
        raise ValueError(label)

def sha(b):
    return sha256(b).hexdigest()

def read(p,h=None):
    need(p.is_file() and p.resolve()==p.absolute() and p.stat().st_size<1_000_000,"direct pinned input")
    b=p.read_bytes()
    need(h is None or sha(b)==h,"hash "+p.name)
    return b

def load():
    m=json.loads(read(D/"freeze-manifest.json",MAN))
    r=read(D/"source-replay.json",REC)
    pp=(D/"verify_swim_visual_boundary.py")
    read(pp,H)
    f={k:{"bytes":(D/k).stat().st_size,"sha256":sha(read(D/k))} for k in m["files"]}
    need(f==m["files"] and set(f)|{"SHA256SUMS","freeze-manifest.json"}=={n.name for n in D.iterdir()} and
         {a:h for h,a in (ln.split("  ") for ln in read(D/"SHA256SUMS").decode().splitlines())}==
         {p:n["sha256"] for p,n in f.items()}|{"freeze-manifest.json":MAN},
         "frozen author per-file checksum closure")
    hand=json.loads(read(D/"handoff.NON_RUNNABLE.json"))
    need(not hand["real_actions_permitted"] and hand["native_integration"]=="HOLD" and not hand["raw_comparable"],
         "detached nonrunnable handoff")
    proc=subprocess.run([sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(pp)],
                        cwd=D,capture_output=True,check=True,timeout=45)
    need(proc.stdout==r and not proc.stderr,"previous source receipt replay under same numeric execution mode")
    spec=importlib.util.spec_from_file_location("lr113_previous_swim_visual_fixture_projection",pp)
    author=importlib.util.module_from_spec(spec);sys.modules[spec.name]=author;spec.loader.exec_module(author)
    text=read(D/"detached_swim_visual_boundary.py",POL)
    b=author.executable_policy(text.decode())
    bundle=read(D/"public-j3-c5-preimages.json","022e9080f0394416cfd1708c4b95adffdfd8adb9e4c24038f59b252b62865ed0")
    public=json.loads(read(HERE/"public-c5-peer-pins.json",P)); archived=json.loads(bundle)
    need(public["commit"]==archived["commit"]==m["exact_j3_public_commit"] and
         public["documented_parent"]==archived["parent"]==m["stock_anchor"] and
         set(public["verified_files"])==set(archived["files"]) and len(public["verified_files"])==5 and
         public["files_in_public_commit_count"]==17,"direct five exact sources and scope")
    for p,row in archived["files"].items():
        remote=public["verified_files"][p]
        data=b64decode(row["base64"],validate=True)
        need(all(remote[k]==row[k] for k in ("sha256","bytes","blob","added_lines")) and
             remote["actual_remote_diff_and_file_bytes_equal"] is True and
             sha(data)==remote["sha256"] and sha1(f"blob {len(data)}\0".encode()+data).hexdigest()==remote["blob"],
             "exact remote added diff and independent exact-ref bytes")
    j2,env,fer=author.local_j2()
    j3,i=author.bytes_j3(bundle.decode())
    motion=j3["environment_motion.gd"]
    incoming=set(re.findall(r"(?m)^var (\w+):",j3["environment_input.gd"]))
    outgoing=set(re.findall(r"(?m)^var (\w+):",j3["environment_readback.gd"]))
    profile=set(re.search(r"(?m)^const HISTORY_KEYS := \[([^\]]+)\]",j2)[1].replace('"','').split(","))
    need(incoming==b.J3_INPUT_KEYS and outgoing==b.J3_READBACK_KEYS and profile==b.J2_STATE_KEYS and
         "authored_membership(origin)" in j2 and "old[\"tick\"]+1==frame[\"tick\"]" in j2 and
         "if f.sequence <= last_sequence:" in motion and "last_sequence = f.sequence" in motion and
         "f.geometry_sequence != f.sequence" in motion and "o.sequence = last_sequence" in motion and
         i["coordinates"]["axes"]=="+X actor right, +Y up, -Z forward" and
         not ({"receiver","world","epoch","role","tick"}&(incoming|outgoing)) and
         not ({"sequence","phase_us","command","revision","fixture_id"}&profile) and
         "revision" in incoming and "revision" not in outgoing,"no provenance or clock crosswalk")
    sim=author.compiled_j3(motion,i)
    proof={"j2_observation_scope":["receiver","world","epoch","role","strict_contiguous_tick","authored_world_membership_and_bed"],
           "j3_input_scope":["host_fixture_id","input_only_revision","increasing_sequence_can_gap","local_geometry_sequence","delta_us","command_token"],
           "j3_output_scope":["stage","status","fault","last_accepted_sequence_echo","seen_token","fixture_id","phase_us","local_contact_bits"],
           "j2_envelope_fields":len(profile),"j3_input_fields":len(incoming),"j3_readback_fields":len(outgoing),
           "common_native_clock_or_identity":False}
    return author,b,env,fer,sim,i,f,public,proof

class Runs:
    def __init__(self,v,b,env,fer,sim,intf):
        self.v=v;self.b=b;self.e=env;self.fer=fer;self.sim=sim;self.i=intf
        self.t=Counter();self.o=Counter();self.roles={};self.model_limits=Counter()
        self.actionfields={f.name for f in fields(b.Verdict)}-{"disposition","cue"}
        need(len(self.actionfields)==9,"all actual authority fields known")

    def check(self,label,r,expect):
        b=self.b
        need(type(r) is b.Verdict and r.disposition==expect and
             r.cue==("toy_swim_pose_agrees" if expect==INFO else None) and
             all(getattr(r,n) is False for n in self.actionfields),label+" "+repr(r))
        self.t[label]+=1;self.o[expect]+=1

    def evaluate(self,label,prior,now,visual,game,inn,out,expected):
        self.check(label,self.b.detached_toy_only(prior,now,visual,game,inn,out),expected)

    def raw(self,label,game,inn,out):
        self.check(label,self.b.raw_producers_are_not_joinable(game,inn,out),RAW)

    def gather(self,role,index):
        v,b,e,fe=self.v,self.b,self.e,self.fer
        owner=b.DetachedFixture("synthetic_"+role,"isolated_water_map",77+index,role,125,31)
        gp={"receiver":owner.game_receiver,"world":owner.game_world,"epoch":owner.game_epoch,"role":owner.game_role}
        game_tick=303+index*20
        p=fe["fixture"](e,fe["Vec3"](0,-1.18,-9),-1.72,tick=game_tick-1,**gp)
        old=e["classify"](p,{},fe["start"](e,p))
        need(old["mode"]=="swim" and old["state"]["active"] is True,"source active history from prepared fixture")
        f=fe["fixture"](e,fe["Vec3"](0,-.83,-9),-1.76,tick=game_tick,upright=False,**gp)
        good=e["classify"](f,old["state"],{})
        need(good["status"]=="advice" and good["mode"]=="swim" and good["state"]["tick"]==game_tick,"source game tick")
        j=self.sim(); nm=self.i["commands"]; res=self.i["results"]; stage=self.i["stages"]
        def call(seq,c=0,t=0,**x):
            inp=v.fixture_frame(seq,c,t,**({"fixture_id":owner.visual_fixture_id,"revision":owner.visual_revision}|x))
            return vars(inp),vars(j.advance(inp))
        seq=15000+1000*index
        first,last=call(seq,nm["ENTER_WATER"],81)
        need(last["result"]==res["ACCEPTED"] and last["stage"]==stage["ENTER_WATER"],"source visual starts presentation only")
        for k in range(25):
            seq+=k%5+2
            inn,out=call(seq)
        need(out["stage"]==stage["SWIMMING"] and out["result"]==res["NONE"],"gapped visual sequence settles")
        s=b.DetachedSample(owner,game_tick,seq); before=b.Observed(b.DetachedSample(owner,game_tick-1,seq-7),81)
        self.evaluate("valid_predeclared_toy_both_sources_only_fixed_text",before,s,s,good,inn,out,INFO)
        self.raw("actual_projected_quiet_sources_unjoinable_raw",good,inn,out)
        self.roles[role]={"game_tick":game_tick,"visual_sequence":seq,"world_epoch":owner.game_epoch,"visual_revision":owner.visual_revision}
        return owner,gp,old,good,inn,out,s,before,j,call

    def new_holds(self,role,index):
        b,e,fe=self.b,self.e,self.fer
        owner,gp,old,game,inn,out,now,prior,j,call=self.gather(role,index)
        roles=("local_player","local_npc")
        swapped=roles[1-index]
        other=replace(owner,game_role=swapped,game_receiver="synthetic_foreign",game_epoch=600)
        now_other=replace(now,fixture=other)
        self.evaluate("cross_side_scope_object_cannot_claim_same_values",prior,now,replace(now),game,inn,out,SCOPE)
        self.evaluate("cross_side_scope_object_cannot_claim_same_values",prior,now,now_other,game,inn,out,SCOPE)
        self.evaluate("other_role_keeps_distinct_history_even_numeric_visual_fixture_equal",prior,now_other,now_other,game,inn,out,HIST)
        other_prior=replace(prior,sample=replace(prior.sample,fixture=other))
        self.evaluate("other_role_both_carriers_same_does_not_retitle_j2",other_prior,now_other,now_other,game,inn,out,J2)
        for field,val in (("game_world","source_unrelated"),("game_epoch",owner.game_epoch+1),
                          ("game_role",swapped),("game_receiver","source_unrelated")):
            forced=replace(owner,**{field:val})
            p=replace(prior,sample=replace(prior.sample,fixture=forced))
            n=replace(now,fixture=forced)
            self.evaluate("same_object_can_never_retitle_j2_history_axes",p,n,n,game,inn,out,J2)
        seq=now.visual_seq
        token=out["seen_token"]
        res=self.i["results"]; cmds=self.i["commands"]; stages=self.i["stages"]
        for req in (seq-30,seq-2,seq):
            i0,o0=call(req,cmds["ENTER_SEAT"],token+1)
            need(o0["sequence"]==seq and o0["stage"]==stages["SWIMMING"] and o0["result"]==res["STALE_SEQUENCE"] and
                 o0["phase_us"]==out["phase_us"] and o0["contacts"]==out["contacts"] and
                 o0["seen_token"]==token,"new stale echo from steady swim")
            self.raw("exact_stale_echo_cannot_act_raw",game,i0,o0)
            self.evaluate("exact_stale_echo_cannot_act_even_when_seq_echo_matches",prior,now,now,game,i0,o0,J3)
            self.evaluate("true_stale_receipt_not_redeemed_by_quiet_input",prior,now,now,game,inn,o0,J3)
        for stage,f,settok,command in product((stages["SEATED"],stages["SWIMMING"]),
                (res["NONE"],res["DUPLICATE_TOKEN"],res["WRONG_STAGE"]),(token-1,token),(cmds["NONE"],cmds["ENTER_SEAT"])):
            # Add explicitly seat-local contact in every false composition. Several other axes are plausible.
            bad=out|{"stage":stage,"result":f,"seen_token":settok,"contacts":out["contacts"]|self.i["contacts"]["pelvis_seat"]}
            fi=inn|{"command":command,"token":0 if command==cmds["NONE"] else token+1}
            self.evaluate("mixed_seat_contact_cannot_be_presented_as_steady_swim_cue",prior,now,now,game,fi,bad,J3)
            self.raw("mixed_seat_only_raw_never_acts",game,fi,bad)
        i0,o0=call(seq+3,cmds["EXIT_WATER"],token)
        need(o0["sequence"]==seq+3 and o0["stage"]==stages["SWIMMING"] and o0["result"]==res["DUPLICATE_TOKEN"] and
             o0["phase_us"]!=out["phase_us"] and o0["seen_token"]==token,"duplicate command only visual phase progresses")
        n2=replace(now,visual_seq=seq+3)
        self.evaluate("new_sequence_duplicate_token_phase_not_cue",prior,n2,n2,game,i0,o0,J3)
        self.raw("new_sequence_duplicate_token_phase_not_action",game,i0,o0)
        i0,o0=call(seq+7,occupancy=99)
        need(o0["result"]==res["INVALID_FRAME"] and o0["sequence"]==seq+3,"official source refused invalid occupancy")
        self.evaluate("invalid_real_projection_never_quiet",prior,now,now,game,i0,o0,J3)
        # Give the exact quiet payload a synthetic contradictory ignored field without an authentic fresh producer.
        # This is an explicit non-proof: the toy predicate is not a full native input validator.
        self.evaluate("unattested_ignored_occupancy_is_at_most_fixed_toy_text",prior,now,now,game,inn|{"occupancy":99},out,INFO)
        self.evaluate("unattested_ignored_socket_vector_is_at_most_fixed_toy_text",prior,now,now,game,inn,
                      out|{"pelvis_seat":"synthetic_not_native_pose"},INFO)
        self.raw("unattested_ignored_value_raw_never_acts",game,inn|{"occupancy":99},out)
        self.model_limits["raw_ignored_during_toy_never_authority"]+=2
        # Negative and positive values at strict numeric J2 boundaries must follow the actual signed source.
        for depth,water in product((math.nextafter(1.03,-math.inf),1.03,math.nextafter(1.03,math.inf)),
                                   (math.nextafter(.66,-math.inf),.66,math.nextafter(.66,math.inf))):
            f=fe["fixture"](e,fe["Vec3"](0,-water,-9),-depth,tick=now.game_tick,upright=False,**gp)
            g=e["classify"](f,old["state"],{})
            prove=depth>1.03 and water>.66
            need(g["state"]["active"] is prove,"strict numeric signed gate")
            self.evaluate("j2_signed_depth_and_immersion_kept_even_with_quiet_visual",prior,now,now,g,inn,out,INFO if prove else J2)
        for delta in (-2,-1,1,2):
            f=fe["fixture"](e,fe["Vec3"](0,-.83,-9),-1.76,tick=now.game_tick+delta,upright=False,**gp)
            g=e["classify"](f,old["state"],{})
            need(g["status"]=="hold","actual role scoped J2 next tick exactly +1")
            self.evaluate("native_lesser_j2_history_gap_refuses_exact_quiet_visual",prior,now,now,g,inn,out,J2)
        clone=replace(now,visual_seq=now.game_tick)
        pre=replace(prior,sample=replace(prior.sample,visual_seq=now.game_tick-1))
        self.evaluate("forcing_equal_numbers_cannot_retitle_visual_sequence",pre,clone,clone,game,inn,out,J3)
        self.raw("equal_counter_crosswalk_is_never_raw_authority",game|{"state":game["state"]|{"tick":now.visual_seq}},inn,out)
        # Identical previous explicit packet still yields same text; a supplied current history suppresses repeats.
        self.evaluate("repeated_explicit_toy_values_not_a_persistent_journal",prior,now,now,game,inn,out,INFO)
        p=replace(prior,sample=now,visual_seen_token=out["seen_token"])
        self.evaluate("a_provided_same_tick_prior_suppresses_repeat",p,now,now,game,inn,out,HIST)

    def raw_is_inert(self):
        b=self.b
        class InertTest:
            def __getattribute__(self,field):
                raise RuntimeError("raw caller values are not consulted")
            def __iter__(self):
                raise RuntimeError("no iteration")
        for x in (InertTest(),None,{},[]):
            self.raw("raw_rejects_without_reading_arbitrary_placeholder",x,x,x)
        # construct valid-class but uninitialized local-only values; never native evidence.
        # The interface contract accepts completed dataclass fixtures, not unsafe manually allocated structs.
        empty_sample=object.__new__(b.DetachedSample)
        try:
            b.detached_toy_only(None,empty_sample,empty_sample,{},{},{})
        except AttributeError:
            self.model_limits["uninitialized_exact_python_record_not_a_supported_input"]=1
        else:
            raise ValueError("malformed exact-object boundary changed")
        self.raw("raw_safely_rejects_uninitialized_toy_type",empty_sample,{},{})

    def run(self):
        for index,role in enumerate(("local_player","local_npc")):
            self.new_holds(role,index)
        self.raw_is_inert()
        need(sum(self.t.values())>150 and sum(self.o.values())==sum(self.t.values()) and
             set(self.o)=={INFO,SCOPE,J2,J3,HIST,RAW},"multi-role outcome coverage")
        return {"tests":dict(self.t),"test_count":sum(self.t.values()),"outcomes":dict(self.o),
                "scope_examples":self.roles,"action_flags_always_false":len(self.actionfields),
                "raw_calls_ever_permitted":0,"toy_cue_is_only_fixed_static_text":True,
                "out_of_contract_model_limits":dict(self.model_limits)}

def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    v,b,e,fe,sim,i,f,p,scope=load()
    trials=Runs(v,b,e,fe,sim,i).run()
    print(json.dumps({
      "schema":"orom.lr113.swim-visual-boundary-independent/1",
      "status":"SCOPED_TOY_INFORMATION_ONLY_PASS__ACTUAL_PRODUCER_JOIN_AND_ACTIONS_HELD",
      "pins":{"author_manifest":MAN,"author_replay":REC,"author_files":f,"policy":POL,
              "independent_public_file_rehash":P,"public_commit":v.J3_COMMIT,"stock_anchor":v.J3_PARENT,
              "j2_author":v.J2_AUTH_SHA,"j2_source":v.J2_SHA,"j2_peer":v.J2_PEER_SHA,
              "public_5_total_bytes":sum(x["bytes"] for x in p["verified_files"].values())},
      "scope":scope,"independent":trials,
      "normal_limits":{"toy_only_ignores_non_predicate_fields_not_full_native_validator":True,
                       "no_executable_cue_no_movement_water_seat_camera_controls_effects_save":True,
                       "no_runtime_world_tick_or_actor_observed":True,
                       "source_history_no_live_replay_protection":True,"native_run":False,
                       "upstream_archive_historical_receipt_rerun":False,"stock_UI_or_other_lanes_edited":False,
                       "no_donor_CI_APK_device_or_paid_work":True}},
        sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))

if __name__=="__main__":
    try:
        main()
    except (ValueError,KeyError,AttributeError,TypeError,RuntimeError,OSError,subprocess.SubprocessError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        raise SystemExit(2)

