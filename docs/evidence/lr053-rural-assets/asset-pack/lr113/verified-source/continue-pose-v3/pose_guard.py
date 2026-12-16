"""LR116 source-only successor for the LR106 six-home delta versus #90 restore poses.

Input is a bounded synthetic projection, not a save envelope or a live receipt.
No scene, checkpoint, filesystem, coordinator, or writer is opened by this module.
"""
import hashlib
import json
import math
import re
import struct
from dataclasses import dataclass
from itertools import product

from source_pins import REFERENCE, STOCK, WORLD_HEAD, WORLD_TREE

SCHEMA = "orom.lr116.synthetic-checkpoint-pose-projection/3"
POLICY = "orom.lr116.continue-pose-delta/3"
MODE = "offline_solo_continue_synthetic"
HOLD = "keep_existing_world_hold"
FIT = "source_fit_only_native_hold"
IDS = ("sar_home_p011", "sar_home_p013", "bog_home_p028", "bog_home_p029", "cha_home_p033", "cha_home_p034")
CARS = ("beach", "family_01_car", "family_03_car", "bogiston_pickup")
SITES = {"yo": IDS[:2], "che": IDS[2:4], "deb": IDS[4:]}
EPS = .00025
DPAD = .005
# Upper limit is a conservative proof budget, not stock restore behavior:
# source-only accepts mild gravity settling and not jumping/falling saves generally.
MAX_SOURCE_DROP = .16
NUM = r"[-+]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)"

class Refusal(ValueError):
    pass

def need(condition, reason):
    if not condition:
        raise Refusal(reason)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def plain_number(q):
    return type(q) in (int, float) and abs(q) < 1e12 and math.isfinite(q)

def f32(q):
    return struct.unpack("<f", struct.pack("<f", q))[0]

def xyz(value):
    need(type(value) is list and len(value) == 3 and all(map(plain_number, value)), "invalid_vector")
    return tuple(map(float, value))

def dedup(pairs):
    result = {}
    for k,v in pairs:
        need(k not in result, "duplicate_json_field")
        result[k] = v
    return result

def read_json(data, cap, *, projection=False):
    need(type(data) is bytes and 1 <= len(data) <= cap, "invalid_input_size_or_type")
    def nonfinite(value):
        raise Refusal("nonfinite_json")
    def signed_integer(raw):
        # JSON -0 is a valid token. int("-0") silently loses its sign;
        # preserve that single spelling for the binary32 projection only.
        # All other integers stay integers (including the strict versions).
        return -0.0 if raw=="-0" else int(raw)
    def finite_float(raw):
        value=float(raw)
        need(math.isfinite(value),"nonfinite_json")
        return value
    try:
        return json.loads(data.decode("utf-8", "strict"), object_pairs_hook=dedup,
                          parse_constant=nonfinite, parse_float=finite_float,
                          parse_int=signed_integer if projection else None)
    except (UnicodeError, RecursionError, ValueError, OverflowError) as exc:
        if isinstance(exc, Refusal):
            raise
        raise Refusal("invalid_json") from None

def fields(value, required, optional=()):
    need(type(value) is dict and set(required) <= value.keys() <= set(required)|set(optional), "wrong_projection_fields")

def dot(a,b):
    return sum(x*y for x,y in zip(a,b))

def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])

def centroid_bounds(points):
    a = tuple(zip(*points))
    need(len(a) == 3 and all(a), "empty_shape")
    return tuple(map(min,a)),tuple(map(max,a))

def box_limits(lo,hi):
    lo,hi=xyz(lo),xyz(hi)
    need(all(a < b for a,b in zip(lo,hi)), "inverted_proxy")
    return lo,hi

def box_at(at,size):
    return tuple(x-s*.5 for x,s in zip(at,size)),tuple(x+s*.5 for x,s in zip(at,size))

def corners(bounds):
    return product(*zip(*bounds))

def overlaps(a,b,buffer=EPS):
    return all(l <= k+buffer and j <= m+buffer for l,m,j,k in zip(*a,*b))

def axis_gap(a,b):
    return max(a[0]-b[1],b[0]-a[1],0.)

def capsule_gap(feet,lower,limits,height,radius):
    """Distance from the swept capsule skin to a world-axis box; no position modifications."""
    a,b=limits
    x,y,z=feet
    axis1=((x,x),(lower+radius, y+height-radius),(z,z))
    return math.sqrt(sum(axis_gap(k,(l,u))**2 for k,l,u in zip(axis1,a,b)))-radius

def yaw_columns(q):
    c,s=math.cos(q),math.sin(q)
    return ((c,0.,-s),(0.,1.,0.),(s,0.,c))

def fleet_words(origin,basis):
    # This is the exact synthetic fixture ABI, NOT a claim that Godot will
    # derive these same values from Euler angles. Keep all 12 binary32 words
    # (including signed zero) and never round a tilt back onto the witness.
    return struct.pack("<12f",*origin,*basis[0],*basis[1],*basis[2])

def columns_fit(value):
    need(type(value) is list and len(value)==3,"invalid_vehicle_basis")
    m=tuple(tuple(f32(x) for x in xyz(v)) for v in value)
    det=dot(m[0],cross(m[1],m[2]))
    # #90 tests determinant only. This stricter gate refuses shears/scales which
    # can pass determinant=1 and change the collision envelope without authority.
    need(all(abs(dot(m[i],m[j])-(1.0 if i==j else 0.0)) <= .00002
             for i in range(3) for j in range(i,3)) and abs(det-1.0)<= .00002,
         "unresolved_vehicle_nonrigid_basis")
    return m

def rotation_aabb(bounds, m, at):
    return centroid_bounds(tuple(at[r]+sum(m[c][r]*p[c] for c in range(3)) for r in range(3))
                           for p in corners(bounds))

def rigid_house(yaw):
    need(type(yaw) is int and yaw in (-90,90), "unsupported_house_yaw")
    s=1 if yaw==90 else -1
    return ((0,0,-s),(0,1,0),(s,0,0))

def contains_source_pose(at):
    x,y,z=at
    return -768<=x<768 and -24<=z<2152 and -20<y<500

def numbers(raw):
    return tuple(float(t) for t in re.findall(NUM,raw))

def fill_land(scene):
    """Reads assertions and starting-vehicle fixture pins off exact source text."""
    w,p,sw,d,m,q,r,v,s,l=(scene[k] for k in ("game/world_save.gd","game/player.gd","game/swim_motion.gd",
                 "project.godot","game/main.tscn","game/product_world.gd","game/rural_layout.gd",
                 "game/village_layout.gd","game/settlement.gd","game/lan_session.gd"))
    must=(
        ('const MAGIC:="OROMWORLD2"',w),('value.version!=2',w),('value.ridge_revision!=1',w),
        ('if value.has("ridge_revision"):return true',w),('value.player.position+Vector3.UP*.06',w),
        ('car.global_transform=value.cars[i].transform;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO',w),
        ('car.freeze=true;car.set_meta("stream_frozen",true)',w),('game.player.reset_motion();game.player.enabled=true',w),
        ('game.world_stream.is_area_ready(_pending.player.position,6)',w),
        ('const PLAYER_RADIUS:=.33',w),('const CAR_RADIUS:=2.65',w),
        ('const GRAVITY := 18.0',p),('_standing_height := 1.74',p),('capsule.radius = 0.29',p),
        ('collision_shape.position.y = _standing_height * 0.5',p),('velocity.y -= GRAVITY * delta',p),
        ('floor_snap_length = 0.4',p),('floor_max_angle = deg_to_rad(48.0)',p),
        ('collision_mask = 1 | 4 | 16',p),('move_and_slide()',p),
        ('velocity = Vector3.ZERO',p.split("func reset_motion()",1)[1]),
        ('return Transform3D(Basis.IDENTITY,Vector3(0,height*.5,0))',sw),
        ('common/physics_ticks_per_second=60',d),('3d/physics_engine="GodotPhysics3D"',d),
        ('run/main_scene="res://game/main.tscn"',d),('[node name="StillWaters" type="Node3D"]',m),
        ('path="res://game/main.gd"',m),('const BOUNDS := Rect2(-768.0,-24.0,1536.0,2176.0)',r),
        ('at.y>-20.0 and at.y<500.0',r),('const MAX_VEHICLES := 4',l),
        ('vehicle.position = Vector3(12,game._shore_height(12,12.5)+0.65,12.5)',q),
        ('vehicle.rotation.y = -PI*0.5',q),('fleet.append(vehicle)',q),('for car in settlement.vehicles:',q),
        ('car.set_meta("vehicle_id","beach")',q),('fleet.append(work_car)',q),('work_car.rotation.y=0',q),
        ('work_car.position=Vector3(-235,game._shore_height(-235,840)+.68,840)',q),
        ('car.position=Vector3(data.at.x,site_level+.68,data.at.y)',s),('car.rotation.y=data.yaw',s),
        ('return Shore.height(x,z)',r),('const LEVEL := 6.5',v),
        ('return Rural.height(x, z)',scene['game/main.gd']))
    need(all(x in data for x,data in must),"stock_pose_contract_diverged")
    declared = re.findall(r'\{"id":"(family_0[13]_car)".*?"at":Vector2\(([^)]+)\), "yaw":-PI/2',v)
    need([(k,numbers(x)) for k,x in declared] == [(CARS[1],(-17.,132.)),(CARS[2],(-17.,174.))], "stock_fleet_order_unproved")
    def smooth(a,b,x):
        t=min(1.,max(0.,(x-a)/(b-a)))
        return t*t*(3.-2.*t)
    # At exactly (12,12.5) the stock shore is on the middle of the south
    # track, with no dune, cabin-pad or rim blend. Replay its live track blend.
    shore=scene["game/shore.gd"]
    shore_terms=("1.1 + sin(x * 0.47) * 0.58 + sin(x * 1.12) * 0.18 + sin(x * 0.091) * 0.82",
       "d * 0.119 + minf(d + 2.5, 0.0) * 0.074","sin(x * 1.7 + z * 0.8) * 0.017 + sin(x * 0.67 - z * 1.65) * 0.012",
       "smoothstep(8.0, 34.0, z) * (1.92 + sin(x * 0.16) * 0.56 + sin(z * 0.21) * 0.44)",
       "smoothstep(26.0, 53.0, z)", "smoothstep(15.8, 19.0, absf(x + 5.0))", "smoothstep(5.0, 8.0, absf(z - CABIN_Z))",
       "const CABIN_Z := 21.0","const TRACK_Z := 44.5","const TRACK_RADIUS := 32.0","const TRACK_END := 62",
       "smoothstep(94.0, 121.0, absf(x))","smoothstep(86.0, 123.0, z)",
       "smoothstep(2.8, 5.8, track_distance(x, z))", "lerpf(rolling, road_y, track * 0.82)",
       "0.95 + smoothstep(14.0, 73.0, z) * (2.97 + sin(x * 0.059) * 1.5) + 0.032 * sin(x * 0.88 + z * 0.7)",
       "smoothstep(40.0,54.0,absf(x))", "smoothstep(88.0,116.0,z)", "smoothstep(198.0,216.0,z)")
    need(all(x in shore for x in shore_terms),"beach_authored_datum_diverged")
    x,z=12.,12.5
    water=1.1+math.sin(x*.47)*.58+math.sin(x*1.12)*.18+math.sin(x*.091)*.82
    beach=min(.82,max(-3.6,(z-water)*.119+min(z-water+2.5,0)*.074))
    swale=math.sin(x*1.7+z*.8)*.017+math.sin(x*.67-z*1.65)*.012
    h=beach+swale+smooth(8.,34.,z)*(1.92+math.sin(x*.16)*.56+math.sin(z*.21)*.44)
    track_distance=abs(math.hypot(max(abs(x)-62.,0.),z-44.5)-32.)
    blend=(1.-smooth(2.8,5.8,track_distance))*.82
    road_y=.95+smooth(14.,73.,z)*(2.97+math.sin(x*.059)*1.5)+.032*math.sin(x*.88+z*.7)
    h=h+(road_y-h)*blend
    # Re-evaluate the flat pickup centre's actual nearest stock road/stream,
    # not a hand-transcribed garage y. Outside ridge and legacy blend.
    x,z=-235.,840.
    def ds(a,b):
        dx,dz=b[0]-a[0],b[2]-a[2]
        t=max(0.,min(1.,((x-a[0])*dx+(z-a[2])*dz)/(dx*dx+dz*dz)))
        return math.hypot(x-a[0]-t*dx,z-a[2]-t*dz),a[1]+t*(b[1]-a[1])
    def vectors(text):
        return tuple(numbers(w) for w in re.findall(r"Vector3\(([^)]+)\)",text))
    roads = r.split("const BASE_ROADS :=",1)[1].split("const RIDGE_ENTRY_Z :=",1)[0]
    runs = [vectors(t) for t in re.findall(r'"points":\[(.*?)\]',roads,re.S)]
    stream=vectors(r.split("const STREAM :=",1)[1].split("const BASE_LANDMARKS :=",1)[0])
    towns=re.findall(r'"center":Vector2\(([^)]+)\),"level":([0-9.]+)',r.split("const VILLAGES :=",1)[1].split("const BASE_ROADS",1)[0])
    near=min([ds(a,b) for v in runs for a,b in zip(v,v[1:])] + [
         (abs(math.hypot(x-cx,max(abs(z-cz)-26.,0.))-12.),float(y)) for t,y in towns for cx,cz in [numbers(t)]])
    banks=min(ds(a,b)[0] for a,b in zip(stream,stream[1:]))
    need(len(runs)==4 and len(stream)==20 and towns==[('-250,800','34.0'),('280,1530','92.0')]
         and near[1]==34.0 and banks>85.0 and math.hypot(x+380,z-718)>82.
         and all(anchor in r for anchor in ("smoothstep(48.0,76.0", "Vector3(-250,34,848)",
             "Vector2(x-c.x,maxf(absf(z-c.y)-26.0,0.0)).length()-12.0","const RIDGE_ENTRY_Z := 1792.0")),
         "stock_pickup_datum_unproved")
    return (((12.,h+.65,12.5),-math.pi/2),
            ((-17.,6.5+.68,132.),-math.pi/2),((-17.,6.5+.68,174.),-math.pi/2),
            ((-235.,34.+.68,840.),0.))

def asset_bounds(data):
    need(28<=len(data)<=2**20 and struct.unpack_from("<4sII",data)==(b"glTF",2,len(data)), "invalid_pinned_glb")
    n,t=struct.unpack_from("<I4s",data,12)
    need(t==b"JSON" and 20+n+8<=len(data), "invalid_pinned_glb_layout")
    tree=read_json(data[20:20+n],2**20)
    start=20+n+8
    length,kind=struct.unpack_from("<I4s",data,20+n)
    need(kind==b"BIN\0" and start+length==len(data) and len(tree["buffers"])==1, "invalid_glb_bin")
    mn=[]
    need(tree.get("scene",0)==0 and len(tree["scenes"])==1 and
         sorted(tree["scenes"][0]["nodes"])==list(range(len(tree["nodes"]))),"unexpected_glb_instances")
    for item in tree["nodes"]:
        need(set(item)=={"name","mesh"},"transformed_or_unknown_glb_node")
        for p in tree["meshes"][item["mesh"]]["primitives"]:
            need(p.get("mode",4)==4,"non_triangle_art")
            a=tree["accessors"][p["attributes"]["POSITION"]]
            v=tree["bufferViews"][a["bufferView"]]
            need(a["type"]=="VEC3" and a["componentType"]==5126 and "sparse" not in a and v["buffer"]==0,
                 "unknown_art_positions")
            offset=v.get("byteOffset",0)+a.get("byteOffset",0); count=a["count"]
            step=v.get("byteStride",12)
            need(0<count<=20000 and step>=12 and 0<=offset<=offset+(count-1)*step+12<=length,"invalid_art_positions")
            for i in range(count):
                vertex=struct.unpack_from("<3f",data,start+offset+i*step)
                need(all(map(plain_number,vertex)),"nonfinite_art")
                mn.append(vertex)
    return centroid_bounds(mn),len(mn)

def car_shapes(scene, cid, opened):
    src=scene["game/rural_pickup.gd" if cid==CARS[-1] else "game/vehicle.gd"]
    match=re.findall(r"_add_box\(Vector3\(([^)]+)\),\s*Vector3\(([^)]+)\)\)",src)
    b=[]
    for at_raw,size_raw in match:
        dims=numbers(size_raw)
        need(len(dims)==3 and min(dims)>0,"unknown_vehicle_chassis_box")
        for s in ((-1,1) if "side*" in at_raw else (1,)):
            at=numbers(at_raw.replace("side*",""))
            need(len(at)==3,"unknown_vehicle_chassis_offset")
            if "side*" in at_raw: at=(at[0]*s,*at[1:])
            b.append(box_at(at,dims))
    need(len(b)==(12 if cid==CARS[-1] else 8),"incomplete_vehicle_chassis")
    if cid==CARS[2]:
        wagon=scene["game/pass_wagon.gd"]
        need("LOCKER_AT+Vector3(0,0,0.095),Vector3(1.51,0.39,1.61)" in wagon
             and "car._add_box(BAGGAGE_AT,BAGGAGE_SIZE)" in wagon,"missing_pass_wagon_boxes")
        b.extend((box_at((0.,1.53,.875),(1.51,.39,1.61)), box_at((0.,.26,1.84),(1.56,.36,.55))))
    tag = "PICKUP_PIVOTS" if cid==CARS[-1] else "DOOR_PIVOTS"
    pivot_src=next(x for x in src.splitlines() if x.startswith("const "+tag))
    pivots=[numbers(x) for x in re.findall(r"Vector3\(([^)]+)\)",pivot_src)]
    need(len(pivots)==6,"incomplete_vehicle_hinge_axes")
    door=scene["game/vehicle_door.gd"]
    dd=(("0.015,0.04,0.55","0.095,1.12,1.11"),("0,-0.09,-0.68","1.80,0.09,1.38"),
        ("0,-0.53,0.10","1.82,1.06,0.08"))
    tail=("0,.245,0","1.82,.49,.075")
    need(all("Vector3("+a+")" in door and "Vector3("+z+")" in door for a,z in dd)
         and all("Vector3("+a+")" in scene["game/pickup_tailgate.gd"] for a in tail),"unresolved_vehicle_panel_box")
    # Covers the entire hinge interpolation if saved open, not merely current
    # visual fraction: #90 assigns fraction, panel node updates on physics.
    for i,(x,y,z) in enumerate(pivots):
        a,s=dd[0 if i<4 else (1 if i==4 else 2)]
        if i==5 and cid==CARS[-1]: a,s=tail
        center=numbers(a); size=numbers(s)
        if opened[i]:
            rad=math.sqrt(sum((abs(a)+b*.5)**2 for a,b in zip(center,size)))
            b.append(box_at((x,y,z),(2*rad,)*3))
        else:
            b.append(box_at((x+center[0],y+center[1],z+center[2]),size))
    return tuple(b)

@dataclass(frozen=True)
class Volume:
    key: str
    bounds: tuple
    broad: bool = False

@dataclass(frozen=True)
class Plot:
    key: str
    volumes: tuple
    patches: tuple
    legacy_position: tuple

@dataclass(frozen=True)
class VerifiedSource:
    declaration: bytes
    plots: tuple
    car_start: tuple
    car_closed: tuple
    car_any: tuple
    art_vertices: tuple
    stock_patches: tuple

def support(lohi,level):
    need(type(lohi) is list and len(lohi)==2 and all(type(v) is list and len(v)==2 for v in lohi),"unknown_ground_envelope")
    a,b=lohi
    need(all(map(plain_number,(*a,*b,level))) and a[0]<b[0] and a[1]<b[1],"invalid_ground_envelope")
    return (tuple(a),tuple(b),float(level))

def build_source(stock, refs):
    """All references supplied as bytes. Verify exact Git + sha and every required lot/datum."""
    need(type(stock) is dict and set(stock)==set(STOCK),"missing_stock_source_preimage")
    need(type(refs) is dict and set(refs)==set(REFERENCE),"incomplete_reference_preimages")
    for p,(blob,pin) in STOCK.items():
        raw=stock[p]
        need(type(raw) is bytes and len(raw)<2**20 and sha(raw)==pin and hashlib.sha1(
             b"blob "+str(len(raw)).encode()+bytes(1)+raw).hexdigest()==blob,"stock_preimage_mismatch:"+p)
    for p,(_,pin) in REFERENCE.items():
        raw=refs[p]
        need(type(raw) is bytes and len(raw)<2**20 and sha(raw)==pin,"reference_preimage_mismatch:"+p)
    scene={p:b.decode("utf-8") for p,b in stock.items()}
    definition=fill_land(scene)
    plots=[]; art={k:asset_bounds(raw) for k,raw in refs.items() if k.endswith(("_near","_far","_ramp"))}
    yo_ground=read_json(refs["yo_ground"],2**20)["plots"]
    for cut,ids in SITES.items():
        layout=read_json(refs[cut+"_housing"],2**20)
        geom=read_json(refs[cut+"_geometry"],2**20)
        report=read_json(refs[cut+"_evidence"],2**20)["plots"]
        place={p["home_id"]:p for p in layout["plots"]}
        need(len(layout["plots"])==2 and set(ids)==set(place)==set(geom["plots"])==set(report),"missing_or_reordered_house_identity")
        for key in ids:
            item,g,e=place[key],geom["plots"][key],report[key]
            bas,ctr=rigid_house(item["yaw_degrees"]),xyz(item["center_m"])
            kind=item["template"]
            need(kind==g["template"],"wrong_house_template")
            local=[]
            for i,box in enumerate(g["fixed_boxes"]):
                local.append((f'fixed/{i:02}/{box["kind"]}',box_limits(box["minimum"], box["maximum"]),False))
            expected_fixed=42 if kind=="havlii_bogh" else 46
            need(len(local)==expected_fixed,"missing_authored_fixed_boxes")
            need(len(g["bed_collision_boxes"])==3 and set(b["bed_id"] for b in g["bed_collision_boxes"])==
                 {key+f"_bed_0{i}" for i in (1,2,3)},"missing_authored_bed_boxes")
            for bed in g["bed_collision_boxes"]:
                local.append(("bed/"+bed["bed_id"],box_limits(*bed["bounds"]),False))
            local.append(("plaque",box_limits(*g["plaque_box"]),False))
            for tag,n in (("room_ramp_convex_shapes",2),("yard_paving_convex_slices",4)):
                need(len(g[tag])==n,"incomplete_ramp_or_paving")
                for i,v in enumerate(g[tag]):
                    vertices=tuple(xyz(w) for w in v["vertices"])
                    lo,hi=centroid_bounds(vertices)
                    need(all(a<b for a,b in zip(lo,hi)),"collapsed_ramp_or_paving")
                    # Convex geometry AABB is a conservative negative, not exact collision.
                    local.append((f"{tag}/{i}",(lo,hi),True))
            aabb=[]
            for tier in ("near","far","ramp"):
                asset=geom["resources"][kind][tier]
                need(sha(refs[kind+"_"+tier])==asset["sha256"],"unmatched_asset_role")
                # Physical proof remains based on explicit proxies, but keep
                # all actual unverified import geometry inside a conservative veto.
                bounds,count=art[kind+"_"+tier]; aabb.extend(corners(bounds))
                local.append(("actual_art_extent/"+tier,bounds,True))
            # Restore may never infer a new legacy door state. Full authored
            # lot art union plus a 1.6 m unverified hinge/gate straddle reserves
            # the approaches, while source-reviewed distal ground can pass.
            lo,hi=centroid_bounds(aabb)
            lo=(lo[0]-1.6,lo[1]-.05,lo[2]-1.6); hi=(hi[0]+1.6,hi[1]+1.6,hi[2]+1.6)
            local.append(("unverified_hinge_and_native_import_extent",(lo,hi),True))
            if cut=="yo":
                p=yo_ground[key]; level=p["flat_original_shore_collision_m"]
                patches=tuple(support(p[q],level) for q in ("lot_bounds_xz","foot_spur_bounds_xz"))
                old=xyz(e["no_read_actual_saves_analytical_old_pose_in_wall_m"])
            elif cut=="che":
                p=e["geometry_and_stock_placement"]; level=p["quantized_level_m"]
                patches=tuple(support(v,level) for n,v in p["separate_actual_scope_rectangles_xz"].items()
                              if n.startswith(("source_household_lot","stock_flat_foot_leg","short_gate_apron")))
                old=xyz(e["future_ordinary_continue_hold"]["stock_legal_ground_m"])
            else:
                p=e["ground"]; level=layout["world_height_m"]
                patches=[]
                for n,v in p["scope_components_xz"].items():
                    q=p["measured_ground_tiers_by_component"][n]["2"]
                    need(q["m_from_92_range"]==[0,0] and q["true_metre_lattice_vertices"][1]==2,
                         "unproven_debland_support")
                    patches.append(support(v,level))
                patches=tuple(patches)
                old=xyz(e["modeled_stock_existing_save_pose_counterexample"]["candidate_stock_ground_pose_xyz_m"])
            need(len(patches)>1 and old[1]==level,"unproven_legacy_ground_reference")
            volumes=tuple(Volume(raw,rotation_aabb(b,bas,ctr),broad) for raw,b,broad in local)
            plots.append(Plot(key,volumes,patches,old))
    cclosed=tuple(car_shapes(scene,c,(False,)*6) for c in CARS)
    cany=tuple(car_shapes(scene,c,(True,)*6) for c in CARS)
    stock_positive=read_json(refs["yo_stock_center_route"],2**20)["geometry"]
    route=stock_positive["routes"]["center_map_marker"]
    need(stock_positive["feet_xyz"]==[-8.75,6.56,154.] and stock_positive["stock_capsule_radius_m"]==.29 and
         stock_positive["sweep_guard_radius_m"]==.33 and route["terrain_range_m"]==[6.5,6.5]
         and route["max_triangle_slope_deg"]==0.0 and route["path_xz"]==[[-8.75,154.],[0.,154.]]
         and min(route["min_static_plot_clearance_after_guard_m"],route["min_stock_parked_vehicle_clearance_after_guard_m"],
                 route["min_stream_clearance_after_guard_m"])>1.,"unproven_yoqand_stock_center_support")
    # Source route centered at Z154. Extend by .334 m in XZ for standing
    # support: exact #90 shore height is flat on all incident physical triangles
    # here and the earlier static envelope control leaves >1 m spare.
    stock_patches=(support([[-9.084,153.666],[.334,154.334]],6.5),)
    identity={"policy":POLICY,"authority":"frozen_source_synthetic_only","base_commit":WORLD_HEAD,"base_tree":WORLD_TREE,
              "main_scene":"res://game/main.tscn","root_basis":"identity","root_origin_m":[0,0,0],
              "physical_world":"GodotPhysics3D_source_model","projection_stance":"cold_standing_unseated_dry",
              "physics_ticks_per_second":60,"gravity_m_s2":18.0,"up_axis":[0,1,0],
              "player_capsule_radius_m":.29,"player_capsule_height_m":1.74,"guard_radius_m":.33,"restore_lift_m":.06,
              "checkpoint_magic":"OROMWORLD2","checkpoint_version":2,"ridge_revision":1,
              "source_preimage_manifest_sha256":sha(canonical({k:sha(b) for k,b in stock.items()} |
                                                                  {k:sha(b) for k,b in refs.items()})),
              "volume_sha256_by_house":{p.key:sha(canonical([(v.key,v.bounds,v.broad) for v in p.volumes])) for p in plots},
              "vehicle_transform_abi":"binary32le_origin_then_basis_columns_bit_exact",
              "nominal_vehicle_f32le_sha256_by_id":{
                  k:sha(fleet_words(origin,yaw_columns(yaw))) for k,(origin,yaw) in zip(CARS,definition)},
              "explicit_empty_cargo_vehicle":CARS[-1],
              "vehicle_zero_wire_abi":"preserve_signed_json_integer_zero_only_on_projection",
              "native_proof_present":False,"writer_or_live_scene_authority":False}
    return VerifiedSource(canonical(identity),tuple(plots),definition,cclosed,cany,tuple(sorted((k,v[1]) for k,v in art.items())),stock_patches)

def canonical(value):
    return json.dumps(value,sort_keys=True,ensure_ascii=True,separators=(",",":"),allow_nan=False).encode("ascii")

def read_projection(data,version):
    p=read_json(data,20000,projection=True)
    todo=[(p,0)]
    seen=0
    while todo:
        item,depth=todo.pop()
        seen+=1
        need(seen<=4096 and depth<=20,"invalid_projection_complexity")
        if type(item) is dict:
            todo.extend((v,depth+1) for v in item.values())
        elif type(item) is list:
            todo.extend((v,depth+1) for v in item)
    fields(p,("schema","intent","source_version","checkpoint"))
    need(p["schema"]==SCHEMA and p["intent"]==MODE,"unsupported_intent_no_continue")
    need(type(p["source_version"]) is dict and canonical(p["source_version"])==version,
         "wrong_scene_gravity_radius_or_missing_housing_volume")
    c=p["checkpoint"]
    fields(c,("magic","version","time","player","cars"),("ridge_revision",))
    need(c["magic"]=="OROMWORLD2" and type(c["version"]) is int and c["version"]==2,
         "unsupported_checkpoint_version")
    need(type(c.get("ridge_revision")) is int and c["ridge_revision"]==1,"unresolved_ridge_migration_or_version")
    need(plain_number(c["time"]) and 0<=c["time"]<=86400000,"invalid_stock_time")
    player=c["player"]
    fields(player,("position","yaw"),("first_person",))
    need(plain_number(player["yaw"]) and abs(player["yaw"])<=math.tau*1024 and
         type(player.get("first_person",False)) is bool,"invalid_player_orientation")
    at=tuple(f32(x) for x in xyz(player["position"]))
    need(contains_source_pose(at),"outside_stock_player_envelope")
    cars=c["cars"]
    need(type(cars) is list and len(cars)==len(CARS),"unresolved_vehicle_fleet")
    cs=[]
    for row,cid in zip(cars,CARS):
        fields(row,("id","transform","doors","access"),("cargo",))
        need(row["id"]==cid,"wrong_or_duplicate_vehicle_identity")
        need(type(row["access"]) is bool and type(row["doors"]) is list and len(row["doors"])==6 and
             all(type(k) is bool for k in row["doors"]),"invalid_vehicle_panel_or_access_state")
        if "cargo" in row:
            need(cid==CARS[-1] and type(row["cargo"]) is list and not row["cargo"],"unresolved_old_vehicle_cargo")
        tf=row["transform"]
        fields(tf,("basis_columns","origin"))
        origin=tuple(f32(x) for x in xyz(tf["origin"]))
        need(contains_source_pose(origin),"outside_stock_vehicle_envelope")
        cs.append((origin,columns_fit(tf["basis_columns"]),tuple(row["doors"])))
    # #90 conditionally restores cargo. If the field is missing, no empty
    # manifest is proved. Keep the old wall/vehicle overlap diagnostics first;
    # nothing can fit without the sole cargo-capable vehicle's explicit [].
    return (at,tuple(cs),"cargo" in cars[-1])

def _decide_verified(versioned, projection):
    """Return only a decision and affected IDs. Does not return a relocation or write plan."""
    if type(versioned) is not VerifiedSource:
        return {"disposition":HOLD,"reason":"missing_verified_sources","native_adoption_authorized":False}
    def result(reason,**facts):
        return {"disposition":HOLD, "reason":reason, "native_adoption_authorized":False, **facts}
    try:
        at,cars,empty_cargo_witness=read_projection(projection,versioned.declaration)
    except Refusal as exc:
        return result(str(exc))
    x,y,z=at
    # Vector3.UP is +Y; the saved transform uses real_t Vector3. The binary32
    # coordinate and operation are replayed here and clearance budgets exceed ULP.
    restored=(x,f32(y+f32(.06)),z)
    r,h,guard=.29,1.74,.33+.001+EPS
    if not contains_source_pose(restored):
        return result("lift_outside_stock_restore_envelope")
    volumes=tuple((p.key,v) for p in versioned.plots for v in p.volumes)
    initial=tuple((k,v.key) for k,v in volumes if not v.broad and capsule_gap(restored,restored[1],v.bounds,h,r)<=guard-r)
    if initial:
        return result("legacy_player_capsule_blocked_by_fixed_proposed_geometry",hits=initial)
    # Briefly distinguish an initial overlap against uncertain raw/dynamic art
    # from a clean start but blocked descent. Neither can admit native adoption.
    launch_uncertain=tuple((k,v.key) for k,v in volumes if v.broad and capsule_gap(restored,restored[1],v.bounds,h,r)<=guard-r)
    if launch_uncertain:
        return result("legacy_player_start_meets_conservative_proposed_envelope",hits=launch_uncertain)
    ground=set()
    for a,b,level in versioned.stock_patches+tuple(row for p in versioned.plots for row in p.patches):
        if a[0]+guard <= x <= b[0]-guard and a[1]+guard <= z <= b[1]-guard:
            ground.add(level)
    if len(ground)!=1:
        return result("unproved_dry_stock_ground_under_full_radius")
    level=next(iter(ground))
    if restored[1]<level+EPS:
        return result("legacy_player_restores_below_proven_ground")
    # Check entire vertical gravity corridor to the unchanged physical ground
    # before limiting the accepted drop. No snapping or return of replacement pose.
    descent=tuple((k,v.key) for k,v in volumes if capsule_gap(restored,level,v.bounds,h,r)<=guard-r)
    if descent:
        return result("legacy_player_gravity_corridor_meets_proposed_geometry",hits=descent)
    drop=restored[1]-level
    if drop>MAX_SOURCE_DROP:
        return result("legacy_player_settle_drop_outside_source_proof")
    # Conservative vertical sweep fully covers a first-frame floor snap;
    # absent snap, exact 60-Hz gravity source settles in this modeled count.
    gravity_tick=0
    falling=0.
    while falling<drop:
        gravity_tick+=1
        falling+=gravity_tick*18./60.**2
    nearest=min(capsule_gap(restored,level,v.bounds,h,r) for _,v in volumes)
    first_unproved=None
    for i,(at,basis,doors) in enumerate(cars):
        exact=tuple(rotation_aabb(b,basis,at) for b in versioned.car_closed[i])
        swung=exact if not any(doors) else tuple(rotation_aabb(b,basis,at) for b in versioned.car_any[i])
        # Test the transformed bodies before rejecting unproved arbitrary moved
        # origins; geometry diagnostics are still useful. Corner-transformed
        # enclosing AABBs are conservative for pitched/roll/yaw matrices.
        hits=tuple((k,v.key) for k,v in volumes if any(overlaps(car,v.bounds,DPAD) for car in swung))
        if hits:
            return result("legacy_vehicle_envelope_meets_proposed_geometry",vehicle=CARS[i],hits=hits)
        stock,yaw=versioned.car_start[i]
        if any(doors) or fleet_words(at,basis)!=fleet_words(stock,yaw_columns(yaw)):
            # An earlier, tiny drift must not hide a later proposed-wall
            # collision that the original source diagnostic could identify.
            if first_unproved is None:
                first_unproved=CARS[i]
            continue
        if any(capsule_gap(restored,level,b,h,r)<=guard-r for b in exact):
            return result("legacy_player_gravity_corridor_meets_existing_vehicle",vehicle=CARS[i])
    if first_unproved is not None:
        return result("unresolved_old_vehicle_support_or_panel_pose",vehicle=first_unproved)
    if not empty_cargo_witness:
        return result("unresolved_old_vehicle_cargo",vehicle=CARS[-1])
    return {"disposition":FIT,"reason":"frozen_six_home_delta_clear_for_synthetic_source_fixture",
            "checked_houses":IDS,"checked_stock_vehicles":CARS,
            "stance":"standing_upright_dry","swept_radius_m":round(guard,6),
            "modeled_gravity_settle_m":round(drop,7),"gravity_only_ticks_without_earlier_floor_snap":gravity_tick,
            "nearest_added_envelope_skin_gap_m":round(nearest,7),
            "native_adoption_authorized":False}

def assess_synthetic_projection(stock_source_bytes, frozen_reference_bytes, projection_bytes):
    """The only public decision ABI. It cannot accept a caller-forged bound source object."""
    try:
        exact = build_source(stock_source_bytes,frozen_reference_bytes)
    except Refusal as exc:
        return {"disposition":HOLD,"reason":str(exc),"native_adoption_authorized":False}
    return _decide_verified(exact,projection_bytes)
