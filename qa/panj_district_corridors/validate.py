#!/usr/bin/env python3
"""Panj corridor fixture: validate planning shape; report, never grant, terrain/runtime acceptance."""
import argparse, hashlib, json, math, os, shutil, subprocess, tempfile
from pathlib import Path

SRC = Path(__file__).resolve().parent
PIN = "3865ebd288784983e529bf129bcb42704f5474de"
REGISTER = "docs/model-inventory/household-40-interiors/panj-village-building-register.json"
BLOCKERS = {"terrain","water_and_drainage","grade_and_final_carriageway","whole_pad_and_gate","streaming"}

def demand(good, msg):
    if not good:
        raise ValueError(msg)

def read(p):
    return json.loads(p.read_text())

def blob(path):
    data = path.read_bytes()
    return hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()

def inside(pt, bounds):
    return all(bounds[0][i] <= pt[i] < bounds[1][i] for i in range(2))

def sample_tasks(plan, bounds):
    points, prepared = [], {}
    thresholds = plan["screening_thresholds_only"]
    step = thresholds["sample_interval_m"]
    offset = thresholds["road_verge_offset_m"]
    demand(0 < step <= 2 and 4.5 <= offset <= 8, "too coarse or nonexistent verge sample")
    for c in plan["corridors"]:
        idx = c["id"]
        demand(idx not in prepared, "duplicate corridor ID")
        tie = c["tie_vertex_xyz"]
        x, z = tie[0], tie[2]
        relative = c["test_centerline_xz_offsets_from_tie_m"]
        demand(len(relative) > 2 and relative[0] == [0,0], f"{idx}: bad connection")
        xy = [(x+u,z+v) for u,v in relative]
        demand(all(inside(p,bounds) for p in xy[:-1]), f"{idx}: unmapped intermediate point")
        demand(c["opposite_arm"] in {"toward_increasing_z","toward_decreasing_z"}, f"{idx}: invalid arm")
        direction = 1 if c["opposite_arm"] == "toward_increasing_z" else -1
        edge_z = bounds[1 if direction > 0 else 0][1]
        demand(xy[-1][1] == edge_z and bounds[0][0]+offset <= xy[-1][0] < bounds[1][0]-offset,
               f"{idx}: centerline does not terminate at declared survey boundary")
        demand(c["tail_direction_after_current_boundary_xz"] == [0,direction], f"{idx}: wrong tail side")
        demand(c["tail_world_points"] is None and set(c["unmeasured_tail_blockers"]) == BLOCKERS,
               f"{idx}: invented or unmarked terrain beyond limit")
        samples, total, deflections = [], 0.0, []
        prev_tangent = None
        for a,b in zip(xy,xy[1:]):
            length = math.dist(a,b)
            demand(length > 2*step, f"{idx}: zero/degenerate segment")
            ux,uz = (b[0]-a[0])/length,(b[1]-a[1])/length
            if prev_tangent is not None:
                dot = sum(p*q for p,q in zip(prev_tangent,(ux,uz)))
                deflections.append(math.degrees(math.acos(min(1,max(-1,dot)))))
            prev_tangent = (ux,uz)
            n = math.ceil(length/step)
            # A last point exactly on a boundary is not measured, preserving
            # half-open extent rules; ±verge may leave the survey sooner.
            for j in range(n):
                t = j/n
                px,pz = a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t
                samples.append((total+t*length, (px,pz), len(points)))
                points.extend([(px,pz),(px-uz*offset,pz+ux*offset),(px+uz*offset,pz-ux*offset)])
            total += length
        prepared[idx] = (samples,total,xy,max(deflections))
    return points,prepared

def native(game,godot,points):
    with tempfile.TemporaryDirectory() as td:
        t = Path(td)
        (t/"game").mkdir()
        for f in ("rural_layout","shore","village_layout"):
            name = Path("game")/f"{f}.gd"
            shutil.copyfile(game/name,t/name)
        (t/"project.godot").write_text('config_version=5\n[application]\nconfig/name="Panj corridor screen"\n')
        (t/"sample_requests.json").write_text(json.dumps(points))
        shutil.copyfile(SRC/"read_native.gd",t/"read_native.gd")
        proc = subprocess.run([str(godot.resolve()),"--headless","--path",td,"--script","res://read_native.gd"],
          capture_output=True,text=True,check=False,timeout=70,
          env={**os.environ, "HOME":td, **{f"XDG_{k}_HOME":str(t/k.lower()) for k in ("CONFIG","DATA","CACHE")}})
        lines = [s for s in proc.stdout.splitlines() if s.startswith("PANJ_CORRIDOR_RAW=")]
        demand(proc.returncode==0 and len(lines)==1, proc.stdout+proc.stderr)
        return json.loads(lines[0].split("=",1)[1])

def pad_details(plan, registry):
    result = {}
    all_lots = set()
    for v, rules in plan["whole_village_reservations"].items():
        row = registry["villages"][v]
        plots = row["plots"]
        demand(len(plots)==rules["expected_lots"]==20, f"{v}: not a whole village")
        demand(len(row["arteries"])==2 and row["width_m"]>=5.5, f"{v}: registered access was lost")
        rects = []
        gate_offset=[]
        for p in plots:
            x,z = p["lot_local_xz_m"]; w,l = p["lot_size_m"]
            ident = p["house_id"]
            demand(ident not in all_lots and w>0 and l>0, f"{v}: bad lot {ident}")
            all_lots.add(ident)
            demand(p["road_center_z_m"] in row["arteries"], f"{v}: no valid lane for {ident}")
            lot=[x-w/2,z-l/2,x+w/2,z+l/2]
            gx,gz=p["gate_local_xz_m"]
            demand(lot[0]<=gx<=lot[2] and math.isclose(gz,lot[1 if p["road_center_z_m"]<z else 3]),f"{v}: misplaced gate {ident}")
            demand(abs(gz-p["road_center_z_m"])>row["width_m"]/2,f"{v}: gate intrudes on street {ident}")
            gate_offset.append(abs(gz-p["road_center_z_m"])-row["width_m"]/2)
            for other in rects:
                demand(max(other[0],lot[0])>=min(other[2],lot[2]) or max(other[1],lot[1])>=min(other[3],lot[3]),f"{v}: overlapping residential lots at {ident}")
            rects.append(lot)
        x0,z0,x1,z1 = map(lambda i: (min if i<2 else max)(r[i] for r in rects),range(4))
        m = rules["outer_verge_each_edge_m"]
        rx0,rz0,rx1,rz1 = x0-m-rules["lane_mouth_extra_west_m"],z0-m,x1+m+rules["east_future_services_depth_m"],z1+m
        gx,gz = rules["local_entry_street_gate_only"]
        demand(rx0<gx<x0 and gz in row["arteries"],f"{v}: local gate doesn't meet lane")
        school = None
        if "planning_school_lot_wh_m" in rules:
            w,l = rules["planning_school_lot_wh_m"]
            school=[x1+7,row["width_m"]/2+4,x1+7+w,row["width_m"]/2+4+l]
            demand(school[2]<rx1 and rz0<school[1]<school[3]<rz1,f"{v}: school placeholder doesn't fit")
        result[v]={
            "lot_count":len(plots),"lot_ids":[p["lot_id"] for p in plots],
            "lot_extents_local_m":[x0,z0,x1,z1],"reservation_local_m":[rx0,rz0,rx1,rz1],
            "reservation_width_depth_m":[rx1-rx0,rz1-rz0],"street_width_m":row["width_m"],
            "artery_local_z_m":row["arteries"],"local_entry_gate_xz_m":[gx,gz],
            "lot_gates_checked_in_local_plan":len(gate_offset),
            "gate_to_carriageway_edge_local_offset_m":[min(gate_offset),max(gate_offset)],
            "planned_west_connector_line_xz_m":[[gx,gz],[gx,row["arteries"][-1]]],
            "unbuilt_school_reserved_local_m":school,
            "world_anchor":None,"pad_terrain_status":"UNMEASURED",
            "required_tests":["whole-reservation topographic grid","water/drainage and setbacks","walkable house gates to both streets","turning and emergency access","school service and safe pedestrian access where reserved"]}
    demand(len(all_lots)==40,"cross-village duplicate/missing lot")
    return result

def evaluate(c, loaded, raw, prep, target, t):
    samples, length, xy, deflection = prep
    socket = c["tie_vertex_xyz"]
    suffix = raw["roads"][c["tie_road"]]
    demand(socket in suffix, f'{c["id"]}: tie no longer matches native road vertex')
    surveyed_end = loaded["route_landmarks"][c["survey_landmark"]]
    end_xyz=surveyed_end["xyz"]
    demand(end_xyz in (suffix[0],suffix[-1]),f'{c["id"]}: route baseline endpoint differs')
    if end_xyz == suffix[0]: suffix=list(reversed(suffix))
    i = suffix.index(socket)
    old = surveyed_end["shortest_3d_road_m"]-sum(math.dist(a,b) for a,b in zip(suffix[i:],suffix[i+1:]))
    demand(0 < old < target, f'{c["id"]}: wrong old road distance')
    grades, hits = [], {}
    null_center=null_verge=0
    y_values=[]
    min_road=min_water=math.inf
    prev = None
    def mark(key,obj):
        if key not in hits: hits[key]={"count":0,"first":obj}
        hits[key]["count"]+=1
    for s, xz, q in samples:
        pt = raw["samples"][q]
        if pt is None:
            null_center += 1; prev=None
        else:
            y_values.append(pt["y"])
            if prev and prev[0]>=t["socket_tie_probe_ignore_m"]:
                grade = abs(pt["y"]-prev[1])/(s-prev[0]); grades.append(grade)
                if grade > t["road_center_grade_limit"]:mark("raw_center_grade_over_planning_threshold",{"at_xz":xz,"grade_percent":round(grade*100,2)})
            prev=(s,pt["y"])
        for k in range(3):
            probe = raw["samples"][q+k]
            if probe is None:
                if k: null_verge+=1
                continue
            w = probe["water_y"]
            if probe["surface"]=="water" or (w is not None and probe["y"]-w < 0.12):mark("wet_probe",{"center_at_xz":xz,"verge_index":k})
            wd = probe["stream_distance_m"]
            min_water = min(min_water,wd)
            if wd < t["water_buffer_m"]:mark("stream_buffer_probe",{"center_at_xz":xz,"verge_index":k,"stream_distance_m":round(wd,2)})
            if s >= t["socket_tie_probe_ignore_m"]:
                rd=probe["road_distance_m"]; min_road=min(min_road,rd)
                if rd<t["existing_carriageway_clearance_m"]:
                    mark("near_existing_motor_or_footway",{"center_at_xz":xz,"verge_index":k,"road_distance_m":round(rd,2)})
        for lm in raw["preserved_landmarks"]:
            d=math.dist(xz,lm["xz"])
            if d<t["landmark_clearance_m"]:
                mark("near_preserved_landmark",{"at_xz":xz,"landmark_id":lm["id"],"distance_m":round(d,2)})
        if inside(xz,raw["legacy_bounds"]):
            mark("legacy_site_footprint_overlap",{"at_xz":xz})
    unknown = target-old-length
    demand(unknown > 0,"proposed endpoint falsely claimed inside measured extent")
    return {
        "id":c["id"],"arm":c["opposite_arm"],"status":"HOLD_UNSURVEYED_TAIL_AND_NO_BUILT_ROAD",
        "authored_tie_xyz":socket,"existing_route_to_tie_3d_m":round(old,2),
        "test_window_nominal_centerline_xz_m":round(length,2),
        "nominal_budget_from_tie_m":round(target-old,2),
        "nominal_tail_budget_after_boundary_m":round(unknown,2),
        "tail_budget_limit":"Planning budget only. Existing source length 3D, proposed leg XZ; grade, curves and true 3D length of the new road do not exist.",
        "test_window_centerline_xz":xy,
        "in_bounds_test_window":{"sample_stations":len(samples),"unmeasured_center_stations":null_center,"unmeasured_verge_probes":null_verge,
          "raw_ground_y_range_m":[round(min(y_values),2),round(max(y_values),2)],"max_raw_center_grade_percent":round(max(grades)*100,2),
          "minimum_existing_track_offset_after_junction_m":round(min_road,2),"minimum_stream_center_distance_m":round(min_water,2),
          "maximum_polyline_heading_change_deg_not_turn_design":round(deflection,2),"screening_flags":hits},
        "tail_world_coordinates":None,"future_gate_world_coordinates":None,
        "missing_before_production":c["unmeasured_tail_blockers"]
    }

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--game",required=True,type=Path); ap.add_argument("--godot",required=True,type=Path)
    ap.add_argument("--survey",required=True,type=Path); ap.add_argument("--plan",default=SRC/"corridors.json",type=Path); ap.add_argument("--out",type=Path)
    a=ap.parse_args()
    plan,previous=read(a.plan),read(a.survey)
    demand(plan["schema_version"]==1 and plan["status"]=="feature_only_no_world_transforms","invalid planning status")
    demand(plan["reference_pin"]==previous["reference_pin"]==PIN, "wrong source pin")
    for f,sha in previous["local_file_blob_ids"].items():
        demand(blob(a.game/f)==sha,f"{f}: reference blob mismatch")
    demand(all(k in previous["local_file_blob_ids"] for k in (REGISTER,"game/rural_layout.gd","game/world_stream.gd","game/shore.gd","game/village_layout.gd")), "reference files missing")
    demand(plan["village_to_arm"]==plan["future_gate_world_xyz"]=={"yozgand":None,"debland":None}, "cannot assign a village or gate yet")
    target=plan["target_gate_road_m"]
    demand(target==3000 and 0<plan["distance_tolerance_m_for_future_review"]<=150, "not the requested scale")
    t=plan["screening_thresholds_only"]
    bounds=previous["district_xz_boundary_m"]
    pads=pad_details(plan,read(a.game/REGISTER))
    demand(set(pads)=={"yozgand","debland"} and pads["debland"]["unbuilt_school_reserved_local_m"] is not None, "loss of a requested village or school placeholder")
    points,prepared=sample_tasks(plan,bounds)
    demand({c["opposite_arm"] for c in plan["corridors"]}=={"toward_increasing_z","toward_decreasing_z"},"not opposite arms")
    hub_z=previous["vehicle_route_origin_school_west_bypass_xyz"][2]
    demand(all((c["tie_vertex_xyz"][2]>hub_z)==(c["opposite_arm"]=="toward_increasing_z") for c in plan["corridors"]),"wrong side relative to civic hub")
    raw=native(a.game,a.godot,points)
    demand(raw["bounds"]==bounds and len(raw["samples"])==len(points),"terrain source or sample count mismatch")
    reports=[evaluate(c,previous,raw,prepared[c["id"]],target,t) for c in plan["corridors"]]
    r={
        "reference_pin":PIN,"status":"PASS_FEATURE_ONLY_SCHEMA_AND_SURVEY__HOLD_PRODUCTION",
        "current_bounds_xz_half_open":bounds,"common_route_origin_xyz":previous["vehicle_route_origin_school_west_bypass_xyz"],
        "road_target_per_arm_m":target,"query_limit":"Existing source terrain VALID ONLY inside streamed rectangle. Never call analytic terrain beyond old limits as a survey. Old alignments and landmarks remain in place.",
        "village_arm_and_gate_assignments":None,"options":reports,"whole_village_reservations":pads,
        "production_gates":["choose and survey tails in actual new terrain incl. both banks and groundwater","fit both whole village pads with access and verify all 40 gates","verify dry routes and 3D travel lengths, no overlap with old protected uses","prove old and new terrain seam, streaming, collision and resident/device budgets without loading entire district"]
    }
    js=json.dumps(r,indent=2,ensure_ascii=False)
    print(js)
    if a.out:a.out.write_text(js+"\n")

if __name__=="__main__":
    main()
