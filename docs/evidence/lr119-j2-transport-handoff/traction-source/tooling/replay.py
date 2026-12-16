"""Deterministic detached source + arithmetic + inert reader + receipt checks."""
import argparse
import copy
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

HERE=Path(__file__).resolve().parent
ROOT=HERE.parent
sys.path.insert(0,str(HERE))
from traction_receipt import (SCHEMA, STOCK, SURFACES, ANCHORS, LIMITS, Refusal, need, sample,
                              reduce_case, add, matvec, HZ, SETTLE, HOLD)
from stock_equations import TREE, CAR, objects, facts, table
from inert_reader import replay, Reader, fake_world

GD=ROOT/"additive/qa/lr116/traction_observer.gd"
PARSER_PINS={
    "gdscript.lark":"0d006ffdce0eec4c47f6356c215445fd142029d694e9245614ed8803fcd9d2e5",
    "gdscript_indenter.py":"c20fdc6197d4e413ed1f3dd38641bda6059230900b395d8b973e4e33daa1ac07",
    "parser.py":"7f38c7c2d4b1b95f404faf114ab2647835440e71f3d0956a176265c0ed78661a",
}
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def parse(gdtoolkit):
    folder=gdtoolkit/"gdtoolkit/parser"
    for filename,expected in PARSER_PINS.items():
        need(digest(folder/filename)==expected,"grammar_pin_"+filename)
    sys.path.insert(1,str(gdtoolkit))
    from lark import Lark
    from gdtoolkit.parser.gdscript_indenter import GDScriptIndenter
    grammar=Lark.open(str(folder/"gdscript.lark"),parser="lalr",start="start",
                      postlex=GDScriptIndenter(),maybe_placeholders=False,cache=False,regex=True)
    return grammar.parse(GD.read_text(encoding="utf-8")+"\n")


def f32(value):
    return struct.unpack("<f",struct.pack("<f",value))[0]


def one_template(reader,phase,surface,touch):
    g=fake_world(phase,surface,touch)
    row=reader.call("_read_after_products",g)
    need(row.get("schema")==SCHEMA,"translation_contract")
    return row


def pose(row,position,axes=None,clamp_float=False):
    if axes is None:
        axes=((1.,0.,0.),(0.,1.,0.),(0.,0.,1.))
    v=lambda xs:[f32(x) if clamp_float else x for x in xs]
    row["position"]=v(position)
    row["basis"]=[v(a) for a in axes]
    for patch,anchor in zip(row["patches"],ANCHORS):
        loc=add(anchor,(0.,patch["compression"]-.98,0.))
        patch["point"]=v(add(position,matvec(axes,loc)))


def synthetic(reader,surface,touch=False,release=False):
    """Inert wire examples, not an attempt to simulate the driving dynamics."""
    template={s:one_template(reader,s,surface,touch) for s in ("driver","exiting","parked")}
    phases=[("power",120),("coast",30),("brake",90)]
    if release: phases.append(("release",8))
    phases += [("exiting",66),("parked",SETTLE+HOLD+1)]
    rows=[]
    s=0.
    for phase,n in phases:
        for i in range(n):
            role=phase if phase in ("exiting","parked") else "driver"
            row=copy.deepcopy(template[role])
            row["tick"]=2000+len(rows)
            v={"power":.05*i,"coast":6.-.01*i,"brake":max(0.,5.70-.08*i)}.get(phase,0.)
            power=phase=="power";brake=phase=="brake"
            if role=="driver":
                row["pedals"]=[power and not touch,power and touch,brake and not touch,brake and touch,False,False]
                row["command"]=[float(power),0.,float(brake)]
                row["request"]=list(row["command"])
            row["velocity"]=[0.,0.,-v]
            row["stock_forward"]=v
            pose(row,(0.,.65,-s))
            for patch in row["patches"]:patch["spin"]=-s/.44
            rows.append(row)
            s+=v/HZ
    return rows


def exercises(parsed,mark):
    reader=Reader(parsed)
    reader.globals["NATIVE_RECEIPT_SHA256"]="INERT_WALKER_ONLY"
    rows=None
    for i,surf in enumerate(SURFACES):
        trace=synthetic(reader,surf,touch=i==1,release=i==2)
        if not i:rows=trace
        data=reduce_case(trace)
        mark("synthetic_one_surface_"+surf,data["surface"]==surf and data["limits"]==LIMITS
             and data["status"]=="HOLD_UNAUTHENTICATED_DATA_ONLY")
        mark("synthetic_stationary_"+surf,data["stationary"]["interval_count"]==600 and
             data["stationary"]["duration_s"]==10. and data["settle"]["duration_s"]==2.
             and data["stationary"]["path_m"]==0. and data["stationary"]["max_excursion_m"]==0.)
        mark("synthetic_brake_"+surf,math.isclose(data["brake_first_observed_below_0_08"]["observed_after_s"],71/60.)
             and data["brake_first_observed_below_0_08"]["path_m"]>0.
             and all(data["historical_staged_comparators_only"].values()))
        mark("synthetic_input_"+surf,data["pedal_frame_counts"]==(
            {"W":0,"Space":0,"accelerate":120,"brake":90} if i==1 else {"W":120,"Space":90,"accelerate":0,"brake":0}))
        mark("synthetic_separate_release_"+surf,(data["post_brake_release"] is not None)==(i==2))
        mark("synthetic_patch_motion_"+surf,all(math.isclose(t,data["power"]["path_m"])
             for t in data["power"]["integrated_patch_motion_proxy_m"].values()))
    # Verify a family of non-planar poses, including nonuniform compression,
    # far-world coordinates and signed lateral velocities, rounded as float32.
    count=0
    for yaw in (-2.3,-.9,0.,.47,1.57,2.8):
        for pitch in (-.4,0.,.2):
            for roll in (-.22,.0,.24):
                for at in ((0.,.65,0.),(-180.,43.,1100.),(-1200.,22.,2450.)):
                    r=copy.deepcopy(rows[10])
                    y,c=math.sin(yaw),math.cos(yaw)
                    s,t=math.sin(pitch),math.cos(pitch)
                    f,h=math.sin(roll),math.cos(roll)
                    ry=((c,0.,-y),(0.,1.,0.),(y,0.,c))
                    rx=((1.,0.,0.),(0.,t,s),(0.,-s,t))
                    rz=((h,f,0.),(-f,h,0.),(0.,0.,1.))
                    axes=[matvec(ry,matvec(rx,a)) for a in rz]
                    for patch,d in zip(r["patches"],(.14,.087,.112,.21)):patch["compression"]=d
                    r["velocity"]=list(matvec(axes,(.3,0.,-.4)))
                    pose(r,at,axes,True)
                    one=sample(r)
                    need(abs(one["lateral"]-.3)<1e-6 and one["fit_error"]<.001,"coherence_grid")
                    count+=1
    mark("synthetic_162_oriented_irregular_suspension_poses",count==162)

    def refuse(name,call,reason):
        try:
            call()
        except Refusal as err:
            mark("reject_"+name,str(err)==reason)
            return
        raise ValueError("unexpected_accept_"+name)

    def mutate(name,path,value,reason):
        r=copy.deepcopy(rows[3])
        node=r
        for step in path[:-1]:node=node[step]
        node[path[-1]]=value
        refuse(name,lambda:sample(r),reason)
    for key,value,reason in [
        ("stock","other","not_observation"),("slot",False,"wrong_vehicle"),("vehicle","bogiston_pickup","wrong_vehicle"),
        ("hz",30,"physics_clock"),("tick",1.25,"physics_clock"),("lineage",["1"]*11,"lineage"),
        ("engine",1,"occupancy"),("seat",True,"occupancy"),("phase","network","occupancy"),
        ("pedals",[1,False,False,False,False,False],"pedal_flags"),("command",[0,0,0],"driver_input"),
        ("request",[1,0,1],"driver_input"),("vehicle_rain",.1,"unexplained_beach_weather_write"),
        ("vehicle_wetness",.77,"unexplained_beach_weather_write"),("position",[0,1],"vector_arity"),
        ("basis",[[1,0,0],[0,1,0],[0,0,-1]],"not_right_handed_rigid_basis"),
        ("velocity",[0,False,0],"nonfinite_or_non_numeric"),("steering",math.inf,"nonfinite_or_non_numeric"),
        ("stock_forward",math.nan,"nonfinite_or_non_numeric"),("patches",[],"wheel_count"),
        ("angular",[10**1000,0,0],"nonfinite_or_non_numeric"),("extra",42,"row_schema")]:
        mutate(key,[key],value,reason)
    for n,bad_id in enumerate(("01","-0","0","-9223372036854775809","9223372036854775808","+17"," 17","١٧")):
        mutate("lineage_label_"+str(n),["lineage",0],bad_id,"lineage")
    mutate("oversteer",["steering"],.6,"steering_out_of_stock_range")
    for i in range(4):
        for key,value,reason in [
            ("hit",False,"missing_or_untyped_contact"),("hit",1,"missing_or_untyped_contact"),
            ("point",[0.,0.,math.inf],"nonfinite_or_non_numeric"),
            ("point",[0.,0.,0.],"inconsistent_six_stock_patch_pairs"),
            ("spin",math.nan,"nonfinite_or_non_numeric"),("surface","water","unsupported_surface"),
            ("surface","ground","mixed_wheel_surfaces"),
            ("compression",-.12,"unresolved_compression"),("compression",.46,"unresolved_compression")]:
            mutate("wheel_"+str(i)+"_"+key+"_"+repr(value),["patches",i,key],value,reason)
    r=copy.deepcopy(rows[1])
    r["patches"]=[r["patches"][i] for i in (1,0,3,2)]
    refuse("mirror_index",lambda:sample(r),"patch_orientation_out_of_phase")
    r=copy.deepcopy(rows[1])
    for p in r["patches"]:p["point"][0]+=.4
    refuse("all_four_stale_offsets",lambda:sample(r),"patch_position_out_of_phase")
    r=copy.deepcopy(rows[6])
    r["patches"][0]["compression"]+=.03
    refuse("partial_stale_compression",lambda:sample(r),"inconsistent_six_stock_patch_pairs")
    for key,change,reason in [
        ("repeated",lambda r:r.update(tick=2001),"gap_or_reused_frame"),
        ("skip",lambda r:r.update(tick=2003),"gap_or_reused_frame"),
        ("other_context",lambda r:r["lineage"].__setitem__(0,"912"),"context_changed"),
        ("new_surface",lambda r:[p.update(surface="ground") for p in r["patches"]],"surface_changed"),
        ("whole_body_jump",lambda r:pose(r,(20.,.65,8.)),"position_discontinuity"),
        ("throttle_brake_overlap",lambda r:(r["pedals"].__setitem__(2,True),
          r["request"].__setitem__(2,1),r["command"].__setitem__(2,1)),"driver_input"),
        ("reverse",lambda r:r["pedals"].__setitem__(4,True),"driver_input"),
        ("reverse_selected",lambda r:r["pedals"].__setitem__(5,True),"driver_input")]:
        altered=rows[:]
        altered[2]=copy.deepcopy(altered[2]);change(altered[2])
        refuse(key,lambda:reduce_case(altered),reason)
    refuse("missing_power",lambda:reduce_case(rows[120:]),"case_sequence")
    refuse("short_power",lambda:reduce_case(rows[119:]),"short_motion_window")
    refuse("first_hold_not_complete",lambda:reduce_case(rows[:-1]),"require_first_2s_settle_plus_full_10s")
    refuse("unbounded_trace",lambda:reduce_case([{}]*7202),"invalid_case_size")
    wrong=copy.deepcopy(rows)
    wrong[240]["command"]=[0.,0.,0.]
    refuse("exit_brake_unset",lambda:reduce_case(wrong),"injected_or_unexpected_pedal")
    wrong=copy.deepcopy(rows)
    wrong[-1]["pedals"][0]=True
    refuse("pedal_in_park",lambda:reduce_case(wrong),"injected_or_unexpected_pedal")
    wrong=copy.deepcopy(rows)
    for x in wrong[240:244]:
        x.update(phase="driver",request=[0.,0.,1.],pedals=[False,False,True,False,False,False])
    refuse("short_exit",lambda:reduce_case(wrong),"incomplete_stock_exit_transition")
    # Negative outcomes are retained rather than incorrectly counted as bad data.
    bad=copy.deepcopy(rows)
    for x in bad[150:240]:
        x["velocity"][2]=-max(abs(x["velocity"][2]),.14)
        x["stock_forward"]=abs(x["velocity"][2])
    data=reduce_case(bad)
    mark("negative_braking_outcome_retained",data["brake_first_observed_below_0_08"] is None
         and not data["historical_staged_comparators_only"]["speed_final_below_0_08"])
    bad=copy.deepcopy(rows)
    for n,x in enumerate(bad[-601:]):
        pose(x,(min(n,600-n)*.02/300.,.65,x["position"][2]))
        x["velocity"][0]=.004 if n<300 else -.004
    data=reduce_case(bad)
    mark("out_and_back_not_hidden_by_net_displacement",data["stationary"]["net_endpoint_drift_m"]==0.
         and math.isclose(data["stationary"]["max_excursion_m"],.02)
         and math.isclose(data["stationary"]["path_m"],.04))
    bad=copy.deepcopy(rows)
    bad[-310]["velocity"][1]=.01
    data=reduce_case(bad)
    mark("peak_equality_is_not_below",not data["historical_staged_comparators_only"]["parked_peak_below_0_01"])
    bad=copy.deepcopy(rows)
    for n,x in enumerate(bad[-601:]):
        pose(x,(n*.02/600.,.65,x["position"][2]))
        x["velocity"][0]=.002
    data=reduce_case(bad)
    mark("drift_failure_retained",not data["historical_staged_comparators_only"]["parked_net_below_0_015"]
         and data["historical_staged_comparators_only"]["parked_peak_below_0_01"])
    return count


def main():
    cli=argparse.ArgumentParser()
    cli.add_argument("--stock-git",required=True,type=Path)
    cli.add_argument("--parser-dir",required=True,type=Path)
    args=cli.parse_args()
    tracks={"source":[],"equations":[],"inert_gd_tree":[],"reducer":[]}
    all_names=set()
    def group(name):
        def mark(label,ok):
            need(ok,"check_failed_"+label)
            need(label not in all_names,"duplicate_check_"+label)
            all_names.add(label);tracks[name].append(label)
        return mark
    stock,files=objects(args.stock_git.resolve(),group("source"))
    facts(stock,group("source"))
    model=table(stock["game/vehicle.gd"],group("equations"))
    parsed=parse(args.parser_dir.resolve())
    replay(parsed,group("inert_gd_tree"))
    geometry_count=exercises(parsed,group("reducer"))
    data={
      "schema":"orom.lr116.traction.source-replay/1",
      "result":"PASS_SOURCE_AND_INERT_CONTROLS_ONLY__NATIVE_AND_ORDINARY_OBSERVATION_HOLD",
      "stock":STOCK,"stock_tree":TREE,"vehicle_blob":CAR,"pinned_sources":files,
      "rehashed_git_blobs":len(stock),"stock_game_gd_files_scanned":82,
      "standalone_parse":"gdtoolkit 4.5.0 grammar, Lark syntax only; no engine, no typechecking",
      "parser_pins":PARSER_PINS,"additive_script_sha256":digest(GD),
      "named_checks":sum(map(len,tracks.values())),"check_counts":{k:len(v) for k,v in tracks.items()},
      "checks":tracks,"separate_inert_float32_pose_cases":geometry_count,
      "measurement_limits":LIMITS,"illustrative_arithmetic":model,
      "native_observations":0,"driver_sessions":0,"media":0,
      "surface_holds":{s:"NO_AUTHORIZED_CAPTURE" for s in SURFACES},
      "wet_hold":"NO_BEACH_WETNESS_WRITER_IDENTIFIED__HYPOTHETICAL_ONLY",
    }
    print(json.dumps(data,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
