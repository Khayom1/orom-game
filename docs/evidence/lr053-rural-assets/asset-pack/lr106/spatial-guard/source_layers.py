"""Derive fixed LR106 spatial records from pinned stock and frozen proposals."""
import json
import math
import re
from spatial_math import EPS,bounds,hull,obb,pitched_frame,prism_points,rect,yaw_pt

NUM=r"[-+]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)"
classes=("stock_geometry","historical_reservation","source_proposal","withdrawn_regression")
DEG=math.pi/180


def require(ok,message):
    if not ok: raise ValueError(message)


def rx(text,pattern):
    result=re.search(pattern,text,re.M|re.S)
    require(result is not None,"pinned source grammar drift: "+pattern[:128])
    return result


def scalar(text,name):
    return float(rx(text,r"^const "+name+r"\s*:?=\s*("+NUM+r")\s*$")[1])


def nums(text,n):
    result=tuple(map(float,re.findall(NUM,text)))
    require(len(result)==n,"pinned source vector arity")
    return result


def vectors(text,k=3):
    return tuple(nums(v,k) for v in re.findall(r"Vector"+str(k)+r"\(([^()]*)\)",text))


def vec(text,name,k=3,kind=None):
    return nums(rx(text,r"^const "+name+r"\s*:?=\s*"+(kind or "Vector"+str(k))+r"\(([^()]*)\)")[1],k)


def xz(p):
    return (p[0],p[2])


def rows(reg):
    return sorted(reg,key=lambda r:r["id"])


class Registry:
    def __init__(self): self.data={}

    def new(self,i,classification,refs,kind):
        require(i not in self.data and classification in classes,"duplicate/invalid immutable record "+i)
        self.data[i]={"id":i,"class":classification,"sources":list(refs),"kind":kind,"parts":[]}
        return self.data[i]["parts"]  # no authority or ownership grants

    @staticmethod
    def part(parts,name,xz_,kind="polygon",y=None,radius=0.,fidelity="exact_projection"):
        require(name not in {p["id"] for p in parts},"duplicate part "+name)
        p={"id":name,"shape":kind,"xz":tuple(xz_),"y":y,"fidelity":fidelity}
        if kind=="capsule": p["radius"]=radius
        parts.append(p)

    def box(self,parts,name,lo,hi,origin=(0.,0.,0.),yaw=0.,fidelity="exact_upright_prism"):
        xyz=tuple(prism_points(lo,hi))
        self.part(parts,name,hull(yaw_pt(xz(p),xz(origin),yaw) for p in xyz),
                  y=(lo[1]+origin[1],hi[1]+origin[1]),fidelity=fidelity)

    def loose(self,parts,name,lo,hi,fidelity="protected_planar_extent"):
        self.part(parts,name,rect(lo,hi),fidelity=fidelity)

    def fit(self,parts,name,points,fidelity="projected_shape_and_y_envelope"):
        p=tuple(points)
        self.part(parts,name,hull(xz(q) for q in p),y=(min(q[1] for q in p),max(q[1] for q in p)),fidelity=fidelity)

    def caps(self,parts,name,p,radius,fidelity="closed_swept_capsule"):
        require(radius>0 and len(p)>=2,"invalid source capsule")
        for j,(a,b) in enumerate(zip(p,p[1:])):
            require(math.dist(a,b)>EPS,"duplicate adjacent route point")
            self.part(parts,f"{name}_{j:02d}",(a,b),"capsule",radius=radius,fidelity=fidelity)

    def loop(self,parts,c,axis,straight,radius,halfwidth):
        # Chord capsule radius + arc sagitta encloses exact circular centreline band.
        steps=36
        band=halfwidth+radius*(1-math.cos(math.pi/(steps*2)))
        def poli(turn,end):
            p=[]
            for j in range(steps+1):
                q=turn+math.pi*j/steps
                b=(radius*math.cos(q),end+radius*math.sin(q))
                if axis=="x": b=(b[1],b[0])
                p.append((c[0]+b[0],c[1]+b[1]))
            return p
        north=poli(0,straight); south=poli(math.pi,-straight)
        self.caps(parts,"arc_one",north,band,"exact_arc_outer_bound_by_chord_sagitta")
        self.caps(parts,"arc_two",south,band,"exact_arc_outer_bound_by_chord_sagitta")
        self.caps(parts,"straight_east",[south[-1],north[0]],halfwidth)
        self.caps(parts,"straight_west",[north[-1],south[0]],halfwidth)


def stock_layers(g,s):
    village=s["village_layout"]; rural=s["rural_layout"]; settle=s["settlement"]
    require("node.rotation.y = -PI/2 if center.x<site_center.x else PI/2" in settle,"stock shell frame changed")
    require("Vector3(0,-.15,-.9),Vector3(12.5,.30,12.7)" in settle and "Vector3(x,.15,z),Vector3(1.35,.30,3.4)" in settle,"stock shell/garden geometry changed")
    require("Vector3(0,180,Rural.BOUNDS.end.y)" in s["main"],"district edge source changed")
    center=vec(village,"CENTER",2); level=scalar(village,"LEVEL")
    houses=re.findall(r'\{"id":"([^"]+)".*?"center":Vector2\(([^()]*)\)',village)
    require(len(houses)==3,"stock Sarband home count")
    groups=[("sarband",center,level,houses,("teahouse",vec(village,"COMMUNITY",2)))]
    places=rx(rural,r"const VILLAGES := \[(.*?)\n\]")[1]
    for m in re.finditer(r'"id":"([^"]+)","name":"[^"]+","center":Vector2\(([^()]*)\),"level":('+NUM+r').*?"homes":\[(.*?)\]\s*,\s*"community":Vector2\(([^()]*)\),"service":"([^"]+)"',places,re.S):
        h=re.findall(r'\{"id":"([^"]+)".*?"center":Vector2\(([^()]*)\)',m[4])
        require(len(h)==3,"stock rural home count")
        groups.append((m[1],nums(m[2],2),float(m[3]),h,(m[6],nums(m[5],2))))
    require([v[0] for v in groups]==["sarband","bogiston","chashmasor"],"stock settlement site bindings")
    for name,c,y,homes,service in groups:
        src=("settlement","village_layout" if name=="sarband" else "rural_layout")
        for key,raw in homes:
            p=nums(raw,2); part=g.new(key,"stock_geometry",src,"existing_house_and_apron")
            o=(p[0],y,p[1]); yaw=-math.pi/2 if p[0]<c[0] else math.pi/2
            g.box(part,"actual_floor",(-6.25,-.3,-7.25),(6.25,0,5.45),o,yaw)
            g.box(part,"garden_roof_paving_guard",(-8.42,-.3,-11.8),(8.42,4.65,11.3),o,yaw,"conservative_existing_home_envelope")
        key,p=service; part=g.new(key if name=="sarband" else name+"_service","stock_geometry",src,"existing_community_building")
        o=(p[0],y,p[1]); yaw=-math.pi/2 if p[0]<c[0] else math.pi/2
        g.box(part,"actual_floor",(-6.25,-.3,-7.25),(6.25,0,5.45),o,yaw)
        g.box(part,"courtyard_and_roof_guard",(-7.5,-.3,-9.5),(7.5,4.65,6.0),o,yaw,"conservative_service_envelope")
        if name=="sarband":
            g.loop(g.new("sarband_loop","stock_geometry",("village_layout","shore"),"existing_gravel_loop"),
                   c,"z",scalar(village,"ROAD_END"),scalar(village,"ROAD_RADIUS"),scalar(village,"ROAD_HALF_WIDTH"))
            a=nums(rx(village,r"clampf\(z,([^()]*)\)")[1],2)
            g.caps(g.new("sarband_south_approach","stock_geometry",("village_layout","shore"),"existing_graded_approach"),"carriageway",[(0.,a[0]),(0.,a[1])],2.9)
        else:
            require("maxf(absf(z-c.y)-26.0,0.0)).length()-12.0)" in rural and "Vector3(loop,float(site.level),3.0)" in rural,"rural road loop constants changed")
            g.loop(g.new(name+"_loop","stock_geometry",("rural_layout",),"existing_gravel_loop"),c,"z",26.,12.,3.)
    shore=s["shore"]
    g.loop(g.new("shore_track","stock_geometry",("shore",),"existing_gravel_track"),(0.,scalar(shore,"TRACK_Z")),"x",
           scalar(shore,"TRACK_END"),scalar(shore,"TRACK_RADIUS"),2.9)
    camp=g.new("shore_camp","stock_geometry",("shore",),"existing_cabin_camp")
    require("x > -21 and x < 11 and z > 14.5 and z < 27" in shore,"camp footprint changed")
    g.loose(camp,"camp",( -21.,14.5),(11.,27.))
    require("Vector3(0,_shore_height(0,8)+0.1,8)" in s["main"],"ordinary shore start changed")
    g.loose(g.new("shore_stock_spawn","stock_geometry",("main","shore"),"existing_spawn_reservation"),"staging_space",(-4.3,3.),(4.3,11.))
    route_count=0
    for const in ("BASE_ROADS","RIDGE_ROADS","HIGHLAND_ROADS"):
        seq=rx(rural,r"^const "+const+r" := \[(.*?)\n\]")[1]
        for key,w,p in re.findall(r'\{"id":"([^"]+)".*?"width":('+NUM+r'),"points":\[(.*?)\]\}',seq,re.S):
            part=g.new("road_"+key,"stock_geometry",("rural_layout",),"existing_walkway" if key in ("highland_walk","ridge_footpath") else "existing_surveyed_road")
            g.caps(part,"surveyed_lane",[xz(q) for q in vectors(p)],float(w)); route_count+=1
    require(route_count==7,"stock surveyed road count")
    stream=vectors(rx(rural,r"^const STREAM := \[(.*?)\nconst")[1])
    require(len(stream)==20,"stock stream points")
    g.caps(g.new("rural_stream","stock_geometry",("rural_layout",),"existing_channel"),"exact_water_channel",
           [xz(q) for q in stream],scalar(rural,"STREAM_HALF_WIDTH"))
    bd=rx(rural,r"^const BRIDGES := \[(.*?)\n\]")[1]; bridge=s["rural_bridge"]
    require(all(x in bridge for x in ("Basis(right,forward.cross(right).normalized(),forward)",
      "Vector3(7.6,.44,length)","Vector3(.40,1.12,length)","Vector3(2.0,2.5,2.2)")),"stock bridge constituent source drift")
    bw=0
    for m in re.finditer(r'"id":"([^"]+)","center":(BRIDGE_CENTER|Vector3\([^()]+\)),"direction":Vector3\(([^()]+)\),"length":('+NUM+r')',bd):
        c=vec(rural,"BRIDGE_CENTER") if m[2]=="BRIDGE_CENTER" else vectors(m[2])[0]
        transform=pitched_frame(c,nums(m[3],3)); half=float(m[4])/2
        part=g.new("bridge_"+m[1],"stock_geometry",("rural_layout","rural_bridge"),"pitched_stone_deck_rails_abutments")
        for pid,lo,hi in [("deck",(-3.8,-.44,-half),(3.8,0.,half)),
            ("left_rail",(-3.85,-.07,-half),(-3.45,1.05,half)),("right_rail",(3.45,-.07,-half),(3.85,1.05,half))]+[
            (f"abutment_{i}_{j}",(a-1,-2.65,b-1.1),(a+1,-.15,b+1.1)) for i,a in enumerate((-2.8,2.8)) for j,b in enumerate((-half+1.1,half-1.1))]:
            g.fit(part,pid,(transform(p) for p in prism_points(lo,hi)),"exact_projected_pitched_box_y_outer_envelope")
        bw+=1
    require(bw==3,"stock bridge count")
    # Exact parked roots; conservative envelopes preserve vehicle panels/door clearances.
    world=s["product_world"]
    m=rx(world,r"vehicle.position = Vector3\(("+NUM+r"),game._shore_height\([^()]*\)\+("+NUM+r"),("+NUM+r")\)")
    beach=(float(m[1]),float(m[3])); require("vehicle.rotation.y = -PI*0.5" in world,'shore parked yaw')
    m=rx(world,r'"id":"bogiston_pickup",.*?"at":Vector2\(([^()]*)\),"yaw":('+NUM+r')')
    pickup=nums(m[1],2); require(float(m[2])==0,"stock pickup yaw")
    for key,point,yaw,hf in [("beach",beach,-math.pi/2,(2.06,2.92)),("bogiston_pickup",pickup,0.,(1.99,3.16))]+[
        (q[0],nums(q[1],2),-math.pi/2,(2.06,2.92))
        for q in re.findall(r'"id":"(family_\d+_car)".*?"at":Vector2\(([^()]*)\), "yaw":-PI/2',village)]:
        src=("product_world","rural_pickup" if key=="bogiston_pickup" else ("pass_wagon" if key=="family_03_car" else "vehicle"),"village_layout")
        part=g.new(key,"stock_geometry",src,"existing_parking_position_no_movement_claim")
        g.part(part,"review_parking_envelope",obb((-hf[0],-hf[1]),hf,point,yaw),fidelity="conservative_stock_vehicle_review_envelope")
    require(all(k in g.data for k in ("beach","bogiston_pickup","family_01_car","family_03_car")),"stock four vehicles")
    delivery=s["rural_delivery"]; pad=xz(vec(delivery,"PAD"))
    require("float(index)*PI/12.0" in delivery and "range(1,13)" in delivery,"stock delivery loop formula")
    route=[pickup,(-238.,826.),(-238.,800.),(-238.,774.)]
    route += [(-250+12*math.cos(-i*math.pi/12),774+12*math.sin(-i*math.pi/12)) for i in range(1,13)]
    route += [(-262.,800.),(-262.,826.)]
    route += [(-250+12*math.cos(math.pi-i*math.pi/12),826+12*math.sin(math.pi-i*math.pi/12)) for i in range(1,13)]
    route += [(-238.,824.),pad]
    d=g.new("bogiston_delivery_route","stock_geometry",("rural_delivery","product_world"),"existing_pickup_waypoints_not_native_track")
    g.caps(d,"surveyed_waypoints",route,1.5,"conservative_route_body_margin")
    g.caps(d,"shorter_start",[pad,(-238.,800.)],1.5,"conservative_route_body_margin")
    g.part(d,"delivery_work_pad",(pad,pad),"capsule",radius=5.0,fidelity="source_delivery_park_recognition_circle")


def history_layers(g,s):
    plots=s["supplement"]; p3=s["p023"]; fleet=s["parking38"]
    found=re.findall(r'"id":"(bog_infill_0[12])".*?"center":Vector2\(([^()]*)\),"level":('+NUM+r')',plots)
    require(len(found)==2 and "Vector3(9.14,.24,BACK-PAVING_DEPTH+.05)" in plots
            and "Model.collider(body,center,size,orientation)" in plots and "frame(plot)" in plots,"historical p021/p022 axes")
    y_top=scalar(plots,"FLOOR")
    z0,z1=scalar(plots,"PAVING_DEPTH")-.025,scalar(plots,"BACK")+.025
    for key,pt,y in found:
        x,z=nums(pt,2); o=(x,float(y),z); yaw=-math.pi/2 if x< -250 else math.pi/2
        a=g.new(key,"historical_reservation",("supplement",),"supplemental_house_with_real_floor_not_in_stock")
        g.box(a,"actual_floor",(-4.57,y_top-.24,z0),(4.57,y_top,z1),o,yaw)
        g.box(a,"apron_roof_access_guard",(-4.67,-.20,-9.49),(4.67,4.0,4.32),o,yaw,"conservative_historical_houseguard")
    a=g.new("bog_infill_03","historical_reservation",("p023",),"supplemental_pad_yard_footway_link_not_in_stock")
    for const in ("PAD","REAR_YARD","YARD_FOOTWAY","YARD_LINK"):
        x,z,w,d=vec(p3,const,4,"Rect2")
        g.loose(a,const.lower(),(x,z),(x+w,z+d),"exact_source_reservation_rect")
    r=rx(p3,r'"id":"bog_infill_03".*?"center":Vector2\(([^()]+)\),"level":('+NUM+r')')
    x,z=nums(r[1],2);o=(x,float(r[2]),z); floor=scalar(p3,"FLOOR")
    g.box(a,"actual_house_slab",(-3.785,floor-.24,scalar(p3,"PORCH")-.0225),(3.785,floor,scalar(p3,"BACK")+.0225),o,-math.pi/2)
    by_kind={m[1]:nums(m[2],2) for m in re.finditer(r'"(\w+)":\{"model":"[^"]+",[^\n]*?"half":Vector2\(([^()]+)\)',fleet)}
    hs=re.findall(r'"id":"(pool_[a-z_0-9]+)","kind":"(\w+)","site":"\w+","at":Vector2\(([^()]+)\),"yaw":('+NUM+r')',fleet)
    require(len(hs)==17 and len(by_kind)==6,"historical #38 bay or type count")
    for key,kind,at,yaw in hs:
        half=by_kind[kind]; p=obb((-half[0],-half[1]),half,nums(at,2),float(yaw))
        a=g.new(key,"historical_reservation",("parking38",),"historical_"+kind+"_bay_not_integrated_stock")
        g.part(a,"rotated_bay",p)
        x0,z0,x1,z1=bounds(p,1.)
        g.loose(a,"turn_guard_plus_1m",(x0,z0),(x1,z1),"conservative_aabb_plus_reviewed_1m_not_vehicle_collision")


def proposed(g,s,j):
    for nm,b in (("chekal",.5),("yoqand",.425)):
        cfg=j[nm+"_layout"]; kits=j[nm+"_geo"]["plots"]; ev=j[nm+"_proof"]
        refs=(nm+"_layout",nm+"_geo",nm+"_proof")
        if nm=="chekal":
            peer=j["chekal_peer"]
            require(peer["geometry_only_accepted"] is True and peer["native_active_scene"] is False,"Chekal peer scope drift")
            refs+=("chekal_peer",)
        require(len(cfg["plots"])==len(kits)==2,"proposal plots differ")
        for item in cfg["plots"]:
            key=item["home_id"]; kit=kits[key]; o=tuple(item["center_m"]); yaw=item["yaw_degrees"]*DEG
            a=g.new(key,"source_proposal",refs,"house_lot_and_approach_not_installed")
            floors=[q for q in kit["fixed_boxes"] if q["kind"]=="walkable_floor"]
            require(len(floors) in (3,4),"proposal lot floor count")
            if nm=="chekal":
                lot=ev["plots"][key]["geometry_and_stock_placement"]["lot_bounds_xz"]
            else:
                lot=ev["plots"][key]["footprint_with_approach_world_xz_m"]
            g.loose(a,"verified_asset_and_lot_outer_bound",*lot,"conservative_independently_pinned_asset_extent")
            for i,q in enumerate(kit["fixed_boxes"]):
                g.box(a,f"fixed_{i:02d}",q["minimum"],q["maximum"],o,yaw)
            for i,q in enumerate(kit["bed_collision_boxes"]):
                g.box(a,f"bed_{i:02d}",*q["bounds"],o,yaw)
            g.box(a,"sign",*kit["plaque_box"],o,yaw)
            for label,k in [("yard_slope","yard_paving_convex_slices"),("room_ramp","room_ramp_convex_shapes")]:
                for i,q in enumerate(kit[k]):
                    # This position inventory knows bounds, not invisible filled XZ roof interiors.
                    pts=q.get("points_m",q.get("points",q.get("vertices"))) if isinstance(q,dict) else q
                    require(pts and len(pts)>=4,"tilted proposal shape has no vertices")
                    trans=lambda p: (*yaw_pt(xz(p),xz(o),yaw)[:1],p[1]+o[1],yaw_pt(xz(p),xz(o),yaw)[1])
                    g.fit(a,f"{label}_{i:02d}",(trans(p) for p in pts))
            gate=[(item["gate_x"],item["lot_front_z"]),(item["gate_x"],item["shoulder_z"])]
            g.caps(a,"entry_to_verge",[yaw_pt(p,xz(o),yaw) for p in gate],b)
            if nm=="chekal":
                g.caps(a,"outbound_verge",item["stock_verge_route_xz"],b)
                report=ev["plots"][key]["geometry_and_stock_placement"]
                end=report["short_existing_gravel_handoff_m"]
                g.caps(a,"protected_gravel_tie_in",[item["stock_verge_route_xz"][-1],xz(end)],.425,
                       "known_deliberate_contact_to_stock_gravel_held")

    civic=j["civic"]; sch=civic["school_proposal"]
    require(civic["clinic_art_only"]["placement"] is None and civic["clinic_art_only"]["service_enabled"] is False,"withdrawn civic clinic cannot reserve")
    a=g.new(sch["id"],"source_proposal",("civic","civic_proof"),"school_source_geometry_and_tie_in_not_installed")
    o=sch["root"]; yaw=sch["orientation_degrees"]*DEG
    for i,(lo,hi) in enumerate(sch["fixed_box_min_max"]):
        g.box(a,f"school_box_{i:02d}",lo,hi,o,yaw)
    footprints=j["civic_proof"]["school_geometry"]["author_footprint_pieces_xz"]
    require(set(footprints)=={"school_near_and_fixed","school_short_footstrip","existing_ground_to_gravel_center"},
            "school disjoint authored footprint set")
    x0,z0,x1,z1=footprints["school_near_and_fixed"]
    g.loose(a,"school_art_and_fixed_outer_bound",(x0,z0),(x1,z1),"pinned_art_and_proxy_outer_bound_kept_separate")
    phys=sch["physical_footstrip_local_xyz"]
    g.fit(a,"school_new_sloped_footstrip",[(yaw_pt(xz(p),xz(o),yaw)[0],p[1]+o[1],yaw_pt(xz(p),xz(o),yaw)[1]) for p in phys])
    gx,gz,gxx,gzz=footprints["existing_ground_to_gravel_center"]
    walk=sch["unchanged_stock_gravel_link_world_xyz"]
    require((gx,gz,gxx,gzz)==(walk[0][0],walk[0][2]-sch["walk_half_width"],walk[-1][0],walk[-1][2]+sch["walk_half_width"]),
            "school tie-in source and proof disagree")
    g.loose(a,"school_existing_gravel_tie_in_00",(gx,gz),(gxx,gzz),"known_deliberate_contact_to_stock_gravel_held")

    goat=j["goat"]; grant=j["goat_admission"]
    require(goat["transverse_parcel_xz"]==grant["layout_xz"] and goat["to_mount"] is False and grant["may_mount"] is False,"goat source not an award")
    a=g.new("lr060_bog_family_03_goat_shelter","source_proposal",("goat","goat_admission"),"provisional_goat_parcel_and_service_route_not_installed")
    x0,z0,x1,z1=goat["transverse_parcel_xz"]
    g.loose(a,"parcel",(x0,z0),(x1,z1),"exact_proposed_parcel_bounds")
    g.caps(a,"caretaker_source_hypothesis",goat["hypothesis_only_service_care_route"],goat["body_sweep_radius_m"]+goat["extra_clearance_budget_m"],"modeled_capsule_plus_pinned_extra_margin")

    src=s["travel"]; t=j["travel_proof"]
    require(t["coordinate_or_height_write"] is False and t["native_engine_started"] is False and "static var _armed := false" in src,"travel proof must remain source only")
    for key,label,name in (("BOG","bogiston","lr106_chikal_west"),("CHA","chashmasor","lr106_debland_east")):
        row=t["rural_spurs"][label]
        p=vectors(rx(src,r"^const "+key+r"_SPUR := \[(.*?)\]")[1])
        w=scalar(src,key+"_HALF_WIDTH")
        require([list(v) for v in p]==row["added_3d_centerline"] and w==row["half_width"],"travel source vs proof mismatch")
        a=g.new(name,"source_proposal",("travel","travel_proof","travel_peer"),"unarmed_source_surface_corridor")
        g.caps(a,"planned_corridor_plus_fade",[xz(u) for u in p],w+scalar(src,"SOFT_EDGE_M"),"conservative_outer_capsule_before_source_bounds_clipping")
    a=g.new("lr106_north_shore_link","source_proposal",("travel","travel_proof","travel_peer"),"unarmed_shore_source_link")
    w=scalar(src,"NORTH_SHOULDER_HALF_WIDTH")
    g.loose(a,"bounded_north_shoulder",(-w,scalar(src,"NORTH_START")),(w,scalar(src,"NORTH_END")))

    clinic=j["clinic_retired"]["placements"][0]
    require(clinic["id"]=="lr106_chikal_suman" and clinic["sector"]==-1,"retired clinic identity")
    a=g.new(clinic["id"],"withdrawn_regression",("clinic_retired","civic"),"withdrawn_clinic_location_not_current_reservation")
    for i,(lo,hi) in enumerate(clinic["fixed_box_min_max"]):
        g.box(a,f"clinic_box_{i:02d}",lo,hi,clinic["root"],-math.pi/2)
    old=j["goat_retired"]["provisional_only"]
    a=g.new("retired_p023_overlap_goat_site","withdrawn_regression",("goat_retired","goat"),"withdrawn_goat_location_not_current_reservation")
    x0,z0,x1,z1=old["pen_xz_lo_hi"]
    g.loose(a,"old_pen",(x0,z0),(x1,z1),"exact_withdrawn_parcel_bounds")
    g.caps(a,"old_care_route",old["caretaker_approach_source_hypothesis_xz"],.4)
    for key,at in [("old_west_north_shortcut",[(-272.05,758.85),(-263.,758.85),(-263.,764.3)]),
                   ("old_east_north_shortcut",[(-222.55,759.27),(-240.9,759.27),(-240.9,761.63)])]:
        a=g.new(key,"withdrawn_regression",("chekal_proof","chekal_peer","parking38"),"independent_prior_north_parking_shortcut_regression")
        g.caps(a,"old_walk",at,.425)


def derive(raw):
    j={k:json.loads(v) for k,v in raw.items() if v.lstrip().startswith(b"{")}
    s={k:v.decode("utf-8") for k,v in raw.items() if k not in j}
    g=Registry()
    stock_layers(g,s)
    history_layers(g,s)
    proposed(g,s,j)
    require(all(r["parts"] and all(k in raw for k in r["sources"]) for r in g.data.values()),"empty/unpinned layer")
    return rows(g.data.values())
