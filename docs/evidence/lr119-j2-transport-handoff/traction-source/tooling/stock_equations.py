"""Read exact committed #90 objects. Reduce a whitelist of stock arithmetic RHSs.

No physical execution: inputs are illustrative scalars for one supported patch.
No tag, branch or remote is resolved. Git runs only local object plumbing.
"""
import ast
import hashlib
import math
import operator
import os
import re
import subprocess

from traction_receipt import STOCK, SURFACES, ANCHORS, need

TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
CAR="96a752486d3a60a50f44a5af59143af98a7de474"
FILES=("game/vehicle.gd game/product_world.gd game/main.gd game/main.tscn game/lan_session.gd "
       "game/interaction.gd game/settings_panel.gd game/player.gd game/phone.gd game/touch_controls.gd game/vehicle_door.gd "
       "game/village_vehicle.gd game/rural_pickup.gd game/settlement.gd game/village_layout.gd "
       "game/rural_layout.gd game/shore.gd qa/vehicle_parking_world_test.gd qa/vehicle_dynamics_test.gd "
       "project.godot").split()


def oid(kind,raw):
    return hashlib.sha1(f"{kind} {len(raw)}\0".encode("ascii")+raw).hexdigest()


def objects(bare,mark):
    def git(*args):
        return subprocess.check_output(["git","--no-replace-objects","--git-dir="+str(bare),*args],
          env={"PATH":os.environ["PATH"],"LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1",
               "GIT_CONFIG_GLOBAL":os.devnull,"GIT_NO_LAZY_FETCH":"1","GIT_TERMINAL_PROMPT":"0",
               "GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":""})
    def read(kind,key):
        payload=git("cat-file",kind,key)
        need(oid(kind,payload)==key,"bad_git_object_"+key)
        return payload
    commit=read("commit",STOCK)
    mark("exact_commit_and_tree",commit.startswith(f"tree {TREE}\n".encode()))
    def tree(key):
        raw=read("tree",key)
        result={}
        while raw:
            entry,raw=raw.split(b"\0",1)
            mode,name=entry.split(b" ",1)
            key,raw=raw[:20],raw[20:]
            name=name.decode("utf-8")
            need(name not in result and len(key)==20 and "/" not in name,"tree_name_or_key")
            result[name]=(mode,key.hex())
        return result
    root=tree(TREE)
    items={}
    for name in ("game","qa"):
        mode,ref=root[name]
        need(mode==b"40000","tree_shape")
        items.update({name+"/"+f:v for f,v in tree(ref).items()})
    items["project.godot"]=root["project.godot"]
    all_game={path for path in items if path.startswith("game/") and path.endswith(".gd")}
    mark("game_gd_inventory",len(all_game)==82 and all(m!=b"40000" for p,(m,_) in items.items() if p.startswith("game/")))
    files={}
    for path in sorted(all_game.union(FILES)):
        mode,key=items[path]
        need(mode==b"100644","not_regular_file")
        files[path]=read("blob",key).decode("utf-8")
    mark("exact_vehicle_blob",items["game/vehicle.gd"][1]==CAR)
    mark("all_gd_and_pins_rehashed",len(files)==86)
    mark("additive_observer_path_absent","qa/lr116" not in items)
    return files, {k:items[k][1] for k in FILES}


def facts(src,mark):
    v=src["game/vehicle.gd"].splitlines()
    g=src["game/vehicle.gd"]
    p=src["game/product_world.gd"]
    c=src["game/touch_controls.gd"]
    q=src["qa/vehicle_parking_world_test.gd"]
    mark("contact_assignment_before_fast_return",v[413].strip()=="_tyre_contact_previous[index]=contact"
         and v[414].strip()=="if tangent.length()>.6:return Vector3.ZERO")
    mark("stale_surface_on_miss",v[451].strip().endswith("(hit.normal as Vector3).dot(up)>0.18")
         and v[455].strip()=="_tyre_contact_previous[index]=Vector3(INF,INF,INF)"
         and v[456].strip()=="continue" and "contact_surfaces" not in "".join(v[452:457]))
    mark("stock_contact_not_recast","var contact: Vector3 = hit.position" in v[458] and
         "Rural.surface(contact)" in v[470] and "contact_surfaces[index] = surface" in v[471]
         and "_contact_shear_force(index,contact," in v[480])
    mark("stock_mask_and_reach","SPRING_TRAVEL+WHEEL_RADIUS),1|16)" in v[447] and "query.exclude = [get_rid()]" in v[448])
    mark("normal_and_load_not_in_telemetry","func telemetry()" in v[633] and
         all(x not in v[634] for x in ("normal","traction_limit","force_pair","load","rid","shape","wheel_spins")))
    mark("stock_motion_projection_not_slip","wheel_spins[index] -= long_speed/WHEEL_RADIUS*dt" in v[487]
         and "long_speed := velocity_at.dot(wheel_forward)" in v[468])
    mark("accepted_contact_point_is_local_cache_only",g.count("_tyre_contact_previous[index]=")==2 and
         "if not network_authority: return" in v[421] and "if not network_authority and _remote_valid:" in v[498])
    mark("exit_clears_driver","set_drive_input(0,0,1)\n\t\tengine_running = false" in g and
         "elif not vehicle.leave(game.player):" in p and "seat=-1" in p)
    mark("inactive_or_streaming_brakes", "0.0 if active else 1.0" in v[430] and
         "if streaming_blocked: pedal=0.0;brake=1.0" in v[431])
    mark("opposite_pedal_branch_is_not_reverse_at_speed","absf(speed_mps)>0.75" in v[434] and
         "brake = maxf(brake,absf(pedal))" in v[435] and "pedal = 0.0" in v[436])
    mark("first_fleet_beach", "vehicle = Vehicle.new()" in p and "fleet.append(vehicle)" in p and
         'car.set_meta("vehicle_id","beach")' in p and "vehicle.configure(game._shore_height, game.climate)" in p)
    mark("drive_command_path","var drive: Vector3 = game.controls.drive_input()" in p and
         "if not game.controls.enabled or focus or transition: drive=Vector3(0,0,1)" in p and
         "elif seat==0: vehicle.set_drive_input(drive.x,drive.y,drive.z)" in p)
    mark("stock_pedal_inputs", all(x in c for x in ('&"accelerate" in action_fingers.values()',
        '&"brake" in action_fingers.values()', 'keyboard_keys.get(KEY_W,false)','keyboard_keys.get(KEY_SPACE,false)',
        'keyboard_keys.get(KEY_S,false)','elif reverse_selected: throttle = -throttle',
        "return Vector3(throttle,steering,brake)")))
    mark("exit_animation_and_forced_brake","if _boarding_clock>=1.10:" in p and
         "vehicle.reset_controls()" in p and "game.controls.reset_input()" in p)
    mark("stock_clock_and_scene","common/physics_ticks_per_second=60" in src["project.godot"] and
         'run/main_scene="res://game/main.tscn"' in src["project.godot"])
    mark("only_direct_weather_call_site",[(k,n+1) for k,t in src.items() if k.startswith("game/") and k.endswith(".gd")
         for n,line in enumerate(t.splitlines()) if re.search(r"\.\s*set_weather\s*\(",line)]==[("game/settlement.gd",176)])
    mark("settlement_only_and_two_placements", "for car in vehicles: car.set_weather(" in src["game/settlement.gd"] and
         "settlement.update_climate(state)" in src["game/main.gd"] and
         re.findall(r'"id":"(family_[^"]+_car)"',src["game/village_layout.gd"])==["family_01_car","family_03_car"])
    mark("no_direct_external_wetness_assignment",not any(re.search(r"\.\s*wetness\s*=(?!=)",val)
         for k,val in src.items() if k.startswith("game/") and k.endswith(".gd")))
    mark("configuration_not_weather",v[89].strip()=="climate = climate_model" and "var wetness := 0.0" in g
         and "var rain := 0.0" in g and "set_weather" not in "".join(v[87:91]))
    mark("beach_and_inland_surface_paths", "return Shore.surface(at)" in src["game/rural_layout.gd"] and
         'if road.x<road.z: return &"gravel"' in src["game/rural_layout.gd"] and
         'return &"sand"' in src["game/shore.gd"] and 'return &"ground"' in src["game/shore.gd"])
    mark("pickup_is_not_an_suv_replication", all(x in src["game/rural_pickup.gd"] for x in
         ("50000.0 if i<2 else 60000.0","patch_velocity.dot(up)*4700","-brake*5400","PICKUP_RADIUS=.405")))
    mark("staged_parking_thresholds_not_run",all(x in q for x in ("game.player.global_position=point",
        "Input.parse_input_event","await frames(120)","after_exit:=await parked(car,10.0)",
        "after_exit.displacement_m<.015","after_exit.peak_speed_mps<.01","after_exit.four_contact_fraction>.99",
        "car.movement_speed()<.08")))
    mark("planes_not_normal_play","var loaded:=fixture(" in src["qa/vehicle_dynamics_test.gd"] and
         "allow_unoccupied_input=true" in src["qa/vehicle_dynamics_test.gd"])
    mark("spring_contact_depth", "clampf(anchor_world.distance_to(contact)-WHEEL_RADIUS,0.08,SPRING_TRAVEL)" in v[459]
         and "compression[index] = SPRING_REST-length" in v[460])
    anchors=tuple(tuple(map(float,x.split(","))) for x in re.findall(r'Vector3\(([^)]+)\)',v[23]))
    mark("suv_anchor_order",anchors==ANCHORS and '"WheelFL","WheelFR","WheelRL","WheelRR"' in g)


class Equations:
    LINES=(404,438,439,465,473,474,482,483,484,485,486,488)
    def __init__(self,text):
        lines=text.splitlines()
        self.constants={name:float(val) for name,val in re.findall(
            r"^const (WHEEL_RADIUS|SPRING_REST|SPRING_TRAVEL|SPRING_RATE|SPRING_DAMPER|MAX_FORWARD|MAX_REVERSE) := ([0-9.]+)$",text,re.M)}
        self.mass=float(lines[96].split("=")[1])
        self.coeff={s:float(c) for s,c in re.findall(r'&"(\w+)": coefficient = ([0-9.]+)',text)}
        self.expr={}
        for n in self.LINES:
            rhs=lines[n-1].split("return " if n==404 else "=",1)[1].strip()
            self.expr[n]=ast.parse(rhs.replace('&"','"'),mode="eval").body

    def reduce(self,expr,context):
        f=lambda item:self.reduce(item,context)
        if type(expr) is ast.Name: return context[expr.id]
        if type(expr) is ast.Constant and type(expr.value) in (float,int,str): return expr.value
        if type(expr) is ast.IfExp: return f(expr.body) if f(expr.test) else f(expr.orelse)
        if type(expr) is ast.UnaryOp and type(expr.op) is ast.USub: return -f(expr.operand)
        if type(expr) is ast.BinOp:
            return {ast.Add:operator.add,ast.Sub:operator.sub,ast.Mult:operator.mul,
                    ast.Div:operator.truediv}[type(expr.op)](f(expr.left),f(expr.right))
        if type(expr) is ast.Compare and len(expr.ops)==1:
            return {ast.GtE:operator.ge,ast.Eq:operator.eq}[type(expr.ops[0])](f(expr.left),f(expr.comparators[0]))
        if type(expr) is ast.Subscript and ast.unparse(expr)=="compression[index]": return context["compression"]
        if type(expr) is ast.Call and not expr.keywords:
            if type(expr.func) is ast.Attribute:
                if expr.func.attr=="limit_length":
                    pair=f(expr.func.value)
                    length=math.hypot(*pair)
                    limit=f(expr.args[0])
                    factor=limit/length if length>limit else 1.
                    return tuple(x*factor for x in pair)
                return context[ast.unparse(expr)]
            name=expr.func.id
            if name=="surface_grip":return context["grip"]
            functions={"absf":abs,"pow":math.pow,"maxf":max,
                       "clampf":lambda x,l,h:min(h,max(l,x)),
                       "lerpf":lambda l,h,k:l+k*(h-l),"Vector2":lambda x,y:(x,y)}
            return functions[name](*(f(x) for x in expr.args))
        raise ValueError("unsupported_stock_arithmetic")

    def patch(self,surface,wet,forward=0.,side=0.,pedal=0.,brake=0.,slope=0.,
              cross_grade=False,compression=None,vertical=0.,alignment=1.,shear=(0.,0.)):
        # Hypothetical equal load, body up normal to the chosen plane, no pitch
        # transfer, patch and chassis longitudinal speed equal, no native inputs.
        weight=self.mass*9.81/4.
        theta=math.radians(slope)
        along=weight*math.sin(theta)
        if compression is None:
            compression=weight*math.cos(theta)/self.constants["SPRING_RATE"]
        values={**self.constants,"mass":self.mass,"dt":1./60.,"wetness":wet,
                "coefficient":self.coeff[surface],"surface":surface,"pedal":pedal,"brake":brake,
                "speed_mps":forward,"long_speed":forward,"side_speed":side,"compression":compression,
                "vertical_velocity":vertical,"up.dot(normal)":alignment,
                "patch_external.dot(wheel_forward)":0. if cross_grade else along,
                "patch_external.dot(wheel_right)":along if cross_grade else 0.,
                "shear.dot(wheel_forward)":shear[0],"shear.dot(wheel_right)":shear[1]}
        for n,k in zip(self.LINES,("grip","max_speed","force_total","load","traction_limit","rolling",
                                   "longitudinal","brake_demand","brake_term","lateral","pair","spin_term")):
            values[k]=self.reduce(self.expr[n],values)
            if k=="brake_term":
                values["longitudinal"]-=values[k]
        return values


def table(vehicle,mark):
    e=Equations(vehicle)
    mark("exact_suv_model_inputs",e.mass==2600. and e.constants==dict(WHEEL_RADIUS=.44,SPRING_REST=.54,
         SPRING_TRAVEL=.66,SPRING_RATE=45000.,SPRING_DAMPER=4400.,MAX_FORWARD=22.,MAX_REVERSE=6.))
    rows=[]
    for surf,mu,roll in zip(SURFACES,(.83,.78,.65),(120.,170.,250.)):
        for wet in (0.,1.):
            def patch(**args):return e.patch(surf,wet,**args)
            def ok(key,value):mark("equation_"+surf+"_"+str(int(wet))+"_"+key,value)
            drive=patch(pedal=1.)
            coast=patch(forward=6.)
            braking=patch(forward=6.,brake=1.)
            simultaneous=patch(forward=6.,side=2.,brake=1.)
            parked=patch(slope=10.,brake=1.)
            rolling=patch(slope=10.)
            cross=patch(slope=10.,brake=1.,cross_grade=True)
            unsupported=patch(forward=6.,brake=1.,compression=.02,vertical=.25)
            grade=e.mass*9.81*.25*math.sin(math.radians(10.))
            ok("mu",math.isclose(drive["grip"],mu*(1.-.23*wet)))
            ok("dry_rolling_constant",coast["rolling"]==roll and coast["pair"]==(0.,-roll))
            ok("launch_at_rest",drive["pair"]==(0.,2450.))
            ok("braking_capped",math.isclose(braking["pair"][1],-min(5300+roll,braking["traction_limit"])))
            ok("lateral_shares_circle",math.isclose(math.hypot(*simultaneous["pair"]),simultaneous["traction_limit"])
               and abs(simultaneous["pair"][1])<abs(braking["pair"][1]))
            ok("hypothetical_10_degree_static_balance",math.isclose(parked["pair"][1],-grade) and rolling["pair"][1]==0.)
            ok("hypothetical_cross_static_balance",math.isclose(cross["pair"][0],-grade))
            ok("positive_compression_can_have_zero_load",unsupported["compression"]>0.
               and unsupported["load"]==0. and unsupported["pair"]==(0.,0.))
            ok("spin_is_integral_not_independent",math.isclose(coast["spin_term"]*.44,6./60.))
            rows.append(dict(surface=surf,illustrative_wetness=wet,mu=round(drive["grip"],6),
                level_load_N=round(drive["load"],6),traction_limit_N=round(drive["traction_limit"],6),
                launch_longitudinal_N=drive["pair"][1],coast_at_6_mps_N=coast["pair"][1],
                brake_at_6_mps_N=round(braking["pair"][1],6),
                brake_at_6_plus_side_2_mps_longitudinal_N=round(simultaneous["pair"][1],6),
                grade10_static_brake_N=round(parked["pair"][1],6),grade10_unbraked_N=rolling["pair"][1]))
    return {"scope":"Illustrative one-patch #90 RHS arithmetic only; not measured loads, not a simulation or runtime.",
            "line_numbers":list(e.LINES),
            "conditions":"2600 kg SUV; synthetic 9.81 m/s²; equal loading; normal aligned; 1/60 s; zero shear; no drag or axle coupling; slope fixtures 10 degrees; wet=1 hypothetical only.",
            "counterexample":"compression=.02 m, vertical=.25 m/s: 900−1100 N clamps to 0 N on every surface.",
            "rows":rows}
