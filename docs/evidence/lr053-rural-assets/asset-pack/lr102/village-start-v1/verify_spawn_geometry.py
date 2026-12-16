#!/usr/bin/env python3
"""Source-bound geometry in CPython, never an engine/runtime acceptance."""
import ast
import collections
import heapq
import math
import re
import struct
import textwrap
from types import SimpleNamespace


class Failure(ValueError):
    pass


def require(ok, detail):
    if not ok:
        raise Failure(detail)


def literal(source, pattern):
    hit = re.search(pattern, source, re.M)
    require(hit is not None, "missing exact numeric source: " + pattern)
    return hit.group(1)


def function(source, name):
    hit = re.search(r"^(?:static )?func " + re.escape(name) + r"\([^\n]+\):?[^\n]*\n((?:(?:[ \t][^\n]*|)[\n])*)", source, re.M)
    require(hit is not None, "missing numeric function " + name)
    return textwrap.dedent(hit.group(1)).rstrip()


def gd_numeric(source, name, argv, env):
    body = re.sub(r"\bvar (\w+) := ", r"\1 = ", function(source, name))
    body = "\n".join(line for line in body.splitlines() if not line.lstrip().startswith("#"))
    tree = ast.parse("def " + name + "(" + argv + "):\n" + textwrap.indent(body, "    "))
    allowed = (ast.Module, ast.FunctionDef, ast.arguments, ast.arg, ast.Assign, ast.If, ast.Return, ast.Compare,
               ast.BinOp, ast.UnaryOp, ast.Call, ast.Name, ast.Attribute, ast.Constant, ast.Load, ast.Store,
               ast.Add, ast.Sub, ast.Mult, ast.Div, ast.USub, ast.LtE)
    require(all(isinstance(node, allowed) for node in ast.walk(tree)), "unreviewed numeric GDScript construct")
    exec(compile(tree, name, "exec"), env)
    return env[name]


def mathenv():
    def clamp(x, a, b):
        return min(b, max(a, x))

    def smooth(a, b, x):
        t = clamp((x - a) / (b - a), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)

    return {"__builtins__": {}, "Vector2": lambda x, z: SimpleNamespace(length=lambda: math.hypot(x, z)),
            "absf": abs, "maxf": max, "minf": min, "clampf": clamp, "smoothstep": smooth,
            "lerpf": lambda a, b, w: a + (b - a) * w, "sin": math.sin, "cos": math.cos}


def f32(value):
    return struct.unpack("<f", struct.pack("<f", value))[0]


def point_segment(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    n = dx * dx + dz * dz
    t = min(1.0, max(0.0, ((p[0]-a[0])*dx + (p[1]-a[1])*dz) / n)) if n else 0.0
    return math.hypot(p[0]-a[0]-t*dx, p[1]-a[1]-t*dz)


def point_rect(p, rect):
    return math.hypot(max(rect[0]-p[0], p[0]-rect[2], 0), max(rect[1]-p[1], p[1]-rect[3], 0))


def segment_rect(a, b, rect):
    enter, leave = 0.0, 1.0
    for j in range(2):
        d = b[j] - a[j]
        if abs(d) <= 1e-15:
            if not rect[j] <= a[j] <= rect[j+2]:
                enter = math.inf
        else:
            lo, hi = sorted(((rect[j]-a[j])/d, (rect[j+2]-a[j])/d))
            enter, leave = max(enter, lo), min(leave, hi)
    if enter <= leave:
        return 0.0
    return min(point_rect(a, rect), point_rect(b, rect), *(
        point_segment((x, z), a, b) for x in (rect[0], rect[2]) for z in (rect[1], rect[3])))


def segment_distance(a,b,c,d):
    def orientation(p,q,r):
        return (q[0]-p[0])*(r[1]-p[1])-(q[1]-p[1])*(r[0]-p[0])
    if orientation(a,b,c)*orientation(a,b,d) <= 0 and orientation(c,d,a)*orientation(c,d,b) <= 0:
        if max(min(a[0],b[0]),min(c[0],d[0])) <= min(max(a[0],b[0]),max(c[0],d[0])) and max(min(a[1],b[1]),min(c[1],d[1])) <= min(max(a[1],b[1]),max(c[1],d[1])):
            return 0.
    return min(point_segment(a,c,d),point_segment(b,c,d),point_segment(c,a,b),point_segment(d,a,b))


def distance_to_path(p, route):
    return min(point_segment(p, a, b) for a, b in zip(route, route[1:]))


def grid_cell(col, row, xs_count, zs_count, xi, zi, height):
    x0, x1 = [f32(col*24 + 24 * (xi + i) / xs_count) for i in (0, 1)]
    z0, z1 = [f32(row*24 + 24 * (zi + i) / zs_count) for i in (0, 1)]
    h00, h10, h01, h11 = [f32(height(x, z)) for x, z in ((x0,z0),(x1,z0),(x0,z1),(x1,z1))]
    # Actual stock triangles are (00,10,11) and (00,11,01), not the stream diagonal.
    max_gradient = max(math.hypot((h10-h00)/(x1-x0), (h11-h10)/(z1-z0)),
                       math.hypot((h11-h01)/(x1-x0), (h01-h00)/(z1-z0)))
    return (x0,z0,x1,z1), (h00,h10,h01,h11), max_gradient


def cell_counts(col, row):
    return (60 if abs(col*24+12) < 25 else 20, 60 if row == 0 else (24 if row == -1 else (16 if row < 5 else 10)))


def exact_ground(at, height):
    x, z = at
    col, row = math.floor(x/24), math.floor(z/24)
    xn, zn = cell_counts(col,row)
    xi, zi = int((x-col*24)*xn/24), int((z-row*24)*zn/24)
    rect,h,_ = grid_cell(col,row,xn,zn,xi,zi,height)
    u = (x-rect[0])/(rect[2]-rect[0])
    v = (z-rect[1])/(rect[3]-rect[1])
    a,b,c,d = h
    return (1-u)*a + (u-v)*b + v*d if v <= u else (1-v)*a + (v-u)*c + u*d


def prove_route(route, guard, cover, parking, legacy, xz, width, road, height, *, expect_road=True):
    require(all(legacy[0]+6 < x < legacy[2]-6 and legacy[1]+6 < z < legacy[3]-6 for x,z in route),
            "six-metre legacy physics footprint missing")
    require(min(z for _,z in route)-guard > 84, "stock shore props not excluded")
    require(min(z for _,z in route)-guard > 5, "stock lake not excluded")
    distance = min(segment_rect(a,b,rect) for a,b in zip(route,route[1:]) for rect in cover)
    vehicle = min(distance_to_path(p,route)-outer for p,outer in parking)
    require(distance-guard > .50, "settlement structure or garden obstructs guarded sweep")
    require(vehicle-guard > .50, "stock parked rig obstructs guarded sweep")
    length = 0.0
    max_road_distance = 0.0
    pieces = list(zip(route,route[1:]))
    for a,b in pieces:
        length += math.dist(a,b)
        # Road distance is 1-Lipschitz; the sampled bound adds half one interval.
        n = max(1,math.ceil(math.dist(a,b)/.04))
        max_road_distance = max(max_road_distance, *(road(a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n)
            + math.dist(a,b)/(2*n) for i in range(n+1)))
    require(not expect_road or width-max_road_distance-guard > .40, "guarded route leaves authored road width")
    touched = set()
    for a,b in pieces:
        xmin,xmax=sorted((a[0],b[0]))
        zmin,zmax=sorted((a[1],b[1]))
        for col in range(math.floor((xmin-guard)/24),math.floor((xmax+guard)/24)+1):
            for row in range(math.floor((zmin-guard)/24),math.floor((zmax+guard)/24)+1):
                xn,zn = cell_counts(col,row)
                for xi in range(xn):
                    if col*24+(xi+1)*24/xn < xmin-guard-1e-4 or col*24+xi*24/xn > xmax+guard+1e-4:
                        continue
                    for zi in range(zn):
                        if row*24+(zi+1)*24/zn < zmin-guard-1e-4 or row*24+zi*24/zn > zmax+guard+1e-4:
                            continue
                        tile=(col,row,xn,zn,xi,zi)
                        cell,_,_=grid_cell(*tile,height)
                        if segment_rect(a,b,cell) <= guard+1e-4:
                            touched.add(tile)
    require(bool(touched), "no supporting triangles")
    data=[grid_cell(*tile,height) for tile in touched]
    vertical=[val for _,heights,_ in data for val in heights]
    g=max(grad for _,_,grad in data)
    require(math.degrees(math.atan(g)) < 12, "walk gradient over conservative 12 degree bound")
    return {"path_xz":[[round(t,6) for t in p] for p in route], "length_m":round(length,6),
            "min_static_plot_clearance_after_guard_m":round(distance-guard,6),
            "min_stock_parked_vehicle_clearance_after_guard_m":round(vehicle-guard,6),
            "road_margin_after_guard_m":round(width-max_road_distance-guard,6) if expect_road else None,
            "support_triangles":2*len(touched), "terrain_range_m":[round(min(vertical),6),round(max(vertical),6)],
            "max_triangle_slope_deg":round(math.degrees(math.atan(g)),6)}


def vector_rows(source, key):
    m=re.search(r"^const " + key + r" := \[(.*?)^\]",source,re.S|re.M)
    require(m is not None,"missing exact road arrays " + key)
    rows=[]
    for row in re.findall(r'"points":\[(.*?)\]\}',m.group(1),re.S):
        points=re.findall(r"Vector3\(([-+.0-9]+),\s*([-+.0-9]+),\s*([-+.0-9]+)\)",row)
        require(len(points)>1,"missing actual road points")
        rows.append([tuple(map(float,p)) for p in points])
    require(bool(rows),"empty road arrays")
    return rows


def district_path(a, b, rows):
    # Exact topology and near-segment insertion of Rural.road_path; stop if
    # an endpoint component is disconnected instead of treating fallback as a route.
    adj=collections.defaultdict(list)
    for row in rows:
        for u,v in zip(row,row[1:]):
            adj[u].append(v);adj[v].append(u)
    anchors=[]
    anchor_positions={}
    for target in (a,b):
        best=math.inf
        for u,vs in adj.items():
            for v in vs:
                dx,dz=v[0]-u[0],v[2]-u[2]
                sq=dx*dx+dz*dz
                t=max(0,min(1,((target[0]-u[0])*dx+(target[2]-u[2])*dz)/sq)) if sq else 0.
                at=tuple(c+(d-c)*t for c,d in zip(u,v))
                dist=math.hypot(at[0]-target[0],at[2]-target[2])
                if dist<best:
                    best=dist;selected=(u,v,at)
        u,v,p=selected
        anchor=(float(len(anchors)),1e10,0)
        adj[u].remove(v);adj[v].remove(u)
        adj[u].append(anchor);adj[v].append(anchor);adj[anchor]=[u,v];anchors.append(anchor)
        anchor_positions[anchor]=p
    def pos(n):
        return anchor_positions.get(n,n)
    q=[(0.,anchors[0])]
    cost={anchors[0]:0.}
    prev={}
    while q:
        d,u=heapq.heappop(q)
        if u==anchors[1]:break
        if d>cost[u]:continue
        for v in adj[u]:
            alt=d+math.dist(pos(u),pos(v))
            if alt<cost.get(v,math.inf):
                cost[v]=alt;prev[v]=u;heapq.heappush(q,(alt,v))
    require(anchors[1] in prev,"disconnected actual district road graph")
    nodes=[anchors[1]]
    while nodes[-1]!=anchors[0]:
        nodes.append(prev[nodes[-1]])
    parts=[a,*map(pos,reversed(nodes)),b]
    return {"surveyed_length_m":round(sum(math.dist(u,v) for u,v in zip(parts,parts[1:])),5),
            "points_xyz":[[round(c,6) for c in p] for p in parts],"scope":"source map graph, not a native district travel test"}


def verify_geometry(src, contract, policy, adapter):
    loc=src["game/village_layout.gd"]; shore=src["game/shore.gd"]; rural=src["game/rural_layout.gd"]; sett=src["game/settlement.gd"]
    number=lambda src,key: float(literal(src,r"^const "+key+r"\s*:=\s*([0-9.]+)"))
    pair=lambda txt:tuple(map(float,txt.split(",")))
    center=pair(literal(loc,r"^const CENTER := Vector2\(([^)]+)\)"))
    level=number(loc,"LEVEL");rad=number(loc,"ROAD_RADIUS");end=number(loc,"ROAD_END");width=number(loc,"ROAD_HALF_WIDTH")
    legacy_xywh=tuple(map(float,literal(rural,r"^const LEGACY_BOUNDS := Rect2\(([^)]+)\)").split(",")))
    legacy=(legacy_xywh[0],legacy_xywh[1],legacy_xywh[0]+legacy_xywh[2],legacy_xywh[1]+legacy_xywh[3])
    nav=tuple(map(float,literal(loc,r"^const NAV_REGION := Rect2i\(([^)]+)\)").split(",")))
    env=mathenv()
    env.update(ROAD_END=end,ROAD_RADIUS=rad,CENTER=SimpleNamespace(y=center[1]))
    road=gd_numeric(loc,"road_distance","x,z",env)
    gen=mathenv()
    gen.update({k:number(shore,k) for k in ("TRACK_END","TRACK_Z","TRACK_RADIUS","CABIN_Z","CABIN_LEVEL")})
    gen["Village"]=SimpleNamespace(LEVEL=level)
    for name,args in (("waterline","x"),("track_distance","x,z"),("height","x,z")):
        height=gd_numeric(shore,name,args,gen)
    require("a, a+1, a+width+1, a, a+width+1, a+width" in shore and
        "_axis(x, 24, 60 if absf(x+12) < 25 else 20)" in shore and
        "_axis(row*24.0,24,60 if row==0 else (24 if row==-1 else (16 if row<5 else 10)))" in shore and
        "ground.create_trimesh_collision()" in shore, "exact physical checkerboard or topology changed")
    require("root.set_meta(\"orom_shore_terrain\",true)" in shore and "Shore.build_land(self,terrain_material)" in src["game/main.gd"] and
        "if _legacy(Vector2(at.x,at.z)):return true" in src["game/world_stream.gd"], "physical owner or legacy readiness changed")
    require("if Rural.LEGACY_BOUNDS.grow(5).has_point(Vector2(at.x,at.z)): return false" in src["game/rural_world.gd"] and
        "Vector3(.30,3.0,.30)" in src["game/rural_world.gd"], "rural colliders may enter legacy")
    require("rng.randf_range(-1.5,82.0)" in src["game/main.gd"] and "_rock_collision(rock,diameter*0.44,diameter*0.24)" in src["game/main.gd"] and
        "Vector4(9, 30, 0.9, 0.8)" in src["game/nature.gd"] and "const CABIN_Z := 21.0" in shore,
        "coast rock, tree or lodge exclusion no longer justified")
    require("collision_layer=1" in sett and "center.x<site_center.x" in sett and
        all(k in sett for k in ("Vector3(side*8.35,0,-11.7)", "var rear:=7.6", "Vector3(length,.96,.12)",
              "Vector3(.28,2.2,.28)", "Vector3(x,0,-10.1)", "Vector3(-6.25,-.2,-7.25)", "Vector3(0,2.92,0)")),
        "settlement plot envelope anchors changed")
    plots=[pair(p) for p in re.findall(r'"center":Vector2\(([^)]+)\)',loc)]
    plots.append(pair(literal(loc,r"^const COMMUNITY := Vector2\(([^)]+)\)")))
    require(len(plots)==4 and all(abs(c[0])==26 for c in plots),"three houses + one service required")
    cover=[]
    # Conservative envelope larger than the continuous local box/fence/door
    # bounds, including porch posts, tea yard benches, raised floors and trunks.
    for x,z in plots:
        rect = (x-9.25,z-10.0,x+13.25,z+10.0) if x<0 else (x-13.25,z-10.0,x+9.25,z+10.0)
        cover.append(rect)
    park=[pair(p) for p in re.findall(r'"at":Vector2\(([^)]+)\)',loc)]
    require(len(park)==2 and "Vector3(1.88,0.25,4.58)" in src["game/vehicle.gd"] and
        "car._add_box(BAGGAGE_AT,BAGGAGE_SIZE)" in src["game/pass_wagon.gd"],"parked rig witness changed")
    vehicles=[(p,3.25) for p in park] # larger than stock rigid boxes, conservatively includes door play
    guard=number(policy,"GUARD_RADIUS");r=float(literal(src["game/player.gd"],r"capsule\.radius = ([0-9.]+)"))
    require(guard>=r+.039 and number(policy,"STANDING_HEIGHT")==float(literal(src["game/player.gd"],r"var _standing_height := ([0-9.]+)")),
            "guard smaller than pinned player envelope")
    require("const PLAYER_RADIUS:=.33" in src["game/world_save.gd"],"stock migration guard changed")
    seed=pair(literal(policy,r"^const START_XZ := Vector2\(([^)]+)\)"))
    expect_y=number(policy,"START_SUPPORT_Y"); lift=number(policy,"START_FOOT_LIFT")
    require((seed[0],expect_y,seed[1])==tuple(contract["candidate_new_boot"]["support_xyz"]) and
        (seed[0],expect_y+lift,seed[1])==tuple(contract["candidate_new_boot"]["feet_xyz"]),"policy/contract pose mismatch")
    require(nav[0]+6<seed[0]<nav[0]+nav[2]-6 and nav[1]+6<seed[1]<nav[1]+nav[3]-6,"spawn must be genuinely in first village")
    floor=exact_ground(seed,height)
    require(abs(floor-expect_y)<1e-5 and abs(height(*seed)-expect_y)<1e-5 and abs(lift-.06)<1e-9,"incorrect physical floor or restore-compatible lift")
    require("player.global_position = at" in adapter and "player.set(\"last_safe_position\", at)" in adapter and
        "var at := ground + Vector3.UP * Policy.START_FOOT_LIFT" in adapter,"runtime candidate pose drift")

    def lane(direction):
        t=[(0.5*math.pi)*i/24 for i in range(1,25)]
        return [seed,(center[0]-rad,seed[1]+direction*6),(center[0]-rad,center[1]+direction*end),
                *[(center[0]-rad*math.cos(a),center[1]+direction*(end+rad*math.sin(a))) for a in t],
                (center[0],205.0 if direction>0 else 108.0)]
    lead_in=vector_rows(rural,"BASE_ROADS")[0][:2]
    require(lead_in==[(0.,6.5,194.),(0.,7.2,216.)] and
            "smoothstep(190.0,198.0,z)" in shore and "6.5+smoothstep(198.0,216.0,z)*0.7" in shore,
            "north road graph/legacy grade changed")
    # The stock loop meets the narrower center of the separately surveyed
    # north exit at z=194. Use the same 2.8 m bound for both (valley is 3.3 m).
    def north_road(x,z):
        return min(road(x,z),point_segment((x,z),(0.,194.),(0.,216.)))
    def prove(path,c=cover, p=vehicles, expect_road=True, r=road):
        return prove_route(path,guard,c,p,legacy,seed,width,r,height,expect_road=expect_road)
    south=lane(-1);north=lane(1);spur=[seed,center]
    results={"south_existing_approach":prove(south), "north_existing_district_exit":prove(north,r=north_road),
             "center_map_marker":prove(spur,expect_road=False)}
    stream_text=literal(rural,r"(?s)const STREAM := \[(.*?)\]\nconst BASE_LANDMARKS")
    stream=[(float(x),float(z)) for x,z in re.findall(r"Vector3\(([-+.0-9]+),[-+.0-9]+,([-+.0-9]+)\)",stream_text)]
    require(len(stream)==20,"exact stream reach changed")
    stream_half=number(rural,"STREAM_HALF_WIDTH")
    for key,route in zip(results,(south,north,spur)):
        d=min(segment_distance(a,b,c,d) for a,b in zip(route,route[1:]) for c,d in zip(stream,stream[1:]))
        require(d>stream_half+guard+10,"physical stream overlaps route")
        results[key]["min_stream_clearance_after_guard_m"]=round(d-stream_half-guard,6)
    negatives={}
    faults=[("off_road", lambda:prove([seed,(0.,126.),(0.,108.)])),
            ("new_thin_obstruction",lambda:prove(north,cover+[(-10.02,168.11,-9.98,168.13)],r=north_road)),
            ("parked_body_on_spawn",lambda:prove([seed,center],p=vehicles+[(seed,3.25)],expect_road=False)),
            ("legacy_boundary_crossed",lambda:prove(north+[(0.,220.)],r=north_road))]
    for name,task in faults:
        try:
            task()
        except Failure as exc:
            negatives[name]=str(exc)
        else:
            raise Failure("negative accepted: " + name)
    roads=[p for k in ("BASE_ROADS","RIDGE_ROADS","HIGHLAND_ROADS") for p in vector_rows(rural,k)]
    result_paths={x["site"]:district_path((0.,6.5,194.),tuple(x["position"]),roads) for x in contract["mapping"][1:]}
    require(all(len(row["points_xyz"])>=9 for row in result_paths.values()),"bad district connection")
    return {"physical_source":"pinned stock Shore._grid collision triangles, continuous segment/box sweep, source road graph",
            "feet_xyz":[seed[0],round(floor+lift,6),seed[1]],"floor_y_m":floor,"stock_capsule_radius_m":r,
            "sweep_guard_radius_m":guard,"static_plot_envelopes":[list(x) for x in cover],
            "parked_rig_radius_m":3.25,"routes":results,"other_villages_map_routes":result_paths,
            "negative_controls":negatives,
            "not_native":"No live NPC, vehicle, rendering, physics startup or handheld result. Runtime probe and matched native replay still required."}
