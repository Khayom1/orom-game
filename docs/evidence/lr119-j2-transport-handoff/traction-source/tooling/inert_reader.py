"""Bounded inert walker for this proposal's gdtoolkit syntax tree.

Not Godot. No code from the project is imported, run or dynamically evaluated.
Only the seven static functions, local variables, inert values and read methods
used by this one inert reader are supported. Blank pin is tested first. A fake
nonempty token exists only in the walker's dictionary to cover dormant branches.
"""
import json
import math
import operator

from traction_receipt import need, sample


class Name(str):
    pass


class Vec(tuple):
    def __new__(cls, x,y,z):
        return tuple.__new__(cls, (float(x),float(y),float(z)))
    x, y, z = (property(operator.itemgetter(i)) for i in range(3))
    def is_finite(self):
        return all(map(math.isfinite, self))


Vec.ZERO=Vec(0,0,0)


class Obj:
    def __init__(self, n, **kw):
        self.id=n
        self.__dict__.update(kw)
    def get_instance_id(self):
        return self.id


class Offline(Obj):
    pass


class Node(Obj):
    def __init__(self,n,tree,path,parent=None,**kw):
        super().__init__(n, tree=tree, path="res://game/"+path+".gd", parent=parent,
                         multiplayer=tree.api, queued=False, process=True, **kw)
    def get_tree(self): return self.tree
    def get_script(self): return Obj(-1, resource_path=self.path)
    def get_parent(self): return self.parent
    def get_viewport(self): return self.tree.root
    def is_queued_for_deletion(self): return self.queued
    def is_inside_tree(self): return True
    def can_process(self): return self.process
    def is_physics_processing(self): return self.process
    def get_meta(self,key,default=None): return self.meta.get(key,default)
    def drive_input(self): return self.request


class Node3D(Node):
    def get_world_3d(self):
        return self.tree.world


class Body(Node3D):
    pass


class Return(Exception):
    pass


TYPES={"bool":bool, "int":int, "float":float, "String":str, "StringName":Name, "Vector3":Vec, "Array":list,
       "Node":Node, "Node3D":Node3D, "RigidBody3D":Body, "OfflineMultiplayerPeer":Offline}
CALLS={"_hold","_v","_patch","_context","_live","str","Vector3","is_instance_valid","is_finite"}
METHODS=set(("get_parent get_script get_meta get_tree get_viewport get_world_3d "
              "is_inside_tree is_queued_for_deletion can_process is_physics_processing "
              "get_instance_id is_finite is_main_thread is_in_physics_frame get_physics_frames "
              "drive_input append is_empty size get values").split())


class Reader:
    def __init__(self,parsed):
        self.sim=Obj(-1,physics_ticks_per_second=60,time_scale=1.,tick=420)
        self.sim.is_in_physics_frame=lambda: True
        self.sim.get_physics_frames=lambda: self.sim.tick
        self.globals={"true":True,"false":False,"null":None,"Engine":self.sim,
                      "Thread":Obj(-1,is_main_thread=lambda:True),"Vector3":Vec,
                      "KEY_W":"W","KEY_SPACE":"Space","KEY_S":"S","str":str,
                      "is_instance_valid":lambda v: isinstance(v,Obj),
                      "is_finite":math.isfinite}
        self.functions={}
        for top in parsed.children:
            if top.data=="extends_stmt":
                need(str(top.children[0])=="RefCounted","not_detached")
            elif top.data=="const_stmt":
                name,val=top.children[0].children
                self.globals[str(name)]=self.expr(val,{})
            else:
                need(top.data=="static_func_def","non_static_or_unsupported")
                header,*body=top.children[0].children
                name,args=header.children[:2]
                self.functions[str(name)]=([str(a.children[0]) for a in args.children],body)
        need(set(self.functions)=={"snapshot","_read_after_products","_live","_context","_patch","_v","_hold"},"wrong_methods")
        need(self.globals["NATIVE_RECEIPT_SHA256"]=="","unexpected_admission")
        for e in parsed.iter_subtrees():
            if e.data=="assnmnt_expr":
                need(str(e.children[0])=="phase","non_local_assignment")
            if e.data=="standalone_call":
                need(str(e.children[0]) in CALLS,"non_read_call")
            if e.data=="getattr_call":
                attr=e.children[0].children
                need(str(attr[-1]) in METHODS, "non_read_method")
                if str(attr[-1])=="append":
                    need(len(attr)==3 and str(attr[0]) in {"physical","context"},"non_local_append")

    def call(self, name, *args):
        names,body=self.functions[name]
        need(len(args)==len(names),"call_arity")
        try:
            self.block(body,dict(zip(names,args)))
        except Return as v:
            return v.args[0]
        raise RuntimeError("missing_return")

    def block(self,steps,env):
        for st in steps:
            k,c=st.data,st.children
            if k=="func_var_stmt":
                row=c[0].children
                env[str(row[0])]=self.expr(row[-1],env)
            elif k=="if_stmt":
                for branch in c:
                    need(branch.data in ("if_branch","elif_branch"),"unsupported_condition")
                    if self.expr(branch.children[0],env):
                        self.block(branch.children[1:],env);break
            elif k=="for_stmt":
                xs=self.expr(c[1],env)
                for item in range(xs) if type(xs) is int else xs:
                    env[str(c[0])]=item
                    self.block(c[2:],env)
            elif k=="return_stmt":
                raise Return(self.expr(c[0],env))
            elif k=="expr_stmt":
                self.expr(c[0],env)
            else:
                raise RuntimeError(f"unsupported_statement_{k}")

    def expr(self,t,env):
        if isinstance(t,str):
            if t.type in ("REGULAR_STRING","NUMBER"):
                return json.loads(str(t))
            return env[t] if t in env else self.globals[t]
        k,c=t.data,t.children
        value=lambda child:self.expr(child,env)
        if k in ("expr","string","par_expr"): return value(c[0])
        if k=="string_name": return Name(value(c[0]))
        if k=="asless_actual_not_test": return not value(c[1])
        if k=="asless_type_test":
            target=TYPES[str(c[2])]
            return type(value(c[0])) is target if target in (int,float,str,bool) else isinstance(value(c[0]),target)
        if k=="and_test": return all(value(e) for e in c[::2])
        if k=="or_test": return any(value(e) for e in c[::2])
        if k in ("asless_comparison","comparison","arith_expr"):
            return {"==":operator.eq,"!=":operator.ne,">=":operator.ge,"<=":operator.le,
                    "+":operator.add}[str(c[1])](value(c[0]),value(c[2]))
        if k in ("asless_content_test","content_test"):
            inside=value(c[0]) in value(c[2])
            return inside if str(c[1])=="in" else not inside
        if k=="assnmnt_expr":
            env[str(c[0])]=value(c[2]);return None
        if k=="dict":
            return {value(p.children[0]):value(p.children[1]) for p in c}
        if k=="array": return [value(x) for x in c]
        if k=="subscr_expr": return value(c[0])[value(c[1])]
        if k=="getattr":
            obj=value(c[0])
            for atom in c[2::2]:
                attr=str(atom)
                need("__" not in attr,"unsupported_attribute")
                if attr=="is_empty": return lambda:len(obj)==0
                if attr=="size": return lambda:len(obj)
                if attr=="values": return lambda:list(obj.values())
                obj=getattr(obj,attr)
            return obj
        if k=="standalone_call":
            name=str(c[0]);args=[value(x) for x in c[1:]]
            return self.call(name,*args) if name in self.functions else self.globals[name](*args)
        if k=="getattr_call":
            return value(c[0])(*(value(x) for x in c[1:]))
        raise RuntimeError(f"unsupported_expression_{k}")


def fake_world(phase="driver", surface="gravel", touch=False):
    api=Obj(9,multiplayer_peer=Offline(10))
    tree=Obj(8,root=Obj(12),world=Obj(11),api=api,paused=False)
    g=Node3D(1,tree,"main",scene_file_path="res://game/main.tscn",initialized=True,
             inspection=False,smoke_test=False,visual_test=False,android_test=False,
             _application_paused=False,_application_focused=True,settings_panel=Node(13,tree,"settings_panel",visible=False))
    tree.current_scene=g
    driver=phase=="driver"
    parked=phase=="parked"
    exiting=phase=="exiting"
    p=g.products=Node(2,tree,"product_world",g,game=g,_ready_complete=True,_paused=False,
                      _awaiting_exit=False,_phone_focus_pending=False,seat=-1 if parked else 0,
                      transition=exiting,_exiting=exiting)
    c=g.controls=Node(3,tree,"touch_controls",phone_focus=False,driver_controls=not parked,
                      vehicle_mode=not parked,enabled=not exiting,request=Vec(1,0,0) if driver else Vec.ZERO,
                      keyboard_keys={"W":True} if driver and not touch else {},
                      action_fingers={1:Name("accelerate")} if driver and touch else {},reverse_selected=False)
    actor=g.player=Node3D(4,tree,"player",controls=c,enabled=parked)
    p.lan=Node(5,tree,"lan_session",p,state="offline")
    p.phone=Node3D(7,tree,"phone",g,focus_mode=False,is_open=False)
    basis=Obj(14,x=Vec(1,0,0),y=Vec(0,1,0),z=Vec(0,0,1),is_finite=lambda:True)
    car=p.vehicle=Body(6,tree,"vehicle",g,meta={"fleet_index":0,"vehicle_id":"beach"},
                       network_authority=True,allow_unoccupied_input=False,freeze=False,sleeping=False,
                       can_sleep=False,streaming_blocked=False,mass=2600.,occupants={} if parked else {0:actor},
                       engine_running=not parked,wheel_contacts=[True]*4,contact_surfaces=[Name(surface)]*4,
                       compression=[.15]*4,wheel_spins=[0.]*4,throttle=float(driver),steering_input=0.,
                       brake_input=float(not driver),global_basis=basis,global_position=Vec(0,.65,0),
                       linear_velocity=Vec.ZERO,angular_velocity=Vec.ZERO,speed_mps=0.,steering_angle=0.,
                       wetness=0.,rain=0.)
    car._tyre_contact_previous=[Vec(x,0,z) for z in (-1.45,1.45) for x in (-1.,1.)]
    p.fleet=[car]
    return g


def replay(parsed, mark):
    reader=Reader(parsed)
    # A live project, or even an inert project stand-in, is not needed to hold.
    for method in ("snapshot","_read_after_products"):
        mark("blank_receipt_"+method, reader.call(method,object())=={
            "state":"HOLD","reason":"no_authorized_receipt","native_admitted":False})
    mark("blank_context",reader.call("_context",object(),0)==[])
    reader.globals["NATIVE_RECEIPT_SHA256"]="INERT_WALKER_ONLY"
    mark("no_public_arming_even_with_inert_token", reader.call("snapshot",object())["state"]=="HOLD")
    read=lambda g:reader.call("_read_after_products",g)
    for phase in ("driver","exiting","parked"):
        for surf in ("gravel","sand","ground"):
            g=fake_world(phase,surf,surf=="sand")
            row=read(g)
            obs=sample(row)
            mark("parsed_row_"+phase+"_"+surf,obs["part"]==("power" if phase=="driver" else phase)
                 and obs["surface"]==surf and row["lineage"]==list(map(str,range(1,12))))
    for touch in (False,True):
        g=fake_world()
        c=g.controls
        c.keyboard_keys={} if touch else {"Space":True}
        c.action_fingers={1:Name("brake")} if touch else {}
        c.request=Vec(0,0,1)
        g.products.vehicle.throttle=0.
        g.products.vehicle.brake_input=1.
        mark("parsed_brake_"+("touch" if touch else "keyboard"),sample(read(g))["part"]=="brake")
    for i in range(4):
        for label,field,bad in [
                ("miss_stale_surface","wheel_contacts",False),("truthy_not_bool","wheel_contacts",1),
                ("missing_point","_tyre_contact_previous",Vec(math.inf,math.inf,math.inf)),
                ("bad_axis","_tyre_contact_previous",Vec(1,math.nan,2)),
                ("typed_point","_tyre_contact_previous",[1.,0.,0.]),
                ("wood","contact_surfaces",Name("wood")),("water","contact_surfaces",Name("water")),
                ("string_not_name","contact_surfaces","sand"),("spin","wheel_spins",math.nan),
                ("compression_hi","compression",.46),("compression_lo","compression",0.)]:
            g=fake_world()
            getattr(g.products.vehicle,field)[i]=bad
            row=read(g)
            mark(f"parsed_slot_{i}_"+label,row["state"]=="HOLD" and "patches" not in row)
    for target,field,bad in [
        ("game","inspection",True),("game","android_test",True),("game","smoke_test",True),
        ("game","_application_focused",False),("game","initialized",False),
        ("game","scene_file_path","res://game/not_stock.tscn"),
        ("player","enabled",True),("controls","phone_focus",True),("controls","driver_controls",False),
        ("controls","request",Vec.ZERO),("products","transition",True),("products","seat",1),
        ("products","_paused",True),("products","_awaiting_exit",True),("products","_phone_focus_pending",True),
        ("phone","focus_mode",True),("phone","is_open",True),("settings","visible",True),("settings","queued",True),("lan","state","hosting"),("lan","state","connected"),
        ("lan","multiplayer",Obj(181)),("api","multiplayer_peer",Obj(182)),
        ("car","path","res://game/rural_pickup.gd"),("car","wheel_contacts",[True]*3),
        ("car","engine_running",False),("car","occupants",{}),("car","network_authority",False),
        ("car","streaming_blocked",True),("car","allow_unoccupied_input",True),("car","parent",None),
        ("car","freeze",True),("car","sleeping",True),("car","can_sleep",True),("car","mass",2250.),
        ("car","global_position",Vec(0,math.inf,0)),("car","angular_velocity",Vec(0,math.nan,0)),
        ("car","wetness",math.nan),("car","queued",True),("car","process",False),
        ("tree","current_scene",None),("tree","paused",True)]:
        g=fake_world()
        p=g.products
        obj=dict(game=g,player=g.player,controls=g.controls,products=p,lan=p.lan,car=p.vehicle,tree=g.tree,
                 api=g.tree.api,phone=p.phone,settings=g.settings_panel)[target]
        setattr(obj,field,bad)
        mark("parsed_reject_"+target+"_"+field+("_"+bad if field=="state" else ""),read(g)["state"]=="HOLD")
    for key,bad in (("fleet_index",1),("vehicle_id","family_01_car"),("stream_frozen",True)):
        g=fake_world()
        g.products.vehicle.meta[key]=bad
        mark("parsed_reject_meta_"+key,read(g)["state"]=="HOLD")
    for key,bad in (("fleet_index",False),("vehicle_id",Name("beach"))):
        g=fake_world()
        g.products.vehicle.meta[key]=bad
        mark("parsed_strict_meta_type_"+key,read(g)["state"]=="HOLD")
    g=fake_world()
    g.tree.api.id=-(2**63)+400
    g.tree.world.id=-(2**63)+408
    mark("signed_local_refcounted_identifiers_not_rejected",sample(read(g))["part"]=="power")
    g=fake_world()
    def inert_tick_change():
        reader.sim.tick+=1
        return g.controls.request
    g.controls.drive_input=inert_tick_change
    mark("parsed_observation_frame_invalidated",read(g)["reason"]=="context_changed_during_read")
    reader.sim.physics_ticks_per_second=30
    mark("parsed_clock_refusal",read(fake_world())["state"]=="HOLD")
