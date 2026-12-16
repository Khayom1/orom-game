"""Independent source-only geometry. No project imports or engine calls."""
import json
import math
import re
from itertools import pairwise, product


def need(ok, note):
    if not ok:
        raise ValueError(note)


def match(text, pattern):
    m = re.search(pattern, text, re.S)
    need(m is not None, "source construct missing: " + pattern[:90])
    return m


def anchors(text, *parts):
    for token in parts:
        need(token in text, "missing stock construct: " + token[:90])


def values(text):
    return tuple(float(val) for val in text.split(","))


def vectors(text):
    return [values(row) for row in re.findall(r"Vector3\(([^()]+)\)", text)]


def rounded(x):
    return round(x, 8)


def segment_box(a, b, box):
    """Convex piecewise-quadratic minimization, including zero-width boxes and corners."""
    delta = tuple(v - u for u, v in zip(a, b))
    cuts = {0., 1.}
    for i in (0, 1):
        if delta[i]:
            for end in (box[i], box[i+2]):
                t = (end - a[i]) / delta[i]
                if 0 < t < 1:
                    cuts.add(t)
    options = set(cuts)
    for lo, hi in pairwise(sorted(cuts)):
        num = den = 0.
        for i in (0, 1):
            mid = a[i] + .5 * (lo + hi) * delta[i]
            if mid < box[i] or mid > box[i+2]:
                bound = box[i] if mid < box[i] else box[i+2]
                num += (bound - a[i]) * delta[i]
                den += delta[i] ** 2
        if den:
            options.add(max(lo, min(hi, num / den)))

    def distance(t):
        coords = [a[i] + t * delta[i] for i in (0, 1)]
        return math.hypot(*(max(0., box[i] - x, x - box[i+2]) for i, x in enumerate(coords)))
    return min(map(distance, options))


def graph(stock):
    art = stock["rural_anchors"]
    layout = stock["rural_layout"]
    house, venue = art.split("var transform:=frame(site,site.community)")
    anchors(art, "Basis(Vector3.UP,-PI/2 if center.x<site.center.x else PI/2)",
            "if b not in data.edges[a]: data.edges[a].append(b)",
            "if a not in data.edges[b]: data.edges[b].append(a)",
            "lanes.sort_custom(func(a,b): return result.nodes[a].z<result.nodes[b].z)",
            "for index in range(1,lanes.size()): _link(result,lanes[index-1],lanes[index])",
            "_node(result,lane,Vector3(site.center.x,site.level+.02,at.z))",
            '_link(result,prefix+"gate",prefix+"lane")', "_link(result,id,lane)")
    anchors(house, 'home.yard', "Vector3(-3.6,.02,-9)", "Vector3(-3.6,.02,-12.7)",
            'Vector3(-3 if index==0 else 3,.02,2.05)', 'id+("_left_room" if index==0 else "_right_room")',
            '_link(result,outdoor,id+"_gate")', '_link(result,seat_id,id+"_"+data[3])')
    anchors(layout, '"center":Vector2(-250,800),"level":34.0', '"community":Vector2(-221,824),"service":"bakery"',
            '"household":"bog_family_01"', "Rect2(-768.0,-24.0,1536.0,2176.0)")
    homes = {k: values(center) for k, center in re.findall(r'"id":"(bog_home_\d+)","name":"[^"]+","center":Vector2\(([^()]+)\)', layout)}
    need(homes == {"bog_home_01": (-279., 776.), "bog_home_02": (-221., 776.),
                   "bog_home_03": (-279., 824.)}, "wrong home bases")
    home = "bog_home_01"
    origins = {home: homes[home], "bogiston": (-221., 824.)}
    positions, links = {}, set()

    def point(prefix, name, coord):
        x, z = origins[prefix]
        dx, dy, dz = coord
        # Exact quarter-turn map, not a fitted frame from the reported coordinates.
        nx, nz = (-dz, dx) if x < -250 else (dz, -dx)
        positions[prefix+"_"+name] = list(map(rounded, (x+nx, 34.+dy, z+nz)))

    def link(x, y):
        links.add(tuple(sorted((x, y))))

    for prefix, fragment in ((home, house), ("bogiston", venue)):
        parts = match(fragment, r"for part in (\[\[.*?\]\]):")[1]
        for name, xyz in re.findall(r'\["([^"]+)",Vector3\(([^()]+)\)\]', parts):
            point(prefix, name, values(xyz))
        edges = json.loads(match(fragment, r"for edge in (\[\[.*?\]\]):")[1])
        for first, last in edges:
            link(prefix+"_"+first, prefix+"_"+last)
    point(home, "yard", (-3.6, .02, -9))
    point(home, "gate", (-3.6, .02, -12.7))
    link(home+"_yard", home+"_gate")
    for i, (x, end) in enumerate(((-3, "left_room"), (3, "right_room")), 1):
        point(home, "bed_"+str(i), (x, .02, 2.05))
        link(home+"_bed_"+str(i), home+"_"+end)
    for seat, xyz in re.findall(r'\["(sofa_[ab])",Vector3\(([^()]+)\),true,"sofa_hall"\]', house):
        point(home, seat, values(xyz))
        link(home+"_"+seat, home+"_sofa_hall")
    for key, (x, z) in (homes | {"bogiston": origins["bogiston"]}).items():
        positions[key+"_lane"] = [-250., 34.02, z+(-3.6 if x < -250 else 3.6)]
        link(key+"_gate", key+"_lane")
    for lhs, rhs in pairwise(sorted((k for k in positions if k.endswith("_lane")), key=lambda k: positions[k][2])):
        link(lhs, rhs)
    return positions, links


def parcel_bounds(stock, cross):
    """These are peer comparisons to the frozen review extents, not world solids."""
    rects = {}
    old = cross["p021_p022"].decode()
    anchors(old, "Vector3(9.14,.24,BACK-PAVING_DEPTH+.05)", "if plot.center.x< -250.0 else PI/2.0")
    for key, center in re.findall(r'"id":"(bog_infill_0[12])"[^\n]*?"center":Vector2\(([^()]+)\)', old):
        x, z = values(center)
        lo, hi = (-4.32, 9.49) if x < -250 else (-9.49, 4.32)
        rects[key] = (x+lo, z-4.67, x+hi, z+4.67)
    for key, coord in re.findall(r"const (PAD|REAR_YARD|YARD_FOOTWAY|YARD_LINK):=Rect2\(([^()]*)\)", cross["p023"].decode()):
        x, z, w, h = values(coord)
        rects["p023_"+key] = (x, z, x+w, z+h)
    park = cross["parking38"].decode()
    dims = {kind: values(half) for kind, half in re.findall(r'"(\w+)":\{"model":[^\n]+?"half":Vector2\(([^()]+)\)', park)}
    bays = re.findall(r'"id":"(pool_\w+)","kind":"(\w+)","site":"\w+","at":Vector2\(([^()]+)\),"yaw":([-.0-9]+)', park)
    need(len(rects) == 6 and len(bays) == 17 and len(dims) == 6, "wrong parcel/bay set")
    for name, kind, at, angle in bays:
        x, z = values(at)
        u, v = dims[kind]
        c, s = abs(math.cos(float(angle))), abs(math.sin(float(angle)))
        rx, rz = u*c+v*s+1., u*s+v*c+1.
        rects["review_plus_1m_"+name] = (x-rx, z-rz, x+rx, z+rz)
    anchors(stock["product_world"], '"id":"bogiston_pickup"', '"at":Vector2(-235,840),"yaw":0.0')
    rects["stock_pickup_preservation_extent"] = (-238.3, 836.7, -231.7, 843.3)
    chekal = json.loads(cross["chekal_active_none"])
    need(chekal["native_or_current_scene_mounted"] is False and len(chekal["plots"]) == 2, "Chekal not source only")
    for name, plot in chekal["plots"].items():
        a, b = plot["geometry_and_stock_placement"]["full_scope_envelope_xz"]
        rects["north_proposal_"+name] = (*a, *b)
    pen, goat = map(json.loads, (cross["goat_hold"], cross["goat_source"]))
    path = pen["provisional_path_xz"]
    need(pen["may_mount"] is False and pen["actual_any_save_write"] is False and pen["source_allocation_only"] is True and
         pen["native_accept_interface_present"] is False and pen["blocked_cross_cut"]["holds_joint_mount"] is True and
         pen["caretaker"] == "bog_aziz" and pen["home"] == "bog_home_03" and
         pen["provisional_pen_xz"] == goat["transverse_parcel_xz"] and path == goat["hypothesis_only_service_care_route"],
         "wrong goat cut")
    rects["corrected_goat_pen"] = tuple(pen["provisional_pen_xz"])
    care = []
    for a, b in pairwise(path):
        need(a[0] == b[0] or a[1] == b[1], "non-orthogonal caretaking leg")
        care.append((min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1])))
    travel = json.loads(cross["travel_hold"])
    need(travel["selected_authorized_composition_sha256"] is None and travel["admit_v2_west_feeder_with_approved_p021"] is False
         and travel["native_witness_run"] is False and travel["placement_or_save_edits_permitted"] is False,
         "premature feeder")
    anchors(cross["travel"].decode(), "static var _armed := false", "const BOG_JOIN := Vector3(-250.0, 34.0, 789.6)")
    return rects, care, goat["body_sweep_radius_m"]+goat["extra_clearance_budget_m"]


def corners_for(route, step, radius):
    corners, cells = set(), set()
    for p, q in pairwise(route):
        spans = []
        for j, offset in enumerate((-768, -24)):
            low = math.floor((min(p[j], q[j])-radius-offset)/step)
            high = math.floor((max(p[j], q[j])+radius-offset)/step)
            spans.append(range(offset+low*step, offset+(high+1)*step, step))
        for x, z in product(*spans):
            cells.add(((x+768)//64, (z+24)//64))
            corners.update(product((x, x+step), (z, z+step)))
    return corners, [list(p) for p in sorted(cells)]


def heights(stock, all_corners):
    text = stock["rural_layout"]
    anchors(text, "1.0-smoothstep(48.0,76.0,maxf(absf(d.x),absf(d.y)))",
            "1.0-smoothstep(49.0,82.0,Vector2(x+380,z-718).length())",
            "absf(ground-stream.y)*2.4+9.0,15.0,85.0", "absf(ground-road.y)*2.8+11.0,15.0,95.0",
            "if z<=RIDGE_ENTRY_Z:return value", "const RIDGE_ENTRY_Z := 1792.0",
            "absf(Vector2(x-c.x,maxf(absf(z-c.y)-26.0,0.0)).length()-12.0)")
    roads = text.split("const BASE_ROADS := [", 1)[1].split("\n]", 1)[0]
    strips = [(float(width), vectors(poly)) for width, poly in re.findall(r'"width":([0-9.]+),"points":\[(.*?)\]\}', roads, re.S)]
    river = vectors(text.split("const STREAM := [", 1)[1].split("]", 1)[0])
    need(len(strips) == 4 and len(river) == 20, "stock roads/stream mismatch")

    def project(p, a, b):
        dx, dz = b[0]-a[0], b[2]-a[2]
        along = max(0., min(1., ((p[0]-a[0])*dx + (p[1]-a[2])*dz)/(dx*dx+dz*dz)))
        return math.dist(p, (a[0]+dx*along, a[2]+dz*along)), a[1]+(b[1]-a[1])*along

    rivers = {}
    for p in all_corners:
        x, z = p
        need(max(abs(x+250), abs(z-800)) <= 48 and math.dist(p, (-380, 718)) >= 82 and
             max(abs(x-280), abs(z-1530)) >= 76 and 280 < z < 1792 and math.dist(p, (-147.7, 999.791304347826)) > 38,
             "grade not guaranteed by the source terrace")
        rivers[p] = min(project(p, a, b)[0] for a, b in pairwise(river))
        need(rivers[p] >= 85, "river grading active")
        scores = [(*project(p, a, b), width) for width, strip in strips for a, b in pairwise(strip)]
        for cx, cz, grade in ((-250, 800, 34), (280, 1530, 92)):
            scores.append((abs(math.hypot(x-cx, max(0, abs(z-cz)-26))-12), grade, 3))
        d, h, w = min(scores, key=lambda entry: entry[0])
        need(h == 34 or d >= w + max(15., min(95., abs(34.-h)*2.8+11.)), "non-flat shoulder")
    return rivers


def indoor(stock):
    """Only the two specified center-to-solid and home approach probes; not an indoor sweep."""
    s = stock["settlement"]
    anchors(s, "node.rotation.y = -PI/2 if center.x<site_center.x else PI/2", "Model.collider(body,at,size)",
            "service_counter=node.to_global(Vector3(-3.8,.02,2.8))", "service_staff=node.to_global(Vector3(-4.0,.02,4.55))",
            "_solid(furniture,body,Vector3(-4.9,.52,2.8),Vector3(1.20,1.04,3.3),WOOD",
            "_solid(art,body,Vector3(x,.25,3.55),Vector3(1.60,.40,2.10)", "node.to_global(Vector3(x,.02,2.05))",
            "_bench(furniture,body,Vector3(1.0,0,-.32),0,accent,2.45)", "Vector3(length,.64,.54)")
    anchors(stock["model"], "var shape := BoxShape3D.new()", "shape.size = size", "col.transform = Transform3D(rotation, at)")
    anchors(stock["village_residents"], "shape.radius = 0.30", "func _final_step_clear(", "query.collision_mask = 1|16",
            "query.exclude=excluded", "var fractions := space.cast_motion(query)", "nav.get_id_path(start,end,false)",
            "_refresh_vehicle_obstacles()", "if not _final_step_clear(last,exact):")
    anchors(stock["rural_residents"], "shape.radius=.29;shape.height=1.65", "func _spawn_clear(")
    x, _, z = vectors(match(s, r"service_staff=node\.to_global\((Vector3\([^)]+\))\)")[1])[0]
    solid = next(line for line in s.splitlines() if "_solid(furniture,body,Vector3(-4.9,.52,2.8)" in line)
    (cx, _, cz), (w, _, depth) = vectors(solid)
    box = (cx-w/2, cz-depth/2, cx+w/2, cz+depth/2)
    probe = (x, z)
    gap = segment_box(probe, probe, box)
    anchors(stock["rural_anchors"], '["staff",Vector3(-4,.02,4.55)]', '["assistant",Vector3(-2.4,.02,2.8)]')
    need(abs(gap-math.sqrt(.10)) < 1e-9 and .30 < gap < .425, "counter edge mismatch")
    return {
        "counter_solid_local_xz": list(map(rounded, box)), "baker_staff_local_xz": list(probe),
        "baker_center_to_counter_solid_xz_m": rounded(gap),
        "minus_stock_final_step_query_0p30_mm": rounded((gap-.30)*1000),
        "minus_hypothetical_parcel_envelope_0p425_mm": rounded((gap-.425)*1000),
        "shopkeeper_center_to_same_solid_xz_m": rounded(segment_box((-2.4, 2.8), (-2.4, 2.8), box)),
        "bed_feet_to_bed_solid_xz_m": rounded(3.55-2.10/2-2.05),
        "sofa_feet_to_bench_solid_xz_m": rounded(-.32-.54/2+1.03),
        "spawn_clear_query_radius_m_separate": .29,
        "caveat": "The 0.30 m is a final-step query; 0.425 m is only a parcel review assumption. Neither infers actor size, a blocker, movement, contact, door state, seat availability or staffing.",
    }


def stream(stock, pos, snapshot):
    life, world, ws = (stock[k] for k in ("rural_life", "rural_world", "world_stream"))
    anchors(ws, "const PHYSICS_RADIUS:=80.0", "const RETAIN_MARGIN:=16.0", "const CELL_SIZE:=64.0",
            "const UNLOAD_DELAY_MS:=1800", "GRID_STEPS:=[2.0,4.0,8.0,32.0]",
            "for pin in _pins:_request_region", "if wanted.has(cell):continue", "if _distance(rect,at)<PHYSICS_RADIUS+RETAIN_MARGIN",
            "if record.physics and not request.physics and now-int(record.last_physical)<UNLOAD_DELAY_MS:continue")
    anchors(life, "const NEAR_DISTANCE:=225.0", "const FAR_DISTANCE:=250.0", "if not loaded or distance>FAR_DISTANCE:_deactivate(id)",
            "if person.site==id and not rural_world.is_ground_ready(person.position):ready=false;break")
    anchors(world, "const SITE_LOAD:=280.0", "const SITE_UNLOAD:=340.0")
    observer = (-388., 800.)
    center = math.dist(observer, (-250., 800.))
    distances = {}
    for name in ("bog_home_01_bed_1", "bog_home_01_bed_2", "bogiston_staff", "bogiston_assistant"):
        x, _, z = pos[name]
        i, j = math.floor((x+768)/64), math.floor((z+24)/64)
        x0, z0 = -768+i*64, -24+j*64
        distance = segment_box(observer, observer, (x0, z0, x0+64, z0+64))
        distances[name] = {"chunk": [i, j], "observer_to_chunk_m": rounded(distance)}
        need(distance < 80 if "bed" in name else distance > 96, "chunk distinction lost")
    old = snapshot["stale_stock_scope_negative"]
    need(center == old["site_center_distance_m"] == 138 and
         distances["bogiston_staff"]["observer_to_chunk_m"] == old["actual_counter_cell_distance_m"], "wrong stream counterexample")
    return {"one_hypothetical_observer_xz": list(observer), "site_center_distance_m": center, "cell_distances": distances,
            "physical_request_radius_m": 80, "outer_retention_radius_m": 96, "eligible_demotion_delay_ms": 1800,
            "assumptions": "One observer, previously activated built site, no pins or other observers. Eligible is not observed. Initial activation has a separate current-ground test."}


def verify(stock, cross, snapshot, roles):
    pos, links = graph(stock)
    rects, care, width = parcel_bounds(stock, cross)
    paths = snapshot["authored_graph_witnesses"]
    need(len(paths) == 6 and set(roles) == {"bog_rustam", "bog_mavluda"}, "wrong role scope")
    anchors(stock["rural_life"], 'var travel:=delta*(1.63 if value.state=="shelter" else 1.17)', "const STEP:=0.5",
            "if not near:_advance_far(value,delta)", "if not continuing and (wanted!=value.activity",
            "value.route=Anchors.route(anchors[value.site],value.position,str(goal.id))")
    anchors(stock["climate"], "const SECONDS_PER_HOUR := 60.0")
    out, lattices, whole = {}, [], set()
    for actor, role in roles.items():
        bed, work, sofa = (role[k] for k in ("stock_bed", "stock_work_anchor", "stock_indoor_sofa"))
        names = (("bed_to_work", bed, work), ("work_to_bed", work, bed), ("work_to_weather_sofa", work, sofa))
        for key, origin, end in names:
            label = actor + "_" + key
            witness = paths[label]
            ids = witness["source_graph_node_ids"]
            need(len(set(ids)) == len(ids) and ids[0] == origin == witness["from_source_anchor"] and
                 ids[-1] == end == witness["to_source_anchor"] and witness["id"] == label and
                 all(tuple(sorted(edge)) in links for edge in pairwise(ids)), "bad route or wrong actor")
            need(all(node in ids for node in ("bog_home_01_gate", "bogiston_gate", "bogiston_hall", "bogiston_aisle_back")), "missing gate")
            xyz = [pos[node] for node in ids]
            need(xyz == witness["source_graph_xyz_m"], "source-frame discrepancy")
            distance = math.fsum(math.dist(a, b) for a, b in pairwise(xyz))
            need(rounded(distance) == witness["source_length_m"], "length drift")
            need(all(witness[k] is False for k in ("actual_heightmap_currently_observed", "actual_runtime_clearance", "staffed_arrival_observed")), "safety elevation")
            xz = [(x, z) for x, _, z in xyz]
            radius = witness["source_capsule_radius_m"]
            need(radius == .425, "not the frozen parcel guard")
            need(any(a[0] == b[0] == -250 and min(a[1], b[1]) < 789.6 < max(a[1], b[1]) for a, b in pairwise(xz)), "shared unarmed feeder junction missing")
            margins = {name: rounded(min(segment_box(a, b, box) for a, b in pairwise(xz))-radius) for name, box in rects.items()}
            margins["corrected_goat_care_route"] = rounded(min(segment_box(a, b, box) for a, b in pairwise(xz) for box in care)-radius-width)
            need(margins == witness["named_crosscut_margins_m"] and min(margins.values()) == witness["smallest_listed_other_geometry_margin_m"] == 7.175, "non-route clearance discrepancy")
            need(all(v == 34.02 for _, v, _ in xyz), "anchor height mismatch")
            rows = {"length_m": rounded(distance), "source_edges": len(ids)-1,
                    "limiting_named_parcel": min(margins, key=margins.get), "parcel_margin_m": min(margins.values()),
                    "provisional_caretaker_margin_m": margins["corrected_goat_care_route"],
                    "counted_static_margins": len(margins)}
            if key == "bed_to_work":
                # A schedule change is not an arrival. This idealized fixed-step scenario
                # starts at an empty far-graph bed, never a saved or actual actor position.
                ideal = math.ceil(distance / (1.17 * .5)) * .5
                rows["ideal_far_seconds_at_1p17mps_half_s_ticks_only"] = ideal
                rows["hypothetical_first_arrival_game_minute_if_depart_at_shift_start"] = role["half_open_shift_minutes"][0]+ideal
                need(paths[actor+"_work_to_bed"]["source_graph_node_ids"] == ids[::-1], "route reverse drift")
            out[label] = rows
            for step in (2, 4, 8):
                cells, keys = corners_for(xz, step, radius)
                proof = witness["stock_terrain_source_lattice"][str(step)]
                need(proof["unique_corners"] == len(cells) and proof["candidate_chunk_intersection_keys_not_currently_loaded"] == keys and proof["height_plane_m"] == 34, "corner set mismatch")
                whole.update(cells)
                lattices.append((cells, proof))
    rivers = heights(stock, whole)
    for cells, proof in lattices:
        need(rounded(min(rivers[p] for p in cells)) == proof["min_stream_distance_to_corners_m"], "stream grade mismatch")
    return {"routes": out, "crosscut_distances_compared": sum(r["counted_static_margins"] for r in out.values()),
            "unique_lattice_coordinates_across_all_routes_and_2_4_8m_steps": len(whole),
            "analytic_terrain_plane_m": 34, "authored_anchor_grade_m": 34.02,
            "unarmed_v3_shared_junction_xz_m": [-250., 789.6], "indoor": indoor(stock),
            "near_stream_counterexample": stream(stock, pos, snapshot),
            "meaning": "Far graph witnesses only. Near A* checks actual navigation, doors and vehicles separately. The ideal travel times are not staffing, observed arrival, weather, occupancy or schedule enforcement."}
